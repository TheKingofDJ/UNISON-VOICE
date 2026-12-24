"""Protocol tests for /ws/translate (Phase 3).

Covers: auth (4001), consent gate (4003), session handshake, size caps,
utterance flow with pre-fetched WAV, synthesize, malformed input, rate limit,
single-utterance buffer hygiene, and zero-payload logging.
"""
import contextlib
import json
import logging

import pytest
from starlette.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.main import create_app
from tests.conftest import TOKEN, make_settings, recv_error_code, recv_json, session_start


def expect_close(ws, code: int) -> None:
    """The server closes the socket with `code`."""
    try:
        message = ws.receive()
    except WebSocketDisconnect as exc:  # some starlette versions raise
        assert exc.code == code
        return
    assert message["type"] == "websocket.close", message
    assert message["code"] == code, message


@contextlib.contextmanager
def client_ctx(**overrides):
    with TestClient(create_app(make_settings(**overrides))) as client:
        yield client


def open_session(client: TestClient, **extra):
    ws = client.websocket_connect("/ws/translate")
    ws.send_text(session_start(**extra))
    return ws, recv_json(ws)


class TestAuth:
    def test_missing_token_closes_4001(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(json.dumps({"type": "session_start", "cloud_consent": True}))
                expect_close(ws, 4001)

    def test_malformed_token_closes_4001(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(token="not-hex"))
                expect_close(ws, 4001)


class TestConsent:
    def test_missing_consent_closes_4003(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(cloud_consent=False))
                expect_close(ws, 4003)

    def test_binary_frame_before_consent_rejected_and_not_buffered(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_bytes(b"\x00" * 100)
                assert recv_error_code(ws) == "consent_required"
                ws.send_text(session_start())
                assert recv_json(ws)["type"] == "session_ready"
                ws.send_text(json.dumps({"type": "utterance_end"}))
                assert recv_error_code(ws) == "empty_or_unconsented"


class TestHandshake:
    def test_valid_session_gets_ready(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                reply = recv_json(ws)
                assert reply["type"] == "session_ready"
                assert reply["session_id"]

    def test_oversized_glossary_rejected(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(glossary=[f"w{i}" for i in range(201)]))
                assert recv_error_code(ws) == "payload_too_large"

    def test_oversized_correction_pairs_rejected(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(correction_pairs=[{"raw": "r" * 101, "intended": "i"} for _ in range(51)]))
                assert recv_error_code(ws) == "payload_too_large"


class TestUtteranceFlow:
    def test_utterance_end_returns_result_then_prefetched_wav(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_bytes(b"\x00\x01" * 8000)  # 100 ms of PCM
                ws.send_text(json.dumps({"type": "utterance_end"}))
                result = recv_json(ws)
                assert result["type"] == "transcript_result"
                assert result["raw"]
                assert result["normalized"]
                assert 1 <= len(result["candidates"]) <= 3
                assert 0.0 <= result["confidence"] <= 1.0
                assert result["has_prefetched_audio"] is True
                assert set(result["latency_ms"]) == {"asr", "llm", "tts"}
                wav = ws.receive_bytes()
                assert wav[:4] == b"RIFF"

    def test_buffer_cleared_after_utterance(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_bytes(b"\x00\x01" * 8000)
                ws.send_text(json.dumps({"type": "utterance_end"}))
                recv_json(ws)
                ws.receive_bytes()
                ws.send_text(json.dumps({"type": "utterance_end"}))
                assert recv_error_code(ws) == "empty_or_unconsented"

    def test_utterance_over_30s_cap_rejected_and_buffer_cleared(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_bytes(b"\x00" * 500_000)
                ws.send_bytes(b"\x00" * 500_000)  # crosses 960000
                assert recv_error_code(ws) == "utterance_too_long"
                ws.send_text(json.dumps({"type": "utterance_end"}))
                assert recv_error_code(ws) == "empty_or_unconsented"

    def test_synthesize_returns_wav_and_tts_end(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_text(json.dumps({"type": "synthesize", "text": "Ich bin bereit."}))
                wav = ws.receive_bytes()
                assert wav[:4] == b"RIFF"
                end = recv_json(ws)
                assert end["type"] == "tts_end"
                assert "latency_ms" in end

    def test_synthesize_text_over_cap_rejected(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_text(json.dumps({"type": "synthesize", "text": "x" * 501}))
                assert recv_error_code(ws) == "payload_too_large"


class TestMalformedInput:
    def test_bad_json_rejected(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_text("{not json")
                assert recv_error_code(ws) == "bad_json"

    def test_unknown_message_type_rejected(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                ws.send_text(json.dumps({"type": "explode"}))
                assert recv_error_code(ws) == "bad_message"


class TestRateLimit:
    def test_message_flood_closes_4008(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                # Rate limit is 30 messages per 10 s: flood without receiving,
                # then drain queued replies until the close frame arrives.
                for _ in range(100):
                    ws.send_text(json.dumps({"type": "synthesize", "text": "kurz"}))
                for _ in range(200):
                    try:
                        message = ws.receive()
                    except WebSocketDisconnect as exc:
                        assert exc.code == 4008
                        break
                    if message.get("type") == "websocket.close":
                        assert message["code"] == 4008, message
                        break
                else:
                    pytest.fail("server never closed the connection")


class TestLogging:
    def test_no_transcript_or_audio_in_logs(self, caplog):
        with client_ctx() as client:
            with caplog.at_level(logging.DEBUG):
                with client.websocket_connect("/ws/translate") as ws:
                    ws.send_text(session_start())
                    recv_json(ws)
                    ws.send_bytes(b"\x00\x01" * 8000)
                    ws.send_text(json.dumps({"type": "utterance_end"}))
                    recv_json(ws)
                    ws.receive_bytes()
        joined = " ".join(record.getMessage() for record in caplog.records)
        assert "ich bin gestern" not in joined.lower()
        assert "\x00\x01" not in joined


class TestTokenPin:
    def test_pinned_token_accepts_only_match(self):
        settings = make_settings(device_token="b" * 64)
        with TestClient(create_app(settings)) as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(token="b" * 64))
                assert recv_json(ws)["type"] == "session_ready"

    def test_pinned_token_rejects_other_valid_tokens(self):
        settings = make_settings(device_token="b" * 64)
        with TestClient(create_app(settings)) as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(token=TOKEN))
                expect_close(ws, 4001)
