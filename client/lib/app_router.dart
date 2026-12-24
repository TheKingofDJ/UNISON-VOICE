import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'l10n/app_localizations.dart';
import 'theme/app_theme.dart';

import 'controller/consent_controller.dart';
import 'controller/talk_controller.dart';
import 'controller/locale_controller.dart';
import 'services/local_store.dart';
import 'services/session.dart';
import 'ui/glossary_screen.dart';
import 'ui/home_shell.dart';
import 'ui/result_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/talk_screen.dart';

/// App navigation. Real URL routes so the browser Back button pops within
/// Flutter (no reload, no state loss) and every non-Talk screen has a
/// visible back button.
class AppScope extends StatefulWidget {
  const AppScope({super.key, this.store, this.consent, this.locale});

  final LocalStore? store;
  final ConsentController? consent;
  final LocaleController? locale;

  @override
  State<AppScope> createState() => _AppScopeState();
}

class _AppScopeState extends State<AppScope> {
  late final LocalStore store = widget.store ?? InMemoryLocalStore();
  late final ConsentController consent = widget.consent ?? ConsentController(store);
  late final LocaleController locale = widget.locale ?? LocaleController(store);
  TalkController? _activeTalk;

  late final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (context, state) => _root()),
      GoRoute(path: '/words', builder: (context, state) => GlossaryScreen(store: store)),
      GoRoute(
        path: '/settings',
        builder: (context, state) => SettingsScreen(store: store, consent: consent, locale: locale),
      ),
      GoRoute(path: '/talk', builder: (context, state) => _talk()),
      GoRoute(
        path: '/result',
        builder: (context, state) {
          final talk = _activeTalk!;
          final result = talk.result!;
          final mode = switch (talk.outputMode) {
            'direct' => OutputMode.direct,
            'display' => OutputMode.displayOnly,
            _ => OutputMode.review, // mode 2 is the default (Z-06)
          };
          return ResultScreen(
            result: result,
            mode: mode,
            onSpeak: (text) async {
              // v2.1 round trip: synthesize only after the user confirmed.
              await talk.synthesize(text);
              // Playback integration lands with the platform audio phase.
            },
            onCancel: () => router.pop(),
            onBack: () => router.pop(),
          );
        },
      ),
    ],
  );

  Widget _root() => HomeShell(store: store, consent: consent, locale: locale);

  Widget _talk() {
    final controller = defaultTalkController(cloudConsent: consent.cloudAllowed);
    _activeTalk = controller;
    return TalkScreen(
      controller: controller,
      onResult: () {
        if (controller.result == null) return;
        // Push via the router reference: the captured builder context is not
        // guaranteed to resolve GoRouter after route rebuilds.
        router.push('/result');
      },
    );
  }

  @override
  void initState() {
    super.initState();
    locale
      ..load()
      ..addListener(_onLocaleChanged);
  }

  @override
  void dispose() {
    locale.removeListener(_onLocaleChanged);
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  Locale? get _locale => switch (locale.language) {
        'de' => const Locale('de'),
        'en' => const Locale('en'),
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      theme: AppTheme.light(),
      locale: _locale,
      routerConfig: router,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('de'), Locale('en')],
    );
  }
}
