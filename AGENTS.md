# AGENTS.md — wp-github-sop

Codex reads this file automatically at the repo root. It is the **repo-level** contract. The
**global** contract — the one that binds Codex in *every* Wolfpack repo — lives at
`~/.codex/AGENTS.md` and is maintained in
[`wolfpackdata/wp-codex-sop-public`](https://github.com/wolfpackdata/wp-codex-sop-public). Where the two
disagree, **this file wins** (it is nearer the work).

Keep this file thin. It carries **pointers, not copies**: Codex truncates instruction files
past `project_doc_max_bytes` with no warning, and a stale copy of an SOP silently overrides
the good one.

## Canonical repository
**`wolfpackdata/wp-github-sop-public`** — always target this `owner/repo` for issues, PRs, and labels.
Resolve it from git (`gh repo view --json nameWithOwner`), never from the selected subfolder
name.

## GitHub workflow
This repo follows the Wolfpack GitHub SOP —
[`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public), authoritative
text in that repo's `docs/sop/`. **Read it before the first git or GitHub action of a
session**; nothing here overrides it. Risk-tiered changes — auth, data migration, security,
release tooling, CI/rulesets, or the SOP and skills other agents obey — and **every** release
PR take the **AI-review stage** before merge, with Codex as the AI Reviewer: see
`docs/sop/10-ai-review.md` and `docs/sop/runbooks/ai-review.md` in that repo, and
`docs/sop/09-roles-and-permissions.md` for what the AI Reviewer may and may not do (it
reviews; its approval never satisfies the `main` gate).

**Every change here lands through a pull request** — branch → PR into `develop` →
squash-merge. **Never commit or push directly to `develop` or `main`**, whatever the size of
the change; the `sop-develop` ruleset rejects it (`GH013: Changes must be made through a pull
request`). A trivial edit may skip the *issue*, never the *PR*.

## Notion workspace
Work that touches the Notion team space follows the Wolfpack Notion SOP —
[Wolfpack Notion SOP](https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8) (mirror:
`wolfpackdata/wp-notion-team-public` → `docs/notion-sop/`). **Read it before the first Notion write
of a session**, and before that write confirm via `self` that the identity is **Main**
(`main@wolfstrategyllc.com`, `39cd872b-594c-817a-8412-00023f0d7dc8`) — any other identity is
a hard stop. Codex and Claude both act as Main, so **Codex suffixes every Notion comment it
writes with ` [codex]`**; Claude's are unmarked. If the SOP link doesn't resolve, warn the
Requester it's dead, then search the Notion teamspace for the *Wolfpack Notion SOP* page
(Wolfpack Document Hub) to recover the current URL.

## What this repo is
A **workbench for authoring the Wolfpack GitHub SOP** — the standard operating procedure
that governs git/GitHub work across all of Ry's repos. It is **documentation with a script
surface, not an application**: no build, no runtime, but four scripts carry `--self-test`
(`sop-audit.sh`, `sop-drift.sh`, `docs-link-check.sh`, `review-queue.sh`) and
`.github/workflows/script-self-tests.yml` runs three of them on every pull request.
`scripts/docs-link-check.sh` is the link check topic 07 has run before merging a PR that renames a
heading or moves a file (`R-07-011` in `docs/sop/rules-index.md`).

- The SOP topic docs and the live runbooks live under [`docs/sop/`](docs/sop/);
  [`docs/sop/rules-index.md`](docs/sop/rules-index.md) lists every normative statement, where
  it lives, and what enforces it.
- Records of what happened — round reports, dated runbook records, plans — live under
  [`docs/history/`](docs/history/README.md); nothing there is binding.
- The authoritative SOP text is `docs/sop/` in this repo; the user-level `~/.claude/CLAUDE.md`
  carries only a thin pointer plus a compact load-bearing-essentials safety net.
