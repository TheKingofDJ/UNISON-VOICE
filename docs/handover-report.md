# Handover report: tasks 1–8

As of 28.12.2026. All eight tasks have been worked through. Task 1 found problems
that are reported but not fixed. Everything is merged into `main`.

Tests on the final code: server 111 passed, client 209 passed (two parts, 115 + 94),
integration against a real local server 9 passed, analyzer without errors or
warnings. No test used a real voice, a real microphone or a phone.

## Decisions needed

1. **`DEVICE_TOKEN` has no effect in Docker.** `docker-compose.yml` does not pass
   `server/.env` to the container, so any well-formed token is accepted there.
   `/health` still says `"auth": true`, because that value is fixed in the code.
   Suggested: add `env_file`, and make `/health` report the real state.
2. **No HTTPS in the client.** It always builds `http://` and `ws://` addresses.
   This must change before any use outside one's own computer.
3. **The first words can be lost.** The screen says "Ich höre zu …" at the press,
   but the first audio arrived 0.7–2.6 s after recording began (busy laptop, fake
   microphone). Measure it on real devices. Suggested: say "listening" only
   once audio arrives.

## Reports

```
Task 1: Docker check
Commit: no code change (results in docs/docker-check-results.md)
Tests: 88 passed with an empty DEVICE_TOKEN; 17 failed, 71 passed with the token from step 1
What changed:
- Nothing in the code. Build, health, non-root user, tmpfs, core limit, log check
  and shutdown pass.
- The smoke test fails as written and passes with two corrections: json.loads in
  its last line, and 127.0.0.1 instead of localhost.
- Findings, not fixed: DEVICE_TOKEN not enforced in the container; the smoke test
  bug; localhost over IPv6 hangs on this laptop; the server log contains client IP
  addresses for WebSocket connections; the server tests read server/.env.
Unverified: optional step 4b (it prints passwords)
```

```
Task 2: Security residuals
Commit: 97ace0d (b), 7315dce (a), b401e5e (d), dd56ee8 (c)
Tests: server 95 passed; client 175 passed; integration 6 passed
What changed:
- a: a logout while offline is remembered and the server session is revoked on the
  next contact.
- b: the last-admin check and the removal are one database transaction; a test
  covers the race.
- c: deleting the account also deletes the profile database file, then its key.
- d: recordings are really deleted from disk, also when the retention limit applies.
  After a wipe the app returns to the start screen.
Unverified: file deletion on a real phone
```

```
Task 3: Flutter web semantics crash
Commit: 5f6603a, 38bbb23
Tests: 182 passed
What changed:
- Not an engine bug: semantics were switched on before Flutter was initialised.
  In the right order there is no crash, so screen-reader support on web is now on.
- The microphone and add buttons have labels, and the microphone can be operated by
  screen reader. Tests cover six screens (labels, 48 dp touch targets).
Unverified: real screen readers (NVDA, TalkBack, VoiceOver). The threat model named
in the task is not in the repository, so its entry is not updated.
```

```
Task 4: End-of-speech detection
Commit: eac87e2
Tests: 191 passed, 1 failed (missing setup in the new test); fixed, that file then
10 passed. The full suite passed on the next task's code (196).
What changed:
- AmplitudeEndpointer is now in use and follows the pause setting (0.8-2.0 s).
- It learns the room's noise level. If in doubt it does not end the turn.
- The button still ends the turn at any time. The vad package stays unused.
Unverified: real voices, dysarthric speech, noisy rooms
```

```
Task 5: Microphone in the browser
Commit: dc87547, 684fdc4
Tests: 196 passed (108 + 88); integration 6 passed
What changed:
- The web app records from the real microphone: 16 kHz mono, auto gain off, echo
  cancellation on. The recording package already does this through getUserMedia.
- Bug fixed: letting go while the permission prompt was open could leave the
  microphone on.
- Checked in headless Edge with a fake microphone: released after stop, after
  leaving the screen, after a denied permission and after the automatic end.
  Results are in docs/device-test-checklist.md.
- Extra fix: characters missing from our fonts (an emoji, for example) made the web
  app contact fonts.gstatic.com. It no longer does.
Unverified: the visible recording indicator in Chrome, a real microphone
```

```
Task 6: WebSocket ticket
Commit: cc33192 (server), 90de58d (client)
Tests: server 111 passed; client 203 passed (112 + 91); integration 8 passed
What changed:
- POST /auth/ws-ticket gives signed-in accounts a ticket: one use, 30 s, invalid
  after logout. Tests cover issue, expiry, reuse, rejection and rate limits.
- Without a ticket the device token works as before. A bad ticket is rejected and
  does not fall back to the token.
- The ticket is removed before the server logs the address.
- Bug fixed: a second cloud turn on the same connection never got an answer.
Unverified: HTTPS (see decision 2); several server processes (tickets are held in
the memory of one)
```

```
Task 7: Latency measurement (Z-04)
Commit: 29a785f
Tests: 209 passed (115 + 94); integration 9 passed
What changed:
- Measures from the detected end of speech to the displayed result and reports
  median and p95 for online, offline, and cloud failed then offline.
- Durations only, kept in memory. Printed only in builds with
  --dart-define=UNISON_LATENCY_REPORT=true.
- Bug fixed: if the cloud refused the connection, the user still waited up to 10 s
  before the offline result.
Unverified: real numbers. With the fake services everything takes about 600 ms, the
minimum display time of the "processing" screen.
```

```
Task 8: Documentation
Commit: 8a7b137
Tests: none (documentation only); links and the described commands were spot-checked
What changed:
- README: accounts, consent sync, web flow, settings, tickets, measured timeout,
  latency measurement; pre-fetched audio removed; two broken links corrected.
- "There is no code yet" replaced: app and server run, with fake AI services.
- Model guide: the steps of one turn, no audio in advance, and how a real backend is
  really switched on (the environment variable alone is not enough).
Unverified: the phone commands (no device here)
```
