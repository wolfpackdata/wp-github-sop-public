# Wolfpack GitHub SOP

A workbench for authoring, testing, and refining the **Wolfpack GitHub SOP** — the
standard operating procedure that governs how git and GitHub work is done across all
of Ry's repositories.

## Purpose

The GitHub conventions currently live inline in the user-level `CLAUDE.md`. This
repository extracts them into standalone, versioned SOP documentation so they can be:

1. **Read and refined** in one place, independent of any single project.
2. **Dogfooded** — this repo follows its own SOP (GitFlow branches, Conventional
   Commits, issue lifecycle, `CHANGELOG.md`, version tags), so the SOP is exercised
   as it is written.
3. **Promoted into skills** — each SOP topic is a candidate to become a Claude Code
   skill that the user-level `CLAUDE.md` applies to every project (the existing
   `github-gitflow` skill is the first such graduate).

## Source of truth

**This repo is the authoritative SOP.** The user-level `CLAUDE.md` now carries only a thin
GitHub SOP pointer — it prefers the graduated skills (`github-gitflow`, `create-github-issue`)
and names this repo (`docs/sop/`) as the full source of truth, keeping just a compact
load-bearing-essentials safety net inline. The SOP text here is cross-checked against real
repo instantiations (e.g. `wolfpackdata/private-repo` — captured as a
[worked example](docs/sop/examples/setmaster3.md)).

**Precedence:** a repo's own `CLAUDE.md` wins over this SOP where they conflict.

## Contents

| Document | Covers |
|---|---|
| [`docs/sop/README.md`](docs/sop/README.md) | SOP index and quick reference |
| [`docs/sop/01-branch-model.md`](docs/sop/01-branch-model.md) | GitFlow branches, naming, one-issue-one-branch-one-PR; the Release-train / Lightweight profiles |
| [`docs/sop/02-commits-and-prs.md`](docs/sop/02-commits-and-prs.md) | Conventional Commits, squash-merge, the PR body shape, the review split and risk tiers |
| [`docs/sop/03-issues-and-labels.md`](docs/sop/03-issues-and-labels.md) | Issue lifecycle, anatomy of a reviewable issue, verification queue, label taxonomy |
| [`docs/sop/04-versioning-and-changelog.md`](docs/sop/04-versioning-and-changelog.md) | SemVer — the round triggers a bump, impact sizes it; releases, `CHANGELOG.md`, tagging |
| [`docs/sop/05-development-timeline.md`](docs/sop/05-development-timeline.md) | Optional append-only merge-time project log |
| [`docs/sop/06-repo-resolution.md`](docs/sop/06-repo-resolution.md) | Resolve the target `owner/repo` from git before any GitHub op — never guess from the folder name |
| [`docs/sop/07-sop-cross-links.md`](docs/sop/07-sop-cross-links.md) | Every repo links both SOPs (GitHub SOP repo + Notion SOP page); dead-link recovery |
| [`docs/sop/08-code-review-retention.md`](docs/sop/08-code-review-retention.md) | Three retention layers for review evidence; the run folder; 3-2-1 backups |
| [`docs/sop/09-roles-and-permissions.md`](docs/sop/09-roles-and-permissions.md) | The five roles, the Admin-only `main` gate (CODEOWNERS + ruleset), the two rulesets, the secrets rule |
| [`docs/sop/10-ai-review.md`](docs/sop/10-ai-review.md) | The AI-reviewer stage (`main-wolfpack`): when required, how to request, the submitted verdict, what blocks, where findings land, P0–P3 |
| [`docs/sop/runbooks/new-repo-bootstrap.md`](docs/sop/runbooks/new-repo-bootstrap.md) | Runbook: stand up a fresh repo to the SOP end to end |
| [`docs/sop/runbooks/fix-round.md`](docs/sop/runbooks/fix-round.md) | Runbook: run a batch of issues as one multi-agent fix/update round |
| [`docs/sop/runbooks/release.md`](docs/sop/runbooks/release.md) | Runbook: promote `develop` → `main`, sign-off gate, AI review, tag promotion, issue close-out |
| [`docs/sop/runbooks/ai-review.md`](docs/sop/runbooks/ai-review.md) | Runbook: request → review → respond → resolve/override → merge, for `develop` and release PRs |
| [`docs/sop/runbooks/org-migration.md`](docs/sop/runbooks/org-migration.md) | Runbook (Admin-only, run later): move the repos to the org on GitHub Team and apply the org rulesets |
| [`docs/sop/machine-setup/README.md`](docs/sop/machine-setup/README.md) | Runbook: bring a fresh Claude Code install up to the SOP on Windows or macOS (skill links, OS-neutral `CLAUDE.md` core + machine-local block) |
| [`docs/sop/reports/TEMPLATE.md`](docs/sop/reports/TEMPLATE.md) | Round-report template (copy to `vX.Y.Z-report.md`) |
| [`docs/sop/skills-graduation-plan.md`](docs/sop/skills-graduation-plan.md) | Plan: promoting SOP topics into Claude Code skills |
| [`docs/sop/skills-smoke-test.md`](docs/sop/skills-smoke-test.md) | Smoke-test plan and results for the workbench's skills |
| [`docs/sop/examples/setmaster3.md`](docs/sop/examples/setmaster3.md) | Worked reference: the SOP as instantiated in a real repo |
| [`.claude/skills/README.md`](.claude/skills/README.md) | The four graduated skills and how they are linked into `~/.claude/skills/` |

## Status

Early workbench. See [`CHANGELOG.md`](CHANGELOG.md) for history.
