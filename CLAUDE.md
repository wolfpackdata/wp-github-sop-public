# CLAUDE.md — wp-github-sop

Project-specific instructions for this repository. Per the GitHub SOP precedence rule,
**this file wins over the user-level `CLAUDE.md` GitHub SOP and over `docs/sop/` where they
conflict.**

## Canonical repository

**`wolfpackdata/wp-github-sop-public`** — always target this `owner/repo` for issues, PRs, and
labels. Resolve it from git (`gh repo view --json nameWithOwner`), never from the selected
subfolder name. This pin is the per-repo anchor described in
[`docs/sop/06-repo-resolution.md`](docs/sop/06-repo-resolution.md).

## What this repo is

A **workbench for authoring the Wolfpack GitHub SOP** — the standard operating procedure
that governs git/GitHub work across all of Ry's repos. It is **documentation with a script
surface, not an application**: there is no build and no runtime, but `scripts/` holds about
6,600 lines of bash, six scripts carry `--self-test` (`sop-audit.sh`, `sop-drift.sh`,
`docs-link-check.sh`, `review-queue.sh`, `check-closing-keywords.sh`, and the one Python script,
`check-codex-verdict.py`), and `.github/workflows/script-self-tests.yml` runs five of them on
every pull request (#133, #144, #209) — that is the CI gate this repo has.
`scripts/docs-link-check.sh` is the local link check topic 07 has run before merging a PR that
renames a heading or moves a file ([`R-07-011`](docs/sop/rules-index.md)).

- The SOP topic docs and the live runbooks live under [`docs/sop/`](docs/sop/);
  [`docs/sop/rules-index.md`](docs/sop/rules-index.md) lists every normative statement, where
  it lives, and what enforces it.
- Records of what happened — round reports, dated runbook records, plans — live under
  [`docs/history/`](docs/history/README.md); nothing there is binding.
- The authoritative SOP text is `docs/sop/` in this repo; the user-level `~/.claude/CLAUDE.md`
  carries only a thin pointer plus a compact load-bearing-essentials safety net.

## SOP cross-links

Per [`docs/sop/07-sop-cross-links.md`](docs/sop/07-sop-cross-links.md), every repo embeds
both SOP links. The GitHub SOP is **this repo**
([github.com/wolfpackdata/wp-github-sop-public](https://github.com/wolfpackdata/wp-github-sop-public));
the Notion SOP page is
[Wolfpack Notion SOP](https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8). If that
link doesn't resolve, warn Ry it's dead, then search the Notion teamspace for the
*Wolfpack Notion SOP* page to recover the current URL.

## Workflow — every change lands through a pull request

**No direct commits or pushes to `develop` or `main`. Every change — however small, whatever
it touches — goes branch → PR into `develop` → squash-merge → delete the branch.** There is no
size exception and no content exception. This repo follows the SOP's ordinary Release-train
flow ([branch model](docs/sop/01-branch-model.md), [commits & PRs](docs/sop/02-commits-and-prs.md));
it is not an exception to it.

**This is enforced, not merely policy.** The `sop-develop` ruleset has covered this repo since
2026-08-29, and a direct push is rejected:

```
remote: error: GH013: Repository rule violations found for refs/heads/develop.
remote: - Changes must be made through a pull request.
```

If you see that, you did not hit a misconfiguration — you hit this rule. Move the commits onto
a branch and open a PR.

### What varies is the *issue*, not the PR

The PR is always required. Whether it needs an **issue** first, and whether it needs the
**AI-review stage**, depends on what the change touches — not on how large the diff is:

| Change | Issue | Route |
|---|---|---|
| Prose, structure, examples, reports, changelog housekeeping — the workbench's own upkeep | **Optional** — the SOP's trivial-edit carve-out ([commits & PRs](docs/sop/02-commits-and-prs.md)) covers the issue, never the PR | branch → PR → squash-merge |
| **`docs/sop/` rules, `.claude/skills/**/SKILL.md`, the bootstrap `assets/` templates, `scripts/`, `CLAUDE.md` / `AGENTS.md`** | **Required** | **Full ceremony:** issue → branch → PR → squash-merge → `fixed-on-develop`, with the [AI-review stage](docs/sop/10-ai-review.md) before merge |

**A change to the SOP text or the skills that other agents obey is risk-tiered** — it changes
what every later agent does, which is exactly what that gate exists for.

**The AI-review stage runs, so a risk-tiered PR here takes it.** `gh` authenticates inside the
envelope as of 2026-08-30, the `wp-independent-review` skill exists and matches this SOP, and the
reviewer posts as its own account **`main-wolfpack`** with a `[codex]` prefix, submitting the
review with a verdict and clearing `needs-ai-review` itself on `APPROVE`
([topic 10 → Who the reviewer posts as](docs/sop/10-ai-review.md#who-the-reviewer-posts-as--one-account-and-the-codex-prefix)).
Request it with `gh pr edit <N> -R "$REPO" --add-label needs-ai-review --add-reviewer main-wolfpack`.
**The blanket "the reviewer cannot run" exemption no longer applies.**

A **written Admin override in the PR body** remains the ordinary [topic 10](docs/sop/10-ai-review.md)
escape hatch — deliberate and recorded, never a silent skip — but it now needs a reason specific
to that PR rather than a standing one. PRs #20, #22, #26, and #30 are worked examples from the
period when the reviewer genuinely could not run: **history, not precedent.**
**When in doubt, take the ceremony** — this is the one repo where getting the rule wrong
propagates to every other.

The repo still keeps the rest of the SOP's **structure**:

- GitFlow permanent branches `main` (releasable) and `develop` (integration); releases are
  `develop` → `main`, tagged `vX.Y.Z`.
- **Conventional Commits with an area scope**, almost always `docs(sop): …` (or `docs:`,
  `chore:` as fitting).
- A root [`CHANGELOG.md`](CHANGELOG.md) in [Keep a Changelog](https://keepachangelog.com)
  format, newest first.

## Repo specifics

- **Version strings:** the **only** version string this project carries is in
  [`CHANGELOG.md`](CHANGELOG.md) — there is no package manifest or displayed app version.
  A version bump updates the changelog and tags the `develop` merge commit `vX.Y.Z`.
- **Round reports:** `docs/history/reports/vX.Y.Z-report.md`, copied from
  [`docs/sop/reports/TEMPLATE.md`](docs/sop/reports/TEMPLATE.md) (the template stays under
  `docs/sop/`).
- **Changelog archive:** [`CHANGELOG.md`](CHANGELOG.md) carries `[Unreleased]` and the releases
  from v1.4.0 on; `[1.3.0]` and earlier live verbatim in
  [`CHANGELOG-archive.md`](CHANGELOG-archive.md), with pointers both ways. A bump edits the
  root file only.
- **Dogfooding:** changes to this repo should exemplify the very rules the docs describe —
  when in doubt, do the thing the SOP says.
