"""Session-token plumbing shared by the auth and admin routers.

One place for the cookie name, its attributes and the transport header —
the browser contract must not drift between endpoints.
"""
from fastapi import Request, Response

from app.auth.store import AccountsStore

COOKIE_NAME = "__Host-session_token"
HEADER_NAME = "x-session-token"
# Must match AccountsStore.SESSION_TTL: the cookie must never outlive or
# outlast the server-side session row.
COOKIE_MAX_AGE_S = 12 * 3600


def session_token(request: Request) -> str | None:
    header = request.headers.get(HEADER_NAME)
    if header:
        return header
    return request.cookies.get(COOKIE_NAME)


def set_session_cookie(response: Response, token: str) -> None:
    # __Host- prefix: Secure + Path=/ + no Domain enforced by browsers.
    response.set_cookie(
        COOKIE_NAME, token,
        httponly=True, secure=True, samesite="strict",
        path="/", max_age=COOKIE_MAX_AGE_S,
    )


def clear_session_cookie(response: Response) -> None:
    response.delete_cookie(COOKIE_NAME, path="/", secure=True,
                           httponly=True, samesite="strict")


def resolve_user(store: AccountsStore, request: Request) -> dict | None:
    token = session_token(request)
    user = store.resolve_session(token) if token else None
    if user is not None:
        request.state.session_token = token
    return user
