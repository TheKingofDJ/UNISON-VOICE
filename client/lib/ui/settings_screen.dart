import 'package:flutter/material.dart';

import '../controller/consent_controller.dart';
import '../controller/locale_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/local_store.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';
import 'brand_switch.dart';

/// Settings and privacy (approved mockup, 24.12.2026): grouped Eis cards —
/// output mode with the numbered explainer, pause length and text size
/// sliders with value labels, reduce motion, app language, privacy card with
/// the synthetic-voice notice, consent withdrawal showing the real state,
/// and a contained destructive delete-all card.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.store,
    required this.consent,
    required this.locale,
    super.key,
  });

  final LocalStore store;
  final ConsentController consent;
  final LocaleController locale;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _outputMode = 'review';
  double _pauseSeconds = 1.2;
  double _textScale = 1.0;
  bool _reduceMotion = false;
  bool _notice = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _outputMode = await widget.store.setting('output_mode') ?? 'review';
    _pauseSeconds = double.tryParse(await widget.store.setting('pause_seconds') ?? '') ?? 1.2;
    _textScale = double.tryParse(await widget.store.setting('text_scale') ?? '') ?? 1.0;
    _reduceMotion = (await widget.store.setting('reduce_motion')) == 'true';
    _notice = (await widget.store.setting('synthetic_notice')) == 'true';
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final consents = [
      if (widget.consent.cloudAllowed) l10n.consentCloudTitle,
      if (widget.consent.storeAllowed) l10n.consentStoreTitle,
    ];
    final consentState = consents.isEmpty
        ? l10n.consentNotAllowed
        : '${l10n.consentAllowed}: ${consents.join(', ')}';

    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Group(
              heading: l10n.outputSection,
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'direct', label: Text(l10n.modeDirect)),
                    ButtonSegment(value: 'review', label: Text(l10n.modeReview)),
                    ButtonSegment(value: 'display', label: Text(l10n.modeDisplay)),
                  ],
                  selected: {_outputMode},
                  onSelectionChanged: (selection) async {
                    setState(() => _outputMode = selection.first);
                    await widget.store.setSetting('output_mode', selection.first);
                  },
                ),
                const SizedBox(height: 8),
                Text(l10n.outputModeExplainer, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: 16),
            _Group(
              heading: l10n.controlSection,
              children: [
                _SliderRow(
                  label: l10n.pauseLengthLabel,
                  value: _pauseSeconds,
                  min: 0.8,
                  max: 2.0,
                  format: (v) => '${v.toStringAsFixed(1)} s',
                  onChanged: (value) async {
                    setState(() => _pauseSeconds = value);
                    await widget.store.setSetting('pause_seconds', value.toStringAsFixed(2));
                  },
                ),
                _SliderRow(
                  label: l10n.textSizeLabel,
                  value: _textScale,
                  min: 1.0,
                  max: 2.0,
                  format: (v) => '${(v * 100).round()} %',
                  onChanged: (value) async {
                    setState(() => _textScale = value);
                    await widget.store.setSetting('text_scale', value.toStringAsFixed(2));
                  },
                ),
                Row(
                  children: [
                    Expanded(child: Text(l10n.reduceMotionLabel, style: Theme.of(context).textTheme.labelLarge)),
                    BrandSwitch(
                      value: _reduceMotion,
                      onChanged: (value) async {
                        setState(() => _reduceMotion = value);
                        await widget.store.setSetting('reduce_motion', value ? 'true' : 'false');
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: Text(l10n.uiLanguageLabel, style: Theme.of(context).textTheme.labelLarge)),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'de', label: Text('DE')),
                        ButtonSegment(value: 'en', label: Text('EN')),
                      ],
                      selected: {widget.locale.language == 'system' ? 'de' : widget.locale.language},
                      onSelectionChanged: (selection) async {
                        await widget.locale.setLanguage(selection.first);
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Group(
              heading: l10n.privacySection,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.syntheticNoticeLabel, style: Theme.of(context).textTheme.labelLarge),
                          Text(l10n.syntheticVoiceNotice, style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    BrandSwitch(
                      value: _notice,
                      onChanged: (value) async {
                        setState(() => _notice = value);
                        await widget.store.setSetting('synthetic_notice', value ? 'true' : 'false');
                      },
                    ),
                  ],
                ),
                const Divider(color: Color(0xFFD8E7EE)),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.withdrawConsent, style: Theme.of(context).textTheme.labelLarge),
                  subtitle: Text(consentState, style: Theme.of(context).textTheme.bodySmall),
                  trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                  onTap: () async {
                    await widget.consent.withdrawAll();
                    if (mounted) setState(() {});
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.myData, style: Theme.of(context).textTheme.labelLarge),
                  trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                  onTap: () {
                    // "My data" screen arrives with Phase 4; placeholder keeps
                    // the entry point discoverable without dead-ending.
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            _DeleteAllCard(onConfirmed: () async {
              await widget.store.deleteAllData();
              await widget.consent.withdrawAll();
              if (mounted) setState(() {});
            }),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: BrandAppBar(title: l10n.settingsTitle),
      body: SafeArea(child: body),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.heading, required this.children});
  final String heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              heading,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Brand.petrol,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.format,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String Function(double) format;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: 12,
          label: format(value),
          onChanged: onChanged,
        ),
        Text(
          '$label: ${format(value)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _DeleteAllCard extends StatelessWidget {
  const _DeleteAllCard({required this.onConfirmed});
  final Future<void> Function() onConfirmed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Brand.weiss,
        border: Border.all(color: Theme.of(context).colorScheme.error, width: 2),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
          title: Text(l10n.deleteAllData, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.error)),
          onTap: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                content: Text(l10n.deleteAllConfirm),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.noKeep)),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(l10n.yesDelete),
                  ),
                ],
              ),
            );
            if (confirmed == true) {
              await onConfirmed();
            }
          },
        ),
      ),
    );
  }
}
