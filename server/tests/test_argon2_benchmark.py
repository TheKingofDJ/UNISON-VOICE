"""Argon2id cost must stay under the interactive-login budget on the target
container (Phase 3 sanity check requested in the approval)."""
import time

from app.auth.passwords import hash_password, verify_password


def test_hash_and_verify_within_budget():
    start = time.perf_counter()
    digest = hash_password("GutesPasswort!23")
    hashed = time.perf_counter() - start
    start = time.perf_counter()
    assert verify_password(digest, "GutesPasswort!23")
    verified = time.perf_counter() - start
    print(f"hash={hashed*1000:.0f}ms verify={verified*1000:.0f}ms")
    assert hashed < 0.5, "hashing too slow for interactive login on this host"
    assert verified < 0.5, "verification too slow for interactive login"
