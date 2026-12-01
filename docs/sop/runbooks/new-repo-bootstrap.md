# Runbook — New-Repo Bootstrap

Stand up a fresh repository to the Wolfpack GitHub SOP end to end. Work top to bottom;
every step is a copy-paste `gh` / `git` command. Canonical templates and the labels script
referenced below live in [`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public).

> **Prerequisites:** `gh` authenticated (`gh auth status`), and you know the target
> `OWNER/REPO`. Set it once so every step can reuse it:
>
> ```bash
> REPO=owner/name        # e.g. wolfpackdata/blahpo
> ```

> **Know which protection state you are in before step 1** — it decides what step 9's push
> is allowed to do. Check once, up front:
>
> ```bash
> gh api "orgs/<org>/rulesets" --jq 'map({name,enforcement})'   # state (c) when sop-main + sop-develop are `active`
> ```
>
> **State (c) — org rulesets active (the current state, since 2026-09-03).** `sop-main` and
> `sop-develop` match `refs/heads/main` and `refs/heads/develop` on **every** org repo,
> including one that has no commits yet — there is no moment before they apply. The scaffold
> push in step 9 still goes straight to `main` and `develop`, and it is legal because the
> rulesets' gate check carries **`do_not_enforce_on_create: true`** (#156): the push that
> *creates* each permanent branch is exempt from the status check, the `pull_request` rule
> does not apply to a branch creation, and from the very next push on both rules bite. That
> is also why the scaffold must **ride the creating push** — step 2 no longer pushes empty
> branches, because a second push to update a freshly created `develop` is rejected.
> **Nothing to install in step 10** — confirm, and never disable an org ruleset to get the
> first push through: that drops protection on every repo in the org for as long as it is off.
> If step 9 is rejected with `Required status check "needs-ai-review must be clear" is
> expected` on a **brand-new** repo, the flag has regressed to `false` (`scripts/sop-audit.sh`
> reports `on_create=false`); reconcile the org rulesets with
> `scripts/bootstrap-org-rulesets.sh --org <org>` — needs the `admin:org` scope — and push again.
>
> **State (b) — per-repo rulesets, or (a) — none.** Nothing covers the new repo until *you*
> apply something, so the ordering carries the exception: step 9 pushes straight to `main`
> and `develop` because no ruleset is applied yet, and step 10 installs the pair afterwards.
> Install them first with a payload from before #156 and step 9's push is rejected — the same
> ordering rule [Retrofitting existing repos](#retrofitting-existing-repos) states for repos
> that already exist ("apply rulesets **after** the retrofit PR has merged").
>
> Either way this is the **bootstrap exception**: a one-time window at repo creation, and the
> last direct push the repo ever gets. From then on every change goes branch → PR, forever.
> A repo that **already has** `main` and `develop` — one you inherit, or one whose first push
> already landed — is past the window regardless of state: land steps 5–8's files on a branch
> and open a PR into `develop`. (An earlier version of this note gave that PR advice for a
> brand-new repo under state (c) too; a PR needs a base branch, and `develop` is exactly what
> did not exist yet — #156.)

## 1. Create the repo (skip if it already exists)

```bash
gh repo create "$REPO" --private --clone
cd "$(basename "$REPO")"
```

For an existing local project, create it from the current directory instead — **without
`--push`**: the push that creates the branches happens in step 9, carrying the scaffold, and
under state (c) a second push to the branch it created would be rejected.

```bash
gh repo create "$REPO" --private --source=. --remote=origin
```

## 2. Establish `main` and `develop` — locally; do not push yet

```bash
# Ensure an initial commit exists on main.
git rev-parse HEAD >/dev/null 2>&1 || { git commit --allow-empty -m "chore(setup): initial commit"; }
git branch -M main

# Cut develop from main. Both branches are pushed in step 9, together with the scaffold.
git switch -c develop
```

**Both branches are pushed in step 9, together with the scaffold — not here.** The push that
*creates* each permanent branch is the one push the rulesets let through (the note at the top);
a second push to update the branch with the scaffold is an ordinary push to a protected branch
and is rejected under state (c). So the scaffold has to ride the creating push: build it first
(steps 5–8), push once (step 9), then set the default branch (also step 9 — it needs `develop`
to exist on GitHub). Steps 3–4 need only the repository to exist, not its branches.

## 3. Merge settings — squash by default, merge commits for releases

```bash
gh repo edit "$REPO" \
  --enable-squash-merge \
  --enable-merge-commit \
  --enable-rebase-merge=false \
  --delete-branch-on-merge
```

**Squash is the standard merge** for everything into `develop` (one squashed commit per PR —
see [commits & PRs](../02-commits-and-prs.md)). **Merge commits are enabled solely so release
PRs (`develop`→`main`) can use `--merge`** — a squashed release breaks GitFlow ancestry and
leaves the round tag unreachable from `main` (see the
[release runbook](release.md#4-merge-with-a-merge-commit-after-the-ai-review-passed-and-the-admin-approved)).
Rebase-merge stays off, and branches auto-delete after merge.

> **The per-branch merge method is enforced where rulesets apply** — a repo setting can only
> say which methods exist, but a ruleset's `allowed_merge_methods` says which one a *branch*
> accepts: `sop-develop` allows only `squash`, `sop-main` only `merge`, so GitHub itself
> rejects the wrong one (step 10). **Where no ruleset is in force, the same discipline is
> procedural** and rests on you: always `gh pr merge --squash` for supporting branches,
> `--merge` only for the release PR into `main`.

## 4. Instantiate the label set

```bash
# From a checkout of wp-github-sop, or copy the script in:
scripts/bootstrap-labels.sh "$REPO"
```

Creates `fixed-on-develop` and `critical` and ensures `bug` / `enhancement` /
`documentation` exist. See [issues & labels](../03-issues-and-labels.md). Idempotent.

## 5. Copy in `CODEOWNERS` and the workflows — the issue and PR templates are inherited

> **Do not copy the issue forms or the PR template into a new repo.** A repo in the
> `wolfpackdata` org gets them from GitHub's default community health files, served by the
> [`wolfpackdata/.github`](https://github.com/wolfpackdata/.github) repository, which mirrors
> this repo's `.github/` byte for byte
> ([SOP cross-links](../07-sop-cross-links.md#inherited-from-the-org--the-wolfpackdatagithub-repo)).
> A local copy would **shadow** the org default silently and then rot — which is exactly the
> failure this arrangement removes. They still encode the plain-`#N`-references rule, the
> local-verification block, and the auto-labeling issue forms; they just no longer live here.
>
> Two conditions on that: the repo must be **in the `wolfpackdata` org**, and
> `wolfpackdata/.github`'s **default branch must stay `develop`**, which is the branch GitHub
> serves the defaults from. A repo outside the org inherits nothing — copy this repo's
> `.github/PULL_REQUEST_TEMPLATE.md` and `.github/ISSUE_TEMPLATE/` in by hand there.

Copy [`CODEOWNERS`](../../../.github/CODEOWNERS) from this repo into the new repo's `.github/`.
**`CODEOWNERS` is not a default community health file** — GitHub never inherits it, and a repo
without its own has **no code owners at all**, which silently empties the `main` gate. It is
per-repo, always ([roles & permissions](../09-roles-and-permissions.md#codeowners)).

**Then copy both workflow carriers** — canonical fleet templates, not optional extras, and the
same two [`retrofit-repo.sh`](../../../scripts/retrofit-repo.sh) installs across existing repos
(workflows are not inherited either). **Which of the two template directories you copy from is
decided by the new repo's visibility, not by preference** (#105,
[AI review](../10-ai-review.md#how-the-fleet-carries-the-gate--one-reusable-workflow-three-carriers)):

```bash
mkdir -p .github/workflows

# PRIVATE repo (the normal case) — the caller stubs, pinned @workflows-v1.
cp <path-to-wp-github-sop>/assets/workflows/ai-review-gate.yml   .github/workflows/
cp <path-to-wp-github-sop>/assets/workflows/fixed-on-develop.yml .github/workflows/

# PUBLIC repo — the standalone copies. A public repository CANNOT resolve a reusable
# workflow in the private wp-github-sop, so a stub there is a workflow that never starts.
cp <path-to-wp-github-sop>/assets/workflows-local/ai-review-gate.yml   .github/workflows/
cp <path-to-wp-github-sop>/assets/workflows-local/fixed-on-develop.yml .github/workflows/
```

Or let the script decide, which is what it is for:
`scripts/retrofit-repo.sh <owner/repo>` derives the shape from
`gh repo view --json visibility` and refuses to guess.

- **`ai-review-gate.yml`** reports the `needs-ai-review must be clear` check.
  **Both rulesets require that context** — from step 10 where you apply them yourself, from
  before step 1 under state (c) — so the carrier has to be in the repo's first commit: a repo
  that lacks the file has every `develop` PR block on a check that is expected and never reported
  ([AI review](../10-ai-review.md)).
- **`fixed-on-develop.yml`** labels the issues a merged PR
  [delivers](../03-issues-and-labels.md#what-a-merged-pr-delivers) — its branch number, or its
  `Delivers:` lines — which is what keeps topic 03's invariant from depending on memory.

The logic of both lives in one place — the reusable
[`.github/workflows/ai-review-gate.yml`](../../../.github/workflows/ai-review-gate.yml) and
[`.github/workflows/fixed-on-develop.yml`](../../../.github/workflows/fixed-on-develop.yml) in
this repo — so read those for what they do. A stub owns only the trigger list and the token
permissions, because a called workflow's permissions can only be downgraded by the callee, never
escalated; do not trim either block out of it. Both carriers are self-contained
(`GITHUB_TOKEN`; nothing to configure). ⚠ **The step-9 push needs the
`workflow` scope** — GitHub refuses a push that creates anything under `.github/workflows/`
without it ("refusing to allow a Personal Access Token to create or update workflow"). Check
`gh auth status` now, not after the commit is built.

`CODEOWNERS` (`* @ryan-wolfpack` — the Admin's username, never the organization) is the half of the Admin gate that lives **in the repo**:
paired with `sop-main`'s Code Owner requirement it makes "only the Admin approves `main`"
structural instead of customary. **Commit it even in state (a)**, where nothing enforces it
yet — it costs nothing and is already correct when a ruleset arrives. **The AI Reviewer
(`main-wolfpack`) is never listed in it**: it reviews, it does not approve as the Admin.

## 6. Add the repo's `CLAUDE.md`

Create a root `CLAUDE.md` that **pins the canonical `OWNER/REPO`** and records repo
specifics (version-string locations, report paths, any workflow overrides). Model it on
[this repo's `CLAUDE.md`](../../../CLAUDE.md); the canonical-repo pin implements
[repo resolution](../06-repo-resolution.md). The `new-repo-bootstrap` skill's canonical
template is the fastest correct path.

The `CLAUDE.md` must also carry both **[SOP cross-links](../07-sop-cross-links.md)**: the
**GitHub SOP repo link** (<https://github.com/wolfpackdata/wp-github-sop-public>) in its GitHub
workflow section, and the **Notion SOP page link**
(<https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8>) in its Notion workspace
section — so any session that can see the repo (the mobile app included) can reach both
SOPs. **Validate the Notion link resolves before embedding it**; if it's dead, warn the
Requester and search the Notion teamspace for the *Wolfpack Notion SOP* page to recover the
current URL (full procedure in the cross-links topic).

## 7. Scaffold `CHANGELOG.md`

```bash
cat > CHANGELOG.md <<'EOF'
# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com), and this project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

### Changed

### Fixed
EOF
```

See [versioning & changelog](../04-versioning-and-changelog.md).

## 8. Guard line endings and ignore the review evidence packs

Copy [`.gitattributes`](../../../.gitattributes) so shell scripts and YAML stay LF — skip it
only if the repo carries no scripts or YAML.

**The repo's `.gitignore` carries `.code-review-runs/`** — the AI Reviewer's evidence packs are
written into the repo and are **never committed** ([AI review](../10-ai-review.md),
[code-review retention](../08-code-review-retention.md)); a new repo starts with the line so its
first review has nothing to clean up. **Create or append it now** — step 9 adds `.gitignore` by
name, and `git add` fails on a pathspec that doesn't exist:

```bash
# Idempotent: creates .gitignore if missing, appends only if the line is absent.
if grep -qE '^[[:space:]]*\.code-review-runs/?[[:space:]]*$' .gitignore 2>/dev/null; then
  echo ".gitignore already ignores .code-review-runs/"
else
  if [ -s .gitignore ]; then
    # Never fuse onto a last line missing its newline; keep a blank line between blocks.
    [ -n "$(tail -c 1 .gitignore)" ] && printf '\n' >> .gitignore
    printf '\n' >> .gitignore
  fi
  printf '%s\n%s\n' \
    '# Codex review evidence packs (wp-github-sop topic 08) - never committed' \
    '.code-review-runs/' >> .gitignore
fi
```

Same semantics as [`retrofit-repo.sh`](../../../scripts/retrofit-repo.sh) step 5b, so a repo
bootstrapped by hand and one retrofitted by script end up with the identical line. Re-running
it is free.

## 9. Commit the scaffold and push both branches — the bootstrap exception

```bash
git add CLAUDE.md CHANGELOG.md .github .gitignore
[ -f .gitattributes ] && git add .gitattributes || true   # skipped in step 8? then so is this
git commit -m "chore(setup): bootstrap repo to the Wolfpack GitHub SOP"

# The creating push for each permanent branch — the only direct push the repo ever gets.
git push -u origin main
git push -u origin develop

# Integration happens on develop — make it the default branch so PRs target it.
gh repo edit "$REPO" --default-branch develop
```

> **These two pushes are the bootstrap exception, and they are legal only here — because they
> *create* the branches.** Under state (c) the org rulesets are already on and let the create
> through (`do_not_enforce_on_create: true`, #156); under (a)/(b) nothing is applied yet (that
> is step 10). Either way the window closes with this push: every subsequent change to this
> repo, however small, goes branch → PR → squash-merge ([branch model](../01-branch-model.md)).
> A `GH013` here on a brand-new repo that names the required status check means the org
> rulesets have lost the flag — see the note at the top.

> **The default branch is not cosmetic — set it now, at creation.** It is what PRs target by
> default, and it is also the branch **Claude Code on web and mobile cuts every session's working
> branch from**. A repo left defaulting to `main` starts each of those sessions behind the trunk
> with nothing to say so — a real miss, on `wp-bql`, 2026-07-24. Under the **Lightweight** profile
> `main` *is* the integration branch, so there it correctly stays the default
> ([branch model](../01-branch-model.md#permanent-branches)).

## 10. Protection — confirm the rulesets apply; fall back to procedural only if they don't

Both permanent branches take changes **only via PR** — never a direct push. The requirement
**differs by branch**: `develop` is **self-merged** (PR required, 0 approvals), while `main`
requires **1 approval from a Code Owner** — the **Admin**, and nobody else (see
[roles & permissions](../09-roles-and-permissions.md)). **Status checks differ by branch too:**
`sop-main` requires none, while `sop-develop`'s JSON of record carries the required AI-review
gate check — `needs-ai-review must be clear` — which `bootstrap-org-rulesets.sh` emits
([the two rulesets](../09-roles-and-permissions.md#the-two-rulesets)). **Order is not optional:**
the repo must already carry `.github/workflows/ai-review-gate.yml`, or every merge blocks on a
check that is *expected and never reported* — **step 5 copies that workflow in and step 9 pushes
it**, both before this step, which is exactly why rulesets come last where you apply them
yourself. Under state (c) they are on from the start, and the same requirement is met the same
way: the scaffold — workflow included — rides the creating push ([AI review](../10-ai-review.md)).
Separately, a repo with a build or test surface runs **CI on PRs into `develop`**
([commits & PRs](../02-commits-and-prs.md)); that CI is a gate, not a *required check* — the
AI-review gate is the only check either ruleset requires.

**What you do in this step depends on which protection state you are in. Check first:**

```bash
gh api "orgs/<org>/rulesets"  --jq 'map(.name)'   # 403 / "Upgrade to Team" => not org-ready
gh api "repos/$REPO/rulesets" --jq 'map(.name)'   # the two names => interim in place; [] => procedural
```

| State | What actually protects the branches | Do this |
|---|---|---|
| **(a) Free personal account** | Nothing enforceable — protection is **procedural**: the skills, `gh pr merge` discipline, and the review habit. | Apply no ruleset. Still commit `.github/CODEOWNERS` (step 5) so the Admin gate is documented before it is enforceable. |
| **(b) Pro personal account, or an org repo before the org layer exists** | **Per-repo rulesets** — the same two rules, applied one repo at a time. | `scripts/bootstrap-org-rulesets.sh --repo "$REPO"` — idempotent; creates or reconciles `sop-main` and `sop-develop`. |
| **(c) Org on GitHub Team** — *the current state, since 2026-09-03* | **Org rulesets** covering every repo (`repository_name: ~ALL`). | Nothing per repo; the org rulesets covered it from before step 1 — which is why step 9's creating push went through and a second one would not (#156). Confirm with the first command above (both `active`; `scripts/sop-audit.sh` shows no `on_create=false`), and delete any leftover per-repo interim rulesets — see [org migration](org-migration.md). |

The two rulesets are named `sop-main` and `sop-develop` so scripts can find them
idempotently. `sop-main`: PR required, 1 Code Owner approval, stale reviews dismissed on
push, no force-push, no deletion, **merge-commit only**. `sop-develop`: PR required, 0
approvals, no force-push, no deletion, **squash only**. Their **exact JSON — org form and the
per-repo delta — lives once in [roles & permissions](../09-roles-and-permissions.md)**; this
runbook deliberately doesn't duplicate it, and the script is the executable copy.

**State (c) is the current state, so for a `wolfpackdata` repo there is nothing to apply here —
confirm and move on.** The per-repo command below is what you run in state (b) — a repo outside
the org, or an org whose layer does not exist yet — from a checkout of `wp-github-sop`:

```bash
scripts/bootstrap-org-rulesets.sh --repo "$REPO" --dry-run   # print both payloads; makes no API call
scripts/bootstrap-org-rulesets.sh --repo "$REPO"             # create or reconcile sop-main + sop-develop
gh api "repos/$REPO/rulesets" --jq 'map(.name)'              # expect ["sop-main","sop-develop"]
```

It is **idempotent** — an existing ruleset of either name is reconciled with `PUT`, never
duplicated — and it touches **rulesets only**, never files, so it is safe to re-run. On a repo
with no `develop` branch the `sop-develop` ruleset simply never matches: rulesets target refs
by name, and this step **never creates a branch**. In state (c) the same script runs once with
`--org <org>`; see the [org-migration runbook](org-migration.md).

> **Where you apply rulesets yourself, they come after the files, always.** That is why this
> step sits below the scaffold push (step 9) rather than above it. (Under state (c) the org layer
> is on before the repo exists; the create-time exemption, #156, is what makes that order
> survivable, and it is why step 2 no longer pushes.) It is the same rule for a repo that
> already exists:
> apply rulesets **after** the retrofit PR has merged, not before — `sop-main`'s code-owner
> requirement would otherwise block a retrofit PR on a repo whose default branch is `main`. See
> [Retrofitting existing repos](#retrofitting-existing-repos) below.

> **Legacy branch protection is superseded by rulesets — don't use it.** The
> `repos/<owner>/<repo>/branches/<b>/protection` API previously invoked here passed nullable
> fields as `-f "required_status_checks=null"`, which `gh` sends as the *string* `"null"`;
> GitHub answers **422** ([#7](https://github.com/wolfpackdata/wp-github-sop-public/issues/7)). If a
> repo genuinely still needs that API, nullable fields must go through **`-F`**, not `-f`.
> For everything the SOP does, rulesets replace it.

## 11. Verify

```bash
gh label list -R "$REPO"
gh repo view "$REPO" --json defaultBranchRef,squashMergeAllowed,mergeCommitAllowed,deleteBranchOnMerge
git branch -a

# Protection — exactly one of these should return the two ruleset names.
gh api "repos/$REPO/rulesets" --jq 'map(.name)'   # per-repo interim -> ["sop-main","sop-develop"]
gh api "orgs/<org>/rulesets"  --jq 'map(.name)'   # org-ready        -> the same two, covering ~ALL
                                                  # both empty / 403 -> state (a), procedural only

# The Admin gate is committed even where nothing enforces it yet.
git show HEAD:.github/CODEOWNERS

# Both fleet workflows landed. ai-review-gate.yml must be present BEFORE sop-develop
# requires its check — absent, every develop PR blocks on a check nothing reports.
git ls-tree --name-only HEAD .github/workflows/   # -> ai-review-gate.yml, fixed-on-develop.yml

# The scaffold landed, and with it the review-evidence ignore line.
git show HEAD:.gitignore | grep '\.code-review-runs/'

# The issue and PR templates are INHERITED, not committed — so the repo should carry NO local
# copy, and GitHub should be serving the org defaults. A local copy here is a bug: it shadows
# the org default silently.
git ls-tree --name-only -r HEAD .github/ | grep -E 'ISSUE_TEMPLATE|PULL_REQUEST_TEMPLATE'   && echo "LOCAL COPY PRESENT - it shadows the org default; remove it" || echo "inherited (correct)"
```

## Retrofitting existing repos

Everything above stands up **one new** repo by hand. Bringing repos that already exist up to
the same baseline is the same work, scripted and idempotent — three scripts in this repo,
run in this order:

| Script | What it does | Writes? |
|---|---|---|
| [`scripts/retrofit-repo.sh`](../../../scripts/retrofit-repo.sh) `<owner/repo>` | One repo: copies `.github/CODEOWNERS` **and both `assets/workflows/*.yml`** in (**not** the issue/PR templates — those are inherited from `wolfpackdata/.github`, and a local copy would shadow the org default), adds a thin `AGENTS.md` / `CLAUDE.md` **only where absent**, runs `bootstrap-labels.sh`, and opens **one PR** (`chore(sop): retrofit team templates and labels`) against the repo's default branch — **no issue** (trivial-edit carve-out). By default the PR is **labeled `needs-ai-review` and left OPEN**. With **`--source-pr <N>`** it proves byte-identity path by path and validates that source PR against the forge, and only when both hold does it label **`sop-fanout`** instead (no review request) and hand a `develop` repo's PR to **GitHub auto-merge**; a `main`-only repo's PR is **listed, never merged, under any flag** ([topic 10](../10-ai-review.md#the-byte-identical-fan-out-carve-out)). It runs no blocking merge itself. **`--restore-local-copies <rev>`** is the rollback: `.github/workflows/` from `assets/workflows/` at that revision, nothing else touched, nothing deleted. Needs the `workflow` token scope. | Yes |
| [`scripts/retrofit-all.sh`](../../../scripts/retrofit-all.sh) | Loops `gh repo list <owner> --limit 100`, skips archived repos, calls `retrofit-repo.sh` per repo, and writes a Markdown results table (each PR's **computed** risk tier, plus its **identity**, **fan-out** and **auto-merge** verdicts, and a separate list of the `main`-only fan-out PRs **for the Admin to merge**). Passes `--source-pr` / `--source-review-sha` / `--restore-local-copies` through; **each repo is judged on its own evidence**, so one repo failing the identity proof takes the full review stage while the rest fan out. Continues past a per-repo failure and exits non-zero if any failed. **Under `--dry-run` that table goes to stdout and no file is written**; a real run keeps it, because it is the product of the run. | Yes (`--dry-run`: no) |
| [`scripts/sop-audit.sh`](../../../scripts/sop-audit.sh) | **Read-only, and that includes your disk.** Produces the verification table — repo → default branch → rulesets → labels → `CODEOWNERS` → templates (`inherited` / `shadowing:` / `source`) → `CLAUDE.md` / `AGENTS.md` → `.gitignore` → AI-review → review gate → invariant — on **stdout**; `--out <path>` is the only thing that writes a file. The independent check on what the other two claim: it reads each ruleset in full rather than trusting its name, so a `disabled` or gutted `sop-main` / `sop-develop` reports `misconfigured:<name>` instead of passing. | Only with `--out` |

```bash
# 1. Look before you leap — nothing is written, on GitHub or on disk. Table on stdout.
scripts/retrofit-all.sh --dry-run

# 2. Do it. Without --source-pr, one PR per repo, left OPEN with `needs-ai-review` —
#    review and merge them, then continue; nothing here merges anything. With
#    --source-pr <N>, a repo whose diff is PROVEN byte-identical to that reviewed source
#    instead gets `sop-fanout` and, on a `develop` repo, GitHub auto-merge.
#    This run keeps its results table (./retrofit-results.md, or $RETROFIT_WORKDIR).
scripts/retrofit-all.sh

# 3. Only now apply the rulesets, per repo (state (b)) or once for the org (state (c)).
scripts/bootstrap-org-rulesets.sh --repo "$REPO"

# 4. Verify, read-only. The table goes to stdout; add --out to keep it as evidence.
scripts/sop-audit.sh
scripts/sop-audit.sh --out sop-audit.md
```

Five things that are deliberate, not oversights:

- **The retrofit PR is risk-tiered, and today the script merges nothing.** Every file it writes
  is CI, repository configuration, or an agent contract, so each PR is labeled `needs-ai-review`
  and left open for the [AI-review stage](../10-ai-review.md#a-retrofit-pr-is-risk-tiered-by-construction-and-nothing-about-it-is-exempt).
  The trivial-edit carve-out covers the missing **issue**, never the review. **Step 3 waits on
  step 2's PRs actually merging** — a sweep that ends in open PRs is finished doing its half,
  not done. `--no-merge` survives as a deprecated no-op and decides nothing. The rule of record
  now allows one narrow merge, and since #101 the script **performs it**: auto-merge into
  `develop` on a PR whose diff is **proven byte-identical** to an already-reviewed template set
  and which names its source PR
  ([the fan-out carve-out](../10-ai-review.md#the-byte-identical-fan-out-carve-out)). The script
  still runs no blocking merge of its own — it hands the PR to GitHub's auto-merge and walks
  away. A `main`-only repo's PR is **listed, never merged**, under that rule too, and so is one
  resting on a pre-verdict source.
- **Rulesets come last.** `retrofit-repo.sh` never touches rulesets and
  `bootstrap-org-rulesets.sh` never touches files. Applying `sop-main` first would make its
  code-owner requirement block the retrofit PR on every repo whose default branch is `main`.
- **`main`-only repos get a PR against `main`**, because for those repos `main` *is* the
  integration branch. **No `develop` branch is ever created** by these scripts; a repo on
  `main` alone is a Lightweight-profile repo by fact, not by neglect.
- **An existing `CLAUDE.md` is never restructured**, and a description is never invented. A
  file created from the bootstrap template keeps its `<REQUIRED …>` placeholder and is
  reported as `flagged` — fill it in and commit.
- **Idempotent.** A repo already carrying identical files reports `SKIP <repo> (identical)`
  and nothing is pushed, so a re-run is free.

Working clones go under `$RETROFIT_WORKDIR` (a fresh `mktemp -d` if unset); each run creates
its own directory there and removes **only** what it created. `--add-reviewer <login>` also
adds a `write` collaborator on each repo — **not the path used for the AI Reviewer**, which
reaches every repo through the org team `ai-reviewers` at **triage**, deliberately below
`write` so it can never push — see
[roles & permissions](../09-roles-and-permissions.md).

## Checklist

In runbook order — the scaffold rides the push that creates the branches, and any ruleset you
apply yourself comes after it:

- [ ] `main` and `develop` both pushed; **`develop` set as the GitHub default branch**
      (`gh repo edit "$REPO" --default-branch develop`) — web and mobile sessions cut their
      working branch from it.
- [ ] Squash is the default merge; **merge commits enabled** (for release PRs only);
      rebase-merge disabled; auto-delete branch on.
- [ ] Labels bootstrapped (`fixed-on-develop`, `critical`, defaults).
- [ ] `.github/` PR + issue templates **NOT** copied in — they are inherited from
      `wolfpackdata/.github`, and a local copy shadows the org default
      ([SOP cross-links](../07-sop-cross-links.md#inherited-from-the-org--the-wolfpackdatagithub-repo)).
      A repo outside the org is the one case that still copies them.
- [ ] **Both fleet workflows committed** — `.github/workflows/ai-review-gate.yml` and
      `.github/workflows/fixed-on-develop.yml`. The gate is **installed, not yet enforced**: its
      check is only enforced once `sop-develop` requires the context in step 10, and it must be
      installed *first* (this is `sop-audit.sh`'s **Review gate** column).
- [ ] `.github/CODEOWNERS` committed (`* @ryan-wolfpack`; the AI Reviewer **not** listed).
- [ ] Root `CLAUDE.md` pins the canonical `OWNER/REPO`.
- [ ] `CLAUDE.md` embeds both SOP links — GitHub SOP repo + Notion SOP page — and the
      Notion link was validated (resolves) at embed time.
- [ ] `CHANGELOG.md` scaffolded with `[Unreleased]`.
- [ ] `.gitattributes` in place if the repo has scripts.
- [ ] `.gitignore` ignores `.code-review-runs/` (created or appended by step 8's idempotent
      block, so step 9's `git add` has the path it names).
- [ ] Scaffold committed with an area-scoped Conventional Commit
      (`chore(setup): bootstrap repo to the Wolfpack GitHub SOP`) and **pushed as the push that
      creates `main` and `develop`** — under state (c) the creating push is the one the
      rulesets' create-time exemption lets through (#156); under (a)/(b) no ruleset is in force
      yet. This is the bootstrap exception, and the last direct push the repo ever gets.
- [ ] Protection state identified **before step 1** (the note at the top) and confirmed here —
      (a) procedural / (b) per-repo rulesets / (c) org rulesets — and, where rulesets apply,
      `sop-main` **and** `sop-develop` both listed by the step-10 check, **no org ruleset
      disabled at any point**. **No legacy branch-protection API calls** anywhere (superseded; #7).
