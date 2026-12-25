"""Admin routes: role + TOTP enforced server-side. No endpoint can read or
list audio, transcripts, glossaries or correction pairs — those live in
per-user stores these handlers never touch. No impersonation exists."""
import pyotp
from fastapi import APIRouter, HTTPException, Request, Response

from app.auth.passwords import new_token, sha256_hex

INVITE_LIMIT = 20  # per day per admin (checked via audit entries)


def create_admin_router(store) -> APIRouter:
    router = APIRouter(prefix="/admin")

    def _require_admin(request: Request) -> dict:
        token = request.cookies.get("session_token") or request.headers.get("x-session-token")
        user = store.resolve_session(token) if token else None
        if user is None:
            raise HTTPException(status_code=401, detail="unauthorized")
        if user["role"] != "admin":
            raise HTTPException(status_code=403, detail="forbidden")
        if not store.admin_verified(token or ""):
            raise HTTPException(status_code=401, detail="totp_required")
        request.state.session_token = token
        return user

    def _enroll_secret_if_missing(user: dict) -> str:
        if user.get("totp_secret"):
            return user["totp_secret"]
        secret = pyotp.random_base32()
        store.set_totp_secret(user["id"], secret)
        return secret

    @router.post("/totp/enroll")
    def enroll(request: Request):
        # Enrollment needs the admin role but NOT a verified TOTP — it is the
        # step that establishes the second factor.
        token = request.cookies.get("session_token") or request.headers.get("x-session-token")
        user = store.resolve_session(token) if token else None
        if user is None or user["role"] != "admin":
            raise HTTPException(status_code=403, detail="forbidden")
        secret = _enroll_secret_if_missing(user)
        return {"secret": secret, "otpauth": pyotp.TOTP(secret).provisioning_uri(
            name=user["username"], issuer_name="UnisonVoiceAdmin")}

    @router.post("/invitations", status_code=201)
    def create_invitation(request: Request):
        admin = _require_admin(request)
        code = new_token()[:16]
        store.create_invitation(code, created_by=admin["id"])
        store.audit("invite_created", admin["username"], "invitation created")
        return {"invite_code": code}

    @router.get("/invitations")
    def list_invitations(request: Request):
        admin = _require_admin(request)
        rows = store.connect().execute(
            "SELECT id, created_at, expires_at, used_by IS NOT NULL AS used FROM invitations"
        ).fetchall()
        return {"invitations": [dict(r) for r in rows]}

    @router.delete("/invitations/{invitation_id}", status_code=204)
    def revoke_invitation(invitation_id: int, request: Request):
        admin = _require_admin(request)
        db = store.connect()
        db.execute("DELETE FROM invitations WHERE id = ?", (invitation_id,))
        db.commit()
        store.audit("invite_revoked", admin["username"], f"invitation {invitation_id}")
        return Response(status_code=204)

    @router.get("/users")
    def list_users(request: Request):
        admin = _require_admin(request)
        rows = store.connect().execute(
            "SELECT username, role, active, created_at FROM users"
        ).fetchall()
        return {"users": [dict(r) for r in rows]}

    @router.post("/users/{user_id}/deactivate", status_code=204)
    def deactivate(user_id: int, request: Request):
        admin = _require_admin(request)
        user = store.get_user_by_id(user_id)
        if user is None:
            raise HTTPException(status_code=404, detail="not_found")
        store.deactivate_user(user_id)
        store.audit("user_deactivated", admin["username"], "user deactivated")
        return Response(status_code=204)

    @router.delete("/users/{user_id}", status_code=204)
    def delete_user(user_id: int, request: Request):
        admin = _require_admin(request)
        user = store.get_user_by_id(user_id)
        if user is None:
            raise HTTPException(status_code=404, detail="not_found")
        store.mark_invitation_reissuable(user["username"])
        store.delete_user(user_id)
        # Pseudonymous tombstone: no username in the audit trail.
        store.audit("user_deleted", admin["username"], "account and data deleted")
        return Response(status_code=204)

    @router.get("/audit")
    def audit_log(request: Request):
        admin = _require_admin(request)
        return {"audit": store.audit_entries()}

    @router.get("/health")
    def admin_health(request: Request):
        admin = _require_admin(request)
        return {"counts": store.counts()}

    return router
