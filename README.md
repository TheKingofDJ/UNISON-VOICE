# Unison Voice

**KI übersetzt einzigartige Stimmen** — DHBW INDIS research prototype.

Unison Voice helps adults (18+) with dysarthria or apraxia of speech be understood in
everyday German conversations: they speak, see a normalised sentence with alternatives,
confirm one, and the phone speaks it. This repository currently ships the complete
product shape with **fake AI services**; the real models plug in behind the documented
interfaces (see `docs/plugging-in-models.md`).

> Research prototype. Not a medical device claim, not cleared for real participant
> data — synthetic test data only until the DPIA is done.

## Repository layout

```
client/              Flutter app (iOS/Android)
server/              FastAPI backend with fake ASR/normalizer/TTS
docs/                source documents and contracts (PDFs tracked by the team)
brand/               logo assets (local only, not committed)
docker-compose.yml   cpu profile (fakes) / gpu profile (Architecture v3, reference)
```

## Quickstart (backend, fake AI)

```bash
docker compose --profile cpu up --build
# then: curl http://localhost:8000/health
```

Or without Docker:

```bash
cd server
python -m venv .venv && . .venv/Scripts/activate   # Windows Git Bash
pip install -r requirements.txt
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --no-access-log
```

Run the server test suite:

```bash
cd server && python -m pytest
```

## Client

```bash
cd client
flutter pub get
flutter test
flutter run
```

The app talks to `ws://localhost:8000/ws/translate` in development.

## WebSocket protocol (`/ws/translate`)

1. `session_start` — `{device_token, cloud_consent: true, language, glossary[], correction_pairs[]}`
   → `session_ready` `{session_id}`. Missing/invalid token → close **4001**;
   missing consent → close **4003**; message flood → close **4008**.
2. Binary frames: 16 kHz mono s16le PCM, 100–200 ms each, max 30 s / 960 000 bytes total.
3. `utterance_end` → `transcript_result`
   `{raw, normalized, candidates[≤3], confidence, has_prefetched_audio, latency_ms}`
   followed by the pre-fetched candidate-1 WAV (held silently on the client; played
   only after the user confirms — EU AI Act Art. 14 human oversight).
4. `synthesize` `{text}` (fallback for candidates 2/3) → binary WAV → `tts_end`.

## Deployment notes (before any real pilot)

- TLS 1.3 (`wss://`) only, reverse proxy with `proxy_buffering off`, body logging off.
- Host swap disabled; container runs non-root with `ulimit -c 0` and tmpfs `/tmp`.
- Zero-payload logging: no audio, transcripts or user text in any log line.
- Audio is processed in memory and not stored; no claim of cryptographic RAM erasure.
- EU/German hosting only for Art. 9 voice data, with a signed Art. 28 AVV
  (e.g. Hetzner GEX44 Falkenstein/Nuremberg or OVHcloud EU — Architecture v3).
- No analytics, tracking or crash-reporting SDKs anywhere.

## Contributing

See `CONTRIBUTING.md`: branch → short commit → pull request. No AI attribution in commits.
