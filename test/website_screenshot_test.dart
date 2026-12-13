// Pixelvergleich: Referenzbilder stammen von Linux (CI) – unter macOS (ios.yml) weicht die
// Schriftglättung ab, dort mit --exclude-tags golden ausgelassen.
@Tags(['golden'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/app.dart';
import 'package:ruehrlink/core/models/models.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/recipe_store.dart';
import 'package:ruehrlink/features/rezepte/recipe_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Nur für die Website (ruehrlink_web/site/img/app.webp), kein echter Test – läuft nur auf Anforderung,
// sonst übersprungen (CI hat weder die Schriften unter _fontDir noch das Vergleichsbild):
//   flutter test --update-goldens --dart-define=WEBSITE_SCREENSHOT=true test/website_screenshot_test.dart
// Danach test/goldens/website_kochmodus.png auf 600 × 800 bringen, als WebP speichern, PNG wieder löschen.

const _aktiv = bool.fromEnvironment('WEBSITE_SCREENSHOT');
const _fontDir = 'C:/git/flutter/bin/cache/artifacts/material_fonts';

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File('$_fontDir/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

final _recipe = Recipe.fromJson({
  'v': 1,
  'id': '4f1c2a8e-0d1b-4c6e-9a51-6d0b1e7f2a99',
  'rev': 0,
  'updated': '2026-11-20T08:00:00Z',
  'title': 'Risotto mit Parmesan',
  'servings': 4,
  'photo': null,
  'tags': ['Herzhaft', 'Warm'],
  'steps': [
    {
      'text': 'Zwiebel und Knoblauch glasig anschwitzen.',
      'tool': 'kochRuehrelement',
      'ingredients': [
        {'amount': 1, 'unit': '', 'name': 'Zwiebel, gewürfelt'},
        {'amount': 1, 'unit': '', 'name': 'Knoblauchzehe'},
      ],
      'machine': {'temperature': 120, 'time': 180, 'speed': 1},
    },
    {
      'text': 'Reis hinzufügen und glasig dünsten.',
      'ingredients': [
        {'amount': 300, 'unit': 'g', 'name': 'Risottoreis'},
      ],
      'machine': {'temperature': 120, 'time': 120, 'speed': 1},
    },
    {
      'text': 'Brühe dazugießen und garen, bis der Reis bissfest ist.',
      'ingredients': [
        {'amount': 900, 'unit': 'g', 'name': 'Gemüsebrühe, heiß'},
      ],
      'machine': {'temperature': 100, 'time': 1080, 'speed': 3},
    },
    {
      'text': 'Parmesan und Butter unterrühren, abschmecken.',
      'ingredients': [
        {'amount': 60, 'unit': 'g', 'name': 'Parmesan'},
        {'amount': 30, 'unit': 'g', 'name': 'Butter'},
      ],
    },
  ],
});

void main() {
  testWidgets('Website-Screenshot: Kochmodus', (tester) async {
    WidgetsApp.debugAllowBannerOverride = false;
    await _loadFont('Roboto', [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
    ]);
    await _loadFont('MaterialIcons', ['materialicons-regular.otf']);

    tester.view
      ..physicalSize = const Size(1080, 1440)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'setupDone': true, 'safetyHints': 2});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          recipeStoreProvider.overrideWithValue(MemoryRecipeStore()),
        ],
        child: const RuehrlinkApp(),
      ),
    );
    Future<void> settle() async {
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }

    await settle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    unawaited(container.read(recipeLibraryProvider.notifier).save(_recipe));
    await settle();
    await settle();
    container.read(routerProvider).go('/rezepte/${_recipe.id}/kochen');
    await settle();
    // Bereitstellen → Werkzeug wechseln → Schritt 1
    await tester.tap(find.text('Weiter'));
    await settle();
    await tester.tap(find.text('Erledigt, weiter'));
    await settle();
    await settle();

    // Bilder wirklich dekodieren
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await settle();
    expect(tester.takeException(), isNull);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/website_kochmodus.png'),
    );
    await tester.pumpWidget(const SizedBox());
  }, skip: !_aktiv);
}
