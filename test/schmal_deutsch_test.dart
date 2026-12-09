// Schmales deutsches Handy (360 dp): Programm-Kacheln und Hauptseiten ohne Überlauf.
// Deutsche Texte sind länger als englische (englisch_test.dart prüft dasselbe auf Englisch).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/kochen/schnellprogramme.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _de = lookupAppLocalizations(const Locale('de'));

Future<void> _start(WidgetTester tester, Size size) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'setupDone': true});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
      child: const RuehrlinkApp(),
    ),
  );
  // Simulierte Brücke antwortet nach 250 ms; ihr Takt läuft weiter, daher kein pumpAndSettle.
  await _frames(tester, 20);
}

Future<void> _frames(WidgetTester tester, [int n = 5]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _ende(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

/// Seite bis ganz unten scrollen und dabei jeden Zwischenstand bauen (Überlauf meldet sich als
/// Exception).
Future<void> _durchscrollen(WidgetTester tester) async {
  final scrollables = find.byType(Scrollable);
  if (scrollables.evaluate().isEmpty) return;
  for (var i = 0; i < 15; i++) {
    await tester.drag(scrollables.first, const Offset(0, -300));
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
  }
}

/// Jede Programm-Kachel einmal ins Bild holen – dabei darf nichts überlaufen.
Future<void> _alleProgrammKacheln(WidgetTester tester) async {
  final namen = quickPrograms(FakeBridgeApi.demoCaps, _de).map((p) => p.name);
  expect(namen, isNotEmpty);
  await tester.scrollUntilVisible(
    find.text(_de.qpHint),
    150,
    scrollable: find.byType(Scrollable).first,
  );
  for (final name in namen) {
    final kachel = find.text(name);
    await tester.scrollUntilVisible(
      kachel.first,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await _frames(tester, 2);
    expect(kachel, findsWidgets, reason: name);
    expect(tester.takeException(), isNull, reason: name);
  }
}

void main() {
  testWidgets('Schmales Handy (360 dp), Deutsch: Programm-Kacheln ohne Überlauf', (
    tester,
  ) async {
    await _start(tester, const Size(360, 780));
    expect(find.text('Kochen'), findsWidgets);
    await _alleProgrammKacheln(tester);
    await _ende(tester);
  });

  testWidgets('Schmales Handy (360 dp), Deutsch: Hauptseiten ohne Überlauf', (
    tester,
  ) async {
    await _start(tester, const Size(360, 780));
    for (final tab in ['Kochen', 'Rezepte', 'Maschine', 'Mehr']) {
      await tester.tap(find.text(tab).last);
      await _frames(tester, 10);
      expect(tester.takeException(), isNull, reason: tab);
      await _durchscrollen(tester);
    }
    await _ende(tester);
  });

  testWidgets('Schmales Handy (360 dp), Deutsch, große Schrift: Programm-Kacheln ohne Überlauf', (
    tester,
  ) async {
    await _start(tester, const Size(360, 780));
    await tester.tap(find.text('Mehr').last);
    await _frames(tester, 10);
    final gross = find.text(_de.textSizeLarge);
    await tester.scrollUntilVisible(
      gross,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(gross);
    await _frames(tester, 5);
    await tester.tap(find.text('Kochen').last);
    await _frames(tester, 10);
    expect(tester.takeException(), isNull);
    await _alleProgrammKacheln(tester);
    await _ende(tester);
  });
}
