import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Illustrationen für Zutaten und Programme.
///
/// Vorerst Platzhalter aus Microsoft Fluent Emoji 3D (MIT, siehe
/// `assets/illustrations/LICENSE-fluentui-emoji.txt` und `docs/illustrationen.md`).
/// Später ersetzt ein eigener Satz im Rührlink-Stil die Dateien – die Namen hier bleiben.
abstract final class Illustrations {
  static const _dir = 'assets/illustrations';

  /// Englische Stichwörter: nur als ganzes Wort (auch mit Plural-s/-es), damit „herb“ nicht in
  /// „Herbst“, „cheese“ nicht in „cheesecake“ und „apple“ nicht in „pineapple“ trifft. Werden vor
  /// den deutschen geprüft – sonst träfe „brot“ in „chicken broth“ das Brot. Reihenfolge zählt.
  static const _englisch = <(String, String)>[
    ('broth', 'pot_of_food'),
    ('stock', 'pot_of_food'),
    ('ice cream', 'ice'),
    ('cheesecake', 'shortcake'),
    ('cream cheese', 'cheese_wedge'),
    ('flour', 'sheaf_of_rice'),
    ('semolina', 'sheaf_of_rice'),
    ('yeast', 'bread'),
    ('flatbread', 'flatbread'),
    ('bread', 'bread'),
    ('pretzel', 'pretzel'),
    ('pancake', 'pancakes'),
    ('crepe', 'pancakes'),
    ('cake', 'shortcake'),
    ('cheese', 'cheese_wedge'),
    ('cream', 'glass_of_milk'),
    ('milk', 'glass_of_milk'),
    ('yogurt', 'glass_of_milk'),
    ('yoghurt', 'glass_of_milk'),
    ('egg', 'egg'),
    ('egg white', 'egg'),
    ('meringue', 'egg'),
    ('salt', 'salt'),
    ('water', 'droplet'),
    ('ice', 'ice'),
    ('honey', 'honey_pot'),
    ('sugar', 'honey_pot'),
    ('chocolate', 'chocolate_bar'),
    ('cocoa', 'chocolate_bar'),
    ('coffee', 'hot_beverage'),
    ('wine', 'wine_glass'),
    ('oil', 'olive'),
    ('lemon', 'lemon'),
    ('onion', 'onion'),
    ('shallot', 'onion'),
    ('garlic', 'garlic'),
    ('tomato', 'tomato'),
    ('potato', 'potato'),
    ('carrot', 'carrot'),
    ('cucumber', 'cucumber'),
    ('strawberry', 'strawberry'),
    ('strawberries', 'strawberry'),
    ('blueberry', 'blueberries'),
    ('blueberries', 'blueberries'),
    ('pineapple', 'pineapple'),
    ('apple', 'red_apple'),
    ('banana', 'banana'),
    ('mushroom', 'mushroom'),
    ('bell pepper', 'bell_pepper'),
    ('sweet pepper', 'bell_pepper'),
    ('chilli', 'hot_pepper'),
    ('jalapeño', 'hot_pepper'),
    ('jalapeno', 'hot_pepper'),
    ('broccoli', 'broccoli'),
    ('spinach', 'leafy_green'),
    ('lettuce', 'leafy_green'),
    ('salad', 'leafy_green'),
    ('herb', 'herb'),
    ('parsley', 'herb'),
    ('basil', 'herb'),
    ('coriander', 'herb'),
    ('peanut', 'peanuts'),
    ('coconut', 'coconut'),
    ('hazelnut', 'peanuts'),
    ('walnut', 'peanuts'),
    ('nut', 'peanuts'),
    ('grape', 'grapes'),
    ('cherry', 'cherries'),
    ('cherries', 'cherries'),
    ('peach', 'peach'),
    ('bacon', 'bacon'),
    ('chicken', 'poultry_leg'),
    ('beef', 'cut_of_meat'),
    ('pork', 'cut_of_meat'),
    ('mince', 'cut_of_meat'),
    ('meat', 'cut_of_meat'),
    ('salmon', 'fish'),
    ('fish', 'fish'),
    ('shrimp', 'shrimp'),
    ('prawn', 'shrimp'),
    ('rice', 'cooked_rice'),
    ('noodle', 'spaghetti'),
    ('soup', 'pot_of_food'),
    ('stew', 'pot_of_food'),
    ('loaf', 'bread'),
  ];

  static final _englischMuster = [
    for (final (key, file) in _englisch)
      (
        RegExp('(^|[^a-zäöüß])${RegExp.escape(key)}(s|es)?([^a-zäöüß]|\$)'),
        file,
      ),
  ];

  /// Stichwort (klein, Teil des Zutatennamens) → Bild. Reihenfolge zählt: das erste Stichwort,
  /// das im Namen vorkommt, gewinnt („Eigelb“ vor „Ei“ wäre z. B. ein eigener Eintrag).
  static const _byKeyword = <(String, String)>[
    ('eischnee', 'egg'),
    ('mehl', 'sheaf_of_rice'),
    ('grieß', 'sheaf_of_rice'),
    ('hefe', 'bread'),
    ('brot', 'bread'),
    ('brötchen', 'baguette_bread'),
    ('baguette', 'baguette_bread'),
    ('brezel', 'pretzel'),
    ('fladen', 'flatbread'),
    ('pizza', 'pizza'),
    ('croissant', 'croissant'),
    ('pfannkuchen', 'pancakes'),
    ('crêpe', 'pancakes'),
    ('kuchen', 'shortcake'),
    ('torte', 'shortcake'),
    ('sahne', 'glass_of_milk'),
    ('milchreis', 'cooked_rice'), // vor „milch“
    ('milch', 'glass_of_milk'),
    ('joghurt', 'glass_of_milk'),
    ('quark', 'glass_of_milk'),
    ('butter', 'butter'),
    ('käse', 'cheese_wedge'),
    ('parmesan', 'cheese_wedge'),
    ('eiweiß', 'egg'),
    ('eigelb', 'egg'),
    ('eier', 'egg'),
    ('ei', 'egg'),
    ('salz', 'salt'),
    ('wasser', 'droplet'),
    ('eis', 'ice'),
    ('honig', 'honey_pot'),
    ('zucker', 'honey_pot'),
    ('schokolade', 'chocolate_bar'),
    ('kakao', 'chocolate_bar'),
    ('kaffee', 'hot_beverage'),
    ('wein', 'wine_glass'),
    ('öl', 'olive'),
    ('olive', 'olive'),
    ('zitrone', 'lemon'),
    ('zwiebel', 'onion'),
    ('knoblauch', 'garlic'),
    ('tomate', 'tomato'),
    ('kartoffel', 'potato'),
    ('karotte', 'carrot'),
    ('möhre', 'carrot'),
    ('gurke', 'cucumber'),
    ('erdbeere', 'strawberry'),
    ('apfel', 'red_apple'),
    ('banane', 'banana'),
    ('pilz', 'mushroom'),
    ('champignon', 'mushroom'),
    ('chili', 'hot_pepper'),
    ('paprika', 'bell_pepper'),
    ('brokkoli', 'broccoli'),
    ('spinat', 'leafy_green'),
    ('salat', 'leafy_green'),
    ('kräuter', 'herb'),
    ('petersilie', 'herb'),
    ('basilikum', 'herb'),
    ('avocado', 'avocado'),
    ('erdnuss', 'peanuts'),
    ('nuss', 'peanuts'),
    ('kokos', 'coconut'),
    ('traube', 'grapes'),
    ('kirsche', 'cherries'),
    ('pfirsich', 'peach'),
    ('ananas', 'pineapple'),
    ('heidelbeere', 'blueberries'),
    ('blaubeere', 'blueberries'),
    ('kiwi', 'kiwi_fruit'),
    ('speck', 'bacon'),
    ('hähnchen', 'poultry_leg'),
    ('huhn', 'poultry_leg'),
    ('fleisch', 'cut_of_meat'),
    ('hack', 'cut_of_meat'),
    ('fisch', 'fish'),
    ('lachs', 'fish'),
    ('garnele', 'shrimp'),
    ('reis', 'cooked_rice'),
    ('risotto', 'cooked_rice'),
    ('nudel', 'spaghetti'),
    ('spaghetti', 'spaghetti'),
    ('pasta', 'spaghetti'),
    ('suppe', 'pot_of_food'),
    ('eintopf', 'pot_of_food'),
  ];

  /// Allgemeine Bilder für Programme und leere Zustände.
  static const bowl = '$_dir/bowl_with_spoon_3d.png';
  static const pot = '$_dir/pot_of_food_3d.png';
  static const pan = '$_dir/shallow_pan_of_food_3d.png';
  static const rest = '$_dir/hourglass_not_done_3d.png';
  static const timer = '$_dir/timer_clock_3d.png';
  static const test = '$_dir/test_tube_3d.png';
  static const cooking = '$_dir/cooking_3d.png';

  /// Bild zu einem Namen (Zutat oder Programm), `null` wenn nichts passt.
  static String? forName(String name) {
    final n = name.toLowerCase();
    for (final (muster, file) in _englischMuster) {
      if (muster.hasMatch(n)) return '$_dir/${file}_3d.png';
    }
    for (final (key, file) in _byKeyword) {
      if (_containsWord(n, key)) return '$_dir/${file}_3d.png';
    }
    return null;
  }

  /// Kurze Stichwörter wie „ei“ nur als eigenes Wort bzw. Wortanfang/-ende, damit
  /// „Weizenmehl“ nicht zu „Ei“ wird. Lange Stichwörter dürfen überall stehen.
  static bool _containsWord(String text, String key) {
    if (key.length > 3) return text.contains(key);
    return RegExp('(^|[^a-zäöüß])$key([^a-zäöüß]|\$)').hasMatch(text);
  }

  /// Lizenz von Fluent Emoji im Lizenz-Bildschirm der App anzeigen.
  static void registerLicense() {
    LicenseRegistry.addLicense(() async* {
      final text = await rootBundle.loadString(
        '$_dir/LICENSE-fluentui-emoji.txt',
      );
      yield LicenseEntryWithLineBreaks(['Fluent Emoji (Microsoft)'], text);
    });
  }
}

/// Illustration in fester Größe, ohne Rahmen. Fehlt das Bild, bleibt der Platz leer.
class Illustration extends StatelessWidget {
  const Illustration(this.asset, {super.key, this.size = 64});

  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    errorBuilder: (context, error, stack) =>
        SizedBox(width: size, height: size),
    semanticLabel: kDebugMode ? asset : null,
    excludeFromSemantics: !kDebugMode,
  );
}
