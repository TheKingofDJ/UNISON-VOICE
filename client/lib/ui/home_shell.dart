import 'package:flutter/material.dart';

import '../controller/consent_controller.dart';
import '../controller/locale_controller.dart';
import '../controller/talk_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/local_store.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import 'glossary_screen.dart';
import 'onboarding_screen.dart';
import 'result_screen.dart';
import 'settings_screen.dart';
import 'talk_screen.dart';

/// Root navigation. Shows onboarding until both consent boxes are decided;
/// then home routes to Talk, glossary and settings.
class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.store,
    required this.consent,
    required this.locale,
    this.buildController,
    super.key,
  });

  final LocalStore store;
  final ConsentController consent;
  final LocaleController locale;

  /// Injectable for tests; production builds wire the real router.
  final TalkController Function()? buildController;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  @override
  void initState() {
    super.initState();
    widget.consent.addListener(_onConsentChanged);
    widget.consent.load();
  }

  @override
  void dispose() {
    widget.consent.removeListener(_onConsentChanged);
    super.dispose();
  }

  void _onConsentChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!widget.consent.decided) {
      return OnboardingScreen(
        controller: widget.consent,
        onDone: () => setState(() {}),
      );
    }

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/brand/icon.png', height: 96, fit: BoxFit.contain),
            const SizedBox(height: 8),
            Row(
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
            const SizedBox(height: 16),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: l10n.coreLine.split(' verstanden ').first),
                TextSpan(text: 'verstanden', style: AppTypography.accent(context)),
                TextSpan(text: l10n.coreLine.split(' verstanden').last),
              ]),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 40),
            FilledButton.icon(
              icon: const Icon(Icons.mic, size: 32),
              label: Text(l10n.talkTitle, style: const TextStyle(fontSize: 20)),
              onPressed: () async {
                final controller = widget.buildController?.call() ??
                    defaultTalkController(cloudConsent: widget.consent.cloudAllowed);
                // Output mode from settings; review is the default (Z-06).
                controller.outputMode = await widget.store.setting('output_mode') ?? 'review';
                if (!context.mounted) return;
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TalkScreen(
                      controller: controller,
                      onResult: () => _openResult(context, controller),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.book_outlined),
              label: Text(l10n.navGlossary),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => GlossaryScreen(store: widget.store)),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.settings_outlined),
              label: Text(l10n.navSettings),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(
                    store: widget.store,
                    consent: widget.consent,
                    locale: widget.locale,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openResult(BuildContext context, TalkController controller) {
    final result = controller.result;
    if (result == null) return;
    final mode = switch (controller.outputMode) {
      'direct' => OutputMode.direct,
      'display' => OutputMode.displayOnly,
      _ => OutputMode.review, // mode 2 is the default (Z-06)
    };
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: result,
          mode: mode,
          onSpeak: (text) async {
            // v2.1 round trip: synthesize only after the user confirmed.
            await controller.synthesize(text);
            // Playback integration lands with the platform audio phase.
          },
          onCancel: () => Navigator.of(context).pop(),
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
