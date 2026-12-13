// bf-002: Hinweise oben in der Rezeptliste (AC2, AC3, AC9) – Text, Knöpfe, schmales Handy.
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/recipe_store.dart';
import 'package:ruehrlink/features/rezepte/speicher_hinweise.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

Recipe _r(String id) => Recipe(id: id, rev: 1, updated: DateTime.utc(2026), title: id, servings: 1, steps: const []);

class _Api extends FakeBridgeApi {
  _Api(this.lib) : super(latency: Duration.zero);
  final String lib;

  @override
  Future<RecipeChanges> recipeChanges(int since) async => RecipeChanges(rev: 0, lib: lib);
}

Future<void> _zeige(WidgetTester tester, {CachedLibrary? kopie, String lib = 'b', StorageInfo? speicher}) async {
  tester.view
    ..physicalSize = const Size(360, 780)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = MemoryRecipeStore();
  if (kopie != null) store.libraries['demo'] = kopie;
  final api = _Api(lib);
  addTearDown(api.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        bridgeApiProvider.overrideWithValue(api),
        recipeStoreProvider.overrideWithValue(store),
        bridgeInfoProvider.overrideWith(
          (ref) async => BridgeInfo(id: 'rl', name: 'Rührlink', fw: '0.7.0', api: 2, storage: speicher),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: SingleChildScrollView(child: SpeicherHinweise())),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('AC3: leerer neuer Speicher → Angebot mit Zahl und Knöpfen', (tester) async {
    await _zeige(tester, kopie: CachedLibrary(rev: 3, lib: 'a', recipes: [_r('x'), _r('y')]));
    expect(find.text('2 Rezepte vom bisherigen Speicher übernehmen?'), findsOneWidget);
    expect(find.text('Übernehmen'), findsOneWidget);
    expect(find.text('Verwerfen'), findsOneWidget);
    await tester.tap(find.text('Verwerfen'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('übernehmen?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AC2: Speicher gewechselt (neuer nicht leer) → Hinweis, wegtippbar', (tester) async {
    await _zeige(tester, kopie: CachedLibrary(rev: 3, lib: 'a', recipes: const []));
    expect(find.text('Speicher gewechselt'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(find.text('Speicher gewechselt'), findsNothing);
  });

  testWidgets('AC9: Karte fehlt / nicht lesbar → Hinweis, wegtippbar', (tester) async {
    await _zeige(
      tester,
      lib: 'a',
      kopie: CachedLibrary(rev: 0, lib: 'a', recipes: const []),
      speicher: const StorageInfo(backend: 'flash', totalKB: 1868, freeKB: 1800, lib: 'a', sd: 'missing'),
    );
    expect(find.text('SD-Karte nicht gefunden'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(find.text('SD-Karte nicht gefunden'), findsNothing);
  });

  testWidgets('AC9: Karte nicht lesbar', (tester) async {
    await _zeige(
      tester,
      lib: 'a',
      kopie: CachedLibrary(rev: 0, lib: 'a', recipes: const []),
      speicher: const StorageInfo(backend: 'flash', totalKB: 1868, freeKB: 1800, lib: 'a', sd: 'unreadable'),
    );
    expect(find.text('SD-Karte nicht lesbar'), findsOneWidget);
    expect(find.textContaining('nicht verändert'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('alles normal → nichts', (tester) async {
    await _zeige(
      tester,
      lib: 'a',
      kopie: CachedLibrary(rev: 0, lib: 'a', recipes: const []),
      speicher: const StorageInfo(backend: 'sd', totalKB: 1000, freeKB: 900, lib: 'a', sd: 'ok'),
    );
    expect(find.byType(Card), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('bf-019: Karte gezogen (neue Kennung + missing) → nur Karten-Hinweis, kein „Speicher gewechselt“', (
    tester,
  ) async {
    await _zeige(
      tester,
      lib: 'b',
      kopie: CachedLibrary(rev: 3, lib: 'a', recipes: const []),
      speicher: const StorageInfo(backend: 'flash', totalKB: 1868, freeKB: 1800, lib: 'b', sd: 'missing'),
    );
    expect(find.text('SD-Karte nicht gefunden'), findsOneWidget);
    expect(find.text('Speicher gewechselt'), findsNothing);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(find.text('SD-Karte nicht gefunden'), findsNothing);
    expect(find.text('Speicher gewechselt'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bf-019: Karte unlesbar (neue Kennung + unreadable) → nur Karten-Hinweis, kein „Speicher gewechselt“', (
    tester,
  ) async {
    await _zeige(
      tester,
      lib: 'b',
      kopie: CachedLibrary(rev: 3, lib: 'a', recipes: const []),
      speicher: const StorageInfo(backend: 'flash', totalKB: 1868, freeKB: 1800, lib: 'b', sd: 'unreadable'),
    );
    expect(find.text('SD-Karte nicht lesbar'), findsOneWidget);
    expect(find.text('Speicher gewechselt'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
