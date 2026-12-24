import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/speech_translation_service.dart';
import '../theme/motion.dart';
import 'brand_app_bar.dart';

/// Output modes (Z-06):
/// 1. Direct — plays at once, always-visible Stop (Z-20).
/// 2. Review (default) — no audio before the user taps Speak.
/// 3. Display only — large text, no sound.
/// Motion: normalized sentence first (hero), candidates stagger in (40 ms),
/// confidence bar fills (300 ms). Reduce-motion: everything at once.
/// The pre-fetched WAV is held silently in RAM; Cancel discards it unplayed.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    required this.result,
    required this.mode,
    required this.onSpeak,
    required this.onCancel,
    required this.onBack,
    super.key,
  });

  final TranscriptResult result;
  final OutputMode mode;
  final Future<void> Function(String text, Uint8List? prefetchedWav) onSpeak;
  final VoidCallback onCancel;
  final VoidCallback onBack;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

enum OutputMode { direct, review, displayOnly }

class _ResultScreenState extends State<ResultScreen> {
  bool _speaking = false;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    // Mode 1 plays immediately after the utterance ends (Z-06/Z-20).
    if (widget.mode == OutputMode.direct) {
      Future<void>.microtask(() => _speak(0));
    }
  }

  Future<void> _speak(int candidateIndex) async {
    final text = widget.mode == OutputMode.direct
        ? widget.result.normalized
        : (candidateIndex == 0 ? widget.result.normalized : widget.result.candidates[candidateIndex]);
    setState(() => _speaking = true);
    await widget.onSpeak(text, widget.result.prefetchedWav);
    if (mounted) setState(() => _speaking = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final result = widget.result;
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? _reduceMotion;

    return Scaffold(
      appBar: BrandAppBar(
        title: l10n.resultTitle,
        actions: [BackButton(onPressed: widget.onBack)],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.rawTranscriptLabel, style: Theme.of(context).textTheme.bodySmall),
                  Text(result.raw, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 16),
                  Text(l10n.normalizedLabel, style: Theme.of(context).textTheme.bodySmall),
                  // Mode 3: large display text. Hero: appears first.
                  Text(
                    result.normalized,
                    style: widget.mode == OutputMode.displayOnly
                        ? Theme.of(context).textTheme.displayMedium
                        : Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text('${l10n.confidenceLabel}: ',
                          style: Theme.of(context).textTheme.bodySmall),
                      Expanded(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: result.confidence),
                          duration: _reduceMotion ? Duration.zero : Motion.page,
                          curve: Motion.curve,
                          builder: (context, value, _) => LinearProgressIndicator(
                            value: value,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l10n.candidatesLabel, style: Theme.of(context).textTheme.bodySmall),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: result.candidates.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final selected = index == 0;
                  return _StaggerIn(
                    delay: _reduceMotion ? Duration.zero : Motion.staggerStep * index,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: selected
                            ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
                            : null,
                      ),
                      onPressed: widget.mode == OutputMode.displayOnly ? null : () => _speak(index),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(result.candidates[index]),
                      ),
                    ),
                  );
                },
              ),
            ),
            // Mode 3 shows text only — no audio actions.
            if (widget.mode != OutputMode.displayOnly)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.play_arrow, size: 32),
                        label: Text(
                          _speaking ? l10n.stop : l10n.speak,
                          style: const TextStyle(fontSize: 18),
                        ),
                        onPressed: _speaking
                            ? widget.onCancel // Stop while speaking (Z-20)
                            : () => _speak(0),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        child: Text(l10n.cancel, style: const TextStyle(fontSize: 18)),
                        onPressed: widget.onCancel,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Staggered entrance: fade + 12 px rise, 220 ms, easeOutCubic.
class _StaggerIn extends StatefulWidget {
  const _StaggerIn({required this.delay, required this.child});
  final Duration delay;
  final Widget child;

  @override
  State<_StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<_StaggerIn> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _visible ? 1 : 0),
      duration: Motion.state,
      curve: Motion.curve,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 12 * (1 - value)), child: child),
      ),
      child: widget.child,
    );
  }
}
