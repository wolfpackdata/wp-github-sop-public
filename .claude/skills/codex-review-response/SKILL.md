---
name: codex-review-response
description: Respond to a Codex AI review — read the findings on the PR threads (or findings.json after a break-glass local run), verify each one, answer it, file deferrals, and see the gate check through. Use whenever a review run has produced findings and Claude is the implementer answering them: "respond to the review", "the Codex findings", "disposition the findings", "the review came back", or when Codex comments on a PR or a local run leaves a run folder. Does not review code — that is the reviewer's half, and the same model must never do both.
---

# Responding to a Codex review

The AI-review loop has two halves. `wp-independent-review` (in `wp-codex-sop`) is Codex's; this
is Claude's. **You are the model being critiqued** — that is the fact this skill exists to
manage.

**The rules of the stage belong to
[`docs/sop/10-ai-review.md`](../../../docs/sop/10-ai-review.md)** — severity meanings, what
blocks a merge, the override, where findings land. **The artifact shapes belong to
`schemas/` in the `wp-codex-sop` repo.** This skill is the procedure between them; it cites both rather
than restating either.

## The pull you have to resist

Your incentives run toward agreeing with the reviewer, and both directions of failure look like
diligence:

- **Accepting a finding that does not hold.** Changing working code because a reviewer asserted
  something makes the review look productive and makes the code worse. `rejected` **with a
  demonstrated reason** is a good outcome, not a failure to cooperate.
- **Rejecting a finding because reproducing it is inconvenient.** "I read the code and it looks
  fine" is not a rebuttal to a stated failure scenario. If the reviewer ran it and you did not,
  they are ahead of you.

The test for both is the same and it is not a matter of judgement: **reproduce the failure
scenario.** A finding you have run is a finding you can dispose of honestly.

## 1. Read the findings

**Which review ran decides where the findings are, and where your answers go.**

**Native review — the default.** `chatgpt-codex-connector[bot]` posts one inline comment per
finding. There is no run folder, so skip the rest of this step and step 3's files:

```bash
gh api "repos/$REPO/pulls/<N>/comments" --paginate \
  --jq '.[] | select(.user.login == "chatgpt-codex-connector[bot]") | {id, path, line, body}'
```

**Break-glass local review** (it leaves `.code-review-runs/<run-id>/`): read in this order.
**`findings.json` first. `claude-summary.md` second.** The JSON is canonical; the prose is a
cross-check, and reading it first lets its framing decide what you look at.

Then read `not_covered` deliberately, in both files. It is what the review did *not* look at, so
it is the part of the diff still carrying whatever risk it started with — and it is the section
most easily skimmed past.

**Both of the reviewer's files are read-only for you.** Never edit `findings.json` or
`claude-summary.md` — not to fix a typo, not to correct a claim you think is wrong. One writer
per file is the only thing stopping the critiqued model from quietly softening the critique. Your
disagreement goes in **your** file, as a `rejected` disposition with a reason.

## 2. Verify each finding before disposing of it

Run the failure scenario. Then:

| Disposition | Means | Also required |
|---|---|---|
| `fixed` | You ran the failure case, changed the code, and ran it again — it no longer fails. | the `commit` or `pr` carrying it |
| `rejected` | The finding does not hold, and you can say why. | a reason that engages the stated scenario |
| `deferred` | Real, but not here. | the `issue` number carrying it forward |

- **"Fixed" is a claim about execution, not about the diff.** If you only read the change,
  say so in the reason rather than implying more.
- **Deferring without filing is dropping.** The issue number is the whole difference.
- **Every finding gets a disposition.** An unanswered finding is not an accepted one, and a P1
  with no disposition still blocks the merge.
- When the fix ends up **broader than the finding** — a class of bug rather than the instance —
  say that in the reason. It is the most useful thing a response can contain and the most
  commonly lost.

## 3. Record the dispositions

**Native review:** reply on each finding's own thread with the disposition and its commit, reason
or issue, then resolve the thread. That is the whole record:

```bash
gh api "repos/$REPO/pulls/<N>/comments/<comment-id>/replies" -f body="<disposition>"
```

**Break-glass local review:** write both artifacts.

```powershell
# The durable record. Shape and required fields: wp-codex-sop/schemas/
$RUN = ".code-review-runs/<run-id>"
# ... write $RUN/claude-review-response.json ...
<clone-root>/wp-codex-sop/scripts/Test-ReviewArtifacts.ps1 -RunFolder $RUN -RequireResponse

# The readable half, derived from it. One comment, on the reviewed PR.
gh pr comment <N> -R "$REPO" --body-file $RUN/response-summary.md
```

Both are required. The JSON is what a later reader reconstructs the round from; the PR comment is
what a human scrolling the PR actually sees. **Validate before commenting** — a response that
fails the contract is one a tool will silently skip later.

Your comment carries **no `[codex]` prefix**. That marker is the reviewer's, and putting it on
implementer output destroys the one signal that distinguishes them.

## 4. Re-review is scoped, and it is the reviewer's

**Native review (`chatgpt-codex-connector[bot]`): comment `@codex review` after every push** — it
never re-runs on a push. The rest of this section is the local `main-wolfpack` route.

After pushing fixes for P0/P1 findings **and posting the dispositions**, **re-request the
reviewer** and then run a **scoped re-review against the new head sha, limited to those findings**
— not a fresh full review. A full re-run costs a full budget, and a reviewer with a fresh mandate
finds fresh things, which is how a round that should have closed grows a second one.

**It runs in the *same* run folder** — `$RUN` from the first pass, no new run id and no `mkdir`.
The reviewer **appends `codex-verdicts.json`** (one record per P0/P1 disposition it checked; shape:
`wp-codex-sop/schemas/codex-verdicts.schema.json`) and adds its own row to `manifest.md`. It never
writes a second `findings.json`. All four files are **one** evidence pack, and
`Test-ReviewArtifacts.ps1` cross-checks only what sits in one folder — a second run id puts the
verdicts beyond validation. **One round:** a disposition still in dispute after that one pass goes
to the **Admin**, not to another model cycle.

```bash
gh pr edit <N> -R "$REPO" --add-reviewer main-wolfpack   # GitHub cleared the request on submit
NEW_SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Re-review PR #<N> of $REPO (head $NEW_SHA): verification pass, P0/P1 only, against findings.json and claude-review-response.json in this folder. The repository root is two levels above your working directory (../..): read it, never write it. Append codex-verdicts.json here and add this pass's row to manifest.md." < /dev/null
```

The invocation line is the one in
[`docs/sop/runbooks/ai-review.md`](../../../docs/sop/runbooks/ai-review.md) §5 (a), byte for byte.
If the two ever differ, the runbook is the rule.

**Re-requesting is not optional.** GitHub clears a review request the moment a review is
submitted, so without it the PR is not in `main-wolfpack`'s queue and nothing records that the
stage is live again.

**You do not verify your own fixes.** The re-review is `main-wolfpack`'s — a different account
from the one that wrote the fixes, which is the point; your job is the fix and the
disposition. **It ends in a verdict** (`APPROVE` / `REQUEST_CHANGES`) like any other review. If the re-review cannot run — no quota, a broken envelope — say so **in the PR**
and leave the finding open. A verification that did not happen is never a verification that
passed. (`wp-codex-init` #22 is the worked example of recording that honestly.)

## 5. Close out

**An open P0 or P1 blocks the merge.** Either resolve it, or the **Admin** overrides in writing,
in the PR, with a reason — and only the Admin.

**You never remove `needs-ai-review`.** On the local route `main-wolfpack` removes it when it submits `APPROVE`,
and that removal is **the reviewer's assertion that no P0 or P1 is open** — that and nothing
more. **The P2s are yours:** the reviewer cannot certify that a P2 it has just published was
filed or accepted, so *review passed* stays a wider test than the verdict
([topic 10](../../../docs/sop/10-ai-review.md#review-passed)), and an `APPROVE` on a review that
raised a P2 does not dispose of it. The required status check
`needs-ai-review must be clear` gates the merge: it goes green when the label comes off, or **with
the label still on** when a completed native review of the head SHA has no unresolved findings. The
native review never clears a PR that changes any `AGENTS.md` or adds or removes a
`Code Review Rules` heading; that one takes the local route or the Admin's written override
(the reusable `.github/workflows/ai-review-gate.yml` in `wp-github-sop`, which every repo reaches
through a stub or a local copy), so removing it yourself would be forging the reviewer's
assertion to unblock yourself. The Admin's written override is the only other way it comes off.

```bash
HEAD="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"   # read the check, not the label
gh api "repos/$REPO/commits/$HEAD/status" --jq '.statuses[] | select(.context=="needs-ai-review must be clear") | .state'
```

If it is `pending`, the stage did not complete. Never clear the label. What to do depends on why:

- **A finding you `rejected` or `deferred`, or a P2 you accepted instead of fixing (native):** do not
  ask for another review. Hand the PR to the **Admin**, naming the finding and your reason, for the
  written override
  ([topic 10](../../../docs/sop/10-ai-review.md#when-the-admins-written-override-is-the-way-through)).
- **You pushed and no review covers the new head:** comment `@codex review` (native), or run the
  scoped re-review in step 4 (local).

Once it is `success`, merge per
[`github-gitflow`](../github-gitflow/SKILL.md), and `fixed-on-develop` the issues the PR **delivered** — the branch-number issue or the `Delivers:` lines, never a `Refs` citation ([topic 03](../../../docs/sop/03-issues-and-labels.md#what-a-merged-pr-delivers)).

**If `gh pr merge` then refuses a pull request whose checks all look green, the gate is broken —
fix the gate.** Never reach for the REST `PUT .../pulls/N/merge` endpoint: it succeeds only
because the Admin bypass admits it, GitHub records the push as `result: bypass` with
`required_status_checks: fail`, and it is the same act as `--admin` without saying so. A merge
that must proceed anyway takes a written Admin override in the PR body plus the rule-suite id in
the record
([topic 10](../../../docs/sop/10-ai-review.md#a-merge-refusal-is-a-signal-to-fix-the-gate-never-to-route-around-it)).

## Retention

A native review leaves no pack; the PR is the record. A break-glass run folder is the evidence pack: `.code-review-runs/` is git-ignored in every repo and
**never committed**. Keep failed and superseded runs that influenced a decision. Full policy:
[`docs/sop/08-code-review-retention.md`](../../../docs/sop/08-code-review-retention.md).
