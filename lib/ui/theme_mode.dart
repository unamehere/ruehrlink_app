import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/app_storage.dart';

/// Darstellung der App (Mehr → Darstellung): automatisch (wie das Handy),
/// hell oder dunkel. Die Reihenfolge ist gespeichert, nicht umsortieren.
enum AppThemeChoice {
  auto(ThemeMode.system),
  light(ThemeMode.light),
  dark(ThemeMode.dark);

  const AppThemeChoice(this.mode);
  final ThemeMode mode;
}

final themeChoiceProvider =
    NotifierProvider<ThemeChoiceNotifier, AppThemeChoice>(
      ThemeChoiceNotifier.new,
    );

class ThemeChoiceNotifier extends Notifier<AppThemeChoice> {
  @override
  AppThemeChoice build() {
    final i = ref.read(appStorageProvider).themeChoice;
    return AppThemeChoice.values[i.clamp(0, AppThemeChoice.values.length - 1)];
  }

  Future<void> set(AppThemeChoice choice) async {
    state = choice;
    await ref.read(appStorageProvider).setThemeChoice(choice.index);
  }
}
