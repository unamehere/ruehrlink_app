import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/app_storage.dart';
import 'app_localizations.dart';

/// Sprache der App (Mehr → Sprache): automatisch nach dem Handy oder fest Deutsch/Englisch.
enum Sprachwahl { auto, de, en }

/// Sprache nach den Einstellungen des Handys: die erste bevorzugte Sprache, die die App kann
/// (Deutsch oder Englisch), sonst Englisch.
Locale spracheFuerHandy(List<Locale>? bevorzugt) {
  for (final l in bevorzugt ?? const <Locale>[]) {
    if (l.languageCode == 'de') return const Locale('de');
    if (l.languageCode == 'en') return const Locale('en');
  }
  return const Locale('en');
}

/// Feste Sprache für `MaterialApp.locale`, `null` = nach dem Handy.
Locale? localeFuer(Sprachwahl wahl) => switch (wahl) {
  Sprachwahl.auto => null,
  Sprachwahl.de => const Locale('de'),
  Sprachwahl.en => const Locale('en'),
};

final sprachwahlProvider = NotifierProvider<SprachwahlNotifier, Sprachwahl>(
  SprachwahlNotifier.new,
);

class SprachwahlNotifier extends Notifier<Sprachwahl> {
  @override
  Sprachwahl build() => switch (ref.read(appStorageProvider).language) {
    'de' => Sprachwahl.de,
    'en' => Sprachwahl.en,
    _ => Sprachwahl.auto,
  };

  Future<void> set(Sprachwahl wahl) async {
    state = wahl;
    await ref
        .read(appStorageProvider)
        .setLanguage(wahl == Sprachwahl.auto ? null : wahl.name);
  }
}

/// Sprache, in der die App gerade läuft (`de` oder `en`) – für Texte, die ohne `BuildContext`
/// entstehen (Einheiten und Zahlen in Zutatenzeilen). Setzt [RuehrlinkApp] bei jedem Aufbau;
/// ohne App (Tests) bleibt es Deutsch.
String aktuelleSprache = 'de';

/// Die Texte der [aktuelleSprache].
AppLocalizations get aktuelleTexte =>
    lookupAppLocalizations(Locale(aktuelleSprache));
