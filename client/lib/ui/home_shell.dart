import 'package:flutter/material.dart';

import '../controller/talk_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/service_router.dart';
import '../services/session.dart';
import '../theme/app_theme.dart';
import 'result_screen.dart';
import 'talk_screen.dart';

/// Root navigation until consent onboarding lands (Phase 7).
/// Routes to the Talk screen; the Result screen follows an utterance.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, this.buildController});

  /// Injectable for tests; production builds wire the real router.
  final TalkController Function()? buildController;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/brand/icon.png',
              height: 96,
              fit: BoxFit.contain,
            ),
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
            const SizedBox(height: 48),
            FilledButton.icon(
              icon: const Icon(Icons.mic, size: 32),
              label: Text(l10n.talkTitle, style: const TextStyle(fontSize: 20)),
              onPressed: () {
                final controller = buildController?.call() ?? defaultTalkController();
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
          ],
        ),
      ),
    );
  }

  void _openResult(BuildContext context, TalkController controller) {
    final result = controller.result;
    if (result == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          result: result,
          mode: OutputMode.review, // mode 2 is the default (Z-06)
          onSpeak: (text, wav) async {
            // Playback integration lands with the platform audio phase.
          },
          onCancel: () => Navigator.of(context).pop(),
          onBack: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
