// feat-001: Pinning gegen einen echten TLS-Server (127.0.0.1, selbstsigniertes Test-Zertifikat) und
// „kein Token über HTTP, wenn die Box TLS spricht“ (Review: vorher prüften die Tests nur URLs).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/http_bridge_api.dart';
import 'package:ruehrlink/core/api/tls_pinning.dart';
import 'package:ruehrlink/core/models/models.dart';

const _dir = 'test/fixtures/tls';

void main() {
  late HttpServer server;
  late String abdruck;
  final anfragen = <String>[];

  setUpAll(() async {
    final cert = File('$_dir/test_cert.pem').readAsBytesSync();
    final ctx = SecurityContext()
      ..useCertificateChainBytes(cert)
      ..usePrivateKeyBytes(File('$_dir/test_key.pem').readAsBytesSync());
    server = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, ctx);
    server.listen((req) {
      anfragen.add('${req.method} ${req.uri.path} ${req.headers.value('authorization') ?? '-'}');
      req.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(req.uri.path.endsWith('/tls') ? {'port': server.port, 'sha256': abdruck} : {}))
        ..close();
    });
    // Abdruck so bestimmen wie die App: erster Kontakt
    abdruck = (await probeTlsFingerprint('127.0.0.1', port: server.port))!;
  });

  tearDownAll(() => server.close(force: true));
  setUp(anfragen.clear);

  NetworkTarget ziel(String sha) =>
      NetworkTarget(host: '127.0.0.1', token: 'geheim', tlsPort: server.port, tlsSha256: sha);

  test('erster Kontakt liefert den SHA-256 des Zertifikats', () {
    expect(abdruck, hasLength(64));
  });

  test('richtiger Abdruck: Anfrage geht verschlüsselt durch (AC1)', () async {
    final api = HttpBridgeApi(ziel(abdruck));
    await api.setTime(DateTime(2026));
    expect(await api.tlsInfo(), (port: server.port, sha256: abdruck));
    api.close();
    expect(anfragen, ['POST /api/v1/time Bearer geheim', 'GET /api/v1/tls Bearer geheim']);
  });

  test('falscher Abdruck: keine Anfrage erreicht den Server, Fehler identity (AC3)', () async {
    final api = HttpBridgeApi(ziel('0' * 64));
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.identity)),
    );
    api.close();
    expect(anfragen, isEmpty, reason: 'Token darf nicht beim falschen Gegenüber landen');
  });

  test('Box spricht TLS, Ziel noch ohne Abdruck: nichts über HTTP, Umstieg angestoßen', () async {
    var umstieg = 0;
    var httpAnfragen = 0;
    final api = HttpBridgeApi(
      const NetworkTarget(host: '192.168.178.82', token: 'geheim'),
      client: MockClient((r) async {
        httpAnfragen++;
        return http.Response('{}', 200);
      }),
      tlsProbe: (_) async => abdruck,
      onTlsAvailable: () => umstieg++,
    );
    await expectLater(api.setTime(DateTime(2026)), throwsA(isA<BridgeException>()));
    await expectLater(api.setTime(DateTime(2026)), throwsA(isA<BridgeException>()));
    api.close();
    expect((httpAnfragen, umstieg), (0, 1));
  });

  test('Box ohne TLS (≤ 0.6): wie bisher über HTTP', () async {
    var httpAnfragen = 0;
    final api = HttpBridgeApi(
      const NetworkTarget(host: '192.168.178.82', token: 'geheim'),
      client: MockClient((r) async {
        httpAnfragen++;
        return http.Response('{}', 200);
      }),
      tlsProbe: (_) async => null,
    );
    await api.setTime(DateTime(2026));
    api.close();
    expect(httpAnfragen, 1);
  });
}
