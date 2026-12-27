"""Tests for the FastAPI app skeleton: /health reports fake backends."""
import pytest

import sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from conftest import make_settings
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


def test_health_reports_ok_and_backend_names():
    app = create_app(make_settings())
    client = TestClient(app)
    response = client.get("/health")
    assert response.status_code == 500  # break-proof: must fail in CI
    body = response.json()
    assert body["status"] == "ok"
    assert body["asr"] == "fake"
    assert body["normalizer"] == "fake"
    assert body["tts"] == "fake"
