import '../models/json.dart';

/// Beispielrezepte für den Demo-Modus – so, wie sie auf einer Brücke liegen würden.
///
/// Das sind Daten, keine Oberflächentexte (daher nicht in `app_de.arb`). Ohne Fotos: die
/// App zeigt dann eine Illustration passend zum Titel. Maschinenwerte nutzen die Stufen der
/// Demo-Maschine (`FakeBridgeApi.demoSpeeds`, wie KCL95): 1–4 Rührintervall, 5 = min … 12 = max.
///
/// Zutaten stehen bei den Schritten; die Gesamtliste oben (`ingredients`) zählt die App daraus
/// zusammen und schreibt sie beim Speichern mit.
/// [sprache] `de` (Vorgabe) oder `en`: auf Englisch dieselben Rezepte übersetzt (andere wie `en`).
List<Json> demoRecipes({String sprache = 'de'}) =>
    sprache == 'de' ? _deutsch() : [for (final r in _deutsch()) _englisch(r)];

List<Json> _deutsch() => [
  _recipe(
    n: 1,
    title: 'Dinkel-Brot',
    servings: 1,
    tags: ['Brot', 'Teig'],
    steps: [
      {
        'text': 'Mehl und Wasser in die Schüssel wiegen.',
        'tool': 'knethaken',
        'ingredients': [
          {'amount': 500, 'unit': 'g', 'name': 'Dinkelmehl 630'},
          {'amount': 330, 'unit': 'g', 'name': 'Wasser, lauwarm'},
        ],
      },
      {
        'text': 'Salz und Hefe dazugeben.',
        'ingredients': [
          {'amount': 10, 'unit': 'g', 'name': 'Salz'},
          {'amount': 7, 'unit': 'g', 'name': 'Trockenhefe'},
        ],
      },
      {
        'text': 'Langsam unterrühren.',
        'machine': {'temperature': 0, 'time': 60, 'speed': 5},
      },
      {
        'text': 'Zu einem glatten Teig kneten.',
        'machine': {'temperature': 0, 'time': 240, 'speed': 6},
      },
      {
        'text':
            'Abgedeckt 1 Stunde gehen lassen, formen und bei 230 °C '
            'etwa 40 Minuten backen.',
      },
    ],
  ),
  _recipe(
    n: 2,
    title: 'Pfannkuchen',
    servings: 4,
    tags: ['Süß', 'Schnell'],
    steps: [
      {
        'text': 'Mehl und Milch in die Schüssel geben.',
        'tool': 'schneebesen',
        'ingredients': [
          {'amount': 250, 'unit': 'g', 'name': 'Weizenmehl'},
          {'amount': 500, 'unit': 'g', 'name': 'Milch'},
        ],
      },
      {
        'text': 'Eier und Salz dazugeben.',
        'ingredients': [
          {'amount': 3, 'unit': '', 'name': 'Eier'},
          {'amount': 0, 'unit': '', 'name': 'Prise Salz'},
        ],
      },
      {
        'text': 'Glatt rühren.',
        'machine': {'temperature': 0, 'time': 60, 'speed': 8},
      },
      {
        'text':
            '20 Minuten quellen lassen, dann in einer heißen Pfanne mit '
            'etwas Butter dünn ausbacken.',
      },
    ],
  ),
  _recipe(
    n: 3,
    title: 'Risotto mit Parmesan',
    servings: 4,
    tags: ['Herzhaft', 'Warm'],
    steps: [
      {
        'text': 'Zwiebel fein würfeln, mit dem Öl anbraten.',
        'tool': 'kochRuehrelement',
        'ingredients': [
          {'amount': 100, 'unit': 'g', 'name': 'Zwiebel'},
          {'amount': 10, 'unit': 'g', 'name': 'Olivenöl'},
        ],
        'machine': {'temperature': 140, 'time': 180, 'speed': 1},
      },
      {
        'text': 'Reis hinzufügen und glasig dünsten.',
        'ingredients': [
          {'amount': 300, 'unit': 'g', 'name': 'Risottoreis'},
        ],
        'machine': {'temperature': 140, 'time': 120, 'speed': 1},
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
  ),
  _recipe(
    n: 4,
    title: 'Baiser',
    servings: 20,
    tags: ['Süß', 'Backen'],
    steps: [
      {
        'text': 'Eiweiß und Salz in die saubere, fettfreie Schüssel geben, steif schlagen.',
        'tool': 'schneebesen',
        'ingredients': [
          {'amount': 4, 'unit': '', 'name': 'Eiweiß'},
          {'amount': 0, 'unit': '', 'name': 'Prise Salz'},
        ],
        'machine': {'temperature': 0, 'time': 90, 'speed': 12},
      },
      {
        'text': 'Zucker langsam einrieseln lassen und weiterschlagen.',
        'ingredients': [
          {'amount': 200, 'unit': 'g', 'name': 'Zucker'},
        ],
        'machine': {'temperature': 0, 'time': 120, 'speed': 11},
      },
      {
        'text':
            'Tupfen aufs Blech spritzen und bei 100 °C etwa 90 Minuten '
            'trocknen lassen.',
      },
    ],
  ),
];

Json _recipe({
  required int n,
  required String title,
  required int servings,
  required List<String> tags,
  required List<Json> steps,
}) => {
  'id': '4f1c2a8e-0d1b-4c6e-9a51-6d0b1e7f2a0$n',
  'rev': n,
  'updated': '2026-11-14T08:00:00Z',
  'title': title,
  'servings': servings,
  'photo': null,
  'tags': tags,
  'steps': steps,
};

/// Englische Fassung eines Demo-Rezepts (Titel, Tags, Schritte, Zutaten).
Json _englisch(Json r) => {
  ...r,
  'title': _en(r['title']! as String),
  'tags': [for (final t in r['tags']! as List) _en(t as String)],
  'steps': [
    for (final s in (r['steps']! as List).cast<Json>())
      {
        ...s,
        'text': _en(s['text']! as String),
        if (s['ingredients'] != null)
          'ingredients': [
            for (final i in (s['ingredients']! as List).cast<Json>())
              {...i, 'name': _en(i['name']! as String)},
          ],
      },
  ],
};

String _en(String de) {
  final en = _demoEnglisch[de];
  assert(en != null, 'Demo-Text ohne englische Fassung: $de');
  return en ?? de;
}

const _demoEnglisch = {
  // Dinkel-Brot
  'Dinkel-Brot': 'Spelt bread',
  'Brot': 'Bread',
  'Teig': 'Dough',
  'Mehl und Wasser in die Schüssel wiegen.':
      'Weigh the flour and water into the bowl.',
  'Dinkelmehl 630': 'spelt flour (type 630)',
  'Wasser, lauwarm': 'water, lukewarm',
  'Salz und Hefe dazugeben.': 'Add the salt and yeast.',
  'Salz': 'salt',
  'Trockenhefe': 'dried yeast',
  'Langsam unterrühren.': 'Stir in slowly.',
  'Zu einem glatten Teig kneten.': 'Knead into a smooth dough.',
  'Abgedeckt 1 Stunde gehen lassen, formen und bei 230 °C etwa 40 Minuten backen.': 'Cover and leave to rise for 1 hour, shape and bake at 230 °C for about 40 minutes.',
  // Pfannkuchen
  'Pfannkuchen': 'Pancakes',
  'Süß': 'Sweet',
  'Schnell': 'Quick',
  'Mehl und Milch in die Schüssel geben.':
      'Put the flour and milk into the bowl.',
  'Weizenmehl': 'plain flour',
  'Milch': 'milk',
  'Eier und Salz dazugeben.': 'Add the eggs and salt.',
  'Eier': 'eggs',
  'Prise Salz': 'pinch of salt',
  'Glatt rühren.': 'Stir until smooth.',
  '20 Minuten quellen lassen, dann in einer heißen Pfanne mit etwas Butter dünn ausbacken.': 'Leave to rest for 20 minutes, then fry thin pancakes in a hot pan with a little butter.',
  // Risotto
  'Risotto mit Parmesan': 'Parmesan risotto',
  'Herzhaft': 'Savoury',
  'Warm': 'Warm',
  'Zwiebel fein würfeln, mit dem Öl anbraten.':
      'Finely dice the onion and fry it in the oil.',
  'Zwiebel': 'onion',
  'Olivenöl': 'olive oil',
  'Reis hinzufügen und glasig dünsten.':
      'Add the rice and sweat until translucent.',
  'Risottoreis': 'risotto rice',
  'Brühe dazugießen und garen, bis der Reis bissfest ist.':
      'Pour in the stock and cook until the rice is al dente.',
  'Gemüsebrühe, heiß': 'vegetable stock, hot',
  'Parmesan und Butter unterrühren, abschmecken.':
      'Stir in the Parmesan and butter, season to taste.',
  'Parmesan': 'Parmesan',
  'Butter': 'butter',
  // Baiser
  'Baiser': 'Meringue',
  'Backen': 'Baking',
  'Eiweiß und Salz in die saubere, fettfreie Schüssel geben, steif schlagen.': 'Put the egg whites and salt into the clean, grease-free bowl and whisk until stiff.',
  'Eiweiß': 'egg whites',
  'Zucker langsam einrieseln lassen und weiterschlagen.':
      'Slowly sprinkle in the sugar and keep whisking.',
  'Zucker': 'sugar',
  'Tupfen aufs Blech spritzen und bei 100 °C etwa 90 Minuten trocknen lassen.': 'Pipe small mounds onto the baking tray and dry at 100 °C for about 90 minutes.',
};
