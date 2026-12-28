"""WebSocket tickets: issue, use once, expiry, rejection, and the device
token as the fallback for sessions without an account."""
import json
import logging
import socket
import threading
import time

import pytest
import uvicorn
from starlette.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.auth.store import AccountsStore
from app.auth.ws_ticket import TICKET_TTL_S, WsTickets
from app.main import create_app
from tests.conftest import TOKEN, make_settings, recv_json, session_start
from tests.test_protocol import expect_close

WS = "/ws/translate"


@pytest.fixture
def store(tmp_path):
    store = AccountsStore(str(tmp_path / "accounts.db"))
    store.init_schema()
    return store


@pytest.fixture
def client(store):
    app = create_app(make_settings(device_token=TOKEN), accounts_store=store)
    with TestClient(app) as client:
        yield client


@pytest.fixture
def session(store):
    return store.create_session(store.create_user("anna", "x" * 12, "user"))


def issue(client, session):
    return client.post("/auth/ws-ticket", headers={"X-Session-Token": session})


def start_without_device_token(cloud_consent=True) -> str:
    return json.dumps({"type": "session_start", "cloud_consent": cloud_consent})


class TestIssue:
    def test_needs_an_account_session(self, client):
        assert client.post("/auth/ws-ticket").status_code == 401
        assert issue(client, "not-a-session").status_code == 401

    def test_returns_a_fresh_short_lived_ticket(self, client, session):
        first, second = issue(client, session), issue(client, session)
        assert first.status_code == 200
        assert first.json()["expires_in"] == TICKET_TTL_S <= 60
        assert len(first.json()["ticket"]) >= 43  # 256 bit
        assert first.json()["ticket"] != second.json()["ticket"]
        assert first.headers["cache-control"] == "no-store"
        assert session not in first.text

    def test_is_rate_limited(self, client, session):
        codes = [issue(client, session).status_code for _ in range(40)]
        assert codes[0] == 200 and codes[-1] == 429


class TestConnect:
    def test_ticket_replaces_the_device_token(self, client, session):
        ticket = issue(client, session).json()["ticket"]
        with client.websocket_connect(f"{WS}?ticket={ticket}") as ws:
            ws.send_text(start_without_device_token())
            assert recv_json(ws)["type"] == "session_ready"

    def test_ticket_does_not_replace_consent(self, client, session):
        ticket = issue(client, session).json()["ticket"]
        with client.websocket_connect(f"{WS}?ticket={ticket}") as ws:
            ws.send_text(start_without_device_token(cloud_consent=False))
            expect_close(ws, 4003)

    def test_works_only_once(self, client, session):
        ticket = issue(client, session).json()["ticket"]
        with client.websocket_connect(f"{WS}?ticket={ticket}"):
            pass
        with client.websocket_connect(f"{WS}?ticket={ticket}") as ws:
            expect_close(ws, 4001)

    @pytest.mark.parametrize("ticket", ["", "wrong", "%00", "a" * 5000])
    def test_bad_ticket_is_rejected_even_with_a_valid_device_token(self, client, ticket):
        with client.websocket_connect(f"{WS}?ticket={ticket}") as ws:
            expect_close(ws, 4001)

    def test_logout_invalidates_an_unused_ticket(self, client, session):
        ticket = issue(client, session).json()["ticket"]
        client.post("/auth/logout", headers={"X-Session-Token": session})
        with client.websocket_connect(f"{WS}?ticket={ticket}") as ws:
            expect_close(ws, 4001)

    def test_guessing_is_rate_limited(self, client):
        codes = []
        for _ in range(40):
            with client.websocket_connect(f"{WS}?ticket=guess") as ws:
                try:
                    codes.append(ws.receive()["code"])
                except WebSocketDisconnect as exc:
                    codes.append(exc.code)
        assert codes[0] == 4001 and codes[-1] == 4008

    def test_device_token_still_works_without_a_ticket(self, client):
        with client.websocket_connect(WS) as ws:
            ws.send_text(session_start())
            assert recv_json(ws)["type"] == "session_ready"
        with client.websocket_connect(WS) as ws:
            ws.send_text(session_start(token="b" * 64))
            expect_close(ws, 4001)


class TestExpiry:
    def test_expires_after_the_ttl(self):
        now = [100.0]
        tickets = WsTickets(clock=lambda: now[0])
        early, late = tickets.issue("s"), tickets.issue("s")
        now[0] += TICKET_TTL_S - 1
        assert tickets.redeem(early) == "s"
        now[0] += 1
        assert tickets.redeem(late) is None

    def test_unused_tickets_do_not_pile_up(self):
        now = [100.0]
        tickets = WsTickets(clock=lambda: now[0])
        for _ in range(50):
            tickets.issue("s")
        now[0] += TICKET_TTL_S
        tickets.issue("s")
        assert len(tickets) == 1


def test_ticket_never_reaches_the_server_log(store, session, caplog):
    """uvicorn logs the URL of every socket, query string included."""
    from websockets.sync.client import connect
    import httpx

    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    app = create_app(make_settings(), accounts_store=store)
    server = uvicorn.Server(uvicorn.Config(app, host="127.0.0.1", port=port, log_config=None))
    thread = threading.Thread(target=server.run)
    with caplog.at_level(logging.INFO):
        thread.start()
        try:
            while not server.started:
                time.sleep(0.05)
            ticket = httpx.post(f"http://127.0.0.1:{port}/auth/ws-ticket",
                                headers={"X-Session-Token": session}).json()["ticket"]
            with connect(f"ws://127.0.0.1:{port}{WS}?ticket={ticket}") as ws:
                ws.send(start_without_device_token())
                assert json.loads(ws.recv())["type"] == "session_ready"
        finally:
            server.should_exit = True
            thread.join(10)
    assert "[accepted]" in caplog.text
    assert ticket not in caplog.text
