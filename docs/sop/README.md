# Wolfpack GitHub SOP

The standard operating procedure for all git and GitHub work in Wolfpack repositories.

> **Who does what.** Every rule below names a **role**, not a person — Admin, Maintainer,
> Contributor, AI Reviewer, AI Implementer, plus *Requester* and *Reporter*. Each human has one
> GitHub account; the **AI Reviewer is the one non-human account, `main-wolfpack`** (team
> `ai-reviewers`, triage). The roles and the permissions attached to them are
> [topic 09](09-roles-and-permissions.md).

> **Precedence.** If a repository's own `CLAUDE.md` contradicts anything here, the
> repo's file wins. These rules are the default that applies whenever a repo does not
> say otherwise.

## Topics

1. **[Branch model](01-branch-model.md)** — GitFlow with `main` + `develop`, kebab-case
   supporting branches, one issue → one branch → one PR.
2. **[Commits & PRs](02-commits-and-prs.md)** — Conventional Commits with area scopes,
   squash-merge into `develop`, CI where the repo has something to run, verify locally.
3. **[Issues & labels](03-issues-and-labels.md)** — issues stay open until the Admin or the
   issue's Reporter verifies, never auto-close, the `fixed-on-develop` verification queue,
   and the label taxonomy.
4. **[Versioning & changelog](04-versioning-and-changelog.md)** — SemVer, the multi-agent
   fix/update round *triggers* a bump and the highest-impact change in it *sizes* the bump
   (with the Admin's explicit confirmation), releases (`develop` → `main`), `CHANGELOG.md`,
   and tagging.
5. **[Development timeline](05-development-timeline.md)** — the optional append-only,
   merge-time project-management log (not documentation).
6. **[Resolving the repo](06-repo-resolution.md)** — resolve the target `owner/repo` from
   git before any GitHub operation; never infer it from the selected subfolder name.
7. **[SOP cross-links](07-sop-cross-links.md)** — every repo embeds links to both SOPs
   (GitHub SOP repo + Notion SOP page) so mobile/in-repo sessions can reach them; validate
   the Notion link before relying on it, with a teamspace-search recovery when it's dead.
8. **[Code-review retention](08-code-review-retention.md)** — three layers (application
   repo / private review archive / temporary quarantine), what each retains and for how
   long, the commit SHA as the canonical source snapshot, and 3-2-1 backups for evidence
   packs.
9. **[Roles & permissions](09-roles-and-permissions.md)** — the five roles and what each may
   do, the Admin-only `main` gate (CODEOWNERS + ruleset), who verifies and closes issues, the
   three protection states and the two rulesets, the secrets rule, and what the weekly fleet
   audit treats as drift.
10. **[AI review](10-ai-review.md)** — the AI Reviewer stage: when a review is **required**
    (risk-tiered `develop` PRs; **every** release PR) versus advisory, how to request one (the
    `needs-ai-review` label **and** a review request to `main-wolfpack`), the P0–P3 severity
    rubric and what "review passed" means, where findings land (**one submitted PR review with
    an `APPROVE` / `REQUEST_CHANGES` verdict**, plus `[Codex Review]` issues only for
    out-of-scope P0/P1), the two labels, structural independence, and the file-based handoff
    contract.
11. **[Claude surfaces](11-claude-surfaces.md)** — one SOP across every Claude Code surface (the
    desktop app's Code tab, the VS Code extension, the CLI; the desktop Chat tab is not Claude
    Code), inputs configured at user scope, renaming `feat/` and desktop-worktree `claude/*`
    branches before the first push, subagent briefs that name the skill, and a four-step check of
    what a session loaded.

### Rules index

- **[Rules index](rules-index.md)** — every normative statement in topics 01–11 and the four live
  runbooks, one row per rule with a stable ID, where it lives, and what enforces it; ends with the
  list of rules nothing enforces.

### Runbooks

Step-by-step procedures (the numbered topics above are the *rules*; these are the *how*):

- **[New-repo bootstrap](runbooks/new-repo-bootstrap.md)** — stand up a fresh repo to the
  SOP end to end: `develop`, protection (rulesets where they apply, procedural where they
  don't), squash-only merges, labels, `CODEOWNERS`, `CLAUDE.md`, `CHANGELOG.md`. (Issue and
  PR templates are **inherited** from the org `.github` repo — see topic 07.)
- **[Fix/update round](runbooks/fix-round.md)** — run a batch of issues as one round:
  branch/PR/verify/merge/label each, write the round report, confirm the bump, tag `vX.Y.Z`.
- **[Release](runbooks/release.md)** — promote `develop` → `main`: the Admin's sign-off gate,
  the release PR, tag promotion (no duplicate tag), and asking which shipped issues to close.
- **[AI review](runbooks/ai-review.md)** — run the AI-review stage end to end: request →
  review → respond → resolve or override → merge, for both a risk-tiered `develop` PR and a
  release PR.
- **[Org migration](runbooks/org-migration.md)** — Admin-only: move the repos from the
  personal account to the org on GitHub Team, then swap the per-repo interim rulesets for
  org-wide ones. Written now, run when the Admin says the org is ready.
- **[Machine setup](machine-setup/README.md)** — bring a fresh Claude Code (and, where the box
  also runs it, Codex) install up to the SOP: skills as directory links into the repos (never
  copies), an OS-neutral shared `CLAUDE.md` core plus a per-machine block, and the Notion
  Main-identity check. Preflight + three paste-in prompts for Claude, Windows and macOS, plus
  a fourth pointer prompt for the Codex leg.

Templates:

- **[Round-report template](reports/TEMPLATE.md)** — copy to `vX.Y.Z-report.md` per round.

### History

Records of what happened live under [`docs/history/`](../history/README.md); nothing there is binding.

- **[Skills graduation plan](../history/skills-graduation-plan.md)** — the docs → skills roadmap,
  including reconciling the drifted `github-gitflow` skill and a `create-github-issue` skill.
- **[Skills smoke test](../history/skills-smoke-test.md)** — end-to-end validation that the workbench's
  skills work and follow the SOP.

### Worked example

- **[SetMaster 3](examples/setmaster3.md)** — a real full-stack repo
  (`wolfpackdata/private-repo`) showing every rule instantiated: `gh` commands, the three
  version-string locations, local verification gates, round-report and timeline paths.

## Quick reference

| Situation | Rule |
|---|---|
| Where does work land? | A supporting branch → PR → **`develop`**. Never commit to `main` or `develop` directly. |
| Branch name | `prefix/issue-number-kebab-slug`, e.g. `feature/42-highlight-yellow`. Use `fix/`, not `bugfix/`. |
| Commit message | Conventional Commit with area scope: `feat(matrix): …`, `fix(compare): …`, `test(e2e): …`. |
| Merge style | **Squash-merge** PRs into `develop`. |
| Who merges? | **`develop`: self-merge, no pre-merge review except a risk-tiered PR (next row)** — the **Maintainer** (or the AI Implementer under their identity) merges; a repo with a build or test surface carries **CI on PRs into `develop`** as the reproducible gate, complemented by full suites green locally, stated in the PR body ([topic 02](02-commits-and-prs.md)); the issue's **Reporter** (Admin as fallback) reviews post-merge. **`main`: external review (the AI Reviewer) before merge, then the Admin's approval** — nobody else's counts ([topic 09](09-roles-and-permissions.md)). |
| Who reviews? | **`develop`: self-merge — but a risk-tiered PR needs the AI Reviewer (`main-wolfpack`) first** (auth, data migration, security, release tooling, CI/rulesets, the SOP & skills other agents obey). **`main`: the AI Reviewer, then the Admin approves** — in that order; two distinct accounts in the timeline. The reviewer submits a verdict and clears `needs-ai-review` on `APPROVE`. An open **P0/P1 blocks the merge** unless the Admin overrides with a reason in the PR ([topic 10](10-ai-review.md)). |
| Closing an issue | **Never** via PR/commit keywords. Reference plainly (`#N` / `Refs #N`); the **Admin or the issue's Reporter** closes it after verifying. |
| After a PR merges to `develop` | Add `fixed-on-develop` to every issue it [delivered](03-issues-and-labels.md#what-a-merged-pr-delivers) — the issue in its `prefix/N-slug` branch, or the ones its `Delivers: #N` lines name. `Refs #N` labels nothing. |
| Release | `develop` → `main` PR, tagged `vX.Y.Z`. |
| Version bump | The **round triggers** the bump; the **highest-impact change in it sizes** it (major / minor / patch) — **only with the Admin's explicit confirmation**. |

## The `fixed-on-develop` invariant

Every issue whose fix is merged to `develop` is **either** labeled `fixed-on-develop`
**or** closed. This makes the backlog queries exact:

- `is:open -label:fixed-on-develop` → the **true backlog** (not yet fixed).
- `is:open label:fixed-on-develop` → the **verification queue** (fixed, awaiting sign-off).

The queue has a named owner: the **issue's Reporter** works it down, with the **Admin** as
fallback (and the Admin may verify or close anything). An unowned queue only grows.
