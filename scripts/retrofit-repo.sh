#!/usr/bin/env bash
#
# retrofit-repo.sh — bring one existing repo up to the Wolfpack GitHub SOP baseline.
#
# Copies the canonical `.github/CODEOWNERS` in, installs every workflow in
# assets/workflows/, adds a thin `AGENTS.md` (and a `CLAUDE.md`) where the repo has none,
# instantiates the SOP label set, and lands the whole thing as ONE PR that needs no issue —
# the trivial-edit carve-out in docs/sop/01-branch-model.md covers the missing *issue*, never
# the review stage. Idempotent: a repo already carrying identical files is reported as
# `SKIP <repo> (identical)` and nothing is pushed.
#
# ⚠ IT NO LONGER INSTALLS THE ISSUE AND PR TEMPLATES, AND IT NEVER DELETES THEM.
# `.github/ISSUE_TEMPLATE/*` and `.github/PULL_REQUEST_TEMPLATE.md` are GitHub *default
# community health files*: the org repo `wolfpackdata/.github` serves them to every repo that
# does not carry its own, so installing a local copy would SHADOW the org default and then rot
# (docs/sop/07-sop-cross-links.md, "Inherited from the org"). `CODEOWNERS` is NOT one of those
# files — GitHub never inherits it, and a repo without one has no code owners at all — so it
# is still copied here, per repo, always. Workflows are not inherited either.
# Removing the local copies the fleet already carries is a separate, deliberate fleet write that
# runs as a byte-identical fan-out through retrofit-all.sh; this script does not do it as a side
# effect of a retrofit.
#
# WORKFLOWS COME IN TWO SHAPES NOW, AND THE REPO'S VISIBILITY PICKS ONE (#105).
# Since #105 there is ONE copy of each workflow's logic, in `wp-github-sop`, as a reusable
# `on: workflow_call` workflow. What a target repo receives is a CARRIER for it:
#
#   * a PRIVATE repo gets a CALLER STUB from `assets/workflows/*.yml` — eleven lines that own the
#     trigger list and the token permissions and delegate the rest with
#     `uses: wolfpackdata/wp-github-sop-public/.github/workflows/<file>.yml@workflows-v1`. A gate change
#     then reaches it by moving that tag, with no sweep and no PR;
#   * a PUBLIC repo gets a STANDALONE COPY from `assets/workflows-local/*.yml`, because **a public
#     repository cannot resolve a reusable workflow in a private one** — measured 2026-09-03,
#     `Invalid workflow file … workflow was not found`, with a local-source control in the same
#     repo that succeeded. Recommendation J in docs/sop/10-ai-review.md; a forced exception, not a
#     preference. Today that is exactly three repos: `setmaster`, `wp-website`, `wolfpackdata/.github`.
#
# THE MODE IS DERIVED, NOT DECLARED. It comes from `gh repo view --json visibility` on the target,
# in step 0c, and a visibility this script cannot read is a hard error rather than a guess: a stub
# installed into a public repo is a workflow that cannot start, and a standalone copy installed
# into a private repo is a copy that will silently rot. `--stubs` / `--local-copies` override the
# derivation for a deliberate one-off, and the choice is printed and reported in `workflows=`.
#
# Either shape is copied BYTE-FOR-BYTE, exactly like `CODEOWNERS`, which is what makes the
# only-if-different check honest: a repo whose installed copy differs from its template gets a PR,
# and one whose copy matches is skipped. Both shapes are self-contained (they use `GITHUB_TOKEN`),
# so a repo needs nothing else configured for them to run — except the AI-review gate, whose check
# must additionally be marked required in that repo's `sop-develop` and `sop-main` rulesets before
# it blocks anything (docs/sop/10-ai-review.md).
#
# The two shapes must not disagree about what the gate DOES: `scripts/check-workflow-parity.sh`
# proves the standalone copies are byte-identical to the reusable files below their shared-body
# marker, and step 0c refuses to run when it is not.
#
# ⚠ LINE ENDINGS ARE PINNED AND NORMALIZED BY THIS SCRIPT (#96).
# Under the git default `core.autocrlf=true` on Windows, BOTH halves of this script used to lie.
# The source half: this repo's `.gitattributes` pins `*.sh` / `*.yml` / `*.yaml` to `eol=lf`, but
# `.github/CODEOWNERS` and the two bootstrap `*.md.template` files fall under `* text=auto`
# and are CRLF in the working tree — so `cp` shipped CRLF into every
# target. The target half: `gh repo clone` inherited the ambient setting, so the throwaway clone
# checked OUT CRLF and step 8's `git status` reported content-identical YAML as modified. The two
# together turned a sweep into one risk-tiered PR per repo whose entire diff was a carriage return.
#
# So this script no longer depends on the checkout it is run from:
#   * it pins `core.autocrlf=false`, `core.eol=lf` and `core.longpaths=true` for its OWN git calls
#     (and `gh repo clone`'s) through per-process `GIT_CONFIG_COUNT` / `GIT_CONFIG_KEY_n` /
#     `GIT_CONFIG_VALUE_n` — never writing anybody's config file, never touching the caller's repo,
#     and preserving any entries the caller already set. `core.longpaths=true` is not incidental:
#     `wp-website` and `private-repo` fail to clone on Windows without it.
#   * every file it copies out of the SOP checkout is written LF-normalized (step 0b), so a CRLF
#     source checkout cannot inject CRLF into a target.
#   * it verifies the pin actually took after the clone, and dies loudly naming the fix if it did not.
# It deliberately does NOT refuse to run under `core.autocrlf=true`. Refusing would reject the only
# machine the sweep is ever run from, to guard against a setting this script has already neutralized
# for itself — and docs/sop/10-ai-review.md requires the identity proof to compare NORMALIZED bytes
# regardless, so normalization is owed either way. Refusing would be a way to avoid needing it.
#
# ⚠ The push needs the `workflow` scope. GitHub refuses a push that creates or updates anything
# under `.github/workflows/` when the credential lacks it — "refusing to allow a Personal Access
# Token to create or update workflow". Check with `gh auth status` before a fleet sweep; a token
# without it fails at step 10, after the PR body is built, on every repo.
#
# ⚠ A RETROFIT PR IS RISK-TIERED BY CONSTRUCTION.
# Every file this script writes is either an agent contract (`CLAUDE.md`, `AGENTS.md`) or
# repository configuration (`.github/CODEOWNERS`, `.github/workflows/`) —
# precisely the classes docs/sop/02-commits-and-prs.md and docs/sop/10-ai-review.md put in the
# risk tier. The one remaining file, `.gitignore`, never opens a PR on its own (R-0.4, step 8),
# so **there is no changed set this script can produce that is not risk-tiered**. Step 8b does not
# assume that — it computes the tier from the actual changed-path set every run. That computed
# tier is the #45 rule and it is not narrowed: this script never declares a tier it did not derive.
#
# ⚠ MERGING: THE NARROWED RULE (docs/sop/10-ai-review.md, "The byte-identical fan-out carve-out").
# The rule of record is now:
#   * It MAY enable GitHub auto-merge (squash) on a fan-out PR into `develop` — and ONLY when
#     byte-identity against the reviewed template set is proven (normalized bytes, LF/CRLF-safe —
#     whole-file for a literal copy, post-substitution for a render, inserted-lines-only for an
#     appended line) AND `--source-pr <N>` names a merged `wp-github-sop` PR whose own review
#     PASSED on the exact commit being copied. Such a PR is labeled `sop-fanout` and carries
#     NEITHER `needs-ai-review` NOR a review request.
#     NOTE: the AGENTS.md path below can splice the target repo's own description into the file.
#     That output is not a deterministic render and is NOT eligible for the carve-out until the
#     substitution list is closed to <owner>/<repo-name> (docs/sop/10-ai-review.md).
#   * It LISTS `main`-only repos' PRs and merges NONE of them. Those merge by the Admin, on the
#     Admin's instruction naming the list, with a provenance comment. `sop-main` is never loosened.
#   * Any PR not proven identical — one hand edit, one conflict resolved, one path outside the
#     template set — is labeled `needs-ai-review` and left open for the full stage.
# IMPLEMENTED (#97, on top of the rule that landed first in #80). Steps 8c and 8d compute the
# carve-out's two conditions independently, and step 10 acts on them:
#   * step 8c PROVES byte-identity — every changed path against the template behind it, normalized
#     bytes, in the three cases topic 10 names (literal copy / deterministic render / line-level
#     insertion). One path it cannot account for and the proof is VOID, naming that path.
#   * step 8d validates `--source-pr <N>`: merged, in wp-github-sop, a review that passed at the
#     PR's own head SHA — an `APPROVE` by `main-wolfpack` or a clean native Codex verdict (#234;
#     never for a PR that edits an `AGENTS.md`) — and, the part that matters most, the
#     template bytes AT THAT SHA are re-fetched and compared to the bytes about to be copied. A
#     source whose bytes have moved on is not a source.
#   * only when BOTH hold does step 10 label `sop-fanout`, withhold `needs-ai-review` and the
#     review request, and enable GitHub auto-merge (squash) — and only on a `develop` repo.
# Everything else keeps the old behaviour exactly: `needs-ai-review`, PR left open, nothing merged.
#
# THE #45 INVARIANT IS NARROWED, NOT DELETED. #45 caught this script SELF-CERTIFYING a risk tier
# it had not derived and merging on it. Nothing here self-certifies: the tier is still computed
# from the diff (step 8b), the identity is proved file by file against bytes fetched from the
# reviewed commit, and the review being inherited is a real review by another account on a merged
# PR anyone can open. What this script may now do is hand a PROVEN-identical fan-out to GitHub's
# auto-merge on `develop`. What it still may NOT do, under any flag: merge anything itself, merge
# anything whose identity is not proven, or merge a `main`-only repo's PR.
#
# It deliberately does NOT touch rulesets. Rulesets are applied separately, and only after
# every retrofit PR has merged — `sop-main`'s code-owner rule would otherwise block the
# retrofit PR on a repo whose default branch is `main`. Use
# scripts/bootstrap-org-rulesets.sh for that half.
#
# It also never restructures an existing `CLAUDE.md` and never creates a `develop` branch.
# A repo whose default branch is `main` gets its PR against `main`, because for that repo
# `main` IS the integration branch (a Lightweight-profile repo, by fact).
#
# Usage:
#   scripts/retrofit-repo.sh <owner/repo> [--dry-run] [--stubs | --local-copies]
#                            [--source-pr <N>]
#                            [--source-review-sha <sha>] [--add-reviewer <login>]
#                            [--workdir <dir>]
#   scripts/retrofit-repo.sh <owner/repo> --restore-local-copies <assets-revision> [--dry-run]
#   scripts/retrofit-repo.sh --self-test
#
# Options:
#   --dry-run              do everything local and read-only: resolve the repo, clone it into
#                          the work dir, stage the copies, and report what WOULD change.
#                          Makes no push, no PR, no label write, no collaborator write.
#   --no-merge             DEPRECATED NO-OP, kept so existing invocations keep working. This script
#                          still runs no blocking merge (#45); the one thing it can do is hand a
#                          PROVEN byte-identical fan-out to GitHub's own auto-merge on a `develop`
#                          repo, and that is gated on `--source-pr`, not on this flag — omit
#                          `--source-pr` and you get exactly what `--no-merge` asks for. A
#                          `main`-only repo is listed, never merged, under any flag. Passing it
#                          prints a warning.
#   --source-pr <N>        the `wolfpackdata/wp-github-sop-public` PR whose review this fan-out INHERITS
#                          (docs/sop/10-ai-review.md, "The byte-identical fan-out carve-out").
#                          Validated in step 8d, never taken on trust: N must be MERGED, its
#                          review must have PASSED at N's own head SHA, and the
#                          template bytes AT that SHA must equal the bytes being copied — re-fetched
#                          from the forge and compared, not assumed. Combined with a PROVEN identity
#                          (step 8c) this is what makes the PR a fan-out: `sop-fanout` instead of
#                          `needs-ai-review`, no review request, and auto-merge on a `develop` repo.
#                          Without it nothing changes: the PR takes the full stage as before.
#                          "Passed" is either an `APPROVE` by `main-wolfpack`, or a clean native
#                          Codex verdict that the PR merged on. The native one is refused when N
#                          edits an `AGENTS.md` / `AGENTS.override.md` or a `Code Review Rules`
#                          heading, when an Admin override is written on N, when `needs-ai-review`
#                          was off at the merge, or when the verdict was written after it. A
#                          `CHANGES_REQUESTED` as `main-wolfpack`'s latest verdict always refuses.
#                          Needs a working python3 (or python) to read the native verdict.
#   --source-review-sha <sha>
#     --source-review-run <run-id>
#                          the documented pre-verdict escape, and nothing wider. Before 2026-09-02 a
#                          review ended in comments rather than an `APPROVE` object, so a source
#                          from that period has no verdict for step 8d to read; the Admin supplies
#                          the reviewed SHA out of the run's evidence pack (findings.json showing no
#                          P0/P1 left open at that SHA). THREE conditions, all enforced:
#                            1. the SHA must EQUAL the source PR's head SHA — a mismatch is refused;
#                            2. the source PR must have been MERGED BEFORE the measured end of the
#                               pre-verdict era (`PRE_VERDICT_BOUNDARY`, 2026-09-03T00:00:00Z — the
#                               reviewer's first submitted verdict was #79 at 2026-09-03T03:42:57Z,
#                               and #73, merged 2026-09-02T22:41:30Z, falls inside). A source merged
#                               after it HAS a verdict object available, so an absent one is a fact
#                               about that review, not about the era, and the escape is refused;
#                            3. `--source-review-run <run-id>` must name the evidence pack the
#                               no-open-P0/P1 claim was read out of. The pack lives in a git-ignored
#                               folder on someone's machine and cannot be fetched from the forge, so
#                               the run id is written verbatim into the PR body — an assertion with
#                               a name on it that a human can go and check, instead of an anonymous
#                               one. #73 is the worked example.
#                          It waives the existence of a verdict OBJECT and nothing else — and it
#                          costs the auto-merge: a fan-out resting on a pre-verdict source is LISTED
#                          for the Admin whatever the repo's integration branch, because an assertion
#                          this script cannot check may mark a PR but must not merge one unattended.
#   --stubs                install the CALLER STUBS from `assets/workflows/` whatever the repo's
#                          visibility says. The derivation in step 0c is the rule; this is the
#                          deliberate override, and it is recorded in the PR body and in
#                          `workflows=`. A stub in a PUBLIC repo does not work — the run fails to
#                          start with `workflow was not found` — so this is for a repo that is
#                          about to become private, or for reproducing a fleet state exactly.
#   --local-copies         install the STANDALONE COPIES from `assets/workflows-local/` whatever
#                          the repo's visibility says. The forced shape for the three public
#                          repos, and the same flag that re-rolls a gate change out to them,
#                          since moving the `workflows-v1` tag does nothing for a repo that
#                          carries the logic rather than calling it.
#                          `--stubs` and `--local-copies` are mutually exclusive.
#   --restore-local-copies <assets-revision>
#                          THE SWEEP ROLLBACK. Reinstalls `.github/workflows/` from
#                          `assets/workflows/` as it stood at <assets-revision> (any git revision
#                          resolvable in this SOP checkout — a tag like `workflows-v1`, a SHA, a
#                          branch), byte-identical and LF-normalized. It prefers
#                          `assets/workflows-local/` at that revision when that tree exists and
#                          falls back to `assets/workflows/` when it does not — so it restores
#                          STANDALONE copies at every revision, before #105 (when
#                          `assets/workflows/` held them) and after it (when
#                          `assets/workflows-local/` does). Restoring stubs is not a rollback of a
#                          stub sweep. It touches NOTHING else: no
#                          templates, no `CODEOWNERS`, no agent contracts, no `.gitignore`, no
#                          labels. It never deletes a file it did not find in the revision. It is
#                          the reverse of a stub sweep and goes through exactly the same identity
#                          and source-PR machinery, so a rollback is a fan-out too.
#   --self-test            run step 8d's review check on fixtures, offline, and exit. The native
#                          verdict's own fixtures are in check-codex-verdict.py --self-test.
#   --add-reviewer <login> also add <login> as a repository collaborator with `write`
#                          (`push`) permission. NOT the path used for the AI Reviewer
#                          (`main-wolfpack`), which reaches every repo through the org team
#                          `ai-reviewers` at TRIAGE — deliberately below `write`, so the
#                          reviewing account can never push. Kept for a future bot that needs
#                          write. Runs whether or not any file changed, since it is
#                          independent of the file retrofit.
#   --workdir <dir>        where the throwaway clone goes. Defaults to $RETROFIT_WORKDIR,
#                          else a fresh `mktemp -d`. The script creates its own directory
#                          underneath and removes only that; it never deletes anything it
#                          did not create. Set RETROFIT_KEEP=1 to keep the clone for
#                          inspection.
#
# Output: a human log, then exactly one machine-readable line consumed by retrofit-all.sh:
#
#   RESULT <repo> default=<branch> pr=<url|skip|dry-run|none> labels=<Y|N|dry> \
#          codeowners=<Y|N> workflows=<stub|copy|restored|N> claude=<Y|flagged|N> \
#          agents=<Y|flagged|N> \
#          gitignore=<Y|already|deferred> risk=<risk-tiered|low|n-a> \
#          identity=<proven|failed|n-a> source=<N|-> fanout=<Y|N> \
#          automerge=<enabled|refused|listed-main-only|no|dry> mode=<retrofit|restore> \
#          flags=<csv|->
#
# `identity=` is step 8c's verdict on the changed set: `proven` (every path accounted for against
# its template, normalized bytes), `failed` (at least one path was not — the log names it), `n-a`
# (no changed set to prove). It is computed whether or not `--source-pr` was given, so a `--dry-run`
# reconnaissance can report which repos would qualify before anyone commits to a sweep.
#
# `fanout=Y` requires `identity=proven` AND a `--source-pr` that passed step 8d. It is the single
# field that says the `sop-fanout` label went on and `needs-ai-review` did not.
#
# `automerge=` — `enabled` GitHub auto-merge (squash) was turned on; `refused` GitHub rejected it
# (almost always `allow_auto_merge` off on the repo — the log prints the exact `gh api` fix);
# `blocked-no-marker` the `sop-fanout` label failed to apply, so auto-merge was NOT enabled and the
# PR was pushed back onto the blocking path instead; `listed-main-only` this is a Lightweight repo,
# the PR is listed for the Admin and NOTHING merged it; `listed-pre-verdict` the inherited review is
# an unverifiable pre-verdict assertion, so the PR is listed for the Admin whatever its integration
# branch; `no` not a fan-out, so the ordinary open-PR path. A dry run never reports any of those,
# since it did none of them: it reports `dry-auto` / `dry-listed` / `dry-listed-pre-verdict` / `dry`
# — what it WOULD have done, with the prefix that says it did not.
#
# `risk=` is the tier step 8b COMPUTED from the changed-path set — `risk-tiered` when that set
# contains an agent contract or repository configuration (the normal, expected outcome), `low`
# when it provably contains none, and `n-a` when there was no changed set at all (SKIP). It is
# never a constant: nothing in this script may state a tier it did not derive from the diff.
#
# `workflows=` says WHICH SHAPE was staged into `.github/workflows/` and that the copy was made —
# not that anything changed; whether it changed is what the PR (or `SKIP … (identical)`) reports.
# `stub` the caller stubs from `assets/workflows/` (a private repo, or `--stubs`) · `copy` the
# standalone copies from `assets/workflows-local/` (a public repo, or `--local-copies`) ·
# `restored` a `--restore-local-copies` rollback · `N` nothing staged. The shape is part of the
# result because a fleet in which some repos call the source and others carry it is a fleet whose
# gate cannot be reasoned about from a `Y`. There is no `templates=` field any more:
# the issue and PR templates are inherited from `wolfpackdata/.github`, so this script neither
# installs nor measures them (scripts/sop-audit.sh no longer reports their absence either).
#
# `workflow-shape-forced` in `flags=` means `--stubs` or `--local-copies` overrode the derivation
# in step 0c. It is carried in the RESULT line, and named in the PR body, because a forced shape
# is the one case where `workflows=` does not follow from the target's visibility — and a console
# log is not an audit trail (PR112-002).
#
# `flagged` means the file was created from the bootstrap template with a `<REQUIRED …>`
# placeholder still in it, because nothing in the repo supplied the text — never invented.
# Every flag is a follow-up, not a silent skip (D-5.6).
#
# `.code-review-runs/` — the AI Reviewer's evidence packs are written into the reviewed repo
# and must never be committed (docs/sop/10-ai-review.md, docs/sop/08-code-review-retention.md).
# This script appends the ignore line when it is absent, but **never as a standalone reason to
# open a PR**: per ruling R-0.4 the Admin rolls that line out one repo at a time, so if the
# ignore line is the ONLY thing that would change, the edit is dropped and the repo is reported
# `SKIP (identical)` with `gitignore=deferred`. It rides along only when this script is already
# touching the repo for `CODEOWNERS`, workflows, or agent files. Progress across the fleet is
# measured by
# scripts/sop-audit.sh's `.gitignore` column, not remembered.
#
# Requires: gh (authenticated), git. See docs/sop/runbooks/new-repo-bootstrap.md
# ("Retrofitting existing repos") and docs/sop/09-roles-and-permissions.md.

set -euo pipefail

REPO=""
DRY_RUN=false
ADD_REVIEWER=""
WORKDIR=""
SOURCE_PR=""
SOURCE_REVIEW_SHA=""
SOURCE_REVIEW_RUN=""
RESTORE_REV=""
# "" = derive from the target repo's visibility (step 0c); "stub" / "copy" = the explicit override.
WORKFLOW_MODE=""
SELF_TEST=false

# The instant the pre-verdict era ends. MEASURED, not rounded to a date: the AI Reviewer's first
# submitted verdict in this repo is the APPROVE on #79 at 2026-09-03T03:42:57Z, and the worked
# example topic 10 names — #73, merged 2026-09-02T22:41:30Z, whose review ended in comments —
# falls before it. A midnight-on-2026-09-02 boundary would have refused the one source the SOP
# points at, which is how a boundary picked from prose rather than from the record goes wrong.
# After this instant a MISSING verdict is a fact about that review, not about the era, and the
# escape must not cover it (docs/sop/10-ai-review.md, "What voids it").
PRE_VERDICT_BOUNDARY="2026-09-03T00:00:00Z"

# The one repository a fan-out may inherit a review from. Not a parameter: topic 10 says "a source
# is a PR that is merged, in wp-github-sop", and a configurable source repo would be a way to point
# the carve-out at a review that never happened here.
SOURCE_REPO="wolfpackdata/wp-github-sop-public"
REVIEWER_LOGIN="main-wolfpack"

BRANCH="chore/sop-retrofit-team-templates"
COMMIT_MSG="chore(sop): retrofit team templates and labels"

die() { echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)  DRY_RUN=true; shift ;;
    --no-merge)
      # Deprecated no-op (#45): leaving the PR open is the only behaviour now, so this flag
      # asks for what already happens. Accepted rather than rejected so a saved command line
      # or a fleet script keeps working; warned so nobody keeps believing it decides anything.
      echo "warning: --no-merge is a deprecated no-op. This script still merges nothing itself (#45). The one thing it can now do is hand a PROVEN-identical fan-out to GitHub's own auto-merge on a 'develop' repo, and that is gated on --source-pr, not on this flag: omit --source-pr and you get exactly what --no-merge asks for. A 'main'-only repo is listed, never merged, under any flag." >&2
      shift ;;
    --source-pr)
      [[ -n "${2:-}" ]] || die "--source-pr needs a wp-github-sop PR number"
      [[ "$2" =~ ^[0-9]+$ ]] || die "--source-pr expects a PR number, got '$2'"
      SOURCE_PR="$2"; shift 2 ;;
    --source-review-sha)
      [[ -n "${2:-}" ]] || die "--source-review-sha needs a commit SHA"
      SOURCE_REVIEW_SHA="$2"; shift 2 ;;
    --source-review-run)
      [[ -n "${2:-}" ]] || die "--source-review-run needs the evidence pack's run id"
      SOURCE_REVIEW_RUN="$2"; shift 2 ;;
    --stubs)
      [[ -z "$WORKFLOW_MODE" || "$WORKFLOW_MODE" == "stub" ]] \
        || die "--stubs and --local-copies are mutually exclusive"
      WORKFLOW_MODE="stub"; shift ;;
    --local-copies)
      [[ -z "$WORKFLOW_MODE" || "$WORKFLOW_MODE" == "copy" ]] \
        || die "--stubs and --local-copies are mutually exclusive"
      WORKFLOW_MODE="copy"; shift ;;
    --restore-local-copies)
      [[ -n "${2:-}" ]] || die "--restore-local-copies needs an assets revision (tag, SHA or branch)"
      RESTORE_REV="$2"; shift 2 ;;
    --add-reviewer)
      [[ -n "${2:-}" ]] || die "--add-reviewer needs a login"
      ADD_REVIEWER="$2"; shift 2 ;;
    --workdir)
      [[ -n "${2:-}" ]] || die "--workdir needs a directory"
      WORKDIR="$2"; shift 2 ;;
    --self-test) SELF_TEST=true; shift ;;
    -h|--help)
      # Extracted by PATTERN, not by line number: the header above is edited often, and a
      # `sed -n '32,51p'` silently starts printing the wrong paragraph the first time a line
      # is added above it — which is exactly what had happened before #45.
      sed -n '/^# Usage:/,/^# Output:/p' "$0" | sed '$d' | sed 's/^#\{0,1\} \{0,1\}//'
      exit 0 ;;
    -*) die "unknown argument: $1 (try --help)" ;;
    *)
      [[ -z "$REPO" ]] || die "only one <owner/repo> may be given (got '$REPO' and '$1')"
      REPO="$1"; shift ;;
  esac
done

# ---------------------------------------------------------------------------------------
# --self-test: step 8d's review check (conditions 1 to 3), on fixtures. Offline, writes nothing.
#
# It evaluates the marked block out of this file, so it runs the bytes a sweep runs. `gh` is
# stubbed with what each `--jq` filter returns, and the native reader with its key=value output, so
# neither the jq filters nor the Python is exercised here (check-codex-verdict.py covers the latter).
# ---------------------------------------------------------------------------------------

self_test() {
  local passed=0 failed=0 h=1111111111111111111111111111111111111111 old=2222222222222222222222222222222222222222
  local block when=2026-12-30T18:00:06Z
  block="$(tr -d '\r' < "$0" | sed -n '/^# >>> source-review$/,/^# <<< source-review$/p')"
  [[ -n "$block" ]] || die "no source-review block in $0"
  eval "$block"
  add_flag() { :; }
  gh() {
    case "$2" in
      */reviews) [[ "$FIX_REVIEWS" != FAIL ]] || return 1; printf '%s\n' "$FIX_REVIEWS" ;;
      *)         printf '%s\n' "$FIX_META" ;;
    esac
  }
  native_source_verdict() { printf '%s\n' "$FIX_NATIVE"; }

  # check <name> <accept|refuse> <text SOURCE_NOTE must contain> <meta> <reviews> <native>
  check() {
    local got=refuse
    FIX_META="$4" FIX_REVIEWS="$5" FIX_NATIVE="$6"
    SOURCE_SHA="" SOURCE_NOTE="" SOURCE_PRE_VERDICT=false
    if validate_source_review; then got=accept; fi
    if [[ "$got" == "$2" && "$SOURCE_NOTE" == *"$3"* ]] \
       && { [[ "$got" == refuse ]] || [[ "$SOURCE_SHA" == "$h" ]]; }; then
      passed=$((passed + 1))
    else
      failed=$((failed + 1))
      echo "FAIL: $1: $got, sha '$SOURCE_SHA' ($SOURCE_NOTE)"
    fi
  }

  local merged="true $h $when" none=$'verdict=not-clear\nreason=no summary comment\nhead='"$h"
  local clean=$'verdict=clear\nreason=clean\nhead='"$h"
  local ok="2026-12-30T17:00:00Z APPROVED $h" stale="2026-12-30T16:00:00Z APPROVED $old"
  local cr="2026-12-30T17:30:00Z CHANGES_REQUESTED $h"
  SOURCE_PR=1
  check "APPROVE at the merged head"             accept "APPROVE by"             "$merged" "$ok" "$none"
  check "clean native verdict, no APPROVE"       accept "native Codex review"    "$merged" "" "$clean"
  check "stale APPROVE, clean native verdict"    accept "native Codex review"    "$merged" "$stale" "$clean"
  check "stale APPROVE, no native verdict"       refuse "merged at another"      "$merged" "$stale" "$none"
  check "neither review"                         refuse "no summary comment"     "$merged" "" "$none"
  check "CHANGES_REQUESTED beats a clean native" refuse "CHANGES_REQUESTED"      "$merged" "$cr" "$clean"
  check "CHANGES_REQUESTED beats an APPROVE"     refuse "CHANGES_REQUESTED"      "$merged" "$cr"$'\n'"$ok" "$clean"
  check "reviews cannot be read"                 refuse "cannot read the submitted" "$merged" FAIL "$clean"
  check "PR cannot be read"                      refuse "cannot read"            "" "" "$clean"
  check "PR not merged"                          refuse "is not merged"          "false $h -" "" "$clean"
  check "native verdict for another head"        refuse "no passing review"      "$merged" "" "${clean/$h/$old}"
  check "native reader printed nothing"          refuse "could not be read"      "$merged" "" ""
  SOURCE_REVIEW_SHA="$h" SOURCE_REVIEW_RUN=run-1
  check "pre-verdict escape before the boundary" accept "pre-verdict source"     "true $h 2026-09-02T22:41:30Z" "" "$none"
  check "pre-verdict escape after the boundary"  refuse "does not cover it"      "$merged" "" "$none"

  echo "retrofit-repo self-test: $passed passed, $failed failed"
  [[ "$failed" -eq 0 ]]
}

if $SELF_TEST; then
  if self_test; then exit 0; else exit 1; fi
fi

[[ -n "$REPO" ]] || die "usage: retrofit-repo.sh <owner/repo> [options] (try --help)"
[[ "$REPO" == */* ]] || die "expected owner/repo, got: $REPO"

[[ -z "$SOURCE_REVIEW_SHA" || -n "$SOURCE_PR" ]] \
  || die "--source-review-sha only means something with --source-pr: it names the SHA that PR's review was pinned to"
[[ -z "$SOURCE_REVIEW_RUN" || -n "$SOURCE_REVIEW_SHA" ]] \
  || die "--source-review-run only means something with --source-review-sha: it names the evidence pack that SHA's no-open-P0/P1 claim was read out of"

RESTORE_MODE=false
if [[ -n "$RESTORE_REV" ]]; then
  RESTORE_MODE=true
  BRANCH="chore/sop-restore-local-workflow-copies"
  COMMIT_MSG="chore(sop): restore local workflow copies from $RESTORE_REV"
  [[ -z "$ADD_REVIEWER" ]] || die "--restore-local-copies is a rollback of workflow files; it does not manage collaborators"
  # A rollback's shape is decided by what is IN the revision, not by a flag: it restores whatever
  # standalone copies that revision holds. Accepting a shape flag here would look like it chose
  # something and change nothing.
  [[ -z "$WORKFLOW_MODE" ]] \
    || die "--restore-local-copies takes its files from <assets-revision>; --stubs / --local-copies do not apply to a rollback"
fi

command -v gh  >/dev/null 2>&1 || die "gh is not on PATH"
command -v git >/dev/null 2>&1 || die "git is not on PATH"

OWNER="${REPO%%/*}"
NAME="${REPO##*/}"

# Resolve the SOP checkout this script lives in — no readlink -f (absent on macOS, and Git
# Bash on Windows is fussy); cd + pwd is portable.
SOP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# ---------------------------------------------------------------------------------------
# 0a. Pin line-ending config for THIS PROCESS and its children (#96)
#
# Measured before the pin so the log can report what the box actually has, and pinned after, so
# every git this script runs — including the one `gh repo clone` forks — sees LF semantics.
# GIT_CONFIG_COUNT / GIT_CONFIG_KEY_n / GIT_CONFIG_VALUE_n is the only mechanism that reaches a
# child git without writing a config file (git >= 2.31). Entries the caller already set are
# preserved and ours are appended after them, so an invocation that already pins these three keeps
# working — the values are identical, and a later entry wins in git's config precedence anyway.
# ---------------------------------------------------------------------------------------

AMBIENT_AUTOCRLF="$(git config --get core.autocrlf 2>/dev/null || true)"

pin_git_config() {
  local base="${GIT_CONFIG_COUNT:-0}"
  local keys=(core.autocrlf core.eol core.longpaths)
  local vals=(false lf true)
  local i
  for i in 0 1 2; do
    export "GIT_CONFIG_KEY_$((base + i))=${keys[$i]}"
    export "GIT_CONFIG_VALUE_$((base + i))=${vals[$i]}"
  done
  export GIT_CONFIG_COUNT=$((base + 3))
}
pin_git_config

# ---------------------------------------------------------------------------------------
# Result accounting
# ---------------------------------------------------------------------------------------

DEFAULT_BRANCH="?"
PR_STATE="none"
LABELS_STATE="N"
CODEOWNERS_STATE="N"
WORKFLOWS_STATE="N"
CLAUDE_STATE="N"
AGENTS_STATE="N"
GITIGNORE_STATE="already"
# `n-a` until step 8b computes a tier. A run that ends before there is a changed-file set —
# archived, empty, or identical — has no diff to classify and must not claim one either way.
RISK_STATE="n-a"
# `n-a` until step 8c runs. Same discipline as RISK_STATE: a run that never had a changed set has
# nothing to prove identical, and must not report `proven` for having proved nothing.
IDENTITY_STATE="n-a"
IDENTITY_FAIL_PATH=""
IDENTITY_FAIL_REASON=""
IDENTITY_ROWS=""
SOURCE_STATE="-"
SOURCE_SHA=""
FANOUT=false
# The DECISION (what the carve-out and the repo's integration branch imply) is kept apart from the
# OUTCOME (what actually happened, or what a dry run declined to do). Collapsing the two is how a
# dry run ends up reporting an action it did not take.
AUTOMERGE_DECISION="none"
AUTOMERGE_STATE="no"
FLAGS=""

add_flag() { if [[ -z "$FLAGS" ]]; then FLAGS="$1"; else FLAGS="$FLAGS,$1"; fi; }

# Withdraw a flag a LATER step has contradicted. Exactly one caller today: step 8b flags
# `pr-left-open` the moment it computes a risk tier, because at that point leaving the PR open is
# the only outcome there is — but step 8d may then prove the carve-out, and a fan-out PR handed to
# auto-merge is not left open. A flag that survives its own refutation is worse than no flag.
remove_flag() {
  local out="" item
  local IFS=','
  for item in $FLAGS; do
    [[ "$item" == "$1" ]] && continue
    out="${out:+$out,}$item"
  done
  FLAGS="$out"
}

emit_result() {
  local flags="${FLAGS:--}"
  local fanout="N"; $FANOUT && fanout="Y"
  local mode="retrofit"; $RESTORE_MODE && mode="restore"
  echo "RESULT $REPO default=$DEFAULT_BRANCH pr=$PR_STATE labels=$LABELS_STATE codeowners=$CODEOWNERS_STATE workflows=$WORKFLOWS_STATE claude=$CLAUDE_STATE agents=$AGENTS_STATE gitignore=$GITIGNORE_STATE risk=$RISK_STATE identity=$IDENTITY_STATE source=$SOURCE_STATE fanout=$fanout automerge=$AUTOMERGE_STATE mode=$mode flags=$flags"
}

# ---------------------------------------------------------------------------------------
# Work directory — created by us, removed by us, nothing else touched (D-012).
# ---------------------------------------------------------------------------------------

if [[ -z "$WORKDIR" ]]; then
  WORKDIR="${RETROFIT_WORKDIR:-}"
fi
if [[ -z "$WORKDIR" ]]; then
  WORKDIR="$(mktemp -d)"
  WORKDIR_IS_OURS=true
else
  [[ -d "$WORKDIR" ]] || mkdir -p "$WORKDIR"
  WORKDIR_IS_OURS=false
fi

TMP="$(mktemp -d "$WORKDIR/retrofit-$NAME-XXXXXX")"
CLONE="$TMP/repo"

cleanup() {
  if [[ -n "${RETROFIT_KEEP:-}" ]]; then
    echo "  (RETROFIT_KEEP set — leaving $TMP in place)"
    return 0
  fi
  # Only ever remove the directory this run created.
  [[ -n "$TMP" && -d "$TMP" ]] && rm -rf "$TMP"
  if [[ "$WORKDIR_IS_OURS" == true && -d "$WORKDIR" ]]; then
    rmdir "$WORKDIR" 2>/dev/null || true
  fi
  return 0
}
trap cleanup EXIT

# ---------------------------------------------------------------------------------------
# Source files
# ---------------------------------------------------------------------------------------

SRC_GITHUB="$SOP_ROOT/.github"
ASSETS="$SOP_ROOT/.claude/skills/new-repo-bootstrap/assets"
LABELS_SCRIPT="$SOP_ROOT/scripts/bootstrap-labels.sh"
PARITY_SCRIPT="$SOP_ROOT/scripts/check-workflow-parity.sh"

# The two workflow template sets (#105). `stub` is the rule and `copy` is the measured exception;
# `WORKFLOW_ASSET_DIR` is the repo-relative path the byte-identity proof (step 8c) and the
# source-PR validation (step 8d) name, so it has to agree with whichever set was actually copied.
WORKFLOW_SRC_STUB="$SOP_ROOT/assets/workflows"
WORKFLOW_SRC_COPY="$SOP_ROOT/assets/workflows-local"
WORKFLOW_ASSET_DIR="assets/workflows"

# ---------------------------------------------------------------------------------------
# 0c. Decide the workflow shape — derived from the TARGET's visibility, not assumed (#105)
#
# A public repository cannot resolve a reusable workflow in a private one, whatever the source's
# Actions access level. So the shape is a fact about the target, and it is read from the forge:
# private/internal -> caller stubs; public -> standalone copies. A visibility this script cannot
# read is a HARD ERROR, never a default — guessing wrong installs either a workflow that cannot
# start (stub in a public repo) or a second copy of the logic that will silently rot (copy in a
# private one), and both failures are quiet.
#
# The parity assertion is here rather than in step 3b because it must fail BEFORE anything is
# cloned or staged: the standalone copies and the reusable workflows drifting apart is the one
# failure mode this design cannot tolerate, and a sweep is the worst possible time to discover it.
# ---------------------------------------------------------------------------------------

if ! $RESTORE_MODE; then
  if [[ -x "$PARITY_SCRIPT" || -f "$PARITY_SCRIPT" ]]; then
    bash "$PARITY_SCRIPT" \
      || die "scripts/check-workflow-parity.sh failed: assets/workflows-local/ has drifted from .github/workflows/. Fix the drift before sweeping anything — the three public repos would run a different gate from the other 32."
  else
    die "missing $PARITY_SCRIPT — the standalone copies' parity with the reusable workflows is unproven, and this script will not install either shape on an unproven pair"
  fi

  if [[ -z "$WORKFLOW_MODE" ]]; then
    VISIBILITY="$(gh repo view "$REPO" --json visibility --jq '.visibility' 2>/dev/null || true)"
    case "$(printf '%s' "$VISIBILITY" | tr 'A-Z' 'a-z')" in
      public)             WORKFLOW_MODE="copy" ;;
      private|internal)   WORKFLOW_MODE="stub" ;;
      *) die "cannot read the visibility of $REPO (got '${VISIBILITY:-<empty>}'), and the workflow shape depends on it: a public repo cannot call a reusable workflow in the private SOP repo. Fix the read, or state the shape with --stubs / --local-copies." ;;
    esac
    WORKFLOW_MODE_ORIGIN="derived from visibility=$VISIBILITY"
  else
    if [[ "$WORKFLOW_MODE" == "stub" ]]; then
      WORKFLOW_MODE_ORIGIN="forced by --stubs"
    else
      WORKFLOW_MODE_ORIGIN="forced by --local-copies"
    fi
    # A FORCED shape is an exception, and an exception that lives only in a console log is an
    # exception nobody can audit afterwards (PR112-002). It goes in the flag list, which reaches
    # the machine-readable RESULT line, retrofit-all.sh's table, and the PR body's follow-up
    # section — all three of which outlive the terminal it was typed in.
    add_flag "workflow-shape-forced"
  fi

  if [[ "$WORKFLOW_MODE" == "copy" ]]; then
    WORKFLOW_SRC="$WORKFLOW_SRC_COPY"
    WORKFLOW_ASSET_DIR="assets/workflows-local"
  else
    WORKFLOW_SRC="$WORKFLOW_SRC_STUB"
    WORKFLOW_ASSET_DIR="assets/workflows"
  fi
else
  WORKFLOW_SRC="$WORKFLOW_SRC_STUB"
  WORKFLOW_MODE_ORIGIN="n-a (restore)"
fi

# The canonical per-repo `.github/` file set. The issue forms and the PR template are NOT in it
# and must not be added back: they are default community health files served org-wide by
# `wolfpackdata/.github`, and a local copy silently shadows the org default
# (docs/sop/07-sop-cross-links.md). `CODEOWNERS` is not inherited, so it stays.
CONFIG_FILES=(
  ".github/CODEOWNERS"
)

for f in "${CONFIG_FILES[@]}"; do
  [[ -f "$SOP_ROOT/$f" ]] || die "missing source file in the SOP checkout: $SOP_ROOT/$f"
done
[[ -f "$ASSETS/AGENTS.md.template" ]] || die "missing $ASSETS/AGENTS.md.template"
[[ -f "$ASSETS/CLAUDE.md.template" ]] || die "missing $ASSETS/CLAUDE.md.template"
[[ -x "$LABELS_SCRIPT" || -f "$LABELS_SCRIPT" ]] || die "missing $LABELS_SCRIPT"
[[ -d "$WORKFLOW_SRC" ]] || die "missing workflow templates directory: $WORKFLOW_SRC"

# Enumerate the workflow templates once, up front. A bare `cp "$WORKFLOW_SRC"/*.yml` would copy a
# file literally named `*.yml` if the directory were ever empty, so the glob is expanded here and
# checked, and an empty set is a hard error rather than a silent no-op: an empty assets/workflows
# means the SOP checkout is broken, not that this repo wants no workflows.
WORKFLOW_FILES=()
if ! $RESTORE_MODE; then
  for f in "$WORKFLOW_SRC"/*.yml; do
    [[ -e "$f" ]] && WORKFLOW_FILES+=("$f")
  done
  [[ ${#WORKFLOW_FILES[@]} -gt 0 ]] || die "no *.yml workflow templates in $WORKFLOW_SRC"
fi

# ---------------------------------------------------------------------------------------
# 0b. Normalize the source template set to LF, once, into $TMP/src-lf (#96)
#
# Everything downstream copies from SRC_LF, never from SOP_ROOT, so the bytes that reach a target
# repo are the same whatever the line endings of the checkout this script was launched from.
#
# `tr -d` of the carriage return is deliberate and is the WHOLE of the normalization: it removes
# carriage returns and changes nothing else — it adds no trailing newline, touches no other
# whitespace, and reformats nothing. That is exactly what "normalized bytes, and only line endings"
# means in docs/sop/10-ai-review.md, and it is what keeps a byte-identity proof honest rather than
# forgiving. Every file copied here is text in which CR occurs only as the first half of a CRLF
# pair; a lone CR would be a corrupt template, not a line ending, and is not something to preserve.
# ---------------------------------------------------------------------------------------

SRC_LF="$TMP/src-lf"

copy_lf() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  tr -d '\r' < "$src" > "$dst"
}

mkdir -p "$SRC_LF" "$SRC_LF/workflows"

if $RESTORE_MODE; then
  # ROLLBACK SOURCE: assets/workflows/ as it stood at $RESTORE_REV. `git show` reads the object
  # store directly, so the bytes are the committed bytes and no working tree — with whatever
  # line endings it happens to have checked out — is involved at all. They are normalized anyway,
  # so the restore is byte-for-byte identical whichever box runs it.
  git -C "$SOP_ROOT" rev-parse --verify --quiet "$RESTORE_REV^{commit}" >/dev/null \
    || die "cannot resolve revision '$RESTORE_REV' in $SOP_ROOT. Fetch it first (git -C '$SOP_ROOT' fetch origin --tags), then re-run; this script does not write to your checkout."
  # WHICH TREE. A rollback restores STANDALONE copies — the shape a repo carried before the stub
  # sweep, and the shape it must carry again if the sweep is undone. Where those bytes live moved
  # in #105: before it, `assets/workflows/` held them; after it, `assets/workflows-local/` does and
  # `assets/workflows/` holds the stubs. So prefer `assets/workflows-local/` when the revision has
  # it, and fall back otherwise — which makes `--restore-local-copies <rev>` mean the same thing at
  # every revision instead of quietly reinstalling stubs at a post-#105 one.
  RESTORE_DIR="assets/workflows-local"
  RESTORE_NAMES="$(git -C "$SOP_ROOT" ls-tree --name-only "$RESTORE_REV:$RESTORE_DIR" 2>/dev/null || true)"
  if [[ -z "$RESTORE_NAMES" ]]; then
    RESTORE_DIR="assets/workflows"
    RESTORE_NAMES="$(git -C "$SOP_ROOT" ls-tree --name-only "$RESTORE_REV:$RESTORE_DIR" 2>/dev/null || true)"
  fi
  [[ -n "$RESTORE_NAMES" ]] || die "no assets/workflows-local/ and no assets/workflows/ tree at revision '$RESTORE_REV' — nothing to restore"
  while IFS= read -r n; do
    [[ -n "$n" ]] || continue
    case "$n" in *.yml|*.yaml) ;; *) continue ;; esac
    git -C "$SOP_ROOT" show "$RESTORE_REV:$RESTORE_DIR/$n" | tr -d '\r' > "$SRC_LF/workflows/$n"
    WORKFLOW_FILES+=("$SRC_LF/workflows/$n")
  done <<< "$RESTORE_NAMES"
  [[ ${#WORKFLOW_FILES[@]} -gt 0 ]] || die "$RESTORE_DIR at '$RESTORE_REV' contains no *.yml files"
  WORKFLOW_ASSET_DIR="$RESTORE_DIR"
else
  for f in "${CONFIG_FILES[@]}"; do
    copy_lf "$SOP_ROOT/$f" "$SRC_LF/$f"
  done
  copy_lf "$ASSETS/AGENTS.md.template" "$SRC_LF/AGENTS.md.template"
  copy_lf "$ASSETS/CLAUDE.md.template" "$SRC_LF/CLAUDE.md.template"
  for f in "${WORKFLOW_FILES[@]}"; do
    copy_lf "$f" "$SRC_LF/workflows/$(basename "$f")"
  done
fi

echo "Retrofit: $REPO"
echo "  SOP checkout: $SOP_ROOT"
echo "  work dir:     $TMP"
echo "  line endings: ambient core.autocrlf=${AMBIENT_AUTOCRLF:-<unset>}; pinned false / eol=lf / longpaths=true for this process, sources normalized to LF"
if ! $RESTORE_MODE; then
  if [[ "$WORKFLOW_MODE" == "copy" ]]; then
    echo "  workflow set: STANDALONE COPIES from assets/workflows-local/ ($WORKFLOW_MODE_ORIGIN)"
    echo "                a public repo cannot call the reusable workflows in the private SOP repo"
  else
    echo "  workflow set: CALLER STUBS from assets/workflows/ ($WORKFLOW_MODE_ORIGIN), pinned @workflows-v1"
  fi
fi
if $RESTORE_MODE; then
  echo "  MODE:         RESTORE LOCAL COPIES from $RESTORE_DIR at '$RESTORE_REV' — .github/workflows/ only,"
  echo "                $(printf '%s ' "${WORKFLOW_FILES[@]##*/}")"
  echo "                nothing else is touched, and no file is deleted"
fi
[[ -n "$SOURCE_PR" ]] && echo "  source PR:    $SOURCE_REPO#$SOURCE_PR (the review this fan-out would inherit)"
$DRY_RUN && echo "  MODE:         DRY RUN (no push / PR / merge / label / collaborator write / auto-merge)"

# ---------------------------------------------------------------------------------------
# 1. Resolve the repo
# ---------------------------------------------------------------------------------------

META="$(gh repo view "$REPO" --json nameWithOwner,defaultBranchRef,isArchived \
  --jq '[.nameWithOwner, (.defaultBranchRef.name // ""), (.isArchived|tostring)] | join(" ")')" \
  || die "cannot read $REPO with gh (does it exist, and are you authenticated?)"

read -r RESOLVED DEFAULT_BRANCH ARCHIVED <<< "$META"
[[ -n "$DEFAULT_BRANCH" ]] || { DEFAULT_BRANCH="?"; }

echo "  resolved:     $RESOLVED (default branch: $DEFAULT_BRANCH, archived: $ARCHIVED)"

if [[ "$ARCHIVED" == "true" ]]; then
  echo "SKIP $REPO (archived)"
  add_flag "archived"
  PR_STATE="skip"
  emit_result
  exit 0
fi

if [[ "$DEFAULT_BRANCH" == "?" ]]; then
  echo "SKIP $REPO (empty repository — no default branch)"
  add_flag "empty-repo"
  PR_STATE="skip"
  emit_result
  exit 0
fi

# ---------------------------------------------------------------------------------------
# 2. Shallow clone of the default branch
# ---------------------------------------------------------------------------------------

echo "  cloning $REPO@$DEFAULT_BRANCH (depth 1) ..."
# The three values are ALSO passed as `git clone -c`, which writes them into the new repo's own
# `.git/config` before the initial checkout — so the checkout is LF because of a config file that
# exists on disk, not merely because this process happens to be exporting the right environment.
# Belt and braces with step 0a on purpose: 0a covers every git this script runs afterwards, and
# this covers the one git it does not spawn itself.
gh repo clone "$REPO" "$CLONE" -- \
  -c core.autocrlf=false -c core.eol=lf -c core.longpaths=true \
  --depth 1 --branch "$DEFAULT_BRANCH" --quiet \
  || die "clone failed for $REPO@$DEFAULT_BRANCH"

# The pin is verified, not assumed — and verified INDEPENDENTLY of this process's own environment.
# Reading it back with a plain `git config --get` would be TAUTOLOGICAL: git merges the very
# GIT_CONFIG_* entries step 0a exported, so the answer would be `false` whether or not the clone
# ever received the setting, and a `gh` wrapper that scrubbed the environment before forking git
# would sail straight through the guard with a CRLF checkout underneath it. So the read is scoped
# to the repository's own config file (`--local`) with the environment entries switched off for
# that one command (`GIT_CONFIG_COUNT=0`): what comes back is what `git clone -c` actually wrote.
CLONE_AUTOCRLF="$(GIT_CONFIG_COUNT=0 git -C "$CLONE" config --local --get core.autocrlf 2>/dev/null || true)"
CLONE_EOL="$(GIT_CONFIG_COUNT=0 git -C "$CLONE" config --local --get core.eol 2>/dev/null || true)"
[[ "$CLONE_AUTOCRLF" == "false" && "$CLONE_EOL" == "lf" ]] || die \
  "the throwaway clone's own .git/config reports core.autocrlf=${CLONE_AUTOCRLF:-<unset>} core.eol=${CLONE_EOL:-<unset>}, not false/lf: 'git clone -c' did not reach the checkout, so its files may be CRLF and every comparison below would be meaningless. This box has $(git --version); forwarding extra arguments needs 'gh repo clone <repo> <dir> -- <git args>' support. Clone by hand with 'git -c core.autocrlf=false -c core.eol=lf -c core.longpaths=true clone ...' and re-run against that checkout, or upgrade gh/git."

# ---------------------------------------------------------------------------------------
# 3. Copy the canonical per-repo `.github/` config (CODEOWNERS) — never the inherited templates
# ---------------------------------------------------------------------------------------

if $RESTORE_MODE; then
  CODEOWNERS_STATE="n-a"
  echo "  codeowners:   skipped (restore mode touches .github/workflows/ only)"
else
  mkdir -p "$CLONE/.github"
  for f in "${CONFIG_FILES[@]}"; do
    cp "$SRC_LF/$f" "$CLONE/$f"
  done
  CODEOWNERS_STATE="Y"
  echo "  codeowners:   copied ${#CONFIG_FILES[@]} file(s); issue/PR templates are inherited"
fi

# ---------------------------------------------------------------------------------------
# 3b. Workflows — every assets/workflows/*.yml, copied verbatim
#
# Same only-if-different semantics as everything else in this script: the copies are staged and
# step 8 decides whether anything actually changed. Copying is unconditional and overwrites, so a
# repo carrying a stale edition of a workflow is brought back to the canonical text — a workflow
# that has silently drifted from the template is the failure mode worth fixing, and there is
# nothing per-repo in these files to preserve.
# ---------------------------------------------------------------------------------------

mkdir -p "$CLONE/.github/workflows"
for f in "${WORKFLOW_FILES[@]}"; do
  cp "$SRC_LF/workflows/$(basename "$f")" "$CLONE/.github/workflows/$(basename "$f")"
done
if $RESTORE_MODE; then
  WORKFLOWS_STATE="restored"
  echo "  workflows:    restored ${#WORKFLOW_FILES[@]} files into .github/workflows/ from '$RESTORE_REV'"
else
  WORKFLOWS_STATE="$WORKFLOW_MODE"
  if [[ "$WORKFLOW_MODE" == "copy" ]]; then
    WORKFLOW_SHAPE_WORDS="standalone copies"
  else
    WORKFLOW_SHAPE_WORDS="caller stubs"
  fi
  echo "  workflows:    copied ${#WORKFLOW_FILES[@]} $WORKFLOW_SHAPE_WORDS into .github/workflows/ from $WORKFLOW_ASSET_DIR/"
fi

# ---------------------------------------------------------------------------------------
# 4. AGENTS.md — only if absent
# ---------------------------------------------------------------------------------------

# Print the body of a `## <heading>` section from a Markdown file, blank-trimmed.
section_body() {
  local file="$1" heading="$2"
  [[ -f "$file" ]] || return 1
  awk -v h="## $heading" '
    $0 == h { inside = 1; next }
    inside && /^## / { exit }
    inside { print }
  ' "$file" | sed -e '/./,$!d' | awk 'NF {last = NR} {lines[NR] = $0} END {for (i = 1; i <= last; i++) print lines[i]}'
}

fill_placeholders() {
  sed -e "s|<owner>|$OWNER|g" -e "s|<repo-name>|$NAME|g"
}

# How AGENTS.md came to exist, which decides whether it is eligible for the carve-out (step 8c).
# `template` = a deterministic render of the bootstrap template under the closed <owner>/<repo-name>
# substitution list. `spliced` = the template plus prose read out of the TARGET repo's CLAUDE.md —
# text that was reviewed nowhere, which topic 10 explicitly rules out of the carve-out.
AGENTS_ORIGIN="preexisting"

if $RESTORE_MODE; then
  AGENTS_STATE="n-a"
  echo "  AGENTS.md:    skipped (restore mode)"
elif [[ -f "$CLONE/AGENTS.md" ]]; then
  AGENTS_STATE="Y"
  echo "  AGENTS.md:    already present — left alone"
else
  DESC=""
  if [[ -f "$CLONE/CLAUDE.md" ]]; then
    DESC="$(section_body "$CLONE/CLAUDE.md" "What this repo is" || true)"
  fi

  if [[ -n "$DESC" && "$DESC" != *"<REQUIRED"* ]]; then
    # Template up to and including the final heading, then the repo's own description —
    # word for word, so the two agents read one description of one repo.
    awk '/^## What this repo is$/ { print; exit } { print }' "$SRC_LF/AGENTS.md.template" \
      | fill_placeholders > "$CLONE/AGENTS.md"
    printf '%s\n' "$DESC" >> "$CLONE/AGENTS.md"
    AGENTS_STATE="Y"
    AGENTS_ORIGIN="spliced"
    echo "  AGENTS.md:    created (description taken from this repo's CLAUDE.md)"
  else
    fill_placeholders < "$SRC_LF/AGENTS.md.template" > "$CLONE/AGENTS.md"
    AGENTS_STATE="flagged"
    AGENTS_ORIGIN="template"
    add_flag "agents-description-placeholder"
    echo "  AGENTS.md:    created with the <REQUIRED …> description left in (nothing in the repo supplied it)"
  fi
fi

# ---------------------------------------------------------------------------------------
# 5. CLAUDE.md — only if absent; an existing one is never restructured (D-5.4)
# ---------------------------------------------------------------------------------------

if $RESTORE_MODE; then
  CLAUDE_STATE="n-a"
  echo "  CLAUDE.md:    skipped (restore mode)"
elif [[ -f "$CLONE/CLAUDE.md" ]]; then
  if grep -q "<REQUIRED" "$CLONE/CLAUDE.md"; then
    CLAUDE_STATE="flagged"
    add_flag "claude-has-placeholder"
    echo "  CLAUDE.md:    already present but still carries <REQUIRED …> — left alone, flagged"
  else
    CLAUDE_STATE="Y"
    echo "  CLAUDE.md:    already present — left alone"
  fi
else
  fill_placeholders < "$SRC_LF/CLAUDE.md.template" > "$CLONE/CLAUDE.md"
  CLAUDE_STATE="flagged"
  add_flag "claude-description-placeholder"
  echo "  CLAUDE.md:    created with the <REQUIRED …> description left in (never invented)"
fi

# ---------------------------------------------------------------------------------------
# 5b. .gitignore — `.code-review-runs/`, appended only if absent (R-0.4)
#
# The AI Reviewer writes its evidence packs into the repo it reviews; they are never
# committed (docs/sop/10-ai-review.md, docs/sop/08-code-review-retention.md). We add the line
# here so it rides along with a retrofit that is happening anyway — but step 8 drops it again
# if it turns out to be the ONLY change, because the ignore line is never on its own a reason
# to open a PR. The Admin rolls it out one repo at a time.
# ---------------------------------------------------------------------------------------

IGNORE_COMMENT="# Codex review evidence packs (wp-github-sop topic 08) - never committed"
IGNORE_LINE=".code-review-runs/"

if $RESTORE_MODE; then
  GITIGNORE_STATE="already"
  echo "  .gitignore:   skipped (restore mode)"
elif [[ -f "$CLONE/.gitignore" ]] \
  && grep -qE '^[[:space:]]*\.code-review-runs/?[[:space:]]*$' "$CLONE/.gitignore"; then
  GITIGNORE_STATE="already"
  echo "  .gitignore:   already ignores $IGNORE_LINE"
else
  if [[ -s "$CLONE/.gitignore" ]]; then
    # Guarantee a trailing newline before appending, so we never fuse onto the last entry.
    [[ -n "$(tail -c 1 "$CLONE/.gitignore")" ]] && printf '\n' >> "$CLONE/.gitignore"
    printf '\n%s\n%s\n' "$IGNORE_COMMENT" "$IGNORE_LINE" >> "$CLONE/.gitignore"
  else
    printf '%s\n%s\n' "$IGNORE_COMMENT" "$IGNORE_LINE" > "$CLONE/.gitignore"
  fi
  GITIGNORE_STATE="Y"
  echo "  .gitignore:   $IGNORE_LINE appended (rides along only if something else changed)"
fi

# ---------------------------------------------------------------------------------------
# 6. Labels — independent of the file diff, so it runs either way
# ---------------------------------------------------------------------------------------

if $RESTORE_MODE; then
  LABELS_STATE="n-a"
  echo "  labels:       skipped (restore mode)"
elif $DRY_RUN; then
  LABELS_STATE="dry"
  echo "  labels:       DRY RUN would run: $LABELS_SCRIPT $REPO"
else
  if bash "$LABELS_SCRIPT" "$REPO" >/dev/null; then
    LABELS_STATE="Y"
    echo "  labels:       SOP label set ensured"
  else
    LABELS_STATE="N"
    add_flag "labels-failed"
    echo "  labels:       FAILED — see $LABELS_SCRIPT output" >&2
  fi
fi

# ---------------------------------------------------------------------------------------
# 7. --add-reviewer — also independent of the file diff
# ---------------------------------------------------------------------------------------

if [[ -n "$ADD_REVIEWER" ]]; then
  if $DRY_RUN; then
    echo "  reviewer:     DRY RUN would run: gh api -X PUT repos/$REPO/collaborators/$ADD_REVIEWER -f permission=push"
    add_flag "reviewer-dry-run"
  else
    if gh api -X PUT "repos/$REPO/collaborators/$ADD_REVIEWER" -f permission=push >/dev/null; then
      echo "  reviewer:     $ADD_REVIEWER invited as a collaborator with write (push)"
      echo "                (an invitation on a personal-account repo — it takes effect once $ADD_REVIEWER accepts)"
      add_flag "reviewer-invited"
    else
      echo "  reviewer:     FAILED to add $ADD_REVIEWER" >&2
      add_flag "reviewer-failed"
    fi
  fi
fi

# ---------------------------------------------------------------------------------------
# 8. Anything to land?
# ---------------------------------------------------------------------------------------

# `--untracked-files=all` is load-bearing, not tidiness. Default porcelain SUMMARISES a wholly
# untracked directory as a single `?? .github/` line instead of naming the files inside it — so
# in the most common retrofit case of all, a repo with no `.github` tree at all, step 8b would be
# classifying a single opaque `.github/` entry. Under #51's narrow `.github/workflows/` test that
# failed OPEN — a whole tree of CI declared `low` and squash-merged. Under #45's classification it
# now fails safe (`.github/` still lands in `repo-config`, so the PR is still risk-tiered), but it
# would silently lose the `ci` class and name a directory where the PR body should name files.
# `-uall` enumerates them, so both the tier and the reviewer see what is actually being added. It
# is cheap here: this is a fresh shallow clone whose only untracked files are ones we just wrote.
#
# Downstream, `-uall` also makes the PR body's file list name the individual files rather than a
# collapsed directory, which is strictly better for a reviewer.
CHANGED="$(git -C "$CLONE" status --porcelain --untracked-files=all)"

# R-0.4: the `.code-review-runs/` ignore line is NEVER on its own a reason to open a PR. If it
# is the only thing that changed, undo it and report the repo as identical — the Admin adds
# that line one repo at a time, and sop-audit.sh's `.gitignore` column is what tracks it.
if [[ "$GITIGNORE_STATE" == "Y" ]] \
  && [[ "$(echo "$CHANGED" | grep -c .)" -eq 1 ]] \
  && echo "$CHANGED" | grep -qE '^[ ?][ ?M]? *\.gitignore$'; then
  git -C "$CLONE" checkout -- .gitignore 2>/dev/null || rm -f "$CLONE/.gitignore"
  GITIGNORE_STATE="deferred"
  CHANGED="$(git -C "$CLONE" status --porcelain --untracked-files=all)"
  echo "  .gitignore:   reverted — the ignore line alone does not justify a PR (R-0.4)"
fi

if [[ -z "$CHANGED" ]]; then
  echo "SKIP $REPO (identical)"
  PR_STATE="skip"
  emit_result
  exit 0
fi

echo "  changed files:"
echo "$CHANGED" | sed 's/^/    /'

CHANGED_PATHS="$(echo "$CHANGED" | awk '{ $1 = ""; sub(/^ +/, ""); print }')"

# ---------------------------------------------------------------------------------------
# 8b. Risk tier — COMPUTED from the changed-path set, never asserted (#45, generalizing #51)
#
# #51 taught this script that a PR landing `.github/workflows/` is a CI change and therefore
# risk-tiered. That was right and too narrow: every OTHER file this script writes is in the tier
# too. docs/sop/10-ai-review.md puts "CI, rulesets, or repository configuration" and "the SOP /
# skills that other agents obey" in the tier, and this script writes `.github/CODEOWNERS`,
# `AGENTS.md`, and `CLAUDE.md` — the Admin gate, the repo's configuration,
# and the two files every later agent reads as its instructions.
#
# So the classification is a predicate over the actual changed set, in three classes:
#
#   ci             .github/workflows/**                     CI configuration
#   repo-config    .github/** (CODEOWNERS), CODEOWNERS anywhere
#   agent-contract CLAUDE.md, AGENTS.md, .claude/**         what later agents obey
#
# Anything else is unclassified and does not by itself raise the tier. In practice the ONLY file
# this script can write that lands in no class is `.gitignore` — and step 8 has already reverted
# that when it is the sole change (R-0.4), because the ignore line never justifies a PR on its
# own. Which means: **every PR this script can actually open is risk-tiered.** That is stated
# rather than assumed, and the low branch below is still computed, so if this script ever learns
# to write a genuinely non-contract file the tier follows the diff instead of the comment.
#
# Whatever the tier, this script no longer merges (step 10). Risk-tiered additionally means the
# PR body declares the tier with its reason, the review is reported as pending rather than not
# requested, and `needs-ai-review` goes on — the label the merge gate reads.
# ---------------------------------------------------------------------------------------

# This classification DEPENDS on step 8's `--untracked-files=all`. Without it, a repo with no
# tracked `.github` tree reports one collapsed `?? .github/` line, no path here matches, and the
# guard silently fails open on exactly the repos that need it most. Do not drop that flag.

RISK_CLASSES=""
CI_PATHS=""
CONFIG_PATHS=""
AGENT_PATHS=""
UNCLASSIFIED_PATHS=""

add_risk_class() {
  case ",$RISK_CLASSES," in
    *",$1,"*) ;;
    *) RISK_CLASSES="${RISK_CLASSES:+$RISK_CLASSES,}$1" ;;
  esac
}

while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  case "$p" in
    .github/workflows/*)
      CI_PATHS="$CI_PATHS$p"$'\n';           add_risk_class "ci" ;;
    .github/*|CODEOWNERS|*/CODEOWNERS)
      CONFIG_PATHS="$CONFIG_PATHS$p"$'\n';   add_risk_class "repo-config" ;;
    CLAUDE.md|AGENTS.md|*/CLAUDE.md|*/AGENTS.md|.claude/*|*/.claude/*)
      AGENT_PATHS="$AGENT_PATHS$p"$'\n';     add_risk_class "agent-contract" ;;
    *)
      UNCLASSIFIED_PATHS="$UNCLASSIFIED_PATHS$p"$'\n' ;;
  esac
done <<< "$CHANGED_PATHS"

if [[ -n "$RISK_CLASSES" ]]; then
  RISK_TIERED=true
  RISK_STATE="risk-tiered"
  add_flag "risk-tiered"
  # Flagged here rather than in step 10 so a --dry-run reports it too — the dry run's whole job
  # is to say what the real run would do, and "this PR will be left open" is the headline.
  add_flag "pr-left-open"
  echo "  risk tier:    RISK-TIERED — computed from the changed files ($RISK_CLASSES). This PR"
  echo "                takes the AI-review stage and is left open for it (docs/sop/10-ai-review.md)"
else
  RISK_TIERED=false
  RISK_STATE="low"
  echo "  risk tier:    low — computed: no changed path is CI, repository configuration, or an"
  echo "                agent contract. (Not merged regardless; this script never merges.)"
fi

# ---------------------------------------------------------------------------------------
# 8c. BYTE-IDENTITY ASSERTION (#97 — docs/sop/10-ai-review.md, "The proof of byte-identity")
#
# The carve-out's first condition. Every changed path is compared, as NORMALIZED BYTES, against the
# template behind it — and a path with no template behind it VOIDS the proof rather than being
# quietly ignored. This is the half that decides whether there is anything to inherit a review for;
# step 8d decides whether the review being inherited is real.
#
# "Normalized" is line endings and ONLY line endings (`tr -d` of the carriage return). Not
# whitespace, not a trailing newline, not "semantically the same YAML". The moment normalization
# starts forgiving a difference a human made, the proof stops proving anything.
#
# Three kinds of changed file, three proofs — because a whole-file hash is the right test for a
# literal copy and the wrong one for a rendered file or an appended line:
#
#   literal copy       CODEOWNERS, assets/workflows/* stubs or assets/workflows-local/* copies
#                      -> the whole file against the whole template
#   deterministic      AGENTS.md / CLAUDE.md written from the bootstrap templates
#   render             -> the whole file against the template rendered through the CLOSED
#                         substitution list <owner> / <repo-name>, both read from the forge.
#                         The render is recomputed here, independently of step 4/5, so this is a
#                         real comparison rather than a file compared with itself.
#   line-level         the .code-review-runs/ line in .gitignore
#   insertion          -> the inserted lines against the script's own constants, PLUS proof that
#                         every other byte equals the target's pre-PR content (HEAD:.gitignore).
#                         Those constants have no template file behind them, so step 8d ties them
#                         to the review a different way: it compares this script's own
#                         IGNORE_COMMENT / IGNORE_LINE declarations with the ones at the reviewed
#                         commit, and refuses if the ignore text moved after that review.
#
# One case is excluded by name: an AGENTS.md whose description was spliced out of the TARGET repo's
# own CLAUDE.md is not a deterministic render — that prose was reviewed nowhere — so it voids the
# proof (AGENTS_ORIGIN, step 4). A renderer that reads content out of the target is doing a hand
# edit by machine.
#
# The failure is LOUD and NAMES THE PATH. A proof that fails silently is worse than none, because
# the next thing that reads it is an auto-merge decision.
# ---------------------------------------------------------------------------------------

RENDER_DIR="$TMP/render"
mkdir -p "$RENDER_DIR"

# Compare two files as normalized bytes. Both sides are normalized here even though step 0b already
# wrote LF: the proof must not depend on an earlier step having done its job, and the target file
# comes out of a clone this script did not create the contents of.
same_normalized() {
  tr -d '\r' < "$1" > "$TMP/.norm-a" || return 1
  tr -d '\r' < "$2" > "$TMP/.norm-b" || return 1
  cmp -s "$TMP/.norm-a" "$TMP/.norm-b"
}

identity_void() {
  IDENTITY_STATE="failed"
  IDENTITY_FAIL_PATH="$1"
  IDENTITY_FAIL_REASON="$2"
}

identity_row() {
  IDENTITY_ROWS="$IDENTITY_ROWS| \`$1\` | $2 | $3 |"$'\n'
}

# The path in wp-github-sop that a target path was copied FROM. Empty means "no single source
# file" — only `.gitignore`, whose two inserted lines are constants in this script.
source_path_for() {
  case "$1" in
    # Whichever of the two template sets step 0c chose — the proof has to name the file the bytes
    # actually came from, or step 8d re-fetches the wrong path at the source commit and refuses a
    # fan-out that was in fact identical.
    .github/workflows/*) echo "$WORKFLOW_ASSET_DIR/${1#.github/workflows/}" ;;
    AGENTS.md)           echo ".claude/skills/new-repo-bootstrap/assets/AGENTS.md.template" ;;
    CLAUDE.md)           echo ".claude/skills/new-repo-bootstrap/assets/CLAUDE.md.template" ;;
    .gitignore)          echo "" ;;
    *)                   echo "$1" ;;
  esac
}

# The already-normalized local copy of that source, under $SRC_LF.
local_template_for() {
  case "$1" in
    .github/workflows/*) echo "$SRC_LF/workflows/${1#.github/workflows/}" ;;
    AGENTS.md)           echo "$SRC_LF/AGENTS.md.template" ;;
    CLAUDE.md)           echo "$SRC_LF/CLAUDE.md.template" ;;
    .gitignore)          echo "" ;;
    *)                   echo "$SRC_LF/$1" ;;
  esac
}

# The line-level insertion proof: the two lines this script appends are the last two lines of the
# file, and everything above them is the target's own pre-PR content, byte for byte.
prove_gitignore_insertion() {
  local new="$CLONE/.gitignore" pre="$TMP/gitignore-pre" rest="$TMP/gitignore-rest"
  git -C "$CLONE" show "HEAD:.gitignore" > "$pre" 2>/dev/null || : > "$pre"
  [[ "$(tail -n 2 "$new" | head -n 1)" == "$IGNORE_COMMENT" ]] || return 1
  [[ "$(tail -n 1 "$new")" == "$IGNORE_LINE" ]] || return 1
  head -n -2 "$new" > "$rest"
  if [[ -s "$pre" ]]; then
    # step 5b writes a blank separator line before the block when the file already had content
    [[ -z "$(tail -n 1 "$rest")" ]] || return 1
    head -n -1 "$rest" > "$rest.tmp" && mv "$rest.tmp" "$rest"
  fi
  same_normalized "$rest" "$pre" && return 0
  # step 5b also guarantees a trailing newline before appending, so a pre-PR file that lacked one
  # legitimately gains exactly that byte and nothing else.
  printf '\n' >> "$pre"
  same_normalized "$rest" "$pre"
}

IDENTITY_STATE="proven"

while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  [[ "$IDENTITY_STATE" == "proven" ]] || break
  tpl="$(local_template_for "$p")"
  case "$p" in
    # `.github/PULL_REQUEST_TEMPLATE.md` and `.github/ISSUE_TEMPLATE/*` are default community
    # health files inherited from `wolfpackdata/.github` (#100) and this script no longer writes
    # them, so they can no longer reach the changed set. The arm stays as the fail-safe: nothing
    # of that name exists under $SRC_LF any more, so one appearing here VOIDS the proof — which is
    # the right answer for a path this script did not write. (Topic 10 still lists the templates as
    # a literal-copy case, because they DO still travel: into `wolfpackdata/.github`, and out of the
    # repos holding a shadowing local copy. Neither of those journeys is a retrofit, and neither is
    # made by this script.)
    .github/workflows/*|.github/PULL_REQUEST_TEMPLATE.md|.github/ISSUE_TEMPLATE/*)
      if [[ ! -f "$tpl" ]]; then
        identity_void "$p" "changed, but there is no template of that name in the source set — this script did not write it"
      elif same_normalized "$CLONE/$p" "$tpl"; then
        identity_row "$p" "literal copy" "\`$(source_path_for "$p")\`"
      else
        identity_void "$p" "differs from \`$(source_path_for "$p")\` by more than line endings"
      fi ;;
    .github/CODEOWNERS)
      if grep -q '<REQUIRED\|<owner>\|<repo-name>' "$CLONE/$p"; then
        identity_void "$p" "CODEOWNERS still carries a placeholder — topic 10 admits only a CODEOWNERS carrying none as a literal copy"
      elif same_normalized "$CLONE/$p" "$tpl"; then
        identity_row "$p" "literal copy" "\`.github/CODEOWNERS\`"
      else
        identity_void "$p" "differs from \`.github/CODEOWNERS\` by more than line endings"
      fi ;;
    AGENTS.md)
      if [[ "$AGENTS_ORIGIN" == "spliced" ]]; then
        identity_void "$p" "rendered with the TARGET repo's own description spliced in — prose reviewed nowhere, so not a deterministic render (topic 10)"
      else
        fill_placeholders < "$tpl" > "$RENDER_DIR/AGENTS.md"
        if same_normalized "$CLONE/$p" "$RENDER_DIR/AGENTS.md"; then
          identity_row "$p" "deterministic render (\`<owner>\`, \`<repo-name>\`)" "\`$(source_path_for "$p")\`"
        else
          identity_void "$p" "does not equal the bootstrap template rendered through the closed <owner>/<repo-name> substitution list"
        fi
      fi ;;
    CLAUDE.md)
      fill_placeholders < "$tpl" > "$RENDER_DIR/CLAUDE.md"
      if same_normalized "$CLONE/$p" "$RENDER_DIR/CLAUDE.md"; then
        identity_row "$p" "deterministic render (\`<owner>\`, \`<repo-name>\`)" "\`$(source_path_for "$p")\`"
      else
        identity_void "$p" "does not equal the bootstrap template rendered through the closed <owner>/<repo-name> substitution list"
      fi ;;
    .gitignore)
      if prove_gitignore_insertion; then
        identity_row "$p" "line-level insertion (2 lines)" "this script's \`IGNORE_COMMENT\` / \`IGNORE_LINE\` constants"
      else
        identity_void "$p" "the appended block is not exactly the two ignore lines over unchanged pre-PR content"
      fi ;;
    *)
      identity_void "$p" "outside the template set — topic 10: one file outside that list is one file nobody reviewed" ;;
  esac
done <<< "$CHANGED_PATHS"

if [[ "$IDENTITY_STATE" == "proven" ]]; then
  echo "  identity:     PROVEN — every changed path matches its template as normalized bytes"
else
  echo "  identity:     FAILED — $IDENTITY_FAIL_PATH: $IDENTITY_FAIL_REASON" >&2
  echo "                No fan-out, no auto-merge. This PR takes the full AI-review stage." >&2
  add_flag "identity-failed"
fi

# ---------------------------------------------------------------------------------------
# 8d. SOURCE-PR VALIDATION (#97 — docs/sop/10-ai-review.md, "The evidence the PR must carry")
#
# The carve-out's second condition, and the one it would be easiest to fake. A source is a PR that
# is MERGED, in wp-github-sop, whose review PASSED, ON THE EXACT COMMIT WHOSE BYTES ARE BEING
# COPIED. All four are checked against the forge; none is taken from the command line except the
# number itself:
#
#   1. merged                     `.merged` on the PR object
#   2. reviewed, and it passed    main-wolfpack's LATEST submitted verdict on the PR is APPROVE, or
#                                 the native Codex verdict is clean and the PR merged on it (#234)
#   3. pinned to the merged head  that review's commit == the PR's own head SHA
#   4. THE BYTES STILL MATCH      every template behind a changed path is re-fetched at that SHA
#                                 and compared, normalized, with what is about to be copied
#   5. THAT REVIEW READ THEM      every one of those paths is in the source PR's OWN changed-file
#                                 set, so the review actually looked at the bytes being inherited
#
# (4) and (5) are the checks that make the other three worth anything, and they fail in opposite
# directions. (4) catches a source whose templates MOVED ON after its review — reviewed in
# August, edited in September, and nothing in the PR number says so. (5) catches the easier and
# more likely mistake: a perfectly good, recently approved PR that simply never touched these
# files. A template unchanged for a month is byte-identical at every commit since, so (4) alone
# passes for ANY approved PR that post-dates it — which would make every approved PR in the
# repository a valid source for every byte. Topic 10 says a source is "the PR where this exact
# template set was REVIEWED and merged": presence at a commit is not review of it.
#
# (2) reads the LATEST verdict rather than filtering for an APPROVE and keeping the last one left.
# The reviewer can approve a commit and then submit CHANGES_REQUESTED against that same commit
# minutes later — PR #103's own history did exactly that — and topic 10 excludes a PR merged
# over an open P0/P1 under an Admin override. Filtering the blocking verdict out before choosing
# would make precisely that override invisible here.
#
# The native verdict is read by `check-codex-verdict.py --source`, which runs the gate's own parser
# and keeps the gate's exception: a PR that edits an `AGENTS.md` never passes on it, because Codex
# reads its rules from that PR's own head. It also refuses a source merged on an Admin override.
#
# `--source-review-sha` waives (2) alone, and only for a pre-2026-09-02 source that has no verdict
# object to read; it still has to satisfy (3), (4) and (5), and it is written into the PR body.
# ---------------------------------------------------------------------------------------

SOURCE_NOTE=""
SOURCE_PRE_VERDICT=false

# The native half of (2) and (3), delegated: check-codex-verdict.py runs the GATE'S OWN parser at the
# merged head and adds the facts about the merge. Prints its key=value lines.
native_source_verdict() {
  local py
  for py in python3 python; do
    # Run it, do not just find it: on Windows `python3` can be the Store stub, which only fails.
    "$py" -c '' >/dev/null 2>&1 || continue
    "$py" "$SOP_ROOT/scripts/check-codex-verdict.py" --source "$SOURCE_REPO" "$SOURCE_PR" 2>/dev/null | tr -d '\r'
    return 0
  done
  echo "reason=no working python3 on this machine to read it with"
}

# Conditions (1) to (3). `--self-test` runs the block between these markers with `gh` stubbed.
# >>> source-review
validate_source_review() {
  local meta merged head merged_at approve_sha
  meta="$(gh api "repos/$SOURCE_REPO/pulls/$SOURCE_PR" --jq '[(.merged|tostring), (.head.sha // ""), (.merged_at // "-")] | join(" ")' 2>/dev/null || true)"
  if [[ -z "$meta" ]]; then
    SOURCE_NOTE="cannot read $SOURCE_REPO#$SOURCE_PR — does it exist, and are you authenticated?"
    return 1
  fi
  read -r merged head merged_at <<< "$meta"
  if [[ "$merged" != "true" ]]; then
    SOURCE_NOTE="$SOURCE_REPO#$SOURCE_PR is not merged; an unmerged PR is not a source (topic 10)"
    return 1
  fi

  # One line per submitted VERDICT (a bare `--comment` review is not a verdict and is ignored),
  # as `<submitted_at> <state> <commit_id>`. Emitting per-review and sorting here — rather than
  # asking jq for `last` — is deliberate on two counts: `gh api --paginate --jq` applies the filter
  # to EACH PAGE, so an aggregate like `last` would silently mean "last of the final page", and
  # sorting on the ISO-8601 timestamp makes the answer independent of the order GitHub returns.
  local verdicts latest_state latest_at
  if ! verdicts="$(gh api "repos/$SOURCE_REPO/pulls/$SOURCE_PR/reviews" --paginate \
    --jq ".[] | select(.user.login == \"$REVIEWER_LOGIN\" and (.state == \"APPROVED\" or .state == \"CHANGES_REQUESTED\")) | \"\(.submitted_at) \(.state) \(.commit_id)\"" 2>/dev/null)"; then
    # A read that failed could be hiding a CHANGES_REQUESTED, and the native path below would then
    # accept what that verdict blocks.
    SOURCE_NOTE="cannot read the submitted reviews of $SOURCE_REPO#$SOURCE_PR, so a blocking verdict cannot be ruled out"
    return 1
  fi
  read -r latest_at latest_state approve_sha <<< "$(printf '%s\n' "$verdicts" | grep -v '^[[:space:]]*$' | sort | tail -n 1)"
  [[ "$latest_state" == "APPROVED" ]] || approve_sha=""

  # A LATER CHANGES_REQUESTED beats an earlier APPROVE on the same commit. The reviewer can, and on
  # PR #103 did, approve a head and then submit CHANGES_REQUESTED against that same head minutes
  # afterwards; topic 10 excludes a PR merged over an open P0/P1 under an Admin override, so
  # filtering the blocking verdict out before choosing would make exactly that case invisible here.
  # It beats a clean native verdict too, until the identity that submits it is retired (#214).
  if [[ "$latest_state" == "CHANGES_REQUESTED" ]]; then
    SOURCE_NOTE="$REVIEWER_LOGIN's LATEST verdict on $SOURCE_REPO#$SOURCE_PR is CHANGES_REQUESTED, submitted $latest_at. An earlier APPROVE does not survive it — topic 10 excludes a PR merged over an open P0/P1 under an Admin override, and that is this shape. Not a source"
    return 1
  fi

  if [[ -n "$approve_sha" && "$approve_sha" == "$head" ]]; then
    SOURCE_SHA="$head"
    SOURCE_NOTE="APPROVE by $REVIEWER_LOGIN pinned to $SOURCE_SHA, and it is that reviewer's latest verdict on the PR (submitted $latest_at)"
    return 0
  fi

  # No APPROVE at the merged head: the native verdict is the other review that can have passed.
  local native native_reason
  native="$(native_source_verdict || true)"
  native_reason="$(sed -n 's/^reason=//p' <<< "$native" | head -n 1)"
  if grep -qx 'verdict=clear' <<< "$native" && grep -qxF "head=$head" <<< "$native"; then
    SOURCE_SHA="$head"
    SOURCE_NOTE="native Codex review clean at $SOURCE_SHA (completed, no unresolved findings, posted by the app before the merge, no Admin override)"
    return 0
  fi
  native_reason="${native_reason:-the verdict could not be read}"

  if [[ -n "$approve_sha" ]]; then
    SOURCE_NOTE="the APPROVE by $REVIEWER_LOGIN is pinned to $approve_sha but the PR merged $head — reviewed at one commit, merged at another. The native verdict does not cover it either: $native_reason"
    return 1
  elif [[ -n "$SOURCE_REVIEW_SHA" ]]; then
    # The escape waives ONE thing — the existence of a verdict object — and the three checks below
    # are what stop it from becoming a way to assert any SHA at all. Without them, any merged PR
    # that never had a review would qualify simply by having its public head SHA typed back in.
    if [[ "$SOURCE_REVIEW_SHA" != "$head" ]]; then
      SOURCE_NOTE="--source-review-sha $SOURCE_REVIEW_SHA does not equal the merged head $head; the pre-verdict escape waives the verdict object, never the pinning"
      return 1
    fi
    if [[ -z "$SOURCE_REVIEW_RUN" ]]; then
      SOURCE_NOTE="--source-review-sha needs --source-review-run <run-id> naming the evidence pack whose findings.json shows no P0/P1 open at that SHA. The pack cannot be fetched from the forge, so the run id is what puts a name on the assertion and gets written into the PR body; an anonymous assertion is not evidence"
      return 1
    fi
    if [[ "$merged_at" == "-" || -z "$merged_at" ]] || ! [[ "$merged_at" < "$PRE_VERDICT_BOUNDARY" ]]; then
      SOURCE_NOTE="$SOURCE_REPO#$SOURCE_PR merged at ${merged_at:-unknown}, which is not before $PRE_VERDICT_BOUNDARY. From that date the AI Reviewer submits a verdict object, so a missing one is a fact about THIS review, not about the era — the pre-verdict escape does not cover it. Get the review, or take the full stage"
      return 1
    fi
    SOURCE_SHA="$head"
    SOURCE_PRE_VERDICT=true
    SOURCE_NOTE="pre-verdict source, merged $merged_at, before the $PRE_VERDICT_BOUNDARY boundary (a review of that era ended in comments, not an APPROVE object); reviewed SHA $SOURCE_SHA asserted by the Admin from evidence pack \`$SOURCE_REVIEW_RUN\`, whose findings.json shows no P0/P1 open at it"
    add_flag "source-pre-verdict"
  else
    SOURCE_NOTE="no passing review on $SOURCE_REPO#$SOURCE_PR: no APPROVE by $REVIEWER_LOGIN, and no native Codex verdict that counts ($native_reason). If this is a pre-verdict source — merged before $PRE_VERDICT_BOUNDARY, when a review ended in comments rather than a verdict object — re-run with --source-review-sha <the SHA its findings.json was written against> AND --source-review-run <that run id>. Otherwise this PR simply has no passing review to inherit, and the fan-out is refused"
    return 1
  fi
}
# <<< source-review

validate_source_pr() {
  local sp tpl out src_files
  validate_source_review || return 1

  # (5) — the source PR's review actually READ these paths.
  #
  # Presence at a commit is not review of it. Check (4) proves the bytes at the reviewed commit are
  # the bytes about to be copied, but a template that has not changed for a month is byte-identical
  # at EVERY commit since — so without this check any approved, merged PR in the repository is a
  # valid source for every template, and the inherited review becomes a formality attached to a
  # number. Topic 10 says a source is "the PR where this exact template set was REVIEWED and
  # merged"; that is a claim about the source PR's own diff, and this is where it is tested.
  #
  # One line per changed file (per-page safe, like the verdict query above). An empty list is a
  # refusal, never a pass: if the changed-file set cannot be read, nothing below can be established.
  src_files="$(gh api "repos/$SOURCE_REPO/pulls/$SOURCE_PR/files" --paginate \
    --jq '.[].filename' 2>/dev/null || true)"
  if [[ -z "$src_files" ]]; then
    SOURCE_NOTE="cannot read the changed-file list of $SOURCE_REPO#$SOURCE_PR, so it is impossible to tell which paths that review actually read. A source whose diff cannot be established is not a source"
    return 1
  fi

  source_pr_changed() { printf '%s\n' "$src_files" | grep -qxF "$1"; }

  # (4) — the bytes at the reviewed commit are the bytes being copied.
  mkdir -p "$TMP/src-at-source"
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    sp="$(source_path_for "$p")"
    [[ -n "$sp" ]] || continue
    tpl="$(local_template_for "$p")"
    if ! source_pr_changed "$sp"; then
      SOURCE_NOTE="\`$sp\` was never changed by $SOURCE_REPO#$SOURCE_PR — it merely EXISTED at the reviewed commit $SOURCE_SHA, so that review read none of these bytes. A source is the PR where THIS template set was reviewed (topic 10), not any approved PR that happens to post-date it. Name the PR that reviewed \`$sp\`, or take the full AI-review stage"
      return 1
    fi
    out="$TMP/src-at-source/$(printf '%s' "$sp" | tr '/' '_')"
    if ! gh api -H "Accept: application/vnd.github.raw" \
         "repos/$SOURCE_REPO/contents/$sp?ref=$SOURCE_SHA" > "$out" 2>/dev/null; then
      SOURCE_NOTE="\`$sp\` does not exist at the reviewed commit $SOURCE_SHA — those bytes were never in that review"
      return 1
    fi
    if ! same_normalized "$out" "$tpl"; then
      SOURCE_NOTE="\`$sp\` at the reviewed commit $SOURCE_SHA differs from the bytes about to be copied into \`$p\` — the template moved on after the review"
      return 1
    fi
  done <<< "$CHANGED_PATHS"

  # `.gitignore` has no template file behind it — the two lines inserted are CONSTANTS IN THIS
  # SCRIPT — so the loop above skipped it, and skipping it quietly would have left one changed path
  # in a fan-out whose bytes are tied to nothing that was reviewed. The thing that has to match at
  # the reviewed commit is therefore this script's own declarations: if `IGNORE_COMMENT` or
  # `IGNORE_LINE` changed after the source review, the lines being inserted are not the lines that
  # review saw, and the carve-out does not cover them.
  if printf '%s\n' "$CHANGED_PATHS" | grep -qx '\.gitignore'; then
    if ! source_pr_changed "scripts/retrofit-repo.sh"; then
      SOURCE_NOTE="\`.gitignore\` is in the changed set, but $SOURCE_REPO#$SOURCE_PR never changed \`scripts/retrofit-repo.sh\` — the two inserted ignore lines are constants in that file, so that review never read them either. Name the PR that reviewed them, or take the full AI-review stage"
      return 1
    fi
    out="$TMP/src-at-source/_scripts_retrofit-repo.sh"
    if ! gh api -H "Accept: application/vnd.github.raw" \
         "repos/$SOURCE_REPO/contents/scripts/retrofit-repo.sh?ref=$SOURCE_SHA" > "$out" 2>/dev/null; then
      SOURCE_NOTE="\`.gitignore\` is in the changed set, but \`scripts/retrofit-repo.sh\` cannot be read at the reviewed commit $SOURCE_SHA, so the two inserted ignore lines cannot be tied to anything that was reviewed"
      return 1
    fi
    local self="$SOP_ROOT/scripts/retrofit-repo.sh" k
    for k in IGNORE_COMMENT IGNORE_LINE; do
      if [[ "$(grep -m1 "^$k=" "$out" | tr -d '\r')" != "$(grep -m1 "^$k=" "$self" | tr -d '\r')" ]]; then
        SOURCE_NOTE="the \`$k\` line inserted into \`.gitignore\` differs from \`scripts/retrofit-repo.sh\`'s own \`$k\` at the reviewed commit $SOURCE_SHA — the ignore text changed after that review, so those bytes were never reviewed there"
        return 1
      fi
    done
  fi

  return 0
}

if [[ -n "$SOURCE_PR" ]]; then
  if [[ "$IDENTITY_STATE" != "proven" ]]; then
    SOURCE_STATE="not-checked"
    echo "  source PR:    not validated — identity is not proven, so there is no inherited review to claim"
  elif validate_source_pr; then
    SOURCE_STATE="$SOURCE_PR"
    FANOUT=true
    echo "  source PR:    VERIFIED — $SOURCE_REPO#$SOURCE_PR, $SOURCE_NOTE"
    echo "                every template behind a changed path re-fetched at that commit and matched"
  else
    SOURCE_STATE="rejected"
    echo "  source PR:    REJECTED — $SOURCE_NOTE" >&2
    echo "                No fan-out, no auto-merge. This PR takes the full AI-review stage." >&2
    add_flag "source-pr-rejected"
  fi
fi

if $FANOUT; then
  echo "  carve-out:    CLAIMED — 'sop-fanout', no 'needs-ai-review', no review request"
  echo "                (docs/sop/10-ai-review.md, the byte-identical fan-out carve-out)"
  # The two cases are not the same, and the difference is the repo's integration branch, not a
  # flag. A `develop` repo needs 0 approvals and the gate check, both satisfiable by this PR. A
  # Lightweight repo's `sop-main` needs one CODE OWNER approval, and the fan-out's author IS the
  # code owner — there is no approval to collect, so there is nothing for auto-merge to wait for
  # and enabling it would just be a merge with extra steps. Those PRs are listed for the Admin.
  # Step 8b flagged `pr-left-open` when it computed the tier; the carve-out has now contradicted
  # it, so it is withdrawn rather than left to disagree with `automerge=`.
  remove_flag "pr-left-open"
  add_flag "sop-fanout"
  # A PRE-VERDICT SOURCE NEVER AUTO-MERGES, whatever the integration branch. The escape rests on
  # an evidence pack that lives in a git-ignored folder on someone's machine: the script can require
  # its run id and write it into the PR body, but it cannot fetch the pack and cannot check it. An
  # unverifiable assertion may MARK a PR; it must not MERGE one unattended. So the escape's reach
  # stops at the label, and a human decides the merge — which is where an assertion nobody can
  # verify belongs. This is what closes the F-002 failure scenario rather than only narrowing it:
  # the caller-supplied SHA can no longer end in an unattended merge, only in a PR on the Admin's
  # list.
  if $SOURCE_PRE_VERDICT; then
    AUTOMERGE_DECISION="listed-pre-verdict"
    add_flag "pre-verdict-not-auto-merged"
    echo "  auto-merge:   NO — the source is PRE-VERDICT: its review is asserted from an evidence pack"
    echo "                this script cannot fetch or check. The PR will be LISTED for the Admin and"
    echo "                merged by nothing here, even though '$REPO' integrates on '$DEFAULT_BRANCH'"
  elif [[ "$DEFAULT_BRANCH" == "develop" ]]; then
    AUTOMERGE_DECISION="auto"
    echo "  auto-merge:   ELIGIBLE — '$REPO' integrates on 'develop'"
  else
    AUTOMERGE_DECISION="listed-main-only"
    echo "  auto-merge:   NO — '$REPO' integrates on '$DEFAULT_BRANCH'; the PR will be LISTED for the"
    echo "                Admin and merged by nothing in this script"
  fi
fi

# Render one "class — files" block for the PR body. Prints nothing for an empty class.
risk_class_block() {
  local label="$1" paths="$2"
  [[ -n "$paths" ]] || return 0
  echo "- **$label**"
  printf '%s' "$paths" | sed 's/^/  - `/; s/$/`/'
}

# ---------------------------------------------------------------------------------------
# 9. PR body
# ---------------------------------------------------------------------------------------

BODY_FILE="$TMP/pr-body.md"
{
  echo "## Summary"
  echo
  if $RESTORE_MODE; then
    echo "**Rollback.** Restores \`.github/workflows/\` in \`$REPO\` to \`assets/workflows/\` as it stood"
    echo "at \`$RESTORE_REV\` in"
    echo "[\`wolfpackdata/wp-github-sop-public\`](https://github.com/wolfpackdata/wp-github-sop-public) — byte for"
    echo "byte, LF-normalized. Nothing else in the repo is touched and no file is deleted."
  else
    echo "Brings \`$REPO\` up to the Wolfpack GitHub SOP baseline: the canonical"
    echo "\`.github/CODEOWNERS\`, the SOP workflows, plus the agent contract files where the"
    echo "repo had none. The issue and PR templates are **not** here: they are GitHub default"
    echo "community health files, served to this repo by \`wolfpackdata/.github\`"
    echo "(\`docs/sop/07-sop-cross-links.md\`). \`CODEOWNERS\` is never inherited, so it stays."
  fi
  echo "Produced by the SOP retrofit script (\`scripts/retrofit-repo.sh\` in"
  echo "[\`wolfpackdata/wp-github-sop-public\`](https://github.com/wolfpackdata/wp-github-sop-public)) —"
  echo "**no issue, under the trivial-edit carve-out; the review stage still applies.**"
  echo
  echo "Files added or updated:"
  echo
  echo "$CHANGED_PATHS" | sed 's/^/- `/; s/$/`/'
  echo
  echo "Labels were bootstrapped separately with \`scripts/bootstrap-labels.sh\` (idempotent)."
  echo "This PR does **not** touch rulesets; those are applied afterwards by"
  echo "\`scripts/bootstrap-org-rulesets.sh\`."
  echo
  echo "## Related issues"
  echo
  echo "None — the trivial-edit carve-out (\`docs/sop/01-branch-model.md\`) covers the missing"
  echo "**issue**. It has never covered the **review stage**, and this PR takes it."
  echo
  echo "## Risk tier"
  echo
  if $RISK_TIERED; then
    echo "**risk-tiered → AI review required.** Computed from this PR's own changed-file set —"
    echo "not asserted by the script — which contains: \`$RISK_CLASSES\`."
    echo
    risk_class_block "CI configuration (\`.github/workflows/\`)" "$CI_PATHS"
    risk_class_block "Repository configuration (\`CODEOWNERS\`)" "$CONFIG_PATHS"
    risk_class_block "Agent contracts — what every later agent obeys" "$AGENT_PATHS"
    if [[ -n "$UNCLASSIFIED_PATHS" ]]; then
      # Accounted for explicitly so the three blocks above plus this one cover every changed
      # file — a reviewer can see nothing was quietly left out of the classification.
      echo "- **Not in any risk class** (present in the diff, did not raise the tier)"
      printf '%s' "$UNCLASSIFIED_PATHS" | sed 's/^/  - `/; s/$/`/'
    fi
    echo
    echo "\`docs/sop/10-ai-review.md\` puts CI, rulesets, repository configuration, and the SOP /"
    echo "skills that other agents obey in the risk tier, and **the tier is about what the diff"
    echo "touches, not how big it is**. A retrofit PR is risk-tiered by construction: every file"
    echo "the script writes lands in one of the three risk classes except \`.gitignore\`, which"
    echo "never opens a PR on its own — so there is no retrofit diff that is not risk-tiered."
  else
    echo "**low.** Computed from this PR's own changed-file set — not asserted by the script —"
    echo "which contains no CI, repository-configuration, or agent-contract path:"
    echo
    printf '%s' "$UNCLASSIFIED_PATHS" | sed 's/^/- `/; s/$/`/'
    echo
    echo "This outcome is not expected from a retrofit and is worth a second look before merge."
  fi
  echo
  echo "## Byte-identity and the inherited review"
  echo
  if $FANOUT; then
    echo "**This PR claims [the byte-identical fan-out carve-out](https://github.com/wolfpackdata/wp-github-sop-public/blob/develop/docs/sop/10-ai-review.md#the-byte-identical-fan-out-carve-out)**"
    echo "and therefore carries \`sop-fanout\`, **not** \`needs-ai-review\`, and **no review request**."
    echo "It opens no review stage of its own because it opens no question a reviewer has not already"
    echo "answered — on these exact bytes."
    echo
    echo "**The source.** [\`$SOURCE_REPO\`#$SOURCE_PR](https://github.com/$SOURCE_REPO/pull/$SOURCE_PR)"
    echo "— merged, $SOURCE_NOTE."
    echo "Reviewed SHA: \`$SOURCE_SHA\`."
    echo
    echo "**The templates, and the proof.** Every changed path below was compared as **normalized"
    echo "bytes** (line endings, and only line endings) against the template behind it, and the"
    echo "template itself was **re-fetched from \`$SOURCE_REPO\` at \`$SOURCE_SHA\`** and matched — so"
    echo "the bytes in this PR are provably the bytes that were reviewed, not merely bytes from a file"
    echo "with the same name."
    echo
    echo "| Path | Case | Compared against |"
    echo "|---|---|---|"
    printf '%s' "$IDENTITY_ROWS"
    echo
    echo "No hand edit, no conflict resolution, and no path outside the template set — any one of"
    echo "those voids the claim, and the script refuses the carve-out rather than asserting it."
  elif [[ "$IDENTITY_STATE" == "failed" ]]; then
    echo "**Not claimed — byte-identity FAILED.** \`$IDENTITY_FAIL_PATH\`: $IDENTITY_FAIL_REASON"
    echo
    echo "This PR takes the full AI-review stage. Nothing was auto-merged."
  elif [[ -z "$SOURCE_PR" ]]; then
    echo "**Not claimed — no \`--source-pr\` was given**, so there is no reviewed source to inherit"
    echo "from. Byte-identity was still computed and came out \`$IDENTITY_STATE\`."
    echo "This PR takes the full AI-review stage."
  else
    echo "**Not claimed — the source PR was rejected.** $SOURCE_NOTE"
    echo
    echo "This PR takes the full AI-review stage. Nothing was auto-merged."
  fi
  echo
  echo "## Acceptance criteria met"
  echo
  echo "- [x] Canonical \`CODEOWNERS\` present. The issue forms and PR template are inherited"
  echo "      from \`wolfpackdata/.github\` and are deliberately **not** copied in — a local"
  echo "      copy would shadow the org default. A local copy already in this repo is left"
  echo "      alone; removing those is a separate, deliberate fleet sweep."
  # The carrier line states WHICH shape and HOW IT WAS CHOSEN, and asserts nothing about the
  # repository's visibility that this run did not read (PR112-002). Inferring "this repo is
  # public" from the fact that copies were installed is exactly backwards when `--local-copies`
  # forced them onto a private repo, and the PR body is the durable half of the audit trail.
  if [[ "$WORKFLOWS_STATE" == "copy" ]]; then
    echo "- [x] SOP workflows installed under \`.github/workflows/\` as **standalone copies**,"
    echo "      byte-for-byte from \`assets/workflows-local/\` — shape **$WORKFLOW_MODE_ORIGIN**."
    echo "      A public repository cannot resolve a reusable workflow in the private"
    echo "      \`wp-github-sop\`, so a public repo carries the logic instead of calling it"
    echo "      (recommendation J, \`docs/sop/10-ai-review.md\`). A later gate change reaches a repo"
    echo "      on this shape by re-running the retrofit, **not** by moving the \`workflows-v1\` tag."
  else
    echo "- [x] SOP workflows installed under \`.github/workflows/\` as **caller stubs**, byte-for-byte"
    echo "      from \`assets/workflows/\`, pinned"
    echo "      \`wolfpackdata/wp-github-sop-public/.github/workflows/<file>@workflows-v1\` — shape"
    echo "      **$WORKFLOW_MODE_ORIGIN**. The logic lives in one place; a later gate change reaches"
    echo "      this repo by moving that tag (\`docs/sop/10-ai-review.md\`). The stubs own the trigger"
    echo "      list and the token permissions, because a called workflow's permissions can only be"
    echo "      downgraded by the callee, never escalated."
  fi
  if [[ "$WORKFLOW_MODE_ORIGIN" == forced* ]]; then
    echo "      ⚠ **The shape was FORCED, not derived from this repository's visibility.** A stub in"
    echo "      a public repo never starts, and a standalone copy in a private repo is a second copy"
    echo "      of the logic that nothing keeps current — confirm this override was intended before"
    echo "      merging (\`docs/sop/10-ai-review.md\`)."
  fi
  echo "      Includes \`fixed-on-develop.yml\`, which labels the issues a merged PR delivers — its"
  echo "      \`Delivers: #N\` lines, else its \`prefix/N-slug\` branch number; \`Refs #N\` labels nothing"
  echo "      (\`docs/sop/03-issues-and-labels.md\`). The AI-review gate reports but blocks nothing"
  echo "      until its check is marked required in the \`sop-develop\` and \`sop-main\` rulesets."
  echo "- [x] \`AGENTS.md\` present (added only where absent; an existing one is left alone)."
  echo "- [x] \`CLAUDE.md\` present (added only where absent; an existing one is never restructured)."
  echo "- [x] SOP label set ensured on the repo."
  if [[ "$GITIGNORE_STATE" == "Y" ]]; then
    echo "- [x] \`.gitignore\` ignores \`.code-review-runs/\` — the AI Reviewer's evidence packs are never committed"
    echo "      (\`docs/sop/10-ai-review.md\`). Added here because this PR was already touching the repo; it is never"
    echo "      a standalone reason to open one."
  fi
  echo
  echo "## Local verification results"
  echo
  echo '```'
  echo "N/A — configuration and documentation only; no code, no build, no test suite touched."
  echo "The files are byte-for-byte copies of the canonical originals in wp-github-sop."
  echo '```'
  echo
  echo "## Review handoff"
  echo
  if $FANOUT; then
    echo "**Inherited, not requested.** This PR cites the review on"
    echo "[\`$SOURCE_REPO\`#$SOURCE_PR](https://github.com/$SOURCE_REPO/pull/$SOURCE_PR) at"
    echo "\`$SOURCE_SHA\` rather than opening one of its own — see *Byte-identity and the inherited"
    echo "review* above. It is still a **risk-tiered** PR; the carve-out is about **where the review"
    echo "happened**, not about the tier."
    echo
    if [[ "$AUTOMERGE_DECISION" == "listed-pre-verdict" ]]; then
      echo "The inherited review is a **pre-verdict** one — asserted by the Admin from evidence pack"
      echo "\`$SOURCE_REVIEW_RUN\`, a folder that lives outside every repo and that this script can"
      echo "neither fetch nor check. **So this PR does not auto-merge, whatever its integration branch.**"
      echo "An assertion nobody can verify may mark a PR; it may not merge one unattended. It is listed"
      echo "for the **Admin**, who merges it after reading that pack, with a provenance comment naming"
      echo "the pack and what it showed."
    elif [[ "$AUTOMERGE_DECISION" == "listed-main-only" ]]; then
      echo "\`$REPO\`'s integration branch is \`$DEFAULT_BRANCH\`, so **this PR cannot auto-merge and must"
      echo "not be made to**: \`sop-main\` requires a Code Owner approval that the author of this PR"
      echo "cannot give. It is **listed for the Admin**, who merges it by hand or with the ruleset"
      echo "bypass, per PR, on their own instruction — with a provenance comment in this timeline."
      echo "**No script merges it.**"
    else
      echo "GitHub **auto-merge (squash)** was enabled on this PR: the gate check is green from the"
      echo "start because \`needs-ai-review\` was never applied, so it lands once the repo's other"
      echo "required checks pass."
    fi
  elif $RISK_TIERED; then
    echo "**Pending — the AI-review stage must complete before this PR merges.** The retrofit"
    echo "script applied \`needs-ai-review\` and left this PR **open**: it did not claim the"
    echo "byte-identical fan-out carve-out, so this diff takes its own review. Removing the label"
    echo "is the deliberate act asserting the stage is closed out, and merging afterwards is the"
    echo "reviewer loop's job (\`docs/sop/10-ai-review.md\`)."
  else
    echo "**Not requested — the computed tier is low.** The retrofit script did **not** merge this"
    echo "PR. Merge it by hand once the local gate is satisfied."
  fi
  if [[ -n "$FLAGS" ]]; then
    echo
    echo "## Flagged for follow-up"
    echo
    echo "$FLAGS" | tr ',' '\n' | sed 's/^/- /'
    # Only explain the placeholder when one was actually left in. Since #45 every risk-tiered PR
    # carries flags, so an unconditional placeholder note would appear on PRs that have none.
    if [[ "$FLAGS" == *"-placeholder"* ]]; then
      echo
      echo "A \`<REQUIRED …>\` placeholder is left in on purpose: the description was not"
      echo "available in the repo and is never invented. Fill it in and commit."
    fi
  fi
} > "$BODY_FILE"

# ---------------------------------------------------------------------------------------
# 10. Branch, commit, push, PR — then label, and at most hand the PR to GitHub's auto-merge.
#
# There is still no `--merge` opt-in and this script still runs no blocking merge: the only
# `gh pr merge` below is `--auto`, which does not merge anything — it tells GitHub to merge the PR
# itself once the branch protections are satisfied. That is the whole of the narrowing, and it is
# reachable only when step 8c proved byte-identity AND step 8d verified the source PR AND the
# repo's integration branch is `develop`.
#
# Everything else is unchanged. A PR that is risk-tiered without the carve-out gets
# `needs-ai-review` and is left open, exactly as before — merging it is gated on the AI-review
# stage completing, which happens after this process has exited, in the reviewer loop, whose job
# the label removal and the merge both are. And a `main`-only repo's PR is LISTED under every flag
# and every combination of them: `sop-main` requires a Code Owner approval this author cannot give,
# so there is nothing here that can legitimately merge it and nothing here that tries.
# ---------------------------------------------------------------------------------------

if $DRY_RUN; then
  echo "  DRY RUN would run:"
  echo "    git -C <clone> switch -c $BRANCH"
  echo "    git -C <clone> add -A"
  echo "    git -C <clone> commit -m \"$COMMIT_MSG\""
  echo "    git -C <clone> push -u origin $BRANCH"
  echo "    gh pr create -R $REPO --base $DEFAULT_BRANCH --head $BRANCH --title \"$COMMIT_MSG\" --body-file <generated>"
  if $FANOUT; then
    echo "    gh pr edit -R $REPO $BRANCH --add-label sop-fanout"
    echo "    (NOT 'needs-ai-review', and NO review request — the carve-out is claimed: identity"
    echo "     PROVEN and source $SOURCE_REPO#$SOURCE_PR verified at $SOURCE_SHA)"
    if [[ "$AUTOMERGE_DECISION" == "auto" ]]; then
      echo "    gh pr merge <pr-url> --auto --squash"
      echo "    (auto-merge WOULD be enabled — '$REPO' integrates on 'develop'. If GitHub refused it,"
      echo "     the real run would say so loudly and print: gh api -X PATCH repos/$REPO -F allow_auto_merge=true)"
    elif [[ "$AUTOMERGE_DECISION" == "listed-pre-verdict" ]]; then
      echo "    (NO merge — the source is PRE-VERDICT, so this PR would be LISTED for the Admin whatever"
      echo "     the integration branch: an assertion this script cannot check may mark a PR, not merge one)"
    else
      echo "    (NO merge — '$REPO' integrates on '$DEFAULT_BRANCH'. The PR would be LISTED for the Admin,"
      echo "     who merges it by hand or with: gh pr merge <pr-url> -R $REPO --merge --admin)"
    fi
  elif $RISK_TIERED; then
    echo "    gh pr edit -R $REPO $BRANCH --add-label needs-ai-review"
    echo "    (no merge — computed risk-tiered ($RISK_CLASSES); PR left open for the AI-review stage)"
  else
    echo "    (no merge — this script never merges; computed tier is low, merge by hand)"
  fi
  echo "  ----- PR body that would be posted -----"
  sed 's/^/  | /' "$BODY_FILE"
  echo "  ----------------------------------------"
  PR_STATE="dry-run"
  # Never `enabled` or `listed-main-only` from a dry run: those name actions taken at GitHub, and a
  # dry run took none (#46 is the same lesson about the results file). But `dry` alone would throw
  # away the decision the run exists to report — a reconnaissance sweep has to be able to answer
  # "which of these would auto-merge, and which would land in the Admin's list?" before anything is
  # pushed. So the prefix says it did not happen and the suffix says what would have.
  case "$AUTOMERGE_DECISION" in
    auto)             AUTOMERGE_STATE="dry-auto" ;;
    listed-main-only)   AUTOMERGE_STATE="dry-listed" ;;
    listed-pre-verdict) AUTOMERGE_STATE="dry-listed-pre-verdict" ;;
    *)                AUTOMERGE_STATE="dry" ;;
  esac
  emit_result
  exit 0
fi

git -C "$CLONE" switch -c "$BRANCH"
git -C "$CLONE" add -A
git -C "$CLONE" commit -q -m "$COMMIT_MSG"
git -C "$CLONE" push -u origin "$BRANCH"      # never --force

PR_URL="$(gh pr create -R "$REPO" \
  --base "$DEFAULT_BRANCH" --head "$BRANCH" \
  --title "$COMMIT_MSG" --body-file "$BODY_FILE")"

echo "  PR:           $PR_URL"
PR_STATE="$PR_URL"

# The label is what the merge gate reads (assets/workflows/ai-review-gate.yml), so it goes on
# before anyone can press merge. A failure here is flagged, never swallowed: an unlabeled
# risk-tiered PR is a mergeable risk-tiered PR.
if $FANOUT; then
  # `sop-fanout` is not decoration. Without it this PR is indistinguishable from an ordinary
  # low-risk one — it carries no `needs-ai-review` by design — so a failure to apply it is a
  # failure that has to be seen, not a cosmetic one.
  FANOUT_MARKED=true
  if gh pr edit -R "$REPO" "$BRANCH" --add-label sop-fanout >/dev/null; then
    echo "  review:       'sop-fanout' applied — the review on $SOURCE_REPO#$SOURCE_PR is inherited"
    echo "                (no 'needs-ai-review' and no review request: this PR cites a review, it does"
    echo "                 not request one — 35 fan-outs must not become 35 requests in one mailbox)"
  else
    FANOUT_MARKED=false
    # The `sop-fanout` flag was raised in step 8d when the carve-out was claimed; the marker did not
    # actually land, so it is withdrawn rather than left sitting beside `sop-fanout-label-failed`
    # telling the opposite story.
    remove_flag "sop-fanout"
    echo "  review:       FAILED to apply 'sop-fanout'. This PR carries no 'needs-ai-review' either," >&2
    echo "                so right now it looks like an ordinary low-risk PR. Apply it by hand:" >&2
    echo "                  gh pr edit -R $REPO $BRANCH --add-label sop-fanout" >&2
    add_flag "sop-fanout-label-failed"
  fi

  # The marker is a PRECONDITION of auto-merge, not a decoration alongside it. `sop-fanout` is the
  # only thing on an auto-merging fan-out that says a review was inherited rather than skipped —
  # `needs-ai-review` is deliberately absent, so a PR that lands unmarked lands looking exactly like
  # an ordinary low-risk PR that nobody reviewed, and the merge is not undoable. So a failed marker
  # stops the merge, and the fail-safe is the label that BLOCKS: `needs-ai-review` turns the gate
  # check red, which is the safe direction to fail in.
  if ! $FANOUT_MARKED; then
    AUTOMERGE_STATE="blocked-no-marker"
    add_flag "auto-merge-blocked-no-marker"
    echo "  merge:        NOT ENABLED — auto-merge is gated on the marker, and the marker failed." >&2
    echo "                An unmarked fan-out that merges is indistinguishable from an unreviewed PR," >&2
    echo "                and merging is not undoable." >&2
    if gh pr edit -R "$REPO" "$BRANCH" --add-label needs-ai-review >/dev/null 2>&1; then
      echo "                'needs-ai-review' applied as the fail-safe: the gate now blocks this PR." >&2
      echo "                Fix the label and re-run, or let it take the full stage." >&2
      add_flag "fanout-fell-back-to-review"
    else
      echo "                AND the fail-safe label ALSO failed. This PR is unmarked AND unblocked." >&2
      echo "                Label it by hand now:" >&2
      echo "                  gh pr edit -R $REPO $BRANCH --add-label needs-ai-review" >&2
      add_flag "pr-unmarked-and-unblocked"
    fi
  elif [[ "$AUTOMERGE_DECISION" == "auto" ]]; then
    if MERGE_OUT="$(gh pr merge "$PR_URL" --auto --squash 2>&1)"; then
      AUTOMERGE_STATE="enabled"
      echo "  merge:        GitHub AUTO-MERGE (squash) ENABLED — GitHub lands it when the required"
      echo "                checks pass. This script merged nothing itself."
    else
      # Loud, and naming the exact fix. A silent auto-merge failure looks identical to a fan-out
      # that simply has not merged yet, and a sweep would report success across a fleet of PRs
      # nothing was ever going to land.
      AUTOMERGE_STATE="refused"
      add_flag "auto-merge-refused"
      echo "  merge:        AUTO-MERGE REFUSED by GitHub for $REPO. The PR is open and labeled" >&2
      echo "                'sop-fanout'; nothing will merge it until this is dealt with." >&2
      echo "                $MERGE_OUT" >&2
      echo "                This is almost always the repository setting, which is off by default:" >&2
      echo "                  gh api -X PATCH repos/$REPO -F allow_auto_merge=true" >&2
      echo "                Enable it and re-run 'gh pr merge $PR_URL --auto --squash', or merge by hand." >&2
    fi
  elif [[ "$AUTOMERGE_DECISION" == "listed-pre-verdict" ]]; then
    AUTOMERGE_STATE="listed-pre-verdict"
    add_flag "pre-verdict-listed"
    echo "  merge:        LISTED, NOT MERGED. The inherited review is a PRE-VERDICT one, asserted from"
    echo "                evidence pack '$SOURCE_REVIEW_RUN' — a folder this script cannot fetch and"
    echo "                cannot check. It may mark this PR; it may not merge it unattended. The Admin"
    echo "                merges it after reading that pack, per PR:"
    echo "                  gh pr merge $PR_URL -R $REPO --squash"
    echo "                with a provenance comment naming the pack and what it showed."
  else
    AUTOMERGE_STATE="listed-main-only"
    add_flag "main-only-listed"
    echo "  merge:        LISTED, NOT MERGED. '$REPO' integrates on '$DEFAULT_BRANCH', so 'sop-main'"
    echo "                requires a Code Owner approval that this PR's author cannot give. No script"
    echo "                merges it, under any flag. The Admin merges it, per PR, on their own"
    echo "                instruction naming the list:"
    echo "                  gh pr merge $PR_URL -R $REPO --merge --admin"
    echo "                and leaves a provenance comment in the timeline recording that it was a"
    echo "                machine-initiated merge under the Admin's login, with the runbook step and"
    echo "                decision id — GitHub's timeline cannot tell that apart from a hand merge."
  fi
elif $RISK_TIERED; then
  if gh pr edit -R "$REPO" "$BRANCH" --add-label needs-ai-review >/dev/null; then
    echo "  review:       'needs-ai-review' applied — PR is in the AI-review stage"
  else
    echo "  review:       FAILED to apply 'needs-ai-review' — apply it by hand before merging" >&2
    add_flag "needs-ai-review-label-failed"
  fi
  # `pr-left-open` was already flagged in step 8b, so it is not re-added here.
  echo "  merge:        NOT merged — computed risk-tiered ($RISK_CLASSES); PR left open for review"
else
  add_flag "pr-left-open"
  echo "  merge:        NOT merged — this script never merges; computed tier is low, merge by hand"
fi

emit_result
