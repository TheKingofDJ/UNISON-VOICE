import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/local_store.dart';
import 'brand_app_bar.dart';
import 'app_scaffold.dart';

/// Personal glossary and correction pairs (Z-02, Z-14): add, edit, delete.
/// Correction pairs carry a released flag — the app learns only from
/// released data (Z-25).
class GlossaryScreen extends StatefulWidget {
  const GlossaryScreen({required this.store, super.key});

  final LocalStore store;

  @override
  State<GlossaryScreen> createState() => _GlossaryScreenState();
}

class _GlossaryScreenState extends State<GlossaryScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  List<GlossaryEntry> _terms = [];
  List<Phrase> _phrases = [];
  List<CorrectionPair> _pairs = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _terms = await widget.store.glossary();
    _phrases = await widget.store.phrases();
    _pairs = await widget.store.correctionPairs();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: BrandAppBar(
        title: l10n.glossaryTitle,
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.glossaryTerms),
            Tab(text: l10n.glossaryPhrases),
            Tab(text: l10n.glossaryCorrections),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addEntry(context),
        tooltip: l10n.add,
        child: const Icon(Icons.add),
      ),
      body: AppScaffold(
        child: TabBarView(
          controller: _tabs,
          children: [
            _buildTerms(context),
            _buildPhrases(context),
            _buildCorrections(context),
          ],
        ),
      ),
    );
  }

  Widget _buildTerms(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_terms.isEmpty) return Center(child: Text(l10n.emptyGlossary));
    return ListView.builder(
      itemCount: _terms.length,
      itemBuilder: (context, index) {
        final entry = _terms[index];
        return ListTile(
          title: Text(entry.term),
          subtitle: entry.note == null ? null : Text(entry.note!),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.delete,
            onPressed: () async {
              await widget.store.deleteGlossary(entry.id);
              await _reload();
            },
          ),
        );
      },
    );
  }

  Widget _buildPhrases(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_phrases.isEmpty) return Center(child: Text(l10n.emptyGlossary));
    return ListView.builder(
      itemCount: _phrases.length,
      itemBuilder: (context, index) {
        final phrase = _phrases[index];
        return ListTile(
          title: Text(phrase.text),
          leading: phrase.favourite ? const Icon(Icons.star) : null,
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.delete,
            onPressed: () async {
              await widget.store.deletePhrase(phrase.id);
              await _reload();
            },
          ),
        );
      },
    );
  }

  Widget _buildCorrections(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (_pairs.isEmpty) return Center(child: Text(l10n.emptyGlossary));
    return ListView.builder(
      itemCount: _pairs.length,
      itemBuilder: (context, index) {
        final pair = _pairs[index];
        return ListTile(
          title: Text(pair.intended),
          subtitle: Text(pair.raw),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: pair.released,
                onChanged: (value) async {
                  await widget.store.setCorrectionPairReleased(pair.id, value ?? false);
                  await _reload();
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: l10n.delete,
                onPressed: () async {
                  await widget.store.deleteCorrectionPair(pair.id);
                  await _reload();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addEntry(BuildContext context) async {
    switch (_tabs.index) {
      case 0:
        await _promptTerm(context);
      case 1:
        await _promptPhrase(context);
      case 2:
        await _promptCorrection(context);
    }
  }

  Future<void> _promptTerm(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final term = TextEditingController();
    final note = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _EditDialog(
        title: l10n.add,
        fields: [
          _Field(controller: term, label: l10n.termLabel),
          _Field(controller: note, label: l10n.noteLabel),
        ],
      ),
    );
    if (saved == true && term.text.trim().isNotEmpty) {
      await widget.store.addGlossary(term.text.trim(), note.text.trim().isEmpty ? null : note.text.trim());
      await _reload();
    }
  }

  Future<void> _promptPhrase(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final phrase = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _EditDialog(
        title: l10n.add,
        fields: [_Field(controller: phrase, label: l10n.phraseLabel)],
      ),
    );
    if (saved == true && phrase.text.trim().isNotEmpty) {
      await widget.store.addPhrase(phrase.text.trim());
      await _reload();
    }
  }

  Future<void> _promptCorrection(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final raw = TextEditingController();
    final intended = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _EditDialog(
        title: l10n.add,
        fields: [
          _Field(controller: raw, label: l10n.rawLabel),
          _Field(controller: intended, label: l10n.intendedLabel),
        ],
      ),
    );
    if (saved == true && raw.text.trim().isNotEmpty && intended.text.trim().isNotEmpty) {
      await widget.store.addCorrectionPair(raw.text.trim(), intended.text.trim());
      await _reload();
    }
  }
}

class _Field {
  const _Field({required this.controller, required this.label});
  final TextEditingController controller;
  final String label;
}

class _EditDialog extends StatelessWidget {
  const _EditDialog({required this.title, required this.fields});
  final String title;
  final List<_Field> fields;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final field in fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(controller: field.controller, decoration: InputDecoration(labelText: field.label)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.save)),
      ],
    );
  }
}
