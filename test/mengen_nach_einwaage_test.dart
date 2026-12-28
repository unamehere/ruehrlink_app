// Mengen nach Einwaage (feat-022): Milchreis-Assistent mit „Waage zuerst“ und Rezepte nach einer
// vorhandenen Zutat umrechnen.
import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Locale;
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/recipe_store.dart';
import 'package:ruehrlink/features/assistenten/als_rezept.dart';
import 'package:ruehrlink/features/assistenten/assistent.dart';
import 'package:ruehrlink/features/assistenten/katalog.dart';
import 'package:ruehrlink/features/assistenten/rechner.dart';
import 'package:ruehrlink/features/kochen/nachstellen.dart';
import 'package:ruehrlink/features/rezepte/ausgangsmenge.dart';
import 'package:ruehrlink/features/rezepte/recipe_library.dart';
import 'package:ruehrlink/features/waage/scale.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _de = lookupAppLocalizations(const Locale('de'));
const _caps = FakeBridgeApi.demoCaps;

double _g(AssistentPlan p, Zutat z) => p.zutat(z)!.menge;

late StreamController<ScaleReading> _waage;

Future<void> _start(
  WidgetTester tester, {
  Size size = const Size(390, 844),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _waage = StreamController<ScaleReading>.broadcast();
  SharedPreferences.setMockInitialValues({'setupDone': true});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        recipeStoreProvider.overrideWithValue(MemoryRecipeStore()),
        scaleProvider.overrideWith((ref) => _waage.stream),
      ],
      child: const RuehrlinkApp(),
    ),
  );
  await _frames(tester, 20);
}

Future<void> _frames(WidgetTester tester, [int n = 8]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _wiegen(WidgetTester tester, double g) async {
  _waage.add(ScaleReading(net: g, at: DateTime.now()));
  await _frames(tester, 3);
}

/// Waage nach dem Öffnen: erster Wert löst Tara aus, danach meldet sie 0 g.
Future<void> _tariert(WidgetTester tester) async {
  await _wiegen(tester, 500);
  await _frames(tester);
  await _wiegen(tester, 0);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    // größte sichtbare Scrollfläche (nicht Seitenleiste oder Filterzeile)
    final flaechen = find.byType(Scrollable);
    final groesste = List.generate(flaechen.evaluate().length, flaechen.at)
        .reduce((a, b) {
          double f(Finder x) =>
              tester.getSize(x).width * tester.getSize(x).height;
          return f(b) > f(a) ? b : a;
        });
    await tester.scrollUntilVisible(f, 300, scrollable: groesste);
  }
  await Scrollable.ensureVisible(tester.element(f.first), alignment: 0.5);
  await tester.pump();
  await tester.tap(f.first);
  await _frames(tester);
}

Future<void> _ende(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await _waage.close();
}

void main() {
  group('Milchreis rechnen', () {
    test('Bezugsmenge wie in der Anleitung der KCL95', () {
      final p = milchreisPlan(reisG: 150);
      expect(_g(p, Zutat.milch), 1000);
      expect(_g(p, Zutat.zucker), 75);
      final s = p.schritte.single;
      expect((s.temperatur, s.zeitS), (95, 4500));
      expect(s.stufe, const StufeRef.intervall('2'));
      expect(p.werkzeug, Werkzeug.flexi);
    });

    test('Mengen wachsen mit dem Reis, die Garzeit nicht', () {
      final p = milchreisPlan(reisG: 183);
      expect(_g(p, Zutat.reis), 183);
      expect(_g(p, Zutat.milch), 1220);
      expect(_g(p, Zutat.zucker), 92);
      expect(p.schritte, milchreisPlan(reisG: 150).schritte);
    });

    test('Hinweis nur außerhalb von 75–300 g', () {
      List<Hinweis> h(int g) => milchreisPlan(reisG: g).hinweise;
      expect(h(74), contains(Hinweis.wenigReis));
      expect(h(301), contains(Hinweis.vielReis));
      for (final g in [75, 300]) {
        expect(h(g), isNot(contains(Hinweis.wenigReis)));
        expect(h(g), isNot(contains(Hinweis.vielReis)));
      }
    });

    test('Programm lässt sich nachstellen und als Rezept speichern', () {
      const a = MilchreisAssistent();
      final Antworten x = {'reis': 225};
      final p = programmAusPlan(
        a.plan(x),
        name: a.programmName(_de, x),
        caps: _caps,
        l10n: _de,
      )!;
      expect(p.name, 'Milchreis aus 225 g Reis');
      final s = p.steps.last.settings;
      expect(nachstellZeiten(s, bezugS: s.time, caps: _caps), (60, 300));
      final r = rezeptAusPlan(
        a.plan(x),
        id: 'x',
        titel: 'Mein Milchreis',
        portionen: a.portionen(x),
        caps: _caps,
        l10n: _de,
        jetzt: DateTime.utc(2026, 12, 28),
      )!;
      expect(r.servings, 6);
      expect(r.steps.first.ingredients[1].amount, 1500);
      expect(r.steps.last.machine!.settings!.temperature, 95);
    });
  });

  group('Nach Zutat umrechnen', () {
    test('Faktor und Text', () {
      const a = Ausgangsmenge(
        Ingredient(amount: 500, unit: 'g', name: 'Mehl'),
        352,
      );
      expect(a.faktor, closeTo(0.704, 1e-9));
      expect(a.text(_de), '352 g Mehl');
    });

    test('Portionen: genau oder ungefähr, mindestens 1', () {
      expect(portionenText(_de, 4, 1.5), '6 Portionen');
      expect(portionenText(_de, 4, 0.7), '≈ 3 Portionen');
      expect(portionenText(_de, 1, 0.1), '≈ 1 Portion');
    });

    test('Faktor aus der Adresse: Unbrauchbares wird ignoriert', () {
      expect(faktorAusText('0.7'), 0.7);
      for (final s in [null, '', 'x', '0', '-1', 'NaN', 'Infinity']) {
        expect(faktorAusText(s), isNull, reason: '$s');
      }
    });
  });

  for (final size in [const Size(360, 780), const Size(1280, 800)]) {
    testWidgets('Milchreis: Reis wiegen, Rest einwiegen, starten ($size)', (
      tester,
    ) async {
      await _start(tester, size: size);
      await _tap(tester, find.text('Milchreis'));
      expect(find.text('Wie viel Reis?'), findsOneWidget);
      await _tariert(tester);
      // leere Schüssel: noch kein OK
      expect(find.text('OK'), findsOneWidget);
      await _wiegen(tester, 183);
      await _tap(tester, find.text('OK · 183 g'));

      expect(find.text('1220 ml'), findsOneWidget);
      expect(find.text('92 g'), findsOneWidget);

      await tester.tap(find.text('Zutaten einwiegen'));
      await _frames(tester);
      // Reis liegt schon drin: nur noch Milch, Zucker, Salz
      expect(find.text('Zutat 1 von 3'), findsOneWidget);
      expect(find.textContaining('Vollmilch'), findsWidgets);
      await tester.tap(find.textContaining('Nächste Zutat:'));
      await _frames(tester);
      expect(find.text('Zutat 2 von 3'), findsOneWidget);
      await tester.tap(find.textContaining('Nächste Zutat:'));
      await _frames(tester);
      await tester.tap(find.text('Fertig eingewogen'));
      await _frames(tester);

      expect(find.text('Zutaten einwiegen'), findsNothing);
      await tester.tap(find.text('Starten'));
      await _frames(tester, 12);
      expect(
        find.text('Gestartet – jetzt den Knopf an der Maschine drücken.'),
        findsOneWidget,
      );
      await _ende(tester);
    });
  }

  testWidgets(
    'Milchreis ohne Waage: Menge eintippen, Reis bleibt in der Liste',
    (tester) async {
      await _start(tester);
      await _tap(tester, find.text('Milchreis'));
      await _tap(tester, find.text('Menge eintippen'));
      await tester.enterText(find.byType(TextField), '5');
      await _frames(tester);
      expect(find.text('Bitte zwischen 20 g und 1000 g'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '320');
      await _frames(tester);
      await tester.tap(find.text('OK · 320 g'));
      await _frames(tester);
      expect(find.textContaining('höchstens 300 g Reis'), findsOneWidget);
      await tester.tap(find.text('Zutaten einwiegen'));
      await _frames(tester);
      expect(find.text('Zutat 1 von 4'), findsOneWidget);
      // Zurück führt zum Ergebnis, nicht aus dem Assistenten
      await tester.tap(find.byTooltip('Zurück'));
      await _frames(tester);
      expect(find.text('Zutaten einwiegen'), findsOneWidget);
      await _ende(tester);
    },
  );

  testWidgets(
    'Rezept: 125 g Mehl vorhanden → halbe Mengen bis in den Kochmodus',
    (tester) async {
      await _start(tester);
      await tester.tap(find.text('Rezepte'));
      await _frames(tester, 20);
      await _tap(tester, find.text('Pfannkuchen'));
      await _tap(tester, find.text('Nach Zutat umrechnen'));
      // „Prise Salz“ ohne Menge taugt nicht als Ausgangspunkt
      expect(find.widgetWithText(ListTile, 'Prise Salz'), findsNothing);
      await _tap(tester, find.widgetWithText(ListTile, '250 g Weizenmehl'));
      await _tariert(tester);
      await _wiegen(tester, 125);
      await _tap(tester, find.text('OK · 125 g'));

      expect(find.text('Gerechnet für 125 g Weizenmehl'), findsOneWidget);
      expect(find.text('250 g Milch'), findsWidgets);
      expect(find.text('1,5 Eier'), findsWidgets);

      await tester.tap(find.text('Jetzt kochen'));
      await _frames(tester);
      expect(find.text('125 g Weizenmehl'), findsWidgets);
      expect(find.text('250 g Milch'), findsWidgets);
      await _ende(tester);
    },
  );

  testWidgets('Rezept: Eier lassen sich nur eintippen; ✕ führt zurück', (
    tester,
  ) async {
    await _start(tester);
    await tester.tap(find.text('Rezepte'));
    await _frames(tester, 20);
    await _tap(tester, find.text('Pfannkuchen'));
    await _tap(tester, find.text('Nach Zutat umrechnen'));
    await _tap(tester, find.widgetWithText(ListTile, '3 Eier'));
    expect(find.text('Mit der Waage wiegen'), findsNothing);
    await tester.enterText(find.byType(TextField), '6');
    await _frames(tester);
    await tester.tap(find.text('OK · 6'));
    await _frames(tester);
    expect(find.text('Gerechnet für 6 Eier'), findsOneWidget);
    expect(find.text('500 g Weizenmehl'), findsWidgets);
    await tester.tap(find.byTooltip('Zurück zu den Portionen'));
    await _frames(tester);
    expect(find.text('250 g Weizenmehl'), findsWidgets);
    await _ende(tester);
  });
}
