import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../core/models/models.dart';
import 'rezept_datei.dart';

/// Sicherung der ganzen Rezeptbibliothek (bf-002): `Rührlink-Rezepte-<datum>.rlbackup` = ZIP mit
/// `manifest.json` und je Rezept `rezepte/<id>.rlrezept` im vorhandenen Rezept-Dateiformat (Fotos eingebettet).
/// Einlesen nutzt dieselben Prüfungen wie eine einzelne Rezept-Datei.
const sicherungEndung = '.rlbackup';
const sicherungMime = 'application/zip';
const sicherungSchema = 1;

/// Größte Sicherung, die die App annimmt (Fotos sind WebP, also kaum komprimierbar).
const sicherungMaxBytes = 128 * 1024 * 1024;

/// Grenzen vor dem Entpacken – gegen „ZIP-Bomben“ und zu viel RAM auf dem Handy.
const _maxEintraege = 3000;
const _maxEntpackt = 256 * 1024 * 1024;
const _maxManifest = 64 * 1024;

/// Wie die Box Rezept-IDs annimmt (recipes_valid_id): a-z, 0-9, „-“, höchstens 40 Zeichen.
final _gueltigeId = RegExp(r'^[a-z0-9-]{1,40}$');

enum SicherungFehler { leer, zuGross, keineSicherung, keineRezepte }

class SicherungException implements Exception {
  const SicherungException(this.fehler);
  final SicherungFehler fehler;

  @override
  String toString() => 'SicherungException(${fehler.name})';
}

/// Ergebnis von [erzeugeSicherung].
class Sicherung {
  const Sicherung({required this.bytes, required this.rezepte, required this.fehlendeFotos});

  final Uint8List bytes;
  final int rezepte;

  /// Fotos, die weder im Zwischenspeicher noch auf der Box zu bekommen waren – die Rezepte sind ohne sie drin.
  final int fehlendeFotos;
}

/// Dateiname `Rührlink-Rezepte-2026-11-30.rlbackup`.
String sicherungDateiName(DateTime tag) =>
    'Rührlink-Rezepte-${tag.year}-${_zwei(tag.month)}-${_zwei(tag.day)}$sicherungEndung';

String _zwei(int n) => n.toString().padLeft(2, '0');

/// Alle [rezepte] mit ihren Fotos ([foto] liefert WebP zu einem SHA-256 oder `null`) in eine Sicherung packen.
Future<Sicherung> erzeugeSicherung(
  List<Recipe> rezepte,
  Future<Uint8List?> Function(String sha256) foto, {
  DateTime? jetzt,
}) async {
  final archiv = Archive();
  var fehlend = 0;
  for (final r in rezepte) {
    final fotos = <String, Uint8List>{};
    for (final sha in {?r.photo, for (final s in r.steps) ?s.photo}) {
      final bytes = await foto(sha);
      if (bytes == null) {
        fehlend++;
      } else {
        fotos[sha] = bytes;
      }
    }
    archiv.add(ArchiveFile.bytes('rezepte/${r.id}$rezeptDateiEndung', RezeptDatei.schreiben(r, fotos)));
  }
  final manifest = {
    'format': 'rlbackup',
    'schema': sicherungSchema,
    'created': (jetzt ?? DateTime.now()).toUtc().toIso8601String(),
    'count': rezepte.length,
  };
  archiv.add(ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode(manifest))));
  return Sicherung(bytes: ZipEncoder().encodeBytes(archiv), rezepte: rezepte.length, fehlendeFotos: fehlend);
}

/// Sicherung lesen. Kaputte oder fremde Datei → [SicherungException]; einzelne kaputte Rezepte werden übersprungen
/// (gezählt in [GeleseneSicherung.uebersprungen]).
GeleseneSicherung leseSicherung(Uint8List bytes) {
  if (bytes.isEmpty) throw const SicherungException(SicherungFehler.leer);
  if (bytes.length > sicherungMaxBytes) throw const SicherungException(SicherungFehler.zuGross);
  final Archive archiv;
  try {
    archiv = ZipDecoder().decodeBytes(bytes);
  } on Object {
    throw const SicherungException(SicherungFehler.keineSicherung);
  }
  if (archiv.files.length > _maxEintraege) throw const SicherungException(SicherungFehler.zuGross);
  var summe = 0;
  for (final f in archiv.files) {
    summe += f.size; // unkomprimierte Größe aus dem Verzeichnis – vor dem Entpacken
  }
  if (summe > _maxEntpackt) throw const SicherungException(SicherungFehler.zuGross);
  final manifest = archiv.findFile('manifest.json');
  if (manifest == null || manifest.size > _maxManifest) throw const SicherungException(SicherungFehler.keineSicherung);
  try {
    final m = jsonDecode(utf8.decode(manifest.content));
    if (m is! Map || m['format'] != 'rlbackup') throw const SicherungException(SicherungFehler.keineSicherung);
  } on FormatException {
    throw const SicherungException(SicherungFehler.keineSicherung);
  }
  final dateien = <RezeptDatei>[];
  var kaputt = 0;
  for (final f in archiv.files) {
    if (!f.isFile || !f.name.startsWith('rezepte/') || !f.name.endsWith(rezeptDateiEndung)) continue;
    if (f.size > RezeptGrenzen.dateiBytes) {
      kaputt++;
      continue;
    }
    try {
      final d = RezeptDatei.lesen(f.content);
      if (_gueltigeId.hasMatch(d.recipe.id)) {
        dateien.add(d);
      } else {
        kaputt++;
      }
    } on RezeptDateiException {
      kaputt++;
    }
  }
  if (dateien.isEmpty) throw const SicherungException(SicherungFehler.keineRezepte);
  return GeleseneSicherung(dateien: dateien, uebersprungen: kaputt);
}

class GeleseneSicherung {
  GeleseneSicherung({required this.dateien, required this.uebersprungen});

  final List<RezeptDatei> dateien;

  /// Kaputte Rezepte in der Sicherung – nicht eingespielt.
  final int uebersprungen;

  List<Recipe> get rezepte => [for (final d in dateien) d.recipe];

  /// Alle Fotos der Sicherung (SHA-256 → WebP).
  late final Map<String, Uint8List> fotos = {for (final d in dateien) ...d.photos};

  /// Vorschau gegen die Bibliothek der Box: wie viele neu, wie viele (gleiche ID) schon da.
  (int neu, int vorhanden) vergleiche(Iterable<String> vorhandeneIds) {
    final ids = vorhandeneIds.toSet();
    final da = rezepte.where((r) => ids.contains(r.id)).length;
    return (rezepte.length - da, da);
  }
}
