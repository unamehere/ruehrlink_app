import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/app_storage.dart';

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

/// Sprachen des Handys in Reihenfolge der Vorliebe; [RuehrlinkApp] meldet Änderungen.
final handySprachenProvider = NotifierProvider<HandySprachen, List<Locale>>(
  HandySprachen.new,
);

class HandySprachen extends Notifier<List<Locale>> {
  @override
  List<Locale> build() {
    // Mit Widgets (App, Widget-Tests) über die Bindung – dort lassen Tests die Handysprache vorgeben.
    // Ohne Bindung (reine Logik, z. B. Rezeptbibliothek in Unit-Tests) direkt vom System.
    try {
      return WidgetsBinding.instance.platformDispatcher.locales;
    } on FlutterError {
      return PlatformDispatcher.instance.locales;
    }
  }

  void set(List<Locale> locales) => state = locales;
}

/// Sprache, in der die App läuft: `de` oder `en`. Daraus setzt [RuehrlinkApp] `MaterialApp.locale`;
/// Code ohne `BuildContext` (z. B. die simulierte Brücke) liest sie hier.
final appSpracheProvider = Provider<String>((ref) {
  final wahl = ref.watch(sprachwahlProvider);
  return localeFuer(wahl)?.languageCode ??
      spracheFuerHandy(ref.watch(handySprachenProvider)).languageCode;
});
