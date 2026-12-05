// feat-001: Pinning gegen einen echten TLS-Server (127.0.0.1, selbstsigniertes Test-Zertifikat) und
// „kein Token über HTTP, wenn die Box TLS spricht“ (Review: vorher prüften die Tests nur URLs).
import 'dart:async';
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

  test('Box spricht TLS, Ziel noch ohne Abdruck: nichts über HTTP, Umstieg erholt sich ohne Neustart', () async {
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
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unreachable)),
    );
    // Fehlgeschlagener TLS-Test wird nicht dauerhaft gecacht → weiterer Versuch stößt Umstieg erneut an.
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unreachable)),
    );
    api.close();
    expect((httpAnfragen, umstieg), (0, 2));
  });

  test('negativer TLS-Test wird nicht dauerhaft gecacht (TTL und reconnect)', () async {
    var zeit = DateTime(2026, 1, 1, 12);
    String? probeAntwort;
    var probes = 0;
    var umstieg = 0;
    var httpAnfragen = 0;
    final api = HttpBridgeApi(
      const NetworkTarget(host: '192.168.178.82', token: 'geheim'),
      client: MockClient((r) async {
        httpAnfragen++;
        return http.Response('{}', 200);
      }),
      tlsProbe: (_) async {
        probes++;
        return probeAntwort;
      },
      onTlsAvailable: () => umstieg++,
      plainCheckTtl: const Duration(seconds: 30),
      now: () => zeit,
    );

    // 1. Box bootet / noch 0.6 → Probe liefert null, Anfrage geht per HTTP durch.
    await api.setTime(DateTime(2026));
    expect((probes, httpAnfragen), (1, 1));

    // 2. Innerhalb der kurzen TTL kein doppelter Probe.
    zeit = zeit.add(const Duration(seconds: 5));
    await api.setTime(DateTime(2026));
    expect((probes, httpAnfragen), (1, 2));

    // 3. Nach Ablauf der TTL (oder nach reconnect) erkennt die App TLS und sendet kein Klartext-Token mehr.
    probeAntwort = abdruck;
    zeit = zeit.add(const Duration(seconds: 30));
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unreachable)),
    );
    expect((probes, httpAnfragen, umstieg), (2, 2, 1));

    // 4. Auch reconnect() invalidiert ein kurz zuvor gecachtes negatives Ergebnis sofort.
    probeAntwort = null;
    await api.setTime(DateTime(2026));
    expect((probes, httpAnfragen), (3, 3));
    probeAntwort = abdruck;
    api.reconnect();
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unreachable)),
    );
    api.close();
    expect((probes, httpAnfragen, umstieg), (4, 3, 2));
  });

  test('403 {"error":"tls"} bei unverschlüsseltem Ziel stößt TLS-Umstieg an statt unauthorized', () async {
    var umstieg = 0;
    var probes = 0;
    String? probeAntwort;
    final api = HttpBridgeApi(
      const NetworkTarget(host: '192.168.178.82', token: 'geheim'),
      client: MockClient((r) async => http.Response(jsonEncode({'error': 'tls'}), 403)),
      tlsProbe: (_) async {
        probes++;
        return probeAntwort;
      },
      onTlsAvailable: () => umstieg++,
    );

    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unreachable)),
    );
    expect((probes, umstieg), (1, 1));

    // Durch 403 tls wurde der Cache invalidiert → nächste Anfrage prüft TLS erneut.
    probeAntwort = abdruck;
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unreachable)),
    );
    api.close();
    expect((probes, umstieg), (2, 2));
  });

  test('403 ohne Fehlercode tls bleibt unauthorized', () async {
    var umstieg = 0;
    final api = HttpBridgeApi(
      const NetworkTarget(host: '192.168.178.82', token: 'geheim'),
      client: MockClient((r) async => http.Response(jsonEncode({'error': 'network'}), 403)),
      tlsProbe: (_) async => null,
      onTlsAvailable: () => umstieg++,
    );
    await expectLater(
      api.setTime(DateTime(2026)),
      throwsA(isA<BridgeException>().having((e) => e.kind, 'kind', BridgeErrorKind.unauthorized)),
    );
    api.close();
    expect(umstieg, 0);
  });

  test('Live-Kanal plant nach TLS-Block einen Reconnect ein', () async {
    var probes = 0;
    final zweiterVersuch = Completer<void>();
    final api = HttpBridgeApi(
      const NetworkTarget(host: '192.168.178.82', token: 'geheim'),
      tlsProbe: (_) async {
        probes++;
        if (probes >= 2 && !zweiterVersuch.isCompleted) zweiterVersuch.complete();
        return abdruck;
      },
      onTlsAvailable: () {},
    );
    final sub = api.events().listen((_) {});
    await zweiterVersuch.future.timeout(const Duration(seconds: 5));
    await sub.cancel();
    api.close();
    expect(probes, greaterThanOrEqualTo(2));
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
