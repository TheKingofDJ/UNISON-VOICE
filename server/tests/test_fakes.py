"""Tests for the fake AI services (Phase 2).

Each test names the behaviour it verifies; fakes must be deterministic,
configurable in latency/failure, and produce a WAV marked AI-generated.
"""
import time

import pytest

from app.config import Settings
from app.pipeline.asr import AsrResult, FakeAsr
from app.pipeline.normalizer import FakeNormalizer, NormalizationResult
from app.pipeline.tts import FakeTts
from app.services import build_services


def make_settings(**overrides) -> Settings:
    defaults = dict(
        asr_backend="fake",
        normalizer_backend="fake",
        tts_backend="fake",
        fake_latency_ms=0,
        fake_fail_rate=0.0,
    )
    defaults.update(overrides)
    return Settings(**defaults)


class TestFakeAsr:
    def test_returns_deterministic_raw_text_for_same_input(self):
        asr = FakeAsr(make_settings())
        first = asr.transcribe_pcm16(b"\x01\x02" * 100, "de", [])
        second = asr.transcribe_pcm16(b"\x01\x02" * 100, "de", [])
        assert first.raw_text == second.raw_text
        assert isinstance(first, AsrResult)

    def test_different_inputs_select_different_samples(self):
        asr = FakeAsr(make_settings())
        texts = {asr.transcribe_pcm16(bytes([i] * 64), "de", []).raw_text for i in range(6)}
        assert len(texts) > 1

    def test_confidence_within_configured_range(self):
        asr = FakeAsr(make_settings())
        for i in range(10):
            result = asr.transcribe_pcm16(bytes([i] * 64), "de", [])
            assert 0.55 <= result.mean_confidence <= 0.95

    def test_latency_injection_delays_response(self):
        asr = FakeAsr(make_settings(fake_latency_ms=80))
        start = time.perf_counter()
        asr.transcribe_pcm16(b"\x00" * 64, "de", [])
        elapsed_ms = (time.perf_counter() - start) * 1000
        assert elapsed_ms >= 70

    def test_total_failure_raises_when_fail_rate_is_one(self):
        asr = FakeAsr(make_settings(fake_fail_rate=1.0))
        with pytest.raises(RuntimeError, match="fake failure"):
            asr.transcribe_pcm16(b"\x00" * 64, "de", [])


class TestFakeNormalizer:
    @pytest.mark.asyncio
    async def test_returns_normalized_and_exactly_three_candidates(self):
        normalizer = FakeNormalizer(make_settings())
        result = await normalizer.normalize("ich bin gestern arzt gegangen", [], [])
        assert isinstance(result, NormalizationResult)
        assert result.normalized_text
        assert len(result.candidates) == 3

    @pytest.mark.asyncio
    async def test_deterministic_for_same_input(self):
        normalizer = FakeNormalizer(make_settings())
        first = await normalizer.normalize("hallo welt", [], [])
        second = await normalizer.normalize("hallo welt", [], [])
        assert (first.normalized_text, first.candidates) == (second.normalized_text, second.candidates)

    @pytest.mark.asyncio
    async def test_failure_injection(self):
        normalizer = FakeNormalizer(make_settings(fake_fail_rate=1.0))
        with pytest.raises(RuntimeError, match="fake failure"):
            await normalizer.normalize("hallo", [], [])


class TestFakeTts:
    def test_ready_and_wav_bytes_with_ai_metadata(self):
        tts = FakeTts(make_settings())
        assert tts.ready is True
        wav = tts.synthesize_wav("Hallo Welt")
        assert wav[:4] == b"RIFF"
        assert wav[8:12] == b"WAVE"
        assert b"AI-generated" in wav or b"ai_generated" in wav.lower()

    def test_wav_duration_matches_text_length(self):
        tts = FakeTts(make_settings())
        short = tts.synthesize_wav("Ja")
        long = tts.synthesize_wav("Das ist ein deutlich laengerer Satz zum Sprechen")
        assert len(long) > len(short)


class TestServiceFactory:
    def test_fake_backends_selected_by_config(self):
        services = build_services(make_settings())
        assert isinstance(services.asr, FakeAsr)
        assert isinstance(services.normalizer, FakeNormalizer)
        assert isinstance(services.tts, FakeTts)

    def test_unknown_backend_rejected(self):
        with pytest.raises(ValueError, match="backend"):
            build_services(make_settings(asr_backend="nonexistent"))
