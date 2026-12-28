"""ASR service interface and fake implementation."""
from __future__ import annotations

import hashlib
from dataclasses import dataclass

from app.config import Settings
from app.pipeline.fakes import maybe_delay, maybe_fail


@dataclass(frozen=True)
class AsrResult:
    raw_text: str
    mean_confidence: float


class AsrService:
    """Interface: transcribe 16 kHz mono s16le PCM held in memory."""

    def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult:
        raise NotImplementedError


# Deterministic German sample transcripts; selected by input hash.
_SAMPLES = [
    "ich bin gestern zum arzt gegangen",
    "kann ich bitte zwei brötchen haben",
    "ich möchte einen termin vereinbaren",
    "wo findet der bus nummer fünf halt",
    "hilf mir bitte das formular auszufüllen",
    "danke schön bis später",
]


class FakeAsr(AsrService):
    """Deterministic fake ASR: hash-selected German sample, stable confidence."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult:
        maybe_delay(self._settings)
        maybe_fail(self._settings)
        digest = hashlib.sha256(pcm).digest()
        index = digest[0] % len(_SAMPLES)
        confidence = 0.55 + (digest[1] / 255.0) * 0.40  # 0.55..0.95
        return AsrResult(raw_text=_SAMPLES[index], mean_confidence=round(confidence, 3))
