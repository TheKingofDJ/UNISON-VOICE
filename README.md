# Unison Voice

> **Speak without limits.**

Copyright (c) 2026 Unison Voice contributors. Licensed under the [MIT
License](LICENSE).

Unison Voice is an assistive AI concept for adults whose speech is difficult
for others to understand because of a motor speech disorder, such as
dysarthria or apraxia of speech. It aims to learns an individual's way of speaking German
and helps turn their own utterances into clear German text and/or
synthesized speech, while keeping the person in control of what is
communicated.

![Unison Voice logo](logo.jpg)

## Current status: research and concept phase

We are **in the research and concept phase** of the DHBW INDIS challenge
(INDIS phase 2, until 31 January 2027). The repository contains a running
app and server, but with **fake AI services**: it does not recognise real
speech yet. We are not presenting a finished medical product or a validated
speech model. Our immediate priorities are:

- interviewing affected adults, relatives and speech and language therapists;
- turning the requirements analysis into a system architecture and a click
  prototype;
- measuring a baseline with unadapted speech recognition;
- preparing consent material, the data protection impact assessment and the
  ethics review for user tests.

The project is being shaped with affected people, rather than designing for
them without their input. Research participation, consent, accessibility, and
participant safety come before model performance.

The current dev state is: Participants speak, see a normalised sentence with alternatives,
confirm one, and the phone speaks it. This repository currently ships the complete
product shape with **fake AI services**; the real models plug in behind the documented
interfaces (see `docs/plugging-in-models.md`).

> Research prototype. Not a medical device claim, not cleared for real participant
> data — synthetic test data only until the DPIA is done.

The current project documents are in [`docs/`](docs/):

| Document | Version | Language |
| --- | --- | --- |
| [Intended purpose (Zweckbestimmung)](docs/Unison_Voice_Zweckbestimmung_v1.0.1.pdf) | 1.0.1, 07.12.2026 | German |
| [Requirements analysis (Anforderungsanalyse)](docs/Unison_Voice_Anforderungsanalyse_v1.1.pdf) | 1.1, 07.12.2026 | German |
| [Architecture, risks and plan of action](docs/Unison_Voice_Architektur_v2.1.pdf) | 2.1, 07.12.2026 | English |
| [Consistency check (Konsistenzprüfung)](docs/Unison_Voice_Konsistenzpruefung_2026-12-07.pdf) | 07.12.2026 | German |
| [Concept statement for INDIS (draft)](docs/Unison_Voice_Concept_Statement_INDIS_v2.1.pdf) | 2.1, 22.12.2026 | German |
| [Concept statement for project partners (draft)](docs/Unison_Voice_Concept_Statement_Partner_v2.1.pdf) | 2.1, 22.12.2026 | German |

Where this README and the intended purpose differ, the intended purpose
applies.

## The challenge

People with speech disabilities are often not understood in everyday life,
especially by people who do not know them. Uncertainty and fear of
misunderstandings can cause people to avoid conversations with strangers,
which may contribute to social isolation.

The challenge is to design a personalized AI assistant trained on an
individual's speech that translates their utterances into a form others can
understand. Students and collaborators will explore the technical, social,
ethical, and legal aspects of such a solution.

The intended outcome is a concept or prototype of a personalized AI assistant
for speech translation that supports greater participation and
self-determination.

## Intended purpose in brief

- **Who:** adults (18+) with motor speech disorders: dysarthria (for example
  after a stroke or traumatic brain injury, or with Parkinson's disease,
  multiple sclerosis, ALS or cerebral palsy) and apraxia of speech.
- **Not included:** aphasia as the main disorder, stuttering (for now),
  children and young people under 18 (a later extension that needs a new
  intended purpose), languages other than German, telephony.
- **What:** everyday face-to-face conversations in German. The app reproduces
  what was said, not what was meant, and never adds content.
- **What not:** no diagnosis, no therapy, no exercise feedback, no assessment
  of speech or health. Voice cloning comes after the MVP at the earliest.

## Vision and goals

- Make everyday communication more accessible without replacing the user's
  voice, agency, or decisions.
- Develop personalized support rather than assuming that one model works for
  every speaker or condition.
- Understand the needs and perspectives of people with speech disabilities
  through responsible co-design.
- Provide understandable text and/or speech, with the person choosing how
  much review happens before output.
- Demonstrate measurable progress against a transparent baseline.

The relevant Sustainable Development Goals are **SDG 3 (Good Health and
Well-being)** and **SDG 10 (Reduced Inequalities)**.

## Who we want to collaborate with

The project depends on collaboration with:

- adults with motor speech disorders and their families or support networks;
- speech-language pathologists and other clinical professionals;
- self-help groups and organizations working in inclusion and accessibility;
- researchers and institutions with relevant datasets or ethics expertise;
- technology and AI experts who can help evaluate safe, maintainable
  solutions.

We are actively reaching out to organizations and professionals who work with
these communities. The challenge contact listed in the source brief is
**Dr. Marcella Rosenberger**.

## Repository layout

```
client/              Flutter app (iOS, Android, web)
server/              FastAPI backend: accounts, consent sync, fake ASR/normalizer/TTS
docs/                source documents and contracts (PDFs tracked by the team)
brand/               logo assets (local only, not committed)
docker-compose.yml   cpu profile (fakes) / gpu profile (Architecture v3, reference)
```

## Quickstart (backend, fake AI)

```bash
docker compose --profile cpu up --build
# then: curl http://localhost:8000/health
```

Or without Docker:

```bash
cd server
python -m venv .venv && . .venv/Scripts/activate   # Windows Git Bash
pip install -r requirements.lock.txt
python -m uvicorn app.main:app --port 8000 --no-access-log
python create_local_admin.py   # first admin and a test user; prints passwords once
```

Settings come from environment variables or `server/.env` (template:
`server/.env.example`). `docker-compose.yml` loads `server/.env` into the
container (`env_file`), so a `DEVICE_TOKEN` set there is enforced; `/health`
reports whether a device token is actually required (`"auth": true|false`).

Run the server test suite. `DEVICE_TOKEN` must be empty for it, otherwise the
protocol tests fail:

```bash
cd server && DEVICE_TOKEN= python -m pytest tests -q
```

## Client

```bash
cd client
flutter pub get
flutter test --exclude-tags integration
UNISON_PYTHON=../server/.venv/Scripts/python flutter test test/integration_server_test.dart
flutter run
```

The integration tests start their own server; `UNISON_PYTHON` is the Python
that has the server packages.

In the browser:

```bash
flutter build web && python selfhost_canvasakit.py && python spa_server.py
# then: http://localhost:8100
```

`selfhost_canvasakit.py` is not optional: without it the page loads parts from
Google servers. The app talks to `localhost:8000`; change that with
`--dart-define=UNISON_API_HOST=host:port`, and switch to TLS with
`--dart-define=UNISON_API_SCHEME=https` (the WebSocket then uses `wss://`;
anything other than http/https fails the build). The server accepts browsers
from `localhost:8100` only; list other origins in `UNISON_ALLOWED_ORIGINS`.

### How the app behaves today

- **First visit on the web:** `/login` → `/about` → `/consent` → home. An
  account is optional. Phones start with the consent screen.
- **Consent:** every switch starts off. Without cloud consent all processing
  stays on the device. Signed-in users get their choices back from the server.
  If those cannot be loaded, a banner asks for a review; consent is never
  assumed.
- **Speaking:** hold the button (or activate it with a screen reader). The turn
  ends when the button is released or after the configured pause. The
  microphone is open only during a turn, in the browser as well.
- **Settings in effect:** output mode, pause length (0.8–2.0 s, default 1.2 s),
  text size, reduced motion, language. Glossary terms and released correction
  pairs are sent along in cloud sessions.
- **Cloud and offline:** without an answer from the cloud in time, the same
  recording is processed on the device. The limit adapts to the server: three
  times the median answer time, at least 2 s and at most 10 s; 10 s before the
  first measurement.
- **Storage:** encrypted database on phones. In the browser only memory:
  reloading the page clears glossary and settings.

## Accounts

Sign-up needs an invitation code from an admin. Accounts hold a username, a
password hash (Argon2id) and the consent choices, but no audio, transcripts or
glossary.

| Endpoint | Purpose |
| --- | --- |
| `POST /auth/signup`, `/auth/login`, `/auth/logout`, `/auth/reset` | account session: HttpOnly cookie in browsers, `X-Session-Token` header in the phone app |
| `GET /auth/me` | who is signed in |
| `GET`, `PUT /auth/consents` | consent choices of the account |
| `POST /auth/ws-ticket` | ticket for one WebSocket connection |
| `POST /auth/totp`, `POST /auth/me/delete` | second factor for admins; delete the own account |
| `/admin/*` | invitations, users, audit log; admins with a second factor only |

A session ends after 12 h without use and after 7 days at the latest. Logging
out while offline takes effect on the device at once; the server session is
revoked on the next contact. Deleting the account also deletes the local
databases, recordings and keys.

## WebSocket protocol (`/ws/translate`)

Signed-in clients connect with `?ticket=…` from `POST /auth/ws-ticket`. A
ticket works once, for 30 s, and only while its session is live. A bad ticket
closes the connection with **4001**. Without an account there is no ticket, and
the `device_token` in `session_start` identifies the device instead.

1. `session_start` — `{device_token, cloud_consent: true, language, glossary[], correction_pairs[]}`
   → `session_ready` `{session_id}`. Neither ticket nor valid device token →
   close **4001**; missing consent → close **4003**; message flood → close **4008**.
2. Binary frames: 16 kHz mono s16le PCM in short pieces, max 30 s / 960 000 bytes total.
3. `utterance_end` → `transcript_result`
   `{raw, normalized, candidates[≤3], confidence, latency_ms}`. No audio is
   prepared or sent at this point.
4. `synthesize` `{text}`, sent when the user confirms a sentence (in mode 1 right
   after the result) → binary WAV → `tts_end`.

## Deployment notes (before any real pilot)

- TLS 1.3 (`wss://`) only, reverse proxy with `proxy_buffering off`, body logging off.
- Build the client with `--dart-define=UNISON_API_SCHEME=https --dart-define=UNISON_API_HOST=<host>`
  for any deployment: session cookies, tickets and audio must not travel unencrypted.
- WebSocket tickets live in the memory of one server process: run one worker, or
  route a client's requests to the same one.
- Host swap disabled; container runs non-root with `ulimit -c 0` and tmpfs `/tmp`.
- Zero-payload logging: no audio, transcripts or user text in any log line.
- Audio is processed in memory and not stored; no claim of cryptographic RAM erasure.
- EU/German hosting only for Art. 9 voice data, with a signed Art. 28 AVV
  (e.g. Hetzner GEX44 Falkenstein/Nuremberg or OVHcloud EU — Architecture v3).
- No analytics, tracking or crash-reporting SDKs anywhere.

## Measuring latency (Z-04)

The measured time runs from the detected end of speech until the intelligible
version is on screen. Speaking, the pause and the review are not included. The
report gives number of turns, median and 95th percentile for online, offline,
and turns where the cloud failed and the device took over.

- On a device: `flutter run --profile --dart-define=UNISON_LATENCY_REPORT=true`
  prints a line `unison_latency {…}` after each turn. It contains durations only.
- Against a local server: `UNISON_LATENCY_TURNS=50 flutter test
  test/integration_server_test.dart --plain-name "latency report"`

With the fake AI services every result is about 600 ms, the minimum time the
"processing" screen is shown. These are not product numbers.

## Proposed product concept

Unison Voice should offer one simple interface with two processing modes:

1. **Online mode:** a cloud pipeline for higher-accuracy automatic speech
   recognition (ASR), phrase matching and text-to-speech (TTS), used only with
   explicit consent. Audio is processed in memory and not stored.
2. **Offline mode:** an on-device mode for privacy, resilience, and
   situations without a reliable connection, with openly explained lower
   recognition accuracy.

The user remains in control and chooses one of three **output modes**
(decided on 19 November 2026):

1. **Direct:** output right after the end of speech, without review; a stop
   button cancels the output immediately.
2. **With review (default):** the raw transcript, the suggested clear version
   and alternatives appear first; output only after release.
3. **Display only:** review as in mode 2, then large text on the screen,
   without sound.

In every mode the app shows uncertainty instead of hiding it, offers typing,
symbols and saved phrases as fallbacks, and never invents facts, adds meaning,
or silently changes the user's intent.

### Research architecture

The current technical direction is provisional (details in architecture
v2.1):

| Layer | Research direction |
| --- | --- |
| Client | Flutter mobile app with capture, voice activity detection, UI with the three output modes, and playback |
| Service boundary | Abstract `SpeechTranslationService` so online and offline engines can be compared |
| Cloud ASR | faster-whisper with Whisper large-v3-turbo, adapted per user |
| Offline ASR | whisper.cpp, initially with a base or small model |
| Normalization | Phrasebook and constrained candidates first; an LLM only when evaluation justifies it |
| TTS | German Piper voices on the server only, because Piper is GPL: kerstin (medium) as the female voice, thorsten (medium) as the male voice; phone system voice proposed for offline mode |
| Profile store | Local SQLite; server storage only with explicit consent |

### Assumed end-to-end workflow

The following describes the workflow we currently assume for a single
utterance. It is a design hypothesis to validate with participants, not a
promise that every step or technology has been finalized.

1. **Prepare the profile.** With explicit consent, the user completes short,
   low-fatigue recording sessions. The app stores approved vocabulary,
   preferred phrases, correction pairs, endpointing preferences, and
   voice-output settings. The user can review or delete this information.
2. **Capture speech.** The mobile app records 16 kHz mono audio, keeps a small
   in-memory pre-roll so initial sounds are not clipped, and uses voice
   activity detection (VAD) to find the start and end of an utterance.
   The pause length is configurable per user, and tap-to-send is available,
   because longer pauses can be part of a person's natural speech.
3. **Choose a processing path.** A router checks the user's consent and
   privacy setting, connectivity, measured latency, and device capability. It
   sends the utterance to the cloud path only with consent, or keeps it on the
   device. If the connection fails, the current utterance is retained only in
   local memory long enough to retry offline.
4. **Recognize the words.** The selected ASR engine produces a transcript,
   confidence information, and, where possible, alternative hypotheses. Parts
   of the sentence are processed while the person is still speaking.
5. **Personalize and normalize.** The service compares the transcript with the
   user's phrasebook, vocabulary, and verified correction pairs. It may fix
   word boundaries or grammar, but it must not add facts or alter the user's
   intended meaning.
6. **Review or output.** In modes 2 and 3 the interface shows the raw
   transcript, the proposed clear version, and alternatives; the user can
   accept, edit, reject, type, or use symbols instead. In mode 1 this step is
   skipped and a stop button cancels the running output.
7. **Communicate the result.** The app displays the text and/or produces
   synthesized speech. The synthetic voice is recognisable as synthetic, and
   an optional notice informs conversation partners.
8. **Learn only from approval.** A correction becomes a training signal only
   when the user explicitly approves saving it. The system must not silently
   retrain on private conversations.

In simplified form:

```text
User speech
    -> capture + VAD
    -> online/offline router (online only with consent)
    -> ASR transcript + confidence
    -> phrasebook/constrained normalization
    -> user review (modes 2 and 3) or direct output with stop button (mode 1)
    -> text and/or synthesized speech
    -> optional, consented correction
```

### Architecture assumptions to validate

The current concept depends on these assumptions:

- one shared interface can hide differences between cloud and on-device
  engines without weakening safety or accessibility;
- personalization is a precondition: a German case study from KIT found that
  unadapted Whisper produced more errors than words, while 1.4 hours of the
  speaker's own data gave the largest improvement. How much recording is
  reasonable for our users is still open;
- cloud processing can improve accuracy, but some users will require a local
  mode because of privacy, connectivity, or institutional constraints;
- phrase matching and candidate selection will be more reliable for the MVP
  than unconstrained generative rewriting;
- a German TTS voice can provide understandable output without claiming to
  reproduce the user's biological voice;
- users benefit from visible uncertainty and review, even if this adds
  interaction time;
- personalization also helps people with apraxia of speech, whose errors vary
  even for the same utterance;
- real participant testing is necessary to tune VAD, pause handling, latency,
  accessibility, and fatigue; public benchmark scores alone are insufficient.

These assumptions are open research questions. They must be tested against a
vanilla ASR baseline with participant and therapist feedback before we
optimize or describe the architecture as validated.

These are research candidates, not final technology choices. Every model,
plugin, voice, and dataset must be tested for quality, maintenance, and
licence compatibility before adoption.

## Data and personalization research

Public datasets can help establish baselines, but they will not by themselves
make the system work for a specific person. Personalized recording data,
verified correction pairs, and a user-maintained phrasebook are expected to be
central to usefulness.

Candidate sources include:

- **UA-Speech** and **TORGO** for English dysarthric-speech benchmarks
  (research or non-commercial terms);
- the **Saarbrücken Voice Database** (CC BY 4.0) for voice-pathology and
  preprocessing research, not as a complete dysarthric ASR training set;
- **Euphonia** as a methodology and research reference, noting that it is not
  an openly downloadable dataset;
- `chuber/dysarthric-speech` from KIT: verified on 18 November 2026 as one
  German speaker with dysarthria, about 92 hours of read speech, CC BY-NC 4.0
  and gated access. It is useful for research only; models trained on it must
  not go into a commercial product;
- synthetic speech only as a carefully evaluated augmentation experiment.

Before using any source, we verify consent and provenance, speaker
representation, access restrictions, licence terms, and whether the data is
appropriate for the intended purpose. Recording sessions are developed with
therapists and participants and spread across several sessions.

## Privacy, ethics, and legal questions

This project is exploratory and this section is not legal advice. We will
obtain specialist advice before collecting participant data with the app or
launching a pilot.

Our preliminary assessment (intended purpose, section 9): software that
compensates for a speech disability is probably a medical device under the
EU Medical Device Regulation, probably class I. Under Article 6(1) of the EU
AI Act it would then probably not be a high-risk AI system, because class I
needs no third-party conformity assessment. Synthetic audio must still be
disclosed (Article 50). A legal consultation will check this assessment.

Voice recordings, transcripts, correction pairs, phrasebooks, and voice
profiles may reveal health information and must be treated as sensitive
personal data. The plan includes:

- explicit, informed consent in plain language, with separate opt-ins for
  interviews, online processing and storing data for personal training;
- people under legal guardianship consent themselves if they understand the
  processing; the guardian is involved only in narrowly defined cases;
- a Data Protection Impact Assessment (DPIA) before tests with the app;
- clear processor and cloud-hosting agreements;
- minimal, opt-in cloud processing and a deletion function;
- protection against accidentally retaining bystanders' audio;
- documented retention, logging, crash-reporting, and backup behavior;
- no recordings, real names or health information in team tools such as
  Notion, chat apps or GitHub;
- an ethics review before user tests (application by January 2027);
- transparency where output is synthetic.

Voice cloning also requires explicit permission and safeguards against
impersonation. We will not promise impossible "zero retention" guarantees:
the accurate engineering claim is that audio is processed in memory and not
intentionally stored, subject to a review of logs, proxies, crash dumps,
monitoring, swap, and GPU behavior.

The team also needs a formal agreement covering entity structure, founder
liability, intellectual property, data ownership, software and font licences,
challenge terms, employer or dual-study restrictions, insurance, consumer
rights, app-store rules, and protection of the "Unison Voice" name. Operating
without an agreement may create a default civil-law partnership (GbR) with
personal liability.

## Roadmap (INDIS schedule)

Official INDIS dates (INDIS session 1, 20 Oct 2026): kick-off 9 to 11 Oct 2026;
online sessions on 20 Oct and 8 Dec 2026 and on 19 Jan, 16 Feb, 16 Mar,
20 Apr and 15 Jun 2027; in-person deep dives on 25 Nov 2026 and 11 May 2027;
interim event on 3 Mar 2027 (in person); final event in June or July 2027
(the exact day was not published as of 7 Dec 2026). The phase periods below
are the team's own planning.

| INDIS phase | Period | Technical work | Checkpoint |
| --- | --- | --- | --- |
| Phase 1: Deep dive | until 8 Dec 2026 (session 3) | German voice decision, dataset check, licence table, evaluation protocol, first contact with speech therapy | A: session 3 on 8 Dec 2026 |
| Phase 2: Concept | 23 Nov 2026 to 31 Jan 2027 | System architecture and interfaces, pipeline skeleton, baseline with unadapted Whisper, decision on LoRA or full fine-tuning, click prototype, ethics review application | B: architecture and baseline values, 31 Jan 2027 |
| Interim event | 3 Mar 2027, in person | Pitch with concept, click prototype, architecture and baseline values | |
| Phase 3: MVP | 15 Feb to 30 Apr 2027 | End-to-end cloud MVP, personalization with consent, reduced offline mode (phrase matching, no on-device LLM) | C: MVP runs on real phones, 30 Apr 2027 |
| Phase 4: Testing | 12 Apr to 28 May 2027 | User tests with adults (18+), comparison with the baseline | |
| Iteration and finalization | 3 May to 30 Jun 2027 | Improvements, documentation, evaluation | D: final report, 30 Jun 2027 |
| Final event | June/July 2027, day not yet published | Final pitch and demonstration of the evaluated prototype | |

The June 2027 target is a small, evaluated prototype, not a certified or
mass-deployed medical device.

## Success measures

- Word error rate and character error rate by participant and speech profile,
  against an unadapted Whisper baseline.
- Whether the correct intended phrase appears in the top one or three
  candidates.
- Rate of fluent but wrong outputs.
- Time from end of speech to the intelligible version: target under three
  seconds (requirement Z-04), measured on the prototype on real devices,
  reported as median and 95th percentile, separately from pause and review
  time.
- Review, fallback, and correction rates, and how often users keep mode 2.
- Participant and therapist measures of fatigue, confidence, satisfaction, and
  perceived autonomy.
- Crash-free sessions and peak memory on representative devices.

## Current risks and boundaries

The largest product risk is a fluent but wrong sentence. Review before output
as the default, candidate suggestions, constrained normalization, and
non-speech fallback are more important than maximizing automation.

Other open risks include limited and non-representative datasets, the amount
of personal recording needed, lower offline accuracy for severe dysarthria,
endpointing that cuts off long pauses, model and voice licences, plugin
maintenance, device memory limits, and unsettled medical-device and AI
regulation. We will measure these risks and narrow scope rather than hide
uncertainty.

Diagnosis, therapy features, telephony, languages other than German, users
under 18, large-scale deployment, and certification as a medical device are
**out of scope**. Personalized voice cloning comes after the MVP at the
earliest and is not part of the INDIS scope.

## Design identity

The visual direction uses deep navy, petrol, ocean, lagoon, cyan, ice, and
white:

- Deep sea `#081827`
- Night blue `#21455C`
- Petrol `#1F7B9A`
- Ocean `#1595B6`
- Lagoon `#0DB6D6`
- Cyan `#16C4E3`
- Ice `#EAF8FC`
- White `#FFFFFF`

The working type direction is Manrope for headings and body copy, with
Fraunces Italic reserved for emotional emphasis. Internal PDF documents use
the LaTeX house style in `docs/tex/unisonvoice.sty`.

## Repository notes

Project documents live in [`docs/`](docs/) as PDFs. Their LaTeX sources are in
[`docs/tex/`](docs/tex/); build each with `lualatex <file>.tex`, run twice,
and copy the PDF to `docs/`. Build artefacts in `docs/tex/` are ignored by
git.

## Open source license

Unison Voice is open-source software released under the **MIT License**.
You may use, copy, modify, merge, publish, distribute, sublicense, and sell
the software, subject to the terms in [LICENSE](LICENSE). The license does
not grant rights to personal data, participant recordings, voice profiles,
third-party datasets, model weights, fonts, trademarks, or other assets whose
terms are separate. Review each dependency and data source before
redistribution.

## Contact

**Zhale Daud** (`zhale.daud@outlook.com`)
**Ayush Diyundi** (`AyushDiyundioffi@gmail.com`)
**Mira Holzer** (`m.holzer@posteo.de`)
**Jonathan Jeschke** (`jeschke-j@web.de`)

## Contributing

See `CONTRIBUTING.md`: branch → short commit → pull request. No AI attribution in commits.
