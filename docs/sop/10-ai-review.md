# 10 — AI Review

**The reviewer is the model that did not write the code.** An implementer signing off on its
own work proves nothing, so this SOP adds one stage no implementer can perform: the **AI
Reviewer** — Codex, posting as its own GitHub account **`main-wolfpack`** through that account's
minimal-scope token, every comment prefixed `[codex]` — reads a pull request cold, forms
its own view of the diff before it reads anyone's rationale, and hands back findings it can
demonstrate. It never edits what it reviews, and its approval never satisfies the `main` gate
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

## How to request one

**Label the PR `needs-ai-review`. The label is now the whole request** — the workflow turns it
into a review request to `main-wolfpack` — then create the run folder and run `codex exec -p
review` with that folder as its working directory.

```bash
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"   # resolve from git, never guess
gh pr edit <N> -R "$REPO" --add-label needs-ai-review
```

**The `--add-reviewer main-wolfpack` flag is still correct and still supported. It is now a
fallback, not a requirement**, and adding it changes nothing when the automation is working: the
request job skips a reviewer already requested rather than notifying twice
([the automatic request](#the-automatic-request--the-label-is-the-request)). Type it when the
automation cannot run — a repo whose gate predates it, a fork PR, a run that failed:

```bash
gh pr edit <N> -R "$REPO" --add-label needs-ai-review --add-reviewer main-wolfpack
```

> **Until the Admin moves `workflows-v1`, the fleet is still on the two-flag command.** The source
> repo runs the request job the moment it merges to `develop` (its caller is a local path); the
> other 35 repos get it when the tag moves ([the ref policy](#the-ref-policy--workflows-v1-and-who-moves-it)).
> `scripts/sop-audit.sh`'s **Reviewer** column says which state a given repo is in — `Y` requests
> automatically, `pending-tag: <ref>` does not yet.

#### The automatic request — the label *is* the request

Ry's ruling of 2026-09-02 made the review request part of asking for the review rather than a
second thing to remember. The two halves are not the same fact and both are still applied:

| | What it is | What it does |
|---|---|---|
| `needs-ai-review` (label) | the **gate** | the commit status `needs-ai-review must be clear` sits pending while it is on — unless [the native Codex verdict](#a-second-path-the-native-codex-verdict-available-not-yet-the-default) clears it at the head SHA; **this** is what blocks the merge |
| review request to `main-wolfpack` | the **assignment** | puts the PR in the reviewer's queue; a review request **cannot block anything** |

Forgetting the second used to fail in the quietest way this SOP has: the gate still blocked, the
PR still looked correctly labelled, and the review was simply never assigned — nothing anywhere
reported it, and the queue just stalled. So the `request-review` job in the reusable gate
(`.github/workflows/ai-review-gate.yml`) makes the request whenever the label lands. What it does,
and the four things it deliberately does not:

- **Fires on `labeled` with `needs-ai-review`**, and on `opened` / `reopened` when the label is
  already there. The second half is not redundant: a PR created with the label in one breath
  (`gh pr create --label needs-ai-review`) fires **no** `labeled` event at all.
- **At most one request per (PR, head SHA)**, and it takes two guards because GitHub moves the
  state between them. It skips when the reviewer is **already in `requested_reviewers`**, and it
  skips when the reviewer has **already submitted a review of that exact head SHA** — GitHub
  *clears* the pending request the moment a review is submitted, so without the second guard,
  re-labelling after an `APPROVE` would ask for a review of bytes already reviewed. A **push** is
  new bytes, so the next label lands a genuine new request: that is the scoped re-review flow
  working as written, not a duplicate.
- **Never on `unlabeled`.** The label is the gate; the request is an assignment. A submitted review
  clears the request by itself, a still-pending one is a truthful state, and withdrawing a request
  mid-review would delete the reviewer's own queue entry for work already underway.
- **Never on `synchronize`.** A push while the label is on is the implementer answering findings.
  The scoped re-review is re-requested **by hand** when the fixes are ready; re-requesting on every
  push would notify `main@` once per commit, which is how an automated request stops being read.
- **Never on a `sop-fanout` PR.** A byte-identical fan-out inherits its source PR's review and
  carries neither the label nor a request — one sweep must not put 35 requests in one queue
  ([the byte-identical fan-out](#the-byte-identical-fan-out-carve-out)).
- **Never on a fork PR**, where the token is read-only and the POST cannot succeed. It says so as
  a `::notice`, not an error: the gate job already fails loudly on the same condition in the same
  run, and a second error would double the failure mail for one fact.
- **Never the PR author** — GitHub 422s, and would be right to.
- **It fails loud on a 422**, naming the cause: `main-wolfpack` can only be requested on a
  repository it can already read, which it gets from the org team **`ai-reviewers`** at **triage**
  ([roles & permissions](09-roles-and-permissions.md)). Add the repo to that team and re-apply the
  label. A swallowed failure here would be indistinguishable from a working automation nobody is
  watching, which is the state the job exists to end.

**The request job cannot touch the gate's verdict.** The two jobs share one trigger and one label
and nothing else: separate `if:`, separate `concurrency:` group, and separate token scope —
`publish-gate-status` gets `statuses: write` + `pull-requests: read`, `request-review` gets
`pull-requests: write` and no `statuses` at all. The caller grants the union and each job narrows
it, which is why a caller stub now declares `pull-requests: write` where it declared `read`
before. A stub left on `read` still gates correctly and 403s on the request, by name. `checks:`
left the union in #122, when the gate stopped publishing a check run
([how the required context resolves](#how-the-required-context-resolves--the-newest-status-wins)).

```bash
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
RUN=".code-review-runs/<version>-$(date +%Y%m%d-%H%M)"      # run id carries the reviewed version
mkdir -p "$RUN"
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Review PR #<N> of $REPO (head $SHA) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here." < /dev/null
```

- **Both halves are still applied — the label is now what applies them.** The label is what the
  gate reads and what makes "this PR is waiting on the review stage" visible in a PR list; the
  review request is the *assignment*, and it puts the PR in `main-wolfpack`'s review queue. They
  deliberately carry the same information — see [Labels](#labels) and
  [the automatic request](#the-automatic-request--the-label-is-the-request).
- **The run folder is created first, by the requester — not by the reviewer.** `mkdir -p "$RUN"`
  precedes the invocation because `-C "$RUN"` needs the directory to exist, and because the
  reviewer's sandbox is rooted *at* that folder: it could not create its own home.
- **That folder is the reviewer's working directory and its only writable location.** The
  repository above it is readable and unwritable, and a write outside it **fails rather than
  asks** — see [Independence](#independence) for why that distinction is the whole design.
- `codex exec` is the **non-interactive** form, and `< /dev/null` keeps it that way so the run
  cannot block waiting on stdin. (Interactive `codex -p review` is for a human sitting at a
  prompt; never script it.)
- **The prompt text inside the quotes is owned by
  [`wp-codex-sop`](https://github.com/wolfpackdata/wp-codex-sop-public)`/skills/wp-independent-review`**,
  not by this topic. What this topic fixes is the *shape* around it: the label, the run folder
  created first, `-C` into it, `< /dev/null`, and the three output files landing there.
- **`needs-ai-review` comes off only when the reviewer submits `APPROVE`, and only
  `main-wolfpack` takes it off** — the label means *pending*, not *reviewed*. The implementer
  never removes it; the Admin's written override is the one other path
  ([What blocks a merge](#what-blocks-a-merge)).

### The trigger — `review_requested` for `main-wolfpack` (Stop 7b, 2026-09-04)

Everything above describes a review a person or an agent asks for by hand. **What starts a review
without anybody remembering to** was the open question, ranked but deliberately unanswered until
the loop had run manually twice. It is now answered:

> **Admin ruling, Stop 7b, 2026-09-04:** *"confirm review_requested"*

**One trigger is implemented and no other.** Nothing fires on `labeled`, no schedule is installed,
and no hook launches a review. The rejected candidates and the reasoning are on
[Multi-Model task 10](https://app.notion.com/p/3cac70e5c7b4813cb5e4c663fe6e8577); what follows is
only what exists.

**The event, and its producer.** The trigger is the `pull_request` `review_requested` event with
`requested_reviewer.login == main-wolfpack`. Nothing new had to be built to emit it: the
`request-review` job in the reusable gate has derived that request from the `needs-ai-review`
label since #117 ([the automatic request](#the-automatic-request--the-label-is-the-request)), and
the re-request Claude makes after pushing fixes emits it again for the scoped re-review. **One
event covers both halves of the loop** — the first pass and the verification pass — which is
exactly what `labeled` cannot do, since a re-review adds no label.

**The consumer, and why it is not a GitHub Action.** Codex authenticates against a ChatGPT
account. A hosted runner has no way to hold that credential, so the listener runs on the
reviewer's own box: **`scripts/review-queue.sh`**. It reads the same state GitHub holds for the
event — the open review request — with
`gh search prs --review-requested=main-wolfpack --state=open`. **That poll is the event's
transport, not a second trigger**; it costs nothing while the queue is empty, needs no inbound
webhook, and survives the box being asleep, at the price of latency. Running the command by hand
stays the break-glass path and is what `--pr` gives you.

**What the script does, in order, before anything runs.** For each pull request in the queue it
prints one classification line — `<repo>#<N> <kind> head=<sha7> reason=<…>` — and, for the two
kinds that would launch something, the exact run folder and `codex exec` invocation it would use:

| Kind | When | What it means |
|---|---|---|
| `full` | `main-wolfpack` has submitted no review, **or** its only review is an `APPROVE` pinned to a SHA that is no longer the head | a first pass, in a **new** run folder `.code-review-runs/<version>-<YYYYMMDD-HHMM>-<slug>` |
| `verification` | exactly one submitted review, `CHANGES_REQUESTED`, and `needs-ai-review` still on | the scoped re-review, **in the first pass's own folder** — located by the SHA that pass pinned in its `manifest.md`; no new run id and no `mkdir` (#92) |
| `done` | an `APPROVE` by `main-wolfpack` at the **current** head | the round is closed; nothing to run |
| `cap` | **two or more** submitted reviews and no `APPROVE` at the head | hand to the Admin — see below |
| `skip` | a `sop-fanout` pull request, a fork head, a draft, no trusted local clone, a clone on the wrong branch or carrying uncommitted work, a `CHANGES_REQUESTED` whose label has already been taken off, or a verification pass whose first-pass folder cannot be found | the reason is printed, and it is never silent |
| `error` | a GitHub read failed | see below — nothing is classified from missing data, and the pass exits non-zero |

**It fails loud, never open.** Every GitHub read is materialised and its exit status checked
before anything is parsed, because the two failure modes are indistinguishable from success
otherwise. **An unreadable review history is not "no reviews"** — swallowed, it classifies `full`,
so a rate limit or an outage on a pull request that already had two reviews would start exactly
the third round the cap exists to prevent. **An unreadable queue is not an empty queue** —
swallowed, an unattended `--watch` loop reports itself healthy while nothing moves. Both now
print the failure and exit non-zero. The same instinct governs the live launcher: a `full` pass
creates its folder, and a **verification pass never creates anything** — if the first pass's
`findings.json` or `claude-review-response.json` has gone between classification and launch, it
refuses rather than handing the reviewer an empty directory and a prompt pointing at files that
are not there.

**The round cap is enforced at the trigger.** The stop condition allows one full pass and one
verification pass. Two submitted reviews without an `APPROVE` at the head is `cap`, and the script
refuses to start a third round — the cap becomes a property of the launcher instead of something
trusted to a prompt. That is the single largest reason this event was chosen over the others: it
names the pull request and the head SHA, so the count is knowable before a model is spent.

**A `sop-fanout` pull request never reaches it twice over.** A fan-out carries neither the label
nor a request ([the fan-out carve-out](#the-byte-identical-fan-out-carve-out)), so the event is
never emitted for one; the script still skips it by label, because a trigger and a carve-out that
agree only by construction are one refactor away from disagreeing.

**The never-unattended lines it honours.** It never merges, never labels or unlabels — the
`needs-ai-review` label comes off only on `main-wolfpack`'s own `APPROVE`, or by the Admin's
written override — never posts a comment or a review, never starts a third round, never closes an
issue, never touches `main`, and never bumps a version. **It launches nothing by default:** the
default is a dry run, `--run` is opt-in, and leaving it running unattended — a `--watch` loop, a
scheduled task, a hook — is the Admin's call, not the loop's.

**Identity, fail closed.** The queue is read **as the human**. The script refuses to start, with
exit code 2, if `GH_TOKEN`, `GITHUB_TOKEN` or `GH_CONFIG_DIR` is set in its environment, or if
`gh api user` is anything but `ryan-wolfpack`. It never sets or exports any of the three; the
reviewer's credential is reached only inside Codex's `review` profile, which the script never
opens. Naming all three matters — a guard that pattern-matched `GH_CONFIG_DIR` alone would miss
the `GH_TOKEN` path entirely.

**The commands.**

```bash
scripts/review-queue.sh                                       # dry run over the org queue
scripts/review-queue.sh --repo wolfpackdata/wp-github-sop-public     # dry run, one repository
scripts/review-queue.sh --pr wolfpackdata/wp-github-sop-public#112   # break-glass, one pull request
scripts/review-queue.sh --run                                 # launch at most one review
scripts/review-queue.sh --run --watch 900                     # re-read the queue every 15 minutes
scripts/review-queue.sh --self-test                           # fixture-driven regression cases
```

It exits **0** when the pass classified everything it read, **1** on a usage error or a failed
read or launch, and **2** when the identity guard refused.

`--run` takes a lock under `~/.wolfpack/review-queue/` and holds it for the whole review, so a
second review can never start while one is in flight; the review's output lands in
`codex-exec.log` inside its own run folder. `--clone-root` (default `c:/wp`) says where the
trusted clones live: the reviewer reads the diff from a local checkout because `gh pr diff`
returns 403 for its credential, which is why a missing, mis-branched or dirty clone is a skip
rather than a review of bytes nobody proposed.

### Who the reviewer posts as — one account, and the `[codex]` prefix

**The stage runs end to end.** `gh` authenticates inside the review envelope as of 2026-08-30
([`wp-codex-init` #18](https://github.com/wolfpackdata/wp-codex-init-public/pull/18) and
[#21](https://github.com/wolfpackdata/wp-codex-init-public/pull/21)): the reviewer has its own
`GH_CONFIG_DIR` at `~/.codex/gh-reviewer` holding a **file-based** token, because the Windows
credential manager is unreachable from inside a sandbox and a keyring token produced a silent
`HTTP 401` — a `gh` that started, looked configured, reached `api.github.com`, and failed anyway.
Granting that one directory was **verified not to weaken the quarantine**: a write to the
repository above the run folder is still refused as a hard failure.

**The reviewer posts as one account of its own: `main-wolfpack`.** It is the single non-human
GitHub account on the team — a member of the `wolfpackdata` org, on the team `ai-reviewers`, with
**triage** permission and nothing more (Admin ruling, 2026-09-02). Humans keep exactly one account
each, and the AI Implementer still runs under the human's own login; **the reviewer is the one
exception, and it is deliberate.** A dedicated account buys four things the prefix alone cannot:
a distinguishable author on every review, an account a **review request can be assigned to**, its
own token to scope and rotate, and a permission ceiling **below every human's** — it cannot push,
merge, or change settings, so it cannot alter what it reviews even if something went wrong.

> An earlier version of this SOP ruled out a dedicated reviewer account permanently. That was the
> position from 2026-08-31 until the org migration completed on 2026-09-02 and a second seat made
> the account cheap. **This paragraph supersedes it.**

**The account says *who posted*; the text still says *which agent wrote*.** Both are required —
an account names the credential, and one credential could in principle drive more than one agent,
so provenance stays doubled and is not decorative:

| What | Marker |
|---|---|
| Every comment, review body, and inline comment the reviewer posts | **`[codex]` prefix** |
| The one summary comment, additionally | **`produced by Codex · run <run-id>`** |
| Issues the reviewer files | **`[Codex Review]` title prefix**, reserved for it |

A **prefix** on GitHub, because a PR timeline is scanned down the left edge; Notion takes a
` [codex]` **suffix**, because a comment there is read as prose. The difference is deliberate —
the marker goes where the reader's eye already is.

In a PR timeline or a release checklist this reads **"AI review by Codex, run `<run-id>`
(submitted by `main-wolfpack`)"** — a statement of how the system works, not a caveat about a gap.

> **Independence never came from the account, and identity now adds to it.** It comes from the
> envelope — the reviewer did not write the code and *cannot* write the code, because the run
> folder is its only writable location and a write above it fails rather than asks. The triage
> ceiling is a second, independent reason the same thing is true. See
> [Independence](#independence).

## What blocks a merge

**An open P0 or P1 finding blocks the merge by convention — the implementer resolves it, or the
Admin overrides with a stated reason written in the PR.**

- **The stage ends in a verdict, submitted as one GitHub PR review.** `main-wolfpack` posts a
  single review through `POST /repos/{owner}/{repo}/pulls/{n}/reviews`, carrying the inline
  comments and the summary body. **The verdict turns on exactly one question — is a P0 or P1
  open?** `event` is **`REQUEST_CHANGES`** when one is and **`APPROVE`** when none is. P2 and P3
  never block, so a review whose worst finding is a P2 still submits `APPROVE`. A verdict is not
  optional: a stage that ends in a bare comment has not ended.
- **`APPROVE` is the verdict; ["review passed"](#review-passed) is the merge condition, and they
  are not the same test.** *Review passed* additionally requires every P2 to be filed or accepted
  in writing — which can only happen **after** the review publishes the P2, so the reviewer could
  not certify it even in principle. Removing the label asserts the verdict, not the P2
  dispositions; those belong to the implementer, and whoever merges checks them.
- **The label comes off only on `APPROVE`, and only `main-wolfpack` takes it off.** After
  `REQUEST_CHANGES` the label stays and the merge stays blocked; the implementer fixes, pushes,
  posts dispositions, and **re-requests** `main-wolfpack` — GitHub clears a review request the
  moment a review is submitted, so the re-request is what puts the PR back in the queue — and the
  scoped re-review, **run in the same run folder** ([the handoff contract](#the-handoff-contract)),
  ends in a verdict again. **The implementer never removes the label**, whatever
  the findings say. The Admin's written override is the only other way it comes off. The gate
  itself can still clear with the label on, by [the native Codex verdict](#a-second-path-the-native-codex-verdict-available-not-yet-the-default) alone.
- **The reviewer's `APPROVE` is a stage verdict, not a merge approval.** It never satisfies the
  `main` ruleset and it is not the Admin's approval ([Independence](#independence)).
- **The stage is enforced; the severity judgement is not.** A required status check —
  `needs-ai-review must be clear`, published by the reusable
  [`.github/workflows/ai-review-gate.yml`](../../.github/workflows/ai-review-gate.yml), which
  every repo reaches through one of the three
  [carriers](#how-the-fleet-carries-the-gate--one-reusable-workflow-three-carriers) — **stays
  pending** while `needs-ai-review` is on the PR, so the merge button is disabled until the label
  comes off — or until [the native Codex verdict](#a-second-path-the-native-codex-verdict-available-not-yet-the-default) clears it with the label on. **It gates on the label, not on the findings:** the check cannot read
  `findings.json`, and saying otherwise would overstate it. Taking the label off is the deliberate
  act that says the stage is done, and it is the role honouring the rule below that decides
  whether it *is* done. The one verdict it does read is the native Codex review's, pinned to the
  head SHA ([the second path](#a-second-path-the-native-codex-verdict-available-not-yet-the-default)).
- **Pending, never failed — and the difference is not cosmetic** (#97). The workflow's job
  concludes `success` unless the PR uses a
  [closing keyword](#a-closing-keyword-fails-the-gate); the gate state lives in a **commit status** it publishes against
  `github.event.pull_request.head.sha`: `state: pending` while the label is on, `state: success`
  once it is off — or, label on, on a clean native Codex verdict at the head SHA. A pending required check disables the merge button exactly as well as a failing
  one, and it sends no failure notification. The earlier design reported a `failure` to describe a
  healthy, expected state — a workflow lying about its own outcome so that a side effect
  landed — and, firing on every `opened` / `synchronize` / `labeled` event across the fleet, it
  produced roughly **201 "PR run failed: AI review gate" email threads in 14 days** (measured
  2026-09-01), burying the genuine CI failures the same mailbox carries. A filter would have
  hidden both. Four consequences worth writing down:
  - **The review-stage state is never `failure` or `error`, and never `success` while the label
    is on — with one explicit exception:** [the native Codex verdict](#a-second-path-the-native-codex-verdict-available-not-yet-the-default), a
    completed review of the head SHA with no unresolved findings, publishes `success` with the label
    still on. Pending is the only state that blocks without lying. The one `failure` the gate
    publishes is a true statement about the PR, not a stage still to run: a
    [closing keyword](#a-closing-keyword-fails-the-gate) in it. (Under the check-run design the
    same trap was `conclusion: neutral`, which GitHub counts as *passing* — a neutral gate would
    have looked correct and been open everywhere at once.)
  - **The job that publishes it is named `publish-gate-status`, not the context.** The status
    context is what the ruleset requires; the job name is not, and the two must not compete.
  - **A run of this workflow that concludes `failure` is now a real defect** — the context did not
    land in the state the job intended, or the token could not write it — or the PR uses a
    closing keyword, which the annotations name. Do not merge past it.
  - **It is a commit status and not a check run, and that is a measurement** (#122). See [how the
    required context resolves](#how-the-required-context-resolves--the-newest-status-wins).
- **Fork PRs: the gate cannot publish, and that is fail-closed — and the reusable form does not
  improve it.** GitHub issues a read-only token for a `pull_request` event on a PR from a fork
  whatever the `permissions:` block says. The token is issued against the **caller's** event and
  passed down to the called workflow exactly as issued, so a stub inherits the same read-only
  token and there is nothing a caller-side `permissions:` block can do about it. The status
  cannot be published; the required context is then *expected and never reported* and the
  merge is blocked. Correct by construction — a fork PR must not be able to open the gate — but it
  is a wall, not a workflow: push the branch to the repository itself and open the PR from there.
  The workflow names the fork case in its run log rather than leaving an opaque 403.
  (`pull_request_target` carries write permission and is a well-known footgun; not worth it for a
  fleet with no fork traffic. `fixed-on-develop.yml` documents the same gap for the same reason.)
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
- **Hooks were considered and rejected for this.** A hook runs on the developer's machine, binds
  one model at a time, and is trusted by the process it is meant to constrain — it can advise an
  agent and cannot gate a merge button. **Put the enforcement where the effect lands:** the forge
  gates merges, the sandbox gates writes, hooks gate turns.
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
  with the labeling workflow in #51, because both need the same new capability; since #105 that
  script *derives* which of the two shapes a repo gets from the repo's own visibility. The
  ruleset half is the **Admin** running
  [`scripts/bootstrap-org-rulesets.sh`](../../scripts/bootstrap-org-rulesets.sh)
  `--repo <owner/repo>`, which now emits the `required_status_checks` rule rather than omitting
  it. **Require the check in a repo that does not yet carry a carrier and every merge blocks**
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
- **The override is written down, in the PR itself**, so it is auditable:

  ```bash
  gh pr comment <N> -R "$REPO" --body "Admin override: <reason>"
  ```

- **An Admin override is also how a risk-tiered PR merges without the review at all** — same
  escape hatch, same requirement that the reason be written in the PR. That is not a new rule;
  it is the rule above applied to a missing review instead of an open finding.
- **P2 and P3 never block** (see ["Review passed"](#review-passed)).
- **Exactly one named exception exists to the stage itself** — [the byte-identical fan-out
  carve-out](#the-byte-identical-fan-out-carve-out) below, where the review being cited already
  happened on those exact bytes. It is an *inherited* review, not a waived one. Besides it and
  the Admin's written override, the one other way the gate opens is [the native Codex
  verdict](#a-second-path-the-native-codex-verdict-available-not-yet-the-default) below — which is
  a review, not an exception to one.

### A second path: the native Codex verdict (available, not yet the default)

**The gate can also clear on the native Codex GitHub review, additively** (#209). Nothing above
changes: the label path (`main-wolfpack` removes `needs-ai-review` on `APPROVE`) and the Admin's
written override keep working exactly as written, and they stay the **default** until the cutover
in wolfpackdata/wp-core `docs/CLOUD-ARCHITECTURE.md`; dropping `main-wolfpack` is a separate change
(#214).

For a PR carrying `needs-ai-review`, the gate also reads the `chatgpt-codex-connector` app's
summary comment, whose hidden `<!-- codex-review-state:v1 {...} -->` marker was measured in
wolfpackdata/wp-codex-sop-public#61, and publishes `success` when **all four** hold:

1. the comment is the app's — `user.type == Bot` **and** `performed_via_github_app.slug ==
   chatgpt-codex-connector` (anyone can type the marker; only the app can post as the app);
2. `code_review.status == completed`;
3. `code_review.commit_sha` equals the PR head SHA;
4. `code_review.has_unresolved_findings` is `false`.

Anything else leaves the status **pending**: no app comment, an unparseable or unknown-version
marker, two app comments that disagree, or a failed read. **A PR that changes any `AGENTS.md`
(or adds or removes a `Code Review Rules` heading) never clears on this path** — Codex reads its
rules from the PR head, so such a PR takes the label path or the Admin. That is wider than "edits
the section" on purpose: narrowing it needs the file contents, which no carrier's token can read.

- **The label stays on.** A native clear turns the status green without anyone removing the
  label, and the gate job never writes it: its token can read the PR and nothing more. Because
  the label stays, **every push makes the review stale** and the gate drops back to pending —
  and the native review does **not** re-run on a push. Comment `@codex review` after each fix
  push.
- **Review threads are not part of it.** The app does not resolve its own threads; the
  implementer resolves them when answering, and the gate does not read them.
- **The parser lives in the workflow** and is exercised by
  [`scripts/check-codex-verdict.py`](../../scripts/check-codex-verdict.py) `--self-test` on
  every pull request; `--pr <owner/repo> <N>` runs it against a live PR.
- **Carriers need `issue_comment: [created, edited, deleted]`** so the gate re-reads the verdict
  when the app edits its comment. A carrier without it still reads the verdict on every
  `pull_request` event, so it fails closed — the clear simply waits for the next push or label
  change. GitHub runs `issue_comment` workflows from the default branch's copy of the carrier.

### How the required context resolves — the newest status wins

**The gate publishes its required context as a COMMIT STATUS, not as a check run.** That is a
measurement, not a preference, and it cost five merges to learn (#122).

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
Under the check-run design there was no such assertion, and its absence is why the defect survived
five merges: the step read itself back with `filter=latest`, which returned the stranded run
identically on a head that evaluated `pass` and one that did not. The job went green, the checks
tab looked perfect, and the required context read `expected`.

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

> **History, not instruction.** Between #99 and #122, five risk-tiered merges into `develop` —
> #99, #107, #103, #111, #112 (rule suites 3937895487, 3938767047, 3939867151, 3940028680,
> 3940425311) — landed over a failing required check on that REST path, with no written override,
> because nobody knew a skip was happening. Each was reviewed and carried an `APPROVE`, so no
> unreviewed diff shipped. The post-migration runbook's earlier guidance (*"diagnose, then REST,
> never `--admin`"*) is **superseded by this section** and should be read as a record of what
> happened, not as a procedure.

### How the fleet carries the gate — one reusable workflow, three carriers

**The logic of both SOP workflows lives in exactly one place: `wp-github-sop`, as reusable
`on: workflow_call` workflows.** Changing the gate is one edit in one repo plus moving one tag.
It is no longer 35 pull requests, 35 review requests into one queue, and a fan-out that never
clears (#105).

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

**A named exception with a measured cause — not a general escape.** The v1.1.0 retrofit opened
roughly **35 risk-tiered PRs carrying one identical diff**, each labeled `needs-ai-review`; the
queue never cleared. The 2026-09-02 `CODEOWNERS` sweep opened **34 PRs byte-identical to the
source reviewed in [#73](https://github.com/wolfpackdata/wp-github-sop-public/pull/73)** and merged every
one under a **per-PR written Admin override**, because this carve-out did not exist. A rule routed
around thirty-four times in one afternoon needs a stated exception, not more overrides.

#### The evidence the PR must carry

A fan-out PR claims the carve-out **in its body**, or it does not have it. Three things, all
machine-checkable:

| Evidence | What it is |
|---|---|
| **The source PR** | The `wp-github-sop` PR number where this exact template set was reviewed and merged — supplied as **`--source-pr <N>`**, with the **source SHA the review was pinned to** (`commit_id` on the review object), both written into the PR body. A source is a PR that is **merged**, in **`wp-github-sop`**, whose stage [**review passed**](#review-passed), **on the exact commit whose bytes are being copied**. Unmerged, elsewhere, never reviewed, merged over an open P0/P1 under an Admin override, or reviewed at one commit and merged with later template bytes at another — none of those is a source. |
| **The template path(s)** | Every path in the changed set, each named against the template it was copied from. A changed path with no template behind it voids the claim. |
| **The proof of byte-identity** | A **normalized-bytes** comparison of every changed file against its template, **LF/CRLF-safe**: line endings are normalized before hashing, and nothing else is. A Windows checkout makes a naive `cmp` disagree with a correct one, so the normalization is stated rather than assumed. **What gets hashed depends on how the file is produced** — the three cases below; a changed file that fits none of them voids the claim. |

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

#### The marker: `sop-fanout`, and the two things it replaces

- **Label the PR `sop-fanout`** (`bfdadc` — [issues & labels](03-issues-and-labels.md)). It is the
  machine-readable statement that this PR claims the carve-out, and it is what a sweep's tooling
  and a fleet PR list key on.
- **Apply neither `needs-ai-review` nor a review request.** Those two together *are* the request
  ([How to request one](#how-to-request-one)), and this PR is not requesting a review — it is
  citing one. **The request matters as much as the label here:** the AI Reviewer is an account,
  `main-wolfpack`, so one sweep under the ordinary rule puts **35 review requests** in one queue
  and 35 notifications in one mailbox.
- The gate reads the *absence* of `needs-ai-review`, so `needs-ai-review must be clear` is green
  from the start. That is intended, and it is exactly why `sop-fanout` exists as its own marker: a
  PR carrying no labels at all is indistinguishable from an ordinary low-risk PR, and this one is
  not one.

#### What voids it

Any of these, and the PR takes the **full stage** — `needs-ai-review`, the review request, a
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

**Findings land as a PR review on the reviewed PR — inline comments on the diff lines plus one
summary comment — and only out-of-scope P0/P1 findings become GitHub issues.**

**On the PR** — the default, and where nearly everything stays:

- **Inline comments** on the diff lines the findings are about.
- **One summary comment**, carrying:
  - **counts by severity** (P0 / P1 / P2 / P3),
  - the **run id**,
  - the **reviewed SHA**,
  - and a mandatory **"what was not covered"** section. *An unstated gap reads as a clean bill
    of health, and that is how a review does real damage.*

**As an issue** — only for a **P0 or P1 finding outside the reviewed PR's scope**: a real
defect the review happened to find, which this PR is not the place to fix.

| Element | Value |
|---|---|
| Title | `[Codex Review] <one-sentence claim>` |
| Labels | **`codex-review`**, plus the normal classification (`bug` / `enhancement` / `documentation`), plus **`critical`** when the finding is a P0 |
| First line of the body | `<!-- codex-fingerprint: <fingerprint> -->` — a hidden marker so a later run dedups instead of re-filing |
| Issue references | **Plain only** (`#N` / `Refs #N`). **Never** `Closes` / `Fixes` / `Resolves` ([issues & labels](03-issues-and-labels.md)) |

- **Search before filing.** Duplicates are worse than silence; the fingerprint marker exists so
  that search is exact.
- **In-scope findings are never filed as issues** — they are fixed in the PR under review.
- **The evidence pack stays under `.code-review-runs/<run-id>/`**, git-ignored, retained per
  [code-review retention](08-code-review-retention.md).

## Severity rubric

| Severity | Meaning | Effect |
|---|---|---|
| **P0** | **Blocks release** — exploitable security hole, data loss, a crash on a core path, or a broken build. | **Blocks the merge.** Filed as an issue, it **also gets `critical`**. |
| **P1** | **Fix this cycle.** | **Blocks the merge.** |
| **P2** | **Schedule it** — real, not urgent. | Does not block: becomes an issue **or** is accepted in the PR with a stated reason. |
| **P3** | **Summary only** — nits, observations, "consider". | Does not block; never filed as an issue. |

## "Review passed"

**A review has passed when there are no open P0 or P1 findings, every P2 is either filed as an
issue or accepted in the PR with a stated reason, and the P3s live only in the summary
comment.**

That is the whole test, and it is the condition for **merging** — checked by whoever merges,
after the dispositions are in. **It is a wider test than the reviewer's verdict**, which turns
on open P0/P1 alone ([What blocks a merge](#what-blocks-a-merge)): an `APPROVE` on a review that
raised a P2 says the stage is done, not that the P2 has been dealt with. So the two are checked
by different roles at different moments, and neither is a separate approval artifact to collect
— the AI Reviewer's GitHub approval is never what satisfies a merge gate.

## Labels

Exactly **three** labels belong to this stage — one requests the review, one marks what a review
produced, one says the review was **inherited** rather than requested:

| Label | Color | On what | Meaning |
|---|---|---|---|
| `codex-review` | `5319e7` | Issues | Filed by the AI Reviewer (Codex) from a review run — a P0/P1 finding outside a PR's scope. |
| `needs-ai-review` | `fbca04` | Pull requests | The PR requests the AI-review stage before merge. Removed by `main-wolfpack` on `APPROVE`. |
| `sop-fanout` | `bfdadc` | Pull requests | The PR claims [the byte-identical fan-out carve-out](#the-byte-identical-fan-out-carve-out) and inherits the source PR's review. It carries **no** `needs-ai-review` and **no** review request. |

[`scripts/bootstrap-labels.sh`](../../scripts/bootstrap-labels.sh) creates all three, idempotently,
alongside the rest of the SOP label set ([issues & labels](03-issues-and-labels.md)).

> **`sop-fanout` and `needs-ai-review` are mutually exclusive by construction.** One says a review
> is pending; the other says a review already happened and names it. A PR carrying both is a bug —
> either the identity proof failed and the label should be `needs-ai-review` alone, or it held and
> `sop-fanout` should stand alone.

**A review request is not a label, and never replaces one.** The request to `main-wolfpack`
assigns the work; the label is what the required check reads. Both rulesets, `sop-audit.sh`, and
every fleet PR list key on the **label**, and a review request alone cannot block a merge — which
is exactly why [the request command](#how-to-request-one) applies both in one line.

## Independence

**Independence is structural, not a promise.** It is preserved by what the AI Reviewer *cannot*
do, never by its good intentions:

- **The reviewer never edits the code it reviews.** The run folder
  `.code-review-runs/<run-id>/` inside the reviewed repo is the reviewer's **working directory
  and its only writable location**; the repository above it is **readable and unwritable**; and
  a write outside the run folder **fails instead of asking**. That last clause is the load-bearing
  one — a sandbox that *prompts* on a blocked write is no boundary at all for a non-interactive
  run, which either hangs on a question nobody answers or is waved through by whoever is
  watching. `repo-copy/` and build output stay legal *inside* the run folder; the quarantine is
  the folder, not the absence of a copy ([code-review retention](08-code-review-retention.md)).
- **The account that wrote a change never approves it, and the reviewer never writes one.** That
  is the rule the old "the reviewer never approves the fixes to its own findings" was reaching
  for. `main-wolfpack` re-reviewing the implementer's fixes to its own findings is the **intended
  loop**, not a violation — the reviewer did not author those fixes and, holding only triage,
  could not have. The moment one account both writes and blesses a change, the second opinion is
  gone; two accounts is what stops that.
- **The reviewer's approval never counts toward the `main` ruleset.** `.github/CODEOWNERS`
  names exactly one owner — the Admin — and no agent is ever added to it
  ([roles & permissions](09-roles-and-permissions.md)). `main-wolfpack` is deliberately not a
  code owner and never on a bypass list, so its `APPROVE` is a stage verdict and nothing else.
- **An implementer never approves their own PR.** On `develop` that is precisely why self-merge
  is gated on the local/CI suites plus this stage, rather than on a rubber-stamp approval.
- **The reviewer does not read the implementer's rationale first.** It reads the code and the
  diff, forms its own view, then treats the implementer's summary as a cross-check.

**Identity now *adds* a protection — it did not create the others.** The AI Reviewer posts as
`main-wolfpack`, identified additionally by the `[codex]` prefix and the run id
([above](#who-the-reviewer-posts-as--one-account-and-the-codex-prefix)). The prefix is an
**attribution** mechanism and attribution was never what made the review independent: every
bullet above held before the account existed and holds now, because the boundary is the sandbox,
re-proved on every setup check rather than asserted. What the account contributes is a *second,
independent* reason the first bullet is true — **the reviewing account cannot push.** Two
mechanisms, either sufficient, is the point; neither is load-bearing alone.

## The handoff contract

**Files are the interface.** The reviewer and the implementer do not share a session, so the
handoff is three files in one run folder — four when a re-review ran — and **this topic names them
without restating their schemas.**

| File | Written by | Read by | Carries |
|---|---|---|---|
| `findings.json` | **AI Reviewer** | AI Implementer | **Canonical.** One record per finding; everything else is derived from it. |
| `claude-summary.md` | **AI Reviewer** | AI Implementer | The prose handoff — what was reviewed, at what version, what matters most, **what was not covered**. **Read-only for the implementer.** |
| `claude-review-response.json` | **AI Implementer** | Admin / Maintainer | Per finding: **`fixed` / `rejected` / `deferred`**, each with a reason and the commit or PR that carries it. |
| `codex-verdicts.json` | **AI Reviewer** (re-review only) | Admin / Maintainer | Per **P0/P1** disposition it checked: **`confirmed-fixed` / `not-fixed` / `partially-fixed`**, the delta examined, and whether the failure case was actually run. **Absent from a first pass, and that is normal.** |

**The run folder:**

```
.code-review-runs/<run-id>/
├─ findings.json                 # canonical, written by the reviewer
├─ claude-summary.md             # prose handoff, read-only for the implementer
├─ claude-review-response.json   # the implementer's dispositions, same folder
├─ codex-verdicts.json           # the re-review's verdicts, same folder — a re-review only
└─ manifest.md                   # repo, branch, reviewed version, exact commit SHA, boundary
```

- **`<run-id>` carries the reviewed version** — e.g. `v1.1.0-20260829-0930`. A finding that
  cannot be traced to the exact code it was made against is not actionable a week later.
- **A scoped re-review stays in the folder it verifies — no new run id.** It appends
  `codex-verdicts.json` and its own row in `manifest.md`; it never writes a second `findings.json`.
  One review is one evidence pack: `Test-ReviewArtifacts.ps1` cross-checks only what sits in one
  folder, so a second run id would split the findings, the dispositions, and the verdicts that
  answer them across two packs and put the last of them beyond validation. The step-by-step is
  [runbook §5 (a)](runbooks/ai-review.md).
- **`.code-review-runs/` is git-ignored — per repo.** Never commit a run folder. It is the
  **evidence pack** that [code-review retention](08-code-review-retention.md) governs, and the
  reviewed **commit SHA in `manifest.md` is the canonical source snapshot**.
- **The ignore line is added one repo at a time, by the Admin** — there is no sweep. A repo that
  has not had it yet is a repo where a review run would show up as untracked files, so **the line
  goes in before that repo's first review**, tracked on the Notion task [*0. Before Tasks 1+: fix
  the review-envelope conflict…*](https://app.notion.com/p/3ccc70e5c7b481de976fe8aa12e46869)
  (ruling R-0.4). What a new repo starts with is the [new-repo bootstrap
  runbook](runbooks/new-repo-bootstrap.md)'s job;
  [`scripts/retrofit-repo.sh`](../../scripts/retrofit-repo.sh) appends it to an existing repo
  **only when it is already touching that repo for something else** — the ignore line is never
  by itself a reason to open a PR — and
  [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)'s `.gitignore` column is how the rollout
  is **measured rather than remembered**.

> **The schemas are not this topic's to define.** `findings.json`,
> `claude-review-response.json` and `codex-verdicts.json` belong to the Codex project —
> **`wolfpackdata/wp-codex-sop-public`**,
> [*task 6 — handoff contract*](https://app.notion.com/p/3cac70e5c7b4817eb22beb78995cd842). This
> SOP names the files, says who writes and reads each, and fixes where they live — **all of them in
> the one run folder, the re-review's verdicts included**; that project defines their fields.

## What a good finding contains

Every finding — inline comment, summary line, or filed issue — carries five things:

1. **The claim**, in one sentence.
2. **`file:line`** — where.
3. **A concrete failure scenario** — the inputs or state, then the wrong output or the crash.
4. **A severity** (P0–P3).
5. **A confidence**, and whether it was **verified by execution** or reasoned statically.

> **Execution depends on the machine, not just the reviewer.** On Windows the Codex sandbox runs
> as a separate account and reaches only **machine-scope** toolchains. A per-user Python, `uv`, or
> Store `pwsh` does not resolve there, and the review silently degrades to static. The install rule
> and its probe (`Verify-CodexSetup.ps1 -Envelope`) live in
> [`wp-codex-init`](https://github.com/wolfpackdata/wp-codex-init-public) `docs/01-install-and-paths.md`.
> How a run records a tool that won't resolve lives in
> [`wp-codex-sop`](https://github.com/wolfpackdata/wp-codex-sop-public)
> `skills/wp-independent-review/references/workspace.md`.

> **A finding without a failure scenario is an opinion, and is not filed.** Mark it as an
> opinion or drop it. Prefer **few high-signal findings** over exhaustive commentary — a noisy
> reviewer is an ignorable one.

## Out of scope for now

Two things this topic deliberately does **not** do yet:

- **CI-triggered review.** The trigger question is answered and the answer is *not* CI: the
  consumer runs on the reviewer's box, because Codex authenticates against a ChatGPT account a
  hosted runner cannot hold —
  [the trigger](#the-trigger--review_requested-for-main-wolfpack-stop-7b-2026-09-04). What is
  still out of scope is a review **launched unattended**: `scripts/review-queue.sh` defaults to a
  dry run, and turning the automation on is the Admin's call, not the loop's.
- **Gating on the findings themselves.** The required check gates on the **label**
  ([above](#what-blocks-a-merge)); nothing reads `findings.json` and refuses a merge on an open
  P0. Doing that means a job that can see the run folder — which is git-ignored and local — so
  it is a real design question, not a missing line of YAML. Until then the severity judgement
  stays with the roles, and the label is where that judgement is recorded.
