// bf-002: Rezeptbibliothek nach einem Speicherwechsel (Karte getauscht, herausgezogen, aus anderer Box).
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/recipe_store.dart';
import 'package:ruehrlink/features/rezepte/recipe_library.dart';
import 'package:ruehrlink/l10n/sprache.dart';
import 'package:shared_preferences/shared_preferences.dart';

Recipe _r(String id, {int rev = 1, String? photo, String? schrittFoto}) => Recipe(
  id: id,
  rev: rev,
  updated: DateTime.utc(2026, 11, 30),
  title: 'Rezept $id',
  servings: 2,
  photo: photo,
  steps: [RecipeStep(text: 'Rühren', photo: schrittFoto)],
);

/// Box, deren Speicher sich tauschen lässt: [karte] ersetzt die Rezepte, [lib] die Kennung.
class _KartenApi extends FakeBridgeApi {
  _KartenApi() : super(latency: Duration.zero);

  String? lib = 'a' * 32;
  Map<String, Recipe> karte = {};
  int rev = 0;
  final puts = <Recipe>[];
  final abfragen = <int>[];

  /// Ab diesem PUT „nicht erreichbar“ (null = nie).
  int? ausfallAb;

  /// Diese IDs lehnt die Box ab (400).
  final abgelehnteIds = <String>{};

  /// Token ungültig: jedes Speichern → 401.
  bool unauthorized = false;

  int infoCalls = 0;
  StorageInfo storage = const StorageInfo(
    backend: 'sd',
    totalKB: 30000000,
    freeKB: 29000000,
    lib: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    sd: 'ok',
  );
  final _ctrl = StreamController<BridgeEvent>.broadcast();

  @override
  Future<BridgeInfo> info() async {
    infoCalls++;
    return BridgeInfo(
      id: 'DEMO',
      name: 'Rührlink (Demo)',
      fw: '0.7.0',
      api: 2,
      storage: storage,
    );
  }

  @override
  Stream<BridgeEvent> events() => _ctrl.stream;

  /// Simuliert das Wiederverbinden nach einem Neustart der Box.
  void verbindeNeu() => _ctrl.add(const ConnectionEvent(online: true));

  @override
  void close() {
    unawaited(_ctrl.close());
    super.close();
  }

  @override
  Future<RecipeChanges> recipeChanges(int since) async {
    abfragen.add(since);
    return RecipeChanges(
      rev: rev,
      lib: lib,
      changed: [for (final r in karte.values) if (r.rev > since) r],
    );
  }

  @override
  Future<RecipeWriteResult> putRecipe(Recipe recipe) async {
    if (ausfallAb != null && puts.length >= ausfallAb!) {
      throw const BridgeException(BridgeErrorKind.unreachable);
    }
    if (unauthorized) throw const BridgeException(BridgeErrorKind.unauthorized, 401);
    if (abgelehnteIds.contains(recipe.id)) {
      throw const BridgeException(BridgeErrorKind.rejected, 400, 'id');
    }
    puts.add(recipe);
    final live = karte[recipe.id]?.rev ?? 0;
    if (recipe.rev != live) return RecipeConflict(currentRev: live, deleted: false);
    karte[recipe.id] = recipe.copyWith(rev: ++rev);
    return RecipeWritten(rev: rev);
  }

  /// Andere Karte einstecken (Box startet neu).
  void tausche({required String neueLib, Map<String, Recipe> rezepte = const {}, required int neueRev}) {
    lib = neueLib;
    karte = {...rezepte};
    rev = neueRev;
  }
}

void main() {
  late _KartenApi api;
  late MemoryRecipeStore store;

  Future<ProviderContainer> starte() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        bridgeApiProvider.overrideWithValue(api),
        recipeStoreProvider.overrideWithValue(store),
        // Reiner Logiktest ohne Widget-Bindung: Sprache fest, sonst hinge der Demo-Schlüssel vom System ab.
        appSpracheProvider.overrideWithValue('de'),
      ],
    );
    addTearDown(c.dispose);
    c.listen(recipeLibraryProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero); // _start (Kopie laden) abwarten
    await c.read(recipeLibraryProvider.notifier).sync();
    return c;
  }

  setUp(() {
    api = _KartenApi();
    store = MemoryRecipeStore();
  });
  tearDown(() => api.close());

  test('AC1/AC2: andere Karte mit höherer Revision → genau deren Rezepte, Hinweis', () async {
    store.libraries['demo'] = CachedLibrary(rev: 30, lib: 'a' * 32, recipes: [_r('x', rev: 10), _r('y', rev: 30)]);
    api.tausche(neueLib: 'b' * 32, neueRev: 50, rezepte: {'z': _r('z', rev: 3), 'w': _r('w', rev: 50)});
    final c = await starte();
    final lib = c.read(recipeLibraryProvider);
    expect(lib.recipes.keys.toSet(), {'z', 'w'}, reason: 'keine Mischung mit x/y, z (rev 3 < 30) nicht verloren');
    expect(api.abfragen, contains(0));
    expect(lib.storageChanged, isTrue);
    expect(lib.offer, isEmpty, reason: 'neuer Speicher nicht leer → kein Angebot');
    c.read(recipeLibraryProvider.notifier).storageChangeSeen();
    expect(c.read(recipeLibraryProvider).storageChanged, isFalse);
  });

  test('erste Kennung (Kopie von vor 0.7) wird still übernommen', () async {
    store.libraries['demo'] = CachedLibrary(rev: 2, recipes: [_r('x', rev: 2)]);
    api.tausche(neueLib: 'a' * 32, neueRev: 2, rezepte: {'x': _r('x', rev: 2)});
    final c = await starte();
    final lib = c.read(recipeLibraryProvider);
    expect((lib.storageChanged, lib.lib), (false, 'a' * 32));
    expect(lib.recipes.keys, ['x']);
  });

  test('AC8: Box ohne Kennung (≤ 0.6) → wie bisher', () async {
    store.libraries['demo'] = CachedLibrary(rev: 5, recipes: [_r('x', rev: 5)]);
    api
      ..lib = null
      ..karte = {'x': _r('x', rev: 5), 'n': _r('n', rev: 6)}
      ..rev = 6;
    final c = await starte();
    final lib = c.read(recipeLibraryProvider);
    expect(lib.recipes.keys.toSet(), {'x', 'n'});
    expect(api.abfragen.first, 5);
    expect(api.abfragen, isNot(contains(0)), reason: 'kein Neuladen ohne Kennung');
    expect(lib.storageChanged, isFalse);
  });

  test('AC3/AC7: leere neue Karte → Angebot statt Verlust, überlebt Neustart', () async {
    store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x', rev: 3), _r('y', rev: 7)]);
    api.tausche(neueLib: 'c' * 32, neueRev: 0);
    var c = await starte();
    expect(c.read(recipeLibraryProvider).recipes, isEmpty);
    expect(c.read(recipeLibraryProvider).offer.map((r) => r.id).toSet(), {'x', 'y'});
    c.dispose();
    c = await starte(); // App neu gestartet
    expect(c.read(recipeLibraryProvider).offer, hasLength(2));
  });

  test('AC4/AC5: Übernahme mit gleicher ID, nur anlegen, Fotos; fehlendes Foto gezählt', () async {
    final foto = Uint8List.fromList([1, 2, 3]);
    final sha = sha256Hex(foto);
    store.media[sha] = foto;
    store.libraries['demo'] = CachedLibrary(
      rev: 7,
      lib: 'a' * 32,
      recipes: [_r('x', rev: 3, photo: sha), _r('y', rev: 7, schrittFoto: 'f' * 64), _r('v', rev: 5)],
    );
    api.tausche(neueLib: 'c' * 32, neueRev: 0);
    final c = await starte();
    api.karte['v'] = _r('v', rev: 1); // gibt es inzwischen schon auf der Box
    api.rev = 1;
    final n = c.read(recipeLibraryProvider.notifier);
    final e = await n.uebernehmeAlle(c.read(recipeLibraryProvider).offer, ausAngebot: true);
    expect((e.angelegt, e.vorhanden, e.ohneFoto), (2, 1, 1));
    expect(e.rest, isEmpty);
    expect(api.puts.every((r) => r.rev == 0), isTrue, reason: 'If-Match 0 = nur anlegen');
    expect(api.karte['x']!.photo, sha);
    expect(api.karte['y']!.steps.first.photo, isNull);
    expect(api.karte['v']!.title, 'Rezept v');
    expect(c.read(recipeLibraryProvider).offer, isEmpty);
    expect(store.libraries[offerKey('demo')], isNull);
  });

  test('AC6: Abbruch → Zahl angelegt, Rest bleibt angeboten', () async {
    store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x'), _r('y'), _r('z')]);
    api.tausche(neueLib: 'c' * 32, neueRev: 0);
    final c = await starte();
    api.ausfallAb = 1;
    final e = await c.read(recipeLibraryProvider.notifier).uebernehmeAlle(
      c.read(recipeLibraryProvider).offer,
      ausAngebot: true,
    );
    expect((e.angelegt, e.rest.length), (1, 2));
    expect(c.read(recipeLibraryProvider).offer, hasLength(2));
    expect(store.libraries[offerKey('demo')]!.recipes, hasLength(2));
  });

  test('Angebot verwerfen löscht es', () async {
    store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x')]);
    api.tausche(neueLib: 'c' * 32, neueRev: 0);
    final c = await starte();
    await c.read(recipeLibraryProvider.notifier).angebotVerwerfen();
    expect(c.read(recipeLibraryProvider).offer, isEmpty);
    expect(store.libraries[offerKey('demo')], isNull);
  });

  group('Review', () {
    test('Kopie behält die Kennung auch nach Speichern und Abbruch', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x'), _r('y')]);
      api.tausche(neueLib: 'c' * 32, neueRev: 0);
      final c = await starte();
      api.ausfallAb = 1;
      await c.read(recipeLibraryProvider.notifier).uebernehmeAlle(c.read(recipeLibraryProvider).offer, ausAngebot: true);
      await Future<void>.delayed(Duration.zero);
      expect(store.libraries['demo']!.lib, 'c' * 32);
    });

    test('zweiter Wechsel führt Angebote zusammen statt zu ersetzen', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x'), _r('y')]);
      api.tausche(neueLib: 'b' * 32, neueRev: 0);
      final c = await starte();
      await c.read(recipeLibraryProvider.notifier).save(_r('neu', rev: 0));
      await c.read(recipeLibraryProvider.notifier).sync(); // Abgleich aus save() fertig laufen lassen
      api.tausche(neueLib: 'c' * 32, neueRev: 0);
      // sync() kehrt zurück, wenn ein schon laufender Abgleich fertig ist; der nachgeschobene läuft danach.
      for (var i = 0; i < 3; i++) {
        await c.read(recipeLibraryProvider.notifier).sync();
      }
      expect(c.read(recipeLibraryProvider).offer.map((r) => r.id).toSet(), {'x', 'y', 'neu'});
    });

    test('alte Karte zurück → Angebot erledigt sich', () async {
      final alte = {'x': _r('x', rev: 3), 'y': _r('y', rev: 7)};
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: alte.values.toList());
      api.tausche(neueLib: 'b' * 32, neueRev: 0);
      final c = await starte();
      expect(c.read(recipeLibraryProvider).offer, hasLength(2));
      api.tausche(neueLib: 'a' * 32, neueRev: 7, rezepte: alte);
      await c.read(recipeLibraryProvider.notifier).sync();
      expect(c.read(recipeLibraryProvider).offer, isEmpty);
      expect(store.libraries[offerKey('demo')], isNull);
    });

    test('abgelehntes Rezept (4xx) wird ausgelassen, der Rest kommt trotzdem', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x'), _r('kaputt'), _r('z')]);
      api.tausche(neueLib: 'c' * 32, neueRev: 0);
      final c = await starte();
      api.abgelehnteIds.add('kaputt');
      final e = await c.read(recipeLibraryProvider.notifier).uebernehmeAlle(
        c.read(recipeLibraryProvider).offer,
        ausAngebot: true,
      );
      expect((e.angelegt, e.abgelehnt, e.rest.length), (2, 1, 0));
    });

    test('Token ungültig (401) → Abbruch, Angebot bleibt vollständig', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x'), _r('y')]);
      api.tausche(neueLib: 'c' * 32, neueRev: 0);
      final c = await starte();
      api.unauthorized = true;
      final e = await c.read(recipeLibraryProvider.notifier).uebernehmeAlle(
        c.read(recipeLibraryProvider).offer,
        ausAngebot: true,
      );
      expect((e.angelegt, e.abgelehnt, e.rest.length), (0, 0, 2));
      expect(store.libraries[offerKey('demo')]!.recipes, hasLength(2));
    });

    test('Kopie vergessen: späterer Abgleich legt sie nicht wieder an', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x')]);
      final c = await starte();
      await c.read(recipeLibraryProvider.notifier).kopieVergessen(angebot: false);
      await c.read(recipeLibraryProvider.notifier).sync();
      expect(store.libraries['demo'], isNull);
    });

    test('nach Verwerfen kein zweiter Hinweis „Speicher gewechselt“', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x')]);
      api.tausche(neueLib: 'c' * 32, neueRev: 0);
      final c = await starte();
      expect(c.read(recipeLibraryProvider).storageChanged, isTrue);
      await c.read(recipeLibraryProvider.notifier).angebotVerwerfen();
      expect(c.read(recipeLibraryProvider).storageChanged, isFalse);
    });

    test('Kopie vergessen (nach „Alles löschen“) → kein Angebot nach Neustart', () async {
      store.libraries['demo'] = CachedLibrary(rev: 7, lib: 'a' * 32, recipes: [_r('x')]);
      final c = await starte();
      await c.read(recipeLibraryProvider.notifier).kopieVergessen();
      c.dispose();
      api.tausche(neueLib: 'd' * 32, neueRev: 0);
      final c2 = await starte();
      expect(c2.read(recipeLibraryProvider).offer, isEmpty);
    });

    test('bf-019: Abgleich mit neuer Kennung holt Box-Info sofort neu', () async {
      store.libraries['demo'] = CachedLibrary(rev: 5, lib: 'a' * 32, recipes: [_r('x', rev: 5)]);
      api.tausche(neueLib: 'a' * 32, neueRev: 5, rezepte: {'x': _r('x', rev: 5)});
      final c = await starte();
      c.listen(bridgeInfoProvider, (_, _) {});
      final vorher = await c.read(bridgeInfoProvider.future);
      expect((vorher.storage?.backend, vorher.storage?.sd, api.infoCalls), ('sd', 'ok', 1));

      // Karte gezogen, Box läuft auf internem Speicher mit neuer Kennung.
      api
        ..tausche(neueLib: 'b' * 32, neueRev: 1, rezepte: {'y': _r('y', rev: 1)})
        ..storage = StorageInfo(backend: 'flash', totalKB: 1868, freeKB: 1800, lib: 'b' * 32, sd: 'missing');
      await c.read(recipeLibraryProvider.notifier).sync();
      final nachher = await c.read(bridgeInfoProvider.future);
      expect(api.infoCalls, greaterThanOrEqualTo(2));
      expect((nachher.storage?.backend, nachher.storage?.sd), ('flash', 'missing'));
    });

    test('bf-019: Wiederverbinden nach Box-Neustart holt Box-Info und Rezepte neu', () async {
      store.libraries['demo'] = CachedLibrary(rev: 5, lib: 'a' * 32, recipes: [_r('x', rev: 5)]);
      api.tausche(neueLib: 'a' * 32, neueRev: 5, rezepte: {'x': _r('x', rev: 5)});
      final c = await starte();
      c.listen(bridgeInfoProvider, (_, _) {});
      await c.read(bridgeInfoProvider.future);
      final callsVorher = api.infoCalls;

      api
        ..tausche(neueLib: 'b' * 32, neueRev: 1, rezepte: {'y': _r('y', rev: 1)})
        ..storage = StorageInfo(backend: 'flash', totalKB: 1868, freeKB: 1800, lib: 'b' * 32, sd: 'missing')
        ..verbindeNeu();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final nachher = await c.read(bridgeInfoProvider.future);
      expect(api.infoCalls, greaterThan(callsVorher));
      expect((nachher.storage?.backend, nachher.storage?.sd), ('flash', 'missing'));
      expect(c.read(recipeLibraryProvider).recipes.keys, ['y']);
    });
  });
}
