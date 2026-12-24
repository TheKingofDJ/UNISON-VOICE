import 'dart:math';

import 'package:flutter/material.dart';

/// The brand waveform — the one signature motion. Driven by live mic level
/// while listening; a slow breathing line while processing; a steady pulse
/// while speaking. Reduce-motion: positional updates without easing, or a
/// static line.
enum WaveformMode { idle, listening, processing, speaking }

class Waveform extends StatefulWidget {
  const Waveform({
    required this.mode,
    required this.amplitudes,
    required this.reduceMotion,
    super.key,
    this.color,
    this.width = 280,
    this.height = 120,
  });

  final WaveformMode mode;
  final List<double> amplitudes;
  final bool reduceMotion;
  final Color? color;
  final double width;
  final double height;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    _syncBreath();
  }

  @override
  void didUpdateWidget(covariant Waveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncBreath();
  }

  void _syncBreath() {
    // The breathing loop runs only for processing/speaking and only when
    // motion is allowed; it never blocks interaction.
    final shouldRun = !widget.reduceMotion &&
        (widget.mode == WaveformMode.processing || widget.mode == WaveformMode.speaking);
    if (shouldRun && !_breath.isAnimating) {
      _breath.repeat();
    } else if (!shouldRun && _breath.isAnimating) {
      _breath.stop();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _breath,
        builder: (context, _) => CustomPaint(
          painter: _WaveformPainter(
            mode: widget.mode,
            amplitudes: widget.amplitudes,
            color: widget.color ?? Theme.of(context).colorScheme.primary,
            breath: _breath.value,
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.mode,
    required this.amplitudes,
    required this.color,
    required this.breath,
  });

  final WaveformMode mode;
  final List<double> amplitudes;
  final Color color;
  final double breath;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (mode) {
      case WaveformMode.idle:
        _drawLine(canvas, size, color.withValues(alpha: 0.7), 4);
      case WaveformMode.listening:
        _drawBars(canvas, size, paint, amplitudes);
      case WaveformMode.processing:
      case WaveformMode.speaking:
        // Breathing single line: the waveform carries through processing.
        final amplitude = 0.12 + 0.10 * sin(breath * 2 * pi);
        _drawBars(canvas, size, paint, [amplitude, amplitude * 0.6, amplitude, amplitude * 0.6, amplitude]);
    }
  }

  void _drawLine(Canvas canvas, Size size, Color color, double strokeWidth) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), paint);
  }

  void _drawBars(Canvas canvas, Size size, Paint paint, List<double> amplitudes) {
    if (amplitudes.isEmpty) {
      _drawLine(canvas, size, color.withValues(alpha: 0.7), 4);
      return;
    }
    final barCount = amplitudes.length;
    final barWidth = size.width / (barCount * 1.6);
    for (var i = 0; i < barCount; i++) {
      final barHeight = max(6.0, amplitudes[i] * size.height * 0.8);
      final x = i * barWidth * 1.6 + barWidth / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, size.height / 2), width: barWidth, height: barHeight),
          const Radius.circular(6),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.mode != mode ||
      oldDelegate.breath != breath ||
      oldDelegate.amplitudes.length != amplitudes.length ||
      oldDelegate.color != color;
}
