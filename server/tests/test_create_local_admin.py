"""create_local_admin: valid base32 TOTP secret, idempotent re-run, --reset-totp."""
import pytest
from fastapi.testclient import TestClient

import create_local_admin
from app.main import create_app
from app.auth.store import AccountsStore


@pytest.fixture()
def db(tmp_path):
    store = AccountsStore(str(tmp_path / "accounts.db"))
    store.init_schema()
    return store


def _login_and_verify_totp(store, tmp_path):
    app = create_app(accounts_store=store)
    with TestClient(app, base_url="https://testserver") as client:
        # The printed password is gone; log in via the store hash is not
        # possible — instead verify the secret against the /auth/totp path
        # by signing in with a session created the way the script's user
        # flow does: login needs the password, so re-derive it from the
        # script's return value instead.
        admin = store.get_user("admin")
        import pyotp
        secret = store.get_user("admin")["totp_secret"]
        assert pyotp.TOTP(secret).now()  # valid base32 -> code generates
        return admin, secret


def test_admin_totp_secret_is_valid_base32_and_totp_accepts_code(db, tmp_path, monkeypatch):
    import pyotp
    password = create_local_admin.main(db_path=tmp_path / "accounts.db")
    store = db
    secret = store.get_user("admin")["totp_secret"]
    # base32 alphabet check (A-Z, 2-7, padding)
    import re
    assert re.fullmatch(r"[A-Z2-7]+=*", secret), secret
    code = pyotp.TOTP(secret).now()
    # The stored secret must generate a code /auth/totp accepts.
    app = create_app(accounts_store=store)
    with TestClient(app, base_url="https://testserver") as client:
        response = client.post("/auth/login", headers={"X-Client": "mobile"}, json={
            "username": "admin", "password": password,
        })
        assert response.status_code == 200
        token = response.json()["session_token"]
        verify = client.post("/auth/totp",
                             headers={"X-Session-Token": token},
                             json={"code": code})
        assert verify.status_code == 200, verify.text


def test_rerun_without_reset_does_not_crash(db, tmp_path):
    create_local_admin.main(db_path=tmp_path / "accounts.db")
    secret_before = db.get_user("admin")["totp_secret"]
    create_local_admin.main(db_path=tmp_path / "accounts.db")
    assert db.get_user("admin")["totp_secret"] == secret_before


def test_reset_totp_replaces_secret_and_revokes_sessions(db, tmp_path):
    create_local_admin.main(db_path=tmp_path / "accounts.db")
    old_secret = db.get_user("admin")["totp_secret"]
    admin_id = db.get_user("admin")["id"]
    token = db.create_session(admin_id)

    create_local_admin.main(db_path=tmp_path / "accounts.db", reset_totp=True)

    assert db.get_user("admin")["totp_secret"] != old_secret
    assert db.resolve_session(token) is None, "admin sessions revoked"
