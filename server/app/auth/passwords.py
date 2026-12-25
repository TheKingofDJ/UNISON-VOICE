"""Argon2id password hashing (OWASP 2024 interactive guidance: m=64 MiB, t=3, p=4)."""
import secrets

from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError

# m=64 MiB, t=3, p=4 — benchmarked against the container budget in
# tests/test_argon2_benchmark.py (must stay under ~200 ms per hash).
_hasher = PasswordHasher(time_cost=3, memory_cost=65536, parallelism=4)


def hash_password(password: str) -> str:
    return _hasher.hash(password)


def verify_password(password_hash: str, password: str) -> bool:
    try:
        return _hasher.verify(password_hash, password)
    except VerifyMismatchError:
        return False


def new_token() -> str:
    """256-bit random token for sessions, invitations and reset codes."""
    return secrets.token_urlsafe(32)


def sha256_hex(value: str) -> str:
    import hashlib
    return hashlib.sha256(value.encode("utf-8")).hexdigest()
