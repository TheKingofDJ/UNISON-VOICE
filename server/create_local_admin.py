"""Create the first admin and a test user locally — NO passwords in git or chat.

Run from server/ with the venv:
    .venv\\Scripts\\python create_local_admin.py

Passwords are generated with secrets and printed to YOUR terminal only;
nothing is written to the repo, the DB stores only Argon2id hashes.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))

from app.auth.passwords import new_token, sha256_hex  # noqa: E402
from app.auth.store import AccountsStore  # noqa: E402


def main() -> None:
    db_path = Path(__file__).resolve().parent / "data" / "accounts.db"
    db_path.parent.mkdir(parents=True, exist_ok=True)
    store = AccountsStore(str(db_path))
    store.init_schema()

    admin_pw = new_token()  # 256-bit, printed once
    admin_id = store.create_user("admin", admin_pw, role="admin")
    secret = new_token()[:32]
    store.set_totp_secret(admin_id, secret)

    user_pw = new_token()
    invite = new_token()[:16]
    store.create_invitation(invite, created_by=admin_id)
    user_id = store.create_user("pilot01", user_pw)
    store.connect().execute(
        "UPDATE invitations SET used_by = ? WHERE code_hash = ?",
        (user_id, sha256_hex(invite)),
    )
    store.connect().commit()

    print("=" * 60)
    print("ADMIN   username: admin")
    print("ADMIN   password: " + admin_pw)
    print("ADMIN   TOTP secret (base32): " + secret)
    print("  -> add it to your authenticator app (e.g. Aegis, Google")
    print("     Authenticator: '+' -> enter setup key -> paste secret).")
    print("USER    username: pilot01")
    print("USER    password: " + user_pw)
    print("=" * 60)
    print("These are shown ONCE. The DB stores only Argon2id hashes.")


if __name__ == "__main__":
    main()
