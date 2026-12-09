// Stoppen klappt nicht (Box nicht erreichbar): Jeder Stopp-Knopf sagt es deutlich –
// „Stoppen hat nicht geklappt. Bitte an der Maschine stoppen.“ (Kochen, Maschine, Kochmodus).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/bridge_api.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/recipe_store.dart';
import 'package:ruehrlink/features/kochen/programs.dart';
import 'package:ruehrlink/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _de = lookupAppLocalizations(const Locale('de'));

/// Demo-Box, bei der Stoppen und Abbrechen nicht ankommen (WLAN weg).
class _StoppKaputt extends FakeBridgeApi {
  _StoppKaputt() : super(latency: Duration.zero);

  int stopps = 0;
  int abbrueche = 0;

  @override
  Future<void> stop() async {
    stopps++;
    throw const BridgeException(BridgeErrorKind.unreachable);
  }

  @override
  Future<void> abortSequence() async {
    abbrueche++;
    throw const BridgeException(BridgeErrorKind.unreachable);
  }
}

/// Ein laufendes Programm laut Box.
const _laeuft = SequenceState(
  name: 'Sahne schlagen',
  step: 1,
  of: 2,
  state: SequenceRunState.running,
  stepRemainingS: 60,
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

Future<_StoppKaputt> _open(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  bool programmLaeuft = false,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'setupDone': true});
  final prefs = await SharedPreferences.getInstance();
  final api = _StoppKaputt();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        recipeStoreProvider.overrideWithValue(MemoryRecipeStore()),
        bridgeApiProvider.overrideWithValue(api),
        if (programmLaeuft)
          sequenceProvider.overrideWith((ref) => Stream.value(_laeuft)),
      ],
      child: const RuehrlinkApp(),
    ),
  );
  await tester.pump();
  await _settle(tester);
  return api;
}

Future<void> _close(WidgetTester tester, FakeBridgeApi api) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  api.close();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('Kochen: Abbrechen scheitert → „Stoppen hat nicht geklappt“', (
    tester,
  ) async {
    final api = await _open(tester, programmLaeuft: true);
    expect(find.text('Sahne schlagen'), findsOneWidget);
    final knopf = find.text(_de.seqAbort);
    await tester.ensureVisible(knopf);
    await tester.pump();
    await tester.tap(knopf);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.abbrueche, 1);
    expect(find.text(_de.stopFailed), findsOneWidget);
    expect(_de.stopFailed, startsWith('Stoppen hat nicht geklappt'));
    await _close(tester, api);
  });

  testWidgets('Maschine: Stopp scheitert → „Stoppen hat nicht geklappt“', (
    tester,
  ) async {
    final api = await _open(tester);
    await tester.tap(find.text('Maschine'));
    await _settle(tester);
    await tester.tap(find.text(_de.stop));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.stopps, 1);
    expect(find.text(_de.stopFailed), findsOneWidget);
    expect(find.text(_de.stopDone), findsNothing);
    await _close(tester, api);
  });

  testWidgets('Kochmodus: Abbrechen scheitert → „Stoppen hat nicht geklappt“', (
    tester,
  ) async {
    final api = await _open(tester, programmLaeuft: true);
    await tester.tap(find.text('Rezepte').first);
    await _settle(tester);
    await _settle(tester);
    // Risotto: Schritt 1 hat einen Maschinenteil.
    await tester.scrollUntilVisible(
      find.text('Risotto mit Parmesan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -80));
    await tester.pump();
    await tester.tap(find.text('Risotto mit Parmesan'));
    await _settle(tester);
    await tester.tap(find.text('Jetzt kochen'));
    await _settle(tester);
    await tester.tap(find.text('Weiter'));
    await _settle(tester);
    await tester.tap(find.text('Erledigt, weiter'));
    await _settle(tester);

    // Programm läuft laut Box → im Maschinenteil steht „Programm abbrechen“.
    final knopf = find.text(_de.seqAbort);
    expect(knopf, findsOneWidget);
    await tester.ensureVisible(knopf);
    await tester.pump();
    await tester.tap(knopf);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(api.abbrueche, 1);
    expect(find.text(_de.stopFailed), findsOneWidget);
    await _close(tester, api);
  });
}
