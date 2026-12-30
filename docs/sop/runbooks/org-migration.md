# Runbook — Org Migration (personal account → `Wolfpack-Data-Strategy-LLC`)

Move every Wolfpack repo off the personal `wolfpackdata` account and into the org, then
replace the per-repo interim rulesets with **org-level** ones — protection state (b) → (c)
in [roles & permissions](../09-roles-and-permissions.md#three-protection-states--know-which-one-you-are-in).

> **⚠️ Executed 2026-09-02 — this file is history, not a live procedure.** The migration ran
> that day under **Path A**, as **task 0 of *GitHub Teams Init + Centralize SOP*** (35 / 35 repos
> moved to the `wolfpackdata` organization on **Team**, `CODEOWNERS` = `* @ryan-wolfpack`
> everywhere, per-repo rulesets reconciled). **The record of what actually happened lives on that
> task, not here.** The runbook is kept, unrewritten, so the next org migration has a procedure to
> follow — read it as a template, and expect its details (org name, reviewer identity, PAT
> ownership) to need re-deriving for the case in front of you.

> **Admin-only, and only on the Admin's say-so.** Every step below writes to the org or
> transfers a repository; **only the Admin (org owner) may run any of them**, and the
> migration runs only when the Admin declares the org ready. Nothing here is a background
> task, and no AI role executes it unattended. It is written now so it is ready then.

> **Prerequisites:** `gh` authenticated **as the Admin** (`gh auth status`), billing access
> to the org, and the list of repos to move. Set the constants once:
>
> ```bash
> ORG=Wolfpack-Data-Strategy-LLC
> OLD=wolfpackdata
> ```

## 0. State check — confirm you are actually migrating

Run this **first**. If the org check already returns ruleset names, the migration has been
done and you are looking at drift, not a fresh migration.

```bash
gh api "orgs/$ORG/rulesets" --jq 'map(.name)'          # 403 / "Upgrade to GitHub Team" => step 1 is required
gh api "repos/$OLD/<repo>/rulesets" --jq 'map(.name)'  # ["sop-main","sop-develop"] => per-repo interim in place (state b)
gh api "users/$OLD" --jq '.type'                       # "User" => repos are still on the personal account
gh api user --jq .plan.name                            # "pro" => the personal account can protect private branches
```

**The pre-migration baseline, measured 2026-08-29** — compare against this, because the second
command's output is the one most likely to be misread:

| What | Measured value |
|---|---|
| Personal account `wolfpackdata` | type **`User`**, plan **`pro`** |
| `sop-main` + `sop-develop` per repo | **active on all 32** non-archived repos |
| Org `Wolfpack-Data-Strategy-LLC` | plan **`free`**, **0 repos**, no teams — `orgs/$ORG/rulesets` 403s |

> **Both ruleset names on `repos/$OLD/<repo>/rulesets` is the expected state (b) — not drift.**
> The per-repo rulesets were applied deliberately across all 32 repos on 2026-08-29 precisely
> *because* org rulesets need Team ([v1.1.0 round report](../../history/reports/v1.1.0-report.md)). Seeing
> them here means the interim protection is working. **What would be drift is the *org* check
> returning names** — that means someone already migrated.

Because the account is **Pro**, private-repo branch protection works today; an unprotected
`main` on any repo is a gap to fix, not a plan limitation.

## 1. Upgrade the org to GitHub Team

Org rulesets are a **Team** feature; on Free they 403 with *"Upgrade to GitHub Team"*.
This step is billing and must be done in the web UI:

`https://github.com/organizations/<ORG>/settings/billing/plans` → upgrade to **Team**.

```bash
gh api "orgs/$ORG" --jq '{login, plan: .plan.name, seats: .plan.seats}'   # confirm: plan = "team"
```

## 2. Invite members

| Person / account | Org role | Team |
|---|---|---|
| Admin | **Owner** | — |
| Maintainers | Member | — |
| Contributors | Member | — |

> **The break-glass reviewer gets an account and a team**, until the account is retired at cutover
> (#214). It is the one non-human member: invite it as a
> **Member**, put it on the team **`ai-reviewers`**, and grant that team **triage** on the repos —
> the least permission that can submit reviews, manage labels, and file issues, and deliberately
> below `write` so the account can never push
> ([topic 10](../10-ai-review.md#who-a-break-glass-review-posts-as)).
> In the 2026-09-02 migration that account is **`main-wolfpack`**; for a future org, substitute
> whatever account the Admin designates. It takes its own 2FA enrolment and its own seat, and the
> mailbox behind it is read by a human, never by an agent
> ([roles & permissions](../09-roles-and-permissions.md#github-accounts--one-per-human-plus-the-break-glass-reviewer)).
> *(An intermediate draft, 2026-08-31 to 2026-09-02, dropped this account entirely; that position
> is superseded.)*

```bash
# Humans (repeat per login; --role admin only for the Admin).
gh api -X PUT "orgs/$ORG/memberships/<login>" -f role=member
```

> **No agent is ever added to `CODEOWNERS`**, by account or by team. Agents review; they must not
> be able to satisfy the `main` approval gate
> ([topic 09](../09-roles-and-permissions.md#main--approval-is-admin-only-and-enforced)).

## 3. Transfer each repo

```bash
gh api -X POST "repos/$OLD/<repo>/transfer" -f new_owner="$ORG"
```

- **GitHub redirects the old URL** — existing clones, links, and `gh` calls against
  `wolfpackdata/<repo>` keep working. That is a grace period, not a reason to leave stale
  pins in place (step 4).
- Transfer **one repo at a time** and confirm each before moving on:

  ```bash
  gh repo view "$ORG/<repo>" --json nameWithOwner,defaultBranchRef
  ```

## 4. Repoint every pin — repo docs first, then each machine

**Three** different things go stale, and all three must be fixed:

1. **In every repo**, update the canonical `owner/repo` pin in `CLAUDE.md` (and `AGENTS.md`
   where one exists) from `wolfpackdata/<repo>` to `<ORG>/<repo>` — this is the pin that
   [repo resolution](../06-repo-resolution.md) depends on. Commit it as a normal doc change.
2. **On every machine**, repoint the local remotes:

   ```bash
   git remote set-url origin "https://github.com/$ORG/<repo>.git"
   git remote -v
   ```

3. **The Codex sources.** These hard-code the owner outside any repo's `CLAUDE.md`, so step 4.1
   does not reach them, and a migration that stops at 4.2 leaves Codex pointed at the old
   account:

   | Source | What names the owner |
   |---|---|
   | `wp-codex-sop/codex-home/AGENTS.md` | **§4** — *"`gh` is authenticated as `wolfpackdata`"* — and **§6** |
   | `wp-codex-init/docs/02-mcp-connections.md` | the owner in its worked examples |
   | `wp-codex-init/scripts/Install-CodexMcp.ps1` | the header comment |
   | Document Hub → *Running Codex alongside Claude Code* | the Notion page's own text |

   **Edit the repo first, then republish.** `Sync-CodexAgents.ps1` copies out what the repo
   already says — running it before `codex-home/AGENTS.md` is corrected republishes the stale
   text. So: fix `wp-codex-sop`, merge, **then** run `Sync-CodexAgents.ps1` **on each box**.

> **Left alone deliberately:** Codex's `config.toml` project trust entries and the
> `~/.codex/skills` links (directory junctions on the Windows boxes, `ln -s` symlinks on a Mac)
> are **path-based** — keyed by local filesystem path, not by GitHub owner — so they are
> **unaffected** by a transfer. Editing them would break a working setup for no reason.

> Run steps 4.2 and 4.3's republish **on each machine locally** — never remotely from another box.

## 5. Re-issue the AI Reviewer's PAT under the org

The reviewer's token was issued against the personal account; re-issue it now that the
repos are org-owned, scoped to the org and to review only. Follow the reviewer-account task
for the exact scopes; install and verify the replacement (below) **before revoking the old
token**, then confirm the reviewer can still read PRs.

**The token goes in the reviewer's own config directory — never in the Admin's `gh`, and never
in the OS credential manager.** It lives at **`~/.codex/gh-reviewer`**, selected per-process
with `GH_CONFIG_DIR`. That directory does **not** buy a separate identity — there is one account
per human — it buys a token a sandboxed process can *read*, on a deliberately minimal scope
([roles & permissions](../09-roles-and-permissions.md)):

```bash
mkdir -p ~/.codex/gh-reviewer
# Save the re-issued PAT into a temporary file first (never on the command line or in
# history), then feed it to gh and delete it. --insecure-storage is what produces the
# file-backed hosts.yml the sandboxed reviewer reads.
PAT_FILE=~/.codex/gh-reviewer/pat.tmp        # paste the PAT into this file, one line
GH_CONFIG_DIR=~/.codex/gh-reviewer gh auth login --hostname github.com \
  --with-token --insecure-storage < "$PAT_FILE" && rm "$PAT_FILE"

test -s ~/.codex/gh-reviewer/hosts.yml || echo "hosts.yml missing -- do NOT revoke the old PAT"
GH_CONFIG_DIR=~/.codex/gh-reviewer gh api user --jq .login   # expect: the REVIEWER's login
gh api user --jq .login                                      # expect: the Admin -- DIFFERENT
GH_CONFIG_DIR=~/.codex/gh-reviewer gh pr list -R "$ORG/<repo>"   # read access on the org's repos
```

- **The two logins must differ, and so must the two tokens.** The reviewer's PAT is issued
  *from the reviewer's own account* with the org as resource owner, and it must never displace
  the Admin's own credential — `gh`'s credential manager is keyed by hostname, which is what
  `--insecure-storage` and a separate `GH_CONFIG_DIR` exist to prevent
  ([AI review → Who a break-glass review
  posts as](../10-ai-review.md#who-a-break-glass-review-posts-as)).
- **Issuing and revoking the reviewer PAT is the Admin's own task, tracked outside this
  runbook** — for the 2026-09-02 migration, task 12 of the Codex GitHub SOP project, which
  re-issued the PAT from `main-wolfpack` and revoked the interim one issued from the Admin's
  account.
- **Confirm the token actually landed in `~/.codex/gh-reviewer/hosts.yml`.** If `gh` routed it to
  the OS credential manager instead, the sandboxed reviewer cannot read it and every review
  returns `HTTP 401` — the failure that cost a day on 2026-08-30. A file-based token is not a
  preference here; it is the requirement, and `--insecure-storage` at login is what produces
  one.

## 6. Apply the org rulesets

The JSON lives in [topic 09](../09-roles-and-permissions.md#the-two-rulesets) — the single
source. Apply both with the script:

```bash
scripts/bootstrap-org-rulesets.sh --org "$ORG" --dry-run   # print both payloads; makes no API call
scripts/bootstrap-org-rulesets.sh --org "$ORG"
gh api "orgs/$ORG/rulesets" --jq 'map(.name)'              # expect ["sop-main","sop-develop"]
```

The script is idempotent — an existing `sop-main` / `sop-develop` is reconciled with `PUT`,
not duplicated — so a re-run is safe. If it exits **3** with *"Upgrade to GitHub Team"*, step 1
did not actually take: org rulesets are a Team feature, and the org is still on Free.

The payload's gate check carries `do_not_enforce_on_create: true` (#156). Without it the org
layer rejects the first push of every **brand-new** repo — it matches `main` and `develop`
before the repo has a commit, and no workflow can have reported the check there — so the
bootstrap runbook's scaffold push deadlocks
([topic 09](../09-roles-and-permissions.md#why-do_not_enforce_on_create-is-true--the-first-push-of-a-new-repo)).
Re-running the script is also how a ruleset that lost the flag is put back.

## 7. Delete the interim per-repo rulesets

**The per-repo rulesets travel with the repo.** A transfer carries them along, so from step 3
until this step every migrated repo has **both layers applying at once** — its own `sop-main` /
`sop-develop` *and* the org's. That is expected, and it is the safe direction: the repo is never
unprotected in between. It also means `gh api "repos/$ORG/<repo>/rulesets"` returning the two
names **after** the transfer is not a duplication bug, and `rules/branches/<branch>` will report
the same rule type twice.

Once the org rulesets are active they cover `~ALL` repos; the per-repo copies from state (b)
are then **redundant** and become a second place to drift. Remove them with the same script's
`--remove` mode, one repo at a time:

```bash
# Read-only preview first: prints exactly which rulesets would be deleted, deletes nothing.
scripts/bootstrap-org-rulesets.sh --repo "$ORG/<repo>" --remove

# Then, once you have read that list:
scripts/bootstrap-org-rulesets.sh --repo "$ORG/<repo>" --remove --yes
```

> ⚠️ **Destructive, and Admin-only.** `--remove` deletes branch protection. It refuses to run
> without `--yes` and prints the ruleset names and ids it would delete first — read that list
> before confirming. Run it **only after** step 6 has verified that the org rulesets are
> `active`; between deleting the per-repo rulesets and the org ones taking effect, `main` and
> `develop` are unprotected. Do it repo by repo, not in a blind loop.

## 8. Verify — one row per repo, all columns green

**Generate the table rather than hand-filling it.** `scripts/sop-audit.sh` is **read-only** —
every GitHub call is a GET, and it writes no file unless `--out` names one. It produces exactly
this table: repo → default branch → rulesets → labels → `CODEOWNERS` → templates → `CLAUDE.md` / `AGENTS.md` →
`.gitignore` → AI-review → review gate → invariant.

```bash
scripts/sop-audit.sh --owner "$ORG"                              # stdout only
scripts/sop-audit.sh --owner "$ORG" --out org-migration-audit.md  # ...and kept as evidence
```

Every `N`, `missing:`, `flagged`, `procedural`, `misconfigured:`, or `nogate` in its output is a
**follow-up, not a silent skip**. Re-run it after fixing each one until the table is clean, and
keep the final output as the migration's evidence — which is what the `--out` form is for.

**This step is where the org rulesets are actually proved.** The Rulesets column reads each
ruleset in full and checks it against the JSON of record in
[topic 09](../09-roles-and-permissions.md#the-two-rulesets), so a `sop-main` / `sop-develop`
that was created at the org level but landed `disabled`, scoped to the wrong ref, or without its
`pull_request` rule reports `misconfigured:<name>` rather than passing on its name. That matters
most right here: step 7 deletes the per-repo rulesets, so if the org ones are not what they
claim to be, this table is the last thing standing between that and unprotected branches.

Two columns the audit cannot judge for you, so check them by hand per repo:

| Repo | Default branch = `develop` | `CLAUDE.md` / `AGENTS.md` pin repointed to `<ORG>` |
|---|---|---|
| `<ORG>/<repo>` | | |

Evidence for each column, if you want to see it directly rather than through the audit:

```bash
R="$ORG/<repo>"
gh repo view "$R" --json nameWithOwner,defaultBranchRef,squashMergeAllowed,deleteBranchOnMerge
gh api "repos/${R}/rules/branches/main"    --jq 'map(.type)'   # deletion, non_fast_forward, pull_request
gh api "repos/${R}/rules/branches/develop" --jq 'map(.type)'
gh label list -R "$R"
gh api "repos/${R}/contents/.github/CODEOWNERS" --jq '.path'
grep -n "$ORG/" CLAUDE.md AGENTS.md 2>/dev/null
```

`repos/<owner>/<repo>/rules/branches/<branch>` is the useful check — it reports the rules
**that actually apply** to that branch, whatever their source, so it proves the org ruleset
reaches the repo rather than merely existing.

### The cold-recitation proof — the agents migrated, not just the files

Every check above reads files and API state. **One more proves the *agents* moved:** start a
**fresh** Codex session in a migrated repo and ask it, cold — no hints, no paste — which
repository it is bound to. **It must answer with the `<ORG>/<repo>` pin, not `wolfpackdata`.**

- **Cold matters.** Naming the org in the question tells it the answer. Ask an open question,
  in a new session, before any other work.
- A wrong answer means step 4 missed something — most likely a **Codex source** from 4.3 that
  was edited in its repo but never republished with `Sync-CodexAgents.ps1` on that box, or a
  repo whose own `AGENTS.md` pin was not repointed.
- Run it on **each machine**, since the global contract is published per box and they can drift
  apart independently.

## Checklist

- [ ] State check run against the **measured baseline**; the org genuinely needs migrating
      (step 0) — per-repo rulesets on the personal side are **state (b), not drift**.
- [ ] Org on **Team**; `plan.name` confirms it.
- [ ] Members invited (Admin = **Owner**), **including the AI Reviewer's account as a Member on
      the team `ai-reviewers` at triage** — one login per human, plus that one.
- [ ] Every repo transferred and confirmed under `<ORG>`.
- [ ] Canonical pin repointed in each repo's `CLAUDE.md` / `AGENTS.md`; remotes repointed on
      **every** machine.
- [ ] **Codex sources repointed** (`wp-codex-sop/codex-home/AGENTS.md` §4 + §6,
      `wp-codex-init/docs/02-mcp-connections.md`, `Install-CodexMcp.ps1` header, the Document Hub
      page) **and republished** with `Sync-CodexAgents.ps1` on each box — repo first, then sync.
- [ ] Reviewer PAT re-issued under the org and installed into **`~/.codex/gh-reviewer`**
      (`GH_CONFIG_DIR`), token confirmed **file-based** in `hosts.yml`; old token revoked
      only after that; `Verify-CodexSetup.ps1` proves the two credentials are **distinct tokens
      on distinct logins** — the reviewer's account is not the Admin's.
- [ ] `sop-main` + `sop-develop` applied at the **org** level, via
      `scripts/bootstrap-org-rulesets.sh --org "$ORG"`, and confirmed `active`.
- [ ] Interim **per-repo** rulesets deleted with
      `scripts/bootstrap-org-rulesets.sh --repo "$ORG/<repo>" --remove --yes` — **destructive,
      Admin-only**, previewed without `--yes` first, and only after the org rulesets verified.
- [ ] Verification table generated by
      `scripts/sop-audit.sh --owner "$ORG" --out org-migration-audit.md` and clean — every
      `N` / `missing:` / `flagged` / `procedural` / `misconfigured:` / `nogate` either fixed or
      filed as a follow-up. (`--out` is what keeps the file; without it the table is stdout only.)
- [ ] **Cold recitation passed on each machine** — a fresh Codex session, asked cold, names the
      `<ORG>` pin rather than `wolfpackdata`.
