#!/usr/bin/env bash
#
# retrofit-all.sh — run scripts/retrofit-repo.sh across every non-archived repo of an owner.
#
# One PR per repo. A retrofit PR is risk-tiered by construction — every file retrofit-repo.sh
# writes is CI, repository configuration, or an agent contract (#45, docs/sop/10-ai-review.md) —
# and the tier is computed from the changed-path set, never declared.
#
# What happens to those PRs follows the narrowed rule in docs/sop/10-ai-review.md, "The
# byte-identical fan-out carve-out": a PR whose changed set is PROVEN byte-identical (normalized
# bytes, LF/CRLF-safe) to a template set whose own review PASSED in wp-github-sop on the exact
# commit being copied, and which names that source PR, inherits that review — it is labeled `sop-fanout`, carries NEITHER
# `needs-ai-review` NOR a review request, and may auto-merge (squash) into `develop`. A PR on a
# `main`-only repo is LISTED, never merged, and the Admin merges it. Anything not proven identical
# takes the full stage under `needs-ai-review`.
#
# IMPLEMENTED as of #97. Pass `--source-pr <N>` and each repo's PR is judged on its own evidence:
# `retrofit-repo.sh` proves byte-identity path by path and re-fetches every template at the source
# PR's reviewed commit before it will claim the carve-out. What comes back per repo is `identity=`,
# `fanout=` and `automerge=`, and this script renders all three — so a sweep is now readable as
# "which of these inherited a review, which are waiting for one, and which are waiting for Ry".
# Without `--source-pr` nothing changes: every PR is opened with `needs-ai-review` and left open.
#
# The `main`-only repos are the part worth reading twice. Their PRs are LISTED in a section of
# their own at the end of the table and merged by NOTHING here — `sop-main` requires a Code Owner
# approval the author cannot give. That list is the input to the Admin's instruction, not a
# to-do this script works through.
#
# Continues past a per-repo failure so one bad repo does not strand the other thirty; failures are
# listed at the end and make the whole run exit non-zero.
#
# The per-repo `RESULT` lines are collected into a Markdown table — the D-5.6 verification
# table, produced by the run that did the work. `scripts/sop-audit.sh` produces the same
# shape read-only, afterwards, as the independent check.
#
# This script applies NO rulesets. Rulesets go on afterwards, once every retrofit PR has
# merged — see scripts/bootstrap-org-rulesets.sh and the note in retrofit-repo.sh.
#
# Usage:
#   scripts/retrofit-all.sh --dry-run
#   scripts/retrofit-all.sh --only wp-github-sop,wp-notion-team --dry-run
#   scripts/retrofit-all.sh --exclude setmaster
#   scripts/retrofit-all.sh --source-pr 83 --dry-run  # a fan-out sweep: see who would qualify
#   scripts/retrofit-all.sh --restore-local-copies workflows-v1 --only wp-website --dry-run
#   scripts/retrofit-all.sh --add-reviewer <login>   # NOT for the AI Reviewer: main-wolfpack
#                                                    # gets triage via the ai-reviewers team
#
# Options:
#   --owner <owner>         GitHub owner to enumerate. Default: wolfpackdata.
#   --dry-run               passed through to retrofit-repo.sh: no push, PR, merge, label, or
#                           collaborator write, and no results file either — the table goes to
#                           stdout unless --out names a path. (A dry run used to write
#                           ./retrofit-results.md while saying nothing was written; #46.)
#   --no-merge              DEPRECATED NO-OP (#45), accepted with one warning and NOT passed
#                           through (it would warn once per repo). It no longer decides anything:
#                           `--source-pr` does. Without `--source-pr` every PR is opened with
#                           `needs-ai-review` and left open — what this flag asks for. With it, a
#                           proven byte-identical fan-out on a `develop` repo is handed to GitHub
#                           auto-merge and can land unattended. **Omit `--source-pr` to keep every
#                           PR open.** `main`-only repos are listed, never merged, either way.
#   --source-pr <N>         passed through: the wp-github-sop PR whose review each fan-out PR
#                           inherits. Every repo is judged independently — one repo failing the
#                           byte-identity proof takes the full review stage while the rest fan out.
#                           Recommended with --dry-run first: the identity verdict is computed
#                           there too, so a reconnaissance run tells you exactly which repos would
#                           qualify before anything is pushed.
#   --source-review-sha <sha> / --source-review-run <run-id>
#                           passed through: the pre-verdict escape for a source PR MERGED BEFORE
#                           2026-09-03T00:00:00Z, whose review ended in comments rather than an
#                           APPROVE object. Both are required together, and the boundary is
#                           enforced (see retrofit-repo.sh for how it was measured).
#                           See retrofit-repo.sh --help.
#   --restore-local-copies <assets-revision>
#                           passed through: THE SWEEP ROLLBACK. Reinstalls each repo's
#                           .github/workflows/ from assets/workflows/ at that revision and touches
#                           nothing else. Use --only to scope it; a fleet-wide rollback is a
#                           fleet-wide write and deserves the same deliberation the sweep did.
#   --add-reviewer <login>  passed through: add <login> as a write collaborator on each repo.
#   --only a,b,c            only these repo names (bare names, not owner/repo).
#   --exclude a,b,c         skip these repo names.
#   --out <file>            where the Markdown table goes; `-` is stdout. Default on a real run:
#                           $RETROFIT_WORKDIR/retrofit-results.md, else ./retrofit-results.md —
#                           a real run's table is its product, so it is kept by default. Default
#                           under --dry-run: `-`, stdout only.
#
# Requires: gh (authenticated), git. See docs/sop/runbooks/new-repo-bootstrap.md
# ("Retrofitting existing repos").

set -euo pipefail

OWNER="wolfpackdata"
DRY_RUN=false
ADD_REVIEWER=""
ONLY=""
EXCLUDE=""
OUT=""
SOURCE_PR=""
SOURCE_REVIEW_SHA=""
SOURCE_REVIEW_RUN=""
RESTORE_REV=""

die() { echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner)   [[ -n "${2:-}" ]] || die "--owner needs a value";   OWNER="$2"; shift 2 ;;
    --only)    [[ -n "${2:-}" ]] || die "--only needs a value";    ONLY="$2"; shift 2 ;;
    --exclude) [[ -n "${2:-}" ]] || die "--exclude needs a value"; EXCLUDE="$2"; shift 2 ;;
    --out)     [[ -n "${2:-}" ]] || die "--out needs a value";     OUT="$2"; shift 2 ;;
    --source-pr)
      [[ -n "${2:-}" ]] || die "--source-pr needs a wp-github-sop PR number"
      SOURCE_PR="$2"; shift 2 ;;
    --source-review-sha)
      [[ -n "${2:-}" ]] || die "--source-review-sha needs a commit SHA"
      SOURCE_REVIEW_SHA="$2"; shift 2 ;;
    --source-review-run)
      [[ -n "${2:-}" ]] || die "--source-review-run needs the evidence pack's run id"
      SOURCE_REVIEW_RUN="$2"; shift 2 ;;
    --restore-local-copies)
      [[ -n "${2:-}" ]] || die "--restore-local-copies needs an assets revision"
      RESTORE_REV="$2"; shift 2 ;;
    --add-reviewer)
      [[ -n "${2:-}" ]] || die "--add-reviewer needs a login"
      ADD_REVIEWER="$2"; shift 2 ;;
    --dry-run)  DRY_RUN=true; shift ;;
    --no-merge)
      # Deprecated no-op (#45) — see the header. Warned once here rather than once per repo.
      echo "warning: --no-merge is a deprecated no-op and is NOT passed through. It is not the flag that decides this any more: without --source-pr every PR is opened with needs-ai-review and left open, which is what --no-merge asks for; WITH --source-pr a proven byte-identical fan-out on a develop repo is handed to GitHub auto-merge and can land without anyone pressing a button. Omit --source-pr to keep every PR open. main-only repos are listed, never merged, either way." >&2
      shift ;;
    # Extracted by PATTERN, not by line number, so adding a header line cannot silently start
    # printing the wrong paragraph — which #46's `16,32p` → `16,35p` fixup was chasing.
    -h|--help)  sed -n '/^# Usage:/,/^# Requires:/p' "$0" | sed '$d' | sed 's/^#\{0,1\} \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done

command -v gh >/dev/null 2>&1 || die "gh is not on PATH"

SOP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RETROFIT="$SOP_ROOT/scripts/retrofit-repo.sh"
[[ -f "$RETROFIT" ]] || die "missing $RETROFIT"

# A real run's results table is the product of the run, so it is written by default. A DRY RUN's
# is not: "look before you leap" has to mean nothing was written, and a dry run that dropped
# ./retrofit-results.md into the caller's working directory made that sentence false (#46).
# Either way `--out <path>` still names a file, and `--out -` still means stdout.
if [[ -z "$OUT" ]]; then
  if $DRY_RUN; then
    OUT="-"
  elif [[ -n "${RETROFIT_WORKDIR:-}" ]]; then
    mkdir -p "$RETROFIT_WORKDIR"
    OUT="$RETROFIT_WORKDIR/retrofit-results.md"
  else
    OUT="retrofit-results.md"
  fi
fi

# csv_has <csv> <needle>
csv_has() {
  local csv="$1" needle="$2" item
  [[ -n "$csv" ]] || return 1
  local IFS=','
  for item in $csv; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

echo "Retrofit sweep — owner: $OWNER"
$DRY_RUN && echo "  MODE: DRY RUN (no push / PR / merge / label / collaborator write / auto-merge)"
[[ -n "$RESTORE_REV" ]] && echo "  MODE: RESTORE LOCAL COPIES from '$RESTORE_REV' — .github/workflows/ only"
[[ -n "$SOURCE_PR" ]] && echo "  fan-out source: wolfpackdata/wp-github-sop-public#$SOURCE_PR (each repo is judged on its own evidence)"
if [[ "$OUT" == "-" ]]; then
  echo "  results table: stdout only (no file written)"
else
  echo "  results table: $OUT"
fi

REPO_LIST="$(gh repo list "$OWNER" --limit 100 --json name,isArchived,defaultBranchRef \
  --jq '.[] | select(.isArchived | not) | "\(.name) \(.defaultBranchRef.name // "-")"')" \
  || die "cannot enumerate repos for $OWNER"

[[ -n "$REPO_LIST" ]] || die "no non-archived repos found for $OWNER"

RESULT_LINES=()
FAILED=()
SKIPPED_BY_FILTER=0
TOTAL=0

while read -r NAME DEFAULT; do
  [[ -n "$NAME" ]] || continue

  if [[ -n "$ONLY" ]] && ! csv_has "$ONLY" "$NAME"; then
    SKIPPED_BY_FILTER=$((SKIPPED_BY_FILTER + 1)); continue
  fi
  if [[ -n "$EXCLUDE" ]] && csv_has "$EXCLUDE" "$NAME"; then
    SKIPPED_BY_FILTER=$((SKIPPED_BY_FILTER + 1)); continue
  fi

  TOTAL=$((TOTAL + 1))
  REPO="$OWNER/$NAME"
  echo
  echo "==================== $REPO (default: $DEFAULT) ===================="

  ARGS=("$REPO")
  $DRY_RUN  && ARGS+=("--dry-run")
  [[ -n "$SOURCE_PR" ]]         && ARGS+=("--source-pr" "$SOURCE_PR")
  [[ -n "$SOURCE_REVIEW_SHA" ]] && ARGS+=("--source-review-sha" "$SOURCE_REVIEW_SHA")
  [[ -n "$SOURCE_REVIEW_RUN" ]] && ARGS+=("--source-review-run" "$SOURCE_REVIEW_RUN")
  [[ -n "$RESTORE_REV" ]]       && ARGS+=("--restore-local-copies" "$RESTORE_REV")
  [[ -n "$ADD_REVIEWER" ]] && ARGS+=("--add-reviewer" "$ADD_REVIEWER")

  OUTPUT=""
  STATUS=0
  set +e
  OUTPUT="$(bash "$RETROFIT" "${ARGS[@]}" 2>&1)"
  STATUS=$?
  set -e
  echo "$OUTPUT"

  LINE="$(echo "$OUTPUT" | grep '^RESULT ' | tail -n 1 || true)"

  if [[ $STATUS -ne 0 ]]; then
    FAILED+=("$REPO (exit $STATUS)")
    if [[ -z "$LINE" ]]; then
      LINE="RESULT $REPO default=$DEFAULT pr=none labels=N codeowners=N workflows=N claude=N agents=N risk=? identity=? source=? fanout=? automerge=? mode=? flags=FAILED-exit-$STATUS"
    else
      LINE="$LINE,FAILED-exit-$STATUS"
    fi
  elif [[ -z "$LINE" ]]; then
    FAILED+=("$REPO (no RESULT line)")
    LINE="RESULT $REPO default=$DEFAULT pr=none labels=N codeowners=N workflows=N claude=N agents=N risk=? identity=? source=? fanout=? automerge=? mode=? flags=no-result-line"
  fi

  RESULT_LINES+=("$LINE")
done <<< "$REPO_LIST"

# ---------------------------------------------------------------------------------------
# Markdown table
# ---------------------------------------------------------------------------------------

# field <result-line> <key>  -> the value after key=
field() {
  echo "$1" | tr ' ' '\n' | grep "^$2=" | head -n 1 | cut -d= -f2-
}

render() {
  echo "# Retrofit results — \`$OWNER\`"
  echo
  echo "Produced by \`scripts/retrofit-all.sh\` on $(date '+%Y-%m-%d %H:%M %Z')."
  $DRY_RUN && echo
  $DRY_RUN && echo "> **DRY RUN** — nothing was pushed, merged, labeled, or invited."
  echo
  echo "| Repo | Default branch | Mode | PR | Risk | Identity | Source | Fan-out | Auto-merge | Labels | \`CODEOWNERS\` | Workflows | \`CLAUDE.md\` | \`AGENTS.md\` | Flags |"
  echo "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"
  for line in "${RESULT_LINES[@]}"; do
    r="$(echo "$line" | awk '{print $2}')"
    echo "| \`$r\` | $(field "$line" default) | $(field "$line" mode) | $(field "$line" pr) | $(field "$line" risk) | $(field "$line" identity) | $(field "$line" source) | $(field "$line" fanout) | $(field "$line" automerge) | $(field "$line" labels) | $(field "$line" codeowners) | $(field "$line" workflows) | $(field "$line" claude) | $(field "$line" agents) | $(field "$line" flags) |"
  done

  # The `main`-only repos, called out rather than left to be spotted in a column. This list is the
  # input to the Admin's merge instruction (docs/sop/10-ai-review.md, "How a fan-out PR merges"):
  # every PR here has a proven-identical diff and an inherited review, and none of them can be
  # merged by any script, because `sop-main` requires a Code Owner approval their author cannot
  # give. Nothing in this sweep touched them beyond opening them.
  MAIN_ONLY=()
  for line in "${RESULT_LINES[@]}"; do
    # `dry-listed` counts: a reconnaissance sweep's whole job is to show this list before anything
    # is pushed. The heading below says which of the two it is.
    am="$(field "$line" automerge)"
    if [[ "$am" == listed-* || "$am" == dry-listed* ]]; then
      MAIN_ONLY+=("$(echo "$line" | awk '{print $2}') $(field "$line" pr)")
    fi
  done
  if [[ ${#MAIN_ONLY[@]} -gt 0 ]]; then
    echo
    if $DRY_RUN; then
      echo "## Fan-out PRs that WOULD open on \`main\`-only repos — for the Admin, merged by nothing here"
    else
      echo "## Fan-out PRs on \`main\`-only repos — for the Admin, merged by nothing here"
    fi
    echo
    echo "Each of these proved byte-identical and inherited its source review, so it carries"
    echo "\`sop-fanout\` and no review request. **No script merges them**, for one of two reasons."
    echo "On a \`main\`-only repo, \`sop-main\` requires one Code Owner approval and the PR's author"
    echo "*is* the code owner, so there is no approval to collect. On a \`listed-pre-verdict\` row the"
    echo "inherited review is asserted from an evidence pack no script can fetch or check, so it may"
    echo "mark the PR but not merge it unattended. Either way the **Admin** merges them, **per PR, on"
    echo "the Admin's own instruction naming this list**, each with a provenance comment in the PR"
    echo "timeline — GitHub's timeline cannot tell a bypassed merge from a hand merge, and the"
    echo "comment is the only thing that can."
    echo
    for m in "${MAIN_ONLY[@]}"; do
      echo "- \`${m%% *}\` — ${m#* }"
    done
  fi
  echo
  echo "Legend: \`Y\` present · \`N\` missing · \`flagged\` created from the bootstrap template with a"
  echo "\`<REQUIRED …>\` placeholder still in it (never invented — fill it in) · \`skip\` nothing to"
  echo "change · \`dry\` / \`dry-run\` not actually performed. **Workflows:** which SHAPE was staged"
  echo "into \`.github/workflows/\` (#105) — \`stub\` the caller stubs from \`assets/workflows/\`, pinned"
  echo "\`@workflows-v1\`, which is what a PRIVATE repo gets · \`copy\` the standalone copies from"
  echo "\`assets/workflows-local/\`, which is what a PUBLIC repo must get, since a public repository"
  echo "cannot resolve a reusable workflow in the private source repo (recommendation J,"
  echo "\`docs/sop/10-ai-review.md\`) · \`restored\` a \`--restore-local-copies\` rollback · \`N\` nothing"
  echo "staged. Like \`CODEOWNERS\`, it says the copy was made, not that it differed; the \`PR\` column"
  echo "says whether anything changed. A fleet in which some repos call the source and others carry"
  echo "it is a fleet whose gate cannot be reasoned about from a \`Y\`, which is why the shape is here."
  echo
  echo "**Risk:** the tier \`retrofit-repo.sh\` **computed from each PR's own changed-file set** —"
  echo "\`risk-tiered\` (CI, repository configuration, or an agent contract in the diff), \`low\`"
  echo "(provably none of those — not expected from a retrofit), \`n-a\` (no diff to classify), or"
  echo "\`?\` (run failed — no tier computed)."
  echo "**Identity / Fan-out / Auto-merge** — the byte-identical fan-out carve-out"
  echo "(\`docs/sop/10-ai-review.md\`), computed per repo, never assumed for the sweep as a whole."
  echo "\`identity=proven\` every changed path matched its template as normalized bytes;"
  echo "\`failed\` at least one did not, and that repo's log names the path; \`n-a\` nothing changed."
  echo "**Source / Mode** come from the same \`RESULT\` line, so the SAVED table is self-contained."
  echo "**Source:** the source PR number when validation passed; \`rejected\` when a source was"
  echo "named and refused; \`not-checked\` when identity failed before the source was reached;"
  echo "\`-\` when no \`--source-pr\` was given. Those last three are different facts and must"
  echo "not render alike — a run with no source did not fail a check. **Mode:** \`retrofit\` or"
  echo "\`restore\`, because a rollback sweep and a retrofit sweep produce the same-shaped table"
  echo "and nothing else in it says which one this was."
  echo "\`fanout=Y\` requires \`identity=proven\` **and** a \`--source-pr\` that passed validation — it is"
  echo "the one field that says \`sop-fanout\` went on and \`needs-ai-review\` did not."
  echo "\`automerge=\`: \`enabled\` handed to GitHub's auto-merge (squash); \`refused\` GitHub rejected"
  echo "it — usually \`allow_auto_merge\` off, and the repo's log prints the one-line fix;"
  echo "\`blocked-no-marker\` the \`sop-fanout\` label failed to apply, so auto-merge was withheld and"
  echo "the PR was pushed back onto the blocking path — the marker is a precondition, not a decoration;"
  echo "\`listed-main-only\` a Lightweight repo, listed below the table and merged by nothing;"
  echo "\`listed-pre-verdict\` the inherited review is an unverifiable pre-verdict assertion, so the PR"
  echo "is listed for the Admin whatever its integration branch;"
  echo "\`no\` not a fan-out. A dry run reports none of those, because it did none of them:"
  echo "\`dry-auto\` / \`dry-listed\` / \`dry\` say what it WOULD have done."
  echo
  echo "**A \`risk-tiered\` PR that is not a fan-out is labeled \`needs-ai-review\` and left OPEN.**"
  echo "Reviewing them, clearing the label, and merging is the next step"
  echo "(\`docs/sop/10-ai-review.md\`) — an open PR here is the expected end state, not a failure."
  echo
  echo "**Any \`N\` or \`flagged\` is a follow-up, not a silent skip (D-5.6).** Rulesets are not part"
  echo "of this table — they go on afterwards via \`scripts/bootstrap-org-rulesets.sh\` and are"
  echo "verified by \`scripts/sop-audit.sh\`."
  if [[ ${#FAILED[@]} -gt 0 ]]; then
    echo
    echo "## Failures"
    echo
    for f in "${FAILED[@]}"; do echo "- $f"; done
  fi
}

echo
echo "=============================================================="
if [[ "$OUT" == "-" ]]; then
  render
  echo
  echo "Repos processed: $TOTAL (filtered out: $SKIPPED_BY_FILTER)"
  echo "Results table:   above (stdout only — no file written)"
else
  render > "$OUT"
  echo "Repos processed: $TOTAL (filtered out: $SKIPPED_BY_FILTER)"
  echo "Results table:   $OUT"
fi

if [[ ${#FAILED[@]} -gt 0 ]]; then
  echo "Failures (${#FAILED[@]}):"
  for f in "${FAILED[@]}"; do echo "  - $f"; done
  exit 1
fi

echo "No failures."
