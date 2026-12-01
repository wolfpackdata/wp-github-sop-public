# 03 — Issues & Labels

## Issue lifecycle — issues stay open until they are verified

- **Every change gets a GitHub issue.**
- Merging an issue's PR must **not** close the issue.
- **Never use closing keywords** (`Closes` / `Fixes` / `Resolves #N`) in PR bodies or
  commit messages. Reference issues plainly: `#N` or `Refs #N`. A plain reference is a
  citation; which issue a merged PR *fixes* is a separate statement — see
  [what a merged PR delivers](#what-a-merged-pr-delivers).

  > This overrides any generic GitFlow guidance that says to use closing keywords.

- **The issue's Reporter closes it**, after verifying the fix against real data. The
  **Admin** is the fallback and may verify or close **any** issue; no other role closes
  issues. (Roles: [roles & permissions](09-roles-and-permissions.md).)

## "New issue" is shorthand for *create and stop*

When the **Requester** — whoever asked for the work — says **"new issue"** and then
describes a code or application change, that is a request to **file the issue and stop** —
not to start the work:

- Create the issue in the repo resolved from git, classify it (below), and **leave it open**.
- **Do not** create a branch, write code, or open a PR.
- Implement only if the Requester explicitly says so — *"and process it"*, *"and fix it"*,
  *"then do it"*.

Creating the issue is required either way; the issue is the deliverable. The Requester uses
this to capture backlog items quickly without kicking off work.

> The `create-github-issue` skill implements this (its Step 5 — Stop). It is restated here
> because the SOP docs are the fallback for sessions that can't load skills, such as mobile.

## Anatomy of a reviewable issue

An issue is the **specification the PR is judged against**, so every issue carries four
sections beyond its description — two required, two optional. The
[issue forms](../../.github/ISSUE_TEMPLATE) collect them; an issue opened with
`gh issue create` writes the same headings by hand. The forms in this repo are the canonical
copy: every other repo in the org gets them **by inheritance** from the `wolfpackdata/.github`
repository rather than carrying its own
([SOP cross-links](07-sop-cross-links.md#inherited-from-the-org--the-wolfpackdatagithub-repo)).

| Section | Required | What goes in it |
|---|---|---|
| **Acceptance criteria** | On `bug` and `enhancement` | A checklist of **testable** statements — *"exporting with the filter active includes the last row"*. On a `documentation` issue it takes the form **"What a reader can now do"**. |
| **Verification plan** | On `bug` and `enhancement` (optional on `documentation`) | The commands, the data, and the expected result that prove each criterion. |
| **Out of scope** | Optional | What this issue deliberately does **not** change. |
| **Affected area** | Optional — one line | The area of the codebase touched: `export`, `matrix`, `sop`. |

**Why these four:**

- The **AI Reviewer** verifies the PR against the acceptance criteria
  ([AI review](10-ai-review.md)) — an issue with none gives the review nothing to check the
  diff against, so it falls back to taste.
- The **Reporter** closes the issue against those same criteria, and the **verification plan
  is the script both of them run** — the reviewer before the merge, the Reporter after it.
- **Out of scope** prevents scope creep *and* reviewer false positives: a finding about
  something the issue deliberately left alone.
- **Affected area** becomes the Conventional Commit **scope** on the branch's commits
  ([commits & PRs](02-commits-and-prs.md)).

Keep them short. Four sections nobody fills in are worse than two that are honest.

### Derived criteria are marked

When the **Requester** gives no acceptance criteria, the **`create-github-issue` skill
derives them from the description and tags the block "(derived — confirm)"** — a flag that
the criteria are the agent's reading, not the Requester's words. It still **never invents**
repro steps, environments, or severity.

### Titles

- The **`bug:` / `feat:` / `docs:` prefixes stay** — they come from the forms' `title:` and
  are typed by hand on a `gh issue create` issue.
- **`[Codex Review]` is reserved** for the AI Reviewer's finding issues
  ([AI review](10-ai-review.md)). No human and no AI Implementer ever titles an issue with
  it — the prefix is how a reader knows a review run produced the issue.
- **Search before filing, from this side too.** Before a human or the AI Implementer files an
  issue, search open issues for the same subject, for `[Codex Review]` titles, and for a
  `codex-fingerprint` marker; if the AI Reviewer already filed it, comment there instead of
  duplicating (the `create-github-issue` skill does this as its Step 2.5).

### A form issue and a `gh issue create` issue read the same

Same headings, in the same order, whichever route created the issue — otherwise the forms
quietly become two issue formats:

- **Bug** — What happened · Expected behavior · Acceptance criteria · Verification plan ·
  Steps to reproduce · Environment · Out of scope · Affected area.
- **Enhancement** — Problem / motivation · Proposed change · Acceptance criteria ·
  Verification plan · Alternatives considered · Out of scope · Affected area.
- **Documentation** — What needs documenting or correcting · What a reader can now do ·
  Location · Verification plan · Out of scope · Affected area.

Omit an optional section rather than renaming it, and never reorder the required ones.

## The `fixed-on-develop` label — the verification queue

Immediately after a PR merges into `develop`, the **Maintainer who merged it** — or the
**AI Implementer** acting for them — adds **`fixed-on-develop`** to every issue that PR
**delivers** ([defined below](#what-a-merged-pr-delivers)):

```sh
gh issue edit <N> -R <owner/repo> --add-label fixed-on-develop
```

- **Meaning:** "merged, awaiting verification."
- **Create it if the repo lacks it:** color `0e8a16`, description
  *"Fix merged to develop; open pending verification against real data."*
- **The queue has an owner:** the issue's **Reporter** works it down, with the **Admin** as
  fallback. An unowned queue only grows — if a Reporter has gone quiet, the Admin verifies
  and closes.

> The **actor is named on purpose.** Written in the passive voice, this rule held only when
> an agent happened to run the merge: on 2026-08-31 three PRs merged into `develop` by hand
> and every issue they addressed was missed, while the agent-merged PRs of the same round
> were labeled. Whoever presses the merge button owns the label.

### What a merged PR delivers

Everywhere this SOP says an issue a PR **addressed**, it means an issue the PR **delivered** —
this section is the one definition, and every other page points here. A merged `develop` PR
delivers an issue — the labeller applies `fixed-on-develop` to it, and the audit's
**Invariant** column expects it labeled — when **either**:

1. **Branch number — the default.** The PR's head branch carries the issue number under the
   SOP's own naming rule, `prefix/N-kebab-slug`
   ([branch model](01-branch-model.md#supporting-branches)): the head ref matches
   `^[A-Za-z]+/([0-9]+)(-|$)`. `fix/197-label-only-delivered-issues` delivers #197;
   `chore/retrofit-sweep` and `release/v1.6.0` deliver nothing (and a date-led branch such as
   `hotfix/2026-10-22-x` would read as #2026 — the issue number comes first, as the rule says).
   One issue → one branch → one PR
   already makes the branch the delivery signal, so this asks for no new habit and reads the
   whole back catalogue correctly.
2. **A `Delivers:` line — the override.** A line of the PR body that **starts** with the
   keyword — only whitespace and list, quote or emphasis marks (`-`, `*`, `>`, `_`) before it,
   `**Delivers:**` included — matched case-insensitively, colon optional:
   `^[[:space:]>*_-]*delivers[*_]*:?[*_]*[[:space:]]*#[0-9]+([[:space:]]*,[[:space:]]*#[0-9]+)*`.
   So `Delivers: #N`, or a comma list `Delivers: #36, #25` (the list stops at the first token
   that is not `, #N` — write `#5, #6, #7`, not `#5, #6 and #7`). Fenced code blocks and HTML
   comments are removed before matching, so an example in a fence or the template's own comment
   never counts. When at least one such line names an issue, **the union of the numbers on
   every `Delivers:` line is the complete delivered set** and the branch number is **not**
   added: a PR on `fix/197-x` whose body has the line `Delivers: #198` delivers only #198.
   **A `Delivers:` line therefore lists every issue the PR delivers, the branch's own
   included** — `Delivers: #197, #198`, never `Delivers: #198` alone to mean "#198 as well".
   A `Delivers:` line that names no `#N` — the PR template's blank `Delivers: #` — is ignored,
   and the branch rule applies.

**`Refs #N` and a bare `#N` label nothing.** `Refs` is the plain cross-reference the
closing-keyword ban always meant it to be: a PR can **cite**, **defer to** or **file** an issue
without putting it in the verification queue. Closing keywords stay banned and are still never
parsed. A cross-repo reference (`owner/repo#N`) never matches, and a number that resolves to a
pull request rather than an issue is skipped. Prose that says "delivers #N" mid-sentence does not
count either, because the marker must start its line — but a line of prose that *begins* with
"Delivers #N" does, so keep the word at the start of a line for the marker alone.

So, in a PR body:

- **To mark the issue this PR fixes:** nothing, when the branch is `prefix/N-slug` and the PR
  delivers exactly #N. Otherwise write one `Delivers:` line listing **every** delivered issue —
  for an unnumbered branch, a PR that delivers its branch's issue *and* others (`Delivers: #N,
  #M`, the branch's #N included), or one that delivers a different issue than its branch names.
- **To mention an issue without labeling it:** `Refs #N`, or a bare `#N`.

If a line starts with `Delivers` and carries a number the parser cannot read (a link-wrapped
`[#12](…)`, `issue 12`), the workflow falls back to the branch number and posts a warning on the
run; label the missed issue by hand.

**The labeller and the audit share one parser.** The extraction in
[`.github/workflows/fixed-on-develop.yml`](../../.github/workflows/fixed-on-develop.yml) is
reproduced verbatim in [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)'s Invariant check
(#51), and the audit's `--self-test` compares the two blocks, so they agree by construction on
what a PR delivered.

**Effective from 2026-10-22 — for the labeller, from the tag move.** The ruling (#197, deciding
the design question in #142) dates from 2026-10-22, but the labeller in a repo that calls the
reusable workflow changes only when `@workflows-v1` moves to the release carrying it (and a
public repo's standalone copy only when the retrofit sweep re-installs it); until then that
repo's merges are still labeled from `Refs #N`. The **audit** has no date gate: it re-reads
its whole window of recent merged PRs with the new parser. A pre-ruling PR on a numbered branch
whose body carried no `Refs #N` now shows as a `gap:` the old labeller never had a chance to
label — that gap is **real** (the issue was delivered and never entered the queue), so label or
close it rather than explain it away. In the other direction, the references the old labeller
caught that were never fixes are recorded in
[`scripts/sop-invariant-accepted.txt`](../../scripts/sop-invariant-accepted.txt) — **the record
of the past**. Entries the narrower parser no longer matches surface as stale in the drift run
and are pruned when seen; the list is meant to shrink.

> **Why.** In `c491-evals`, PR #74 cited four issues it had not built with `Refs`, and the
> labeller put all four in the verification queue as if fixed (#197).

### Automated where it is installed

[`.github/workflows/fixed-on-develop.yml`](../../.github/workflows/fixed-on-develop.yml) does
this automatically: on a merged PR into `develop` it computes the issues the PR
[delivers](#what-a-merged-pr-delivers) from its head branch and its `Delivers:` lines, creates
the label if the repo lacks it (same color and description as above), and applies it to each
delivered issue. It is idempotent, and it **never closes anything**.

Since #105 that file holds the **one copy of the logic**, as a reusable `on: workflow_call`
workflow, and a repo reaches it through a carrier installed at
`.github/workflows/fixed-on-develop.yml` by
[`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) — a caller stub if the repo is
private, a standalone copy if it is public
([AI review](10-ai-review.md#how-the-fleet-carries-the-gate--one-reusable-workflow-three-carriers)).
**The caller owns the `branches: [develop]` filter**, which is why a Lightweight (`main`-only)
repo installs the carrier and nothing ever fires — the documented outcome below, now a property
of the stub rather than of the workflow.

**It does not replace the Maintainer** — it covers the common case, and the rule above is
what covers the rest:

| The workflow misses | Because |
|---|---|
| A PR on an unnumbered branch with no `Delivers:` line | It delivers nothing by definition. `scripts/sop-audit.sh`'s **Invariant** column reports these as `nodeliv:<count>` — informational; a sweep or release PR is meant to read this way. If it did fix an issue, label it by hand. |
| An issue named only by `Refs #N` or a bare `#N` | Deliberate — a reference is a citation, not a delivery. Write a `Delivers:` line listing every issue the PR fixes — the branch's own included, since the line replaces the branch number. |
| A repo where the workflow is not installed, or one whose integration branch is `main` | The workflow fires only on merges into `develop`. |
| A pull request from a fork | GitHub gives the `pull_request` event a read-only token on fork PRs. |

### Backlog queries become exact

| Query | Means |
|---|---|
| `is:open -label:fixed-on-develop` | **True backlog** — not yet fixed. |
| `is:open label:fixed-on-develop` | The **verification queue** — fixed, awaiting sign-off. Owner: the Reporter, Admin as fallback. |

### Invariant

> Every issue whose fix is merged to `develop` is **either** labeled `fixed-on-develop`
> **or** closed.

- The label **may stay on closed issues**.
- If the Reporter or the Admin **reopens** an issue because the fix failed verification,
  **remove the label** until a new fix merges.
- **It is measured, not assumed.**
  [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)'s **Invariant** column walks the last
  30 merged PRs per repo and reports `gap: #N` for any
  [delivered](#what-a-merged-pr-delivers) issue still open and still unlabeled. A rule nothing
  measures is a rule nothing keeps.
- **Until 2026-10-22 the column measured "mentioned by", not "fixed by"** — it read every
  `Refs #N`, so a merged PR that **cited**, **deferred** or **filed** an issue read as a gap.
  Those long-lived references are accepted by name in
  [`scripts/sop-invariant-accepted.txt`](../../scripts/sop-invariant-accepted.txt), with the
  reason, and listed under their own heading in the fleet's drift issue rather than counted as
  drift (#137). It now reads the delivered set, so that list is the record of the past: its entries surface
  as stale — the narrower parser no longer reads a `Refs`-only reference — and are pruned when
  seen. **Anything not on that list is still
  drift.** See
  [the weekly fleet audit](09-roles-and-permissions.md#the-weekly-fleet-audit--what-counts-as-drift).

### Closing at release time

Issues are **not** closed when their fix merges to `develop` — they carry
`fixed-on-develop` and stay open until they ship in a release. The close step is
**release-gated and Admin-driven**:

- When a **`develop` → `main` release merge completes**, the agent **asks the Admin whether
  to close all issues that shipped in that release** (the `fixed-on-develop` issues now on
  `main`). See [Releases](04-versioning-and-changelog.md#releases).
- **Never auto-close.** Present the shipped issues, then bulk-close **only the set the Admin
  confirms** (`gh issue close <N>`).
- The `fixed-on-develop` label may remain on the closed issues.

## Label taxonomy

Classify **every issue when it is created**. Use GitHub's default labels:

| Label | Use for |
|---|---|
| `bug` | Something is broken. |
| `enhancement` | New feature or improvement. |
| `documentation` | Docs / help-text only. |

- An issue can carry **more than one** — e.g. `bug` + `enhancement` when a fix also
  changes behavior.
- The other GitHub defaults (`duplicate`, `invalid`, `question`, `wontfix`,
  `help wanted`, `good first issue`) are used as needed with their standard meanings.

### `critical` — severity flag

- **Color:** `b60205`.
- **Use for:** issues that **block a core workflow or risk data loss** — these jump the
  backlog.
- **Create the label** if the repo doesn't have it.

### AI-review labels

Three labels serve the AI-review stage ([topic 10](10-ai-review.md)) — one to *request* a
review, one to mark what a review *produced*, and one to say a review was **inherited** rather
than requested:

| Label | Color | Goes on | Means |
|---|---|---|---|
| `needs-ai-review` | `fbca04` | A **pull request** | The AI-review stage is requested — apply it **and request review from `main-wolfpack`** — and it must complete before this PR merges. `main-wolfpack` removes it when it submits `APPROVE`; the implementer never does ([topic 10](10-ai-review.md)). |
| `codex-review` | `5319e7` | An **issue** | Filed by the **AI Reviewer** from a review run — a P0/P1 finding that falls **outside** the reviewed PR's scope. |
| `sop-fanout` | `bfdadc` | A **pull request** | The PR claims [topic 10's byte-identical fan-out carve-out](10-ai-review.md#the-byte-identical-fan-out-carve-out): its changed set is byte-identical to a template set whose own review **passed** in `wp-github-sop`, whose PR number it names, so it **inherits** that review. It carries **neither `needs-ai-review` nor a review request** — one sweep must not send 35 requests to one account. |

> **`sop-fanout` and `needs-ai-review` never appear on the same PR.** One says a review is
> pending, the other says a review already happened and cites it. Any hand edit, any conflict
> resolution, or any path outside the template set voids the fan-out claim and the PR takes the
> full stage under `needs-ai-review` ([topic 10](10-ai-review.md#what-voids-it)).

- **A `[Codex Review]`-titled issue is the AI Reviewer's.** Its title is prefixed
  `[Codex Review] `, it carries `codex-review` (plus `bug` / `enhancement` /
  `documentation` as usual, and **`critical` when the finding is a P0**), and its body's
  **first line is a hidden fingerprint marker** —
  `<!-- codex-fingerprint: <fingerprint> -->` — which is how a later run recognizes a
  finding it has already filed instead of duplicating it. Like every other issue, it
  **never uses closing keywords** and is closed only by the Admin (the AI Reviewer never
  closes issues — [topic 09](09-roles-and-permissions.md)).
- Only **out-of-scope P0/P1** findings become issues. Everything in scope stays on the PR
  review; see [where findings land](10-ai-review.md).

### Custom labels — create-if-missing summary

| Label | Color | Description |
|---|---|---|
| `fixed-on-develop` | `0e8a16` | Fix merged to develop; open pending verification against real data. |
| `critical` | `b60205` | Blocks a core workflow or risks data loss; jumps the backlog. |
| `codex-review` | `5319e7` | Filed by the AI Reviewer (Codex) from a review run — P0/P1 finding outside a PR's scope. |
| `needs-ai-review` | `fbca04` | PR requests the AI-review stage (topic 10) before merge — applied with a review request to `main-wolfpack`, removed by `main-wolfpack` on `APPROVE`. |
| `sop-fanout` | `bfdadc` | Byte-identical fan-out of a reviewed template; inherits the source PR's review (topic 10). |

Run [`scripts/bootstrap-labels.sh`](../../scripts/bootstrap-labels.sh) to instantiate all
five custom labels and ensure the default classification labels exist in a repo. It is
idempotent (`gh label create --force`), so re-running it only reconciles styling.

> **`--force` belongs to that bootstrap script and nowhere else.** Adding a new SOP label to a
> fleet of existing repos is **create-if-missing**, one `gh label create` per repo that lacks it —
> running the bootstrap script across the fleet would re-style every label a repo already has.
