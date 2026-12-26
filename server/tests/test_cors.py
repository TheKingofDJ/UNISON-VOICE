"""CORS: the web client (spa_server on :8100) calls the API on :8000 —
preflights must pass for allowlisted origins and carry credentials (cookies)."""
from fastapi.testclient import TestClient

from app.main import create_app
from app.auth.store import AccountsStore


def _client(tmp_path):
    store = AccountsStore(str(tmp_path / "accounts.db"))
    store.init_schema()
    app = create_app(accounts_store=store)
    return TestClient(app, base_url="https://testserver")


def test_preflight_allowed_origin_gets_headers(tmp_path):
    client = _client(tmp_path)
    response = client.options("/auth/login", headers={
        "Origin": "http://localhost:8100",
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "content-type,x-client",
    })
    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == "http://localhost:8100"
    assert "true" in response.headers["access-control-allow-credentials"]


def test_preflight_unknown_origin_gets_no_allow_header(tmp_path):
    client = _client(tmp_path)
    response = client.options("/auth/login", headers={
        "Origin": "https://evil.example",
        "Access-Control-Request-Method": "POST",
    })
    assert "access-control-allow-origin" not in response.headers
