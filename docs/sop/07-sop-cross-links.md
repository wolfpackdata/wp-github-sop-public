# SOP Cross-Links — Every Repo Points at Both SOPs

Every Wolfpack repository must make **both** standing SOPs reachable from inside the repo
itself, so any session that can see the repo — including the **GitHub mobile app**, which
cannot hold the SOPs in context or read `~/.claude/` — can be pointed at them instead of
having them re-read or re-explained each time.

## The two pointers

| SOP | Canonical location | Link to embed |
|---|---|---|
| **GitHub SOP** | the `wolfpackdata/wp-github-sop-public` repo | <https://github.com/wolfpackdata/wp-github-sop-public> |
| **Notion SOP** | the "Wolfpack Notion SOP" page in the Wolfpack Document Hub | <https://app.notion.com/p/39dc70e5c7b481078ab8e2f2de4603b8> |

## The rules

1. **Every new repo embeds a link to the Notion SOP page** at creation — in the `README.md`
   and/or the root `CLAUDE.md`. The `new-repo-bootstrap` runbook and skill apply this
   automatically via the canonical `CLAUDE.md` template; it is not a by-hand step.
2. **Every repo's `CLAUDE.md` carries a GitHub SOP pointer** — a live link to
   `wolfpackdata/wp-github-sop-public` in its GitHub-workflow section, so a git-related session can
   be pointed at the SOP repo efficiently instead of re-reading the full SOP each chat.
3. **Pointers are links, not copies.** Never paste SOP content into a repo — a stale copy
   in a per-repo `CLAUDE.md` *wins* over the real SOP where they conflict, which is exactly
   the drift these links exist to prevent.

## Link validation — check before relying, recover when dead

A Notion URL can go stale (page moved, workspace re-homed). **Before relying on an embedded
Notion SOP link** — embedding it in a new repo, or following it as standing instructions —
verify it resolves (e.g. `notion-fetch` on the URL):

- **Resolves** → proceed.
- **Broken** → **warn the Requester that the embedded link is dead**, then **search the Notion
  teamspace** for the page (title: *Wolfpack Notion SOP*, in the Wolfpack Document Hub) to
  recover the current URL. Use the recovered URL for the session, and fix the stale link —
  in the repo file at hand and in the `new-repo-bootstrap` template if it carries the same
  dead URL.
- **Not found in the teamspace either** → stop and ask the Requester; never substitute a guessed page.

The GitHub SOP pointer needs no such ceremony — it is a plain GitHub repo URL; if
`wolfpackdata/wp-github-sop-public` ever moves, GitHub redirects renamed repos automatically.

### Internal references — checked by script, not by clicking

The rules above cover the two *outbound* pointers. A repo's *internal* links — one doc citing
another, or citing a heading inside it — break by a different mechanism: **a rename**. Moving a
file or retitling a section leaves every link to it reading perfectly and pointing nowhere, and
nothing fails until someone clicks. In this repo, [`scripts/docs-link-check.sh`](../../scripts/docs-link-check.sh)
is that check — read-only, no network, every tracked `*.md` file:

```bash
scripts/docs-link-check.sh                                    # silent + exit 0 when clean
scripts/docs-link-check.sh --anchors docs/sop/runbooks/release.md   # slugs for one file
```

**Run it before merging any PR that renames a heading or moves a file**, and use `--anchors` to
read the new slug off the file rather than guessing at it — that guess is what produced #50.

## Where each pointer lives

- **New repos:** both pointers arrive via the `new-repo-bootstrap` `CLAUDE.md` template
  (see the [runbook](runbooks/new-repo-bootstrap.md), step 6) — the GitHub SOP link in the
  "GitHub workflow" section, the Notion SOP link (with the recovery instruction above) in
  the "Notion workspace" section.
- **Existing repos:** retrofit the same two links into the corresponding sections of the
  existing `CLAUDE.md` the next time it is touched; don't restructure the file for it.
- **The global `~/.claude/CLAUDE.md`** references the same two canonical URLs, so local
  sessions and in-repo pointers name identical destinations.

## Inherited from the org — the `wolfpackdata/.github` repo

The two pointers above travel **by link**, because a copy would go stale. A second class of
shared file travels a different way — **by inheritance**, from a repository literally named
[`wolfpackdata/.github`](https://github.com/wolfpackdata/.github). GitHub serves that repo's
*default community health files* to every repository in the organization that does not carry
its own, so the SOP's issue forms and PR template reach a repo **without any script installing
them**.

### What is inherited, and what is not

| File | Inherited from `wolfpackdata/.github`? | Where it lives |
|---|---|---|
| `.github/ISSUE_TEMPLATE/{bug,enhancement,documentation}.yml` | **Yes** | the org repo only |
| `.github/ISSUE_TEMPLATE/config.yml` | **Yes** | the org repo only |
| `.github/PULL_REQUEST_TEMPLATE.md` | **Yes** | the org repo only |
| **`.github/CODEOWNERS`** | **No — never** | **every repo, always** |
| `.github/workflows/*` | **No** | every repo |
| `CLAUDE.md` / `AGENTS.md` | **No** | every repo |

**`CODEOWNERS` is not one of GitHub's default community health files.** It is not inherited,
there is no org-level equivalent, and a repo without its own file has **no code owners at all**
— which silently empties the `main` gate that [roles & permissions](09-roles-and-permissions.md)
depends on. It stays per-repo, it is still installed by
[`retrofit-repo.sh`](../../scripts/retrofit-repo.sh) and by the
[bootstrap runbook](runbooks/new-repo-bootstrap.md), and the copy inside `wolfpackdata/.github`
governs that repo alone. Do not "finish the job" by moving it.

### Three facts that are easy to get wrong

1. **A repo's own template shadows the org default, silently.** GitHub's rule: *"if a repository
   defines valid issue templates or issue template configuration in its own
   `.github/ISSUE_TEMPLATE` folder, none of the contents of the default `.github/ISSUE_TEMPLATE`
   folder will be used."* So a repo that still carries a local copy is not inheriting anything,
   and a stale local copy **wins** over the good org one — the same failure mode rule 3 above
   describes for SOP text.
2. **Issue forms must live in `.github/ISSUE_TEMPLATE/` inside the org repo**, not in its root.
   Other community health files may sit in the root, `.github/`, or `docs/`; issue templates and
   their `config.yml` may not
   ([GitHub docs](https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/creating-a-default-community-health-file)).
   The layout therefore mirrors this repo's `.github/` exactly.
3. **GitHub serves the defaults from that repo's *default branch*, which is `develop`.** GitHub
   does not document which branch it reads, so it was measured (2026-09-03): with a temporary
   `CONTRIBUTING.md` on `wolfpackdata/.github@develop`,
   `gh api repos/wolfpackdata/<r>/community/profile --jq .files.contributing.html_url` returned
   `https://github.com/wolfpackdata/.github/blob/develop/CONTRIBUTING.md` on private and public
   repos alike — null before that merge, null again after the probe was removed. **Never flip
   `wolfpackdata/.github`'s default branch to `main`**: it would empty the org's inherited
   templates with no error anywhere.

### The canonical copy is still here

`wolfpackdata/.github`'s templates are a **byte-identical mirror** of this repo's
[`.github/`](../../.github). This repo remains the source: change a form here, and the org repo
receives it as a byte-identical fan-out under
[topic 10's carve-out](10-ai-review.md#the-byte-identical-fan-out-carve-out), never as an
independent edit. Verify with equal git blob ids, or `cmp` on the committed content:

```bash
git show origin/develop:.github/ISSUE_TEMPLATE/bug.yml | sha256sum      # in wp-github-sop
git show origin/develop:.github/ISSUE_TEMPLATE/bug.yml | sha256sum      # in .github
```

### Existing repos still carry local copies

All **36** repos in the org were retrofitted with local templates before the org repo existed,
so today **none of them is actually inheriting**. **They stay that way.** Removing those copies
would be a fleet write, and the Admin has ruled that it is not happening: *"no separate fan-out
to remove the 34 repos' shadowing issue/PR templates"* (2026-09-03). So this section describes
the mechanism that is **in place and proven**, serving **new** repos from here on — the existing
fleet keeps the local copies it has, and `scripts/retrofit-repo.sh` deliberately leaves them
alone.

**That state is measured, not remembered.** [`scripts/sop-audit.sh`](../../scripts/sop-audit.sh)'s
**Templates** column reads `shadowing: <paths>` for every repo carrying local copies, `inherited`
for one that is not, and `source` for the two repos whose copies *are* the canonical set
(`wp-github-sop` and `.github`). Only `inherited` and `source` are **clean**, but under the ruling
above `shadowing:` is **informational** and never drift — a reported fact about which way round
each repo is, and still the guard that a repo which *is* inheriting cannot quietly reintroduce a
local form without the column saying so
([the weekly fleet audit](09-roles-and-permissions.md#the-weekly-fleet-audit--what-counts-as-drift)).
