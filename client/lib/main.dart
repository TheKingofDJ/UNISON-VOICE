import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'controller/locale_controller.dart';
import 'l10n/app_localizations.dart';
import 'app_router.dart';

void main() {
  // Semantics: activated by the engine's standard accessibility gate
  // (screen readers / assistive tech). Calling ensureSemantics()
  // programmatically crashes Flutter web 3.50 (null check in the engine
  // bindings) — verified 25.12.2026; do not re-enable until upstream fixes it.
  runApp(const AppScope());
}

