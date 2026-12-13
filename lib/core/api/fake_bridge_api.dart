import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../models/json.dart';
import '../models/models.dart';
import 'bridge_api.dart';
import 'demo_recipes.dart';

/// Simulierte Brücke samt Gerät – für Entwicklung ohne Hardware und den Demo-Modus.
///
/// Verhält sich wie die echte Brücke: bestätigt Werte per [AckEvent], prüft die
/// Grenzen aus [caps], „drückt“ nach kurzer Zeit selbst den Startknopf (weil kein
/// Fernstart), zählt die Restzeit herunter und heizt die Schüssel langsam auf.
class FakeBridgeApi implements BridgeApi {
  /// [sprache]: Demo-Rezepte und Gerätename auf Deutsch (`de`) oder Englisch.
  FakeBridgeApi({
    ApplianceCaps? caps,
    this.sprache = 'de',
    this.latency = const Duration(milliseconds: 250),
    this.knobDelay = const Duration(seconds: 3),
    this._paired = true,
  }) : caps = caps ?? (sprache == 'de' ? demoCaps : demoCapsEnglisch) {
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  /// Ein erfundenes Gerät mit typischen Grenzen.
  static const demoCaps = ApplianceCaps(
    model: 'demo',
    name: 'Demo-Küchenmaschine',
    tempMin: 20,
    tempMax: 180,
    speeds: demoSpeeds,
    timeMaxS: 8 * 60 * 60,
    hasScale: true,
    remoteStart: false,
    hotTemp: 60,
    hotSpeedMax: 7,
  );

  /// [demoCaps] mit englischem Namen.
  static const demoCapsEnglisch = ApplianceCaps(
    model: 'demo',
    name: 'Demo kitchen machine',
    tempMin: 20,
    tempMax: 180,
    speeds: demoSpeeds,
    timeMaxS: 8 * 60 * 60,
    hasScale: true,
    remoteStart: false,
    hotTemp: 60,
    hotSpeedMax: 7,
  );

  /// Sprache der Demo-Inhalte (`de` oder `en`).
  final String sprache;

  /// Stufen des Demo-Geräts – gleiche Werte wie die echte Brücke liefert.
  static const demoSpeeds = [
    // Reihenfolge wie am Drehknopf: links herum Intervall-Rühren und Puls,
    // in der Mitte „Aus“, rechts herum die Dauerstufen min … max.
    // Wie die echte KCL95 (gemessen 12.11.2026); P ist per Fernsteuerung nicht verfügbar.
    SpeedOption(v: 3, label: '4', group: SpeedGroup.stir),
    SpeedOption(v: 2, label: '3', group: SpeedGroup.stir),
    SpeedOption(v: 1, label: '2', group: SpeedGroup.stir),
    SpeedOption(v: 4, label: '1', group: SpeedGroup.stir),
    SpeedOption(v: 0, label: 'Aus', group: SpeedGroup.off),
    SpeedOption(v: 5, label: 'min', group: SpeedGroup.continuous),
    SpeedOption(v: 6, label: '1', group: SpeedGroup.continuous),
    SpeedOption(v: 7, label: '2', group: SpeedGroup.continuous),
    SpeedOption(v: 8, label: '3', group: SpeedGroup.continuous),
    SpeedOption(v: 9, label: '4', group: SpeedGroup.continuous),
    SpeedOption(v: 10, label: '5', group: SpeedGroup.continuous),
    SpeedOption(v: 11, label: '6', group: SpeedGroup.continuous),
    SpeedOption(v: 12, label: 'max', group: SpeedGroup.continuous),
  ];

  static const _roomTemperature = 22;

  /// Ab dieser Schüsseltemperatur meldet die Demo „heiß“.
  static const _hotFrom = 60;

  final ApplianceCaps caps;
  final Duration latency;

  /// So lange „braucht“ die Nutzerin, bis sie nach dem Senden den Startknopf drückt.
  final Duration knobDelay;

  final _events = StreamController<BridgeEvent>.broadcast();
  late final Timer _ticker;
  Timer? _knob;
  Timer? _onboard;
  bool _paired;
  MachineSettings? _set;
  double _bowl = _roomTemperature.toDouble();
  late ApplianceStatus _status = ApplianceStatus.disconnected.copyWith(
    connected: _paired,
    bowlFitted: true,
    lidClosed: true,
    bowlTemp: _roomTemperature,
  );

  Future<void> _wait() => Future.delayed(latency);

  @override
  Future<BridgeInfo> info() async {
    await _wait();
    return BridgeInfo(
      id: 'DEMO',
      name: 'Rührlink (Demo)',
      fw: '0.1.0',
      api: 1,
      features: const {
        ...legacyFeatures,
        'machine.repair',
        'reset.wipe',
        'sequence.bowl_check',
      },
      storage: const StorageInfo(
        backend: 'sd',
        totalKB: 30000000,
        freeKB: 29000000,
      ),
      appliance: ApplianceInfo(
        paired: _paired,
        connected: _status.connected,
        caps: _paired ? caps : null,
      ),
    );
  }

  @override
  Future<ApplianceStatus> state() async {
    await _wait();
    return _status;
  }

  @override
  Future<void> sendProgram(MachineSettings settings) async {
    await _wait();
    if (!_status.connected) {
      throw const BridgeException(BridgeErrorKind.rejected, 409);
    }
    if (caps.clamp(settings) != settings) {
      throw const BridgeException(BridgeErrorKind.rejected, 400);
    }
    _set = settings;
    _update(
      _status.copyWith(
        speedSet: settings.speed,
        tempSet: settings.temperature,
        remainingS: settings.time,
      ),
    );
    _emit(const AckEvent(cmd: AckEvent.setProgramme, ok: true));

    // Läuft schon? Dann übernimmt die Maschine die Werte sofort (wie die echte).
    if (!_status.running && settings.time > 0) {
      _knob?.cancel();
      _knob = Timer(knobDelay, () {
        if (_set != null && _status.remainingS > 0) {
          _update(_status.copyWith(running: true));
        }
      });
    }
  }

  @override
  Future<void> stop() async {
    await _wait();
    _knob?.cancel();
    if (_status.running) {
      // Wie bei der echten Brücke: Stopp = Restzeit auf 1 s.
      _update(_status.copyWith(remainingS: 1));
    } else {
      _set = null;
      _update(_status.copyWith(remainingS: 0, speedSet: 0, tempSet: 0));
    }
  }

  // --- Programme: vereinfachter Sequencer wie auf der Brücke --------------------

  List<ProgramStep> _seqSteps = const [];
  SequenceState _seq = SequenceState.idle;
  bool _seqBowlCheck = true;

  /// Zuletzt bei [startSequence] übergebener Wert von `bowlCheck` (für Tests).
  bool get lastBowlCheck => _seqBowlCheck;

  @override
  Future<SequenceState> startSequence(
    Program program, {
    bool bowlCheck = true,
  }) async {
    await _wait();
    if (!_status.connected) {
      throw const BridgeException(
        BridgeErrorKind.rejected,
        409,
        'not_connected',
      );
    }
    if (_seq.active) {
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'busy');
    }
    if (program.steps.isEmpty) {
      throw const BridgeException(BridgeErrorKind.rejected, 400, 'empty');
    }
    for (final step in program.steps) {
      final v = step.settings;
      if (caps.clamp(v) != v || v.time == 0) {
        throw const BridgeException(BridgeErrorKind.rejected, 400, 'range');
      }
      if (v.temperature >= (caps.hotTemp ?? 1 << 30) &&
          caps.tooFastWhenHot(v.speed)) {
        throw const BridgeException(BridgeErrorKind.rejected, 400, 'hot_speed');
      }
    }
    // Wie die Brücke: ein Programm darf nicht mit „Motor aus, ohne Hitze“ beginnen.
    final first = program.steps.first.settings;
    if (first.speed == 0 && first.temperature == 0) {
      throw const BridgeException(BridgeErrorKind.rejected, 400, 'first_step');
    }
    if (!_status.lidClosed ||
        (!_status.bowlFitted && (bowlCheck || first.temperature > 0))) {
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'not_ready');
    }
    _seqBowlCheck = bowlCheck;
    _seqSteps = program.steps;
    _applyStep(0);
    _seqSet(
      SequenceState(
        name: program.name,
        step: 1,
        of: program.steps.length,
        label: program.steps.first.label,
        state: SequenceRunState.waitingStart,
        reason: 'press_start',
        stepRemainingS: program.steps.first.settings.time,
      ),
    );
    _knob?.cancel();
    _knob = Timer(knobDelay, () {
      if (_seq.state != SequenceRunState.waitingStart) return;
      _update(_status.copyWith(running: true));
      _seqSet(
        _seq.copyWith(state: SequenceRunState.running, clearReason: true),
      );
    });
    return _seq;
  }

  @override
  Future<void> abortSequence() async {
    if (!_seq.active) {
      await _wait();
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'idle');
    }
    _seqSet(_seq.copyWith(state: SequenceRunState.aborted, reason: 'user'));
    await stop();
  }

  @override
  Future<SequenceState> sequence() async {
    await _wait();
    return _seq;
  }

  @override
  Future<List<Program>> programs() async {
    await _wait();
    return const [];
  }

  void _applyStep(int i) {
    final v = _seqSteps[i].settings;
    _set = v;
    _update(
      _status.copyWith(
        speedSet: v.speed,
        tempSet: v.temperature,
        remainingS: v.time,
      ),
    );
  }

  void _seqSet(SequenceState s) {
    _seq = s;
    _emit(SequenceEvent(s));
  }

  /// Wie die Brücke: nächsten Schritt 2 s vor Ablauf nachschieben, ohne Knopfdruck.
  void _tickSequence() {
    if (_seq.state != SequenceRunState.running) return;
    if (!_status.running) {
      _seqSet(_seq.copyWith(state: SequenceRunState.done, stepRemainingS: 0));
    } else if (_status.remainingS <= 2 && _seq.step < _seq.of) {
      final next = _seq.step; // Index des nächsten Schritts
      if (!_status.bowlFitted &&
          (_seqBowlCheck || _seqSteps[next].settings.temperature > 0)) {
        _set = null;
        _update(_status.copyWith(running: false, remainingS: 0));
        _seqSet(
          _seq.copyWith(
            step: next + 1,
            label: _seqSteps[next].label,
            state: SequenceRunState.paused,
            reason: 'bowl_missing',
            stepRemainingS: _seqSteps[next].settings.time,
          ),
        );
        return;
      }
      _applyStep(next);
      _seqSet(
        _seq.copyWith(
          step: next + 1,
          label: _seqSteps[next].label,
          stepRemainingS: _seqSteps[next].settings.time,
        ),
      );
    } else {
      _seqSet(_seq.copyWith(stepRemainingS: _status.remainingS));
    }
  }

  // --- Rezepte: wie die Brücke mit Revisionen und Löschvermerken ---------------

  late final Map<String, Json> _recipes = {
    for (final r in demoRecipes(sprache: sprache)) r['id'] as String: r,
  };
  final Map<String, int> _tombstones = {};
  late int _recipeRev = _recipes.values.fold(
    0,
    (m, r) => max(m, readInt(r['rev'])),
  );
  final Map<String, Uint8List> _media = {};

  @override
  Future<RecipeChanges> recipeChanges(int since) async {
    await _wait();
    return RecipeChanges(
      rev: _recipeRev,
      changed: [
        for (final r in _recipes.values)
          if (readInt(r['rev']) > since) Recipe.fromJson(r),
      ],
      deleted: since == 0
          ? const []
          : [
              for (final e in _tombstones.entries)
                if (e.value > since) e.key,
            ],
    );
  }

  @override
  Future<Recipe?> recipe(String id) async {
    await _wait();
    final r = _recipes[id];
    return r == null ? null : Recipe.fromJson(r);
  }

  @override
  Future<RecipeWriteResult> putRecipe(Recipe recipe) async {
    await _wait();
    final live = readInt(_recipes[recipe.id]?['rev']);
    if (recipe.rev != live) {
      return RecipeConflict(
        currentRev: live,
        deleted: live == 0 && _tombstones.containsKey(recipe.id),
      );
    }
    final rev = ++_recipeRev;
    final updated = DateTime.now().toUtc();
    _recipes[recipe.id] = recipe.copyWith(rev: rev, updated: updated).toJson();
    _tombstones.remove(recipe.id);
    _emit(RecipesChangedEvent(rev));
    return RecipeWritten(rev: rev, updated: updated);
  }

  @override
  Future<RecipeWriteResult> deleteRecipe(String id, {required int rev}) async {
    await _wait();
    final live = readInt(_recipes[id]?['rev']);
    if (live == 0) {
      throw const BridgeException(BridgeErrorKind.rejected, 404, 'recipe');
    }
    if (rev != live) return RecipeConflict(currentRev: live, deleted: false);
    final next = ++_recipeRev;
    _recipes.remove(id);
    _tombstones[id] = next;
    _emit(RecipesChangedEvent(next));
    return RecipeWritten(rev: next);
  }

  @override
  Future<Uint8List> media(String sha256) async {
    await _wait();
    final bytes = _media[sha256];
    if (bytes == null) {
      throw const BridgeException(BridgeErrorKind.rejected, 404, 'media');
    }
    return bytes;
  }

  @override
  Future<void> putMedia(String sha256, Uint8List webp) async {
    await _wait();
    if (webp.length > 1024 * 1024) {
      throw const BridgeException(BridgeErrorKind.rejected, 413, 'size');
    }
    _media[sha256] = webp;
  }

  /// Kopplung wie bei der echten Brücke: Gerät kurz weg, „sucht“, „gesendet“, verbunden.
  // --- Waage (Demo): Es wird langsam etwas eingefüllt, dann Pause, dann die nächste Zutat. -------
  Timer? _scaleTimer;
  DateTime _scaleUntil = DateTime.fromMillisecondsSinceEpoch(0);
  double _scaleGross = 0;
  double _scaleTare = 0;
  int _scaleTick = 0;

  /// Simulierter Rohwert der Waage (für Tests).
  double get scaleGross => _scaleGross;

  @override
  Future<void> watchScale({int seconds = 30}) async {
    await _wait();
    if (!_status.connected) {
      throw const BridgeException(
        BridgeErrorKind.rejected,
        409,
        'not_connected',
      );
    }
    final until = DateTime.now().add(Duration(seconds: seconds));
    if (until.isAfter(_scaleUntil)) _scaleUntil = until;
    _scaleTimer ??= Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => _scaleStep(),
    );
  }

  void _scaleStep() {
    if (DateTime.now().isAfter(_scaleUntil)) {
      _scaleTimer?.cancel();
      _scaleTimer = null;
      _scaleTare = 0;
      return;
    }
    // 6 s einfüllen (≈ 40 g/s), 4 s Pause – wie jemand, der Mehl und Wasser einwiegt.
    _scaleTick = (_scaleTick + 1) % 100;
    if (_scaleTick < 60) _scaleGross += 4;
    if (_scaleGross > 2500) _scaleGross = 0;
    _emit(WeightEvent(_scaleGross - _scaleTare, gross: _scaleGross));
  }

  @override
  Future<double> tareScale() async {
    await _wait();
    if (_scaleTimer == null) {
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'no_weight');
    }
    _scaleTare = _scaleGross;
    _emit(WeightEvent(0, gross: _scaleGross));
    return _scaleTare;
  }

  @override
  Future<void> onboardMachine() async {
    await _wait();
    _onboard?.cancel();
    _update(_status.copyWith(connected: false));
    _emit(const OnboardEvent(OnboardState.searching));
    var step = 0;
    _onboard = Timer.periodic(const Duration(seconds: 1), (t) {
      step++;
      if (step == 1) {
        _emit(const OnboardEvent(OnboardState.sent));
      } else {
        t.cancel();
        _paired = true;
        _update(_status.copyWith(connected: true));
        _emit(const OnboardEvent(OnboardState.done));
      }
    });
  }

  /// Demo: Kopplung vergessen – die Maschine ist getrennt, bis sie neu gekoppelt wird.
  @override
  Future<void> repairMachine() async {
    await _wait();
    if (_status.active || _status.running || _seq.active) {
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'busy');
    }
    _onboard?.cancel();
    _paired = false;
    _update(ApplianceStatus.disconnected);
  }

  Timer? _pairTimer;
  bool? _pairApproved; // null = keine Anfrage

  /// Demo: Die Anfrage gilt nach 3 s als von einem anderen Handy bestätigt.
  @override
  Future<String> requestPairing(String deviceName) async {
    await _wait();
    _pairApproved = false;
    _pairTimer?.cancel();
    _pairTimer = Timer(const Duration(seconds: 3), () => _pairApproved = true);
    return 'demo-anfrage';
  }

  @override
  Future<String?> pollPairing(String requestId) async {
    await _wait();
    return switch (_pairApproved) {
      null => throw const BridgeException(BridgeErrorKind.rejected, 404),
      true => 'demo-token',
      false => null,
    };
  }

  @override
  Future<void> approvePairing(String requestId) => _wait();

  @override
  Future<void> setTime(DateTime now) => _wait();

  /// Demo: Zurücksetzen trennt das Gerät (wie nach einem echten Werksreset).
  /// Tut so, als würde hochgeladen (im Demo-Modus wird kein Update angeboten).
  @override
  Future<void> uploadFirmware(
    Uint8List image, {
    required String sha256,
    required String signature,
    void Function(double progress)? onProgress,
  }) async {
    if (_status.active) {
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'busy');
    }
    for (var i = 1; i <= 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      onProgress?.call(i / 20);
    }
  }

  @override
  Future<({int port, String sha256})> tlsInfo() async =>
      throw const BridgeException(BridgeErrorKind.rejected, 404);

  @override
  Future<Json> diag() async {
    await _wait();
    return {
      'fw': '0.1.0',
      'uptimeS': 42,
      'resetReason': 'poweron',
      'appliance': {'connected': _status.connected, 'active': _status.active},
      'log': 'I (42) demo: Demo-Modus, kein echtes Log\n',
    };
  }

  @override
  Future<void> reset({bool wipe = false}) async {
    await _wait();
    if (_status.active || _status.running || _seq.active) {
      throw const BridgeException(BridgeErrorKind.rejected, 409, 'busy');
    }
    _paired = false;
    _update(ApplianceStatus.disconnected);
  }

  @override
  Stream<BridgeEvent> events() => _events.stream;

  @override
  void reconnect() {}

  void _tick() {
    var s = _status;
    final target = s.running ? (_set?.temperature ?? 0) : 0;
    // Aufheizen ca. 2 °C/s, Abkühlen langsamer, nie unter Raumtemperatur.
    if (target > _bowl) {
      _bowl = (_bowl + 2).clamp(0, target.toDouble());
    } else if (_bowl > _roomTemperature) {
      _bowl = (_bowl - 0.5).clamp(_roomTemperature.toDouble(), 999);
    }
    s = s.copyWith(
      bowlTemp: _bowl.round(),
      heating: target > _bowl.round(),
      hot: _bowl >= _hotFrom,
    );

    if (s.running) {
      final rest = s.remainingS - 1;
      s = rest > 0
          ? s.copyWith(remainingS: rest)
          : s.copyWith(
              remainingS: 0,
              running: false,
              heating: false,
              speedSet: 0,
              tempSet: 0,
            );
      if (rest <= 0) _set = null;
    }
    _update(s);
    _tickSequence();
  }

  void _update(ApplianceStatus s) {
    _status = s;
    _emit(StatusEvent(s));
  }

  void _emit(BridgeEvent e) {
    if (!_events.isClosed) _events.add(e);
  }

  @override
  void close() {
    _ticker.cancel();
    _knob?.cancel();
    _onboard?.cancel();
    _pairTimer?.cancel();
    _scaleTimer?.cancel();
    unawaited(_events.close());
  }
}
