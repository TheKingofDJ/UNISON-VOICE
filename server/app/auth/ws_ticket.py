"""Single-use tickets that carry an account session into a WebSocket.

A browser cannot set headers on a WebSocket and the page cannot read the
HttpOnly session cookie, so the client asks for a ticket over HTTPS and puts
that into the socket URL. URLs leak (logs, proxies): hence one use, a short
life, and never the session token itself.

Tickets live in the memory of one server process. With several workers the
ticket request and the socket must reach the same one.
"""
import secrets
import time
from typing import Callable

TICKET_TTL_S = 30


class WsTickets:
    def __init__(self, clock: Callable[[], float] = time.monotonic) -> None:
        self._clock = clock
        self._tickets: dict[str, tuple[str, float]] = {}

    def __len__(self) -> int:
        return len(self._tickets)

    def issue(self, session_token: str) -> str:
        now = self._clock()
        for ticket, (_, expires_at) in list(self._tickets.items()):
            if expires_at <= now:
                self._tickets.pop(ticket, None)
        ticket = secrets.token_urlsafe(32)
        self._tickets[ticket] = (session_token, now + TICKET_TTL_S)
        return ticket

    def redeem(self, ticket: str) -> str | None:
        """The session token behind the ticket; None if unknown, used or
        expired. The caller must check that the session is still live."""
        session_token, expires_at = self._tickets.pop(ticket, (None, 0.0))
        return session_token if expires_at > self._clock() else None
