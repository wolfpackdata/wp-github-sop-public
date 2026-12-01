# 06 — Resolving the Repo

**Before any GitHub operation, resolve which repository you are acting on from git —
never infer it from the selected subfolder's name.**

This is the guardrail the project was originally created to solve. It comes *first*:
issues, branches, PRs, and labels all target a repo, and every one of them is wrong if
the repo is wrong.

## The problem

When working in a repo (say `blahpo`) with a subfolder (say `beepy`) selected, Claude
tends to infer the repo name from the most salient string in context — the folder name —
and looks for a repo called `beepy` that does not exist. The root cause is **guessing**
the repo from the folder instead of **resolving** it from git.

## The rule

Resolve the target repo as `owner/repo` from the git remote **before** creating an issue
or running any repo operation:

```bash
gh repo view --json nameWithOwner -q .nameWithOwner   # -> owner/repo
# or, without gh:
git remote get-url origin                              # -> the origin URL, parse owner/repo
```

- Treat the resolved `nameWithOwner` as the target for every `gh` command
  (`gh issue create -R owner/repo …`, `gh pr create -R owner/repo …`, label operations, …).
- **Never** substitute the current directory or subfolder name for the repo name.
- If the directory is not inside a git work tree, or has no `origin` remote, **stop and
  ask** rather than guessing — a missing remote is a signal, not a value to invent.

## When to apply it

Apply the resolution step at the **start of any GitHub-touching workflow**, before the
first `gh` call:

- Filing or commenting on an **issue**.
- Creating a **branch** or opening a **PR** (see [branch model](01-branch-model.md)).
- Adding or creating **labels** (see [issues & labels](03-issues-and-labels.md)).
- Any `gh` / API call that takes a repo.

## Where to encode the rule

The rule has to live somewhere in the memory hierarchy. Each scope trades reliability
against token cost:

| Scope | Loaded when | Trade-off |
|---|---|---|
| **Global `~/.claude/CLAUDE.md`** | Every session, everywhere | Most reliable, least efficient — taxes non-coding sessions too. Reserve for truly universal rules. |
| **Parent-directory `CLAUDE.md`** (e.g. `~/code/CLAUDE.md`) | Only sessions under that folder | Good balance if all repos live under one parent. |
| **Per-project `CLAUDE.md`** | Only that repo | Ideal home for the *canonical* `owner/repo` string (see roadmap task 2). |
| **Skill** | Description always in context; body loads on trigger | Cheapest always-on cost, but trigger-gated. Best for a richer issue-creation workflow. |

**Recommended split:**

1. Keep the **general guardrail** ("resolve the repo from git, never from the folder
   name") in a **coding-scoped** location — a parent-directory `CLAUDE.md` or the
   `github-gitflow` skill — so it rides along with git work without taxing every session.
2. Pin the **canonical `owner/repo`** in each repo's **own `CLAUDE.md`**, so there is a
   correct answer on hand even before `git` is consulted (roadmap task 2).

The two reinforce each other: the per-repo pin gives the right answer directly, and the
guardrail catches any repo that has not been pinned yet.

## Related

- The guardrail was first tracked as the tasks *"Add global CLAUDE.md guardrail: resolve
  repo from git, never from folder name"* and *"Add per-project CLAUDE.md with canonical
  repo"*, and validated by *"Verify: prompt an issue from the beepy subfolder and confirm
  it targets blahpo."*
- Scoping this rule to coding contexts for token efficiency is the subject of the
  *"Scope GitHub instructions to coding contexts"* task and roadmap task 10 (pointing the
  user-level `CLAUDE.md` at this repo).
