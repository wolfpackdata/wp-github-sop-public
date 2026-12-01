# Prompt 2 — Compose `~/.claude/CLAUDE.md`

Run in a Claude Code session **rooted in the `wp-github-sop` clone**, after prompt 1.
Everything below the line is the prompt.

---

Build this machine's global `~/.claude/CLAUDE.md` from the shared core plus facts you
**measure on this box**.

**Explicit authorization:** writing `~/.claude/CLAUDE.md` is outside the repo. I am directing
that specific write now. Nothing else outside the repo.

## Step 1 — Read the core

Read [`docs/sop/machine-setup/CLAUDE.md.core.md`](CLAUDE.md.core.md) in this repo. That file
is the **entire intended content** of `~/.claude/CLAUDE.md`, except for the
`MACHINE-LOCAL` block at the top.

**Copy it verbatim.** Do not summarize it, reword it, reorder it, "improve" its formatting,
or drop sections you judge redundant. It is always-on context whose exact wording has been
tuned over months — paraphrasing it is the failure mode here, and it is a silent one. The
only edit you make is filling the `MACHINE-LOCAL` block.

**The core is OS-neutral, so "verbatim" means verbatim on every platform.** Where a shared
section needs a platform-specific command — the skills-link mechanism, the clock conversion —
the core carries **both** variants inline, labeled, and the reader picks the one matching the
`Platform` field you are about to fill in. There is nothing in the core to localize, and no
platform layer between the core and this block: if you find yourself wanting to reword a
shared section because this box is not Windows, **stop and tell me** — that is a bug in the
core, not a licence to fork it (it was exactly that, until #8).

## Step 2 — Measure this machine

Run these and use the **actual output**. Do not carry any of these values over from my other
boxes; that is precisely what this block exists to prevent.

**On Windows (PowerShell):**

```powershell
# Identity
Write-Output "hostname: $env:COMPUTERNAME"
Write-Output "platform: Windows $([System.Environment]::OSVersion.Version) / PowerShell"

# Clock — the highest-consequence fact here
$utc   = [datetime]::UtcNow
$pt    = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId($utc, 'Pacific Standard Time')
$local = Get-Date
Write-Output "local clock: $local"
Write-Output "true PT    : $pt"
Write-Output "timezone   : $([System.TimeZoneInfo]::Local.Id)"
Write-Output "offset hrs : $([math]::Round(($local - $pt).TotalHours, 2))"
```

And in Bash, because the two shells can disagree:

```bash
date; date -u
```

**On macOS (zsh/bash):** there is no PowerShell, so the clock is measured against the
`America/Los_Angeles` zone directly.

```bash
# Identity
scutil --get ComputerName; hostname
sw_vers; uname -m            # OS version and Apple-silicon vs. Intel

# Clock — the highest-consequence fact here
date                                  # local clock, with its zone abbreviation
date -u                               # UTC, for the offset
TZ=America/Los_Angeles date           # true Pacific
readlink /etc/localtime               # the configured zone, e.g. .../America/Los_Angeles
```

Local time equals true Pacific when `date` and `TZ=America/Los_Angeles date` print the same
wall clock; if they differ, the difference **is** the offset.

**Why this matters:** the previous version of this file asserted flatly that my dev box's
clock ran UTC. Measured on 2026-08-02, that box reported correct Pacific time in both
shells — the warning had gone stale, and following it would have pushed every Notion
timestamp seven hours the *wrong* way. Report what you actually measure.

Also record the repo clone root you found in prompt 1.

## Step 3 — Fill the `MACHINE-LOCAL` block

- **Hostname / name** — from `$env:COMPUTERNAME` on Windows, `scutil --get ComputerName` on
  macOS.
- **Platform** — OS and shell, as measured: e.g. `Windows 11 / PowerShell + Git Bash` or
  `macOS 26 (Apple silicon) / zsh`. This field is not decorative: the shared sections of the
  core carry per-platform command variants, and this is what tells a later session which one
  is real on this box.
- **Peer machines** — every *other* machine in my set, however many that is. The set is
  currently **`AKASHA`** (Windows dev box), **`MENTAT`** (Windows), and **`STEV`** (Mac mini,
  macOS on Apple silicon) — list all of them except this one, and if the set has grown since
  this runbook was last edited, ask me rather than assuming it is still three. This feeds the
  remote-execution hard stop, so get it right.
- **Repo clone root** — the actual parent directory of the two clones (`c:\wp` on the Windows
  boxes, `~/wp` on STEV — measure it, don't assume).
- **System clock vs. Pacific** — one plain sentence stating what you measured. If local time
  equals Pacific, say so and say **no conversion is needed**. If it is offset, state the
  offset and direction, and that timestamps must be converted before writing to Notion.
- **Clock re-check command** — the one-liner a later session runs to re-measure the clock on
  **this** platform. Replace `<CLOCK-RECHECK-COMMAND>` **together with the backticks around
  it**: the values below are themselves multiple code spans, so substituting *inside* the
  existing backticks produces malformed markdown. On Windows:
  `` `[System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([datetime]::UtcNow, 'Pacific Standard Time')` compared against `Get-Date` ``.
  On macOS: `` `TZ=America/Los_Angeles date` compared against `date` ``.

Keep the `<!-- MACHINE-LOCAL:BEGIN -->` / `<!-- MACHINE-LOCAL:END -->` comments — prompt 2
is re-run whenever the core changes, and those markers are how the block is found.

## Step 4 — Sanity-check the hard stop before writing

Read the `HARD STOP` section you are about to install and confirm, in your own words, that it
binds correctly **on this machine**. It is phrased as *"only the box the session is running
on, whichever that is"* — deliberately **not** as a list of forbidden hostnames, because
"never run commands on MENTAT" would evaporate the moment you are running on MENTAT.

Confirm that under this text: from this box, **every** peer machine is off limits; and from
any one of those peers, this box is equally off limits — however many boxes the set holds,
and whatever OS each of them runs. If the wording does not achieve that, stop and tell me
rather than installing it.

## Step 5 — Write and verify

Write the assembled file to `~/.claude/CLAUDE.md`. If one already exists, **show me a diff
first** — do not silently overwrite.

Then verify. **On Windows (PowerShell):**

```powershell
(Get-Content "$env:USERPROFILE\.claude\CLAUDE.md" | Measure-Object -Line).Lines
Select-String -Path "$env:USERPROFILE\.claude\CLAUDE.md" -Pattern "MACHINE-LOCAL|HARD STOP|<MACHINE-NAME>|<PLATFORM>|<PEER-LIST>|<CLONE-ROOT>|<CLOCK-FACT>|<CLOCK-RECHECK-COMMAND>"
```

**On macOS (zsh/bash):**

```bash
wc -l ~/.claude/CLAUDE.md
grep -n -E "MACHINE-LOCAL|HARD STOP|<MACHINE-NAME>|<PLATFORM>|<PEER-LIST>|<CLONE-ROOT>|<CLOCK-FACT>|<CLOCK-RECHECK-COMMAND>" ~/.claude/CLAUDE.md
```

Expect the two `MACHINE-LOCAL` markers and the `HARD STOP` heading, and nothing else.

**No `<...>` placeholder may survive.** A leftover placeholder means the block was pasted,
not filled.

Diff your result against the core to prove the only changes are inside the machine-local
block (`bash` on every platform — Git Bash on Windows, the system shell on macOS):

```bash
diff <(sed '/MACHINE-LOCAL:BEGIN/,/MACHINE-LOCAL:END/d' ~/.claude/CLAUDE.md) \
     <(sed '/MACHINE-LOCAL:BEGIN/,/MACHINE-LOCAL:END/d' docs/sop/machine-setup/CLAUDE.md.core.md)
```

That diff must be **empty**. If it is not, you edited the core — restore it.

**This check is only meaningful because the core is OS-neutral, and that is the point.** It
used to fail by design on a non-Windows box: the core's shared sections named Windows
junctions and PowerShell, a Mac had to reword them to be correct, and the resulting non-empty
diff could no longer distinguish *correct localization* from *an accidental edit to the core*
— so the one check that catches paraphrasing was dead on exactly the box that most needed it,
and re-running prompt 2 would have clobbered the hand-fixed wording. Since #8 the shared
sections carry both platform variants inline, so **every** box installs byte-identical text
outside the machine-local block and this diff is empty everywhere. If it is ever non-empty,
something is genuinely wrong — do not "fix" it by editing the installed file to match a
platform.

## Step 6 — Report

1. Every measured value, with the command output it came from.
2. The finished machine-local block, quoted.
3. Confirmation the core-vs-installed diff was empty.
4. Whether you overwrote an existing file, and what changed.

Then stop. Verification is prompt 3.
