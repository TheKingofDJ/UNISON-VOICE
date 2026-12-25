"""Accounts store: users, invitations, sessions, reset codes, audit log.

Plain SQL on SQLite for the prototype (portable to PostgreSQL later). The
accounts DB is separate from every user-content store by design — admin
tables never join audio, transcripts, glossaries or corrections.
"""
import sqlite3
from datetime import datetime, timedelta, timezone

from app.auth.passwords import hash_password, new_token, sha256_hex

SESSION_TTL = timedelta(hours=12)          # sliding
SESSION_MAX_AGE = timedelta(days=7)        # absolute
ADMIN_SESSION_TTL = timedelta(minutes=15)
RESET_CODE_TTL = timedelta(hours=24)
INVITE_TTL = timedelta(days=30)


def _now() -> datetime:
    return datetime.now(timezone.utc)


class AccountsStore:
    def __init__(self, db_path: str) -> None:
        self.db_path = db_path
        self._conn: sqlite3.Connection | None = None
        # Injectable clock for expiry tests.
        self.clock = _now

    def connect(self) -> sqlite3.Connection:
        if self._conn is None:
            self._conn = sqlite3.connect(self.db_path, check_same_thread=False)
            self._conn.row_factory = sqlite3.Row
            self._conn.execute("PRAGMA foreign_keys = ON")
        return self._conn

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
        return dict(row) if row else None

    def get_user_by_id(self, user_id: int) -> dict | None:
        row = self.connect().execute(
            "SELECT * FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        return dict(row) if row else None

    def set_password(self, user_id: int, password: str) -> None:
        db = self.connect()
        db.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (hash_password(password), user_id),
        )
        db.commit()

    def deactivate_user(self, user_id: int) -> None:
        db = self.connect()
        db.execute("UPDATE users SET active = 0 WHERE id = ?", (user_id,))
        db.commit()
        self.revoke_all_sessions(user_id)

    def delete_user(self, user_id: int) -> None:
        """GDPR cascade: user row, sessions, reset codes. Content stores are
        separate and keyed by user_id — they are deleted by the same cascade
        when they exist (personal models, Phase 4)."""
        db = self.connect()
        db.execute("DELETE FROM sessions WHERE user_id = ?", (user_id,))
        db.execute("DELETE FROM reset_codes WHERE username IN "
                   "(SELECT username FROM users WHERE id = ?)", (user_id,))
        db.execute("DELETE FROM users WHERE id = ?", (user_id,))
        db.commit()

    # -- invitations ------------------------------------------------------

    def create_invitation(self, code: str, created_by: int) -> None:
        db = self.connect()
        db.execute(
            "INSERT INTO invitations (code_hash, created_by, created_at, expires_at) VALUES (?,?,?,?)",
            (sha256_hex(code), created_by, self.clock().isoformat(),
             (self.clock() + INVITE_TTL).isoformat()),
        )
        db.commit()

    def consume_invitation(self, code: str) -> int | None:
        """Marks the invitation used and returns the inviting admin's id."""
        db = self.connect()
        row = db.execute(
            "SELECT * FROM invitations WHERE code_hash = ?", (sha256_hex(code),)
        ).fetchone()
        if row is None or row["used_by"] is not None:
            return None
        if datetime.fromisoformat(row["expires_at"]) < self.clock():
            return None
        # used_by is filled by the signup flow with the new user's id.
        db.commit()
        return row["created_by"]

    def mark_invitation_reissuable(self, username: str) -> None:
        """After account deletion the slot can be re-issued."""
        db = self.connect()
        db.execute(
            "UPDATE invitations SET used_by = NULL WHERE used_by = "
            "(SELECT id FROM users WHERE username = ?)", (username,),
        )
        db.commit()

    # -- sessions ---------------------------------------------------------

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
        db = self.connect()
        row = db.execute(
            "SELECT * FROM reset_codes WHERE code_hash = ? AND username = ?",
            (sha256_hex(code), username),
        ).fetchone()
        if row is None or row["used"] or datetime.fromisoformat(row["expires_at"]) < self.clock():
            return False
        db.execute("UPDATE reset_codes SET used = 1 WHERE code_hash = ?", (row["code_hash"],))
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
        db.execute("UPDATE users SET totp_secret = ? WHERE id = ?", (secret, user_id))
        db.commit()
