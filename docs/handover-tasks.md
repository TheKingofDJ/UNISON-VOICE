# Unison Voice — Handover and Task List

Give this file to your Claude. It contains the project state, the working rules and
the open tasks. Do the tasks in order, one at a time, each with tests and a short
report. Commit per feature with short imperative messages, no AI attribution.

## Working rules (binding)

1. **Notion is read-only.** Never write, edit, comment or create anything in Notion.
2. **Never commit**: audio, models/weights, secrets (`.env`, keys), participant or
   consent data, Notion-copied documents (`docs/*.pdf`, `docs/compliance.md`,
   `docs/docker-check.md`, `docs/handover-tasks.md`, `brand/`), generated
   intermediates. `.gitignore` enforces this — do not `git add -f`.
3. **Commit after each feature**, short imperative message, no AI attribution lines.
4. **TDD**: failing test first, then minimal code, then green.
5. Binding docs in this order: `docs/zweckbestimmung-v1.0.1.pdf` >
   `docs/requirements-v1.1.pdf` (Z-01…Z-28) > Architecture v3 notes > Architecture
   v2.1 > `docs/compliance.md` (its code snippets are untested v2 reference).
6. German-only recognition/output (Zweckbestimmung); UI strings are de/en localised.
7. Mode 2 (review) is the default; **no audio plays before the user confirms** in
   review/display modes; Stop is always visible in mode 1.
8. The offline fallback follows Architecture v2.1: the cloud-response timeout must
   be **measured against real server response times**, not fixed at 1 200 ms.
9. No analytics, tracking or crash-reporting SDKs. No GPL code in the mobile binary
   (Piper/espeak-ng server-side only; offline TTS target is sherpa_onnx Apache-2.0).
10. Synthetic test data only. No real participant data until the DPIA is cleared.

## Current state (as of this handover)

- Server: FastAPI, `/ws/translate` + `/health`, fake ASR/normalizer/TTS behind
  typed interfaces (`ASR_BACKEND=fake` etc.), device-token auth (optional
  `DEVICE_TOKEN` pin in `.env`), consent gate (close 4003), 960 KB cap,
  token-bucket rate limit (close 4008), zero-payload logging, hardened Dockerfile +
  dual-profile compose. 36 pytest green.
- Client: Flutter (android/ios/web), brand theme + bundled fonts (Manrope,
  Fraunces Italic), de/en l10n, onboarding consent (two unticked opt-ins), Talk
  screen (hold-to-talk, waveform signature motion, offline badge, quick phrases),
  Result screen (3 modes), glossary/corrections CRUD, settings/privacy, router with
  dual-buffer shadow recording + offline fallback, phrase matcher, fake offline ASR,
  platform system voice (flutter_tts). 54 flutter test green.
- **Known gaps (do these as tasks):** see list below.

## Setup

```powershell
git clone https://github.com/TheKingofDJ/UNISON-VOICE.git
cd UNISON-VOICE
# Backend
cd server; python -m venv .venv; .venv\Scripts\pip install -r requirements.txt
.venv\Scripts\python -m pytest tests -q          # expect 36 passed
.venv\Scripts\python -m uvicorn app.main:app --port 8000 --no-access-log
# Client (needs Flutter SDK 3.50.x; brand assets are NOT in git — get them from Ayush)
cd ..\client
# copy icon.png / logo-light-bg.png / logo-dark-bg.png into assets/brand/ first
flutter pub get; flutter test                    # expect 54+ passed
flutter run -d chrome                            # web demo, talks to ws://localhost:8000
```

## Tasks (in order; one at a time, tests + short report each)

1. **Docker check on your machine** — follow `docs/docker-check.md` exactly, fill in
   its results template, save the filled template as `docs/docker-check-results.md`
   (uncommitted), and report it back.
2. **Remove the pre-fetched WAV (v2.1 synthesize round trip).** Architecture v2.1 §3
   step 4 is the binding flow: TTS only after the user confirms. Delete the
   speculative pre-fetch in `server/app/ws.py` (`has_prefetched_audio`, the WAV
   frame after `transcript_result`) and the client's `prefetchedWav` handling; the
   Result screen must call `synthesize` when the user taps Speak. Update both test
   suites. No audio before confirmation anywhere.
3. **Measured ACK timeout (v2.1 §16).** Keep the dual-buffer offline fallback, but
   replace the fixed 1 200 ms default with a measured value: track successful cloud
   response times in `ServiceRouter`, set the timeout from the observed median
   (e.g. clamp(3 × median, 2 s, 10 s)) and re-measure per session. Unit-test the
   computation with recorded latencies.
4. **Real mic capture and VAD wiring.** `record` (7.2.0) provides
   `AudioRecorder.startStream(RecordConfig(encoder: pcm16bits, sampleRate: 16000,
   numChannels: 1, autoGain: false, echoCancel: true))`. The `vad` (0.0.2) package
   wraps Silero via in-app webview: map the user-configurable pause (0.8–2.0 s,
   default 1.2 s) to `redemptionFrames` (one frame ≈ 96 ms at 1536 samples),
   `positiveSpeechThreshold` 0.45, minimum speech 120 ms. Wire into
   `AudioCapture`/session. Mark device behaviour unverified if you cannot test on a
   phone; the logic-level tests (endpointing mapping, event wiring) must pass.
5. **Encrypted local store.** Replace `InMemoryLocalStore` in production wiring with
   a SQLCipher-backed `LocalStore` (`sqflite_sqlcipher`), key in
   `flutter_secure_storage`, iOS/Android backup exclusion. Web keeps the in-memory
   store (documented gap). Prove delete-all by test.
6. **Audio playback for all three output modes.** Play the `synthesize` WAV
   (audioplayers or similar) in modes 1 and 2; Stop cancels playback immediately;
   mode 3 never plays. Widget-test the gating; device audio unverified.
7. **Web hardening.** (a) CSP meta tag in `client/web/index.html` (no inline
   script allowances beyond Flutter's needs); (b) stop loading CanvasKit from the
   Google CDN — bundle it locally (`flutter build web` with a local canvaskit URL);
   (c) browser mic capture via getUserMedia behind the `AudioCapture` interface;
   (d) WebSocket ticket auth: server issues a short-lived ticket on
   `session_start`-preceding HTTPS call, socket connects with the ticket as a query
   param, token stays in the message as fallback. Tests for each.
8. **Latency measurement harness (Z-04).** Record end-to-end latency (end of speech
   → intelligible version) online and offline, report median + p95, excluding pause
   and review time. A test asserting the report shape is enough; real numbers come
   from the device phase.
9. **Update `docs/plugging-in-models.md` and the README** to reflect everything
   above (no pre-fetch, measured timeout, store, playback).

## Report format (per task)

```
Task <n>: <title>
Commit: <short hash>
Tests: <pytest/flutter test last line>
What changed: <2-4 bullets>
Unverified: <list or "none">
```

Send the accumulated reports back as one markdown file at the end.
