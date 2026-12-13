// Zutaten-Icons: nur sichere Treffer, unbekannte Zutaten bekommen keins.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/ui/zutat_icons.dart';

String? _icon(String name) {
  final p = ZutatIcons.forName(name);
  return p?.split('/').last.replaceAll('.svg', '');
}

void main() {
  test('Namen aus den Grundrezepten treffen das richtige Icon', () {
    const erwartet = {
      'Weizenmehl 405': 'mehl',
      'Mehl (Weizen 405)': 'mehl',
      'Mehl (Weizen-Vollkorn)': 'mehl',
      'Feiner Zucker': 'zucker',
      'Vanillezucker': 'vanillezucker',
      'Wasser, lauwarm': 'wasser',
      'Milch, kalt': 'milch',
      'Butter, weich': 'butter',
      'Sahne (mind. 30 % Fett), kalt': 'sahne',
      'Schlagsahne': 'sahne',
      'Frische Hefe': 'hefe',
      'Trockenhefe': 'trockenhefe',
      'Eier': 'ei',
      '1 Ei (M)': 'ei',
      'Eigelb zum Bestreichen': 'eigelb',
      'Eiweiß': 'eiweiss',
      'Muskatnuss, gerieben': 'muskat',
      'Pfeffer aus der Mühle': 'pfeffer',
      'Zartbitter-Schokolade': 'schokolade',
      'Olivenöl': 'olivenoel',
      'Sonnenblumenöl': 'oel',
      'gehackte Mandeln': 'mandeln',
      'Saure Sahne': 'schmand',
      'Mehl Type 550': 'mehl',
    };
    erwartet.forEach((name, icon) => expect(_icon(name), icon, reason: name));
  });

  test('Unbekanntes oder Zusammengesetztes bekommt kein Icon', () {
    for (final name in [
      'Erdnussbutter',
      'Kokosmilch',
      'Buttermilch',
      'Reismehl', // kein eigener Eintrag – lieber keins als Weizenmehl raten
      'Brei',
      'Preiselbeeren',
      'Salz und Pfeffer',
      'Mehl oder Grieß',
      'Tomatenmark',
      'Eisbein',
      '',
      '200 g',
    ]) {
      expect(ZutatIcons.forName(name), isNull, reason: name);
    }
  });

  test('Englische Namen treffen dasselbe Icon wie die deutschen', () {
    const paare = {
      'flour': 'Mehl',
      'Plain flour (type 405)': 'Weizenmehl 405',
      'Bread flour (type 550)': 'Weizenmehl 550',
      'Caster sugar': 'Feiner Zucker',
      'Vanilla sugar': 'Vanillezucker',
      'Water, lukewarm': 'Wasser, lauwarm',
      'Milk, cold': 'Milch, kalt',
      'Butter, softened': 'Butter, weich',
      'Whipping cream (at least 30% fat), cold':
          'Sahne (mind. 30 % Fett), kalt',
      'Cream stabiliser': 'Sahnesteif',
      'Fresh yeast': 'Frische Hefe',
      'Dry yeast': 'Trockenhefe',
      'Eggs': 'Eier',
      '2 large eggs': 'Eier',
      'Egg yolk for brushing': 'Eigelb zum Bestreichen',
      'Egg yolks': 'Eigelb',
      '3 large egg whites': 'Eiweiß',
      'Nutmeg, grated': 'Muskatnuss, gerieben',
      'Pepper': 'Pfeffer',
      'Dark chocolate': 'Zartbitter-Schokolade',
      'Olive oil': 'Olivenöl',
      'Sunflower oil': 'Sonnenblumenöl',
      'Cornstarch': 'Speisestärke',
      'Baking powder': 'Backpulver',
      'Cocoa powder': 'Kakaopulver',
      'Vanilla pod': 'Vanilleschote',
      'Lemon juice': 'Zitronensaft',
      'Salt': 'Salz',
      'Sour cream': 'Saure Sahne',
      'Soured cream': 'Saure Sahne',
      'Beef mince': 'Hackfleisch',
      'Fast-action yeast': 'Trockenhefe',
      'Coriander': 'Kräuter',
      'Garlic cloves': 'Knoblauchzehen',
    };
    paare.forEach((en, de) {
      expect(_icon(de), isNotNull, reason: de);
      expect(_icon(en), _icon(de), reason: en);
    });
  });

  test('Englisch: Unbekanntes oder Zusammengesetztes bekommt kein Icon', () {
    for (final name in [
      'Peanut butter',
      'Coconut milk',
      'Buttermilk',
      'Rice flour',
      'Red bell pepper',
      'Salt and pepper',
      'Flour or semolina',
      'Tomato paste',
      'Ice cream',
    ]) {
      expect(ZutatIcons.forName(name), isNull, reason: name);
    }
  });

  test('Paprika und Chili sind kein Pfeffer', () {
    for (final name in [
      'Sweet pepper',
      'Yellow pepper',
      '1 red pepper, diced',
      'Green peppers',
      'Jalapeño',
      'Chilli pepper',
      'Paprika',
      'Chili',
    ]) {
      expect(ZutatIcons.forName(name), isNull, reason: name);
    }
    // Gegenproben: echter Pfeffer
    expect(_icon('Black pepper'), 'pfeffer');
    expect(_icon('Pepper'), 'pfeffer');
    expect(_icon('Pfeffer'), 'pfeffer');
    expect(_icon('Weißer Pfeffer'), 'pfeffer');
    // britische Namen
    expect(_icon('Cornflour'), 'speisestaerke');
    expect(_icon('Dried yeast'), 'trockenhefe');
  });

  test('Alle Icon-Dateien liegen klein im Projekt', () {
    for (final pfad in ZutatIcons.alleDateien) {
      final f = File(pfad);
      expect(f.existsSync(), isTrue, reason: pfad);
      expect(f.lengthSync(), lessThan(4 * 1024), reason: pfad);
    }
  });
}
