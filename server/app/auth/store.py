"""Accounts store: users, invitations, sessions, reset codes, audit log.

Plain SQL on SQLite for the prototype (portable to PostgreSQL later). The
accounts DB is separate from every user-content store by design — admin
tables never join audio, transcripts, glossaries or corrections.
"""
import os
import sqlite3
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path

from app.auth.passwords import hash_password, new_token, sha256_hex

SESSION_TTL = timedelta(hours=12)          # sliding
SESSION_MAX_AGE = timedelta(days=7)        # absolute
ADMIN_SESSION_TTL = timedelta(minutes=15)
RESET_CODE_TTL = timedelta(hours=24)
INVITE_TTL = timedelta(days=30)


def _now() -> datetime:
    return datetime.now(timezone.utc)


class AccountsStore:
    def __init__(self, db_path: str, key_dir: str | None = None) -> None:
        self.db_path = db_path
        self._conn: sqlite3.Connection | None = None
        # Injectable clock for expiry tests.
        self.clock = _now
        # TOTP secrets are encrypted at rest; the key lives in a sidecar file
        # OUTSIDE the database (compromise of accounts.db alone is not enough).
        self._key_dir = Path(key_dir) if key_dir else Path(db_path).parent
        self._fernet = None

    def _crypto(self):
        if self._fernet is None:
            from cryptography.fernet import Fernet
            key_file = self._key_dir / "totp.key"
            if key_file.exists():
                key = key_file.read_bytes()
            else:
                key = Fernet.generate_key()
                key_file.write_bytes(key)
            self._fernet = Fernet(key)
        return self._fernet

    def _encrypt(self, value: str) -> str:
        return self._crypto().encrypt(value.encode()).decode()

    def _decrypt(self, value: str) -> str:
        return self._crypto().decrypt(value.encode()).decode()

    def connect(self) -> sqlite3.Connection:
        if self._conn is None:
            self._conn = sqlite3.connect(self.db_path, check_same_thread=False)
            self._conn.row_factory = sqlite3.Row
            self._conn.execute("PRAGMA foreign_keys = ON")
        return self._conn

    @contextmanager
    def _exclusive_transaction(self):
        """Check-then-change as ONE transaction, on its own connection.

        The shared connection cannot give that: any other thread's commit or
        rollback would end the transaction halfway. BEGIN IMMEDIATE takes the
        write lock before the check runs, so it also holds across processes.
        """
        db = sqlite3.connect(self.db_path, isolation_level=None)
        try:
            db.row_factory = sqlite3.Row
            db.execute("PRAGMA foreign_keys = ON")
            db.execute("BEGIN IMMEDIATE")
            try:
                yield db
            except BaseException:
                db.execute("ROLLBACK")
                raise
            db.execute("COMMIT")
        finally:
            db.close()

    def init_schema(self) -> None:
        db = self.connect()
        db.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY,
                username TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL,
                role TEXT NOT NULL DEFAULT 'user',
                active INTEGER NOT NULL DEFAULT 1,
                totp_secret TEXT,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS invitations (
                id INTEGER PRIMARY KEY,
                code_hash TEXT UNIQUE NOT NULL,
                created_by INTEGER NOT NULL,
                created_at TEXT NOT NULL,
                used_by INTEGER,
                expires_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS sessions (
                token_hash TEXT PRIMARY KEY,
                user_id INTEGER NOT NULL,
                created_at TEXT NOT NULL,
                last_seen TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                revoked INTEGER NOT NULL DEFAULT 0,
                admin_verified_until TEXT
            );
            CREATE TABLE IF NOT EXISTS reset_codes (
                code_hash TEXT PRIMARY KEY,
                username TEXT NOT NULL,
                created_at TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                used INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE IF NOT EXISTS audit (
                id INTEGER PRIMARY KEY,
                at TEXT NOT NULL,
                action TEXT NOT NULL,
                actor TEXT NOT NULL,
                detail TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS consent_choices (
                user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                key TEXT NOT NULL,
                granted INTEGER NOT NULL,
                version TEXT NOT NULL,
                at TEXT NOT NULL,
                PRIMARY KEY (user_id, key)
            );
            """
        )
        db.commit()

    # -- users ------------------------------------------------------------

    def create_user(self, username: str, password: str, role: str = "user") -> int:
        db = self.connect()
        cur = db.execute(
            "INSERT INTO users (username, password_hash, role, created_at) VALUES (?,?,?,?)",
            (username, hash_password(password), role, self.clock().isoformat()),
        )
        db.commit()
        return cur.lastrowid

    def get_user(self, username: str) -> dict | None:
        row = self.connect().execute(
            "SELECT * FROM users WHERE username = ?", (username,)
        ).fetchone()
        if row is None:
            return None
        user = dict(row)
        if user.get("totp_secret"):
            user["totp_secret"] = self._decrypt(user["totp_secret"])
        return user

    def get_user_by_id(self, user_id: int) -> dict | None:
        row = self.connect().execute(
            "SELECT * FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        if row is None:
            return None
        user = dict(row)
        if user.get("totp_secret"):
            user["totp_secret"] = self._decrypt(user["totp_secret"])
        return user

    def set_password(self, user_id: int, password: str) -> None:
        db = self.connect()
        db.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (hash_password(password), user_id),
        )
        db.commit()

    def deactivate_user(self, user_id: int) -> None:
        with self._exclusive_transaction() as db:
            self._guard_last_admin(db, user_id)
            db.execute("UPDATE users SET active = 0 WHERE id = ?", (user_id,))
            db.execute("UPDATE sessions SET revoked = 1 WHERE user_id = ?", (user_id,))

    def list_invitations(self) -> list[dict]:
        rows = self.connect().execute(
            "SELECT id, created_at, expires_at, used_by IS NOT NULL AS used FROM invitations"
        ).fetchall()
        return [dict(r) for r in rows]

    def revoke_invitation(self, invitation_id: int) -> None:
        db = self.connect()
        db.execute("DELETE FROM invitations WHERE id = ?", (invitation_id,))
        db.commit()

    def list_users(self) -> list[dict]:
        rows = self.connect().execute(
            "SELECT username, role, active, created_at FROM users"
        ).fetchall()
        return [dict(r) for r in rows]

    def delete_user(self, user_id: int) -> None:
        """GDPR cascade: user row, sessions, reset codes. Content stores are
        separate and keyed by user_id — they are deleted by the same cascade
        when they exist (personal models, Phase 4)."""
        with self._exclusive_transaction() as db:
            self._guard_last_admin(db, user_id)
            # Re-issue the invitation slot BEFORE the user row disappears (the
            # subquery resolves the username).
            db.execute(
                "UPDATE invitations SET used_by = NULL WHERE used_by = "
                "(SELECT id FROM users WHERE id = ?)", (user_id,))
            db.execute("DELETE FROM sessions WHERE user_id = ?", (user_id,))
            db.execute("DELETE FROM reset_codes WHERE username IN "
                       "(SELECT username FROM users WHERE id = ?)", (user_id,))
            db.execute("DELETE FROM consent_choices WHERE user_id = ?", (user_id,))
            db.execute("DELETE FROM users WHERE id = ?", (user_id,))

    # -- consent choices ---------------------------------------------------

    ALLOWED_CONSENT_KEYS = (
        "consent_cloud", "consent_store", "consent_recordings", "consent_shared_model",
    )

    def set_consents(self, user_id: int, choices: list[dict]) -> None:
        db = self.connect()
        for c in choices:
            db.execute(
                "INSERT INTO consent_choices (user_id, key, granted, version, at) "
                "VALUES (?,?,?,?,?) ON CONFLICT(user_id, key) DO UPDATE SET "
                "granted=excluded.granted, version=excluded.version, at=excluded.at",
                (user_id, c["key"], 1 if c["granted"] else 0, c["version"],
                 self.clock().isoformat()),
            )
        db.commit()

    def get_consents(self, user_id: int) -> list[dict]:
        rows = self.connect().execute(
            "SELECT key, granted, version, at FROM consent_choices "
            "WHERE user_id = ? ORDER BY key", (user_id,)).fetchall()
        return [{"key": r["key"], "granted": bool(r["granted"]),
                 "version": r["version"], "at": r["at"]} for r in rows]

    @staticmethod
    def _guard_last_admin(db: sqlite3.Connection, user_id: int) -> None:
        """Only meaningful inside the transaction that makes the change."""
        row = db.execute(
            "SELECT role, active FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        if row is None or row["role"] != "admin" or not row["active"]:
            return
        others = db.execute(
            "SELECT COUNT(*) c FROM users WHERE role = 'admin' AND active = 1 AND id != ?",
            (user_id,),
        ).fetchone()["c"]
        if others == 0:
            raise ValueError("last_admin")

    # -- invitations ------------------------------------------------------

    def create_invitation(self, code: str, created_by: int) -> None:
        db = self.connect()
        db.execute(
            "INSERT INTO invitations (code_hash, created_by, created_at, expires_at) VALUES (?,?,?,?)",
            (sha256_hex(code), created_by, self.clock().isoformat(),
             (self.clock() + INVITE_TTL).isoformat()),
        )
        db.commit()

    def signup_with_invitation(self, username: str, password: str,
                               code: str) -> int | str:
        """Atomic: consume the invite and create the user in ONE transaction.
        Returns the new user id, or the rejection reason string."""
        db = self.connect()
        try:
            row = db.execute(
                "SELECT * FROM invitations WHERE code_hash = ?", (sha256_hex(code),)
            ).fetchone()
            if (row is None or row["used_by"] is not None
                    or datetime.fromisoformat(row["expires_at"]) < self.clock()):
                db.rollback()
                return "invalid_invite"
            if self.get_user(username) is not None:
                db.rollback()
                return "username_taken"
            now = self.clock()
            cur = db.execute(
                "INSERT INTO users (username, password_hash, role, created_at) VALUES (?,?,?,?)",
                (username, hash_password(password), "user", now.isoformat()),
            )
            user_id = cur.lastrowid
            claimed = db.execute(
                "UPDATE invitations SET used_by = ? WHERE id = ? AND used_by IS NULL",
                (user_id, row["id"]),
            )
            if claimed.rowcount != 1:
                db.rollback()
                return "invalid_invite"
            db.commit()
            return user_id
        except sqlite3.IntegrityError:
            db.rollback()
            return "username_taken"

    def create_session(self, user_id: int) -> str:
        token = new_token()
        db = self.connect()
        now = self.clock()
        db.execute(
            "INSERT INTO sessions (token_hash, user_id, created_at, last_seen, expires_at) VALUES (?,?,?,?,?)",
            (sha256_hex(token), user_id, now.isoformat(), now.isoformat(),
             (now + SESSION_TTL).isoformat()),
        )
        db.commit()
        return token

    def resolve_session(self, token: str) -> dict | None:
        """Returns the user dict for a live session; None otherwise.
        Sliding expiry: extends last_seen/expires_at up to the absolute age."""
        db = self.connect()
        row = db.execute(
            "SELECT * FROM sessions WHERE token_hash = ?", (sha256_hex(token),)
        ).fetchone()
        if row is None or row["revoked"]:
            return None
        now = self.clock()
        if datetime.fromisoformat(row["expires_at"]) < now:
            return None
        if datetime.fromisoformat(row["created_at"]) + SESSION_MAX_AGE < now:
            return None
        user = self.get_user_by_id(row["user_id"])
        if user is None or not user["active"]:
            return None
        new_expiry = min(
            now + SESSION_TTL,
            datetime.fromisoformat(row["created_at"]) + SESSION_MAX_AGE,
        )
        db.execute(
            "UPDATE sessions SET last_seen = ?, expires_at = ? WHERE token_hash = ?",
            (now.isoformat(), new_expiry.isoformat(), row["token_hash"]),
        )
        db.commit()
        return user

    def revoke_session(self, token: str) -> None:
        db = self.connect()
        db.execute("UPDATE sessions SET revoked = 1 WHERE token_hash = ?", (sha256_hex(token),))
        db.commit()

    def revoke_all_sessions(self, user_id: int) -> None:
        db = self.connect()
        db.execute("UPDATE sessions SET revoked = 1 WHERE user_id = ?", (user_id,))
        db.commit()

    def expire_all_sessions_now(self) -> None:
        """Test helper: force every session past its expiry."""
        db = self.connect()
        db.execute("UPDATE sessions SET expires_at = ?", (_now().isoformat(),))
        db.commit()

    def set_admin_verified(self, token: str) -> None:
        db = self.connect()
        db.execute(
            "UPDATE sessions SET admin_verified_until = ? WHERE token_hash = ?",
            ((self.clock() + ADMIN_SESSION_TTL).isoformat(), sha256_hex(token)),
        )
        db.commit()

    def admin_verified(self, token: str) -> bool:
        row = self.connect().execute(
            "SELECT admin_verified_until FROM sessions WHERE token_hash = ?",
            (sha256_hex(token),),
        ).fetchone()
        if row is None or row["admin_verified_until"] is None:
            return False
        return datetime.fromisoformat(row["admin_verified_until"]) >= self.clock()

    # -- reset codes --------------------------------------------------------

    def issue_reset_code(self, username: str) -> str:
        code = new_token()
        db = self.connect()
        now = self.clock()
        db.execute(
            "INSERT INTO reset_codes (code_hash, username, created_at, expires_at) VALUES (?,?,?,?)",
            (sha256_hex(code), username, now.isoformat(), (now + RESET_CODE_TTL).isoformat()),
        )
        db.commit()
        return code

    def consume_reset_code(self, username: str, code: str) -> bool:
        """Atomic: marks the code used in the same statement that checks it
        (conditional UPDATE), so concurrent resets cannot share one code.
        Also invalidates every OTHER outstanding code for the username."""
        db = self.connect()
        now = self.clock().isoformat()
        cursor = db.execute(
            "UPDATE reset_codes SET used = 1 WHERE code_hash = ? AND username = ? "
            "AND used = 0 AND expires_at > ?",
            (sha256_hex(code), username, now),
        )
        db.commit()
        if cursor.rowcount != 1:
            return False
        db.execute("UPDATE reset_codes SET used = 1 WHERE username = ? AND used = 0",
                   (username,))
        db.commit()
        return True

    # -- audit (append-only) ------------------------------------------------

    def audit(self, action: str, actor: str, detail: str = "") -> None:
        db = self.connect()
        db.execute(
            "INSERT INTO audit (at, action, actor, detail) VALUES (?,?,?,?)",
            (self.clock().isoformat(), action, actor, detail),
        )
        db.commit()

    def audit_entries(self) -> list[dict]:
        rows = self.connect().execute(
            "SELECT * FROM audit ORDER BY id DESC"
        ).fetchall()
        return [dict(r) for r in rows]

    # -- counts (admin health) ----------------------------------------------

    def counts(self) -> dict:
        db = self.connect()
        return {
            "users": db.execute("SELECT COUNT(*) c FROM users").fetchone()["c"],
            "active_sessions": db.execute(
                "SELECT COUNT(*) c FROM sessions WHERE revoked = 0 AND expires_at > ?",
                (self.clock().isoformat(),),
            ).fetchone()["c"],
        }

    def set_totp_secret(self, user_id: int, secret: str) -> None:
        db = self.connect()
        db.execute("UPDATE users SET totp_secret = ? WHERE id = ?",
                   (self._encrypt(secret), user_id))
        db.commit()
