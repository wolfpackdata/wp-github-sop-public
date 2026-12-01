# Plan — Changes After External Review 1 (Codex GPT-5, 2026-07-10)

A plan for the SOP changes prompted by the **first external review** of the GitHub SOP.
This is a **planning document**, not a rule — it records the raw review findings, reconciles
each against Claude's triage, and proposes a sequence.

> **Status — Section A executed 2026-07-10.** All seven corrections (A1–A7) are now in the
> SOP docs and the `create-github-issue` skill (see the CHANGELOG `[Unreleased]` › Changed
> entries). **Section B (expansions) is deferred** to its own round(s)/tasks, as planned.
> Two decisions were made with defaults, flagged for Ry's review (he verifies at `AI Done`):
> **(1)** `develop` tags are treated as the public release tags (A2); **(2)** the SemVer
> level is kept as a compatibility signal with round-triggers / impact-sizes framing (A3),
> and **(3)** Release-train is the default profile (A7). The one thing **not** done that the
> plan calls for: an empirical dogfood of a real `develop`→`main` release on a disposable
> repo to confirm the ancestry/tag fix (A1) — still recommended before declaring it portable.

## Source

- **Reviewer:** Codex GPT-5, full *static* review of the SOP + the three live skills
  (`github-gitflow`, `create-github-issue`, `new-repo-bootstrap`) at commit `e62cb9b`.
- **Verdict:** *"substantially better than most small-team GitHub SOPs"* — praised
  repo-resolution, precedence, traceability, and the `fixed-on-develop` merged-vs-verified
  split. The **release model** is the headline correction needed before wider adoption.
- **Counts:** P0: 0 · P1: 2 · P2: 4 · P3: 1 — **0 verified by execution** (all static
  reasoning; no GitHub actions, installs, builds, or runtime commands were run).
- **Artifacts (local, git-ignored):**
  `.code-review-runs/legacy/unreleased-2026-07-10-codex-review/`
  (`claude-summary.md`, `findings.json`, `manifest.md`) — retained on the Admin's machine
  only. Per [code-review retention](08-code-review-retention.md) this repo tracks **no** raw
  evidence pack; the copies formerly tracked under `codex_quarantine/` were removed with that
  legacy folder and remain recoverable from commit `053acc5`.
- **Triage:** Notion task
  [`Triage & action the Codex review`](https://app.notion.com/p/39ac70e5c7b481178ee1c6baa86eee22),
  where each P2 finding carries a `[Claude] edit:` refinement folded in below.

## Guiding decision — decide the two-profile split first

The single highest-leverage move is Codex's **P3**: define two supported profiles and let
the rest hang off them. Several other findings (CI requirement, issue-per-change rigidity,
parts of the hardening list) resolve cleanly once a change is scoped to a profile rather than
imposed universally. **Decide profiles first**, then apply the corrections within them.

- **Lightweight** — `main` + short-lived branches; CI where there's something to run; PRs for
  non-trivial changes; issues required for bugs/features/security/data, optional for trivial
  edits. (This repo itself once ran an even lighter doc-workbench variant — direct-to-`develop`.
  **No longer true as of 2026-08-30, #31:** it is full Release-train, and *every* change here
  lands through a PR.)
- **Release-train** — `main` + `develop`; squash feature PRs into `develop`; **merge-commit**
  release PRs into `main`; SemVer tags. This is the current SOP, minus the release-model bug.

## The plan — corrections first, expansions later

Split the work into **corrections** (edits to existing docs/skills — do these first) and
**expansions** (net-new SOP documents — larger, own rounds).

### A. Corrections (edit existing docs/skills)

| # | Change | File(s) | Codex raw finding | Reconciled plan (with Claude's edit) |
|---|---|---|---|---|
| A1 | **Merge-commit releases** | `runbooks/release.md:55` | P1 — squash-merging `develop`→`main` makes the new `main` commit *not an ancestor* of `develop`; repeat releases conflict/re-include old work. | Require `gh pr merge --merge` for `develop`→`main`; keep squash **only** for supporting branches → `develop`. **Dogfood one real release on a throwaway repo first** to convert this from a plausible finding to a verified one before rewriting the runbook. |
| A2 | **Release-tag reachability** | `runbooks/release.md:65` | P1 — a tag on the `develop` commit does not move to the squashed `main` commit, so a Release can point at a commit unreachable from `main`. | **Subsumed by A1**: with a merge commit, the existing `develop` tag stays reachable from `main`. Treat A1+A2 as *one* change. Also state explicitly whether `develop` tags are internal build tags vs. public release tags. |
| A3 | **SemVer wording** | `04-versioning-and-changelog.md:3` | P2 — "one patch bump per round" contradicts SemVer; bump magnitude should follow compatibility impact, not batching. | Reframe as *clarify what the version means*, not "SemVer is broken." Keep the per-round cadence but state the **round triggers** a release while the **highest-impact change sizes** the bump. **Decision needed:** are these public compatibility versions or internal build tags? If internal (likely — personal distribution, no package manifest), drop the "strict SemVer" claim rather than rework the cadence. |
| A4 | **Label `--force` footgun** | `create-github-issue/SKILL.md:70` | P2 — issue creation runs `gh label create --force`, which reconciles (overwrites) a repo's chosen label colors/descriptions. | **Do this first** — cheapest, lowest-risk, highest-clarity win. Swap `--force` for read-then-create-missing; **reuse the idempotent label-ensure logic already in `scripts/bootstrap-labels.sh` / `github-gitflow`** instead of duplicating it. Reserve forced styling for the explicit bootstrap command. |
| A5 | **CI gate, scoped** | `02-commits-and-prs.md:29` | P2 — develop PRs self-merge with no review/CI; pasted local results aren't reproducible enforcement. | Scope to *"CI when there's something to run,"* **not** a universal per-repo rule — self-merge-no-CI on `develop` was a deliberate small-team tradeoff (Ry reviews post-merge), and this repo has no test suite. Fold into the profile split: CI required in Release-train; format/lint-only (or none) for doc-only repos. Keep risk-tiered review required for auth / data-migration / security / release. |
| A6 | **Scoped release close-out** | `runbooks/release.md:78` | P2 — listing every open `fixed-on-develop` issue has no version association, so older left-open issues resurface as newly shipped. | **Sequence after A1.** Assign a target-version milestone / version label at bump time, or derive the set from commits *between release tags* — which only becomes reliable once A1 lands (tags reachable from `main`). Close one-at-a-time / verified loop. |
| A7 | **Two-profile model** | `01-branch-model.md:36` | P3 — mandatory issue+branch+PR per change is heavy for a small team; the workbench already overrides it. | The **guiding decision above**. Define Lightweight + Release-train, with explicit trivial-change and emergency/hotfix exceptions and their audit requirements. Do this early since A5 and much of section B depend on it. |

### B. Expansions (net-new SOP documents — own round(s))

These are new docs, materially bigger than the corrections; they deserve their own round(s)
and probably their own Notion tasks rather than being bundled with A.

- [ ] **CODEOWNERS / ownership table** for high-risk areas.
- [ ] **Security & secrets rule** — no credentials in issues, PRs, logs, or AI prompts;
  rotation procedure if exposed.
- [ ] **Dependency-update policy** + automated scanning.
- [ ] **Hotfix runbook from `main`**, including mandatory back-merge to `develop` (pairs with
  the A1 merge-commit model).
- [ ] **Rollback/revert procedure** + a release verification checklist.
- [ ] **Definition of Done** — risk-based testing, migrations, observability, docs,
  accessibility where relevant.
- [ ] **Stale branch/issue hygiene** + a named owner for the `fixed-on-develop` queue.
- [ ] **Periodic conformance test for skill/docs drift** (current smoke test is happy-path
  only).

## Sequence

1. **A4 — label `--force` fix.** Cheap, self-contained confidence-builder; no dependencies.
2. **A7 — decide + write the two-profile split.** Unblocks A5 and section B.
3. **A1 + A2 — merge-commit release model**, *after* dogfooding one real release on a
   disposable repo to verify the ancestry/tag behavior firsthand.
4. **A6 — scoped release close-out**, riding on A1's now-reachable tags.
5. **A3 — SemVer wording**, once Ry answers the public-vs-internal-tags question.
6. **A5 — CI gate**, scoped by the A7 profiles.
7. **Section B expansions** — separate round(s), each likely its own Notion task.

## Open decisions (need Ry)

- **Versioning intent:** public compatibility-signaling SemVer, or internal build tags?
  (Gates A3.)
- **Profile default:** which profile is the recommended default for a new repo, and does the
  Lightweight profile require issues for bugs/features while allowing trivial-edit exceptions?
  (Gates A7, and A5's CI scope.)
- **Bump confirmation:** unchanged — per-round bumps still require Ry's explicit confirmation.

## What not to regress (Codex praise)

- Repo resolution — explicit, repeated at the right boundaries, safe stop condition.
- Defined precedence (global vs. repo) — avoids instruction ambiguity.
- Clear separation of rules / runbooks / templates / examples / planning docs.
- PR templates that require concrete local-verification results, not a generic checkbox.
- `fixed-on-develop` = implemented-vs-accepted split (called out as excellent).
- Strong traceability across branch names, commit titles, issue refs, label actions.

---

*Boundary: Codex reviewed statically. Before declaring the release-model rewrite portable, the
CLI + branch-protection snippets should get a disposable-repository integration test.*
