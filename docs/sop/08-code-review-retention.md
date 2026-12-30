# 08 — Code-Review Retention

**Treat the application repository, private review evidence, and temporary quarantine as
separate layers — each with its own contents and retention rule.**

This policy originated with the SetMaster release reviews (see the
[worked example](examples/setmaster3.md)) and applies to every release review — the
external review that gates a `develop` → `main` release (see
[commits & PRs](02-commits-and-prs.md) and the [release runbook](runbooks/release.md)).

**The evidence pack this policy retains is a break-glass review's run folder.** The native Codex
review leaves none: its record is the pull request itself. Every
[break-glass review](10-ai-review.md#break-glass--the-local-review) writes to
`.code-review-runs/<run-id>/` in the reviewed repo, which is **git-ignored and never
committed**. **That run folder is the reviewer's only writable location** — the repository
above it is readable and unwritable, and a write outside it fails rather than asks — so the
pack this policy governs is, by construction, everything the review produced. The run id
**carries the reviewed version** (`v1.1.0-20260829-0930`), so a finding stays traceable to
the exact code it was made against. Three files are the handoff
contract — **four when a scoped re-review ran**: **`findings.json`** — written by the AI
Reviewer, the **canonical source of truth** below; **`claude-summary.md`** — the reviewer's
prose handoff, read-only for the implementer; **`claude-review-response.json`** — the
implementer's per-finding disposition (`fixed` / `rejected` / `deferred`); and
**`codex-verdicts.json`** — the re-review's per-finding verdicts, written by the AI Reviewer
**into that same run folder**, absent from a first pass. Retain the pack per the rules below;
the application repo still gets only a sanitized summary.

## The private review archive — retain indefinitely

For every release review that ran break-glass, retain indefinitely in a **private review archive**:

- `claude-summary.md`
- `findings.json` — **canonical source of truth**
- `manifest.md`
- `claude-review-response.json`, when created
- `codex-verdicts.json`, when a scoped re-review ran — **written into this same folder**, never a
  second run id ([topic 10 → the handoff contract](10-ai-review.md#the-handoff-contract))
- `logs/checks.md`
- Small, safe files under `repro/`
- `SHA256SUMS.txt` covering the retained evidence

## Never commit or retain indefinitely

- `repo-copy/`
- `.venv/`
- `node_modules/`
- `dist/`
- `scratch/`
- Caches and temporary files
- Raw test output
- Copied production/test data
- Secret-bearing or sensitive logs

## The application repository

The application repository may contain **only a sanitized release-level summary** under
`docs/reviews/`. Security-sensitive details remain private until fixed.

## The source snapshot

Record the reviewed repository URL, branch, version, and **exact commit SHA** in
`manifest.md`. The commit is the canonical source snapshot — do **not** retain
`repo-copy/` merely to preserve committed source. If uncommitted code was reviewed,
retain a sanitized binary Git diff and an explicit allowlist of relevant untracked files.

## Retention windows

- Keep **release-review evidence packs indefinitely**.
- Keep **quarantine copies and generated artifacts for 30–90 days**.
- Delete bulky quarantine data **only after** findings have dispositions, the evidence
  pack is backed up and checksum-verified, and the reviewed commit remains retrievable.
- **Preserve failed or superseded reviews** when they influenced a release decision.

## Backups — 3-2-1

Evidence-pack backups follow a **3-2-1** approach:

1. Working copy.
2. Encrypted/versioned **offsite** copy.
3. **Offline or separately controlled** copy.

Periodically test restoration; folder synchronization alone is **not** a sufficient
backup.
