---
name: new-repo-bootstrap
description: Bootstrap a new repository's CLAUDE.md, AGENTS.md, and .github/CODEOWNERS from canonical templates so a repo never ends up blank or missing them. Trigger whenever a new repository is being created or initialized — `git init`, `gh repo create`, "new repo", "new project", "set up/scaffold a repository", "start a project from scratch" — or whenever Ry asks to bootstrap, scaffold, or create a CLAUDE.md, an AGENTS.md, or CODEOWNERS for a repo. Trigger even if those files are never mentioned — creating a new repo is itself the trigger. All three are copied verbatim from assets/CLAUDE.md.template, assets/AGENTS.md.template, and assets/CODEOWNERS.template and placeholders are substituted in place — never reconstruct the text from memory.
---

# New Repo Bootstrap — starter `CLAUDE.md`, `AGENTS.md`, and `CODEOWNERS`

When a brand-new repository is created (or the Requester asks to bootstrap/initialize a
repo's agent files), produce three files from the canonical templates:

| File | From | Why it exists |
|---|---|---|
| `CLAUDE.md` (repo root) | `assets/CLAUDE.md.template` | Claude's repo-level contract — the canonical `owner/repo` pin plus what this repo is. |
| `AGENTS.md` (repo root) | `assets/AGENTS.md.template` | Codex's repo-level contract — the same pin, pointing at the global contract in `~/.codex/AGENTS.md` and both SOPs. |
| `.github/CODEOWNERS` | `assets/CODEOWNERS.template` | The half of the Admin `main` gate that lives in the repo (`docs/sop/09-roles-and-permissions.md`). **Never inherited from the org `.github` repo** — a repo without its own file has no code owners at all. |

**A new repo must never end up with a blank or missing `CLAUDE.md`,** and the other two are
part of the same scaffold — see `docs/sop/runbooks/new-repo-bootstrap.md` in
`wolfpackdata/wp-github-sop-public` for the full repo bootstrap this skill sits inside (branches,
merge settings, rulesets, labels, `.github/workflows/`, `CHANGELOG.md`, `.gitattributes`).

**Do not create issue or PR templates in a `wolfpackdata` repo.** They are GitHub *default
community health files*, served to every repo in the org by the `wolfpackdata/.github`
repository, and a local copy silently **shadows** the org default
(`docs/sop/07-sop-cross-links.md`). `CODEOWNERS` is the opposite case — GitHub never inherits
it, so it is created here, per repo, always. A repo **outside** the org inherits nothing and
still needs the templates copied in by hand.

The templates are the source of truth. They are **copied verbatim and placeholders are
filled in**; they are **never** retyped or reconstructed from memory. If a template's text
and this document ever disagree, the template file wins.

## The templates

Relative to this skill, in `assets/`. Their placeholders:

- `<repo-name>` — the repository name (`CLAUDE.md.template`, `AGENTS.md.template`).
- `<owner>` — the GitHub owner/org (`CLAUDE.md.template`, `AGENTS.md.template`).
- `<admin>` — the Admin's GitHub **username** (`CODEOWNERS.template`, the `* @<admin>` line):
  `ryan-wolfpack` for Wolfpack repos. **Never the organization** — `CODEOWNERS` cannot name an
  org (GitHub reports `@wolfpackdata` as an unknown owner) — and never an agent account.
- `<REQUIRED …>` — the `## What this repo is` section in **both** `CLAUDE.md.template` and
  `AGENTS.md.template`. It **must** be replaced with a real description supplied by the
  Requester, and **the same words go in both files**.

## Workflow

### 1. Copy, don't retype
Copy each template into place, then substitute placeholders in the copies. Use a real copy —
do not regenerate template text from memory:

```bash
cp "<skill-dir>/assets/CLAUDE.md.template"    CLAUDE.md
cp "<skill-dir>/assets/AGENTS.md.template"    AGENTS.md
mkdir -p .github && cp "<skill-dir>/assets/CODEOWNERS.template" .github/CODEOWNERS
```

`CODEOWNERS` goes in `.github/`, not the repo root. After copying, edit the copied files to
fill placeholders.

### 2. Resolve `<owner>` and `<repo-name>` from git
Get them from git, never from the folder name:

```bash
gh repo view --json nameWithOwner -q .nameWithOwner   # -> owner/repo
```

- If `gh repo create` was just run, use the `owner/repo` it reported.
- Split the resolved `nameWithOwner` on `/` into `<owner>` and `<repo-name>`.
- **No remote yet?** Do not guess. Ask **the Requester** for the intended `owner/repo`. A
  missing remote is a signal, not a value to invent (mirrors the `github-gitflow`
  resolve-the-repo rule).
- `<admin>` fills `CODEOWNERS`' `* @<admin>` line with the Admin's **username**, never with
  `<owner>` — an organization is not a valid code owner. Resolve it from the business answer
  in step 3: a **Wolfpack repo → `ryan-wolfpack`**; **any other repo that keeps `CODEOWNERS`
  → ask the Requester for the Admin's GitHub username** (the one person who approves `main`).
  Never guess it and never derive it from `<owner>`; if the Requester does not want the gate,
  **delete `.github/CODEOWNERS`** rather than commit a placeholder. **Never add the AI
  Reviewer or any agent account to `CODEOWNERS`** — it reviews, it does not approve as the
  Admin (`docs/sop/09-roles-and-permissions.md`).

### 3. Ask which business the repo belongs to
The templates' **GitHub workflow** and **Notion workspace** sections describe Wolfpack SOPs.
Confirm the repo is actually a Wolfpack repo before keeping them:

- **Owner resolved in step 2 is `wolfpackdata`** → assume Wolfpack; keep both sections in
  both files as-is, keep `CODEOWNERS`, and skip the question.
- **Otherwise, ask:** Wolfpack (`wolfpackdata`) or RML Creative / other?
  - Wolfpack repo → keep everything as-is.
  - Non-Wolfpack repo → ask whether to **remove** the SOP sections or **adapt** them (and
    whether Codex works in this repo at all — if not, skip `AGENTS.md`), **and, if
    `CODEOWNERS` stays, who its Admin is** — the `<admin>` username from step 2, or delete
    the file. **Confirm the wording with the Requester before writing.** Never silently leave
    Wolfpack SOP references in a non-Wolfpack repo.

### 4. Validate the embedded SOP links (Notion link especially)
Both templates embed two SOP cross-links so any session that can see the repo — the mobile
app included — can reach both SOPs: the **GitHub SOP repo**
(`https://github.com/wolfpackdata/wp-github-sop-public`) in the GitHub workflow section, and the
**Notion SOP page** (`https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8`) in the
Notion workspace section.

**Before committing the files, verify the Notion SOP link resolves** (fetch it with the
Notion tools, e.g. `notion-fetch` on the URL):

- **Resolves** → proceed.
- **Broken** → **warn the Requester that the templates' Notion SOP link is dead**, then
  **search the Notion teamspace** for the page (title *Wolfpack Notion SOP*, in the Wolfpack Document
  Hub) to recover the current URL. Embed the recovered URL in **both** files, and fix
  **both** `assets/CLAUDE.md.template` and `assets/AGENTS.md.template` so the next bootstrap
  doesn't inherit the dead link.
- **Not found in the teamspace either** → stop and ask the Requester; never embed a guessed
  URL.

The GitHub link needs no check — GitHub redirects renamed repos. Rule of record:
`docs/sop/07-sop-cross-links.md` in `wolfpackdata/wp-github-sop-public`.

### 5. Fill "What this repo is" from the Requester — into both files
The `## What this repo is` section must come from the Requester — ask in chat for the
one-to-two-line description (what the app is, plus anything the SOP should bend for, e.g.
build/test commands or a workflow exception).

- **Never invent** a description.
- **The same text goes in `CLAUDE.md` and `AGENTS.md`**, word for word. Two agents reading
  two different descriptions of the same repo is exactly the drift these files exist to
  prevent.
- **Never commit** either file with a `<REQUIRED …>` placeholder still present, and never
  commit `.github/CODEOWNERS` with `<admin>` still in it — an unresolved owner line is an
  unknown owner, which is exactly the failure that empties the `main` gate (#72). Grep for
  both before committing:

  ```bash
  grep -n "<REQUIRED" CLAUDE.md AGENTS.md                      # must return nothing
  grep -n "<admin>\|<owner>\|<repo-name>" .github/CODEOWNERS CLAUDE.md AGENTS.md   # must return nothing
  ```

- If the Requester defers ("skip it for now"), leave the placeholder but **explicitly flag
  it as an open TODO** in your reply so it is not forgotten.

### 6. Confirm before commit
Show the Requester the final rendered `CLAUDE.md`, `AGENTS.md`, and `.github/CODEOWNERS`,
then commit them following the `github-gitflow` conventions (Conventional Commit message
with an area scope, correct branch/flow for the repo).

**Also ensure the repo's `.gitignore` carries `.code-review-runs/`** — the AI Reviewer writes
its evidence packs there and they are **never committed** (`docs/sop/10-ai-review.md`,
`docs/sop/runbooks/new-repo-bootstrap.md` §8). There is no template asset for it; append the
line idempotently, creating the file if the repo has none, **before** any `git add` names that
path:

```bash
if grep -qE '^[[:space:]]*\.code-review-runs/?[[:space:]]*$' .gitignore 2>/dev/null; then
  echo ".gitignore already ignores .code-review-runs/"
else
  if [ -s .gitignore ]; then
    [ -n "$(tail -c 1 .gitignore)" ] && printf '\n' >> .gitignore
    printf '\n' >> .gitignore
  fi
  printf '%s\n%s\n' \
    '# Codex review evidence packs (wp-github-sop topic 08) - never committed' \
    '.code-review-runs/' >> .gitignore
fi
```

**Commit ordering in a brand-new repo:** the scaffold — these three files and everything else
the runbook's steps 5–8 create — is committed **before** `main` and `develop` are pushed, and it
rides **the push that creates them** (runbook §2, then §9). That is the only direct push the
repo ever gets: under the org rulesets (state (c), the current state) a branch *creation* is
exempt from the gate check (`do_not_enforce_on_create: true`, #156) and the `pull_request`
rule does not apply to one, while a second push to the same branch is an ordinary push to a
protected branch and is rejected — so pushing an empty `main`/`develop` first and the scaffold
afterwards deadlocks. Where rulesets are applied per repo instead, they go on after the push
(§10). Use an area-scoped message, e.g. `chore(setup): bootstrap repo to the Wolfpack GitHub
SOP`. In a repo whose branches **already exist** (the retroactive case below), branch and open
a PR instead — never try to push straight to a protected branch, and never disable an org
ruleset to get a push through.

## Edge cases

- **Repo already has a `CLAUDE.md` or `AGENTS.md`.** Do **not** overwrite it. Show a
  diff-style comparison between the existing file and what the template would produce, and
  ask the Requester how to proceed (merge in missing sections, replace, or leave as-is).
- **Repo already has a `.github/CODEOWNERS`.** Do not overwrite. Show it, and flag any owner
  that is an agent account — if one is listed, say so: that entry defeats the
  `main` gate.
- **Bootstrapping retroactively in an existing (non-new) repo.** Same workflow applies —
  steps 2–6 are unchanged. The repo being pre-existing does not change how `<owner>`,
  `<repo-name>`, `<admin>`, the business question, or the description are resolved.

## Why the templates are thin

The per-repo `CLAUDE.md` and `AGENTS.md` deliberately do **not** restate the GitHub or Notion
SOPs — those already load every session via the global `~/.claude/CLAUDE.md` /
`~/.codex/AGENTS.md` and the skills. Copying an SOP into each repo creates drift, and because
a per-repo file *wins* over the global one where they conflict, a stale copy would silently
override the good one. (Codex also truncates instruction files past `project_doc_max_bytes`
with no warning, so a fat `AGENTS.md` loses its tail silently.) Each file's unique value is
the **repo pin** (canonical `owner/repo`) plus the repo-specific **"What this repo is"**
section. The one allowed exception is **`## Secrets — 1Password`** (#188): a repo-wide
operational rule kept as a few-line **pointer** to topic 09 § Secrets, not a copy, because
it must reach sessions that never load the global file (mobile, cloud, other users, Codex).
Keep it in both files for a Wolfpack repo; for a non-Wolfpack repo, step 3's remove-or-adapt
question covers it too.
