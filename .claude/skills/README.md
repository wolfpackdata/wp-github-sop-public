# Skills

The Claude Code skills graduated from this SOP. Each lives in `<skill-name>/SKILL.md`.

| Skill | Covers | Graduated from |
|---|---|---|
| `github-gitflow` | Branching, commits, PRs, the AI-review stage, merges, labels, versioning, releases | `docs/sop/` 01, 02, 03, 04, 06, 07, 08, 09, 10 + the runbooks |
| `create-github-issue` | Filing a well-formed, correctly-labeled, **reviewable** issue | `docs/sop/03-issues-and-labels.md` + `.github/ISSUE_TEMPLATE/` |
| `new-repo-bootstrap` | Bootstrapping a new repo's `CLAUDE.md`, `AGENTS.md`, and `.github/CODEOWNERS` | `docs/sop/09-roles-and-permissions.md`, `06-repo-resolution.md`, `07-sop-cross-links.md` + `runbooks/new-repo-bootstrap.md` |
| `codex-review-response` | Answering a Codex review — verifying findings, the dispositions file, the PR comment, re-requesting `main-wolfpack` and the scoped re-review; the reviewer, not you, clears `needs-ai-review` | `docs/sop/10-ai-review.md` + `runbooks/ai-review.md`, paired with `wp-codex-sop`'s `wp-independent-review` |

`codex-review-response` is the **implementer's half of the review loop**. Codex's half lives in
[`wolfpackdata/wp-codex-sop-public`](https://github.com/wolfpackdata/wp-codex-sop-public) — the two skills are
deliberately in different repos, because the same session should never hold both.

`new-repo-bootstrap` also carries the three canonical files it installs, under `assets/` —
copied **verbatim** into the new repo, never reconstructed from memory:

| Asset | Copied to | Carries |
|---|---|---|
| `assets/CLAUDE.md.template` | `CLAUDE.md` (repo root) | Claude's repo contract — the canonical `owner/repo` pin, both SOP cross-links, the AI-review pointer, and `## What this repo is`. |
| `assets/AGENTS.md.template` | `AGENTS.md` (repo root) | Codex's repo contract — the same pin, the global `~/.codex/AGENTS.md` precedence rule, both SOPs, the Main identity + ` [codex]` marker, and the same `## What this repo is`. |
| `assets/CODEOWNERS.template` | `.github/CODEOWNERS` | `* @<admin>` — the Admin's **username** (never the organization), the in-repo half of the Admin `main` gate. The AI Reviewer (`main-wolfpack`) is **never** listed. |

**These are live, not drafts.** They are linked into `~/.claude/skills/` so Claude Code loads
them in every session on that machine — the same pattern as the `notion-*` skills in
`wp-notion-team`. The **link is a pointer, never a copy**; the mechanism that produces it
differs by platform, and [`docs/sop/machine-setup/prompt-1-wire-up.md`](../../docs/sop/machine-setup/prompt-1-wire-up.md)
carries the scripted version for both.

**On the Windows boxes** — directory junctions:

```powershell
New-Item -ItemType Junction -Path C:\Users\ryanp\.claude\skills\github-gitflow `
  -Target c:\wp\wp-github-sop\.claude\skills\github-gitflow
New-Item -ItemType Junction -Path C:\Users\ryanp\.claude\skills\create-github-issue `
  -Target c:\wp\wp-github-sop\.claude\skills\create-github-issue
New-Item -ItemType Junction -Path C:\Users\ryanp\.claude\skills\new-repo-bootstrap `
  -Target c:\wp\wp-github-sop\.claude\skills\new-repo-bootstrap
New-Item -ItemType Junction -Path C:\Users\ryanp\.claude\skills\codex-review-response `
  -Target c:\wp\wp-github-sop\.claude\skills\codex-review-response
```

There, **use `Junction`, not `SymbolicLink`.** Windows PowerShell 5.1's
`New-Item -ItemType SymbolicLink` fails with *"Administrator privilege required"* even with
Developer Mode enabled; directory junctions need no elevation on a local NTFS volume. This is
what the `notion-*` links already are. Don't use `ln -s` in Git Bash either — it silently
copies when MSYS isn't configured for links, which would fork the skill from this repo.

**On macOS** — plain symlinks, which need no elevation:

```bash
for n in github-gitflow create-github-issue new-repo-bootstrap codex-review-response; do
  ln -s "$HOME/wp/wp-github-sop/.claude/skills/$n" "$HOME/.claude/skills/$n"
done
```

The `ln -s` caveat above is about **Git Bash on Windows**, not about macOS, where `ln -s` is
the native mechanism and produces a real symlink.

Claude Code enumerates skills at startup, so **restart the session** after linking.

**Editing them = editing the live skills.** Because the link points here, a change to a
`SKILL.md` in this repo takes effect on the next session — there is no separate copy to sync.
That is the point: it supersedes the earlier "personal for now, authored directly in
`~/.claude/skills/`" decision in `docs/history/skills-graduation-plan.md`, which left the skills
outside version control and drifting from the docs.

When SOP docs change, check whether these need the same edit — the docs remain the source of
truth, and the skills are the operational rendering of them. The check runs **both ways**: a
rule in a skill that no doc states is drift too. **It also runs across the review loop:** the
reviewer's half lives in `wp-codex-sop/skills/*`, and a rule that moves here without moving
there (or the reverse) leaves the two halves contradicting each other — check those skills in
the same pass, above all where they state the reviewer's identity, its verdict, or the label.
