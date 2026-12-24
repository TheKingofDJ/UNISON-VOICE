import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';

/// Temporary root screen until the Talk/Result screens land (Phase 6).
/// Shows the brand wordmark styling and the core line.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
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
                TextSpan(
                  text: 'verstanden',
                  style: AppTypography.accent(context),
                ),
                TextSpan(text: l10n.coreLine.split(' verstanden').last),
              ]),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
