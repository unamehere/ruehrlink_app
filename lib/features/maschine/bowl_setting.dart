import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/app_storage.dart';

/// Einstellung „Schüssel ohne Erkennung“ (z. B. Kunststoffschüssel, F49):
/// ab Werk aus. Wenn an, sendet die App bei Abläufen `bowlCheck: false`
/// (sofern die Box `sequence.bowl_check` meldet) und blendet Hinweise zur
/// fehlenden Schüssel ohne Hitze aus.
final unrecognizedBowlProvider =
    NotifierProvider<UnrecognizedBowlNotifier, bool>(
      UnrecognizedBowlNotifier.new,
    );

class UnrecognizedBowlNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(appStorageProvider).unrecognizedBowl;

  Future<void> set(bool on) async {
    state = on;
    await ref.read(appStorageProvider).setUnrecognizedBowl(on);
  }
}
