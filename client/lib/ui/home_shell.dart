import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controller/consent_controller.dart';
import '../controller/locale_controller.dart';
import '../controller/talk_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/local_store.dart';
import '../theme/app_theme.dart';
import 'glossary_screen.dart';
import 'onboarding_screen.dart';
import 'settings_screen.dart';

/// Root navigation. Shows onboarding until both consent boxes are decided;
/// then home routes to Talk, glossary and settings.
class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.store,
    required this.consent,
    required this.locale,
    this.initialOnboardingDone = false,
    this.buildController,
    super.key,
  });

  final LocalStore store;
  final ConsentController consent;
  final LocaleController locale;
  final bool initialOnboardingDone;

  /// Injectable for tests; production builds wire the real router.
  final TalkController Function()? buildController;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  @override
  void initState() {
    super.initState();
    _onboardingDone = widget.initialOnboardingDone;
    widget.consent.addListener(_onConsentChanged);
    widget.consent.load();
  }

  @override
  void dispose() {
    widget.consent.removeListener(_onConsentChanged);
    super.dispose();
  }

  /// Only "Weiter" enters the app; deciding the switches alone must not
  /// navigate (demo handoff §2.1). A decision restored from the store skips
  /// onboarding for returning users.
  bool _onboardingDone = false;

  void _onConsentChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!_onboardingDone) {
      return OnboardingScreen(
        controller: widget.consent,
        onDone: () => setState(() => _onboardingDone = true),
      );
    }

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/brand/icon.png', height: 96, fit: BoxFit.contain),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    'UNISON',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(letterSpacing: 6),
                ),
                const SizedBox(width: 8),
                  Text(
                    'VOICE',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w300,
                          letterSpacing: 6,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Locale-safe claim: no string surgery (the split broke in English).
            Text(l10n.coreLine, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 40),
            FilledButton.icon(
              icon: const Icon(Icons.mic, size: 32),
              label: Text(l10n.talkTitle, style: const TextStyle(fontSize: 20)),
              onPressed: () => context.push('/talk'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.book_outlined),
              label: Text(l10n.navGlossary),
              onPressed: () => context.push('/words'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.settings_outlined),
              label: Text(l10n.navSettings),
              onPressed: () => context.push('/settings'),
            ),
          ],
        ),
        ),
      ),
    );
  }

}
