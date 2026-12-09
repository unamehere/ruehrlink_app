// Strikt lokal: Android darf keine App-Daten (Zugangsdaten, Einstellungen, Rezepte) in
// Cloud-Backups oder bei der Übertragung auf ein neues Gerät mitnehmen.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _manifest = 'android/app/src/main/AndroidManifest.xml';
const _regeln = 'android/app/src/main/res/xml/data_extraction_rules.xml';

/// Die Attribute des `<application …>`-Tags.
String _applicationTag(String xml) {
  final m = RegExp(r'<application\b[^>]*>', dotAll: true).firstMatch(xml);
  expect(m, isNotNull, reason: '<application> fehlt im Manifest');
  return m!.group(0)!;
}

/// Inhalt eines Abschnitts wie `<cloud-backup>…</cloud-backup>`.
String _abschnitt(String xml, String name) {
  final m = RegExp('<$name>(.*?)</$name>', dotAll: true).firstMatch(xml);
  expect(m, isNotNull, reason: '<$name> fehlt in $_regeln');
  return m!.group(1)!;
}

void main() {
  test('Manifest: Backup aus, alte Backup-Regeln aus, neue Regeln verknüpft', () {
    final app = _applicationTag(File(_manifest).readAsStringSync());
    expect(app, contains('android:allowBackup="false"'));
    expect(app, contains('android:fullBackupContent="false"'));
    expect(
      app,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
  });

  test('Kein anderes Manifest (debug/profile) schaltet Backup wieder ein', () {
    final manifeste = Directory('android/app/src')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('AndroidManifest.xml'));
    for (final f in manifeste) {
      final xml = f.readAsStringSync();
      expect(
        xml,
        isNot(contains('android:allowBackup="true"')),
        reason: f.path,
      );
      expect(
        xml,
        isNot(contains('tools:replace="android:allowBackup')),
        reason: f.path,
      );
    }
  });

  test('Regeln (Android 12+): Cloud-Backup und Geräteübertragung schließen alles aus', () {
    final xml = File(_regeln).readAsStringSync();
    expect(xml, contains('<data-extraction-rules>'));
    for (final teil in ['cloud-backup', 'device-transfer']) {
      final inhalt = _abschnitt(xml, teil);
      expect(inhalt, isNot(contains('<include')), reason: teil);
      for (final domain in [
        'root',
        'file',
        'database',
        'sharedpref',
        'external',
      ]) {
        expect(
          inhalt,
          contains('<exclude domain="$domain" path="." />'),
          reason: '$teil: $domain',
        );
      }
    }
  });
}
