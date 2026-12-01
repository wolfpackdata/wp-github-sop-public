# Machine setup — bringing a new box up to the SOP

How to take a machine with a **fresh Claude Code install** and give it the same behavior as
an existing one, without creating a second copy of anything that can drift.

## The principle: ship pointers, not copies

Every skill lives in a **git repo** and is exposed to Claude through a **directory link** in
`~/.claude/skills/` — a junction on Windows, an `ln -s` symlink on macOS. Nothing is copied
between machines. `git pull` is the entire sync mechanism.

| Skill | Repo |
|---|---|
| `github-gitflow`, `create-github-issue`, `new-repo-bootstrap`, `codex-review-response` | `wolfpackdata/wp-github-sop-public` → `.claude/skills/` |
| `notion-create-{project,task,product,client}`, `notion-link-task-github` | `wolfpackdata/wp-notion-team-public` → `.claude/skills/` |

**Nine skills** — four from `wp-github-sop`, five from `wp-notion-team`. That count is what
prompts 1 and 3 verify.

**This is not theoretical.** Before this runbook existed, the five `notion-*` skills on
`AKASHA` were free-standing copies. The repo versions moved ahead on 2026-07-21 and the
copies did not — the box spent weeks running an outdated `GitHub Issue` / `GitHub PR`
linking rule (72 lines behind on `notion-link-task-github` alone) with no symptom. Copying
skills to a second machine reproduces that failure by construction.

**Why the mechanism differs by platform, and why the rule doesn't.** On Windows a symlink
needs administrator rights while a directory junction needs none, so the Windows
boxes use junctions. On macOS a plain `ln -s` needs no elevation, so the Mac uses that. Both
produce a pointer into a repo; neither produces a copy, which is the only part that matters.

## The set is not all one OS

`AKASHA` and `MENTAT` run Windows; `STEV` is a Mac mini on Apple silicon (provisioned
2026-08-04). That second OS is what exposed the bug this runbook now avoids: the shared
`CLAUDE.md` core used to name Windows junctions and PowerShell **outside** its machine-local
block, so a Mac could only be provisioned by rewording shared text — which forked the core and
killed prompt 2's empty-diff proof.

The fix is **inline platform variants in the shared core**, not a third file. There is no
platform layer between the core and the machine-local block: where a shared section needs a
platform-specific command, it carries **both**, labeled, and the machine-local `Platform`
field says which one is real on this box. So the core stays byte-identical on every machine
and prompt 2's diff stays a live check everywhere ([#8](https://github.com/wolfpackdata/wp-github-sop-public/issues/8)).

## What is portable, and what is not

| Piece | Handling |
|---|---|
| Skills | Directory links into the two repos — junctions on Windows, `ln -s` symlinks on macOS. Never copied. |
| `~/.claude/settings.json` | Copied verbatim — no secrets, no machine-specific values. |
| `~/.claude/CLAUDE.md` | **Split.** [`CLAUDE.md.core.md`](CLAUDE.md.core.md) is shared verbatim and is **OS-neutral** — per-platform commands appear inline as labeled variants; the `MACHINE-LOCAL` block at its top is **measured fresh on each box**. |
| Notion MCP | One `claude mcp add`, then `claude mcp login notion --no-browser`. Config holds no secrets. |
| `.credentials.json`, `history.jsonl`, `sessions/`, `shell-snapshots/` | **Never copy.** Log in on the new box instead. |
| claude.ai connectors (Gmail, Calendar, Drive, Wix) | Account-level — they follow the login automatically. |
| `~/.codex/AGENTS.md` | Published from `wp-codex-sop` by `Sync-CodexAgents.ps1` — never hand-edited or copied between boxes. |
| `~/.codex/skills/*` | Directory junctions into `wp-codex-sop`, made by `Link-CodexSkills.ps1` — same discipline as the Claude skills above, never copies. |
| `~/.codex/auth.json`, `~/.codex/secrets/*.age` | **Never copy.** Machine-bound credentials — authorize fresh on the new box. |
| `~/.codex/gh-reviewer/` (the AI Reviewer's PAT) | **One per box, never copied.** Installed with `Install-ReviewerToken.ps1`, which also proves it landed where the sandboxed reviewer profile can read it and that your own `gh` credential was untouched. |

### Why `CLAUDE.md` is split rather than copied

Four things in it are assertions about *a specific box*, and are wrong or unverified
elsewhere:

1. **The clock.** The file used to state flatly that the dev box's clock runs UTC. Measured
   on 2026-08-02, `AKASHA` reports correct Pacific time in both PowerShell and Bash — the
   warning had gone stale, and obeying it would have pushed every Notion timestamp seven
   hours the *wrong* way. This fact must be measured, never inherited.
2. **The remote-execution hard stop.** Phrased as "never on MENTAT," it silently evaporates
   the moment Claude is running *on* MENTAT. The core file restates it as **"only the local
   box, whichever that is"** — symmetric, so the same text binds correctly on every machine.
3. **Repo clone paths**, which need not match across boxes.
4. **The platform** — OS and shell. This one is new with `STEV`: it is what selects between
   the core's labeled command variants, so a box that does not state its own platform cannot
   resolve them.

## Order of operations

0. **[`00-preflight.md`](00-preflight.md)** — things only a human can do. Do these first.
1. **[`prompt-1-wire-up.md`](prompt-1-wire-up.md)** — paste into Claude on the new box. Skill links, `settings.json`, Notion MCP.
2. **[`prompt-2-compose-claude-md.md`](prompt-2-compose-claude-md.md)** — builds `~/.claude/CLAUDE.md` from the core plus measured local facts.
3. **[`prompt-3-verify.md`](prompt-3-verify.md)** — proves it works, including the Notion identity check.
4. **[`prompt-4-codex.md`](prompt-4-codex.md)** — only if this box also runs Codex. A
   **pointer**, not a copy: it hands you to `wp-codex-init`'s own quick start and
   `Verify-CodexSetup.ps1` rather than restating their steps here.

Run them in order, in separate sessions if you like. Each is self-contained and each ends by
reporting what it did.

## The one step that fails silently

Prompt 3's **Main-identity preflight** is the highest-risk item in the whole setup. If you
authorize the Notion MCP while your browser is signed in as `ryan@wolfstrategyllc.com`, the
connector binds to **you** instead of to Main, reports success, and then every page Claude
touches is mis-attributed. There is no error to notice.

Authorize with **`claude mcp login notion --no-browser`**, which prints the authorization URL
rather than opening it — an auto-opened link goes to the OS default browser profile, which is
exactly where `ryan@` is signed in. Paste it into a window signed in as
`main@wolfstrategyllc.com`, then confirm with a `notion-fetch` on the id `self` before any
write. An incognito window as Main still works, but is now optional rather than the mechanism.

## Keeping the machines in lockstep afterward

- **Edit skills in the repo, never in `~/.claude/skills/`** — that path is only a pointer.
- `git pull` both repos on each box to sync skills.
- When the core `CLAUDE.md` changes, update [`CLAUDE.md.core.md`](CLAUDE.md.core.md) here,
  then re-run prompt 2 on each machine. The machine-local block is regenerated, so no box
  inherits another's facts.
- On a Codex box, `git pull` `wp-codex-sop` too, then re-run `Sync-CodexAgents.ps1` and
  `Link-CodexSkills.ps1` there — same discipline, same reason: a copy left in place drifts
  from the repo that keeps moving.
