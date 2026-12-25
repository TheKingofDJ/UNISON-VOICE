/// ModelTrainer boundary: never called in the live request path. The fake
/// records calls; a real trainer plugs in later (Architecture v2.1 §7).
library;

class TrainingJob {
  TrainingJob({required this.pseudonym, required this.version, required this.sampleCount});
  final String pseudonym;
  final String version;
  final int sampleCount;
}

class ModelEvaluation {
  ModelEvaluation({required this.wer, required this.evaluatedOn});
  final double wer; // word error rate, lower is better
  final int evaluatedOn; // number of held-back samples
}

abstract interface class ModelTrainer {
  Future<TrainingJob> trainPersonalModel(
      String pseudonym, List<Object> samples); // samples: TrainingSample
  Future<ModelEvaluation> evaluate(
      String pseudonym, TrainingJob job, List<Object> heldBack);
  Future<bool> promotesNewModel(
      String pseudonym, ModelEvaluation candidate, ModelEvaluation current);
  Future<void> rollback(String pseudonym);
  Future<void> deleteModel(String pseudonym);
}

/// Fake trainer: records calls, promotes only on strictly better WER,
/// supports rollback. No training happens anywhere.
class FakeModelTrainer implements ModelTrainer {
  final List<String> trainCalls = [];
  final List<String> deleteCalls = [];
  final Map<String, List<String>> _versions = {}; // pseudonym -> versions, newest last
  final Map<String, Map<String, double>> _evaluations = {};

  void seedVersion(String pseudonym, String version, double wer) {
    _versions.putIfAbsent(pseudonym, () => []).add(version);
    _evaluations.putIfAbsent(pseudonym, () => {})[version] = wer;
  }

  String? currentVersion(String pseudonym) {
    final versions = _versions[pseudonym];
    return (versions == null || versions.isEmpty) ? null : versions.last;
  }

  @override
  Future<TrainingJob> trainPersonalModel(String pseudonym, List<Object> samples) async {
    final job = TrainingJob(
      pseudonym: pseudonym,
      version: 'v${_versions[pseudonym]?.length ?? 0 + 1}',
      sampleCount: samples.length,
    );
    trainCalls.add(pseudonym);
    return job;
  }

  @override
  Future<ModelEvaluation> evaluate(
      String pseudonym, TrainingJob job, List<Object> heldBack) async {
    // The fake's evaluation quality is injected by the test via seedVersion.
    final wer = _evaluations[pseudonym]?[job.version] ?? 1.0;
    return ModelEvaluation(wer: wer, evaluatedOn: heldBack.length);
  }

  @override
  Future<bool> promotesNewModel(
      String pseudonym, ModelEvaluation candidate, ModelEvaluation current) async {
    return candidate.wer < current.wer;
  }

  @override
  Future<void> rollback(String pseudonym) async {
    final versions = _versions[pseudonym];
    if (versions != null && versions.length > 1) {
      versions.removeLast();
    }
  }

  @override
  Future<void> deleteModel(String pseudonym) async {
    deleteCalls.add(pseudonym);
    _versions.remove(pseudonym);
    _evaluations.remove(pseudonym);
  }
}
