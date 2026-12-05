import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/json.dart';
import '../models/models.dart';
import 'token_store.dart';

/// Lokale Einstellungen der App in `shared_preferences`; der Zugangs-Token des Rührlinks liegt getrennt im
/// [TokenStore] (in der App: Android-Keystore, EN 18031). Vor dem ersten Lesen [loadToken] aufrufen.
class AppStorage {
  /// Ohne [tokens] nur im Speicher – für Tests; `main.dart` übergibt [SecureTokenStore].
  AppStorage(this._prefs, {TokenStore? tokens})
    : _tokens = tokens ?? MemoryTokenStore();

  final SharedPreferences _prefs;
  final TokenStore _tokens;
  String? _token;

  static const _kBridge = 'bridge';
  static const _kSetupDone = 'setupDone';

  BridgeTarget? _readBridge() {
    final raw = _prefs.getString(_kBridge);
    if (raw == null) return null;
    try {
      return BridgeTarget.fromJson(readMap(jsonDecode(raw)));
    } on FormatException {
      return null;
    }
  }

  /// Token aus dem [TokenStore] laden; einmalig umziehen, falls er noch (App ≤ 0.6) im Einstellungs-JSON steht.
  /// Liegt schon einer im Store, gewinnt der. Mehrfaches Aufrufen ändert nichts.
  Future<void> loadToken() async {
    _token = await _tokens.read();
    final target = _readBridge();
    if (target is NetworkTarget && target.token != null) {
      if (_token == null) {
        await _tokens.write(target.token!);
        _token = target.token;
      }
      await _prefs.setString(
        _kBridge,
        jsonEncode(target.withoutToken().toJson()),
      );
    }
  }

  /// Zuletzt verwendete Brücke (inkl. Token) oder `null`.
  BridgeTarget? get bridge {
    final target = _readBridge();
    if (target is NetworkTarget) {
      final token = _token ?? target.token;
      return token == null ? target : target.withToken(token);
    }
    return target;
  }

  Future<void> setBridge(BridgeTarget target) async {
    if (target is NetworkTarget) {
      final token = target.token;
      _token = token;
      if (token == null) {
        await _tokens.delete();
      } else {
        await _tokens.write(token);
      }
      await _prefs.setString(
        _kBridge,
        jsonEncode(target.withoutToken().toJson()),
      );
    } else {
      await _prefs.setString(_kBridge, jsonEncode(target.toJson()));
    }
  }

  Future<void> clearBridge() async {
    _token = null;
    await _tokens.delete();
    await _prefs.remove(_kBridge);
  }

  /// Einrichtung beim ersten Start abgeschlossen?
  bool get setupDone => _prefs.getBool(_kSetupDone) ?? false;

  Future<void> setSetupDone(bool done) => _prefs.setBool(_kSetupDone, done);

  static const _kNudgeVibration = 'nudgeVibration';
  static const _kNudgeBigHint = 'nudgeBigHint';

  /// Vibration bei Hinweisen: 0 aus, 1 normal, 2 kräftig.
  int get nudgeVibration => _prefs.getInt(_kNudgeVibration) ?? 1;
  Future<void> setNudgeVibration(int v) => _prefs.setInt(_kNudgeVibration, v);

  /// Großer Hinweis auf dem Bildschirm.
  bool get nudgeBigHint => _prefs.getBool(_kNudgeBigHint) ?? true;
  Future<void> setNudgeBigHint(bool on) => _prefs.setBool(_kNudgeBigHint, on);

  static const _kScalePopup = 'scalePopup';

  /// Waage im Koch-Tab automatisch zeigen, wenn der Kopf der Maschine hochgeklappt wird.
  bool get scalePopup => _prefs.getBool(_kScalePopup) ?? true;
  Future<void> setScalePopup(bool on) => _prefs.setBool(_kScalePopup, on);

  static const _kWeighAutoNext = 'weighAutoNext';

  /// Kochmodus: nach erreichter Zielmenge von selbst zur nächsten Zutat (ab Werk aus).
  bool get weighAutoNext => _prefs.getBool(_kWeighAutoNext) ?? false;
  Future<void> setWeighAutoNext(bool on) => _prefs.setBool(_kWeighAutoNext, on);

  static const _kTextSize = 'textSize';

  /// Schriftgröße: 0 klein, 1 mittel (ab Werk), 2 groß.
  int get textSize => _prefs.getInt(_kTextSize) ?? 1;
  Future<void> setTextSize(int v) => _prefs.setInt(_kTextSize, v);

  static const _kThemeChoice = 'themeChoice';

  /// Darstellung: 0 automatisch (ab Werk), 1 hell, 2 dunkel.
  int get themeChoice => _prefs.getInt(_kThemeChoice) ?? 0;
  Future<void> setThemeChoice(int v) => _prefs.setInt(_kThemeChoice, v);

  static const _kSafetyHints = 'safetyHints';

  /// Sicherheitshinweise: 0 alle, 1 nur kritische, 2 aus.
  int get safetyHints => _prefs.getInt(_kSafetyHints) ?? 0;
  Future<void> setSafetyHints(int v) => _prefs.setInt(_kSafetyHints, v);

  static const _kLanguage = 'language';

  /// Sprache der App: `de`, `en` oder `null` = automatisch nach dem Handy.
  String? get language => _prefs.getString(_kLanguage);
  Future<void> setLanguage(String? code) => code == null
      ? _prefs.remove(_kLanguage)
      : _prefs.setString(_kLanguage, code);

  static const _kUpdateCheckOk = 'updateCheckOk';

  /// Hinweis „verbindet sich kurz mit GitHub“ einmal bestätigt (feat-006).
  bool get updateCheckOk => _prefs.getBool(_kUpdateCheckOk) ?? false;
  Future<void> setUpdateCheckOk(bool ok) => _prefs.setBool(_kUpdateCheckOk, ok);

  static const _kFeatureHintFw = 'featureHintFw';

  /// Firmware-Version, zu der der Hinweis „Dafür braucht dein Rührlink ein Update“ schon kam.
  String? get featureHintFw => _prefs.getString(_kFeatureHintFw);
  Future<void> setFeatureHintFw(String fw) =>
      _prefs.setString(_kFeatureHintFw, fw);

  static const _kCardHint = 'cardHintDismissed';

  /// Hinweis „Karte fehlt/nicht lesbar“ weggetippt – für diese Speicherkennung + diesen Zustand (bf-002).
  String? get cardHintDismissed => _prefs.getString(_kCardHint);
  Future<void> setCardHintDismissed(String key) => _prefs.setString(_kCardHint, key);

  static const _kUnrecognizedBowl = 'unrecognizedBowl';

  /// Schüssel ohne Erkennung (z. B. Kunststoff-Nachbau, F49) – ab Werk aus.
  bool get unrecognizedBowl => _prefs.getBool(_kUnrecognizedBowl) ?? false;
  Future<void> setUnrecognizedBowl(bool on) =>
      _prefs.setBool(_kUnrecognizedBowl, on);
}

/// Wird in `main.dart` mit der geladenen Instanz überschrieben.
final appStorageProvider = Provider<AppStorage>(
  (ref) => throw UnimplementedError('appStorageProvider in main() setzen'),
);
