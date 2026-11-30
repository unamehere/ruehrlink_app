// Demo-Modus auf Englisch: Beispielrezepte und Gerätename übersetzt, Werte gleich.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/core/api/demo_recipes.dart';
import 'package:ruehrlink/core/api/fake_bridge_api.dart';
import 'package:ruehrlink/core/models/json.dart';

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
}
