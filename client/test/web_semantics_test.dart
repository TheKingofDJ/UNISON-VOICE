import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/main.dart';

/// Deliberately without TestWidgetsFlutterBinding: main() runs before any
/// binding exists. Using SemanticsBinding.instance at that point was the
/// "null check" crash once attributed to the web engine.
void main() {
  test('web start enables semantics although no binding exists yet', () {
    enableWebSemantics(isWeb: true);
    expect(SemanticsBinding.instance.semanticsEnabled, isTrue);
  });
}
