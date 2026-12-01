# Plan — Graduating SOP Topics into Claude Code Skills

A plan for promoting SOP content from docs into **Claude Code skills** (the README's
docs → skills path). This is a **planning document**, not a rule; it records the current
state, the options per topic, a recommendation, and a sequence. It folds in the standing
"evaluate a `create-github-issue` skill" question.

## Why skills at all

Skills are the **most token-efficient always-on** option: only the skill's *description*
sits in context every session; the *body* loads only when the description matches the
work. Compare:

| Placement | Always-in-context cost | Fires when |
|---|---|---|
| Global `~/.claude/CLAUDE.md` | Full text, every session everywhere | Always (taxes non-coding sessions too) |
| Per-repo `CLAUDE.md` | Full text, sessions under that repo | In that repo |
| **Skill** | **Description only** | Its trigger matches |
| Docs in this repo | Nothing | Someone reads them |

The endgame (roadmap task 10) is a **thin** global pointer plus skills that carry the
weight — so the SOP is available everywhere without taxing every session.

## Current state — first graduate reconciled (2026-07-10)

`github-gitflow` is the first SOP topic graduated docs → skill. It was authored to a
generic, team-oriented GitFlow model and had **materially diverged** from the matured
Wolfpack SOP. It has now been **retargeted in place** to the SOP: repo-resolution first, no
closing keywords (plain `#N`/`Refs #N`) with `fixed-on-develop` after merge, `fix/` not
`bugfix/`, the `develop` self-merge / `main` external-review split, and per-round versioning
that requires Ry's confirmation. The conflicts below are the ones that were fixed.

| Conflict | `github-gitflow` skill says | Wolfpack SOP says | Severity |
|---|---|---|---|
| **Closing keywords** | Use `Closes/Fixes #N` to **auto-close** issues on merge | **Never** — issues stay open under `fixed-on-develop` until Ry verifies; plain `#N`/`Refs #N` | **Critical** — actively wrong behavior |
| **Fix prefix** | `bugfix/` | **`fix/`**, never `bugfix/` | High |
| **Review / merge** | Team PR review; branch protection requires review | Solo self-merge, no external review, no CI; local-verification gate | Medium |
| **Missing concepts** | — | `fixed-on-develop`, per-round patch bump + **Ry confirms**, repo-resolution guardrail, release-close ask, CHANGELOG / round-report / timeline | High |

These were the conflicts before reconciliation; each is now fixed in the live skill.

## Topic-by-topic disposition

| SOP topic | Disposition | Rationale / trigger |
|---|---|---|
| Branch model (01) | **Fold into a reconciled `github-gitflow`** | Same trigger surface (any git/GitHub work). Fix `fix/` vs `bugfix/`. |
| Commits & PRs (02) | **Fold into `github-gitflow`** | Same. Add solo self-merge + local-verification gate; drop closing keywords. |
| Issues & labels (03) | **Fold into `github-gitflow`**, plus a dedicated **`create-github-issue`** skill | The lifecycle rides with git work; issue *creation* has enough conventions (title, labels, forms, repo-resolution) to earn its own trigger. |
| Versioning & changelog (04) | **Keep as docs + runbook** for now | Fires rarely (per round / release) and is procedural — the fix-round and release runbooks cover it. Graduate only if it proves repetitive. |
| Development timeline (05) | **Stay docs** | Optional, per-repo; low value as an always-on trigger. |
| Repo resolution (06) | **Bake into `github-gitflow`** (and keep the per-repo `CLAUDE.md` pin) | It's the always-on guardrail that precedes every GitHub op — belongs in the skill body so it rides every trigger. |

## Recommendation

1. **Reconcile `github-gitflow` — ✅ done (retargeted in place, 2026-07-10).** Removed
   closing-keyword guidance, switched `bugfix/` → `fix/`, replaced team-review assumptions
   with the `develop` self-merge / `main` external-review split, and added
   `fixed-on-develop`, the repo-resolution guardrail, and per-round versioning (Ry
   confirms). Retargeted in place rather than forking — one skill, no divergence to maintain.
2. **Build `create-github-issue`. ✅ done (2026-07-10).** Issue creation has real
   conventions — Conventional-style title, required classification label, the issue forms,
   plain `#N` refs, and the **repo-resolution step baked in** — now captured in
   `~/.claude/skills/create-github-issue/SKILL.md`, including the "new issue" shorthand
   (create and stop). Built after step 1 so it inherits the reconciled rules.
3. **Leave versioning/releases and the timeline as docs + runbooks.** Low trigger
   frequency; the runbooks already make them copy-paste. Revisit if they recur enough to
   justify a `release`/`fix-round` skill.
4. **Then do roadmap task 10** — point the global `CLAUDE.md` at this repo/skills as a
   thin pointer, once the skills carry the weight.

## Sequence

1. ~~Reconcile `github-gitflow` with the SOP.~~ ✅ done (2026-07-10).
2. ~~Build `create-github-issue` (repo-resolution + labels + forms + plain refs).~~ ✅ done
   (2026-07-10) — `~/.claude/skills/create-github-issue/SKILL.md`.
3. Re-evaluate a versioning/release skill after a few real rounds. ← next
4. Thin the global `CLAUDE.md` to a pointer (task 10, deferred).

## Decisions

- **Retarget in place vs. fork** → **retarget in place** (done).
- ~~**Personal vs team distribution** → **personal for now** (`~/.claude/skills`);
  team/shared deferred.~~ → **superseded 2026-07-30: authored in-repo, linked out.** Both
  skills now live at `.claude/skills/<name>/SKILL.md` **in this repo** and are junctioned
  into `~/.claude/skills/` (see [`.claude/skills/README.md`](../../.claude/skills/README.md)).

### Why the change (2026-07-30)

Authoring directly into `~/.claude/skills/` put the skills **outside version control**, with
three consequences that all came due at once:

1. **They were lost.** Neither skill existed on Ry's Windows box — no copy in `~/.claude`,
   any `/c/wp` repo, or backups. The 2026-07-10 originals were unrecoverable, so both were
   **re-authored from `docs/sop/`** rather than restored.
2. **The docs had outrun them anyway.** The originals predated topic 07 (cross-links,
   2026-07-16) and topic 08 (retention, 2026-07-29), so a recovered copy would have been
   three corrections stale on arrival.
3. **Every sync needed a CHANGELOG apology.** Three entries carry some form of *"lives in
   `~/.claude/`, outside this repo; recorded here so the sync is traceable"* — a symptom of
   the skills not versioning with the SOP they're graduated from.

In-repo authoring fixes all three: the skills are tracked, diffable, and reviewed alongside
the docs that define them, and editing the repo copy **is** editing the live skill.
Team/shared distribution stays deferred and is unaffected.
