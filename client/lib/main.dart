import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'controller/locale_controller.dart';
import 'l10n/app_localizations.dart';
import 'app_router.dart';

void main() {
  // Enable the semantics tree on request (screen readers, browser tests).
  if (Uri.base.queryParameters['semantics'] == 'true') {
    WidgetsBinding.instance.ensureSemantics();
  }
  runApp(const AppScope());
}

