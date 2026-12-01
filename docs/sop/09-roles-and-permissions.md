# 09 — Roles & Permissions

**The SOP names roles, never people.** Every rule that used to name an individual now
names the role that owns it, so the same text holds when a second Maintainer, a
Contributor, or another non-human account joins — and so GitHub can *enforce* the one gate that
matters (`main`) instead of relying on everyone remembering it.

This topic defines the five roles, the two vocabulary words for "whoever asked" and
"whoever filed", what protects `main` and `develop` today versus once the repos live in the
org, and the secrets rule that applies to every role.

## The roles

| Role | Who | `main` | `develop` | Issues | Bumps & releases |
|---|---|---|---|---|---|
| **Admin** | The org owner — one person (today `@ryan-wolfpack`). | **The only role that approves and merges into `main`.** | May merge. | May verify and close **any** issue. | Confirms every version bump; authorizes every release. |
| **Maintainer** | A trusted human with write access. | No approve, no merge. | **Merges PRs into `develop`** (self-merge, see below). | Applies `fixed-on-develop`; closes issues they reported. | Runs fix/update rounds, sets the round boundary, writes the round report. Proposes the bump; never applies it unconfirmed. |
| **Contributor** | Anyone else with write or fork access. | No approve, no merge. | Opens PRs; does not merge others' work. | **Files issues**; verifies and closes the issues they reported. | Neither confirms nor applies. |
| **AI Reviewer** | Codex, posting as its own account **`main-wolfpack`** — org member, team **`ai-reviewers`**, permission **triage**. Every comment it posts is prefixed **`[codex]`**. | **Reviews; its approval never satisfies the `main` gate.** | Performs the required pre-merge review for risk-tiered changes and **submits it as a PR review with a verdict**. | Files `[Codex Review]` issues for out-of-scope P0/P1 findings ([topic 10](10-ai-review.md)); comments; never closes. | Neither confirms nor applies. |
| **AI Implementer** | Claude Code, running under **a human's own GitHub identity**. | Never merges. | Opens PRs and, acting for the Maintainer, self-merges them. | Files and labels issues on the Requester's behalf; **never closes**. | Prepares the bump PR; **never bumps without the Admin's explicit confirmation**. |

> **The AI Implementer has no GitHub identity of its own.** It authenticates as the human
> running it, so its commits, PRs, and merges *are* that human's — and carry exactly that
> human's permissions, no more. **The AI Reviewer is the opposite, and it is the only role that
> is:** it authenticates as `main-wolfpack`, its own account, through that account's
> minimal-scope PAT (selected per-process with `GH_CONFIG_DIR`, never installed over a human's
> credential). Its permissions are the account's — **triage**, the least that can submit reviews,
> add and remove labels, and file and label issues — so they are strictly *below* every human's,
> and it cannot push, merge, or change settings.

### Requester and Reporter

Two words replace the old ambient first-person vocabulary in the two places where the
role depends on the situation rather than the org chart:

- **Requester** — whoever asked for the work. "Stop and ask the Requester" means the person
  whose request the session is executing, whatever their role.
- **Reporter** — whoever filed the issue. The Reporter owns verifying it (below).

## `main` — approval is Admin-only, and enforced

> **Every merge into `main` requires one approving review from a code owner, and because
> [`.github/CODEOWNERS`](../../.github/CODEOWNERS) names exactly one owner — the Admin
> (`@ryan-wolfpack`) — while the `sop-main` ruleset requires a code-owner approval, no other
> approval satisfies the gate, including the AI Reviewer's.**

That is the structural half of a rule the SOP previously stated only in prose
([commits & PRs](02-commits-and-prs.md), the [release runbook](runbooks/release.md)). The
external review still happens first — it is *input to* the Admin's approval, never a
substitute for it.

**The single-human caveat.** GitHub forbids approving your own pull request. While the Admin
is the only code owner, a release PR the Admin opened **cannot** be approved by anyone, so
the Admin merges it using the ruleset **bypass**. GitHub records that in the PR timeline as
a bypass — it is audited, not hidden, and this SOP does not pretend a second person signed
off. The caveat expires the moment a second code owner exists: add them to `CODEOWNERS` and
the approval becomes real.

## `develop` — self-merge stays, with a risk tier

PR required, **0 approvals**. Self-merge into `develop` is a deliberate small-team speed
tradeoff, not an oversight: the gate is the repo's full suites green locally (stated in the
PR body) plus CI where the repo has something to run, and review happens **post-merge**
through the `fixed-on-develop` queue. The actor is the **Maintainer** (or the AI Implementer
under their identity).

The risk-tiered review rider from [commits & PRs](02-commits-and-prs.md) is now concrete:

| Change touches | Required before merge into `develop` |
|---|---|
| Auth, data migration, security, release tooling, and anything that edits CI, rulesets, or the SOP/skills other agents obey | A review from the **AI Reviewer** — the tier list of record is in [topic 10](10-ai-review.md). The Admin may additionally require a human reviewer. |
| Anything else | Nothing beyond the local/CI gate — self-merge. |

## Verification and closing — the queue has an owner

- An issue is verified and closed by the **Admin or its Reporter** — nobody else, and never
  by a PR or commit keyword.
- **The `fixed-on-develop` queue's owner is the Reporter, with the Admin as fallback.**
  `is:open label:fixed-on-develop` is that queue; an issue sitting in it waits on a named
  person, not on "someone".
- The invariant is unchanged: **every issue whose fix merged to `develop` is either labeled
  `fixed-on-develop` or closed** ([issues & labels](03-issues-and-labels.md)).
- The Reporter (Admin as fallback) also does the **post-merge review** of the PRs that
  merged into `develop` — that is what the label is for.

## GitHub accounts — one per human, plus exactly one for the AI Reviewer

**Every human on the team has exactly one GitHub account, and there is exactly one non-human
account: `main-wolfpack`, the AI Reviewer.** That is the whole roster, and it is the shape the
Admin ruled on 2026-09-02, after the org migration completed and a second seat existed to spend.

- **Humans: one account each.** Every human runs their own Claude/Codex, and **all AI
  Implementer work is attributed to the human whose account it ran under** — a teammate's
  assistant is indistinguishable from the teammate, by design. That is unchanged.
- **The AI Reviewer: one account of its own, `main-wolfpack`.** Org member, team
  `ai-reviewers`, permission **triage** on every repo. It is the only role with a login no
  human uses.

**Why the reviewer gets one when nothing else does** — four properties, none of which a text
prefix can supply:

1. **A distinguishable author.** A review shows in the timeline as submitted by an account that
   is never a human, so "was this reviewed independently?" is answered by the timeline itself.
2. **Something to assign.** A review request can be made to an account and not to a prefix, so
   `needs-ai-review` is paired with `--add-reviewer main-wolfpack` and the PR lands in a real
   queue ([topic 10](10-ai-review.md#how-to-request-one)).
3. **Its own credential.** One PAT, scoped and rotated on its own schedule, never installed over
   a human's `gh` credential.
4. **A permission ceiling below every human's.** Triage is the least that can submit reviews,
   add and remove labels, and file and label issues — so the reviewing account **cannot push**.
   That is a *second* structural reason the reviewer cannot edit what it reviews, independent of
   the sandbox.

**Why `needs-ai-review` is kept even though the review request says the same thing.** The
request is the assignment; the **label is what the machinery reads**. The required check
`needs-ai-review must be clear`, both rulesets, [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh),
and every fleet-wide PR listing key on the label — and **a review request cannot block a merge**,
so dropping the label to avoid the redundancy would quietly remove the only enforcement the stage
has. Both are applied, in one command ([topic 10](10-ai-review.md#how-to-request-one)).

**What `main-wolfpack` may never do:** push to any branch, merge any PR, change repository or
org settings, hold admin or maintain on any repo, sit on a ruleset bypass list, appear in
`.github/CODEOWNERS`, or close an issue. Its `APPROVE` is a **stage verdict**, never a merge
approval, and it never satisfies the `main` gate.

**Provenance stays doubled — the account is not a replacement for the prefix.** The account
names the **credential** that posted; the text names the **agent** that wrote. So every comment,
review body, and inline comment the AI Reviewer posts is still prefixed **`[codex]`**, the
summary still carries `produced by Codex · run <run-id>`, and issues it files still carry the
reserved `[Codex Review]` title prefix.

> **Where the reviewer's mail goes — and why nothing waits on it.** `main-wolfpack` is tied to
> the mailbox `main@wolfstrategyllc.com`, and **no agent acting as the account can read that
> mailbox.** GitHub notifications for it reach the human business owner instead. So **nothing in
> the review loop is triggered by, or waits on, an email**: the label, the review request, the
> submitted verdict, and the required check are the entire mechanism, and every one of them is
> visible on the PR. If a step seems to be waiting for a message, it is waiting on nothing —
> read the PR.

### Codex outside the reviewer role

**`main-wolfpack` is the *review profile's* identity, not Codex's identity.** Codex launched
under any other profile — `write`, `research` — is an **AI Implementer**, running under the
human's own GitHub account with that human's permissions, exactly like Claude Code. Three things
belong to the AI Reviewer identity alone and are never used outside it: the `[Codex Review]`
issue title prefix, the `codex-review` label, and removing `needs-ai-review` from a PR.

**None of this touches the reviewer's independence**, which was never bought with an account:
it comes from the sandbox the review runs in — the reviewer did not write the code and cannot
write the code ([topic 10](10-ai-review.md#independence)). The triage ceiling is a second reason
for the same conclusion, not a replacement for the first. (Notion identity per person is the
Notion SOP's concern, not this one.)

## Three protection states — know which one you are in

Enforcement depends on where the repos live and which plan pays for them. Check before
assuming:

```bash
gh api orgs/<org>/rulesets --jq 'map(.name)'            # 403 / "Upgrade to GitHub Team" => not org-ready
gh api repos/<owner>/<repo>/rulesets --jq 'map({name,source_type})'  # [] => procedural; otherwise
                                                        # `source_type` says WHICH layer — see
                                                        # "Between (b) and (c)" below
```

> ⚠️ **Those two names tell you a ruleset exists, not that it protects anything.** A ruleset set
> to `disabled`, pointed at the wrong ref, or stripped of its `pull_request` rule carries the
> same name as a working one, and the list endpoint returns `conditions: null` for every entry —
> so it cannot show you the difference even in principle. Use the probe above to tell state (a)
> from (b)/(c), and [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh) to find out whether the
> rulesets that are there match the JSON below: it fetches each one in full and reports
> `misconfigured:<name>` with the specific deviation (#46).

| State | When | What protects `main` / `develop` |
|---|---|---|
| **(a) Procedural** | Repos on a **Free** personal account. | Nothing enforced. The skills, the `gh pr merge` discipline, and later the git hooks are the whole protection; `CODEOWNERS` is committed but **unenforced**. |
| **(b) Per-repo interim** | Repos on a **Pro** personal account, or org-owned repos on **Team** before an org ruleset exists. | The same two rulesets, applied **per repo** by `scripts/bootstrap-org-rulesets.sh --repo <owner/repo>`. Same rules, N places to apply them. |
| **(c) Org rulesets** — *the current state* | Repos owned by the `wolfpackdata` organization on **Team** — the case since 2026-09-02. | Two org-level rulesets covering `~ALL` repos at once — **`sop-main` id `22233372`, `sop-develop` id `22233374`**, created 2026-09-03. See the [org-migration runbook](runbooks/org-migration.md). A third org ruleset, **`sop-web` id `22598543`**, sits beside them on a narrower scope (`*-web` repos, `main`, no PR gate) and is described [below](#the-org-layers-third-ruleset--sop-web-and-what-it-adds) — it is not part of the pair the audit certifies. |

### Between (b) and (c): both layers at once

Creating the org rulesets does **not** remove the per-repo pairs, so for the length of the
migration a repo carries **both**, under the same two names. That is a real, transitional state,
and the thing to know about it is that **the repo endpoint no longer identifies a ruleset by
name**:

```bash
$ gh api repos/wolfpackdata/<repo>/rulesets --jq '[.[]|{id,name,source_type}]'
[{"id":21791507,"name":"sop-develop","source_type":"Repository"},    # the repo's own
 {"id":21791506,"name":"sop-main","source_type":"Repository"},
 {"id":22233374,"name":"sop-develop","source_type":"Organization"},  # the org layer
 {"id":22233372,"name":"sop-main","source_type":"Organization"}]
```

`repos/<owner>/<repo>/rulesets` returns **both layers** — the repo's own rulesets
(`source_type: "Repository"`) and the org rulesets that apply to it
(`source_type: "Organization"`). Two consequences, both of which cost real time to learn (#110):

- **Never address a ruleset through the wrong endpoint.** `DELETE repos/<r>/rulesets/<org id>`
  answers **404**; an org ruleset is deleted only at `orgs/<org>/rulesets/<id>`. A script that
  selects ids by name alone will pick up the org ids and abort before touching the pair it meant
  to remove. `scripts/bootstrap-org-rulesets.sh` now filters on `source_type` in both its lookup
  and its `--remove` path, and prints the `source_type` of every id in the pre-`--yes` listing.
- **The audit reports the state, not just the rules.**
  [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh) names three states in its Rulesets column
  and tags every verdict with the layer it came from (`@org` / `@repo`):

  | Audit value | Meaning | Green? |
  |---|---|---|
  | `repo-only` | the per-repo pair alone — **state (b)** above | no |
  | `both-layers` | both pairs in force, duplicate names coexisting — **transitional** | no |
  | `org-only` → reported as `Y` | the org layer alone — **state (c)**, the target | yes, when the contents also match the JSON below |

  `both-layers` is flagged rather than tolerated because *"these rules are correct"* and *"the
  migration is finished here"* are different claims, and only the second one is what state (c)
  asserts.

**The per-repo pairs come out only on the Admin's written approval**, one repo at a time or in a
single audited loop, and **never before the org layer has been proven on the canary** — a direct
push rejected and a labeled PR blocked with the org ruleset as the only thing in force. The
removal is finished when [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh) reports **36/36
`Y`** across the fleet, with no `Repository`-sourced `sop-*` ruleset left anywhere. The date that
happened belongs in the migration runbook's execution record, not here.

Measured 2026-09-02: every repo lives under the **`wolfpackdata` organization** (type
`Organization`, plan **`team`**, two seats — the Admin `ryan-wolfpack` as owner, `main-wolfpack`
as member), after the migration from the personal account of the same name, which was renamed
`ryan-wolfpack`. The per-repo `sop-main` / `sop-develop` pairs transferred intact and still
enforce. Measured 2026-09-03: the two org rulesets are live as well, so every repo except the
canary `wp-codex-init` is in the **both-layers** state below, protected twice over; the canary
alone is in state (c). (Until 2026-09-02
the repos lived on the personal account, plan `pro`, and the org that existed then,
`Wolfpack-Data-Strategy-LLC`, was never used.)

## `CODEOWNERS`

One canonical file, copied into **every** repo at
[`.github/CODEOWNERS`](../../.github/CODEOWNERS):

```
* @ryan-wolfpack
```

- **One pattern, one owner.** Everything is owned by the Admin; there is no per-directory
  ownership table yet. Add owners only as real humans join.
- **The AI Reviewer is never listed.** `main-wolfpack` is a real account with a real login, so
  the entry *could* be written — which is exactly why the rule is stated and not merely assumed.
  Listing it would let an automated `APPROVE` satisfy the `main` gate, and the reviewer's verdict
  is a **stage** verdict, never the Admin's approval. The account is deliberately kept at triage,
  off every bypass list, and out of this file.
- The file is committed even in state (a), where nothing enforces it, so the moment rulesets
  apply the gate is already correct.
- **It is never inherited from `wolfpackdata/.github`, and there is no org-level substitute.**
  The org repo supplies GitHub's *default community health files* — the issue forms and the PR
  template — to every repo that lacks its own
  ([SOP cross-links](07-sop-cross-links.md#inherited-from-the-org--the-wolfpackdatagithub-repo)).
  `CODEOWNERS` is **not one of them**. A repo without its own file has **no code owners at all**,
  so `sop-main`'s code-owner requirement can be satisfied by nobody and the `main` gate is empty
  — with nothing anywhere reporting an error. Do not move this file to the org repo, and do not
  let a template sweep delete it: it stays per-repo, forever.

## The two rulesets

Names are fixed — `sop-main` and `sop-develop` — so scripts can find and update them
idempotently. **This topic is the single source for the JSON**; the
[new-repo bootstrap](runbooks/new-repo-bootstrap.md) links here rather than duplicating it.

### Org form

`gh api -X POST orgs/<org>/rulesets --input main.json`

```json
{
  "name": "sop-main",
  "target": "branch",
  "enforcement": "active",
  "conditions": {
    "ref_name": { "include": ["refs/heads/main"], "exclude": [] },
    "repository_name": { "include": ["~ALL"], "exclude": [], "protected": false }
  },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 1,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": true,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "require_extra_approval_for_unattributed_changes": true,
        "allowed_merge_methods": ["merge"]
    } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": false,
        "do_not_enforce_on_create": true,
        "required_status_checks": [
          { "context": "needs-ai-review must be clear" }
        ]
    } }
  ],
  "bypass_actors": [
    { "actor_id": 1, "actor_type": "OrganizationAdmin", "bypass_mode": "pull_request" }
  ]
}
```

```json
{
  "name": "sop-develop",
  "target": "branch",
  "enforcement": "active",
  "conditions": {
    "ref_name": { "include": ["refs/heads/develop"], "exclude": [] },
    "repository_name": { "include": ["~ALL"], "exclude": [], "protected": false }
  },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "require_extra_approval_for_unattributed_changes": true,
        "allowed_merge_methods": ["squash"]
    } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": false,
        "do_not_enforce_on_create": true,
        "required_status_checks": [
          { "context": "needs-ai-review must be clear" }
        ]
    } }
  ],
  "bypass_actors": [
    { "actor_id": 1, "actor_type": "OrganizationAdmin", "bypass_mode": "pull_request" }
  ]
}
```

### Per-repo interim form — two deltas

`gh api -X POST repos/<owner>/<repo>/rulesets --input …`, with the JSON above changed in
exactly two places:

1. **Drop the `repository_name` condition** — a repo ruleset already scopes itself.
2. **The bypass actor becomes the repository admin** (`5` = repository admin):

   ```json
   { "actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "pull_request" }
   ```

**Why `bypass_mode` is `pull_request`, not `always`.** The bypass exists so the Admin can merge a
release (or an audited hotfix) PR when no second code owner exists — always through a pull request.
With `pull_request` the Admin still **cannot** push directly to `main` or `develop`, force-push, or
delete them; only the PR-merge gate can be bypassed, and GitHub records each bypass. That is what
makes "a direct push to `main` is rejected" testable even on a one-person team.

The bypass waives **every** PR rule at once — the approval requirement *and* the required gate
check — so on a release merge the discipline is: **never merge while `needs-ai-review must be
clear` is pending.** The routine self-approval bypass happens with the gate green (label off,
stage closed); a bypass over a check that has not gone green is an AI-review skip and requires the
Admin's written override in the PR ([topic 10](10-ai-review.md)) — that is what keeps the two
distinguishable in the timeline.

`scripts/bootstrap-org-rulesets.sh --repo <owner/repo>` applies both in this form. **Delete
the per-repo rulesets once the org rulesets are live** — they become redundant.

> **`required_status_checks` needs the workflow present in the repo.** The context name is the
> **commit-status context** that
> [`.github/workflows/ai-review-gate.yml`](../../.github/workflows/ai-review-gate.yml) publishes
> — *not* a job name (the job is `publish-gate-status`, whose own context under a caller stub is
> composed as `gate / publish-gate-status` and is not the required one), and **the rule
> asserts the context only, never a state**: while the review is pending that context carries
> `state: pending`, which is what blocks the merge without reporting a failure
> ([topic 10](10-ai-review.md#what-blocks-a-merge), #97, #122). It was a Checks-API **check run**
> from #97 to #122; a check run belongs to a check suite the API cannot choose, so from the second
> workflow run on a head SHA the ruleset stopped seeing it
> ([how the required context resolves](10-ai-review.md#how-the-required-context-resolves--the-newest-status-wins)).
> `strict_...policy` is `false` deliberately: requiring the branch be up to date with
> `develop` before every merge turns a two-PR day into a rebase queue, and it is not what this
> check is for. A repo that has the ruleset rule but not the workflow will show the check as
> **expected and never reported**, which blocks every merge — install the workflow first, then
> require it, and confirm one PR goes green before walking away.
>
> Because of that ordering, a ruleset **without** this rule is a waypoint rather than a
> defect, and [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh) reports it as its own value,
> `nogate:<name>` — distinct from `misconfigured:<name>`, and still a row to act on. **Both
> rulesets carry the rule** (#69): a release PR takes the AI review too, and the gate check is
> what makes a skipped release review visible.

### Comparing a payload you sent with a ruleset you read

The JSON above is what goes **out**. A ruleset read back with
`gh api repos/<owner>/<repo>/rulesets/<id>` (or `orgs/<org>/rulesets/<id>`) is a **different
shape**, and the difference is not drift. Three categories, and confusing them is how a migration
talks itself into a change it did not make:

1. **Fields that must match, exactly** — `name`, `target`, `enforcement`, the `ref_name`
   condition, every `rules[].type`, every `pull_request` parameter, and the
   `required_status_checks` parameters including the exact context string. These *are* the
   protection. If one of them differs between the org form and the per-repo form it replaces,
   the org layer is not a drop-in and the migration is not safe.
2. **The two documented org ↔ per-repo deltas, and nothing else** — `conditions.repository_name`
   (org only) and the bypass actor (`OrganizationAdmin:1` vs `RepositoryRole:5`). Both are listed
   above. A third delta is a bug.
3. **Server-populated fields that are never sent** — `id`, `node_id`, `source`, `source_type`,
   `created_at`, `updated_at`, `_links`, `current_user_can_bypass`. Read-only and generated per
   object; they cannot be asserted and must not be reported as deviations.

**`OrganizationAdmin` comes back with `actor_id: null`.** The org payload sends
`{ "actor_id": 1, "actor_type": "OrganizationAdmin", "bypass_mode": "pull_request" }` and the API
reads it back as `{ "actor_id": null, "actor_type": "OrganizationAdmin", … }` — measured on both
org rulesets, 2026-09-03. The actor type is a **singleton**, so the id carries no information and
GitHub drops it. It is the same actor, it belongs to category 3, and it is **not** drift: keep
sending `1`, and accept `null` on the way back. `scripts/sop-audit.sh` accepts both spellings and
would otherwise report every org ruleset we created ourselves as `misconfigured` (#110).

**Two read-back-only empties belong to category 3 even though they sit inside
`pull_request.parameters`:** `required_reviewers: []` and
`dismissal_restriction: { "enabled": false, "allowed_actors": [] }`. They are the API saying
*nothing is configured here*, they carry no behaviour, and they are deliberately absent from the
JSON above (#106).

> **Everything with behaviour is stated, never defaulted.** Two fields were missing from the JSON
> above while being live on every ruleset the bootstrap script had created:
> `require_extra_approval_for_unattributed_changes` and `do_not_enforce_on_create`, measured
> `true` and `false` on **all 72** per-repo rulesets across the 36-repo fleet on 2026-09-03.
> Neither was ever *sent*, so both held whatever GitHub defaults them to. They are now written out
> (#106), so the org rulesets will carry them **because this topic says so** — not because a
> default happened to agree, and not to be quietly re-decided the next time GitHub changes one.
> `require_extra_approval_for_unattributed_changes` is a real gate: it demands a second approval
> when a pull request carries commits whose author does not resolve to a GitHub account. That is
> exactly the kind of protection that must not move under a fleet without a line of text changing.
> (`do_not_enforce_on_create` has since been *deliberately* flipped to `true` — #156, next
> section — which is the point: a stated field changes by a recorded decision, not by drift.)

### Why `do_not_enforce_on_create` is `true` — the first push of a new repo

`required_status_checks` is evaluated on the **creation** of a matching ref, not only on updates
to it, unless `do_not_enforce_on_create` says otherwise. On an existing repo that distinction is
invisible — `main` and `develop` already exist and can never be re-created, because the
`deletion` rule forbids deleting them. On a **brand-new repo it is the whole story**: under
state (c) the org rulesets match `refs/heads/main` and `refs/heads/develop` before the repo has
a single commit, and the very first push is rejected with

```
remote: - Required status check "needs-ai-review must be clear" is expected.
 ! [remote rejected] main -> main (push declined due to repository rule violations)
```

— a **deadlock**, not a permissions problem (#156, measured on
`wolfpackdata/private-repo`, 2026-09-11): the context can only be reported by a
workflow run, no workflow can run on a repository with no refs, and the Admin's bypass is
`pull_request`-only, so nobody can push the first commit. The documented escape hatch — open a PR
into `develop` — needs a base branch that is exactly what cannot be created. Note that it is the
**status-check** rule that rejects the create; the `pull_request` rule does not apply to the
creation of a branch, which is why the rejection names only the check.

`do_not_enforce_on_create: true` removes exactly that one evaluation and nothing else:

- **What it exempts:** the push (or API call) that *creates* `main` or `develop`. That is the
  bootstrap scaffold push — the one direct push the
  [new-repo bootstrap runbook](runbooks/new-repo-bootstrap.md) has always called the
  **bootstrap exception**. Under state (c) the exception is now *structural* rather than a matter
  of installing the rulesets after the push: the rulesets are on from before the repo exists, the
  create goes through, and the window closes with that push. It also means the scaffold must
  **ride the creating push** — a second push to update a freshly created `develop` is an ordinary
  push to a protected branch and is rejected, which is why the runbook no longer pushes empty
  branches first.
- **What it does not exempt:** every later push. The `pull_request` rule and the gate check apply
  to any update of an existing branch as before, and were measured doing so on the very next push
  after bootstrap (`GH013`, both rules cited — #156's probe, 2026-09-11). Because `deletion` is
  on, neither branch can be removed and re-created to reopen the create-time exemption.
- **Why not the alternatives.** Adding `bypass_mode: always` for the Admin would exempt *every*
  push of that one person forever, which is a far larger hole than one create-time evaluation;
  disabling the org rulesets for the duration (what unblocked #156 in practice) drops protection
  on **every repo in the org** while the window is open; seeding the status on the commit before
  creating the refs would work in principle but needs a PR between two scratch branches on a repo
  that has nothing else, and it leaves the deadlock in place for the next person who forgets.

The flag is **measured by [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)** on every
ruleset that carries the gate rule: a `false` reports `misconfigured:<name>@<layer>` with
`on_create=false (want true — #156)`, so a ruleset that regresses to GitHub's default — a
hand edit in the UI, or a payload from before #156 — shows up in the fleet table rather than the
next time someone tries to create a repo.

### What the rules buy

- `deletion` + `non_fast_forward` — neither permanent branch can be deleted or force-pushed.
- `pull_request` — no direct pushes to `main` or `develop`; the approval count differs by
  branch, which is the whole review split expressed as configuration.
- **`allowed_merge_methods` makes the merge-method discipline enforced.** Merge commit into
  `main`, squash into `develop` — previously procedural only, because per-branch merge-method
  control did not exist. It does now, and the bootstrap runbook's note to that effect is
  reconciled accordingly.

> Legacy branch protection (`repos/<owner>/<repo>/branches/<b>/protection`) is **superseded
> by rulesets** — do not use it. If anyone still needs it, its nullable fields
> (`required_status_checks`, `restrictions`) must be sent with `-F`, not `-f`, or the API
> 422s (cite: #7).

## The third ruleset — `sop-workflow-tags`, and why a tag needs one

The two rulesets above protect the two permanent **branches**. Since #105 a third protects one
**tag**, because the fleet's merge gate is pinned to it: every private repo's caller stub says
`uses: wolfpackdata/wp-github-sop-public/.github/workflows/ai-review-gate.yml@workflows-v1`, so whoever
can move `workflows-v1` can change what 32 repositories run as their merge gate, in one push, with
no pull request anywhere. That is the largest single-act blast radius in this SOP, and it lives on
a repository ruleset rather than on a convention.

**JSON of record** — this is the payload `wolfpackdata/wp-github-sop-public` carries, created at the
merge of #112 and read back verbatim on 2026-09-03 (`gh api repos/wolfpackdata/wp-github-sop-public/rulesets/22237311`):

```json
{
  "id": 22237311,
  "name": "sop-workflow-tags",
  "target": "tag",
  "source_type": "Repository",
  "source": "wolfpackdata/wp-github-sop-public",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["refs/tags/workflows-v*"], "exclude": [] } },
  "rules": [ { "type": "deletion" }, { "type": "non_fast_forward" } ],
  "bypass_actors": [
    { "actor_id": null, "actor_type": "OrganizationAdmin", "bypass_mode": "always" }
  ]
}
```

**Every field, and why it is that value:**

- **`target: "tag"`** and the glob **`workflows-v*`**, not the bare tag name. The staged-rollout
  path in [topic 10](10-ai-review.md#the-ref-policy--workflows-v1-and-who-moves-it) cuts
  `workflows-v1-next` to try a gate change on a few repos first; a pattern scoped to the exact
  string would protect the tag that matters and leave the staging tag anyone's to move. It does
  **not** cover `refs/tags/*`: the SemVer release tags are a different namespace with a different
  policy, and folding them in here would silently change how releases are cut.
- **`deletion` + `non_fast_forward`, and nothing else.** Together these forbid deleting the tag and
  forbid re-pointing it by a plain update. That is the whole intent: moving the fleet must be a
  **force** update, which is a deliberate act with a distinct command, not something a stray
  `git push --tags` can do by accident.
- **`bypass_mode: "always"`, and this is the one place that value is correct.** Both branch
  rulesets use `bypass_mode: "pull_request"` — the actor may bypass only through a pull request —
  and that mode is *meaningless on a tag*, because a tag push is not a pull request and never can
  be. A tag ruleset with `pull_request` bypass has, in practice, no bypass at all: the tag would be
  permanently immovable and the fleet would have no rollout mechanism. So `always` here is not a
  loosening of the branch policy; it is the only mode that expresses "one role, by hand, on
  purpose."
- **`actor_type: "OrganizationAdmin"` with `actor_id: null`** — the Admin, and only the Admin. It
  is the same sole-actor shape the per-repo branch rulesets use, and it is what makes the force
  update in topic 10 possible for exactly one role while everyone else, including the AI Reviewer,
  is refused by the forge rather than by a rule someone might not read.
- **`source_type: "Repository"`.** This one is **not** migrating to the org layer with the branch
  pair. Exactly one repository in the fleet holds the tag, so an org-level ruleset would announce a
  constraint on 36 repos to protect a ref that exists in one — noise in every audit, and one more
  object to reason about during the state (b) → (c) transition described above.

**Changing this ruleset is risk-tiered** — it is repository configuration, so it takes an issue,
the AI-review stage, and a pull request like any other rule change. The rollback for a bad gate is
*moving the tag back*, never relaxing this ruleset.

## The org layer's third ruleset — `sop-web`, and what it adds

The org layer is not only the branch pair. Since 2026-09-08 it carries a third ruleset, created by
the Admin in the GitHub UI rather than by `bootstrap-org-rulesets.sh`, and until #164 this topic
did not mention it — a reader counting "two org rulesets" against
`gh api orgs/wolfpackdata/rulesets` would have found three and had no text to check the third
against. **JSON of record**, read back verbatim on 2026-09-11
(`gh api orgs/wolfpackdata/rulesets/22598543`; server metadata omitted):

```json
{
  "id": 22598543,
  "name": "sop-web",
  "target": "branch",
  "source_type": "Organization",
  "source": "wolfpackdata",
  "enforcement": "active",
  "conditions": {
    "ref_name": { "include": ["refs/heads/main"], "exclude": [] },
    "repository_name": { "include": ["*-web"], "exclude": [] }
  },
  "rules": [ { "type": "deletion" }, { "type": "non_fast_forward" } ],
  "bypass_actors": []
}
```

**What it is, measured:** `main` on every repository whose name ends in `-web` — two today,
`private-repo` and `private-repo`, both `main`-only Lightweight-profile repos — cannot be deleted or
force-pushed, by anyone: the bypass list is empty, so not even the Admin. No `pull_request` rule
and no status check, so it gates nothing else.

**What it adds on top of `sop-main`, and when:** *nothing while `sop-main` is active.*
`sop-main` covers `~ALL` repositories — the `*-web` ones included — with the same two rules plus
the PR gate, so on any day the pair is enforcing, `sop-web` is a strict subset of what already
applies. Its observable effect is the other day: when the org branch pair is **disabled** — as it
was for part of 2026-09-11 while #156 was being worked around — `main` on the web repos keeps its
deletion and force-push protection, because this ruleset is a separate object that nobody
switched off. That is what it buys: a floor under the two production web branches that does not
move when the pair does. Whether that floor is the intent or a by-product of how it was created
is the Admin's to say; this section records what the API returns, not a rationale it was not
given.

**What the audit does with it: nothing, and that is stated rather than implied.**
[`scripts/sop-audit.sh`](../../scripts/sop-audit.sh) selects rulesets **by the two names**
`sop-main` and `sop-develop` on every layer, so `sop-web` is neither validated nor reported — a
`*-web` repo audits `Y` on the strength of the pair alone, exactly as any other repo does. Its
contents above are therefore verified by hand at the date given, not continuously. Extending the
audit to it is a separate issue if the ruleset is meant to stay; until then, a re-read of
`orgs/wolfpackdata/rulesets/22598543` is the check.

**Changing or removing it is risk-tiered** — it is org configuration, so it takes an issue, the
AI-review stage, and a pull request recording the new JSON here, like the other three. It is
**not** created or reconciled by `bootstrap-org-rulesets.sh`: that script owns the pair and only
the pair (#106), and a `--remove` never touches this one, because it selects by name.

## Secrets — the rule that binds every role

- **No credentials in issues, PRs, commits, logs, Notion pages, or AI prompts.** Not
  redacted-ish, not "temporarily", not in a screenshot.
- **PATs and tokens live outside every repo** — a credential manager or the shell
  environment, never a tracked file.
- **`.env`-style files are git-ignored** in every repo, from bootstrap onward.
- **On exposure, rotate immediately, then record the rotation** (what was exposed, where,
  when it was rotated) — rotation first, paperwork second.
- **A leaked secret is a `critical` issue** ([issues & labels](03-issues-and-labels.md)),
  filed with the secret itself **redacted**. Never paste the leaked value into the issue
  that reports it.
- **1Password runs through one signed-in worker per session.** When a script, build, or
  command needs 1Password, one long-lived PowerShell worker runs `op signin` once and
  executes every secret-bearing step from a job queue in that same process — the `op`
  session binds to the process that signed in, so a fresh `op signin` per command re-prompts
  the approval every time. Callers and subagents enqueue jobs; each job wraps its command in
  `op run --env-file <file> -- <cmd>`; never `op read`, never echo a secret. The worker and
  queue scripts live in the session scratchpad, never in a repo.

## The weekly fleet audit — what counts as drift

[`scripts/sop-audit.sh`](../../scripts/sop-audit.sh) measures every repo in the org against the
rules above. [`.github/workflows/sop-audit.yml`](../../.github/workflows/sop-audit.yml) runs it
**weekly** (Mondays, 15:00 UTC) and on `workflow_dispatch`, and
[`scripts/sop-drift.sh`](../../scripts/sop-drift.sh) turns its table into a verdict. This section
is the rule; that script is its implementation, and they change in the same pull request.

**A clean fleet is silent.** No issue, no comment, no email — a green run and nothing else. A
weekly "all clear" is a notification that is right fifty-one weeks a year, which is exactly how a
reader learns to close the fifty-second unread.

**Drift is one issue, never a second.** The workflow finds its own issue by a hidden marker,
rewrites that body every drifted run, reopens the same issue when drift returns, and **closes it
when the fleet comes back clean**. That close is the **one** close this fleet's automation
performs, and it is confined to an issue the workflow itself opened and whose whole content is
machine-written — every other issue is closed by its Reporter or by the Admin
([verification and closing](#verification-and-closing--the-queue-has-an-owner)).

### The four tiers

| Column | Clean | **Drift** — opens and holds the issue | Not drift |
|---|---|---|---|
| Rulesets | `Y` | anything else | — |
| Labels | `Y` | anything else | — |
| `CODEOWNERS` | `Y` | anything else | — |
| Templates | `inherited`, `source` | `source: missing …` | `shadowing: …` — **informational, permanently** |
| `CLAUDE.md` / `AGENTS.md` | `Y` | `N`, `flagged` | — |
| `.gitignore` | `Y` | `N` | — |
| AI-review | `Y` | anything else | — |
| Review gate | `Y` | anything else | — |
| Workflows | `stub`, `copy`, `source` | `drift:`, `mismatch:`, `partial:`, `missing:`, `mixed:`, `none`, **`unswept: …`** | — (the sweep switch was thrown 2026-09-04) |
| Reviewer | `Y` | `pending-tag: …`, `access: …`, **`no-job`** | — (same switch) |
| Invariant | `Y` | `gap: #N …` | `nodeliv: <n>` — **informational** · a `gap:` named in `scripts/sop-invariant-accepted.txt` — **accepted** |
| Default branch | — | — | context, not a verdict |
| **`?` in any column** | — | **always drift** | — |

Four tiers, and the reason there are four:

- **Drift** is a repo that is not what the SOP says it is, and someone has to act. It opens the
  issue and keeps it open.
- **Pending** is work that is already scheduled: listed under its own heading, counted, and
  **unable to open the issue**. The tier still exists in `scripts/sop-drift.sh` and **is empty
  today**. It held exactly two values — `unswept:` (a repo still carrying a standalone workflow
  instead of the caller stub) and, on the same switch, `no-job` in Reviewer (that same standalone
  gate, which therefore requests no review) — while the fan-out sweep was outstanding, because
  listing 35 repos as drift for work that was already scheduled would have trained everyone to
  ignore the whole issue. **The sweep completed on 2026-09-04 and the switch was thrown**, so
  both are now drift; see "the sweep switch" below. Keeping the tier is deliberate: the next
  fleet-wide change needs it, and rebuilding it under time pressure is how it ends up wrong.
- **Informational** is a fact nothing is going to act on. `nodeliv:` (named `norefs:` before
  2026-10-22) counts merged pull requests that
  [delivered](03-issues-and-labels.md#what-a-merged-pr-delivers) nothing — an unnumbered branch
  and no `Delivers:` line; a sweep or release PR is meant to read that way, and after the merge it
  is unfixable, so it is reported without ever escalating
  ([issues & labels](03-issues-and-labels.md#invariant)). `shadowing:` is the
  other one — see the ruling below.
- **Accepted** is a `gap:` somebody looked at, decided was not a fix, and signed for by name in
  [`scripts/sop-invariant-accepted.txt`](../../scripts/sop-invariant-accepted.txt). It is listed
  under its own heading in the drift issue, with the reason, and it opens nothing — see the
  ruling below. It is the only tier whose membership is a decision rather than a value.

**`shadowing:` is a reported fact, not drift and not pending** (ruled 2026-09-03: *"no separate
fan-out to remove the 34 repos' shadowing issue/PR templates"*). **Templates stay per-repo where
they exist.** The org `.github` repo serves the defaults to every repo that carries none of its
own ([cross-links](07-sop-cross-links.md)), the fan-out sweep never removed the local copies —
`scripts/retrofit-repo.sh` says so in its own comments — and no sweep is scheduled that will. So
the column reports which way round each repo is and stops there: it is counted and listed, it
never opens the issue, and **the sweep switch does not apply to it**. Under the rule this
replaced, the day that switch flipped, 34 rows of settled, deliberate state would have landed in
the drift issue at once.

**`reviewer` is a named column, and it rode the sweep switch.** It says whether labelling a PR in
that repo actually reaches `main-wolfpack` (#116, #120). `no-job` has one cause — the repo is
still on the pre-#105 standalone gate, which carries no `request-review` job and calls nothing
that does — and one fix, the same caller stub the `unswept:` sweep installs. So the two rode the
same switch and cleared together, and **since 2026-09-04 both are drift**: every repo has the
stub or the local copy, so a repo reading either value has moved backwards. `pending-tag:` and
`access:` were never on that switch: those are a repo that *has* been swept and still cannot
reach the reviewer, which is drift the moment it is measured.

**A `?` is never rendered as an `N`.** Every file-reading check in `scripts/sop-audit.sh`
distinguishes a **404** — the forge answered, the file is not there, which is a measurement — from
a call that **failed** (403, rate limit, 502, dropped connection), and only the first may produce
`N` / `missing:` / `none` / `no-job` / `stale:`. The second is `?`, always. This is not a
hypothetical: on 2026-09-04 two of five audit runs reported this repo's own `Review gate` as `N`
while the workflow was present and matching on `develop` throughout, because the Contents call
failed those two minutes. `?` is still drift, so the row is still reported — the difference is
that it sends the reader to re-run the audit instead of to fix a file that is already correct.

**A `gap:` is drift and a `nodeliv:` is not**, though both come from the same column. A `gap:` is a
live violation of topic 03's invariant — an issue whose fix merged and which is neither labeled
nor closed — and one `gh issue edit --add-label fixed-on-develop` clears it.

**Unless the reference is a long-lived one, accepted by name.** *(This paragraph records the column as it
stood until 2026-10-22. Since then it reads only the issues a merged pull request
[delivers](03-issues-and-labels.md#what-a-merged-pr-delivers) — its branch number or its
`Delivers:` lines — and `Refs #N` labels nothing, in the workflow and the audit alike, #197
ruling #142; the accepted list below is the record of the references caught before that, and it
shrinks as its entries go stale.)* What the Invariant column could
actually measure was *issues a recent merged pull request **mentioned** with `Refs #N` and that are
neither labeled nor closed* — and `Refs #N` has never claimed to be a fix. The SOP bans closing
keywords precisely so it stays a plain cross-reference, so a merged pull request that **cites**,
**defers** or **files** an issue was measured exactly like one that fixed it. That was deliberate:
`fixed-on-develop.yml` labelled every `Refs` too, so the audit and the automation agreed **by
construction** — a narrower column would have reported gaps the workflow never had a chance to
label. (The 2026-10-22 change narrowed both together, which is why the agreement still holds.)
#137 is the record of what it costs (twelve such references across three repositories, verified
one by one) and of the ruling:

> **"option 4, accept and annotate."**
>     — Ry, 2026-09-04

**So an accepted reference is annotated, never suppressed.** Each one is named in
[`scripts/sop-invariant-accepted.txt`](../../scripts/sop-invariant-accepted.txt), one entry per
line, `owner/repo #N — why this reference is not a fix — YYYY-MM-DD` (three fields, separated by a
space-em dash-space). `scripts/sop-drift.sh` still parses the row, still attributes it to its
repository, and prints it in the drift issue under **"Known long-lived references (accepted,
#137)"** with its reason — what it loses is only the power to open or hold the issue, so a fleet
whose only invariant rows are accepted references is clean and silent.

Three properties keep that from becoming a way to make red rows disappear:

- **It is a list, not a heuristic.** Inferring acceptance from an issue's labels or the prose of
  its body was option 3 of #137 and was not taken. Every cell in this pipeline is a measurement,
  and an entry somebody wrote, justified and merged is one; a guess about wording is not.
- **A `gap:` not on the list is still drift** — including one sitting in the same cell as an
  accepted issue, because the list is applied issue by issue, not cell by cell. The 2026-08-31
  failure the column exists to catch stays caught.
- **The list is measured too.** An entry this run matched nothing for — its issue closed or
  labeled `fixed-on-develop`, or the pull request that referenced it rolled out of the 30-PR
  window, or — since 2026-10-22 (#197) — that pull request only cited it with `Refs`, which the
  column no longer reads — is reported as a **stale entry**, informational, in the issue and named one by one on
  the run's stderr (a clean run publishes no body and uploads no artifact, so stderr is the only
  place a stale entry can be read). A malformed line is a hard error, never a silently skipped
  entry. Adding an entry is a decision, so it lands like one: a pull request, with the reason in
  the third field and the evidence in the pull request body.
- **"Stale" is only ever said about a repository the run measured.** An entry whose repository is
  absent from the table, or whose Invariant cell read `?`, is reported as **not checked this run**
  — never stale. `?` means the audit did not know, and deleting an entry on the strength of a
  failed read would turn the long-lived reference it protects into drift on the next successful
  run. The follow-up for those is the same as for any `?`: re-run the audit.

**A `?` is drift, always.** An unreadable column means the audit does not know. "We could not
check" and "it is clean" are different sentences, and nothing in this pipeline is allowed to
confuse them. For the same reason, a run in which the audit script itself does not complete
**fails the workflow** and still opens the issue, while a run that merely finds drift stays green
— the issue is the report, and a red X beside it is a second notification for one fact.

**A column this rule does not name is judged strictly** (`Y` clean, anything else drift) and named
in the issue. `sop-audit.sh` grows columns; the safe default for one nobody has classified yet is
to report it rather than to swallow it.

### The sweep switch — thrown 2026-09-04

`.github/workflows/sop-audit.yml` carries **`SOP_SWEEP_COMPLETE: 'true'`** (#132). One variable,
read by `scripts/sop-drift.sh`, deciding whether two audit values are *pending* or *drift*.

While it was `'false'` it held `unswept:` and Reviewer's `no-job` in the pending tier, because
they were the expected state of a fleet the 6.5 fan-out had not reached yet. **The fan-out
completed on 2026-09-04:** all 35 non-source repositories took the change from source pull request
#127 (`b6f4089`) — the 19 `develop`-defaulted ones by auto-merge between 05:02Z and 05:19Z, the 16
`main`-only ones merged by the Admin by hand — so each now carries the caller stub (the 32 private
repos) or the standalone local copy (the three public ones, which cannot resolve a reusable
workflow inside a private repository). The switch was thrown in the same pull request that made
those values wrong, which is the rule it was written under.

**From that run on, both are drift.** A repo reading `unswept:` or `no-job` has moved *backwards*
— a stub replaced by a hand-rolled copy, or a fan-out reverted — and that is exactly what the
drift issue exists to say out loud. It does **not** cover `shadowing:`, which is on no switch at
all and never was after #128.

**Nothing turns it back to `'false'` for *this* sweep** — there is no state in which `unswept:`
becomes scheduled work again, so the workflow's own header says the switch "does not go back",
and that sentence is about the sweep, not about the variable.

**The mechanism is reusable, and deliberately so.** The next fleet-wide rollout runs the same
lifecycle this one just finished: `'false'` in the pull request that starts it — so the fleet's
in-flight state is listed as pending rather than opening the issue 35 times — and `'true'` in the
pull request that finishes it. `scripts/sop-drift.sh --self-test` asserts both sides of
`--sweep-complete`, which is what stops the unused half rotting between rollouts.

### The audit's credential

The job's own `GITHUB_TOKEN` cannot read another repository, so the audit reads the fleet with
**`SOP_AUDIT_TOKEN`** — a fine-grained PAT owned by the **Admin**, resource owner `wolfpackdata`,
all repositories, **read-only**: Metadata, Contents, Administration (rulesets), Issues, Pull
requests. It lives on the **`sop-audit` environment**, not as a plain repository secret, so the
environment's deployment-branch policy (`develop` only) also gates who can reach it. It writes
nothing: the drift issue is opened, updated and closed with the job's own token, `issues: write`
on this repository alone.

- **The workflow preflights the credential** with one call of each kind before the audit runs. A
  missing permission does not error — it turns a whole column into `?` on every row — so the gap
  is named once at the top of the issue instead of thirty-six times inside it.
- **Expiry is warned, never fixed.** Within **30 days** of the date in the workflow's
  `TOKEN_EXPIRES`, the run keeps a **separate** one-line issue asking for a rotation, with its own
  marker so it can never merge with the drift issue and survives a clean week. **Rotating the PAT
  and moving that date are the Admin's** — [the secrets rule](#secrets--the-rule-that-binds-every-role)
  applies to it like any other credential.

## Deliberately deferred

- **Dependency scanning / update policy** — a separate expansion, not needed on day one.
- **A standalone Definition of Done** — folded into the issue templates' acceptance-criteria
  rule rather than living as its own document.
