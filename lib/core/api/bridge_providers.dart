import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/sprache.dart';
import '../event_log.dart';
import '../models/models.dart';
import '../storage/app_storage.dart';
import 'bridge_api.dart';
import 'fake_bridge_api.dart';
import 'http_bridge_api.dart';
import 'tls_pinning.dart';
import 'tls_upgrade.dart';

/// Mit welcher Brücke die App spricht. Ändern → alle abhängigen Provider bauen neu.
final bridgeTargetProvider =
    NotifierProvider<BridgeTargetNotifier, BridgeTarget>(
      BridgeTargetNotifier.new,
    );

/// Erster verschlüsselter Kontakt: Fingerabdruck, den die Box auf 8443 vorzeigt, oder `null` (Box ≤ 0.6).
/// Austauschbar für Tests (dort gibt es kein Netz).
final tlsProbeProvider = Provider<Future<String?> Function(String host)>(
  (ref) => (host) => probeTlsFingerprint(host),
);

/// Umstieg auf verschlüsselt (austauschbar für Tests).
final tlsUpgradeProvider = Provider<Future<NetworkTarget?> Function(NetworkTarget)>(
  (ref) => (t) => upgradeToTls(t, probe: (host, _) => ref.read(tlsProbeProvider)(host)),
);

class BridgeTargetNotifier extends Notifier<BridgeTarget> {
  bool _upgrading = false;

  @override
  BridgeTarget build() {
    final target = ref.read(appStorageProvider).bridge ?? const DemoTarget();
    if (target is NetworkTarget && !target.secure) Future(tryTlsUpgrade);
    return target;
  }

  /// Gekoppelte Box spricht inzwischen TLS (Update auf 0.7)? Dann ohne Neukoppeln auf verschlüsselt umsteigen.
  Future<void> tryTlsUpgrade() async {
    final current = state;
    if (_upgrading || current is! NetworkTarget || current.secure) return;
    _upgrading = true;
    try {
      final up = await ref.read(tlsUpgradeProvider)(current);
      if (ref.mounted && up != null && identical(state, current)) await select(up);
    } finally {
      _upgrading = false;
    }
  }

  Future<void> select(BridgeTarget target) async {
    appEvents.add('verbindung', switch (target) {
      DemoTarget() => 'Demo-Modus gewählt',
      final NetworkTarget t => 'Rührlink gewählt: ${t.host}:${t.port}',
    });
    state = target;
    await ref.read(appStorageProvider).setBridge(target);
  }

  /// Gespeicherte Brücke samt Token vergessen (z. B. nach dem Zurücksetzen).
  Future<void> forget() async {
    appEvents.add('verbindung', 'Rührlink vergessen');
    state = const DemoTarget();
    await ref.read(appStorageProvider).clearBridge();
  }
}

/// Die aktive [BridgeApi] – Demo (simuliert) oder echte Brücke im WLAN.
final bridgeApiProvider = Provider<BridgeApi>((ref) {
  final api = switch (ref.watch(bridgeTargetProvider)) {
    // Demo-Rezepte und -Gerät in der Sprache der App (Sprachwechsel = neue Demo).
    DemoTarget() => FakeBridgeApi(sprache: ref.watch(appSpracheProvider)),
    final NetworkTarget t => HttpBridgeApi(
      t,
      tlsProbe: ref.read(tlsProbeProvider),
      onTlsAvailable: () => unawaited(ref.read(bridgeTargetProvider.notifier).tryTlsUpgrade()),
    ),
  };
  ref.onDispose(api.close);
  return api;
});

/// Brücke und Gerät inkl. `caps`. Wird neu geholt, wenn das Gerät sich
/// verbindet oder trennt oder die Verbindung zur Box neu steht (Neustart,
/// Speicherwechsel) – dann können sich Fähigkeiten oder Speicher ändern.
final bridgeInfoProvider = FutureProvider<BridgeInfo>((ref) async {
  ref.listen(applianceStatusProvider.select((s) => s.value?.connected), (
    previous,
    next,
  ) {
    if (previous != null && next != null && previous != next) {
      ref.invalidateSelf();
    }
  });
  final api = ref.watch(bridgeApiProvider);
  final sub = api.events().listen((e) {
    if (e is ConnectionEvent && e.online) ref.invalidateSelf();
  });
  ref.onDispose(sub.cancel);
  final info = await api.info();
  if (!ref.mounted) return info;
  // Box wurde im laufenden Betrieb auf 0.7 aktualisiert → jetzt umsteigen, nicht erst beim nächsten Start.
  final target = ref.read(bridgeTargetProvider);
  if (info.has('tls') && target is NetworkTarget && !target.secure) {
    unawaited(ref.read(bridgeTargetProvider.notifier).tryTlsUpgrade());
  }
  appEvents.add(
    'verbindung',
    'Rührlink ${info.fw} (api ${info.api}), Maschine '
        '${info.appliance?.connected == true ? 'verbunden' : 'nicht verbunden'}',
  );
  // Bei jedem Verbinden die Uhrzeit übergeben; Fehler sind hier unkritisch.
  unawaited(api.setTime(DateTime.now()).catchError((Object _) {}));
  return info;
});

/// Live-Status: erst `GET /state`, dann jede `status`-Nachricht vom WebSocket.
/// Reißt der Live-Kanal ab (Box ausgesteckt), wird der Status zum Fehler („Rührlink nicht erreichbar“);
/// steht er wieder, holt die App den Stand neu.
final applianceStatusProvider = StreamProvider<ApplianceStatus>((ref) {
  final api = ref.watch(bridgeApiProvider);
  final out = StreamController<ApplianceStatus>();
  Future<void> fetch() async {
    try {
      final s = await api.state();
      if (!out.isClosed) out.add(s);
    } on BridgeException catch (e, st) {
      if (!out.isClosed) out.addError(e, st);
    }
  }

  // Der Stream liefert bei jeder Änderung den vollständigen Status – eine
  // kurze Lücke zwischen Abfrage und Abo ist daher unkritisch.
  final sub = api.events().listen((e) {
    switch (e) {
      case StatusEvent(:final status):
        out.add(status);
      case ConnectionEvent(online: false):
        out.addError(const BridgeException(BridgeErrorKind.unreachable));
      case ConnectionEvent(online: true):
        unawaited(fetch());
      default:
    }
  });
  unawaited(fetch());
  ref.onDispose(() {
    unawaited(sub.cancel());
    unawaited(out.close());
  });
  return out.stream;
});
