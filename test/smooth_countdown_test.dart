// SmoothCountdown (F13 + F43) und „Heizt auf …“ im Statusband.
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:ruehrlink/ui/widgets/smooth_countdown.dart';
import 'package:ruehrlink/ui/widgets/status_band.dart';

Widget _countdownApp({required int seconds, required bool running}) =>
    MaterialApp(
      home: SmoothCountdown(
        seconds: seconds,
        running: running,
        builder: (context, left, counting) =>
            Text('$left:${counting ? 'run' : 'hold'}'),
      ),
    );

Widget _statusBandApp(ApplianceStatus status, {bool compact = false}) =>
    MaterialApp(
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

ApplianceStatus _heatingStatus({
  int bowlTemp = 25,
  int tempSet = 100,
  int remainingS = 300,
  bool running = true,
  bool active = true,
  bool heating = true,
  bool keepWarm = false,
}) => ApplianceStatus(
  connected: true,
  running: running,
  active: active,
  heating: heating,
  keepWarm: keepWarm,
  hot: bowlTemp >= 60,
  bowlFitted: true,
  lidClosed: true,
  bowlTemp: bowlTemp,
  tempSet: tempSet,
  speedSet: 4,
  remainingS: remainingS,
);

void main() {
  testWidgets('F43: zählt nicht lokal los, solange Maschine die Zeit hält', (
    tester,
  ) async {
    await tester.pumpWidget(_countdownApp(seconds: 300, running: true));
    expect(find.text('300:hold'), findsOneWidget);

    // Auch nach 10 s mit wiederholten Rebuilds (z. B. steigende Temperatur) bleibt 300 stehen.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(_countdownApp(seconds: 300, running: true));
      expect(find.text('300:hold'), findsOneWidget);
    }
  });

  testWidgets('F43 + F13: zählt ab erster Abnahme flüssig und glättet 2-s-Lücken', (
    tester,
  ) async {
    await tester.pumpWidget(_countdownApp(seconds: 60, running: true));
    expect(find.text('60:hold'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('60:hold'), findsOneWidget);

    // Erste Abnahme: Maschine zählt jetzt selbst.
    await tester.pumpWidget(_countdownApp(seconds: 59, running: true));
    expect(find.text('59:run'), findsOneWidget);

    // F13: 2 s keine neue Meldung – lokal flüssig heruntergezählt.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('58:run'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('57:run'), findsOneWidget);

    // Maschine meldet 57 (passt genau) → kein Sprung, zählt weiter.
    await tester.pumpWidget(_countdownApp(seconds: 57, running: true));
    expect(find.text('57:run'), findsOneWidget);

    // F13: Meldung kommt 100 ms zu früh (diff = -1) → kein vorzeitiger Sprung.
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpWidget(_countdownApp(seconds: 56, running: true));
    expect(find.text('57:run'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('56:run'), findsOneWidget);

    // Abweichung >= 2 s wird sofort übernommen.
    await tester.pumpWidget(_countdownApp(seconds: 50, running: true));
    expect(find.text('50:run'), findsOneWidget);
  });

  testWidgets('F43: hält nach > 3 s ohne Abnahme wieder auf gemeldetem Wert an', (
    tester,
  ) async {
    await tester.pumpWidget(_countdownApp(seconds: 60, running: true));
    await tester.pumpWidget(_countdownApp(seconds: 59, running: true));
    expect(find.text('59:run'), findsOneWidget);

    // Bis kurz vor 3 s wird noch lokal geglättet.
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('57:run'), findsOneWidget);

    // Temperatur-Rebuild mit unveränderter Restzeit darf den Stillstand nicht zurücksetzen.
    await tester.pumpWidget(_countdownApp(seconds: 59, running: true));

    // Nach 3 s ohne kleinere Meldung: Anzeige hält wieder auf 59.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('59:hold'), findsOneWidget);

    // Auch weitere Sekunden danach bleibt sie auf 59.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('59:hold'), findsOneWidget);

    // Zählt die Maschine später weiter, nimmt die Anzeige das Zählen wieder auf.
    await tester.pumpWidget(_countdownApp(seconds: 58, running: true));
    expect(find.text('58:run'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('57:run'), findsOneWidget);
  });

  testWidgets('neuer Schritt (Zeit steigt) und Neustart warten wieder auf Abnahme', (
    tester,
  ) async {
    await tester.pumpWidget(_countdownApp(seconds: 10, running: true));
    await tester.pumpWidget(_countdownApp(seconds: 9, running: true));
    expect(find.text('9:run'), findsOneWidget);

    // Zeit steigt (nächster Schritt) → wieder halten, bis dieser Schritt zählt.
    await tester.pumpWidget(_countdownApp(seconds: 180, running: true));
    expect(find.text('180:hold'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('180:hold'), findsOneWidget);

    // Gestoppt und mit kleinerem Wert neu gestartet → keine falsche Abnahme!
    await tester.pumpWidget(_countdownApp(seconds: 180, running: false));
    await tester.pumpWidget(_countdownApp(seconds: 45, running: true));
    expect(find.text('45:hold'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('45:hold'), findsOneWidget);
  });

  test('isHeatingUp erkennt Aufheizen zuverlässig', () {
    expect(
      isHeatingUp(_heatingStatus(bowlTemp: 25, tempSet: 100), counting: false, remaining: 300),
      isTrue,
    );
    // Zählt bereits → nicht mehr „Heizt auf …“
    expect(
      isHeatingUp(_heatingStatus(bowlTemp: 25, tempSet: 100), counting: true, remaining: 300),
      isFalse,
    );
    // Zieltemperatur (fast) erreicht (innerhalb 2 °C Fühlerschwankung)
    expect(
      isHeatingUp(_heatingStatus(bowlTemp: 98, tempSet: 100), counting: false, remaining: 300),
      isFalse,
    );
    // Warmhalten ist kein Aufheizen
    expect(
      isHeatingUp(
        _heatingStatus(bowlTemp: 50, tempSet: 100, keepWarm: true),
        counting: false,
        remaining: 1800,
      ),
      isFalse,
    );
    // Noch nicht gestartet (nur Werte gesendet, Knopf nicht gedrückt)
    expect(
      isHeatingUp(
        _heatingStatus(running: false, active: false, heating: false),
        counting: false,
        remaining: 300,
      ),
      isFalse,
    );
    // Ohne Zieltemperatur
    expect(
      isHeatingUp(_heatingStatus(tempSet: 0), counting: false, remaining: 300),
      isFalse,
    );
  });

  testWidgets('StatusBand zeigt beim Aufheizen „Heizt auf …“ und blendet es beim Zählen aus', (
    tester,
  ) async {
    await tester.pumpWidget(_statusBandApp(_heatingStatus(bowlTemp: 25, tempSet: 100, remainingS: 300)));
    expect(find.text('5:00'), findsOneWidget);
    expect(find.text('Heizt auf …'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('5:00'), findsOneWidget);
    expect(find.text('Heizt auf …'), findsOneWidget);

    // Maschine zählt los → „Heizt auf …“ weg, Zeit läuft mit.
    await tester.pumpWidget(_statusBandApp(_heatingStatus(bowlTemp: 99, tempSet: 100, remainingS: 299)));
    expect(find.text('4:59'), findsOneWidget);
    expect(find.text('Heizt auf …'), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('4:58'), findsOneWidget);
  });

  testWidgets('kompaktes StatusBand zeigt „Heizt auf …“ während des Aufheizens', (
    tester,
  ) async {
    await tester.pumpWidget(
      _statusBandApp(
        _heatingStatus(bowlTemp: 30, tempSet: 100, remainingS: 120),
        compact: true,
      ),
    );
    expect(find.text('Heizt auf …'), findsOneWidget);
    expect(find.text('2:00'), findsOneWidget);

    await tester.pumpWidget(
      _statusBandApp(
        _heatingStatus(bowlTemp: 100, tempSet: 100, remainingS: 119),
        compact: true,
      ),
    );
    expect(find.text('Heizt auf …'), findsNothing);
    expect(find.text('Läuft'), findsOneWidget);
    expect(find.text('1:59'), findsOneWidget);
  });
}
