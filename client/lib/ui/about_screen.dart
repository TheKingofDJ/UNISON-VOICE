import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';

/// "Über uns": short project description, the team by name (no roles), and
/// the statement that it is a research prototype with no medical claims
/// (Phase 3 approval, Step 3 flow).
class AboutScreen extends StatelessWidget {
  const AboutScreen({required this.onNext, super.key});

  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: BrandAppBar(title: l10n.aboutTitle),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(l10n.aboutTitle, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 12),
                Text(l10n.aboutBody, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 12),
                Text(l10n.aboutBody2, style: Theme.of(context).textTheme.bodyLarge),
                const SizedBox(height: 16),
                Text(l10n.teamLabel, style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    for (final name in ['Zhale', 'Ayush', 'Jonathan', 'Mira'])
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Brand.eis,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(name,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Brand.petrol)),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(l10n.researchNote,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Brand.petrol,
                          fontWeight: FontWeight.w700,
                        )),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onNext,
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 64)),
                  child: Text(l10n.aboutNext, style: const TextStyle(fontSize: 18)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
