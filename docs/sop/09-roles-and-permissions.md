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
| **(c) Org rulesets** — *target* | Repos owned by the `wolfpackdata` organization on **Team** — the case since 2026-09-02. | Two org-level rulesets covering `~ALL` repos at once — **`sop-main` id `22233372`, `sop-develop` id `22233374`**, created 2026-09-03. See the [org-migration runbook](runbooks/org-migration.md). |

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
        "do_not_enforce_on_create": false,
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
        "do_not_enforce_on_create": false,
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

### The three tiers

| Column | Clean | **Drift** — opens and holds the issue | Not drift |
|---|---|---|---|
| Rulesets | `Y` | anything else | — |
| Labels | `Y` | anything else | — |
| `CODEOWNERS` | `Y` | anything else | — |
| Templates | `inherited`, `source` | `source: missing …` | `shadowing: …` — **pending the sweep** |
| `CLAUDE.md` / `AGENTS.md` | `Y` | `N`, `flagged` | — |
| `.gitignore` | `Y` | `N` | — |
| AI-review | `Y` | anything else | — |
| Review gate | `Y` | anything else | — |
| Workflows | `stub`, `copy`, `source` | `drift:`, `mismatch:`, `partial:`, `missing:`, `mixed:`, `none` | `unswept: …` — **pending the sweep** |
| Invariant | `Y` | `gap: #N …` | `norefs: <n>` — **informational** |
| Default branch | — | — | context, not a verdict |
| **`?` in any column** | — | **always drift** | — |

Three tiers, and the reason there are three:

- **Drift** is a repo that is not what the SOP says it is, and someone has to act. It opens the
  issue and keeps it open.
- **Pending** is work that is already scheduled — `shadowing:` (a repo still carrying local issue
  and PR templates) and `unswept:` (a repo still carrying a standalone workflow instead of the
  caller stub) are what every repo reads until the fan-out sweep runs. Listing them as drift
  would put 35 rows in the first issue and train everyone to ignore all of it. They are listed
  under their own heading and **do not open the issue**.
- **Informational** is a fact nothing can act on. `norefs:` counts merged pull requests that
  carried no `Refs #N` line; after the merge that is unfixable, and it is reported without ever
  escalating ([issues & labels](03-issues-and-labels.md#invariant)).

**A `gap:` is drift and a `norefs:` is not**, though both come from the same column. A `gap:` is a
live violation of topic 03's invariant — an issue whose fix merged and which is neither labeled
nor closed — and one `gh issue edit --add-label fixed-on-develop` clears it.

**A `?` is drift, always.** An unreadable column means the audit does not know. "We could not
check" and "it is clean" are different sentences, and nothing in this pipeline is allowed to
confuse them. For the same reason, a run in which the audit script itself does not complete
**fails the workflow** and still opens the issue, while a run that merely finds drift stays green
— the issue is the report, and a red X beside it is a second notification for one fact.

**A column this rule does not name is judged strictly** (`Y` clean, anything else drift) and named
in the issue. `sop-audit.sh` grows columns; the safe default for one nobody has classified yet is
to report it rather than to swallow it.

### The pending switch, and how it flips

`.github/workflows/sop-audit.yml` carries `SOP_SWEEP_COMPLETE: 'false'`. The fan-out sweep's own
pull request — the one that removes the local template copies and installs the caller stubs — sets
it to `'true'` in the same change, and from the next run `shadowing:` and `unswept:` are drift like
everything else. One variable, flipped by the change that makes those values wrong.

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
