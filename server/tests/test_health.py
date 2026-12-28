"""Tests for the FastAPI app skeleton: /health reports fake backends."""
import pytest

import sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from conftest import make_settings
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


def test_health_reports_the_real_auth_state():
    # Decision 1: "auth" must reflect whether a DEVICE_TOKEN is actually
    # enforced, not a hardcoded true.
    app = create_app(make_settings(device_token="a" * 64))
    pinned = TestClient(app).get("/health").json()["auth"]
    app = create_app(make_settings(device_token=""))
    open_token = TestClient(app).get("/health").json()["auth"]
    assert pinned is True, "a set DEVICE_TOKEN must be reported as enforced"
    assert open_token is False, "no DEVICE_TOKEN must be reported as open"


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
