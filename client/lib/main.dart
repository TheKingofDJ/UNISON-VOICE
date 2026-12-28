import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'app_router.dart';

void main() {
  enableWebSemantics();
  runApp(const AppScope());
}

/// Web: screen-reader support from the start instead of behind the engine's
/// hidden "Enable accessibility" button. The binding must exist first —
/// SemanticsBinding.instance before that is a null-check crash in release
/// builds. Android/iOS switch semantics on themselves when needed.
void enableWebSemantics({bool isWeb = kIsWeb}) {
  if (!isWeb) return;
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();
}

