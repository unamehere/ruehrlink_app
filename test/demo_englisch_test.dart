// Demo-Modus auf Englisch: Beispielrezepte und Gerätename übersetzt, Werte gleich.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/core/storage/recipe_store.dart';
import 'package:ruehrlink/features/rezepte/recipe_library.dart';
import 'package:ruehrlink/l10n/sprache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ruehrlink/core/api/demo_recipes.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/models.dart';

/// Alle Texte eines Rezepts (Titel, Tags, Schritte, Zutatennamen).
List<String> _texte(Json r) => [
  r['title']! as String,
  ...(r['tags']! as List).cast<String>(),
  for (final s in (r['steps']! as List).cast<Json>()) ...[
    s['text']! as String,
    for (final i in ((s['ingredients'] as List?) ?? const []).cast<Json>())
      i['name']! as String,
  ],
];

/// Rezept ohne Texte – für den Vergleich der Werte.
String _werte(Json r) => jsonEncode({
  'id': r['id'],
  'servings': r['servings'],
  'steps': [
    for (final s in (r['steps']! as List).cast<Json>())
      {
        'tool': s['tool'],
        'machine': s['machine'],
        'amounts': [
          for (final i
              in ((s['ingredients'] as List?) ?? const []).cast<Json>())
            [i['amount'], i['unit']],
        ],
      },
  ],
});

void main() {
  test('Demo-Rezepte auf Englisch: übersetzt, Werte unverändert', () {
    final de = demoRecipes();
    final en = demoRecipes(sprache: 'en');
    expect(en.length, de.length);
    for (var n = 0; n < de.length; n++) {
      expect(_werte(en[n]), _werte(de[n]));
      final text = _texte(en[n]).join(' ');
      expect(RegExp('[äöüßÄÖÜ]').hasMatch(text), isFalse, reason: text);
      expect(en[n]['title'], isNot(de[n]['title']));
    }
    expect([for (final r in en) r['title']], contains('Pancakes'));
    // Deutsch bleibt, wie es war
    expect([for (final r in de) r['title']], contains('Pfannkuchen'));
  });

  test('Demo-Gerät heißt auf Englisch englisch', () {
    final de = FakeBridgeApi();
    final en = FakeBridgeApi(sprache: 'en');
    addTearDown(de.close);
    addTearDown(en.close);
    expect(de.caps.name, 'Demo-Küchenmaschine');
    expect(en.caps.name, 'Demo kitchen machine');
    expect(en.caps.speeds, de.caps.speeds);
  });

  test('Sprachwechsel im Demo-Modus: eigene Kopie je Sprache, englische Liste statt der deutschen', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = MemoryRecipeStore();
    // Deutsche Demo-Kopie mit derselben Revision, die auch die englische Demo-Box hat.
    final de = [for (final r in demoRecipes()) Recipe.fromJson(r)];
    store.libraries['demo'] = CachedLibrary(rev: de.length, recipes: de);
    final c = ProviderContainer(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        recipeStoreProvider.overrideWithValue(store),
        appSpracheProvider.overrideWithValue('en'),
      ],
    );
    addTearDown(c.dispose);
    c.listen(recipeLibraryProvider, (_, _) {});
    await c.read(recipeLibraryProvider.notifier).sync();
    final titel = c.read(recipeLibraryProvider).recipes.values.map((r) => r.title).toSet();
    final englisch = {for (final r in demoRecipes(sprache: 'en')) r['title']! as String};
    expect(titel, englisch);
    expect(store.libraries['demo-en'], isNotNull);
  });
}
