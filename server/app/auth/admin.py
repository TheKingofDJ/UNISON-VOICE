"""Admin routes: role + TOTP enforced server-side. No endpoint can read or
list audio, transcripts, glossaries or correction pairs — those live in
per-user stores these handlers never touch. No impersonation exists."""
from app.auth import session as session_auth
import pyotp
from fastapi import APIRouter, HTTPException, Request, Response

from app.auth.rate_limit import RateLimiter

from app.auth.passwords import new_token, sha256_hex



def create_admin_router(store) -> APIRouter:
    router = APIRouter(prefix="/admin")
    enroll_limit = RateLimiter(limit=5, window_s=15 * 60)

    def _require_admin(request: Request) -> dict:
        token = session_auth.session_token(request)
        user = store.resolve_session(token) if token else None
        if user is None:
            raise HTTPException(status_code=401, detail="unauthorized")
        if user["role"] != "admin":
            raise HTTPException(status_code=403, detail="forbidden")
        if not store.admin_verified(token or ""):
            raise HTTPException(status_code=401, detail="totp_required")
        request.state.session_token = token
        return user

    @router.post("/totp/enroll")
    def enroll(body: dict | None = None, request: Request = None):
        """Enrollment needs the admin role but NOT a verified TOTP — it is the
        step that establishes the second factor. Re-enrollment NEVER returns
        the existing secret: it requires the current TOTP code and rotates."""
        token = session_auth.session_token(request)
        user = store.resolve_session(token) if token else None
        if user is None or user["role"] != "admin":
            raise HTTPException(status_code=403, detail="forbidden")
        existing = user.get("totp_secret")
        if existing:
            ip = request.client.host if request.client else "local"
            if not enroll_limit.allow(f"enroll:{user['username']}:{ip}"):
                raise HTTPException(status_code=429, detail="rate_limited")
            current = ((body or {}).get("current_code") or "")
            if not pyotp.TOTP(existing).verify(current, valid_window=1):
                raise HTTPException(status_code=409, detail="already_enrolled")
        secret = pyotp.random_base32()
        store.set_totp_secret(user["id"], secret)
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
        return {"invitations": store.list_invitations()}

    @router.delete("/invitations/{invitation_id}", status_code=204)
    def revoke_invitation(invitation_id: int, request: Request):
        admin = _require_admin(request)
        store.revoke_invitation(invitation_id)
        store.audit("invite_revoked", admin["username"], f"invitation {invitation_id}")
        return Response(status_code=204)

    @router.get("/users")
    def list_users(request: Request):
        admin = _require_admin(request)
        return {"users": store.list_users()}

    @router.post("/users/{user_id}/deactivate", status_code=204)
    def deactivate(user_id: int, request: Request):
        admin = _require_admin(request)
        user = store.get_user_by_id(user_id)
        if user is None:
            raise HTTPException(status_code=404, detail="not_found")
        try:
            store.deactivate_user(user_id)
        except ValueError:
            raise HTTPException(status_code=409, detail="last_admin")
        store.audit("user_deactivated", admin["username"], "user deactivated")
        return Response(status_code=204)

    @router.delete("/users/{user_id}", status_code=204)
    def delete_user(user_id: int, request: Request):
        admin = _require_admin(request)
        user = store.get_user_by_id(user_id)
        if user is None:
            raise HTTPException(status_code=404, detail="not_found")
        try:
            store.delete_user(user_id)  # guard + invite reissue inside
        except ValueError:
            raise HTTPException(status_code=409, detail="last_admin")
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
