# Runbook — Release (`develop` → `main`)

Promote `develop` to `main`. A release is **gated on the Admin's sign-off** and ships
**whatever version `develop` is currently at**. See
[versioning & releases](../04-versioning-and-changelog.md#releases); the roles named here are
defined in [roles & permissions](../09-roles-and-permissions.md).

> **`main` is releasable-only.** It may lag `develop` by **many versions** — a pre-release
> project can sit with `main` empty while `develop` carries tagged versions. A release
> **does not** need to land on an `x.y.0`; if `develop` is at `v3.0.4` when the Admin signs
> off, `v3.0.4` is the release.

## 1. Gate — exercise what changed, the Admin signs off, then the AI review, then the Admin approves

Releasing is **never automatic.** Four gates apply, **in this order**, all before `main` is
merged:

1. **Exercise what the round changed.** Before anyone signs off, every runbook and script the
   release range touched is **walked end to end on the live configuration** — not re-read, not
   inferred from its PRs. A round that changes what applies to a repository *before or at
   creation* — rulesets, org configuration, the [new-repo bootstrap](new-repo-bootstrap.md),
   the workflow templates — **must** include a **throwaway-repo bootstrap**: create a private
   probe in the org, walk the bootstrap runbook top to bottom with the org rulesets left
   `active`, open a no-op PR into its `develop` and see the gate report, then delete the probe.
   The round report's *Runbooks exercised* line records what was walked (or "none touched").

   > **Why this gate exists (#156).** v1.4.0 shipped a deadlock: under the org rulesets a
   > brand-new repo could not be bootstrapped at all. The three PRs behind it (#55, #58, #107)
   > were each correct; the defect lived in their combination once the payload moved to org
   > level, and every per-PR review was pinned to one diff. The migration's acceptance tests all
   > ran on an *existing* repo and proved only that protection blocks things — the positive path,
   > "the org can still create a repo", was never exercised. Three reviews listed "no disposable
   > repo was created" under *not covered*; nobody owned closing that gap, and the fresh-repo
   > test was skipped at release. A declared gap is only useful if the release gate makes someone
   > close it — this line is that gate.

2. **The Admin's sign-off** after verifying the accumulated fix rounds against real data (the
   `fixed-on-develop` verification queue). Releasing is an **Admin-only** action, and this
   is what authorizes opening the release PR at all.
3. **The AI review of the release PR.** Unlike `develop` merges (which are self-merged), a
   merge into `main` gets an external review **before** it merges — and the **AI Reviewer**
   (Codex: its native GitHub review of the release PR's head, or the local review posting as
   `main-wolfpack`) **is that external review** ([AI review](../10-ai-review.md); step by step in the
   [AI-review runbook](ai-review.md)). Either route's verdict closes the stage: a clean
   [native Codex verdict](../10-ai-review.md#a-second-path-the-native-codex-verdict-available-not-yet-the-default) at the head SHA, or `main-wolfpack`'s submitted `APPROVE`
   (Admin decision 2026-12-09, #226). It is required on **every** release PR, with no risk
   tiering. **The review passes when no P0 or P1 finding is open** — and every P2 is filed
   as an issue or accepted in the PR with a reason ([AI review](../10-ai-review.md)). The
   implementer fixes the P0/P1s, or the Admin overrides with a stated reason written in the
   PR.

   **The per-PR reviews are not a substitute, and the merge waits for the verdict.** Every
   `develop` review is pinned to one PR's diff by design; a defect that emerges from the
   combination of correct diffs has no diff to review, and only the release review sees the
   whole `main...develop` range as one change. v1.4.0 was merged **before** its release review
   was submitted (#148, recorded as an accepted deviation), and that late review's own findings
   included the audit's omission of the very ruleset field #156 turned on. Treating the per-PR
   reviews as sufficient is exactly how a cross-PR defect ships. A release merged ahead of its
   review takes the Admin's written override in the PR, never silence.
4. **The Admin's approval.** The review never substitutes for it: `.github/CODEOWNERS` plus
   the `main` ruleset require a **Code Owner's** approval, and `main-wolfpack` is deliberately
   not a Code Owner, and neither is the Codex app. **Two accounts appear in the timeline, in this
   order** — the reviewer's verdict (the app's clean review of the head, or `main-wolfpack`'s
   submitted `APPROVE`) and then the Admin's approval (the one the ruleset reads). Do not
   mistake the first for the second.

Do not open the release PR until the Admin says go; do not merge it until the AI review has
passed **and** the Admin's approval (or the documented bypass in §4) is recorded.

```bash
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
git switch develop && git pull

# What ships: the version develop is at, and the issues awaiting verification that it carries.
git describe --tags --abbrev=0                                    # -> vX.Y.Z on develop
gh issue list -R "$REPO" --search "is:open label:fixed-on-develop"
```

## 2. Changelog — already current, nothing to duplicate

`CHANGELOG.md` is maintained **per round on `develop`** (each round's bump PR adds its
`vX.Y.Z` section). By release time it already reflects everything shipping — the release
promotes it, it does not rewrite it. Just confirm the shipping versions are present and
dated.

## 3. Open the release PR

```bash
gh pr create -R "$REPO" --base main --head develop \
  --title "release: vX.Y.Z" \
  --body "Promote develop (vX.Y.Z) to main.

Ships: <versions since last release, e.g. v3.0.1–v3.0.4>.
Changelog: see the vX.Y.Z … sections.
Sign-off: verified against real data by the Admin."
```

## 4. Merge with a **merge commit** (after the AI review passed and the Admin approved)

Merge only once the **AI review has passed** on the release PR — no open P0 or P1, and
every P2 filed or accepted with a reason, per [AI review](../10-ai-review.md) — **and** the
Admin's Code Owner approval is recorded. **The gate check `needs-ai-review must be clear` is
already green by then**, by one of two routes: `main-wolfpack` removed the label when it
submitted `APPROVE`, or [the native Codex verdict](../10-ai-review.md#a-second-path-the-native-codex-verdict-available-not-yet-the-default) cleared the check at the head SHA with
the label still on. A release PR takes the native route like any other pull request (Admin
decision 2026-12-09, #226). Read the check rather than clear it:

```bash
gh pr view <PR> -R "$REPO" --json statusCheckRollup \
  -q '.statusCheckRollup[] | select(.context == "needs-ai-review must be clear") | .state'   # SUCCESS
```

> **One human today ⇒ the approval is a logged bypass, not a second pair of eyes.** GitHub
> forbids approving your own pull request, so while the Admin is the only Code Owner the
> release PR cannot collect the required approval at all. The Admin merges it using the
> ruleset **bypass**, which GitHub records in the PR timeline as a bypass — audited, and
> visibly *not* an approval. Say so; do not describe it as reviewed by a second person. The
> moment a second Code Owner exists, drop the bypass and take the real approval. See
> [roles & permissions](../09-roles-and-permissions.md).
>
> **The bypass covers the approval requirement only — by discipline, not by machine.** It
> technically waives the required `needs-ai-review must be clear` check too, so: **never
> merge while that check is pending.** The check goes green (the label removed on `APPROVE`, or
> a clean native Codex verdict at the head SHA) only when the stage is genuinely closed; merging over a gate check that has not gone green is an AI-review skip and
> takes the Admin's written override in the PR, distinct from this routine self-approval bypass.
>
> **Pending, not red — read the check, not the run** (#97, #122). While `needs-ai-review` is on
> the PR and no native Codex verdict has cleared the head, the gate context sits at
> `state: pending`; the *workflow run* concludes
> `success` throughout, so a green run list is not evidence the gate is open. Look at the check
> itself: `gh pr view <PR> -R "$REPO" --json statusCheckRollup`, or read `mergeStateStatus` —
> `BLOCKED` while the stage is pending ([AI review](../10-ai-review.md#what-blocks-a-merge)).

```bash
gh pr merge -R "$REPO" <PR> --merge         # release PRs use a MERGE COMMIT, not squash
```

- **Release PRs merge with `--merge`, not `--squash`.** Squashing `develop` into `main`
  creates a *new* commit on `main` that is **not an ancestor of `develop`**, so the branches
  stop sharing the release point — later `develop`→`main` PRs re-diff old history and can
  repeatedly re-include changes or need reconciliation. A merge commit makes `main` reach the
  exact `develop` commit being promoted, which is what GitFlow release promotion means. This
  is **the** place a merge commit belongs (supporting branches into `develop` stay squash).
- This requires **`main` to allow merge commits** even in a squash-only repo — the
  [new-repo bootstrap](new-repo-bootstrap.md) enables merge commits so release PRs work while
  keeping squash the default for everything into `develop`. Where rulesets apply, the method
  is **enforced** rather than merely conventional: `sop-main` allows only `merge` and
  `sop-develop` only `squash`.
- **Do not pass `--delete-branch`** — `develop` is permanent.

## 5. Tag / publish

Because the release merged with a **merge commit** (§4), the `vX.Y.Z` tag created **at
round-bump time on `develop`** (see the
[fix-round runbook](fix-round.md#6-tag-the-merge-commit-on-develop)) is now **reachable from
`main`** — promotion is genuine, no tag moves, and **no duplicate tag** is created. (Had the
release been squashed, the tag would still point only at the `develop` commit and a GitHub
Release cut from it would reference a commit unreachable from `main` — the reason §4 mandates
a merge commit.) Optionally publish a GitHub Release for visible release notes:

```bash
gh release create vX.Y.Z -R "$REPO" --title "vX.Y.Z" --notes "See CHANGELOG.md."
```

> **`develop` tags are the public release tags** — they mark the delivered version and, via
> the merge-commit release, become reachable from `main`. There is no separate internal vs.
> public tag scheme.
> Only if a release ships a version that was **never** tagged during a round (rare — a
> release-only bump) do you create the tag here, on the merge commit.

## 6. Close the shipped issues — scope to *this* release, ask first

Once the release merge completes, the issues **shipped in this release** are on `main`.
**Ask the Admin whether to close them; never auto-close.**

**Derive the release-specific set — don't bulk-close the raw label.** A plain
`is:open label:fixed-on-develop` query is a **superset**: it also lists issues intentionally
left open from *earlier* releases (when `main` lags `develop`, or verification was deferred),
which would then be closed as if newly shipped. Scope the set instead:

```bash
# Preferred: the issues actually promoted in this release = those referenced by the
# commits between the previous release tag and this one.
PREV="$(git describe --tags --abbrev=0 main^ 2>/dev/null)"        # previous release tag on main
git log --oneline "${PREV}..vX.Y.Z"                              # the commits this release promotes
gh pr list -R "$REPO" --state merged --search "..." --json number,title,closingIssuesReferences

# Alternative: a target-version milestone or version label assigned at bump time makes the
# set explicit — then list by that milestone rather than the global label.
gh issue list -R "$REPO" --search "is:open label:fixed-on-develop milestone:vX.Y.Z"
```

Present that scoped set, then **close one-at-a-time or as a confirmed batch** — only what the
Admin approves:

```bash
# `gh issue close` takes exactly ONE issue per invocation — one-at-a-time:
gh issue close <N> -R "$REPO"

# A "batch" is that same command in a loop over an explicit list. Put ONLY the numbers
# the Admin approved in the array — never a query, so the set can't widen after approval.
for N in 12 13; do gh issue close "$N" -R "$REPO"; done
```

The `fixed-on-develop` label may remain on the closed issues. See
[issues & labels → Closing at release time](../03-issues-and-labels.md#closing-at-release-time).

## Checklist

- [ ] Every runbook and script the release range touched **walked end to end on the live
      configuration**; a round touching rulesets, org configuration, the bootstrap runbook or the
      workflow templates included a **throwaway-repo bootstrap** with the org rulesets `active`,
      probe deleted; the round report's *Runbooks exercised* line filled in (#156).
- [ ] The **Admin** has signed off (verified against real data).
- [ ] Release PR labeled `needs-ai-review`; the **AI Reviewer's** review (the native Codex
      review of the head SHA, or `main-wolfpack`'s when the review is requested from it)
      completed with a verdict before merge, and it **passed** — no open P0/P1 and every P2 filed or accepted with a
      reason, or an Admin override with its reason written in the PR
      ([AI review](../10-ai-review.md)).
- [ ] The release PR **not merged ahead of the review's verdict** — the per-PR reviews are not a
      substitute for the whole-release review (#148).
- [ ] When the review ran locally: `claude-review-response.json` written in the run folder and
      the dispositions posted as a PR comment; the run folder retained per
      [code-review retention](../08-code-review-retention.md).
- [ ] The Admin's Code Owner approval recorded **after** the review — or, while the Admin is
      the only Code Owner, the ruleset bypass used and visible in the PR timeline.
- [ ] The gate check `needs-ai-review must be clear` is **green**: the label removed **by
      `main-wolfpack` on `APPROVE`**, or a clean native Codex verdict at the head SHA. The label is
      never removed by the Maintainer.
- [ ] Target version = whatever `develop` is at (need not be `x.y.0`).
- [ ] `CHANGELOG.md` already carries the shipping version sections, dated.
- [ ] Release PR `develop` → `main` opened and merged **with a merge commit** (`--merge`,
      not squash; branch **not** deleted).
- [ ] Tag from the round is now reachable from `main` — no duplicate tag; GitHub Release optional.
- [ ] Close-out set **scoped to this release** (commits since the previous tag / a version
      milestone), not the raw `fixed-on-develop` label; asked the **Admin**; closed only the
      confirmed set.
