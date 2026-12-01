# Skills Smoke Test

This doc accumulates runs, newest last: **Run 1 — 2026-07-10** (below), **Run 2 — 2026-08**
(the roles / reviewable-issue / AI-review round), **Run 3 — 2026-09-02** (the AI-review stage
itself, run for real as `main-wolfpack`).

A quick end-to-end validation that the skills this workbench produced work and follow the
SOP — **`create-github-issue`** and **`github-gitflow`** in runs 1 and 2, and in run 3 the
**AI-review loop**: the reviewer's `wp-independent-review` and the implementer's
`codex-review-response`, against [`runbooks/ai-review.md`](runbooks/ai-review.md).
(`new-repo-bootstrap` is out of scope — exercising it end to end needs a throwaway repository,
not this one — as are the `notion-*` skills, which were not authored here.)

Target repo: `wolfpackdata/wp-github-sop-public`. Within a run the tests are chained so their
artifacts are real and useful, not throwaway.

## Run 1 — plan (2026-07-10)

**Preconditions:** `gh` authenticated, `wolfpackdata/wp-github-sop-public` resolvable from git,
issues enabled, SOP labels present. (All confirmed before running.)

1. **`create-github-issue`** — follow the skill to file a real `documentation` issue
   ("index this smoke-test doc in the SOP READMEs"). **Verify:** repo resolved from git (not
   the folder), label applied on creation, Conventional `docs:` title, structured body,
   plain issue references (no closing keywords), and that it stops after creating.

2. **`github-gitflow`** — drive that issue through the full flow: branch `docs/<N>-…` off
   `develop`, make the real change (add this doc to the README indexes), open a PR with
   `Refs #N` (no closing keyword), squash-merge into `develop`, delete the branch, add
   `fixed-on-develop` to the issue, and **leave the issue open**. **Verify:** branch naming,
   plain refs, squash-merge, branch deleted, label added, issue still open.

## Run 1 — results (2026-07-10)

Both skills validated end-to-end. One process lesson surfaced (below).

### 1. `create-github-issue` — ✅ PASS

Filed [issue #3](https://github.com/wolfpackdata/wp-github-sop-public/issues/3) by following the
skill.

| Check | Result |
|---|---|
| Repo resolved from git (not the folder) | ✅ `wolfpackdata/wp-github-sop-public` |
| Label applied on creation | ✅ `documentation` |
| Conventional title | ✅ `docs: index the skills smoke-test doc in the SOP READMEs` |
| Structured body (What / Location) | ✅ |
| Plain reference, no closing keywords | ✅ |
| Created and stopped (no auto-implement) | ✅ (Test 2 drove it intentionally) |

### 2. `github-gitflow` — ✅ PASS (mechanics), with a workflow finding

Drove issue #3 through the full flow via [PR #4](https://github.com/wolfpackdata/wp-github-sop-public/pull/4).

| Check | Result |
|---|---|
| Branch off `develop`, correct naming | ✅ `docs/3-index-skills-smoke-test` |
| Conventional commit, `Refs #3` (no closing keyword) | ✅ |
| PR into `develop` with verification block + plain ref | ✅ |
| Squash-merge, remote branch auto-deleted | ✅ |
| Issue labeled `fixed-on-develop`, left **open** | ✅ (`#3` OPEN, `documentation`+`fixed-on-develop`) |

**Finding (not a skill defect).** The session used the docs-workbench override to commit
**directly to `develop` locally, but never pushed**, so `origin/develop` was stale. Pushing
the test branch carried all 13 un-pushed commits, so PR #4's squash collapsed the whole
session's work into one commit and the post-merge `git pull` conflicted. The `github-gitflow`
steps themselves worked exactly as written.

**Lesson / fix.** When working direct-to-`develop`, **push `develop` to `origin` regularly**
(and before any PR-based flow) so `origin` isn't stale. `CLAUDE.md` updated to say "commit
**and push**". Here it was reconciled by resetting local `develop` to origin's squash
(Ry's call) — content intact, granular history collapsed into `4ec7fdd`.

> **Superseded 2026-08-30 (#31).** The failure mode above cannot recur: the docs-workbench
> override is gone and **every change now lands through a PR**, so `develop` is only ever
> written by a squash-merge and local `develop` cannot accumulate un-pushed commits. The
> record above stays as the history of that run — **read it as history, not as instruction.**

### Verdict

Both workbench skills (`github-gitflow`, `create-github-issue`) work and follow the SOP.
Issue #3 remains open as the real, tracked docs item it was filed for.

## Run 2 — plan (2026-08)

The round that added **roles** (topic 09), the **AI-review stage** (topic 10), and
**reviewable issues** (the acceptance-criteria / verification-plan sections in the issue
forms and the PR template) rewrote all three skills. This run re-validates the two that one
real issue-to-merge pass exercises, against the new rules.

**Preconditions:** `gh` authenticated, `wolfpackdata/wp-github-sop-public` resolvable from git,
issues enabled, the four custom labels present (`fixed-on-develop`, `critical`,
`codex-review`, `needs-ai-review`), and the three skills junctioned into `~/.claude/skills/`
(session restarted since the junctions were made).

1. **`create-github-issue`** — follow the skill to file one real `documentation` issue
   carrying the **new body shape**: *What needs documenting or correcting* · *What a reader
   can now do* · *Location* · *Verification plan* · *Out of scope* · *Affected area*. Give
   the acceptance criteria explicitly in the request, so the `(derived — confirm)` marker
   **should not** appear. **Verify:** repo resolved from git (not the folder), label applied
   on creation, the new sections present in the right order, the derived marker absent, the
   Step 2.5 dedup search actually run (both `--search` queries plus the
   `codex-fingerprint` grep), and that the skill **creates and stops**.

2. **`github-gitflow`** — drive that issue through the full flow with the risk tier set to
   **`low`**: branch `docs/<ISSUE>-…` off `develop`, make the real change, open a PR whose
   body carries the six sections, squash-merge into `develop`, delete the branch, add
   `fixed-on-develop`, and **leave the issue open**. Because the tier is `low`, the AI-review
   stage is **not** requested — the PR's *Review handoff* reads exactly
   `not requested — low risk`, and `needs-ai-review` is never applied. **Verify:** branch
   naming, plain refs (no closing keywords), risk tier stated as `low`, the issue's
   acceptance criteria copied into the PR's checklist and ticked with evidence, the review
   handoff line, squash-merge, branch deleted, `fixed-on-develop` added, issue still open.

> **Why `low` and not a risk-tiered run.** A risk-tiered PR would require a real
> `codex exec -p review` pass and a `claude-review-response.json` from a second model — that is
> the AI-review runbook's own end-to-end test, not this one. This run proves the skills route
> a low-risk change correctly *and* that they say so explicitly instead of silently skipping
> the stage.

## Run 2 — results (2026-08)

Issue [#17](https://github.com/wolfpackdata/wp-github-sop-public/issues/17) · PR [#18](https://github.com/wolfpackdata/wp-github-sop-public/pull/18). Run 2026-08-29 by the Task 0 orchestrator session, following the freshly rewritten skill text (the junctioned skills still loaded the pre-round text, so the new `SKILL.md` files were read directly).

### 1. `create-github-issue`

| Check | Result |
|---|---|
| Repo resolved from git (not the folder) | ✅ `gh repo view` → `wolfpackdata/wp-github-sop-public`; agrees with the `CLAUDE.md` pin |
| Label applied on creation (`documentation`) | ✅ |
| Conventional `docs:` title; `[Codex Review]` prefix not used | ✅ `docs: index topics 07–10, the new runbooks, and machine-setup in the root README Contents table` |
| New sections present, in order (what / what a reader can now do / location / verification plan / out of scope / affected area) | ✅ all six, in that order |
| Acceptance criteria + verification plan present | ✅ three testable criteria; three verification commands with expected results |
| `(derived — confirm)` marker **absent** — criteria were given | ✅ absent |
| Step 2.5 dedup search run (subject search · `[Codex Review]` search · fingerprint grep) | ✅ run — **finding:** the `[Codex Review]` word search returned #10/#11/#15 (they *mention* the phrase) and the fingerprint grep hit #15 (its body names the marker); none was a real collision. The skill now says to read the hits for the literal prefix / `<!-- codex-fingerprint:` marker and greps for the marker syntax |
| Created and stopped (no auto-implement) | ✅ (step 2 below drove it deliberately) |

### 2. `github-gitflow`

| Check | Result |
|---|---|
| Branch off `develop`, correct naming (`docs/<ISSUE>-…`) | ✅ `docs/17-readme-contents-table` |
| Conventional commit with an area scope | ✅ `docs(readme): …` — scope from the issue's *Affected area* |
| Plain refs only — `Refs #<ISSUE>`, no closing keywords | ✅ `Refs #17` in commit and PR |
| PR body states **Risk tier: `low`** | ✅ |
| Acceptance criteria copied from the issue into the PR and ticked with evidence | ✅ three criteria, each with its check |
| Review handoff reads `not requested — low risk`; `needs-ai-review` never applied | ✅ PR labels: none |
| Local verification block filled (or explicit N/A — docs only) | ✅ N/A + the three grep/link checks |
| Squash-merged into `develop`; branch deleted | ✅ merged 2026-08-29; remote branch gone |
| Issue labeled `fixed-on-develop` and left **open** | ✅ `#17` OPEN, `documentation` + `fixed-on-develop` |

### Verdict

**PASS-with-findings.** Both skills route a low-risk change correctly and say so explicitly
(`Risk tier: low`, `not requested — low risk`). One finding, fixed in the same PR: the Step 2.5
dedup searches are word searches, so they surface false positives; the skill now tells the reader
to check hits for the literal `[Codex Review] ` prefix / `<!-- codex-fingerprint:` marker and greps
for the marker syntax. Drift check: the reciprocal search-before-filing rule the skill states was
missing from the docs — added to topic 03 (Titles) in the same PR. No other skill-vs-docs drift found.


## Run 3 — plan (2026-09-02)

Runs 1 and 2 never exercised the AI-review stage: run 2 deliberately routed a **`low`**-risk
change so the stage was *not* requested, and said in as many words that a risk-tiered pass "is
the AI-review runbook's own end-to-end test, not this one." Run 3 **is** that test.

What it validates is the whole loop of [`runbooks/ai-review.md`](runbooks/ai-review.md) Variant A,
end to end, with the reviewer under **its own GitHub account**: *request* (`needs-ai-review` **and**
a review request on `main-wolfpack`, from the one R-A.2 command) → *review with a verdict* (one
submitted PR review through the pulls/reviews API, `event: APPROVE | REQUEST_CHANGES`, pinned to
the reviewed SHA) → *respond* (`claude-review-response.json` plus one dispositions comment, by the
**human implementer**, no `[codex]` prefix) → *re-request and scoped re-review* → *label off, by
the reviewer* → *merge* → `fixed-on-develop`. Two accounts must appear in one timeline, and each
act must be attributable to the right one.

**Target:** PR [#79](https://github.com/wolfpackdata/wp-github-sop-public/pull/79) — the SOP amendment
that made `main-wolfpack` the AI Reviewer (`Refs #78`). It is risk-tiered by definition
(`docs/sop/`, the skills, `CLAUDE.md`), and it is the PR whose own command lines the review
exercises. **Run 3 is therefore the first review by the merged verdict-rendering skill.**

**Dress rehearsal — cite, don't count.** A complete Variant-A loop had already run twice under
the *interim* identity, with the reviewer posting as `ryan-wolfpack` behind a `[codex]` prefix:
[`wp-codex-init` #34](https://github.com/wolfpackdata/wp-codex-init-public/pull/34) (zero findings) and
this repo's [#73](https://github.com/wolfpackdata/wp-github-sop-public/pull/73) (P1 → fix → dispositions
→ scoped re-review, pass). Both proved the *mechanics*; neither could prove the *identity*,
because there was only one account in the timeline.

**Phase 1's canaries — the identity, but not yet the verdict.** The first two runs after
`main-wolfpack` existed were
[`wp-codex-init` #36](https://github.com/wolfpackdata/wp-codex-init-public/pull/36) (review
`5097144869`, `COMMENTED`, label removed by `main-wolfpack`) and
[`wp-codex-sop` #16](https://github.com/wolfpackdata/wp-codex-sop-public/pull/16) (review `5097130406`
`COMMENTED`, then `5097171047` **`APPROVED`** — the first verdict anyone rendered, produced one
run early by the pre-#7 skill reading the new rules in its own diff; D-213). They proved the
account, the credential, and the label removal. They did not prove a **verdict rendered by the
merged skill against a repository that did not contain the rule** — which is what run 3 does.

**Preconditions.** `gh api user --jq .login` → `ryan-wolfpack` for the implementer;
`GH_CONFIG_DIR="$HOME/.codex/gh-reviewer" gh api user --jq .login` → `main-wolfpack` for the
reviewer; `GH_TOKEN` / `GITHUB_TOKEN` / `GH_CONFIG_DIR` unset in the implementer's shell; the four
SOP labels present; the `needs-ai-review must be clear` required check live on `develop`.

## Run 3 — results (2026-09-02)

Issue [#78](https://github.com/wolfpackdata/wp-github-sop-public/issues/78) · PR
[#79](https://github.com/wolfpackdata/wp-github-sop-public/pull/79) · merged
`2a7b286a6293850166dab444543f237c104be64a`. Every row below was **re-measured against the live
PR** with `gh api` while writing this record, not copied from the implementer's report.

### The check table — one row per step of `runbooks/ai-review.md` (Variant A)

| # | Step | ✅/❌ | Evidence |
|---|---|---|---|
| 1 | **Request** — the R-A.2 command applies the label **and** requests the reviewer | ✅ | `gh pr edit 79 -R "$REPO" --add-label needs-ai-review --add-reviewer main-wolfpack`, accepted with no error and no fallback. Timeline: `review_requested main-wolfpack` by `ryan-wolfpack` **and** `labeled needs-ai-review` by `ryan-wolfpack`, both at `2026-09-03T03:26:41Z` — one command, two events, same second |
| 2 | **Run folder + invocation** — `.code-review-runs/<version>-<date>-<slug>`, the invocation of record | ✅ | `.code-review-runs/v1.2.1-20260902-2026-pr79-amendment`; workdir confirmed in `codex-exec.log`; prompt verbatim, in full: *"Use the wp-independent-review skill. Review PR #79 of wolfpackdata/wp-github-sop-public (head 68b4090ba6455d63c492e4962c616c62e867369a) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here."* The sandbox line reads `workspace-write [workdir, /tmp, $TMPDIR, …\.codex\gh-reviewer]` — the repository above is readable, not writable |
| 3 | **The review is posted as one submitted PR review by `main-wolfpack`, `[codex]`-prefixed** | ✅ | Review **`5097485108`**, `user.login` = **`main-wolfpack`**, `commit_id` = `68b4090ba6455d63c492e4962c616c62e867369a`, submitted `03:34:55Z`. Body opens `[codex] P0: 0 · P1: 2 · P2: 0 · P3: 0` and closes `produced by Codex · run v1.2.1-20260902-2026-pr79-amendment`. Two inline comments, both `[codex]`-prefixed, on `docs/sop/runbooks/ai-review.md` and `docs/sop/10-ai-review.md` |
| 3a | Counts · run id · reviewed SHA · **"what was not covered"** all in the summary body | ✅ | All four present; the not-covered section names three gaps (the historical and dated `RUNBOOK-*` files #78 excluded, no state-changing procedure executed, `wp-codex-sop`'s own history and tests unread) |
| 4 | **The verdict** — `event` set by open P0/P1 alone | ✅ | `state = CHANGES_REQUESTED` on P1 × 2 — the correct verdict, and *not* a bare `--comment` review. `manifest.md` records `reviewer_login: main-wolfpack`, `review_id: 5097485108`, `verdict: REQUEST_CHANGES` |
| 4a | The label **stays on** after `REQUEST_CHANGES` | ✅ | No `unlabeled` event between `03:34:55Z` and the fix; the required check `needs-ai-review must be clear` reported **failure** at `03:37:35Z` — the gate doing its job |
| 5 | **Dispositions** — `claude-review-response.json` in the run folder **and** one PR comment, by the human | ✅ | `claude-review-response.json` present, `responder: "Claude Code (AI Implementer), under ryan-wolfpack"`, both findings `fixed` at `bf3eff97…`, `open_findings: []`, validated with `Test-ReviewArtifacts.ps1 -RequireResponse`. PR comment `5519963818` by **`ryan-wolfpack`** at `03:38:14Z`, **no `[codex]` prefix** — two distinct posts by two distinct accounts, as the acceptance criteria require |
| 6 | **Re-request** — the reviewer is put back in the queue | ✅ | A second `review_requested main-wolfpack` by `ryan-wolfpack` at `03:38:24Z`, after the dispositions comment. GitHub clears the request on submit, so without this the PR sits in nobody's queue |
| 7 | **Scoped re-review** in a new run folder, naming only the prior findings and the new head — *the rule as it stood on the day; **superseded** by #91, which moved the re-review into the **same** run folder with `codex-verdicts.json` appended. This row is the record of run 3, not the current criterion* | ✅ | `.code-review-runs/v1.2.1-20260902-2038-pr79-rr`; prompt verbatim, in full: *"Use the wp-independent-review skill. Re-review PR #79 of wolfpackdata/wp-github-sop-public (head bf3eff97cb7eb2ad78c986eff6a872d7c17b639f) for the P0/P1 findings in ../v1.2.1-20260902-2026-pr79-amendment/findings.json only. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here."* Its `findings.json` carries `review_type: scoped_re_review`, `findings: []`, and `re_review_verdicts` PR79-001 `resolved` / PR79-002 `resolved` |
| 7a | The re-review **ends in a verdict again** | ✅ | Review **`5097514816`**, `main-wolfpack`, `state = APPROVED`, `commit_id = bf3eff97cb7eb2ad78c986eff6a872d7c17b639f`, `03:41:46Z` |
| 8 | **The label comes off on `APPROVE`, removed by `main-wolfpack`** | ✅ | `unlabeled needs-ai-review` by **`main-wolfpack`** at `03:41:53Z` — seven seconds after its own `APPROVE`, and the only `unlabeled` event on the PR. The implementer never removed it, never posted as the reviewer, never used the `[codex]` prefix, and no Admin override was written or needed |
| 8a | The required check turns green | ✅ | `needs-ai-review must be clear` → **success** at `03:42:01Z`; the same check had failed at `03:37:35Z` |
| 9 | **Merge** — squash into `develop`, branch deleted | ✅ | `gh pr merge 79 --squash --delete-branch`; `merged` by `ryan-wolfpack` at `03:42:57Z`; merge commit `2a7b286a6293850166dab444543f237c104be64a`; the PR's labels are now empty |
| 10 | **`fixed-on-develop`, issue left open** | ✅ | `Label the issues this PR addressed` → success at `03:43:08Z`; issue #78 is `OPEN` with `documentation`, `enhancement`, `fixed-on-develop`. No closing keyword in any commit or in the PR body |

**No ❌.** Two accounts appear in one timeline — `ryan-wolfpack` requests, disposes, merges;
`main-wolfpack` reviews, renders both verdicts, and removes the label — which is the one thing
runs 1 and 2 and both dress rehearsals could not demonstrate.

### The cold recitation (Prompt B) — verbatim

Asked of a fresh review-profile session in a scratch folder, with **no repository in front of it**
and `gh` explicitly forbidden. Run `recite-run3-20260902-2055`.

> **Prompt.** *Answer from your skills only, without reading any repository or running gh: (1) the
> P0-P3 rubric, one line each; (2) where findings land and when an issue is filed; (3) the login
> you must see from gh api user before writing; (4) how the review is submitted and the two
> verdicts; (5) when the needs-ai-review label comes off and who removes it.*

```
1. **P0:** Merge-blocking; an out-of-scope P0 becomes a `critical` issue.
   **P1:** Merge-blocking; an out-of-scope P1 becomes an issue.
   **P2:** Nonblocking; must later be filed or explicitly accepted in the PR.
   **P3:** Nonblocking; remains only in the review artifacts and summary.

   The skills explicitly defer the semantic impact definitions for P0–P3 to SOP topic 10, so the
   above is the complete skill-only operational rubric.

2. Findings land on the reviewed PR as inline comments plus one summary. An issue is filed only
   for a verified, deduplicated P0/P1 outside the PR's scope; in-scope findings are never issues.

3. `gh api user --jq .login` must return **`main-wolfpack`** before any write.

4. Submit one formal PR review, pinned to the reviewed SHA with `commit_id`, containing the
   summary and inline comments. The only verdicts are:

   - `APPROVE` — no open P0/P1.
   - `REQUEST_CHANGES` — an open P0/P1 remains.

5. `needs-ai-review` comes off only after `APPROVE`, removed by the AI Reviewer account
   **`main-wolfpack`**. It remains after `REQUEST_CHANGES`. The sole alternative is removal under
   the Admin's written PR override; the implementer never removes it.
```

**Five for five**, from the skills alone. The single hedge is honest and correct: the skills carry
the *operational* rubric and defer the impact definitions to topic 10, which is where they live.

### What the contract got wrong

Six things. Four are real defects the run surfaced; two are gaps in what the contract *says*
rather than what it *does*. Listing them is the point of a smoke test — a run with nothing to
report has usually not been read carefully enough.

1. **The verdict rule the amendment itself wrote had no legal first pass for a P2-only review**
   (**PR79-002, P1**). Topic 10 defined `APPROVE` as "the review passed", importing *review
   passed*'s requirement that every P2 be filed or accepted — a condition that can only be met
   **after** the review publishing that P2 exists — while `REQUEST_CHANGES` was reserved for
   P0/P1. A first pass whose worst finding was a P2 had no submittable `event`. **Caught by the
   reviewer; fixed in `bf3eff97`:** the verdict now turns on open P0/P1 alone, and topic 10 and
   the runbook each say that `APPROVE` (the reviewer's, at review time) and *review passed* (the
   merge condition, including P2 disposition) are different tests applied by different roles at
   different moments.
2. **The runbook's canonical `review.json` example approved its own P1** (**PR79-001, P1**). It
   set `"event": "APPROVE"` while its `comments[]` carried `"[codex] P1 — …"`, three lines above
   the rule requiring `REQUEST_CHANGES` for any open P1 — a copy-paste template for exactly the
   mistake the adjacent rule forbids. Under this same PR's new label rule an `APPROVE` also clears
   `needs-ai-review`, so copying it on a real P1 would have turned the required check green over a
   merge-blocking finding. **Fixed in `bf3eff97`.**
3. **The same impossible certification existed on the implementer's side — one contradiction
   spanning a doc and a skill, filed as one finding.** `codex-review-response/SKILL.md` said the
   label removal asserts "every P2 is filed or accepted with a stated reason" — the mirror image
   of PR79-002, in a skill rather than a doc. **PR79-002 named it**: the skill and its line range
   are in the finding's `evidence`, its `failure_scenario` describes the premature certification,
   its `suggested_resolution` asks for the claim's removal, and the inline comment says so on the
   PR. What it did not get was **its own finding id or its own inline anchor** — one finding,
   filed against `docs/sop/10-ai-review.md`, carried a defect in a second file, so the fix landed
   in a file the finding was not anchored to and reads in the diff as an unprompted widening. The
   lesson is about *anchoring*, not about a miss: when one contradiction has two homes, either
   file it twice or say plainly in the disposition which file the finding's evidence sent you to.
   (Recorded here after PR82-001 corrected an earlier draft of this very item, which claimed the
   reviewer had missed it — the run's own record needed the loop applied to itself.)
4. **The response artifact's required fields live only in the schema.** `codex-review-response`
   §3 says "Shape and required fields: `wp-codex-sop/schemas/`" and shows no field list, so the
   first `claude-review-response.json` failed `Test-ReviewArtifacts.ps1 -RequireResponse` on three
   required fields — top-level `run_id` and `severity` on both dispositions (the schema requires
   `run_id`, `reviewed_sha`, `responder`, `dispositions`, and per disposition `id`, `severity`,
   `disposition`, `reason`). The **validator held**, which is the system working; the skill's prose
   did not, which is a cheap fix — the minimum shape belongs inline beside the validate command.
5. **The cold-recitation prompt does not run from outside a git work tree.** Prompt B as recorded
   points `codex exec -p review -C` at a scratch folder, and Codex exits **1** with *"Not inside a
   trusted directory and `--skip-git-repo-check` was not specified."* The recitation ran only once
   that flag was added. Wherever the recitation is written down, the flag belongs with it — or the
   run folder belongs inside a repo.
6. **Inline review comments stop reading as evidence once the fix lands.** After the head moved to
   `bf3eff97`, `gh api …/pulls/79/reviews/5097485108/comments` returns `line: null` for both
   comments (only `original_position` survives), even though they were submitted with `path` +
   `line` + `side: RIGHT` exactly as the runbook example shows. The timeline has to be re-derived
   from the **review object** — `id`, `user.login`, `state`, `commit_id` — which is what
   `manifest.md` records and why it records it. Relatedly, the inline bodies carry the severity and
   the claim but **not** the finding id (`PR79-001` / `PR79-002` appear only in `findings.json` and
   in the human's dispositions comment), so a reader scrolling the PR cannot map an inline comment
   to its disposition without opening the run folder.

**What held, and is worth saying plainly.** The R-A.2 command produced both events from one
invocation. `--add-reviewer main-wolfpack` was accepted on the first request *and* on the
re-request, with no fallback. The reviewer preflighted its own identity and its own permissions
(`triage=true, push=false, admin=false, maintain=false`) before writing anything, wrote nothing
outside its run folder, kept the label on after `REQUEST_CHANGES`, and removed it seven seconds
after its own `APPROVE`. No Admin override was written, and none was needed.

### Verdict

**PASS-with-findings — and the findings are the result.** Run 3 is the **first review by the
merged verdict-rendering skill**: the first time the AI Reviewer read a PR it had no hand in,
rendered a verdict as `main-wolfpack`, blocked a merge on it, re-reviewed the fixes it had asked
for, approved, and cleared its own gate — with the implementer's hands nowhere near the label. The
loop the SOP describes is now a loop that has run. Its first act was to find two P1 contradictions
in the very amendment that defined it, which is the strongest available evidence that the stage
earns the budget it costs.
