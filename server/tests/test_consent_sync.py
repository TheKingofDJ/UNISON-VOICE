"""Consent sync tests: per-account consent storage on the server."""
import pytest
from fastapi.testclient import TestClient

from app.main import create_app
from app.auth.store import AccountsStore


@pytest.fixture()
def accounts(tmp_path):
    store = AccountsStore(str(tmp_path / "accounts.db"))
    store.init_schema()
    return store


@pytest.fixture()
def env(accounts):
    accounts.create_user("admin", "Sup3rSecret!2026", role="admin")
    accounts.create_invitation("INVITECODE12345", created_by=1)
    app = create_app(accounts_store=accounts)
    with TestClient(app, base_url="https://testserver") as client:
        result = client.post("/auth/signup", headers={"X-Client": "mobile"}, json={
            "username": "pilot01", "password": "GutesPasswort!23",
            "invite_code": "INVITECODE12345", "adult": True,
        })
        token = result.json()["session_token"]
        yield {"client": client, "accounts": accounts, "token": token}


def _headers(env):
    return {"X-Session-Token": env["token"]}


class TestConsentSync:
    def test_get_empty_consents(self, env):
        response = env["client"].get("/auth/consents", headers=_headers(env))
        assert response.status_code == 200
        assert response.json()["consents"] == []

    def test_put_then_get_round_trip(self, env):
        client = env["client"]
        put = client.put("/auth/consents", headers=_headers(env), json={
            "consents": [
                {"key": "consent_cloud", "granted": True, "version": "consents_v0.1-draft"},
                {"key": "consent_store", "granted": False, "version": "consents_v0.1-draft"},
            ]
        })
        assert put.status_code == 200
        got = client.get("/auth/consents", headers=_headers(env)).json()["consents"]
        cloud = [c for c in got if c["key"] == "consent_cloud"][0]
        store = [c for c in got if c["key"] == "consent_store"][0]
        assert cloud["granted"] is True
        assert store["granted"] is False
        assert cloud["version"] == "consents_v0.1-draft"
        assert cloud["at"]

    def test_put_requires_auth(self, accounts):
        app = create_app(accounts_store=accounts)
        with TestClient(app, base_url="https://testserver") as client:
            response = client.put("/auth/consents", json={"consents": []})
            assert response.status_code == 401

    def test_put_rejects_unknown_keys(self, env):
        response = env["client"].put("/auth/consents", headers=_headers(env), json={
            "consents": [{"key": "evil_key", "granted": True, "version": "x"}]
        })
        assert response.status_code == 422

    def test_deletion_removes_consents(self, env):
        client = env["client"]
        client.put("/auth/consents", headers=_headers(env), json={
            "consents": [{"key": "consent_cloud", "granted": True, "version": "v"}]
        })
        client.post("/auth/me/delete", headers=_headers(env),
                    json={"password": "GutesPasswort!23"})
        # The user row is gone; the consent rows went with the cascade.
        rows = env["accounts"].connect().execute(
            "SELECT COUNT(*) c FROM consent_choices").fetchone()["c"]
        assert rows == 0
