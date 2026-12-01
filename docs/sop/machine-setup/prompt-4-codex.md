# Prompt 4 — Wire up Codex

Run in a Claude Code session **rooted in the `wp-codex-init` clone** on the new machine, after
prompts 1–3. Everything below the line is the prompt.

---

This box now also runs **Codex** alongside Claude Code. Wire it up on **this machine only**.

Unlike prompts 1–3, this step is **not** procedure duplicated here — `wp-codex-init` and
`wp-codex-sop` already carry it, and copying their steps into this repo is exactly the kind of
copy that rots while the source moves on. This prompt is a **pointer**: follow the source, then
report back.

## Step 1 — Confirm the four clones

Preflight step 4 (Codex leg) should already have `wp-codex-init` and `wp-codex-sop` cloned
beside `wp-github-sop` and `wp-notion-team`. If either is missing, stop and say so — don't
clone it yourself from inside this prompt, since the paths belong to preflight's checklist.

## Step 2 — Run the quick start, in order — skipping what preflight already did

Open `wp-codex-init/README.md` — the clone beside this repo, or
[its GitHub page](https://github.com/wolfpackdata/wp-codex-init-public#readme) if this box's clone is
elsewhere — for the **Quick start on a fresh machine** section. **Skip its four leading
`git clone` lines** — preflight step 4 already cloned all four repos, possibly to a different
location than the README's example paths, and re-cloning on top of an existing directory fails
or silently produces a second, unlinked copy. Starting from the first installer line, run the
rest top to bottom, exactly as written there, in the order it gives, with the AI-Reviewer PAT
step inserted where the profile that names its destination first exists:

1. `Install-CodexShims.ps1` (from `wp-codex-init`). Open a **new terminal** afterward — PATH is
   read at process start, so the shims won't resolve in this one.
2. `Install-CodexProfiles.ps1` (from `wp-codex-init`).
3. **Now, not before:** install the AI Reviewer's PAT — `Install-ReviewerToken.ps1` (from
   `wp-codex-init`), pasting the value preflight step 6 had you get ready. This has to come
   after step 2: the installer reads its destination config directory out of the `review`
   profile step 2 just wrote, so running it any earlier has nothing to read and fails. The
   token is never a script argument — paste it when the prompt asks.
4. `Install-CodexMcp.ps1` (from `wp-codex-init`).
5. Sign the **default** browser in to Notion as `main@wolfstrategyllc.com` before the next
   step — Codex's OAuth flow opens the OS default browser, unlike Claude's `--no-browser`
   login, so there is no window-picking step to save you here. If `ryan@` is signed in in that
   same browser, sign out of it first.
6. `Install-CodexMcp.ps1 -Login` (from `wp-codex-init`).
7. `Sync-CodexAgents.ps1`, `Link-CodexSkills.ps1` (from `wp-codex-sop`).

Do not paraphrase or re-derive these commands — read them from the README at run time, since
that is the copy that stays current. The only departures from its literal quick-start block are
listed above: skip the clone lines (already done), and insert the PAT install right after the
profiles — the quick start's own snippet doesn't show that script at all, since it documents
first-run setup generically rather than this repo's per-box reviewer credential.

## Step 3 — Verify, and paste the output here

From `wp-codex-init`:

```powershell
.\scripts\Verify-CodexSetup.ps1
```

Paste the **actual console output** — every `[ OK ]` / `[WARN]` / `[FAIL]` line and the final
summary — rather than a summary in your own words. This script is the one place the whole
setup is proven at once (CLI, MCP registration, the Notion identity, instruction files, the
shared GitHub skill junctions, the reviewer's sandboxed GitHub access), and a paraphrase can
silently drop the one line that mattered.

If anything reports `[FAIL]`, stop there and report it — do not work around it or re-run with
flags not shown above.

## Step 4 — Report

1. The `Verify-CodexSetup.ps1` output, pasted verbatim.
2. Whether every check passed, and if not, which failed and the fix line it printed.
3. Confirm the Notion identity check (`fetch self`) came back as Main
   (`main@wolfstrategyllc.com`, `39cd872b-594c-817a-8412-00023f0d7dc8`) — never Ryan.
4. Anything that surprised you against this pointer's expectations.
