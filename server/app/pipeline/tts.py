"""TTS service interface and fake implementation.

The fake synthesizes a deterministic tone as a WAV file that carries a
machine-readable AI-generated marker (EU AI Act Art. 50 engineering preview).
"""
from __future__ import annotations

import struct

from app.config import Settings
from app.pipeline.asr import FakeServiceError, _maybe_delay, _maybe_fail

SAMPLE_RATE = 22_050
# Rough speech pace used by the fake: ~14 characters per second of audio.
_CHARS_PER_SECOND = 14.0

# LIST/INFO chunk marking the output as synthetic (ASCII, lowercase-safe).
_AI_MARKER = b"AI-generated synthetic speech"


class TtsService:
    """Interface: synthesize German text to 22.05 kHz 16-bit mono WAV bytes."""

    ready: bool

    def synthesize_wav(self, text: str) -> bytes:
        raise NotImplementedError


def _wav_bytes(pcm: bytes) -> bytes:
    """Wrap raw PCM in a RIFF/WAVE container with an AI-generated LIST chunk."""
    fmt = struct.pack(
        "<HHIIHH",
        1,  # PCM
        1,  # mono
        SAMPLE_RATE,
        SAMPLE_RATE * 2,  # byte rate (16-bit mono)
        2,  # block align
        16,  # bits per sample
    )
    list_chunk = b"LIST" + struct.pack("<I", 4 + 8 + len(_AI_MARKER)) + b"INFO" + b"ISFT" + _AI_MARKER
    # Pad marker to even length inside the chunk.
    if len(_AI_MARKER) % 2:
        list_chunk += b"\x00"
    data_chunk = b"data" + struct.pack("<I", len(pcm)) + pcm
    riff_size = 4 + len(b"fmt " + struct.pack("<I", 16) + fmt) + len(list_chunk) + len(data_chunk)
    return b"RIFF" + struct.pack("<I", riff_size) + b"WAVE" + b"fmt " + struct.pack("<I", 16) + fmt + list_chunk + data_chunk


class FakeTts(TtsService):
    """Deterministic fake TTS: 440 Hz tone, duration from text length."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self.ready = True

    def synthesize_wav(self, text: str) -> bytes:
        _maybe_delay(self._settings)
        _maybe_fail(self._settings)
        duration_s = max(0.4, min(8.0, len(text) / _CHARS_PER_SECOND))
        n_samples = int(SAMPLE_RATE * duration_s)
        pcm = bytearray()
        for i in range(n_samples):
            # 440 Hz sine, gentle amplitude ramp to avoid clicks.
            value = int(12000 * 0.6 * (1 + (i % 100) / 100.0))
            pcm += struct.pack("<h", value)
        return _wav_bytes(bytes(pcm))
