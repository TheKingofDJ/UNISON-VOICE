# Plugging in real models — contracts and switch-over guide

This build runs with fake AI services so the whole product works end to end without
model weights. The fakes ignore what was said and return sample sentences. Each
backend sits behind a typed interface. A real implementation must pass the
contract tests in `server/tests/contracts/test_model_contract.py` before it may
be enabled.

Accounts, consent, microphone, end-of-speech detection, settings and the
cloud/offline switch are real and stay as they are (see the README). Only the
parts below are replaced.

## Backend selection (server)

| Config key | Values (this build) | Real values (Architecture v3) |
|---|---|---|
| `ASR_BACKEND` | `fake` | `faster-whisper` (large-v3-turbo, FP16, `beam_size=5`, `vad_filter=False`) |
| `NORMALIZER_BACKEND` | `fake` | `vllm` (Qwen2.5-7B-Instruct, FP8 W8A8, prefix caching, FP8 KV cache) |
| `TTS_BACKEND` | `fake` | `piper` (de_DE-kerstin-medium.onnx and de_DE-thorsten-medium.onnx on CPU, ~72 ms for thorsten) |

Only `fake` is implemented: any other value stops the server at start with
"Unknown … backend". To add one, extend the matching `_build_…` function in
`server/app/services.py` and add its settings to `server/app/config.py`. The
`api-gpu` profile in `docker-compose.yml` already names the planned values and
does not start until that is done.

Fake knobs for UI-state testing: `FAKE_LATENCY_MS`, `FAKE_FAIL_RATE`.

## What happens in one turn

1. The client opens the WebSocket: signed-in accounts with a single-use ticket,
   everyone else with the device token. Without cloud consent it never connects.
2. Audio streams while the person speaks. The turn ends on button release or
   after the pause from the settings (0.8–2.0 s, default 1.2 s).
3. `AsrService`, then `NormalizerService`; the client receives the transcript,
   the clear version and up to 3 candidates.
4. **No audio is prepared in advance.** `TtsService` runs only when the client
   sends `synthesize`: after the user confirmed a sentence, or in mode 1 right
   after the result. Do not add speculative synthesis: in modes 2 and 3 nothing
   may be spoken that was not confirmed.
5. If the cloud fails or takes too long, the same audio runs through the offline
   engine. The limit is measured: 3 × median answer time, between 2 s and 10 s,
   and 10 s before the first measurement. A slow model therefore raises the limit
   by itself; do not replace it with a fixed value.

## Server contracts

### `AsrService` (`server/app/pipeline/asr.py`)

```python
def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult
# AsrResult(raw_text: str, mean_confidence: float)   # confidence in [0, 1]
```

- Input: raw 16 kHz mono s16le PCM (up to 960 000 bytes = 30 s), held in memory only.
- Must not write to disk, must not log payloads.
- `glossary` (≤ 200 × 100 chars) is the user's personal vocabulary; feed it to
  Whisper as `initial_prompt` (v3: top 50 personal words every turn). It comes
  from the user's word list in the app, once per connection.
- German only (`language="de"`).

### `NormalizerService` (`server/app/pipeline/normalizer.py`)

```python
async def normalize(self, raw: str, glossary: list[str],
                    correction_pairs: list[dict[str, str]]) -> NormalizationResult
# NormalizationResult(normalized_text: str, candidates: list[str])  # 1..3 candidates
```

- **Never invent content** (Z-24): fix grammar/word boundaries only; no new facts,
  names or intents. Low confidence → candidates, not guesses.
- Only correction pairs the user released are sent (≤ 50).
- Inputs (transcript, glossary, correction pairs) are **untrusted**; output must be
  validated (≤ 3 candidates, bounded length) — see the contract test.
- vLLM serving flags (v3): `--kv-cache-dtype fp8 --enable-prefix-caching
  --max-model-len 2048 --gpu-memory-utilization 0.58 --disable-log-requests`.
- Strict JSON output `{normalized, candidates}`; temperature 0.1.

### `TtsService` (`server/app/pipeline/tts.py`)

```python
ready: bool
def synthesize_wav(self, text: str) -> bytes   # 22.05 kHz 16-bit mono WAV
```

- WAV must carry machine-readable AI-generated metadata (Art. 50) — the fake embeds
  a `LIST/INFO` chunk; keep an equivalent marker in the real implementation.
- German Piper voices: **kerstin (medium) is the female voice, thorsten (medium) is the
  male voice**. Decided by Jonathan on 30.12.2026, see the decision at the top of the
  Notion page [Hörtest: deutsche Stimmen für die Sprachausgabe](https://app.notion.com/p/41c34fd2e851813caa03ca4554862e86).
  This covers the server voices only; the offline voice is still open, see
  [Offline-Stimme im Team entscheiden](https://app.notion.com/p/44534fd2e85181c18d54e8e17e6f75e3).
- Piper + espeak-ng are GPLv3: **server-side only**. Never bundle in the app.

## Client contracts (`client/lib/services/`)

| Interface | Fake now | Real (v3) |
|---|---|---|
| `OfflineAsr` | sample sentences; receives only a frame count, so `transcribe` must be changed to take the PCM audio | whisper.cpp, ggml-base (142 MB) or ggml-base-q5_1 (60 MB), Core ML/NEON |
| `PhraseMatcher` | — (real implementation already) | top-3 match against phrasebook + vocabulary; micro-LLM (flutter_llama, Q4_K_S) only when confidence < 0.55 → classify against SQLite phrasebook |
| `SpeechOutput` | system voice (platform TTS) | sherpa_onnx 2.0.2 (Apache-2.0) + de_DE-thorsten-medium.onnx + German lexicon.txt |

sherpa-onnx ≥ 2.0 removed espeak-ng/piper-phonemize, making offline German TTS
App-Store-legal. **Open item:** verify the German lexicon.txt source (gruut-derived,
matching the Piper phoneme set) before wiring the real offline TTS.

The offline engine is put together in `client/lib/services/session.dart`. Its
phrase list there is a fixed sample; the user's own word list does not reach the
offline matcher yet.

End-of-speech detection is `AmplitudeEndpointer`: loudness against a learned
noise level. The `vad` package is not used, because it loads its model from an
external web page. It has not been tested with dysarthric speech or in noisy
rooms; if it ends turns too early or never, replace it behind the same `feed()`
method.

## Per-user adaptation (opt-in, later)

- CTranslate2 cannot hot-swap Whisper LoRA adapters at runtime (OpenNMT/CTranslate2
  issue #2045, unmerged). Pre-merge 16-bit LoRA → convert with
  `ct2-transformers-converter --quantization float16`, cache one model per user.
- LoRA vs full fine-tuning is undecided (KIT study: LoRA 15–39 % worse); keep the
  personal speech profile behind an interface that assumes neither.
- Per-user isolation: phrasebook, correction pairs and per-user model deletable with
  one command (GDPR Art. 17). User data never mixed into a shared base model.

## Contract test harness

`server/tests/contracts/test_model_contract.py` runs against the fakes. To qualify a
real backend: implement the interface, select it in the suite's `services` fixture
(it is set to `fake` there; environment variables do not change it), run the suite.
It checks interface conformance, output shape (≤ 3 candidates, bounded lengths),
WAV header + AI marker, and untrusted-input handling.

Afterwards measure the latency (README, "Measuring latency"): target under 3 s
from the detected end of speech to the intelligible version, on real devices.
