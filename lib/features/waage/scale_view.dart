import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/bridge_api.dart';
import '../../core/api/bridge_providers.dart';
import '../../l10n/l10n.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/big_button.dart';
import 'scale.dart';

/// Waage mit großer Zahl und Tara-Knopf. Mit [target] als Einwiege-Hilfe: Ring füllt sich,
/// grau → bernstein (fast) → grün (passt) → rot (zu viel), kurze Vibration beim Erreichen.
///
/// Einsetzbar im Kochmodus (Schritt mit `weigh`), im Waage-Fenster des Koch-Tabs usw.
/// So lange muss das Gewicht ruhig im Zielbereich liegen, bevor es als „fertig eingewogen“ gilt.
const scaleSettleTime = Duration(milliseconds: 2500);

/// Danach bleibt „Passt!“ so lange sichtbar (mit Balken und „Hier bleiben“), bevor es weitergeht.
const scaleAdvanceDelay = Duration(seconds: 3);

/// Ruhig heißt: Das Gewicht ändert sich um höchstens so viel (Rieseln zählt nicht als ruhig).
double scaleStillTolerance(double target) => (target * 0.01).clamp(2, 5);

class ScaleView extends ConsumerStatefulWidget {
  const ScaleView({
    super.key,
    this.target,
    this.ingredient,
    this.size = 240,
    this.autoTare = false,
    this.onReached,
    this.onSettled,
    this.onNet,
  });

  /// Beim ersten Messwert einmal Tara setzen (Kochmodus: jede Zutat für sich wiegen).
  final bool autoTare;

  /// Wird einmal aufgerufen, wenn das Gewicht in den Zielbereich kommt.
  final VoidCallback? onReached;

  /// Wird einmal aufgerufen, wenn das Gewicht [scaleSettleTime] ruhig im Zielbereich lag und
  /// danach [scaleAdvanceDelay] lang „Passt!“ zu sehen war (für „automatisch zur nächsten
  /// Zutat“). Ändert sich das Gewicht oder verlässt es den Bereich, beginnt die Zeit neu;
  /// „Hier bleiben“ bricht ab.
  final VoidCallback? onSettled;

  /// Angezeigtes Gewicht nach Tara bei jeder Änderung; `null`, solange kein gültiger Wert da ist
  /// (keine Verbindung, Tara läuft oder ist fehlgeschlagen).
  final ValueChanged<double?>? onNet;

  /// Zielmenge in Gramm (`null` = einfach wiegen).
  final double? target;

  /// Was eingewogen wird, z. B. „Dinkelmehl 630“ (optional, über der Zahl).
  final String? ingredient;

  /// Durchmesser des Rings.
  final double size;

  @override
  ConsumerState<ScaleView> createState() => _ScaleViewState();
}

enum _AutoTarePhase { pending, taring, waitingFreshReading, failed, ready }

class _ScaleViewState extends ConsumerState<ScaleView> {
  final _smoother = ScaleSmoother();
  final DateTime _clockOrigin = DateTime(2026);
  int _ticks = 0;
  ScaleReading? _lastRawReading;
  late final Timer _tick;
  bool _taring = false;
  late _AutoTarePhase _autoTarePhase;
  ScaleReading? _tareBaseline;
  bool _reached = false;
  bool _settled = false;
  Timer? _settle;
  double? _settleFrom;
  Timer? _advance;
  bool _stay = false;
  bool _showGross = false;
  ScaleZone? _lastZone;
  double? _gemeldet;

  DateTime _smootherNow() => _clockOrigin.add(scaleUpdateInterval * _ticks);

  @override
  void initState() {
    super.initState();
    _autoTarePhase = widget.autoTare
        ? _AutoTarePhase.pending
        : _AutoTarePhase.ready;
    // Fester 1-Hz-Takt für ruhige Anzeige und „verbindet …“ bei Stille.
    _tick = Timer.periodic(scaleUpdateInterval, (_) {
      _ticks++;
      _smoother.tick(_smootherNow());
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(ScaleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoTare != widget.autoTare) {
      _autoTarePhase = widget.autoTare
          ? _AutoTarePhase.pending
          : _AutoTarePhase.ready;
      _tareBaseline = null;
    }
  }

  @override
  void dispose() {
    _tick.cancel();
    _settle?.cancel();
    _advance?.cancel();
    super.dispose();
  }

  Future<void> _tare({bool auto = false}) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final needsAutoTare = auto || _autoTarePhase != _AutoTarePhase.ready;
    final before = ref.read(scaleProvider).value;
    setState(() {
      _taring = true;
      if (needsAutoTare) _autoTarePhase = _AutoTarePhase.taring;
    });
    try {
      await ref.read(bridgeApiProvider).tareScale();
      unawaited(HapticFeedback.selectionClick());
      if (!mounted) return;
      final current = ref.read(scaleProvider).value;
      if (needsAutoTare) {
        // Manchmal (Demo-Modus, schnelles WS) kommt der 0-g-Messwert schon während tareScale().
        final gotZero =
            current != null &&
            !identical(current, before) &&
            displayGrams(current.net) == 0;
        setState(() {
          _taring = false;
          _smoother.reset();
          _lastRawReading = current;
          if (gotZero) {
            _smoother.add(current, now: _smootherNow());
            _tareBaseline = null;
            _autoTarePhase = _AutoTarePhase.ready;
          } else {
            _tareBaseline = current;
            _autoTarePhase = _AutoTarePhase.waitingFreshReading;
          }
        });
      } else {
        final gotFresh = current != null && !identical(current, before);
        setState(() {
          _taring = false;
          _smoother.reset(keepDisplayed: !gotFresh);
          _lastRawReading = current;
          if (gotFresh) {
            _smoother.add(current, now: _smootherNow());
          }
        });
      }
    } on BridgeException {
      if (!auto) {
        messenger.showSnackBar(SnackBar(content: Text(l10n.scaleTareFailed)));
      }
      if (mounted) {
        setState(() {
          _taring = false;
          if (needsAutoTare) _autoTarePhase = _AutoTarePhase.failed;
        });
      }
    }
  }

  void _cancelAdvance() {
    _advance?.cancel();
    _advance = null;
  }

  /// „Hier bleiben“: für diese Zutat nicht mehr automatisch weiter.
  void _stayHere() => setState(() {
    _stay = true;
    _settle?.cancel();
    _settle = null;
    _cancelAdvance();
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rawReading = ref.watch(scaleProvider).value;
    final connected =
        ref.watch(applianceStatusProvider).value?.connected ?? false;
    final live =
        rawReading != null &&
        DateTime.now().difference(rawReading.at) < scaleStaleAfter;
    if (rawReading != null && !identical(rawReading, _lastRawReading)) {
      _lastRawReading = rawReading;
      if (live) {
        _smoother.add(rawReading, now: _smootherNow());
      }
    }
    final reading = live ? _smoother.current : null;
    final net = reading?.net;
    final gross = reading?.gross;
    final target = widget.target;
    // Tara gibt es erst mit Fähigkeit `scale.tare` (alle bisherigen Firmwares haben sie).
    final canTare =
        ref.watch(bridgeInfoProvider).value?.has('scale.tare') ?? true;

    if (widget.autoTare &&
        canTare &&
        live &&
        _autoTarePhase == _AutoTarePhase.pending) {
      _autoTarePhase = _AutoTarePhase.taring;
      // nach dem Bauen, nicht währenddessen (setState in _tare)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _autoTarePhase == _AutoTarePhase.taring) {
          unawaited(_tare(auto: true));
        }
      });
    }
    if (_autoTarePhase == _AutoTarePhase.waitingFreshReading &&
        live &&
        !identical(rawReading, _tareBaseline)) {
      _autoTarePhase = _AutoTarePhase.ready;
      _tareBaseline = null;
    }
    // Erst nach erfolgreicher Auto-Tara und frischem Messwert bewerten, sonst zählt der Schüsselinhalt mit.
    final tareReady =
        !widget.autoTare || !canTare || _autoTarePhase == _AutoTarePhase.ready;
    final gueltig = tareReady && !_taring ? net : null;
    if (widget.onNet != null && gueltig != _gemeldet) {
      _gemeldet = gueltig;
      // nach dem Bauen: der Empfänger darf setState aufrufen
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onNet?.call(gueltig);
      });
    }
    final zone = net != null && target != null && tareReady
        ? scaleZone(net, target)
        : null;
    if (zone == ScaleZone.onTarget && _lastZone != ScaleZone.onTarget) {
      unawaited(HapticFeedback.mediumImpact());
      if (!_reached) {
        _reached = true;
        final cb = widget.onReached;
        if (cb != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => cb());
        }
      }
    }
    if (zone == ScaleZone.onTarget && net != null && !_stay) {
      // Noch in Bewegung (z. B. Mehl rieselt nach)? Dann Zeit neu beginnen.
      final from = _settleFrom;
      if (from != null && (net - from).abs() > scaleStillTolerance(target!)) {
        _settle?.cancel();
        _settle = null;
        _cancelAdvance();
      }
      if (_settle == null &&
          _advance == null &&
          !_settled &&
          widget.onSettled != null) {
        _settleFrom = net;
        _settle = Timer(scaleSettleTime, () {
          _settle = null;
          if (!mounted || _settled) return;
          setState(() {
            _advance = Timer(scaleAdvanceDelay, () {
              if (!mounted || _settled) return;
              setState(() {
                _advance = null;
                _settled = true;
              });
              widget.onSettled?.call();
            });
          });
        });
      }
    } else {
      _settle?.cancel();
      _settle = null;
      _settleFrom = null;
      _cancelAdvance();
    }
    _lastZone = zone;

    final color = switch (zone) {
      ScaleZone.below || null => scheme.onSurfaceVariant,
      ScaleZone.near => Tokens.glow,
      ScaleZone.onTarget => const Color(0xFF2E7D32),
      ScaleZone.over => scheme.error,
    };

    final tareFailed =
        widget.autoTare && canTare && _autoTarePhase == _AutoTarePhase.failed;
    final taringAuto =
        widget.autoTare &&
        canTare &&
        (_autoTarePhase == _AutoTarePhase.taring ||
            _autoTarePhase == _AutoTarePhase.waitingFreshReading);

    final String hint;
    if (!connected) {
      hint = l10n.scaleNotConnected;
    } else if (tareFailed) {
      hint = l10n.scaleAutoTareFailed;
    } else if (taringAuto) {
      hint = l10n.scaleTaring;
    } else if (net == null || (target != null && zone == null)) {
      hint = l10n.scaleWaiting;
    } else if (target == null) {
      hint = '';
    } else {
      final diff = (target - net).round().abs();
      hint = switch (zone!) {
        ScaleZone.below || ScaleZone.near => l10n.scaleRemaining(diff),
        ScaleZone.onTarget => l10n.scaleOnTarget,
        ScaleZone.over => l10n.scaleOver(diff),
      };
    }

    final number = Text(
      net == null || taringAuto ? '–' : l10n.scaleGrams(displayGrams(net)),
      style: theme.textTheme.displayMedium?.copyWith(
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: zone == ScaleZone.over ? scheme.error : null,
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.ingredient != null) ...[
          Text(
            widget.ingredient!,
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Tokens.m),
        ],
        Center(
          child: SizedBox.square(
            dimension: widget.size,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: target == null
                      ? (net == null ? 0 : 1)
                      : (!tareReady ? 0 : scaleProgress(net ?? 0, target)),
                  strokeWidth: 16,
                  strokeCap: StrokeCap.round,
                  color: target == null
                      ? scheme.surfaceContainerHighest
                      : color,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Tokens.l),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: gross == null || taringAuto
                              ? null
                              : () => setState(() => _showGross = !_showGross),
                          child: FittedBox(child: number),
                        ),
                        if (target != null)
                          Text(
                            l10n.scaleOf(target.round()),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_showGross && gross != null && !taringAuto) ...[
          const SizedBox(height: Tokens.s),
          Text(
            l10n.scaleMachineGross(displayGrams(gross)),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 15,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        const SizedBox(height: Tokens.m),
        if (_advance != null)
          _Advancing(color: color, onStay: _stayHere)
        else
          SizedBox(
            height: 28,
            child: Text(
              hint,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: tareFailed
                    ? scheme.error
                    : zone == null
                    ? scheme.onSurfaceVariant
                    : color,
                fontWeight: zone == ScaleZone.onTarget ? FontWeight.w600 : null,
              ),
            ),
          ),
        const SizedBox(height: Tokens.m),
        BigButton(
          label: tareFailed ? l10n.scaleTareRetry : l10n.scaleTare,
          icon: Icons.exposure_zero_rounded,
          kind: tareFailed ? BigButtonKind.primary : BigButtonKind.secondary,
          busy: _taring,
          onPressed: live && canTare ? _tare : null,
        ),
      ],
    );
  }
}

/// „Passt!“ mit ablaufendem Balken, bevor es zur nächsten Zutat geht.
class _Advancing extends StatelessWidget {
  const _Advancing({required this.color, required this.onStay});

  final Color color;
  final VoidCallback onStay;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.scaleAdvancing,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: Tokens.s),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: scaleAdvanceDelay,
          builder: (context, v, _) => LinearProgressIndicator(
            value: v,
            minHeight: 6,
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        TextButton(onPressed: onStay, child: Text(l10n.scaleStay)),
      ],
    );
  }
}
