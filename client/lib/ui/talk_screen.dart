import 'package:flutter/material.dart';

import '../controller/talk_controller.dart';
import '../l10n/app_localizations.dart';
import '../theme/brand.dart';
import '../theme/motion.dart';
import 'brand_app_bar.dart';
import 'app_scaffold.dart';
import 'waveform.dart';

/// Talk screen — calm conversation layout (approved mockup, 24.12.2026):
/// the brand wave sits BEHIND the centred conversation; a large Petrol mic is
/// fixed at the bottom; "Ich habe gehört" appears only when speech was
/// detected; every state also has a text label. No back button on Talk.
class TalkScreen extends StatefulWidget {
  const TalkScreen({required this.controller, required this.onResult, super.key});

  final TalkController controller;
  final void Function() onResult;

  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(vsync: this, duration: Motion.shake);
  TalkState _lastState = TalkState.idle;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant TalkScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final state = widget.controller.state;
    if (state == TalkState.error && _lastState != TalkState.error) {
      if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
        _shake.forward(from: 0);
      }
    }
    _lastState = state;
    setState(() {});
    if (state == TalkState.result) {
      widget.onResult();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    // Leaving the screen mid-utterance must release the microphone.
    widget.controller.cancelListening();
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    final waveformMode = switch (controller.state) {
      TalkState.listening => WaveformMode.listening,
      TalkState.processing || TalkState.result => WaveformMode.processing,
      TalkState.error => WaveformMode.idle,
      TalkState.idle => WaveformMode.idle,
    };

    // Offline centre text from the approved mockup replaces the idle hint.
    final statusText = switch (controller.state) {
      TalkState.idle => controller.isOffline ? l10n.offlineCenterHint : l10n.idleHint,
      TalkState.listening =>
          controller.micReady ? l10n.listening : l10n.waitingForMic,
      TalkState.processing || TalkState.result => l10n.processing,
      TalkState.error => l10n.errorState,
    };

    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            // Offline badge: distinct state, text + colour (Z-26).
            AnimatedSlide(
              duration: reduceMotion ? Duration.zero : Motion.state,
              curve: Motion.curve,
              offset: controller.isOffline ? const Offset(0, 0) : const Offset(0, -1.8),
              child: controller.isOffline
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: _Pill(
                        background: Brand.nachtblau,
                        child: Text(
                          l10n.offlineBadge,
                          style: const TextStyle(color: Brand.weiss, fontWeight: FontWeight.w700),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            // Error banner replaces the conversation area (distinct state).
            if (controller.state == TalkState.error)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: _ErrorBanner(label: l10n.errorState, onRetry: controller.reset),
              ),
            // Conversation area: the layout switches WHOLE per state — text
            // is never painted over the animated wave in listening/processing
            // (that was the overlap bug; demo handoff §4.2).
            Expanded(child: _conversation(context, controller, waveformMode, statusText, reduceMotion)),
            // Fixed bottom action zone: large central mic + quick phrases.
            _TalkButton(
              label: l10n.holdToTalk,
              stopLabel: l10n.stop,
              listening: controller.state == TalkState.listening,
              busy: controller.state == TalkState.processing || controller.state == TalkState.result,
              reduceMotion: reduceMotion,
              onStart: controller.state == TalkState.idle || controller.state == TalkState.error
                  ? controller.startListening
                  : null,
              onStop: controller.state == TalkState.listening ? controller.stopListening : null,
            ),
            const SizedBox(height: 12),
            const _QuickPhrasesRow(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: BrandAppBar(title: l10n.talkTitle),
      body: AppScaffold(child: SafeArea(child: body)),
    );
  }
}

  Widget _conversation(BuildContext context, TalkController controller,
      WaveformMode waveformMode, String statusText, bool reduceMotion) {
    final pillStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: controller.state == TalkState.error
              ? Theme.of(context).colorScheme.error
              : Brand.petrol,
          fontWeight: FontWeight.w700,
        );

    // Idle and error: centred stack — the flat line cannot collide with text.
    if (controller.state == TalkState.idle || controller.state == TalkState.error) {
      return Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: Waveform(
              mode: WaveformMode.idle,
              amplitudes: const [],
              reduceMotion: reduceMotion,
              color: Brand.ozean,
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 90),
              _Pill(child: Text(statusText, style: pillStyle)),
            ],
          ),
        ],
      );
    }

    // Listening: status pill ABOVE, the wave ALONE, transcript pill BELOW —
    // zero overlap (demo handoff §2.4).
    if (controller.state == TalkState.listening) {
      final heard = controller.heardText;
      return Column(
        children: [
          const SizedBox(height: 20),
          _Pill(child: Text(statusText, style: pillStyle)),
          const SizedBox(height: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 6),
              child: Waveform(
                mode: WaveformMode.listening,
                amplitudes: controller.amplitudes,
                reduceMotion: reduceMotion,
                color: Brand.ozean,
              ),
            ),
          ),
          const SizedBox(height: 16),
          heard != null
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _Pill(
                    child: Text(heard,
                        style: Theme.of(context).textTheme.bodyLarge),
                  ),
                )
              : const SizedBox(height: 40),
        ],
      );
    }

    // Processing/result: fixed-height wave container, gap, status pill below —
    // the breathing curve can never push content or collide (demo handoff §2.5).
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          height: 220,
          child: Center(
            child: Waveform(
              mode: WaveformMode.processing,
              amplitudes: controller.amplitudes,
              reduceMotion: reduceMotion,
              color: Brand.ozean,
            ),
          ),
        ),
        const SizedBox(height: 20),
        _Pill(child: Text(statusText, style: pillStyle)),
      ],
    );
  }

/// White pill that keeps text readable over the wave.
class _Pill extends StatelessWidget {
  const _Pill({required this.child, this.background = Brand.weiss});
  final Widget child;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Brand.tiefsee.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.label, required this.onRetry});
  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBEDEC),
        border: Border.all(color: Theme.of(context).colorScheme.error, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          TextButton(
            onPressed: onRetry,
            child: Text(
              AppLocalizations.of(context)!.retry,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickPhrasesRow extends StatelessWidget {
  const _QuickPhrasesRow();

  @override
  Widget build(BuildContext context) {
    // Z-14 fallback: saved phrases as one-tap chips.
    const fallback = ['Ja', 'Nein', 'Danke'];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final phrase in fallback) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: OutlinedButton(
              onPressed: () {},
              style: OutlinedButton.styleFrom(
                backgroundColor: Brand.eis,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              ),
              child: Text(phrase),
            ),
          ),
        ],
      ],
    );
  }
}

class _TalkButton extends StatefulWidget {
  const _TalkButton({
    required this.label,
    required this.stopLabel,
    required this.listening,
    required this.busy,
    required this.reduceMotion,
    required this.onStart,
    required this.onStop,
  });

  final String label;
  final String stopLabel;
  final bool listening;
  final bool busy;
  final bool reduceMotion;
  final Future<void> Function()? onStart;
  final VoidCallback? onStop;

  @override
  State<_TalkButton> createState() => _TalkButtonState();
}

class _TalkButtonState extends State<_TalkButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    // Large central mic (96 dp), Petrol with white icon. Press feedback scales
    // to 0.97 (120 ms); never delays Start/Stop (Z-20, Z-27).
    return Column(
      children: [
        const SizedBox(height: 8),
        // One node for screen readers: this label with the button's own tap.
        // The gesture area stays out — its idle tap does nothing and would win.
        MergeSemantics(child: GestureDetector(
          excludeFromSemantics: true,
          onLongPressStart: widget.onStart == null || widget.busy ? null : (_) => widget.onStart!(),
          onLongPressEnd: widget.onStop == null || widget.busy ? null : (_) => widget.onStop!(),
          onTapDown: widget.busy ? null : (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          // Quick tap on the label while listening stops the utterance
          // (the FilledButton only covers the mic circle itself).
          onTap: widget.busy || !widget.listening ? null : widget.onStop,
          child: AnimatedScale(
            scale: _pressed && !widget.reduceMotion ? 0.97 : 1.0,
            duration: widget.reduceMotion ? Duration.zero : Motion.quick,
            child: Semantics(
              button: true,
              label: widget.listening ? widget.stopLabel : widget.label,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 96,
                    height: 96,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: widget.listening
                            ? Theme.of(context).colorScheme.error
                            : Brand.petrol,
                        disabledBackgroundColor: widget.listening
                            ? Theme.of(context).colorScheme.error
                            : Brand.petrol.withValues(alpha: 0.45),
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: widget.busy
                          ? null
                          : (widget.listening ? widget.onStop : () async => widget.onStart?.call()),
                      child: Icon(
                        widget.listening ? Icons.stop : Icons.mic,
                        size: 40,
                        color: Brand.weiss,
                      ),
                    ),
                  ),
                  // The label is part of the touch target (Z-07): tapping the
                  // text starts/stops exactly like the mic itself.
                  if (!widget.busy)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: ExcludeSemantics(
                        child: Text(
                          widget.listening ? widget.stopLabel : widget.label,
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 15),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        )),
      ],
    );
  }
}
