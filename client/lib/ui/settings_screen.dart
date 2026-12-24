import 'package:flutter/material.dart';

import '../controller/consent_controller.dart';
import '../controller/locale_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/local_store.dart';
import 'brand_app_bar.dart';

/// Settings and privacy (Z-06, Z-09, Z-13, Z-27): output mode with the
/// mode-1 risk explainer, pause length, app language, reduce motion, text
/// size, synthetic-voice notice, withdraw consent, delete all data.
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
    return Scaffold(
      appBar: BrandAppBar(title: l10n.settingsTitle),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l10n.outputModeLabel, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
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
          const Divider(height: 32),
          Text(l10n.pauseLengthLabel, style: Theme.of(context).textTheme.titleLarge),
          Slider(
            value: _pauseSeconds,
            min: 0.8,
            max: 2.0,
            divisions: 12,
            label: _pauseSeconds.toStringAsFixed(1),
            onChanged: (value) async {
              setState(() => _pauseSeconds = value);
              await widget.store.setSetting('pause_seconds', value.toStringAsFixed(2));
            },
          ),
          const Divider(height: 32),
          Text(l10n.uiLanguageLabel, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'system', label: Text(l10n.languageSystem)),
              const ButtonSegment(value: 'de', label: Text('Deutsch')),
              const ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {widget.locale.language},
            onSelectionChanged: (selection) async {
              await widget.locale.setLanguage(selection.first);
              setState(() {});
            },
          ),
          SwitchListTile(
            title: Text(l10n.reduceMotionLabel),
            value: _reduceMotion,
            onChanged: (value) async {
              setState(() => _reduceMotion = value);
              await widget.store.setSetting('reduce_motion', value ? 'true' : 'false');
            },
          ),
          Text(l10n.textSizeLabel, style: Theme.of(context).textTheme.titleLarge),
          Slider(
            value: _textScale,
            min: 1.0,
            max: 2.0,
            divisions: 4,
            label: '${(_textScale * 100).round()}%',
            onChanged: (value) async {
              setState(() => _textScale = value);
              await widget.store.setSetting('text_scale', value.toStringAsFixed(2));
            },
          ),
          const Divider(height: 32),
          Text(l10n.privacySection, style: Theme.of(context).textTheme.titleLarge),
          SwitchListTile(
            title: Text(l10n.syntheticNoticeLabel),
            subtitle: Text(l10n.syntheticVoiceNotice),
            value: _notice,
            onChanged: (value) async {
              setState(() => _notice = value);
              await widget.store.setSetting('synthetic_notice', value ? 'true' : 'false');
            },
          ),
          // Withdraw consent (Art. 7(3)): as easy as granting.
          ListTile(
            leading: const Icon(Icons.gavel),
            title: Text(l10n.withdrawConsent),
            subtitle: Text(l10n.consentWithdrawn),
            onTap: () async {
              await widget.consent.withdrawAll();
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
            title: Text(l10n.deleteAllData),
            onTap: () => _confirmDeleteAll(context),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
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
      await widget.store.deleteAllData();
      await widget.consent.withdrawAll();
      if (mounted) setState(() {});
    }
  }
}
