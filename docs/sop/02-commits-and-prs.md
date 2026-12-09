# 02 — Commits & Pull Requests

## Commit messages — Conventional Commits with an area scope

Every commit follows [Conventional Commits](https://www.conventionalcommits.org/) and
**includes an area scope**:

```
type(scope): summary
```

**Examples:**

- `feat(matrix): add row-highlight toggle`
- `fix(compare): correct off-by-one in diff range`
- `test(e2e): cover the export flow`

The scope names the area of the codebase touched. Common types: `feat`, `fix`, `test`,
`docs`, `chore`, `refactor`.

**The scope comes from the issue's *Affected area*** when the issue names one — that field
exists so the issue, the branch, and the commits agree on what was touched
([issues & labels](03-issues-and-labels.md#anatomy-of-a-reviewable-issue)). When the issue
leaves it blank, use the area the commit actually touches.

## Pull requests

- PRs **squash-merge into `develop`**. (One squashed commit per PR keeps `develop`'s
  history one-line-per-change.)
- Reference issues **plainly** in the PR body — `#N` or `Refs #N`. A reference is a
  citation; which issue the PR *delivers* is its branch number or a `Delivers: #N` line
  ([what a merged PR delivers](03-issues-and-labels.md#what-a-merged-pr-delivers)).
  **Never use closing keywords** (`Closes` / `Fixes` / `Resolves #N`); see
  [issue lifecycle](03-issues-and-labels.md) for why. **The title, the body and the commit
  messages all count, not only the diff.** GitHub reads closing keywords in the PR body, and
  the body is not part of the reviewed diff: PR #141's description used one against #119 in
  ordinary prose, and when #141 squash-merged GitHub closed #119 under the human's login, though
  the diff, the commit and both reviews were clean (#144). The AI-review gate now
  [fails on a closing keyword](10-ai-review.md#a-closing-keyword-fails-the-gate) in the title,
  the body or (on a default-branch base) a commit message, including one inside a code span or
  a quote. Write an example as `#N`.
- **The PR body carries six things**, in the order the
  [PR template](../../.github/PULL_REQUEST_TEMPLATE.md) lays them out. That template is the
  canonical copy; every other repo in the org receives it **by inheritance** from
  `wolfpackdata/.github` rather than carrying its own
  ([SOP cross-links](07-sop-cross-links.md#inherited-from-the-org--the-wolfpackdatagithub-repo)):

  1. **Summary** — what changed and why, in a sentence or two.
  2. **Related issues** — nothing when the `prefix/N-slug` branch names exactly the issue
     delivered; otherwise one `Delivers:` line listing **every** delivered issue, the branch's
     own included (`Delivers: #N, #M` — it replaces the branch number, it does not add to it),
     and plain refs (`Refs #N`) for anything it only cites;
     never closing keywords ([what a merged PR delivers](03-issues-and-labels.md#what-a-merged-pr-delivers)).
  3. **Risk tier** — `low`, or `risk-tiered → AI review required`; the tier list of record
     is [AI review](10-ai-review.md).
  4. **Acceptance criteria met** — the issue's acceptance criteria
     ([issues & labels](03-issues-and-labels.md#anatomy-of-a-reviewable-issue)) copied in and
     ticked, each with the evidence that it holds — or a line saying why one is not met.
  5. **Local verification results** — the commands actually run and their results
     ([verify locally](#verify-locally-before-merge), below).
  6. **Review handoff** — run id, reviewed SHA, findings by severity (P0 / P1 / P2 / P3), and
     the dispositions — or the single line `not requested — low risk`. On a **byte-identical
     fan-out** PR this section carries the inherited review instead: the **source PR number** and
     the SHA its review passed on, the **template path(s)**, and the **proof of byte-identity**
     ([AI review](10-ai-review.md#the-evidence-the-pr-must-carry)).

  Items 3, 4, and 6 are what make a PR reviewable by someone who did not write it: the tier
  says whether the AI Reviewer was required, the criteria say what "done" was supposed to
  mean, and the handoff says what the review found and what became of each finding.

## Merge policy — self-merge into `develop`, external review + Admin approval into `main`

The review model **differs by destination** (the roles are defined in
[roles & permissions](09-roles-and-permissions.md)):

- **Into `develop`:** the **Maintainer** — or the **AI Implementer** working under that
  human's own GitHub identity — **self-merges without pre-merge external review**, gated
  on CI (where the repo has something to run) **and** the local verification below. **The
  issue's Reporter (the Admin as fallback) reviews merged PRs post-merge** and reopens the
  issue if a change doesn't hold up — the `fixed-on-develop` label marks each merged PR as
  awaiting exactly that review. **The one exception is a risk-tiered PR**, which requires
  the **AI Reviewer's** review *before* it merges — the tiers are listed below.
- **Into `main` (releases):** an **external review (the AI Reviewer — see
  [AI review](10-ai-review.md)) happens before the merge, followed by the Admin's
  approval.** The AI review **is** that external review, and it is required on **every**
  release PR — there is no risk tiering on `main`. It precedes, and never substitutes for,
  the Admin's approval: that gate is structural, not a convention — `.github/CODEOWNERS`
  plus the `main` ruleset require one approval **from a Code Owner**, so no one else's
  approval — the AI Reviewer's included — satisfies it. Releases are **not** self-merged —
  see [releases](04-versioning-and-changelog.md#releases) and the
  [release runbook](runbooks/release.md).

All work still lands via **squash-merge PR** — self-merge does not mean committing straight
to `develop`. The verification gate below is never optional.

### CI where there's something to run

Self-merge is a deliberate small-team speed tradeoff, **not** a licence to skip reproducible
checks. Pasted local results are useful evidence but can be stale or machine-specific, so
back them with CI **scaled to what the repo actually has**:

- **A repo with a build or test surface** carries **one inexpensive CI workflow** (format /
  lint, unit tests, build) that runs on PRs into `develop`. That is the reproducible gate;
  the pasted local results below complement it, they don't replace it.
- **A doc-only / no-build repo** (like this workbench) has nothing to run — CI is
  format/lint at most, or none. Don't invent a suite that doesn't exist.

### Risk-tiered review — the AI-review stage

**Risk-tiered review** rides alongside CI, and it names a reviewer: optional for low-risk
changes, but **required before merge** — regardless of profile — for a change that touches
any of these tiers:

- **Auth** — authentication, authorization, sessions, tokens.
- **Data migration** — schema changes, backfills, anything that rewrites stored data.
- **Security** — cryptography, secret handling, validation on a trust boundary.
- **Release tooling** — whatever builds, versions, tags, or publishes the project.
- **CI, rulesets, and repository configuration** — the machinery that enforces these gates.
- **The SOP and the skills other agents obey** — `docs/sop/`, `.claude/skills/`,
  `CLAUDE.md` / `AGENTS.md`. A bad rule propagates further than a bad commit.

For those tiers the required pre-merge reviewer is the **AI Reviewer** — the model that did
*not* write the code. [AI review](10-ai-review.md) covers how to request one, what it
produces, and where the findings land; the **Admin may additionally require a human
reviewer** on any change. Everywhere else the review is **advisory** — worth requesting on
a large diff or when the implementer is unsure.

**One named exception — the byte-identical fan-out.** A PR whose changed set is byte-identical to
a template set whose own review **passed** in `wp-github-sop`, and which names that source PR,
**inherits** that review: it is labeled `sop-fanout` and carries neither `needs-ai-review` nor a
review request ([AI review](10-ai-review.md#the-byte-identical-fan-out-carve-out)). It stays
risk-tiered — the tier is what the diff touches — and any hand edit, conflict resolution, or path
outside the template set voids the claim and restores the full stage. It is **not** a small-diff or
trusted-author escape: nothing about the size of the diff or its author is an input.

**An open P0 or P1 finding blocks the merge.** That is a **convention**, not yet a required
status check: the implementer fixes the finding, **or the Admin overrides it with a stated
reason written in the PR body**. P2 findings are either filed as issues or accepted in the
PR with a reason; P3s live in the review summary only. The severity rubric and the
"review passed" test are [topic 10](10-ai-review.md).

### Verify locally before merge

CI is the reproducible floor; local verification is still a responsibility:

1. Run the repo's **full test and build suites** before merging — every suite the repo
   carries, all green. (For a full-stack repo that means backend tests **and** frontend
   build **and** unit tests **and** e2e — see the [SetMaster 3 example](examples/setmaster3.md).)
2. **State the results in the PR body** (what ran, and that it passed) — **redacting any
   credentials** from pasted output. No secret ever goes into an issue, PR, log excerpt, or
   AI prompt; see the secrets rule in
   [roles & permissions](09-roles-and-permissions.md).

Do not merge on assumption — a PR that changes product source has a runtime surface that
should be exercised, not just typechecked.

## After merge

Immediately after a PR merges into `develop`:

- **Delete the branch.**
- The **Maintainer who merged** adds the **`fixed-on-develop`** label to every issue the PR
  [delivered](03-issues-and-labels.md#what-a-merged-pr-delivers) — its branch number, or its
  `Delivers:` lines; a `Refs #N` labels nothing. Automated by
  `.github/workflows/fixed-on-develop.yml` where it is installed, theirs to do by hand where it
  is not (see [labels](03-issues-and-labels.md)).
