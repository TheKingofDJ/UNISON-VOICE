# Docker check results — 2026-12-28

```
Commit hash (step 0): 1e191d5
OS / Docker version: Windows 11 Enterprise 10.0.26100, Docker Desktop 4.69.0, engine 29.4.0, Compose v5.1.1

Step 2 (compose up):   [PASS] Container unison-voice-api-cpu Started; Up (healthy), 0.0.0.0:8000->8000/tcp
Step 3 (health):       [PASS] {"status":"ok","asr":"fake","normalizer":"fake","tts":"fake","tts_ready":true,"auth":true}
Step 4 (pytest):       [FAIL with the step 1 token set] 17 failed, 71 passed in 36.09s
                       [PASS with DEVICE_TOKEN empty]   88 passed, 2 warnings in 25.72s
Step 5a (whoami):      [PASS] appuser
Step 5b (tmpfs):       [PASS] tmpfs on /tmp type tmpfs (rw,nosuid,nodev,noexec,relatime,size=131072k)
Step 5c (ulimit -c):   [PASS] 0
Step 5d (log grep):    [PASS] empty, before and after WebSocket traffic
Step 6 (smoke test):   [FAIL as written, PASS with two script corrections] see below
Step 7 (shutdown):     [PASS] docker compose ps lists no containers; server/.env still exists and is not in git status

Anything unexpected: see findings 1-5
```

Step 6 output with the corrected script:

```
ready: session_ready
result: transcript_result | candidates: 3
tts wav: True
end: tts_end
```

## Findings

1. **`DEVICE_TOKEN` is not enforced in the container.** `server/.env` had a valid
   token, but a different well-formed token still got `session_ready`.
   `docker-compose.yml` has no `env_file` entry and the image does not contain
   `.env`, so the variable is empty inside the container. Step 1's statement that
   this token is the only one that may open a session is therefore not true for the
   Docker setup. `/health` does not reveal this: its `"auth": true` is a constant in
   `server/app/main.py`.
2. **The smoke script has a bug.** Its last line indexes the raw JSON string and ends
   in a `TypeError`. It should read `json.loads(await ws.recv())["type"]`.
3. **`localhost` timed out from Python on this laptop.** Connections to `[::1]:8000`
   hang, while `127.0.0.1:8000` answers immediately. Using
   `ws://127.0.0.1:8000/ws/translate` works. This may be specific to this machine.
4. **Uvicorn logs the peer IP for each WebSocket connection** (here the Docker
   gateway, `172.19.0.1`), despite `--no-access-log`. Step 5d says log lines contain
   only session ids, latencies and exception types. No audio or transcript text was
   logged.
5. **The server tests read the developer's `server/.env`.** `Settings` loads `.env`
   from the working directory, and `make_settings` in `server/tests/conftest.py` does
   not override `device_token`. With the token from step 1 in place, 17 tests in
   `test_protocol.py` and `test_ws_rate_limit.py` fail because they connect with
   `"a" * 64`. CI does not see this because it has no `.env`. Until this is fixed, run
   the tests with an empty `DEVICE_TOKEN` environment variable. Both runs used the repo
   venv with Python 3.14.

Close codes checked in addition: malformed token 4001, `cloud_consent: false` 4003,
message flood 4008.

Not run: optional step 4b (accounts smoke), because it prints passwords and a TOTP
secret once.
