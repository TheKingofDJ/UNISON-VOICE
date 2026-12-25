"""FastAPI app: /health plus the /ws/translate pipeline (Phase 3 adds the socket).

Zero-payload logging: only session ids, latencies, status codes and exception
types are ever logged — never audio bytes, transcripts or user text.
"""
from __future__ import annotations

import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI, WebSocket

from app.config import Settings
from app.auth.routes import create_auth_router
from app.auth.store import AccountsStore
from app.services import Services, build_services
from app.ws import translate_ws

settings = Settings()
services: Services | None = None


def get_settings() -> Settings:
    return settings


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

    if accounts_store is None:
        from pathlib import Path
        Path("server/data").mkdir(parents=True, exist_ok=True)
        accounts_store = AccountsStore("server/data/accounts.db")
    accounts = accounts_store
    accounts.init_schema()
    app.include_router(create_auth_router(accounts))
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
            "auth": True,
        }

    @app.websocket("/ws/translate")
    async def ws_translate(websocket: WebSocket) -> None:
        await translate_ws(websocket, settings, get_services())

    return app


app = create_app()
