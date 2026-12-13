// feat-020: Dezente Anzeige für heiße Schüssel im Statusband (mit Hysterese).
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:ruehrlink/ui/widgets/status_band.dart';

ApplianceStatus _status({
  bool connected = true,
  bool running = false,
  bool heating = false,
  bool hot = false,
  int bowlTemp = 25,
}) => ApplianceStatus(
  connected: connected,
  running: running,
  heating: heating,
  hot: hot,
  bowlFitted: true,
  lidClosed: true,
  bowlTemp: bowlTemp,
  tempSet: 0,
  speedSet: 0,
  remainingS: 0,
);

Widget _bandApp(ApplianceStatus status, {bool compact = false}) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: StatusBand(
      state: BandState.ready,
      status: status,
      compact: compact,
    ),
  ),
);

void main() {
  group('isBowlHot (Hysterese)', () {
    test('ab Schwelle oder hot-Flag an, erst unter Rücksetzschwelle aus', () {
      expect(
        isBowlHot(_status(bowlTemp: bowlHotThresholdC - 1), wasHot: false),
        isFalse,
      );
      expect(
        isBowlHot(_status(bowlTemp: bowlHotThresholdC), wasHot: false),
        isTrue,
      );
      // Hysterese: zwischen 45 und 49 °C bleibt der Hinweis an, wenn er vorher an war.
      expect(
        isBowlHot(_status(bowlTemp: bowlHotThresholdC - 1), wasHot: true),
        isTrue,
      );
      expect(
        isBowlHot(_status(bowlTemp: bowlHotClearThresholdC), wasHot: true),
        isTrue,
      );
      // Erst unterhalb von 45 °C (und hot == false) erlischt er.
      expect(
        isBowlHot(_status(bowlTemp: bowlHotClearThresholdC - 1), wasHot: true),
        isFalse,
      );
      // Bleibt aus, wenn die Temperatur wieder leicht unter 50 °C schwankt.
      expect(
        isBowlHot(_status(bowlTemp: bowlHotClearThresholdC), wasHot: false),
        isFalse,
      );
    });

    test('hot-Flag der Maschine wirkt auch unter 45 °C; getrennt ist immer aus', () {
      expect(isBowlHot(_status(hot: true, bowlTemp: 35), wasHot: false), isTrue);
      expect(
        isBowlHot(_status(connected: false, hot: true, bowlTemp: 80), wasHot: true),
        isFalse,
      );
      expect(isBowlHot(null, wasHot: true), isFalse);
    });
  });

  group('StatusBand', () {
    testWidgets('zeigt heiße Schüssel im Leerlauf ab 50 °C und hält bis unter 45 °C', (
      tester,
    ) async {
      await tester.pumpWidget(_bandApp(_status(bowlTemp: 49)));
      expect(find.text('Schüssel heiß'), findsNothing);
      expect(find.byIcon(Icons.local_fire_department_outlined), findsNothing);

      // Ab 50 °C auch ohne Heizen/Laufen dezent sichtbar.
      await tester.pumpWidget(_bandApp(_status(bowlTemp: 50)));
      expect(find.text('Schüssel heiß'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_outlined), findsOneWidget);

      // Hysterese: bei 46 °C bleibt der Hinweis stehen (kein Flackern).
      await tester.pumpWidget(_bandApp(_status(bowlTemp: 46)));
      expect(find.text('Schüssel heiß'), findsOneWidget);

      // Unter 45 °C (und hot == false) verschwindet er.
      await tester.pumpWidget(_bandApp(_status(bowlTemp: 44)));
      expect(find.text('Schüssel heiß'), findsNothing);

      // Steigt die Temperatur wieder auf 48 °C, bleibt er aus bis 50 °C.
      await tester.pumpWidget(_bandApp(_status(bowlTemp: 48)));
      expect(find.text('Schüssel heiß'), findsNothing);
    });

    testWidgets('zeigt heiße Schüssel im kompakten Statusband mit Temperatur', (
      tester,
    ) async {
      await tester.pumpWidget(_bandApp(_status(bowlTemp: 30), compact: true));
      expect(find.textContaining('Schüssel heiß'), findsNothing);
      expect(find.text('30 °C'), findsOneWidget);

      await tester.pumpWidget(
        _bandApp(_status(hot: true, bowlTemp: 62), compact: true),
      );
      expect(find.text('Schüssel heiß · 62 °C'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_outlined), findsOneWidget);
    });
  });
}
