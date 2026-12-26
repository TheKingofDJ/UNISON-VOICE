import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'l10n/app_localizations.dart';
import 'theme/app_theme.dart';

import 'controller/consent_controller.dart';
import 'controller/talk_controller.dart';
import 'controller/locale_controller.dart';
import 'services/local_store.dart';
import 'services/profile_store.dart';
import 'services/training_store.dart';
import 'services/training_sample.dart';
import 'services/auth_service.dart';
import 'services/api_config.dart' show apiBaseUrl;
import 'services/session.dart';
import 'services/wav_player.dart';
import 'web_flow_history.dart';
import 'web_flow_history_io.dart'
    if (dart.library.js_interop) 'web_flow_history_web.dart';
import 'ui/about_screen.dart';
import 'ui/glossary_screen.dart';
import 'ui/login_screen.dart';
import 'ui/intro_splash.dart';
import 'ui/home_shell.dart';
import 'ui/result_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/talk_screen.dart';

enum WebFlowStep { login, about, consent }

/// App navigation. Real URL routes so the browser Back button pops within
/// Flutter (no reload, no state loss) and every non-Talk screen has a
/// visible back button.
class AppScope extends StatefulWidget {
  const AppScope({super.key, this.store, this.consent, this.locale, this.player});

  final LocalStore? store;
  final ConsentController? consent;
  final LocaleController? locale;
  final WavPlayer? player;

  @override
  State<AppScope> createState() => _AppScopeState();
}

class _AppScopeState extends State<AppScope> {
  late final WavPlayer player = widget.player ?? AudioplayersWavPlayer();
  LocalStore? _store;
  ConsentController? _consent;
  LocaleController? _locale;
  TalkController? _activeTalk;
  Object? _storeError;
  AuthService? _auth;
  PersonalProfileStore? _training;
  String _pseudonym = 'unknown';
  bool onboardingDone = false;

  /// Web-only first-visit flow: video (shell) → Login → About → Consent →
  /// App. Signed-in returning users (cookie survives refresh) skip straight
  /// to the app. Mobile keeps the onboarding gate.
  WebFlowStep? _webFlowStep;
  bool _webFlowChecked = false;
  String? _webUsername;

  /// Browser Back inside the web flow: each step pushes a history entry,
  /// a pop returns to the previous step instead of leaving the site.
  late final WebFlowNav _flowNav = WebFlowNav(WebFlowHistoryApiImpl());

  /// True when a signed-in user's consent choices cannot be loaded from the
  /// account: cloud processing stays off and the home screen asks for review.
  bool _consentReminder = false;


  LocalStore get store => _store ?? (throw StateError('store not ready'));
  ConsentController get consent => _consent ?? (throw StateError('store not ready'));
  LocaleController get locale => _locale ?? (throw StateError('store not ready'));

  GoRouter? _router;
  GoRouter get router => _router ??= _buildRouter();

  @override
  void initState() {
    super.initState();
    _flowNav.attach();
    _flowNav.onPop = _onFlowPop;
    _initStore();
  }

  void _onFlowPop(Object? state) {
    if (state is String && WebFlowStep.values.any((s) => s.name == state)) {
      setState(() => _webFlowStep = WebFlowStep.values.byName(state));
    }
    // null: the browser left the flow's first entry — let it navigate away.
  }

  void _showFlowStep(WebFlowStep step, {bool advance = false}) {
    setState(() => _webFlowStep = step);
    if (advance) {
      _flowNav.advance(step.name);
    } else {
      _flowNav.enter(step.name);
    }
  }

  Future<void> _checkWebFlow() async {
    if (!kIsWeb || _webFlowChecked) return;
    _webFlowChecked = true;
    _webUsername = await _authService().me(); // cookie-based on web
    if (!mounted) return;
    setState(() => _webFlowStep = _webUsername == null ? WebFlowStep.login : null);
    if (_webFlowStep != null) _flowNav.enter(_webFlowStep!.name);
    if (_webUsername != null) await _syncConsentsFromServer();
  }

  /// Restores the account's consent choices after login/refresh. Nothing
  /// loadable (offline, empty, error) leaves cloud processing OFF and shows
  /// the review banner — consent is never assumed.
  Future<void> _syncConsentsFromServer() async {
    final auth = _authService();
    final signedOut = await auth.me() == null;
    if (signedOut) {
      // Logout: drop the live Talk session (releases the microphone).
      _activeTalk?.cancelListening();
      _activeTalk?.dispose();
      _activeTalk = null;
      return;
    }
    final consents = await auth.fetchConsents();
    if (!mounted) return;
    if (consents != null && consents.isNotEmpty) {
      final grants = {
        for (final c in consents)
          if (c['key'] is String) c['key'] as String: c['granted'] == true,
      };
      consent.applyServerState(grants);
      setState(() => _consentReminder = false);
    } else {
      setState(() => _consentReminder = true);
    }
  }

  /// Pushes consent changes to the account (signed-in users only).
  Future<void> _persistConsents(Map<String, bool> grants) async {
    if (await _authService().me() == null) return;
    final auth = _authService();
    await auth.saveConsents([
      for (final entry in grants.entries)
        {
          'key': entry.key,
          'granted': entry.value,
          'version': 'consents_v0.1-draft',
        },
    ]);
  }

  Future<void> _initStore() async {
    try {
      final opened = widget.store ?? await ProfileStoreFactory().open();
      if (!mounted) return;
      setState(() {
        _store = opened;
        _consent = widget.consent ?? ConsentController(opened);
        _locale = widget.locale ?? LocaleController(opened);
        _auth = AuthService(baseUrl: apiBaseUrl.toString());
        // Synchronous memory fallback first: no route ever waits on the
        // SQLCipher open. Upgraded below when the encrypted store opens.
        _training = MemoryTrainingStore();
      });
      await _locale!.load();
      await _consent!.load();
      _consent!.onPersist = _persistConsents;
      // A decision restored from the store skips onboarding (returning user).
      if (_consent!.decided) onboardingDone = true;
      // Training store: separate SQLCipher DB, same key as the profile DB.
      // Falls back to the in-memory store when SQLCipher cannot open
      // (tests, web, missing native libs) — nothing persists then.
      try {
        final factory = widget.store == null ? ProfileStoreFactory() : null;
        final key = factory?.lastKey ??
            await opened.setting('profile_db_key') ??
            'unison_dev_key'; // tests inject their own store; key unused there
        final training = SqlcipherTrainingStore(dbPath: 'unison_profile', key: key);
        await training.open();
        _training = training;
      } on Exception {
        _training = MemoryTrainingStore();
      }
      final deviceToken = await opened.setting('device_token');
      _pseudonym = deviceToken == null ? 'unknown' : deviceToken.substring(0, 16);
    } catch (e) {
      if (mounted) setState(() => _storeError = e);
    }
  }

  @override
  void dispose() {
    _locale?.removeListener(_onLocaleChanged);
    super.dispose();
  }

  void _onLocaleChanged() {
    if (mounted) setState(() {});
  }

  Locale? get _localeOrNull => switch (locale.language) {
        'de' => const Locale('de'),
        'en' => const Locale('en'),
        _ => null,
      };

  GoRouter _buildRouter() {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(path: '/', builder: (context, state) => _root()),
        GoRoute(
          path: '/consent',
          builder: (context, state) => OnboardingScreen(
            controller: consent,
            onDone: () {
              onboardingDone = true;
              router.pop();
            },
          ),
        ),
        GoRoute(path: '/words', builder: (context, state) => GlossaryScreen(store: store)),
        GoRoute(
          path: '/settings',
          builder: (context, state) => SettingsScreen(
              store: store,
              consent: consent,
              locale: locale,
              authService: _authService(),
              profileStore: _training!,
              pseudonym: _pseudonym,
              onAccountChanged: _syncConsentsFromServer),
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
  }

  Widget _root() => HomeShell(
        store: store,
        consent: consent,
        locale: locale,
        initialOnboardingDone: onboardingDone,
        consentReminder: _consentReminder,
        onOpenConsent: () => router.push('/consent'),
      );

  MaterialApp _webFlowScaffold() {
    Widget step;
    switch (_webFlowStep!) {
      case WebFlowStep.login:
        step = LoginScreen(
          authService: _authService(),
          onContinueWithoutAccount: () =>
              _showFlowStep(WebFlowStep.about, advance: true),
          onAccountDone: () {
            setState(() => _webFlowStep = null);
            _syncConsentsFromServer(); // restore the account's choices
          },
        );
      case WebFlowStep.about:
        step = AboutScreen(onNext: () => _showFlowStep(WebFlowStep.consent, advance: true));
      case WebFlowStep.consent:
        step = OnboardingScreen(
          controller: consent,
          onDone: () => setState(() {
            _webFlowStep = null;
            onboardingDone = true; // the web flow's consent step enters the app
          }),
        );
    }
    return MaterialApp(
      theme: AppTheme.light(),
      locale: _localeOrNull,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('de'), Locale('en')],
      home: step,
    );
  }

  AuthService _authService() => AuthService(baseUrl: apiBaseUrl.toString());



  /// Reads the stored output mode into the controller before the Talk screen
  /// mounts (Z-06); review is the default when nothing is stored.
  Future<TalkController> _makeTalkController() async {
    final controller = defaultTalkController(cloudConsent: consent.cloudAllowed);
    controller.outputMode = await store.setting('output_mode') ?? 'review';
    _activeTalk = controller;
    return controller;
  }

  Widget _talk() {
    return FutureBuilder<TalkController>(
      future: _makeTalkController(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return TalkScreen(
          controller: snapshot.data!,
          onResult: () {
            if (snapshot.data!.result == null) return;
            // Push via the router reference: the captured builder context is
            // not guaranteed to resolve GoRouter after route rebuilds.
            router.push('/result');
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_store == null) {
      return const MaterialApp(home: Scaffold(body: Center(child: CircularProgressIndicator())));
    }
    if (kIsWeb && !_webFlowChecked) {
      _checkWebFlow();
    }
    if (kIsWeb && _webFlowStep != null) {
      return _webFlowScaffold();
    }
    return MaterialApp.router(
      theme: AppTheme.light(),
      locale: _localeOrNull,
      routerConfig: router,
      builder: (context, child) =>
          IntroSplash(child: child ?? const SizedBox.shrink()),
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
