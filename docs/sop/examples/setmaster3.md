# Reference example — SetMaster 3

A concrete, real-world instantiation of the [Wolfpack GitHub SOP](../README.md), drawn
from the `wolfpackdata/private-repo` repo's `CLAUDE.md`. Use it to see how the general rules
land in an actual full-stack project. Where this example and the general SOP appear to
differ, the difference is **project specifics** (paths, tool names), not a rule change —
and per the precedence rule the repo's own `CLAUDE.md` is authoritative for that repo.

## Repo

- **Repo:** `wolfpackdata/private-repo` (root repository name is `private-repo`).
- Pass `-R wolfpackdata/private-repo` to `gh` when the working directory is ambiguous.

## Branch model

- Permanent: `main` (production, releasable-only) + `develop` (integration).
- Supporting branches: `prefix/issue-number-kebab-slug`; this repo uses **`fix/`** (not
  `bugfix/`) for fixes.
- Long-lived work branches seen here: `feature/setmaster3-build-1` (build #1),
  `fix/post-build1-issues` (post-build-1 fix rounds).
- Current phase: **fix rounds driven by the open issue backlog** — one issue → one branch
  → one PR into `develop`, issue left open for Ry to verify.

## Commits & PRs

- Conventional Commits with an area scope: `feat(matrix): …`, `fix(compare): …`,
  `test(e2e): …`.
- PRs **squash-merge into `develop`**.

## Issue open/close policy

- Every change gets an issue; merging its PR **must not close it**. No closing keywords
  (`Closes`/`Fixes`/`Resolves #N`) — reference plainly (`#N` / `Refs #N`).
- **Ry closes issues himself** after verifying against real data.

## Labeling

- After a PR merges to `develop`, label every issue it delivered — the issue in its
  `prefix/N-slug` branch, or the ones its `Delivers: #N` lines name; `Refs #N` labels nothing
  ([definition](../03-issues-and-labels.md#what-a-merged-pr-delivers)):

  ```sh
  gh issue edit <N> -R wolfpackdata/private-repo --add-label fixed-on-develop
  ```

- `is:open -label:fixed-on-develop` = true backlog; `is:open label:fixed-on-develop` =
  Ry's verification queue.
- **Invariant:** every issue whose fix is merged to `develop` is either
  `fixed-on-develop` **or** closed. If Ry reopens on failed verification, **remove** the
  label until a new fix merges.

## Merge policy

- **Solo repo — Ry self-merges without external review** (a risk-tiered PR still takes the
  AI Reviewer first — see [commits & PRs](../02-commits-and-prs.md)).
- SetMaster 3 has a real build and test surface, so under
  [commits & PRs](../02-commits-and-prs.md) it carries **one inexpensive CI workflow on PRs
  into `develop`** as the reproducible gate: `.github/workflows/ci.yml` (private-repo #304), with
  two jobs —
  - `backend`: `pytest` on Python 3.14 against `release/requirements.txt` (the golden-master
    tests skip on the runner, because their cache is machine-local by design);
  - `frontend`: `npm run build` (typecheck + bundle) and `npm run test` (vitest).

  Deliberately **not** in CI, because they are the expensive half: Playwright e2e, the launcher
  smoke check, and the golden-master tests.
- **Both CI jobs are required checks on `develop`** through a **repo-level** ruleset, `sm3-ci`,
  which sits alongside the org rulesets (`sop-develop` contributes the AI-review gate context).
  It is repo-level on purpose: the org rulesets cover every repo, and most repos have no
  `backend`/`frontend` jobs — a repo-specific required check never goes into the org-wide
  `sop-develop`. The required contexts on `develop` are therefore
  `needs-ai-review must be clear`, `backend` and `frontend`.
- **Local verification complements CI, it does not replace it.** A PR is still **verified
  locally before merge**, all green, with results **stated in the PR body** — the CI jobs again
  with the full local fixtures, plus what only runs locally:
  - backend `pytest` (with the golden-master cache)
  - frontend `npm run build`
  - frontend `npm run test`
  - `npm run e2e` (local only, not in CI)

## Versioning

- Semver. Build #1 = **`v3.0.0`** (tagged `v3.0.0-build1` on `develop`).
- Each subsequent **multi-agent fix/update round** = **one patch bump** (`v3.0.1`,
  `v3.0.2`, …). One-off issues do **not** bump.
- Versions are meaningful **on `develop`**. A round is **version-complete** when all its
  PRs are merged to `develop` **and** the round report is written — the version marks
  **what was delivered**, not what was verified (that's the `fixed-on-develop` label's
  job).
- **Ry confirms every bump** — the round boundary is his call, never automatic; he may
  fold more issues into the current version instead of closing the round.

### Bump mechanics (once Ry confirms)

**One PR** updates all three version strings **together**, plus the changelog:

| Version string | File |
|---|---|
| `APP_VERSION` | `backend/app/__init__.py` |
| `version` | `frontend/package.json` |
| `version` | `backend/pyproject.toml` |
| changelog | root `CHANGELOG.md` |

After merge, **tag the merge commit on `develop` as `vX.Y.Z`**. The round report is named
`build-notes/vX.Y.Z-fix-report.md`.

## Releases

- Releases are **`develop` → `main` PRs tagged `vX.Y.Z`**.
- None has happened yet — `main` is still pre-build; `v3.0.0-build1` (on `develop`) marks
  build #1 completion.
- The first release to `main` **waits on Ry signing off** on the post-build-1 fix rounds,
  and ships **whatever version `develop` is at** — it need not be an `x.y.0`.

## `CHANGELOG.md`

- Root changelog, [Keep a Changelog](https://keepachangelog.com), newest first, dated,
  grouped Added / Changed / Fixed with `#N` refs.
- Each version section links to its `build-notes/vX.Y.Z-fix-report.md`.
- Updated **in the same PR** as the version-string bump, so it never drifts from the tags.

## Development timeline

- `build-notes/development-timeline.md` — running timeline updated **at merge time**;
  append an entry when a merge to `develop`/`main` merits it (agent's call; trivial merges
  skipped).
- **Append-only** — never revise past entries. **Never read as a source of project info**
  — it is a project-management tool, not documentation.
