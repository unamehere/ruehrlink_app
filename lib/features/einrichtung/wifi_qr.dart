/// WLAN-Zugangsdaten aus einem QR-Code (feat-004): Router-Aufkleber oder „WLAN teilen“ eines Handys.
///
/// Format (ZXing, von Android und den meisten Routern verwendet):
/// `WIFI:T:WPA;S:<ssid>;P:<passwort>;H:false;;` – Felder in beliebiger Reihenfolge, `\` maskiert `\ ; , : "`.
class WifiQr {
  const WifiQr({required this.ssid, this.password = '', this.hidden = false});

  final String ssid;

  /// Leer bei offenen Netzen (`T:nopass`).
  final String password;
  final bool hidden;

  /// `null`, wenn [text] kein WLAN-QR-Code ist (z. B. das Etikett des Rührlinks oder eine Webadresse).
  static WifiQr? parse(String text) {
    final t = text.trim();
    if (!t.toUpperCase().startsWith('WIFI:')) return null;
    final felder = <String, String>{};
    final buf = StringBuffer();
    String? key;
    var escape = false;
    for (final ch in t.substring(5).split('')) {
      if (escape) {
        buf.write(ch);
        escape = false;
      } else if (ch == r'\') {
        escape = true;
      } else if (key == null && ch == ':') {
        key = buf.toString().toUpperCase();
        buf.clear();
      } else if (ch == ';') {
        if (key != null) felder.putIfAbsent(key, () => buf.toString());
        key = null;
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    if (key != null) felder.putIfAbsent(key, () => buf.toString());

    String ohneAnf(String v) =>
        v.length >= 2 && v.startsWith('"') && v.endsWith('"') ? v.substring(1, v.length - 1) : v;
    final ssid = ohneAnf(felder['S'] ?? '');
    if (ssid.isEmpty) return null;
    final typ = (felder['T'] ?? '').toLowerCase();
    // Firmen-WLAN mit Benutzername (EAP) kann der Rührlink nicht – lieber ablehnen als falsch verbinden.
    if (typ.contains('eap') || felder.containsKey('E') || felder.containsKey('I')) return null;
    return WifiQr(
      ssid: ssid,
      password: typ == 'nopass' ? '' : ohneAnf(felder['P'] ?? ''),
      hidden: (felder['H'] ?? '').toLowerCase() == 'true',
    );
  }
}
