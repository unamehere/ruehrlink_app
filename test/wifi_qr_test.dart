// feat-004: WLAN-QR-Codes lesen (AC1–AC3).
import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/features/einrichtung/wifi_qr.dart';

void main() {
  test('Android „WLAN teilen“', () {
    final q = WifiQr.parse('WIFI:S:FRITZ!Box 7590 XY;T:WPA;P:geheim123;H:false;;')!;
    expect((q.ssid, q.password, q.hidden), ('FRITZ!Box 7590 XY', 'geheim123', false));
  });

  test('Felder in anderer Reihenfolge, Kleinschreibung des Präfixes', () {
    final q = WifiQr.parse('wifi:T:SAE;P:pw;S:Heim;;')!;
    expect((q.ssid, q.password), ('Heim', 'pw'));
  });

  test('maskierte Sonderzeichen in Netzname und Passwort', () {
    final q = WifiQr.parse(r'WIFI:S:My\;Net\:1;T:WPA;P:a\\b\;c\,d\"e;;')!;
    expect((q.ssid, q.password), ('My;Net:1', r'a\b;c,d"e'));
  });

  test('offenes Netz und verstecktes Netz', () {
    expect(WifiQr.parse('WIFI:S:Gast;T:nopass;P:egal;;')!.password, '');
    expect(WifiQr.parse('WIFI:S:Versteckt;T:WPA;P:x;H:true;;')!.hidden, isTrue);
  });

  test('Doppelpunkt im Passwort bleibt erhalten', () {
    expect(WifiQr.parse('WIFI:S:a;P:http://x;;')!.password, 'http://x');
  });

  test('kein WLAN-QR → null (AC3)', () {
    expect(WifiQr.parse('{"ver":"v1","name":"Ruehrlink-A1E8","pop":"abc"}'), isNull);
    expect(WifiQr.parse('https://ruehrlink.de'), isNull);
    expect(WifiQr.parse('WIFI:T:WPA;P:ohne-ssid;;'), isNull);
    expect(WifiQr.parse(''), isNull);
  });

  test('Review: Anführungszeichen und Firmen-WLAN (EAP)', () {
    final q = WifiQr.parse('WIFI:S:"Heim";T:WPA;P:"pw";;')!;
    expect((q.ssid, q.password), ('Heim', 'pw'));
    expect(WifiQr.parse('WIFI:S:Firma;T:WPA2-EAP;E:PEAP;I:user;P:x;;'), isNull);
  });
}
