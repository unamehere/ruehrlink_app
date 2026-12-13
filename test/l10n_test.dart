// Sprachen: Englisch vollständig (jeder deutsche Text hat eine Entsprechung mit denselben Platzhaltern),
// Sprache nach dem Handy, Umschalter unter Mehr (sofort, gespeichert).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/l10n/sprache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sprache_hilfe.dart';

Map<String, String> _texte(String datei) {
  final json =
      jsonDecode(File(datei).readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final e in json.entries)
      if (!e.key.startsWith('@')) e.key: e.value as String,
  };
}

/// Platzhalter eines ICU-Textes: `{name}` und `{count, plural, …}` – ohne die Wörter in den
/// Plural-Zweigen (`=1{1 Portion}` zählt nicht).
Set<String> _platzhalter(String text) {
  final out = <String>{};
  for (var i = 0; i < text.length; i++) {
    if (text[i] != '{') continue;
    // `=1{…}` und `other{…}` sind Plural-Zweige, kein Platzhalter.
    if (_zweig.hasMatch(text.substring(0, i))) continue;
    final m = _name.firstMatch(text.substring(i + 1));
    if (m != null) out.add(m.group(1)!);
  }
  return out;
}

// Ganze Wörter: „another {seconds}“ ist kein Plural-Zweig.
final _zweig = RegExp(r'(=\d+|\b(?:zero|one|two|few|many|other))\s*$');
final _name = RegExp(r'^\s*(\w+)\s*[,}]');

void main() {
  test('„another {x}“ zählt als Platzhalter, nicht als Plural-Zweig', () {
    expect(
      _platzhalter('The Rührlink will wait for another {seconds} s.'),
      {'seconds'},
    );
  });
  final de = _texte('lib/l10n/app_de.arb');
  final en = _texte('lib/l10n/app_en.arb');

  test('Jeder deutsche Text hat eine englische Entsprechung', () {
    final fehlen = de.keys.where((k) => !en.containsKey(k)).toList();
    expect(fehlen, isEmpty, reason: 'fehlt in app_en.arb');
    final zuviel = en.keys.where((k) => !de.containsKey(k)).toList();
    expect(zuviel, isEmpty, reason: 'nur in app_en.arb');
    final leer = en.entries
        .where((e) => e.value.trim().isEmpty)
        .map((e) => e.key);
    expect(leer, isEmpty, reason: 'leer in app_en.arb');
  });

  test('Platzhalter stimmen überein', () {
    final falsch = <String>[];
    for (final k in de.keys) {
      if (!en.containsKey(k)) continue;
      if (!_setEq(_platzhalter(de[k]!), _platzhalter(en[k]!))) {
        falsch.add('$k: ${_platzhalter(de[k]!)} ≠ ${_platzhalter(en[k]!)}');
      }
    }
    expect(falsch, isEmpty);
    // Die Prüfung selbst greift.
    expect(
      _platzhalter('{count, plural, =1{1 Portion} other{{count} Portionen}}'),
      {'count'},
    );
    expect(_platzhalter('Schritt {step} von {total}'), {'step', 'total'});
  });

  test(
    'Englische Texte ohne Firmenmarke außer beim Hinweis auf die Maschine',
    () {
      for (final e in en.entries) {
        final ohneWlanName = e.value.replaceAll('KENWOOD…', '');
        expect(
          ohneWlanName.toLowerCase().contains('kenwood'),
          isFalse,
          reason: e.key,
        );
      }
    },
  );

  group('Sprache nach dem Handy', () {
    test('Deutsch bleibt Deutsch', () {
      expect(spracheFuerHandy(const [Locale('de', 'DE')]), const Locale('de'));
      expect(spracheFuerHandy(const [Locale('de', 'AT')]), const Locale('de'));
    });
    test('Englisch wird Englisch', () {
      expect(spracheFuerHandy(const [Locale('en', 'US')]), const Locale('en'));
    });
    test('Andere Sprachen werden Englisch', () {
      expect(spracheFuerHandy(const [Locale('fr', 'FR')]), const Locale('en'));
      expect(spracheFuerHandy(const []), const Locale('en'));
      expect(spracheFuerHandy(null), const Locale('en'));
    });
    test('Die erste Sprache, die die App kann, gewinnt', () {
      expect(
        spracheFuerHandy(const [Locale('fr'), Locale('de')]),
        const Locale('de'),
      );
      expect(
        spracheFuerHandy(const [Locale('fr'), Locale('en'), Locale('de')]),
        const Locale('en'),
      );
    });
  });

  group('App', () {
    Future<SharedPreferences> start(
      WidgetTester tester,
      Locale handy, {
      Map<String, Object> prefs = const {},
    }) async {
      handyAufSprache(tester, handy);
      SharedPreferences.setMockInitialValues({'setupDone': true, ...prefs});
      final p = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStorageProvider.overrideWithValue(AppStorage(p))],
          child: const RuehrlinkApp(),
        ),
      );
      await tester.pump();
      return p;
    }

    testWidgets('Handy auf Englisch: Tabs auf Englisch', (tester) async {
      await start(tester, const Locale('en', 'GB'));
      expect(find.text('Recipes'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      expect(find.text('Rezepte'), findsNothing);
      await _ende(tester);
    });

    testWidgets('Handy auf Französisch: Englisch', (tester) async {
      await start(tester, const Locale('fr', 'FR'));
      expect(find.text('Recipes'), findsOneWidget);
      await _ende(tester);
    });

    testWidgets('Handy auf Deutsch: Deutsch', (tester) async {
      await start(tester, const Locale('de', 'DE'));
      expect(find.text('Rezepte'), findsOneWidget);
      await _ende(tester);
    });

    testWidgets('Handy wechselt die Sprache, während die App läuft', (
      tester,
    ) async {
      await start(tester, const Locale('de', 'DE'));
      expect(find.text('Rezepte'), findsOneWidget);
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'GB')];
      await _warten(tester);
      expect(find.text('Recipes'), findsOneWidget);
      await _ende(tester);
    });

    testWidgets('Umschalter unter Mehr wirkt sofort und bleibt gespeichert', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final prefs = await start(tester, const Locale('de', 'DE'));
      await tester.tap(find.text('Mehr'));
      await _warten(tester);
      expect(find.text('Sprache'), findsOneWidget);
      expect(find.text('Auto'), findsWidgets); // Sprache und Darstellung

      await tester.tap(find.text('English'));
      await _warten(tester);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('More'), findsWidgets);
      expect(prefs.getString('language'), 'en');

      // „Neustart“: neue App mit denselben Einstellungen, Handy weiter auf Deutsch.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
          child: const RuehrlinkApp(),
        ),
      );
      await tester.pump();
      expect(find.text('Cook'), findsOneWidget);

      // Zurück auf automatisch: wieder Deutsch wie das Handy, Wahl gelöscht.
      await tester.tap(find.text('More'));
      await _warten(tester);
      await tester.tap(find.text('Auto').first); // Sprachkarte steht über der Darstellung
      await _warten(tester);
      expect(find.text('Sprache'), findsOneWidget);
      expect(prefs.getString('language'), isNull);
      await _ende(tester);
    });

    testWidgets('Fest Deutsch trotz englischem Handy', (tester) async {
      await start(tester, const Locale('en', 'US'), prefs: {'language': 'de'});
      expect(find.text('Rezepte'), findsOneWidget);
      await _ende(tester);
    });
  });
}

bool _setEq(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

Future<void> _warten(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// App abbauen, damit keine Timer offen bleiben.
Future<void> _ende(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));

}
