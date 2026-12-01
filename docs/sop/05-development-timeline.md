# 05 — Development Timeline

A repo may keep a **running development timeline** — a merge-time project-management log
that records the arc of the project as it is built.

## What it is

- A single append-only file (e.g. `build-notes/development-timeline.md`).
- Updated **at merge time**: whenever a PR merges to `develop` or `main`, judge whether
  the merge merits a timeline entry and **append one if it does**.
- **The agent's call** — trivial merges may be skipped. Not every merge earns an entry.

## Rules

- **Append-only.** When adding new entries, **never revise past ones.** The timeline is a
  historical record, not a living document.
- **Never read it as a source of project information.** It is purely a project-management
  tracking tool, **not documentation**. Facts about how the project works live in the
  spec / code / docs, never here.

## Why it's separate from `CHANGELOG.md`

| | `CHANGELOG.md` | Development timeline |
|---|---|---|
| Audience | Anyone reading release history | Project management / tracking |
| Granularity | One section **per version** | One entry **per notable merge** |
| Format | [Keep a Changelog](https://keepachangelog.com), Added/Changed/Fixed | Free-form narrative entries |
| Authority | Scannable history of what shipped | **Not** a source of truth — never cite it |
| Updated | In the version-bump PR | At each merge, if warranted |

The changelog tells you **what was delivered in each version**; the timeline tells you
**the story of how the work progressed**. Keep them distinct.

> This artifact is **optional per repo.** Where a repo uses one, its `CLAUDE.md` names the
> file and, per the precedence rule, wins on specifics.
