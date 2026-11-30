import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ruehrlink/l10n/sprache.dart';

import 'flutter_test_config.dart';

/// Handy für diesen Test auf [sprache] stellen; danach wieder Deutsch wie in allen Tests.
void handyAufSprache(WidgetTester tester, Locale sprache) {
  tester.platformDispatcher.localesTestValue = [sprache];
  addTearDown(() {
    tester.platformDispatcher.localesTestValue = testHandySprache;
    aktuelleSprache = 'de';
  });
}
