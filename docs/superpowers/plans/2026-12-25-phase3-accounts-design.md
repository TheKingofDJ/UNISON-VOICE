# Phase 3 — Accounts, Admin and Legal: Design

Date: 2026-12-25 · Status: draft, **waiting for approval** · Feeds the DPIA update
(threat-model.md §4) · Binding order unchanged: Zweckbestimmung > requirements >
Architecture v2.1/v3 notes > compliance.

## 1. Goals and non-goals

Invite-only accounts for adults 18+ so pilot users can keep their profile across
devices, with deletion that actually deletes. **Not** in this phase: real email
infrastructure, payments, multi-device sync of profiles, voice cloning.

## 2. Accounts

- **Identity**: username (unique, 3–32 chars) + password. No email required for the
  prototype — the team has no mail infrastructure; password reset works through
  admin-generated one-time codes (below). Email becomes a `users.email` nullable
  column for later.
- **Passwords**: Argon2id via `argon2-cffi` (pinned): m=64 MiB, t=3, p=4 (OWASP
  2024 guidance for interactive login). Minimum length 12 characters. Breached
  passwords are not checked (no external calls — privacy rule).
- **Invitations**: `invitations(id, code_hash, created_by, created_at, used_by,
  expires_at)`. Admin generates codes (random 16 chars, stored hashed). Signup
  requires a valid, unexpired, unused code and an 18+ confirmation checkbox. The
  invitation records the birth-year-18+ attestation, not a birth date (data
  minimisation).
- **Sessions**: random 32-byte token; the server stores only its SHA-256 hash
  (`sessions(token_hash, user_id, created_at, expires_at, revoked, last_seen)`).
  Lifetime 12 h sliding (max 7 d absolute). Revocation is immediate (logout /
  admin deactivate / password change revokes all sessions of the user).
- **Transport of the session**: web → `HttpOnly; Secure; SameSite=Strict` cookie
  (no JS access; SameSite=Strict is the CSRF defence — no state-changing GET
  endpoints); mobile → the token in `flutter_secure_storage` (Keychain/Keystore),
  never in the encrypted-but-shared SQLite DB.
- **Rate limits** (in-memory token bucket per IP + per account, like the socket
  limiter): login 5/15 min, signup 3/h per IP, reset-code check 5/h, invite
  creation 20/day per admin. All fail with a generic `rate_limited` — no account
  enumeration (login failure is always "Ungültige Anmeldedaten", identical timing).
- **Stay signed in by default**: the client keeps the session and silently
  refreshes when online. **An expired/missing session or no network must never
  block speaking**: the speech pipeline (socket device token, offline engine) is
  independent of the account session — the account gates profile sync, legal
  documents and admin features only. The UI shows "Angemeldet bleiben"
  (checked by default) at login; expired sessions degrade to offline with a
  passive notice, never a blocking dialog.
- **Delete account**: Settings → "Konto löschen" → password re-entry + typed
  confirmation ("LÖSCHEN"). Server: revoke sessions, delete the user row and every
  per-user artefact (today: none server-side; later: profile, adapters — cascade
  by user_id), write an audit entry WITHOUT the username (pseudonymous tombstone:
  action, timestamp, reason). Client: wipe the local store (existing
  deleteAllData) and the session. The invitation code is marked used-by-deleted
  so the slot can be re-issued.

## 3. Admin

- `users.role` ∈ {user, admin}. Enforced server-side on every admin endpoint
  (dependency check), never in the client.
- **Second factor**: TOTP (RFC 6238, `pyotp`, pinned). Admin login requires a
  valid 30 s code after the password; the session is flagged `admin_verified`
  and expires after 15 minutes of inactivity (re-prompt). Enrollment at first
  admin login (QR/secret in Leichte-Sprache-free admin UI — admin UI is German,
  plain but not Leichte Sprache).
- **Admin endpoints** (all audit-logged): create invitation, list invitations +
  revoke, list users (username, role, active, created — **no** content data),
  deactivate user (revokes sessions, keeps data for DPIA-defined retention),
  delete user (§2), system health (uptime, backend names, session counts — same
  data as /health plus counts), read audit log.
- **Hard boundaries** (tested): admin endpoints cannot read or list audio,
  transcripts, glossaries or correction pairs — those live in per-user stores the
  admin tables never join; no impersonation endpoint exists; the audit log is
  append-only (INSERT only, no UPDATE/DELETE grants in the schema).

## 4. Legal documents (plain German, DRAFT-marked)

- Screens reachable from Settings: Impressum, Datenschutzerklärung, Nutzungsbedingungen
  (Terms), Einwilligungsmanagement (the consent screen, revisitable), Meine Daten
  (export + delete — Phase 4 delivers the data; this phase ships the screens with
  "Export kommt bald" disabled state if Phase 4 hasn't landed).
- All legal texts carry a visible **"ENTWURF — nicht rechtsgeprüft"** watermark and
  a version string (`terms_v0.1-draft`). **Accepted versions are recorded**:
  `consent_log(event, version, granted, at)` — extended to `accepted_terms(version,
  at)` rows at signup and on every terms change (re-acceptance banner).
- Texts live in the app bundle (no network) as German Markdown rendered with the
  app theme; changing a text bumps the version.

## 5. Data-flow update (feeds DPIA)

New flows: login (username+password+TOTP → session token), session cookie/storage,
admin actions → audit log, account deletion → cascade + tombstone. Audio,
transcripts, glossaries and corrections remain **outside** the account database
(unchanged from threat-model.md §1). New assets: password hashes (Argon2id),
session token hashes, TOTP secrets (stored encrypted at rest with the DB key),
audit log. New threats: credential stuffing (rate limits + Argon2id), session
theft (HttpOnly/Secure/Strict + short life + revocation), admin overreach
(server-enforced role + 2FA + no-content-access tests), enumeration (uniform
errors).

## 6. Server shape

- `server/app/auth/`: `passwords.py` (argon2id), `sessions.py` (hash, verify,
  rotate, revoke), `rate_limit.py` (reuse the socket bucket), `admin.py`
  (dependencies: require_admin, require_totp), `routes_auth.py`, `routes_admin.py`.
- Storage: SQLite via `sqlite3`/SQLAlchemy-free plain SQL for the prototype
  (`server/data/accounts.db`, gitignored), PostgreSQL later — the SQL is kept
  portable. The accounts DB is separate from any user-content store by design.
- `/health` extended with `auth: true/false` (no user counts — that is admin-only).

## 7. Tests (must-pass before this phase is "done")

1. Signup requires valid invite; expired/used invite rejected; 18+ checkbox
   required.
2. Password stored Argon2id (verify hash prefix `$argon2id$`), login verifies,
   wrong password → uniform error, 6th attempt in 15 min → `rate_limited`.
3. Login returns session; cookie flags HttpOnly/Secure/SameSite asserted on web;
   mobile stores in secure storage (interface test).
4. Session expiry after 12 h (time-travel test); revocation on logout, password
   change, admin deactivation.
5. Admin endpoints: 403 for user role; admin without valid TOTP → 401; with TOTP →
   allowed; audit entry written for every admin action.
6. Admin cannot read user content: no endpoint returns transcripts/glossary —
   test asserts 404/403 on crafted paths.
7. Delete account: sessions revoked, user row gone, tombstone audit entry without
   username, client store wiped (widget test), invitation re-issuable.
8. Offline: with no session and no network, speak → confirm → playback works
   (existing offline tests extended with "logged out" precondition).
9. Legal: terms version recorded at signup; re-acceptance recorded after version
   bump; DRAFT watermark present in the widget tree.
10. Rate limits on all four endpoints.

## 8. Open questions for you

1. Username-only login acceptable for the pilot (no email), with admin-issued
   reset codes?
2. Session lifetime 12 h sliding / 7 d absolute — OK?
3. Admin second factor TOTP — or hardware-key later (WebAuthn is the upgrade path)?
4. Legal texts: who drafts them (Mira?), and is "ENTWURF" watermark + version
   recording enough for the pilot, or does the Rechtsberatung need more?
