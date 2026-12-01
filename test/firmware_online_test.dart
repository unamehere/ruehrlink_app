// feat-006: Rührlink-Updates auf Knopfdruck bei GitHub suchen.
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/update/firmware.dart';
import 'package:ruehrlink/core/update/firmware_online.dart';
import 'package:ruehrlink/features/kochen/programs.dart';
import 'package:ruehrlink/features/mehr/update_page.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> _rel(String tag, {bool pre = false, bool draft = false, bool rlfw = true}) => {
  'tag_name': tag,
  'prerelease': pre,
  'draft': draft,
  'body': '### Behoben\n- **Wichtig:** etwas `repariert`',
  'assets': [
    if (rlfw)
      {
        'name': 'ruehrlink-${tag.substring(4)}.rlfw',
        'size': 1900000,
        'browser_download_url': 'https://github.com/unamehere/ruehrlink_esp/releases/download/$tag/x.rlfw',
      },
    {'name': 'werkbank.zip', 'size': 1, 'browser_download_url': 'https://github.com/x'},
  ],
};

FirmwareOnline _online(List<Map<String, Object?>> releases, {int status = 200, List<Uri>? aufrufe}) =>
    FirmwareOnline(
      MockClient((r) async {
        aufrufe?.add(r.url);
        if (r.url.path.endsWith('.rlfw')) return http.Response('kein rlfw', 200);
        return http.Response(jsonEncode(releases), status);
      }),
    );

void main() {
  group('Abfrage', () {
    test('neueste fertige Version, Testversionen/Entwürfe/ohne Datei ausgelassen (AC8)', () async {
      final f = await _online([
        _rel('fw-v0.6.1'),
        _rel('fw-v0.7.0-rc.1', pre: true),
        _rel('fw-v0.7.0-rc.2'), // nicht als Pre-Release markiert, aber -rc
        _rel('fw-v0.8.0', draft: true),
        _rel('fw-v0.7.1', rlfw: false),
        _rel('fw-v0.7.0'),
        _rel('v0.9.0'), // App-Release, keine Firmware
      ]).neueste();
      expect(f!.version, '0.7.0');
      expect(f.notes, 'Behoben\n- Wichtig: etwas repariert');
      expect(f.url.host, 'github.com');
    });

    test('nichts Passendes → null; GitHub-Fehler → Ausnahme (AC6)', () async {
      expect(await _online([_rel('fw-v0.7.0-rc.1', pre: true)]).neueste(), isNull);
      expect(_online([], status: 403).neueste(), throwsA(isA<FirmwareOnlineException>()));
      expect(
        FirmwareOnline(MockClient((_) async => throw http.ClientException('offline'))).neueste(),
        throwsA(isA<FirmwareOnlineException>()),
      );
    });

    test('lädt nur von GitHub', () async {
      final o = _online([]);
      final fremd = OnlineFirmware(version: '1', notes: '', url: Uri.parse('https://example.com/x.rlfw'), size: 1);
      expect(o.laden(fremd), throwsA(isA<FirmwareOnlineException>()));
    });
  });

  group('Seite', () {
    late List<Uri> aufrufe;

    Future<void> zeige(
      WidgetTester tester,
      List<Map<String, Object?>> releases, {
      bool schonBestaetigt = false,
      int status = 200,
    }) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({if (schonBestaetigt) 'updateCheckOk': true});
      final prefs = await SharedPreferences.getInstance();
      aufrufe = [];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStorageProvider.overrideWithValue(AppStorage(prefs)),
            firmwareOnlineProvider.overrideWithValue(_online(releases, status: status, aufrufe: aufrufe)),
            bridgeInfoProvider.overrideWith(
              (ref) async => const BridgeInfo(
                id: 'rl',
                name: 'Rührlink',
                fw: '0.6.1',
                api: 2,
                features: {'ota', 'tls'},
              ),
            ),
            bundledFirmwareProvider.overrideWith((ref) async => null),
            applianceStatusProvider.overrideWith((ref) => const Stream.empty()),
            sequenceProvider.overrideWith((ref) => const Stream.empty()),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: const UpdatePage(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> tippe(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('keine Verbindung vor dem Tippen; erst Hinweis, dann neue Version (AC1, AC2, AC7)', (tester) async {
      await zeige(tester, [_rel('fw-v0.7.0')]);
      expect(aufrufe, isEmpty);
      await tippe(tester, find.text('Nach Rührlink-Update suchen'));
      expect(find.textContaining('einmal kurz mit GitHub'), findsOneWidget);
      expect(aufrufe, isEmpty, reason: 'erst nach Bestätigung');
      await tippe(tester, find.text('Suchen'));
      expect(aufrufe, hasLength(1));
      expect(find.text('Neue Firmware 0.7.0'), findsOneWidget);
      expect(find.text('Herunterladen und prüfen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Hinweis nur beim ersten Mal; aktuell → Meldung (AC5)', (tester) async {
      await zeige(tester, [_rel('fw-v0.6.1')], schonBestaetigt: true);
      await tippe(tester, find.text('Nach Rührlink-Update suchen'));
      expect(find.textContaining('einmal kurz mit GitHub'), findsNothing);
      expect(find.text('Dein Rührlink ist aktuell (0.6.1).'), findsOneWidget);
    });

    testWidgets('GitHub nicht erreichbar → Hinweis (AC6)', (tester) async {
      await zeige(tester, [], schonBestaetigt: true, status: 503);
      await tippe(tester, find.text('Nach Rührlink-Update suchen'));
      expect(find.textContaining('Keine Verbindung zu GitHub'), findsOneWidget);
      expect(find.text('Nach Rührlink-Update suchen'), findsOneWidget, reason: 'nochmal versuchen geht');
    });

    testWidgets('geladene Datei geht durch die normale Prüfung (AC3)', (tester) async {
      await zeige(tester, [_rel('fw-v0.7.0')], schonBestaetigt: true);
      await tippe(tester, find.text('Nach Rührlink-Update suchen'));
      await tippe(tester, find.text('Herunterladen und prüfen'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(aufrufe.last.path, endsWith('.rlfw'));
      // „kein rlfw“ ist keine gültige Update-Datei → dieselbe Meldung wie beim Update per Datei.
      expect(find.textContaining('keine Rührlink-Update-Datei'), findsOneWidget);
    });
  });
}
