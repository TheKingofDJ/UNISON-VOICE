import 'package:flutter/material.dart';

import '../controller/consent_controller.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';
import 'brand_switch.dart';

/// Onboarding and consent in Leichte Sprache (Z-09): separate, unticked
/// opt-ins — both OFF by default; leaving them off is a valid choice
/// (offline-only). Continue is always enabled. Back arrow exits without
/// deciding. The card list is ready for the Phase-4 consents.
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

    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(l10n.onboardingTitle, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(l10n.onboardingIntro, style: Theme.of(context).textTheme.bodyLarge),
                  const SizedBox(height: 12),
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
                  const SizedBox(height: 16),
                  _ConsentCard(
                    title: l10n.consentRecordingsTitle,
                    body: l10n.consentRecordingsBody,
                    granted: controller.recordingsAllowed,
                    onChanged: (value) => controller.setRecordingsAllowed(value),
                  ),
                  const SizedBox(height: 16),
                  // Shared model: switch DISABLED until the team approves it —
                  // the explanation says so plainly (Phase 4 design §2).
                  _ConsentCard(
                    title: l10n.consentSharedTitle,
                    body: l10n.consentSharedBody,
                    granted: controller.sharedAllowed,
                    onChanged: null,
                    enabled: false,
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.offlineOnlyHint, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            // Bottom-pinned: the CTA stays reachable without scrolling.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: FilledButton(
                // Always enabled: both switches off is a valid choice (offline).
                onPressed: widget.onDone,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 64)),
                child: Text(
                  controller.cloudAllowed ? l10n.continueLabel : l10n.weiterOffline,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: BrandAppBar(title: l10n.onboardingTitle),
      body: SafeArea(child: body),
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
        border: Border.all(color: Brand.ozean, width: 1.5),
        borderRadius: BorderRadius.circular(10),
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
    this.onChanged,
    this.enabled = true,
  });

  final String title;
  final String body;
  final bool granted;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(body, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 8),
            // Nothing pre-selected (Z-09); the label mirrors the stored value.
            BrandSwitch(value: granted, onChanged: onChanged ?? (_) {}, enabled: enabled),
          ],
        ),
      ),
    );
  }
}
