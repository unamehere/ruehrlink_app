import '../event_log.dart';
import '../models/models.dart';
import 'bridge_api.dart';
import 'http_bridge_api.dart';
import 'tls_pinning.dart';

/// Schon gekoppelte App, Ziel noch ohne Fingerabdruck: auf verschlüsselt umsteigen, ohne neu zu koppeln.
///
/// 1. Auf Port 8443 verschlüsselt verbinden und das vorgezeigte Zertifikat merken (der Token geht dabei nie
///    unverschlüsselt übers WLAN).
/// 2. Über genau diese Verbindung (schon mit dem gemerkten Abdruck festgenagelt) `GET /tls` mit Token: Die Box
///    muss denselben Abdruck nennen. Das fängt Verwechslungen ab, aber keinen aktiven Angreifer im WLAN genau in
///    diesem Moment (er könnte auch die Antwort fälschen) – Restrisiko „Trust on first use“, siehe
///    ruehrlink_esp/docs/architektur.md. Gegenüber dem Klartext-Token von 0.6 trotzdem ein Gewinn.
/// 3. Erst dann das neue Ziel zurückgeben – gespeichert wird also nur, was einmal verschlüsselt geklappt hat
///    (eine nach dem Update zurückgespielte Box sperrt so niemanden aus).
///
/// `null`: Box spricht kein TLS (≤ 0.6), Token fehlt oder etwas passt nicht → weiter wie bisher.
Future<NetworkTarget?> upgradeToTls(
  NetworkTarget target, {
  Future<String?> Function(String host, int port) probe = _probe,
  BridgeApi Function(NetworkTarget t) api = HttpBridgeApi.new,
}) async {
  if (target.secure || target.token == null) return null;
  final seen = await probe(target.host, tlsDefaultPort);
  if (seen == null) return null;
  final candidate = target.withTls(tlsDefaultPort, seen);
  final client = api(candidate);
  try {
    final info = await client.tlsInfo();
    if (info.sha256 != seen) {
      appEvents.add('verbindung', 'Verschlüsselung: Fingerabdruck widersprüchlich – bleibt unverschlüsselt');
      return null;
    }
    appEvents.add('verbindung', 'Verbindung jetzt verschlüsselt (Port ${info.port})');
    return target.withTls(info.port, seen);
  } on BridgeException catch (e) {
    appEvents.add('verbindung', 'Verschlüsselung noch nicht möglich (${e.kind.name})');
    return null;
  } finally {
    client.close();
  }
}

Future<String?> _probe(String host, int port) => probeTlsFingerprint(host, port: port);
