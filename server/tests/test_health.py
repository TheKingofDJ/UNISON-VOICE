"""Tests for the FastAPI app skeleton: /health reports fake backends."""
import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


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


def test_health_reports_ok_and_backend_names():
    app = create_app(make_settings())
    client = TestClient(app)
    response = client.get("/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["asr"] == "fake"
    assert body["normalizer"] == "fake"
    assert body["tts"] == "fake"
