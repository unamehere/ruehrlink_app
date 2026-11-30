// feat-004 Review: Warten auf das WPS-Ergebnis (Logik der Bluetooth-Einrichtung, ohne Bluetooth).
import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/core/provisioning/bridge_provisioning.dart';

BridgeSetupInfo _i({String? wps = 'running', bool verbunden = false, String? fehler}) => BridgeSetupInfo(
  id: 'A1E8',
  name: 'Rührlink',
  fw: '0.7.0',
  host: 'h',
  homeConfigured: false,
  homeConnected: verbunden,
  homeError: fehler,
  wps: wps,
);

/// Liefert die Antworten der Reihe nach (die letzte wiederholt sich); Uhr läuft je Abfrage um [schritt] weiter.
({Future<BridgeSetupInfo> Function() info, DateTime Function() jetzt}) _box(List<Object> antworten, {int schritt = 2}) {
  var n = 0;
  var t = DateTime(2026);
  return (
    info: () async {
      final a = antworten[n < antworten.length ? n : antworten.length - 1];
      n++;
      t = t.add(Duration(seconds: schritt));
      if (a is Exception) throw a;
      return a as BridgeSetupInfo;
    },
    jetzt: () => t,
  );
}

Future<void> _warte(({Future<BridgeSetupInfo> Function() info, DateTime Function() jetzt}) b) =>
    warteAufWps(b.info, takt: Duration.zero, jetzt: b.jetzt);

Matcher _fehler(ProvisioningError e) =>
    throwsA(isA<ProvisioningException>().having((x) => x.error, 'error', e));

void main() {
  test('Taste gedrückt → verbunden', () async {
    await _warte(_box([_i(), _i(wps: 'ok'), _i(wps: 'ok', verbunden: true)]));
  });

  test('Zeit abgelaufen / mehrere Router / Fehler', () async {
    expect(_warte(_box([_i(), _i(wps: 'timeout')])), _fehler(ProvisioningError.wpsTimeout));
    expect(_warte(_box([_i(wps: 'overlap')])), _fehler(ProvisioningError.wpsOverlap));
    expect(_warte(_box([_i(wps: 'failed')])), _fehler(ProvisioningError.wpsFailed));
  });

  test('ok, aber WLAN-Fehler → WLAN-Meldung statt „keine Taste“', () async {
    expect(_warte(_box([_i(wps: 'ok', fehler: 'auth')])), _fehler(ProvisioningError.wrongPassword));
    expect(_warte(_box([_i(wps: 'ok', fehler: 'not_found')])), _fehler(ProvisioningError.wifiNotFound));
    expect(_warte(_box([_i(wps: 'ok', fehler: 'other')])), _fehler(ProvisioningError.wifiFailed));
  });

  test('ok, aber 30 s nicht verbunden → wifiFailed', () async {
    expect(_warte(_box([_i(wps: 'ok')], schritt: 5)), _fehler(ProvisioningError.wifiFailed));
  });

  test('einzelne Bluetooth-Fehler werden übergangen, drei am Stück nicht', () async {
    final e = Exception('ble');
    await _warte(_box([e, e, _i(wps: 'ok', verbunden: true)]));
    expect(_warte(_box([e, e, e])), throwsA(isA<Exception>()));
  });

  test('Box antwortet nie mit Ergebnis → wpsTimeout', () async {
    expect(_warte(_box([_i()], schritt: 10)), _fehler(ProvisioningError.wpsTimeout));
  });

  test('Restzeit nach der Uhr', () async {
    final ticks = <int>[];
    final b = _box([_i(), _i(), _i(wps: 'ok', verbunden: true)], schritt: 10);
    await warteAufWps(b.info, takt: Duration.zero, jetzt: b.jetzt, onTick: ticks.add);
    expect(ticks, [120, 110, 100]);
  });
}
