
"""Regression tests for the Phase 3 security-review findings."""
import pyotp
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
def admin_env(accounts):
    accounts.create_user("admin", "Sup3rSecret!2026", role="admin")
    accounts.create_invitation("INVITECODE12345", created_by=1)
    app = create_app(accounts_store=accounts)
    with TestClient(app, base_url="https://testserver") as client:
        login = client.post("/auth/login", headers={"X-Client": "mobile"}, json={
            "username": "admin", "password": "Sup3rSecret!2026"})
        token = login.json()["session_token"]
        headers = {"X-Session-Token": token}
        enrolled = client.post("/admin/totp/enroll", headers=headers, json={}).json()
        secret = enrolled["secret"]
        code = pyotp.TOTP(secret).now()
        verified = client.post("/auth/totp", json={"code": code}, headers=headers)
        assert verified.status_code == 200
        yield {"client": client, "accounts": accounts, "headers": headers,
               "secret": secret}


class TestTotpHardening:
    def test_reenroll_never_returns_existing_secret(self, admin_env):
        client, headers = admin_env["client"], admin_env["headers"]
        response = client.post("/admin/totp/enroll", headers=headers)
        assert response.status_code == 409, "re-enrollment must not leak the enrolled secret"

    def test_reenroll_with_valid_current_code_rotates(self, admin_env):
        client, accounts, headers, secret = (
            admin_env["client"], admin_env["accounts"],
            admin_env["headers"], admin_env["secret"])
        current = pyotp.TOTP(secret).now()
        response = client.post("/admin/totp/enroll",
                               headers=headers, json={"current_code": current})
        assert response.status_code == 200
        new_secret = response.json()["secret"]
        assert new_secret != secret

    def test_user_role_cannot_verify_totp(self, accounts, admin_env):
        accounts.create_invitation("INVITEUSER999", created_by=1)
        client = admin_env["client"]
        signup = client.post("/auth/signup", headers={"X-Client": "mobile"}, json={
            "username": "pilot01", "password": "GutesPasswort!23",
            "invite_code": "INVITEUSER999", "adult": True})
        token = signup.json()["session_token"]
        # Even with admin_verified_until forged onto the session, the role
        # check must fail.
        accounts.connect().execute(
            "UPDATE sessions SET admin_verified_until = '2099-01-01T00:00:00+00:00' "
            "WHERE token_hash = ?", (__import__("hashlib").sha256(token.encode()).hexdigest(),))
        accounts.connect().commit()
        response = client.get("/admin/users", headers={"X-Session-Token": token})
        assert response.status_code == 403

    def test_totp_rate_limited(self, admin_env):
        client, headers = admin_env["client"], admin_env["headers"]
        for _ in range(5):
            client.post("/auth/totp", json={"code": "000000"}, headers=headers)
        sixth = client.post("/auth/totp", json={"code": "000000"}, headers=headers)
        assert sixth.status_code == 429


class TestSelfDeleteHardening:
    def test_self_delete_password_check_rate_limited(self, admin_env):
        client, headers = admin_env["client"], admin_env["headers"]
        for _ in range(5):
            client.post("/auth/me/delete", headers=headers,
                        json={"password": "Falsch!12345678"})
        sixth = client.post("/auth/me/delete", headers=headers,
                            json={"password": "Sup3rSecret!2026"})
        assert sixth.status_code == 429


class TestSessionCap:
    def test_sliding_expiry_never_exceeds_7_day_absolute_age(self, accounts):
        accounts.create_user("pilot01", "GutesPasswort!23")
        token = accounts.create_session(1)
        # Simulate a session created 8 days ago that was kept alive by sliding.
        old = (accounts.clock() - __import__("datetime").timedelta(days=8)).isoformat()
        accounts.connect().execute(
            "UPDATE sessions SET created_at = ? WHERE token_hash = ?",
            (old, __import__("hashlib").sha256(token.encode()).hexdigest()))
        accounts.connect().commit()
        assert accounts.resolve_session(token) is None, "7-day absolute age must reject sliding sessions"


class TestLastAdminGuard:
    def test_cannot_delete_or_deactivate_the_last_admin(self, accounts, admin_env):
        client, headers = admin_env["client"], admin_env["headers"]
        admin = accounts.get_user("admin")
        deleted = client.delete(f"/admin/users/{admin['id']}", headers=headers)
        assert deleted.status_code == 409
        deactivated = client.post(f"/admin/users/{admin['id']}/deactivate",
                                  headers=headers)
        assert deactivated.status_code == 409
        assert accounts.get_user("admin") is not None

    def test_second_admin_can_be_deleted(self, accounts, admin_env):
        accounts.create_user("admin2", "Sup3rSecret!2026", role="admin")
        client, headers = admin_env["client"], admin_env["headers"]
        admin2 = accounts.get_user("admin2")
        deleted = client.delete(f"/admin/users/{admin2['id']}", headers=headers)
        assert deleted.status_code == 204
        assert accounts.get_user("admin2") is None
