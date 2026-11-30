import 'json.dart';

/// Mit welcher Brücke spricht die App? Wird lokal gespeichert.
sealed class BridgeTarget {
  const BridgeTarget();

  factory BridgeTarget.fromJson(Json json) => json['kind'] == 'network'
      ? NetworkTarget(
          host: readString(json['host']),
          port: readInt(json['port'], 80),
          token: json['token'] as String?,
          id: json['id'] as String?,
          name: json['name'] as String?,
          tlsPort: json['tlsPort'] is num ? (json['tlsPort'] as num).toInt() : null,
          tlsSha256: json['tlsSha256'] as String?,
        )
      : const DemoTarget();

  Json toJson();
}

/// Demo-Modus: simulierte Brücke im Handy, für Entwicklung und Vorführung.
class DemoTarget extends BridgeTarget {
  const DemoTarget();

  @override
  Json toJson() => {'kind': 'demo'};
}

/// Echte Brücke im Heim-WLAN.
class NetworkTarget extends BridgeTarget {
  const NetworkTarget({
    required this.host,
    this.port = 80,
    this.token,
    this.id,
    this.name,
    this.tlsPort,
    this.tlsSha256,
  });

  final String host;
  final int port;

  /// Zugangs-Token aus Bluetooth-Einrichtung oder bestätigter
  /// Kopplungsanfrage (`POST /api/v1/pair`).
  final String? token;
  final String? id;
  final String? name;

  /// Port der verschlüsselten API (Rührlink ab 0.7, `GET /tls`); `null` = noch unverschlüsselt.
  final int? tlsPort;

  /// SHA-256 des Box-Zertifikats (64 Hex-Zeichen). Ist er bekannt, spricht die App nur noch
  /// verschlüsselt mit genau diesem Zertifikat – kein Rückfall auf HTTP (Schutz vor Herabstufung).
  final String? tlsSha256;

  /// Verschlüsselt, sobald Port und Fingerabdruck bekannt sind.
  bool get secure => tlsPort != null && tlsSha256 != null;

  NetworkTarget copyWith({String? host, int? port, String? token, int? tlsPort, String? tlsSha256}) =>
      NetworkTarget(
        host: host ?? this.host,
        port: port ?? this.port,
        token: token ?? this.token,
        id: id,
        name: name,
        tlsPort: tlsPort ?? this.tlsPort,
        tlsSha256: tlsSha256 ?? this.tlsSha256,
      );

  NetworkTarget withToken(String token) => copyWith(token: token);

  NetworkTarget withTls(int port, String sha256) => copyWith(tlsPort: port, tlsSha256: sha256);

  /// Ohne Token – so landet das Ziel in den normalen Einstellungen; der Token liegt im Keystore.
  NetworkTarget withoutToken() => NetworkTarget(
    host: host,
    port: port,
    id: id,
    name: name,
    tlsPort: tlsPort,
    tlsSha256: tlsSha256,
  );

  @override
  Json toJson() => {
    'kind': 'network',
    'host': host,
    'port': port,
    if (token != null) 'token': token,
    if (id != null) 'id': id,
    if (name != null) 'name': name,
    if (tlsPort != null) 'tlsPort': tlsPort,
    if (tlsSha256 != null) 'tlsSha256': tlsSha256,
  };
}
