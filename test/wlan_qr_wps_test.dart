// feat-004: WLAN per QR-Code und WPS im WLAN-Schritt der Einrichtung (AC1–AC6).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/provisioning/bridge_provisioning.dart';
import 'package:ruehrlink/core/provisioning/fake_bridge_provisioning.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/einrichtung/qr_scan_page.dart';
import 'package:ruehrlink/features/einrichtung/wifi_step.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Einrichtung bis zum Passwortfeld von „Zuhause“.
Future<FakeBridgeProvisioning> _bisPasswort(WidgetTester tester, {String? wps = 'idle', String ergebnis = 'ok'}) async {
  tester.view
    ..physicalSize = const Size(360, 780)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => WifiStep.scannerFuerTests = null);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final prov = FakeBridgeProvisioning(wps: wps, wpsErgebnis: ergebnis);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        bridgeProvisioningProvider.overrideWithValue(prov),
        bridgeApiProvider.overrideWith((ref) {
          final api = FakeBridgeApi(paired: false);
          ref.onDispose(api.close);
          return api;
        }),
      ],
      child: const RuehrlinkApp(),
    ),
  );
  await tester.pump();
  await _tippe(tester, find.text("Los geht's"), 2000);
  await tester.enterText(find.byType(TextField), '{"ver":"v1","name":"Ruehrlink-98C0","pop":"abcde23456"}');
  await _tippe(tester, find.text('Weiter'), 3000);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
  await _tippe(tester, find.text('Zuhause'));
  return prov;
}

Future<void> _tippe(WidgetTester tester, Finder f, [int ms = 500]) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
  await tester.pump(Duration(milliseconds: ms));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _ende(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
}

void main() {
  testWidgets('AC1/AC2: QR-Code setzt Netz und Passwort, Netz aus dem Code gewinnt', (tester) async {
    final prov = await _bisPasswort(tester);
    WifiStep.scannerFuerTests = (_) async => 'WIFI:S:Gast-QR;T:WPA;P:qr-passwort;;';
    await _tippe(tester, find.byTooltip('WLAN-QR-Code scannen'), 4000);
    await tester.pump(const Duration(seconds: 1));
    expect((prov.letzteSsid, prov.letztesPasswort), ('Gast-QR', 'qr-passwort'));
    expect(find.text('Maschine koppeln'), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('AC3: kein WLAN-QR → Hinweis, Passwortfeld bleibt', (tester) async {
    final prov = await _bisPasswort(tester);
    WifiStep.scannerFuerTests = (_) async => 'https://ruehrlink.de';
    await _tippe(tester, find.byTooltip('WLAN-QR-Code scannen'));
    expect(find.textContaining('kein WLAN-QR-Code'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(prov.letzteSsid, isNull);
    await _ende(tester);
  });

  testWidgets('AC4: WPS-Hinweis, Taste gedrückt → weiter', (tester) async {
    await _bisPasswort(tester);
    expect(find.text('Oder per WPS-Taste am Router verbinden'), findsOneWidget);
    await _tippe(tester, find.text('Oder per WPS-Taste am Router verbinden'), 100);
    expect(find.text('Jetzt die WPS-Taste am Router drücken'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Maschine koppeln'), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('AC5: WPS-Zeit abgelaufen → Meldung, Formular bleibt', (tester) async {
    await _bisPasswort(tester, ergebnis: 'timeout');
    await _tippe(tester, find.text('Oder per WPS-Taste am Router verbinden'), 4000);
    expect(find.textContaining('keine WPS-Taste gedrückt'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('AC5: mehrere Router im WPS-Modus', (tester) async {
    await _bisPasswort(tester, ergebnis: 'overlap');
    await _tippe(tester, find.text('Oder per WPS-Taste am Router verbinden'), 4000);
    expect(find.textContaining('Mehrere Router'), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('AC6: Firmware ohne WPS → kein Hinweis', (tester) async {
    await _bisPasswort(tester, wps: null);
    expect(find.text('Oder per WPS-Taste am Router verbinden'), findsNothing);
    expect(find.byTooltip('WLAN-QR-Code scannen'), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('Review: Kamera nicht erlaubt → Hinweis statt endloser Ladeanzeige', (tester) async {
    await _bisPasswort(tester);
    WifiStep.scannerFuerTests = (_) async => QrScanPage.kameraFehler;
    await _tippe(tester, find.byTooltip('WLAN-QR-Code scannen'));
    expect(find.textContaining('Kamera ist nicht verfügbar'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await _ende(tester);
  });

  testWidgets('Review: QR-Versuch scheitert → „Verbinden“ geht ans QR-Netz', (tester) async {
    final prov = await _bisPasswort(tester);
    WifiStep.scannerFuerTests = (_) async => 'WIFI:S:Gast-QR;T:WPA;P:falsch;;';
    await _tippe(tester, find.byTooltip('WLAN-QR-Code scannen'), 4000);
    expect(prov.letzteSsid, 'Gast-QR');
    await tester.enterText(find.byType(TextField), 'richtig');
    await _tippe(tester, find.text('Verbinden'), 4000);
    expect((prov.letzteSsid, prov.letztesPasswort), ('Gast-QR', 'richtig'));
    await _ende(tester);
  });

  testWidgets('Review: QR und WPS auch ohne Netzwahl unter der Liste', (tester) async {
    await _bisPasswort(tester);
    await _tippe(tester, find.widgetWithIcon(TextButton, Icons.arrow_back_rounded));
    expect(find.text('WLAN-QR-Code scannen'), findsOneWidget);
    expect(find.text('Oder per WPS-Taste am Router verbinden'), findsOneWidget);
    await _ende(tester);
  });
}
