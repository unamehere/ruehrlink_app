import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/bridge_api.dart';
import '../../core/api/bridge_providers.dart';
import '../../core/models/models.dart';
import '../../core/update/firmware.dart';
import '../../l10n/l10n.dart';
import '../../l10n/sprache.dart';
import '../../ui/layout.dart';
import '../../ui/text_size.dart';
import '../../ui/theme.dart';
import '../../version.dart';
import '../einrichtung/setup_controller.dart';
import '../rezepte/recipe_library.dart';
import 'maschine_koppeln_page.dart';
import '../../ui/theme_mode.dart';

/// Mehr-Tab. Vorerst nur die Verbindung zur Brücke; folgt: Brücke (Firmware,
/// Update, Speicher), Home Assistant, Datensicherung, Hilfe.
class MehrPage extends ConsumerWidget {
  const MehrPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final canRepair =
        ref.watch(bridgeInfoProvider).value?.has('machine.repair') ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabMehr)),
      body: AdaptivePage(
        primary: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.router_rounded, size: 32),
                title: Text(l10n.mehrConnection),
                trailing: const Icon(Icons.chevron_right_rounded, size: 32),
                onTap: () => context.go('/mehr/verbindung'),
              ),
            ),
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: Badge(
                  isLabelVisible:
                      ref.watch(bundledUpdateProvider) != null ||
                      ref.watch(bridgeInfoProvider).value?.compat ==
                          BridgeCompat.bridgeTooOld,
                  child: const Icon(Icons.system_update_rounded, size: 32),
                ),
                title: Text(l10n.updateTitle),
                subtitle: Text(
                  l10n.updateBridgeVersionShort(
                    ref.watch(bridgeInfoProvider).value?.fw ?? '–',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, size: 32),
                onTap: () => context.go('/mehr/update'),
              ),
            ),
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.notifications_active_outlined,
                  size: 32,
                ),
                title: Text(l10n.nudgeTitle),
                trailing: const Icon(Icons.chevron_right_rounded, size: 32),
                onTap: () => context.go('/mehr/hinweise'),
              ),
            ),
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined, size: 32),
                title: Text(l10n.backupTitle),
                trailing: const Icon(Icons.chevron_right_rounded, size: 32),
                onTap: () => context.go('/mehr/sicherung'),
              ),
            ),
            const SizedBox(height: Tokens.s),
            const _TextSizeCard(),
            const SizedBox(height: Tokens.s),
            const _LanguageCard(),
            const SizedBox(height: Tokens.s),
            const _ThemeCard(),
            if (canRepair) ...[
              const SizedBox(height: Tokens.s),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.link_rounded, size: 32),
                  title: Text(l10n.repairMachineTile),
                  subtitle: Text(l10n.repairMachineTileText),
                  onTap: () => confirmRepairMachine(context, ref),
                ),
              ),
            ],
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bug_report_outlined, size: 32),
                title: Text(l10n.problemTitle),
                subtitle: Text(l10n.problemSubtitle),
                trailing: const Icon(Icons.chevron_right_rounded, size: 32),
                onTap: () => context.go('/mehr/problem'),
              ),
            ),
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: const Icon(Icons.restart_alt_rounded, size: 32),
                title: Text(l10n.mehrRestartSetup),
                onTap: () => ref.read(setupDoneProvider.notifier).set(false),
              ),
            ),
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.delete_forever_rounded,
                  size: 32,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(l10n.mehrReset),
                onTap: () => _reset(context, ref),
              ),
            ),
            const SizedBox(height: Tokens.s),
            Card(
              child: ListTile(
                leading: const Icon(Icons.description_outlined, size: 32),
                title: Text(l10n.mehrLicenses),
                trailing: const Icon(Icons.chevron_right_rounded, size: 32),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Rührlink',
                  applicationVersion: appVersion,
                ),
              ),
            ),
            const SizedBox(height: Tokens.l),
            Text(
              'Rührlink App $appVersion',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Werksreset der Brücke – nach deutlicher Sicherheitsabfrage.
  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    // „Alles löschen“ (vor Weitergabe/Verkauf) nur, wenn die Firmware es kann.
    final canWipe =
        ref.read(bridgeInfoProvider).value?.has('reset.wipe') ?? false;
    var wipe = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          icon: Icon(
            Icons.warning_amber_rounded,
            size: 40,
            color: Theme.of(context).colorScheme.error,
          ),
          title: Text(l10n.resetTitle),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(wipe ? l10n.resetWipeText : l10n.resetText),
              if (canWipe) ...[
                const SizedBox(height: Tokens.m),
                CheckboxListTile(
                  value: wipe,
                  onChanged: (v) => setState(() => wipe = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(l10n.resetWipe),
                  subtitle: Text(l10n.resetWipeDetail),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(wipe ? l10n.resetWipeConfirm : l10n.resetConfirm),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    // Vorher vergessen: kommt die Antwort nicht mehr an (Box startet sofort neu), böte die App sonst nach dem
    // Neustart an, die eben gelöschten Rezepte wieder hochzuladen. Schlägt der Reset fehl, holt der Abgleich alles neu.
    if (wipe) await ref.read(recipeLibraryProvider.notifier).kopieVergessen(angebot: false);
    try {
      await ref.read(bridgeApiProvider).reset(wipe: wipe);
    } on BridgeException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.resetFailed)));
      return;
    }
    if (wipe) await ref.read(recipeLibraryProvider.notifier).kopieVergessen();
    // Brücke ist jetzt leer: Token vergessen, Einrichtung von vorn.
    await ref.read(bridgeTargetProvider.notifier).forget();
    await ref.read(setupDoneProvider.notifier).set(false);
  }
}

/// Schriftgröße klein / mittel / groß – wirkt sofort in der ganzen App.
class _TextSizeCard extends ConsumerWidget {
  const _TextSizeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final size = ref.watch(textSizeProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.format_size_rounded, size: 32),
                const SizedBox(width: Tokens.m),
                Expanded(
                  child: Text(
                    l10n.textSizeTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.m),
            SegmentedButton<TextSize>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: TextSize.small,
                  label: Text(l10n.textSizeSmall),
                ),
                ButtonSegment(
                  value: TextSize.medium,
                  label: Text(l10n.textSizeMedium),
                ),
                ButtonSegment(
                  value: TextSize.large,
                  label: Text(l10n.textSizeLarge),
                ),
              ],
              selected: {size},
              onSelectionChanged: (s) =>
                  ref.read(textSizeProvider.notifier).set(s.first),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sprache automatisch / Deutsch / Englisch – wirkt sofort und bleibt gespeichert.
class _LanguageCard extends ConsumerWidget {
  const _LanguageCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final wahl = ref.watch(sprachwahlProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.language_rounded, size: 32),
                const SizedBox(width: Tokens.m),
                Expanded(
                  child: Text(
                    l10n.languageTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.m),
            SegmentedButton<Sprachwahl>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: Sprachwahl.auto,
                  label: Text(l10n.languageAuto),
                ),
                ButtonSegment(
                  value: Sprachwahl.de,
                  label: Text(l10n.languageDe),
                ),
                ButtonSegment(
                  value: Sprachwahl.en,
                  label: Text(l10n.languageEn),
                ),
              ],
              selected: {wahl},
              onSelectionChanged: (s) =>
                  ref.read(sprachwahlProvider.notifier).set(s.first),
            ),
            if (wahl == Sprachwahl.auto) ...[
              const SizedBox(height: Tokens.s),
              Text(
                l10n.languageAutoDetail,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Darstellung automatisch / hell / dunkel – wirkt sofort in der ganzen App.
class _ThemeCard extends ConsumerWidget {
  const _ThemeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final choice = ref.watch(themeChoiceProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.brightness_6_outlined, size: 32),
                const SizedBox(width: Tokens.m),
                Expanded(
                  child: Text(
                    l10n.themeTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.m),
            SegmentedButton<AppThemeChoice>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: AppThemeChoice.auto,
                  label: Text(l10n.themeAuto),
                ),
                ButtonSegment(
                  value: AppThemeChoice.light,
                  label: Text(l10n.themeLight),
                ),
                ButtonSegment(
                  value: AppThemeChoice.dark,
                  label: Text(l10n.themeDark),
                ),
              ],
              selected: {choice},
              onSelectionChanged: (s) =>
                  ref.read(themeChoiceProvider.notifier).set(s.first),
            ),
          ],
        ),
      ),
    );
  }
}
