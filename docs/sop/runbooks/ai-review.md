# Runbook — AI Review

The step-by-step for the AI-review stage: **request → review → respond → resolve or override →
merge**. The rules are [topic 10](../10-ai-review.md); the roles are
[roles & permissions](../09-roles-and-permissions.md). This is the *how*.

Two variants, and the difference is only the last two steps:

| Variant | When | Ends with |
|---|---|---|
| **`develop` PR** (risk-tiered) | The diff touches auth, data migration, security, release tooling, CI, rulesets, or the SOP/skills other agents obey. | `gh pr merge --squash` — the Maintainer (or the AI Implementer under their identity) self-merges. |
| **Release PR** (`develop` → `main`) | **Every** release, no exceptions. | **AI review first, then the Admin's approval, in that order** — then `gh pr merge --merge`. |

> Set the repo once — resolve it from git, never from the folder name
> ([repo resolution](../06-repo-resolution.md)):
>
> ```bash
> REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
> ```

---

## Variant A — a risk-tiered `develop` PR

### 1. Request the review

```bash
gh pr edit <N> -R "$REPO" --add-label needs-ai-review --add-reviewer main-wolfpack
gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid   # the head SHA the review pins to
```

**Both halves are the request, and both are required.** The label is what the required check
reads and what makes the PR's pending state visible in a PR list; the review request to
`main-wolfpack` is the assignment. A review request cannot block a merge, so it never replaces
the label ([topic 10 → Labels](../10-ai-review.md#labels)). Capture the **head SHA**: the review
is made against exactly that commit, and the run id records it.

### 2. Run the review

**Create the run folder first, then run the reviewer inside it.**

```bash
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
RUN=".code-review-runs/<version>-$(date +%Y%m%d-%H%M)"      # run id carries the reviewed version
mkdir -p "$RUN"
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Review PR #<N> of $REPO (head $SHA) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here." < /dev/null
```

- **`mkdir -p "$RUN"` is not optional.** `-C "$RUN"` needs the folder to exist, and the reviewer's
  sandbox is rooted at it — it cannot create its own working directory.
- **`codex exec` is the non-interactive form**, and `< /dev/null` keeps it that way so the run
  cannot block on stdin. **Interactive `codex -p review` is for a human sitting at a prompt** —
  never script it, and never use it here.
- **Run id carries the reviewed version** — `v1.1.0-20260829-0930`.
- `.code-review-runs/` is **git-ignored**; never commit the run folder. If the repo doesn't ignore
  it yet, add the line before the first review there ([topic 10 → The handoff
  contract](../10-ai-review.md#the-handoff-contract)).
- **The implementer does not run this against their own change and then bless it** — the
  reviewer is a **different account** (`main-wolfpack`) with its own minimal-scope credential,
  quarantined in the run folder, which is its **only writable
  location**; a write outside it fails rather than asks
  ([topic 10 → Independence](../10-ai-review.md#independence)).

### 3. The reviewer submits the review

> **The reviewer posts as `main-wolfpack`, and every comment below is still prefixed `[codex]`.**
> The account says which credential posted; the prefix says which agent wrote. Both are required.
> Its first act inside the envelope is the preflight `gh api user --jq .login`, which must print
> `main-wolfpack` — anything else and the review does not run. See
> [topic 10 → Who the reviewer posts as](../10-ai-review.md#who-the-reviewer-posts-as--one-account-and-the-codex-prefix).

Findings go **on the PR as one submitted review with a verdict**: inline comments on the diff
lines, plus the summary body carrying the counts by severity, the run id, the reviewed SHA, and
the mandatory **"what was not covered"** section.

```bash
# One review object: the verdict, the summary body, and the inline comments together.
cat > review.json <<'JSON'
{
  "commit_id": "<reviewed sha>",
  "event": "REQUEST_CHANGES",
  "body": "[codex] …counts, run id, reviewed SHA, what was not covered…",
  "comments": [
    { "path": "src/x.ts", "line": 42, "body": "[codex] P1 — …" }
  ]
}
JSON
gh api -X POST repos/{owner}/{repo}/pulls/<N>/reviews --input review.json
```

- **`event` is the verdict, and it turns on one thing: whether a P0 or P1 is open.**
  **`REQUEST_CHANGES`** when one is — as in the example above, which carries a P1 — and
  **`APPROVE`** when none is. Nothing else moves it: P2 and P3 never block, so a review whose
  worst finding is a P2 still submits `APPROVE`. A stage that ends in a bare `--comment` review
  has not ended.
- **`APPROVE` is not the same as ["review passed"](../10-ai-review.md#review-passed).** The
  verdict is the reviewer's, decided on what it found; *review passed* is the **merge**
  condition, and it additionally requires every P2 to be filed or accepted in writing — which
  can only happen **after** the review is published, so the reviewer could never have certified
  it. The implementer disposes of the P2s; whoever merges checks that they were.
- **One review object**, so the PR shows one review rather than N stray comments. Set
  `commit_id` to the reviewed SHA so the verdict is pinned to what was actually read.
- The run's `manifest.md` records `reviewer_login`, `review_id`, and `verdict` — the three
  facts that let anyone re-derive the timeline from the evidence pack.

**Out-of-scope P0/P1 findings only** become issues:

```bash
gh issue create -R "$REPO" \
  --title "[Codex Review] <one-sentence claim>" \
  --label codex-review --label bug \
  --body "<!-- codex-fingerprint: <fingerprint> -->

<claim, file:line, concrete failure scenario, severity, confidence>

Found reviewing #<N> (run \`<run-id>\`, head <sha>). Refs #<N>."
```

- Add **`critical`** when the finding is a **P0**.
- **Search first** — the fingerprint marker is what makes dedup exact.
- **Never** `Closes` / `Fixes` / `Resolves`. Reference plainly.
- The post goes out as `main-wolfpack`, and the title still carries `[Codex Review]` while the
  body still says **"produced by Codex · run `<run-id>`"**. The account names the credential; the
  text names the agent, and the account never substitutes for it.

### 4. The implementer responds — file *and* comment

Two artifacts, both required. The JSON is the durable record; the PR comment is what a human
reading the PR actually sees.

```bash
# 1) the per-finding dispositions, in the same run folder
#    each finding: fixed | rejected | deferred, with a reason and the commit or PR
$EDITOR .code-review-runs/<run-id>/claude-review-response.json

# 2) the human-readable summary, on the PR
gh pr comment <N> -R "$REPO" --body-file .code-review-runs/<run-id>/response-summary.md
```

- **`fixed`** — name the commit that fixes it.
- **`rejected`** — say why the finding does not hold. A rejection with no reason is not a
  disposition.
- **`deferred`** — link the issue that carries it forward. A P2 is deferred by *filing it* or
  by **accepting it in the PR with a stated reason**; a P0/P1 cannot be deferred without an
  override (next step).

### 5. Resolve or override

**A `REQUEST_CHANGES` verdict leaves the label on, and merge is blocked while a P0 or P1 is
open.** Two ways out, and only two:

```bash
# (a) Resolve — push the fixes, post the dispositions, then RE-REQUEST the reviewer:
#     GitHub clears a review request the moment a review is submitted, so this is what
#     puts the PR back in main-wolfpack's queue.
gh pr edit <N> -R "$REPO" --add-reviewer main-wolfpack

#     Then re-review, SCOPED TO P0/P1 ONLY — in the SAME run folder ($RUN from step 2).
#     No new run id, no mkdir: the folder already exists and already holds the review
#     being verified.
NEW_SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Re-review PR #<N> of $REPO (head $NEW_SHA): verification pass, P0/P1 only, against findings.json and claude-review-response.json in this folder. The repository root is two levels above your working directory (../..): read it, never write it. Append codex-verdicts.json here and add this pass's row to manifest.md." < /dev/null

# (b) Override — the ADMIN, with a reason, in the PR.
gh pr comment <N> -R "$REPO" --body "Admin override: <reason>"
```

- **Re-review is scoped, and it ends in a verdict again.** It re-checks the P0/P1 findings
  against the new head SHA — it is not a fresh full review, and it does not reopen P2/P3 debate —
  and it submits `APPROVE` or `REQUEST_CHANGES` like any other review.
- **A re-review runs in the *same* run folder and appends `codex-verdicts.json`** — one record per
  P0/P1 finding whose disposition it checked, plus its own row in `manifest.md`'s identity table
  (the stage now holds two submissions, and one row per pass is what keeps a reader from taking
  the stale one). It **never writes a second `findings.json`**. The shape is
  `wp-codex-sop/schemas/codex-verdicts.schema.json`'s to define, not this runbook's.
- **Why the same folder.** The three handoff files and the verdicts that answer them are **one**
  evidence pack: `Test-ReviewArtifacts.ps1` cross-checks only what sits in one folder, so a second
  run id splits a single review across two packs and puts the verdicts beyond validation. It is
  also the cheap path — a verification pass, not a fresh mandate.
- **One round cap.** One verification pass, then stop. A disposition still in dispute after that
  one pass goes to the **Admin** — the override below — never to another model cycle.
- **Only the Admin overrides**, and **the reason is written in the PR** — that comment is the
  audit trail. The same override is how a risk-tiered PR merges when **no** review was run at
  all.

### 6. Merge and clean up

**By this point `needs-ai-review` is already off** — `main-wolfpack` removed it when it submitted
`APPROVE`. That is what turns the required check green and unblocks the button. **The one
exception:** on [the native Codex verdict](../10-ai-review.md#a-second-path-the-native-codex-verdict-available-not-yet-the-default)
the label stays on and the check is green anyway — a completed, clean native review of the head
SHA. Read the check, not the label, before merging.

```bash
gh pr view <N> -R "$REPO" --json labels -q '.labels[].name'  # confirm: no needs-ai-review (native path: still on)
gh pr view <N> -R "$REPO" --json statusCheckRollup -q '.statusCheckRollup[] | select(.context == "needs-ai-review must be clear") | .state'  # SUCCESS
gh pr merge -R "$REPO" <N> --squash --delete-branch
gh issue edit <M> -R "$REPO" --add-label fixed-on-develop    # every issue the PR delivered
```

- **The implementer never removes `needs-ai-review`.** The label means *pending*, and taking it
  off is the reviewer's act of saying the stage passed. If `main-wolfpack` posted with no open
  P0/P1 but left the label on and the check still pending, the stage is incomplete — re-run the invocation rather than
  clearing it yourself. The Admin's written override is the only other way it comes off.
- The rest of the merge is unchanged: squash, delete the branch, label the issues the PR
  [delivered](../03-issues-and-labels.md#what-a-merged-pr-delivers) — its branch number, or
  its `Delivers:` lines; a `Refs #N` labels nothing. `fixed-on-develop.yml` does this where it
  is installed; label by hand where it is not ([fix-round runbook](fix-round.md)).

---

## Variant B — the release PR (`develop` → `main`)

Everything above applies, with **one ordering rule that is not negotiable**:

> **AI review first, the Admin's approval second.** The AI review **is** the external review
> the [release runbook](release.md) demands; the Admin's Code Owner approval is what actually
> satisfies the `main` ruleset. The review is *input to* that approval, never a substitute
> ([roles & permissions](../09-roles-and-permissions.md)).

1. **The Admin signs off** on releasing (verified against real data) and the release PR is
   opened — [release runbook §1–§3](release.md).
2. **Get the review on the release PR**, by either route: the native Codex review of the head
   SHA ([the native verdict](../10-ai-review.md#a-second-path-the-native-codex-verdict-available-not-yet-the-default); comment `@codex review` after each push, since nothing
   re-reviews on a push), or the local review — steps 1–3 above, unchanged. A release PR takes
   the native route like any other pull request (Admin decision 2026-12-09, #226). Required on
   **every** release PR; there is no risk tiering on `main`.
3. **Respond** — step 4 above. On a release PR, prefer **resolving** a P0/P1 over overriding:
   an override on a release is the loudest one there is.
4. **The Admin approves** — after, and only after, the review has passed:

   ```bash
   gh pr review <N> -R "$REPO" --approve      # the ADMIN, as Code Owner
   ```

   > **Two distinct accounts now appear in the release PR's timeline, in this order:**
   > the reviewer's verdict (the Codex app's clean review of the head, or `main-wolfpack`'s
   > submitted `APPROVE`) — the **stage** verdict, which satisfies nothing in
   > the ruleset — and then the Admin's approval as Code Owner, which is the one the `main`
   > ruleset reads. Do not read the first as the second; the reviewer is deliberately not a code
   > owner ([roles & permissions](../09-roles-and-permissions.md#codeowners)).
   >
   > **While the Admin is the only Code Owner and opened the PR themselves, GitHub forbids
   > self-approval** — the Admin merges via the ruleset **bypass**, which the PR timeline
   > records as a bypass. Say so; do not describe it as a second pair of eyes. See
   > [roles & permissions](../09-roles-and-permissions.md).

5. **Merge with a merge commit** — never squash a release. The gate check
   `needs-ai-review must be clear` is already green: the label removed by `main-wolfpack` on
   `APPROVE`, or a clean native Codex verdict at the head SHA with the label still on:

   ```bash
   gh pr merge -R "$REPO" <N> --merge         # NOT --squash; do NOT pass --delete-branch
   ```

6. Continue with the [release runbook](release.md) — §5 tag/publish, §6 ask the Admin which
   shipped issues to close.

---

## The evidence pack

Whichever variant ran, the run folder is the record ([code-review
retention](../08-code-review-retention.md)):

```
.code-review-runs/<run-id>/
├─ findings.json                 # canonical — the AI Reviewer's output
├─ claude-summary.md             # prose handoff; read-only for the implementer
├─ claude-review-response.json   # the implementer's dispositions
├─ codex-verdicts.json           # the re-review's verdicts — same folder; absent from a first pass
└─ manifest.md                   # repo, branch, reviewed version, exact commit SHA, boundary
```

Git-ignored, never committed; **release-review packs are retained indefinitely**, quarantine
copies 30–90 days. The reviewed **commit SHA is the canonical source snapshot** — do not retain
a `repo-copy/` to preserve committed source.

## Checklist

- [ ] Repo resolved from git (`REPO=…`), not from the folder name.
- [ ] `needs-ai-review` added **and a review requested from `main-wolfpack`** (one command);
      **head SHA captured** for the run.
- [ ] Run folder **created first** (`mkdir -p "$RUN"`), then `codex exec -p review -C "$RUN" …
      < /dev/null`; run id **carries the reviewed version**; the folder lives under
      `.code-review-runs/` and is **not committed**.
- [ ] Review **submitted by `main-wolfpack`** as one review object with a verdict (`APPROVE` /
      `REQUEST_CHANGES`): inline comments **plus** the summary body with counts by severity, run
      id, reviewed SHA, and **"what was not covered"**.
- [ ] Issues filed **only** for out-of-scope **P0/P1** — `[Codex Review]` title,
      `codex-review` (+ `critical` for P0), fingerprint marker first line, **no closing
      keywords**, searched for duplicates first.
- [ ] `claude-review-response.json` written (`fixed` / `rejected` / `deferred`, each with a
      reason and a commit/PR) **and** a dispositions comment posted on the PR.
- [ ] **No open P0/P1** — resolved and re-reviewed **scoped to P0/P1 only, in the same run folder**
      (`codex-verdicts.json` appended, no new run id, one round), *or* an **Admin override with a
      stated reason written in the PR**.
- [ ] Every P2 filed as an issue or accepted in the PR with a reason; P3s summary-only.
- [ ] **`develop`:** squash-merged, branch deleted, issues labeled `fixed-on-develop`.
- [ ] **Release:** review passed **before** the Admin approved; merged with `--merge`; branch
      **not** deleted.
- [ ] `needs-ai-review` **removed by `main-wolfpack` on `APPROVE`** — never by the implementer.
      The stage is complete.
