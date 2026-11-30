# Nur für Tests

Selbstsigniertes Zertifikat + Schlüssel für `test/tls_echt_test.dart` (lokaler TLS-Server auf 127.0.0.1).
Kein Geheimnis: wird nirgends sonst verwendet. Neu erzeugen:

    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout test_key.pem -out test_cert.pem -days 36500 -subj "/CN=Ruehrlink-Test/O=Nur fuer Tests"
