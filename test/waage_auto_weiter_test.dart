// „Automatisch zur nächsten Zutat“: Die Waage meldet erst, wenn das Gewicht ruhig im Zielbereich liegt.
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/waage/scale.dart';
import 'package:ruehrlink/features/waage/scale_sheet.dart';
import 'package:ruehrlink/features/waage/scale_view.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TaraFakeApi extends FakeBridgeApi {
  _TaraFakeApi(this._onTare) : super(latency: Duration.zero);

  final Future<double> Function() _onTare;

  @override
  Future<double> tareScale() => _onTare();
}

void main() {
  late StreamController<ScaleReading> waage;
  late int erreicht, ruhig;

  Future<void> starten(
    WidgetTester tester, {
    bool autoTare = false,
    BridgeApi? api,
  }) async {
    waage = StreamController<ScaleReading>.broadcast();
    erreicht = 0;
    ruhig = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (api != null) bridgeApiProvider.overrideWithValue(api),
          scaleProvider.overrideWith((ref) => waage.stream),
          applianceStatusProvider.overrideWith(
            (ref) => Stream.value(
              ApplianceStatus.disconnected.copyWith(connected: true),
            ),
          ),
          bridgeInfoProvider.overrideWith(
            (ref) => Completer<BridgeInfo>().future,
          ),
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
          home: Scaffold(
            body: ScaleView(
              target: 100,
              autoTare: autoTare,
              onReached: () => erreicht++,
              onSettled: () => ruhig++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> wiegen(WidgetTester tester, double g) async {
    waage.add(ScaleReading(net: g, at: DateTime.now()));
    await tester.pump();
    await tester.pump();
  }

  Future<void> ende(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await waage.close();
  }

  testWidgets('meldet „ruhig“ erst nach der Wartezeit im Zielbereich', (
    tester,
  ) async {
    await starten(tester);
    await wiegen(tester, 100);
    expect(erreicht, 1);
    expect(ruhig, 0);
    await tester.pump(scaleSettleTime - const Duration(milliseconds: 500));
    await wiegen(tester, 100);
    expect(ruhig, 0);
    await tester.pump(const Duration(milliseconds: 600));
    // jetzt sichtbar „Passt!“ mit Balken, noch nicht weiter
    expect(ruhig, 0);
    expect(find.text('Passt! Gleich kommt die nächste Zutat.'), findsOneWidget);
    await tester.pump(scaleAdvanceDelay);
    expect(ruhig, 1);
    // nur einmal
    await tester.pump(scaleSettleTime * 2);
    expect(ruhig, 1);
    await ende(tester);
  });

  testWidgets('verlässt das Gewicht den Zielbereich, beginnt die Zeit neu', (
    tester,
  ) async {
    await starten(tester);
    await wiegen(tester, 100);
    await tester.pump(const Duration(seconds: 2));
    await wiegen(tester, 50); // wieder zu wenig, z. B. Löffel herausgenommen
    await tester.pump(const Duration(seconds: 1));
    expect(ruhig, 0);
    await wiegen(tester, 100);
    await tester.pump(const Duration(seconds: 2));
    expect(ruhig, 0);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(scaleAdvanceDelay);
    expect(ruhig, 1);
    await ende(tester);
  });

  testWidgets('Rieseln im Zielbereich zählt nicht als ruhig', (tester) async {
    await starten(tester);
    // 97 → 99 → 101 g in je 1 s: immer im Bereich (±3 g), aber in Bewegung.
    for (final g in [97.0, 99.5, 102.0]) {
      await wiegen(tester, g);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Passt! Gleich kommt die nächste Zutat.'), findsNothing);
    // erst jetzt ruhig
    await tester.pump(scaleSettleTime);
    await wiegen(tester, 102);
    expect(find.text('Passt! Gleich kommt die nächste Zutat.'), findsOneWidget);
    await tester.pump(scaleAdvanceDelay);
    expect(ruhig, 1);
    await ende(tester);
  });

  testWidgets('„Hier bleiben“ bricht das Weiterspringen ab', (tester) async {
    await starten(tester);
    await wiegen(tester, 100);
    await tester.pump(scaleSettleTime);
    await tester.pump();
    await tester.tap(find.text('Hier bleiben'));
    await tester.pump();
    await tester.pump(scaleAdvanceDelay * 2);
    expect(ruhig, 0);
    expect(find.text('Passt!'), findsOneWidget);
    await ende(tester);
  });

  testWidgets('Einstellung ist ab Werk aus und wird gespeichert', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
    );
    addTearDown(c.dispose);
    expect(c.read(weighAutoNextProvider), isFalse);
    await c.read(weighAutoNextProvider.notifier).set(true);
    expect(c.read(weighAutoNextProvider), isTrue);
    expect(AppStorage(prefs).weighAutoNext, isTrue);
  });

  testWidgets('Auto-Tara wertet altes Gewicht nicht als Treffer, wartet auf frischen Messwert (APP-S6)', (
    tester,
  ) async {
    final taraAntwort = Completer<double>();
    final api = _TaraFakeApi(() => taraAntwort.future);
    addTearDown(api.close);

    await starten(tester, autoTare: true, api: api);
    // Vorherige Zutat (100 g) liegt noch auf der Waage.
    await wiegen(tester, 100);
    expect(erreicht, 0);
    expect(ruhig, 0);

    // Auch nach Abschluss von tareScale() darf der alte 100-g-Wert nicht gewertet werden.
    taraAntwort.complete(100);
    await tester.pump();
    await tester.pump();
    expect(erreicht, 0);
    expect(ruhig, 0);

    // Erst der neue Messwert nach Tara schaltet auf bereit.
    await wiegen(tester, 0);
    expect(erreicht, 0);
    expect(find.text('noch 100 g'), findsOneWidget);

    // Jetzt echte 100 g einwiegen → erst jetzt zählt es.
    await wiegen(tester, 100);
    expect(erreicht, 1);
    await ende(tester);
  });

  testWidgets('fehlgeschlagene Auto-Tara zeigt Fehler statt falschem Haken und erlaubt Retry (APP-S6)', (
    tester,
  ) async {
    var sollFehlschlagen = true;
    final api = _TaraFakeApi(() async {
      if (sollFehlschlagen) {
        throw const BridgeException(BridgeErrorKind.unreachable);
      }
      return 100;
    });
    addTearDown(api.close);

    await starten(tester, autoTare: true, api: api);
    await wiegen(tester, 100);
    await tester.pump();
    await tester.pump(scaleSettleTime + scaleAdvanceDelay);

    // Kein falscher Haken und kein automatisches Weiterspringen.
    expect(erreicht, 0);
    expect(ruhig, 0);
    expect(find.text('Tara hat nicht geklappt'), findsOneWidget);
    expect(find.text('Tara erneut versuchen'), findsOneWidget);

    // Erneuter Versuch klappt, danach frischer Messwert → bereit.
    sollFehlschlagen = false;
    await wiegen(tester, 100); // Wert frisch halten (nicht stale)
    await tester.tap(find.text('Tara erneut versuchen'));
    await tester.pump();
    await tester.pump();
    expect(erreicht, 0);

    await wiegen(tester, 0);
    expect(find.text('noch 100 g'), findsOneWidget);
    await wiegen(tester, 100);
    expect(erreicht, 1);
    await ende(tester);
  });

  testWidgets('Tipp auf die Gewichtszahl blendet Maschinenwert ein und aus (F48)', (
    tester,
  ) async {
    await starten(tester);
    waage.add(ScaleReading(net: 0, gross: 1234, at: DateTime.now()));
    await tester.pump();
    await tester.pump();

    // Standardmäßig nicht sichtbar.
    expect(find.text('0 g'), findsOneWidget);
    expect(find.textContaining('Maschine zeigt'), findsNothing);

    // Ein Tipp blendet die Zeile ein, erneuter Tipp wieder aus.
    await tester.tap(find.text('0 g'));
    await tester.pump();
    expect(find.text('Maschine zeigt 1.234 g'), findsOneWidget);

    await tester.tap(find.text('0 g'));
    await tester.pump();
    expect(find.textContaining('Maschine zeigt'), findsNothing);
    await ende(tester);
  });

  testWidgets('ohne gross (ältere Box) passiert beim Tipp auf die Zahl nichts (F48)', (
    tester,
  ) async {
    await starten(tester);
    await wiegen(tester, 42);
    expect(find.text('42 g'), findsOneWidget);
    await tester.tap(find.text('42 g'));
    await tester.pump();
    expect(find.textContaining('Maschine zeigt'), findsNothing);
    await ende(tester);
  });

  testWidgets('1-Hz-Takt glättet kleine Änderungen, große Änderung wirkt sofort (feat-020)', (
    tester,
  ) async {
    await starten(tester);
    await wiegen(tester, 50);
    expect(find.text('50 g'), findsOneWidget);

    // Kleine Änderung (≤ 20 g) wartet auf den 1-Hz-Takt.
    await wiegen(tester, 54);
    expect(find.text('50 g'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('50 g'), findsOneWidget);

    // Nach 1 s wird der geglättete Median aus [50, 54] = 52 g angezeigt.
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('52 g'), findsOneWidget);

    // Großer Sprung (> 20 g) aktualisiert sofort ohne auf den nächsten Takt zu warten.
    await wiegen(tester, 90);
    expect(find.text('90 g'), findsOneWidget);
    await ende(tester);
  });

  testWidgets('Maschinen-Tara wird in ScaleView als 0 g übernommen (feat-020)', (
    tester,
  ) async {
    await starten(tester);
    waage.add(ScaleReading(net: 60, gross: 560, at: DateTime.now()));
    await tester.pump();
    await tester.pump();
    expect(find.text('60 g'), findsOneWidget);

    // Tara an der Maschine: Rohwert springt auf ~0, Brücken-Netto auf -500 g.
    waage.add(ScaleReading(net: -500, gross: 0.4, at: DateTime.now()));
    await tester.pump();
    await tester.pump();
    expect(find.text('0 g'), findsOneWidget);

    // Danach wieder positiv weiterwiegen.
    waage.add(ScaleReading(net: -460, gross: 40.4, at: DateTime.now()));
    await tester.pump();
    await tester.pump();
    expect(find.text('40 g'), findsOneWidget);
    await ende(tester);
  });
}
