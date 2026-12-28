import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pointycastle/digests/sha256.dart';

import '../../core/api/bridge_api.dart';
import '../../core/api/bridge_providers.dart';
import '../../core/models/models.dart';
import '../../core/storage/recipe_store.dart';
import '../../l10n/l10n.dart';
import '../../l10n/sprache.dart';
import 'rezept_datei.dart';

/// Abgleich-Stand eines Rezepts (F21). Gespeichert wird nur direkt auf der Brücke – eine Kopie
/// ist also entweder auf dem Stand des Rührlinks, wird gerade abgeglichen oder ist nur zum Lesen da.
enum RecipeSyncStatus {
  /// Gleich mit dem Rührlink (letzter Abgleich ok).
  synced,

  /// Abgleich läuft.
  syncing,

  /// Rührlink nicht erreichbar – gezeigt wird die gespeicherte Kopie.
  offline,
}

/// Rezeptbibliothek, wie die App sie gerade kennt: lokale Kopie, abgeglichen mit der Brücke.
class RecipeLibraryState {
  const RecipeLibraryState({
    this.rev = 0,
    this.lib,
    this.recipes = const {},
    this.loading = false,
    this.offline = false,
    this.syncing = false,
    this.storageChanged = false,
    this.offer = const [],
  });

  /// Stand der Bibliothek auf der Brücke, bis zu dem die Kopie reicht.
  final int rev;

  /// Speicherkennung der Box zu diesem Stand (bf-002).
  final String? lib;
  final Map<String, Recipe> recipes;

  /// Beim letzten Abgleich hatte die Box einen anderen Speicher als die Kopie (Karte getauscht) – einmal zeigen.
  final bool storageChanged;

  /// Rezepte des vorherigen Speichers, die die App anbietet zu übernehmen (neuer Speicher war leer).
  final List<Recipe> offer;

  /// Erster Abgleich läuft noch.
  final bool loading;

  /// Letzter Abgleich ging nicht (Brücke nicht erreichbar) – gezeigt wird die lokale Kopie.
  final bool offline;

  /// Ein (weiterer) Abgleich läuft gerade.
  final bool syncing;

  RecipeSyncStatus get syncStatus => loading || syncing
      ? RecipeSyncStatus.syncing
      : offline
      ? RecipeSyncStatus.offline
      : RecipeSyncStatus.synced;

  RecipeLibraryState copyWith({
    Map<String, Recipe>? recipes,
    bool? loading,
    bool? offline,
    bool? syncing,
    bool? storageChanged,
    List<Recipe>? offer,
  }) => RecipeLibraryState(
    rev: rev,
    lib: lib,
    recipes: recipes ?? this.recipes,
    loading: loading ?? this.loading,
    offline: offline ?? this.offline,
    syncing: syncing ?? this.syncing,
    storageChanged: storageChanged ?? this.storageChanged,
    offer: offer ?? this.offer,
  );

  /// Alphabetisch nach Titel.
  List<Recipe> get sorted => recipes.values.toList()
    ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

  /// Alle vorkommenden Tags, alphabetisch.
  List<String> get tags =>
      {for (final r in recipes.values) ...r.tags}.toList()..sort();
}

final recipeLibraryProvider =
    NotifierProvider<RecipeLibrary, RecipeLibraryState>(RecipeLibrary.new);

/// Abgleich mit der Brücke über Revisionen (`GET /recipes?since=`), Speichern mit `If-Match`.
///
/// Speichern geht nur, wenn die Brücke erreichbar ist – offline ist die Kopie nur zum Lesen
/// da. So gibt es keine Warteschlange, die später still etwas überschreibt.
class RecipeLibrary extends Notifier<RecipeLibraryState> {
  late BridgeApi _api;
  late RecipeStore _store;
  late String _key;
  Future<void>? _running;
  bool _again = false;

  /// Kopie vergessen („Alles löschen“): ein noch laufender Abgleich oder ein Speichern darf sie nicht wieder
  /// anlegen. Gilt bis zum Neuaufbau (nach dem Reset vergisst die App die Box ohnehin).
  bool _vergessen = false;

  /// Hier gespeicherte Rezepte mit laufender Nummer (F20): Eine Abgleich-Antwort, die vor dem
  /// Speichern angefragt wurde, kennt sie noch nicht und darf sie nicht wieder entfernen.
  final _saved = <String, (int, Recipe)>{};
  int _saveSeq = 0;

  @override
  RecipeLibraryState build() {
    _api = ref.watch(bridgeApiProvider);
    _store = ref.watch(recipeStoreProvider);
    _key = switch (ref.watch(bridgeTargetProvider)) {
      // Je Sprache eigener Zwischenspeicher: die Demo-Box hat in jeder Sprache dieselben Revisionen, sonst
      // bliebe nach einem Sprachwechsel die alte Liste stehen.
      DemoTarget() => switch (ref.watch(appSpracheProvider)) {
        'de' => 'demo',
        final sprache => 'demo-$sprache',
      },
      final NetworkTarget t => t.id ?? '${t.host}_${t.port}',
    };
    final sub = _api.events().listen((e) {
      if (e is RecipesChangedEvent && e.rev != state.rev) unawaited(sync());
      if (e is ConnectionEvent && e.online) unawaited(sync());
    });
    ref.onDispose(sub.cancel);
    unawaited(_start());
    return const RecipeLibraryState(loading: true);
  }

  Future<void> _start() async {
    final cached = await _store.load(_key);
    final offer = await _store.load(offerKey(_key));
    if (!ref.mounted) return;
    if (cached != null && state.rev == 0) {
      state = RecipeLibraryState(
        rev: cached.rev,
        lib: cached.lib,
        recipes: {for (final r in cached.recipes) r.id: r},
        loading: true,
      );
    }
    if (offer != null && offer.recipes.isNotEmpty) state = state.copyWith(offer: offer.recipes);
    await sync();
  }

  /// Änderungen holen. Läuft schon ein Abgleich, folgt danach genau einer.
  Future<void> sync() async {
    if (_running != null) {
      _again = true;
      return _running;
    }
    if (ref.mounted) state = state.copyWith(syncing: true);
    final run = _running = _sync();
    try {
      await run;
    } finally {
      _running = null;
    }
    if (_again && ref.mounted) {
      _again = false;
      await sync();
    }
  }

  Future<void> _sync() async {
    final startSeq = _saveSeq;
    try {
      var since = state.rev;
      var changes = await _api.recipeChanges(since);
      // Anderer Speicher (Karte getauscht, herausgezogen, aus einer anderen Box): die Revision gehört zum Speicher,
      // kann also auch größer sein – ohne Kennung entstünde eine Mischung aus altem und neuem Stand (bf-002).
      // Die erste Kennung (Kopie von vor Firmware 0.7) wird still übernommen, sonst sähe jeder den Hinweis.
      final otherStorage = changes.lib != null && state.lib != null && changes.lib != state.lib;
      if (otherStorage || changes.rev < since) {
        if (since != 0) changes = await _api.recipeChanges(0);
        since = 0;
      }
      if (!ref.mounted) return;
      if (otherStorage) {
        // Speicher der Box hat gewechselt (Karte gezogen/getauscht): Box-Info
        // sofort neu holen, damit Kartenstatus und Speicherart aktuell sind (bf-019).
        ref.invalidate(bridgeInfoProvider);
      }
      final angebotVorher = state.offer;
      var offer = angebotVorher;
      if (otherStorage) {
        final bisher = state.recipes.values.toList();
        if (changes.changed.isEmpty && bisher.isNotEmpty) {
          // Neuer Speicher leer: die bisherigen Rezepte nicht verwerfen, sondern zum Übernehmen anbieten –
          // zusammen mit einem schon bestehenden Angebot (mehrere Wechsel hintereinander), nicht statt dessen.
          offer = {for (final r in [...offer, ...bisher]) r.id: r}.values.toList();
        }
      }
      final next = since == 0 ? <String, Recipe>{} : {...state.recipes};
      for (final r in changes.changed) {
        next[r.id] = r;
      }
      for (final id in changes.deleted) {
        next.remove(id);
      }
      // Was (wieder) auf der Box liegt – z. B. alte Karte zurück –, braucht kein Angebot mehr.
      offer = [for (final r in offer) if (!next.containsKey(r.id)) r];
      if (offer.length != angebotVorher.length || otherStorage) {
        if (offer.isEmpty) {
          await _store.delete(offerKey(_key));
        } else {
          await _store.save(offerKey(_key), CachedLibrary(rev: 0, recipes: offer));
        }
      }
      // Nach der Anfrage gespeichert → fehlt evtl. in der Antwort (bei since = 0 sonst verloren).
      _saved.removeWhere((_, e) => e.$1 <= startSeq);
      for (final (_, r) in _saved.values) {
        next.putIfAbsent(r.id, () => r);
      }
      state = RecipeLibraryState(
        rev: changes.rev,
        lib: changes.lib ?? state.lib,
        recipes: next,
        storageChanged: otherStorage || state.storageChanged,
        offer: offer,
      );
      if (!_vergessen) {
        await _store.save(
          _key,
          CachedLibrary(rev: changes.rev, lib: changes.lib ?? state.lib, recipes: next.values.toList()),
        );
      }
    } on BridgeException {
      if (ref.mounted) {
        state = state.copyWith(loading: false, offline: true, syncing: false);
      }
    } on Object catch (e) {
      // Unerwartete Antwort: nicht ewig „wird abgeglichen“ zeigen, die Kopie bleibt.
      debugPrint('Rezepte: Abgleich fehlgeschlagen: $e');
      if (ref.mounted) {
        state = state.copyWith(loading: false, syncing: false);
      }
    }
  }

  /// Ein einzelnes Rezept direkt von der Brücke holen, z. B. wenn die Rezeptseite eine ID öffnet,
  /// die der Abgleich (noch) nicht geliefert hat. `null` = gibt es nicht; nicht erreichbar →
  /// [BridgeException].
  Future<Recipe?> fetch(String id) async {
    final r = await _api.recipe(id);
    if (r != null && ref.mounted) {
      final known = state.recipes[id];
      if (known == null || known.rev < r.rev) {
        state = state.copyWith(recipes: {...state.recipes, id: r});
      }
    }
    return r;
  }

  /// Foto (WebP) hochladen und lokal ablegen; liefert den SHA-256 für [Recipe.photo].
  /// Vor dem Speichern des Rezepts aufrufen. Nicht erreichbar/zu groß → [BridgeException].
  Future<String> uploadPhoto(Uint8List webp) async {
    final sha = sha256Hex(webp);
    await _api.putMedia(sha, webp);
    await _store.saveMedia(sha, webp);
    return sha;
  }

  /// Auf der Brücke speichern (`If-Match` = [Recipe.rev], 0 = neu). War jemand anderes
  /// schneller, kommt [RecipeConflict] zurück und nichts wird überschrieben – „trotzdem
  /// speichern“ = noch einmal mit `rev` = `currentRev`. Nicht erreichbar → [BridgeException].
  Future<RecipeWriteResult> save(Recipe r) async {
    final result = await _api.putRecipe(r);
    if (result is RecipeWritten && ref.mounted) {
      final saved = r.copyWith(
        rev: result.rev,
        updated: result.updated ?? DateTime.now().toUtc(),
      );
      state = state.copyWith(recipes: {...state.recipes, saved.id: saved});
      _saved[saved.id] = (++_saveSeq, saved);
      // Gleich in die Kopie, damit es auch nach einem Neustart ohne Verbindung da ist (F20).
      if (!_vergessen) {
        unawaited(
          _store.save(
            _key,
            CachedLibrary(rev: state.rev, lib: state.lib, recipes: state.recipes.values.toList()),
          ),
        );
      }
      // Bibliotheks-Revision erst über den Abgleich – sonst fehlten Änderungen anderer dazwischen.
      unawaited(sync());
    }
    return result;
  }

  /// Rezept aus einer Datei übernehmen: immer als **neues** Rezept (neue ID, nie überschreiben),
  /// gleicher Titel schon da → „Titel (2)“. Erst die Fotos hochladen, dann speichern.
  /// Nicht erreichbar oder abgelehnt → [BridgeException]; dann ist nichts gespeichert.
  Future<Recipe> uebernehmen(RezeptDatei datei) async {
    await sync(); // aktuelle Titel kennen
    for (final bytes in datei.photos.values) {
      await uploadPhoto(bytes);
    }
    for (var versuch = 0; ; versuch++) {
      final r = alsNeuesRezept(
        datei.recipe,
        id: newRecipeId(),
        vorhandeneTitel: state.recipes.values.map((r) => r.title),
      );
      final result = await save(r);
      if (result is RecipeWritten) return state.recipes[r.id] ?? r;
      // Konflikt bei rev 0 = die (zufällige) ID gibt es schon – mit neuer ID noch einmal.
      if (versuch >= 2) {
        throw const BridgeException(BridgeErrorKind.rejected, 412, 'rev');
      }
    }
  }

  /// Hinweis „Speicher gewechselt“ gesehen.
  void storageChangeSeen() => state = state.copyWith(storageChanged: false);

  /// Rezepte (Angebot nach Speicherwechsel oder aus einer Sicherung) auf die Box übernehmen – mit **gleicher ID**
  /// und `If-Match: 0` (nur anlegen): Vorhandenes wird übersprungen, nie überschrieben; kommt die alte Karte
  /// zurück, entstehen keine Doppelten. Fotos aus [fotos] (Sicherung) bzw. dem Foto-Zwischenspeicher; fehlt eins,
  /// kommt das Rezept ohne dieses Foto. Bricht ab, sobald die Box nicht erreichbar ist oder ablehnt (z. B. voll) –
  /// der Rest steht in [UebernahmeErgebnis.rest]. [ausAngebot]: der Rest bleibt als Angebot gespeichert.
  Future<UebernahmeErgebnis> uebernehmeAlle(
    List<Recipe> rezepte, {
    Map<String, Uint8List> fotos = const {},
    bool ausAngebot = false,
  }) async {
    var angelegt = 0, vorhanden = 0, ohneFoto = 0, abgelehnt = 0;
    final hochgeladen = <String>{};
    for (var i = 0; i < rezepte.length; i++) {
      final r = rezepte[i];
      try {
        // Fotos: jedes nur einmal hochladen; fehlende erst zählen, wenn das Rezept wirklich angelegt ist.
        var fehlend = 0;
        Future<String?> foto(String? sha) async {
          if (sha == null) return null;
          if (hochgeladen.contains(sha)) return sha;
          final bytes = fotos[sha] ?? await _store.loadMedia(sha);
          if (bytes == null) {
            fehlend++;
            return null;
          }
          await uploadPhoto(bytes);
          hochgeladen.add(sha);
          return sha;
        }

        final titelFoto = await foto(r.photo);
        final schritte = [
          for (final st in r.steps) st.photo == null ? st : st.copyWith(photo: await foto(st.photo), clearPhoto: true),
        ];
        final neu = r.copyWith(rev: 0, photo: titelFoto, clearPhoto: titelFoto == null, steps: schritte);
        final result = await save(neu);
        if (result is RecipeWritten) {
          angelegt++;
          ohneFoto += fehlend;
        } else {
          vorhanden++; // ID gibt es schon (412) – nicht überschreiben
        }
      } on BridgeException catch (e) {
        // Nur ein inhaltlich abgelehntes Rezept (ungültig, nicht gefunden, zu groß) wird ausgelassen. Alles andere –
        // Box weg, voll/kaputt (5xx), Token ungültig (401/403), unerwartete Antwort – betrifft jedes weitere Rezept
        // genauso: abbrechen und den Rest behalten, sonst ginge das Angebot verloren.
        final nurDiesesRezept = e.kind == BridgeErrorKind.rejected && const {400, 404, 413}.contains(e.statusCode);
        if (nurDiesesRezept) {
          abgelehnt++;
          continue;
        }
        final rest = rezepte.sublist(i);
        if (ausAngebot) await _angebotSetzen(rest);
        return UebernahmeErgebnis(
          angelegt: angelegt,
          vorhanden: vorhanden,
          ohneFoto: ohneFoto,
          abgelehnt: abgelehnt,
          rest: rest,
        );
      }
    }
    if (ausAngebot) await _angebotSetzen(const []);
    await sync();
    return UebernahmeErgebnis(
      angelegt: angelegt,
      vorhanden: vorhanden,
      ohneFoto: ohneFoto,
      abgelehnt: abgelehnt,
      rest: const [],
    );
  }

  /// Nach „Alles löschen“ auf der Box: Kopie und Angebot dieser Box vergessen – sonst böte die App nach dem
  /// Neustart an, genau die gelöschten Rezepte wieder hochzuladen (bf-002).
  /// [angebot]: auch das Übernahme-Angebot – erst nach erfolgreichem Reset (schlägt er fehl, bleibt es).
  Future<void> kopieVergessen({bool angebot = true}) async {
    _vergessen = true;
    await _store.delete(_key);
    if (angebot) await _store.delete(offerKey(_key));
  }

  /// Angebot verwerfen – die Rezepte bleiben dann nur noch auf dem alten Speicher.
  Future<void> angebotVerwerfen() => _angebotSetzen(const []);

  Future<void> _angebotSetzen(List<Recipe> rest) async {
    if (rest.isEmpty) {
      await _store.delete(offerKey(_key));
    } else {
      await _store.save(offerKey(_key), CachedLibrary(rev: 0, recipes: rest));
    }
    // Wer das Angebot erledigt hat, hat den Speicherwechsel gesehen – kein zweiter Hinweis danach.
    if (ref.mounted) state = state.copyWith(offer: rest, storageChanged: rest.isEmpty ? false : null);
  }

  /// Grundrezepte anlegen, die es noch nicht gibt – auch nicht in einer anderen Sprache:
  /// [uebersetzungen] sind dieselben Grundrezepte in den anderen Sprachen (gleiche Basis-ID, siehe
  /// [grundrezeptBasisId]); gibt es eins davon schon, kommt es nicht doppelt. Entscheidend ist der Titel (de oder en):
  /// übernommene Rezepte bekommen eine neue ID – ein umbenanntes Grundrezept kommt also erneut dazu.
  /// Liefert, wie viele dazukamen.
  Future<int> grundrezepteHinzufuegen(
    List<RezeptDatei> dateien, {
    Iterable<RezeptDatei> uebersetzungen = const [],
  }) async {
    await sync();
    if (state.offline) {
      throw const BridgeException(BridgeErrorKind.unreachable);
    }
    final titelJeId = <String, Set<String>>{};
    for (final d in [...dateien, ...uebersetzungen]) {
      titelJeId
          .putIfAbsent(grundrezeptBasisId(d.recipe.id), () => {})
          .add(d.recipe.title);
    }
    var n = 0;
    for (final d in dateien) {
      final basis = grundrezeptBasisId(d.recipe.id);
      final vorhanden = state.recipes.values;
      if (vorhanden.any((r) => grundrezeptBasisId(r.id) == basis)) continue;
      final titel = vorhanden.map((r) => r.title);
      if (titelJeId[basis]!.any((t) => titelVorhanden(t, titel))) continue;
      await uebernehmen(d);
      n++;
    }
    return n;
  }

  /// Löschen mit `If-Match`; [RecipeConflict], wenn es inzwischen geändert wurde.
  Future<RecipeWriteResult> delete(Recipe recipe) async {
    RecipeWriteResult result;
    try {
      result = await _api.deleteRecipe(recipe.id, rev: recipe.rev);
    } on BridgeException catch (e) {
      if (e.statusCode != 404) rethrow;
      result = RecipeWritten(rev: recipe.rev); // war schon weg
    }
    if (result is RecipeWritten && ref.mounted) {
      _saved.remove(recipe.id);
      state = state.copyWith(recipes: {...state.recipes}..remove(recipe.id));
      unawaited(sync());
    }
    return result;
  }
}

/// ID eines Grundrezepts ohne Sprache: `grundrezept-en-baiser` → `grundrezept-baiser`.
String grundrezeptBasisId(String id) =>
    id.replaceFirst('grundrezept-en-', 'grundrezept-');

/// Ein Rezept aus der Bibliothek, `null` wenn es (nicht mehr) da ist.
final recipeProvider = Provider.family<Recipe?, String>(
  (ref, id) => ref.watch(recipeLibraryProvider.select((s) => s.recipes[id])),
);

/// Foto zu einem SHA-256: erst aus dem Zwischenspeicher, sonst von der Brücke.
final recipePhotoProvider = FutureProvider.family<Uint8List?, String>((
  ref,
  sha256,
) async {
  final store = ref.watch(recipeStoreProvider);
  final cached = await store.loadMedia(sha256);
  if (cached != null) return cached;
  try {
    final bytes = await ref.watch(bridgeApiProvider).media(sha256);
    await store.saveMedia(sha256, bytes);
    return bytes;
  } on BridgeException {
    return null;
  }
});

// ---------------------------------------------------------------------------
// Helfer

String sha256Hex(Uint8List bytes) => SHA256Digest()
    .process(bytes)
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join();

/// Neue Rezept-ID (UUID v4) – passt zu den Regeln der Brücke (a-z, 0-9, „-“).
String newRecipeId([Random? random]) {
  final rnd = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Text auf höchstens [maxBytes] UTF-8-Bytes kürzen, ohne ein Zeichen zu zerschneiden
/// (Namen und Schrittbezeichnungen haben auf der Brücke feste Puffer).
String fitUtf8(String s, int maxBytes) {
  final out = StringBuffer();
  var used = 0;
  for (final r in s.runes) {
    final n = r < 0x80
        ? 1
        : r < 0x800
        ? 2
        : r < 0x10000
        ? 3
        : 4;
    if (used + n > maxBytes) break;
    used += n;
    out.writeCharCode(r);
  }
  return out.toString();
}

/// Menge für [servings] statt [base] Portionen.
double scaleAmount(double amount, int base, int servings) =>
    base <= 0 ? amount : amount * servings / base;

/// Mengenfaktor aus der Adresse (`?faktor=0.7`); `null` bei fehlendem oder unbrauchbarem Wert.
double? faktorAusText(String? s) {
  final f = double.tryParse(s ?? '');
  return f != null && f.isFinite && f > 0 ? f : null;
}

/// „4 Portionen“; ergibt der Faktor keine ganze Zahl, „≈ 3 Portionen“ (mindestens 1).
String portionenText(AppLocalizations l10n, int base, double factor) {
  final genau = (base < 1 ? 1 : base) * factor;
  final n = genau.round() < 1 ? 1 : genau.round();
  final text = l10n.recipeServings(n);
  return (genau - n).abs() < 0.01 ? text : '≈ $text';
}

/// Menge lesbar runden: ab 100 auf 5, ab 10 auf ganze, darunter auf eine Nachkommastelle.
/// `0` = ohne Mengenangabe → leer.
/// Dezimalzeichen nach [sprache] (`de`: Komma).
String formatAmount(double v, [String sprache = 'de']) {
  if (v <= 0) return '';
  final rounded = v >= 100
      ? (v / 5).round() * 5.0
      : v >= 10
      ? v.roundToDouble()
      : (v * 10).round() / 10;
  return NumberFormat('0.#', sprache).format(rounded);
}

/// Einheit zum Anzeigen: Gespeichert wird immer das deutsche Kürzel aus [recipeUnits]
/// (EL, TL, Prise …), angezeigt in der Sprache der App (Englisch: tbsp, tsp, pinch …).
String einheitText(AppLocalizations t, String unit) {
  return switch (unit.trim()) {
    'EL' => t.unitEL,
    'TL' => t.unitTL,
    'Prise' => t.unitPrise,
    'Msp.' => t.unitMsp,
    'Pck.' => t.unitPck,
    'Stück' => t.unitStueck,
    _ => unit,
  };
}

/// Zutat als Zeile: „750 g Mehl“, „Prise Salz“ (Prise auch ohne Menge, „g“ ohne Menge nicht).
String ingredientText(AppLocalizations l10n, Ingredient i, double factor) {
  final amount = formatAmount(i.amount * factor, l10n.localeName);
  final measure = i.grams != null || i.isVolume || i.unit.trim() == 'g';
  return [
    if (amount.isNotEmpty) amount,
    if (i.unit.isNotEmpty &&
        (amount.isNotEmpty || !measure) &&
        // Englisch zählt ohne Einheit: „2 eggs“ statt „2 pc eggs“.
        !(i.unit.trim() == 'Stück' && l10n.localeName != 'de'))
      einheitText(l10n, i.unit),
    i.name,
  ].join(' ');
}

/// Kurztext fürs Abwiegen: „500 g Mehl“, bei Flüssigkeiten „500 ml Milch (≈ 515 g)“.
String weighText(AppLocalizations l10n, Ingredient i) {
  final g = i.grams;
  final base = ingredientText(l10n, i, 1);
  return g != null && i.isVolume
      ? '$base (≈ ${formatAmount(g, l10n.localeName)} g)'
      : base;
}

/// Ergebnis von [RecipeLibrary.uebernehmeAlle].
class UebernahmeErgebnis {
  const UebernahmeErgebnis({
    required this.angelegt,
    required this.vorhanden,
    required this.ohneFoto,
    required this.rest,
    this.abgelehnt = 0,
  });

  final int angelegt;

  /// Gab es auf der Box schon (gleiche ID) – übersprungen.
  final int vorhanden;

  /// Ohne Foto übernommen (Foto lag auf dem Handy nicht vor).
  final int ohneFoto;

  /// Von der Box abgelehnt (z. B. ungültig oder zu groß) – ausgelassen.
  final int abgelehnt;

  /// Nicht mehr übernommen (Box nicht erreichbar oder voll) – bleibt angeboten.
  final List<Recipe> rest;
}
