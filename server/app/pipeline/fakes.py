"""Shared fake-backend behaviour: failure injection and latency simulation.

One module so the fake ASR/normalizer/TTS and the WebSocket transport do not
reach into each other's privates. Real backends replace the fakes wholesale
(ASR_BACKEND=fake etc., see docs/plugging-in-models.md) and never import this.
"""
from __future__ import annotations

import random
import time

from app.config import Settings


class FakeServiceError(RuntimeError):
    """Raised by fakes when failure injection triggers."""


def maybe_fail(settings: Settings) -> None:
    if settings.fake_fail_rate > 0 and random.random() < settings.fake_fail_rate:
        raise FakeServiceError("fake failure injected by configuration")


def maybe_delay(settings: Settings) -> None:
    if settings.fake_latency_ms > 0:
        time.sleep(settings.fake_latency_ms / 1000.0)
