import 'package:flutter/material.dart';

import '../controller/consent_controller.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';

/// Onboarding and consent in Leichte Sprache (Z-09): two separate, unticked
/// opt-ins — cloud processing and storing recordings/corrections — each
/// explained in simple language, with a visible draft-for-legal-review marker.
/// Interview research consent stays outside the app.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({required this.controller, required this.onDone, super.key});

  final ConsentController controller;
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;

    return Scaffold(
      appBar: BrandAppBar(title: l10n.onboardingTitle),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(l10n.onboardingIntro, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 8),
            _DraftNotice(label: l10n.draftNotice),
            const SizedBox(height: 16),
            _ConsentCard(
              title: l10n.consentCloudTitle,
              body: l10n.consentCloudBody,
              granted: controller.cloudAllowed,
              onChanged: (value) => controller.setCloudAllowed(value),
            ),
            const SizedBox(height: 16),
            _ConsentCard(
              title: l10n.consentStoreTitle,
              body: l10n.consentStoreBody,
              granted: controller.storeAllowed,
              onChanged: (value) => controller.setStoreAllowed(value),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: controller.decided ? widget.onDone : null,
              style: FilledButton.styleFrom(minimumSize: const Size(0, 64)),
              child: Text(l10n.continueLabel, style: const TextStyle(fontSize: 18)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DraftNotice extends StatelessWidget {
  const _DraftNotice({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Brand.eis,
        border: Border.all(color: Brand.ozean),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(Icons.gavel, size: 20, color: Brand.nachtblau),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Brand.nachtblau),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConsentCard extends StatelessWidget {
  const _ConsentCard({
    required this.title,
    required this.body,
    required this.granted,
    required this.onChanged,
  });

  final String title;
  final String body;
  final bool granted;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: granted ? Theme.of(context).colorScheme.primary : Colors.grey.shade300),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(body, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 12),
            // Separate, unticked by default; nothing is pre-selected (Z-09).
            SwitchListTile(
              value: granted,
              onChanged: onChanged,
              contentPadding: EdgeInsets.zero,
              title: Text(
                granted ? AppLocalizations.of(context)!.consentAllow : AppLocalizations.of(context)!.consentDecline,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
