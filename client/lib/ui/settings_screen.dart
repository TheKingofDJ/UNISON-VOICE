import 'package:flutter/material.dart';

import '../app_settings.dart';
import '../controller/consent_controller.dart';
import '../controller/output_mode.dart';
import '../controller/locale_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../services/local_store.dart';
import '../services/training_sample.dart';
import '../services/device_identity.dart';
import 'login_screen.dart';
import 'my_data_screen.dart';
import 'legal_screen.dart';
import '../legal/legal_texts.dart' as legal;
import '../theme/brand.dart';
import 'brand_app_bar.dart';
import 'app_scaffold.dart';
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
    required this.authService,
    required this.profileStore,
    required this.pseudonym,
    this.onAccountChanged,
    this.onLogout,
    this.onAccountDeleted,
    this.onDataWiped,
    this.wipeTrainingFiles,
    this.wipeProfileFiles,
    super.key,
  });

  final LocalStore store;
  final PersonalProfileStore profileStore;
  final String pseudonym;
  final ConsentController consent;
  final LocaleController locale;
  final AuthService authService;

  /// Called after a login/logout so the shell can re-sync consent state.
  final VoidCallback? onAccountChanged;

  /// Called after a logout: guest choices must never be queued for the
  /// previous account (its unsent withdrawals stay).
  final VoidCallback? onLogout;

  /// Called after the server confirmed an account deletion: that account's
  /// consent queue and the last-account memory go with it.
  final Future<void> Function(String username)? onAccountDeleted;

  /// Called after a full local wipe so the shell can rebuild its stores.
  final VoidCallback? onDataWiped;

  /// Deletes the training DB files and audio on disk — key-independent, so
  /// it also removes a legacy-keyed database while the session runs on the
  /// memory store.
  final Future<void> Function()? wipeTrainingFiles;

  /// Closes the profile store and deletes its database file. Account
  /// deletion only: it also drops the DB key, and a new key could never open
  /// the old file.
  final Future<void> Function()? wipeProfileFiles;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  OutputMode _outputMode = OutputMode.review;
  double _pauseSeconds = 1.2;
  double _textScale = 1.0;
  bool _reduceMotion = false;
  bool _notice = false;
  String? _accountName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _outputMode = outputModeFromName(await widget.store.setting(keyOutputMode));
    _pauseSeconds = double.tryParse(await widget.store.setting(keyPauseSeconds) ?? '') ?? defaultPauseSeconds;
    _textScale = double.tryParse(await widget.store.setting(keyTextScale) ?? '') ?? 1.0;
    _reduceMotion = (await widget.store.setting(keyReduceMotion)) == 'true';
    _notice = (await widget.store.setting('synthetic_notice')) == 'true';
    _accountName = await widget.authService.me();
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
                SegmentedButton<OutputMode>(
                  segments: [
                    ButtonSegment(value: OutputMode.direct, label: Text(l10n.modeDirect)),
                    ButtonSegment(value: OutputMode.review, label: Text(l10n.modeReview)),
                    ButtonSegment(value: OutputMode.displayOnly, label: Text(l10n.modeDisplay)),
                  ],
                  selected: {_outputMode},
                  onSelectionChanged: (selection) async {
                    setState(() => _outputMode = selection.first);
                    await widget.store.setSetting(keyOutputMode, selection.first.name);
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
                    await widget.store.setSetting(keyPauseSeconds, value.toStringAsFixed(2));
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
                    await widget.store.setSetting(keyTextScale, value.toStringAsFixed(2));
                  },
                ),
                Row(
                  children: [
                    Expanded(child: Text(l10n.reduceMotionLabel, style: Theme.of(context).textTheme.labelLarge)),
                    BrandSwitch(
                      value: _reduceMotion,
                      onChanged: (value) async {
                        setState(() => _reduceMotion = value);
                        await widget.store.setSetting(keyReduceMotion, value ? 'true' : 'false');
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
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => MyDataScreen(
                      profileStore: widget.profileStore,
                      pseudonym: widget.pseudonym,
                    ),
                  )),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Group(
              heading: l10n.accountSection,
              children: [
                if (_accountName != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(_accountName!,
                            style: Theme.of(context).textTheme.labelLarge),
                      ),
                      TextButton(
                        onPressed: () async {
                          await widget.authService.logout();
                          widget.onLogout?.call();
                          if (mounted) setState(() => _accountName = null);
                        },
                        child: Text(l10n.logout),
                      ),
                    ],
                  )
                else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline, color: Brand.petrol),
                    title: Text(l10n.login, style: Theme.of(context).textTheme.labelLarge),
                    trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => LoginScreen(authService: widget.authService),
                      ));
                      if (mounted) setState(() {});
                      widget.onAccountChanged?.call();
                    },
                  ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline,
                      color: Theme.of(context).colorScheme.error),
                  title: Text(l10n.deleteAccount,
                      style: Theme.of(context).textTheme.labelLarge),
                  onTap: () => _deleteAccount(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _Group(
              heading: l10n.legalSection,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.impressum, style: Theme.of(context).textTheme.labelLarge),
                  trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                  onTap: () => _openLegal(context, l10n.impressum, legal.impressumText, 'impressum_v0.1-draft'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.privacyPolicy, style: Theme.of(context).textTheme.labelLarge),
                  trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                  onTap: () => _openLegal(context, l10n.privacyPolicy, legal.privacyText, 'privacy_v0.1-draft'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.terms, style: Theme.of(context).textTheme.labelLarge),
                  trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                  onTap: () => _openLegal(context, l10n.terms, legal.termsText, legal.legalVersion),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.consents, style: Theme.of(context).textTheme.labelLarge),
                  trailing: const Icon(Icons.chevron_right, color: Brand.petrol),
                  onTap: () {},
                ),
              ],
            ),
            const SizedBox(height: 16),
            _DeleteAllCard(onConfirmed: () async {
              await widget.profileStore.deleteAll(); // all pseudonyms + audio
              await widget.wipeTrainingFiles?.call(); // legacy DB files too
              await widget.store.deleteAllData();
              await widget.consent.withdrawAll();
              widget.onDataWiped?.call();
              if (mounted) setState(() {});
            }),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: BrandAppBar(title: l10n.settingsTitle),
      body: AppScaffold(child: SafeArea(child: body)),
    );
  }

  void _openLegal(BuildContext context, String title, String body, String version) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LegalScreen(
        title: title,
        bodyText: body,
        version: version,
        store: widget.store,
      ),
    ));
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    if (_accountName == null) return;
    final password = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.deleteAccountConfirm),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            obscureText: true,
            decoration: InputDecoration(labelText: l10n.passwordLabel),
          ),
        ]),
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
    if (confirmed != true) return;
    // Server deletion FIRST: on wrong password or offline, keep everything
    // and show why (security-review fix). Local wipe only after confirmation.
    final error = await widget.authService.deleteAccount(_accountName!, password.text);
    if (error != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error == 'offline' ? l10n.authErrorOffline : l10n.authErrorGeneric),
      ));
      return;
    }
    // Server confirmed: wipe everything local — training store (files
    // included), profile store, stored DB key, consents. The DB files go
    // BEFORE the key: a new key on the old files would never open them.
    await widget.profileStore.deleteAll();
    await widget.wipeTrainingFiles?.call(); // legacy DB files too
    await widget.consent.withdrawAll(); // still needs the open store
    await widget.store.deleteAllData();
    await widget.onAccountDeleted?.call(_accountName!); // queue + last_account
    await widget.wipeProfileFiles?.call();
    final keyStore = SecureKeyValueStore();
    await keyStore.delete(keyProfileDbKey);
    await keyStore.delete('account_session_token');
    if (mounted) setState(() => _accountName = null);
    widget.onDataWiped?.call(); // fresh key, fresh files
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
