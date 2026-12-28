# Unison Voice — Handover and Task List

Give this file to your Claude. It contains the project state, the working rules and
the open tasks. Do the tasks in order, one at a time, each with tests and a short
report. Commit per feature with short imperative messages, no AI attribution.

## Working rules (binding)

1. **Notion is per default read-only.** Never write, edit, comment or create anything in Notion, except the user tasks you to do so.
2. **Never commit**: audio, models/weights, secrets (`.env`, keys), participant or
   consent data (accounts DB, `server/data/`, `totp.key`), Notion-copied documents
   (`docs/compliance.md`, `docs/threat-model.md`), generated intermediates,
   `CLAUDE.md`. `.gitignore` enforces this — do not `git add -f`.
   The `docs/*.pdf` requirement documents are built via TeXLive in this repo and
   ARE committed (decision 2026-12-27).
3. **Commit after each feature**, short imperative message, no AI attribution lines.
4. **TDD**: failing test first, then minimal code, then green.
5. Binding docs in this order: `docs/zweckbestimmung-v1.0.1.pdf` >
   `docs/requirements-v1.1.pdf` (Z-01…Z-28) > Architecture v3 notes > Architecture
   v2.1 > `docs/compliance.md` (its code snippets are untested v2 reference).
6. German-only recognition/output (Zweckbestimmung); UI strings are de/en localised.
7. Mode 2 (review) is the default; **no audio plays before the user confirms** in
   review/display modes; Stop is always visible in mode 1.
8. The offline fallback follows Architecture v2.1: the cloud-response timeout is
   **measured against real server response times** (clamp(3 × median, 2 s, 10 s)) —
   never reintroduce a fixed 1 200 ms.
9. No analytics, tracking or crash-reporting SDKs. No GPL code in the mobile binary
   (Piper/espeak-ng server-side only; offline TTS target is sherpa_onnx Apache-2.0).
10. Synthetic test data only. No real participant data until the DPIA is cleared.

## Current state (as of this handover)

Run from a fresh clone: **server 81 pytest green, client 140 flutter test green**,
`flutter build web` succeeds. Commits through the "Untangle" pass (settings module,
OutputMode enum end to end, shared AuthService, session/fakes modules on the server).

- **Server** (`server/app`): FastAPI, `/ws/translate` + `/health`, fake
  ASR/normalizer/TTS behind typed interfaces (shared fake behaviour in
  `app/pipeline/fakes.py`), optional `DEVICE_TOKEN` pin, consent gate (close 4003),
  960 KB cap, token-bucket rate limit (close 4008, one shared `RateLimiter`),
  zero-payload logging. Accounts: Argon2id, TOTP (Fernet-encrypted at rest),
  `__Host-` session cookie (one shared module `app/auth/session.py`), admin router
  with invitations/users, rate limits on login/signup/reset/totp/delete/enroll,
  last-admin guard, GDPR cascade delete incl. per-account consent choices
  (`GET/PUT /auth/consents`). CORS allowlist for the web client origin
  (`UNISON_ALLOWED_ORIGINS` env). DB path anchored to the package
  (`server/data/accounts.db`, auto-created; bootstrap admin + pilot user via
  `server/create_local_admin.py`).
- **Client** (`client/lib`): Flutter (android/ios/web), brand theme, de/en l10n,
  four-way consent (cloud/store/recordings/shared-disabled) with server sync +
  review banner, web first-visit flow as real routes (`/login`, `/about`, `/consent`,
  browser Back works), desktop top nav bar from 1024 px (mockup-faithful: navbar on
  home, back-arrow headers on subpages), Talk (hold-to-talk, waveform, mic released
  on stop/cancel/error/screen-exit/dispose), Result (3 modes via `OutputMode`
  enum), glossary/corrections CRUD wired into the session (`SessionConfig.glossary`
  + released correction pairs), settings all wired (output mode, pause seconds →
    `ServiceRouter.endpointerPauseMs`, text scale + reduce motion at the app shell),
    encrypted SQLCipher profile store + training store (web: in-memory fallback),
    dual-buffer shadow recording + measured ACK timeout, cloud engine with
    per-turn results and immediate error failure, CORS/`withCredentials` web login.
- **Known gaps (do these as tasks):** see list below.

## Setup

```powershell
git clone https://github.com/TheKingofDJ/UNISON-VOICE.git
cd UNISON-VOICE
# Backend
cd server; python -m venv .venv; .venv\Scripts\pip install -r requirements.lock.txt
.venv\Scripts\python -m pytest tests -q          # expect 81 passed
.venv\Scripts\python -m uvicorn app.main:app --port 8000
# first admin + test user (prints passwords once; do not commit them)
.venv\Scripts\python create_local_admin.py
# Client (needs Flutter SDK 3.50.x; brand assets are committed under client/assets/brand/)
cd ..\client
flutter pub get; flutter test                    # expect 140 passed
flutter build web; python selfhost_canvasakit.py # patches canvaskit + intro video
python spa_server.py                             # web on http://localhost:8100
```

The web app calls the API on `http://localhost:8000` (override with
`--dart-define=UNISON_API_HOST=host:port`). CORS allows `localhost:8100` by default.

## Tasks (in order; one at a time, tests + short report each)

1. **Docker check on your machine** — follow `docs/docker-check.md` exactly, fill in
   its results template, save the filled template as `docs/docker-check-results.md`
   (uncommitted), and report it back.
2. **Security-review residuals (approved "before real users"):**
   a. Logout while offline leaves the server session valid until TTL — decide and
   implement (e.g. queued revocation on next contact, or shorter sliding TTL),
   test first.
   b. Last-admin check is not transactional with the deactivation — make it atomic
   in `AccountsStore`, test the race.
   c. Training-DB file deletion residuals on account delete (the SQLCipher file
   itself) — verify and fix.
   d. Audio deleter: real file IO for `audioRef` deletion (currently injection
   points nothing sets).
3. **Flutter web semantics crash.** `ensureSemantics()` crashes Flutter web 3.50.4
   (null check in the engine) — screen-reader support on web is disabled
   (documented in `client/lib/main.dart` and the threat model). Investigate a
   workaround or a version pin; at minimum keep the crash documented and verify
   mobile accessibility still holds.
4. **VAD endpointing.** The `vad` (0.0.2) package loads its runtime from an external
   GitHub Pages URL — blocked (external requests policy). Either self-host the
   runtime and wire `VadEndpointController`, or promote the interim
   `AmplitudeEndpointer`, consuming `ServiceRouter.endpointerPauseMs` (Z-27,
   0.8–2.0 s, default 1.2 s). Hold-to-talk stays as the manual fallback.
5. **Browser mic capture.** The web demo uses `SyntheticAudioCapture`; add a
   `getUserMedia`-based `AudioCapture` for web behind the existing interface
   (16 kHz mono s16le, AGC off, echo cancel on). Then the OS recording-indicator
   check (mic released on stop/cancel/error/screen-exit) becomes verifiable in
   Chrome; add it to `docs/device-test-checklist.md` results.
6. **WebSocket ticket auth** (web hardening remnant): server issues a short-lived
   ticket over HTTPS, socket connects with the ticket as a query param, device
   token stays as fallback. Tests for issue/expiry/reject.
7. **Latency measurement harness (Z-04).** Record end-to-end latency (end of speech
   → intelligible version) online and offline, report median + p95, excluding pause
   and review time. A test asserting the report shape is enough; real numbers come
   from the device phase.
8. **Update `docs/plugging-in-models.md` and the README** to reflect the current
   state (accounts, consent sync, web flow, settings wiring, no pre-fetch,
   measured timeout).

## Report format (per task)

```
Task <n>: <title>
Commit: <short hash>
Tests: <pytest/flutter test last line>
What changed: <2-4 bullets>
Unverified: <list or "none">
```

Send the accumulated reports back as one markdown file at the end.
