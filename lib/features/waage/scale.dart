import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/bridge_api.dart';
import '../../core/api/bridge_providers.dart';
import '../../core/models/models.dart';

/// Ein Messwert der Waage.
class ScaleReading {
  const ScaleReading({required this.net, this.gross, required this.at});

  /// Gramm nach Tara.
  final double net;

  /// Rohwert der Maschine (ohne Tara), `null` bei älterer Firmware.
  final double? gross;

  /// Wann die App den Wert bekommen hat.
  final DateTime at;
}

/// Ab so langer Stille gilt die Waage als „verbindet …“ statt live.
const scaleStaleAfter = Duration(seconds: 3);

/// Zeitfenster für die Glättung der Waagen-Messwerte (Median über ca. 1 s).
const scaleSmoothWindow = Duration(seconds: 1);

/// Fester Takt für ruhige Aktualisierungen der Waagen-Anzeige (1 Hz).
const scaleUpdateInterval = Duration(seconds: 1);

/// Ab dieser Abweichung (g) gegenüber der Anzeige wird sofort aktualisiert
/// und der Glättungspuffer neu begonnen (z. B. beim Einschütten).
const scaleFastJumpGrams = 20.0;

/// Rohwert (g), unterhalb dessen ein sprunghafter Abfall als Tara an der Maschine gilt.
const scaleMachineTareZeroGrams = 3.0;

/// Mindest-Sprung des Rohwerts (g) in einem Messintervall für die Maschinen-Tara-Erkennung.
const scaleMachineTareMinDropGrams = 20.0;

/// Mindest-Anzeigewert (g), ab dem die App-Anzeige vor einer Maschinen-Tara als deutlich ≠ 0 gilt.
const scaleMachineTareMinDisplayGrams = 10.0;

/// Maximales Zeitintervall zwischen zwei Messwerten für die Erkennung einer Maschinen-Tara.
const scaleMachineTareMaxInterval = Duration(milliseconds: 1500);

/// So oft erneuert die App die Waage auf der Brücke (Lease 30 s).
const _renewEvery = Duration(seconds: 10);
const _leaseSeconds = 30;

/// Live-Werte der Waage. Solange jemand zuhört, erneuert die App alle 10 s die Waage auf der
/// Brücke (`POST /scale/watch`) – hört niemand mehr zu, schaltet die Brücke sie nach 30 s ab.
/// Das spart der Brücke RAM (eigene TLS-Verbindung zur Maschine).
final scaleProvider = StreamProvider.autoDispose<ScaleReading>((ref) async* {
  final api = ref.watch(bridgeApiProvider);
  Future<void> renew() async {
    try {
      await api.watchScale(seconds: _leaseSeconds);
    } on BridgeException {
      // Maschine nicht verbunden / keine Waage: die Anzeige zeigt das am Status.
    }
  }

  unawaited(renew());
  final timer = Timer.periodic(_renewEvery, (_) => renew());
  ref.onDispose(timer.cancel);

  await for (final e in api.events()) {
    if (e is WeightEvent) {
      yield ScaleReading(net: e.grams, gross: e.gross, at: DateTime.now());
    }
  }
});

/// Ist die App gerade im Vordergrund? Gesetzt von `RuehrlinkApp` (Lebenszyklus).
class AppForegroundNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool foreground) => state = foreground;
}

final appForegroundProvider = NotifierProvider<AppForegroundNotifier, bool>(
  AppForegroundNotifier.new,
);

/// Waage vorhalten: Solange die App offen ist und die Maschine verbunden, bleibt die Waage auf der
/// Brücke an. Der Aufbau zur Maschine dauert ~5 s (die Maschine rechnet langsam) – so zeigt die
/// Waage sofort Werte. Im Hintergrund erneuert die App nicht mehr, die Brücke schaltet nach 30 s ab
/// und gibt den RAM frei.
final scaleKeepAliveProvider = Provider<void>((ref) {
  if (!ref.watch(appForegroundProvider)) return;
  final connected = ref.watch(
    applianceStatusProvider.select((s) => s.value?.connected ?? false),
  );
  if (!connected) return;
  final api = ref.watch(bridgeApiProvider);
  Future<void> renew() async {
    try {
      await api.watchScale(seconds: _leaseSeconds);
    } on BridgeException {
      // Maschine gerade weg oder ohne Waage – beim nächsten Mal wieder.
    }
  }

  unawaited(renew());
  final timer = Timer.periodic(_renewEvery, (_) => renew());
  ref.onDispose(timer.cancel);
});

/// Wie nah das Gewicht am Ziel ist.
enum ScaleZone {
  /// Noch deutlich zu wenig.
  below,

  /// Fast da (ab 85 % des Ziels).
  near,

  /// Im Zielbereich.
  onTarget,

  /// Zu viel.
  over,
}

/// Erlaubte Abweichung vom Ziel: 3 %, mindestens 2 g (Salz, Hefe).
double scaleTolerance(double target) => max(2, target * 0.03);

ScaleZone scaleZone(double net, double target) {
  final tol = scaleTolerance(target);
  if (net > target + tol) return ScaleZone.over;
  if (net >= target - tol) return ScaleZone.onTarget;
  if (net >= target * 0.85) return ScaleZone.near;
  return ScaleZone.below;
}

/// Füllstand des Rings 0…1 (zu viel bleibt voll; die Farbe zeigt es).
double scaleProgress(double net, double target) =>
    target <= 0 ? 0 : (net / target).clamp(0.0, 1.0);

/// Anzeigewert: auf ganze Gramm, kleines Zittern um 0 als „0“.
int displayGrams(double net) => net.abs() < 0.5 ? 0 : net.round();

class _ScaleSample {
  const _ScaleSample({required this.at, required this.reading});

  final DateTime at;
  final ScaleReading reading;
}

/// Glättet Waagen-Messwerte über [window] (Median) für einen ruhigen 1-Hz-Takt
/// ([updateInterval]), springt bei großen Änderungen (> [fastJumpGrams]) sofort
/// nach und erkennt Tara-Drücke direkt an der Maschine anhand des Rohwerts `gross`.
class ScaleSmoother {
  ScaleSmoother({
    this.window = scaleSmoothWindow,
    this.updateInterval = scaleUpdateInterval,
    this.fastJumpGrams = scaleFastJumpGrams,
  });

  final Duration window;
  final Duration updateInterval;
  final double fastJumpGrams;

  final List<_ScaleSample> _buffer = [];
  ScaleReading? _displayed;
  DateTime? _lastDisplayedAt;
  ScaleReading? _lastRaw;
  DateTime? _lastRawAt;
  double _localTareOffset = 0;
  double? _offsetBridgeTare;
  bool _immediateNext = false;

  /// Aktuell anzuzeigender (geglätteter) Messwert oder `null` vor dem ersten Wert.
  ScaleReading? get current => _displayed;

  /// Aktiver lokaler Tara-Versatz durch erkannte Maschinen-Tara (0 ohne).
  double get localTareOffset => _localTareOffset;

  /// Puffer und lokalen Tara-Versatz zurücksetzen (z. B. nach App-Tara).
  void reset({bool keepDisplayed = false}) {
    _buffer.clear();
    _localTareOffset = 0;
    _offsetBridgeTare = null;
    _lastRaw = null;
    _lastRawAt = null;
    if (!keepDisplayed) {
      _displayed = null;
      _lastDisplayedAt = null;
      _immediateNext = false;
    } else {
      _immediateNext = true;
    }
  }

  /// Neuen Roh-Messwert einspeisen. Gibt `true` zurück, wenn sich [current]
  /// sofort geändert hat (erster Wert, großer Sprung, Maschinen-Tara oder Takt abgelaufen).
  bool add(ScaleReading reading, {DateTime? now}) {
    final ts = now ?? reading.at;
    final prevRaw = _lastRaw;
    final prevRawAt = _lastRawAt;
    _lastRaw = reading;
    _lastRawAt = ts;

    // Wurde auf der Brücke tariert (Bridge-Tara = gross - net geändert),
    // lokalen Maschinen-Tara-Versatz wieder aufheben.
    if (_offsetBridgeTare != null && reading.gross != null) {
      final bridgeTare = reading.gross! - reading.net;
      if ((bridgeTare - _offsetBridgeTare!).abs() > 1.0) {
        _localTareOffset = 0;
        _offsetBridgeTare = null;
      }
    }

    var effectiveNet = reading.net - _localTareOffset;
    var machineTare = false;
    // Maschinen-Tara erkennen (nur mit Rohwert `gross`; ältere Firmware liefert `null`):
    // Rohwert fällt innerhalb eines Messintervalls sprunghaft auf |gross| < 3 g,
    // während die App-Anzeige deutlich ≠ 0 war und der Nettowert ins Negative springt.
    if (prevRaw != null &&
        prevRawAt != null &&
        prevRaw.gross != null &&
        reading.gross != null &&
        _displayed != null) {
      final dt = ts.difference(prevRawAt);
      final grossDrop = (prevRaw.gross! - reading.gross!).abs();
      final wasNonZero =
          _displayed!.net.abs() >= scaleMachineTareMinDisplayGrams;
      final rawNearZero = reading.gross!.abs() < scaleMachineTareZeroGrams;
      final jumpedNegative = effectiveNet <= -scaleMachineTareZeroGrams;
      if (dt <= scaleMachineTareMaxInterval &&
          rawNearZero &&
          grossDrop >= scaleMachineTareMinDropGrams &&
          wasNonZero &&
          jumpedNegative) {
        _localTareOffset = reading.net;
        _offsetBridgeTare = reading.gross! - reading.net;
        effectiveNet = 0;
        machineTare = true;
      }
    }

    final adjusted = ScaleReading(
      net: effectiveNet,
      gross: reading.gross,
      at: reading.at,
    );

    final displayed = _displayed;
    final bigChange =
        displayed != null &&
        (effectiveNet - displayed.net).abs() > fastJumpGrams;
    if (displayed == null || _immediateNext || machineTare || bigChange) {
      _immediateNext = false;
      _buffer
        ..clear()
        ..add(_ScaleSample(at: ts, reading: adjusted));
      _displayed = adjusted;
      _lastDisplayedAt = ts;
      return true;
    }

    _buffer.add(_ScaleSample(at: ts, reading: adjusted));
    _prune(ts);

    if (_lastDisplayedAt != null &&
        ts.difference(_lastDisplayedAt!) >= updateInterval) {
      return _publish(ts);
    }
    return false;
  }

  /// Fester 1-Hz-Takt: berechnet geglätteten Wert aus dem Zeitfenster [window].
  /// Gibt `true` zurück, wenn sich [current] geändert hat.
  bool tick(DateTime now) {
    _prune(now);
    if (_buffer.isEmpty) return false;
    return _publish(now);
  }

  void _prune(DateTime now) {
    final cutoff = now.subtract(window);
    _buffer.removeWhere((s) => s.at.isBefore(cutoff));
  }

  bool _publish(DateTime now) {
    if (_buffer.isEmpty) return false;
    final nets = [for (final s in _buffer) s.reading.net];
    final grosses = [
      for (final s in _buffer)
        if (s.reading.gross != null) s.reading.gross!,
    ];
    final next = ScaleReading(
      net: _median(nets),
      gross: grosses.isEmpty ? null : _median(grosses),
      at: _buffer.last.reading.at,
    );
    final prev = _displayed;
    _displayed = next;
    _lastDisplayedAt = now;
    return prev == null || prev.net != next.net || prev.gross != next.gross;
  }

  static double _median(List<double> values) {
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid]
        : (sorted[mid - 1] + sorted[mid]) / 2;
  }
}
