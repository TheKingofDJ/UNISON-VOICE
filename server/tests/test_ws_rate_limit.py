"""WebSocket rate limit: shared across connections, IP+token keyed,
idle keys pruned, audio frames not counted."""
import json

from starlette.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.main import create_app
from app.auth.rate_limit import RateLimiter
from tests.conftest import make_settings as _ms
from tests.test_protocol import client_ctx
from tests.conftest import TOKEN, make_settings, recv_json, session_start


def expect_close(ws, code: int) -> None:
    try:
        message = ws.receive()
    except WebSocketDisconnect as exc:
        assert exc.code == code
        return
    assert message["type"] == "websocket.close", message
    assert message["code"] == code, message


def _flood(ws, n=100):
    """Ping-pong: one reply per message, so the close frame is caught live."""
    for _ in range(n):
        ws.send_text(json.dumps({"type": "synthesize", "text": "kurz"}))
        try:
            message = ws.receive()
        except WebSocketDisconnect as exc:
            return exc.code
        if message.get("type") == "websocket.close":
            return message["code"]
    return None


class TestSharedLimiter:
    def test_limit_survives_reconnect(self):
        with client_ctx() as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                code = _flood(ws)
                assert code == 4008, f"expected the flood to trip: {code}"

            # Reconnect: the fresh socket must still be limited — the IP
            # budget survives the disconnect.
            with client.websocket_connect("/ws/translate") as ws2:
                ws2.send_text(session_start())
                expect_close(ws2, 4008)

    def test_rotating_tokens_from_one_ip_does_not_bypass(self):
        app = create_app(make_settings())
        with TestClient(app) as client:
            # Burn most of the IP budget with rotating tokens.
            for i in range(25):
                with client.websocket_connect("/ws/translate") as ws:
                    ws.send_text(session_start(token=f"{i:064x}"))
                    try:
                        recv_json(ws)
                        ws.send_text(
                            json.dumps({"type": "synthesize", "text": "kurz"}))
                        ws.receive()  # tts_end or error reply
                    except WebSocketDisconnect:
                        pass  # the IP budget tripped mid-burn — that is fine
            # The same IP with yet another token is now limited — either at
            # session_start or on the next message.
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start(token=f"{99:064x}"))
                try:
                    recv_json(ws)
                    assert _flood(ws) == 4008, "rotation must not bypass the IP limit"
                except WebSocketDisconnect as exc:
                    assert exc.code == 4008


class TestAudioFramesNotCounted:
    def test_audio_frames_do_not_consume_the_message_budget(self):
        app = create_app(make_settings())
        with TestClient(app) as client:
            with client.websocket_connect("/ws/translate") as ws:
                ws.send_text(session_start())
                recv_json(ws)
                # 60 binary frames: double the message limit, must not close.
                for _ in range(60):
                    ws.send_bytes(b"\x00\x01" * 800)
                ws.send_text(json.dumps({"type": "utterance_end"}))
                message = recv_json(ws)
                assert message["type"] == "transcript_result", message


class TestIdlePrune:
    def test_idle_keys_are_dropped(self):
        limiter = RateLimiter(limit=1, window_s=0.05)
        assert limiter.allow("k1") is True
        assert limiter.allow("k2") is True
        import time
        time.sleep(0.06)
        limiter.prune()
        assert not limiter.has_key("k1")
        assert not limiter.has_key("k2")
