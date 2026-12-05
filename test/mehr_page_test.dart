// Mehr-Tab: klare Gruppen, Reihenfolge (seltene/gefährliche Aktionen unten),
// einzeilige Umschalter auf 360 dp Breite auch bei großer Schrift (DE und EN).
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/api/bridge_providers.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/ui/text_size.dart';
import 'package:ruehrlink/ui/theme_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sprache_hilfe.dart';

Future<ProviderContainer> _openMehr(
  WidgetTester tester, {
  required Size size,
  Locale locale = const Locale('de', 'DE'),
  Map<String, Object> prefs = const {},
  List<dynamic> extraOverrides = const [],
}) async {
  handyAufSprache(tester, locale);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'setupDone': true, ...prefs});
  final sp = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(sp)),
        ...extraOverrides.cast(),
      ],
      child: const RuehrlinkApp(),
    ),
  );
  await tester.pump();
  final tabLabel = locale.languageCode == 'de' ? 'Mehr' : 'More';
  await tester.tap(find.text(tabLabel));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  return ProviderScope.containerOf(tester.element(find.byType(RuehrlinkApp)));
}

Future<void> _ende(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('Gruppen und Reihenfolge im Mehr-Tab (DE), Reset ganz unten', (
    tester,
  ) async {
    await _openMehr(tester, size: const Size(390, 2400));

    final expectedOrder = [
      'Rührlink & Maschine',
      'Verbindung zum Rührlink',
      'Rührlink-Firmware',
      'Maschine neu koppeln',
      'Schüssel ohne Erkennung',
      'Kochen & Rezepte',
      'Hinweise beim Kochen',
      'Rezepte sichern',
      'Anzeige',
      'Sprache',
      'Darstellung',
      'Schriftgröße',
      'Hilfe & Über',
      'Problem melden',
      'Lizenzen und Bildnachweise',
      'Zurücksetzen',
      'Einrichtung neu starten',
      'Rührlink zurücksetzen',
    ];

    double lastY = -1;
    for (final label in expectedOrder) {
      final f = find.text(label);
      expect(f, findsOneWidget, reason: 'Eintrag fehlt: $label');
      final y = tester.getTopLeft(f).dy;
      expect(
        y,
        greaterThan(lastY),
        reason: '„$label“ sollte unter dem vorherigen Eintrag stehen',
      );
      lastY = y;
    }

    expect(find.textContaining('Rührlink App '), findsOneWidget);
    expect(
      tester.getTopLeft(find.textContaining('Rührlink App ')).dy,
      greaterThan(lastY),
    );

    await _ende(tester);
  });

  testWidgets('Ohne Fähigkeit machine.repair fehlt „Maschine neu koppeln“', (
    tester,
  ) async {
    final oldBridge = BridgeInfo.fromJson({
      'id': '98C0',
      'name': 'Rührlink',
      'fw': '0.4.0',
      'api': 1,
      'features': ['machine'],
    });
    await _openMehr(
      tester,
      size: const Size(390, 2400),
      extraOverrides: [bridgeInfoProvider.overrideWith((ref) async => oldBridge)],
    );

    expect(find.text('Verbindung zum Rührlink'), findsOneWidget);
    expect(find.text('Maschine neu koppeln'), findsNothing);
    await _ende(tester);
  });

  for (final (locale, segLabels) in [
    (
      const Locale('de', 'DE'),
      ['Auto', 'Deutsch', 'English', 'Hell', 'Dunkel', 'Klein', 'Mittel', 'Groß'],
    ),
    (
      const Locale('en', 'GB'),
      ['Auto', 'Deutsch', 'English', 'Light', 'Dark', 'Small', 'Medium', 'Large'],
    ),
  ]) {
    testWidgets(
      '360 dp + große Schrift (${locale.languageCode}): Umschalter einzeilig, kein Überlauf',
      (tester) async {
        final container = await _openMehr(
          tester,
          size: const Size(360, 780),
          locale: locale,
          prefs: {'textSize': TextSize.large.index},
        );
        expect(container.read(textSizeProvider), TextSize.large);

        // Einmal bis unten durchscrollen – kein Überlauf.
        final scrollable = find.byType(Scrollable).last;
        for (var i = 0; i < 12; i++) {
          await tester.drag(scrollable, const Offset(0, -250));
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
        }

        // Jede Beschriftung in den drei SegmentedButtons bleibt einzeilig.
        final segmentedButtons = find.byWidgetPredicate(
          (w) => w is SegmentedButton,
        );
        expect(segmentedButtons, findsNWidgets(3));
        for (final label in segLabels) {
          final matches = find.descendant(
            of: segmentedButtons,
            matching: find.text(label),
          );
          expect(matches, findsWidgets, reason: 'Label fehlt: $label');
          for (final element in matches.evaluate()) {
            final render = element.renderObject;
            expect(render, isA<RenderParagraph>());
            final paragraph = render! as RenderParagraph;
            expect(
              paragraph.didExceedMaxLines,
              isFalse,
              reason: '„$label“ (${locale.languageCode}) wurde abgeschnitten',
            );
            final boxes = paragraph.getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: label.length),
            );
            final lineCount = boxes.map((b) => b.top.round()).toSet().length;
            expect(
              lineCount,
              1,
              reason:
                  '„$label“ (${locale.languageCode}) brach auf $lineCount Zeilen um',
            );
          }
        }

        // Darstellung umschalten funktioniert auch nach dem Umbau.
        final darkLabel = locale.languageCode == 'de' ? 'Dunkel' : 'Dark';
        final darkFinder = find.text(darkLabel);
        await Scrollable.ensureVisible(
          tester.element(darkFinder),
          alignment: 0.5,
        );
        await tester.pump();
        await tester.tap(darkFinder);
        await tester.pump(const Duration(milliseconds: 300));
        expect(container.read(themeChoiceProvider), AppThemeChoice.dark);

        await _ende(tester);
      },
    );
  }
}
