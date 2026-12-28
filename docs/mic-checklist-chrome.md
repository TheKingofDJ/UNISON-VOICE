# Manual mic checklist — Chrome (desktop)

Run against the local stack: server on `:8000` (native venv or Docker), web app on
`:8100` (`cd client && flutter build web && python selfhost_canvasakit.py && python
spa_server.py`). Record the result per line. Everything must work **without** the
cloud consent — offline first.

## 1. Permission after consent only

- [ ] Fresh profile (or `chrome://settings/content/microphone` → remove the site),
      open `http://localhost:8100` in an Incognito window.
- [ ] The browser must NOT ask for microphone permission on load, during
      onboarding, or on Home.
- [ ] Open Talk and press-and-hold the mic → **now** Chrome asks for permission.
- [ ] Deny it once → the app shows the error state with "Erneut versuchen", no crash.
- [ ] Allow it → the waveform bars move while speaking (live mic level).
      Expected: bars vary with the voice, flat in silence.

## 2. Mic released after stopping

- [ ] While listening: Chrome's tab shows the recording indicator (red dot).
- [ ] Release the button (utterance ends) → the indicator disappears within ~2 s.
- [ ] `chrome://media-internals` shows no active audio capture after stopping.
- [ ] Re-press the mic → capture restarts without a page reload.

## 3. Pause length respected (hands-free / end-of-speech)

- [ ] Settings → Pausenlänge: set to 2,0 s.
- [ ] Hold the mic, speak, then stay silent for ~1,5 s **while still holding** —
      the app must NOT end the utterance (pause < 2,0 s).
- [ ] Stay silent past 2,0 s → the utterance ends by itself (result appears).
- [ ] Set Pausenlänge to 0,8 s and repeat: the utterance ends after ~0,8 s of
      silence. (Interim amplitude endpointing; Silero VAD replaces it once
      self-hosted — the `vad` package currently loads code from an external URL
      and is blocked.)

## 4. Output modes (Settings → Ausgabemodus)

- [ ] **Modus 2 — Mit Prüfung (default):** after an utterance the Result screen
      shows raw + suggestion + alternatives; **no sound before "Sprechen"**;
      tapping Sprechen plays the synthetic voice; tapping Stopp (same button)
      stops the audio immediately; Abbrechen discards without playing.
- [ ] **Modus 1 — Direkt:** audio starts right after the utterance ends, without
      confirmation; the Stopp button is visible the whole time and stops playback
      instantly.
- [ ] **Modus 3 — Nur Anzeige:** no audio at all, no Sprechen/Stopp buttons; the
      sentence appears as large text only.
- [ ] In every mode the spoken voice is recognisably synthetic and the WAV carries
      the AI-generated marker (visible badge if enabled in Settings).

## Notes

- Web storage is in-memory: a page reload returns to onboarding and clears the
  glossary — expected for now (no SQLCipher in browsers).
- The mic is captured only while the hold-to-talk button is active; there is no
  background recording.
- Report deviations with the Chrome version (chrome://version) and the commit hash.
