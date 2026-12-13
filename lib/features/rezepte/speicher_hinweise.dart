import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/bridge_providers.dart';
import '../../core/storage/app_storage.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/hint_card.dart';
import 'recipe_library.dart';

/// Hinweise oben in der Rezeptliste zum Speicher der Box (bf-002): Übernahme-Angebot nach einem Wechsel auf einen
/// leeren Speicher, „Speicher gewechselt“, Karte fehlt oder ist nicht lesbar. Dezent und wegtippbar.
class SpeicherHinweise extends ConsumerStatefulWidget {
  const SpeicherHinweise({super.key});

  @override
  ConsumerState<SpeicherHinweise> createState() => _SpeicherHinweiseState();
}

class _SpeicherHinweiseState extends ConsumerState<SpeicherHinweise> {
  bool _laeuft = false;

  Future<void> _uebernehmen() async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final lib = ref.read(recipeLibraryProvider);
    setState(() => _laeuft = true);
    try {
      final e = await ref.read(recipeLibraryProvider.notifier).uebernehmeAlle(lib.offer, ausAngebot: true);
      final teile = [
        l10n.libTakenOver(e.angelegt),
        if (e.vorhanden > 0) l10n.libAlreadyThere(e.vorhanden),
        if (e.ohneFoto > 0) l10n.libWithoutPhoto(e.ohneFoto),
        if (e.abgelehnt > 0) l10n.libRejected(e.abgelehnt),
        if (e.rest.isNotEmpty) l10n.libRestLater(e.rest.length),
      ];
      messenger.showSnackBar(SnackBar(content: Text(teile.join(' · '))));
    } finally {
      if (mounted) setState(() => _laeuft = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lib = ref.watch(recipeLibraryProvider);
    final infoState = ref.watch(bridgeInfoProvider);
    final info = infoState.value;
    final storage = info?.storage;
    final prefs = ref.watch(appStorageProvider);
    // Je Box und Zustand weggetippt; läuft die Karte wieder („ok“), gilt das Wegtippen nicht mehr.
    final kartenKey = info == null || storage == null ? null : '${info.id}|${storage.sd}';
    if (storage?.sd == 'ok' && prefs.cardHintDismissed?.startsWith('${info!.id}|') == true) {
      prefs.setCardHintDismissed('');
    }
    final cardProblem = storage?.cardProblem ?? false;
    final karte = cardProblem && prefs.cardHintDismissed != kartenKey;

    final hinweise = <Widget>[
      if (lib.offer.isNotEmpty)
        _Karte(
          icon: Icons.move_to_inbox_outlined,
          text: l10n.libOfferTitle(lib.offer.length),
          detail: l10n.libOfferText,
          aktionen: [
            TextButton(
              onPressed: _laeuft ? null : () => ref.read(recipeLibraryProvider.notifier).angebotVerwerfen(),
              child: Text(l10n.libOfferDiscard),
            ),
            FilledButton(
              onPressed: _laeuft ? null : _uebernehmen,
              child: _laeuft
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l10n.libOfferTake),
            ),
          ],
        )
      // Meldet die Box eine fehlende oder unlesbare Karte, nur die Karten-Meldung zeigen
      // und nicht zusätzlich/stattdessen „Speicher gewechselt“ (bf-019).
      else if (lib.storageChanged && !cardProblem && !infoState.isRefreshing)
        _Karte(
          icon: Icons.sd_card_outlined,
          text: l10n.libChangedTitle,
          detail: l10n.libChangedText,
          onClose: () => ref.read(recipeLibraryProvider.notifier).storageChangeSeen(),
        ),
      if (karte && storage != null)
        _Karte(
          icon: Icons.sd_card_alert_outlined,
          text: storage.sd == 'unreadable' ? l10n.libCardUnreadableTitle : l10n.libCardMissingTitle,
          detail: storage.sd == 'unreadable' ? l10n.libCardUnreadableText : l10n.libCardMissingText,
          onClose: () async {
            await prefs.setCardHintDismissed(kartenKey!);
            if (mounted) setState(() {});
          },
        ),
    ];
    if (hinweise.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final h in hinweise) Padding(padding: const EdgeInsets.only(bottom: Tokens.s), child: h),
      ],
    );
  }
}

class _Karte extends StatelessWidget {
  const _Karte({required this.icon, required this.text, this.detail, this.onClose, this.aktionen = const []});

  final IconData icon;
  final String text;
  final String? detail;
  final VoidCallback? onClose;
  final List<Widget> aktionen;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HintCard(icon: icon, text: text, detail: detail),
            if (aktionen.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Tokens.s),
                child: Wrap(alignment: WrapAlignment.end, spacing: Tokens.s, children: aktionen),
              ),
          ],
        ),
        if (onClose != null)
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              tooltip: context.l10n.asClose,
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: onClose,
            ),
          ),
      ],
    );
  }
}
