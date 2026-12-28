"""Auth tests: invite signup, Argon2id, sessions, rate limits (Phase 3)."""
import time

import pytest
from fastapi.testclient import TestClient

from app.auth.passwords import hash_password
from app.main import create_app
from app.auth.store import AccountsStore


@pytest.fixture()
def accounts(tmp_path):
    store = AccountsStore(str(tmp_path / "accounts.db"))
    store.init_schema()
    return store


@pytest.fixture()
def admin(accounts):
    accounts.create_user("admin", "Sup3rSecret!2026", role="admin")
    return accounts.get_user("admin")


@pytest.fixture()
def client(accounts, admin):
    accounts.create_invitation("INVITECODE12345", created_by=admin["id"])
    app = create_app(accounts_store=accounts)
    with TestClient(app, base_url="https://testserver") as c:
        yield c


def invite(accounts, code="INVITECODE12345", admin_id=1):
    accounts.create_invitation(code, created_by=admin_id)
    return code


def signup(client, accounts, username="pilot01", password="GutesPasswort!23", code="INVITECODE12345"):
    return client.post("/auth/signup", headers={"X-Client": "mobile"}, json={
        "username": username, "password": password, "invite_code": code, "adult": True,
    })


class TestSignup:
    def test_signup_with_valid_invite_creates_user_and_session(self, client, accounts):
        response = signup(client, accounts)
        assert response.status_code == 201, response.text
        body = response.json()
        assert body["username"] == "pilot01"
        assert body["session_token"], "signup returns a session"

    def test_signup_requires_unused_invite(self, client, accounts):
        signup(client, accounts)
        second = signup(client, accounts, username="pilot02")
        assert second.status_code == 403
        assert second.json()["detail"] == "invalid_invite"

    def test_signup_requires_adult_confirmation(self, client, accounts):
        response = client.post("/auth/signup", json={
            "username": "pilot01", "password": "GutesPasswort!23",
            "invite_code": "INVITECODE12345", "adult": False,
        })
        assert response.status_code == 422

    def test_signup_rejects_short_password(self, client, accounts):
        response = signup(client, accounts, password="kurz12")
        assert response.status_code == 422

    def test_password_stored_as_argon2id(self, client, accounts):
        signup(client, accounts)
        user = accounts.get_user("pilot01")
        assert user["password_hash"].startswith("$argon2id$")

    def test_duplicate_username_rejected(self, client, accounts):
        signup(client, accounts)
        accounts.create_invitation("SECONDINVITE999", created_by=1)
        response = signup(client, accounts, code="SECONDINVITE999")
        assert response.status_code == 409


class TestLogin:
    def test_login_returns_session(self, client, accounts):
        signup(client, accounts)
        response = client.post("/auth/login", json={
            "username": "pilot01", "password": "GutesPasswort!23",
        }, headers={"X-Client": "mobile"})
        assert response.status_code == 200
        assert response.json()["session_token"]

    def test_wrong_password_uniform_error(self, client, accounts):
        signup(client, accounts)
        response = client.post("/auth/login", json={
            "username": "pilot01", "password": "FalschesPasswort!23",
        }, headers={"X-Client": "mobile"})
        assert response.status_code == 401
        assert response.json()["detail"] == "invalid_credentials"

    def test_unknown_user_same_error_as_wrong_password(self, client, accounts):
        response = client.post("/auth/login", json={
            "username": "nobody", "password": "Whatever!234",
        }, headers={"X-Client": "mobile"})
        assert response.status_code == 401
        assert response.json()["detail"] == "invalid_credentials"

    def test_login_rate_limited_after_five_attempts(self, client, accounts):
        signup(client, accounts)
        for _ in range(5):
            client.post("/auth/login", json={
                "username": "pilot01", "password": "FalschesPasswort!23",
            })
        sixth = client.post("/auth/login", json={
            "username": "pilot01", "password": "GutesPasswort!23",
        }, headers={"X-Client": "mobile"})
        assert sixth.status_code == 429
        assert sixth.json()["detail"] == "rate_limited"

    def test_hash_function_produces_argon2id(self):
        assert hash_password("x").startswith("$argon2id$")


class TestSessions:
    def test_me_resolves_valid_session(self, client, accounts):
        token = signup(client, accounts).json()["session_token"]
        response = client.get("/auth/me", headers={"X-Session-Token": token})
        assert response.status_code == 200
        assert response.json()["username"] == "pilot01"
        assert response.json()["role"] == "user"

    def test_logout_revokes_session(self, client, accounts):
        token = signup(client, accounts).json()["session_token"]
        client.post("/auth/logout", headers={"X-Session-Token": token})
        response = client.get("/auth/me", headers={"X-Session-Token": token})
        assert response.status_code == 401

    def test_expired_session_rejected(self, client, accounts):
        token = signup(client, accounts).json()["session_token"]
        # Time-travel: shift the session's expiry into the past.
        accounts.expire_all_sessions_now()
        response = client.get("/auth/me", headers={"X-Session-Token": token})
        assert response.status_code == 401

    def test_password_change_revokes_all_sessions(self, client, accounts):
        token = signup(client, accounts).json()["session_token"]
        client.post("/auth/reset", json={
            "username": "pilot01",
            "reset_code": accounts.issue_reset_code("pilot01"),
            "new_password": "NeuesPasswort!45",
        })
        response = client.get("/auth/me", headers={"X-Session-Token": token})
        assert response.status_code == 401

    def test_web_login_sets_httponly_cookie(self, client, accounts):
        signup(client, accounts)
        response = client.post("/auth/login", json={
            "username": "pilot01", "password": "GutesPasswort!23",
        }, headers={"X-Client": "mobile"})
        cookie_header = response.headers.get("set-cookie", "")
        assert "__Host-session_token=" in cookie_header
        assert "httponly" in cookie_header.lower()
        assert "samesite=strict" in cookie_header.lower()
        assert "secure" in cookie_header.lower()

    def test_cookie_carries_the_session(self, accounts, client):
        # Secure cookies are only stored by an https client — production runs
        # behind TLS 1.3, so the test client uses https too.
        from fastapi.testclient import TestClient
        with TestClient(create_app(accounts_store=accounts), base_url="https://testserver") as https_client:
            signup(https_client, accounts)
            https_client.post("/auth/login", json={
                "username": "pilot01", "password": "GutesPasswort!23",
            })
            response = https_client.get("/auth/me")  # cookie jar resends it
            assert response.status_code == 200


class TestSelfDeletion:
    def test_delete_me_requires_password_and_cascades(self, client, accounts):
        result = signup(client, accounts)
        token = result.json()["session_token"]
        headers = {"X-Session-Token": token}

        wrong = client.post("/auth/me/delete", headers=headers, json={"password": "Falsch!12345678"})
        assert wrong.status_code == 401

        ok = client.post("/auth/me/delete", headers=headers, json={"password": "GutesPasswort!23"})
        assert ok.status_code == 200
        assert accounts.get_user("pilot01") is None
        me = client.get("/auth/me", headers=headers)
        assert me.status_code == 401
        # Pseudonymous tombstone.
        audit_text = str(accounts.audit_entries())
        assert "pilot01" not in audit_text
