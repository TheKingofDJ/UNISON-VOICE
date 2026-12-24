import 'package:flutter/animation.dart';
import 'package:flutter/material.dart';

/// Shared motion tokens (approved motion plan, 24.12.2026).
/// Personality: Calm/Premium. One signature motion — the brand waveform —
/// carries listening, processing and speaking; everything else is a short
/// token-based transition. No animation ever delays Speak/Stop/Cancel.
abstract final class Motion {
  /// Micro feedback (press, color).
  static const Duration quick = Duration(milliseconds: 120);

  /// State changes (badge, label crossfade, morph).
  static const Duration state = Duration(milliseconds: 220);

  /// Page-level entrances.
  static const Duration page = Duration(milliseconds: 300);

  /// Candidate stagger step (3 candidates < 200 ms total budget).
  static const Duration staggerStep = Duration(milliseconds: 40);

  /// Error shake.
  static const Duration shake = Duration(milliseconds: 300);

  /// Signature easing for 80% of motion (entrance = decelerate).
  static const Curve curve = Curves.easeOutCubic;

  /// Exits accelerate.
  static const Curve curveOut = Curves.easeInCubic;
}
