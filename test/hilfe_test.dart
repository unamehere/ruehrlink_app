// Hilfe-Knöpfe: Fenster öffnen nur auf Tipp, alle Themen bauen ohne Überlauf, Bildanleitung blättert.
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/einrichtung/maschine_koppeln_anleitung.dart';
import 'package:ruehrlink/features/hilfe/hilfe_themen.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:ruehrlink/ui/hilfe_knopf.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _themen = <String, HilfeThema>{
  'Rezepte': hilfeRezepte,
  'Editor': hilfeEditor,
  'Bluetooth': hilfeEinrichtungBluetooth,
  'WLAN': hilfeEinrichtungWlan,
  'Maschine koppeln': hilfeMaschineKoppeln,
  'Kopplung bestätigen': hilfeKopplungBestaetigen,
  'Maschine': hilfeMaschine,
  'Waage': hilfeWaage,
  'Programme': hilfeProgramme,
  'Kochmodus': hilfeKochmodus,
  'Update': hilfeUpdate,
  'Verbindung': hilfeVerbindung,
};

Widget _app(Widget home, {Locale locale = const Locale('de')}) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  home: home,
);

void _handy(WidgetTester tester) {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('Knopf öffnet das Fenster mit Titel und Text', (tester) async {
    _handy(tester);
    await tester.pumpWidget(
      _app(Scaffold(appBar: AppBar(actions: const [HilfeKnopf(hilfeWaage)]))),
    );
    // Nie von selbst offen.
    expect(find.text('Tara'), findsNothing);

    await tester.tap(find.byTooltip('Hilfe'));
    await tester.pumpAndSettle();
    expect(find.text('Waage'), findsOneWidget);
    expect(find.text('Tara'), findsOneWidget);
    expect(find.textContaining('aktuelle Gewicht auf null'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final sprache in ['de', 'en']) {
    for (final MapEntry(key: name, value: thema) in _themen.entries) {
      testWidgets('$name ($sprache): Fenster ohne Überlauf', (tester) async {
        _handy(tester);
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: Builder(
                builder: (context) => HilfeFenster(hilfe: thema(context.l10n)),
              ),
            ),
            locale: Locale(sprache),
          ),
        );
        final hilfe = thema(
          AppLocalizations.of(tester.element(find.byType(HilfeFenster))),
        );
        expect(find.text(hilfe.titel), findsOneWidget);
        expect(hilfe.eintraege.length, inInclusiveRange(2, 6));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Hilfe auf Englisch', (tester) async {
    _handy(tester);
    await tester.pumpWidget(
      _app(
        Scaffold(appBar: AppBar(actions: const [HilfeKnopf(hilfeWaage)])),
        locale: const Locale('en'),
      ),
    );
    await tester.tap(find.byTooltip('Help'));
    await tester.pumpAndSettle();
    expect(find.text('Scale'), findsOneWidget);
    expect(find.text('Tare'), findsOneWidget);
    expect(find.textContaining('current weight to zero'), findsOneWidget);
    expect(find.text('Tara'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Maschine koppeln: Knopf im Fenster öffnet die Bildanleitung', (
    tester,
  ) async {
    _handy(tester);
    await tester.pumpWidget(
      _app(
        Scaffold(
          appBar: AppBar(actions: const [HilfeKnopf(hilfeMaschineKoppeln)]),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Hilfe'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text("So geht's an der Maschine"));
    await tester.tap(find.text("So geht's an der Maschine"));
    await tester.pumpAndSettle();
    expect(find.byType(MaschineKoppelnAnleitung), findsOneWidget);
    expect(find.text('Bild 1 von 7'), findsOneWidget);
  });

  testWidgets('Bildanleitung: blättern bis „Fertig“, dann zu', (tester) async {
    _handy(tester);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => zeigeMaschineKoppelnAnleitung(context),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();

    for (var i = 1; i < maschineKoppelnBilder.length; i++) {
      expect(find.text('Bild $i von 7'), findsOneWidget);
      await tester.tap(find.text('Weiter'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Bild 7 von 7'), findsOneWidget);
    expect(find.textContaining('SSID: KENWOOD'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Fertig'));
    await tester.pumpAndSettle();
    expect(find.byType(MaschineKoppelnAnleitung), findsNothing);
  });

  for (final (sprache, ignorieren, connect) in [
    ('de', 'Netzwerk ignorieren', 'jetzt „Connect …“'),
    ('en', 'Forget network', 'now tap “Connect …”'),
  ]) {
    testWidgets('Bildanleitung „Maschine koppeln“ ($sprache): Bilder und Texte in der richtigen Reihenfolge, '
        '„$ignorieren …“ vor „Connect …“', (tester) async {
      _handy(tester);
      await tester.pumpWidget(
        _app(const MaschineKoppelnAnleitung(), locale: Locale(sprache)),
      );
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(Locale(sprache));
      final weiter = sprache == 'de' ? 'Weiter' : 'Next';

      final bilder = <String>[];
      final texte = <String>[];
      for (var i = 0; i < maschineKoppelnBilder.length; i++) {
        final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
        bilder.add((svg.bytesLoader as SvgAssetLoader).assetName);
        texte.add(
          [
            l10n.helpGuideStep1,
            l10n.helpGuideStep2,
            l10n.helpGuideStep3,
            l10n.helpGuideStep4,
            l10n.helpGuideStep5,
            l10n.helpGuideStep6,
            l10n.helpGuideStep7,
          ].firstWhere((t) => find.text(t).evaluate().isNotEmpty),
        );
        if (i < maschineKoppelnBilder.length - 1) {
          await tester.tap(find.text(weiter));
          await tester.pumpAndSettle();
        }
      }

      expect(bilder, [
        'assets/anleitung/maschine-koppeln/01-startseite-zahnrad.svg',
        'assets/anleitung/maschine-koppeln/02-einstellungen-wifi.svg',
        'assets/anleitung/maschine-koppeln/03-netzwerk-ignorieren.svg',
        'assets/anleitung/maschine-koppeln/04-wiederherstellung.svg',
        'assets/anleitung/maschine-koppeln/05-wifi-connect.svg',
        'assets/anleitung/maschine-koppeln/06-wifi-startet.svg',
        'assets/anleitung/maschine-koppeln/07-ssid-angezeigt.svg',
      ]);
      expect(texte, [
        l10n.helpGuideStep1,
        l10n.helpGuideStep2,
        l10n.helpGuideStep3,
        l10n.helpGuideStep4,
        l10n.helpGuideStep5,
        l10n.helpGuideStep6,
        l10n.helpGuideStep7,
      ]);

      // „Netzwerk ignorieren“ (Bild 3) kommt vor „Connect“ (Bild 5) – Text und Bild passen zusammen.
      final ignorierenSeite = texte.indexWhere((t) => t.contains(ignorieren));
      final connectSeite = texte.indexWhere((t) => t.contains(connect));
      expect(ignorierenSeite, 2);
      expect(connectSeite, 4);
      expect(bilder[ignorierenSeite], contains('netzwerk-ignorieren'));
      expect(bilder[connectSeite], contains('wifi-connect'));
      expect(tester.takeException(), isNull);
    });
  }

  test('Bilder der Anleitung liegen klein im Projekt', () {
    for (final pfad in maschineKoppelnBilder) {
      final f = File(pfad);
      expect(f.existsSync(), isTrue, reason: pfad);
      expect(f.lengthSync(), lessThan(20 * 1024), reason: pfad);
    }
  });

  testWidgets('Maschinen-Tab: Hilfe in der App-Leiste', (tester) async {
    _handy(tester);
    SharedPreferences.setMockInitialValues({'setupDone': true});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
        child: const RuehrlinkApp(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Maschine'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byTooltip('Hilfe').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Maschine steuern'), findsOneWidget);
    expect(find.text('Rührintervall'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Simulierte Brücke abbauen, damit ihre Timer enden.
    await tester.pumpWidget(const SizedBox());
  });
}
