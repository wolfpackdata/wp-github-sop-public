# 10 — AI Review

**The reviewer is the model that did not write the code.** An implementer signing off on its
own work proves nothing, so this SOP adds one stage no implementer can perform: the **AI
Reviewer** — Codex, through its native GitHub review — reads a pull request cold and reports
findings it can demonstrate. Its verdict never satisfies the `main` gate
([roles & permissions](09-roles-and-permissions.md)). This is not a second opinion bolted onto
the end of a PR; it is the only structural pre-merge check the `develop` self-merge model has.

## When a review is required

**A review is required before merge on every risk-tiered `develop` PR — auth, data migration,
security, release tooling, and anything that edits CI, rulesets, or the SOP/skills that other
agents obey — and on every `develop` → `main` release PR; everywhere else it is optional and
advisory.**

| PR | AI review | Why |
|---|---|---|
| **A risk-tiered `develop` PR** — one that touches **auth**, **data migration**, **security**, **release tooling**, or edits **CI**, **rulesets**, or **the SOP / skills that other agents obey** | **Required** before merge. The Admin may additionally require a human reviewer. | These are the changes where a bad merge is expensive or invisible. SOP and skill edits are in the tier because they change what *every* later agent does. |
| **Every release PR** (`develop` → `main`) | **Required** before merge. | Codex **is** the "external review" the [release runbook](runbooks/release.md) has always demanded. The **Admin's approval stays separate** and is the one that satisfies the ruleset — the review precedes it and never substitutes for it. It is also the **only review that sees the whole `main...develop` range** — per-PR reviews are diff-scoped, and a defect between correct diffs (#156) has no diff to review — so the **merge waits for its verdict** (#148). And it is not the first gate: **before the Admin signs off, every runbook and script the release range touched is exercised end to end on the live configuration** — with a throwaway-repo bootstrap under the `active` org rulesets when the round touches rulesets, org configuration, the bootstrap runbook or the workflow templates (#156); see the [release runbook](runbooks/release.md). |
| **Everything else** | **Optional / advisory.** | Request it when the diff is large or the implementer is unsure. Outside the tiers a `develop` PR still self-merges on the local/CI gate ([commits & PRs](02-commits-and-prs.md)). |

> **The tiers are about what the diff touches, not how big it is.** A one-line edit to a
> ruleset JSON or to a skill's instructions is risk-tiered; a 900-line refactor of a report
> renderer is not.

**One named exception:** a risk-tiered PR that is a **byte-identical fan-out** of a template set
already reviewed and merged in `wp-github-sop` **inherits** that review instead of opening its own
— [the carve-out](#the-byte-identical-fan-out-carve-out) below states the evidence it must carry,
what voids it, and how it merges. It stays risk-tiered; only the *second* review is skipped.

## The review loop

```
PR opens with needs-ai-review ─► Codex reviews it (chatgpt-codex-connector, in OpenAI's cloud)
                              ─► Claude answers every finding on the PR
                              ─► after every push: comment `@codex review`
                              ─► the gate reads the verdict at the head SHA ─► merge
```

The loop is identical from a local session, a cloud session and a phone: no step needs a
particular machine. Step by step: the [AI-review runbook](runbooks/ai-review.md).

1. **Open the PR with the label.** The label is what makes the gate hold the merge; the review
   itself starts when the PR opens or a draft is marked ready.

   ```bash
   gh pr create -R "$REPO" --base develop --label needs-ai-review --title "…" --body-file body.md
   ```

2. **Answer every finding, on its own thread** — `fixed` (naming the commit), `rejected` (saying
   why the failure scenario does not hold) or `deferred` (linking the issue) — then resolve the
   thread. A finding that is not fixed goes to
   [the Admin's override](#when-the-admins-written-override-is-the-way-through), not to another review. The app does not resolve its own threads, and the gate does not read them.
3. **After every push, comment `@codex review`.** Nothing re-reviews on a push. The verdict is
   pinned to a commit, so every push makes it stale and returns the gate to pending.
4. **Read the gate, not the label.** The label stays on through the merge; the check
   `needs-ai-review must be clear` says whether the stage is done.

The skills that carry the implementer's half are the private-repo plugin's **`github-gitflow`** and
**`codex-review-response`**. No hook is part of this loop: its controls are the gate, the
rulesets and the app's own identity.

### What clears the gate

For a PR carrying `needs-ai-review`, the gate reads the app's summary comment — one per PR, edited
in place, with a hidden `<!-- codex-review-state:v1 {...} -->` marker — and publishes `success`
when **all four** hold:

1. the comment is the app's — `user.type == Bot` **and** `performed_via_github_app.slug ==
   chatgpt-codex-connector` (anyone can type the marker; only the app can post as the app);
2. `code_review.status == completed`;
3. `code_review.commit_sha` equals the PR head SHA;
4. `code_review.has_unresolved_findings` is `false`.

Anything else leaves the status **pending**: no app comment, an unparseable or unknown-version
marker, two app comments that disagree, or a failed read.

- **The gate never writes the label.** Its token can read the PR and nothing more.
- **The parser lives in the workflow** and is exercised by
  [`scripts/check-codex-verdict.py`](../../scripts/check-codex-verdict.py) `--self-test` on
  every pull request; `--pr <owner/repo> <N>` runs it against a live PR.
- **Carriers need `issue_comment: [created, edited, deleted]`** so the gate re-reads the verdict
  when the app edits its comment. A carrier without it still reads the verdict on every
  `pull_request` event, so it fails closed — the clear waits for the next push or label
  change. GitHub runs `issue_comment` workflows from the default branch's copy of the carrier.

### When the Admin's written override is the way through

The override is a comment on the PR, after which the Admin takes the label off:

```bash
gh pr comment <N> -R "$REPO" --body "Admin override: <reason>"
```

| Case | Why no native verdict clears it |
|---|---|
| **A rejected finding** | The implementer never argues a finding away with the model that raised it. State the reason on the thread and hand it to the Admin. |
| **A P2 filed or accepted instead of fixed** | A P2 does not block by [severity](#severity-rubric), but the gate reads one flag — any unresolved finding — and cannot see severity. |
| **A PR that edits the review rules** | Codex reads its rules from the PR's own head, so a PR that changes any `AGENTS.md` or `AGENTS.override.md`, or adds or removes a `Code Review Rules` heading, never clears natively. The match is on the whole file on purpose: narrowing it needs contents no carrier's token can read. |
| **No review ran** | The app is down, or the PR has to merge without one. |

**Until #214 changes the gate, a [break-glass](#break-glass--the-local-review) `APPROVE` by
`main-wolfpack` also clears a PR that edits the review rules, or one the app could not review.**
After #214 the override is the only path for a PR that edits the review rules.

## Break-glass — the local review

**Use it when the cloud review is down, when the Admin wants a deep audit, or, until #214, for a PR
that edits the review rules. It is never the ordinary route, and it gets no new features.** The
commands are [runbook §5](runbooks/ai-review.md#5-break-glass--the-local-review).

| Invocation | Where its findings go | What it does to the gate |
|---|---|---|
| `codex exec -p review` on a machine with the `review` profile | A submitted PR review, plus the [run folder](#the-handoff-contract) | An `APPROVE` takes the label off, which clears the gate, **until #214**. After that it clears nothing. |
| `codex exec --cloud` | Back to the caller, never to the PR | Nothing |

After #214 a break-glass review leaves findings only; the gate clears on a later native review or
on the Admin's written override. Commenting `@codex review` is not break-glass: it is the native
review, posted by the app.

- **The run folder is created first, by the requester.** `-C "$RUN"` needs the directory to exist,
  and the reviewer's sandbox is rooted at it.
- **`codex exec` is the non-interactive form**, and `< /dev/null` keeps it from blocking on stdin.
  Never script interactive `codex -p review`.
- **The prompt text is owned by
  [`wp-codex-sop`](https://github.com/wolfpackdata/wp-codex-sop-public)`/skills/wp-independent-review`**;
  this topic fixes only the shape around it.
- **It ends in a verdict, submitted as one GitHub PR review.** `REQUEST_CHANGES` when a P0 or P1
  is open, `APPROVE` when none is. A bare comment has not ended it.
- **It can execute only what its sandbox can reach.** On Windows that is a **machine-scope**
  toolchain; the install rule and the probe that checks it (`Verify-CodexSetup.ps1 -Envelope`) are in
  [`wp-codex-init`](https://github.com/wolfpackdata/wp-codex-init-public) `docs/01-install-and-paths.md`.
  **When its checks were static-only, the summary says so and says why.**
- **One full pass and one scoped re-review, then the Admin.** The re-review covers the P0/P1
  dispositions only, in the same run folder. There is no third round.

### Who a break-glass review posts as

**`main-wolfpack`**, the `review` profile's own account: org member, team `ai-reviewers`,
**triage** and nothing more, so it cannot push, merge or change settings. Its token lives in a
`GH_CONFIG_DIR` of its own and never displaces a human's credential. The account is retired at
cutover; a break-glass review then posts nothing to GitHub, and the implementer carries its
findings to the PR.

The account names the credential and the text names the agent, so both are required:

| What | Marker |
|---|---|
| Every comment, review body and inline comment | **`[codex]` prefix** |
| The summary, additionally | **`produced by Codex · run <run-id>`** |
| Issues it files | **`[Codex Review]` title prefix**, reserved for it |

On GitHub the marker is a prefix; in Notion it is a ` [codex]` suffix.

### The request job

The gate workflow's `request-review` job still turns the label into a review request to
`main-wolfpack`. **The request is an assignment for the break-glass route: it blocks nothing,
nobody has to act on it, and #214 removes it.** Until then:

- It fires on `labeled` with `needs-ai-review`, and on `opened` / `reopened` when the label is
  already there; never on `unlabeled` or `synchronize`, on a `sop-fanout` PR, on a fork PR, or
  for the PR's own author.
- It asks at most once per (PR, head SHA). A scoped re-review is re-requested by hand.
- It fails loud on a 422, naming the cause: `main-wolfpack` must already read the repo through the
  `ai-reviewers` team.
- **It cannot touch the gate's verdict**: separate `if:`, separate `concurrency:` group, and
  `pull-requests: write` with no `statuses` scope. A caller stub therefore declares
  `pull-requests: write`; one left on `read` still gates correctly and 403s on the request.

### `scripts/review-queue.sh` — one pull request, by hand

`scripts/review-queue.sh --pr <owner/repo>#<N>` classifies one pull request for a break-glass
review and prints the exact run folder and invocation; `--run` launches it. **`--watch` is
retired**: the native review needs no machine polling a queue. Name the PR with `--pr`; the
unscoped queue lists every labelled PR, because the request job asks for all of them.

- **It launches nothing by default**, and never merges, labels, comments, closes an issue or
  touches `main`.
- **It refuses a third round.** Two submitted reviews with no `APPROVE` at the head is `cap`, and
  goes to the Admin.
- **It fails loud, never open.** An unreadable review history is not "no reviews" and an unreadable
  queue is not an empty one; both exit non-zero. Every skip prints its reason.
- **A verification pass creates nothing.** It runs in the first pass's folder — the one whose own
  fields name the same repo, PR and reviewed SHA — and refuses when there is not exactly one, or
  when its findings or response file is missing.
- **It runs as the human**: it exits 2 if `GH_TOKEN`, `GITHUB_TOKEN` or `GH_CONFIG_DIR` is set, or
  if `gh api user` is not `ryan-wolfpack`.
- **`--run` holds a lock** under `~/.wolfpack/review-queue/` for the whole review, and reads the
  diff from a clean trusted clone on the PR's branch; anything else is a skip.

## What blocks a merge

**An open P0 or P1 finding blocks the merge — the implementer fixes it, or the Admin overrides
with a stated reason written in the PR.**

- **The stage is enforced; the severity judgement is not.** A required status check —
  `needs-ai-review must be clear`, published by the reusable
  [`.github/workflows/ai-review-gate.yml`](../../.github/workflows/ai-review-gate.yml), which
  every repo reaches through one of the three
  [carriers](#how-the-fleet-carries-the-gate--one-reusable-workflow-three-carriers) — stays
  **pending** while `needs-ai-review` is on the PR, until [the native verdict](#what-clears-the-gate)
  clears it at the head SHA or the label comes off.
- **The implementer never removes the label**, whatever the findings say. Only the Admin does, with
  a written override; until #214, so does `main-wolfpack` when it submits a break-glass `APPROVE`.
- **No AI verdict is a merge approval.** Neither the app's clean review nor a break-glass `APPROVE`
  satisfies the `main` ruleset or stands in for the Admin's approval ([Independence](#independence)).
- **A clean verdict is not ["review passed"](#review-passed).** Whoever merges also checks that
  every P2 was disposed of.
- **Pending, never failed** (#97). The workflow's job concludes `success` unless the PR uses a
  [closing keyword](#a-closing-keyword-fails-the-gate); the gate state lives in a **commit status**
  on the head SHA. A pending required check disables the merge button exactly as well as a failing
  one, sends no failure mail, and does not lie about the workflow's own outcome.
  - **The review-stage state is never `failure` or `error`.** The one `failure` the gate publishes
    is a true statement about the PR: a closing keyword in it.
  - **The job that publishes it is named `publish-gate-status`, not the context.** The status
    context is what the ruleset requires; the two must not compete.
  - **A run of this workflow that concludes `failure` is a real defect** — the context did not
    land in the state the job intended, or the token could not write it — or the PR uses a
    closing keyword, which the annotations name. Do not merge past it.
- **Fork PRs fail closed.** GitHub issues a read-only token for a `pull_request` event from a fork
  whatever the caller's `permissions:` block says, so the status cannot be published, the required
  context is *expected and never reported*, and the merge is blocked. Push the branch to the
  repository itself and open the PR from there. (`pull_request_target` carries write permission and
  is a well-known footgun; not worth it for a fleet with no fork traffic.)
- <a id="a-closing-keyword-fails-the-gate"></a>**A closing keyword fails the gate** (#144). On
  every run, label or no label, the gate reads the PR's **title** and **body** live, and its
  **commit messages** when the base is the default branch (the only base where GitHub acts on
  them). A closing keyword against an issue (`close`, `fix`, `resolve` and their `-s` / `-d` /
  `-es` / `-ed` forms, followed by `#N`, `owner/repo#N` or an issue URL) turns the required
  context to `state: failure` and fails the job, with an annotation naming each line. Nothing is
  stripped first, so a keyword inside a code span or a quote still trips it: write an example
  as `#N`, cite a real issue as `Refs #N`, then edit the PR, and the `edited` trigger re-runs the
  gate. This is the server-side half of [topic 02's ban](02-commits-and-prs.md#pull-requests):
  the body is not part of the reviewed diff, so neither the reviewer nor a hook is the control.
  The scanner lives inside the workflow and is exercised by
  [`scripts/check-closing-keywords.sh`](../../scripts/check-closing-keywords.sh) `--self-test` on
  every pull request. A carrier without `edited` in its trigger list still scans on every push
  and label change, but misses a body reworded in between until the next one.
- **No hook is a control here.** A hook runs on one machine and is trusted by the process it is
  meant to constrain. The forge gates merges and the sandbox gates writes.
- **The check must be marked required per repo, in both rulesets** — `sop-develop` and
  `sop-main`, since a release PR takes the review too and the gate is what makes skipping it
  visible ([roles & permissions](09-roles-and-permissions.md#three-protection-states--know-which-one-you-are-in), #69).
  Until it is, the workflow reports and blocks nothing — a green tick nobody is gated on. On
  `main` the Admin's release bypass could technically override a **pending** check — which is why
  the release discipline says never merge until the gate is green
  ([release runbook](runbooks/release.md)).
- **Rolling it out is two halves, and the order is not optional — carrier first, then ruleset.**
  A repo runs the gate by carrying a **carrier** at `.github/workflows/ai-review-gate.yml`: a
  caller stub from
  [`assets/workflows/ai-review-gate.yml`](../../assets/workflows/ai-review-gate.yml) if it is
  private, a standalone copy from
  [`assets/workflows-local/ai-review-gate.yml`](../../assets/workflows-local/ai-review-gate.yml)
  if it is public
  ([the three carriers](#how-the-fleet-carries-the-gate--one-reusable-workflow-three-carriers)).
  **This repo runs its own reusable file by local path** (#52, #105). Across the fleet the
  carrier rides the retrofit tooling — teaching
  [`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) to install workflow templates lands
  with the labeling workflow in #51, because both need the same new capability; that
  script *derives* which of the two shapes a repo gets from the repo's own visibility. The
  ruleset half is the **Admin** running
  [`scripts/bootstrap-org-rulesets.sh`](../../scripts/bootstrap-org-rulesets.sh)
  `--repo <owner/repo>`, which emits the `required_status_checks` rule. **Require the check in a repo that does not yet carry a carrier and every merge blocks**
  on a check that is *expected and never reported*
  ([roles & permissions](09-roles-and-permissions.md#the-two-rulesets)).
- **Both halves are measured, separately, by
  [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)**: the **Review gate** column says whether
  a carrier is installed, and the **Rulesets** column's `nogate` says the check is not
  required. They are kept apart on purpose — a single verdict would hide which half is missing,
  and the order they are fixed in is not optional. A third column, **Workflows**, says *which
  carrier* and whether it has drifted: `stub` · `copy` · `source` · `unswept:` (still on the
  pre-#105 full copy, which every repo reads until the sweep runs) · `drift:` (it calls the
  source and is not the stub template — a repo running its own edition of the caller). Presence
  alone can never see that last one, which is why the shape is measured and not assumed.
- **An Admin override is also how a risk-tiered PR merges without the review at all** — same
  escape hatch, same requirement that the reason be written in the PR.
- **Exactly one named exception exists to the stage itself** — [the byte-identical fan-out
  carve-out](#the-byte-identical-fan-out-carve-out), where the review being cited already
  happened on those exact bytes. It is an *inherited* review, not a waived one.

### How the required context resolves — the newest status wins

**The gate publishes its required context as a COMMIT STATUS, not as a check run.** That is a
measurement, not a preference (#122).

**A check run belongs to a check suite, and the Checks API gives the caller no say in which one.**
GitHub binds an API-created check run to the app's **existing** suite for that head SHA. Measured
on [#123](https://github.com/wolfpackdata/wp-github-sop-public/pull/123): the gate's second workflow run
POSTed a **brand-new** check run and GitHub filed it under **run 1's** check suite, not its own.
A PATCH does the same thing for the same reason.

**And GitHub resolves a required status check against the newest run of the workflow that produces
it** — not against the newest check run of that name on the commit. The gate fires on five events,
so `labeled` / `unlabeled` mean it routinely runs two or three times on one head SHA, each run in
its own check suite. From the second run on, the gate's own newest run published nothing the
ruleset could see, and the rule evaluation recorded:

```
Required status check "needs-ai-review must be clear" is expected.
```

So neither *"PATCH the one check run"* nor *"POST a fresh check run every run"* can work: only
Actions' **own job check runs** land in their run's suite, which is why the pre-#97 job-name gate
satisfied the ruleset (#98 is the control) and why the Checks-API design never could.

**A commit status has no suite.** Statuses resolve per `(commit, context)`: the **newest status
for a context is the one that counts**, whichever workflow run wrote it. That is exactly the
semantics this gate needs, it is the mechanism every pre-Checks-API CI system used, and it keeps
every property #97 was written for — `pending` blocks the merge as firmly as a failure, it is
true, and it sends no failure mail. What it gives up is the check run's output panel, which is why
the status carries a `target_url` to the run that wrote it and the run writes a job summary.

**The job asserts what it wrote is what counts.** After publishing, it re-reads the newest status
for the context and fails loud unless that is the status it just wrote, in the state it intended.

**Reading it back yourself, on any PR:**

```bash
HEAD="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
gh api "repos/$REPO/commits/$HEAD/statuses?per_page=100" \
  --jq '.[] | [.context, .state, .id, .created_at] | @tsv'    # newest first
gh api "repos/$REPO/commits/$HEAD/status" --jq '.state'       # the combined state
```

The rule suite for the push is the after-the-fact proof, and it is the check nobody was running:

```bash
gh api "repos/$REPO/rulesets/rule-suites?ref=refs/heads/develop" \
  --jq '.[] | [.id, .result, .after_sha[0:8]] | @tsv'
gh api "repos/$REPO/rulesets/rule-suites/<id>" \
  --jq '.rule_evaluations[] | [.rule_type, .result, .details] | @tsv'
```

`result: pass` with `required_status_checks: pass` is a merge that satisfied the gate.
`result: bypass` with `required_status_checks: fail` is a merge the **Admin bypass** admitted —
which is a different fact, and a reportable one.

#### A merge refusal is a signal to fix the gate, never to route around it

**If `gh pr merge` refuses a pull request whose checks all look green, the gate is broken. Fix the
gate.** Diagnose it with the two reads above; the refusal is enforcement of a real, unsatisfied
requirement, not a `gh` quirk.

**Never merge past it through the REST endpoint.** `PUT /repos/{owner}/{repo}/pulls/{n}/merge`
succeeding where `gh pr merge` refused does not mean the requirement was satisfied — it means the
`OrganizationAdmin` bypass actor admitted the merge. GitHub records that as `result: bypass` with
`required_status_checks: fail`, and it is **materially the same act as `--admin`**; the only
difference is that `--admin` says so out loud.

**If a merge genuinely must proceed before the gate is fixed, it takes a written Admin override in
the PR body** (`Admin override: <reason>`, the same escape hatch as everywhere else in this topic)
**and the rule-suite id recorded wherever the work is being tracked.** A bypass nobody wrote down
is indistinguishable from a gate that worked.

### How the fleet carries the gate — one reusable workflow, three carriers

**The logic of both SOP workflows lives in exactly one place: `wp-github-sop`, as reusable
`on: workflow_call` workflows.** Changing the gate is one edit in one repo plus moving one tag,
not one pull request and one review per repo.

A repo does not carry the logic. It carries a **carrier**, and there are exactly three:

| Carrier | Who has it | What it is |
|---|---|---|
| **Local-path caller** | `wp-github-sop` only | [`.github/workflows/ai-review-gate-source.yml`](../../.github/workflows/ai-review-gate-source.yml) and its labeler twin, calling `./.github/workflows/<file>.yml`. **Never pinned to the tag** — the source repo runs the version in the branch under test, so a PR that changes the gate is gated by the gate it is changing. That is the only pre-tag test a gate change gets. |
| **Caller stub** | every **private** repo (32 today) | A copy of [`assets/workflows/<file>.yml`](../../assets/workflows), pinned `uses: wolfpackdata/wp-github-sop-public/.github/workflows/<file>.yml@workflows-v1`. |
| **Standalone copy** | the three **public** repos — `setmaster`, `wp-website`, `wolfpackdata/.github` | A copy of [`assets/workflows-local/<file>.yml`](../../assets/workflows-local), carrying the logic itself, with **no `uses:` of any kind**. |

[`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) **derives** which of the two fleet
shapes a repo gets from `gh repo view --json visibility`, and treats a visibility it cannot read
as a hard error rather than a default; `--stubs` and `--local-copies` are the recorded overrides.

#### The public-repo exception — recommendation J, and why it is forced

**A public repository cannot resolve a reusable workflow in a private one.** Measured 2026-09-03
on `wp-website`: the run fails to start, verbatim `Invalid workflow file … workflow was not
found`, at both a branch ref and a tag ref, while the identical `uses:` line at the identical
refs succeeded from the private `wp-codex-init`, and a **local**-source control in `wp-website`
itself also succeeded. Two controls, one varying factor: the caller's visibility. Setting the
source's Actions access level to `organization` does not help, because the constraint is about
the *caller* being public, not about who is allowed in.

So the three public repos keep the logic. Three consequences, all of them costs, all of them
accepted deliberately:

- **A gate change reaches them by a sweep, not by a tag.** Moving `workflows-v1` does nothing for
  a repo that carries the logic rather than calling it. They are re-rolled with
  `scripts/retrofit-repo.sh <repo> --local-copies`, which is a real fleet write on three repos
  and takes the [fan-out carve-out](#the-byte-identical-fan-out-carve-out) like any other.
- **The logic now lives in two files, and two files drift.** That is the failure this design
  exists to remove, so it is held shut mechanically:
  [`scripts/check-workflow-parity.sh`](../../scripts/check-workflow-parity.sh) proves each
  `assets/workflows-local/*.yml` is byte-identical to its `.github/workflows/*.yml` below a
  shared-body marker, and `retrofit-repo.sh` **refuses to run at all** when it fails — before it
  clones anything, because a sweep is the worst possible time to discover it. Above the marker
  the two files differ in exactly one thing: `workflow_call` versus the real trigger list.
- **The exception is three repos and it stays three repos.** Every repo added to it doubles the
  blast radius of a drift nobody notices. A repo that could be private should be private.

> **A public repo's local copy is a plain job workflow — never a local-path `uses:`.** There is
> nothing local to call: the logic is in `wp-github-sop`, which the public repo cannot reach at
> all. A local-path caller would only work if the public repo also carried the reusable file,
> which is two files where one will do.

#### The ref policy — `workflows-v1`, and who moves it

**Every stub pins the tag `workflows-v1`. Never `@develop`, never `@main`, never a SHA.**

- **Never a branch.** A branch ref pushes every commit on `develop` straight into 32 repos' merge
  gates the moment it lands — no staging, no proving ground, and no single act to undo.
- **Never a bare SHA in a stub.** A SHA is unmovable, so a gate fix would once again be 32 pull
  requests, which is the problem this replaced.
- **A moving tag is the compromise, and the movement is the control point.** One deliberate act,
  by one role, at a moment of that role's choosing.

**Only the Admin moves it**, and only after the change has merged to `develop` and been exercised
on `wp-github-sop`'s own pull requests through the local-path caller. Moving it is a **force
update** — the tag already exists and points somewhere else — which is why the ruleset below
blocks a plain update and admits a forced one from the Admin alone:

```bash
# Admin only. Move the fleet onto a merge commit that is already on develop and already proven
# on this repo's own PRs.
git fetch origin --tags
git tag -f -a workflows-v1 <merge-sha> -m "workflows-v1 -> <merge-sha> (#<issue>)"
git push origin -f refs/tags/workflows-v1
```

**A staged rollout is possible because the tag is not the only ref a stub can carry.** To try a
change on a few repos before the fleet, cut a second tag (`workflows-v1-next`), point those
repos' stubs at it by hand, watch a real PR gate in each, and only then move `workflows-v1`. The
staging is manual and deliberate on purpose: an automatic canary would need its own sweep.

**The tag is protected by a repository ruleset.** `sop-workflow-tags` targets `refs/tags/*`
(pattern `workflows-v*`), is `active`, and carries `deletion` and `non_fast_forward` — so the tag
cannot be deleted or plainly re-pointed by anyone — with the **Admin as the sole bypass actor**,
which is what leaves the forced update above possible for exactly one role. It is
**repository configuration**, so creating or changing it is a risk-tiered act with the same
ceremony as any other ([roles & permissions](09-roles-and-permissions.md)). The tag and the
ruleset are created at the merge of the PR that introduces them.

#### Rollback — two moves, in this order

A bad gate reaches 32 repos the instant the tag moves. Undoing it is two moves and neither is a
sweep:

1. **Move the tag back**, with the same force-update command, to the previous merge SHA. That is
   the whole rollback for the 32 private repos: the next workflow run on every one of them
   resolves the old bytes. Nothing is pushed to any of them.
2. **Re-roll the three public repos**, which the tag does not reach:

   ```bash
   scripts/retrofit-repo.sh wolfpackdata/<public-repo> --restore-local-copies <good-revision>
   ```

   `--restore-local-copies` reinstalls `.github/workflows/` from the standalone copies as they
   stood at that revision, byte-identical and LF-normalized, and touches nothing else. It prefers
   `assets/workflows-local/` at that revision and falls back to `assets/workflows/`, so it
   restores standalone copies at a revision from either side of #105.

   **`<good-revision>` is per repo, and it is measured rather than assumed.** The right revision is
   the one whose `assets/workflows*` bytes the target repo *actually carries* — established by
   hashing it, never by reaching for the newest tag. Measured 2026-09-03 across the 35 non-source
   repos, the live `.github/workflows/ai-review-gate.yml` is `assets/workflows` at **`v1.2.1` on 34
   of them** and at **`v1.3.0` on `wolfpackdata/.github`** alone, which a later refresh moved on:

   ```bash
   # what the repo carries, LF-normalized, against a candidate revision
   gh api -H "Accept: application/vnd.github.raw" \
     "repos/wolfpackdata/<repo>/contents/.github/workflows/ai-review-gate.yml" | tr -d '\r' | sha1sum
   git show <revision>:assets/workflows/ai-review-gate.yml | tr -d '\r' | sha1sum
   ```

   A single fleet-wide `--restore-local-copies v1.3.0` would therefore have left
   `ai-review-gate.yml` **wrong on 34 repos** while reading like a clean restore. The dry run says
   which it is, out loud: the right revision reports `SKIP … (identical)` — a zero-byte diff against
   the live file — and the wrong one leaves that file in the changed set. So `--dry-run` first, per
   repo, and read which of the two you got.

**Undoing the stub design itself** — not a bad gate, but a decision to abandon carriers — is
`--restore-local-copies <pre-#105 revision>` across the fleet, which puts every repo back on a
full local copy. That is a fleet write and takes a fleet write's authorization.

### A retrofit PR is risk-tiered by construction, and nothing about it is exempt

**Every PR [`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) opens is a risk-tiered
PR. There is no exempt subset.** Look at what it writes: `.github/workflows/` is **CI**;
`.github/CODEOWNERS` is **repository configuration**; `AGENTS.md`
and `CLAUDE.md` are **the instructions every later agent obeys**. Those are the tiers named in the
table above — all three of them, in one PR, in every repo it touches. The only other file it can
write is the `.code-review-runs/` line in `.gitignore`, and that never opens a PR on its own
([the handoff contract](#the-handoff-contract), ruling R-0.4), so it can never be the whole of a
diff.

So the rule is stated positively rather than as a carve-out list:

- **The tier is computed, not declared.** The script classifies its own changed-path set every
  run and writes the result — with the paths that produced it — into the PR body's `## Risk tier`
  section and into its machine-readable `risk=` field. Nothing in it may state a tier it did not
  derive from the diff; that is what made the earlier `low` hard-coding a bug (#45).
- **The retrofit script merges only what the carve-out already licenses — and never into `main`.**
  It may enable **GitHub auto-merge on a fan-out PR into `develop`**, and only when two conditions
  hold *together*: **byte-identity is proven**, and **`--source-pr` names the reviewed, merged
  source** ([the carve-out](#the-byte-identical-fan-out-carve-out)). It **lists** the `main`-only
  repos' PRs and merges none of them. Any PR not proven identical — one hand edit, one conflict
  resolved, one path off the template set — gets `needs-ai-review` and stops, exactly as before.
  **The reasoning is the measurement:** the review of those bytes already happened at the source,
  where the reasoning was; re-running it on the 35th copy is ceremony that guarantees the queue
  never clears — one sweep left its PRs sitting open, and the next merged 34 of them under 34
  written Admin overrides.
- **#45's finding is preserved, not reversed.** What #45 caught was a script **self-certifying its
  own risk tier** — declaring `low` on a diff it had never classified. That stays a bug, and the
  tier stays **computed from the changed-path set every run** (the bullet above). The narrowing is
  about a **proven-identical** diff, not a **declared-low** one: the script asserts nothing about
  risk: it demonstrates that these bytes equal those bytes and cites the PR where a reviewer read
  them. Proof it can be held to, in place of a judgement it was never entitled to make.
- **This is the rule; the behaviour is not implemented yet.** Both scripts carry the narrowed rule
  in their headers and still open every PR with `needs-ai-review`. The rule lands first on purpose
  — a script that merges under a rule the SOP has not stated is precisely the shape of #45.
- **The trivial-edit carve-out still applies to the *issue*, and only to it.** A retrofit PR
  legitimately has no backing issue ([branch model](01-branch-model.md#exceptions-audited-not-ad-hoc));
  that carve-out has never reached the review stage, here or anywhere.
- **A sweep of non-identical diffs still ends in open PRs.**
  [`scripts/retrofit-all.sh`](../../scripts/retrofit-all.sh) across thirty repos leaves a PR open
  wherever the carve-out does not apply — a diff that is not byte-identical, awaiting its own
  review — and wherever the repo is `main`-only and the Admin's merge is the remaining step. That
  is the finished state of *that* sweep, not a stalled one.
- **The ordinary escape hatch is unchanged and unwidened:** an Admin override written in the PR
  ([above](#what-blocks-a-merge)), per PR, with a reason. There is no standing override for
  retrofits — and the fan-out carve-out is not one, because it waives no review: it cites a review
  that happened, on those exact bytes, in a merged PR anyone can open.

### The byte-identical fan-out carve-out

**A fan-out PR whose changed set is byte-identical to a template set whose own review *passed* in
[`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public) inherits that review
and opens no review stage of its own.** It is still a risk-tiered PR — the tier is what the
diff *touches*, and copying `CODEOWNERS` into a repo touches repository configuration wherever it
lands. The carve-out says something narrower, and only about *where the review happened*: it
happened at the source, on these exact bytes, and running it again on a copy produces no
information a reviewer did not already give.

**A named exception, not a general escape.** It exists because one sweep opens one identical,
risk-tiered diff in every repo.

#### The evidence the PR must carry

A fan-out PR claims the carve-out **in its body**, or it does not have it. Three things, all
machine-checkable:

| Evidence | What it is |
|---|---|
| **The source PR** | The `wp-github-sop` PR number where this exact template set was reviewed and merged — supplied as **`--source-pr <N>`**, with the **source SHA the review was pinned to** (`commit_id` on a review object, `commit_sha` in a native verdict), both written into the PR body. A source is a PR that is **merged**, in **`wp-github-sop`**, whose stage [**review passed**](#review-passed), **on the exact commit whose bytes are being copied**. Unmerged, elsewhere, never reviewed, merged over an open P0/P1 under an Admin override, or reviewed at one commit and merged with later template bytes at another — none of those is a source. |
| **The template path(s)** | Every path in the changed set, each named against the template it was copied from. A changed path with no template behind it voids the claim. |
| **The proof of byte-identity** | A **normalized-bytes** comparison of every changed file against its template, **LF/CRLF-safe**: line endings are normalized before hashing, and nothing else is. A Windows checkout makes a naive `cmp` disagree with a correct one, so the normalization is stated rather than assumed. **What gets hashed depends on how the file is produced** — the three cases below; a changed file that fits none of them voids the claim. |

> **The script reads "passed" from either review.** `scripts/retrofit-repo.sh` accepts a source PR
> whose merged head carries `main-wolfpack`'s `APPROVE`, or a clean native verdict that passes
> [the gate's four checks](#what-clears-the-gate). On the native path it also refuses a source that:
>
> - edits the review rules (any `AGENTS.md` or `AGENTS.override.md`, or a `Code Review Rules`
>   heading), exactly as the gate does;
> - carries a written Admin override, or did not have `needs-ai-review` on when it merged. A native
>   clear leaves the label on, so a missing label is the shape of an override;
> - got its verdict after the merge, for example from a later `@codex review`.
>
> A `CHANGES_REQUESTED` that is `main-wolfpack`'s latest verdict refuses the source whatever the
> native verdict says, until #214. Anything the script cannot read is a refusal, and the fan-out PRs
> then take the full stage.

> **"Normalized" means line endings, and only line endings.** Not whitespace, not a trailing
> newline, not "semantically the same YAML". The moment normalization starts forgiving a
> difference a human made, the proof stops proving anything.

**One source PR has to cover EVERY template the sweep copies.** Check (5) in
[`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) tests the source PR's **own diff**, not
merely the bytes standing at its reviewed commit — so after any pull request that changes one
template, the next fan-out's `--source-pr` must name a pull request whose reviewed diff touched
**every** template that will be copied. When two pull requests split the set, neither one is a
source any more: [#112](https://github.com/wolfpackdata/wp-github-sop-public/pull/112) reviewed all four
workflow templates and [#123](https://github.com/wolfpackdata/wp-github-sop-public/pull/123) then
re-reviewed only the two `ai-review-gate.yml` ones, which left #112 failing check (4) — its
templates moved on after its review — and #123 failing check (5) — its review never read the two
`fixed-on-develop.yml` templates. Every repo in the fleet came back `source=rejected fanout=N`.

**The sanctioned way to re-establish one source is a header-only pull request** that touches every
template in the set in a single diff — above the shared-body marker on a standalone copy, in the top
comment block on a caller stub — and that takes the full AI-review stage and merges. It changes no
behaviour: the functional YAML is byte-for-byte what it was, `scripts/check-workflow-parity.sh`
stays green, and the `workflows-v1` tag does **not** move (the stubs only *call* the tag; what a
sweep copies is the file under `assets/`). What it does change is provenance — it becomes the one
pull request whose review covers the whole set, and the fan-out has a source again. Relaxing check
(4) or check (5) is not the alternative: they are the byte-identity proof this carve-out rests on,
and a carve-out that inherits a review of bytes nobody read is not a carve-out.

**Three kinds of changed file, three proofs.** A whole-file hash is the right test for a literal
copy and the wrong one for a rendered file or an appended line, so the proof states which case
each path is in — and the template set below is not all one case:

| Case | The files | What is compared |
|---|---|---|
| **Literal copy** | `assets/workflows/*` stubs and `assets/workflows-local/*` standalone copies, a `CODEOWNERS` carrying no placeholder, and the `.github/` issue and PR templates **where they still travel** — into `wolfpackdata/.github`, and out of the repos that still hold a shadowing local copy ([SOP cross-links](07-sop-cross-links.md#inherited-from-the-org--the-wolfpackdatagithub-repo)) | the whole file against the whole template |
| **Deterministic render** | the thin `AGENTS.md` / `CLAUDE.md`, and any file carrying `<owner>` / `<repo-name>` | the whole file against the template **after** a **closed, declared** substitution list — `<owner>` and `<repo-name>`, nothing else, each value read from the forge and never typed |
| **Line-level insertion** | the `.code-review-runs/` line in `.gitignore` | the inserted lines against the template's lines, **plus** proof that every other byte of the file is **unchanged from the target's pre-PR content** |

> **The rendered case is the one that rots**, and it was already rotting:
> [`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) can splice the target repo's own
> *What this repo is* prose into a generated `AGENTS.md`. That text was reviewed nowhere, so that
> output is **not** a deterministic render and **not** eligible — a renderer that reads content
> out of the target is doing a hand edit by machine.
>
> **Settled, and the settlement is a refusal rather than a repair (#101).** The script still
> splices — losing that would make every retrofitted `AGENTS.md` say less about its repo than it
> can — so eligibility is decided per file rather than per path: the script records **how** each
> `AGENTS.md` was produced, and an `AGENTS.md` carrying spliced prose **voids the proof and names
> itself as the reason**. Only the render of the bootstrap template through the closed
> `<owner>` / `<repo-name>` list is eligible. The substitution list is therefore closed for every
> file that claims the carve-out, which is what this paragraph asked for; what it does not do is
> pretend the spliced output is reviewable.

#### The marker: `sop-fanout`, instead of `needs-ai-review`

- **Label the PR `sop-fanout`** (`bfdadc` — [issues & labels](03-issues-and-labels.md)). It is the
  machine-readable statement that this PR claims the carve-out, and it is what a sweep's tooling
  and a fleet PR list key on.
- **Do not apply `needs-ai-review`.** That label asks the gate to hold the merge for a review, and
  this PR is not waiting on one — it is citing one.
- The gate reads the *absence* of `needs-ai-review`, so `needs-ai-review must be clear` is green
  from the start. That is intended, and it is exactly why `sop-fanout` exists as its own marker: a
  PR carrying no labels at all is indistinguishable from an ordinary low-risk PR, and this one is
  not one.

#### What voids it

Any of these, and the PR takes the **full stage** — `needs-ai-review` and a
review:

- **Any hand edit.** One character typed into a copied file, for any reason, and the bytes are no
  longer the reviewed bytes.
- **Any conflict resolution.** A merge or rebase conflict is a human decision about content, and
  the resolved file was reviewed nowhere.
- **Any path outside the template set.** The template set is exactly: the `.github/` issue and PR
  templates, `.github/CODEOWNERS`, byte-for-byte copies of `assets/workflows/*` **or**
  `assets/workflows-local/*` — whichever shape that repo's visibility calls for, and the proof
  names the one the bytes actually came from — the thin
  `AGENTS.md` / `CLAUDE.md` a repo gets when it has none, and the `.code-review-runs/` line in
  `.gitignore` (which rides an existing PR and never opens one — [the handoff
  contract](#the-handoff-contract), R-0.4). One file outside that list is one file nobody
  reviewed.
- **A source PR whose review did not pass, or did not pass on these exact bytes.** The carve-out
  inherits a review; there is nothing to inherit from a PR that never had one, from one merged
  over an open P0/P1 under an **Admin override** — that override merges *that* PR and never
  authorizes fan-out of what it waived — or from a review pinned to a commit before the template
  bytes reached the form being copied. **A pre-verdict source is read from its evidence pack:**
  before 2026-09-02 a review ended in comments rather than an `APPROVE`, so a source from that
  period qualifies when its run's `findings.json` shows no P0/P1 left open at the reviewed SHA and
  that SHA is the one merged. [#73](https://github.com/wolfpackdata/wp-github-sop-public/pull/73) is the
  worked example.

**It is never a "small diff" escape and never a "trusted author" escape.** Neither the size of the
diff nor who opened it is an input to it. The only question it asks is whether these exact bytes
were already reviewed — and the answer is *proved*, not asserted, which is the same standard the
[risk tier](#a-retrofit-pr-is-risk-tiered-by-construction-and-nothing-about-it-is-exempt) is held
to.

#### How a fan-out PR merges — two cases, and they are not the same

- **A repo whose integration branch is `develop`:** the PR **may auto-merge** — GitHub auto-merge,
  **squash** — once the gate is green. With the carve-out claimed, the stage's required check is
  green on arrival, so auto-merge lands the PR as soon as the repo's other required checks pass.
  This is the case the sweep tooling automates.
- **A Lightweight (`main`-only) repo:** the PR **cannot** auto-merge, and must not be made to.
  `sop-main` requires one **Code Owner** approval and the fan-out's author *is* the code owner, so
  there is no approval to collect. Those PRs are **listed — never merged — by any script.** The
  **Admin** merges them: by hand, or with the ruleset bypass
  `gh pr merge <N> -R "$REPO" --merge --admin`, on the Admin's own instruction naming that PR
  list, per PR. Each such merge carries a **provenance comment in the PR timeline** — that it was
  a machine-initiated merge under the Admin's login, with the runbook step and decision id.
  **`sop-main` is never loosened and no agent is ever added to `CODEOWNERS`**
  ([roles & permissions](09-roles-and-permissions.md)).

> **The bypass is recorded in a comment because GitHub cannot record it.** A ruleset bypass shows
> in the timeline as `ryan-wolfpack` merged it, and nothing more — indistinguishable from the
> Admin merging by hand at his own keyboard. The comment is the only thing that tells those two
> apart, which is why it is not optional.

## Where findings land

**Findings land on the reviewed PR as inline comments on the diff lines, and only an out-of-scope
P0/P1 finding becomes a GitHub issue.** In-scope findings are fixed in the PR under review, never
filed instead.

- **The native review** posts one inline comment per finding, each with a severity, and keeps one
  summary comment naming the reviewed commit. A clean review posts no inline comment.
- **A break-glass review** posts one submitted review: the inline comments plus a summary body with
  counts by severity, the run id, the reviewed SHA and a mandatory **"what was not covered"**
  section. *An unstated gap reads as a clean bill of health, and that is how a review does real
  damage.*

**An out-of-scope P0/P1** — a real defect this PR is not the place to fix — becomes an issue. For a
native finding the implementer files an ordinary issue and links it on the thread. A break-glass
reviewer files its own:

| Element | Value |
|---|---|
| Title | `[Codex Review] <one-sentence claim>` |
| Labels | **`codex-review`**, plus the normal classification (`bug` / `enhancement` / `documentation`), plus **`critical`** when the finding is a P0 |
| First line of the body | `<!-- codex-fingerprint: <fingerprint> -->` — a hidden marker so a later run dedups instead of re-filing |
| Issue references | **Plain only** (`#N` / `Refs #N`). **Never** `Closes` / `Fixes` / `Resolves` ([issues & labels](03-issues-and-labels.md)) |

**Search before filing**, either way. Duplicates are worse than silence.

## Severity rubric

| Severity | Meaning | Effect |
|---|---|---|
| **P0** | **Blocks release** — exploitable security hole, data loss, a crash on a core path, or a broken build. | **Blocks the merge.** Filed as an issue, it **also gets `critical`**. |
| **P1** | **Fix this cycle.** | **Blocks the merge.** |
| **P2** | **Schedule it** — real, not urgent. | Does not block by severity: fixed, filed as an issue, **or** accepted in the PR with a stated reason. Unfixed, it still leaves the native verdict unresolved ([the override](#when-the-admins-written-override-is-the-way-through)). |
| **P3** | **Summary only** — nits, observations, "consider". | Does not block; never filed as an issue. The native review does not post them. |

## "Review passed"

**A review has passed when there are no open P0 or P1 findings, and every P2 is fixed, filed as an
issue, or accepted in the PR with a stated reason.**

That is the condition for **merging**, checked by whoever merges, after the dispositions are in. It
is a wider test than the verdict: a break-glass `APPROVE` on a review that raised a P2 says the
stage is done, not that the P2 has been dealt with.

## Labels

Exactly **three** labels belong to this stage:

| Label | Color | On what | Meaning |
|---|---|---|---|
| `needs-ai-review` | `fbca04` | Pull requests | The PR needs the AI review before merge, so the gate holds it. Never removed by the implementer. |
| `codex-review` | `5319e7` | Issues | Filed by the AI Reviewer from a break-glass run — a P0/P1 finding outside a PR's scope. |
| `sop-fanout` | `bfdadc` | Pull requests | The PR claims [the byte-identical fan-out carve-out](#the-byte-identical-fan-out-carve-out) and inherits the source PR's review. It carries **no** `needs-ai-review`. |

[`scripts/bootstrap-labels.sh`](../../scripts/bootstrap-labels.sh) creates all three, idempotently,
alongside the rest of the SOP label set ([issues & labels](03-issues-and-labels.md)).

> **`sop-fanout` and `needs-ai-review` are mutually exclusive by construction.** One says a review
> is needed; the other says a review already happened and names it. A PR carrying both is a bug —
> either the identity proof failed and the label should be `needs-ai-review` alone, or it held and
> `sop-fanout` should stand alone.

## Independence

**Independence is structural, not a promise.**

- **The account that wrote a change never approves it, and the reviewer never writes one.** The app
  re-reviewing the implementer's fixes to its own findings is the intended loop: it did not author
  them. So **never ask the app to change code on a pull request it reviews** — one author both
  writing and blessing a change is no second opinion.
- **No session holds the app's credential**, so no agent on a machine can post its verdict. The
  gate checks the app's identity, never the text of the comment.
- **A break-glass reviewer cannot edit what it reviews.** The run folder is its working directory
  and its only writable location; the repository above it is readable, and a write there **fails
  instead of asking**. Its account cannot push either.
- **No AI verdict counts toward the `main` ruleset.** `.github/CODEOWNERS` names exactly one
  owner — the Admin — and no agent is ever added to it or to a bypass list
  ([roles & permissions](09-roles-and-permissions.md)).
- **An implementer never approves their own PR.** On `develop` that is precisely why self-merge
  is gated on the local/CI suites plus this stage, rather than on a rubber-stamp approval.
- **A break-glass reviewer does not read the implementer's rationale first.** It reads the code and
  the diff, forms its own view, then treats the implementer's summary as a cross-check.

## The handoff contract

**On the native review the PR is the whole record**: the app's comments, the implementer's reply on
each thread, and the gate's status on the head SHA. There is no run folder.

**On a break-glass review, files are the interface**: three in one run folder, four when a
re-review ran. This topic names them; their schemas belong to
[`wp-codex-sop`](https://github.com/wolfpackdata/wp-codex-sop-public).

| File | Written by | Read by | Carries |
|---|---|---|---|
| `findings.json` | **AI Reviewer** | AI Implementer | **Canonical.** One record per finding; everything else is derived from it. |
| `claude-summary.md` | **AI Reviewer** | AI Implementer | The prose handoff — what was reviewed, at what version, what matters most, **what was not covered**. **Read-only for the implementer.** |
| `claude-review-response.json` | **AI Implementer** | Admin / Maintainer | Per finding: **`fixed` / `rejected` / `deferred`**, each with a reason and the commit or PR that carries it. |
| `codex-verdicts.json` | **AI Reviewer** (re-review only) | Admin / Maintainer | Per **P0/P1** disposition it checked: **`confirmed-fixed` / `not-fixed` / `partially-fixed`**, the delta examined, and whether the failure case was actually run. **Absent from a first pass, and that is normal.** |

A `manifest.md` beside them records the repo, branch, reviewed version, exact commit SHA and
boundary.

- **The folder is `.code-review-runs/<run-id>/`, and `<run-id>` carries the reviewed version** —
  e.g. `v1.1.0-20260829-0930`.
- **A scoped re-review stays in the folder it verifies — no new run id.** It appends
  `codex-verdicts.json` and its own row in `manifest.md`; it never writes a second `findings.json`.
  `Test-ReviewArtifacts.ps1` cross-checks only what sits in one folder.
- **`.code-review-runs/` is git-ignored — per repo.** Never commit a run folder. It is the
  **evidence pack** that [code-review retention](08-code-review-retention.md) governs, and the
  reviewed **commit SHA in `manifest.md` is the canonical source snapshot**.
- **The ignore line goes in before a repo's first break-glass review**, one repo at a time, by the
  Admin. A new repo starts with it ([new-repo bootstrap](runbooks/new-repo-bootstrap.md));
  [`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) appends it to an existing repo
  **only when it is already touching that repo for something else**; and
  [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)'s `.gitignore` column measures the rollout.

## What a good finding contains

Every finding — inline comment, summary line, or filed issue — carries five things:

1. **The claim**, in one sentence.
2. **`file:line`** — where.
3. **A concrete failure scenario** — the inputs or state, then the wrong output or the crash.
4. **A severity** (P0–P3).
5. Whether it was **verified by execution** or reasoned statically; a break-glass finding also
   states a confidence.

> **A finding without a failure scenario is an opinion, and is not filed.** Mark it as an
> opinion or drop it. Prefer **few high-signal findings** over exhaustive commentary — a noisy
> reviewer is an ignorable one.

The native review takes this bar from the `## Code Review Rules` block in each repo's `AGENTS.md`,
whose canonical text is `review/code-review-rules.md` in
[`wp-codex-sop`](https://github.com/wolfpackdata/wp-codex-sop-public).
