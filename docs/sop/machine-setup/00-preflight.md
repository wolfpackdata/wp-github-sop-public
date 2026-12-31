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

### 3a. Make git follow `gh`, and check git's own stored credential (permanent)

`gh auth status` says which account **`gh`** uses. It says nothing about **git's** own
credential store — Git Credential Manager on Windows, Keychain on macOS — which answers every
HTTPS `git push`. The two can drift apart: `gh` resolves to `ryan-wolfpack` while git holds a
different account for github.com, and then every push authenticates as that account. When that
account is the triage-only reviewer, the push fails with
`403 Write access to repository not granted` (#206).

Point git at `gh`'s login, so there is one credential for github.com and nothing to drift:

```
gh auth setup-git
```

Then check that git's own store holds no reviewer entry.

**PowerShell (Windows, Git Credential Manager):**

```powershell
git credential-manager github list
```

The output must not include `main-wolfpack`. If it does, remove that one entry with
`git credential-manager github logout main-wolfpack`.

**zsh/bash (macOS, Keychain):**

```bash
security find-internet-password -s github.com -a main-wolfpack
```

This must fail with `The specified item could not be found in the keychain.` If it finds an
entry instead, delete that one entry with
`security delete-internet-password -s github.com -a main-wolfpack`.

Finally, prove a push authenticates as you. Run this from a clone made in step 4 (come back to
it after step 4 on a new box). It is a dry run, so nothing is pushed:

```
git -C <path>/wp-github-sop push --dry-run origin develop
```

It must end in `Everything up-to-date` (or list what it would push). A `403` here means git is
still using the wrong account.

### 3b. The reviewer's identity (interim, Codex boxes only)

> **Interim.** This check and the reviewer config directory it reads go away when the
> `main-wolfpack` reviewer credential is retired at cutover (wolfpackdata/private-repo#5, plan row
> 11). Step 3a stays.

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

**The reviewer's config must hold only the reviewer.** It can resolve to `main-wolfpack` and
still hold tokens for other accounts, the Admin's included, and the sandboxed reviewer could
then switch to them. List every account it holds:

**PowerShell:**

```powershell
$env:GH_CONFIG_DIR = "$HOME\.codex\gh-reviewer"; gh auth status; Remove-Item Env:\GH_CONFIG_DIR
```

**zsh/bash:**

```bash
GH_CONFIG_DIR=~/.codex/gh-reviewer gh auth status
```

It must list **only** `main-wolfpack`. If another account appears, remove that account's block
from `hosts.yml` in the reviewer's config directory **by editing the file**. Do **not** run
`gh auth logout -u <your login>` under the reviewer config: your login's token lives in the
system keyring, which both configs share, so that logout also deletes the token your own `gh`
uses.

**Close the PowerShell checks with a standalone reset.** If the trailing
`Remove-Item Env:\GH_CONFIG_DIR` in a one-liner above does not run (a double paste, or an
earlier command that failed), the shell stays pointed at the reviewer and every later `gh`
command acts as `main-wolfpack`. So finish with these two commands on their own lines:

```powershell
Remove-Item Env:\GH_CONFIG_DIR -ErrorAction SilentlyContinue
gh api user --jq .login
```

The second must print `ryan-wolfpack`. (The zsh/bash form sets the variable for one command
only, so it cannot leak.)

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
- [ ] `gh auth setup-git` run; git's credential store (Credential Manager / Keychain) holds no
      `main-wolfpack` entry; `git push --dry-run origin develop` from a clone succeeds (step 3a)
- [ ] `wp-github-sop` cloned, on `develop`, current
- [ ] `wp-notion-team` cloned, on `develop`, current
- [ ] A browser window signed in to Notion as `main@` (incognito optional)
- [ ] **Codex leg, if this box runs Codex:** Codex installed and signed in; `wp-codex-init` +
      `wp-codex-sop` cloned, on `develop`, current; the **default** browser signed in to Notion
      as `main@`; the reviewer PAT **value** on hand (installed later, in prompt 4 — not now)
- [ ] **Codex leg, interim until the reviewer credential is retired, after prompt 4:** the
      reviewer config resolves to `main-wolfpack` and `gh auth status` under it lists **only**
      `main-wolfpack` (extra accounts removed by editing `hosts.yml`, never by `gh auth logout`);
      the standalone `Remove-Item Env:\GH_CONFIG_DIR` + `gh api user --jq .login` prints
      `ryan-wolfpack` (step 3b)

Then start [`prompt-1-wire-up.md`](prompt-1-wire-up.md), and — if this box runs Codex —
[`prompt-4-codex.md`](prompt-4-codex.md) after prompt 3.
