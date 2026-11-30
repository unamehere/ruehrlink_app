// Die App auf einem englischen Handy gegen die simulierte Brücke: Assistent, Grundrezepte,
// schmales Handy (360 dp) ohne Überlauf auf den Hauptseiten.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sprache_hilfe.dart';

Future<void> _start(WidgetTester tester, Size size) async {
  handyAufSprache(tester, const Locale('en', 'US'));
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

/// Kachel sichtbar machen (Listen bauen Kacheln erst beim Scrollen) und antippen.
Future<void> _tap(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  await Scrollable.ensureVisible(tester.element(f), alignment: 0.5);
  await tester.pump();
  await tester.tap(f);
  await _frames(tester);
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

void main() {
  testWidgets('Assistent führt auf Englisch durch Fragen und Ergebnis', (
    tester,
  ) async {
    await _start(tester, const Size(390, 844));
    await _tap(tester, find.text('Bread & yeast dough'));

    expect(find.text('Which flour are you using?'), findsOneWidget);
    await _tap(tester, find.text('Spelt 630'));
    expect(find.text('How much flour?'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Next'));
      await _frames(tester);
    }
    expect(find.text('Ingredients'), findsOneWidget);
    expect(find.text('Knead again'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.textContaining('Weiter'), findsNothing);
    await _ende(tester);
  });

  testWidgets('„Add basic recipes“ legt die englische Fassung an', (
    tester,
  ) async {
    await _start(tester, const Size(390, 844));
    await tester.tap(find.text('Recipes'));
    await _frames(tester, 10);
    await tester.tap(find.byTooltip('Show menu'));
    await _frames(tester);
    await tester.tap(find.text('Add basic recipes'));
    // Die Rezept-Dateien kommen echt asynchron aus den Assets, die Brücke speichert eins nach dem
    // anderen.
    final meldung = find.textContaining('basic recipes added');
    for (var i = 0; i < 200 && meldung.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await _frames(tester, 2);
    }

    // Die Demo hat schon „Baiser“ (deutsch) – die englische „Meringue“ kommt trotzdem dazu.
    expect(meldung, findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Whipped cream');
    await _frames(tester);
    expect(find.text('Whipped cream'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'Schlagsahne');
    await _frames(tester);
    expect(find.text('No recipe matches your search.'), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('Schmales Handy (360 dp): Hauptseiten ohne Überlauf', (
    tester,
  ) async {
    await _start(tester, const Size(360, 780));
    for (final tab in ['Cook', 'Recipes', 'Machine', 'More']) {
      await tester.tap(find.text(tab).last);
      await _frames(tester, 10);
      expect(tester.takeException(), isNull, reason: tab);
      await _durchscrollen(tester);
    }
    // Mehr: Sprache und Schriftgröße passen nebeneinander
    expect(find.text('Automatic'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('Schmales Handy (360 dp), große Schrift: Mehr ohne Überlauf', (
    tester,
  ) async {
    await _start(tester, const Size(360, 780));
    await tester.tap(find.text('More').last);
    await _frames(tester, 10);
    await _tap(tester, find.text('Large'));
    await _frames(tester, 5);
    await _durchscrollen(tester);
    await _ende(tester);
  });
}
