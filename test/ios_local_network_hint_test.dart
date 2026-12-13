// bf-019: iOS-Hinweis auf die Freigabe „Lokales Netzwerk“ bei ausbleibender Verbindung oder Suche.
import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/discovery/bridge_discovery.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/token_store.dart';
import 'package:ruehrlink/features/maschine/live_status_band.dart';
import 'package:ruehrlink/features/mehr/ios_local_network_hint.dart';
import 'package:ruehrlink/features/mehr/verbindung_page.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simulierte Brücke, deren Statusabfrage fehlschlägt, bis manuell ein [StatusEvent] gesendet wird.
class _UnerreichbarApi extends FakeBridgeApi {
  _UnerreichbarApi({
    this.fehler = const BridgeException(BridgeErrorKind.unreachable),
  }) : super(latency: Duration.zero);

  final BridgeException fehler;
  final _ctrl = StreamController<BridgeEvent>.broadcast();

  @override
  Future<BridgeInfo> info() async => throw fehler;

  @override
  Future<ApplianceStatus> state() async => throw fehler;

  @override
  Stream<BridgeEvent> events() => _ctrl.stream;

  void sendeStatus(ApplianceStatus status) => _ctrl.add(StatusEvent(status));

  @override
  void close() {
    unawaited(_ctrl.close());
    super.close();
  }
}

class _SteuerbareSuche implements BridgeDiscovery {
  final controller = StreamController<List<DiscoveredBridge>>.broadcast();

  @override
  Stream<List<DiscoveredBridge>> scan() => controller.stream;

  void close() => unawaited(controller.close());
}

Future<AppStorage> _networkStorage() async {
  final ziel = const NetworkTarget(
    host: '192.168.178.50',
    name: 'Rührlink',
  ).withTls(8443, 'a' * 64);
  SharedPreferences.setMockInitialValues({
    'bridge': jsonEncode(ziel.withoutToken().toJson()),
  });
  final prefs = await SharedPreferences.getInstance();
  final storage = AppStorage(prefs, tokens: MemoryTokenStore('t'));
  await storage.loadToken();
  return storage;
}

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void main() {
  group('iosUnreachableHintProvider', () {
    test(
      'iOS: erscheint nach Wartezeit bei Unerreichbarkeit und verschwindet bei Verbindung',
      () async {
        final storage = await _networkStorage();
        final api = _UnerreichbarApi();
        addTearDown(api.close);
        final c = ProviderContainer(
          overrides: [
            appStorageProvider.overrideWithValue(storage),
            bridgeApiProvider.overrideWithValue(api),
            targetPlatformProvider.overrideWithValue(TargetPlatform.iOS),
            iosLocalNetworkDelayProvider.overrideWithValue(
              const Duration(milliseconds: 50),
            ),
          ],
        );
        addTearDown(c.dispose);
        c.listen(iosUnreachableHintProvider, (_, _) {});
        expect(c.read(iosUnreachableHintProvider), isFalse);

        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(c.read(iosUnreachableHintProvider), isTrue);

        api.sendeStatus(ApplianceStatus.disconnected.copyWith(connected: true));
        await Future<void>.delayed(Duration.zero);
        expect(c.read(iosUnreachableHintProvider), isFalse);
      },
    );

    test('Android: kein Hinweis trotz Unerreichbarkeit', () async {
      final storage = await _networkStorage();
      final api = _UnerreichbarApi();
      addTearDown(api.close);
      final c = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          bridgeApiProvider.overrideWithValue(api),
          targetPlatformProvider.overrideWithValue(TargetPlatform.android),
          iosLocalNetworkDelayProvider.overrideWithValue(
            const Duration(milliseconds: 50),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(iosUnreachableHintProvider, (_, _) {});

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(c.read(iosUnreachableHintProvider), isFalse);
    });

    test('iOS: Zertifikatsfehler löst keinen Lokales-Netzwerk-Hinweis aus', () async {
      final storage = await _networkStorage();
      final api = _UnerreichbarApi(
        fehler: const BridgeException(BridgeErrorKind.identity),
      );
      addTearDown(api.close);
      final c = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          bridgeApiProvider.overrideWithValue(api),
          targetPlatformProvider.overrideWithValue(TargetPlatform.iOS),
          iosLocalNetworkDelayProvider.overrideWithValue(
            const Duration(milliseconds: 50),
          ),
        ],
      );
      addTearDown(c.dispose);
      c.listen(iosUnreachableHintProvider, (_, _) {});

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(c.read(iosUnreachableHintProvider), isFalse);
    });
  });

  testWidgets('LiveStatusBand zeigt auf iOS Hinweis + Knopf und blendet bei Verbindung aus', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 780)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final storage = await _networkStorage();
    final api = _UnerreichbarApi();
    addTearDown(api.close);
    var settingsCalls = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          bridgeApiProvider.overrideWithValue(api),
          targetPlatformProvider.overrideWithValue(TargetPlatform.iOS),
          iosLocalNetworkDelayProvider.overrideWithValue(
            const Duration(milliseconds: 50),
          ),
          openAppSettingsProvider.overrideWithValue(() async {
            settingsCalls++;
            return true;
          }),
        ],
        child: _app(const Scaffold(body: LiveStatusBand())),
      ),
    );
    await tester.pump();
    expect(find.text('Einstellungen öffnen'), findsNothing);

    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Rührlink nicht erreichbar?'), findsOneWidget);
    expect(find.textContaining('Lokales Netzwerk'), findsOneWidget);
    expect(find.text('Einstellungen öffnen'), findsOneWidget);

    await tester.tap(find.text('Einstellungen öffnen'));
    await tester.pump();
    expect(settingsCalls, 1);

    api.sendeStatus(ApplianceStatus.disconnected.copyWith(connected: true));
    await tester.pump();
    await tester.pump();
    expect(find.text('Einstellungen öffnen'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    api.close();
  });

  testWidgets('VerbindungPage zeigt auf iOS Hinweis bei leerer Suche und blendet bei Treffer aus', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 780)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final suche = _SteuerbareSuche();
    addTearDown(suche.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          bridgeDiscoveryProvider.overrideWithValue(suche),
          targetPlatformProvider.overrideWithValue(TargetPlatform.iOS),
          iosLocalNetworkDelayProvider.overrideWithValue(
            const Duration(milliseconds: 50),
          ),
          bridgeInfoProvider.overrideWith(
            (ref) async => const BridgeInfo(
              id: 'rl',
              name: 'Rührlink',
              fw: '0.7.0',
              api: 2,
            ),
          ),
        ],
        child: _app(const VerbindungPage()),
      ),
    );
    await tester.pump();
    expect(find.text('Einstellungen öffnen'), findsNothing);

    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('Rührlink nicht erreichbar?'), findsOneWidget);
    expect(find.text('Einstellungen öffnen'), findsOneWidget);

    suche.controller.add(const [
      DiscoveredBridge(
        id: 'rl',
        name: 'Rührlink Küche',
        host: '192.168.178.82',
        port: 80,
      ),
    ]);
    await tester.pump();
    expect(find.text('Einstellungen öffnen'), findsNothing);
    expect(find.text('Rührlink Küche'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('VerbindungPage zeigt auf Android keinen Lokales-Netzwerk-Hinweis', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 780)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final suche = _SteuerbareSuche();
    addTearDown(suche.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          bridgeDiscoveryProvider.overrideWithValue(suche),
          targetPlatformProvider.overrideWithValue(TargetPlatform.android),
          iosLocalNetworkDelayProvider.overrideWithValue(
            const Duration(milliseconds: 50),
          ),
          bridgeInfoProvider.overrideWith(
            (ref) async => const BridgeInfo(
              id: 'rl',
              name: 'Rührlink',
              fw: '0.7.0',
              api: 2,
            ),
          ),
        ],
        child: _app(const VerbindungPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('Einstellungen öffnen'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
