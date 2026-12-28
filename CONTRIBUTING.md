# Contributing

## Workflow

1. Create a branch for each feature:
   `git checkout -b feature/<short-name>`
2. Commit your work on that branch. Keep commit messages short and to the point,
   imperative mood, e.g. `Add fake ASR service`, `Fix PCM buffer overflow check`.
3. Open a pull request against `main` and have it reviewed before merge.

## Commit rules

- One feature or fix per commit.
- Short subject line (max ~60 characters), no body unless truly needed.
- No attribution footers, no generated/AI signatures, no co-author lines in commits.

## Never commit

- Audio files, recordings, participant or consent data.
- Model weights or downloaded models.
- Secrets: `.env`, keys, tokens, credentials.
- Documents copied from Notion (`docs/*.pdf`, `docs/compliance.md`, `brand/`).

These are enforced by `.gitignore`; do not override it with `git add -f`.
