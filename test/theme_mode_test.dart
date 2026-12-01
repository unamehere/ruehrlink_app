// Darstellung automatisch / hell / dunkel: wird gespeichert und wirkt auf ThemeMode.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/core/storage/app_storage.dart';
import 'package:ruehrlink/ui/theme_mode.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Darstellung wirkt und bleibt gespeichert', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late WidgetRef ref;
    ThemeMode? mode;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
        child: Consumer(
          builder: (context, r, _) {
            ref = r;
            mode = r.watch(themeChoiceProvider).mode;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(mode, ThemeMode.system);

    await ref.read(themeChoiceProvider.notifier).set(AppThemeChoice.dark);
    await tester.pump();
    expect(mode, ThemeMode.dark);
    expect(prefs.getInt('themeChoice'), 2);

    await ref.read(themeChoiceProvider.notifier).set(AppThemeChoice.light);
    await tester.pump();
    expect(mode, ThemeMode.light);
  });
}
