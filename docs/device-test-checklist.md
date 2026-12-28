# Manual test checklist — real phone (Android/iOS)

Prerequisites: `flutter build apk --debug` (or `flutter run`) with the server
reachable at `ws://<host>:8000` (native venv or Docker). Record the result per
line with the device model and OS version.

## 1. Microphone permission and release

- [ ] Fresh install: no mic permission prompt on launch, onboarding, or Home.
- [ ] Hold the mic button → the OS permission dialog appears **now** (first use only).
- [ ] Deny → error state with "Erneut versuchen", no crash; retry after granting in
      OS settings works.
- [ ] Allow → waveform bars move with the voice; flat in silence.
- [ ] Release the button → the OS mic indicator (Android: green dot / iOS: orange
      dot) disappears within ~2 s.
- [ ] Background the app during listening → capture stops (no background recording).

## 2. Pause detection (end-of-speech)

- [ ] Settings → Pausenlänge 2,0 s: speak, pause 1,5 s while holding → the
      utterance does NOT end; pause past 2,0 s → it ends (amplitude endpointing
      with a learned noise level; also try it in a noisy room).
- [ ] Pausenlänge 0,8 s: the utterance ends after ~0,8 s of silence.
- [ ] Tap-to-send: a quick tap starts, a second tap ends — independent of pauses.

## 3. Output modes (Settings → Ausgabemodus)

- [ ] **Modus 2 — Mit Prüfung (default):** result screen shows raw + suggestion +
      alternatives; no sound before "Sprechen"; Sprechen plays the synthetic
      voice (system TTS, de-DE); Stopp cancels immediately; Abbrechen discards.
- [ ] **Modus 1 — Direkt:** audio starts right after the utterance, no
      confirmation; Stopp always visible and works instantly.
- [ ] **Modus 3 — Nur Anzeige:** no audio, no Sprechen/Stopp; large text only.
- [ ] The voice is recognisably synthetic; the optional partner notice badge
      (Settings) shows on the result screen.

## 4. Intro video (launch)

- [ ] Cold start: the brand intro video plays muted, once, then the app appears.
- [ ] OS reduce-motion (Android: "Animationen entfernen" / iOS: "Bewegung
      reduzieren") ON → no video; the static logo shows briefly, then the app.
- [ ] Airplane mode ON → the video still plays or the app proceeds (never blocks
      offline start).
- [ ] Kill the app mid-video → the next start works normally.

## 5. Offline use

- [ ] Airplane mode ON, cloud consent OFF: speak → confirm → playback works
      end to end; the offline badge shows.
- [ ] Airplane mode ON, cloud consent ON: the ACK timeout falls back to offline
      mid-utterance; the local buffer is re-run on-device (no data leaves).
- [ ] No crash, no infinite spinner in either case.

## 6. Data surviving a restart

- [ ] Consents: toggle both switches ON, kill and restart the app → onboarding is
      skipped (decision restored); the switches still show ON.
- [ ] Glossary: add a term and a correction pair, restart → both persist.
- [ ] Settings: change pause length and output mode, restart → both persist.
- [ ] Withdrawal: withdraw all consents, restart → all switches OFF, the "Meine
      Daten" screen is empty.
- [ ] Delete all data: confirm → every list is empty after restart.
- [ ] The training-sample DB is encrypted at rest: pull the DB file via
      `adb backup`/device file explorer and verify it is not plaintext SQLite
      (header must not read "SQLite format 3").

## Browser results (28.12.2026, `feature/web-mic`)

Automated run of the release web build in headless Edge 159 on Windows with a
**fake microphone** (synthetic tone, no voice). "Released" means the browser's
audio track reports `ended`. The recording indicator itself is not visible in a
headless browser: look at it once in Chrome with `docs/mic-checklist-chrome.md`.

| Check | Result |
|---|---|
| Mic not requested before the first press (launch, onboarding, Home, Talk) | pass |
| Permission denied → error state with "Erneut versuchen", no mic opened | pass |
| Mic released after Stopp | pass |
| Mic released after leaving the Talk screen | pass |
| Mic released when the button is let go while the permission prompt is open | pass (back to idle, late mic closed) |
| Turn ends by itself after the pause (default 1,2 s) and the mic is released | pass |
| Requested settings: 16 kHz, mono, auto gain off, echo cancellation on | pass |
| Cloud path: audio reaches the server, result appears | pass |

Still open: real voice, real microphones, background noise, the visible
recording indicator, and sections 1–6 above on phones.

The first audio frame arrived 0,7–2,6 s after the mic started, on a busy laptop
with a fake device. The screen already says "Ich höre zu …" by then, so words
spoken in that gap are lost. Measure it on real devices.

## Notes

- Web-only gaps (no SQLCipher, in-memory store) do not apply on phones.
- Report deviations with device model, OS version, app commit hash
  (`git rev-parse --short HEAD`), and the server commit hash.
