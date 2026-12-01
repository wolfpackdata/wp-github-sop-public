# 00 — Preflight (human only)

Do these on the new machine before pasting any prompt. Claude cannot do them for you —
they need a browser, credentials, or an install.

Batched deliberately: get through all of it once, then the prompts run without interruption —
prompts 1–3 for Claude, plus prompt 4 if this box also runs Codex (step 6).

## 1. Claude Code installed and logged in

Install Claude Code, launch it, and sign in with `ryan@wolfstrategyllc.com`.

> **Do not copy `~/.claude/.credentials.json` from the other machine.** It is an auth token,
> it is machine-bound, and copying it is how you get a session that half-works.

## 2. Git identity

Same in either shell — PowerShell on the Windows boxes, zsh on the Mac:

```
git config --global user.name  "Ryan"
git config --global user.email "ryan@wolfstrategyllc.com"
```

## 3. GitHub CLI authenticated

```
gh auth login          # HTTPS, authenticate via browser
gh auth status         # must show your own login (ryan-wolfpack); the repos live in the wolfpackdata org
```

The whole SOP depends on `gh` resolving repos. If this is not working, nothing downstream
will. On macOS, install it first — `brew install gh` (and make sure Homebrew is on the login
shell's `PATH`, or `gh` will be missing from exactly the shell Claude uses).

If this box also runs Codex, the AI Reviewer's identity resolves the same way from its own
config directory — but not yet: `Install-ReviewerToken.ps1` needs the `review` profile
installed first, which is a prompt 4 step (step 6 below), so this check isn't runnable until
partway through prompt 4. Once it is, use this box's own shell — the two shells need different
syntax, since a POSIX inline assignment is not valid PowerShell:

**PowerShell:**

```powershell
$env:GH_CONFIG_DIR = "$HOME\.codex\gh-reviewer"; gh api user --jq .login; Remove-Item Env:\GH_CONFIG_DIR
```

**zsh/bash:**

```bash
GH_CONFIG_DIR=~/.codex/gh-reviewer gh api user --jq .login
```

Both must print `main-wolfpack`. Two accounts, two config directories, checked the same way —
that pairing is the whole point: `ryan-wolfpack` is you, `main-wolfpack` is the reviewer, and
neither check should ever return the other's login.

## 4. Repos cloned

Always:

```
git clone https://github.com/wolfpackdata/wp-github-sop-public.git
git clone https://github.com/wolfpackdata/wp-notion-team-public.git
```

If this box also runs Codex (step 6), clone its two repos beside them:

```
git clone https://github.com/wolfpackdata/wp-codex-init-public.git
git clone https://github.com/wolfpackdata/wp-codex-sop-public.git
```

Clone them wherever you like — the prompts discover the paths rather than assuming one
(`c:\wp` on the Windows boxes, `~/wp` on the Mac). Note where they land; prompt 1 asks.

Confirm each is on `develop` and current (use this box's own path separator):

```
git -C <path>/wp-github-sop  status -sb
git -C <path>/wp-notion-team status -sb
git -C <path>/wp-codex-init  status -sb   # Codex leg only
git -C <path>/wp-codex-sop   status -sb   # Codex leg only
```

Every clone must show `## develop...origin/develop` with nothing behind. **A stale clone means
stale skills** — the failure this whole setup exists to prevent, and it is the same failure
whether the skills are Claude's or Codex's.

## 5. Notion sign-in as Main

Sign in to Notion as **`main@wolfstrategyllc.com`** — *not* `ryan@` — in a browser window you
can get back to, and leave it open. Prompt 3 authorizes the MCP connector against it.

Authorizing as `ryan@` succeeds silently and mis-attributes everything Claude subsequently
writes, so the window that receives the OAuth flow has to be Main's. Prompt 3 uses
`claude mcp login notion --no-browser`, which prints the authorization URL for you to paste
rather than opening one — so **any** window signed in as Main will do; an incognito window is
optional. (It is worth knowing why the old instruction insisted on incognito: an auto-opened
link goes to the OS *default* browser profile, and if `ryan@` is signed in there, that is what
gets bound.)

**If this box also runs Codex, "any window" is not enough for it.** Codex's own OAuth flow
opens the OS **default** browser directly — there is no `--no-browser` step to hand you a URL
to paste into a window of your choosing. So before prompt 4, make sure the **default** browser
itself (not just some window) is signed in to Notion as `main@`, or sign `ryan@` out of it
first. This is the same trap Claude's `--no-browser` login exists to route around; Codex just
doesn't have that escape hatch yet.

## 6. Codex leg (skip if this box doesn't run Codex)

- **Codex desktop or CLI installed and signed in** — `wp-codex-init`'s README, "Install and
  paths," has the details; this preflight only gates on it being done.
- **`wp-codex-init` and `wp-codex-sop` cloned** beside the other two repos — folded into
  step 4 above.
- **Have the AI Reviewer's PAT value ready to paste** — a separate credential from your own
  `gh` login, belonging to the `main-wolfpack` account; see the Codex-GitHub-SOP
  reviewer-account task if you don't have it yet. **Do not install it now.**
  `Install-ReviewerToken.ps1` is a prompt 4 step, run *after* `Install-CodexProfiles.ps1` —
  it reads the destination config directory out of the installed `review` profile, so running
  it any earlier has nothing to read and fails. One PAT per box, in `~/.codex/gh-reviewer/`,
  never copied from another machine, never pasted as a script argument. Verified by the
  `GH_CONFIG_DIR` check in step 3 above, once prompt 4 has installed it.

## Checklist

- [ ] Claude Code installed, signed in, **credentials not copied**
- [ ] `git config` name + email set
- [ ] `gh auth status` clean, shows your login (`ryan-wolfpack`); `gh api orgs/wolfpackdata` returns the org
- [ ] `wp-github-sop` cloned, on `develop`, current
- [ ] `wp-notion-team` cloned, on `develop`, current
- [ ] A browser window signed in to Notion as `main@` (incognito optional)
- [ ] **Codex leg, if this box runs Codex:** Codex installed and signed in; `wp-codex-init` +
      `wp-codex-sop` cloned, on `develop`, current; the **default** browser signed in to Notion
      as `main@`; the reviewer PAT **value** on hand (installed later, in prompt 4 — not now)

Then start [`prompt-1-wire-up.md`](prompt-1-wire-up.md), and — if this box runs Codex —
[`prompt-4-codex.md`](prompt-4-codex.md) after prompt 3.
