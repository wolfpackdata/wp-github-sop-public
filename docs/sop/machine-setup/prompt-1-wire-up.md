# Prompt 1 — Wire up skills, settings, and the Notion MCP

Run this in a Claude Code session **rooted in the `wp-github-sop` clone** on the new machine.
Everything below the line is the prompt — paste it as-is.

---

You are setting up a **fresh Claude Code install** on this machine to match my other box. Do
the work on **this** machine only.

**Explicit authorization for this task:** you will write to `~/.claude/` — outside the repo.
I am directing those specific writes now, so the write-scope rule is satisfied for
`~/.claude/skills/`, `~/.claude/settings.json`, and the MCP config. Nothing else outside the
repo.

## Step 1 — Find the repos, don't assume paths

Locate both clones on this machine. Do **not** assume a path — `c:\wp` on the Windows boxes,
`~/wp` on the Mac, and neither is a given.

**On Windows (PowerShell):**

```powershell
Get-ChildItem -Path C:\ -Filter "wp-github-sop"  -Directory -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object FullName
Get-ChildItem -Path C:\ -Filter "wp-notion-team" -Directory -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object FullName
```

**On macOS (zsh/bash):**

```bash
find ~ -maxdepth 3 -type d -name wp-github-sop  2>/dev/null
find ~ -maxdepth 3 -type d -name wp-notion-team 2>/dev/null
```

If either is missing, stop and tell me — preflight step 4 was not completed. If a search is
slow or ambiguous, just ask me where they are.

Then confirm both are current, because **stale clones mean stale skills** (same commands in
either shell):

```
git -C <github-sop-path>  fetch; git -C <github-sop-path>  status -sb
git -C <notion-team-path> fetch; git -C <notion-team-path> status -sb
```

Both should be on `develop` with nothing behind `origin/develop`. If either is behind, pull
before continuing.

## Step 2 — Link the skills

`~/.claude/skills/` holds **only links** into those repos — directory junctions on Windows,
`ln -s` symlinks on macOS. Never copy skill files. Run the block for **this** platform.

**On Windows (PowerShell):**

```powershell
$sop    = "<github-sop-path>"
$notion = "<notion-team-path>"
$skills = "$env:USERPROFILE\.claude\skills"
New-Item -ItemType Directory -Force $skills | Out-Null

$map = @{
  'github-gitflow'          = "$sop\.claude\skills\github-gitflow"
  'create-github-issue'     = "$sop\.claude\skills\create-github-issue"
  'new-repo-bootstrap'      = "$sop\.claude\skills\new-repo-bootstrap"
  'codex-review-response'   = "$sop\.claude\skills\codex-review-response"
  'notion-create-project'   = "$notion\.claude\skills\notion-create-project"
  'notion-create-task'      = "$notion\.claude\skills\notion-create-task"
  'notion-create-product'   = "$notion\.claude\skills\notion-create-product"
  'notion-create-client'    = "$notion\.claude\skills\notion-create-client"
  'notion-link-task-github' = "$notion\.claude\skills\notion-link-task-github"
}

foreach ($name in $map.Keys) {
  $target = $map[$name]
  $link   = Join-Path $skills $name
  if (-not (Test-Path $target)) { Write-Output "MISSING TARGET: $name -> $target"; continue }
  if (Test-Path $link) { Remove-Item -Recurse -Force $link -Confirm:$false }
  New-Item -ItemType Junction -Path $link -Target $target | Out-Null
  Write-Output "junctioned $name"
}
```

On Windows, junctions need **no admin rights** — that is why they are used there rather than
symlinks, which require elevation.

**On macOS (zsh/bash):** plain symlinks, which need no elevation either. Substitute the
**absolute** paths from step 1 — write `$HOME/wp/...`, not `~/wp/...`, because a tilde inside
double quotes is not expanded and `ln -s` would create a dangling link that looks fine in the
output and fails silently at load time.

```bash
sop="<github-sop-path>"
notion="<notion-team-path>"
skills="$HOME/.claude/skills"
mkdir -p "$skills"

link() {  # link <name> <target>
  if [ ! -d "$2" ]; then echo "MISSING TARGET: $1 -> $2"; return; fi
  rm -rf "$skills/$1"
  ln -s "$2" "$skills/$1"
  echo "linked $1"
}

for n in github-gitflow create-github-issue new-repo-bootstrap codex-review-response; do
  link "$n" "$sop/.claude/skills/$n"
done
for n in notion-create-project notion-create-task notion-create-product \
         notion-create-client notion-link-task-github; do
  link "$n" "$notion/.claude/skills/$n"
done
```

If any target is missing, report it rather than falling back to copying: a copy is the exact
failure mode this design exists to prevent.

Verify all nine resolve to repo paths — **on Windows:**

```powershell
Get-ChildItem "$env:USERPROFILE\.claude\skills" | Select-Object Name, LinkType, Target
```

Every row must show `Junction` and a path inside one of the two repos. A row with a blank
`LinkType` is a real directory — a copy that will drift. Fix it before moving on.

**On macOS:**

```bash
ls -l ~/.claude/skills
```

Every entry must be an `l`-mode symlink (`name -> /path/...`) pointing inside one of the two
repos. An entry shown as a plain directory (`d`-mode) is a copy that will drift — same
failure, same fix.

## Step 3 — settings.json

Write `~/.claude/settings.json` exactly:

```json
{
  "env": {
    "CLAUDE_CODE_SUBAGENT_MODEL": "opus"
  },
  "enableWorkflows": true,
  "autoUpdatesChannel": "latest",
  "tui": "fullscreen",
  "skipWorkflowUsageWarning": true,
  "theme": "dark",
  "model": "opus[1m]"
}
```

If a `settings.json` already exists with values I have since changed, show me the diff before
overwriting rather than clobbering it.

## Step 4 — Notion MCP

Same commands in either shell:

```
claude mcp add --transport http notion https://mcp.notion.com/mcp --scope user
claude mcp list
```

The config holds **no secrets** — authorization happens over OAuth on first use.

**Do not authorize it yet.** A re-auth while my personal account is signed in silently binds
the connector to *me* instead of to Main, looks like it succeeded, and mis-attributes every
page Claude later writes. Authorization and the identity check happen in prompt 3, via
`claude mcp login notion --no-browser` against a window signed in as
`main@wolfstrategyllc.com`.

## Step 5 — Report

Tell me:

1. The two repo paths you found, and whether either needed a pull.
2. The nine skill links, confirmed as links — junctions on Windows, symlinks on macOS —
   and not real directories.
3. Whether `settings.json` was created fresh or overwrote something, with a diff if so.
4. That the Notion MCP is registered but **not yet authorized**.
5. Anything that surprised you.

Do **not** write `~/.claude/CLAUDE.md` — that is prompt 2. Do not authorize Notion — that is
prompt 3.
