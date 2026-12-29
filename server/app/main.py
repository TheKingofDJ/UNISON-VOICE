"""FastAPI app: /health plus the /ws/translate pipeline (Phase 3 adds the socket).

Zero-payload logging: only session ids, latencies, status codes and exception
types are ever logged — never audio bytes, transcripts or user text.
"""
from __future__ import annotations

import logging
import os
from contextlib import asynccontextmanager

from fastapi import FastAPI, WebSocket
from fastapi.middleware.cors import CORSMiddleware

from app.config import Settings
from app.auth.routes import create_auth_router
from app.auth.store import AccountsStore
from app.auth.ws_ticket import WsTickets
from app.services import Services, build_services
from app.ws import translate_ws

settings = Settings()
services: Services | None = None


def get_services() -> Services:
    assert services is not None, "services not initialised"
    return services


@asynccontextmanager
async def lifespan(app: FastAPI):
    global services
    logging.basicConfig(level=getattr(logging, settings.log_level.upper(), logging.INFO))
    services = build_services(settings)
    logging.info("backends asr=%s normalizer=%s tts=%s", settings.asr_backend, settings.normalizer_backend, settings.tts_backend)
    yield
    services = None


def create_app(override_settings: Settings | None = None,
               accounts_store: AccountsStore | None = None) -> FastAPI:
    global settings, services
    if override_settings is not None:
        settings = override_settings
    app = FastAPI(title="Unison Voice Cloud Pipeline", lifespan=lifespan)

    # The web client is served on its own origin (spa_server :8100) and calls
    # this API with credentials (the __Host- session cookie). Strict allowlist
    # — never a wildcard with credentials.
    allowed = os.environ.get(
        "UNISON_ALLOWED_ORIGINS",
        "http://localhost:8100,http://127.0.0.1:8100,http://localhost:8000",
    ).split(",")
    app.add_middleware(
        CORSMiddleware,
        allow_origins=[o.strip() for o in allowed if o.strip()],
        allow_credentials=True,
        allow_methods=["GET", "POST", "PUT", "DELETE", "OPTIONS"],
        allow_headers=["content-type", "x-client", "x-session-token"],
    )

    if accounts_store is None:
        from pathlib import Path
        # Anchored to the package so the DB location does not depend on the
        # working directory uvicorn was started from. UNISON_DATA_DIR lets
        # integration tests run against a throwaway database.
        data_dir = Path(os.environ.get("UNISON_DATA_DIR")
                        or Path(__file__).resolve().parents[1] / "data")
        data_dir.mkdir(parents=True, exist_ok=True)
        accounts_store = AccountsStore(str(data_dir / "accounts.db"))
    accounts = accounts_store
    accounts.init_schema()
    ws_tickets = WsTickets()
    app.include_router(create_auth_router(accounts, ws_tickets))
    from app.auth.admin import create_admin_router
    app.include_router(create_admin_router(accounts))

    @app.get("/health")
    async def health() -> dict:
        return {
            "status": "ok",
            "asr": settings.asr_backend,
            "normalizer": settings.normalizer_backend,
            "tts": settings.tts_backend,
            "tts_ready": services.tts.ready if services else False,
            "auth": bool(settings.device_token),
        }

    # One rate limiter per app instance: reconnecting must not reset the
    # budget (a per-connection limiter is no limit at all).
    from app.auth.rate_limit import RateLimiter
    ws_limiter = RateLimiter(limit=30, window_s=10.0)

    def ticket_user(ticket: str) -> dict | None:
        """The account behind a ticket, if its session is still live."""
        session_token = ws_tickets.redeem(ticket)
        return accounts.resolve_session(session_token) if session_token else None

    @app.websocket("/ws/translate")
    async def ws_translate(websocket: WebSocket) -> None:
        await translate_ws(websocket, settings, get_services(), ws_limiter, ticket_user)

    return app


app = create_app()
