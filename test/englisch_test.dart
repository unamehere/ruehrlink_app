// Die App auf einem englischen Handy gegen die simulierte Brücke: Assistent, Grundrezepte,
// schmales Handy (360 dp) ohne Überlauf auf den Hauptseiten.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/rezepte/recipe_library.dart';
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
  await Scrollable.ensureVisible(tester.element(f.first), alignment: 0.5);
  await tester.pump();
  await tester.tap(f.first);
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

final _rezept = Recipe(
  id: '7d0c2a8e-0d1b-4c6e-9a51-6d0b1e7f2a10',
  rev: 0,
  updated: DateTime.utc(2026, 11, 30),
  title: 'Herb pancakes',
  servings: 4,
  tags: const ['Quick'],
  steps: const [
    RecipeStep(
      text: 'Put the flour, eggs and herbs into the bowl.',
      tool: Werkzeug.schneebesen,
      ingredients: [
        Ingredient(amount: 2, unit: 'EL', name: 'chopped herbs'),
        Ingredient(amount: 3, unit: 'Stück', name: 'eggs'),
        Ingredient(amount: 250, unit: 'g', name: 'plain flour'),
        Ingredient(amount: 1, unit: 'Prise', name: 'salt'),
        Ingredient(amount: 1, unit: 'Pck.', name: 'baking powder'),
      ],
    ),
    RecipeStep(
      text: 'Mix until smooth, then rest without the motor.',
      machine: StepMachine.settings(
        MachineSettings(temperature: 0, time: 60, speed: 8),
        then: [MachineSettings(temperature: 0, time: 30, speed: 0)],
      ),
    ),
    RecipeStep(text: 'Fry thin pancakes in a hot pan with a little butter.'),
  ],
);

void main() {
  testWidgets('Assistent führt auf Englisch durch Fragen und Ergebnis', (
    tester,
  ) async {
    await _start(tester, const Size(390, 844));
    await _tap(tester, find.text('Bread & yeast dough'));

    expect(find.text('Which flour are you using?'), findsOneWidget);
    await _tap(tester, find.text('Spelt flour (type 630)'));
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

  for (final (kachel, frage) in [
    ('Pizza dough', 'How many pizzas?'),
    ('Bread & yeast dough', 'Which flour are you using?'),
    ('Egg whites', 'How many egg whites?'),
  ]) {
    testWidgets('Schmales Handy (360 dp): Assistent „$kachel“ ohne Überlauf', (
      tester,
    ) async {
      await _start(tester, const Size(360, 780));
      await _tap(tester, find.text(kachel));
      expect(find.text(frage), findsOneWidget);
      for (var i = 0; i < 6 && find.text('Next').evaluate().isNotEmpty; i++) {
        await tester.tap(find.text('Next'));
        await _frames(tester);
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Ingredients'), findsOneWidget);
      await _durchscrollen(tester);
      await _ende(tester);
    });
  }

  testWidgets('Schmales Handy (360 dp): Rezeptseite, Kochmodus und Editor ohne Überlauf; '
      'Einheiten übersetzt, gespeichert als Kürzel', (tester) async {
    await _start(tester, const Size(360, 780));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(RuehrlinkApp)),
    );
    // Die simulierte Brücke antwortet über Timer – speichern und dabei Frames pumpen.
    final speichern = c.read(recipeLibraryProvider.notifier).save(_rezept);
    await _frames(tester, 10);
    expect(await speichern, isA<RecipeWritten>());
    final router = c.read(routerProvider);

    // Rezeptseite
    router.go('/rezepte/${_rezept.id}');
    await _frames(tester, 10);
    expect(find.text('Herb pancakes'), findsWidgets);
    expect(find.text('2 tbsp chopped herbs'), findsWidgets);
    expect(find.text('3 eggs'), findsWidgets);
    expect(find.text('1 pinch salt'), findsWidgets);
    await _durchscrollen(tester);

    // Kochmodus: alle Seiten
    router.go('/rezepte/${_rezept.id}/kochen');
    await _frames(tester, 10);
    for (var i = 0; i < 8; i++) {
      expect(tester.takeException(), isNull);
      await _durchscrollen(tester);
      final weiter = find.text('Next');
      if (weiter.evaluate().isEmpty) break;
      await tester.tap(weiter.last);
      await _frames(tester, 5);
    }
    expect(find.textContaining('Aus'), findsNothing);

    // Editor: Einheit wird übersetzt angezeigt, gespeichert bleibt das Kürzel.
    router.go('/rezepte/${_rezept.id}/bearbeiten');
    await _frames(tester, 10);
    expect(find.text('tbsp'), findsOneWidget);
    expect(find.text('EL'), findsNothing);
    await _durchscrollen(tester);
    final feld = find.text('tbsp');
    await tester.scrollUntilVisible(
      feld,
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(feld);
    await _frames(tester, 5);
    expect(find.text('sachet'), findsWidgets);
    expect(find.text('Pck.'), findsNothing);
    await tester.tap(find.text('tsp').last);
    await _frames(tester, 5);
    await tester.tap(find.text('Save').last);
    for (var i = 0; i < 20; i++) {
      await _frames(tester, 2);
    }
    final gespeichert = c.read(recipeProvider(_rezept.id))!;
    expect(gespeichert.steps.first.ingredients.first.unit, 'TL');
    expect(gespeichert.steps.first.ingredients[1].unit, 'Stück');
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

    // Die Demo hat schon „Meringue“ – sie kommt nicht doppelt.
    expect(find.text('9 basic recipes added.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Meringue');
    await _frames(tester);
    // Suchfeld und genau ein Rezept
    expect(find.text('Meringue'), findsNWidgets(2));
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
    expect(find.text('Automatic'), findsWidgets); // Sprache und Darstellung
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
