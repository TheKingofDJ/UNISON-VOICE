import 'service_router.dart';

/// Latency measurement for requirement Z-04: from the detected end of speech
/// (pause elapsed or button released) until the intelligible version is on
/// screen. Speaking time and the pause lie before that, review time after it.
///
/// Holds durations only, in memory: no text, no audio, nothing is sent.
class LatencyLog {
  LatencyLog({this.onReport});

  /// Called with the updated [report] after each turn.
  final void Function(Map<String, Object?> report)? onReport;

  static const _target = Duration(seconds: 3);

  final _turns = {for (final source in UtteranceSource.values) source: <int>[]};

  void add(UtteranceSource source, Duration latency) {
    _turns[source]!.add(latency.inMilliseconds);
    onReport?.call(report());
  }

  Map<String, Object?> report() => {
        'measures': 'detected end of speech to intelligible version shown',
        'target_ms': _target.inMilliseconds,
        'online': _summary(UtteranceSource.cloud),
        'offline': _summary(UtteranceSource.offline),
        // Contains the wait for the cloud: mixed into either group it would
        // hide what that path really takes.
        'cloud_failed_then_offline': _summary(UtteranceSource.offlineFallback),
      };

  Map<String, Object?> _summary(UtteranceSource source) {
    final sorted = List.of(_turns[source]!)..sort();
    final n = sorted.length;
    return {
      'turns': n,
      'median_ms':
          n == 0 ? null : (sorted[(n - 1) ~/ 2] + sorted[n ~/ 2]) ~/ 2,
      // Nearest rank: always a measured value; below 20 turns the slowest one.
      'p95_ms': n == 0 ? null : sorted[(n * 95 / 100).ceil() - 1],
      'under_target': sorted.where((ms) => ms < _target.inMilliseconds).length,
    };
  }
}
