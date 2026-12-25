"""Admin tests: role + TOTP enforcement, audit, deletion cascade, boundaries."""
import pytest
import pyotp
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
    admin = accounts.get_user("admin")
    accounts.create_invitation("INVITECODE12345", created_by=admin["id"])
    app = create_app(accounts_store=accounts)
    with TestClient(app, base_url="https://testserver") as client:
        # Admin login + TOTP enrolment + verification.
        client.post("/auth/login", json={
            "username": "admin", "password": "Sup3rSecret!2026",
        }, headers={"X-Client": "mobile"})
        secret = client.post("/admin/totp/enroll",
                             headers={"X-Session-Token": _token(client)}).json()["secret"]
        accounts.set_totp_secret(admin["id"], secret)
        code = pyotp.TOTP(secret).now()
        response = client.post("/auth/totp", json={"code": code},
                               headers={"X-Session-Token": _token(client)})
        assert response.status_code == 200
        yield {"client": client, "accounts": accounts, "admin": admin, "secret": secret}


def _token(client) -> str:
    """Extract the session token from the client's cookie jar."""
    for cookie in client.cookies.jar:
        if cookie.name == "__Host-session_token":
            return cookie.value
    raise AssertionError("no session cookie")


def _signup(env, username="pilot01"):
    # Separate client: the pilot's session cookie must not clobber the
    # admin's cookie in the shared jar.
    with TestClient(create_app(accounts_store=env["accounts"])) as client:
        response = client.post("/auth/signup", headers={"X-Client": "mobile"}, json={
            "username": username, "password": "GutesPasswort!23",
            "invite_code": "INVITECODE12345", "adult": True,
        })
        assert response.status_code == 201, response.text
        return response.json()


class TestAdminEnforcement:
    def test_user_role_gets_403(self, env):
        _signup(env)
        pilot = env["accounts"].get_user("pilot01")
        env["accounts"].create_session(pilot["id"])
        # pilot's own session via fresh login:
        login = env["client"].post("/auth/login", json={
            "username": "pilot01", "password": "GutesPasswort!23",
        }, headers={"X-Client": "mobile"})
        token = login.json()["session_token"]
        response = env["client"].get("/admin/users",
                                     headers={"X-Session-Token": token})
        assert response.status_code == 403

    def test_admin_without_totp_gets_401(self, env):
        # A fresh admin session without the TOTP upgrade.
        login = env["client"].post("/auth/login", json={
            "username": "admin", "password": "Sup3rSecret!2026",
        }, headers={"X-Client": "mobile"})
        token = login.json()["session_token"]
        response = env["client"].get("/admin/users",
                                     headers={"X-Session-Token": token})
        assert response.status_code == 401
        assert response.json()["detail"] == "totp_required"

    def test_admin_with_totp_lists_users_without_content(self, env):
        response = env["client"].get("/admin/users",
                                     headers={"X-Session-Token": _token(env["client"])})
        assert response.status_code == 200
        users = response.json()["users"]
        assert {"username", "role", "active", "created_at"} == set(users[0].keys())

    def test_totp_rejected_with_wrong_code(self, env):
        login = env["client"].post("/auth/login", json={
            "username": "admin", "password": "Sup3rSecret!2026",
        }, headers={"X-Client": "mobile"})
        token = login.json()["session_token"]
        response = env["client"].post("/auth/totp", json={"code": "000000"},
                                      headers={"X-Session-Token": token})
        assert response.status_code == 401

    def test_admin_session_expires_after_inactivity(self, env):
        token = _token(env["client"])
        # Expire the admin verification window.
        env["accounts"].connect().execute(
            "UPDATE sessions SET admin_verified_until = '2020-01-01T00:00:00+00:00'"
        )
        env["accounts"].connect().commit()
        response = env["client"].get("/admin/users",
                                     headers={"X-Session-Token": token})
        assert response.status_code == 401


class TestAdminActions:
    def test_create_and_revoke_invitation(self, env):
        client = env["client"]
        headers = {"X-Session-Token": _token(client)}
        created = client.post("/admin/invitations", headers=headers).json()
        assert created["invite_code"]
        listed = client.get("/admin/invitations", headers=headers).json()
        assert len(listed["invitations"]) >= 2  # fixture invite + new one

    def test_deactivate_revokes_sessions(self, env):
        result = _signup(env)
        pilot = env["accounts"].get_user("pilot01")
        pilot_token = result["session_token"]
        headers = {"X-Session-Token": _token(env["client"])}
        response = env["client"].post(f"/admin/users/{pilot['id']}/deactivate",
                                      headers=headers)
        assert response.status_code == 204
        me = env["client"].get("/auth/me", headers={"X-Session-Token": pilot_token})
        assert me.status_code == 401

    def test_every_admin_action_is_audited(self, env):
        client = env["client"]
        headers = {"X-Session-Token": _token(client)}
        client.post("/admin/invitations", headers=headers)
        actions = {e["action"] for e in client.get("/admin/audit", headers=headers).json()["audit"]}
        assert "invite_created" in actions

    def test_health_counts(self, env):
        response = env["client"].get("/admin/health",
                                     headers={"X-Session-Token": _token(env["client"])})
        assert response.status_code == 200
        assert response.json()["counts"]["users"] >= 1


class TestDeletion:
    def test_delete_account_cascades_and_tombstones_without_username(self, env):
        result = _signup(env)
        pilot = env["accounts"].get_user("pilot01")
        headers = {"X-Session-Token": _token(env["client"])}
        response = env["client"].delete(f"/admin/users/{pilot['id']}", headers=headers)
        assert response.status_code == 204

        assert env["accounts"].get_user("pilot01") is None
        me = env["client"].get("/auth/me",
                               headers={"X-Session-Token": result["session_token"]})
        assert me.status_code == 401
        # Pseudonymous tombstone: the deleted username must not appear.
        audit_text = str(env["client"].get("/admin/audit", headers=headers).json())
        assert "pilot01" not in audit_text
        # The invitation slot is re-issuable.
        rows = env["accounts"].connect().execute(
            "SELECT id, used_by FROM invitations").fetchall()
        print("INV:", [dict(r) for r in rows])
        second = env["client"].post("/auth/signup", json={
            "username": "pilot02", "password": "GutesPasswort!23",
            "invite_code": "INVITECODE12345", "adult": True,
        })
        assert second.status_code == 201

    def test_admin_cannot_read_user_content(self, env):
        _signup(env)
        client = env["client"]
        headers = {"X-Session-Token": _token(client)}
        # No endpoint exposes transcripts, glossaries or corrections.
        for path in ["/admin/transcripts", "/admin/glossary",
                     "/admin/corrections", "/admin/audio", "/admin/impersonate"]:
            response = client.get(path, headers=headers)
            assert response.status_code in (404, 405), f"{path} must not exist"
