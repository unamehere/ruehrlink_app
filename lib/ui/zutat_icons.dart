import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Zutaten-Icons (assets/zutaten/, erzeugt von tool/zutaten_icons.py).
///
/// Nichts wird geraten: Ein Icon gibt es nur, wenn der ganze Name, seine letzten zwei Wörter oder
/// sein letztes Wort genau in [_namen] steht. Zusätze wie „(M)“, „, weich“, „Type 550“ oder „zum
/// Bestreichen“ („for brushing“) fallen vorher weg. Unbekannte Zutaten bekommen kein Icon – lieber
/// keins als ein falsches. Deutsche und englische Namen führen zum selben Bild („flour“ wie „Mehl“).
abstract final class ZutatIcons {
  static const _dir = 'assets/zutaten';

  /// Name (klein, ohne Zusätze) → Icon-Datei. Ganze Namen gehen vor dem letzten Wort,
  /// deshalb steht z. B. „saure sahne“ hier, damit sie nicht zur Schlagsahne wird.
  static const _namen = <String, String>{
    // Mehl, Zucker, Backzutaten
    'mehl': 'mehl',
    'weizenmehl': 'mehl',
    'dinkelmehl': 'mehl',
    'roggenmehl': 'mehl',
    'vollkornmehl': 'mehl',
    'weizenvollkornmehl': 'mehl',
    'dinkelvollkornmehl': 'mehl',
    'pizzamehl': 'mehl',
    'zucker': 'zucker',
    'rohrzucker': 'zucker',
    'kristallzucker': 'zucker',
    'feinzucker': 'zucker',
    'backzucker': 'zucker',
    'puderzucker': 'puderzucker',
    'vanillezucker': 'vanillezucker', 'vanillinzucker': 'vanillezucker',
    'backpulver': 'backpulver',
    'sahnesteif': 'sahnesteif',
    'trockenhefe': 'trockenhefe',
    'hefe': 'hefe', 'frischhefe': 'hefe', 'würfelhefe': 'hefe',
    'speisestärke': 'speisestaerke',
    'stärke': 'speisestaerke',
    'maisstärke': 'speisestaerke',
    'kartoffelstärke': 'speisestaerke',
    'kakao': 'kakao', 'kakaopulver': 'kakao', 'backkakao': 'kakao',
    'schokolade': 'schokolade', 'zartbitterschokolade': 'schokolade',
    'vollmilchschokolade': 'schokolade', 'kuvertüre': 'schokolade',
    'zartbitterkuvertüre': 'schokolade',
    'honig': 'honig',
    'vanilleschote': 'vanille',
    'vanilleschoten': 'vanille',
    'vanille': 'vanille',
    'zimt': 'zimt', 'zimtstange': 'zimt', 'zimtstangen': 'zimt',
    // Milchprodukte und Ei
    'milch': 'milch', 'vollmilch': 'milch',
    'sahne': 'sahne', 'schlagsahne': 'sahne',
    'saure sahne': 'schmand', 'schmand': 'schmand', 'crème fraîche': 'schmand',
    'creme fraiche': 'schmand', 'sauerrahm': 'schmand',
    'joghurt': 'joghurt', 'naturjoghurt': 'joghurt',
    'quark': 'quark',
    'magerquark': 'quark',
    'speisequark': 'quark',
    'sahnequark': 'quark',
    'frischkäse': 'frischkaese',
    'mascarpone': 'frischkaese',
    'ricotta': 'frischkaese',
    'käse': 'kaese',
    'parmesan': 'kaese',
    'emmentaler': 'kaese',
    'gouda': 'kaese',
    'bergkäse': 'kaese',
    'butter': 'butter',
    'ei': 'ei', 'eier': 'ei',
    'eigelb': 'eigelb', 'eidotter': 'eigelb',
    'eiweiß': 'eiweiss', 'eiklar': 'eiweiss', 'eischnee': 'eiweiss',
    // Flüssiges und Würze
    'wasser': 'wasser',
    'öl': 'oel',
    'sonnenblumenöl': 'oel',
    'rapsöl': 'oel',
    'pflanzenöl': 'oel',
    'speiseöl': 'oel',
    'olivenöl': 'olivenoel',
    'weißwein': 'weisswein', 'weisswein': 'weisswein', 'rotwein': 'rotwein',
    'salz': 'salz', 'meersalz': 'salz', 'jodsalz': 'salz',
    'pfeffer': 'pfeffer',
    'muskat': 'muskat', 'muskatnuss': 'muskat',
    'zitrone': 'zitrone', 'zitronen': 'zitrone', 'zitronenschale': 'zitrone',
    'zitronensaft': 'zitronensaft',
    // Nüsse
    'mandeln': 'mandeln', 'mandel': 'mandeln', 'mandelblättchen': 'mandeln',
    'mandelstifte': 'mandeln',
    'haselnüsse': 'haselnuss',
    'haselnuss': 'haselnuss',
    'haselnusskerne': 'haselnuss',
    'walnüsse': 'walnuss', 'walnuss': 'walnuss', 'walnusskerne': 'walnuss',
    // Gemüse und Obst
    'zwiebel': 'zwiebel',
    'zwiebeln': 'zwiebel',
    'schalotte': 'zwiebel',
    'schalotten': 'zwiebel',
    'knoblauch': 'knoblauch',
    'knoblauchzehe': 'knoblauch',
    'knoblauchzehen': 'knoblauch',
    'tomate': 'tomate', 'tomaten': 'tomate', 'kirschtomaten': 'tomate',
    'kartoffel': 'kartoffel', 'kartoffeln': 'kartoffel',
    'karotte': 'karotte',
    'karotten': 'karotte',
    'möhre': 'karotte',
    'möhren': 'karotte',
    'apfel': 'apfel', 'äpfel': 'apfel',
    'banane': 'banane', 'bananen': 'banane',
    'erdbeere': 'erdbeere', 'erdbeeren': 'erdbeere',
    'heidelbeeren': 'beeren', 'heidelbeere': 'beeren', 'blaubeeren': 'beeren',
    'kräuter': 'kraeuter', 'petersilie': 'kraeuter', 'basilikum': 'kraeuter',
    'schnittlauch': 'kraeuter',
    'dill': 'kraeuter',
    'thymian': 'kraeuter',
    'rosmarin': 'kraeuter',
    // Herzhaft
    'reis': 'reis',
    'risottoreis': 'reis',
    'basmatireis': 'reis',
    'milchreis': 'reis',
    'nudeln': 'nudeln',
    'pasta': 'nudeln',
    'farfalle': 'nudeln',
    'penne': 'nudeln',
    'spaghetti': 'nudeln',
    'hackfleisch': 'fleisch', 'rinderhack': 'fleisch', 'rindfleisch': 'fleisch',
    'schweinefleisch': 'fleisch',
    'speck': 'speck', 'bacon': 'speck', 'speckwürfel': 'speck', // Englische Namen (gleiche Bilder). Mehrteilige Namen stehen ganz da, damit z. B.
    // „egg yolks“ nicht über das letzte Wort rät. '' = bewusst kein Icon.
    'flour': 'mehl', 'plain flour': 'mehl', 'all-purpose flour': 'mehl',
    'bread flour': 'mehl', 'wheat flour': 'mehl', 'spelt flour': 'mehl',
    'wholemeal flour': 'mehl',
    'whole wheat flour': 'mehl',
    'pizza flour': 'mehl',
    'rice flour': '', 'almond flour': '', 'coconut flour': '',
    'cornflour': 'speisestaerke', 'cornstarch': 'speisestaerke',
    'corn starch': 'speisestaerke', 'starch': 'speisestaerke',
    'potato starch': 'speisestaerke',
    'sugar': 'zucker', 'caster sugar': 'zucker', 'cane sugar': 'zucker',
    'brown sugar': 'zucker', 'granulated sugar': 'zucker',
    'icing sugar': 'puderzucker', 'powdered sugar': 'puderzucker',
    'confectioners sugar': 'puderzucker',
    'vanilla sugar': 'vanillezucker',
    'baking powder': 'backpulver',
    'cream stabiliser': 'sahnesteif', 'cream stabilizer': 'sahnesteif',
    'dry yeast': 'trockenhefe', 'dried yeast': 'trockenhefe',
    'fast-action dried yeast': 'trockenhefe', 'instant yeast': 'trockenhefe',
    'fast-action yeast': 'trockenhefe', 'fast action yeast': 'trockenhefe',
    'active dry yeast': 'trockenhefe',
    'yeast': 'hefe', 'fresh yeast': 'hefe',
    'cocoa': 'kakao', 'cocoa powder': 'kakao',
    'chocolate': 'schokolade', 'dark chocolate': 'schokolade',
    'milk chocolate': 'schokolade', 'couverture': 'schokolade',
    'honey': 'honig',
    'vanilla': 'vanille', 'vanilla pod': 'vanille', 'vanilla bean': 'vanille',
    'vanilla pods': 'vanille', 'vanilla beans': 'vanille',
    'cinnamon': 'zimt', 'cinnamon stick': 'zimt', 'cinnamon sticks': 'zimt',
    'milk': 'milch', 'whole milk': 'milch',
    'coconut milk': '', 'almond milk': '', 'oat milk': '', 'soy milk': '',
    'cream': 'sahne', 'whipping cream': 'sahne', 'heavy cream': 'sahne',
    'double cream': 'sahne',
    'sour cream': 'schmand', 'soured cream': 'schmand',
    'ice cream': '', 'coconut cream': '',
    'yogurt': 'joghurt', 'yoghurt': 'joghurt', 'natural yogurt': 'joghurt',
    'cream cheese': 'frischkaese',
    'cheese': 'kaese', 'emmental': 'kaese', 'cheddar': 'kaese',
    'peanut butter': '',
    'egg': 'ei', 'eggs': 'ei',
    'egg yolk': 'eigelb',
    'egg yolks': 'eigelb',
    'yolk': 'eigelb',
    'yolks': 'eigelb',
    'egg white': 'eiweiss', 'egg whites': 'eiweiss',
    'water': 'wasser',
    'oil': 'oel', 'sunflower oil': 'oel', 'vegetable oil': 'oel',
    'rapeseed oil': 'oel', 'canola oil': 'oel',
    'olive oil': 'olivenoel',
    'white wine': 'weisswein', 'red wine': 'rotwein',
    'salt': 'salz', 'sea salt': 'salz',
    'pepper': 'pfeffer', 'black pepper': 'pfeffer', 'white pepper': 'pfeffer',
    // Paprika und Chili sind kein Pfeffer; eigene Icons gibt es (noch) nicht.
    'sweet pepper': '',
    'hot pepper': '',
    'scotch bonnet pepper': '',
    'sweet peppers': '',
    'yellow pepper': '',
    'orange pepper': '',
    'red peppers': '', 'green peppers': '', 'jalapeño': '', 'jalapeno': '',
    'jalapeño pepper': '',
    'jalapeños': '',
    'chilli': '',
    'chili': '',
    'chillies': '',
    'chilli pepper': '',
    'bell pepper': '', 'bell peppers': '', 'red pepper': '', 'green pepper': '',
    'chili pepper': '',
    'nutmeg': 'muskat',
    'lemon': 'zitrone', 'lemons': 'zitrone', 'lemon zest': 'zitrone',
    'lemon juice': 'zitronensaft',
    'almonds': 'mandeln', 'almond': 'mandeln', 'ground almonds': 'mandeln',
    'flaked almonds': 'mandeln',
    'hazelnuts': 'haselnuss', 'hazelnut': 'haselnuss',
    'walnuts': 'walnuss', 'walnut': 'walnuss',
    'onion': 'zwiebel', 'onions': 'zwiebel', 'shallot': 'zwiebel',
    'shallots': 'zwiebel',
    'garlic': 'knoblauch',
    'garlic clove': 'knoblauch',
    'garlic cloves': 'knoblauch',
    'tomato': 'tomate', 'tomatoes': 'tomate', 'cherry tomatoes': 'tomate',
    'tomato paste': '',
    'potato': 'kartoffel', 'potatoes': 'kartoffel',
    'carrot': 'karotte', 'carrots': 'karotte',
    'apple': 'apfel', 'apples': 'apfel',
    'banana': 'banane', 'bananas': 'banane',
    'strawberry': 'erdbeere', 'strawberries': 'erdbeere',
    'blueberries': 'beeren', 'blueberry': 'beeren',
    'herbs': 'kraeuter', 'parsley': 'kraeuter', 'basil': 'kraeuter',
    'chives': 'kraeuter', 'thyme': 'kraeuter', 'rosemary': 'kraeuter',
    'coriander': 'kraeuter',
    'rice': 'reis', 'risotto rice': 'reis', 'arborio rice': 'reis',
    'basmati rice': 'reis',
    'noodles': 'nudeln',
    'minced meat': 'fleisch', 'mince': 'fleisch', 'beef mince': 'fleisch',
    'pork mince': 'fleisch', 'ground beef': 'fleisch', 'beef': 'fleisch',
    'pork': 'fleisch',
    'diced bacon': 'speck', 'lardons': 'speck',
  };

  static final _mehrere = RegExp(
    r'(^|\s)(und|oder|mit|and|or|with)(\s|$)|[&/+]',
  );
  static final _klammern = RegExp(r'\([^)]*\)');
  static final _type = RegExp(r'\b(type|typ|tipo)\s*\d+\b');
  static final _zahlen = RegExp(r'\b\d+([.,]\d+)?\b');
  static final _zweck = RegExp(
    r'\s(zum|zur|für|aus|nach|als|for|to|from|as)\s.*$',
  );

  /// Asset-Pfad zum Namen oder `null`, wenn der Name nicht sicher bekannt ist.
  static String? forName(String name) {
    var n = name.toLowerCase().replaceAll(_klammern, ' ');
    n = n.split(',').first;
    // „Salz und Pfeffer“: zwei Zutaten, ein Icon wäre halb falsch.
    if (_mehrere.hasMatch(n)) return null;
    n = n.replaceAll(_type, ' ').replaceAll(_zahlen, ' ');
    n = n.replaceAll(RegExp(r'\s+'), ' ').trim();
    n = n.replaceFirst(_zweck, '').trim();
    if (n.isEmpty) return null;
    final woerter = n.split(' ');
    final datei =
        _namen[n] ??
        // die letzten zwei Wörter: „large egg yolks“, „frische saure Sahne“
        (woerter.length > 2
            ? _namen[woerter.sublist(woerter.length - 2).join(' ')]
            : null) ??
        _namen[woerter.last] ??
        _namen[n.split(RegExp('[ -]')).last];
    return datei == null || datei.isEmpty ? null : '$_dir/$datei.svg';
  }

  /// Alle Icon-Dateien (für Tests).
  static Iterable<String> get alleDateien => _namen.values
      .where((d) => d.isNotEmpty)
      .toSet()
      .map((d) => '$_dir/$d.svg');
}

/// Zutaten-Icon in fester Größe. Ohne bekanntes Icon bleibt der Platz leer, damit die Namen
/// untereinander bündig stehen.
class ZutatIcon extends StatelessWidget {
  const ZutatIcon(this.name, {super.key, this.size = 36});

  final String name;
  final double size;

  /// Lohnt sich eine Icon-Spalte? Nur wenn mindestens eine Zutat ein Icon hat.
  static bool irgendeins(Iterable<String> namen) =>
      namen.any((n) => ZutatIcons.forName(n) != null);

  @override
  Widget build(BuildContext context) {
    final pfad = ZutatIcons.forName(name);
    return SizedBox(
      width: size,
      height: size,
      child: pfad == null
          ? null
          : SvgPicture.asset(pfad, excludeFromSemantics: true),
    );
  }
}
