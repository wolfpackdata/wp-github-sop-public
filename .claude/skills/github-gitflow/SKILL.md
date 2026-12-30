---
name: github-gitflow
description: Branch, commit, PR, merge, label, version, and release in Ry's git/GitHub repos per the Wolfpack GitHub SOP. Use whenever a session touches git or GitHub — cutting a branch, writing a commit message, opening or merging a PR, requesting or responding to an AI review, labeling issues after a merge, bumping a version, or promoting a release. Resolves the target repo from git first. Does not file new issues — use create-github-issue for that.
---

# GitHub GitFlow — the Wolfpack SOP

The operational reference for git/GitHub work — graduated from the SOP repo
[`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public) (`docs/sop/`), the source of truth.

> **Precedence.** A repo's own `CLAUDE.md` **wins** over this skill and over the SOP docs where they conflict.
> Read it before assuming any default here applies.

## Preflight — resolve the repo from git (always first)

**Before any GitHub operation, resolve which repository you are acting on from git — never infer it from the
selected folder or subfolder name.** Guessing from the most salient string in context is the single most common
failure mode: every issue, branch, PR, and label targets a repo, and all are wrong if the repo is wrong.

```bash
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"   # -> owner/repo
git remote get-url origin                                       # without gh: parse owner/repo
```

- Pass `-R "$REPO"` on every `gh` command. Many repos also pin their canonical `owner/repo` in their `CLAUDE.md`
  — that pin and this step reinforce each other.
- **Not in a git work tree, or no `origin` remote → stop and ask the Requester.** A missing remote is a signal,
  not a value to invent.

## Roles — the SOP names roles, never people

Full definitions: `docs/sop/09-roles-and-permissions.md`.

| Role | May do |
|---|---|
| **Admin** | The **only** role that approves and merges into `main`. Confirms every version bump, authorizes every release, may verify and close **any** issue, and is the only role that may override a blocking finding. |
| **Maintainer** | **Merges PRs into `develop`** (self-merge). Runs fix/update rounds, sets the round boundary, writes the round report, proposes the bump. No `main` approve, no `main` merge. |
| **Contributor** | Opens PRs; files issues; verifies and closes the issues **they** reported. Merges nothing of anyone else's. |
| **AI Reviewer** | Codex. **Native route:** its GitHub review, posted by `chatgpt-codex-connector[bot]`. **Local route** (interim, for a PR the native review cannot clear): the account **`main-wolfpack`** (**triage** — it cannot push or merge), with a **`[codex]` prefix on every comment**; it **submits a verdict** and files `[Codex Review]` issues for out-of-scope P0/P1 findings. Never closes issues. **Never edits what it reviews, and its approval never satisfies the `main` gate.** |
| **AI Implementer** | Claude Code, running under **the human's own GitHub identity** — its commits, PRs, and merges *are* that human's, with exactly that human's permissions. Opens PRs and self-merges into `develop` for the Maintainer; files and labels issues; **never closes an issue; never bumps without the Admin's confirmation.** |

Two situational words replace first-person vocabulary: the **Requester** is whoever asked for the work ("stop and
ask the Requester"); the **Reporter** is whoever filed the issue and owns verifying it.

## Pick the profile

A repo selects one branch-model profile in its `CLAUDE.md`; **Release-train is the default** when it says nothing. The
**universal core** holds in both: resolve the repo from git, never commit directly to the production branch, use short-lived branches, require an understandable PR for every change, preserve issue/PR links, keep releases reproducible.

| Profile | Branches | Use for | Ceremony |
|---|---|---|---|
| **Release-train** *(default)* | `main` + `develop` | Real releases, multiple contributors, a `develop`→`main` cadence. Everything below assumes this. | Full: issue → branch → PR → squash-merge into `develop`; releases are `develop`→`main`. |
| **Lightweight** | `main` + short-lived branches | Solo / fast-moving / low-release-risk repos, and doc-only repos with no build or test surface. | Short branches off `main`; CI where there's something to run; **every change lands via a PR**; issues required for bugs, features, and security/data work, optional for truly trivial edits. |

## Branches

`main` is production — **releasable state only**; `develop` is integration. **Never commit directly to either.** Supporting
branches are cut from `develop`, named `prefix/issue-number-kebab-slug` (e.g. `feature/42-highlight-yellow`):
**`feature/`** for features/enhancements, **`fix/`** for bug fixes — **`fix/`, never `bugfix/`**. Other prefixes
(`release/`, `hotfix/`, `chore/`, `docs/`, `test/`) keep their standard meanings.
**`feature/`, never `feat/`** — the commit type is not the branch prefix; a desktop-worktree `claude/*` branch is renamed (`git branch -m`) before its first push ([topic 11](../../../docs/sop/11-claude-surfaces.md)).

### One issue → one branch → one PR

Every change ties to a GitHub issue; each issue gets one branch and one PR; **delete branches after merge.** Two
audited carve-outs, so the process doesn't accrete silent workarounds:

- **Trivial edits** — typo/formatting/comment-only changes with no behavior or interface impact may skip the **issue**,
  never the **PR** — and that holds under **both profiles**. **Bugs, features, and security/data changes always get an issue.**
- **Emergency / hotfix** — a production incident may branch `hotfix/…` **from `main`**, ship, and file the issue in
  parallel. It **must back-merge to `develop`** so `develop` never regresses, and is written up after the fact.

Both are auditable — **the PR is the record**; no profile permits a direct commit, because `sop-main`/`sop-develop` are
active on every repo and both require one. The single exempt moment is a **brand-new repo's bootstrap scaffold push — the
push that *creates* `main` and `develop`**: the org rulesets exempt a branch creation from the gate check
(`do_not_enforce_on_create: true`, #156) and the `pull_request` rule never applied to one, so the scaffold rides that push
and every push after it is gated (`new-repo-bootstrap` skill; runbook §9 then §10). Never disable an org ruleset to get a
first push through. If a change needs prioritization or acceptance tracking, file the issue regardless.

## Commits — Conventional Commits with an area scope

`type(scope): summary` — e.g. `feat(matrix): add row-highlight toggle`, `fix(compare): correct off-by-one in diff
range`, `docs(sop): clarify the release close-out`. Common types: `feat`, `fix`, `test`, `docs`, `chore`,
`refactor`. **The scope is not optional** — a bare `fix: …` is off-SOP. **It comes from the issue's *Affected
area*** when the issue names one; otherwise it is the area the commit actually touches.

## Pull requests

```bash
git switch develop && git pull   # base = up-to-date origin/develop (Lightweight: origin/main). Branch already cut for you? Skip these 2 lines and instead: git fetch origin && git rebase origin/develop — then, ONLY if it was already pushed, git push --force-with-lease (your own just-cut branch; never a shared or permanent one)
git switch -c fix/N-kebab-slug
# … implement … then run the repo's full suites …
git push -u origin fix/N-kebab-slug
gh pr create -R "$REPO" --base develop --title "fix(scope): …" --body-file <pr-body>
```

**The PR body carries six things**, in the order
[`.github/PULL_REQUEST_TEMPLATE.md`](../../../.github/PULL_REQUEST_TEMPLATE.md) lays them out
(`docs/sop/02-commits-and-prs.md`):

1. **Summary** — what changed and why, in a sentence or two.
2. **Related issues** — omit `Delivers:` when the `prefix/N-slug` branch names exactly the issue delivered;
   otherwise one `Delivers:` line, at the start of a line, listing **every** delivered issue, the branch's own
   included (`Delivers: #N, #M` — it replaces the branch number, it does not add to it); `Refs #N` for anything it
   only cites — a `Refs` labels nothing. **Never** `Closes` / `Fixes` / `Resolves #N`; this overrides any generic GitFlow guidance that
   says otherwise.
3. **Risk tier** — `low`, or `risk-tiered → AI review required`.
4. **Acceptance criteria met** — the issue's criteria **copied in** and ticked with the evidence, or why one isn't.
5. **Local verification results** — the commands actually run and their results, **credentials redacted**.
6. **Review handoff** — run id, reviewed SHA, findings by severity, dispositions — or `not requested — low risk`.

### The AI-review stage

The reviewer is **the model that did not write the code**, and its findings land **on the PR** — inline comments on the diff lines plus **one**
summary comment carrying counts by severity, the run id, the reviewed SHA, and a mandatory **"what was not covered"** section; only an
out-of-scope P0/P1 also becomes an issue. Rules: `docs/sop/10-ai-review.md`; step-by-step: `docs/sop/runbooks/ai-review.md`.

**Decide the tier first.** A PR is **risk-tiered** when the diff touches **auth**, **data migration**, **security**, **release tooling**, or edits
**CI**, **rulesets**, or **the SOP / the skills other agents obey** (`docs/sop/`, `.claude/skills/`, `CLAUDE.md` / `AGENTS.md`). The tier is about
**what the diff touches, not how big it is** — a one-line edit to a ruleset JSON or to a skill is risk-tiered; a 900-line refactor is not.

> **Risk-tiered ⇒ review required · release PR ⇒ review required · everything else ⇒ optional and advisory** (request it on a large diff or when
> the implementer is unsure). The Admin may additionally require a human reviewer on any change.

**One named exception — the byte-identical fan-out** (`docs/sop/10-ai-review.md`). A PR whose changed set is byte-identical to a template set whose own review
**passed** in `wp-github-sop` **inherits** that review: it carries label **`sop-fanout`** and **neither `needs-ai-review` nor a review request** (one sweep must not
send 35 requests to one account), and its body names the **source PR** (`--source-pr`) and the SHA its review passed on, the **template path(s)**, and an **LF/CRLF-safe
normalized-bytes proof** (whole-file, post-substitution, or inserted-lines-only — topic 10 says which per file kind). **Any hand edit, any conflict resolution, or any
path outside the template set voids it** — full stage. It is **never** a "small diff" or "trusted author" escape, and it stays risk-tiered; only the second review is
skipped. It may auto-merge (squash) into `develop` once the gate is green; on a `main`-only repo it is **listed, never merged** — the **Admin** merges it (`gh pr merge
<N> -R "$REPO" --merge --admin`) on his own instruction naming the list, with a provenance comment. Never loosen `sop-main`.

**Label every other review-required PR `needs-ai-review`, whichever route clears it.**

**Native route — use it first.** Codex reviews on PR open, on draft → ready, and on an `@codex review` comment; **never on a push, so comment `@codex review`
after every push.** A completed review of the head SHA with no unresolved findings turns the gate green **with the label still on**. Answer and resolve its
threads yourself. The native route never clears a PR that changes any `AGENTS.md` or adds or removes a `Code Review Rules` heading: that PR takes the local route (interim,
until wolfpackdata/wp-github-sop-public#214) or the Admin's written override.

**Local route.** The gate workflow turns the `needs-ai-review` label into a review request to `main-wolfpack` itself (#116) — once per head SHA,
never on `unlabeled`, a `sop-fanout` PR or a fork, loud on a 422 naming the `ai-reviewers` team. `--add-reviewer` is now the **fallback** (a gate
predating #116, a fork, a failed run) and is harmless otherwise — the job skips a reviewer already requested. `sop-audit.sh`'s **Reviewer** column
names the repos still reading `pending-tag`.

```bash
gh pr edit <N> -R "$REPO" --add-label needs-ai-review          # --add-reviewer main-wolfpack if the gate predates #116
SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"   # pin the review to this SHA
RUN=".code-review-runs/<version>-$(date +%Y%m%d-%H%M)"; mkdir -p "$RUN"   # run id carries the version
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Review PR #<N> of $REPO (head $SHA) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here." < /dev/null
```

**Create the run folder first** — `-C` needs it, and the reviewer cannot create its own cwd. It is the reviewer's **only writable location**; a write outside it **fails
rather than asks**. `codex exec` is the **non-interactive** form and `< /dev/null` keeps it so. `.code-review-runs/` is **git-ignored — never commit a run folder.** The
review posts as **`main-wolfpack`**, and **every comment, review body, and inline comment is still prefixed `[codex]`** with the summary carrying **"produced by Codex ·
run `<run-id>`"** — the account names the credential, the prefix names the agent, and neither replaces the other.

**On the local route, respond in two places — both required.** `claude-summary.md` is the reviewer's prose handoff — **read-only for the implementer**; the
response JSON is the durable record, and the PR comment is what a human reading the PR sees:

```bash
$EDITOR .code-review-runs/<run-id>/claude-review-response.json    # fixed | rejected | deferred
gh pr comment <N> -R "$REPO" --body-file .code-review-runs/<run-id>/response-summary.md
```

- **`fixed`** names the commit that fixes it · **`rejected`** says why the finding does not hold (a rejection with no reason is not a disposition) ·
  **`deferred`** links the issue carrying it forward.
- **An open P0 or P1 blocks the merge — by convention, not by machine.** Either **resolve** it (push the fixes, then a **re-review scoped to the
  P0/P1 findings only** against the new head SHA — not a fresh full review — **in the same run folder**, appending `codex-verdicts.json`, no new run
  id, one round; native route: `@codex review`), **or** the **Admin** overrides with a reason written in the PR: `gh pr comment <N> -R "$REPO" --body "Admin override: <reason>"` —
  also the only way a risk-tiered PR merges with **no** review.
- **P2 and P3 never block by severity.** Every P2 is fixed, filed as an issue **or** accepted in the PR with a stated reason; P3s live only in the review summary. On the native route a finding you rejected, or a P2 you did not fix, still holds the gate: hand it to the **Admin** for the written override, not to another `@codex review`.
- **The local route ends in a submitted verdict** — `APPROVE` (no open P0/P1) or `REQUEST_CHANGES` — and on `APPROVE` **`main-wolfpack`
  removes `needs-ai-review` itself. You never remove it.** After `REQUEST_CHANGES`: fix, push, post the dispositions, re-request
  with `gh pr edit <N> -R "$REPO" --add-reviewer main-wolfpack`, re-review scoped.
- **Merge once the required check is green — read the check, not the label.** `needs-ai-review must be clear` is a **commit status** that sits at `state: pending` until the label is off or a clean native verdict covers the head SHA, never red, and the workflow *run* concludes `success` throughout, so read the status (`gh pr view <N> --json mergeStateStatus` → `BLOCKED`), never the run list. A gate run that concludes `failure` is a real defect — don't merge past it.
- **A `gh pr merge` refusal on a green-looking PR means the gate is broken — fix the gate, never route around it** (#122). "The base branch policy prohibits the merge" is enforcement of a real,
  unsatisfied requirement — the exact defect #122 fixed was a gate whose context the ruleset could not see while every check on the PR looked green. Diagnose with
  `gh api "repos/$REPO/commits/<head>/statuses"`, `gh api "repos/$REPO/commits/<head>/check-suites"` and `gh api "repos/$REPO/rulesets/rule-suites?ref=refs/heads/develop"`.
  **Never merge past it with the REST `PUT .../pulls/N/merge` endpoint:** it succeeds only because the `OrganizationAdmin` bypass admits it, GitHub records `result: bypass` with
  `required_status_checks: fail`, and it is materially the same act as `--admin` without saying so. If a merge genuinely must proceed before the fix, it takes a **written Admin override in the PR
  body** plus the **rule-suite id** recorded wherever the work is tracked ([topic 10](../../../docs/sop/10-ai-review.md#a-merge-refusal-is-a-signal-to-fix-the-gate-never-to-route-around-it)).

### Merge policy — the review split by destination

- **Into `develop`:** the **Maintainer** (or the AI Implementer under that human's identity) **self-merges, no
  pre-merge external review** — **except a risk-tiered PR**, which takes the AI Reviewer's review first, or inherits
  one under the fan-out carve-out above. The **Reporter (Admin as fallback) reviews merged PRs post-merge** and
  reopens the issue if a change doesn't hold up; `fixed-on-develop` marks each issue the PR **delivered** as awaiting that review.
- **Into `main` (releases):** **AI review first, then the Admin's approval**, before the merge. Never self-merged.

Self-merge does **not** mean committing straight to `develop` — work still lands via a squash-merge PR. **CI where there's
something to run:** a repo with a build or test surface carries **one inexpensive CI workflow** (format/lint, unit tests,
build) on PRs into `develop` — the reproducible gate; a doc-only / no-build repo has nothing to run, **don't invent one.**
**Local verification is still yours:** run every suite the repo carries, all green (full-stack: backend tests **and**
frontend build **and** unit tests **and** e2e), then **state the results in the PR body**, credentials redacted. **Do
not merge on assumption** — a PR that changes product source has a runtime surface to exercise, not just typecheck.

### Immediately after merge

```bash
gh pr merge -R "$REPO" <PR> --squash --delete-branch
gh issue edit N -R "$REPO" --add-label fixed-on-develop
```

**Delete the branch. Add `fixed-on-develop` to every issue the PR delivered** — that upholds the invariant below.
**Delivered** ([topic 03](../../../docs/sop/03-issues-and-labels.md#what-a-merged-pr-delivers)) = the issue number in the head branch
(`prefix/N-slug`), or, when the body has any `Delivers: #N` line, exactly the issues those lines name. `Refs #N` and a
bare `#N` are citations and label nothing. `fixed-on-develop.yml` applies this where installed; where it is not, the
merging Maintainer labels the delivered issues by hand.
**Do not close the issue:** the Reporter closes it after verifying, Admin as fallback.

## Issues & labels

**Issues stay open until they are verified** against real data, and an issue is closed by its **Reporter**, with the
**Admin** as fallback (the Admin may verify and close **any** issue). **No other role closes issues** — and never a
PR or a commit keyword. Merging a PR must **not** close its issue.

### `fixed-on-develop` — the verification queue

Meaning: *"merged, awaiting verification."* Create it if the repo lacks it — color `0e8a16`, description *"Fix merged
to develop; open pending verification against real data."* **The queue's owner is the Reporter, with the Admin as
fallback** — an issue in it waits on a named person, not on "someone". `is:open -label:fixed-on-develop` is the
**true backlog** (not yet fixed); `is:open label:fixed-on-develop` is the **verification queue** (awaiting sign-off).

> **Invariant:** every issue whose fix is merged to `develop` is **either** labeled `fixed-on-develop` **or** closed.

The label may stay on closed issues. If an issue is **reopened** because the fix failed verification, **remove the
label** until a new fix merges.

### Label taxonomy

Classify **every issue on creation**: `bug` / `enhancement` / `documentation` (more than one is allowed). Plus
**`critical`** (color `b60205`) when the issue **blocks a core workflow or risks data loss** — these jump the
backlog. Three more serve the AI-review stage: **`needs-ai-review`** (`fbca04`, on a **pull request** — the stage is
requested and pending), **`codex-review`** (`5319e7`, on an **issue** the AI Reviewer filed from a run), and
**`sop-fanout`** (`bfdadc`, on a **pull request** that inherits a reviewed template's review — it carries neither
`needs-ai-review` nor a review request, and the two never appear together). Other
GitHub defaults (`duplicate`, `invalid`, `question`, `wontfix`, …) keep their standard meanings. To instantiate the
full set, run the SOP repo's idempotent `scripts/bootstrap-labels.sh` (it uses `gh label create --force`, correct
**only** for that explicit bootstrap). **In routine work, create only missing labels — never `--force`**, which
would silently overwrite a repo's chosen label colors and descriptions.

## Versioning — the round *triggers* a bump, impact *sizes* it

**SemVer** (`MAJOR.MINOR.PATCH`). Keep the two questions separate:

- **When to bump (cadence) → the round.** A **multi-agent fix/update round** triggers a bump. **The round boundary
  is the Maintainer's call.**
- **How far to bump (magnitude) → the highest-impact change in the round.** **MAJOR** = a breaking change is in the
  round · **MINOR** = backward-compatible features/enhancements · **PATCH** = fixes / internal changes only. So an
  enhancement round is a **minor** bump, **not** always a patch.
- **One-offs still ship.** A single change outside a round folds into the next round's version and changelog, unless it
  must release on its own (urgent or breaking) — then it bumps at its own level. Nothing ships permanently version-less.
- **Versions are meaningful on `develop`.** `main` may lag well behind.

> ### Never bump without the Admin's explicit confirmation.
> The Maintainer proposes the round and the version; the **Admin** confirms it — and may fold more issues into the
> current version rather than close the round. **Ask.**

A round is **version-complete** when **all its PRs are merged to `develop`** *and* **the round report is written**.
The version marks what was *delivered*, not what was verified — verification stays with `fixed-on-develop`.

**Bump mechanics (once confirmed).** **One PR** updates, together, **every version string the project carries**
(manifests, displayed app version — the repo's `CLAUDE.md` names the exact locations) **and** the root
**`CHANGELOG.md`**; then tag the merge commit on `develop` (`git switch develop && git pull`, then `git tag vX.Y.Z
&& git push origin vX.Y.Z`). `CHANGELOG.md` follows [Keep a Changelog](https://keepachangelog.com): one section per
version, **newest first**, dated, entries under **Added / Changed / Fixed** with `#N` refs, each linking its round
report. Round reports are named **by version** (`vX.Y.Z-…`), never by ad-hoc round names, and they **link, not
duplicate**, the changelog. Full procedure: `docs/sop/runbooks/fix-round.md`.

## Releases — `develop` → `main`

- A release is a **`develop` → `main` PR**, gated on the **Admin's sign-off** and, before the merge, on **the AI review
  *then* the Admin's approval, in that order.** The AI review **is** the external review this SOP has always demanded —
  required on **every** release PR, no risk tiering on `main` — and it is *input to* the Admin's approval, never a
  substitute. Prefer **resolving** a P0/P1 over overriding: an override on a release is the loudest one there is.
- **Before the sign-off, exercise what the round changed** (#156): walk every runbook and script the release range
  touched end to end on the live configuration — a round touching rulesets, org configuration, the bootstrap runbook or
  the workflow templates includes a **throwaway-repo bootstrap** with the org rulesets `active`, probe deleted after.
  Per-PR reviews are diff-scoped; a defect between correct diffs has no diff to review, and only walking the runbook
  finds it. Record it on the round report's *Runbooks exercised* line.
- **Never merge a release ahead of its review's verdict** (#148). The release review is the only one that sees the
  whole `main...develop` range; the per-PR reviews are not a substitute. Merging first takes a written Admin override
  in the PR, never silence.
- **The Admin approves as Code Owner:** `gh pr review <PR> -R "$REPO" --approve`. While the Admin is the only code
  owner and opened the PR, GitHub forbids self-approval, so the Admin merges via the ruleset **bypass** — the PR
  timeline records it. Say so; do not call it a second pair of eyes.
- **Merge with a merge commit — never squash:**
  ```bash
  gh pr merge -R "$REPO" <PR> --merge      # NOT --squash; do NOT --delete-branch   (gate check already green)
  ```
  Squashing creates a commit on `main` that is **not an ancestor of `develop`**, so later releases re-diff old
  history and the round's `vX.Y.Z` tag stays unreachable from `main`. The merge commit makes promotion genuine — the
  tag becomes reachable, **no duplicate tag**. Supporting branches into `develop` still squash.
- `main` is **releasable-only and may lag `develop` by many versions.** A release ships **whatever version
  `develop` is at** — it need not be an `x.y.0`. **`develop` tags are the public release tags**; there is no
  separate internal scheme.

### After a release merges — ask before closing

Ask the **Admin** whether to close the issues that shipped **in this release**. **Never auto-close.** **Scope the
set** — a raw `is:open label:fixed-on-develop` query is a *superset* that also lists issues intentionally left open
from earlier releases:

```bash
PREV="$(git describe --tags --abbrev=0 main^ 2>/dev/null)"
git log --oneline "${PREV}..vX.Y.Z"        # what this release actually promotes
# or, if a version milestone was assigned at bump time:
gh issue list -R "$REPO" --search "is:open label:fixed-on-develop milestone:vX.Y.Z"
```

Present that scoped set, close **only** what the Admin confirms (`gh issue close <N> -R "$REPO"`). The label may
remain on closed issues. Full procedure: `docs/sop/runbooks/release.md`.

## Branch protection — rulesets + `CODEOWNERS`

**Rulesets supersede legacy branch protection** (`repos/…/branches/<b>/protection`) — do not use that endpoint. Two
rulesets, names fixed so scripts find and update them idempotently: **`sop-main`** (1 approving review, **code-owner
review required**, `allowed_merge_methods` `merge`) and **`sop-develop`** (0 approvals, `squash`) — both plus
`deletion` and `non_fast_forward`, so neither permanent branch can be deleted or force-pushed. Both require the AI-review
gate check with `do_not_enforce_on_create: true`, so a new repo's first push can still create the branches (#156).
`allowed_merge_methods` is what makes the merge-method discipline **enforced** rather than procedural. The JSON of
record lives in `docs/sop/09-roles-and-permissions.md`; apply it with the SOP repo's
`scripts/bootstrap-org-rulesets.sh` (`--repo <owner/repo>` for the per-repo form).

**`.github/CODEOWNERS` is one line — `* @<admin>` — and `main-wolfpack` is never listed.** Listing the reviewer would let an
automated approval satisfy the `main` gate, precisely what the gate exists to prevent. Commit it even where nothing enforces it.

**Know which of the three protection states you are in before assuming enforcement** — `gh api
repos/<owner>/<repo>/rulesets --jq 'map(.name)'` returning `["sop-main","sop-develop"]` means state (b). **(a) Procedural**
— nothing enforced; the skills plus `gh pr merge` discipline are the whole protection. **(b) Per-repo interim** — *the
current state*: those two rulesets applied per repo. **(c) Org rulesets** — the current state: two org-level rulesets over `~ALL` repos (`docs/sop/runbooks/org-migration.md`), plus a narrower third, `sop-web` (deletion and force-push protection only, on `*-web` repos' `main`; topic 09) that the audit does not certify; once the pair is live, delete the per-repo ones.

## Code-review retention — pointer

Full policy: `docs/sop/08-code-review-retention.md`. **App repo:** a **sanitized release-level summary only** under
`docs/reviews/`; security-sensitive detail stays private until fixed. **Private archive:** the evidence pack —
`findings.json` (**canonical**), `claude-summary.md`, `claude-review-response.json`, `manifest.md`, `SHA256SUMS.txt` —
kept indefinitely, backed up 3-2-1 with **tested** restoration (folder sync is not a backup); `manifest.md`'s **exact
commit SHA is the canonical snapshot**, so no source copy is kept. **Never commit or retain** `repo-copy/`, build,
venv or cache dirs, raw test output, copied production data, or secret-bearing logs; quarantine and generated artifacts age out at **30–90 days**, only once findings have dispositions, the pack is checksum-verified, and the commit is retrievable.

## Repo `CLAUDE.md` cross-links — pointer

Full rule: `docs/sop/07-sop-cross-links.md`. Every repo's `CLAUDE.md` carries **both** SOP pointers as **links, never
copies** — the **GitHub SOP** (<https://github.com/wolfpackdata/wp-github-sop-public>) in its GitHub-workflow section and the
**Notion SOP** (<https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8>) where a Notion section exists — because a
pasted stale copy *wins* over the real SOP by precedence, exactly the drift these links prevent. **Validate the Notion
link first:** dead → warn the Requester, search the teamspace for the *Wolfpack Notion SOP* page, use and fix that URL; not found → stop and ask, never a guessed page. Retrofit both into an existing `CLAUDE.md` next time it's touched, without restructuring it.

## Quick reference

| Situation | Rule |
|---|---|
| Which repo? | `gh repo view --json nameWithOwner` — never the folder name |
| Where does work land? | Supporting branch → PR → **`develop`**. Never commit to `main` or `develop` directly |
| Branch name | `prefix/issue-number-kebab-slug`; `fix/` not `bugfix/` |
| Commit message | Conventional Commit **with an area scope** |
| Merge into `develop` | **Squash**, delete branch |
| Merge into `main` | **Merge commit** (`--merge`), keep branch |
| Who reviews? | `develop`: Maintainer self-merges, **Reporter** reviews post-merge · **risk-tiered `develop` PR: the AI Reviewer, before merge (required; release PR too — else optional), until the gate check is green** · `main`: AI review **then** the **Admin's** approval. An open P0/P1 blocks the merge |
| Closing an issue | **Never** via keywords. `#N` / `Refs #N`; the **Reporter** closes after verifying, Admin as fallback |
| After merge to `develop` | `fixed-on-develop` on every issue the PR **delivered** — branch number, or its `Delivers:` lines; `Refs` labels nothing |
| Version bump | Round triggers it, impact sizes it, **the Admin confirms it** |

## Never

- Brief a subagent without naming the skill(s) it must follow (this one for git/GitHub work) — a subagent never inherits the skills its parent loaded ([topic 11](../../../docs/sop/11-claude-surfaces.md)).
- Guess the repo from a folder name, or invent an `origin`.
- Commit directly to `main` or `develop` — no profile permits it (the one carve-out is a new repo's bootstrap scaffold push — the push that *creates* `main` and `develop`, `new-repo-bootstrap`); a real exemption is a **ruleset** change, named in that repo's `CLAUDE.md`.
- Use `Closes` / `Fixes` / `Resolves #N` anywhere.
- Close an issue its Reporter (or the Admin) hasn't verified, or auto-close after a release.
- Squash a `develop` → `main` release merge.
- Bump a version without the Admin's explicit confirmation.
- Run `gh label create --force` outside the explicit bootstrap script.
- Merge without running the repo's suites and pasting the results.
- **Merge with an open P0 or P1 finding** unless the **Admin overrides it in writing, in the PR**, with a reason.
- **Approve your own PR**; let **`main-wolfpack`'s** `APPROVE` stand in for the Admin's (it is not a code owner); or remove `needs-ai-review` yourself — only the reviewer does that, on `APPROVE`, or the Admin by written override.
- Put a **credential** in an issue, PR, commit, log, Notion page, or AI prompt — not redacted-ish, not
  "temporarily", not in a screenshot. **PATs and tokens live outside every repo** — a credential manager or the shell
  environment, never a tracked file — and **`.env`-style files are git-ignored, from bootstrap onward**. **On
  exposure, rotate immediately**, then record the rotation; a leaked secret is a `critical` issue filed with the value
  **redacted**.
- Use the **`[Codex Review]`** title prefix as a human or as the AI Implementer — it is reserved for the AI
  Reviewer's finding issues.
