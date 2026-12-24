import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'controller/locale_controller.dart';
import 'l10n/app_localizations.dart';
import 'services/local_store.dart';
import 'theme/app_theme.dart';
import 'ui/home_shell.dart';

void main() {
  runApp(UnisonVoiceApp(localeController: LocaleController(InMemoryLocalStore())));
}

class UnisonVoiceApp extends StatefulWidget {
  const UnisonVoiceApp({required this.localeController, super.key});

  final LocaleController localeController;

  @override
  State<UnisonVoiceApp> createState() => _UnisonVoiceAppState();
}

class _UnisonVoiceAppState extends State<UnisonVoiceApp> {
  @override
  void initState() {
    super.initState();
    widget.localeController
      ..load()
      ..addListener(_onLanguageChanged);
  }

  @override
  void dispose() {
    widget.localeController.removeListener(_onLanguageChanged);
    super.dispose();
  }

  void _onLanguageChanged() {
    if (mounted) setState(() {});
  }

  Locale? get _locale {
    return switch (widget.localeController.language) {
      'de' => const Locale('de'),
      'en' => const Locale('en'),
      _ => null, // system default
    };
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('de'), Locale('en')],
      locale: _locale,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const HomeShell(),
    );
  }
}
