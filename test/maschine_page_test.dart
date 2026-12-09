// Maschinen-Bildschirm gegen die simulierte Brücke, in Handy- und Tablet-Größe.
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/maschine/maschine_page.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:ruehrlink/ui/widgets/value_dial.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _openMaschine(WidgetTester tester, Size size) async {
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
  await tester.pump();
  await tester.tap(find.text('Maschine'));
  // Simulierte Brücke antwortet nach 250 ms; ihr Takt läuft weiter,
  // daher kein pumpAndSettle.
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// Baum abbauen, damit die Timer der simulierten Brücke enden.
Future<void> _close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  for (final (name, size) in [
    ('Tablet quer', const Size(1280, 800)),
    ('Handy hochkant', const Size(390, 844)),
    ('Handy quer', const Size(844, 390)),
  ]) {
    testWidgets('$name: rendert ohne Überlauf', (tester) async {
      await _openMaschine(tester, size);
      expect(tester.takeException(), isNull);
      expect(find.text('Maschine verbunden'), findsOneWidget);
      expect(find.text('Stopp'), findsOneWidget);
      // Auf schmalen Bildschirmen liegen die Regler weiter unten.
      await tester.scrollUntilVisible(
        find.text('Senden'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.takeException(), isNull);
      await _close(tester);
    });
  }

  testWidgets('Tablet quer: Seitenleiste, Status links, Regler rechts', (
    tester,
  ) async {
    await _openMaschine(tester, const Size(1280, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    final band = tester.getCenter(find.text('Maschine verbunden'));
    final dial = tester.getCenter(find.text('Temperatur'));
    expect(dial.dx, greaterThan(band.dx));
    await _close(tester);
  });

  testWidgets('Stufe wählen und senden – Maschine bestätigt', (tester) async {
    await _openMaschine(tester, const Size(1280, 800));
    // Tippen auf die Beschriftung „max“ rastet den Stufenregler dort ein.
    await tester.tap(find.text('max'));
    await tester.pump();
    expect(find.text('max'), findsNWidgets(2)); // Skala + großes Label
    expect(find.text('Geschwindigkeit'), findsWidgets);
    await tester.tap(find.text('Senden'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Die Maschine hat die Werte übernommen.'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('Zeit antippen und eintippen', (tester) async {
    await _openMaschine(tester, const Size(390, 844));
    await tester.ensureVisible(find.text('1:00'));
    await tester.tap(find.text('1:00'));
    await tester.pump();
    // Zu lang: wird markiert, nicht angepasst.
    await tester.enterText(find.byType(TextField), '90000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.textContaining('Bitte eine Zeit bis'), findsOneWidget);
    FilledButton send() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Senden'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(send().onPressed, isNull, reason: 'Senden gesperrt');
    // Ziffern 130 werden zu 1:30 und mit „Fertig“ übernommen.
    await tester.enterText(find.byType(TextField), '130');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('1:30'), findsOneWidget);
    expect(send().onPressed, isNotNull);
    await _close(tester);
  });

  testWidgets(
    'Temperatur-Vorschlag verlässt ungültige Eingabe und gibt Senden wieder frei (APP-M10)',
    (tester) async {
      await _openMaschine(tester, const Size(1280, 800));
      await tester.tap(
        find.descendant(
          of: find.byType(ValueDial).first,
          matching: find.text('Aus'),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), '999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      FilledButton send() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Senden'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(send().onPressed, isNull);

      // Temperatur-Vorschlag wählen → Eingabefeld schließt sich, Senden wird wieder aktiv.
      await tester.tap(find.text('Vorschläge'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Kochen 100 °C'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TextField), findsNothing);
      expect(find.text('100 °C'), findsOneWidget);
      expect(send().onPressed, isNotNull);
      await _close(tester);
    },
  );

  testWidgets(
    'Disconnect während ungültiger Eingabe sperrt Senden nach Reconnect nicht (APP-M10)',
    (tester) async {
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      const caps = ApplianceCaps(
        model: 'kcl95',
        name: 'KCL95',
        tempMin: 20,
        tempMax: 180,
        timeMaxS: 10800,
        speeds: [
          SpeedOption(v: 0, label: 'Aus', group: SpeedGroup.off),
          SpeedOption(v: 1, label: '1', group: SpeedGroup.continuous),
        ],
        hasScale: false,
        remoteStart: false,
      );
      const online = BridgeInfo(
        id: 'rl',
        name: 'Rührlink',
        fw: '0.7.0',
        api: 2,
        appliance: ApplianceInfo(paired: true, connected: true, caps: caps),
      );
      const offline = BridgeInfo(
        id: 'rl',
        name: 'Rührlink',
        fw: '0.7.0',
        api: 2,
        appliance: ApplianceInfo(paired: true, connected: false),
      );
      var info = online;
      SharedPreferences.setMockInitialValues({'setupDone': true});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          bridgeInfoProvider.overrideWith((ref) async => info),
          applianceStatusProvider.overrideWith(
            (ref) => Stream.value(
              ApplianceStatus.disconnected.copyWith(connected: true),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('de'),
            localizationsDelegates: [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: MaschinePage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(
        find.descendant(
          of: find.byType(ValueDial).first,
          matching: find.text('Aus'),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), '999');
      await tester.pump();
      FilledButton send() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Senden'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(send().onPressed, isNull);

      // Kurzer Verbindungsverlust baut ValueDial ab.
      info = offline;
      container.invalidate(bridgeInfoProvider);
      await tester.pump();
      await tester.pump();
      expect(find.byType(ValueDial), findsNothing);

      // Nach Reconnect muss Senden wieder freigegeben sein.
      info = online;
      container.invalidate(bridgeInfoProvider);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(ValueDial), findsWidgets);
      expect(send().onPressed, isNotNull);
      await _close(tester);
    },
  );

  testWidgets(
    'Ungültige Direkteingabe, Tab gewechselt und zurück → Fehler sichtbar, nach Korrektur Senden frei (APP-M10)',
    (tester) async {
      await _openMaschine(tester, const Size(390, 844));
      FilledButton send() => tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Senden'),
          matching: find.byType(FilledButton),
        ),
      );
      final aus = find.descendant(
        of: find.byType(ValueDial).first,
        matching: find.text('Aus'),
      );
      await tester.ensureVisible(aus);
      await tester.pump();
      await tester.tap(aus);
      await tester.pump();
      await tester.enterText(find.byType(TextField), '999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(send().onPressed, isNull, reason: 'ungültig → Senden gesperrt');

      // Zum Kochen-Tab und zurück.
      await tester.tap(find.text('Kochen').last);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Maschine').last);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      // Der Tab bleibt erhalten: die ungültige Eingabe steht sichtbar noch da (gewollt, der Koch sieht
      // den Fehler) – sie darf Senden aber nicht dauerhaft sperren: korrigieren gibt es wieder frei.
      expect(tester.takeException(), isNull);
      expect(
        send().onPressed,
        isNull,
        reason: 'Fehler bleibt sichtbar, bis korrigiert',
      );
      await tester.enterText(find.byType(TextField), '120');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(send().onPressed, isNotNull, reason: 'nach Korrektur Senden frei');
      await _close(tester);
    },
  );

  testWidgets('Temperatur-Vorschlag beendet laufende Direkteingabe (F42)', (
    tester,
  ) async {
    await _openMaschine(tester, const Size(1280, 800));
    FilledButton send() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Senden'),
        matching: find.byType(FilledButton),
      ),
    );

    Future<void> waehleKochen() async {
      await tester.tap(find.byTooltip('Temperatur-Vorschläge'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(
        find.ancestor(
          of: find.text('Kochen 100 °C'),
          matching: find.byType(CheckedPopupMenuItem<int>),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // 1. Vorschlag wählen → 100 °C
    await waehleKochen();
    expect(find.text('100 °C'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    // 2. Ins Feld tippen und ungültigen Wert eingeben → Senden gesperrt, Entwurf bleibt 100 °C
    await tester.tap(find.text('100 °C'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '10');
    await tester.pump();
    expect(
      send().onPressed,
      isNull,
      reason: 'Senden bei ungültiger Eingabe gesperrt',
    );

    // 3. Denselben Vorschlag wieder wählen → Eingabe zu, Wert = 100 °C, Senden wieder aktiv
    await waehleKochen();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('100 °C'), findsOneWidget);
    expect(find.textContaining('Bitte 20–180 °C'), findsNothing);
    expect(
      send().onPressed,
      isNotNull,
      reason: 'Senden nach Vorschlag wieder aktiv',
    );

    // 4. Auch bei gültigem anderen Wert im Feld übernimmt derselbe Vorschlag wieder 100 °C
    await tester.tap(find.text('100 °C'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '75');
    await tester.pump();
    await waehleKochen();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('100 °C'), findsOneWidget);
    expect(send().onPressed, isNotNull);

    await _close(tester);
  });
}
