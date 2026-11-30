// bf-002 (AC10–AC12): ganze Bibliothek sichern und einspielen.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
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
import 'package:ruehrlink/features/mehr/sicherung_page.dart';
import 'package:ruehrlink/features/rezepte/bibliothek_sicherung.dart';
import 'package:ruehrlink/features/rezepte/recipe_library.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:ruehrlink/ui/widgets/big_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Gültiges Mini-WebP (RIFF…WEBP), damit die Prüfung des Rezept-Lesers es annimmt.
final _webp = Uint8List.fromList([...ascii.encode('RIFF'), 4, 0, 0, 0, ...ascii.encode('WEBP')]);
final _sha = sha256Hex(_webp);

Recipe _r(String id, {String? photo}) => Recipe(
  id: id,
  rev: 3,
  updated: DateTime.utc(2026, 11, 30),
  title: 'Rezept $id',
  servings: 2,
  photo: photo,
  steps: const [RecipeStep(text: 'Rühren')],
);

void main() {
  group('Datei', () {
    test('AC10: Sicherung enthält Manifest und je Rezept eine .rlrezept mit Foto', () async {
      final s = await erzeugeSicherung([_r('a', photo: _sha), _r('b', photo: 'f' * 64)], (sha) async {
        return sha == _sha ? _webp : null;
      });
      expect((s.rezepte, s.fehlendeFotos), (2, 1));
      final zip = ZipDecoder().decodeBytes(s.bytes);
      expect(zip.findFile('manifest.json'), isNotNull);
      expect(zip.findFile('rezepte/a.rlrezept'), isNotNull);
      final gelesen = leseSicherung(s.bytes);
      expect(gelesen.rezepte.map((r) => r.id).toSet(), {'a', 'b'});
      expect(gelesen.fotos.keys, [_sha]);
    });

    test('AC11: Vorschau zählt neu/vorhanden nach ID', () async {
      final s = leseSicherung((await erzeugeSicherung([_r('a'), _r('b'), _r('c')], (_) async => null)).bytes);
      expect(s.vergleiche(['b', 'x']), (2, 1));
    });

    test('AC12: kaputte oder fremde Dateien → Fehler', () async {
      expect(() => leseSicherung(Uint8List(0)), throwsA(isA<SicherungException>()));
      expect(() => leseSicherung(Uint8List.fromList(utf8.encode('kein zip'))), throwsA(isA<SicherungException>()));
      final fremd = ZipEncoder().encodeBytes(Archive()..add(ArchiveFile.bytes('bild.jpg', [1, 2, 3])));
      expect(() => leseSicherung(fremd), throwsA(isA<SicherungException>()));
      final leer = ZipEncoder().encodeBytes(
        Archive()..add(ArchiveFile.bytes('manifest.json', utf8.encode('{"format":"rlbackup"}'))),
      );
      expect(
        () => leseSicherung(leer),
        throwsA(isA<SicherungException>().having((e) => e.fehler, 'fehler', SicherungFehler.keineRezepte)),
      );
    });

    test('Review: zu viele Einträge oder ungültige IDs', () async {
      final viele = Archive()..add(ArchiveFile.bytes('manifest.json', utf8.encode('{"format":"rlbackup"}')));
      for (var i = 0; i < 3001; i++) {
        viele.add(ArchiveFile.bytes('x$i', [0]));
      }
      expect(() => leseSicherung(ZipEncoder().encodeBytes(viele)), throwsA(isA<SicherungException>()));
      final s = await erzeugeSicherung([_r('gut'), _r('Böse ID')], (_) async => null);
      final g = leseSicherung(s.bytes);
      expect(g.rezepte.map((r) => r.id), ['gut']);
      expect(g.uebersprungen, 1);
    });

    test('Dateiname', () {
      expect(sicherungDateiName(DateTime(2026, 11, 3)), 'Rührlink-Rezepte-2026-11-03.rlbackup');
    });
  });

  group('Seite', () {
    // Fake-Box und Bibliothek laufen über echte Futures (Duration.zero) – Zeit vorrücken lassen.
    Future<void> warte(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    late FakeBridgeApi api;
    String? geteilt;
    Uint8List? gewaehlt;

    Future<void> zeige(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      api = FakeBridgeApi(latency: Duration.zero);
      addTearDown(api.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStorageProvider.overrideWithValue(AppStorage(prefs)),
            bridgeApiProvider.overrideWithValue(api),
            recipeStoreProvider.overrideWithValue(MemoryRecipeStore()),
            sicherungTeilenProvider.overrideWithValue((name, bytes) async => geteilt = name),
            sicherungWaehlenProvider.overrideWithValue(() async => gewaehlt),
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
            home: const SicherungPage(),
          ),
        ),
      );
      await warte(tester);
    }

    testWidgets('AC10: Sichern teilt eine .rlbackup', (tester) async {
      await zeige(tester);
      await tester.tap(find.widgetWithText(BigButton, '4 Rezepte sichern'));
      await warte(tester);
      expect(geteilt, endsWith('.rlbackup'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('AC11: Einspielen zeigt Vorschau und legt nur neue an', (tester) async {
      await zeige(tester);
      final vorhandeneId = (await tester.runAsync(() => api.recipeChanges(0)))!.changed.first.id;
      gewaehlt = await tester.runAsync(
        () async => (await erzeugeSicherung([_r(vorhandeneId), _r('neu-1')], (_) async => null)).bytes,
      );
      await tester.tap(find.text('Sicherung einspielen'));
      await warte(tester);
      expect(find.text('1 neues Rezept wird übernommen.\n1 Rezept ist schon da und bleibt, wie es ist.'), findsOneWidget);
      await tester.tap(find.text('Übernehmen'));
      await warte(tester);
      final danach = (await tester.runAsync(() => api.recipeChanges(0)))!;
      expect(danach.changed.any((r) => r.id == 'neu-1'), isTrue);
      expect(danach.changed.firstWhere((r) => r.id == vorhandeneId).title, isNot('Rezept $vorhandeneId'));
    });

    testWidgets('AC12: kaputte Datei → Meldung, nichts eingespielt', (tester) async {
      await zeige(tester);
      final vorher = (await tester.runAsync(() => api.recipeChanges(0)))!.changed.length;
      gewaehlt = Uint8List.fromList(utf8.encode('Unsinn'));
      await tester.tap(find.text('Sicherung einspielen'));
      await warte(tester);
      expect(find.textContaining('keine lesbare Rührlink-Sicherung'), findsOneWidget);
      expect((await tester.runAsync(() => api.recipeChanges(0)))!.changed.length, vorher);
    });
  });
}
