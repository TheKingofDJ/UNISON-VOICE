# Rollback

Short, boring steps. Read once, act fast when it matters.

## 1. Revert a merged pull request

```bash
git checkout main && git pull origin main
git revert -m 1 <merge-commit-sha>
git push origin main          # a normal PR review applies
```

- `<merge-commit-sha>` is the "Merge pull request #N" commit on main.
- `-m 1` keeps main's history line.
- Conflicts: resolve by hand, the intent is "restore main to the state before
  that pull request". Check `git diff <merge-sha>^..main` afterwards.
- CI runs on the revert push — wait for green before declaring the rollback done.

## 2. Redeploy the previous release

Releases are artifacts on GitHub Releases (`v*` tags); nothing deploys
automatically.

1. Open the Releases page, download the assets of the **previous** `v*` tag:
   `unison-voice-web-<old-tag>.zip` and `unison-voice-api-<old-tag>.tar`.
2. Server: `docker load -i unison-voice-api-<old-tag>.tar` then start the
   container from the loaded image tag (same run command as
   `docs/docker-check.md` step 2). Health-check `/health` before routing
   traffic to it.
3. Web: replace the deployed `build/web` content with the zip's content
   (however the current host is updated — manual upload at this stage).
4. Verify: `/health` returns the expected JSON and one browser round trip
   works.

## 3. What a rollback does NOT undo

- **Database changes** — `server/data/accounts.db` (accounts, sessions,
  invitations, consent choices). The schema is created idempotently by the
  running code; rolling back the image does not remove rows the newer code
  wrote. If a rollback must also undo data, that is a manual, reviewed
  database operation — never automatic.
- **Stored user data** — accounts, consents, deletion records. GDPR deletions
  are final: a rollback does not resurrect deleted accounts or consent
  records, and it must not.
- **Client-side local data** — encrypted profile/training stores on devices
  keep their schema; an older app version opening newer data must degrade
  safely (it does: unknown schema → in-memory fallback), but data written by
  the newer version is not migrated back.
- **Revoked sessions and rotated TOTP secrets** — they stay revoked/rotated.

## 4. When to roll back vs. fix forward

Roll back if the defect corrupts data or breaks login for everyone. Fix
forward for everything else — a revert that drops needed fixes costs more
than a targeted patch.
