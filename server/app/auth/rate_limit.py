"""In-memory token-bucket rate limits for auth endpoints (per account+IP)."""
import time
from collections import defaultdict, deque


class RateLimiter:
    def __init__(self, limit: int, window_s: float) -> None:
        self._limit = limit
        self._window = window_s
        self._hits: dict[str, deque[float]] = defaultdict(deque)
        self._since_prune = 0

    def allow(self, key: str) -> bool:
        now = time.monotonic()
        hits = self._hits[key]
        while hits and now - hits[0] > self._window:
            hits.popleft()
        if len(hits) >= self._limit:
            return False
        hits.append(now)
        self._since_prune += 1
        if self._since_prune >= 256:
            self.prune()
        return True

    def has_key(self, key: str) -> bool:
        return key in self._hits

    def prune(self) -> None:
        """Drop keys idle longer than the window — memory stays bounded."""
        now = time.monotonic()
        for key in [k for k, hits in self._hits.items()
                    if not hits or now - hits[-1] > self._window]:
            del self._hits[key]
        self._since_prune = 0
