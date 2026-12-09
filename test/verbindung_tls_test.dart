// feat-001 (AC3, AC7): Mehr → Verbindung zeigt, ob verschlüsselt; falsche Kennung → Hinweis, kein Verbinden.
import 'dart:async';
import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/discovery/bridge_discovery.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/token_store.dart';
import 'package:ruehrlink/features/mehr/verbindung_page.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _KeineSuche implements BridgeDiscovery {
  @override
  Stream<List<DiscoveredBridge>> scan() => const Stream.empty();
}

/// Single-Subscription-Stream wie bei BonsoirBridgeDiscovery – ein erneutes
/// listen() auf derselben Stream-Instanz wirft StateError.
class _EinzelScan implements BridgeDiscovery {
  int scans = 0;
  final List<StreamController<List<DiscoveredBridge>>> _controllers = [];

  @override
  Stream<List<DiscoveredBridge>> scan() {
    scans++;
    final c = StreamController<List<DiscoveredBridge>>();
    _controllers.add(c);
    c.add(const [
      DiscoveredBridge(id: 'rl', name: 'Rührlink Küche', host: '192.168.178.82', port: 80),
    ]);
    return c.stream;
  }

  void close() {
    for (final c in _controllers) {
      unawaited(c.close());
    }
  }
}

Future<void> _zeige(
  WidgetTester tester,
  NetworkTarget ziel, {
  Object? infoFehler,
  BridgeDiscovery? discovery,
  Future<String?> Function(String host)? tlsProbe,
}) async {
  tester.view
    ..physicalSize = const Size(360, 780)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'bridge': jsonEncode(ziel.withoutToken().toJson())});
  final prefs = await SharedPreferences.getInstance();
  final storage = AppStorage(prefs, tokens: MemoryTokenStore('t'));
  await storage.loadToken();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(storage),
        bridgeDiscoveryProvider.overrideWithValue(discovery ?? _KeineSuche()),
        tlsUpgradeProvider.overrideWithValue((_) async => null),
        tlsProbeProvider.overrideWithValue(tlsProbe ?? (_) async => null),
        bridgeInfoProvider.overrideWith(
          (ref) async => infoFehler == null ? const BridgeInfo(id: 'rl', name: 'Rührlink', fw: '0.7.0', api: 2) : throw infoFehler,
        ),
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
        home: const VerbindungPage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  const ziel = NetworkTarget(host: '192.168.178.82', name: 'Rührlink');

  testWidgets('verschlüsselt: Schloss zu, kein Hinweis', (tester) async {
    await _zeige(tester, ziel.withTls(8443, 'a' * 64));
    expect(find.text('Verschlüsselt'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
    expect(find.textContaining('Rührlink aktualisieren'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Rührlink ≤ 0.6: unverschlüsselt mit Rat zum Update, ohne Überlauf', (tester) async {
    await _zeige(tester, ziel);
    expect(find.text('Unverschlüsselt'), findsOneWidget);
    expect(find.textContaining('Rührlink aktualisieren'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falsche Kennung: Hinweis und Neu koppeln', (tester) async {
    await _zeige(tester, ziel.withTls(8443, 'a' * 64), infoFehler: const BridgeException(BridgeErrorKind.identity));
    expect(find.textContaining('anderen Kennung'), findsOneWidget);
    expect(find.text('Mit Code vom Etikett koppeln'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kopplung abbrechen startet Suche neu ohne Stream-Fehler (APP-S7)', (tester) async {
    final scan = _EinzelScan();
    addTearDown(scan.close);
    final probeWartet = Completer<String?>();
    await _zeige(
      tester,
      ziel.withTls(8443, 'a' * 64),
      discovery: scan,
      tlsProbe: (_) => probeWartet.future,
    );
    expect(scan.scans, 1);
    expect(find.text('Rührlink Küche'), findsOneWidget);

    await tester.ensureVisible(find.text('Rührlink Küche'));
    await tester.tap(find.text('Rührlink Küche'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    // Kopplungs-Ansicht ist offen, Scan-Stream abgebaut.
    expect(find.text('Zurück'), findsOneWidget);

    await tester.tap(find.text('Zurück'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(scan.scans, 2);
    expect(find.text('Rührlink Küche'), findsOneWidget);
    probeWartet.complete(null);
  });

  testWidgets('Kopplung scheitert → Hinweis, Suche startet neu ohne Stream-Fehler (APP-S7)', (tester) async {
    final scan = _EinzelScan();
    addTearDown(scan.close);
    // Gefundene Box spricht kein TLS (≤ 0.6): Kopplung über HTTP. Im Test beantwortet jede HTTP-Anfrage
    // mit 400 – die Box lehnt die Kopplungsanfrage also ab.
    await _zeige(tester, ziel.withTls(8443, 'a' * 64), discovery: scan);
    expect(scan.scans, 1);

    await tester.ensureVisible(find.text('Rührlink Küche'));
    await tester.tap(find.text('Rührlink Küche'));
    await tester.pump();
    for (var i = 0; i < 10 && find.text('Zurück').evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Zurück auf der Auswahl: Fehlerhinweis, neue Suche, Box wieder in der Liste.
    expect(tester.takeException(), isNull);
    expect(find.text('Zurück'), findsNothing);
    expect(
      find.text(lookupAppLocalizations(const Locale('de')).connectionPairTimeout),
      findsOneWidget,
    );
    expect(scan.scans, 2);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('Rührlink Küche'), findsOneWidget);
  });
}
