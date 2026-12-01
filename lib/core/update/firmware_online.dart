import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'firmware.dart';

/// Neueste fertige Rührlink-Firmware auf GitHub (feat-006).
///
/// Die App verbindet sich nur auf Knopfdruck (Mehr → Update) – eine Abfrage der öffentlichen Releases, ohne Kennung,
/// ohne Konto. Die geladene Datei läuft danach durch dieselbe Prüfung wie ein Update per Datei (Signatur, Version).
class OnlineFirmware {
  const OnlineFirmware({required this.version, required this.notes, required this.url, required this.size});

  final String version;

  /// Änderungen aus der Release-Beschreibung (Markdown grob zu Text).
  final String notes;
  final Uri url;
  final int size;
}

class FirmwareOnlineException implements Exception {
  const FirmwareOnlineException(this.grund);
  final String grund;

  @override
  String toString() => 'FirmwareOnlineException($grund)';
}

class FirmwareOnline {
  FirmwareOnline(this._client);

  final http.Client _client;

  static final _api = Uri.parse('https://api.github.com/repos/unamehere/ruehrlink_esp/releases?per_page=20');
  static const _timeout = Duration(seconds: 15);

  /// Größte Update-Datei, die die App lädt (Image ~2 MB, Partition 3 MB).
  static const maxBytes = 8 * 1024 * 1024;

  // GitHub verlangt einen User-Agent – bewusst ohne Version, Gerät oder Kennung.
  static const _headers = {'Accept': 'application/vnd.github+json', 'User-Agent': 'Ruehrlink-App'};

  /// Neueste fertige Version (keine Testversion, kein Entwurf) mit `.rlfw`, oder `null`, wenn es keine gibt.
  Future<OnlineFirmware?> neueste() async {
    final http.Response r;
    try {
      r = await _client.get(_api, headers: _headers).timeout(_timeout);
    } on Exception catch (e) {
      throw FirmwareOnlineException('nicht erreichbar (${e.runtimeType})');
    }
    if (r.statusCode != 200) throw FirmwareOnlineException('GitHub ${r.statusCode}');
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw const FirmwareOnlineException('Antwort unlesbar');
    }
    if (json is! List) throw const FirmwareOnlineException('Antwort unlesbar');
    OnlineFirmware? beste;
    for (final rel in json.whereType<Map<String, Object?>>()) {
      final tag = rel['tag_name'];
      if (rel['draft'] == true || rel['prerelease'] == true || tag is! String || !tag.startsWith('fw-v')) continue;
      final version = tag.substring(4);
      if (version.contains('-')) continue; // Testversion (z. B. -rc.1), auch wenn nicht als Pre-Release markiert
      final assets = rel['assets'];
      if (assets is! List) continue;
      final rlfw = assets.whereType<Map<String, Object?>>().where((a) {
        final name = a['name'];
        return name is String && name.endsWith('.rlfw');
      }).firstOrNull;
      final url = rlfw?['browser_download_url'];
      if (url is! String) continue;
      final kandidat = OnlineFirmware(
        version: version,
        notes: _alsText(rel['body'] is String ? rel['body']! as String : ''),
        url: Uri.parse(url),
        size: rlfw?['size'] is num ? (rlfw!['size']! as num).toInt() : 0,
      );
      if (beste == null || compareVersions(kandidat.version, beste.version) > 0) beste = kandidat;
    }
    return beste;
  }

  /// Update-Datei laden (nur von GitHub, höchstens [maxBytes]).
  Future<Uint8List> laden(OnlineFirmware f) async {
    if (f.url.scheme != 'https' || !f.url.host.endsWith('github.com')) {
      throw const FirmwareOnlineException('unerwartete Adresse');
    }
    if (f.size > maxBytes) throw const FirmwareOnlineException('zu groß');
    final http.Response r;
    try {
      r = await _client.get(f.url, headers: {'User-Agent': 'Ruehrlink-App'}).timeout(const Duration(minutes: 2));
    } on Exception catch (e) {
      throw FirmwareOnlineException('Download (${e.runtimeType})');
    }
    if (r.statusCode != 200) throw FirmwareOnlineException('Download ${r.statusCode}');
    if (r.bodyBytes.length > maxBytes) throw const FirmwareOnlineException('zu groß');
    return r.bodyBytes;
  }

  /// Release-Text (Markdown) für die Anzeige: Überschriften- und Fett-Zeichen weg.
  static String _alsText(String md) => md
      .replaceAll('\r', '')
      .split('\n')
      .map((z) => z.replaceFirst(RegExp(r'^#+\s*'), '').replaceAll('**', '').replaceAll('`', ''))
      .join('\n')
      .trim();
}

/// Austauschbar für Tests. Der Client wird erst beim ersten Lesen erzeugt – vorher keine Verbindung.
final firmwareOnlineProvider = Provider<FirmwareOnline>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return FirmwareOnline(client);
});
