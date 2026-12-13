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
import '../maschine/bowl_setting.dart';
import '../rezepte/recipe_library.dart';
import 'maschine_koppeln_page.dart';
import '../../ui/theme_mode.dart';

/// Mehr-Tab – gegliedert nach Themen, seltene/gefährliche Aktionen ganz unten:
///
/// 1. Rührlink & Maschine
///    - Verbindung zum Rührlink (/mehr/verbindung – zeigt auch Demo-Modus & Speicher)
///    - Rührlink-Firmware (/mehr/update – mit Update-Badge und Versions-Untertitel)
///    - Maschine neu koppeln (bedingt: Fähigkeit `machine.repair`)
///    - Schüssel ohne Erkennung (Schalter, ab Werk aus, F49)
/// 2. Kochen & Rezepte
///    - Hinweise beim Kochen (/mehr/hinweise – Vibration, Waage, Auto-Weiter, Sicherheit)
///    - Rezepte sichern (/mehr/sicherung)
/// 3. Anzeige
///    - Sprache (Auto / Deutsch / English)
///    - Darstellung (Auto / Hell / Dunkel)
///    - Schriftgröße (Klein / Mittel / Groß)
/// 4. Hilfe & Über
///    - Problem melden (/mehr/problem)
///    - Lizenzen und Bildnachweise (Lizenzseite)
/// 5. Zurücksetzen
///    - Einrichtung neu starten
///    - Rührlink zurücksetzen (mit Sicherheitsabfrage; „Alles löschen“ bei `reset.wipe`)
///
/// Fußzeile: App-Version (`Rührlink App <version>`).
class MehrPage extends ConsumerWidget {
  const MehrPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final info = ref.watch(bridgeInfoProvider).value;
    final canRepair = info?.has('machine.repair') ?? false;
    final hasUpdate =
        ref.watch(bundledUpdateProvider) != null ||
        info?.compat == BridgeCompat.bridgeTooOld;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.tabMehr)),
      body: AdaptivePage(
        primary: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MehrSection(
              title: l10n.mehrGroupDevice,
              children: [
                _MehrTile(
                  icon: const Icon(Icons.router_rounded, size: 32),
                  title: l10n.mehrConnection,
                  showsChevron: true,
                  onTap: () => context.go('/mehr/verbindung'),
                ),
                _MehrTile(
                  icon: Badge(
                    isLabelVisible: hasUpdate,
                    child: const Icon(Icons.system_update_rounded, size: 32),
                  ),
                  title: l10n.updateTitle,
                  subtitle: l10n.updateBridgeVersionShort(info?.fw ?? '–'),
                  showsChevron: true,
                  onTap: () => context.go('/mehr/update'),
                ),
                if (canRepair)
                  _MehrTile(
                    icon: const Icon(Icons.link_rounded, size: 32),
                    title: l10n.repairMachineTile,
                    subtitle: l10n.repairMachineTileText,
                    onTap: () => confirmRepairMachine(context, ref),
                  ),
                const _UnrecognizedBowlRow(),
              ],
            ),
            const SizedBox(height: Tokens.l),
            _MehrSection(
              title: l10n.mehrGroupCooking,
              children: [
                _MehrTile(
                  icon: const Icon(
                    Icons.notifications_active_outlined,
                    size: 32,
                  ),
                  title: l10n.nudgeTitle,
                  showsChevron: true,
                  onTap: () => context.go('/mehr/hinweise'),
                ),
                _MehrTile(
                  icon: const Icon(Icons.inventory_2_outlined, size: 32),
                  title: l10n.backupTitle,
                  showsChevron: true,
                  onTap: () => context.go('/mehr/sicherung'),
                ),
              ],
            ),
            const SizedBox(height: Tokens.l),
            _MehrSection(
              title: l10n.mehrGroupDisplay,
              children: const [_LanguageRow(), _ThemeRow(), _TextSizeRow()],
            ),
            const SizedBox(height: Tokens.l),
            _MehrSection(
              title: l10n.mehrGroupAbout,
              children: [
                _MehrTile(
                  icon: const Icon(Icons.bug_report_outlined, size: 32),
                  title: l10n.problemTitle,
                  subtitle: l10n.problemSubtitle,
                  showsChevron: true,
                  onTap: () => context.go('/mehr/problem'),
                ),
                _MehrTile(
                  icon: const Icon(Icons.description_outlined, size: 32),
                  title: l10n.mehrLicenses,
                  showsChevron: true,
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'Rührlink',
                    applicationVersion: appVersion,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.l),
            _MehrSection(
              title: l10n.mehrGroupReset,
              children: [
                _MehrTile(
                  icon: const Icon(Icons.restart_alt_rounded, size: 32),
                  title: l10n.mehrRestartSetup,
                  onTap: () => ref.read(setupDoneProvider.notifier).set(false),
                ),
                _MehrTile(
                  icon: Icon(
                    Icons.delete_forever_rounded,
                    size: 32,
                    color: theme.colorScheme.error,
                  ),
                  title: l10n.mehrReset,
                  onTap: () => _reset(context, ref),
                ),
              ],
            ),
            const SizedBox(height: Tokens.l),
            Text(
              'Rührlink App $appVersion',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Tokens.s),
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
    } on BridgeException catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(e.code == 'busy' ? l10n.resetBusy : l10n.resetFailed),
        ),
      );
      return;
    }
    if (wipe) await ref.read(recipeLibraryProvider.notifier).kopieVergessen();
    // Brücke ist jetzt leer: Token vergessen, Einrichtung von vorn.
    await ref.read(bridgeTargetProvider.notifier).forget();
    await ref.read(setupDoneProvider.notifier).set(false);
  }
}

/// Gruppe im Mehr-Tab: kurze Überschrift und eine gemeinsame Karte mit
/// feinen Trennlinien zwischen den Zeilen.
class _MehrSection extends StatelessWidget {
  const _MehrSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Tokens.s, 0, Tokens.s, Tokens.s),
          child: Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, thickness: 1),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Einheitliche Zeile in einer Mehr-Gruppe (gleiche Mindesthöhe, Icon links).
class _MehrTile extends StatelessWidget {
  const _MehrTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.showsChevron = false,
  });

  final Widget icon;
  final String title;
  final String? subtitle;
  final bool showsChevron;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      shape: const RoundedRectangleBorder(),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Tokens.m,
        vertical: 4,
      ),
      leading: icon,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: showsChevron
          ? Icon(
              Icons.chevron_right_rounded,
              size: 28,
              color: scheme.onSurfaceVariant,
            )
          : null,
      onTap: onTap,
    );
  }
}

/// Einheitlicher Umschalter (Titel über dem SegmentedButton), damit die drei
/// Beschriftungen auch auf 360 dp Breite und bei großer Schrift einzeilig bleiben.
class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.icon,
    required this.title,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.footnote,
  });

  final IconData icon;
  final String title;
  final List<({T value, String label})> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(Tokens.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 32),
              const SizedBox(width: Tokens.m),
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: Tokens.m),
          SegmentedButton<T>(
            showSelectedIcon: false,
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: Tokens.s),
              ),
              textStyle: WidgetStatePropertyAll(
                theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            segments: [
              for (final s in segments)
                ButtonSegment<T>(
                  value: s.value,
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(s.label, maxLines: 1, softWrap: false),
                  ),
                ),
            ],
            selected: {selected},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
          if (footnote != null) ...[
            const SizedBox(height: Tokens.s),
            Text(
              footnote!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Sprache Auto / Deutsch / English – wirkt sofort und bleibt gespeichert.
class _LanguageRow extends ConsumerWidget {
  const _LanguageRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final wahl = ref.watch(sprachwahlProvider);
    return _ChoiceRow<Sprachwahl>(
      icon: Icons.language_rounded,
      title: l10n.languageTitle,
      segments: [
        (value: Sprachwahl.auto, label: l10n.languageAuto),
        (value: Sprachwahl.de, label: l10n.languageDe),
        (value: Sprachwahl.en, label: l10n.languageEn),
      ],
      selected: wahl,
      onChanged: (s) => ref.read(sprachwahlProvider.notifier).set(s),
      footnote: wahl == Sprachwahl.auto ? l10n.languageAutoDetail : null,
    );
  }
}

/// Darstellung Auto / hell / dunkel – wirkt sofort in der ganzen App.
class _ThemeRow extends ConsumerWidget {
  const _ThemeRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final choice = ref.watch(themeChoiceProvider);
    return _ChoiceRow<AppThemeChoice>(
      icon: Icons.brightness_6_outlined,
      title: l10n.themeTitle,
      segments: [
        (value: AppThemeChoice.auto, label: l10n.themeAuto),
        (value: AppThemeChoice.light, label: l10n.themeLight),
        (value: AppThemeChoice.dark, label: l10n.themeDark),
      ],
      selected: choice,
      onChanged: (s) => ref.read(themeChoiceProvider.notifier).set(s),
    );
  }
}

/// Schriftgröße klein / mittel / groß – wirkt sofort in der ganzen App.
class _TextSizeRow extends ConsumerWidget {
  const _TextSizeRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final size = ref.watch(textSizeProvider);
    return _ChoiceRow<TextSize>(
      icon: Icons.format_size_rounded,
      title: l10n.textSizeTitle,
      segments: [
        (value: TextSize.small, label: l10n.textSizeSmall),
        (value: TextSize.medium, label: l10n.textSizeMedium),
        (value: TextSize.large, label: l10n.textSizeLarge),
      ],
      selected: size,
      onChanged: (s) => ref.read(textSizeProvider.notifier).set(s),
    );
  }
}

/// Schalter „Schüssel ohne Erkennung“ (F49) – ab Werk aus, wirkt sofort.
class _UnrecognizedBowlRow extends ConsumerWidget {
  const _UnrecognizedBowlRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return SwitchListTile(
      shape: const RoundedRectangleBorder(),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Tokens.m,
        vertical: 4,
      ),
      secondary: const Icon(Icons.soup_kitchen_outlined, size: 32),
      title: Text(l10n.unrecognizedBowlTitle),
      subtitle: Text(l10n.unrecognizedBowlDetail),
      value: ref.watch(unrecognizedBowlProvider),
      onChanged: ref.read(unrecognizedBowlProvider.notifier).set,
    );
  }
}
