# 01 — Branch Model (GitFlow)

The default branching model is **GitFlow** (the **Release-train** profile below). The full
ceremony is not always the right weight, so the SOP supports **two profiles**; a repo picks
one in its `CLAUDE.md`.

## Two supported profiles

| Profile | Branches | When to use | Ceremony |
|---|---|---|---|
| **Release-train** *(default)* | `main` + `develop` | Anything with real releases, multiple contributors, or a `develop`→`main` promotion cadence. What the rest of this SOP and `new-repo-bootstrap` assume. | Full: issue → branch → PR → squash-merge into `develop`; releases are `develop`→`main` (see [releases](04-versioning-and-changelog.md#releases)). |
| **Lightweight** | `main` + short-lived branches | Solo / fast-moving / low-release-risk repos, and **doc-only** repos with no build or test surface. | Short branches off `main`; **CI where there's something to run**; **every change lands via a PR**; issues required for bugs, features, and security/data work, **optional for truly trivial edits**. |

- **Default is Release-train** unless a repo's `CLAUDE.md` selects Lightweight. This repo — the
  SOP workbench itself — takes the default: **every change lands through a PR**, with no size
  and no content exception (see the repo `CLAUDE.md`).
- The **universal core** holds in both profiles: resolve the repo from git, protect the
  production branch (`main` never receives direct commits), use short-lived branches,
  require an understandable PR for every change, preserve issue/PR links, and keep
  releases reproducible.

## Permanent branches

| Branch | Role | Rule |
|---|---|---|
| `main` | Production. **Releasable state only.** | Never commit directly. |
| `develop` | Integration branch. | Never commit directly. |

- All work lands via **pull request into `develop`**.
- Releases are **`develop` → `main`** pull requests, tagged `vX.Y.Z`
  (see [versioning](04-versioning-and-changelog.md)).
- **Under Release-train, `develop` is also the *GitHub* default branch** — set at repo creation
  with `gh repo edit "$REPO" --default-branch develop`
  ([bootstrap runbook](runbooks/new-repo-bootstrap.md#9-commit-the-scaffold-and-push-both-branches--the-bootstrap-exception)). The default
  is what PRs target, and it is also **the branch Claude Code on web and mobile cuts each
  session's working branch from**: a repo left defaulting to `main` starts every one of those
  sessions behind the trunk, silently. Under **Lightweight**, `main` *is* the integration branch
  and correctly stays the default.
- **Who may merge into each is a role question, not a courtesy.** `develop` is self-merged by
  the **Maintainer** (or the AI Implementer under their identity); `main` takes the **Admin's**
  approval and nobody else's, enforced by `.github/CODEOWNERS` plus the `main` ruleset — see
  [roles & permissions](09-roles-and-permissions.md).

## Supporting branches

Supporting branches are cut from `develop` and named:

```
prefix/issue-number-kebab-slug
```

**Example:** `feature/42-highlight-yellow`

### Prefixes

| Prefix | Use for |
|---|---|
| `feature/` | New features / enhancements |
| `fix/` | Bug fixes — **use `fix/`, never `bugfix/`** |

> Other GitFlow prefixes (`release/`, `hotfix/`, `chore/`, `test/`, …) may be used with
> their standard meanings when a repo needs them, but the two above are the workhorses.

### Start every branch from an up-to-date integration branch

**Before the first commit on a new working branch, confirm its base is the up-to-date remote
integration branch.** Which branch that is follows the profile: **`origin/develop` under
Release-train**, and **`origin/main` under Lightweight**, which has no `develop` at all. The
commands below show the Release-train case — the default, and the common one; under Lightweight
substitute `main` for `develop` throughout. Cutting the branch is the moment to do it:

```bash
git switch develop && git pull        # Lightweight: git switch main && git pull
git switch -c feature/42-highlight-yellow
```

**On a branch that was already cut for you, rebase before that first commit** — a web or mobile
session branches from the GitHub default without asking, so the base is whatever the default
pointed at:

```bash
git fetch origin && git rebase origin/develop        # Lightweight: git rebase origin/main
```

**If that branch is already on `origin`** — the web/mobile case exactly, since those sessions push
as they go — the rebase rewrites commits the remote already has, so its next push is no longer a
fast-forward. Finish the rebase with:

```bash
git push --force-with-lease
```

**That is routine on your own just-cut working branch, and nowhere else.** `--force-with-lease`
refuses the push if anyone else has added to the branch since you last fetched, which is what
makes it safe here and what distinguishes it from `--force`. It is **never** licence to force-push
a permanent branch or a branch someone else is working on: `main` and `develop` reject
non-fast-forward pushes outright ([the two rulesets](09-roles-and-permissions.md#the-two-rulesets)),
and a shared branch is not rebased in the first place — merge the integration branch into it
instead.

A stale base is invisible while you work: the branch looks clean, the PR diff reads correctly,
and the conflict — or the change quietly reverted by a merge — surfaces only later. This is the
session-start half of making the integration branch the GitHub default (above); the default
decides where an unattended session starts, and this step decides that it started level.

## One issue → one branch → one PR

- Every change is tied to a **GitHub issue**.
- Each issue gets **one branch** and **one PR**.
- **Delete branches after merge.**

### Exceptions (audited, not ad-hoc)

The one-issue-one-branch rule is the default, with two explicit carve-outs so the process
doesn't accrete silent workarounds:

- **Trivial edits** — typo/formatting/comment-only changes with no behavior or interface
  impact may skip the **issue**, never the **PR** — and that holds under **both profiles**.
  Bugs, features, and security/data changes **always** get an issue.
- **Emergency / hotfix** — a production incident may branch `hotfix/…` **from `main`**, ship,
  and file the issue in parallel. It **must back-merge to `develop`** (see the hotfix
  runbook) so `develop` never regresses, and the incident is written up after the fact.

Both carve-outs are **auditable** — **the PR is the record.** If a change needs prioritization
or acceptance tracking, file the issue regardless.

> **Neither profile permits a direct commit to a permanent branch — this is enforced, not
> merely policy.** The `sop-main` and `sop-develop` rulesets are active on **every** repo,
> the `main`-only Lightweight ones included, and both require a pull request; the Admin's
> bypass is `pull_request`-only, so even they cannot push straight to `main`. A direct push
> is rejected with `GH013: … Changes must be made through a pull request`. See
> [the two rulesets](09-roles-and-permissions.md#the-two-rulesets). One audited carve-out
> exists: a **brand-new repo's bootstrap** pushes its initial scaffold with the push that
> *creates* `main` and `develop` — under the org rulesets the gate check exempts a branch
> creation (`do_not_enforce_on_create: true`, #156) and the `pull_request` rule does not apply
> to one; where rulesets are applied per repo, none is installed yet
> ([new-repo bootstrap](runbooks/new-repo-bootstrap.md), §9 then §10). The window closes
> permanently with that push: the branches exist, and every later push is gated. If a repo ever *should*
> take direct commits, that is a change to the ruleset covering it — name the ruleset or
> exemption in the repo's `CLAUDE.md`; never assume none is applied.

## Rationale

The permanent/`develop`-only-via-PR model keeps `main` continuously releasable and gives
every change a reviewable boundary. Consistent branch naming keyed to issue numbers lets
multiple collaborators — human or AI — pick up, cross-reference, and clean up work without
ambiguity.
