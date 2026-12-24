import 'dart:math';

import 'package:flutter/material.dart';

import '../controller/talk_controller.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import 'brand_app_bar.dart';

/// Talk screen: hold-to-talk, live waveform, processing, error and offline
/// states, quick phrases fallback (Z-14). Motion explains state; nothing
/// delays Speak/Stop/Cancel; reduce-motion swaps the waveform pulse for a
/// static bar.
class TalkScreen extends StatefulWidget {
  const TalkScreen({required this.controller, required this.onResult, super.key});

  final TalkController controller;
  final void Function() onResult;

  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen> {
  bool _reduceMotion = false;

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
    setState(() {});
    if (widget.controller.state == TalkState.result) {
      widget.onResult();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = widget.controller;
    // Honour the system reduce-motion setting.
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? _reduceMotion;

    return Scaffold(
      appBar: BrandAppBar(title: l10n.talkTitle),
      body: SafeArea(
        child: Column(
          children: [
            if (controller.isOffline)
              _OfflineBadge(label: l10n.offlineBadge),
            Expanded(
              child: Center(
                child: switch (controller.state) {
                  TalkState.idle || TalkState.listening => _WaveformPanel(
                      amplitudes: controller.amplitudes,
                      listening: controller.state == TalkState.listening,
                      listeningLabel: l10n.listening,
                      reduceMotion: _reduceMotion,
                    ),
                  TalkState.processing => _ProcessingPanel(label: l10n.processing),
                  TalkState.error => _ErrorPanel(label: l10n.errorState, onRetry: controller.reset),
                  TalkState.result => _ProcessingPanel(label: l10n.processing),
                },
              ),
            ),
            _QuickPhrasesRow(),
            const SizedBox(height: 12),
            _TalkButton(
              label: l10n.holdToTalk,
              listening: controller.state == TalkState.listening,
              busy: controller.state == TalkState.processing,
              onStart: controller.state == TalkState.idle ? controller.startListening : null,
              onStop: controller.state == TalkState.listening ? controller.stopListening : null,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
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
  const _WaveformPanel({
    required this.amplitudes,
    required this.listening,
    required this.listeningLabel,
    required this.reduceMotion,
  });

  final List<double> amplitudes;
  final bool listening;
  final String listeningLabel;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 280,
          height: 120,
          child: CustomPaint(
            painter: _WaveformPainter(
              amplitudes: amplitudes,
              color: Theme.of(context).colorScheme.primary,
              animate: listening && !reduceMotion,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          listening ? listeningLabel : '',
          style: Theme.of(context).textTheme.bodyLarge,
          semanticsLabel: listening ? listeningLabel : null,
        ),
      ],
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({required this.amplitudes, required this.color, required this.animate});
  final List<double> amplitudes;
  final Color color;
  final bool animate;

  @override
  void paint(Canvas canvas, Size size) {
    if (amplitudes.isEmpty) {
      // Idle: flat brand baseline, clearly visible.
      final paint = Paint()
        ..color = color.withValues(alpha: 0.7)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), paint);
      return;
    }
    final barCount = amplitudes.length.clamp(8, 32);
    final barWidth = size.width / (barCount * 1.6);
    final paint = Paint()..color = color;
    for (var i = 0; i < barCount; i++) {
      final amplitude = amplitudes[i % amplitudes.length];
      final barHeight = max(6.0, amplitude * size.height * 0.8);
      final x = i * barWidth * 1.6 + barWidth / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x, size.height / 2),
          width: barWidth,
          height: barHeight,
        ),
        const Radius.circular(6),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.amplitudes.length != amplitudes.length || oldDelegate.animate != animate;
}

class _ProcessingPanel extends StatelessWidget {
  const _ProcessingPanel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(label, style: Theme.of(context).textTheme.bodyLarge),
      ],
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.label, required this.onRetry});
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
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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

class _TalkButton extends StatelessWidget {
  const _TalkButton({
    required this.label,
    required this.listening,
    required this.busy,
    required this.onStart,
    required this.onStop,
  });

  final String label;
  final bool listening;
  final bool busy;
  final Future<void> Function()? onStart;
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) {
    // Hold-to-talk: press-and-hold or tap-to-start/tap-to-stop (Z-27).
    // Both paths are explicit buttons — no gesture-only actions.
    // While processing the button is disabled so no state is ambiguous.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: GestureDetector(
        onLongPressStart: onStart == null || busy ? null : (_) => onStart!(),
        onLongPressEnd: onStop == null || busy ? null : (_) => onStop!(),
        child: SizedBox(
          width: double.infinity,
          height: 96,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: listening ? Theme.of(context).colorScheme.error : null,
              disabledBackgroundColor:
                  listening ? Theme.of(context).colorScheme.error : null,
            ),
            icon: Icon(listening ? Icons.stop : Icons.mic, size: 36),
            label: Text(
              listening ? AppLocalizations.of(context)!.stop : label,
              style: const TextStyle(fontSize: 20),
            ),
            onPressed: busy ? null : (listening ? onStop : () async => onStart?.call()),
          ),
        ),
      ),
    );
  }
}
