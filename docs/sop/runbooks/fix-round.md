# Runbook — Multi-Agent Fix/Update Round

The end-to-end procedure for running a batch of issues as a single **multi-agent
fix/update round** — the unit that **triggers** a version bump, with the **highest-impact
change in the round sizing** it (major / minor / patch — not automatically a patch). Pieces
of this live across the SOP ([branches](../01-branch-model.md),
[commits & PRs](../02-commits-and-prs.md), [issues & labels](../03-issues-and-labels.md),
[versioning](../04-versioning-and-changelog.md),
[roles & permissions](../09-roles-and-permissions.md)); this is the single stitched-together
flow.

> Set the repo once (resolve it from git, don't guess — see
> [repo resolution](../06-repo-resolution.md)):
>
> ```bash
> REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
> ```

## 1. Assemble the round

- **The Maintainer sets the round boundary** — which issues run together. It is never
  automatic.
- Each item is a **GitHub issue**, classified with a label on creation
  (`bug` / `enhancement` / `documentation`, `critical` if it blocks a core workflow).
- Confirm the true backlog: `gh issue list -R "$REPO" --search "is:open -label:fixed-on-develop"`.

## 2. Work each issue — one issue → one branch → one PR

For every issue `#N` in the round (agents may run these in parallel):

```bash
git switch develop && git pull
git switch -c fix/N-kebab-slug         # feature/ for enhancements; fix/ for bugs

# … implement the change …

# Verify locally — this complements CI where the repo has something to run, it doesn't
# replace it. Run the repo's full suites.
# (e.g. pytest / npm run build / npm run test / npm run e2e — whatever the repo defines)

git push -u origin fix/N-kebab-slug
gh pr create -R "$REPO" --base develop --title "fix(scope): …" --body "$(cat <<'BODY'
Refs #N

## Risk tier
low        <!-- or: risk-tiered → AI review required; add --label needs-ai-review to this command -->

## Acceptance criteria met
- [x] <criterion, copied from the issue> — <evidence>

## Local verification results
<commands + results>

## Review handoff
not requested — low risk
<!-- when a review ran: Run id · Reviewed SHA · Findings: P0 _ · P1 _ · P2 _ · P3 _ · Dispositions -->
BODY
)"
```

- **Reference the issue plainly** (`Refs #N`) — **never** `Closes/Fixes/Resolves`. The
  `fix/N-kebab-slug` branch is what marks #N as
  [delivered](../03-issues-and-labels.md#what-a-merged-pr-delivers); the `Refs` line is a
  citation and labels nothing. When the PR delivers more than its branch's issue, add one
  `Delivers:` line listing **every** delivered issue, the branch's own included
  (`Delivers: #N, #M`) — the line replaces the branch number, it does not add to it.
- Paste real verification results in the PR body (the PR template has the block).
- **The body follows the [PR template](../../../.github/PULL_REQUEST_TEMPLATE.md)** —
  the title carries the summary; the body carries plain refs, risk tier, acceptance criteria met, local verification, review handoff
  ([commits & PRs](../02-commits-and-prs.md)). The title's **scope** is the issue's *Affected
  area* when it names one ([issues & labels](../03-issues-and-labels.md#anatomy-of-a-reviewable-issue)).
- **If the PR is risk-tiered** — auth, data migration, security, release tooling, CI or
  rulesets, or the SOP/skills other agents obey ([AI review](../10-ai-review.md)) — **get
  the AI review before merging it**, and do not merge with an open P0 or P1:

  ```bash
  # Label it in the `gh pr create` above (`--label needs-ai-review`): Codex reviews on open.
  # Already open without the label? Add it and ask for the review:
  gh pr edit -R "$REPO" <PR> --add-label needs-ai-review
  gh pr comment -R "$REPO" <PR> --body "@codex review"
  # … answer every finding, push, then after EVERY push:
  gh pr comment -R "$REPO" <PR> --body "@codex review"
  # Merge when `needs-ai-review must be clear` is green — see ai-review.md. You never remove
  # the label.
  ```

  Everywhere else the review is advisory — request it when the diff is large or the
  implementer is unsure. An **Admin override with a stated reason in the PR** is the only
  way a risk-tiered PR merges without one.

### Merge and label

```bash
gh pr merge -R "$REPO" <PR> --squash --delete-branch
gh issue edit N -R "$REPO" --add-label fixed-on-develop
```

- **Squash-merge into `develop`**, delete the branch. The merge is the **Maintainer's**
  (or the AI Implementer's, under that human's identity) — `develop` needs no pre-merge
  approval.
- **Immediately** add `fixed-on-develop` to every issue the PR
  [delivered](../03-issues-and-labels.md#what-a-merged-pr-delivers) — the issue in its
  `prefix/N-slug` branch, or the ones its `Delivers:` lines name; a `Refs #N` labels nothing.
  `fixed-on-develop.yml` does it where installed; by hand where not. This upholds
  the invariant (merged ⇒ labeled or closed). Do **not** close the issue; the issue's
  **Reporter** verifies it, with the **Admin** as fallback.

## 3. Write the round report

When **all** the round's PRs are merged, copy
[`reports/TEMPLATE.md`](../reports/TEMPLATE.md) to `vX.Y.Z-report.md` (repo-specific
location per its `CLAUDE.md`) and fill in issues, PRs, and verification results. The round
is **version-complete** only once every PR is merged **and** this report is written.

## 4. Confirm the bump with the Admin

> **Never bump without the Admin's explicit confirmation.**

Present the round (issues, PRs, proposed `vX.Y.Z`) and **ask**. The Admin may fold more
issues into the current version instead of closing the round.

## 5. Bump — one PR, every version string + `CHANGELOG.md`

Once confirmed, a **single** PR updates, together:

- **Every version string the project carries** (manifest/package files, displayed app
  version — see the repo's `CLAUDE.md` for exact locations).
- The root **`CHANGELOG.md`**: a new `vX.Y.Z` section, dated, newest first, entries grouped
  Added / Changed / Fixed with `#N` refs, **linking** the round report.

```bash
git switch -c chore/bump-vX.Y.Z develop
# … edit version strings + CHANGELOG …
git commit -am "chore(release): vX.Y.Z"
git push -u origin chore/bump-vX.Y.Z
gh pr create -R "$REPO" --base develop --title "chore(release): vX.Y.Z" --body "Refs #… — round bump."
gh pr merge -R "$REPO" <PR> --squash --delete-branch
```

## 6. Tag the merge commit on `develop`

```bash
git switch develop && git pull
git tag vX.Y.Z
git push origin vX.Y.Z
```

The tag marks **what was delivered** on `develop`; verification status stays with the
`fixed-on-develop` labels. (Releasing `develop` → `main` is a separate step — see the
[release runbook](release.md).)

## Checklist

- [ ] Round boundary set by the **Maintainer**; every item is a labeled issue.
- [ ] Each issue → its own `fix/` or `feature/` branch → one PR into `develop`.
- [ ] PRs reference issues with `#N` / `Refs #N` (no closing keywords), each on a
      `prefix/N-slug` branch or with a `Delivers:` line for what it fixes; verification pasted.
- [ ] Every **risk-tiered** PR in the round carried `needs-ai-review`, got its AI review
      before merge, and merged with **no open P0/P1** (or a written Admin override).
- [ ] All PRs squash-merged; branches deleted; every issue labeled `fixed-on-develop`.
- [ ] Round report written from the template, its *Runbooks exercised* line filled in — the
      [release gate](release.md) reads it.
- [ ] Bump **confirmed by the Admin**, sized by the round's highest-impact change.
- [ ] One PR bumps every version string + `CHANGELOG.md` (linking the report).
- [ ] Merge commit tagged `vX.Y.Z` on `develop`.
