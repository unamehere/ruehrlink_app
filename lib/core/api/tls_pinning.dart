import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Port der verschlüsselten API (Rührlink ab 0.7). 443 gehört dem Server für die Kenwood-Maschine.
const tlsDefaultPort = 8443;

/// SHA-256 eines Zertifikats (DER) als Hex – so steht der Fingerabdruck im Ziel und in `GET /tls`.
String certSha256(List<int> der) => sha256.convert(der).toString();

/// Passt das Zertifikat zum gespeicherten Fingerabdruck? Groß/Klein egal, sonst exakt.
bool certMatches(List<int> der, String expectedHex) =>
    certSha256(der) == expectedHex.toLowerCase();

/// [HttpClient], der genau ein Zertifikat akzeptiert. Die Box hat ein selbstsigniertes Zertifikat – die
/// normale Prüfung schlägt daher immer fehl und landet hier; alles außer dem gemerkten Abdruck wird abgelehnt.
/// [onMismatch] meldet einen falschen Abdruck (anderes Gerät oder zurückgesetzte Box).
HttpClient pinnedHttpClient(
  String expectedHex, {
  Duration? connectionTimeout,
  void Function()? onMismatch,
}) {
  final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = connectionTimeout
    ..badCertificateCallback = (cert, host, port) {
      final ok = certMatches(cert.der, expectedHex);
      if (!ok) onMismatch?.call();
      return ok;
    };
  return client;
}

/// Erster Kontakt mit einer Box, deren Abdruck die App noch nicht kennt: verschlüsselt verbinden und das
/// vorgezeigte Zertifikat merken („Trust on first use“). `null`, wenn auf dem Port niemand TLS spricht
/// (Box ≤ 0.6) – dann bleibt es bei HTTP. Danach muss `GET /tls` über genau diese Verbindung denselben Abdruck
/// liefern, erst dann wird er gespeichert.
Future<String?> probeTlsFingerprint(
  String host, {
  int port = tlsDefaultPort,
  Duration timeout = const Duration(seconds: 4),
}) async {
  String? seen;
  try {
    final socket = await SecureSocket.connect(
      host,
      port,
      context: SecurityContext(withTrustedRoots: false),
      timeout: timeout,
      onBadCertificate: (cert) {
        seen = certSha256(cert.der);
        return true;
      },
    );
    seen ??= socket.peerCertificate == null ? null : certSha256(socket.peerCertificate!.der);
    socket.destroy();
    return seen;
  } on Exception {
    return null;
  }
}
