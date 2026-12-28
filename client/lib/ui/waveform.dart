import 'dart:math';

import 'package:flutter/material.dart';

import '../theme/brand.dart';

/// The brand waveform — the one signature motion. One smooth sine line in
/// every animated state (the equalizer bars were removed in review); text is
/// never painted over the wave in listening/processing (separate layouts).
/// Reduce-motion: static line at the current amplitude, breath not started.
enum WaveformMode { idle, listening, processing, speaking }

class Waveform extends StatefulWidget {
  const Waveform({
    required this.mode,
    required this.amplitudes,
    required this.reduceMotion,
    super.key,
    this.color,
    this.width = 280,
    this.height = 220,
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
    final shouldRun = !widget.reduceMotion &&
        (widget.mode == WaveformMode.listening ||
            widget.mode == WaveformMode.processing ||
            widget.mode == WaveformMode.speaking);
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
            color: widget.color ?? Brand.ozean,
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
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    switch (mode) {
      case WaveformMode.idle:
        _drawLine(canvas, size, color.withValues(alpha: 0.7));
      case WaveformMode.listening:
        final level = amplitudes.isEmpty ? 0.0 : amplitudes.last;
        if (level <= 0.01) {
          _drawLine(canvas, size, color.withValues(alpha: 0.7));
          return;
        }
        _drawWave(canvas, size, paint,
            // Speech is 0.02–0.3 RMS; the root spreads it over the height.
            level: (sqrt(level) * 1.5).clamp(0.3, 0.9).toDouble(), phase: breath * 2 * pi);
      case WaveformMode.processing:
      case WaveformMode.speaking:
        _drawWave(canvas, size, paint,
            level: 0.12 + 0.10 * sin(breath * 2 * pi), phase: breath * 2 * pi);
    }
  }

  void _drawLine(Canvas canvas, Size size, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), paint);
  }

  /// One smooth sine line across the width: 2.5 full waves, tapered by
  /// sin(pi*x/w) so the ends fall to the centre line. No text is drawn here.
  void _drawWave(Canvas canvas, Size size, Paint paint,
      {required double level, required double phase}) {
    final path = Path()..moveTo(0, size.height / 2);
    for (var x = 0.0; x <= size.width; x += 3) {
      final t = x / size.width;
      final taper = sin(pi * t);
      final y = size.height / 2 +
          sin(phase + t * 2.5 * 2 * pi) * level * size.height * 0.38 * taper;
      path.lineTo(x, y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.mode != mode ||
      oldDelegate.breath != breath ||
      oldDelegate.amplitudes.length != amplitudes.length ||
      oldDelegate.color != color;
}
