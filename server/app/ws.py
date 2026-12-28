"""WebSocket protocol for /ws/translate.

Security properties (tested in tests/test_protocol.py):
- every session must present a single-use ticket (?ticket=, signed-in
  accounts) or, without one, a valid device token (close 4001), and always
  explicit cloud consent (close 4003). A bad ticket ends the connection: it
  does not fall back to the device token;
- exactly one in-memory utterance buffer per session, hard-capped at
  max_utterance_bytes, zeroed and cleared after each ASR snapshot;
- text and list size caps on every inbound JSON message;
- token-bucket rate limiting, one bucket per app instance, keyed by client
  IP and account or device token (close 4008); reconnecting does not reset the budget.
  Behind a reverse proxy all clients may share one IP unless forwarding
  headers are configured — trust them only from a trusted proxy;
- zero-payload logging: session id, latencies, exception types only.
"""
from __future__ import annotations

import asyncio
import json
import logging
import re
import time
from typing import Callable

from fastapi import WebSocket, WebSocketDisconnect

from app.auth.rate_limit import RateLimiter
from app.config import Settings
from app.pipeline.fakes import FakeServiceError
from app.services import Services

logger = logging.getLogger("unison.ws")

_TOKEN_RE = re.compile(r"^[0-9a-f]{64}$")

MAX_GLOSSARY_ITEMS = 200
MAX_GLOSSARY_ITEM_LEN = 100
MAX_CORRECTION_PAIRS = 50
MAX_PAIR_RAW_LEN = 100
MAX_PAIR_INTENDED_LEN = 200
MAX_SYNTH_TEXT_LEN = 500
RATE_LIMIT_MESSAGES = 30
RATE_LIMIT_WINDOW_S = 10.0

CLOSE_AUTH = 4001
CLOSE_CONSENT = 4003
CLOSE_RATE = 4008


class ProtocolError(Exception):
    def __init__(self, code: str) -> None:
        self.code = code


class SessionClose(Exception):
    """Close the WebSocket with a specific code and end the session."""

    def __init__(self, code: int) -> None:
        self.code = code


def _validate_device_token(payload: dict, settings: Settings) -> str:
    token = payload.get("device_token")
    if not isinstance(token, str) or not _TOKEN_RE.match(token):
        raise SessionClose(CLOSE_AUTH)
    if settings.device_token and token != settings.device_token:
        raise SessionClose(CLOSE_AUTH)
    return token


def _validate_session(payload: dict) -> tuple[list[str], list[dict[str, str]]]:
    if payload.get("cloud_consent") is not True:
        raise SessionClose(CLOSE_CONSENT)
    glossary = payload.get("glossary", [])
    pairs = payload.get("correction_pairs", [])
    if not isinstance(glossary, list) or len(glossary) > MAX_GLOSSARY_ITEMS or any(
        not isinstance(g, str) or len(g) > MAX_GLOSSARY_ITEM_LEN for g in glossary
    ):
        raise ProtocolError("payload_too_large")
    if not isinstance(pairs, list) or len(pairs) > MAX_CORRECTION_PAIRS or any(
        not isinstance(p, dict)
        or not isinstance(p.get("raw"), str)
        or len(p["raw"]) > MAX_PAIR_RAW_LEN
        or not isinstance(p.get("intended"), str)
        or len(p["intended"]) > MAX_PAIR_INTENDED_LEN
        for p in pairs
    ):
        raise ProtocolError("payload_too_large")
    return [g for g in glossary], [dict(p) for p in pairs]


async def translate_ws(ws: WebSocket, settings: Settings, services: Services,
                       limiter: RateLimiter | None = None,
                       ticket_user: Callable[[str], dict | None] = lambda _: None) -> None:
    ticket = ws.query_params.get("ticket")
    # uvicorn logs the URL on accept: the ticket must be gone by then.
    ws.scope["query_string"] = b""
    await ws.accept()
    session_id = f"s{time.monotonic_ns():x}"
    consent_verified = False
    # Who is speaking, as a rate-limit key: "user:<id>" or "tok:<device token>".
    identity = ""
    glossary: list[str] = []
    correction_pairs: list[dict[str, str]] = []
    pcm_buffer = bytearray()
    # One limiter per app instance (passed in); reconnecting must not
    # reset the budget.
    if limiter is None:
        limiter = RateLimiter(RATE_LIMIT_MESSAGES, RATE_LIMIT_WINDOW_S)

    try:
        if ticket is not None:
            if not limiter.allow(f"ip:{ws.client.host if ws.client else 'local'}"):
                raise SessionClose(CLOSE_RATE)
            user = await asyncio.to_thread(ticket_user, ticket)
            if user is None:
                raise SessionClose(CLOSE_AUTH)
            identity = f"user:{user['id']}"

        while True:
            message = await ws.receive()
            if message.get("type") == "websocket.disconnect":
                break

            if message.get("bytes") is not None:
                if not consent_verified:
                    await ws.send_json({"type": "error", "code": "consent_required"})
                    continue
                if len(pcm_buffer) + len(message["bytes"]) > settings.max_utterance_bytes:
                    pcm_buffer[:] = b"\x00" * len(pcm_buffer)
                    pcm_buffer.clear()
                    await ws.send_json({"type": "error", "code": "utterance_too_long"})
                    continue
                pcm_buffer.extend(message["bytes"])
                continue

            text = message.get("text")
            if text is None:
                continue
            client_ip = ws.client.host if ws.client else "local"
            # IP bucket always; token bucket additionally once known — a
            # rotating token from one IP cannot bypass the IP budget.
            if not limiter.allow(f"ip:{client_ip}"):
                raise SessionClose(CLOSE_RATE)
            if identity and not limiter.allow(identity):
                raise SessionClose(CLOSE_RATE)
            try:
                payload = json.loads(text)
                if not isinstance(payload, dict):
                    raise ValueError
            except ValueError:
                await ws.send_json({"type": "error", "code": "bad_json"})
                continue

            msg_type = payload.get("type")
            try:
                if msg_type == "session_start":
                    if ticket is None:
                        identity = f"tok:{_validate_device_token(payload, settings)}"
                    glossary, correction_pairs = _validate_session(payload)
                    client_ip = ws.client.host if ws.client else "local"
                    if not limiter.allow(f"ip:{client_ip}") or not limiter.allow(identity):
                        raise SessionClose(CLOSE_RATE)
                    consent_verified = True
                    await ws.send_json({"type": "session_ready", "session_id": session_id})

                elif msg_type == "utterance_end":
                    if not consent_verified or not pcm_buffer:
                        await ws.send_json({"type": "error", "code": "empty_or_unconsented"})
                        continue
                    t0 = time.perf_counter()
                    audio_snapshot = bytes(pcm_buffer)
                    pcm_buffer[:] = b"\x00" * len(pcm_buffer)
                    pcm_buffer.clear()
                    asr_result = await asyncio.to_thread(
                        services.asr.transcribe_pcm16, audio_snapshot, "de", glossary
                    )
                    del audio_snapshot
                    t_asr = int((time.perf_counter() - t0) * 1000)

                    t1 = time.perf_counter()
                    norm_result = await services.normalizer.normalize(
                        asr_result.raw_text, glossary, correction_pairs
                    )
                    t_llm = int((time.perf_counter() - t1) * 1000)

                    logger.info(
                        "utterance_processed session=%s asr_ms=%d llm_ms=%d conf=%.3f",
                        session_id, t_asr, t_llm, asr_result.mean_confidence,
                    )
                    # v2.1 flow: no audio until the user confirms; the client
                    # requests synthesis explicitly via the synthesize message.
                    await ws.send_json(
                        {
                            "type": "transcript_result",
                            "raw": asr_result.raw_text,
                            "normalized": norm_result.normalized_text,
                            "candidates": norm_result.candidates,
                            "confidence": asr_result.mean_confidence,
                            "latency_ms": {"asr": t_asr, "llm": t_llm},
                        }
                    )

                elif msg_type == "synthesize":
                    if not consent_verified:
                        await ws.send_json({"type": "error", "code": "consent_required"})
                        continue
                    confirmed = payload.get("text")
                    if not isinstance(confirmed, str) or not confirmed or len(confirmed) > MAX_SYNTH_TEXT_LEN:
                        await ws.send_json({"type": "error", "code": "payload_too_large"})
                        continue
                    t3 = time.perf_counter()
                    wav = await asyncio.to_thread(services.tts.synthesize_wav, confirmed)
                    await ws.send_bytes(wav)
                    await ws.send_json(
                        {"type": "tts_end", "latency_ms": int((time.perf_counter() - t3) * 1000)}
                    )

                else:
                    await ws.send_json({"type": "error", "code": "bad_message"})
            except ProtocolError as exc:
                await ws.send_json({"type": "error", "code": exc.code})

    except SessionClose as exc:
        logger.info("ws_closed session=%s code=%d", session_id, exc.code)
        try:
            await ws.close(code=exc.code)
        except Exception:
            pass
    except WebSocketDisconnect:
        logger.info("ws_disconnected session=%s", session_id)
    except FakeServiceError:
        # Failure injection: tell the client, keep the session usable.
        try:
            await ws.send_json({"type": "error", "code": "backend_failed"})
        except Exception:
            pass
        logger.info("ws_backend_failed session=%s", session_id)
    except Exception as exc:
        # Log exception type only — never tracebacks that could print payload locals.
        logger.info("ws_error session=%s error_type=%s", session_id, type(exc).__name__)
        try:
            await ws.close()
        except Exception:
            pass
    finally:
        if pcm_buffer:
            pcm_buffer[:] = b"\x00" * len(pcm_buffer)
            pcm_buffer.clear()
