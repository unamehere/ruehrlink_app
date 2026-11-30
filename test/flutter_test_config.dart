import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Alle Tests laufen wie auf einem deutschen Handy (die App folgt sonst der Sprache des Handys,
/// im Test wäre das Englisch). Andere Sprachen: `handyAufSprache` in sprache_hilfe.dart.
const testHandySprache = [Locale('de', 'DE')];

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    // Nur in Widget-Tests gibt es die Test-Bindung; reine Dart-Tests (z. B. echtes TLS) bleiben ohne.
    if (BindingBase.debugBindingType() == null) return;
    TestWidgetsFlutterBinding.instance.platformDispatcher.localesTestValue =
        testHandySprache;
  });
  await testMain();
}
