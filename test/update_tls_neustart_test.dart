// Update 0.6 → 0.7: Nach dem Neustart spricht die Box nur noch TLS. Die App muss das in der
// Warteschleife nach dem Upload erkennen (jede Runde liest `bridgeApiProvider` frisch, siehe
// `UpdatePage._waitForRestart`) – statt bis zum Zeitlimit von 90 s auf HTTP zu warten.
//
// Die Update-Seite selbst kommt im Test nicht bis „Neustart“ (dafür bräuchte es eine signierte
// Update-Datei, der Schlüssel liegt nie im Repo). Geprüft wird daher genau der Baustein, auf den
// sich die Schleife verlässt – gegen echte Server auf 127.0.0.1: alte Box (HTTP) geht weg,
// neue Box (TLS, Test-Zertifikat) kommt.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/http_bridge_api.dart';
import 'package:ruehrlink/core/api/tls_pinning.dart';
import 'package:ruehrlink/core/api/tls_upgrade.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/token_store.dart';
import 'package:ruehrlink/features/mehr/update_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _dir = 'test/fixtures/tls';

void main() {
  test(
    'Neustart auf TLS wird in Sekunden erkannt, nicht erst nach 90 s',
    () async {
      // Alte Box: 0.6.1, nur HTTP.
      final alt = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final altAnfragen = <String>[];
      alt.listen((req) {
        altAnfragen.add(req.uri.path);
        req.response
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'id': 'rl',
              'name': 'Rührlink',
              'fw': '0.6.1',
              'api': 1,
            }),
          )
          ..close();
      });

      SharedPreferences.setMockInitialValues({
        'bridge': jsonEncode(
          NetworkTarget(
            host: '127.0.0.1',
            port: alt.port,
            name: 'Rührlink',
          ).toJson(),
        ),
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = AppStorage(prefs, tokens: MemoryTokenStore('geheim'));
      await storage.loadToken();

      HttpServer? neu;
      String? abdruck;
      final c = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          // Erster Kontakt auf dem TLS-Port: vor dem Update niemand da, danach die neue Box.
          tlsProbeProvider.overrideWithValue(
            (host) async =>
                neu == null ? null : probeTlsFingerprint(host, port: neu.port),
          ),
          tlsUpgradeProvider.overrideWith(
            (ref) =>
                (t) => upgradeToTls(
                  t,
                  probe: (host, _) async => neu == null
                      ? null
                      : probeTlsFingerprint(host, port: neu.port),
                  // Im Test lauscht die neue Box nicht auf 8443, sondern auf einem freien Port.
                  api: (k) => HttpBridgeApi(k.withTls(neu!.port, k.tlsSha256!)),
                ),
          ),
        ],
      );
      addTearDown(() async {
        c.dispose();
        await alt.close(force: true);
        await neu?.close(force: true);
      });

      // Vor dem Update: unverschlüsselt, Box antwortet mit 0.6.1.
      final vorher = c.read(bridgeApiProvider);
      expect((vorher as HttpBridgeApi).target.secure, isFalse);
      expect((await vorher.info()).fw, '0.6.1');

      // Upload fertig, Box startet neu: HTTP weg, kurz darauf TLS mit 0.7.0.
      await alt.close(force: true);
      altAnfragen.clear();
      final ctx = SecurityContext()
        ..useCertificateChainBytes(
          File('$_dir/test_cert.pem').readAsBytesSync(),
        )
        ..usePrivateKeyBytes(File('$_dir/test_key.pem').readAsBytesSync());
      final tls = neu = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        ctx,
      );
      tls.listen((req) {
        req.response
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(
              req.uri.path.endsWith('/tls')
                  ? {'port': tls.port, 'sha256': abdruck}
                  : {
                      'id': 'rl',
                      'name': 'Rührlink',
                      'fw': '0.7.0',
                      'api': 2,
                      'features': ['tls', 'ota'],
                    },
            ),
          )
          ..close();
      });
      abdruck = await probeTlsFingerprint('127.0.0.1', port: tls.port);

      // Wie die Warteschleife nach dem Upload: jede Runde frisch lesen, bei Fehlern kurz warten.
      final uhr = Stopwatch()..start();
      BridgeInfo? danach;
      var runden = 0;
      while (uhr.elapsed < UpdatePage.restartTimeout && danach == null) {
        runden++;
        final api = c.read(bridgeApiProvider);
        try {
          danach = await api.info();
        } on BridgeException {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
      }

      expect(danach?.fw, '0.7.0');
      expect(
        uhr.elapsed,
        lessThan(const Duration(seconds: 15)),
        reason: 'nicht bis zum Zeitlimit warten',
      );
      expect(runden, lessThan(20));
      final jetzt = c.read(bridgeApiProvider) as HttpBridgeApi;
      expect(
        jetzt,
        isNot(same(vorher)),
        reason: 'neue Instanz nach dem Umstieg',
      );
      expect(jetzt.target.secure, isTrue);
      expect(jetzt.target.tlsPort, tls.port);
      expect(
        (storage.bridge as NetworkTarget?)?.secure,
        isTrue,
        reason: 'verschlüsseltes Ziel gespeichert',
      );
      expect(altAnfragen, isEmpty);
    },
  );
}
