# Plugging in real models — contracts and switch-over guide

This build runs with fake AI services so the whole product works end to end without
model weights. Each backend sits behind a typed interface and is selected by
configuration. A real implementation must pass the contract tests in
`server/tests/contracts/test_model_contract.py` before it may be enabled.

## Backend selection (server)

| Config key | Values (this build) | Real values (Architecture v3) |
|---|---|---|
| `ASR_BACKEND` | `fake` | `faster-whisper` (large-v3-turbo, FP16, `beam_size=5`, `vad_filter=False`) |
| `NORMALIZER_BACKEND` | `fake` | `vllm` (Qwen2.5-7B-Instruct, FP8 W8A8, prefix caching, FP8 KV cache) |
| `TTS_BACKEND` | `fake` | `piper` (de_DE-thorsten-medium.onnx on CPU, ~72 ms) |

Fake knobs for UI-state testing: `FAKE_LATENCY_MS`, `FAKE_FAIL_RATE`, `FAKE_FAIL_AFTER_FRAMES`.

## Server contracts

### `AsrService` (`server/app/pipeline/asr.py`)

```python
def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult
# AsrResult(raw_text: str, mean_confidence: float)   # confidence in [0, 1]
```

- Input: raw 16 kHz mono s16le PCM (up to 960 000 bytes = 30 s), held in memory only.
- Must not write to disk, must not log payloads.
- `glossary` (≤ 200 × 100 chars) is the user's personal vocabulary; feed it to
  Whisper as `initial_prompt` (v3: top 50 personal words every turn).
- German only (`language="de"`).

### `NormalizerService` (`server/app/pipeline/normalizer.py`)

```python
async def normalize(self, raw: str, glossary: list[str],
                    correction_pairs: list[dict[str, str]]) -> NormalizationResult
# NormalizationResult(normalized_text: str, candidates: list[str])  # 1..3 candidates
```

- **Never invent content** (Z-24): fix grammar/word boundaries only; no new facts,
  names or intents. Low confidence → candidates, not guesses.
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
- German Piper voices: **thorsten (medium) is the default**, kerstin (medium) is the
  documented alternative (listening test measured 18.11.2026, team decision open).
- Piper + espeak-ng are GPLv3: **server-side only**. Never bundle in the app.

## Client contracts (`client/lib/services/`)

| Interface | Fake now | Real (v3) |
|---|---|---|
| `OfflineAsr` | deterministic German text | whisper.cpp, ggml-base (142 MB) or ggml-base-q5_1 (60 MB), Core ML/NEON |
| `PhraseMatcher` | — (real implementation already) | top-3 match against phrasebook + vocabulary; micro-LLM (flutter_llama, Q4_K_S) only when confidence < 0.55 → classify against SQLite phrasebook |
| `OfflineTts` | system voice (platform TTS) | sherpa_onnx 2.0.2 (Apache-2.0) + de_DE-thorsten-medium.onnx + German lexicon.txt |

sherpa-onnx ≥ 2.0 removed espeak-ng/piper-phonemize, making offline German TTS
App-Store-legal. **Open item:** verify the German lexicon.txt source (gruut-derived,
matching the Piper phoneme set) before wiring the real offline TTS.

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
real backend: implement the interface, set the backend env vars, run the same suite.
It checks interface conformance, output shape (≤ 3 candidates, bounded lengths),
WAV header + AI marker, and untrusted-input handling.
