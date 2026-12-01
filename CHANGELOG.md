# Changelog

All notable changes to the Wolfpack GitHub SOP are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com), and this project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added
- **The `needs-ai-review` label now requests the review by itself** (#116). A `request-review`
  job in the reusable AI-review gate turns the label into a review request to `main-wolfpack`,
  which until now was a second flag on the same command (`--add-reviewer main-wolfpack`) whose
  omission failed in the quietest way this SOP has: the gate still blocked, the pull request
  still looked correctly labelled, and the review was simply never assigned — nothing anywhere
  reported it and the queue stalled. The manual flag **stays as the documented fallback** (a
  repo whose gate predates this, a fork PR, a failed run) and is harmless when the automation is
  working, because the job skips a reviewer already requested rather than notifying twice.
  - **At most one request per (pull request, head SHA)**, which takes two guards because GitHub
    moves the state between them: skip when the reviewer is still in `requested_reviewers`, and
    skip when the reviewer has already submitted a review of that exact head SHA — GitHub
    *clears* the pending request on submission, so without the second guard re-labelling after
    an `APPROVE` would ask for a review of bytes already reviewed. A push is new bytes, so the
    next label lands a genuine request; that is the scoped re-review flow, not a duplicate.
  - **Four things it deliberately never does:** nothing on `unlabeled` (the label is the gate,
    the request is an assignment, and withdrawing one mid-review deletes the reviewer's own
    queue entry); nothing on `synchronize` (re-requesting per commit is how an automated
    request stops being read); nothing on a `sop-fanout` pull request (a byte-identical fan-out
    inherits its source review — one sweep must not put 35 requests in one queue); and nothing
    on a fork pull request, where the token is read-only, reported as a notice rather than a
    second error for a fact the gate job already fails loudly on in the same run.
  - **It fails loud on a 422**, naming the cause: `main-wolfpack` can only be requested on a
    repository it can already read, which it gets from the org team `ai-reviewers` at triage.
  - **The request job cannot touch the gate's verdict.** The two jobs share one trigger and one
    label and nothing else — separate `if:`, separate `concurrency:` group, and separate token
    scope. The workflow-level `permissions:` block is **gone**, replaced by a block on each job:
    `checks: write` + `pull-requests: read` for the gate, `pull-requests: write` for the request.
    A caller can only narrow a called workflow's token, never widen it, so the caller stub now
    grants the union (`pull-requests: write` where it granted `read`); a stub left on `read`
    still gates correctly and reports the 403 by name.
- **`scripts/sop-audit.sh` gains a `Reviewer` column** (#116) — whether labelling a pull request
  in a given repo actually *reaches* the reviewer, which is two facts and needs both: the gate
  that repo **runs** carries the `request-review` job, and `main-wolfpack` holds at least
  `triage` there. Fact one is followed **through the carrier** rather than guessed from the
  installed file — a caller stub has no jobs in it at all, so the `uses:` ref is read off the
  stub and the reusable gate fetched at that ref. That is what makes `pending-tag: <ref>` an
  honest verdict for the whole fleet between this merge and the Admin moving `workflows-v1`,
  while the source repo reads `Y` immediately through its local-path caller.

- **Both SOP workflows are now reusable workflows, and the fleet carries one of three
  *carriers* instead of 35 copies of the logic** (#105). `.github/workflows/ai-review-gate.yml`
  and `.github/workflows/fixed-on-develop.yml` became `on: workflow_call` files holding the one
  copy of each workflow's logic. Changing the gate is now **one edit in one repo plus moving one
  tag** — not 35 pull requests, 35 review requests into one queue, and a fan-out that never
  clears. Three carriers, and only three:
  - **the local-path caller** — `.github/workflows/ai-review-gate-source.yml` and its labeler
    twin, which this repo alone carries. Deliberately **not** pinned to the tag: the source runs
    the version in the branch under test, so a PR that changes the gate is gated by the gate it
    is changing. That is the only pre-tag test a gate change gets.
  - **the caller stub** — `assets/workflows/*.yml`, now short callers pinned
    `uses: wolfpackdata/wp-github-sop-public/.github/workflows/<file>.yml@workflows-v1`, for every
    private repo. The stub owns the two things a caller must own: the trigger list (without
    `labeled` / `unlabeled` the gate only re-evaluates on a push) and the token permissions
    (`checks: write` + `pull-requests: read` on the gate, `issues: write` on the labeler),
    because a called workflow's `GITHUB_TOKEN` permissions can only be **downgraded** by the
    callee, never escalated. `pull-requests: read`, not `write`: the job reads labels and writes
    a check run, and nothing else.
  - **the standalone copy** — new `assets/workflows-local/*.yml`, for the three **public** repos.
- **The public-repo exception (recommendation J), and it is forced rather than chosen** (#105).
  **A public repository cannot resolve a reusable workflow in a private one** — measured
  2026-09-03 on `wp-website`, verbatim `Invalid workflow file … workflow was not found`, at both
  a branch ref and a tag ref, while the identical `uses:` line at the identical refs succeeded
  from the private `wp-codex-init` and a local-source control in `wp-website` itself also
  succeeded. Two controls, one varying factor: the caller's visibility, which the source's
  `organization` access level does not change. So `setmaster`, `wp-website` and
  `wolfpackdata/.github` carry the logic. Its three costs are written down rather than
  discovered later: a gate change reaches them by a sweep and not by the tag; the logic now lives
  in two files; and the exception stays three repos because each one added doubles the blast
  radius of a drift nobody notices.
- **`scripts/check-workflow-parity.sh`** — the mechanical answer to that second cost. It proves
  each `assets/workflows-local/*.yml` is byte-identical to its `.github/workflows/*.yml` below a
  shared-body marker, on **normalized bytes** (line endings and only line endings), and
  `scripts/retrofit-repo.sh` **refuses to run at all** when it fails — before it clones anything,
  because a sweep is the worst possible time to discover that the three public repos are running
  a different gate from the other 32. Above the marker the two files differ in exactly one thing:
  `workflow_call` versus the real trigger list.
- **The ref policy is written down** (#105, topic 10 → *The ref policy*). Stubs pin the moving tag
  `workflows-v1` — never `@develop` (a branch ref pushes every commit straight into 32 merge
  gates with no staging and no single act to undo) and never a bare SHA (unmovable, so a gate fix
  would again be 32 PRs). Only the **Admin** moves it, only after the change is exercised on this
  repo's own PRs, and moving it is a **force update** with the exact commands recorded. A staged
  rollout is a second tag (`workflows-v1-next`) pointed at by hand at a few repos first. The tag
  is protected by a `sop-workflow-tags` repository ruleset — `refs/tags/workflows-v*`, `active`,
  `deletion` + `non_fast_forward`, Admin as sole bypass actor — created at the merge of this PR
  alongside the tag itself.
- **The rollback is two moves, in order** (#105). Move the tag back, which is the whole rollback
  for the 32 private repos and pushes nothing to any of them; then re-roll the three public repos
  with `scripts/retrofit-repo.sh <repo> --restore-local-copies <good-revision>`, which the tag
  cannot reach. That flag now prefers `assets/workflows-local/` at the named revision and falls
  back to `assets/workflows/`, so it restores **standalone** copies at a revision from either
  side of this change instead of quietly reinstalling stubs.
- **Ruleset *source attribution*: the scripts and the SOP now tell a repo's own ruleset from the
  org ruleset that shares its name** (#110). The two org rulesets went live on 2026-09-03
  (`sop-main` id `22233372`, `sop-develop` id `22233374`), and from that moment
  `repos/<owner>/<repo>/rulesets` returns **both layers** — `source_type: "Repository"` and
  `source_type: "Organization"` — under the same two names, so a name no longer identifies a
  ruleset. [`scripts/sop-audit.sh`](scripts/sop-audit.sh) reports three named states in its
  Rulesets column — `repo-only` (topic 09 state (b)), `both-layers` (duplicate-name coexistence,
  transitional and never green), and `org-only` (state (c), the target, reported as `Y`) — and
  tags every `partial:` / `misconfigured:` / `nogate:` / `?:` verdict with the layer it came from
  (`@org` / `@repo`). [Topic 09](docs/sop/09-roles-and-permissions.md) gains *Between (b) and (c):
  both layers at once*, with the org ruleset ids, the two-layer read, and the rule that the
  per-repo pairs come out only on the Admin's written approval and only once the org layer is
  proven on the canary — finished when the audit reads 36/36 `Y`.
- **Measured: the org endpoint echoes `OrganizationAdmin` back with `actor_id: null`** (#110).
  The payload sends `actor_id: 1`; the read-back drops it, because the actor type is a singleton.
  It is the same actor and belongs in category 3 of topic 09's *Comparing a payload you sent with
  a ruleset you read* — not drift. The audit accepts both spellings, and would otherwise have
  reported every org ruleset the SOP itself created as `misconfigured`.
- **The audit checks the bypass actor *per layer*, not against the union of both forms** (#110,
  PR111-001). `RepositoryRole:5` is the documented actor on a `Repository`-sourced ruleset and
  `OrganizationAdmin:1`/`null` on an `Organization`-sourced one, and each is **wrong** on the
  other layer. Checking against the union let an org-only pair carrying `RepositoryRole:5` audit
  as `Y` — a green row certifying a ruleset that does not equal the JSON of record, under the
  same gate that authorizes removing the per-repo pairs.
- **The org repo `wolfpackdata/.github` supplies the issue and PR templates fleet-wide, and
  `CODEOWNERS` stays per-repo** (#100). A repository literally named `.github` serves GitHub's
  *default community health files* to every repo in the org that does not carry its own, so the
  SOP's three issue forms, their `config.yml`, and the PR template now reach a repo **without any
  script installing them** — one whole category out of the "must be applied everywhere" column.
  New section in [`docs/sop/07-sop-cross-links.md`](docs/sop/07-sop-cross-links.md), *Inherited
  from the org*: what is inherited and what is not, the shadowing rule (a repo's own template
  silently wins), the required `.github/ISSUE_TEMPLATE/` layout, and the byte-identity
  relationship back to this repo's `.github/`, which stays canonical. Topics 02, 03, 09 and 10
  point at it.
- **Measured: GitHub serves the org defaults from `wolfpackdata/.github`'s *default branch*,
  which is `develop`.** GitHub documents the folders but never the branch, so it was measured
  rather than assumed — a temporary `CONTRIBUTING.md` on that repo's `develop` appeared as
  `.github/blob/develop/CONTRIBUTING.md` in `repos/<r>/community/profile` on private and public
  repos alike, and disappeared when it was removed. Recorded in topic 07 with the warning that
  flipping that repo's default branch to `main` would empty the org's inherited templates with
  no error anywhere.
- **`scripts/retrofit-repo.sh` proves byte-identity, claims the fan-out carve-out, and hands a
  proven fan-out to GitHub's auto-merge on `develop`** (#101, implementing the rule #80 landed).
  The two conditions are computed independently and neither is taken on trust. **Step 8c** compares
  every changed path against the template behind it as **normalized bytes** — line endings and only
  line endings — in the three cases topic 10 names: literal copy, deterministic render through the
  closed `<owner>` / `<repo-name>` list (recomputed independently, so it is a real comparison), and
  line-level insertion for the `.code-review-runs/` line (the inserted lines, *plus* proof that
  every other byte equals the target's pre-PR content). A path it cannot account for **voids** the
  proof and is named in the log. An `AGENTS.md` whose description was spliced out of the target
  repo's own `CLAUDE.md` voids it too, by name: that prose was reviewed nowhere. **Step 8d**
  validates **`--source-pr <N>`** against the forge — merged, in `wp-github-sop`, an `APPROVE` by
  `main-wolfpack` pinned to that PR's own head SHA, and, the check that makes the others worth
  anything, **every template re-fetched at that commit and compared with the bytes about to be
  copied**. A source whose templates moved on after its review is not a source, and the script says
  so. `--source-review-sha` is the recorded pre-verdict escape for a source from before 2026-09-02,
  and it waives the verdict object alone. Only when both hold does the PR carry **`sop-fanout`**
  instead of `needs-ai-review`, with **no review request** — 35 fan-outs must not become 35 requests
  in one mailbox — and only then, and only on a `develop`-defaulted repo, is
  `gh pr merge --auto --squash` enabled; a refusal is **loud** and prints
  `gh api -X PATCH repos/<r> -F allow_auto_merge=true`. **A `main`-only repo's PR is listed and
  merged by nothing, under any flag**: `sop-main` needs a Code Owner approval its author cannot
  give. `--dry-run` reports all three verdicts and writes nothing (`automerge=dry-auto` /
  `dry-listed` / `dry` — what it *would* have done, with the prefix saying it did not).
- **`--restore-local-copies <assets-revision>` — the sweep rollback** (#101). Reinstalls
  `.github/workflows/` from `assets/workflows/` as it stood at a named revision, byte-identical and
  LF-normalized, read straight from the object store so no working tree's line endings are
  involved. It touches nothing else — no templates, no `CODEOWNERS`, no agent contracts, no
  `.gitignore`, no labels — and deletes nothing. It goes through the same identity and source-PR
  machinery, so a rollback is a fan-out too.
- **`RESULT` carries the verdicts** — `identity=`, `source=`, `fanout=`, `automerge=`, `mode=` — and
  `scripts/retrofit-all.sh` renders them as columns, passes the new flags through, and prints the
  **`main`-only fan-out PRs in a section of their own**: the list the Admin's merge instruction is
  written from, because those PRs are merged by nothing in the sweep.
- **The fleet audit runs on a schedule, and a clean fleet is silent** (#113). New
  `.github/workflows/sop-audit.yml` runs `scripts/sop-audit.sh` across the org weekly (Mondays,
  15:00 UTC) and on `workflow_dispatch` — and on **no other trigger** — reading the fleet with the
  Admin's read-only `SOP_AUDIT_TOKEN`, held on the `sop-audit` **environment** so the credential is
  gated by that environment's `develop`-only deployment policy. It keeps **exactly one** drift
  issue: found by a hidden marker rather than by title, rewritten in place every drifted run,
  reopened when drift returns, and **closed by the first run that comes back clean**. A clean run
  writes nothing at all — no issue, no comment, not even the `sop-drift` label, which is created
  only when there is an issue to put it on. The audit table and run log go up as a 90-day artifact.
- **New `scripts/sop-drift.sh` — the judgement, split from the measurement** (#113). `sop-audit.sh`
  measures; this decides what is drift, what is *pending* the fan-out sweep, and what is merely
  informational, then renders the issue body. It is pure text and makes no network call, so
  `scripts/sop-drift.sh --self-test` exercises fourteen cases against fixtures with no token and no
  fleet — a judgement embedded in YAML could only be tested by merging it and waiting a week.
  `Templates shadowing:` and `Workflows unswept:` are **pending**, not drift, until the sweep's own
  PR flips `SOP_SWEEP_COMPLETE` to `'true'`; `Invariant norefs:` is informational for good, while a
  `gap:` is drift; **any `?` is drift**, and so is an audit that did not complete — that one also
  fails the run, because "we could not check" must never look like "it is clean". A column the
  script has never heard of is judged strictly and named in the issue.
- **[Topic 09](docs/sop/09-roles-and-permissions.md) states the drift rules the workflow obeys**
  (#113) — the three tiers, why a `gap:` speaks and a `norefs:` does not, how the pending switch
  flips, the audit credential's scope and environment gate, and the 30-day expiry warning the run
  keeps as a **separate** issue (the rotation stays the Admin's). The drift issue's automatic close
  is recorded there as the one close this fleet's automation performs, and why it is confined to an
  issue the workflow itself opened.

### Changed
- **`docs/sop/09-roles-and-permissions.md` records the `sop-workflow-tags` ruleset's JSON of
  record** (#116, folded in from #112's deviation) — the third ruleset, and the first that
  protects a **tag** rather than a branch, because whoever can move `workflows-v1` can change
  what 32 repositories run as their merge gate in one push with no pull request anywhere. Every
  field is stated with its reason, including the one that looks like a loosening and is not:
  `bypass_mode: always`, where the branch rulesets use `pull_request`. That mode is meaningless
  on a tag — a tag push is not a pull request and never can be — so `pull_request` there would
  leave the tag permanently immovable and the fleet with no rollout mechanism. The pattern is
  `workflows-v*`, not the bare tag, so the staged-rollout tag `workflows-v1-next` is protected
  too, and not `refs/tags/*`, which would silently change how releases are cut.

- **`scripts/retrofit-repo.sh` installs a carrier, and *derives* which one from the target's own
  visibility** (#105). `gh repo view --json visibility`: private/internal → the caller stubs in
  `assets/workflows/`; public → the standalone copies in `assets/workflows-local/`. A visibility
  it cannot read is a **hard error**, never a default — a stub installed into a public repo is a
  workflow that cannot start, and a standalone copy installed into a private repo is a second
  copy of the logic that will silently rot, and both failures are quiet. `--stubs` and
  `--local-copies` are the recorded overrides, and the choice reaches the PR body and the
  machine-readable `workflows=` field, which is now `stub` / `copy` / `restored` / `N` rather
  than `Y` / `N`: a fleet in which some repos call the source and others carry it is a fleet
  whose gate cannot be reasoned about from a `Y`. The byte-identity proof names whichever
  template directory the bytes actually came from, so a fan-out claim still re-fetches the right
  path at the source commit.
- **`scripts/sop-audit.sh` gained a `Workflows` column that says which carrier each repo is on,
  and separates two different kinds of not-finished** (#105). `stub` · `copy` · `source` ·
  `partial:` · `mixed:` · `none`, plus the pair that matters: **`unswept:`** — a standalone
  workflow that is not the current standalone template, which before the fan-out sweep is every
  repo in the fleet, still on the pre-#105 full copy, working and simply not converted yet — and
  **`drift:`** — a file that *calls* the source repo and still does not equal the stub template,
  which is a swept repo running its own edition of the caller (a wrong ref, an edited trigger
  list, a missing permission). Presence alone can never see that last one, which is the whole
  reason the shape is measured. Reporting both as drift would have made the fleet read broken on
  the day this landed and buried the one row that is. Templates are read out of the checkout the
  audit runs from, so it measures the fleet against the SOP you are standing in. The `Review
  gate` column keeps its presence-only meaning and now recognises a stub as installed.
- **The `Workflows` column judges the carrier against the repo's own visibility, and verifies
  the source rather than trusting its name** (#105, PR112-001). `gh repo list` now carries
  `visibility`, so a **stub in a public repo** and a **standalone copy in a private repo** both
  report `mismatch: <shape>/<visibility>` and count as gaps — the first is a workflow that cannot
  start, so the required context is expected-and-never-reported and every merge blocks; the second
  is a second copy of the logic nothing keeps current. And `source` is no longer returned from the
  repository name: all four of `wp-github-sop`'s files — two reusable workflows carrying
  `workflow_call`, two local-path callers — are fetched and checked, with `source-broken: <files>`
  when any is missing or malformed. Reached from the name, a `source` verdict would have reported
  the one repo that must not break as clean while its own gate no longer fired.
- **A forced workflow shape is recorded where it outlives the terminal** (#105, PR112-002).
  `--stubs` / `--local-copies` now add `workflow-shape-forced` to the `RESULT` line's `flags=`
  and name the origin in the generated PR body, which also no longer infers the target's
  visibility from the shape that was installed — `--local-copies` on a private repo used to
  produce a PR body that flatly said "This repo is **public**".
- **The gate's `concurrency:` group moved from workflow level to the job** (#105). It has to
  travel *with* the logic: a caller-level group would have to be repeated, identically, in all 32
  stubs and the three standalone copies, and the first one that drifted would silently
  un-serialize that repo's gate. Same group, same `cancel-in-progress: false`, same
  LAST-EVENT-SAFETY guarantee (PR99-001).
- **The fork-PR gap is re-documented for the reusable form, and it does not improve** (#105).
  GitHub issues the read-only token against the **caller's** event and passes it down exactly as
  issued, so a stub inherits the same read-only token and no caller-side `permissions:` block can
  do anything about it. The check run cannot be published, the required context stays
  *expected and never reported*, and the merge is blocked — fail-closed and correct. Push the
  branch to the repository and open the PR there.
- **[`scripts/bootstrap-org-rulesets.sh`](scripts/bootstrap-org-rulesets.sh) selects rulesets by
  `source_type`, not by name alone** (#110). `--repo … --remove` now matches only
  `Repository`-sourced rulesets, so it can never address an org ruleset through the repo endpoint
  — which answers **404** and, under `set -e`, aborted the run before the per-repo pair was
  touched. The pre-`--yes` listing prints each id's `source_type`, so the destructive confirmation
  names the layer it is about to delete; `--dry-run --remove` now reads live and lists the actual
  ids (a GET only). The same filter guards the create path's `ruleset_id()`, which could otherwise
  have handed `PUT repos/<r>/rulesets/<org id>` an id from the wrong layer.
- **`CODEOWNERS` is stated to be per-repo, forever** (#100).
  [Topic 09](docs/sop/09-roles-and-permissions.md) now says why: it is **not** one of GitHub's
  default community health files, there is no org-level substitute, and a repo without its own
  file has **no code owners at all** — so `sop-main`'s code-owner requirement can be satisfied by
  nobody and the Admin gate on `main` is silently empty. The `new-repo-bootstrap` skill and
  runbook say the same, so the next agent does not "finish the job" by moving it.
- **[`scripts/retrofit-repo.sh`](scripts/retrofit-repo.sh) stops installing the issue and PR
  templates** (#100) and installs `.github/CODEOWNERS` and the two workflows only — a local
  template copy would shadow the org default and then rot. It still **never deletes** the copies
  the fleet already carries: that removal is a fleet write and runs as a byte-identical fan-out.
  The machine-readable `RESULT` field `templates=` is renamed `codeowners=`, and
  [`retrofit-all.sh`](scripts/retrofit-all.sh)'s results table follows.
- **[`scripts/sop-audit.sh`](scripts/sop-audit.sh) no longer reports an absent local template as
  drift, and now reports the opposite state instead** (#100, review finding PR102-001). The old
  **Templates** column splits in two: **`CODEOWNERS`** checks that one path — a repo without it
  has no code owners at all, so an `N` there is a real hole in the Admin gate — and a new
  **Templates** column asks *which way round* the templates are: `inherited` (no local copies, so
  GitHub serves the org defaults), `shadowing: <paths>` (local copies present, **suppressing** the
  org defaults entirely), or `source` for the two repos whose copies are the canonical set. Only
  `inherited` and `source` are clean. Dropping the template check in one direction would otherwise
  have made the *invalid* direction invisible: a repo the removal sweep skips, or one where a
  local form is reintroduced later, would audit clean while silently overriding the org's forms.
  The column is also the sweep's progress meter — today every non-source repo reads `shadowing:`.
  Its probes are **tri-state** (PR102-002): absence is believed only on a confirmed 404, so a 403
  or a transient failure reads `?` and counts as a gap. This column is the one place where "not
  there" is the *clean* answer, so the boolean `path_exists` — which every other check uses, and
  where a failure produces `missing:`, a gap — would have failed **open** here and asserted an
  inheritance nobody established. `source` is likewise verified rather than asserted from the repo
  name: a source repo that has lost part of the canonical set reads `source: missing <paths>`,
  which is the one failure that would empty every repo's forms at once.
- **The new-repo bootstrap runbook's step 5 no longer copies the templates in** (#100), gains the
  two conditions on inheritance (the repo must be in the org; that repo's default branch must
  stay `develop`), keeps `CODEOWNERS` and both workflows, and its verification step now asserts
  the **absence** of a local copy. A repo outside `wolfpackdata` is the one case that still
  copies them by hand.
- **The fleet is 36 repos** from `wolfpackdata/.github`'s creation; topic 09's org-ruleset count
  reads 36 per-repo pairs.
- **Three refusal paths hardened after the AI review of #103** (#101). The **pre-verdict escape is
  bounded and auditable**: `--source-review-sha` now also requires `--source-review-run <run-id>`
  naming the evidence pack the no-open-P0/P1 claim was read out of (the pack lives in a git-ignored
  folder and cannot be fetched, so the run id is written into the PR body — an assertion with a name
  on it), and the source PR must have been merged **before `2026-09-03T00:00:00Z`**, measured from
  the record rather than rounded from prose: the reviewer's first submitted verdict is the `APPROVE`
  on #79 at `2026-09-03T03:42:57Z`, and #73 — the worked example topic 10 names, merged
  `2026-09-02T22:41:30Z` — falls inside. Without those, any merged PR that never had a review would
  have qualified by having its public head SHA typed back in. **A failed `sop-fanout` marker now
  stops the auto-merge**: the marker is a precondition, not a decoration — an unmarked fan-out that
  lands is indistinguishable from an unreviewed PR, and merging is not undoable — so the script
  withholds auto-merge, applies `needs-ai-review` as the fail-safe (the label that *blocks*), and
  reports `automerge=blocked-no-marker`. And **`retrofit-all.sh`'s `--no-merge` warning no longer
  claims every PR is left open**, which stopped being true the moment `--source-pr` could enable
  auto-merge; it now says that omitting `--source-pr` is what keeps them open.
- **The `.gitignore` insertion is tied to the reviewed commit too** (#101). Its two lines have no
  template file behind them — they are constants in `retrofit-repo.sh` — so the per-path source
  comparison skipped it, leaving one changed path in a fan-out whose bytes were tied to nothing that
  was reviewed. Step 8d now fetches `scripts/retrofit-repo.sh` at the reviewed commit and compares
  its `IGNORE_COMMENT` / `IGNORE_LINE` declarations with the running script's; if the ignore text
  moved after that review, the source is refused and says why. Proved both ways: it holds against
  #98, and a one-character mutation of the constant makes it refuse.
- **A pre-verdict source never auto-merges, whatever the integration branch** (#101). The
  verification pass ruled the bounded escape only *partially* fixed, and it was right about what
  remained: the script can require `--source-review-run` and write it into the PR body, but the
  evidence pack lives outside every repo and cannot be fetched, so a caller could still reach a
  verified source with a public head SHA and any non-empty run id. Requiring more strings would not
  have changed that. What changed instead is the escape's *reach*: a fan-out resting on a
  pre-verdict source is now **listed for the Admin** — `automerge=listed-pre-verdict` — even on a
  `develop` repo, so the assertion can mark a PR but can no longer merge one unattended. An
  assertion nobody can verify belongs in front of a human, which is where it now goes.
- **The #45 invariant is narrowed in writing, not deleted** (#101). `retrofit-repo.sh` still merges
  nothing itself and still derives its risk tier from the diff; the one new thing it may do is hand
  a *proven*-identical fan-out to GitHub's own auto-merge on a `develop` repo. Both script headers,
  the `--no-merge` deprecation notice, and the `new-repo-bootstrap` runbook's script table say what
  changed and what did not.
- **Topic 10's `AGENTS.md` render caveat is settled — as a refusal, not a repair** (#101). The
  script still splices the target's own description into a generated `AGENTS.md`, because losing
  that would make every retrofitted file say less about its repo; eligibility is decided per file
  instead, and a spliced `AGENTS.md` voids the identity proof and names itself as the reason.
- **The fan-out machinery meets the org-inherited templates** (#101, on top of #100). `develop`
  moved under this branch, and the two changes touch the same files: `retrofit-repo.sh` no longer
  copies the issue and PR templates, so a retrofit's changed set — the set step 8c proves — is
  `.github/CODEOWNERS`, the two workflows, the two agent contracts and the `.code-review-runs/`
  line. The machine-readable `templates=` field is `codeowners=` throughout, and
  `retrofit-all.sh`'s table carries #100's `CODEOWNERS` column beside #101's **Identity**,
  **Fan-out** and **Auto-merge** ones. Step 8c keeps its arm for
  `.github/PULL_REQUEST_TEMPLATE.md` / `.github/ISSUE_TEMPLATE/*` as a **fail-safe**: nothing of
  that name is in the source set any more, so such a path **voids** the proof instead of passing
  it, which is the right answer for a path this script did not write. Topic 10 still lists the
  templates as a literal-copy case because they do still travel — into `wolfpackdata/.github`, and
  out of the repos holding a shadowing local copy — and neither of those journeys is a retrofit.
- **A source PR now has to have *read* the bytes it authorises, and its *latest* verdict is the one
  that counts** (#101, after the AI review of the merged head). Two independent holes in step 8d,
  both of which let a real, approved, merged PR authorise a fan-out of bytes nobody reviewed.
  **Check (5) is new:** every source path must be in the source PR's **own changed-file set**, not
  merely present at its reviewed commit. A template unchanged for a month is byte-identical at
  every commit since, so check (4) alone passed for *any* approved PR that post-dated it — measured,
  not theorised: `--source-pr 107` (a changelog / topic-09 / ruleset-script PR that touched no
  template at all) produced `identity=proven source=107 fanout=Y automerge=dry-auto` against a live
  repo. It is now `source=rejected`, naming the path and saying to name the PR that reviewed it,
  while `--source-pr 99` — which really did change `assets/workflows/ai-review-gate.yml` — still
  verifies and still reaches `automerge=dry-auto`. Topic 10 says a source is *"the PR where this
  exact template set was **reviewed** and merged"*; presence at a commit is not review of it.
  **And (2) now reads the reviewer's latest verdict** instead of filtering the stream down to
  `APPROVED` and keeping the last one left. The reviewer can approve a head and submit
  `CHANGES_REQUESTED` against that same head minutes later — PR #103's own history did exactly that
  at `d630d31` — and topic 10 excludes a PR merged over an open P0/P1 under an Admin override, so
  discarding the blocking verdict before choosing made precisely that override invisible. Both
  queries also emit **one line per review** and sort here rather than asking jq for an aggregate:
  `gh api --paginate --jq` applies the filter to *each page*, so `last` silently meant "last of the
  final page".
- **The saved sweep table carries `Source` and `Mode`** (#101). `retrofit-repo.sh` emitted five new
  `RESULT` fields and `retrofit-all.sh` rendered three, so the durable Markdown report — the thing a
  later reader actually has — could not say which review a row inherited or whether the run was a
  retrofit or a rollback, and `source=rejected`, `source=not-checked` and "no `--source-pr` given"
  all collapsed into the same blank. Those are three different facts. The synthesised failure rows
  gained `mode=?` for the same reason.
- **The ruleset JSON of record now states every behavioural field, instead of letting GitHub
  default two of them** (#106). A field-by-field diff of the org payload
  `scripts/bootstrap-org-rulesets.sh --org wolfpackdata --dry-run` would send, against the **live**
  `sop-main` / `sop-develop` pair on the canary `wolfpackdata/wp-codex-init-public`, found
  `pull_request.parameters.require_extra_approval_for_unattributed_changes` (`true`) and
  `required_status_checks.parameters.do_not_enforce_on_create` (`false`) live on **all 72**
  per-repo rulesets across the 36-repo fleet and **absent from both** the topic and the script.
  Never sent means never decided: the org layer would have inherited them by accident, and a
  change to GitHub's default would have moved the protection on every repo silently.
  [Topic 09](docs/sop/09-roles-and-permissions.md) and the script now write both out, in both
  modes, so `--repo` and `--org` remain the same payload plus the two documented deltas and
  nothing else. **Nothing on GitHub was created, deleted, or reconfigured** — this is the
  precondition for that work, not the work.
- **Topic 09 gains *Comparing a payload you sent with a ruleset you read*** (#106): the three
  categories a reader must not confuse — fields that must match exactly, the two documented
  org ↔ per-repo deltas, and server-populated metadata that is never sent — plus the two
  read-back-only empties (`required_reviewers: []`, `dismissal_restriction`) that look like drift
  and are not. Without it, "the payload does not equal the live ruleset" reads as alarming on
  eight fields that are simply generated.
- **[`scripts/bootstrap-org-rulesets.sh`](scripts/bootstrap-org-rulesets.sh) corrections** (#106):
  the inner comment still called the gate context a **job name** — #97 fixed the file header but
  not that line; it is the **check-run name** the workflow publishes. And `--help` no longer prints
  a hardcoded line range (`sed -n '32,47p'`), which silently shifts to the wrong paragraph the
  first time anyone edits the comment block above it; it is anchored on the header's own text.

### Fixed
- **The AI-review gate published its required context as a check run, which the ruleset could not
  see after the first workflow run — so every labelled pull request merged only through the Admin
  bypass** (#122, a defect shipped by #99 and measured across 11 merges). The context is now a
  **commit status**.
  - **What went wrong.** A check run belongs to a **check suite**, and the Checks API gives the
    caller no say in which one: GitHub binds an API-created check run to the app's *existing*
    suite for that head SHA. Measured on #123 — the gate's second workflow run POSTed a
    brand-new check run and GitHub filed it under run 1's suite, not its own; a PATCH does the
    same. GitHub resolves a required status check against **the newest run of the workflow that
    produces it**, and the gate runs two or three times per head SHA because `labeled` /
    `unlabeled` are load-bearing triggers. So from the second event onward the gate's own newest
    run published nothing the ruleset could see: it recorded
    `Required status check "needs-ai-review must be clear" is expected`, `gh pr merge` refused,
    and #99, #107, #103, #111 and #112 landed on the `OrganizationAdmin` bypass
    (`result: bypass`, `required_status_checks: fail`). It failed **closed** — no unreviewed diff
    shipped — but permanently, and it would have stalled ~19 auto-merge pull requests in the fleet
    sweep while the tooling reported success.
  - **Why neither obvious fix works.** Only Actions' *own job* check runs land in their run's
    suite — which is why the pre-#97 job-name gate satisfied the ruleset (#98 is the control).
    Neither PATCHing one check run nor POSTing a fresh one per run can put a check run where the
    ruleset looks.
  - **A commit status has no suite.** Statuses resolve per `(commit, context)` — newest wins,
    whichever run wrote it. It keeps every property #97 was written for: `pending` blocks the
    merge as firmly as a failure, it is true, and it sends no failure mail. It gives up the check
    run's output panel, so the status carries a `target_url` to the run that wrote it and the run
    writes a job summary instead.
  - **The job now asserts that what it wrote is what counts** — it re-reads the newest status for
    the context and fails loud unless that is the status it just wrote, in the state it intended.
    Under the check-run design there was no such assertion, and its absence is why the defect
    survived five merges: the step read itself back with `filter=latest`, which returned the
    stranded run identically on a head that evaluated `pass` and one that did not.
  - **Permissions follow the mechanism.** The gate job takes `statuses: write` +
    `pull-requests: read` and holds no `checks:` grant at all; the source caller and the fleet
    stub grant `statuses: write` + `pull-requests: write`. Also removed: the false
    *"`filter=latest` is GitHub's own model for a required check"* premise, and the
    "PATCH a completed run back to `in_progress`" special case that only existed because of the
    PATCH.
  - **Written down where it will be read:** [topic 10](docs/sop/10-ai-review.md) gains *How the
    required context resolves — the newest status wins* and *A merge refusal is a signal to fix
    the gate, never to route around it*, with the five bypassed merges and their rule-suite ids
    recorded as history; topic 09, the release runbook, `sop-audit.sh`,
    `bootstrap-org-rulesets.sh`, `github-gitflow` and `codex-review-response` follow.
- **The audit's `Reviewer` column read GitHub's legacy `permission` field, so `triage` came back
  as `read` and every repository flagged** (#120, a same-day defect in #116). The collaborator
  endpoint returns two permission fields: `permission` only ever answers `admin` / `write` /
  `read` / `none`, which collapses **`triage`** — the exact role this SOP grants the reviewer —
  down to `read`. The accepted set was therefore unmatchable and the column returned
  `access: read` for all 36 repos whatever the real grant was, which #108's weekly audit would
  have reported as fleet-wide drift on its first scheduled run: a false alarm indistinguishable
  from a real one, the failure `sop-audit.sh` is written to avoid. It now reads **`role_name`**,
  the accurate field, with the distinction stated in the code so the obvious-looking field name
  does not get restored by the next reader. A response carrying no `role_name` at all reports
  `?` — *not measured*, which is true — rather than falling back to `permission`, which cannot
  tell `triage` from `read` and would reproduce the bug quietly.

- **`scripts/retrofit-all.sh`'s results-table header ran a command instead of printing
  `CODEOWNERS`** (#101). #100's new column was written with **unescaped** backticks inside a
  double-quoted `echo`, so bash read it as command substitution: every run printed
  `CODEOWNERS: command not found` to stderr and rendered that header cell **empty**, leaving a
  13-column table under a header that named 12. Escaped like every other cell on the line.
- **`scripts/sop-audit.sh`'s empty-repository row was one cell short** (#100, PR102-003). Adding
  the Templates column left the `(empty repo)` special case emitting 11 cells against a 12-cell
  header, so on an org containing an empty non-archived repo every value after `CODEOWNERS`
  rendered under the wrong heading and the `Invariant` cell vanished.
- **`scripts/retrofit-repo.sh` no longer reports CRLF-only false-positive diffs** (#96). Under the
  git default `core.autocrlf=true` on Windows both halves of the script lied: `.github/CODEOWNERS`,
  `.github/PULL_REQUEST_TEMPLATE.md` and the two bootstrap `*.md.template` files fall under
  `* text=auto` and were CRLF in the source working tree, so `cp` shipped CRLF into every target;
  and `gh repo clone` inherited the ambient setting, so the throwaway clone checked *out* CRLF and
  step 8's `git status` reported content-identical YAML as modified. A sweep from such a checkout
  opened one risk-tiered PR per repo whose entire diff was a carriage return. The script now
  (a) pins `core.autocrlf=false`, `core.eol=lf` and `core.longpaths=true` for its own git calls —
  and `gh repo clone`'s — through per-process `GIT_CONFIG_COUNT` / `GIT_CONFIG_KEY_n` /
  `GIT_CONFIG_VALUE_n`, writing no config file and preserving any entries the caller already set;
  (b) normalizes every source file to LF once into `$TMP/src-lf` and copies from there, so a CRLF
  checkout cannot inject CRLF into a target; and (c) passes the same three values to
  `git clone -c` so they are written into the throwaway clone's own `.git/config` before its
  initial checkout, then verifies them back with `--local` and `GIT_CONFIG_COUNT=0` — a plain
  `git config --get` would be tautological, since it merges the very entries the script exported,
  and a `gh` wrapper that scrubbed the environment would sail through the guard with a CRLF
  checkout underneath it. A failure dies with the fix named. It deliberately does **not** refuse to run under
  `core.autocrlf=true` — that would reject the only machine the sweep is run from, to guard against
  a setting the script has already neutralized for itself, and `docs/sop/10-ai-review.md` requires
  the byte-identity proof to compare **normalized** bytes regardless. Measured on AKASHA from a
  deliberately CRLF-checked-out scratchpad clone: the old script reported `.github/CODEOWNERS`,
  `.github/PULL_REQUEST_TEMPLATE.md` and `.github/workflows/ai-review-gate.yml` as modified on
  `wp-codex-init`; the fixed script reports only `ai-review-gate.yml`, a genuine content difference
  (a comment updated in v1.3.0) carrying no carriage return. This unblocks #80: a script whose own
  copies arrive CRLF-corrupted can never prove byte-identity.
- **The AI-review gate blocks with a pending check, not a failing run** (#97). Both copies of
  `ai-review-gate.yml` (`.github/workflows/` and the `assets/workflows/` template, still
  byte-identical) drop the `exit 1` job whose *name* was the required context. In its place an
  **unconditional** job `publish-gate-status` publishes the check run `needs-ai-review must be
  clear` through the Checks API against `github.event.pull_request.head.sha`: `status:
  in_progress` with **no conclusion** while the label is on, `completed` / `success` once it is
  off. The job itself always concludes `success`. A pending required check disables the merge
  button exactly as well as a failing one and sends no failure notification — the old design
  reported a `failure` conclusion to describe a healthy, expected state, and across the fleet
  produced roughly **201 "PR run failed: AI review gate" email threads in 14 days** (measured
  2026-09-01), burying the genuine CI failures the same mailbox carries.
  - `conclusion: neutral` is **never** used: GitHub counts `neutral` as *passing* for a required
    check, so a neutral gate would look correct and be open everywhere at once.
  - The job is renamed so the job's own check run and the published one never compete for the
    context name; the **check-run name is unchanged and stays load-bearing** in both rulesets,
    `scripts/bootstrap-org-rulesets.sh`, `scripts/sop-audit.sh` (`AI_GATE_CONTEXT`) and topic 09.
  - The job carries no `if:` — a `skipped` job publishes nothing — so the label branch lives
    inside the step; `permissions:` moves from `{}` to `checks: write` + `pull-requests: read`;
    the trigger list `[opened, reopened, synchronize, labeled, unlabeled]` is unchanged.
  - **Last-event safety, and it takes both halves** (PR99-001). GitHub runs workflow runs
    concurrently with no ordering guarantee, and `opened` and `labeled` arrive seconds apart on
    every review request — so two runs racing on one check run could land the *older* event's
    verdict last. That failure is not symmetric: the losing order publishes `success` while
    `needs-ai-review` is still on the PR, opening a required gate on a risk-tiered change before
    the review ran. A per-PR `concurrency` group (`cancel-in-progress: false` — cancelling a run
    mid-write is the torn state being designed out) serializes the runs, **and** the step reads
    the PR's current labels at mutation time instead of trusting the event payload's snapshot.
    Serializing alone would still let a queued run write a stale verdict; reading live alone would
    still leave a read-then-write window.
  - Writes are **idempotent** (look up the existing check run by name and `external_id`, then
    `PATCH`), and the step **reads the state back** and fails loudly if what landed is not what it
    intended — so a silent regression cannot pass for a working gate.
  - The **fork-PR gap** is documented in the workflow header and in topic 10: a fork PR gets a
    read-only token, the check cannot be published, the context is *expected and never reported*,
    and the merge is blocked — fail-closed and correct.

### Changed
- **The SOP stops describing the gate as failing or red** (#97).
  [`docs/sop/10-ai-review.md`](docs/sop/10-ai-review.md) gains the pending-check statement, the
  `neutral` prohibition, the job-vs-check naming rule and the fork-PR gap;
  [`docs/sop/09-roles-and-permissions.md`](docs/sop/09-roles-and-permissions.md) records that the
  required context is the **check-run name** the workflow publishes (not a job name) and that the
  ruleset rule asserts the **context only, never a conclusion**;
  [`docs/sop/runbooks/release.md`](docs/sop/runbooks/release.md) says *never merge while that
  check is pending* and warns that a green run list is not evidence the gate is open;
  `.claude/skills/github-gitflow/SKILL.md` tells agents to read the check, not the run list.
  `scripts/sop-audit.sh` and `scripts/bootstrap-org-rulesets.sh` state in-file that they assert
  the context and **no conclusion**, and that presence-only auditing is deliberate — an audit that
  read conclusions would report every correctly-blocked PR as a failure.

## [1.3.0] - 2026-09-03

Round report: [`docs/sop/reports/v1.3.0-report.md`](docs/sop/reports/v1.3.0-report.md).

### Added
- **Machine setup gains the Codex leg** (#85). `docs/sop/machine-setup/00-preflight.md` adds
  the Codex prerequisites (CLI installed and signed in; `wp-codex-init` + `wp-codex-sop`
  cloned beside the other two repos; the **default** browser — not just any window — signed in
  to Notion as `main@`, since Codex's OAuth flow has no `--no-browser` escape hatch; the AI
  Reviewer's PAT installed one-per-box via `Install-ReviewerToken.ps1`) and a parallel identity
  check (`GH_CONFIG_DIR=~/.codex/gh-reviewer gh api user --jq .login` → `main-wolfpack`,
  alongside the existing `ryan-wolfpack` line). New `prompt-4-codex.md` — a **pointer**, not a
  copy: it hands the reader to `wp-codex-init`'s own quick start and `Verify-CodexSetup.ps1`
  rather than restating their steps here. `README.md`'s order of operations runs `0 → 1 → 2 →
  3 → 4` and its portability table gains four `~/.codex/` rows (`AGENTS.md`, the skill
  junctions, the never-copied `auth.json` / `secrets/*.age`, and the never-copied
  per-box reviewer PAT). `docs/sop/README.md`'s runbook index line updated to match.
- **`sop-fanout` (`bfdadc`)** — the fan-out marker, created by `scripts/bootstrap-labels.sh` and
  listed in topic 03's AI-review label table and its create-if-missing summary (#80). It and
  `needs-ai-review` never appear on the same PR. It is **not** rolled out fleet-wide by this
  change: adding one label to existing repos is create-if-missing, per repo, because running the
  bootstrap script across the fleet would `--force`-restyle every SOP label those repos carry.
- **Skills smoke test — run 3, the AI-review stage run for real** (#81). `docs/sop/skills-smoke-test.md`
  gains run 3: the first review by the merged verdict-rendering skill, performed by the AI Reviewer
  under its own account on PR #79. A check table keyed to each step of `runbooks/ai-review.md`
  Variant A — request, run folder, the submitted review, the verdict, dispositions, re-request and
  scoped re-review, label removal, merge, `fixed-on-develop` — every row re-measured against the
  live PR (reviews `5097485108` `CHANGES_REQUESTED` → `5097514816` `APPROVED`, both by
  `main-wolfpack`; `labeled` by `ryan-wolfpack`, `unlabeled` by `main-wolfpack`), plus the cold
  recitation verbatim and a **"what the contract got wrong"** list of six items. Cites
  `wp-codex-init` #34 and this repo's #73 as the dress rehearsals under the interim identity, and
  `wp-codex-init` #36 / `wp-codex-sop` #16 as the canaries that proved the account but not yet the
  verdict.

### Changed
- **A scoped re-review runs in the *same* run folder and appends `codex-verdicts.json`** (#91).
  Three documents here said a re-review opens a **new** run folder — `runbooks/ai-review.md` §5 (a)
  (`NEW_RUN=…`, reading the prior findings as a sibling `../<run-id>/findings.json`),
  `codex-review-response/SKILL.md` §4 (`…-rr`), and topic 10's handoff contract, whose three-file
  list had no place for the verdicts — while the merged Codex-side contract said the **same**
  folder: `wp-codex-sop`'s `schemas/codex-verdicts.schema.json` (`wolfpackdata/wp-codex-sop-public#10`)
  defines the file as written "into the SAME run folder as the review it verifies — no new run id,
  no second `findings.json`", and `skills/wp-independent-review/SKILL.md`
  (`wolfpackdata/wp-codex-sop-public#11`) carried the matching constraint plus a note deferring to this
  SOP and taking the **expensive** path (`re_review_verdicts[]` in a second `findings.json`) for as
  long as §5a said otherwise. This SOP now says same folder, and the deferral resolves by
  reference. The reason is validation, not tidiness: `Test-ReviewArtifacts.ps1` cross-checks only
  what sits in **one** folder, so a second run id splits the findings, the dispositions, and the
  verdicts that answer them across two evidence packs and puts the last of them beyond checking.
  §5 (a) drops `NEW_RUN` and `mkdir` and runs `-C "$RUN"`; the invocation line is **byte-identical**
  in the runbook and in `codex-review-response/SKILL.md` §4, with the runbook named as the rule if
  they ever drift. `codex-verdicts.json` joins the run-folder listing in the runbook, topic 10's
  handoff-contract table and listing, and topic 08's indefinitely-retained artifacts; topic 10's
  "names the files … and fixes where they live" clause now says *all of them, in the one run
  folder*. The **one-round cap** — a disposition still in dispute goes to the **Admin**, never to
  another model cycle — is written into §5 (a) and `github-gitflow/SKILL.md`, which already stated
  the scope of a re-review and now states its folder. Ruled as **D-219 → option A** in the
  post-migration completion runbook.
- **A byte-identical fan-out PR inherits the source review — and the "the retrofit script never
  merges" rule is narrowed to match** (#80). Topic 10 gains one **named** exception under *What
  blocks a merge*: a PR whose changed set is byte-identical to a template set already reviewed and
  merged in `wp-github-sop` **inherits** that review instead of opening its own. It is not a
  waiver — the review happened, at the source, on those exact bytes. The measured cause is on the
  record: the v1.1.0 retrofit opened roughly **35 risk-tiered PRs carrying one identical diff**
  and the queue never cleared, and the 2026-09-02 `CODEOWNERS` sweep merged **34 PRs
  byte-identical to the source reviewed in #73** under **34 separate written Admin overrides**,
  because the carve-out did not exist. The section fixes the evidence a claiming PR must carry
  (the source PR via `--source-pr`, the template path(s), and an LF/CRLF-safe **normalized-bytes**
  proof — line endings normalized, nothing else), the marker (**`sop-fanout`**, `bfdadc`, and
  **neither `needs-ai-review` nor a review request**, so one sweep cannot send 35 requests to one
  account), what **voids** it (any hand edit, any conflict resolution, any path outside the
  enumerated template set, or a source PR that was never reviewed), that it is **never** a
  "small diff" or "trusted author" escape, and the two merge cases — auto-merge (squash) into
  `develop` once the gate is green, versus `main`-only repos **listed and never merged by any
  script**, merged by the **Admin** with a provenance comment in the timeline and `sop-main` never
  loosened. In the same change, **#45's "the retrofit script never merges — not by default, not
  behind a flag" is deliberately narrowed**: the script may enable GitHub auto-merge on a fan-out
  PR into `develop` **only** when byte-identity is proven and `--source-pr` names the reviewed
  source; it lists `main`-only PRs and merges none; anything not proven identical still takes the
  full stage. **#45's original finding stands** — self-certifying a *risk tier* remains a bug and
  the tier stays computed from the changed-path set; the narrowing is about a **proven-identical**
  diff, not a **declared-low** one. The rule lands **before** the behaviour: both retrofit scripts
  carry it in their headers and still merge nothing. **Two AI-review findings tightened the rule
  before it merged**: an eligible source is now one whose own stage **review passed** on the
  **exact commit** whose bytes are copied — a source merged over an open P0/P1 under an Admin
  override, or reviewed at one commit and merged with later template bytes at another, is not a
  source, and a **pre-verdict** source (before 2026-09-02, when a review ended in comments) is read
  from its run's `findings.json` instead; and the identity proof is now stated **per kind of
  changed file** — whole-file for a literal copy, whole-file after a **closed** `<owner>` /
  `<repo-name>` substitution list for a deterministic render, inserted-lines-plus-rest-unchanged
  for an appended line — with `retrofit-repo.sh`'s `AGENTS.md` path, which can splice the target
  repo's own prose into the output, called out as **not eligible** until that substitution list is
  closed. Touches topics 02, 03 and 10, the `new-repo-bootstrap` runbook,
  `scripts/bootstrap-labels.sh` (which now creates `sop-fanout`), both retrofit scripts' headers,
  and the `github-gitflow` skill (still ≤ 350 lines).
- **The AI Reviewer is the GitHub account `main-wolfpack`, it submits a verdict, and the
  `needs-ai-review` label is kept** (#78). The SOP asserted in twenty-odd places that there was
  no machine user and that a review posted under the launching human's account — the position
  from 2026-08-31, superseded on 2026-09-02 once the org migration completed and a second seat
  existed. The reviewer now has one account of its own: an org member on the team
  `ai-reviewers` with **triage**, deliberately below every human's permission, so the reviewing
  account **cannot push**. A review is requested with one command of record —
  `gh pr edit <N> -R "$REPO" --add-label needs-ai-review --add-reviewer main-wolfpack`,
  byte-identical in topic 10, `runbooks/ai-review.md` and `github-gitflow` — and the label is
  kept deliberately alongside the request, because the required check, both rulesets,
  `sop-audit.sh`, and every fleet PR list key on it while a review request cannot block a merge.
  The stage now ends in **one submitted PR review** through the pulls/reviews API with
  `event: APPROVE | REQUEST_CHANGES`; `needs-ai-review` comes off **only on `APPROVE`, removed
  by `main-wolfpack` itself** or by the Admin's written override — the implementer never removes
  it, and after `REQUEST_CHANGES` it re-requests the reviewer for the scoped re-review.
  Provenance stays doubled (the account says who posted, `[codex]` and `produced by Codex ·
  run <run-id>` say which agent wrote), independence gains identity as a *second* protection
  rather than trading the sandbox for it, and topic 09 now answers in one place who the reviewer
  is, what it may never do, where its mail goes (a mailbox no agent can read — nothing in the
  loop waits on an email), and why the label stays. Topic 09 also records that
  `main-wolfpack` is the **review profile's** identity only: Codex under any other profile is an
  AI Implementer under the human's own login. Touches topics 03, 09, 10, the `ai-review`,
  `release`, `fix-round`, `new-repo-bootstrap` and `org-migration` runbooks (the last gains an
  *executed 2026-09-02* banner — it is history, not a live procedure),
  `machine-setup/CLAUDE.md.core.md`, the `github-gitflow` (still ≤ 350 lines),
  `codex-review-response`, `create-github-issue` and `new-repo-bootstrap` skills and their
  bootstrap templates, both copies of `ai-review-gate.yml` (kept byte-identical), the retrofit
  and audit scripts, and this repo's own `CLAUDE.md` / `README.md`.

### Fixed
- **`CODEOWNERS` names the Admin's username, never the organization** (#72). On 2026-09-02
  every repo moved into the `wolfpackdata` organization and the Admin's account became
  `ryan-wolfpack`, so the canonical `* @wolfpackdata` line named an org — which GitHub reports
  as an unknown owner — and the `main` gate had no valid code owner. The canonical
  `.github/CODEOWNERS` now reads `* @ryan-wolfpack`; the `new-repo-bootstrap` skill's
  `CODEOWNERS.template` carries an `<admin>` placeholder documented as the Admin's username
  (`ryan-wolfpack` for Wolfpack repos; any other repo that keeps `CODEOWNERS` gets it from the
  Requester or drops the file — never from the org — and the pre-commit grep now catches a
  leftover `<admin>`; review finding PR73-001);
  topic 09, the new-repo bootstrap runbook, `machine-setup/CLAUDE.md.core.md`, and the
  machine-setup preflight name `ryan-wolfpack` as the Admin, and topic 09's protection-state
  measurement records the org-owned, Team-plan state. Reviewer-identity wording is untouched
  (it belongs to the `main-wolfpack` amendment).

## [1.2.1] - 2026-09-01

Release-blocking follow-up to v1.2.0: the four accepted findings of the v1.2.0 release
review, shipped on their own per the one-off rule (a change that must release on its own
bumps at its own level). Review record: `docs/reviews/v1.2.0-ai-review.md`.

### Fixed
- **The v1.2.0 release review's four accepted findings** (#69, run
  `v1.2.0-20260901-1912-release-review` on release PR #68; record:
  `docs/reviews/v1.2.0-ai-review.md`):
  - The AI-review gate check is now part of **both** rulesets' JSON of record —
    `sop-main` included — with `bootstrap-org-rulesets.sh` emitting it for both and
    `sop-audit.sh` validating it per ruleset (`nogate:<name>`); topic 10 and the release
    runbook document that the Admin's release bypass covers the approval requirement only,
    never a red gate check (PR68-001).
  - Topic 01 and the `github-gitflow` skill name the new-repo bootstrap's pre-ruleset
    scaffold push as the one audited carve-out from "no direct commits", resolving the
    contradiction with the bootstrap runbook (PR68-002).
  - The org-migration reviewer-PAT command is valid Bash, file-backed
    (`--insecure-storage`), and verifies the new token before the old one is revoked
    (PR68-003).
  - Machine-user residue removed from the org-migration checklist and topic 09's role note:
    same login by design, distinct tokens (PR68-004).

### Added
- **`docs/reviews/v1.2.0-ai-review.md`** — the first sanitized release-level review record
  under `docs/reviews/`, per topic 08 (#69).

## [1.2.0] - 2026-08-31

### Added
- **Round report for the 2026-08-31 close-out round** (`docs/sop/reports/v1.2.0-report.md`):
  the deep record of the twelve-issue round — per-issue and per-PR tables, AI-review findings
  and dispositions, fleet audit results, decision log, and the proposed `v1.2.0` bump.
- **`develop` is the GitHub default branch, and sessions start from `origin/develop`** (#53).
  Claude Code on web and mobile cuts each session's working branch from the repo's **GitHub
  default**, so a repo left defaulting to `main` starts every one of those sessions behind the
  trunk with nothing to say so — which is what happened on `wp-bql`, 2026-07-24. Two halves,
  because the default alone only fixes repos created after it:
  - **Topic 01 states the rule** — under Release-train the GitHub default is `develop`, set at
    creation with `gh repo edit "$REPO" --default-branch develop`, and **why**. Lightweight repos
    correctly keep `main` as the default, since there `main` *is* the integration branch.
  - **Topic 01 gains a session-start rule** — before the first commit on a new working branch,
    confirm the base is the up-to-date remote **integration branch**, which follows the profile:
    `origin/develop` under Release-train, `origin/main` under Lightweight, which has no `develop`
    to rebase onto. `git switch develop && git pull` before cutting, or `git fetch origin && git
    rebase origin/develop` on a branch that was cut for you — then `git push --force-with-lease`
    if that branch was already pushed, since the rebase makes its next push non-fast-forward
    (scoped to your own just-cut branch, never a shared or permanent one). A stale base is
    invisible while you work and surfaces only at the merge. The `github-gitflow` skill's PR
    snippet mirrors all of it.
  - **The bootstrap runbook says why** it sets the default in step 2, and its checklist names the
    command rather than just the end state. The command and the checklist item already existed
    since the runbook was written; what was missing was the reason, which is what makes the step
    survive a rewrite.
  - **`sop-audit.sh` already reports each repo's default branch** (its `Default branch` column,
    since v1.1.0), so a repo left on `main` is visible fleet-wide rather than silent. Flagging a
    `main`-default repo that *has* a `develop` branch is deliberately left out here to avoid
    colliding with PR #61 (the #46 fix), which rewrites that script and is in review.
- **The `fixed-on-develop` invariant is enforced instead of remembered** (#51). Topic 03
  promised that every issue whose fix merged to `develop` is either labeled or closed, but
  nothing made it so: the instruction was passive-voice with no actor, the PR template's
  reminder was a *pre*-merge checklist item that could never fire *after* the merge, and the
  step existed only inside an agent's skill. On 2026-08-31 that broke in the open — PRs #37,
  #41, and #42 merged and none of #36, #38, #39, or #40 was labeled, coverage splitting exactly
  along who ran the merge. The `Refs #N` lines were correct; nothing consumed them.
  - `assets/workflows/fixed-on-develop.yml` (installed here, and fleet-wide by
    `retrofit-repo.sh`) parses `Refs #N` from a merged PR's body and applies the label, creating
    it at topic 03's color and description when the repo lacks it. Idempotent; least-privilege
    `issues: write`; **never closes anything** and never fires on `main` — closing stays
    release-gated and Admin-driven.
  - **`Refs #N` only, never a bare `#N`** — the SOP's own history is the argument: PR #41's
    "Related issues" section names PR #37 three times in prose. Closing keywords are not parsed
    at all, since the SOP bans them.
  - **Topic 03 names the actor** — the merging Maintainer — so the rule still has an owner on
    every path the workflow cannot reach (no `Refs` line, `main` as integration branch, fork PR,
    workflow not yet installed). Each of those is listed rather than left implicit.
  - **`sop-audit.sh` gains an Invariant column**: `gap: #N` for a referenced issue still open and
    unlabeled, and `norefs:<count>` for merged PRs carrying no `Refs` line — which the workflow
    is blind to by construction, and which is why the column is not redundant with it. Two API
    calls per repo, unchanged by repo size.
  - `retrofit-repo.sh` now installs every `assets/workflows/*.yml` — the capability #39 left
    undone. That also lands the AI-review gate fleet-wide, which reports but blocks nothing until
    its check is marked required per repo.
  - The PR template's `fixed-on-develop` checklist line is **removed, not moved**: a checklist is
    read before the merge button, so no wording of it could have worked.
- **`scripts/docs-link-check.sh` — internal references are checked, not clicked** (#50). Both
  breaks fixed below had the same shape: the link still *reads* correctly, so nothing catches it
  until a reader clicks and lands nowhere. The script resolves every relative path and every
  heading anchor in all tracked `*.md` files, from the linking file's own directory, using
  GitHub's slug algorithm — read-only, no network, no `gh`. Clean means silent and exit 0; a
  break prints `file:line: target — reason` and exits 1.
  - **Anchors are the half a human cannot check by eye**, which is why the release runbook's
    rename went unnoticed. `--anchors <file>` prints the slugs GitHub would generate, so the
    link author reads the new anchor off the file instead of guessing — the guess is what
    produced this issue.
  - It knows the difference between a link and an *example* of one: fenced code blocks and
    inline code spans are skipped, so the SOP's own sample commands are never flagged.
    Delimiters match by **length**, per CommonMark — an N-backtick span closes only on a run of
    exactly N, and a fence only on a run of the same character at least as long as its opener —
    so ``a ` b`` is not torn in half and a ``` line inside a ```` block does not end it early.
  - Duplicate headings take GitHub's collision suffixes, and every emitted anchor is
    **reserved**, not merely counted per source heading: `Duplicate`, `Duplicate`, `Duplicate-1`
    yield `duplicate`, `duplicate-1`, `duplicate-1-1`. Counting alone would emit `duplicate-1`
    twice and then reject the third heading's real anchor.
  - `--self-test` carries the regression cases for both of the above. They live in the script
    rather than as fixture files because a tracked `*.md` full of deliberately broken links
    would be swept by the whole-repo run and fail it.
  - It resolves against `git ls-files`, not the filesystem, so a **case-only mismatch fails here
    rather than on github.com** — this repo is authored on a case-insensitive Windows checkout,
    where a plain existence test would answer yes and GitHub would then 404.
  - Its limitations are written into the header rather than left to be discovered: non-ASCII
    characters are dropped rather than lowercased, links split across lines are not seen, and
    reference-style links are out of scope.
  - Documented in `docs/sop/07-sop-cross-links.md`, whose subject is already link validity: run
    it before merging any PR that renames a heading or moves a file. It is deliberately not
    wired into `sop-audit.sh`, which is a *network* audit of every repo — this one is local and
    scoped to the working tree, and the two answer different questions.
- **The AI-review gate is installed and its ruleset half is executable — starting with this
  repo** (#52). #39 wrote the workflow template and put the required check into topic 09's
  `sop-develop` JSON, and then nothing ran it: no repo carried
  `.github/workflows/ai-review-gate.yml`, and `scripts/bootstrap-org-rulesets.sh` — the
  *executable copy* of that JSON, by its own header — still emitted the old three-rule payload.
  An Admin who ran it got a `sop-develop` ruleset that gated nothing, which is the failure mode
  the header's "the topic wins and this script is the bug" clause exists to catch.
  - `.github/workflows/ai-review-gate.yml` is a byte-identical copy of
    `assets/workflows/ai-review-gate.yml` — this repo is the first to run its own gate.
  - The script's `sop-develop` payload now carries `required_status_checks`, context
    `needs-ai-review must be clear`, `strict_required_status_checks_policy: false` — byte-for-byte
    the topic 09 JSON in org mode, and the same rules array in per-repo mode. **`sop-main` is
    unchanged**: topic 10 gates `develop` merges, and a release is gated by the Admin's Code Owner
    approval instead.
  - Topic 10 now states the **rollout path**: the template, the per-repo copy into
    `.github/workflows/`, the fleet copy riding the retrofit tooling once `retrofit-repo.sh` learns
    to install workflow templates alongside the labeling workflow in #51, and the **Admin** running
    `scripts/bootstrap-org-rulesets.sh --repo <owner/repo>` for the ruleset half — with topic 09's
    ordering warning kept in view: **install the workflow before requiring the check**, or every
    merge blocks on a check that is expected and never reported.
  - Editing the live ruleset stays with the Admin and is not this change; what changed is that the
    step is now one exact command instead of a hand-built payload.
- **The AI-review merge block is enforceable — a required status check** (#39). Topic 10 said
  plainly that an open P0/P1 blocked a merge *"by convention, not by machine"*, and
  `needs-ai-review` meant *pending* while stopping nothing. The deferred plan was model hooks;
  **hooks are the wrong layer** — one runs on the developer's machine, binds one model at a
  time, and is trusted by the process it is meant to constrain, so it can advise an agent and
  cannot gate a merge button. `assets/workflows/ai-review-gate.yml` fails while the label is on
  the PR and passes when it is not; the `sop-develop` ruleset JSON gains the required check, and
  `sop-audit.sh` gains a column so the rollout is measured rather than remembered.
  - It gates on the **label, not the findings** — nothing reads `findings.json`, which lives in
    a git-ignored run folder — and the docs say so rather than overstating it.
  - `labeled`/`unlabeled` triggers are load-bearing: without them, removing the label leaves a
    stale red check and the only way to open the gate is an empty commit.
  - The audit column reports **installed, not enforced**: the check must also be marked required
    per repo, which a read-only audit cannot see.
  - Proven end to end in `wolfpackdata/wp-codex-init-public` (#25, PR #27): green → red on label →
    green on unlabel, with no push between.
- **`codex-review-response` — the implementer's half of the review loop is now a skill** (#40).
  Codex had `wp-independent-review`; Claude had nothing, so `claude-review-response.json` was
  written freehand each time and the surrounding steps lived only in topic 10 prose a session had
  to remember to go and read. It showed: of seven historical runs, two have no response file at
  all and every one that does uses `note` where the contract says `reason`.
  - The skill names the failure mode that is specific to this half: **the responder is the model
    being critiqued**, so its incentives run toward agreeing. Both directions look like diligence
    — accepting a finding that does not hold, and rejecting one because reproducing it is
    inconvenient — and both have the same test, which is to *run the failure scenario*.
  - `findings.json` and `claude-summary.md` are **read-only for the implementer**, stated as a
    rule: one writer per file is the only thing stopping the critiqued model from quietly
    softening the critique.
  - Re-review is **scoped to the P0/P1 findings against the new head sha**, never a fresh full
    review — a reviewer with a fresh mandate finds fresh things, which is how a round that should
    have closed grows a second one.
  - Removing `needs-ai-review` is framed as the deliberate assertion that the stage is closed,
    now that a required status check gates the merge on it.
  - Junctioned like the other three; `machine-setup/` prompts 1 and 3, `CLAUDE.md.core.md`, and
    both READMEs updated from eight skills to nine.

### Changed
- **The AI Reviewer machine user is retired; there is one GitHub account per human, and
  `[codex]` carries the provenance** (#38). `wolfpack-main` was written into this SOP for weeks
  and never created. The Admin dropped it on 2026-08-31 after independent testing: a second
  account buys exactly one property — a distinguishable author on a review comment — and charges
  a second 2FA enrolment, a second seat, a second collaborator grant *per repo*, a second token
  to rotate, and a second entry in every runbook, permanently. It also answers the wrong
  question: an account names the **credential** that posted, while a reader of a PR wants to know
  which **agent wrote**, and where one human account may be driving Claude, Codex, or nobody, the
  credential answers wrongly as often as not.
  - **Every comment, review body, and inline comment the reviewer posts is prefixed `[codex]`**;
    issues keep the reserved `[Codex Review]` title prefix. A *prefix* on GitHub, where a PR
    timeline is scanned down its left edge; Notion keeps its ` [codex]` *suffix*, where a comment
    is read as prose. The marker goes where the reader's eye already is.
  - Topic 10's *"Not yet end-to-end"* subsection — which recorded `gh` being unable to
    authenticate inside the envelope — is replaced by a **settled** statement of how the stage
    works, not a narrowed caveat. `gh` has authenticated inside the envelope since 2026-08-30
    ([`wp-codex-init` #18](https://github.com/wolfpackdata/wp-codex-init-public/pull/18),
    [#21](https://github.com/wolfpackdata/wp-codex-init-public/pull/21)), and there is no longer any
    condition being waited on. **This supersedes PR #37**, which narrowed the same subsection to
    the machine-user gap that no longer exists.
  - `CLAUDE.md`'s standing Admin override for risk-tiered PRs is gone: an override now needs a
    reason specific to that PR. PRs #20, #22, #26 and #30 remain worked examples from the period
    when the reviewer genuinely could not run — **history, not precedent**.
  - The org-migration runbook drops the `ai-reviewers` team, its membership call, and the
    machine-user 2FA warning; its verification now compares the two **tokens** rather than the
    two logins, since one account per human makes the logins identical by design.
  - The three junctioned `.claude/skills/` files carry the new model, because they are what an
    agent actually reads.
  - **Independence is untouched and the docs say why:** it never came from the account. It comes
    from the sandbox — the reviewer did not write the code and cannot write the code — which is
    re-proved on every setup check rather than asserted.
- **`gh` now authenticates inside the review envelope, so the AI-review stage runs — the
  standing Admin override is retired** (#36). The blocker recorded in #25 is fixed upstream
  ([`wp-codex-init` #18](https://github.com/wolfpackdata/wp-codex-init-public/pull/18),
  [#21](https://github.com/wolfpackdata/wp-codex-init-public/pull/21)): the reviewer has its own
  `GH_CONFIG_DIR` at `~/.codex/gh-reviewer` holding a **file-based** token, because the Windows
  credential manager is unreachable from inside the sandbox and a keyring token produced a
  silent `HTTP 401` — a `gh` that started, looked configured, reached `api.github.com`, and
  failed anyway. Topic 10's *"Not yet end-to-end"* subsection is replaced by **"Interim
  identity"**, which records what is now true and what is not: the reviewer **can** read a PR
  and post findings, but the machine user `wolfpack-main` still does not exist, so a review
  posts under the Admin's account and must carry **"produced by Codex · run `<run-id>`"**
  attribution. That is a caveat on what a review *claims*, not a reason to skip one — so
  `CLAUDE.md`'s four-condition justification for a blanket override collapses to that single
  gap, and **a risk-tiered PR in this repo now takes a real review.** PRs #20, #22, #26, and #30
  remain the worked examples from the period when the reviewer genuinely could not run; they are
  **history, not precedent**. The runbook callout and the org-migration runbook's *"exactly the
  open blocker today"* line are corrected to match, and no cross-reference is left pointing at
  the deleted anchor.
- **Every change in this repo now lands through a pull request; the direct-to-`develop`
  override is gone** (#31). `CLAUDE.md` had told sessions to *"commit **and push** doc edits
  **directly to `develop`**"* — which has been **impossible since 2026-08-29**, when
  `sop-develop` was applied per repo: a direct push is rejected with `GH013: Changes must be
  made through a pull request`. The instruction was not merely stale, it was unfollowable, and
  a session obeying it wasted a push and had to reconstruct the work onto a branch — which
  happened while filling the v1.1.0 tag SHA (#28). The override is replaced by the plain rule:
  **branch → PR into `develop` → squash-merge → delete the branch, with no size exception and
  no content exception.** The section quotes the `GH013` rejection so the next session
  recognizes the rule rather than debugging a misconfiguration, and says outright that older
  references to direct-to-`develop` work here are **history, not instruction**. What still
  varies is the **issue**, not the PR: workbench upkeep may skip the issue under the SOP's
  existing trivial-edit carve-out, while `docs/sop/`, `SKILL.md` files, bootstrap `assets/`,
  `scripts/`, and `CLAUDE.md`/`AGENTS.md` keep the full ceremony plus the AI-review stage — so
  the risk-tier table's two rows now differ only in issue and review, and neither ends in a
  direct commit. `AGENTS.md` carries the same rule in one sentence, because Codex reads that
  file and not `CLAUDE.md`, and the two contracts must not disagree. The 2026-08 smoke-test
  record's *"when working direct-to-`develop`, push regularly"* lesson is marked **superseded**
  — its failure mode cannot recur once `develop` is only ever written by a squash-merge —
  without rewriting the historical run record. **`docs/sop/` itself is unchanged:** the SOP
  already required a squash-merge PR into `develop`; this repo was the exception, and the
  exception is what ended.
- **`docs/sop/runbooks/org-migration.md` — six corrections; the runbook predated the v1.1.0
  round** (#29). **§0** now states the measured 2026-08-29 baseline (personal account **Pro**;
  `sop-main` + `sop-develop` active **per repo on all 32**; org **Free**, **0** repos) and says
  outright that **both ruleset names on the personal side are the expected state (b), not
  drift** — previously an Admin running the state check had nothing to compare against and
  would reasonably have read working interim protection as a problem; the section now also
  names which result *would* be drift (the **org** check returning names). **§2** requires
  **2FA on the machine user before the invite**, because an org that mandates 2FA either
  rejects the invite or leaves the account half-joined — and nobody is watching when a machine
  user's invite fails quietly. **§4** grows from two stale things to **three**: a **Codex
  sources** sub-list (`wp-codex-sop/codex-home/AGENTS.md` §4 and §6,
  `wp-codex-init/docs/02-mcp-connections.md`, `Install-CodexMcp.ps1`'s header, the Document Hub
  page *Running Codex alongside Claude Code*), with the ordering that actually matters — **edit
  the repo, merge, then run `Sync-CodexAgents.ps1` on each box**, since it republishes only what
  the repo already says — plus an explicit note that Codex's `config.toml` `[projects]` trust
  entries and the `~/.codex/skills` junctions are **path-based and unaffected**, so they are
  left alone on purpose. **§5** now says where the re-issued PAT goes — `~/.codex/gh-reviewer`
  via `GH_CONFIG_DIR`, never the Admin's `gh` and never the OS credential manager — shows the
  both-ways identity check that proves the reviewer is not acting as a human, and links the
  open `gh`-in-envelope blocker, since a token that lands in the credential manager is exactly
  what is broken today. **§7** explains that per-repo rulesets **travel with the repo**, so both
  layers apply from the transfer until they are removed: expected, safe, and not a duplication
  bug. **§8** adds the **cold-recitation** proof — a fresh Codex session, asked cold, must name
  the org pin — the one check that shows the *agents* migrated rather than just the files. The
  checklist gained the four new gates.
- **`docs/sop/10-ai-review.md` — the AI-review stage is now runnable, and says what the
  quarantine actually is** (#21). §"How to request one" carried a command that could not work:
  `codex -p review` writing `.code-review-runs/<run-id>/` while the `review` profile was
  `sandbox_mode = "read-only"` — under which Codex cannot create the run folder, and a
  stdin-closed run cannot answer the approval prompt a blocked write raises. It now carries the
  **R-0.2 invocation of record**: resolve the repo, capture the head SHA, build a run id that
  carries the reviewed version, **`mkdir -p "$RUN"` first**, then `codex exec -p review -C "$RUN"
  … < /dev/null`. The run folder is created by the *requester* (the reviewer cannot create its
  own cwd), is the reviewer's **working directory and only writable location**, and the prompt
  text inside the quotes is stated to be owned by
  `wp-codex-sop/skills/wp-independent-review` — not by this topic, which fixes only the shape
  around it. §"Independence" drops the self-contradicting *"runs against the target repo under a
  read-only profile; the only thing it writes is its own run folder"* for the **R-0.1** wording:
  the repository above the run folder is readable and unwritable, and a write outside it **fails
  instead of asking** — the load-bearing clause, because a sandbox that *prompts* on a blocked
  write is no boundary at all for a non-interactive run. `repo-copy/` stays legal inside the run
  folder (R-0.3): the quarantine is the folder, not the absence of a copy. §"The handoff
  contract" now states that `.code-review-runs/` is git-ignored **per repo**, that the Admin adds
  the line **one repo at a time** (R-0.4, linking the Notion task), that `retrofit-repo.sh`
  appends it only when already touching a repo, and that `sop-audit.sh`'s new column is how the
  rollout is measured rather than remembered. The three *"no URL for that task exists yet"*
  citations for the Codex project's tasks 6, 8, and 10 are replaced with their Notion URLs.
- **`docs/sop/runbooks/ai-review.md` — steps 2 and 5(a) use the R-0.2 invocation** (#21). Step 2
  creates the run folder before invoking (`mkdir -p "$RUN"` is not optional — `-C` needs it), and
  states that **`codex exec` is the non-interactive form** while interactive `codex -p review` is
  for a human sitting at a prompt and is never scripted. Step 5(a)'s re-review gets its **own**
  run folder on the same pattern, reading the prior run's `findings.json` as a sibling
  (`../<run-id>/`) — a read, which the quarantine permits, not a widening of it. The stale
  "read-only profile" phrase is gone, and the checklist item now names the `mkdir` as part of the
  step it verifies.
- **`.claude/skills/github-gitflow/SKILL.md` — the invocation line matches the SOP** (#21). Same
  R-0.2 shape, same run-folder-first rule, same non-interactive note. The AI-review section was
  reflowed to hold the file at **exactly 350 lines**, its stated cap.
- **`docs/sop/08-code-review-retention.md` — one sentence on why the pack is complete** (#21).
  The run folder is the reviewer's only writable location, so the evidence pack this policy
  governs is, by construction, everything the review produced.
- **`docs/sop/runbooks/new-repo-bootstrap.md` — a new repo's `.gitignore` carries
  `.code-review-runs/`** (#21). Stated in §9 and added to §10's `git add`, so a repo's first
  review has nothing to clean up. No new asset file — one line appended to whatever `.gitignore`
  the repo has.
- **`.claude/skills/new-repo-bootstrap/SKILL.md` — the same rule at step 6** (#21), before the
  bootstrap commit.
- **`scripts/retrofit-repo.sh` — appends the ignore line, and refuses to make a PR out of it**
  (#21). New step 5b adds `.code-review-runs/` to the clone's `.gitignore` when absent (creating
  the file if there is none, and guaranteeing a trailing newline before appending so it can never
  fuse onto the last entry). Step 8 then **undoes it if it is the only change** and reports the
  repo as `SKIP (identical)` — per **R-0.4** the ignore line is never on its own a reason to open
  a PR; it rides along only when the script is already touching the repo. The `RESULT` line
  carries a new `gitignore=<Y|already|deferred>` field, and the generated PR body gains a matching
  acceptance-criteria bullet when the line actually ships.
- **`scripts/sop-audit.sh` — two new columns, so the rollout is measured rather than remembered**
  (#21). **`.gitignore`** (`Y`/`N`) reports whether the default branch ignores
  `.code-review-runs/` — the R-0.4 progress meter across the fleet. **AI-review** is a
  *template-currency* check: `Y` when **both** `CLAUDE.md` and `AGENTS.md` carry the AI-review
  sentence the bootstrap templates ship, else `stale: <files>`. A repo retrofitted before topic 10
  existed has both files present — so the existing `Y`/`N` columns call it clean — while pointing
  its agents at a contract with no review stage in it; presence alone cannot see that. Both agent
  contracts are now fetched **once** and shared between the presence and currency checks rather
  than re-fetched. The legend explains both, and says plainly that the `.gitignore` column is not
  fixed by a sweep. Also fixes a pre-existing off-by-one in `--help`, which truncated the last
  line of the options block.
- `docs/sop/skills-smoke-test.md` — the one forward-looking `codex -p review` reference now names
  the non-interactive `codex exec` form, so a repo-wide grep finds exactly one invocation shape
  (#21).

### Removed
- **The legacy `codex_quarantine/` folder is retired.** It was the workspace for an earlier
  review method run through the ChatGPT desktop app, superseded by the quarantined
  `codex exec -p review` envelope in [AI review](docs/sop/10-ai-review.md). The three review-1
  evidence files it carried (`claude-summary.md`, `findings.json`, `manifest.md`, archived at
  commit `053acc5`) were **tracked**, which contradicted this repo's own retention rule —
  [code-review retention](docs/sop/08-code-review-retention.md) allows the application repo only
  a sanitized summary, never a raw pack. They now live in the git-ignored
  `.code-review-runs/legacy/unreleased-2026-07-10-codex-review/` on the Admin's machine, so the
  evidence stays readable while the repo tracks none of it; `docs/sop/changes-after-review1.md`
  cites the new location and names the archive commit for recovery. Two empty leftovers went
  with the folder: `.agents/`, and a `.git/` whose presence made any `git -C codex_quarantine …`
  resolve silently to the parent repo instead of erroring — a quiet trap for a later session.
  Found by the 2026-08-31 independent review (run `v1.1.0+dev-20260831-1447`, finding
  `codex-tracked-review-pack`).

### Fixed
- **The shared core is OS-neutral, and machine setup provisions a Mac without forking** (#8).
  Provisioning `STEV` (Mac mini, Apple silicon) on 2026-08-04 broke the shared-verbatim model:
  three places **outside** the machine-local block of
  `docs/sop/machine-setup/CLAUDE.md.core.md` were Windows-only — the "Skills are junctions"
  heading, the "**directory junction**" sentence under it, and the timestamp bullet's
  PowerShell `ConvertTimeBySystemTimeZoneId` call. A Mac could only be provisioned by
  rewording shared text, which forked the core and **killed prompt 2's empty-diff proof**: the
  one check that catches paraphrasing could no longer tell correct localization from an
  accidental core edit, and a re-run of prompt 2 would have clobbered the hand-fixed wording.
  - **Inline platform variants, not a platform layer.** The three deltas are small, so the
    core carries **both** variants labeled in place rather than growing a third file between
    the shared core and the machine-local block — no extra assembly step, no second drift
    check. The skills section is now "Skills are **links** into repos", a **directory link** —
    junction on Windows, `ln -s` symlink on macOS — plus a paragraph stating that the
    *mechanism* is per-platform while the pointer-never-a-copy *rule* is not. The timestamp
    bullet carries the PowerShell conversion and `TZ=America/Los_Angeles date` side by side,
    labeled, and says to use this box's own.
  - **The machine-local block gained `Platform`** (OS + shell) and a `<CLOCK-RECHECK-COMMAND>`
    placeholder, so the box states which of the labeled variants is real on it, and the
    re-measure one-liner in the block is that box's own rather than PowerShell everywhere.
  - **Prompt 2 measures and verifies on both platforms** — the step-2 measurement block and
    the step-5 verify commands now come in labeled Windows and macOS forms, the placeholder
    scan covers the two new placeholders, and step 5 states explicitly **why the empty diff is
    valid again**: with the variants inline every box installs byte-identical text outside the
    machine-local block, so a non-empty diff means a real edit, not a Mac. Step 3's peer list
    is box-count-neutral and names all three machines with their platforms.
  - **Prompts 1 and 3, preflight, and the runbook README follow** — the link step and the
    link/copy verification carry macOS blocks alongside the PowerShell ones, portable commands
    lost their misleading `powershell` fences, and the README's junction rationale is now
    per-platform (junctions avoid Windows' admin requirement; `ln -s` is native on macOS) with
    a new section recording that the set is not all one OS and that the fix is inline variants.
    Prompt 3 also re-runs the core-vs-installed diff as a cold-session check.
  - Wording folded in from `wolfpackdata/private-repo`'s `docs/stev-hand-provisioned.md`,
    which recorded the three hunks as installed on `STEV` and named the underlying finding.
- **The installed core carries all six risk tiers and the CI requirement** (#47).
  `docs/sop/machine-setup/CLAUDE.md.core.md` is what every machine's global `~/.claude/CLAUDE.md`
  is regenerated from, and it exists so the rules hold when no skill fires — but its "Review
  split by destination" bullet named only four of topic 02's six risk tiers, silently exempting
  the two that guard the rules themselves.
  - The bullet now carries the tiers verbatim from
    [topic 02](docs/sop/02-commits-and-prs.md): **auth · data migration · security · release
    tooling · CI, rulesets, and repository configuration · the SOP and the skills other agents
    obey**. The two that were missing are exactly the ones a change to this repo trips, so the
    core had been telling every box that editing the SOP was low-risk.
  - It also states topic 02's **CI where there's something to run** rule: a repo with a build or
    test surface carries one inexpensive CI workflow on PRs into `develop` as the reproducible
    gate, and the local suites **complement** it rather than replace it.
  - The stale "repos have no CI" reading is reconciled everywhere it was asserted as rule:
    `docs/sop/README.md` (topic index and the "Who merges?" row),
    `.github/PULL_REQUEST_TEMPLATE.md`, `docs/sop/examples/setmaster3.md` (a repo with backend
    tests, a frontend build, unit tests, and e2e is precisely the repo topic 02 says *should*
    carry CI — the example now states that normatively and records that the workflow does not
    exist yet, rather than asserting a gate the repo does not have),
    `docs/sop/reports/TEMPLATE.md`, `docs/sop/runbooks/fix-round.md`, and
    `docs/sop/runbooks/new-repo-bootstrap.md` — whose protection note now states the post-#52
    contract instead: `sop-main` requires no status check, while `sop-develop` carries the
    required AI-review gate check (`needs-ai-review must be clear`), with the
    workflow-before-ruleset ordering caveat. Whether CI *runs* and whether a check is *required*
    are stated separately there, because conflating them is what made the old line wrong.
  - **The bootstrap runbook now installs the workflows it depends on.** Stating that ordering
    caveat exposed a real gap: step 5 copied the PR template, issue forms, and `CODEOWNERS`, but
    nothing ever copied `assets/workflows/*.yml`, so a fresh bootstrap reached step 10 and
    required a context no workflow could report — every `develop` PR blocked on an expected check.
    Step 5 now copies both fleet workflows (the AI-review gate and the `fixed-on-develop`
    labeler), with the `workflow` token scope the step-9 push needs; step 11 verifies they
    landed; the checklist carries them as part of the verified end state, marked *installed, not
    yet enforced*; and the retrofit table stops implying `retrofit-repo.sh` copies templates
    alone.
- **`sop-audit.sh` certified rulesets from their names alone, and wrote a file while claiming it
  never writes** (#46). Two defects in the one script the SOP relies on to tell it the real state
  rather than the intended one.
  - **The Rulesets column read `map(.name)` and stopped there.** Both names present printed `Y`.
    Enforcement, ref conditions, the `pull_request` rule, allowed merge methods, approval count,
    the code-owner requirement, the bypass actor — none of it was ever looked at, so a `sop-main`
    set to `disabled`, pointed at `refs/heads/master`, or stripped of its `pull_request` rule
    audited exactly like a working one. The list endpoint cannot even show the difference: it
    returns `conditions: null` for every entry, so the per-ruleset detail call is the only way to
    see them. Both rulesets are now fetched in full and checked against the JSON of record in
    [topic 09](docs/sop/09-roles-and-permissions.md#the-two-rulesets), for **three GETs per repo**
    — one list, at most two details.
  - **A ruleset that is present but wrong now reports `misconfigured:<name>`**, never `Y`, with
    the specific deviations printed to stderr as the sweep runs (`approvals=0 (want 1)`,
    `enforcement=disabled`, `merge_methods=[merge;squash;rebase] (want merge)`). Values combine,
    so `partial:sop-develop · misconfigured:sop-develop` is a legible row.
  - **The ref condition and the bypass list are matched exactly, not by containment** — the AI
    review of the fix found both as false greens of their own. A `sop-main` whose
    `ref_name.include` holds `refs/heads/main` *and* `refs/heads/develop` passed a containment
    test while quietly applying the release policy — one approval, code owner, merge-commit only —
    to the integration branch; the include set must now be exactly the one documented ref, and a
    non-empty `exclude` is off-record too, since it carves a hole in the branch the ruleset exists
    to protect. Likewise `bypass_actors` must hold **exactly one** entry equal to one of the two
    documented forms: "every actor is on the allowlist" let a ruleset carrying *both* forms pass,
    which matches neither topic 09 payload and hands a second principal the merge-gate bypass.
  - **An unreadable ruleset detail reports `?:<name>`, not `misconfigured:`.** A failed detail GET
    — transient 5xx, missing permission — says nothing about the ruleset's contents, and calling
    it misconfigured would be the same species of overclaim this column was rewritten to stop
    making. It joins the bare `?` the script already used for an unreadable rulesets endpoint.
  - **`nogate` is its own outcome, distinct from `misconfigured`.** A `sop-develop` with no
    `required_status_checks` rule is not a broken ruleset — topics 09 and 10 both require the
    workflow to be installed *before* the check is required, because requiring it first blocks
    every merge on a check that is expected and never reported. So its absence is an expected
    waypoint in that rollout, reported as `nogate` and still counted as a row to act on. A
    `sop-develop` that requires some *other* check instead is a genuine deviation, and says so.
  - **Topic 09's own `--jq 'map(.name)'` probe carries the same warning now**, since it is where
    the names-are-enough assumption came from. It still tells protection state (a) from (b)/(c);
    it never told you the rulesets were right.
  - **`OUT` defaults to `-`.** The header said "READ-ONLY … never writes" while the script
    dropped `./sop-audit.md` (or `$RETROFIT_WORKDIR/sop-audit.md`) into the caller's working
    directory on every run. The table now goes to stdout and `--out <path>` is the only thing
    that creates a file; the bootstrap and org-migration runbooks pass `--out` where the file was
    the point, and say so where it was not.
  - **`retrofit-all.sh --dry-run` got the same treatment**: "look before you leap — nothing is
    written" is now true on disk as well as on GitHub. A dry run's results table goes to stdout;
    a real run still keeps its file, because that file is the product of the run.
- **`retrofit-repo.sh` self-certified risk-tiered changes as low risk and auto-merged them**
  (#45). It copies `CODEOWNERS`, the `.github/` templates, `AGENTS.md`, and `CLAUDE.md` — the exact
  classes topic 02 and topic 10 call risk-tiered ("CI, rulesets, and repository configuration",
  "the SOP and the skills other agents obey") — while its generated PR body hard-coded
  `## Risk tier` → `low` and `## Review handoff` → `not requested — low risk`, then squash-merged
  the PR by default. Across a fleet sweep that walked every agent contract in every repo past the
  review stage, unattended. #51 had fixed one narrow case (`.github/workflows/`); this generalizes
  it and closes the rest.
  - **The tier is computed from the changed-path set, never asserted.** Step 8b classifies each
    changed file into `ci` (`.github/workflows/**`), `repo-config` (`.github/**`, `CODEOWNERS`),
    or `agent-contract` (`CLAUDE.md`, `AGENTS.md`, `.claude/**`); any class present makes the PR
    risk-tiered. The PR body prints the tier **with the paths that produced it**, and the
    machine-readable `RESULT` line gains `risk=<risk-tiered|low|n-a>`. No string in the script
    states a tier it did not derive from the diff.
  - **A retrofit PR is risk-tiered by construction, and this is now written down.** The only file
    the script writes that lands in no class is the `.code-review-runs/` line in `.gitignore`,
    which never opens a PR on its own (R-0.4) — so there is no retrofit diff that is not
    risk-tiered. The `low` branch is kept and still *computed*, so a future non-contract file
    follows the diff rather than a comment. Topic 10 states the rule and that **nothing about a
    retrofit PR is exempt**; the trivial-edit carve-out covers the missing *issue*, never the
    review stage.
  - **The script no longer merges — at all.** There is no `--merge` opt-in and no call to
    `gh pr merge`: it opens the PR, applies `needs-ai-review`, and stops. Clearing the label and
    merging belong to the review loop, which runs after this process has exited; a script that
    could merge could only ever do it too early. `--no-merge` survives in both scripts as a
    **deprecated no-op that warns**, so saved invocations keep working without pretending to
    decide anything.
  - `retrofit-all.sh` stops passing `--no-merge` through (it would warn once per repo for no
    gain), gains a **Risk** column, and its legend now says plainly that a sweep ending in open
    PRs is the finished state, not a stalled one. The bootstrap runbook's "Retrofitting existing
    repos" table and 4-step block say the same; the step order (retrofit → rulesets → audit) is
    unchanged, with the review-and-merge of step 2's PRs now named as what step 3 waits on.
  - Both scripts' `--help` now extracts the usage block **by pattern rather than by line number**
    — `retrofit-repo.sh`'s `sed -n '32,51p'` had already drifted to start mid-sentence, which is
    what a line-numbered heredoc does the first time anything is inserted above it.
- **Two internal references no longer resolved** (#50). Both were dead links that still read
  correctly, which is why they survived review:
  - `github-gitflow`'s `SKILL.md` pointed at the PR template as `../../.github/…`, which from
    `.claude/skills/github-gitflow/` resolves to `.claude/.github/…` — one `../` short. Now
    `../../../.github/PULL_REQUEST_TEMPLATE.md`, matching what `codex-review-response` already
    uses from the same depth.
  - The bootstrap runbook's link into the release runbook still carried the pre-rename anchor
    `#4-merge-with-a-merge-commit-after-the-external-review-and-the-admins-approval`; the
    heading became *"…after the AI review passed and the Admin approved"* when the external
    reviewer was renamed, and the fragment was never updated. GitHub silently drops an
    unmatched fragment and lands the reader at the top of the page, so the link looked fine.
  - The `### Added` entry above is the durable half of this fix: **a rename is the mechanism,
    so the guard is a checker, not more care.**
- **The new-repo bootstrap runbook rejected its own scaffold push and staged a `.gitignore` it
  never created** (#44). Followed top to bottom in protection state (b), the runbook installed
  `sop-develop` at step 4 — PR required — and then, at step 10, pushed the scaffold straight to
  `develop`: `GH013: Changes must be made through a pull request`. It made its own next step
  illegal. The fix is **ordering**, the same rule the runbook's own "Retrofitting existing
  repos" section already stated and `retrofit-repo.sh` already followed: the scaffold lands
  first, the rulesets go on after. Protection is now step 10 (its content unchanged, only its
  position), the scaffold commit-and-push is step 9, and verification is step 11.
  - The **bootstrap exception is stated where the push happens**, not left to be inferred: the
    direct push is legal for exactly one reason — no ruleset is in force yet — and it is the
    last direct push the repo ever gets. A header note states the ordering once for the whole
    runbook, and says what to do instead in a repo that already carries `sop-develop`.
  - Step 8 gains an **idempotent block that creates or appends `.code-review-runs/` to
    `.gitignore`**, mirroring `retrofit-repo.sh` step 5b. The prose asserted the line existed
    while supplying no command that wrote it, so step 10's `git add … .gitignore` died on a
    missing pathspec in a fresh repo. `.gitattributes` is likewise guarded (`[ -f ]`) since
    step 8 says to skip it in a repo with no scripts.
  - Both example commits carry an area scope — `chore(setup): initial commit` and
    `chore(setup): bootstrap repo to the Wolfpack GitHub SOP` — as topic 02 requires of every
    commit, examples included.
  - Checklist reordered to the new sequence; the `new-repo-bootstrap` skill picks up the same
    `.gitignore` block and the scaffold-before-rulesets ordering, so skill and runbook agree;
    step-number references in the runbook and `07-sop-cross-links.md` follow the renumbering.
- **Topic 01 authorized a direct-to-`main` commit that `sop-main` rejects** (#48). The
  trivial-edits carve-out let a typo/formatting change skip the issue *"(still via a PR under
  Release-train; direct under Lightweight)"* — but the v1.1.0 round applied `sop-main` to all
  32 repos, the 17 `main`-only Lightweight ones included, and it requires a pull request. An
  agent following the SOP on such a repo would commit locally and then be rejected with
  `GH013`. The carve-out now reads the same under both profiles: **a trivial edit skips the
  *issue*, never the *PR*.** Swept with it: the profiles table's Lightweight ceremony cell
  (*"PRs for non-trivial changes"* → **every change lands via a PR**), the universal-core
  clause (*"understandable PRs for non-trivial change"* → for **every** change), and the
  carve-out audit line, whose *"(or, under a profile that permits a direct commit, the
  commit)"* parenthetical — reworded only days earlier by #35 — is vacuous once no profile
  permits one, so **the PR is the record**, full stop. Topic 01 gains a note naming the real
  mechanism, per the issue's fourth criterion: the enforcement is `sop-main`/`sop-develop`
  with a `pull_request`-only Admin bypass, and a repo that genuinely wants direct commits
  must name the ruleset or exemption rather than assume none is applied. The mirrored
  sentences in `.claude/skills/github-gitflow/SKILL.md` get identical treatment, holding the
  file at its 350-line cap.
- **The release runbook's batch issue-close command was not valid `gh` syntax** (#49). Topic 6 of
  `docs/sop/runbooks/release.md` told the operator to close the shipped issues *"one-at-a-time or
  as a confirmed batch"* and then supplied `gh issue close <N> <N> -R "$REPO"` — but `gh issue
  close` accepts exactly one `{<number> | <url>}` per invocation, so the batch form exits with an
  argument error at the very last step of a release, after `main` has already moved. The block now
  shows the valid single-issue form and, for a batch, that same command in a `for` loop over an
  explicit array of the approved numbers. The array is explicit **by design** — a loop fed from a
  query could widen the set between the Admin's approval and the close, which is the failure the
  scoping paragraph directly above it exists to prevent. The surrounding instruction to present
  the scoped set and close only what the Admin approves is unchanged.
- **Topic 01 still taught the *doc-workbench* variant this repo no longer runs** (#35). The
  profile-selection bullet illustrated "pick a profile in your `CLAUDE.md`" with the one thing
  that had stopped being true: *"its own doc edits commit **directly to `develop`**, no
  branch/PR."* That override was removed on 2026-08-30 (#31) and the `sop-develop` ruleset has
  rejected the push since 2026-08-29, so the SOP's own branch-model topic was instructing agents
  to do something the server refuses — in the one repo where a wrong rule propagates to every
  other. The bullet now names what is actually true: this repo takes the default Release-train
  profile, every change through a PR, no size and no content exception. The same residue in the
  carve-out audit line — *"the PR (or, for a doc-workbench repo, the commit) is the record"* —
  and its copy in the `github-gitflow` skill are re-phrased profile-neutrally, so the audit
  point survives without naming a variant that no longer exists. Historical mentions are left
  standing as history: the smoke-test record, `changes-after-review1.md` (already annotated
  "no longer true as of 2026-08-30"), and the changelog entries below.
- **`docs/sop/machine-setup/CLAUDE.md.core.md` — five Notion-SOP rules folded back from the
  live global** (#33). The global `~/.claude/CLAUDE.md` on `AKASHA` had moved ahead of the core
  between 2026-08-10 and 2026-08-28 — rule **A7** (the universal Main-authorship comment; the
  Comments lead goes "two ways" → "three ways"), the **task → project status cascade**, the
  **"Wolfpack AI Tech Stack"** catalog reference, the **EM task-weight** paragraph, and the
  **Project required-vs-optional updates** (`Priority` optional with its three options, the
  extended `Status` set, In-progress-at-creation for a stated repo with content, dropped =
  trashed) plus the substance-first **"End of work"** wording — so re-running machine-setup
  prompt 2 would have silently rolled all five back. Caught by prompt 2's own pre-overwrite
  diff on 2026-08-30; the parity check (both files stripped of their MACHINE-LOCAL block) now
  shows only the intended v1.1.0-round deltas. This is the runbook's lockstep contract applied
  in the direction it forgot to name: a global edited past its core is drift just as surely as
  a core edited past its global.
- **Topic 10 presented the AI-review stage as runnable end to end; it is not** (#25). The
  envelope proof ([`wp-codex-init` #16](https://github.com/wolfpackdata/wp-codex-init-public/pull/16),
  2026-08-30) established the sandbox half — run folder writable, repository above readable and
  unwritable, a write outside it a hard failure rather than a prompt — but also established that
  **`gh` cannot authenticate inside that envelope**, so a run can write its run folder yet cannot
  read the PR or post findings. Two stacked causes: `gh` writes its config directory at startup
  and so dies before making a request (fixed by `--add-dir`, **verified not to weaken the
  quarantine** — the same run's write above the folder was still refused), and beneath that the
  token lives in the Windows credential manager, which the sandbox cannot read, with no
  `hosts.yml` fallback. The network path itself is proven — the request reaches `api.github.com`
  and returns `HTTP 401` — making this a credential-plumbing problem, not a sandbox or firewall
  one. A new **"Not yet end-to-end"** subsection in `docs/sop/10-ai-review.md` states all of that
  where a reader about to request a review will hit it, says what it means for merging today (the
  existing written-Admin-override escape hatch, explicitly neither new nor permanent), and names
  what unblocks it — a dedicated `GH_CONFIG_DIR` at `~/.codex/gh-reviewer` holding a file-based
  reviewer token, tracked Urgent on its own Notion task. `docs/sop/runbooks/ai-review.md` step 3
  carries a pointer, so the runbook no longer hands the reader a `gh` command that will 401 with
  no explanation. **The note is scoped to delete cleanly** when the fix lands, and the R-0.2
  invocation is untouched — still byte-identical across all three carriers.
- **The R-0.2 review prompt told the reviewer the wrong depth** (#23). It said *"The repository
  root is the parent of your working directory"*, but with `RUN=".code-review-runs/<run-id>"`
  and `-C "$RUN"` the cwd is **two** levels below the root — the *parent* is
  `.code-review-runs/`, a folder holding nothing but other run folders. A reviewer that
  believed its instructions would read the wrong tree, find no source, and report on nothing.
  Now reads *"two levels above your working directory (`../..`)"*, which is the depth Prompt A's
  own envelope test asserts against. Corrected in all four sites at once —
  `docs/sop/10-ai-review.md`, `docs/sop/runbooks/ai-review.md` (step 2 **and** the step 5(a)
  re-review), and `.claude/skills/github-gitflow/SKILL.md` — so the command stays byte-identical
  everywhere it appears. Carried verbatim into #22 because the text inside the quotes belongs to
  `wp-codex-sop/skills/wp-independent-review`; corrected here on the Admin's instruction.
- **`CLAUDE.md` — the workbench override never said where it stops** (#23). `sop-audit.sh`'s new
  template-currency column flagged this repo's own `CLAUDE.md` as `stale`, and it was right for a
  substantive reason, not a cosmetic one: the *"no issue/PR ceremony for its own doc edits"*
  section told a session to commit straight to `develop` and said nothing about the AI-review
  stage — while topic 10 puts every edit to `docs/sop/` and `.claude/skills/` in the risk tier.
  In the one repo where that text *is* the SOP, a session reading only this file would skip a
  stage the SOP requires. A new subsection now draws the line by **what is being changed, not how
  large the diff is**: workbench upkeep (prose, structure, examples, reports, changelog) still
  goes straight to `develop`; `docs/sop/` rules, `SKILL.md` files, bootstrap `assets/` templates,
  `scripts/`, and `CLAUDE.md` / `AGENTS.md` take the full ceremony with the AI-review stage before
  merge — and, until the reviewer can actually run, a **written Admin override in the PR body**,
  as PRs #20 and #22 both did. Fixed by fixing the file: the checker was not weakened,
  whitelisted, or special-cased.

## [1.1.0] - 2026-08-29

Round report: [`docs/sop/reports/v1.1.0-report.md`](docs/sop/reports/v1.1.0-report.md).

### Added
- **`scripts/bootstrap-org-rulesets.sh` — the two SOP rulesets are now executable, not just
  documented** (#16). The `sop-main` / `sop-develop` JSON that topic 09 defines once now has an
  executable copy: `--org <org>` posts the org form (`repository_name: ~ALL`, bypass actor
  `OrganizationAdmin`), `--repo <owner/repo>` posts the per-repo interim with the topic's two
  documented deltas — no `repository_name` condition, bypass actor `RepositoryRole` (5).
  **Idempotent**: it looks the ruleset up by name and `PUT`s an existing one instead of
  creating a duplicate. `--dry-run` prints both payloads and the exact `gh api` lines and makes
  **no API call at all**. `--remove` deletes the two by name for the org migration's step 7 —
  destructive, so it refuses without `--yes` and prints the names and ids it would delete
  first. A Free org's 403 exits **3** with a message that says what it means ("Upgrade to
  GitHub Team" is a plan fact, not a script bug) rather than a bare stack of curl noise. JSON
  is built with heredocs, so no local `jq` is required; reads go through `gh --jq`.
- **`scripts/retrofit-repo.sh` — one existing repo, brought to the SOP baseline as one
  trivial-edit PR** (#16). Shallow-clones the repo's default branch into `$RETROFIT_WORKDIR`,
  copies in the canonical `.github/` templates and `CODEOWNERS`, adds a thin `AGENTS.md` and a
  `CLAUDE.md` **only where absent**, runs `bootstrap-labels.sh`, then commits
  `chore(sop): retrofit team templates and labels` and squash-merges it — **no issue**, under
  the trivial-edit carve-out. The `AGENTS.md` description is lifted **word for word** from the
  repo's own `CLAUDE.md` `## What this repo is` section; where no such text exists the
  `<REQUIRED …>` placeholder is left in and reported as `flagged` — **never invented**. An
  existing `CLAUDE.md` is never restructured, and **no `develop` branch is ever created**: a
  repo on `main` alone gets its PR against `main`, because for that repo `main` *is* the
  integration branch. It deliberately **never touches rulesets** — applying `sop-main` before
  the retrofit merges would make its own code-owner rule block the retrofit PR. Ends in one
  machine-readable `RESULT` line; `--dry-run` does everything local and read-only, including
  printing the PR body it would post; `--add-reviewer <login>` adds the AI Reviewer machine
  user as a `write` collaborator, and runs whether or not any file changed. Working clones live
  only under `$RETROFIT_WORKDIR`, and the script removes **only** the directory it created.
- **`scripts/retrofit-all.sh` — the same thing across every repo of an owner** (#16). Enumerates
  `gh repo list <owner> --limit 100`, skips archived repos, honours `--only` / `--exclude`, and
  calls `retrofit-repo.sh` per repo. **Continues past a per-repo failure** so one bad repo
  cannot strand the other thirty, lists the failures at the end, and exits non-zero if there
  were any. Collects the `RESULT` lines into a Markdown table.
- **`scripts/sop-audit.sh` — the verification table, generated read-only** (#16). Every check is
  a `GET`: default branch · whether **both** rulesets apply (`Y` / `partial:<name>` /
  `procedural` / `?` when the endpoint needs admin) · all seven SOP labels · the PR template,
  three issue forms and `CODEOWNERS` on the default branch · `CLAUDE.md` and `AGENTS.md`
  (`Y` / `N` / `flagged` when a `<REQUIRED …>` placeholder is still in the file). It is the
  independent check on what the retrofit and ruleset scripts *claim* they did, and its legend
  states the rule that makes the table worth generating: **any `N` is a follow-up, not a silent
  skip.**
- **`AGENTS.md` at this repo's root** (#16) — produced by `retrofit-repo.sh` from the same
  template, so the retrofit sweep sees this repo as already identical and skips it. Carries the
  `wolfpackdata/wp-github-sop-public` pin and the "what this repo is" text lifted word for word from
  `CLAUDE.md`.
- **`.claude/skills/new-repo-bootstrap/assets/AGENTS.md.template` — a new repo now gets a
  Codex contract alongside Claude's** (#15). A thin `AGENTS.md`, mirroring what
  `wolfpackdata/wp-codex-init-public` carries: the canonical `<owner>/<repo-name>` pin; the
  precedence rule (the global contract lives at `~/.codex/AGENTS.md`, maintained in
  `wolfpackdata/wp-codex-sop-public` — where the two disagree, the repo file wins); the GitHub SOP
  link with *read `docs/sop/` before the first git action of a session* and a pointer to the
  **AI-review stage** (topic 10) naming Codex as the AI Reviewer; the Notion SOP link with the
  **Main** identity preflight and the ` [codex]` comment suffix; and a `## What this repo is`
  section carrying the **same `<REQUIRED …>` description as `CLAUDE.md`, word for word** —
  two agents reading two descriptions of one repo is the drift these files exist to prevent.
  Pointers, not copies: Codex truncates instruction files past `project_doc_max_bytes`
  silently, so a fat `AGENTS.md` loses its tail without saying so.
- **`.claude/skills/new-repo-bootstrap/assets/CODEOWNERS.template`** (#15) — `* @<owner>`
  under the Admin-gate header this repo's own `.github/CODEOWNERS` carries: what the file
  buys (the `sop-main` ruleset's code-owner requirement), that it is committed even where
  nothing enforces it yet, and that **the AI Reviewer machine user is never listed in it**.
  The skill copies it to `.github/CODEOWNERS`, never the repo root.
- **`docs/sop/10-ai-review.md` — the AI-reviewer stage is now a topic of the SOP** (#10). The
  reviewer is, by definition, **the model that did not write the code**: Codex, running as the
  dedicated machine user (`wolfpack-main`; until it exists the review is posted under the
  human's account with "produced by Codex · run `<id>`" attribution in the body). The topic
  answers a Contributor's four questions in order — **when a review is required** (a
  three-row table: *required* on risk-tiered `develop` PRs — auth, data migration, security,
  release tooling, and anything editing CI, rulesets, or the SOP/skills other agents obey;
  *required* on **every** `develop` → `main` release PR, where it **is** the external review
  the release runbook has always demanded; *optional/advisory* everywhere else) · **how to
  request one** (add `needs-ai-review`, then `codex -p review` with the PR number) · **what
  blocks the merge** (an open **P0 or P1**, by convention — the implementer resolves it or
  the **Admin overrides with a stated reason written in the PR body**; enforcement as a
  required status check is deferred) · **where findings land** (a **PR review** — inline
  comments plus one summary comment carrying counts by severity, the run id, the reviewed
  SHA, and a mandatory *what was not covered* section; GitHub **issues only** for P0/P1
  findings **outside** the PR's scope, titled `[Codex Review] …`, labeled `codex-review`,
  carrying the `<!-- codex-fingerprint: … -->` dedup marker, never closing keywords). Also
  carries the **P0–P3 rubric**, the **"review passed"** test, **structural independence**
  (the reviewer never edits what it reviews, never approves its own findings' fixes, and its
  approval never satisfies the `main` ruleset), **what a good finding contains** (a finding
  without a concrete failure scenario is an opinion and is not filed), and the **handoff
  contract** — `findings.json` (canonical, reviewer-written), `claude-summary.md` (prose,
  read-only for the implementer), `claude-review-response.json` (the implementer's per-finding
  `fixed` / `rejected` / `deferred`), all under `.code-review-runs/<run-id>/`. The schemas
  deliberately live with the reviewer, in `wolfpackdata/wp-codex-sop-public` (*task 6 — handoff
  contract*), and are linked by name rather than restated here.
- **`docs/sop/runbooks/ai-review.md`** (#10) — the stage end to end with `gh` commands:
  request → review → respond → resolve or override → merge, in two variants — a risk-tiered
  `develop` PR, and a release PR where **the AI review comes first and the Admin's approval
  second**. Covers labeling the PR, the `codex -p review` invocation, how the reviewer posts
  its summary and inline comments, the implementer's `claude-review-response.json` plus a
  dispositions comment on the PR, the Admin override, a re-review scoped to P0/P1 only, the
  merge (`--squash` into `develop`, `--merge` for a release), and removing `needs-ai-review`
  when the stage completes. Ends with a checklist.
- **Two new labels** (#10): **`codex-review`** (`5319e7`) on issues the AI Reviewer files
  from a run, and **`needs-ai-review`** (`fbca04`) on a PR to request the stage.
  `scripts/bootstrap-labels.sh` now creates them in a new *AI-review labels* block, so a
  freshly bootstrapped repo has them from day one; `docs/sop/03-issues-and-labels.md`
  documents both and the create-if-missing table lists all four custom labels.
- **`docs/sop/machine-setup/` — a runbook for bringing a fresh Claude Code install up to the
  SOP**, built for standing up MENTAT alongside AKASHA. Principle: **ship pointers, not
  copies** — every skill is a directory junction into its repo, so `git pull` is the entire
  sync mechanism. Contents: `README.md` (the approach and what is/isn't portable),
  `00-preflight.md` (human-only steps — install, `gh auth`, clones, Notion sign-in as Main),
  `CLAUDE.md.core.md` (the machine-neutral global `CLAUDE.md`), and three paste-in prompts
  covering wire-up, `CLAUDE.md` composition from measured local facts, and verification.
- **Notion MCP authorization is prescribed as `claude mcp login notion --no-browser`.** The
  runbook originally routed the highest-risk step — the one that silently binds the connector
  to `ryan@` instead of Main — through an incognito window. That steers around the failure
  without removing it: an auto-opened OAuth link goes to the OS *default* browser profile
  regardless of what is open in incognito. `--no-browser` prints the URL instead of opening
  one, so the authorizing window is chosen explicitly. Incognito is now optional rather than
  the mechanism. Proven on MENTAT 2026-08-02: `notion-fetch self` returned Main,
  `39cd872b-594c-817a-8412-00023f0d7dc8`. Recovery path is `claude mcp logout notion`.
- **`new-repo-bootstrap` skill moved into the repo** at
  `.claude/skills/new-repo-bootstrap/`, junctioned into `~/.claude/skills/`. It previously
  existed **only** in `~/.claude/skills/` on one machine, untracked and unbacked-up —
  including `assets/CLAUDE.md.template`, which the skill requires be copied verbatim. All
  three GitHub-side skills are now versioned with the SOP they render.
- `docs/sop/03-issues-and-labels.md` — **"New issue" is shorthand for *create and stop***.
  The rule lived only in the `create-github-issue` skill and in machine-local memory; the
  SOP docs are the fallback for sessions that can't load skills (mobile), so it is stated
  there too.
- **`docs/sop/09-roles-and-permissions.md` — the SOP now names roles, not a person** (#9).
  Five roles (**Admin**, **Maintainer**, **Contributor**, **AI Reviewer**, **AI
  Implementer**) plus the *Requester* / *Reporter* vocabulary, with a matrix of what each may
  do on `main`, `develop`, issues, bumps, and releases. Also carries: the **Admin-only `main`
  gate** (`CODEOWNERS` + a Code Owner approval requirement) and the honest single-human
  caveat — GitHub forbids approving your own PR, so until a second Code Owner exists the
  Admin merges a release via a **logged ruleset bypass**, not a pretend approval; the
  `develop` self-merge gate and its risk tiers; the **three protection states** and the
  one-line check that tells you which you're in; the two rulesets (`sop-main`, `sop-develop`)
  with their **exact JSON, org form and per-repo delta, stated once for the whole SOP**; and
  a **secrets rule** (nothing credential-shaped in issues, PRs, commits, logs, Notion pages,
  or AI prompts; rotate on exposure).
- **`docs/sop/runbooks/org-migration.md` — written now, run when the Admin says go** (#9).
  Step-by-step, Admin-only: upgrade the org to GitHub Team, invite members and the AI
  Reviewer machine user, transfer each repo, re-point every `CLAUDE.md` / `AGENTS.md`
  canonical pin and local remote, re-issue the reviewer PAT under the org, apply the org
  rulesets, delete the now-redundant per-repo interim ones, then verify against a per-repo
  table.
- **`.github/CODEOWNERS`** (#9) — `* @wolfpackdata`, with a header explaining that it is what
  makes the Admin gate structural and that **the AI Reviewer is never listed in it**. The
  new-repo bootstrap copies it into every repo, including repos where nothing yet enforces
  it.
- **`docs/sop/reports/v1.1.0-report.md` — the round report for the `v1.1.0` round** (#16).
  Written from `reports/TEMPLATE.md`: the seven issues and the PRs that delivered them; the
  per-PR verification results for a repo with **no build or test surface** (an independent
  agent against each issue's acceptance criteria, plus link/table, `git diff --check`,
  `bash -n` and YAML checks); the Task 5 live run across all 32 `wolfpackdata` repos — 31
  retrofit PRs, per-repo `sop-main` / `sop-develop` rulesets, the `GH013` direct-push
  rejection probe, the six flagged `CLAUDE.md` / `AGENTS.md` placeholders, and a marker for
  the read-only `sop-audit.sh` table; the round's decision log verbatim (D-003 flagged as its
  one deviation); and the hand-off list. It **proposes** `v1.1.0` as a **MINOR** bump —
  proposed only, pending the Admin's confirmation, so the tag and its SHA stay `pending`.

### Changed
- `docs/sop/09-roles-and-permissions.md` — ruleset bypass actors use `bypass_mode: pull_request`
  (the Admin bypasses only when merging a PR; direct pushes, force-pushes, and deletions of `main` /
  `develop` stay blocked even for the Admin), with the rationale (#16).
- **`docs/sop/runbooks/new-repo-bootstrap.md` — the runbook now runs the scripts instead of
  describing them** (#16). Step 4's protection table already named
  `bootstrap-org-rulesets.sh --repo`; it now carries the copy-pasteable command block that goes
  with it — dry-run, apply, verify — plus what "idempotent" buys, why a repo without a
  `develop` branch is unharmed (rulesets target refs by name, and nothing here creates a
  branch), and a note that **rulesets go on after a retrofit PR merges, never before**. A new
  closing section, **Retrofitting existing repos**, covers the half the runbook never had:
  `retrofit-repo.sh` / `retrofit-all.sh` / `sop-audit.sh` in a table saying which of the three
  writes, the four-command sequence in order, and the four things that look like oversights but
  are deliberate — rulesets last, `main`-only repos get a PR against `main` (Lightweight profile
  by fact, not neglect), an existing `CLAUDE.md` is never restructured and a description never
  invented, and a re-run is free.
- **`docs/sop/runbooks/org-migration.md` — steps 6, 7 and 8 now call the scripts** (#16). Step 6
  gains the `--dry-run` line and reads exit **3** as "step 1 didn't take" rather than a failure.
  Step 7's hand-rolled delete loop is replaced by
  `bootstrap-org-rulesets.sh --repo … --remove --yes`, **preview first without `--yes`**, under
  a destructive/Admin-only callout that names the real hazard: between deleting the per-repo
  rulesets and the org ones taking effect, `main` and `develop` are unprotected — so do it repo
  by repo, not in a blind loop, and only after step 6 verified. Step 8 stops asking anyone to
  hand-fill a table `sop-audit.sh` can generate read-only, keeping by hand only the two columns
  the audit can't judge, and the checklist now names the command behind each box.
- `docs/sop/03-issues-and-labels.md` — states the reciprocal dedup rule (search for an existing Codex
  finding before a human or the AI Implementer files an issue), so the `create-github-issue` skill's
  Step 2.5 has a rule of record (#15).
- **`.claude/skills/github-gitflow/SKILL.md` — the skill that loads on every git trigger now
  carries roles and the AI-review stage** (#15). Its description picks up *requesting or
  responding to an AI review* — the one trigger surface that actually changed. A new **Roles**
  table (Admin / Maintainer / Contributor / AI Reviewer, plus Requester and Reporter → what
  each may do, citing topic 09). The **pull-request** flow gains the review stage as a step
  with its exact commands: decide the risk tier (auth · data migration · security · release
  tooling · CI/rulesets/the SOP or skills other agents obey), add `needs-ai-review`, hand off
  with `codex -p review`, respond in **both** `claude-review-response.json` **and** a PR
  comment, remove the label, then merge — under "risk-tiered ⇒ required, release PR ⇒
  required, else optional", with the **open P0/P1 blocks the merge** convention and the
  Admin's written override. It also states where the findings land (inline diff comments plus
  **one** summary comment carrying counts by severity, the run id, the reviewed SHA, and a
  mandatory *what was not covered* section) and that `claude-summary.md` is **read-only for
  the implementer**. The PR body follows the new template (Summary · Refs · Risk tier ·
  Acceptance criteria met · Local verification · Review handoff, or the single line
  `not requested — low risk`). **Releases** state the order — the Codex review first, the
  Admin's code-owner approval second, the single-human bypass named for what it is.
  **Protection** now describes **rulesets** (`sop-main` / `sop-develop`,
  `scripts/bootstrap-org-rulesets.sh`) plus `CODEOWNERS` instead of legacy branch protection,
  with the three states and their one-line check, and verification/closing names the Admin or
  Reporter as the queue's owner. **Never** gains: merge with an open P0/P1 without a written
  Admin override · approve your own PR · let the AI Reviewer's approval stand in for the
  Admin's · put a credential in an issue, PR, commit, log, Notion page, or AI prompt (rotate
  on exposure) · use `[Codex Review]` as a human. It stays under 350 lines — the length that
  keeps it cheap to load on every git trigger — by condensing the retention and cross-links
  sections into pointers.
- **`.claude/skills/create-github-issue/SKILL.md` — the issues it files are now reviewable,
  and it never duplicates a Codex finding** (#15). A **Roles** table replaces the ambient
  first-person "Ry": the **Requester** is who to ask, the **Reporter** verifies and closes
  with the **Admin** as fallback, and the session is the **AI Implementer** — it files and
  labels, and **never closes**. New **Step 2.5 — search for an existing Codex finding**
  before filing: a subject search, a `[Codex Review]` title search, and a `codex-fingerprint`
  grep on the candidates; a match means commenting on that issue instead of filing a second
  one. Step 3 rebuilds the body around topic 03's *Anatomy of a reviewable issue* — the
  per-label heading order for `bug` / `enhancement` / `documentation`, the four sections
  (acceptance criteria · verification plan · out of scope · affected area) with who consumes
  each, and the rule that criteria the skill derived are tagged **`(derived — confirm)`** and
  flagged in the reply. The title rule states that **`[Codex Review]` is reserved** for the AI
  Reviewer, and the `gh issue create` example now writes the full shape end to end. **Never**
  gains: file a duplicate of a Codex finding · use the `[Codex Review]` prefix or the
  `codex-review` label · file without acceptance criteria and a verification plan · present
  derived criteria as the Requester's · put a credential in an issue · close one. The
  create-if-missing label table now lists all four custom labels.
- **`.claude/skills/new-repo-bootstrap/SKILL.md` + `assets/CLAUDE.md.template`** (#15) — the
  skill bootstraps **three** files now, not one: `CLAUDE.md`, `AGENTS.md`, and
  `.github/CODEOWNERS`, each copied **verbatim** from its template with placeholders
  substituted in place. Its description says so, so the trigger fires for a session thinking
  about Codex or code owners rather than only about `CLAUDE.md`. The workflow gains the extra
  copies (`CODEOWNERS` into `.github/`, never the root), the rule that the `<owner>` filling
  `* @<owner>` is the Admin and **never the AI Reviewer machine user**, the requirement that
  the same *What this repo is* text lands in both agent files, a `grep -n "<REQUIRED"` gate
  before commit, and edge cases for a repo that already carries any of the three.
  `CLAUDE.md.template` gains **exactly one sentence** in its GitHub-workflow section naming
  the AI-review stage and pointing at topic 10 — a pointer, not a copy. The skill and both
  prose templates also drop the first-person "Ry" for topic 09's role vocabulary: the
  **Requester** supplies the *What this repo is* description, is who to stop and ask about a
  missing remote or a dead Notion link, and signs off the rendered files.
- **`.claude/skills/README.md`** (#15) — the table gains the missing **`new-repo-bootstrap`**
  row (the skill has lived in this repo since it was rescued from `~/.claude/skills/`, but was
  never indexed here), a row per `assets/` file saying where each is copied to, and a third
  junction command in the link snippet. The closing note now says the docs↔skills drift check
  runs **both ways** — a rule in a skill that no doc states is drift too.
- **`docs/sop/skills-smoke-test.md`** (#15) — the doc becomes multi-run (Run 1's plan and
  results are retitled; nothing inside them changed) and gains **Run 2 — 2026-08**: file one
  `documentation` issue carrying the new sections with the acceptance criteria supplied, so
  the `(derived — confirm)` marker **must be absent**, then drive it through `github-gitflow`
  at risk tier **`low`** — which is itself the check that the skills say
  `not requested — low risk` out loud instead of skipping the stage silently. Two result
  tables, one per skill, with `<ISSUE>` / `<PR>` placeholders and empty cells for the live run.
- **The three issue forms gain acceptance criteria and a verification plan** (#11) —
  `.github/ISSUE_TEMPLATE/bug.yml`, `enhancement.yml`, `documentation.yml`. **Acceptance
  criteria** (a checklist of testable statements) and a **verification plan** (the commands,
  data, and expected result that prove each criterion) are **required** on `bug` and
  `enhancement`; `documentation` asks the same question as **"What a reader can now do"**
  (required) and keeps its verification plan optional. Both carry placeholders showing the
  shape. **Out of scope** and **Affected area** — a one-line `input` that becomes the
  Conventional Commit scope — are optional on all three. Required fields stay at **4 / 4 / 2**;
  the `bug:` / `feat:` / `docs:` title prefixes and the auto-labels are unchanged.
- **`.github/PULL_REQUEST_TEMPLATE.md` — a PR now states its risk tier, its acceptance
  criteria, and its review handoff** (#11). Three new sections: **Risk tier** (`low` or
  `risk-tiered → AI review required`, the tier list from
  [topic 10](docs/sop/10-ai-review.md) in a two-line comment), **Acceptance criteria met**
  (the issue's criteria copied in and ticked with the evidence, or why not), and **Review
  handoff** (`Run id` · `Reviewed SHA` · `Findings: P0 · P1 · P2 · P3` · `Dispositions`, or the
  single line `not requested — low risk`). Summary, plain `Refs #`, and the local-verification
  block are unchanged; the checklist gains an item for the tier and one for the criteria. The
  template is **43 lines**, so a filled-in docs-only PR still fits on one screen.
- **`docs/sop/03-issues-and-labels.md` — new section *Anatomy of a reviewable issue*** (#11):
  the four sections and what goes in each; why they exist (the **AI Reviewer** verifies the PR
  against the criteria, the **Reporter** closes the issue against them, *out of scope* prevents
  scope creep and reviewer false positives, *affected area* becomes the commit scope); the rule
  that criteria the **`create-github-issue` skill derives are tagged "(derived — confirm)"**;
  the title rule (`bug:` / `feat:` / `docs:` stay, `[Codex Review]` is reserved for the AI
  Reviewer); and the requirement that a form-created issue and a `gh issue create` issue read
  the same — **same headings, same order**, listed per type.
- **`docs/sop/02-commits-and-prs.md`** (#11) — the *Pull requests* section now enumerates the
  **six things a PR body carries**, in template order (summary · plain refs · **risk tier** ·
  **acceptance criteria met** · local verification · **review handoff**), and the
  Conventional-Commit section states that the **scope comes from the issue's *Affected
  area*** when the issue names one, otherwise from the area the commit actually touches.
- **`docs/sop/runbooks/fix-round.md`** (#11) — step 2's `gh pr create` snippet writes the new
  body shape through a heredoc (Refs · Risk tier · Acceptance criteria met · Local verification
  · Review handoff), with a bullet pointing at the PR template and the Affected-area scope rule.
- `docs/sop/09-roles-and-permissions.md` — the `develop` risk-tier row now carries all six tiers
  (adding CI / rulesets / the SOP and skills other agents obey) and defers to topic 10 as the list of
  record; the AI Reviewer's Issues cell says it files `[Codex Review]` issues (#10).
- **`docs/sop/02-commits-and-prs.md`** (#10) — the merge policy now carries the AI-review
  stage. `develop` stays self-merge **except** for risk-tiered PRs, which need the **AI
  Reviewer** before merge; the tier list is spelled out and gains the two tiers the old
  one-line rider missed — **CI/rulesets/repository configuration**, and **the SOP and the
  skills other agents obey** (a bad rule propagates further than a bad commit). The `main`
  bullet states that the AI review **is** the external review and is required on **every**
  release PR with no tiering, still preceding and never replacing the Admin's Code Owner
  approval. New closing rule: an open **P0/P1 blocks the merge by convention**, resolved by a
  fix or by an Admin override written in the PR body.
- **`docs/sop/03-issues-and-labels.md`** (#10) — an *AI-review labels* section (label /
  color / what it goes on / what it means), the rule that a `[Codex Review]`-titled issue is
  the AI Reviewer's and carries the hidden fingerprint marker as its body's first line (with
  `critical` added when the finding is a P0), and both new labels in the create-if-missing
  summary table.
- **`docs/sop/08-code-review-retention.md`** (#10) — a paragraph up front tying this policy
  to the stage that produces the evidence: the retained pack **is** the AI-review run folder
  `.code-review-runs/<run-id>/` (git-ignored, never committed), whose run id carries the
  reviewed version so a finding stays traceable to the code it was made against, holding the
  three handoff files with `findings.json` canonical.
- **`docs/sop/runbooks/release.md`** (#10) — §1's gate is now explicitly **three steps in
  order**: the Admin's sign-off, **then** the AI review of the release PR, **then** the
  Admin's approval — with Codex named as the external review and the Admin as the only
  approver the ruleset accepts. §4 is retitled "after the AI review passed and the Admin
  approved", states the no-open-P0/P1 pass condition, and removes `needs-ai-review` when the
  stage completes; the checklist follows, adding the response file and retention.
- **`docs/sop/runbooks/fix-round.md`** (#10) — step 2 gains the risk-tier check: label the PR
  `needs-ai-review`, get the review before merging, never merge with an open P0/P1, and note
  that an Admin override with a written reason is the only way past it. Matching checklist
  item.
- **`docs/sop/README.md`** (#10) — indexes topic 10 and the AI-review runbook, and adds a
  **"Who reviews?"** quick-reference row stating the split in role vocabulary (`develop`:
  self-merge, risk-tiered ⇒ the AI Reviewer first · `main`: the AI Reviewer, then the Admin
  approves).
- **`.gitignore`** (#10) — ignores `.code-review-runs/`, so the rule topics 08 and 10 state
  — a review run's evidence pack is **never committed** — is enforced in this repo rather
  than merely asserted.
- `docs/sop/07-sop-cross-links.md` — the dead-link recovery rule now warns and asks the
  **Requester** instead of a named person, matching topic 09 and the bootstrap runbook (#9).
- **`docs/sop/README.md`** — indexes topic 09 and the org-migration runbook, opens with a
  "who does what" pointer, and restates the quick-reference rows for *Who merges?*, *Closing
  an issue*, and *Version bump* in role vocabulary. The bump row also drops the stale "one
  patch bump per round" phrasing in favor of what topic 04 has said since v1.0.0 — the
  round *triggers* the bump, the highest-impact change in it *sizes* the bump. The
  `fixed-on-develop` invariant now names the queue's owner.
- **`docs/sop/01`–`04` — the vocabulary pass** (#9). "Ry" is gone from the rules: the
  **Maintainer** self-merges into `develop` and sets the round boundary; the **Reporter**
  verifies and closes, with the **Admin** as fallback; the **Admin** confirms every bump and
  signs off every release; the **Requester** is whoever asked for the work ("new issue"). Two
  gates are now stated as *enforced* rather than customary: `main` approval is the Admin's
  via CODEOWNERS + ruleset, and the risk-tiered pre-merge review names the **AI Reviewer**.
  Topic 02 also picks up the redact-credentials rule at the point where verification output
  gets pasted into a PR body.
- **`docs/sop/runbooks/fix-round.md`, `runbooks/release.md`** — same vocabulary pass, plus:
  fix-round's intro no longer calls a round "the unit that earns one patch bump"; release §1
  distinguishes the AI Reviewer's external review from the Admin's approval, and §4 states
  the single-Code-Owner bypass plainly instead of implying a second reviewer exists.
- **`docs/sop/runbooks/new-repo-bootstrap.md` — step 4 is now "confirm the rulesets apply",
  and the legacy branch-protection commands are gone** (#9, #7). Those commands passed
  nullable fields as `-f "…=null"`, which `gh` sends as the string `"null"` and GitHub
  rejects with a 422 — the reason #7 exists. Rather than repair them, the step drops them:
  branch protection is superseded by **rulesets**, and the fallback where rulesets can't
  apply is *procedural* protection, not a different API. The step now identifies which of
  the three protection states the repo is in, gives the one-line check, points at
  `scripts/bootstrap-org-rulesets.sh` for the per-repo interim, and links topic 09 for the
  JSON instead of duplicating it (one sentence still records that nullable fields need `-F`,
  not `-f`, for anyone who truly needs the old API). Step 3's "GitHub can't restrict the
  merge method per branch" note is reconciled with rulesets' `allowed_merge_methods` — the
  merge-method split is enforced where rulesets apply and procedural where they don't. Step
  6 copies in `CODEOWNERS`; step 10's verify block checks the rulesets and the committed
  `CODEOWNERS`; the checklist follows.
- **`docs/sop/machine-setup/CLAUDE.md.core.md`** (#9) — the GitHub-SOP block keeps its first
  person but states **"My role: Admin"** up front and routes every who-does-what rule through
  the role words, so a machine set up from this file inherits the role model rather than a
  single-operator one. Picks up the enforced `main` gate, the risk-tiered AI Reviewer
  requirement, and the secrets rule.
- **`docs/sop/reports/TEMPLATE.md`** (#9) — the round-report template still carried the
  retired person vocabulary in its verification column and closing callout; it now reads
  *awaiting verification* and names the **Reporter**, so future round reports are written in
  role words instead of re-seeding the old ones.

### Fixed
- `.github/PULL_REQUEST_TEMPLATE.md` — stripped a trailing space from the acceptance-criteria
  checkbox line so the retrofit copies a `git diff --check`-clean template (#16).
- **Skill drift on AKASHA.** The five `notion-*` skills in `~/.claude/skills/` were
  free-standing copies that had fallen behind `wp-notion-team` since 2026-07-21 — missing the
  A6 Main-identity preflight on all five, and 72 lines behind on `notion-link-task-github`,
  which meant the box was still running the retired multi-URL `GitHub Issue` / `GitHub PR`
  model instead of the one-link rule (#37). Replaced with directory junctions; drift is now
  structurally impossible. This is the failure the machine-setup runbook exists to prevent.
- **The remote-execution hard stop is now machine-neutral.** Phrased as "never on MENTAT," it
  silently evaporated on the machine it named. `CLAUDE.md.core.md` restates it as *"only the
  box the session is running on, whichever that is"* — symmetric, so one text binds correctly
  on every machine and adding a machine never creates an exception.
- **A stale machine-local fact caught by the split.** The global `CLAUDE.md` asserted that the
  dev box's clock runs UTC; measured 2026-08-02, AKASHA reports correct Pacific time in both
  PowerShell and Bash. Obeying the stale warning would have pushed every Notion timestamp
  seven hours the wrong way. Clock, hostname, peers, and clone root now live in a
  `MACHINE-LOCAL` block that is measured per box, never inherited.

## [1.0.0] - 2026-07-30

First tagged release. `main` had never been tagged before this point — this release
promotes the full roadmap (tasks 1-10) plus the review-1 corrections and the topic
07/08 additions below. **The external-review-before-`main` gate (release runbook §1)
was waived for this release** by Ry's explicit direction: this is a docs-only
workbench repo with no CI/runtime to review, and the content had already gone through
an external static review (Codex GPT-5, review-1, see the Section A entries below).
Future releases still require the gate.

### Added
- **Both graduated skills now live in this repo.** `.claude/skills/github-gitflow/SKILL.md`
  and `.claude/skills/create-github-issue/SKILL.md`, junctioned into `~/.claude/skills/` so
  Claude Code loads them (the `notion-*` pattern from `wp-notion-team`), plus
  `.claude/skills/README.md` documenting the link procedure. **Re-authored from `docs/sop/`,
  not recovered** — the 2026-07-10 originals were written straight into `~/.claude/skills/`,
  existed on no machine here, and predated topics 07 and 08 anyway. `github-gitflow` now
  carries the current SOP end to end: repo resolution, both profiles, branch/commit/PR rules,
  the review split with the CI and risk-tiered-review riders, `fixed-on-develop`,
  cadence-vs-magnitude versioning, merge-commit releases with the scoped close-out,
  code-review retention, and the cross-links rule. `create-github-issue` covers
  resolve → classify → title/body from the issue forms → create → **stop**, with the
  read-then-create-missing label rule (never `--force`). This supersedes the
  "personal for now (`~/.claude/skills`)" decision in `docs/sop/skills-graduation-plan.md`,
  which left the skills unversioned and drifting; that doc now records the supersession and
  why. **The skills are now tracked with the SOP they render — no more out-of-repo sync
  caveats.**
- `docs/sop/08-code-review-retention.md` — the SetMaster code-review retention policy as
  topic 8: three separate layers (application repo / private review archive / temporary
  quarantine), the indefinitely-retained evidence pack (`findings.json` canonical,
  `claude-summary.md`, `manifest.md`, `logs/checks.md`, small `repro/` files,
  `SHA256SUMS.txt`), the never-retain list (`repo-copy/`, deps, caches, raw output,
  copied data, sensitive logs), sanitized release-level summaries only under
  `docs/reviews/` in the app repo, the reviewed commit SHA as the canonical source
  snapshot, 30–90-day quarantine windows with deletion preconditions, and 3-2-1 backups
  with tested restoration. Listed as topic 8 in `docs/sop/README.md`.
- `docs/sop/07-sop-cross-links.md` — every repo embeds links to **both SOPs** so in-repo
  and mobile sessions can reach them: the Notion SOP page link in every **new** repo
  (README and/or `CLAUDE.md`; applied automatically by the new-repo bootstrap), a live
  GitHub SOP repo link in **every** repo's `CLAUDE.md`, pointers-not-copies, and a
  link-validation rule — verify the embedded Notion SOP link resolves before relying on
  it; if dead, warn Ry and search the Notion teamspace for the *Wolfpack Notion SOP* page
  to recover the current URL. Listed as topic 7 in `docs/sop/README.md`; the new-repo
  bootstrap runbook (step 7 + checklist) now requires both links, validated at embed time.
  This repo's own `CLAUDE.md` dogfoods the rule with an "SOP cross-links" section.
- Initial SOP documentation extracted from the user-level `CLAUDE.md` GitHub SOP section:
  branch model, commits & PRs, issues & labels, and versioning & changelog.
- Project `README.md` describing the workbench and its path from docs → skills.
- This `CHANGELOG.md`.
- `docs/sop/05-development-timeline.md` — the optional append-only, merge-time
  project-management log practice.
- `docs/sop/examples/setmaster3.md` — a worked reference example of the SOP as
  instantiated in the `wolfpackdata/private-repo` repo.
- `docs/sop/06-repo-resolution.md` — the repo-resolution guardrail: resolve the target
  `owner/repo` from git before any GitHub operation, never inferring it from the selected
  subfolder name, plus guidance on where to encode the rule in the memory hierarchy.
- Root `CLAUDE.md` for this repo, pinning the canonical `wolfpackdata/wp-github-sop-public` and
  modeling the per-repo canonical-repo pattern; records the docs-workbench workflow
  override (own doc edits skip the issue/branch/PR ceremony) and repo specifics (sole
  version string in `CHANGELOG.md`).
- `.github/` templates that encode the SOP: `PULL_REQUEST_TEMPLATE.md` with a
  local-verification-results block and plain `#N` / `Refs #N` references (no closing
  keywords), and `ISSUE_TEMPLATE/` forms for `bug` / `enhancement` / `documentation` that
  apply the matching label on creation. Serve both this repo and as canonical copies for
  the new-repo bootstrap.
- `scripts/bootstrap-labels.sh` — idempotent labels bootstrap that creates the custom
  `fixed-on-develop` and `critical` labels and ensures the default `bug` / `enhancement` /
  `documentation` labels exist in a fresh repo, resolving the target repo from git.
  Cross-linked from `03-issues-and-labels.md`.
- `docs/sop/runbooks/new-repo-bootstrap.md` — copy-paste runbook to stand up a fresh repo
  to the SOP: create `develop`, branch protection on `main` + `develop`, squash-only merges
  with auto-delete-branch, run the labels bootstrap, add the repo `CLAUDE.md`, and scaffold
  `CHANGELOG.md`. Introduces the `docs/sop/runbooks/` section.
- `docs/sop/reports/TEMPLATE.md` — round-report template (copy to `vX.Y.Z-report.md`)
  matching the SetMaster 3 report shape: issues addressed, PRs merged, verification
  results, and CHANGELOG back-links. Reports link, never duplicate, the changelog.
- `docs/sop/runbooks/fix-round.md` — the end-to-end multi-agent fix/update round procedure:
  batch issues → branch/PR/verify/squash-merge each → `fixed-on-develop` → round report →
  confirm the bump with Ry → one PR bumps every version string + `CHANGELOG.md` → tag
  `vX.Y.Z` on the `develop` merge commit.
- `docs/sop/runbooks/release.md` — the `develop` → `main` release runbook: Ry's sign-off
  gate, `main` is releasable-only and may lag by many versions, the release PR ships
  whatever version `develop` is at (need not be `x.y.0`), tag promotion without duplicating
  the round's tag, and asking Ry which shipped issues to close.
- `docs/sop/skills-graduation-plan.md` — plan for promoting SOP topics into Claude Code
  skills. Flags that the live `github-gitflow` skill has drifted from the matured SOP
  (auto-close closing keywords, `bugfix/` vs `fix/`, team-review assumptions) and makes
  reconciliation the first step, followed by a `create-github-issue` skill; folds in the
  standing create-github-issue evaluation.
- `docs/sop/changes-after-review1.md` — plan reconciling the first external review (Codex
  GPT-5, static, at `e62cb9b`) into sequenced corrections (A1–A7) and deferred expansions (B).

### Changed
- **Resynced the global `~/.claude/CLAUDE.md` GitHub SOP essentials with the docs.** Four
  gaps closed where the global safety net had fallen behind `docs/sop/`: **(1)** topic 08
  code-review retention added (three layers, sanitized-summary-only in the app repo, the
  never-commit list, commit SHA as the canonical snapshot, 30–90-day quarantine, 3-2-1
  backups) — new since the global file was last touched; **(2)** the A5 riders that the
  earlier propagation missed — **CI where there's something to run** and **risk-tiered
  human review required for auth / data-migration / security / release changes**;
  **(3)** the release-gated issue close-out (ask before closing, scope the set to commits
  since the previous release tag, never auto-close); **(4)** the Lightweight profile named
  explicitly and the hotfix back-merge-to-`develop` requirement. *(Global file lives in
  `~/.claude/`, outside this repo; recorded here so the SOP↔global sync stays traceable.)*
- **Propagated the SOP cross-links rule beyond this repo.** The `new-repo-bootstrap`
  skill's canonical `CLAUDE.md` template now embeds both SOP links (GitHub SOP repo +
  Notion SOP page with the dead-link recovery instruction) and its workflow gained a
  validate-the-Notion-link step; the global `~/.claude/CLAUDE.md` now carries both
  canonical URLs in its Notion SOP and GitHub SOP sections; and the eight existing local
  repos' `CLAUDE.md` files were retrofitted with a live GitHub SOP link (plus the Notion
  SOP page link where a Notion workspace section exists) — left uncommitted in each repo
  to ride its next merge, per the 2026-07-10 reconciliation pattern. *(Skill + global file
  live in `~/.claude/`, outside this repo; recorded here so the sync is traceable.)*
- **Corrected the release model after external review 1 (Codex GPT-5).** Release PRs
  (`develop`→`main`) now merge with a **merge commit** (`--merge`), not squash: squashing made
  the new `main` commit a non-ancestor of `develop` and left the round's `vX.Y.Z` tag
  unreachable from `main`. The merge commit makes promotion genuine and the existing tag
  reachable — no duplicate tag; `develop` tags are the public release tags. Updated
  `runbooks/release.md` (merge step, tag section, close-out, checklist) and
  `runbooks/new-repo-bootstrap.md` (enable merge commits for release PRs while keeping squash
  the default into `develop`).
- **Scoped the release close-out to the release-specific issue set.** `runbooks/release.md`
  now derives shipped issues from commits since the previous release tag (or a version
  milestone) instead of the global `fixed-on-develop` label, so issues left open from an
  earlier release aren't re-closed as newly shipped.
- **Decoupled the SemVer level from round batching.** `04-versioning-and-changelog.md` now
  separates cadence (the round *triggers* a bump) from magnitude (the highest-impact change
  *sizes* it: major/minor/patch), so an enhancement round is a minor bump; one-off changes
  fold into the next version rather than shipping version-less. *(Open: public-SemVer vs
  internal-build-tags framing — awaiting Ry.)*
- **Added two supported branch-model profiles.** `01-branch-model.md` documents
  **Release-train** (default; `main`+`develop`) and **Lightweight** (`main` + short branches,
  CI where there's something to run, issues optional for trivial edits), plus audited
  trivial-edit and emergency/hotfix exceptions to the one-issue-one-branch rule.
- **Scoped the CI expectation.** `02-commits-and-prs.md` now requires one inexpensive CI
  workflow **where the repo has a build/test surface** (doc-only repos have nothing to run),
  with risk-tiered human review required before merge for auth / data-migration / security /
  release changes.
- **Stopped the `create-github-issue` skill from force-rewriting labels.** The live skill now
  creates only missing labels (read-then-create) instead of `gh label create --force`, so
  filing an issue no longer overwrites an existing repo's label colors/descriptions; forced
  reconciliation stays with the explicit `bootstrap-labels.sh`. *(Skill lives in `~/.claude/`,
  outside this repo; recorded here.)*
- **Propagated review-1 corrections to the user-level skill + global CLAUDE.md.** Brought the
  `github-gitflow` skill and the global `~/.claude/CLAUDE.md` GitHub SOP essentials in line
  with the corrections above: merge-commit releases (A1/A2), cadence-vs-magnitude versioning
  (A3), CI-where-there's-something-to-run + risk-tiered review (A5), and the two-profile model
  (Release-train default + Lightweight) with audited trivial-edit / hotfix exceptions (A7).
  *(Both live in `~/.claude/`, outside this repo; recorded here so the SOP↔skills↔global sync
  is traceable.)*
- **Graduated the SOP into the global `CLAUDE.md` (roadmap task 10).** Thinned the user-level
  `~/.claude/CLAUDE.md` GitHub SOP section from full inline rules to a pointer: it now prefers
  the `github-gitflow` and `create-github-issue` skills by name (mirroring the Notion SOP
  pattern), names this repo as the source of truth, and keeps only a compact
  load-bearing-essentials safety net inline. This also scopes GitHub instructions to coding
  contexts — the deep SOP now loads via the skills' triggers instead of always-on — and closes
  the divergence caveat (the global file was behind on the repo-resolution guardrail and
  external-review-before-`main`; both are now reflected). Updated the repo `README.md`
  "source of truth" section accordingly.
- Clarified the repo `CLAUDE.md` docs-workbench override to **commit *and push*** directly
  to `develop` (push regularly so `origin` never goes stale) — from a lesson in the skills
  smoke test.
- Refined the **merge/review model** to differ by destination: `develop` merges are
  self-merged with no pre-merge external review (local-verification gate) and Ry reviews
  them post-merge; merges to `main` (releases) get an **external review before the merge**.
  Updated `02-commits-and-prs.md`, the quick-reference, the release runbook (added the
  external-review gate), and the new-repo bootstrap branch protection (`main` requires 1
  review, `develop` requires 0).
- Reconciled the graduated `github-gitflow` skill with the matured SOP (retargeted in
  place): dropped closing keywords in favor of plain `#N`/`Refs #N` + `fixed-on-develop`,
  switched `bugfix/` → `fix/`, encoded the `develop`/`main` review split, and added the
  repo-resolution guardrail and per-round versioning (Ry confirms). Reflected in the
  skills-graduation plan.
- Built the `create-github-issue` skill (skills-graduation plan step 2) — files issues per
  the SOP: repo resolved from git, label-on-creation classification, Conventional-style
  title + structured body from the issue forms, plain issue references, and the "new issue"
  shorthand (create and stop). Lives in `~/.claude/skills/` (outside this repo); the plan
  doc records it.
- `docs/sop/skills-smoke-test.md` — plan + results of an end-to-end smoke test validating
  both workbench skills (`github-gitflow`, `create-github-issue`) against this repo. Both
  passed; the test also surfaced that direct-to-`develop` work must be pushed so `origin`
  doesn't go stale.
- Added a **release-time issue-closing** rule: issues stay open under `fixed-on-develop`
  through the `develop` merge, and after a `develop` → `main` release completes the agent
  asks whether to close the issues that shipped (never auto-closing) — documented in both
  `03-issues-and-labels.md` and `04-versioning-and-changelog.md`.
- Folded lessons from the `wolfpackdata/private-repo` `CLAUDE.md` into the topic docs:
  explicit **merge policy** (solo self-merge, no external review, no CI, local
  verification gate) in commits & PRs; a **releases** section and "versions live on
  `develop`" nuance in versioning; and a concrete `gh ... --add-label fixed-on-develop`
  command in issues & labels.
