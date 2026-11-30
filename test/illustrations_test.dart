import 'package:flutter_test/flutter_test.dart';
import 'package:ruehrlink/features/kochen/kochen_page.dart';
import 'package:ruehrlink/ui/illustrations.dart';

void main() {
  test('Zutaten finden ihr Bild, kurze Stichwörter nur als ganzes Wort', () {
    expect(
      Illustrations.forName('500 g Weizenmehl 550'),
      contains('sheaf_of_rice'),
    );
    expect(Illustrations.forName('2 Eier'), contains('egg'));
    expect(Illustrations.forName('1 Ei (M)'), contains('egg'));
    expect(Illustrations.forName('Olivenöl'), contains('olive'));
    expect(Illustrations.forName('Weizen'), isNull);
    expect(Illustrations.forName('Eischnee'), contains('egg'));
    expect(Illustrations.forName('Eisbein'), isNull);
  });

  test('Englische Namen finden dasselbe Bild wie die deutschen', () {
    const paare = {
      '500 g bread flour': '500 g Weizenmehl 550',
      '2 eggs': '2 Eier',
      'Egg whites': 'Eiweiß',
      'Olive oil': 'Olivenöl',
      'Whipping cream': 'Schlagsahne',
      'Milk': 'Milch',
      'Sugar': 'Zucker',
      'Salt': 'Salz',
      'Dark chocolate': 'Zartbitter-Schokolade',
      'Pizza dough for 4': 'Pizzateig für 4',
      'Bread dough': 'Brotteig',
      'Butter': 'Butter',
      'Onions': 'Zwiebeln',
      'Tomatoes': 'Tomaten',
      'Lemon juice': 'Zitronensaft',
      'Marble cake': 'Marmorkuchen',
    };
    paare.forEach((en, de) {
      expect(Illustrations.forName(de), isNotNull, reason: de);
      expect(Illustrations.forName(en), Illustrations.forName(de), reason: en);
    });
    expect(Illustrations.forName('Chicken broth'), contains('pot_of_food'));
    expect(Illustrations.forName('Eggplant'), isNull);
    expect(Illustrations.forName('Boiling'), isNull);
  });

  test('Rezeptschritte ohne Programm-ID bekommen nie das Reagenzglas', () {
    expect(programIllustration(null, 'Rosinenstollen'), Illustrations.bowl);
    expect(programIllustration('test-rampe', 'Rampe'), Illustrations.test);
  });
}
