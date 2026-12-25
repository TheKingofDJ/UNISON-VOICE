import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/local_store.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';

/// Legal documents (Impressum, Datenschutz, Nutzungsbedingungen) in plain
/// German, bundled offline, with the mandatory ENTWURF watermark. Opening a
/// document records the accepted version in the store (Phase 3 design §4).
class LegalScreen extends StatefulWidget {
  const LegalScreen({
    required this.title,
    required this.bodyText,
    required this.version,
    required this.store,
    super.key,
  });

  final String title;
  final String bodyText;
  final String version;
  final LocalStore store;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  @override
  void initState() {
    super.initState();
    _recordAcceptance();
  }

  Future<void> _recordAcceptance() async {
    final key = 'accepted_${widget.version}';
    if (await widget.store.setting(key) == 'true') return;
    await widget.store.setSetting(key, 'true');
    await widget.store.setSetting('accepted_terms_version', widget.version);
    await widget.store.setSetting(
      'accepted_terms_at',
      DateTime.now().toIso8601String(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: BrandAppBar(title: widget.title),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  color: const Color(0xFFFBEDEC),
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.warning_amber_outlined,
                          size: 18, color: Brand.nachtblau),
                      const SizedBox(width: 8),
                      Text(
                        l10n.draftWatermark,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      widget.bodyText,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Version ${widget.version}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
