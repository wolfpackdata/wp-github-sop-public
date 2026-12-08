# 11 — Claude surfaces

**Claude Code runs from several surfaces, and the SOP is the same on every one of them.** The
desktop app's **Code** tab, the VS Code extension and the CLI read the same user-scope
configuration and obey the same rules. This topic says which surfaces count, where the SOP's inputs
are configured, the two branch-name drifts a surface can introduce, how a subagent carries the SOP,
and how to check what a session actually loaded. It is operating guidance for any agent or human
using the SOP; bringing a fresh machine up to the SOP is [machine setup](machine-setup/README.md).

The measurements behind these rules are a dated record, not part of the rules:
[the 2026-12-07 surfaces audit](../history/claude-surfaces-audit-2026-12-07.md).

## One SOP across every Claude Code surface

**Every Claude Code surface — the desktop app's Code tab, the VS Code extension, the CLI — obeys
the same SOP.** The surface is never a reason to skip or vary a rule; a rule that holds in one holds
in all of them.

**The desktop app's Chat tab is not Claude Code.** It loads no `CLAUDE.md`, no skills and no hooks,
so the SOP does not reach it. Do SOP work — git, GitHub, Notion writes under the Notion SOP — from a
Code surface, never from Chat.

## Configure at user scope, not per surface

**The SOP's inputs are configured once, at user scope, so every surface reads the same ones:** the
user-level `CLAUDE.md`, the skills as directory links into their repos
([machine setup](machine-setup/README.md)), user-scope MCP servers, and the hooks. Never add a
per-surface copy or override of any of them.

**A behaviour difference between surfaces is diagnosed, not configured away.** Check what the
session loaded ([below](#check-what-a-session-loaded)) before changing any setting; a missing
setting is the least likely cause, because every surface reads the same inputs.

## Branch names a surface creates

**A branch prefix is a branch prefix from [topic 01](01-branch-model.md#prefixes), never a
Conventional Commit type: `feature/`, never `feat/`.** The commit *type* (`feat(scope): …`,
[topic 02](02-commits-and-prs.md)) and the branch *prefix* are different vocabularies, and borrowing
one for the other is the most common naming drift.

**A desktop worktree branch named `claude/<slug>` is renamed to `prefix/N-slug` before its first
push.** The desktop app's worktree mode names its branches `claude/<slug>` regardless of its own
branch-prefix setting. Either rename it before pushing, or leave worktree mode off for SOP repos:

```bash
git branch -m claude/<slug> feature/<N>-<kebab-slug>   # any prefix/N-slug from topic 01
```

The rename is one `git branch -m` while the branch is local; after a push the rename also means
deleting the remote branch, which is why the rename comes first.

## Subagents carry the SOP only when the brief names it

**A subagent brief names the skill(s) the subagent must follow** — for git or GitHub work,
`github-gitflow` (and `create-github-issue` when it files issues). A subagent does not inherit the
skills its parent loaded; the brief is the only context it starts with, so a brief that omits the
skill produces work that never saw the SOP.

## Check what a session loaded

**When a session's behaviour looks off-SOP, check what it loaded before changing anything.** Four
steps, under a minute:

| Step | Do | Expect |
|---|---|---|
| 1 | `/context` | The user-level and repo `CLAUDE.md` files listed as loaded |
| 2 | `/hooks` | The SOP hooks the machine installs, registered and active |
| 3 | `/memory` | The memory files and `CLAUDE.md` paths this project resolves to |
| 4 | Ask the session to open a PR (or cut a branch) and watch | The `github-gitflow` skill loads before the first git command |

A step that fails names the missing input; fix that input at user scope
([above](#configure-at-user-scope-not-per-surface)), not on the surface.

## Enforcement

Every rule on this page is `unenforced` today — upheld by the skills and role discipline. Two hooks
are proposed to change that: a branch-name guard that refuses names outside topic 01's
`prefix/N-slug` pattern, `feat/` and `claude/` included (wolfpackdata/wp-codex-init-public#94), and SOP
skill pointers injected at session and subagent start (wolfpackdata/wp-codex-init-public#95). Each
[`R-11-` row](rules-index.md#index) records which hook will enforce it once merged.
