# Unison Voice — Implementation Plan (fake-AI build)

Date: 2026-12-24 · Companion to `2026-12-24-unison-voice-design.md` · Not committed to git.

Rules (Karpathy): state assumptions before coding; simplest thing that works; surgical changes; every task has a checkable success test. Commit after each feature: short imperative message, no AI attribution. Docs/PDFs/brand files/plans stay uncommitted. Re-check Notion for architecture changes before starting each phase.

## Phase 1 — Repo and protections
- [ ] Hardened `.gitignore`: audio (*.wav, *.pcm, *.mp3, *.m4a, recordings/), models (*.onnx, *.gguf, *.ggml, *.mlmodelc, models/), weights, .env*, consent*/exports, participant data, client secrets, build outputs, .idea, __pycache__, .pytest_cache, .remember. Commit #1.
- [ ] `CONTRIBUTING.md`: branch per feature → short commit → open PR; no AI attribution/co-author lines.
- [ ] `CLAUDE.md` (uncommitted): Karpathy rules + commit policy + Notion read-only rule.
- [ ] Skeleton: `server/app/{pipeline,tests}`, `client/` placeholder, `docs/superpowers/plans/`.
- Success: `git status` clean after commit #1; `git check-ignore` verifies audio/model/env paths.

## Phase 2 — Server core with fakes
- [ ] `pyproject`/`requirements.txt` pinned (fastapi, uvicorn[standard], pydantic-settings, pytest, httpx, websockets test client).
- [ ] `config.py`: pydantic-settings; `ASR_BACKEND/NORMALIZER_BACKEND/TTS_BACKEND=fake`, `FAKE_LATENCY_MS`, `FAKE_FAIL_RATE`, `FAKE_FAIL_AFTER_FRAMES`, `MAX_UTTERANCE_BYTES=960000`, `LOG_LEVEL`; fail-closed logging defaults.
- [ ] Interfaces + dataclasses: `AsrService/AsrResult`, `NormalizerService/NormalizationResult`, `TtsService` (`ready`, `synthesize_wav`).
- [ ] Fakes: deterministic German transcripts (hash-selected from a fixed sample set), 3 candidates, confidence 0.55–0.95, tone WAV (22.05 kHz s16le) with `LIST/INFO` AI-generated chunk; latency/failure injection.
- [ ] Factory `services.py`; `/health` reports backend names + readiness.
- [ ] Tests: fake determinism, latency injection, failure injection, WAV metadata present, `/health`.
- Success: `pytest` green; `uvicorn` boots with fakes.

## Phase 3 — WebSocket protocol
- [ ] `/ws/translate` per design §3.2: `session_start` (device_token, cloud_consent, glossary ≤200×100, correction_pairs ≤50×(100/200)) → `session_ready`; binary PCM; `utterance_end` → `transcript_result` + pre-fetched WAV frame; `synthesize` (≤500 chars) → WAV + `tts_end`; error codes `bad_json`, `bad_message`, `payload_too_large`, `utterance_too_long`, `consent_required`, `empty_or_unconsented`, `rate_limited`; close 4001 (auth), 4003 (consent), 4008 (rate limit).
- [ ] One `bytearray` per session; zero+clear after snapshot; no disk writes.
- [ ] Token-bucket rate limit per device token; in-memory token set.
- [ ] Zero-payload logging: session id, latencies, status, exception **type** only.
- [ ] Normalizer output validation: JSON schema check, candidate cap 3, length caps; inputs treated as untrusted.
- [ ] Tests: consent refusal 4003; auth failure 4001; no-payload logging (capture logs, assert no transcript bytes); 960 KB cap; text/list caps; rate limit; malformed frames; pre-fetch flag + WAV frame order; buffer zeroed; contract tests (`tests/contracts/test_model_contract.py`) a real model must pass.
- Success: full pytest suite green; `docker compose --profile cpu up --build` serves `/health`.

## Phase 4 — Client scaffold
- [ ] `flutter create` in `client/`; pinned pubspec deps.
- [ ] Theme tokens from brand palette; light + dark; Manrope + Fraunces Italic bundled; logo assets wired (icon/dark/light variants).
- [ ] l10n setup (German default, arb files); all visible strings via l10n.
- [ ] `flutter_secure_storage` (token + DB key); SQLCipher-encrypted DB with schema from design §4.3; backup exclusion config.
- [ ] Navigation shell + app icon/launch image from brand assets.
- [ ] Tests: token generation/persistence, DB encryption round-trip, theme golden smoke.
- Success: `flutter test` green; app boots to onboarding.

## Phase 5 — Client protocol + audio
- [ ] `CloudSpeechTranslationService` (WebSocket, reconnect, frame codec).
- [ ] `OfflineSpeechTranslationService`: fake `OfflineAsr`, `PhraseMatcher` (normalized-edit-distance top-3 against phrasebook+vocabulary), `OfflineTts` system-voice impl.
- [ ] `ServiceRouter`: consent gate, connectivity check, 1 200 ms ACK guard (configurable), dual-buffer shadow recording cutover.
- [ ] Audio: recorder 16 kHz mono s16le AGC off echoCancel on; 250 ms pre-roll ring (8 000 bytes); Silero VAD (0.45 / 120 ms min / pause 0.8–2.0 s default 1.2 s); hold-to-talk + tap-to-start/stop + hands-free; 30 s cap.
- [ ] Tests: router matrix (no consent → offline; timeout → cutover reusing shadow buffer; consent+online → cloud); pre-roll content; VAD parameter plumbing; PhraseMatcher top-3 ordering; frame chunking 100–200 ms.
- Success: `flutter test` green; integration smoke against local fake server (utterance → transcript_result → synthesize).

## Phase 6 — Talk + Result screens (STOP for design approval)
- [ ] Talk: hold-to-talk button ≥64 dp, live waveform (custom painter, amplitude-driven), processing state, error state, offline badge, quick-phrases row, tap-to-send.
- [ ] Result: mode 2 (raw, normalized, ≤3 candidates, confidence indicator, Speak/Cancel, pre-fetched WAV on Speak only), mode 1 (auto output + always-visible Stop), mode 3 (large text only); mode-chooser explainer (Z-21).
- [ ] Motion per design §4.5; reduce-motion variants; no animation delays actions.
- [ ] Widget tests: states, modes, Semantics labels, target sizes.
- Success: mockups/screens approved by user before remaining screens.

## Phase 7 — Remaining screens
- [ ] Onboarding/consent: Leichte Sprache copy (draft marker), two unticked opt-ins, revocation path; consent_log entries.
- [ ] Glossary & corrections CRUD; released-only learning flag (Z-25).
- [ ] Settings/privacy: mode, pause length, withdraw consent, delete all data (DB wipe), motion, text size, synthetic-voice notice (Z-13).
- [ ] Tests: consent flow gates cloud service; delete-all wipes; CRUD persistence.

## Phase 8 — Offline fallback end-to-end
- [ ] Offline utterance loop: record → fake OfflineAsr → PhraseMatcher → system-voice TTS; honest "reduced accuracy offline" notice (Z-26).
- [ ] Mid-utterance dropout → shadow buffer → offline result (integration test).
- Success: app completes speak→confirm→playback offline; consent-off run sends no network traffic (assert via test double).

## Phase 9 — Hardening and docs
- [ ] `docs/threat-model.md` + data-flow map (STRIDE-lite; feeds DPIA) — uncommitted.
- [ ] `docs/plugging-in-models.md`: contracts, env selection, v3 GPU profile (FP16 Whisper, vLLM FP8 flags), sherpa-onnx offline TTS + lexicon open item, LoRA pre-merge note, contract-test instructions.
- [ ] README: setup (cpu profile), test commands, deployment notes (TLS 1.3, swap off, ulimit, tmpfs, non-root, Hetzner/OVH + Art. 28 AVV).
- [ ] Dependency pinning + licence audit (no GPL in mobile binary; no tracking SDKs).
- [ ] Full sweep: `pytest`, `flutter test`, `docker compose --profile cpu up --build`, latency report harness (median/p95 shape for Z-04).

## Done (acceptance)
- `docker compose --profile cpu up --build` starts backend with fakes.
- App completes speak → confirm → playback online and offline; all three modes behave per spec.
- `pytest` + `flutter test` pass, covering: consent refusal, auth failure, no-payload logging, size caps, rate limit, output modes, offline fallback, router timeout.
- README with real command output; unverified items (physical-device behaviour, real-model latency) listed explicitly.
