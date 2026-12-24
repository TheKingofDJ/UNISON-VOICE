"""ASR service interface and fake implementation."""
from __future__ import annotations

import hashlib
import random
import time
from dataclasses import dataclass

from app.config import Settings


@dataclass(frozen=True)
class AsrResult:
    raw_text: str
    mean_confidence: float


class AsrService:
    """Interface: transcribe 16 kHz mono s16le PCM held in memory."""

    def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult:
        raise NotImplementedError


class FakeServiceError(RuntimeError):
    """Raised by fakes when failure injection triggers."""


# Deterministic German sample transcripts; selected by input hash.
_SAMPLES = [
    "ich bin gestern zum arzt gegangen",
    "kann ich bitte zwei brötchen haben",
    "ich möchte einen termin vereinbaren",
    "wo findet der bus nummer fünf halt",
    "hilf mir bitte das formular auszufüllen",
    "danke schön bis später",
]


def _maybe_fail(settings: Settings) -> None:
    if settings.fake_fail_rate > 0 and random.random() < settings.fake_fail_rate:
        raise FakeServiceError("fake failure injected by configuration")


def _maybe_delay(settings: Settings) -> None:
    if settings.fake_latency_ms > 0:
        time.sleep(settings.fake_latency_ms / 1000.0)


class FakeAsr(AsrService):
    """Deterministic fake ASR: hash-selected German sample, stable confidence."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    def transcribe_pcm16(self, pcm: bytes, language: str, glossary: list[str]) -> AsrResult:
        _maybe_delay(self._settings)
        _maybe_fail(self._settings)
        digest = hashlib.sha256(pcm).digest()
        index = digest[0] % len(_SAMPLES)
        confidence = 0.55 + (digest[1] / 255.0) * 0.40  # 0.55..0.95
        return AsrResult(raw_text=_SAMPLES[index], mean_confidence=round(confidence, 3))
