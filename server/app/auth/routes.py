"""Auth routes: signup (invite), login (uniform errors + dummy verify),
logout, me, TOTP upgrade, reset. Sessions ride an HttpOnly cookie (web) or
the X-Session-Token header (mobile)."""
import pyotp

from fastapi import APIRouter, HTTPException, Request, Response

from app.auth.passwords import new_token, sha256_hex, verify_password
from app.auth.rate_limit import RateLimiter

# Constant-time dummy hash for unknown usernames (same Argon2 cost either way).
_DUMMY_HASH = None


def _dummy_hash() -> str:
    global _DUMMY_HASH
    if _DUMMY_HASH is None:
        from app.auth.passwords import hash_password
        _DUMMY_HASH = hash_password(new_token())
    return _DUMMY_HASH


def create_auth_router(store) -> APIRouter:
    router = APIRouter(prefix="/auth")
    # Per-app-instance limits so tests (and restarts) start fresh.
    login_limit = RateLimiter(limit=5, window_s=15 * 60)
    signup_limit = RateLimiter(limit=20, window_s=60 * 60)
    reset_limit = RateLimiter(limit=5, window_s=60 * 60)
    totp_limit = RateLimiter(limit=5, window_s=60 * 15)
    enroll_limit = RateLimiter(limit=5, window_s=60 * 15)
    delete_limit = RateLimiter(limit=5, window_s=60 * 15)

    def _session_token(request: Request) -> str | None:
        header = request.headers.get("x-session-token")
        if header:
            return header
        return request.cookies.get("__Host-session_token")

    def _require_user(request: Request) -> dict:
        token = _session_token(request)
        user = store.resolve_session(token) if token else None
        if user is None:
            raise HTTPException(status_code=401, detail="unauthorized")
        request.state.session_token = token
        return user

    def _set_session_cookie(response: Response, token: str) -> None:
        # __Host- prefix: Secure + Path=/ + no Domain enforced by browsers.
        response.set_cookie(
            "__Host-session_token", token,
            httponly=True, secure=True, samesite="strict",
            path="/", max_age=12 * 3600,
        )

    @router.post("/signup", status_code=201)
    def signup(body: dict, request: Request, response: Response):
        ip = request.client.host if request.client else "local"
        if not signup_limit.allow(f"signup:{ip}"):
            raise HTTPException(status_code=429, detail="rate_limited")
        username = (body.get("username") or "").strip()
        password = body.get("password") or ""
        if body.get("adult") is not True:
            raise HTTPException(status_code=422, detail="adult_confirmation_required")
        if not (3 <= len(username) <= 32) or not username.isalnum():
            raise HTTPException(status_code=422, detail="invalid_username")
        # Max password length caps Argon2 input (DoS surface).
        if len(password) < 12 or len(password) > 128:
            raise HTTPException(status_code=422, detail="weak_password")
        # Atomic: validate + consume the invite and create the user in one
        # store call so two concurrent signups can never share one invite.
        created = store.signup_with_invitation(username, password,
                                               body.get("invite_code") or "")
        if created == "username_taken":
            raise HTTPException(status_code=409, detail="username_taken")
        if created == "invalid_invite":
            raise HTTPException(status_code=403, detail="invalid_invite")
        user_id = created
        token = store.create_session(user_id)
        store.audit("signup", "invitee", "account created via invitation")
        _set_session_cookie(response, token)
        body_out = {"username": username, "role": "user"}
        if request.headers.get("x-client") == "mobile":
            body_out["session_token"] = token  # mobile secure storage only
        return body_out

    @router.post("/login")
    def login(body: dict, request: Request, response: Response):
        username = (body.get("username") or "").strip()
        password = body.get("password") or ""
        # Per-IP limit: one address cannot spray unlimited usernames.
        ip = request.client.host if request.client else "local"
        if not login_limit.allow(f"login:{ip}"):
            raise HTTPException(status_code=429, detail="rate_limited")
        user = store.get_user(username)
        stored = user["password_hash"] if user else _dummy_hash()
        # Exactly one Argon2 verification for known AND unknown users
        # (constant-time shape; no username disclosure via timing).
        ok = verify_password(stored, password)
        if not ok or user is None or not user["active"]:
            raise HTTPException(status_code=401, detail="invalid_credentials")
        token = store.create_session(user["id"])
        store.audit("login", "user", "session created")
        _set_session_cookie(response, token)
        body_out = {"username": username, "role": user["role"]}
        if request.headers.get("x-client") == "mobile":
            body_out["session_token"] = token  # mobile secure storage only
        return body_out

    @router.post("/logout", status_code=204)
    def logout(request: Request, response: Response):
        token = _session_token(request)
        if token:
            store.revoke_session(token)
        response.delete_cookie("__Host-session_token", path="/", secure=True,
                               httponly=True, samesite="strict")
        return Response(status_code=204)

    @router.get("/me")
    def me(request: Request):
        user = _require_user(request)
        return {"username": user["username"], "role": user["role"]}

    @router.get("/consents")
    def get_consents(request: Request):
        user = _require_user(request)
        return {"consents": store.get_consents(user["id"])}

    @router.put("/consents")
    def put_consents(body: dict, request: Request):
        user = _require_user(request)
        choices = body.get("consents")
        if not isinstance(choices, list):
            raise HTTPException(status_code=422, detail="invalid_body")
        for c in choices:
            if (not isinstance(c, dict)
                    or c.get("key") not in store.ALLOWED_CONSENT_KEYS
                    or not isinstance(c.get("granted"), bool)
                    or not isinstance(c.get("version"), str)
                    or not c["version"]):
                raise HTTPException(status_code=422, detail="invalid_consent")
        store.set_consents(user["id"], choices)
        return {"consents": store.get_consents(user["id"])}

    @router.post("/totp")
    def totp(body: dict, request: Request):
        user = _require_user(request)
        ip = request.client.host if request.client else "local"
        if not totp_limit.allow(f"totp:{user['username']}:{ip}"):
            raise HTTPException(status_code=429, detail="rate_limited")
        secret = user.get("totp_secret")
        if not secret:
            raise HTTPException(status_code=400, detail="totp_not_enrolled")
        code = body.get("code") or ""
        if not pyotp.TOTP(secret).verify(code, valid_window=1):
            raise HTTPException(status_code=401, detail="invalid_totp")
        store.set_admin_verified(request.state.session_token)
        return {"admin_verified": True}

    @router.post("/me/delete")
    def delete_me(body: dict, request: Request, response: Response):
        user = _require_user(request)
        ip = request.client.host if request.client else "local"
        if not delete_limit.allow(f"delete:{user['username']}:{ip}"):
            raise HTTPException(status_code=429, detail="rate_limited")
        stored = user["password_hash"]
        if not verify_password(stored, body.get("password") or ""):
            raise HTTPException(status_code=401, detail="invalid_credentials")
        try:
            store.delete_user(user["id"])  # guard + invite reissue inside
        except ValueError:
            raise HTTPException(status_code=409, detail="last_admin")
        store.revoke_all_sessions(user["id"])
        # Pseudonymous tombstone: no username in the audit trail.
        store.audit("account_deleted", "user", "self-service deletion confirmed by password")
        response.delete_cookie("__Host-session_token", path="/", secure=True,
                               httponly=True, samesite="strict")
        return {"deleted": True}

    @router.post("/reset")
    def reset(body: dict):
        username = (body.get("username") or "").strip()
        if not reset_limit.allow(f"reset:{username}"):
            raise HTTPException(status_code=429, detail="rate_limited")
        new_password = body.get("new_password") or ""
        if len(new_password) < 12 or len(new_password) > 128:
            raise HTTPException(status_code=422, detail="weak_password")
        code = body.get("reset_code") or ""
        if not store.consume_reset_code(username, code):
            raise HTTPException(status_code=403, detail="invalid_reset_code")
        user = store.get_user(username)
        if user is None:
            raise HTTPException(status_code=403, detail="invalid_reset_code")
        store.set_password(user["id"], new_password)
        store.revoke_all_sessions(user["id"])
        store.audit("password_reset", "user", "password changed via reset code")
        return {"ok": True}

    return router
