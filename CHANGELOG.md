# Changelog

All notable changes to the Wolfpack GitHub SOP are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com), and this project adheres to
[Semantic Versioning](https://semver.org/).

Releases v1.3.0 and earlier: [CHANGELOG-archive.md](CHANGELOG-archive.md).

## [Unreleased]

### Changed
- **The release runbook states how the gate clears on a release PR** (#226). The native Codex
  verdict may clear the AI-review stage on a `develop` → `main` release PR like any other
  (Admin decision 2026-12-09); the runbook and rules `R-RB-release-032`–`034` now say to read
  the gate check, not the label.

### Added
- **A fan-out source may be a PR that merged on a clean native Codex verdict** (#234).
  `retrofit-repo.sh` step 8d accepted only `main-wolfpack`'s `APPROVE`, so a PR cleared natively
  could not be fanned out. It now also accepts the native verdict, read by the new
  `check-codex-verdict.py --source`, which runs the gate's own parser. Refused: a source that edits
  the review rules, carries an Admin override, had `needs-ai-review` off at the merge, or got its
  verdict after it. A latest `CHANGES_REQUESTED` still wins, and a failed read of the reviews is now
  a refusal. `retrofit-repo.sh --self-test` is new and runs in CI (`R-10-172`).
- **The AI-review gate can clear on the native Codex review, additively** (#209). For a PR
  carrying `needs-ai-review`, `publish-gate-status` also reads the `chatgpt-codex-connector`
  app's summary comment (`codex-review-state:v1`, measured in wolfpackdata/wp-codex-sop-public#61) and
  publishes `success`, with the label left on, when the app posted it (`user.type` and
  `performed_via_github_app.slug`), the review is `completed`, its `commit_sha` is the head SHA
  and `has_unresolved_findings` is `false`. It stays pending on no comment, an unparseable or
  unknown-version marker, disagreeing app comments, a stale SHA, a failed read, or a PR that
  changes any `AGENTS.md`. The label path and the Admin override are unchanged and stay the
  default until cutover (#214 drops `main-wolfpack`). The callers gain `issue_comment: [created,
  edited, deleted]`; the parser lives inside the workflow and
  `scripts/check-codex-verdict.py --self-test` runs its fixtures against that exact block on
  every pull request. Topic 10 describes the second path (`R-10-163`). The fleet picks it up
  when the Admin moves `workflows-v1`; the trigger needs a carrier sweep.
- **Preflight checks git's own stored credential and the reviewer's account list** (#207).
  Machine-setup step 3a (permanent) runs `gh auth setup-git`, checks Credential Manager /
  Keychain for a `main-wolfpack` entry, and proves a push with `git push --dry-run`. Step 3b
  (interim, until the reviewer credential is retired) requires the reviewer config to list only
  `main-wolfpack`, warns against `gh auth logout` for the Admin under it, and ends the
  PowerShell checks with a standalone `GH_CONFIG_DIR` reset. The checklist covers both.
- **The AI-review gate fails a PR that uses a closing keyword** (#144). `publish-gate-status`
  reads the title, the body and (on a default-branch base) the commit messages live, and a
  closing keyword against an issue turns `needs-ai-review must be clear` to `failure`, label or
  no label, with an annotation naming each line. The callers gain the `edited` trigger so a
  reworded body is re-scanned. The scanner lives inside the workflow and
  `scripts/check-closing-keywords.sh --self-test` runs its fixtures against that exact block on
  every pull request. Topic 02 now says the body counts, with #141 as the example (`R-02-038`).
  The fleet picks it up when the Admin moves `workflows-v1`; the `edited` trigger needs a carrier
  sweep.
- **Topic 11 — Claude surfaces** (#204). One SOP across every Claude Code surface (the desktop
  app's Code tab, the VS Code extension, the CLI; the desktop Chat tab is not Claude Code), inputs
  configured at user scope, `feature/` never `feat/`, desktop-worktree `claude/*` branches renamed
  before the first push, subagent briefs that name the skill, and a four-step check of what a
  session loaded. Eight rules, `R-11-001`–`R-11-008`, all `unenforced` until
  wolfpackdata/wp-codex-init-public#94 / #95 land; two decision-rule lines in `github-gitflow`. The audit
  facts behind it are a dated record under `docs/history/`.
- **The 1Password single-worker rule is part of the SOP** (#188). One long-lived signed-in
  PowerShell worker per session runs every secret-bearing step from a job queue, so the approval
  prompt appears once per session rather than once per command. It lands in the global core
  (`machine-setup/CLAUDE.md.core.md`, so every box's regenerated `~/.claude/CLAUDE.md` carries it),
  as a bullet in topic 09 § Secrets (`R-09-110`), and as a few-line pointer section in both
  bootstrap templates, which `new-repo-bootstrap`'s *Why the templates are thin* now names as its
  one allowed exception. Existing repos are not backfilled.

### Fixed
- **`review-queue.sh` binds a verification pass to the run folder of the same repo, PR and commit, and skips unless exactly one matches** (#150).
- **Topic 10 again says what a break-glass review can execute** (#186). The break-glass section
  names the `Verify-CodexSetup.ps1 -Envelope` probe in wp-codex-init, and a review whose checks were
  static-only says so in its summary and says why (`R-10-173`). #233 had trimmed both.
- **`bootstrap-labels.sh` writes topic 03's descriptions for `critical` and `codex-review`**
  (#191). The script had an em dash and no trailing period where topic 03 has a semicolon and a
  period, so freshly bootstrapped repos disagreed with the text of record. Its header now says
  topic 03 wins. `needs-ai-review` stays as it is until the native-review change (#209, #210)
  rewrites topic 03 and the script together.
- **The AI-review gate no longer fails a clear PR because the status listing lags the write**
  (#202). `publish-gate-status` read the statuses back once, straight after its POST, and GitHub's
  listing could still omit the new status or rank an older one first — three false "Do not merge"
  failures on private-repo#3 and #7. The read-back now retries with a bounded backoff
  (~30 s) until its own status is the newest, and stops at once when a *higher* status id is
  newest, since a later run really did supersede it. If its status never surfaces, the job still
  fails closed, with a message that names listing lag rather than a competing run. The fleet picks
  this up when the Admin moves `workflows-v1`.
- **`sop-audit.sh` retries a transient read before it reports `?`** (#145). Every fleet run
  showed one or two `?` cells, on different repos each time, that read cleanly on a re-run. Each
  `gh` read now retries a failure (never a 404) up to three attempts with a 2 s / 4 s backoff
  (`SOP_AUDIT_READ_ATTEMPTS`, `SOP_AUDIT_READ_BACKOFF`). The run log names each retried read
  and prints the run's total. A read that still fails is `?`, as before. `--self-test` adds a
  shim that fails once and then succeeds.
- **`fixed-on-develop` labels only what a merged PR delivers** (#197, `critical`; rules the
  design question in #142). The labeller put every `Refs #N` in the verification queue, so a PR
  that only cited issues queued them as fixed — in `c491-evals`, PR #74 cited four unbuilt issues
  and all four were labeled. Topic 03 now defines **delivered** once (*What a merged PR
  delivers*), and "addressed" everywhere points at it: the issue number in a `prefix/N-slug` head
  branch by default, or — when the body carries any `Delivers: #N` line (a line that starts with
  the keyword, outside code fences and HTML comments) — exactly the issues those lines name, so
  that line lists the branch's own issue too; an unreadable `Delivers` line falls back to the
  branch with a run warning. `Refs #N` and a bare `#N` are citations and label nothing; closing keywords
  stay banned. `fixed-on-develop.yml` and `sop-audit.sh`'s Invariant column change together and
  keep one shared parser (#51); the column's informational `norefs:<n>` is renamed `nodeliv:<n>`
  (merged PRs that delivered nothing), and `sop-drift.sh` follows. The ruling dates from
  2026-10-22; a repo's labeller changes when `@workflows-v1` moves, while the audit re-reads its
  whole window at once, so a pre-ruling numbered-branch PR that never got its label now shows as
  a real `gap:`. `sop-invariant-accepted.txt` stays as the record of the references caught before
  the ruling, and its entries are pruned as they go stale. The PR template's Related issues section now
  shows both lines, `Delivers: #` and `Refs #`; the rules index reconciles every labeling row and adds
  `R-03-050`–`R-03-055`; topics 02, 09, the README, the ai-review, fix-round and new-repo-bootstrap
  runbooks, the private-repo example, the global core and the `github-gitflow` skill point at the
  definition. Fan-out: the reusable workflow reaches every caller-stub repo on its own; the
  standalone copies and the org `.github` PR template take byte-identical copies.
- **The fleet audit checks for `sop-fanout`** (#152, `codex-review`). `sop-audit.sh`'s
  `SOP_LABELS` stopped at seven labels, so the `Labels` column printed `Y` on a repo that could
  not carry the fan-out marker. The array now holds all eight. A comment next to it says
  membership is exactly what `bootstrap-labels.sh` creates, and why `sop-drift` is left out.
  `--self-test` pins both the `missing: sop-fanout` verdict and the equality with the bootstrap
  script.
- **Topic 10 names why a review couldn't execute** (#186). The Codex sandbox reaches only
  machine-scope toolchains on Windows, so reviews had silently gone static; topic 10 now points to
  the install rule and probe in wp-codex-init and the recording rule in wp-codex-sop
  (wolfpackdata/wp-codex-sop-public#50).
- **The SetMaster 3 worked example no longer says the repo has no CI** (#196).
  `docs/sop/examples/setmaster3.md` now names `ci.yml` and its `backend` / `frontend` jobs, what
  deliberately stays local (e2e, the launcher check, the golden master), the repo-level `sm3-ci`
  ruleset that makes both jobs required beside the org rulesets, and frames the PR body's local
  verification as complementing CI.
- **The public copy's list of private repos is complete, and its guard has a self-test** (#200).
  `public_copy.py --self-test`, run by CI on every pull request, proves each name listed in
  `scripts/public-copy/config.json` is redacted, and refused when it is not, and that the tree's
  own snapshot passes the guard. The runbook says how to list the repos.

## [1.5.0] - 2026-09-12

Round report: [`docs/history/reports/v1.5.0-report.md`](docs/history/reports/v1.5.0-report.md).

A cleaning and optimizing round: **no rule text, no instruction, and no executable line
changed.** Files moved, got labelled and linked; normative sentences stayed byte-identical, and
the rules index is the proof (its diff was empty after every merge that followed it).

### Added
- **Topic 09 records the org layer's third ruleset, `sop-web`** (#164). The topic said the org
  carried exactly two rulesets; the API returned three. The new section prints `sop-web`'s JSON of
  record (id `22598543`, `main` on `*-web` repos, `deletion` + `non_fast_forward`, no bypass, created
  2026-09-08), the two repos it matches, what it adds on top of `sop-main` (nothing while the pair is
  active; a floor under the web repos' `main` when the pair is disabled, as on 2026-09-11), that the
  fleet audit neither validates nor reports it, and that changing it is risk-tiered like the other
  three. The state-(c) table row and the `github-gitflow` skill's protection-states line say the same.
- **`docs/sop/rules-index.md`** (#166, #167) — one row per paragraph-level rule across topics
  `01`–`10` and the four live runbooks: 684 rows, each with a stable ID, a one-sentence claim, a
  `file#anchor` link, and what enforces it (`ruleset` / `CODEOWNERS` / `workflow` / `script` /
  `unenforced`), ending with the derived list of 504 unenforced rules. Linked from
  `docs/sop/README.md`.
- **`docs/history/`** (#168, #169) — the five round reports (under `reports/`), the three dated
  runbook records, the two plans and the smoke-test record relocated out of `docs/sop/` with
  `git mv`, each opening with a *Status: historical* banner, and a `README.md` saying nothing
  there is binding. `docs/sop/` now holds the rules, the live runbooks, machine-setup, the
  worked example, the report template and the rules index.
- **`CHANGELOG-archive.md`** (#170) — `[1.3.0]` and earlier moved there verbatim, with pointers
  both ways; the concatenation of the two files reproduces the pre-split changelog exactly.

### Changed
- **Root `README.md` is a pointer** (#171): the 22-row Contents table that mirrored
  `docs/sop/README.md` is replaced by a short pointer to that one index plus the history,
  skills and changelog pointers. Adding a topic doc now means editing one index.
- **`CLAUDE.md` and `AGENTS.md` describe the repo as it is** (#176, #177): the script surface
  (four `--self-test` scripts, `script-self-tests.yml` on every PR), `docs/history/` and the
  rules index in the repo map, round reports at `docs/history/reports/vX.Y.Z-report.md`, and the
  changelog archive. Description only; every rule, workflow instruction and precedence
  statement is byte-identical.
- **Header comments trimmed** in `script-self-tests.yml`, `ai-review-gate.yml`,
  `fixed-on-develop.yml`, `scripts/docs-link-check.sh` and `scripts/check-workflow-parity.sh`
  (#174, #175): 85 fewer comment lines, every non-comment line and both `--help` outputs
  byte-identical, every rule line and load-bearing item kept.

### Removed
- Two warnings the relocation made redundant (#172, #173): the *history, not instruction*
  blockquote in `CLAUDE.md`'s workflow section and the retired direct-to-`develop` shortcut
  sentence in `AGENTS.md`. Every rule they sat beside survives in an adjacent sentence.

## [1.4.1] - 2026-09-11

Round report: [`docs/history/reports/v1.4.1-report.md`](docs/history/reports/v1.4.1-report.md).

### Added
- **The release gate carries two lessons from v1.4.0** (#158). Before the Admin's sign-off, every
  runbook and script the release range touched is walked end to end on the live configuration,
  and a round that changes what applies to a repository before or at creation — rulesets, org
  configuration, the bootstrap runbook, the workflow templates — includes a throwaway-repo
  bootstrap with the org rulesets `active`: #156 shipped because that positive-path test was
  never run (three correct PRs, a defect in their combination, three reviews listing "no
  disposable repo was created" as not covered). And the release review is stated as a
  *whole-release* review that the merge waits for — per-PR reviews are diff-scoped and cannot
  see a defect between correct diffs; v1.4.0 merged ahead of its review (#148), whose own
  findings named the unaudited field #156 turned on. The release runbook gains the gate, its
  rationale and two checklist lines; topic 04, topic 10 and the `github-gitflow` skill carry
  the short form; the round-report template gains a *Runbooks exercised* line that the
  fix-round checklist points at.
- **A shareable program overview of the SOP**, [`docs/github-sop-program-overview.md`](docs/github-sop-program-overview.md).
  One page, written for a technical reader outside the org: what the SOP is for, the ten topics
  and why each exists, the roles, and a complete inventory of the things that actually enforce
  it — the four skills, the four session hooks, the rulesets, the four workflows, the label set
  and the nine scripts — followed by what the 2026-08-22 → 2026-09-05 run delivered across
  v1.1.0–v1.4.0, how the work divided between the Admin, the AI Implementer and the AI Reviewer,
  and the three defects the run exposed. It **summarises `docs/sop/`, it does not restate it**:
  the topics stay the source of truth and the overview links to them, so there is no second
  place a rule can be edited. It sits in `docs/`, not `docs/sop/`, for the same reason —
  it is a description of the SOP, not a part of it.

### Fixed
- **A brand-new repo can be bootstrapped under the org rulesets again** (#156). Both rulesets'
  gate check now carries `do_not_enforce_on_create: true`: a required status check is evaluated
  on the *creation* of a matching ref too, and on a repo with no commits nothing can ever have
  reported the context, so under state (c) the first push of `main` and `develop` was rejected
  and the runbook's bootstrap exception was unreachable — the Admin's `pull_request`-only bypass
  could not help, and "open a PR into `develop`" needs the base branch that could not be created.
  The flag exempts only the creating push: the `pull_request` rule never applied to a creation,
  every later push is gated as before, and `deletion` means the branches can never be re-created
  to reopen the window — proven on a throwaway repo with both rulesets `active` throughout.
  - `docs/sop/09-roles-and-permissions.md` carries the new JSON of record and a section on why
    the flag is `true` and what it does and does not exempt; `scripts/bootstrap-org-rulesets.sh`
    emits it in both modes, so re-running it is the repair.
  - `scripts/sop-audit.sh` measures it: a gate rule with `false` reports
    `misconfigured:<name>@<layer>` with `on_create=false (want true — #156)`.
  - `docs/sop/runbooks/new-repo-bootstrap.md` tells the reader which protection state applies
    **before step 1**, has the scaffold ride the push that *creates* `main` and `develop` (§2
    no longer pushes; §9 pushes both and sets the default branch), and drops the state-(c)
    advice to "open a PR into `develop`" on a repo that has no `develop`. Topic 01, the
    org-migration runbook and the `github-gitflow` / `new-repo-bootstrap` skills describe the
    carve-out the same way.

## [1.4.0] - 2026-09-04

Round report: [`docs/history/reports/v1.4.0-report.md`](docs/history/reports/v1.4.0-report.md).

### Added
- **The AI-review loop gains its one trigger: `review_requested` for `main-wolfpack`** (#131).
  The Admin signed exactly one candidate off at Stop 7b — *"confirm review_requested"* — so one
  is implemented and no other: nothing fires on `labeled`, no schedule is installed, and no hook
  launches a review. The producer already existed (#116 made the `needs-ai-review` label emit the
  request, and the re-request after fixes emits it again), which is why this event is the only
  candidate that covers **both halves of the loop** — the first pass and the scoped re-review —
  with one rule.
  - **`scripts/review-queue.sh` is the consumer, and it runs on the reviewer's box rather than in
    Actions**, because Codex authenticates against a ChatGPT account a hosted runner cannot hold.
    It reads the same state GitHub holds for the event — the open review request — with
    `gh search prs --review-requested=main-wolfpack --state=open`. The poll is the event's
    *transport*, not a second trigger; the command by hand stays break-glass, as `--pr`.
  - **The one-verification-pass round cap is now enforced at the trigger.** Two or more submitted
    reviews by `main-wolfpack` with no `APPROVE` at the head classifies as `cap` and is handed to
    the Admin — the cap becomes a property of the launcher instead of something trusted to a
    prompt. The other classifications are `full`, `verification` (which reuses the first pass's
    own run folder, located by the SHA pinned in its `manifest.md` — no new run id, no `mkdir`),
    `done`, and `skip` with a printed reason (a `sop-fanout` pull request, a fork head, a draft,
    or a missing, mis-branched, or dirty local clone).
  - **It launches nothing by default and never touches the loop's state.** The default is a dry
    run that prints one line per pull request plus the exact `codex exec` it would issue; `--run`
    is opt-in and holds a lock so a second review cannot start while one is in flight. It never
    merges, labels, unlabels, posts, closes an issue, or starts a third round, and running it
    unattended stays on the never-unattended list.
  - **The identity guard fails closed**, with exit code 2, when `GH_TOKEN`, `GITHUB_TOKEN`, or
    `GH_CONFIG_DIR` is set in its environment or `gh api user` is not the human — all three named,
    because a guard matching `GH_CONFIG_DIR` alone would miss the `GH_TOKEN` path.
  - **Every GitHub read fails loud rather than open.** An unreadable review history is not "no
    reviews" — swallowed, it classifies `full`, so a rate limit on a pull request that already
    had two reviews would start exactly the third round the cap exists to prevent; an unreadable
    queue is not an empty queue — swallowed, an unattended watcher reports itself healthy while
    nothing moves. Both now print the failure and exit non-zero. The live launcher fails closed
    the same way: a verification pass whose first-pass evidence pack has vanished is refused
    rather than relaunched into a directory recreated around nothing.
  - `--self-test` covers **30** fixture cases — every classification, every skip, each of the four
    identity refusals, both read failures, and the launch path — and clears the three credential
    selectors for its own fixture children, so the acceptance command passes from inside the
    reviewer's profile as well as the human's.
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
- **The audit's Invariant column accepts and annotates long-lived references, and its legend says
  what it measures** (#140, #137, #119). The column reported `gap:` for twelve open issues across
  three repositories that no merged pull request had fixed — the pull requests had **cited**,
  **deferred** or **filed** them — and those twelve rows were the only thing holding the fleet's
  drift issue open. The Admin ruled *"option 4, accept and annotate"* (2026-09-04), and this is
  that ruling.
  - **`scripts/sop-invariant-accepted.txt` is new**: one entry per line,
    `owner/repo #N — why this reference is not a fix — YYYY-MM-DD`, seeded with the twelve from
    #137 and the evidence for each. It is an explicit, checked-in list, **not** a heuristic on
    labels or body text (option 3 was not taken) — the value of every cell in this pipeline is
    that it is a measurement, and a decision somebody wrote and merged is one.
  - **Accepted is a fourth tier, not silence.** `scripts/sop-drift.sh` still parses an accepted
    `gap:`, still attributes it to its repository, and prints it in the drift issue under **"Known
    long-lived references (accepted, #137)"** with its reason and date. What it loses is only the
    power to open or hold the issue: an accepted row counts toward neither `findings` nor
    `drift_repos`, so a fleet whose only invariant rows are accepted references is clean and
    silent, and the run closes the issue.
  - **A `gap:` that is not on the list is still drift**, including one sitting in the same cell as
    an accepted issue: the list is applied issue by issue, so `gap: #190 #263 #299` with the first
    two accepted opens the issue naming `#299` alone. The 2026-08-31 failure the column exists to
    catch — a real fix merged, the issue left open and unlabelled — stays caught.
  - **The list is measured too.** An entry a run matches nothing for — its issue closed or
    labelled `fixed-on-develop`, or the referencing pull request rolled out of the 30-PR window —
    is reported as a **stale entry**, informational, in the issue body and named one by one on
    stderr (a clean run publishes no body and the workflow uploads no artifact, so stderr is the
    only place it can be read — PR141-002). A malformed line is a hard error, never a silently
    skipped entry that would leave the list looking like it worked while accepting nothing.
  - **"Stale" is only ever said about a repository the run measured** (PR141-001). An entry whose
    repository is absent from the table, or whose Invariant cell read `?`, is reported as **not
    checked this run** — a third bucket, never stale. `?` means the audit did not know, and
    deleting an entry on the strength of a failed read would turn the long-lived reference it
    protects into drift on the next successful run; the follow-up is the same as for any `?`,
    re-run the audit.
  - **`classify_cell` now sets `CELL_VERDICT` / `CELL_VALUE` instead of printing a verdict**, and
    is called plainly rather than in a command substitution: one cell can now split into an
    accepted part and a drifting part, and a subshell could return neither the split nor the mark
    the stale check reads.
  - **The legend tells the truth.** `scripts/sop-audit.sh` (rendered legend, header block and
    `check_invariant`'s contract) and
    [topic 09](docs/sop/09-roles-and-permissions.md) now say the column measures *issues a recent
    merged pull request **mentioned** with `Refs #N` and that are neither labelled
    `fixed-on-develop` nor closed*, quote the SOP's narrower prose rule beside it, and say why the
    two differ on purpose: `fixed-on-develop.yml` labels every `Refs` too, so audit and automation
    agree **by construction** (#51) — a narrower column would report gaps the workflow never had a
    chance to label. Topic 03 carries the same distinction at the invariant itself.
  - **`scripts/sop-drift.sh --self-test` grows eight cases** covering the ruling — an accepted row
    is silent, counted and listed with its reason; an unlisted row is still drift; a mixed cell
    drifts on the unlisted issue only; a stale entry is reported without opening the issue and is
    named on stderr; an unreadable or absent Invariant cell makes no entry stale; a malformed line
    is a usage error — 48 passing, no network and no token.
- **The fan-out sweep is complete, so `SOP_SWEEP_COMPLETE` is `true`** (#132) — one variable in
  `.github/workflows/sop-audit.yml`, and the header block that explains it rewritten to record
  why. While it was `false` it held two audit values, `unswept:` (a repository still carrying a
  standalone workflow instead of the caller stub) and Reviewer's `no-job` (that same standalone
  gate, which therefore makes no review request), in `scripts/sop-drift.sh`'s **pending** tier —
  scheduled work, listed but never able to open the fleet's drift issue. That was correct while
  the fan-out had not reached the fleet, and it stopped being correct on 2026-09-04.
  - **What made it true.** All 35 non-source repositories took the change from source pull
    request #127 (`b6f4089`): the 19 `develop`-defaulted ones through auto-merge between 05:02Z
    and 05:19Z, the 16 `main`-only ones merged by the Admin by hand. Each now carries the caller
    stub (the 32 private repos) or the standalone local copy (the three public ones, which cannot
    resolve a reusable workflow inside a private repository).
  - **What it means from the next run.** A repository reading `unswept:` or `no-job` has moved
    backwards — a stub replaced by a hand-rolled copy, or a fan-out reverted — and is drift like
    every other non-clean value. The pending tier is empty, which is the state it was always
    meant to reach: it metered a sweep, and the sweep is over.
  - **It moves exactly two columns.** `shadowing:` came off this switch in #128 and stays
    informational permanently (templates stay per-repo where they exist — Admin ruling,
    2026-09-03), so flipping the variable does not drop 34 rows of non-drift into the issue on
    one day. `norefs:` was never on it.
  - **The rule text moves with the variable** (PR135-001). Topic 09's "what counts as drift"
    table, its three-tier prose, its `reviewer` paragraph and the section formerly titled *"The
    pending switch, and how it flips"* now record the switch as thrown, and so does
    `scripts/sop-drift.sh`'s own header — which is the rule that script states about itself:
    change one, change the other in the same pull request, because a reader who finds them
    disagreeing has no way to tell which is lying. The **pending tier itself stays** and is
    simply empty; the next fleet-wide rollout sets the variable `false` in the pull request that
    starts it and `true` in the one that finishes it, and `--self-test` keeps both sides of the
    switch exercised so neither can rot.
- **`Templates shadowing:` is informational, permanently, and `reviewer` is a column the drift
  classifier knows** (#128) — two rules in `scripts/sop-drift.sh` and in topic 09's "what counts
  as drift", which change together by design.
  - **`shadowing:` is a reported fact, not scheduled work.** It sat on the fan-out sweep's
    `SOP_SWEEP_COMPLETE` switch, which would have turned 34 rows into drift on the day that
    switch flipped. The sweep never removed the per-repo issue and PR templates —
    `scripts/retrofit-repo.sh` says so in its own comments — and the Admin has ruled there will
    be no separate fan-out that does: *"no separate fan-out to remove the 34 repos' shadowing
    issue/PR templates"* (2026-09-03). **Templates stay per-repo where they exist**, so the
    column reports which way round each repo is, is counted as informational, and can never open
    or hold the drift issue.
  - **`reviewer` joins `KNOWN_COLUMNS`.** It was added to `sop-audit.sh` by #116 and never taught
    to the classifier, so the strict-unknown default counted its 35 `no-job` rows as drift —
    35 of the 39 findings holding issue #119 open. `Y` (and `source`) are clean; `no-job` is
    **pending on the same switch as `unswept:`**, because it has the same single cause and the
    same single fix — a repo still on the pre-#105 standalone gate, cleared by the caller stub
    the sweep installs; `pending-tag:`, `access:` and `?` are drift immediately, being a repo
    that *has* been swept and still cannot reach the reviewer.
  - Replaying the last 6.8b audit artifact through both classifiers: **39 findings across 35
    repos → 4 across 4** (`wp-website ai-review stale`, and three `invariant gap:`), with
    `pending` 69 → 70 and `informational` 33 → 67. `scripts/sop-drift.sh --self-test` grows from
    15 cases to 28, all passing.
- **The four workflow templates carry a `FAN-OUT PROVENANCE` header line, and topic 10 states the
  rule it names** (#126). `scripts/retrofit-repo.sh`'s source-PR validation tests the named PR's
  **own diff** (check 5), not just the bytes standing at its reviewed commit (check 4), so a
  template set reviewed across two pull requests has **no** valid `--source-pr` at all: #112
  reviewed all four templates and #123 then re-reviewed only the two `ai-review-gate.yml` ones,
  which left #112 failing (4) and #123 failing (5) and the fleet sweep refused on 35/35 repos with
  `identity=proven source=rejected fanout=N`. Topic 10 now says so under the evidence table, and
  names the remedy: **a header-only pull request touching every template in one diff**, taking the
  full AI-review stage — which is what this one is. Nothing below the shared-body marker changed on
  either standalone copy, the stubs' functional YAML is byte-for-byte what it was,
  `scripts/check-workflow-parity.sh` stays green, and `workflows-v1` does **not** move (a stub only
  *calls* the tag; a sweep copies the file under `assets/`). The checks themselves are untouched —
  they are the byte-identity proof the carve-out rests on, and weakening them to unblock a sweep
  would trade the proof for the convenience it exists to refuse.
- **Topic 10's rollback names the restore revision as a per-repo measurement** (#126), not a
  constant. `--restore-local-copies <good-revision>` has to be given the revision the target repo
  *actually carries*, found by hashing it: measured 2026-09-03, the live
  `.github/workflows/ai-review-gate.yml` is `assets/workflows` at **`v1.2.1` on 34 of the 35
  non-source repos** and at **`v1.3.0` on `wolfpackdata/.github`** alone. A fleet-wide restore at
  `v1.3.0` — the shape the earlier text invited — would have left that file wrong on 34 repos while
  reading like a clean restore. The section now carries the hash commands and the tell: the right
  revision dry-runs to `SKIP … (identical)`, the wrong one leaves the file in the changed set.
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
- **The audit's `ai-review` column stopped flickering: no body is piped into `grep -q` any more**
  (#133). `scripts/sop-audit.sh` reported `wolfpackdata/wp-website` as `stale: CLAUDE.md` on some
  runs and `Y` on others, minutes apart, same checkout, same credential — a false finding that
  reads exactly like a real one, and the one holding drift issue #119 open.
  - **The cause was the idiom, not the logic.** `echo "$body" | grep -q "$marker"` under
    `set -euo pipefail`: `grep -q` exits the instant it matches, so on a body larger than the
    64 KiB pipe buffer `echo`'s next write hits a closed pipe, dies with `SIGPIPE` (141), and
    `pipefail` promotes that to the pipeline's status — the `||` fires and a marker that *was*
    found is recorded as missing. Losing the race depends on scheduling, which is what made it
    intermittent. Reduced over `wp-website`'s 66 199-byte `CLAUDE.md`, ten runs returned
    `0 0 0 141 141 0 0 141 141 0`.
  - **All ten sites, not the one that was firing.** The same shape carried `.gitignore`, the gate
    workflow, both carrier workflows, the request-job marker and the `<REQUIRED …>` placeholder
    check — that last one failing *towards clean*, which is worse. Fixed strings now use bash's
    own `[[ "$body" == *"$marker"* ]]` (no subprocess at all) and patterns use
    `grep -qE … <<<"$body"` (a here-string, which is never a pipe a reader can close early).
    Only `wp-website/CLAUDE.md` is over 64 KiB in the fleet today; the workflow files are at
    41 KiB and growing, so the rest were correct by luck.
  - **`scripts/sop-audit.sh --self-test`** — a new offline mode, no forge call and no file
    written, asserting the marker checks over a body deliberately built past the pipe buffer,
    200 times each, plus the verdict table for `check_ai_review_sentence`, `doc_state` and
    `refs_from_body`. Reverting a single line to the old idiom turns it red (200 flakes out of
    200), which is the property that makes it worth having: no assertion about the *logic* could
    have caught this.
  - **…and CI runs it, along with the two self-tests that already existed and that nothing
    invoked** (PR136-001). `.github/workflows/script-self-tests.yml` runs `sop-audit.sh`,
    `sop-drift.sh` and `docs-link-check.sh` in `--self-test` on every pull request into `develop`
    or `main` — offline, no credential, no network, a few seconds of bash. This repository had no
    pull-request CI at all because a documentation workbench had no test surface; `scripts/` gave
    it one, and #133 is the proof that a self-test nothing invokes is a self-test that does not
    exist. A reintroduced pipeline now fails in front of the person who wrote it instead of at
    15:00 UTC on a Monday.
- **The fleet audit reported a file it could not read as a file that is not there** (#128). Every
  file-reading check in `scripts/sop-audit.sh` went through one helper that returned an empty
  body for a 404, a 403, a rate limit, a 502 and a dropped connection alike, so "we could not
  check" and "it is not installed" rendered as the same `N`. Measured: two of five audit runs on
  2026-09-04 reported this repo's own `Review gate` as `N` while
  `.github/workflows/ai-review-gate.yml` was present and matching on `develop` throughout — a
  false drift finding against a green fleet, which is precisely what teaches a reader to stop
  opening the drift issue. `fetch_file` is now tri-state (read / measured 404 / could not read),
  the boolean `path_exists` is gone in favour of the tri-state `probe_path` that already existed
  for the Templates column, and **`?` is the only thing an unreadable read can produce** — in
  `Review gate`, `CODEOWNERS`, `.gitignore`, `CLAUDE.md`, `AGENTS.md`, `AI-review`, `Workflows`
  and `Reviewer`. `?` is still drift, so nothing goes quiet; the row now says the true thing, and
  the true thing is "re-run the audit", not "go fix a correct file". Proved with a `gh` shim that
  forces the failure path: before the fix the `absent` and `unreadable` runs are byte-identical
  in all seven columns, after it only the `unreadable` run changes and it changes to `?`.
  - The rendered audit no longer calls its own headline a **gap** count (PR129-001). It counts
    rows that are not clean in every column, which is not the same thing now that `shadowing:` is
    informational and `unswept:` / `no-job` are pending, and the report says so and points at
    `scripts/sop-drift.sh` as the only thing that decides drift. The condition behind the number
    is deliberately left alone — teaching it the tiers would put the rulebook in two files. The
    closing "any of these is a follow-up" line drops `shadowing:`, names `?` as the one whose
    follow-up is *re-run the audit*, and says the sweep owns `unswept:` / `no-job`.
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
