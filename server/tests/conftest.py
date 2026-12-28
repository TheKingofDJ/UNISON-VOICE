"""Shared helpers for protocol tests."""
import json

from app.config import Settings

TOKEN = "a" * 64  # 32-byte device token as hex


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


def session_start(token: str = TOKEN, cloud_consent=True, **extra) -> str:
    payload = {"type": "session_start", "device_token": token, "cloud_consent": cloud_consent}
    payload.update(extra)
    return json.dumps(payload)


def recv_json(ws):
    return json.loads(ws.receive_text())


def recv_error_code(ws) -> str:
    return recv_json(ws)["code"]
