import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/http_bridge_api.dart';
import 'package:ruehrlink/core/api/tls_pinning.dart';
import 'package:ruehrlink/core/api/tls_upgrade.dart';
import 'package:ruehrlink/core/models/models.dart';

// feat-001: verschlüsselte Verbindung mit festgelegtem Fingerabdruck.
void main() {
  final der = utf8.encode('zertifikat');
  final abdruck = certSha256(der);
  final andere = 'f' * 64;
  const alt = NetworkTarget(host: '192.168.178.82', token: 't');

  group('Fingerabdruck', () {
    test('passt nur exakt (Groß/Klein egal)', () {
      expect(certMatches(der, abdruck), isTrue);
      expect(certMatches(der, abdruck.toUpperCase()), isTrue);
      expect(certMatches(der, andere), isFalse);
      expect(certMatches(utf8.encode('anderes'), abdruck), isFalse);
    });
  });

  group('HttpBridgeApi', () {
    Future<Uri> ersteAnfrage(NetworkTarget t) async {
      late Uri uri;
      final api = HttpBridgeApi(
        t,
        client: MockClient((r) async {
          uri = r.url;
          return http.Response('{}', 200);
        }),
      );
      await api.setTime(DateTime(2026));
      api.close();
      return uri;
    }

    test('mit Abdruck nur https auf dem TLS-Port (AC1)', () async {
      final uri = await ersteAnfrage(alt.withTls(8443, abdruck));
      expect((uri.scheme, uri.port), ('https', 8443));
    });

    test('ohne Abdruck wie bisher http auf Port 80 (Box ≤ 0.6)', () async {
      final uri = await ersteAnfrage(alt);
      expect((uri.scheme, uri.port), ('http', 80));
    });

    test('GET /tls liefert Port und Abdruck', () async {
      final api = HttpBridgeApi(
        alt.withTls(8443, abdruck),
        client: MockClient((r) async => http.Response(jsonEncode({'port': 8443, 'sha256': abdruck.toUpperCase()}), 200)),
      );
      expect(await api.tlsInfo(), (port: 8443, sha256: abdruck));
      api.close();
    });
  });

  group('Umstieg ohne Neukoppeln (AC4)', () {
    BridgeApi Function(NetworkTarget) fake(String sha, {bool fehler = false}) => (t) => HttpBridgeApi(
      t,
      client: MockClient((r) async {
        expect(r.url.scheme, 'https', reason: 'Token nie über HTTP');
        if (fehler) return http.Response('', 404);
        return http.Response(jsonEncode({'port': 8443, 'sha256': sha}), 200);
      }),
    );

    test('Box mit TLS: Ziel bekommt Port und Abdruck', () async {
      final up = await upgradeToTls(alt, probe: (_, _) async => abdruck, api: fake(abdruck));
      expect((up?.tlsPort, up?.tlsSha256, up?.token), (8443, abdruck, 't'));
    });

    test('Box nennt anderen Abdruck als vorgezeigt → bleibt unverschlüsselt', () async {
      expect(await upgradeToTls(alt, probe: (_, _) async => abdruck, api: fake(andere)), isNull);
    });

    test('Box ohne TLS (≤ 0.6) → bleibt unverschlüsselt', () async {
      expect(await upgradeToTls(alt, probe: (_, _) async => null, api: fake(abdruck)), isNull);
    });

    test('Box antwortet auf /tls nicht → bleibt unverschlüsselt', () async {
      expect(await upgradeToTls(alt, probe: (_, _) async => abdruck, api: fake(abdruck, fehler: true)), isNull);
    });

    test('schon verschlüsselt oder ohne Token → nichts zu tun', () async {
      var probiert = false;
      Future<String?> probe(String _, int _) async {
        probiert = true;
        return abdruck;
      }

      expect(await upgradeToTls(alt.withTls(8443, abdruck), probe: probe), isNull);
      expect(await upgradeToTls(const NetworkTarget(host: 'h'), probe: probe), isNull);
      expect(probiert, isFalse);
    });
  });
}
