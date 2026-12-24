"""Normalizer service interface and fake implementation.

Real normalizers must return strict JSON: {"normalized": "...", "candidates": [...]}.
Inputs (transcripts, glossary, correction pairs) are untrusted and validated.
"""
from __future__ import annotations

import hashlib
from dataclasses import dataclass, field

from app.config import Settings
from app.pipeline.asr import FakeServiceError, _maybe_delay, _maybe_fail

MAX_CANDIDATES = 3
MAX_NORMALIZED_LEN = 500  # output stays bounded even for hostile input


@dataclass(frozen=True)
class NormalizationResult:
    normalized_text: str
    candidates: list[str] = field(default_factory=list)


class NormalizerService:
    """Interface: constrain raw transcript to grammatical German, no new content."""

    async def normalize(
        self, raw: str, glossary: list[str], correction_pairs: list[dict[str, str]]
    ) -> NormalizationResult:
        raise NotImplementedError


class FakeNormalizer(NormalizerService):
    """Deterministic fake normalizer: title-cased variant plus three candidates."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings

    async def normalize(
        self, raw: str, glossary: list[str], correction_pairs: list[dict[str, str]]
    ) -> NormalizationResult:
        _maybe_delay(self._settings)
        _maybe_fail(self._settings)
        base = (raw.strip() or "hallo")[:MAX_NORMALIZED_LEN]
        normalized = base[0].upper() + base[1:] + ("." if not base.endswith((".", "!", "?")) else "")
        digest = hashlib.sha256(base.encode("utf-8")).digest()
        candidates = [normalized]
        # Two deterministic, clearly-marked alternatives; candidate 1 stays first.
        candidates.append(f"{base.capitalize()} (Alternative {digest[0] % 9 + 1})")
        candidates.append(f"{base.capitalize()} (Alternative {digest[1] % 9 + 1})")
        return NormalizationResult(normalized_text=normalized, candidates=candidates[:MAX_CANDIDATES])
