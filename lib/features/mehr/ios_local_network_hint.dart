import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/bridge_api.dart';
import '../../core/api/bridge_providers.dart';
import '../../core/models/models.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme.dart';

/// Aktuelle Plattform (austauschbar in Tests).
final targetPlatformProvider = Provider<TargetPlatform>(
  (ref) => defaultTargetPlatform,
);

/// Wartezeit auf iOS, bis bei ausbleibender Verbindung oder leerer Suche der
/// Hinweis auf die Freigabe „Lokales Netzwerk“ erscheint (austauschbar in Tests).
final iosLocalNetworkDelayProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 12),
);

/// Öffnet die iOS-Einstellungen dieser App (`app-settings:`, austauschbar in Tests).
final openAppSettingsProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    try {
      return await launchUrl(
        Uri.parse('app-settings:'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  },
);

/// Auf iOS wahr, wenn ein gekoppelter Rührlink im WLAN über
/// [iosLocalNetworkDelayProvider] hinweg nicht erreichbar ist. Auf Android und
/// im Demo-Modus immer `false`; verschwindet sofort, sobald die Verbindung steht.
final iosUnreachableHintProvider =
    NotifierProvider<IosUnreachableHint, bool>(IosUnreachableHint.new);

class IosUnreachableHint extends Notifier<bool> {
  Timer? _timer;

  @override
  bool build() {
    _timer?.cancel();
    _timer = null;
    if (ref.watch(targetPlatformProvider) != TargetPlatform.iOS) return false;
    if (ref.watch(bridgeTargetProvider) is! NetworkTarget) return false;
    final delay = ref.watch(iosLocalNetworkDelayProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });
    ref.listen(applianceStatusProvider, (_, next) => _sync(next, delay));
    if (_maybeBlocked(ref.read(applianceStatusProvider))) {
      _startTimer(delay);
    }
    return false;
  }

  /// Wahr, solange keine Antwort vom Rührlink vorliegt und der Fehler kein
  /// erfolgreicher Kontakt war (Zertifikat/Token schließen fehlende Freigabe aus).
  static bool _maybeBlocked(AsyncValue<ApplianceStatus> status) {
    if (status.hasValue && !status.hasError) return false;
    if (status.hasError) {
      final err = status.error;
      if (err is BridgeException &&
          (err.kind == BridgeErrorKind.identity ||
              err.kind == BridgeErrorKind.unauthorized)) {
        return false;
      }
    }
    return true;
  }

  void _sync(AsyncValue<ApplianceStatus> status, Duration delay) {
    if (_maybeBlocked(status)) {
      if (!state) _startTimer(delay);
    } else {
      _timer?.cancel();
      _timer = null;
      if (state) state = false;
    }
  }

  void _startTimer(Duration delay) {
    if (_timer != null) return;
    _timer = Timer(delay, () {
      _timer = null;
      if (ref.mounted && _maybeBlocked(ref.read(applianceStatusProvider))) {
        state = true;
      }
    });
  }
}

/// Dezente Hinweiskarte für iOS mit Knopf „Einstellungen öffnen“, wenn
/// „Lokales Netzwerk“ vermutlich verboten ist (bf-019).
class IosLocalNetworkHintCard extends ConsumerWidget {
  const IosLocalNetworkHintCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final openSettings = ref.read(openAppSettingsProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Tokens.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.wifi_off_rounded,
                  color: theme.colorScheme.onSurface,
                  size: 28,
                ),
                const SizedBox(width: Tokens.s + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.iosLocalNetworkTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.iosLocalNetworkText,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.s),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: () => unawaited(openSettings()),
                  icon: const Icon(Icons.settings_outlined, size: 20),
                  label: Text(l10n.iosOpenSettings),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// iOS-Hinweis unter der WLAN-Suche auf der Verbindungsseite: erscheint nach
/// [iosLocalNetworkDelayProvider] ohne Ergebnis (oder bei Fehler) und
/// verschwindet, sobald ein Rührlink gefunden wird. Auf Android unsichtbar.
class IosDiscoveryNetworkHint extends ConsumerStatefulWidget {
  const IosDiscoveryNetworkHint({
    super.key,
    required this.empty,
    this.failed = false,
  });

  final bool empty;
  final bool failed;

  @override
  ConsumerState<IosDiscoveryNetworkHint> createState() =>
      _IosDiscoveryNetworkHintState();
}

class _IosDiscoveryNetworkHintState
    extends ConsumerState<IosDiscoveryNetworkHint> {
  Timer? _timer;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant IosDiscoveryNetworkHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.empty != widget.empty || oldWidget.failed != widget.failed) {
      _sync();
    }
  }

  void _sync() {
    final isIos = ref.read(targetPlatformProvider) == TargetPlatform.iOS;
    if (!isIos || !widget.empty) {
      _timer?.cancel();
      _timer = null;
      if (_timedOut) _timedOut = false;
      return;
    }
    if (widget.failed || _timedOut || _timer != null) return;
    final delay = ref.read(iosLocalNetworkDelayProvider);
    _timer = Timer(delay, () {
      _timer = null;
      if (mounted && widget.empty) setState(() => _timedOut = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(targetPlatformProvider) != TargetPlatform.iOS) {
      return const SizedBox.shrink();
    }
    if (!widget.empty) return const SizedBox.shrink();
    final show =
        widget.failed || _timedOut || ref.watch(iosUnreachableHintProvider);
    if (!show) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.only(top: Tokens.m),
      child: IosLocalNetworkHintCard(),
    );
  }
}
