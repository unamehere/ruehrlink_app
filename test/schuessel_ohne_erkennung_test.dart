// F49: Einstellung „Schüssel ohne Erkennung“ (z. B. Kunststoffschüssel).
// Ab Werk aus. Wenn an: Abläufe gehen mit bowlCheck=false an die Box (sofern sie
// `sequence.bowl_check` kann), Hinweise „Schüssel fehlt“ entfallen bei kalten Schritten,
// beim Heizen bleibt der Hinweis – mit dem Zusatz zur Original-Schüssel.
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/features/kochen/kochen_page.dart';
import 'package:ruehrlink/features/kochen/programs.dart';
import 'package:ruehrlink/features/maschine/bowl_setting.dart';
import 'package:ruehrlink/features/maschine/maschine_page.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _de = lookupAppLocalizations(const Locale('de'));

/// Rühren ohne Hitze (z. B. Sahne schlagen).
const _kalt = Program(
  id: '',
  name: 'Sahne schlagen',
  steps: [
    ProgramStep(settings: MachineSettings(temperature: 0, time: 60, speed: 12)),
  ],
);

/// Programm mit Hitze.
const _heiss = Program(
  id: '',
  name: 'Anbraten',
  steps: [
    ProgramStep(
      settings: MachineSettings(temperature: 120, time: 60, speed: 5),
    ),
  ],
);

/// Demo-Box ohne die Fähigkeit `sequence.bowl_check` (ältere Firmware).
class _AlteBox extends FakeBridgeApi {
  _AlteBox() : super(latency: Duration.zero, knobDelay: const Duration(hours: 1));

  @override
  Future<BridgeInfo> info() async {
    final i = await super.info();
    return BridgeInfo(
      id: i.id,
      name: i.name,
      fw: i.fw,
      api: i.api,
      features: {...i.features}..remove('sequence.bowl_check'),
      storage: i.storage,
      appliance: i.appliance,
    );
  }
}

/// Schüssel fehlt, Kopf zu; [tempSet] > 0 = die Maschine soll heizen.
ApplianceStatus _ohneSchuessel({int tempSet = 0}) => ApplianceStatus(
  connected: true,
  running: false,
  heating: false,
  hot: false,
  bowlFitted: false,
  lidClosed: true,
  bowlTemp: 22,
  tempSet: tempSet,
  speedSet: 0,
  remainingS: 0,
);

void main() {
  group('Einstellung und Start (F49)', () {
    late FakeBridgeApi api;
    late ProviderContainer c;

    Future<void> make({bool an = false, FakeBridgeApi? box}) async {
      SharedPreferences.setMockInitialValues({if (an) 'unrecognizedBowl': true});
      final prefs = await SharedPreferences.getInstance();
      api =
          box ??
          FakeBridgeApi(
            latency: Duration.zero,
            knobDelay: const Duration(hours: 1),
          );
      c = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          bridgeApiProvider.overrideWithValue(api),
        ],
      );
      // Die Fähigkeiten der Box müssen vor dem Start bekannt sein.
      await c.read(bridgeInfoProvider.future);
    }

    tearDown(() {
      c.dispose();
      api.close();
    });

    test('ab Werk aus (F49)', () async {
      await make();
      expect(c.read(unrecognizedBowlProvider), isFalse);
      expect(c.read(appStorageProvider).unrecognizedBowl, isFalse);
    });

    test('Einschalten wird gespeichert (F49)', () async {
      await make();
      await c.read(unrecognizedBowlProvider.notifier).set(true);
      expect(c.read(unrecognizedBowlProvider), isTrue);
      expect(c.read(appStorageProvider).unrecognizedBowl, isTrue);
    });

    test('aus: Programm ohne Hitze startet mit Schüssel-Erkennung (F49)', () async {
      await make();
      expect(await c.read(sequenceControllerProvider).start(_kalt, _de), isNull);
      expect(api.lastBowlCheck, isTrue);
    });

    test('an: Programm ohne Hitze startet mit bowlCheck=false (F49)', () async {
      await make(an: true);
      expect(await c.read(sequenceControllerProvider).start(_kalt, _de), isNull);
      expect(api.lastBowlCheck, isFalse);
    });

    test('an, aber Box ohne sequence.bowl_check: bowlCheck bleibt an (F49)', () async {
      await make(an: true, box: _AlteBox());
      expect(await c.read(sequenceControllerProvider).start(_kalt, _de), isNull);
      expect(api.lastBowlCheck, isTrue);
    });
  });

  group('Hinweistext bowlLidHint (F49)', () {
    test('aus: fehlende Schüssel wird genannt', () {
      expect(bowlLidHint(_ohneSchuessel(), _de), _de.checkBowl);
    });

    test('an, kalter Schritt, Box ohne sequence.bowl_check: Hinweis auf Update', () {
      expect(
        bowlLidHint(
          _ohneSchuessel(),
          _de,
          unrecognizedBowl: true,
          supportsBowlCheck: false,
        ),
        _de.featureMissing,
      );
    });

    test('an, kalter Schritt: kein Zusatz zur Original-Schüssel', () {
      final s = bowlLidHint(_ohneSchuessel(), _de, unrecognizedBowl: true);
      expect(s, isNot(contains(_de.bowlHeatNeedsOriginal)));
    });

    test('an, kalter Schritt, Kopf offen: nur der Kopf wird genannt', () {
      final status = _ohneSchuessel().copyWith(lidClosed: false);
      expect(
        bowlLidHint(status, _de, unrecognizedBowl: true),
        _de.checkLid,
      );
    });

    test('an, Heizschritt: Schüssel-Hinweis mit Zusatz zur Original-Schüssel', () {
      expect(
        bowlLidHint(_ohneSchuessel(), _de, unrecognizedBowl: true, heating: true),
        '${_de.checkBowl} ${_de.bowlHeatNeedsOriginal}',
      );
    });

    test('an, Heizschritt, Kopf offen: beides plus Zusatz', () {
      final status = _ohneSchuessel().copyWith(lidClosed: false);
      expect(
        bowlLidHint(status, _de, unrecognizedBowl: true, heating: true),
        '${_de.checkBowlAndLid} ${_de.bowlHeatNeedsOriginal}',
      );
    });

    test('an: Box lehnt Heizprogramm ohne Schüssel ab → Hinweis mit Zusatz', () async {
      SharedPreferences.setMockInitialValues({'unrecognizedBowl': true});
      final prefs = await SharedPreferences.getInstance();
      final api = _AbgelehntApi();
      final c = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          bridgeApiProvider.overrideWithValue(api),
          applianceStatusProvider.overrideWith(
            (ref) => Stream.value(_ohneSchuessel(tempSet: 120)),
          ),
        ],
      );
      addTearDown(() {
        c.dispose();
        api.close();
      });
      c.listen(applianceStatusProvider, (_, _) {});
      await c.read(bridgeInfoProvider.future);
      await c.read(applianceStatusProvider.future);
      expect(
        await c.read(sequenceControllerProvider).start(_heiss, _de),
        '${_de.checkBowl} ${_de.bowlHeatNeedsOriginal}',
      );
    });
  });

  group('Bildschirme (F49)', () {
    FakeBridgeApi? api;

    Future<void> pumpPage(
      WidgetTester tester,
      Widget page, {
      required bool an,
      required ApplianceStatus status,
      SequenceState? seq,
    }) async {
      tester.view
        ..physicalSize = const Size(1280, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({
        'setupDone': true,
        'unrecognizedBowl': an,
      });
      final prefs = await SharedPreferences.getInstance();
      final box = api = FakeBridgeApi(latency: Duration.zero);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStorageProvider.overrideWithValue(AppStorage(prefs)),
            bridgeApiProvider.overrideWithValue(box),
            applianceStatusProvider.overrideWith((ref) => Stream.value(status)),
            if (seq != null)
              sequenceProvider.overrideWith((ref) => Stream.value(seq)),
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
            home: page,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    Future<void> close(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      api?.close();
      api = null;
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('Maschine, aus: Schüssel fehlt → Hinweis (F49)', (tester) async {
      await pumpPage(
        tester,
        const MaschinePage(),
        an: false,
        status: _ohneSchuessel(),
      );
      expect(find.text(_de.checkBowl), findsOneWidget);
      expect(find.text(_de.bowlHeatNeedsOriginal), findsNothing);
      await close(tester);
    });

    testWidgets('Maschine, an: ohne Hitze kein Schüssel-Hinweis (F49)', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const MaschinePage(),
        an: true,
        status: _ohneSchuessel(),
      );
      expect(find.text(_de.checkBowl), findsNothing);
      expect(find.text(_de.bowlHeatNeedsOriginal), findsNothing);
      await close(tester);
    });

    testWidgets('Maschine, an: beim Heizen Hinweis mit Zusatz Original-Schüssel (F49)', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const MaschinePage(),
        an: true,
        status: _ohneSchuessel(tempSet: 120),
      );
      expect(find.text(_de.checkBowl), findsOneWidget);
      expect(find.text(_de.bowlHeatNeedsOriginal), findsOneWidget);
      await close(tester);
    });

    const pausiert = SequenceState(
      name: 'Testprogramm',
      step: 1,
      of: 1,
      state: SequenceRunState.paused,
      reason: 'bowl_missing',
      stepRemainingS: 60,
    );

    testWidgets('Kochen, aus: Ablauf pausiert „Schüssel fehlt“ → Hinweis (F49)', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const KochenPage(),
        an: false,
        status: _ohneSchuessel(),
        seq: pausiert,
      );
      expect(find.text('Testprogramm'), findsOneWidget);
      expect(find.text(_de.seqBowlMissing), findsOneWidget);
      expect(find.text(_de.bowlHeatNeedsOriginal), findsNothing);
      await close(tester);
    });

    testWidgets('Kochen, an: kalter Schritt blendet „Schüssel fehlt“ aus (F49)', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const KochenPage(),
        an: true,
        status: _ohneSchuessel(),
        seq: pausiert,
      );
      expect(find.text('Testprogramm'), findsOneWidget);
      expect(find.text(_de.seqBowlMissing), findsNothing);
      await close(tester);
    });

    testWidgets('Kochen, an: Heizschritt zeigt „Schüssel fehlt“ mit Zusatz (F49)', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const KochenPage(),
        an: true,
        status: _ohneSchuessel(tempSet: 120),
        seq: pausiert,
      );
      expect(find.text(_de.seqBowlMissing), findsOneWidget);
      expect(find.text(_de.bowlHeatNeedsOriginal), findsOneWidget);
      await close(tester);
    });

    testWidgets('Mehr: Schalter „Schüssel ohne Erkennung“ ab Werk aus, Antippen schaltet an (F49)', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'setupDone': true});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
          child: const RuehrlinkApp(),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Mehr'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      final schalter = find.widgetWithText(
        SwitchListTile,
        _de.unrecognizedBowlTitle,
      );
      expect(schalter, findsOneWidget);
      expect(tester.widget<SwitchListTile>(schalter).value, isFalse);
      await tester.tap(schalter);
      await tester.pump();
      expect(tester.widget<SwitchListTile>(schalter).value, isTrue);
      expect(AppStorage(prefs).unrecognizedBowl, isTrue);
      await close(tester);
    });
  });
}

/// Box lehnt jeden Start mit `not_ready` ab (Schüssel fehlt beim Heizen).
class _AbgelehntApi extends FakeBridgeApi {
  _AbgelehntApi() : super(latency: Duration.zero);

  @override
  Future<SequenceState> startSequence(
    Program program, {
    bool bowlCheck = true,
  }) async => throw const BridgeException(
    BridgeErrorKind.rejected,
    409,
    'not_ready',
  );
}
