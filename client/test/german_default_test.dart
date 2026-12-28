import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/app_router.dart';
import 'package:unison_voice/services/local_store.dart';

/// German is the default UI language whatever the browser locale is
/// (item 4 of the demo-session findings).
void main() {
  testWidgets('fresh app renders German with an English browser locale', (tester) async {
    tester.view.physicalSize = const Size(420, 1500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // locale: en-US (the widget-test default) — the app must still show German.
    await tester.pumpWidget(AppScope(store: InMemoryLocalStore()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Willkommen'), findsWidgets,
        reason: 'German copy must render even with an English browser locale');
    expect(find.textContaining('Welcome'), findsNothing);
  });
}
