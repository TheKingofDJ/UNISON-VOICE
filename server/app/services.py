"""Service factory: select backend implementations from configuration."""
from __future__ import annotations

from dataclasses import dataclass

from app.config import Settings
from app.pipeline.asr import AsrService, FakeAsr
from app.pipeline.normalizer import FakeNormalizer, NormalizerService
from app.pipeline.tts import FakeTts, TtsService


@dataclass(frozen=True)
class Services:
    asr: AsrService
    normalizer: NormalizerService
    tts: TtsService


def build_services(settings: Settings) -> Services:
    asr = _build_asr(settings)
    normalizer = _build_normalizer(settings)
    tts = _build_tts(settings)
    return Services(asr=asr, normalizer=normalizer, tts=tts)


def _build_asr(settings: Settings) -> AsrService:
    if settings.asr_backend == "fake":
        return FakeAsr(settings)
    raise ValueError(f"Unknown ASR backend: {settings.asr_backend!r}")


def _build_normalizer(settings: Settings) -> NormalizerService:
    if settings.normalizer_backend == "fake":
        return FakeNormalizer(settings)
    raise ValueError(f"Unknown normalizer backend: {settings.normalizer_backend!r}")


def _build_tts(settings: Settings) -> TtsService:
    if settings.tts_backend == "fake":
        return FakeTts(settings)
    raise ValueError(f"Unknown TTS backend: {settings.tts_backend!r}")
