import 'dart:math';

import 'package:flutter/material.dart';

import '../controller/talk_controller.dart';
import '../l10n/app_localizations.dart';
import '../theme/brand.dart';
import '../theme/motion.dart';
import 'brand_app_bar.dart';
import 'waveform.dart';

/// Talk screen: hold-to-talk, live waveform (signature motion), processing,
/// error and offline states, quick phrases fallback (Z-14).
/// Motion per the approved plan: token-based, calm, nothing delays actions.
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
  bool _pressed = false;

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
      // Error shake runs only when motion is allowed.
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

    final body = Column(
      children: [
        // Offline badge slides down (220 ms; instant with reduce-motion).
        AnimatedSlide(
          duration: reduceMotion ? Duration.zero : Motion.state,
          curve: Motion.curve,
          offset: controller.isOffline ? const Offset(0, 0) : const Offset(0, -1.6),
          child: controller.isOffline ? _OfflineBadge(label: l10n.offlineBadge) : const SizedBox.shrink(),
        ),
        Expanded(
          child: Center(
            child: AnimatedSwitcher(
              duration: reduceMotion ? Duration.zero : Motion.state,
              child: switch (controller.state) {
                TalkState.error => _ErrorPanel(key: const ValueKey('error'), label: l10n.errorState, onRetry: controller.reset),
                _ => _WaveformPanel(
                    key: ValueKey(controller.state),
                    waveform: Waveform(
                      mode: waveformMode,
                      amplitudes: controller.amplitudes,
                      reduceMotion: reduceMotion,
                    ),
                    label: switch (controller.state) {
                      TalkState.listening => l10n.listening,
                      TalkState.processing || TalkState.result => l10n.processing,
                      _ => '',
                    },
                  ),
              },
            ),
          ),
        ),
        const _QuickPhrasesRow(),
        const SizedBox(height: 12),
        // Error shake wraps the button area; the button itself stays usable.
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            final t = Curves.easeInOut.transform(_shake.value);
            final dx = _shake.isAnimating ? 10 * (1 - t) * sin(t * 2 * pi * 2) : 0.0;
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: _TalkButton(
            label: l10n.holdToTalk,
            listening: controller.state == TalkState.listening,
            busy: controller.state == TalkState.processing || controller.state == TalkState.result,
            reduceMotion: reduceMotion,
            onStart: controller.state == TalkState.idle ? controller.startListening : null,
            onStop: controller.state == TalkState.listening ? controller.stopListening : null,
          ),
        ),
        const SizedBox(height: 24),
      ],
    );

    return Scaffold(
      appBar: BrandAppBar(title: l10n.talkTitle),
      body: SafeArea(child: body),
    );
  }
}

class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Brand.nachtblau,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Text(label, style: const TextStyle(color: Brand.weiss)),
    );
  }
}

class _WaveformPanel extends StatelessWidget {
  const _WaveformPanel({required this.waveform, required this.label, super.key});
  final Waveform waveform;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        waveform,
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: Motion.quick,
          child: Text(
            label,
            key: ValueKey(label),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.label, required this.onRetry, super.key});
  final String label;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.error_outline, size: 48, color: Theme.of(context).colorScheme.error),
        const SizedBox(height: 12),
        Text(label, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: onRetry, child: Text(l10n.cancel)),
      ],
    );
  }
}

class _QuickPhrasesRow extends StatelessWidget {
  const _QuickPhrasesRow();

  @override
  Widget build(BuildContext context) {
    // Z-14 fallback: saved phrases as one-tap chips.
    const fallback = ['Ja', 'Nein', 'Danke'];
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: fallback.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) => OutlinedButton(
          onPressed: () {},
          child: Text(fallback[index]),
        ),
      ),
    );
  }
}

class _TalkButton extends StatefulWidget {
  const _TalkButton({
    required this.label,
    required this.listening,
    required this.busy,
    required this.reduceMotion,
    required this.onStart,
    required this.onStop,
  });

  final String label;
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
    // Hold-to-talk: press-and-hold or tap-to-start/tap-to-stop (Z-27).
    // Press feedback scales to 0.97 (120 ms); never delays any action.
    final color = widget.listening ? Theme.of(context).colorScheme.error : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: GestureDetector(
        onLongPressStart: widget.onStart == null || widget.busy ? null : (_) => widget.onStart!(),
        onLongPressEnd: widget.onStop == null || widget.busy ? null : (_) => widget.onStop!(),
        onTapDown: widget.busy ? null : (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed && !widget.reduceMotion ? 0.97 : 1.0,
          duration: widget.reduceMotion ? Duration.zero : Motion.quick,
          child: AnimatedContainer(
            duration: widget.reduceMotion ? Duration.zero : Motion.state,
            decoration: BoxDecoration(
              color: widget.listening
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
              borderRadius: BorderRadius.circular(32),
            ),
            child: SizedBox(
              width: double.infinity,
              height: 96,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  disabledBackgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                ),
                icon: Icon(widget.listening ? Icons.stop : Icons.mic, size: 36),
                label: Text(
                  widget.listening ? AppLocalizations.of(context)!.stop : widget.label,
                  style: const TextStyle(fontSize: 20),
                ),
                onPressed: widget.busy ? null : (widget.listening ? widget.onStop : () async => widget.onStart?.call()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
