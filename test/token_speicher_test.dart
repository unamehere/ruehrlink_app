import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

// feat-001 (AC8): Token liegt im Keystore, nicht mehr im Einstellungs-JSON.
void main() {
  const alt = {'kind': 'network', 'host': '192.168.178.82', 'port': 80, 'token': 'abc', 'id': 'rl-1'};

  Future<(AppStorage, SharedPreferences, MemoryTokenStore)> einrichten(Map<String, Object> werte,
      [String? imStore]) async {
    SharedPreferences.setMockInitialValues(werte);
    final prefs = await SharedPreferences.getInstance();
    final store = MemoryTokenStore(imStore);
    return (AppStorage(prefs, tokens: store), prefs, store);
  }

  test('Token aus App 0.6 zieht beim Laden in den Keystore um', () async {
    final (s, prefs, store) = await einrichten({'bridge': jsonEncode(alt)});
    await s.loadToken();
    expect(store.token, 'abc');
    expect(jsonDecode(prefs.getString('bridge')!), isNot(contains('token')));
    expect((s.bridge! as NetworkTarget).token, 'abc');
  });

  test('Umzug ist idempotent, Token im Keystore gewinnt', () async {
    final (s, prefs, store) = await einrichten({'bridge': jsonEncode(alt)}, 'neu');
    await s.loadToken();
    await s.loadToken();
    expect(store.token, 'neu');
    expect((s.bridge! as NetworkTarget).token, 'neu');
    expect(jsonDecode(prefs.getString('bridge')!), isNot(contains('token')));
  });

  test('setBridge schreibt Token nur in den Keystore, TLS-Felder ins JSON', () async {
    final (s, prefs, store) = await einrichten({});
    await s.setBridge(const NetworkTarget(host: 'h', token: 't', tlsPort: 8443, tlsSha256: 'ff'));
    final json = jsonDecode(prefs.getString('bridge')!) as Map;
    expect(json, isNot(contains('token')));
    expect(json['tlsPort'], 8443);
    expect(json['tlsSha256'], 'ff');
    expect(store.token, 't');
    final b = s.bridge! as NetworkTarget;
    expect((b.token, b.secure), ('t', true));
  });

  test('clearBridge löscht auch den Token', () async {
    final (s, prefs, store) = await einrichten({}, 't');
    await s.loadToken();
    await s.clearBridge();
    expect(store.token, isNull);
    expect(prefs.getString('bridge'), isNull);
  });

  test('altes JSON ohne TLS-Felder bleibt lesbar', () {
    final t = BridgeTarget.fromJson(alt) as NetworkTarget;
    expect((t.tlsPort, t.tlsSha256, t.secure), (null, null, false));
  });
}
