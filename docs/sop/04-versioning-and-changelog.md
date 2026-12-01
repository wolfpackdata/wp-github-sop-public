# 04 — Versioning & Changelog

## Scheme — Semantic Versioning; the round *triggers* a bump, impact *sizes* it

Versioning is **[Semantic Versioning](https://semver.org/)** (`MAJOR.MINOR.PATCH`). Two
separate questions — keep them separate:

- **When to bump (cadence) → the round.** A bump happens when several issues are run together
  as a **multi-agent fix/update round**; **the round boundary is the Maintainer's call.**
  This is a *release-cadence* policy — it decides *when* a version ships, not how big the
  number moves.
- **How far to bump (magnitude) → the highest-impact change in the round.** Per SemVer, the
  level follows **compatibility impact**, not team size or batching:
  - **MAJOR** — a breaking change is in the round.
  - **MINOR** — backward-compatible features/enhancements, no breaking change.
  - **PATCH** — only fixes / internal changes.

  So an enhancement round is a **minor** bump, not a patch. (The old "always one *patch* per
  round" rule conflated cadence with magnitude — corrected here.)
- **One-off changes still ship.** A single change made outside a round doesn't get its own
  bump by default — it **folds into the next round's version and changelog** — but if it must
  release on its own (e.g. an urgent fix, or it's breaking), it bumps at the appropriate level
  on the Maintainer's call — with the Admin's confirmation, like any other bump. Nothing ships
  permanently version-less.
- **Public vs. internal.** Where a project has real external consumers, the level is a
  **compatibility signal** and must be honored strictly. For a personal / no-external-consumer
  project the tags function largely as **internal iteration markers** — the same
  impact-sizes-the-bump mechanic still applies; only the audience differs. *(If the Admin wants
  a purely internal project to stop claiming strict SemVer, this section drops the
  compatibility-signal framing for that repo.)*
- **Versions are meaningful on `develop`.** The tag `vX.Y.Z` marks a point on `develop`;
  `main` may lag well behind (see [Releases](#releases)).

## When a round is version-complete

A round is version-complete when **both**:

1. **All of its PRs are merged to `develop`**, and
2. **The round report is written.**

The version marks **what was delivered**, not what was verified — verification status
stays tracked by the [`fixed-on-develop`](03-issues-and-labels.md) label.

## The Admin confirms every bump

> **Never apply a version bump without the Admin's explicit confirmation.**

The Maintainer proposes the round and the version; the **Admin** confirms it. The Admin may
fold more issues into the current version rather than close the round, so a bump is **never**
an automatic consequence of PRs merging. Ask.

## Bump mechanics (once confirmed)

The bump is **one PR** that updates, together:

- **Every version string the project carries** — manifest / package files, the displayed
  app version, etc.
- The root **`CHANGELOG.md`**.

After that PR merges, **tag the merge commit on `develop` as `vX.Y.Z`**.

Round reports / release notes are named **by version** (`vX.Y.Z-…`), never by ad-hoc
round names.

## Releases

A **release** promotes `develop` to `main`:

- A release is a **`develop` → `main` PR, tagged `vX.Y.Z`**.
- **`main` is releasable-only and may lag `develop` by many versions.** A pre-release
  project can sit with `main` still empty/pre-build while `develop` carries tagged
  versions.
- A release **ships whatever version `develop` is currently at** — it **does not** need
  to be an `x.y.0`. If `develop` is at `v3.0.4` when the Admin signs off, that is the release.
- Releasing is gated on **the Admin's sign-off** (e.g. after verifying a run of fix rounds
  against real data), never automatic.
- **Before the sign-off, exercise what the round changed.** Every runbook and script the
  release range touched is walked end to end on the live configuration; a round that changes
  what applies to a repository before or at creation (rulesets, org configuration, the
  bootstrap runbook, the workflow templates) includes a throwaway-repo bootstrap with the org
  rulesets `active` (#156). See the [release runbook](runbooks/release.md).
- **The release review is a whole-release review, and the merge waits for it.** Per-PR
  reviews are diff-scoped and cannot see a defect that lives between correct diffs; a release
  merged ahead of its review's verdict is the #148 shape and takes a written Admin override,
  never silence.
- **The approving role is the Admin, and it is enforced.** `.github/CODEOWNERS` plus the
  `main` ruleset require one approval **from a Code Owner**; the AI Reviewer's external
  review precedes it but never substitutes for it. See
  [roles & permissions](09-roles-and-permissions.md).

### After a release merges — ask to close shipped issues

Once a `develop` → `main` release merge completes, the agent **asks the Admin whether to
close all issues that shipped in that release** (the `fixed-on-develop` issues now on `main`).
**Never auto-close** — present the set and bulk-close only what the Admin confirms. This is the
release-gated counterpart to the develop-side rule that issues stay open under
`fixed-on-develop`; see [Issues & labels → Closing at release time](03-issues-and-labels.md#closing-at-release-time).

## `CHANGELOG.md`

Every project maintains a root `CHANGELOG.md` in
**[Keep a Changelog](https://keepachangelog.com)** format:

- One section per version, **newest first**, dated.
- Entries grouped under **Added / Changed / Fixed**, with issue references (`#N`).
- Each version section **links to its detailed round report** where one exists.

Updating `CHANGELOG.md` is **part of the same version-bump PR**, so it can never drift
from the tags. It is the scannable centralized history; per-round reports remain the deep
record — they **link, not duplicate**.

## Repo-specific details

A repo's own `CLAUDE.md` carries the specifics — exact version-string locations, report
file paths — and, per the precedence rule, **wins on conflicts**.
