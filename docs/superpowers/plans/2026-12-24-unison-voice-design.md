# Unison Voice — Design Doc (fake-AI build)

Date: 2026-12-24 · Owner: Ayush (backend, security, data handling) · Status: draft for review

## 0. Binding documents and precedence

1. `docs/zweckbestimmung-v1.0.1.pdf` — intended purpose. Wins over everything.
2. `docs/requirements-v1.1.pdf` — Z-01…Z-28 (Muss/Soll/Kann).
3. Architecture **v3** (upgrade matrix + blueprint, provided 24.12.2026) — current architecture spec.
4. `docs/architecture-v2.1.pdf` — baseline; v3 changes win where they differ.
5. `docs/compliance.md` (Notion "Compliance and Engineering") — security/privacy/legal baseline; its code snippets follow v2 and are untested reference only.

Conflicts found: compliance code still v2 (no auth, `WHISPER_MODEL=small`, AWQ); v2.1 §16 rejects the 1.2 s cloud timeout while v3 reinstates a 1 200 ms ACK guard — v3 wins, value stays configurable. Compliance `.gitignore` exists only as an unreadable image; a hardened `.gitignore` is authored here to its stated intent.

## 1. Purpose (from Zweckbestimmung v1.0.1)

Adults 18+ with dysarthria or apraxia of speech speak; the app turns their utterance into an intelligible German sentence (normalised + up to 3 candidates + confidence), the person controls output via 3 modes (mode 2 review = default), the phone speaks it with a recognisable synthetic voice. No diagnosis, no therapy, no content invention, German only, no voice cloning (Z-12 post-MVP), no telephony. Latency target Z-04: intelligible version < 3 s after detected end of speech, measured on real devices, excluding pause and review time. This build ships the full product shape with **fake AI services**; the team plugs real models in later.

## 2. Monorepo layout

```
client/                  Flutter (iOS/Android)
server/                  FastAPI + fakes
  app/main.py            /health, /ws/translate
  app/pipeline/          asr.py, normalizer.py, tts.py (interfaces + fakes)
  tests/                 pytest
brand/                   icon.png, logo-dark-bg.png, logo-light-bg.png (uncommitted, from Notion)
docs/                    source PDFs, compliance.md, threat-model.md, plugging-in-models.md (uncommitted)
docker-compose.yml       profiles: cpu (fakes), gpu (real models, v3 spec)
```

Committed: source code, tests, `.gitignore` (first commit), `README.md`, `CONTRIBUTING.md`, `docker-compose.yml`, `server/.env.example`. **Never committed**: `docs/` (PDFs, compliance.md, extracted texts, threat-model, plans), `brand/` (Notion copies), models, audio, `.env`, participant data.

## 3. Server design

### 3.1 Service interfaces (`server/app/pipeline/`)

```python
class AsrService(Protocol):
    def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult: ...
# AsrResult(raw_text: str, mean_confidence: float)

class NormalizerService(Protocol):
    async def normalize(self, raw: str, glossary: list[str],
                        correction_pairs: list[dict[str, str]]) -> NormalizationResult: ...
# NormalizationResult(normalized_text: str, candidates: list[str])  # <= 3 candidates

class TtsService(Protocol):
    def synthesize_wav(self, text: str) -> bytes: ...   # WAV with AI-generated metadata
    ready: bool
```

Fakes (`ASR_BACKEND=fake`, `NORMALIZER_BACKEND=fake`, `TTS_BACKEND=fake`): deterministic German sample transcripts chosen by input length/hash, 3 candidates, confidence in [0.55, 0.95], 440 Hz tone WAV (22.05 kHz, 16-bit) with an AI-generated `LIST/INFO` chunk. Configurable latency (`FAKE_LATENCY_MS`) and failure injection (`FAKE_FAIL_RATE`, `FAKE_FAIL_AFTER_FRAMES`) so every UI state is testable. Selection in `app/services.py` factory.

### 3.2 WebSocket `/ws/translate`

Frames: JSON control (text) + binary PCM/WAV. Sequence:

1. `session_start` `{device_token, cloud_consent: true, language: "de", glossary[], correction_pairs[]}` → `session_ready` `{session_id}`. Missing/invalid token → close **4001**. `cloud_consent != true` → close **4003**. Glossary ≤ 200 items × 100 chars; correction_pairs ≤ 50 × (100+200 chars); oversized → error `payload_too_large`.
2. Binary PCM frames (16 kHz mono s16le, 100–200 ms). Accumulate in **one** `bytearray` per session; total cap 960 000 bytes (30 s) → overflow: zero, clear, error `utterance_too_long`. Frames before consent → error, no buffering.
3. `utterance_end` → snapshot bytes → zero+clear buffer → ASR (thread) → normalizer → **speculative TTS pre-fetch of candidate 1** → `transcript_result` `{raw, normalized, candidates[≤3], confidence, has_prefetched_audio, latency_ms{asr,llm,tts}}` → binary WAV frame.
4. `synthesize` `{text}` (fallback for candidates 2/3, text ≤ 500 chars) → binary WAV → `tts_end` `{latency_ms}`.
5. Errors: `{"type":"error","code":...}`; unknown type → `bad_message`; malformed JSON → `bad_json`. Rate limit: token-bucket per device token (e.g. 30 messages/10 s) → close 4008. Exception logging logs **type only**, never traceback locals; no access log; no payload/transcript in any log line.

Auth: random 32-byte token generated on-device at onboarding, stored in secure storage, sent as hex in `session_start`. Server keeps an in-memory set of seen tokens (prototype-grade; documented in threat-model). Transport: TLS 1.3 / `wss://` outside local dev (reverse proxy, `proxy_buffering off`).

### 3.3 Hardening (all with tests)

In-memory only, zero disk writes in the handler; `ulimit -c 0`; tmpfs `/tmp` (`noexec,nosuid,size=128m`); non-root `appuser`; `--no-access-log`; `--disable-log-requests` on vLLM; no analytics. Honest wording: "processed in memory, not stored" — no claim of cryptographic RAM erasure. Host swap disabled (documented in README deployment section).

### 3.4 docker-compose

- `cpu` profile: FastAPI with fakes; `docker compose --profile cpu up --build` is the "done" gate.
- `gpu` profile (v3 spec, for the team): Whisper `float16` `large-v3-turbo` `beam_size=5` `vad_filter=False`; vLLM `Qwen/Qwen2.5-7B-Instruct-FP8-Dynamic` with `--kv-cache-dtype fp8 --enable-prefix-caching --max-model-len 2048 --gpu-memory-utilization 0.58 --disable-log-requests`; Piper `de_DE-thorsten-medium` on CPU. Reference only in this build.

## 4. Client design (Flutter)

Targets: Android, iOS **and web** (same codebase, decision 24.12.2026). Web gaps, handled per platform: no Keychain/Keystore → token + DB key in browser storage with documented limits (no hardware-backed keystore on web); no SQLCipher → IndexedDB (origin-scoped, no cross-device sync); mic capture via browser `getUserMedia`; Silero VAD via ONNX runtime web. Mobile remains the reference platform; web shares all screens, theme and services through the same abstractions.

### 4.1 Services

```dart
abstract class SpeechTranslationService {
  Future<void> start(SessionConfig cfg);           // session_start
  Stream<Uint8List> pcmSink();                      // frames 100-200 ms
  Future<TranscriptResult> finishUtterance();       // utterance_end -> result (+prefetched WAV)
  Future<Uint8List> synthesize(String text);
  Future<void> close();
}
```

- `CloudSpeechTranslationService` — WebSocket impl of the protocol above.
- `OfflineSpeechTranslationService` — same interface: `OfflineAsr` (fake now; whisper.cpp ggml-base/q5_1 later), `PhraseMatcher` (real implementation against the local phrasebook/vocabulary, top-3 candidates; a micro-LLM stays behind `OfflineNormalizer` for later, used only when confidence < 0.55 → phrasebook classification per v3), `OfflineTts` (fake = system voice via platform TTS now; sherpa_onnx 2.0.2 + thorsten-medium + lexicon later — Apache-2.0, App-Store-legal).
- `ServiceRouter` — no consent → offline only; consent + online → cloud; dropout mid-utterance → **dual-buffer shadow recording**: the recorder keeps a local RAM copy of the active utterance; if no server response (ACK) within `ackTimeoutMs` (default 1 200 ms, configurable), abort the socket and re-run the local buffer offline.

### 4.2 Audio

16 kHz mono s16le, `autoGain: false`, `echoCancel: true`, voice-recognition preset; 250 ms circular pre-roll (8 000 bytes) prepended to every segment; single on-device Silero VAD (threshold ~0.45, min speech 120 ms); end-of-speech pause user-configurable 0.8–2.0 s (default 1.2 s); hold-to-talk (press-and-hold or tap-to-start/stop) default; hands-free VAD mode optional. 30 s / 960 KB cap mirrored client-side.

### 4.3 Local data (encrypted)

SQLCipher-encrypted SQLite; key in Keychain/Keystore (`flutter_secure_storage`); backup exclusion (iOS `EXCLUDE_FROM_BACKUP`, Android `fullBackupContent`/`dataExtractionRules`). Tables: `glossary(term, note)`, `correction_pairs(raw, intended, created_at, released)`, `phrases(text, favourite)`, `settings(key, value)` (output mode, pause_ms, consent_cloud, consent_store, motion, text_scale, notice_badge), `consent_log(event, granted, at)`. Learning uses only released data (Z-25). "Delete all my data" wipes the DB and server-side nothing (server retains nothing).

### 4.4 Screens

1. **Onboarding/consent** (Leichte Sprache, DIN SPEC 33429 style): two separate, unticked opt-ins — (a) cloud processing, (b) storing recordings/corrections for personalisation — plus plain-language explanation of each; visible "Draft — pending legal review" marker; revocation as easy as granting (Art. 7(3)). Interview consent stays outside the app.
2. **Talk**: big hold-to-talk button (≥ 64 dp), live waveform while listening, distinct processing state, error state, offline badge, quick phrases/symbols fallback row (Z-14), tap-to-send alternative (Z-27).
3. **Result**: mode-aware. Mode 2 (default): raw transcript, normalised suggestion, ≤ 3 tappable candidates, confidence indicator, Speak + Cancel; pre-fetched WAV plays only on Speak. Mode 1: plays immediately after end of speech, always-visible Stop (Z-20). Mode 3: review then large text only, no audio. Mode chooser explains that mode 1 can speak a wrong sentence (Z-21).
4. **Glossary & corrections**: add/edit/delete terms, phrases, correction pairs.
5. **Settings/privacy**: output mode, pause length, withdraw consent, delete all my data, reduce-motion override, text size, synthetic-voice notice toggle (Z-13).

### 4.5 Design system

Tokens from the brand palette (Tiefsee #081827, Nachtblau #21455C, Petrol #1F7B9A, Ozean #1595B6, Lagune #0DB6D6, Cyan #16C4E3, Eis #EAF8FC, Weiß; logo gradient 6 stops; dark-bg variant #5B9DBB→#16C4E3→#9BECF8). Light + dark themes with matching logo variant. Manrope (ExtraBold/Medium) + Fraunces Italic (single accent words only) bundled as assets, never fetched at runtime. Contrast: Weiß on Ozean 3.5:1 → large text only; normal-size white text uses Petrol (4.8:1) or Nachtblau (10.1:1); Cyan on Tiefsee 8.6:1; Nachtblau on Eis 9.3:1. Touch targets ≥ 64 dp, no gesture-only actions, Semantics labels everywhere, text scales with system setting. Motion: waveform amplitude while listening, unambiguous processing state, candidates stagger in, speaking confirmation pulse; nothing delays Speak/Stop/Cancel; system reduce-motion honoured (static indicators instead). German strings via generated l10n (`intl`), all strings localisable.

## 5. Data flow (feeds DPIA)

Mic → (client RAM: pre-roll + utterance buffer, encrypted DB for consented artefacts) → TLS 1.3 → server RAM (bytearray → ASR → normaliser → Piper/sherpa fake) → transcript_result + WAV back → client RAM → playback. Server persists nothing. Bystander voices: hold-to-talk default, VAD gating, no persistent server audio. Per-user isolation: phrasebook/corrections/adapters deletable with one command (Art. 17). Details in `docs/threat-model.md` (written during hardening phase, uncommitted).

## 6. Legal/regulatory mapping (engineering view, from compliance.md + Zweckbestimmung §9)

- Voice data ≈ Art. 9 health data → explicit granular opt-ins, DPIA before pilot, deletion.
- MDR: probably class I medical device; INDIS prototype not placed on market. AI Act: probably not high-risk (both unconfirmed — legal consultation pending; wording stays provisional).
- Art. 50: WAV AI-generated metadata + optional visible notice.
- Hosting (later, real pilots): Hetzner GEX44 (DE) or OVH EU with signed Art. 28 AVV; swap disabled; `ulimit -c 0`.
- No analytics/tracking/crash SDKs (§ 25 TDDDG); no GPL in the mobile binary (Piper server-only; offline TTS sherpa-onnx Apache-2.0).

## 7. Testing (mapped to Z-IDs)

Server (pytest): consent refusal → 4003 (Z-09/Z-26); auth failure → 4001; no-payload logging (log capture asserts no transcript/audio bytes); size caps (960 KB, text/list limits); rate limit; malformed message handling; normalizer JSON validation incl. untrusted input (glossary/corrections with injection strings); fake latency/failure injection; speculative pre-fetch present + buffer zeroed after snapshot; contract tests a real ASR/normalizer/TTS must pass (interface conformance, JSON shape, WAV header metadata).
Client (flutter test): router (consent off → offline; ACK timeout → cutover, shadow buffer reused); PhraseMatcher top-3; output mode behaviour (mode 2 no audio before Speak; mode 1 Stop visible; mode 3 silent); consent gates; widget tests for all screens incl. Semantics labels and ≥ 64 dp targets; reduce-motion switch.
Measurement harness: end-to-end latency logged as median + p95, online/offline, excluding pause/review time (Z-04 reporting shape).

## 8. Build order (each step = one short commit; docs never committed)

1. Repo + protections: hardened `.gitignore` (commit #1), `CLAUDE.md` (Karpathy rules, uncommitted), `CONTRIBUTING.md` (branch → short commit → PR; no AI attribution), skeleton dirs.
2. Server: interfaces + fakes + config factory + `/health` + tests.
3. Server: `/ws/translate` protocol (auth, consent, caps, rate limit, pre-fetch) + tests.
4. Client scaffold: theme tokens, fonts, l10n, navigation, secure storage, encrypted DB.
5. Client protocol + audio pipeline (recorder, VAD, pre-roll, router, shadow buffer) + tests.
6. Talk + Result screens with motion → **stop for design approval (mockups)**.
7. Remaining screens (onboarding/consent, glossary, settings).
8. Offline fallback path end-to-end.
9. Hardening pass: threat-model.md, data-flow map, deployment docs (swap, TLS, hosting/AVV), dependency pinning + licence check, final test sweep.

## 9. Risks

- Flutter audio/VAD plugins are young (licence-table note); FFI fallback documented.
- sherpa-onnx German lexicon availability must be verified before the real offline TTS lands (documented in plugging-in-models.md as an open item).
- Device token auth is prototype-grade, not multi-user account management — stated in threat-model.
- Latency numbers are fake-pipeline numbers until real models land; report format only.
