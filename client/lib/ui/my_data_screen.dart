import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/training_sample.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';

/// "Meine Daten": list, delete one/all, text-only export. With no stored
/// samples it explains that nothing is saved without consent.
class MyDataScreen extends StatefulWidget {
  const MyDataScreen({required this.profileStore, required this.pseudonym, super.key});

  final PersonalProfileStore profileStore;
  final String pseudonym;

  @override
  State<MyDataScreen> createState() => _MyDataScreenState();
}

class _MyDataScreenState extends State<MyDataScreen> {
  List<TrainingSample>? _samples;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final samples = await widget.profileStore.samples();
    if (mounted) setState(() => _samples = samples);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final samples = _samples;
    return Scaffold(
      appBar: BrandAppBar(title: l10n.myDataTitle),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  color: Brand.eis,
                  padding: const EdgeInsets.all(12),
                  child: Text(l10n.myDataExportNote,
                      style: Theme.of(context).textTheme.bodySmall),
                ),
                Expanded(
                  child: samples == null
                      ? const Center(child: CircularProgressIndicator())
                      : samples.isEmpty
                          ? Center(child: Text(l10n.myDataEmpty,
                              style: Theme.of(context).textTheme.bodyLarge))
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: samples.length,
                              itemBuilder: (context, index) {
                                final sample = samples[index];
                                return Card(
                                  child: ListTile(
                                    title: Text(sample.correction,
                                        style: Theme.of(context).textTheme.labelLarge),
                                    subtitle: Text(
                                      '${sample.transcript} · ${sample.capturedAt.toLocal()}'.split('.')[0],
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      tooltip: l10n.myDataDeleteOne,
                                      onPressed: () async {
                                        await widget.profileStore.deleteSample(sample.id);
                                        await _reload();
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: samples == null || samples.isEmpty
                              ? null
                              : () async {
                                  final bytes = await widget.profileStore
                                      .exportAll(widget.pseudonym);
                                  if (mounted && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(
                                          '${String.fromCharCodes(bytes).length} Zeichen exportiert (Text)')),
                                    );
                                  }
                                },
                          child: Text(l10n.myDataExport),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(context).colorScheme.error,
                          ),
                          onPressed: samples == null || samples.isEmpty
                              ? null
                              : () async {
                                  await widget.profileStore
                                      .deleteAllForUser(widget.pseudonym);
                                  await _reload();
                                },
                          child: Text(l10n.myDataDeleteAll),
                        ),
                      ),
                    ],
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
