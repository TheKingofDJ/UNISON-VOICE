# Phase 4 — Learning from Each User: Design

Date: 2026-12-25 · Status: draft, **waiting for approval** · Feeds the DPIA update ·
Binding: Z-25 (learning only with consent), Zweckbestimmung §5.7 (nur mit Freigabe
lernen), Architecture v2.1 §7 (per-user isolation, Art. 17).

## 1. Goals and non-goals

The app understands each user better the more they use it — through the glossary,
correction pairs and (later) a personal speech model. **No real training in this
phase**: the `ModelTrainer` is an interface with a fake; nothing trains in the live
request path. **Not** in this phase: real Whisper fine-tuning, server-side
training jobs, sharing data between users.

## 2. Four separate, revocable consents (never bundled, never required)

New consent keys, each an own switch on the consent screen (layout already
reserved), each shown with its purpose in Leichte Sprache:

| Key | Purpose | Default | Without it |
|---|---|---|---|
| `consent_cloud` | Cloud processing (existing) | off | offline only |
| `consent_store` | Save corrections + glossary for personalisation (existing, renamed label) | off | nothing saved for learning |
| `consent_recordings` | Save my recordings to train my personal model | off | audio kept in memory only, never on disk |
| `consent_shared_model` | Use my data to improve the shared model | off (**disabled switch until separately approved**) | never collected |

Rules (tested):
- Without `consent_store` AND `consent_recordings`: nothing is retained for
  learning. The phrasebook still works — it is a tool, not training data.
- Audio is persisted **only** with `consent_recordings`; otherwise it stays in the
  in-memory utterance buffer and is zeroed after use (existing behaviour).
- Withdrawal stops collection **at once** and deletes the affected data plus
  anything trained on it for that user (delete call on the profile store + trainer
  fake).
- Consent changes write `consent_log` entries with the consent version.

## 3. What is saved per sample (only confirmed/corrected output)

A sample is created **only** when the user confirms a sentence (Speak tapped in
mode 2, or mode 1 output happens) — never from discarded candidates.

```
TrainingSample {
  pseudonym:     device token hash (first 16 hex chars) — no username
  transcript:    raw ASR text
  correction:    the confirmed sentence (or the chosen candidate)
  consentVersion: consent version string at capture time
  capturedAt:    ISO timestamp
  audioRef:      path in the app's private audio dir — ONLY with consent_recordings
}
```

Stored in the encrypted local store (SQLCipher, existing), table
`training_samples`, separate from account data (already separate DBs). Retention
limit: 5 000 samples per user, oldest deleted first (tested).

## 4. Interfaces (all with fakes, no real training)

```dart
abstract interface class PersonalProfileStore {
  Future<void> addSample(TrainingSample sample);
  Future<List<TrainingSample>> samples();
  Future<int> sampleCount();
  Future<void> deleteSample(String id);
  Future<void> deleteAllForUser(String pseudonym);   // withdrawal
  Future<Uint8List?> exportAll(String pseudonym);    // JSON, "Meine Daten"
}

abstract interface class ModelTrainer {
  /// Never called in the live request path. The fake records the call.
  Future<TrainingJob> trainPersonalModel(String pseudonym, List<TrainingSample> samples);
  Future<ModelEvaluation> evaluate(String pseudonym, TrainingJob job,
      List<TrainingSample> heldBack);
  Future<bool> promotesNewModel(String pseudonym, ModelEvaluation candidate,
      ModelEvaluation current);
  Future<void> rollback(String pseudonym);
  Future<void> deleteModel(String pseudonym);        // withdrawal
}
```

- **Immediate improvement without training**: glossary seeds Whisper's
  `initial_prompt` (server, already in the contract) and the PhraseMatcher uses
  the user's words — the more the user confirms, the better the offline
  candidates. Tested: adding a correction pair changes the top-3 order.
- **Versioned adapters**: `personal_models/{pseudonym}/{version}/` — a new model
  is used only if `evaluate` beats the current one on held-back samples
  (tested with fakes); `rollback` restores the previous version.
- **Held-back evaluation**: the newest 20 % of samples are excluded from
  training and used for evaluation (tested with the fake).

## 5. "Meine Daten" screen

Reachable from Settings → Datenschutz (entry exists): list samples (transcript +
correction + date), play one (only if audio was saved), delete one, delete all,
export as JSON to the share sheet. Gated by `consent_store`/`consent_recordings`
— with both off the screen explains that nothing is saved.

## 6. Capture flow (tested end to end)

1. User completes an utterance → Result screen → taps Speak (mode 2) or mode 1
   auto-output.
2. `SampleCaptureService.onConfirmed(result, mode)` checks the consents:
   - `consent_store` on → save transcript/correction sample;
   - `consent_recordings` on → move the utterance buffer from RAM to the
     private audio dir and reference it;
   - neither → nothing stored (tested).
3. The capture happens **after** playback starts — it never delays Speak/Stop
   (Z-20) and runs in a background isolate.

## 7. Data-flow update (DPIA)

New flow: confirmed utterance → encrypted local sample store (+ optional audio
file in the app-private dir, excluded from backups). New assets: training samples
and audio (Art. 9). Withdrawal → immediate stop + deletion + trainer deleteModel.
Export → JSON in app memory → share sheet (no cloud). Server unaffected: samples
stay on-device in this phase.

## 8. Tests (must-pass)

1. Each consent combination stores exactly what it should (4-case matrix: store
   on/off × recordings on/off — audio file existence asserted per case).
2. Discarded candidates create no sample.
3. Withdrawal (`consent_store` off after use) deletes samples + model and stops
   capture (next confirmed utterance stores nothing).
4. Retention limit enforced at 5 000.
5. Export returns valid JSON containing every stored sample and no other user's.
6. Trainer fake: promotion only on better evaluation; rollback restores.
7. Glossary/correction improves PhraseMatcher top-3 immediately.
8. "Meine Daten" screen: list, delete one, delete all.
9. Capture never delays the Speak button (capture starts after playback call).

## 9. Server side

Nothing in this phase: samples stay on-device. The upload of consented samples
for central training is a later decision with its own DPIA addendum — the design
keeps the interface boundary so it can be added without schema changes.
