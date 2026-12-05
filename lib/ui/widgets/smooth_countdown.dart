import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models/models.dart';

/// Restzeit, die in der App flüssig jede Sekunde herunterzählt – aber nur,
/// solange die Maschine ihre Zeit selbst herunterzählt.
///
/// Zwei Eigenheiten der KCL95:
/// - **Ungleichmäßiges Melden (F13):** `remainingTime` kommt nicht exakt im
///   Sekundentakt (mal 2 s Abstand, mal zwei Meldungen in einer Sekunde).
///   Deshalb zählt die Anzeige lokal mit und gleicht erst ab, wenn die Meldung
///   um 2 s oder mehr abweicht.
/// - **Aufheizen (F43):** Solange die Zieltemperatur noch nicht erreicht ist,
///   hält die Maschine ihre Restzeit unverändert fest. Deshalb zählt die
///   Anzeige erst nach einer gemeldeten Abnahme lokal los und hält wieder an,
///   wenn länger als [stallTimeout] kein kleinerer Wert mehr kommt.
class SmoothCountdown extends StatefulWidget {
  const SmoothCountdown({
    super.key,
    required this.seconds,
    required this.running,
    required this.builder,
  });

  /// Nach so langer Zeit ohne gemeldete Abnahme gilt die Zeit der Maschine als
  /// angehalten (z. B. beim Aufheizen) und die Anzeige bleibt auf dem gemeldeten Wert.
  static const stallTimeout = Duration(seconds: 3);

  /// Ab so vielen Grad unter Soll gilt ein laufender Heizschritt ohne laufende
  /// Zeit als „Heizt auf …“ (vermeidet Flackern bei ±1–2 °C Fühlerschwankung).
  static const heatingUpMinDeltaC = 3;

  /// Zuletzt von der Maschine gemeldete Restzeit.
  final int seconds;

  /// Nur während des Laufs wird lokal gezählt.
  final bool running;

  /// `counting`: `true`, solange die Maschine selbst herunterzählt; `false`,
  /// wenn sie steht (nicht läuft, noch keine Abnahme oder Zeit angehalten).
  final Widget Function(BuildContext context, int seconds, bool counting)
      builder;

  @override
  State<SmoothCountdown> createState() => _SmoothCountdownState();
}

/// Ob die Maschine gerade für einen Heizschritt aufheizt und ihre Zeit deshalb
/// noch steht (F43): Zieltemperatur gesetzt, Ist-Temperatur deutlich darunter,
/// Maschine aktiv/heizt, Restzeit vorhanden und zählt noch nicht.
bool isHeatingUp(
  ApplianceStatus? status, {
  required bool counting,
  required int remaining,
}) {
  if (status == null || !status.connected || status.keepWarm) return false;
  if (!(status.running || status.active || status.heating)) return false;
  if (counting || remaining <= 0) return false;
  if (status.tempSet <= 0) return false;
  return status.tempSet - status.bowlTemp >= SmoothCountdown.heatingUpMinDeltaC;
}

class _SmoothCountdownState extends State<SmoothCountdown> {
  late int _shown = widget.seconds;
  bool _counting = false;
  Timer? _tick;
  Timer? _stall;

  void _stopTimers() {
    _tick?.cancel();
    _tick = null;
    _stall?.cancel();
    _stall = null;
  }

  void _hold(int value) {
    _stopTimers();
    _counting = false;
    _shown = value;
  }

  void _armStall() {
    _stall?.cancel();
    _stall = Timer(SmoothCountdown.stallTimeout, () {
      if (!mounted) return;
      setState(() => _hold(widget.seconds));
    });
  }

  void _startCounting(int value) {
    _tick?.cancel();
    _counting = true;
    _shown = value;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_counting) return;
      if (_shown > 0) setState(() => _shown--);
    });
    _armStall();
  }

  @override
  void didUpdateWidget(SmoothCountdown old) {
    super.didUpdateWidget(old);
    if (!widget.running || !old.running) {
      // Gestoppt oder gerade erst gestartet: auf dem gemeldeten Wert bleiben,
      // bis die Maschine selbst eine Abnahme meldet (F43).
      _hold(widget.seconds);
      return;
    }
    if (widget.seconds == old.seconds) return;
    if (widget.seconds > old.seconds) {
      // Zeit gestiegen (z. B. neuer Schritt): wieder warten, bis gezählt wird.
      _hold(widget.seconds);
      return;
    }
    // Maschine hat einen kleineren Wert gemeldet → sie zählt selbst.
    if (widget.seconds <= 0) {
      _hold(0);
      return;
    }
    if (!_counting) {
      _startCounting(widget.seconds);
      return;
    }
    _armStall();
    final diff = widget.seconds - _shown;
    // ±1 s ist nur das ungleichmäßige Melden der Maschine (F13) – lokal weiterzählen, sonst springt es.
    if (diff.abs() >= 2) {
      _startCounting(widget.seconds);
    }
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _shown, _counting);
}
