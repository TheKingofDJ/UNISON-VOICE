# Docker check — Unison Voice backend (fake AI)

For: teammate with a **Windows laptop + Docker Desktop (WSL2 backend)**, running the
`cpu` profile. Every step lists the expected result. Copy the results template at the
bottom, paste real output, and send it back.

Work on a branch per `CONTRIBUTING.md`; do not commit any generated files.

## 0. Pull main and record the commit

```powershell
git clone https://github.com/TheKingofDJ/UNISON-VOICE.git
cd UNISON-VOICE
git pull origin main
git rev-parse --short HEAD
```

**Expected:** clone succeeds; `git rev-parse` prints a short hash (put it in the report).

## 1. Create your own `.env` with a new device token

```powershell
cd server
python -c "import secrets; print(secrets.token_hex(32))"   # -> 64 hex chars
Copy-Item server\.env.example server\.env   # from repo root: Copy-Item server\.env.example server\.env
notepad server\.env                          # set DEVICE_TOKEN=<your 64 hex chars>
```

**Expected:** `server/.env` exists with `DEVICE_TOKEN=<64 hex>`. Never commit this file
(`.gitignore` blocks it). This token is the only one that may open a WebSocket session.

## 2. Build and start

```powershell
docker compose --profile cpu up --build -d
docker compose --profile cpu ps
```

**Expected:** image builds without errors; `unison-voice-api-cpu` is `Up`;
`docker compose --profile cpu ps` shows port `0.0.0.0:8000->8000/tcp`.

## 3. Health check

```powershell
curl.exe http://localhost:8000/health
```

**Expected:** `{"status":"ok","asr":"fake","normalizer":"fake","tts":"fake","tts_ready":true,"auth":true}`

## 4. Run the server tests inside the container

```powershell
docker compose --profile cpu exec api-cpu sh -c "pip install -q pytest pytest-asyncio && python -m pytest /app/tests -q"
```

Wait — the image ships only `app/`. Run the tests from the repo instead (they use the
same code):

```powershell
cd server
python -m venv .venv
.venv\Scripts\pip install -q -r requirements.lock.txt
.venv\Scripts\python -m pytest tests -q
```

**Expected:** `81 passed` (or more). Paste the last line.

### 4b. Accounts smoke (optional)

The API now has accounts (invite-only signup, login, admin). Bootstrap locally:

```powershell
.venv\Scripts\python create_local_admin.py
```

**Expected:** it prints an admin username/password, a pilot username/password and a
TOTP secret once. Then:

```powershell
curl.exe http://localhost:8000/health
```

The accounts DB is created automatically at `server/data/accounts.db` (gitignored —
never commit it).

## 5. Verify the hardening properties

**5a. Non-root user**

```powershell
docker compose --profile cpu exec api-cpu whoami
```
**Expected:** `appuser` (not `root`).

**5b. tmpfs on /tmp**

```powershell
docker compose --profile cpu exec api-cpu sh -c "mount | grep /tmp"
```
**Expected:** a `tmpfs` line containing `noexec,nosuid,size=128m`.

**5c. Core-dump ulimit**

```powershell
docker compose --profile cpu exec api-cpu sh -c "ulimit -c"
```
**Expected:** `0`.

**5d. No audio or transcripts in the logs**

```powershell
docker compose --profile cpu logs api-cpu
```
Then generate traffic (optional, needs a WebSocket client) and re-check:

```powershell
docker compose --profile cpu logs api-cpu | Select-String -Pattern "audio|transcript|pcm|RIFF"
```
**Expected:** log lines contain only session ids, latencies, exception types —
**no** PCM bytes, no transcript text, no RIFF markers. The grep must return nothing.

## 6. WebSocket smoke test (optional but valuable)

With Python from the venv:

```powershell
.venv\Scripts\python -c "import websockets" ; if ($LASTEXITCODE -ne 0) { .venv\Scripts\pip install -q websockets }
.venv\Scripts\python -c "import asyncio,websockets,json; token=open('server/.env').read().split('DEVICE_TOKEN=')[1].split()[0]; asyncio.run(main())" 2>NUL
```

Simpler scripted smoke test (save as `smoke.py` in the repo root, run with the venv):

```python
import asyncio, json, websockets, sys

async def main():
    # v2.1 flow: result only after utterance_end; audio only via synthesize
    # AFTER the user confirms (no pre-fetched WAV).
    async with websockets.connect("ws://localhost:8000/ws/translate") as ws:
        await ws.send(json.dumps({
            "type": "session_start",
            "device_token": "a" * 64,       # any well-formed token unless DEVICE_TOKEN is set
            "cloud_consent": True,
            "language": "de",
        }))
        print("ready:", json.loads(await ws.recv())["type"])
        await ws.send(b"\x00\x01" * 8000)          # 100 ms PCM frame
        await ws.send(json.dumps({"type": "utterance_end"}))
        result = json.loads(await ws.recv())
        print("result:", result["type"], "| candidates:", len(result["candidates"]))
        await ws.send(json.dumps({"type": "synthesize", "text": "Hallo"}))
        wav = await ws.recv()
        print("tts wav:", wav[:4] == b"RIFF")
        print("end:", (await ws.recv())["type"])

asyncio.run(main())
```

**Expected:**
```
ready: session_ready
result: transcript_result | candidates: 3
tts wav: True
end: tts_end
```

Consent is enforced: `cloud_consent: false` (or missing) closes the socket with
code 4003. Rate flooding closes with 4008; a bad token with 4001.

## 7. Shut everything down

```powershell
docker compose --profile cpu down
```

**Expected:** containers removed; `docker compose --profile cpu ps` shows nothing.
Confirm `server/.env` still exists locally and is **not** in `git status`.

---

## Results template (fill in and send back)

```
Commit hash (step 0): <short hash>
OS / Docker version: <e.g. Windows 11, Docker Desktop 4.x, engine 29.x>

Step 2 (compose up):   [PASS/FAIL] <last line of build output>
Step 3 (health):       [PASS/FAIL] <curl output>
Step 4 (pytest):       [PASS/FAIL] <pytest last line>
Step 5a (whoami):      [PASS/FAIL] <output>
Step 5b (tmpfs):       [PASS/FAIL] <mount line>
Step 5c (ulimit -c):   [PASS/FAIL] <output>
Step 5d (log grep):    [PASS/FAIL] <grep result: empty = pass>
Step 6 (smoke test):   [PASS/FAIL] <smoke output>
Step 7 (shutdown):     [PASS/FAIL] <docker compose ps output>

Anything unexpected: <notes>
```
