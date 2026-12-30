# Runbook — AI Review

The step-by-step for the AI-review stage: **open → review → answer → re-review → merge**. The
rules are [topic 10](../10-ai-review.md); the roles are
[roles & permissions](../09-roles-and-permissions.md). This is the *how*.

Two variants, and the difference is only the last steps:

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

### 1. Open the PR with the label

```bash
gh pr create -R "$REPO" --base develop --label needs-ai-review --title "<title>" --body-file <body.md>
```

Codex reviews when the PR opens, or when a draft is marked ready. The label starts nothing; it
makes the gate hold the merge. On a PR that is already open, add the label and comment
`@codex review`.

**A PR that changes an `AGENTS.md` or `AGENTS.override.md`, or adds or removes a
`Code Review Rules` heading, never clears on the native review** — plan for
[step 4](#4-override--the-admin-in-writing), or until #214
[step 5](#5-break-glass--the-local-review).

### 2. Answer every finding

```bash
gh api "repos/$REPO/pulls/<N>/comments" --paginate \
  --jq '.[] | select(.user.login == "chatgpt-codex-connector[bot]") | {id, path, line, body}'
gh api "repos/$REPO/pulls/<N>/comments/<comment-id>/replies" -f body="<disposition>"
```

Run the failure scenario, then reply on the finding's own thread and resolve it:

- **`fixed`** — name the commit that fixes it.
- **`rejected`** — say why the finding does not hold. A rejection with no reason is not a
  disposition. It ends in [step 4](#4-override--the-admin-in-writing).
- **`deferred`** — link the issue that carries it forward. A P2 is deferred by *filing it* or
  by **accepting it in the PR with a stated reason**; a P0/P1 cannot be deferred without an
  override. An unfixed finding of any severity leaves the native verdict unresolved, so it ends in
  step 4 too.

### 3. Push, then ask for a re-review

```bash
git push origin <branch>
gh pr comment <N> -R "$REPO" --body "@codex review"
```

**Every push needs that comment.** Nothing re-reviews on a push, and the old verdict names the old
commit, so the gate is back to pending until the new head has its own. Repeat steps 2 and 3 until
the check is green, or until only step 4 findings are left.

### 4. Override — the Admin, in writing

```bash
gh pr comment <N> -R "$REPO" --body "Admin override: <reason>"
gh pr edit <N> -R "$REPO" --remove-label needs-ai-review      # the ADMIN, never the implementer
```

**Only the Admin overrides**, and **the reason is written in the PR** — that comment is the audit
trail. It is the way through for a rejected finding, for a P2 filed or accepted instead of fixed,
for a PR that edits the review rules, and for a risk-tiered PR that merges with **no** review
([topic 10](../10-ai-review.md#when-the-admins-written-override-is-the-way-through)).

### 5. Break-glass — the local review

**Skip this step unless** the cloud review is down, the Admin wants a deep audit, or, until #214,
the PR edits the review rules ([topic 10](../10-ai-review.md#break-glass--the-local-review)). It
needs a machine with the Codex `review` profile. **After #214 it leaves findings only and clears
nothing**: the gate then waits for step 3 or step 4.

**Create the run folder first, then run the reviewer inside it.**

```bash
SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
RUN=".code-review-runs/<version>-$(date +%Y%m%d-%H%M)"      # run id carries the reviewed version
mkdir -p "$RUN"
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Review PR #<N> of $REPO (head $SHA) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here." < /dev/null
```

- **`mkdir -p "$RUN"` is not optional.** The reviewer's sandbox is rooted at that folder, its
  **only writable location**, and it cannot create its own working directory.
- **`< /dev/null` keeps the run from blocking on stdin.** Never script interactive
  `codex -p review`.
- `.code-review-runs/` is **git-ignored**; never commit the run folder. If the repo doesn't ignore
  it yet, add the line first ([topic 10 → The handoff
  contract](../10-ai-review.md#the-handoff-contract)).

**The reviewer submits one review object.** Its first act is `gh api user --jq .login`, which must
print `main-wolfpack` or the review does not run. `event` is `REQUEST_CHANGES` when a P0 or P1 is
open and `APPROVE` when none is; `commit_id` pins it to the reviewed SHA; every body starts
`[codex]`:

```bash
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

The run's `manifest.md` records `reviewer_login`, `review_id` and `verdict`. **Out-of-scope P0/P1
findings only** become issues — search first, add **`critical`** for a P0, and never use a closing
keyword:

```bash
gh issue create -R "$REPO" \
  --title "[Codex Review] <one-sentence claim>" \
  --label codex-review --label bug \
  --body "<!-- codex-fingerprint: <fingerprint> -->

<claim, file:line, concrete failure scenario, severity, confidence>

Found reviewing #<N> (produced by Codex · run \`<run-id>\`, head <sha>). Refs #<N>."
```

**The implementer answers in two places, both required** — the JSON is the durable record, the PR
comment is what a human reads:

```bash
$EDITOR .code-review-runs/<run-id>/claude-review-response.json   # fixed | rejected | deferred
gh pr comment <N> -R "$REPO" --body-file .code-review-runs/<run-id>/response-summary.md
```

**Then two ways out:**

```bash
# (a) Resolve — push the fixes, post the dispositions, then RE-REQUEST the reviewer, because
#     GitHub clears a review request the moment a review is submitted. Then re-review, SCOPED TO
#     P0/P1 ONLY, in the SAME run folder: no new run id, no mkdir.
gh pr edit <N> -R "$REPO" --add-reviewer main-wolfpack
NEW_SHA="$(gh pr view <N> -R "$REPO" --json headRefOid -q .headRefOid)"
codex exec -p review -C "$RUN" "Use the wp-independent-review skill. Re-review PR #<N> of $REPO (head $NEW_SHA): verification pass, P0/P1 only, against findings.json and claude-review-response.json in this folder. The repository root is two levels above your working directory (../..): read it, never write it. Append codex-verdicts.json here and add this pass's row to manifest.md." < /dev/null

# (b) Override — step 4.
```

- **The re-review ends in a verdict again.** It checks the P0/P1 dispositions against the new head,
  does not reopen P2/P3 debate, and appends `codex-verdicts.json` plus its own row in
  `manifest.md`. It **never writes a second `findings.json`**, and it stays in the same folder
  because `Test-ReviewArtifacts.ps1` cross-checks only what sits in one folder.
- **One round cap.** One verification pass, then stop. A disposition still in dispute goes to the
  **Admin**, never to another model cycle.

### 6. Merge and clean up

**Read the check, not the label.** On the native review the label is still on when the check goes
green.

```bash
gh pr view <N> -R "$REPO" --json statusCheckRollup -q '.statusCheckRollup[] | select(.context == "needs-ai-review must be clear") | .state'  # SUCCESS
gh pr merge -R "$REPO" <N> --squash --delete-branch
gh issue edit <M> -R "$REPO" --add-label fixed-on-develop    # every issue the PR delivered
```

- **The implementer never removes `needs-ai-review`.** If the check is pending, the stage is not
  done. Head not reviewed yet: comment `@codex review`. A finding rejected, or filed or accepted
  instead of fixed: take step 4, not another review.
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
   opened with `needs-ai-review` — [release runbook §1–§3](release.md).
2. **The native review runs on it**, as in steps 1–3. Required on **every** release PR; there is no
   risk tiering on `main`.
3. **Answer** — step 2 above. On a release PR, prefer **resolving** a P0/P1 over overriding:
   an override on a release is the loudest one there is.
4. **The Admin approves** — after, and only after, the review has passed:

   ```bash
   gh pr review <N> -R "$REPO" --approve      # the ADMIN, as Code Owner
   ```

   > **Two identities appear in the release PR's timeline, in this order:** the AI Reviewer's
   > verdict, which satisfies nothing in the ruleset, and then the Admin's approval as Code Owner,
   > which is the one the `main` ruleset reads. Do not read the first as the second; the reviewer is
   > deliberately not a code owner ([roles & permissions](../09-roles-and-permissions.md#codeowners)).
   >
   > **While the Admin is the only Code Owner and opened the PR themselves, GitHub forbids
   > self-approval** — the Admin merges via the ruleset **bypass**, which the PR timeline
   > records as a bypass. Say so; do not describe it as a second pair of eyes. See
   > [roles & permissions](../09-roles-and-permissions.md).

5. **Merge with a merge commit** — never squash a release. The gate check
   `needs-ai-review must be clear` is already green:

   ```bash
   gh pr merge -R "$REPO" <N> --merge         # NOT --squash; do NOT pass --delete-branch
   ```

6. Continue with the [release runbook](release.md) — §5 tag/publish, §6 ask the Admin which
   shipped issues to close.

---

## The evidence pack

**A native review leaves no pack: the PR is the record.** After a break-glass review, the run folder
is the record ([topic 10 → The handoff contract](../10-ai-review.md#the-handoff-contract) names its
files). It is git-ignored and never committed; **release-review packs are retained indefinitely**,
quarantine copies 30–90 days ([code-review retention](../08-code-review-retention.md)). The reviewed
**commit SHA is the canonical source snapshot** — do not retain a `repo-copy/` to preserve committed
source.

## Checklist

- [ ] Repo resolved from git (`REPO=…`), not from the folder name.
- [ ] PR opened with `needs-ai-review`; the native review ran.
- [ ] Every finding answered on its thread — `fixed` / `rejected` / `deferred`, each with a commit,
      a reason or an issue — and the thread resolved.
- [ ] `@codex review` commented after **every** push.
- [ ] **No open P0/P1**, or an **Admin override with a stated reason written in the PR**.
- [ ] Every P2 fixed, filed as an issue, or accepted in the PR with a reason.
- [ ] The check `needs-ai-review must be clear` is **green at the head SHA**; the implementer did not
      touch the label.
- [ ] **`develop`:** squash-merged, branch deleted, issues labeled `fixed-on-develop`.
- [ ] **Release:** review passed **before** the Admin approved; merged with `--merge`; branch
      **not** deleted.
- [ ] **Break-glass only:** run folder created first and **not committed**; the review submitted as one
      object with a verdict; `claude-review-response.json` written **and** posted; at most one scoped
      re-review, in the same folder.
