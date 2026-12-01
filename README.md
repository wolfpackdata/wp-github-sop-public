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

The one index is [`docs/sop/README.md`](docs/sop/README.md): the ten numbered topics (the
rules), the [rules index](docs/sop/rules-index.md), the runbooks, machine setup, the
round-report template, and the worked example. Beyond the SOP itself:

- [`docs/history/README.md`](docs/history/README.md) — round reports, dated runbook records
  and plans: records of what happened, none of it binding.
- [`.claude/skills/README.md`](.claude/skills/README.md) — the graduated skills and how they
  are linked into `~/.claude/skills/`.
- [`CHANGELOG.md`](CHANGELOG.md) — current releases; v1.3.0 and earlier in
  [`CHANGELOG-archive.md`](CHANGELOG-archive.md).

## Status

Early workbench. See [`CHANGELOG.md`](CHANGELOG.md) for history.
