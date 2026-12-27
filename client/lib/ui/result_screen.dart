import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../controller/output_mode.dart';
import '../services/wav_player.dart';
import '../l10n/app_localizations.dart';
import '../services/speech_translation_service.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import '../theme/motion.dart';
import 'brand_app_bar.dart';
import 'app_scaffold.dart';

/// Result screen (approved mockup, 24.12.2026): raw transcript small, the
/// normalized suggestion as hero, a confidence bar, up to three alternative
/// rows with radio dots, Speak (Petrol) + Cancel. Modes 1/2/3 per Z-06:
/// mode 2 shows no audio before Speak; mode 1 plays at once with Stop;
/// mode 3 is text only. Motion: hero first, alternatives stagger, reduce-motion
/// shows everything at once.
class ResultScreen extends StatefulWidget {
  const ResultScreen({
    required this.result,
    required this.mode,
    required this.onSpeak,
    required this.onCancel,
    required this.onBack,
    required this.player,
    this.onStopPlatformVoice,
    super.key,
  });

  final TranscriptResult result;
  final OutputMode mode;
  /// Returns the WAV bytes to play, or null when the platform voice spoke
  /// directly (no bytes come back).
  final Future<Uint8List?> Function(String text) onSpeak;

  /// Plays the returned WAV bytes; Stop/Cancel stop it (Z-20).
  final WavPlayer player;

  /// Stops the platform voice (flutter_tts) — it plays without returning
  /// bytes, so the WavPlayer cannot stop it.
  final Future<void> Function()? onStopPlatformVoice;
  final VoidCallback onCancel;
  final VoidCallback onBack;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _speaking = false;
  bool _reduceMotion = false;
  int _selectedCandidate = 0;

  @override
  void initState() {
    super.initState();
    // Mode 1 plays immediately after the utterance ends (Z-06/Z-20).
    if (widget.mode == OutputMode.direct) {
      Future<void>.microtask(() => _speak(0));
    }
  }

  Future<void> _speak(int candidateIndex) async {
    final result = widget.result;
    final text = candidateIndex == 0 ? result.normalized : result.candidates[candidateIndex];
    setState(() => _speaking = true);
    try {
      final wav = await widget.onSpeak(text);
      if (wav != null) await widget.player.playWav(wav);
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final result = widget.result;
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? _reduceMotion;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.rawTranscriptLabel, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Brand.petrol)),
        Text(result.raw, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 16),
        Text(l10n.normalizedLabel, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Brand.petrol)),
        // Mode 3: large display text. Hero appears first.
        Text(
          result.normalized,
          style: widget.mode == OutputMode.displayOnly
              ? Theme.of(context).textTheme.displayMedium
              : Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: result.confidence),
                duration: _reduceMotion ? Duration.zero : Motion.page,
                curve: Motion.curve,
                builder: (context, value, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: value, minHeight: 8),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${l10n.confidenceValue} ${(result.confidence * 100).round()} %',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(l10n.candidatesLabel, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Brand.petrol)),
        const SizedBox(height: 8),
        for (var index = 0; index < result.candidates.length; index++)
          _StaggerIn(
            delay: _reduceMotion ? Duration.zero : Motion.staggerStep * index,
            child: _CandidateRow(
              text: result.candidates[index],
              selected: index == _selectedCandidate,
              enabled: widget.mode != OutputMode.displayOnly,
              onTap: () => setState(() => _selectedCandidate = index),
            ),
          ),
        // Mode 3 shows text only — no audio actions.
        if (widget.mode != OutputMode.displayOnly)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    icon: Icon(_speaking ? Icons.stop : Icons.play_arrow, size: 28),
                    label: Text(
                      _speaking ? l10n.stop : l10n.speak,
                      style: const TextStyle(fontSize: 17),
                    ),
                    onPressed: _speaking
                        ? () {
                            widget.player.stop(); // stop the WAV at once
                            widget.onStopPlatformVoice?.call(); // and the voice
                            widget.onCancel(); // Stop while speaking (Z-20)
                          }
                        : () => _speak(_selectedCandidate),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Brand.nachtblau,
                      side: const BorderSide(color: Brand.nachtblau, width: 2),
                    ),
                    child: Text(l10n.cancel, style: const TextStyle(fontSize: 17)),
                    onPressed: () {
                      widget.player.stop(); // Cancel stops playback too
                      widget.onStopPlatformVoice?.call();
                      widget.onCancel();
                    },
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return Scaffold(
      appBar: BrandAppBar(title: l10n.resultTitle),
      body: AppScaffold(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({
    required this.text,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Brand.eis,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? Brand.petrol : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Brand.petrol, width: 2.5),
                    color: selected ? Brand.petrol : Colors.transparent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
              ],
            ),
          ),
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
        opacity: value.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, 12 * (1 - value)), child: child),
      ),
      child: widget.child,
    );
  }
}
