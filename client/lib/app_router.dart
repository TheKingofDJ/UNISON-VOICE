import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';

import 'l10n/app_localizations.dart';
import 'theme/app_theme.dart';

import 'controller/consent_controller.dart';
import 'controller/output_mode.dart';
import 'controller/talk_controller.dart';
import 'controller/locale_controller.dart';
import 'services/local_store.dart';
import 'services/profile_store.dart';
import 'package:sqflite_sqlcipher/sqflite.dart'
        show deleteDatabase;
import 'services/training_store.dart';
import 'services/training_sample.dart';
import 'services/auth_service.dart';
import 'services/consent_sync.dart';
import 'app_settings.dart';
import 'services/api_config.dart' show apiBaseUrl;
import 'services/audio_capture.dart';
import 'services/device_identity.dart';
import 'services/sample_capture.dart';
import 'services/session.dart';
import 'services/wav_player.dart';
import 'ui/about_screen.dart';
import 'ui/brand_app_bar.dart';
import 'ui/glossary_screen.dart';
import 'ui/login_screen.dart';
import 'ui/intro_splash.dart';
import 'ui/home_shell.dart';
import 'ui/result_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/talk_screen.dart';

/// App navigation. Real URL routes so the browser Back button pops within
/// Flutter (no reload, no state loss) and every non-Talk screen has a
/// visible back button.
class AppScope extends StatefulWidget {
  const AppScope(
      {super.key,
      this.store,
      this.consent,
      this.locale,
      this.player,
      this.capture,
      this.training,
      this.auth});

  final LocalStore? store;
  final ConsentController? consent;
  final LocaleController? locale;
  final WavPlayer? player;

  /// Injectable for tests; null uses the real microphone.
  final AudioCapture? capture;

  /// Injectable training store for tests; null opens the real one.
  final PersonalProfileStore? training;

  /// Injectable for tests; null builds the real service.
  final AuthService? auth;

  @override
  State<AppScope> createState() => _AppScopeState();
}

class _AppScopeState extends State<AppScope> {
  late final WavPlayer player = widget.player ?? AudioplayersWavPlayer();
  LocalStore? _store;
  ConsentController? _consent;
  LocaleController? _locale;
  TalkController? _activeTalk;
  SampleCaptureService? _capture;
  Object? _storeError;
  AuthService? _auth;
  PersonalProfileStore? _training;
  ProfileStoreFactory? _profileFactory;
  String _pseudonym = 'unknown';
  String _deviceToken = '';
  bool onboardingDone = false;
  double _textScale = 1.0;
  bool _reduceMotion = false;

  /// Web-only first-visit flow: video (shell) → /login → /about → /consent
  /// → App — REAL routes, so the browser Back button works natively and the
  /// Flutter web engine owns the history (custom pushState entries made the
  /// engine call back() when the router mounted, a phantom step-back).
  /// Signed-in returning users (cookie survives refresh) skip straight to
  /// the app. Mobile keeps the onboarding gate.
  bool _webFlowChecked = false;
  String? _webUsername;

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
    _initStore();
  }

  Future<void> _checkWebFlow() async {
    if (!kIsWeb || _webFlowChecked) return;
    _webFlowChecked = true;
    _webUsername = await _authService().me(); // cookie-based on web
    if (!mounted) return;
    setState(() {});
    router.refresh(); // re-run the redirect with the session known
    if (_webUsername != null) await _syncConsentsFromServer();
  }

  /// Restores the account's consent choices after login/refresh. Nothing
  /// loadable (offline, empty, error) leaves cloud processing OFF and shows
  /// the review banner — consent is never assumed.
  Future<void> _syncConsentsFromServer() async {
    final outcome = await syncConsents(
      auth: _authService(),
      consent: consent,
      store: store,
    );
    if (outcome == ConsentSyncOutcome.signedOut) {
      // Logout: drop the live Talk session (releases the microphone).
      _activeTalk?.cancelListening();
      _activeTalk?.dispose();
      _activeTalk = null;
      return;
    }
    if (!mounted) return;
    if (outcome == ConsentSyncOutcome.applied) {
      // The restored decision counts as decided: a signed-in returning user
      // must not see the consent gate again after a refresh.
      onboardingDone = true;
      // A server sync that says revoked is enforced at once (the listener
      // only sees live transitions).
      await _capture?.reconcileConsents();
      setState(() => _consentReminder = false);
    } else {
      setState(() => _consentReminder = true);
    }
  }

  /// After a full local wipe: rebuild the stores so the app stays usable
  /// without a restart (fresh key, fresh encrypted files).
  Future<void> _onDataWiped() async {
    await _initStore();
    // Leave the screen that still holds the closed stores.
    if (mounted) _router?.go('/');
  }

  /// Account deletion: the database file goes before its key.
  Future<void> _wipeProfileFiles() async {
    await store.close();
    await deleteProfileDatabase();
  }

  /// Pushes consent changes to the account (signed-in users only).
  Future<void> _persistConsents(Map<String, bool> changes) async {
    await persistConsents(
      auth: _authService(),
      consent: consent,
      store: store,
      changes: changes,
    );
  }

  Future<void> _initStore() async {
    try {
      _profileFactory = widget.store == null ? ProfileStoreFactory() : null;
      final opened = widget.store ?? await _profileFactory!.open();
      if (!mounted) return;
      setState(() {
        _store = opened;
        _consent = widget.consent ?? ConsentController(opened);
        _locale = widget.locale ?? LocaleController(opened);
        // Synchronous memory fallback first: no route ever waits on the
        // SQLCipher open. Upgraded below when the encrypted store opens.
        _training = MemoryTrainingStore();
      });
      await _locale!.load();
      await _consent!.load();
      _consent!.onPersist = _persistConsents;
      // A decision restored from the store skips onboarding (returning user).
      if (_consent!.decided) onboardingDone = true;
      // Accessibility/comfort settings consumed at the app shell — load
      // BEFORE the optional training store (its failure must not hide them).
      _textScale =
          double.tryParse(await opened.setting(keyTextScale) ?? '') ?? 1.0;
      _reduceMotion = (await opened.setting(keyReduceMotion)) == 'true';
      if (mounted) setState(() {});
      // Training store: separate SQLCipher DB, same key as the profile DB.
      // The key comes from the factory instance that opened the profile
      // store — never a constant. Falls back to the in-memory store when
      // SQLCipher cannot open (tests, web, missing native libs) or when a
      // legacy database must not be destroyed (opener returns null).
      PersonalProfileStore? training;
      final trainingKey = _profileFactory?.lastKey;
      if (trainingKey != null) {
        final opener = TrainingStoreOpener(
          openWith: (key) async {
            final store = SqlcipherTrainingStore(dbPath: 'unison_profile', key: key);
            await store.open();
            return store;
          },
          deleteDbFile: () => deleteDatabase('unison_profile_training.db'),
        );
        training = await opener.open(key: trainingKey);
        if (training == null) {
          // Existing DB with rows under an unknown key — never destroyed.
          // ignore: avoid_print
          print('Unison: training database locked (unknown key); '
              'using the memory store for this session.');
        }
      }
      _training = widget.training ?? training ?? MemoryTrainingStore();
      // One capture service for the whole app: it watches the consent
      // controller and stores confirmed output with its audio.
      // The device token drives the WebSocket session and the training
      // pseudonym — one identity, derived in one place. It MUST be loaded
      // before the capture service: stored samples carry the pseudonym as
      // their identity (GDPR data-subject rights).
      try {
        final token = await DeviceIdentity(SecureKeyValueStore()).deviceToken();
        _deviceToken = token;
        _pseudonym = token.isEmpty ? 'unknown' : token.substring(0, 16);
      } on Exception {
        _pseudonym = 'unknown';
      }
      _capture = SampleCaptureService(
        profileStore: _training!,
        consents: _consent!,
        pseudonym: _pseudonym,
      );
      _capture!.listenToConsents();
      // Reconcile at startup: a consent revocation that happened while the
      // app was not running is enforced now (the edge-triggered listener
      // only sees live transitions).
      await _capture!.reconcileConsents();
      // Sessions logged out while offline are revoked as soon as possible.
      unawaited(_authService().flushPendingRevocations());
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
      redirect: (context, state) {
        if (!kIsWeb || !_webFlowChecked) return null;
        final loc = state.matchedLocation;
        // Signed-in users never see the login/about steps.
        if (_webUsername != null && (loc == '/login' || loc == '/about')) {
          return '/';
        }
        // First-visit guests land on the login step, not the bare gate.
        // A guest who just completed the flow (all switches off, never
        // toggled) counts as decided via onboardingDone.
        if (_webUsername == null &&
            loc == '/' &&
            !consent.decided &&
            !onboardingDone) {
          return '/login';
        }
        return null;
      },
      routes: [
        GoRoute(path: '/', builder: (context, state) => _root()),
        GoRoute(
          path: '/login',
          builder: (context, state) => LoginScreen(
            authService: _authService(),
            onContinueWithoutAccount: () => router.push('/about'),
            onAccountDone: () async {
              // The boot-time session check ran before this login — refresh
              // the signed-in flag or the redirect bounces back to /login.
              _webUsername = await _authService().me();
              if (!mounted) return;
              setState(() {});
              router.go('/');
              _syncConsentsFromServer(); // restore the account's choices
            },
          ),
        ),
        GoRoute(
          path: '/about',
          builder: (context, state) =>
              AboutScreen(onNext: () => router.push('/consent')),
        ),
        GoRoute(
          path: '/consent',
          builder: (context, state) => OnboardingScreen(
            controller: consent,
            onDone: () {
              onboardingDone = true;
              // Persist even an untouched all-off decision — otherwise a
              // refresh finds nothing on the server and re-gates the user.
              unawaited(_persistConsents(consent.grants));
              if (kIsWeb && _webUsername == null) {
                router.go('/'); // the flow's consent step enters the app
              } else {
                router.pop(); // signed-in review from the banner
              }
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
              onAccountChanged: _syncConsentsFromServer,
              onLogout: () => onLogout(store),
              onAccountDeleted: (username) =>
                  onAccountDeleted(store, consent, username),
              onDataWiped: _onDataWiped,
              wipeTrainingFiles: deleteTrainingArtifacts,
              wipeProfileFiles: _wipeProfileFiles),
        ),
        GoRoute(path: '/talk', builder: (context, state) => _talk()),
        GoRoute(
          path: '/result',
          builder: (context, state) {
            final talk = _activeTalk;
            final result = talk?.result;
            if (talk == null || result == null) {
              // Deep link without a finished utterance: no result to show.
              return Scaffold(
                appBar: BrandAppBar(title: AppLocalizations.of(context)!.resultTitle),
                body: Center(
                  child: FilledButton(
                    onPressed: () => router.go('/'),
                    child: Text(AppLocalizations.of(context)!.talkTitle),
                  ),
                ),
              );
            }
            return ResultScreen(
              result: result,
              mode: talk.outputMode,
              player: player,
              onSpeak: (text) async {
                // Save the confirmed output once per turn, with the turn's
                // audio — concurrently, never delaying Speak (Z-20).
                final pcm = talk.takeTurnPcm();
                unawaited(_capture!.onConfirmed(result.raw, text,
                    turnId: talk.turn, utterancePcm: pcm));
                // v2.1 round trip: the bytes play through the WavPlayer.
                return talk.synthesize(text);
              },
              onStopPlatformVoice: () => talk.stopPlayback(),
              onCancel: () {
                talk.discardTurnPcm(); // Cancel: the audio is not saved
                router.pop();
              },
              onBack: () {
                talk.discardTurnPcm();
                router.pop();
              },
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

  /// One shared instance: the token cache, logout and consent sync must
  /// never disagree between per-call instances.
  AuthService _authService() =>
      _auth ??= widget.auth ?? AuthService(baseUrl: apiBaseUrl.toString());



  /// Reads the stored output mode into the controller before the Talk screen
  /// mounts (Z-06); review is the default when nothing is stored.
  Future<TalkController> _makeTalkController() async {
    final terms = (await store.glossary()).map((e) => e.term).toList();
    final pairs = (await store.correctionPairs())
        .where((p) => p.released) // only released pairs leave the device
        .map((p) => {'raw': p.raw, 'intended': p.intended})
        .toList();
    final pauseMs = (double.tryParse(await store.setting(keyPauseSeconds) ?? '') ?? defaultPauseSeconds) * 1000;
    final controller = defaultTalkController(
      cloudConsent: consent.cloudAllowed,
      deviceToken: _deviceToken,
      glossary: terms,
      correctionPairs: pairs,
      pauseMs: pauseMs.round(),
      capture: widget.capture,
      wsTicket: _authService().wsTicket,
    );
    controller.outputMode = outputModeFromName(await store.setting(keyOutputMode));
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
      if (_storeError != null) {
        return const MaterialApp(
          home: Scaffold(
            body: Center(child: Text('Speicher konnte nicht geöffnet werden.')),
          ),
        );
      }
      return const MaterialApp(home: Scaffold(body: Center(child: CircularProgressIndicator())));
    }
    if (kIsWeb && !_webFlowChecked) {
      _checkWebFlow();
      // The session check decides the first route; hold the shell until then.
      return const MaterialApp(home: Scaffold(body: Center(child: CircularProgressIndicator())));
    }
    return MaterialApp.router(
      theme: AppTheme.light(),
      locale: _localeOrNull,
      routerConfig: router,
      builder: (context, child) => IntroSplash(
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(_textScale),
            disableAnimations: _reduceMotion,
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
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
