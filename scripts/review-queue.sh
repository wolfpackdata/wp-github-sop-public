#!/usr/bin/env bash
#
# review-queue.sh — classify, and optionally launch, one BREAK-GLASS local Codex review.
#
# WHAT IT IS.
# The default AI review is Codex's native GitHub review, which needs no machine. This script is the
# break-glass route (docs/sop/10-ai-review.md, "Break-glass"): name one pull request with `--pr`, and
# it prints the run folder and the `codex exec -p review` invocation, or launches it with `--run`.
# Without `--pr` it lists every open review request for `main-wolfpack`. The gate's `request-review`
# job makes one for every labelled pull request until #214, so that list is not a to-do list.
#
# `--watch` IS RETIRED: the native review needs no machine polling a queue.
#
# WHAT IT NEVER DOES.
#   * It never merges, never labels, never unlabels, never posts a comment or a review.
#     `needs-ai-review` is never removed by this script and never by the implementer.
#   * It never starts a third round. Two or more submitted reviews by `main-wolfpack` on a pull
#     request is `cap`: the one-verification-pass round cap from the loop's stop condition,
#     enforced HERE, at the trigger, instead of being trusted to a prompt.
#   * It never touches `main`, never closes an issue, never bumps a version, and never sets or
#     exports `GH_TOKEN` / `GITHUB_TOKEN` / `GH_CONFIG_DIR`.
#   * It launches nothing by default. The default is a dry run; `--run` is opt-in, and it is never
#     run unattended (a scheduled task, a hook).
#
# HOW IT RELATES TO THE LABEL AND THE GATE.
# The label is the GATE — the commit status `needs-ai-review must be clear` sits pending while it
# is on, and that is what blocks the merge. The review request is the ASSIGNMENT — it puts the
# pull request in the reviewer's queue and can block nothing. This script reads the assignment
# only. It never publishes, reads, or reasons about the gate's status, so a bug here cannot
# reach the gate's verdict (docs/sop/10-ai-review.md).
#
# IDENTITY, FAIL CLOSED.
# The queue is read AS THE HUMAN (`ryan-wolfpack`). The reviewer's credential is reached only
# inside Codex's `review` profile, which this script never opens and never inspects. If any of
# the three token variables is set in its environment, or `gh api user` is not the human, it
# refuses to start rather than reading someone else's queue.
#
# USAGE
#   scripts/review-queue.sh                          # dry run over the whole org queue
#   scripts/review-queue.sh --repo wolfpackdata/wp-github-sop-public
#   scripts/review-queue.sh --pr wolfpackdata/wp-github-sop-public#112    # break-glass, one PR
#   scripts/review-queue.sh --run                    # launch at most one review, behind a lock
#   scripts/review-queue.sh --self-test              # fixture-driven regression cases
#
# FLAGS
#   --repo <owner/repo>     scope the queue read to one repository
#   --pr <owner/repo#N>     classify exactly this pull request, queue or no queue (break-glass)
#   --clone-root <path>     where the trusted local clones live (default: c:/wp)
#   --owner <org>           org to search (default: wolfpackdata)
#   --run                   actually launch the review the classification names
#   --limit <n>             maximum queue entries to read (default: 50)
#   --self-test             run the built-in regression cases and exit
#   -h, --help              this text
#
# EXIT CODES
#   0  the pass completed and every pull request in it was classified
#   1  a usage error, a GitHub read that failed, or a launch that failed
#   2  the identity guard refused to start
#
# IT FAILS LOUD, NEVER OPEN. Every GitHub read is materialised and its exit status checked before
# anything is parsed. An unreadable review history is not "no reviews" (which would classify
# `full` and let a rate limit start a third round), an unreadable queue is not an empty queue
# (which would read as nothing to do), and a verification
# pass whose first-pass evidence has vanished is refused rather than relaunched into an empty
# folder.
#
# ENVIRONMENT
#   WP_REVIEW_QUEUE_LOCK_ROOT   where `--run` takes its lock (default `~/.wolfpack/review-queue`).
#                               A test seam so the self-test never touches the real lock — not a
#                               way to run two reviews at once.
#
# NOTES
#   * Bash 3.2-clean, and `gh` + `git` only. There is no `jq` dependency: every filter is
#     `gh --jq`, which ships inside `gh`.
#   * `gh api --paginate` is always used with a `.[]`-shaped `--jq`, which filters per page.
#     A whole-response filter (`length`, a slurp) silently reads page one only — the paginated-jq
#     defect behind PR103-002.
#   * Run folders are `.code-review-runs/<version>-<YYYYMMDD-HHMM>-<slug>` inside the trusted
#     clone, git-ignored, and a verification pass reuses the FIRST pass's folder — no new run id
#     and no mkdir (#92, D-219).

set -uo pipefail

REVIEWER="main-wolfpack"
HUMAN="ryan-wolfpack"
OWNER="wolfpackdata"
CLONE_ROOT="c:/wp"
# The lock lives here. `WP_REVIEW_QUEUE_LOCK_ROOT` exists so the self-test can prove the launch
# path without ever touching the real lock; it is a test seam, not a way to run two at once.
LOCK_ROOT="${WP_REVIEW_QUEUE_LOCK_ROOT:-${HOME}/.wolfpack/review-queue}"
LIMIT=50
DO_RUN=false
SCOPE_REPO=""
ONE_PR=""
SELF_TEST=false
TAB="$(printf '\t')"

# The one-verification-pass cap: a full pass plus one scoped re-review is two submitted reviews,
# and there is never a third round.
ROUND_CAP=2

usage() {
  sed -n '3,/^set -uo pipefail$/p' "$0" | sed -e 's/^#\{1,\} \{0,1\}//' -e '/^set -uo/d'
}

die() { printf 'review-queue: %s\n' "$*" >&2; exit 1; }

# --- argument parsing ---------------------------------------------------------------------------

while [ "$#" -gt 0 ]; do
  case "$1" in
    --repo)        SCOPE_REPO="${2-}"; [ -n "$SCOPE_REPO" ] || die "--repo needs <owner/repo>"; shift 2 ;;
    --pr)          ONE_PR="${2-}";     [ -n "$ONE_PR" ]     || die "--pr needs <owner/repo>#<N>"; shift 2 ;;
    --clone-root)  CLONE_ROOT="${2-}"; [ -n "$CLONE_ROOT" ] || die "--clone-root needs a path"; shift 2 ;;
    --owner)       OWNER="${2-}";      [ -n "$OWNER" ]      || die "--owner needs an org"; shift 2 ;;
    --limit)       LIMIT="${2-}";      [ -n "$LIMIT" ]      || die "--limit needs a number"; shift 2 ;;
    --watch)       die "--watch is retired: the native Codex review needs no polling. Name one pull request with --pr." ;;
    --run)         DO_RUN=true; shift ;;
    --self-test)   SELF_TEST=true; shift ;;
    -h|--help)     usage; exit 0 ;;
    *)             die "unknown argument '$1' (try --help)" ;;
  esac
done

if [ -n "$ONE_PR" ]; then
  case "$ONE_PR" in
    */*"#"[0-9]*) : ;;
    *) die "--pr wants <owner/repo>#<number>, got '$ONE_PR'" ;;
  esac
fi

# --- identity guard, fail closed ----------------------------------------------------------------
#
# Three variables and one login. Pattern-matching GH_CONFIG_DIR alone would miss the GH_TOKEN
# path entirely, which is why all three are named (C-15.4).

guard_identity() {
  gi_var=""
  for gi_var in GH_TOKEN GITHUB_TOKEN GH_CONFIG_DIR; do
    eval "gi_val=\${$gi_var-}"
    if [ -n "$gi_val" ]; then
      printf 'review-queue: REFUSING TO START — %s is set in this environment.\n' "$gi_var" >&2
      printf '  The queue is read as the human (%s). The reviewer credential reaches gh only\n' "$HUMAN" >&2
      printf '  inside Codex'\''s `review` profile, which this script never opens. Unset %s and re-run.\n' "$gi_var" >&2
      return 1
    fi
  done
  gi_login="$(gh api user --jq .login 2>/dev/null)"
  if [ "${gi_login:-}" != "$HUMAN" ]; then
    printf 'review-queue: REFUSING TO START — gh api user is %s, expected %s.\n' \
      "${gi_login:-<unreadable>}" "$HUMAN" >&2
    return 1
  fi
  return 0
}

# --- queue read ---------------------------------------------------------------------------------
#
# The open review request IS the event's state. `--pr` bypasses the queue entirely: that is the
# break-glass path, and it deliberately classifies a pull request whether or not GitHub still
# shows a pending request (a submitted review clears one).

queue_lines() {
  if [ -n "$ONE_PR" ]; then
    printf '%s\t%s\n' "${ONE_PR%%#*}" "${ONE_PR##*#}"
    return 0
  fi
  if [ -n "$SCOPE_REPO" ]; then
    gh search prs --review-requested="$REVIEWER" --state=open --owner "$OWNER" \
       --repo "$SCOPE_REPO" --limit "$LIMIT" \
       --json repository,number,title,isDraft,url \
       --jq '.[] | [.repository.nameWithOwner, (.number|tostring)] | @tsv'
  else
    gh search prs --review-requested="$REVIEWER" --state=open --owner "$OWNER" \
       --limit "$LIMIT" \
       --json repository,number,title,isDraft,url \
       --jq '.[] | [.repository.nameWithOwner, (.number|tostring)] | @tsv'
  fi
}

# --- per-pull-request facts ---------------------------------------------------------------------

pr_facts() {  # $1=owner/repo $2=number -> TSV: head headRef baseRef isDraft isFork labels url
  gh pr view "$2" -R "$1" \
     --json headRefOid,headRefName,baseRefName,isDraft,isCrossRepository,labels,url \
     --jq '[.headRefOid, .headRefName, .baseRefName, (.isDraft|tostring), (.isCrossRepository|tostring), ([.labels[].name]|join(",")), .url] | @tsv'
}

reviewer_reviews() {  # $1=owner/repo $2=number -> TSV per submitted review: id state commit_id at
  gh api --paginate "repos/$1/pulls/$2/reviews" \
     --jq ".[] | select(.user.login == \"$REVIEWER\") | [(.id|tostring), .state, .commit_id, .submitted_at] | @tsv"
}

has_label() {  # $1=comma list  $2=name
  case ",$1," in *",$2,"*) return 0 ;; *) return 1 ;; esac
}

short_sha() { printf '%s' "$1" | cut -c1-7; }

# --- the trusted local clone --------------------------------------------------------------------
#
# The reviewer reads the diff from a local checkout: `gh pr diff` returns 403 for the reviewer's
# credential (D-241). No trusted clone, no review — and a clone on the wrong branch or carrying
# uncommitted work is not trusted, because the reviewer would read bytes nobody proposed.

clone_for() { printf '%s/%s' "$CLONE_ROOT" "${1##*/}"; }

clone_problem() {  # $1=clone path  $2=expected base branch -> prints a reason, or nothing
  if [ ! -e "$1/.git" ]; then
    printf 'no trusted local clone at %s' "$1"
    return 0
  fi
  cp_br="$(git -C "$1" rev-parse --abbrev-ref HEAD 2>/dev/null)"
  if [ "${cp_br:-}" != "$2" ]; then
    printf 'clone %s is on %s, not the PR base branch %s' "$1" "${cp_br:-<detached>}" "$2"
    return 0
  fi
  if [ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]; then
    printf 'clone %s is not clean' "$1"
    return 0
  fi
  return 0
}

repo_version() {
  rv="$(git -C "$1" describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null)"
  [ -n "${rv:-}" ] || rv="v0.0.0"
  printf '%s' "$rv"
}

slugify() {
  printf '%s' "${1##*/}" \
    | tr 'A-Z' 'a-z' \
    | sed -e 's/^[0-9][0-9]*-//' -e 's/[^a-z0-9]\{1,\}/-/g' -e 's/^-//' -e 's/-$//' \
    | cut -c1-40
}

# A verification pass runs in the FIRST pass's folder — no new run id, no mkdir (#92, D-219).
# The folder is identified by its own fields, never by a mention of the SHA: a manifest also quotes
# comparison bases and command output, so another review's head turns up in it routinely (#150).
# `Commit:` and `Repository:` come from manifest.md. The pull request comes from its optional
# `Pull request:` line and from findings.json; whichever is present must agree, and a folder that
# states neither is not a match.
manifest_field() {  # $1=manifest.md  $2=field -> first word of the first such line
  sed -n "s/^$2:[[:space:]]*\([^[:space:],]*\).*/\1/p" "$1" 2>/dev/null | head -n 1
}

find_run_folders() {  # $1=clone $2=repo $3=num $4=sha -> every matching folder name, one per line
  for frf_m in "$1"/.code-review-runs/*/manifest.md; do
    [ -f "$frf_m" ] || continue
    grep -q -F -- "$4" "$frf_m" 2>/dev/null || continue
    [ "$(manifest_field "$frf_m" Commit)" = "$4" ] || continue
    [ "$(manifest_field "$frf_m" Repository)" = "$2" ] || continue
    frf_dir="${frf_m%/manifest.md}"
    frf_pr="$(manifest_field "$frf_m" 'Pull request')"
    frf_pr="${frf_pr#\#}"
    frf_json="$(grep -oE '"pull_request"[[:space:]]*:[[:space:]]*[0-9]+' "$frf_dir/findings.json" 2>/dev/null \
      | head -n 1 | grep -oE '[0-9]+$')"
    [ -n "$frf_pr$frf_json" ] || continue
    [ "${frf_pr:-$3}" = "$3" ] && [ "${frf_json:-$3}" = "$3" ] || continue
    printf '%s\n' "${frf_dir##*/}"
  done
}

# --- classification ------------------------------------------------------------------------------
#
# Everything here happens BEFORE anything runs. The order matters. An APPROVE at the current head
# closes the loop even when the round already used both its passes, so `done` is tested first; the
# cap is tested before the verification case, so no path can reach a third round.

KIND=""; REASON=""; RUN_REL=""; PROMPT=""

classify() {  # $1=repo $2=num $3=head $4=labels $5=isDraft $6=isFork $7=baseRef $8=headRef
  c_repo="$1"; c_num="$2"; c_head="$3"; c_labels="$4"
  c_draft="$5"; c_fork="$6"; c_base="$7"; c_headref="$8"
  KIND=""; REASON=""; RUN_REL=""; PROMPT=""

  if has_label "$c_labels" "sop-fanout"; then
    KIND="skip"
    REASON="sop-fanout — a byte-identical fan-out inherits its source PR's review"
    return 0
  fi
  if [ "$c_fork" = "true" ]; then
    KIND="skip"
    REASON="fork head — the reviewer's credential cannot write to a fork"
    return 0
  fi
  if [ "$c_draft" = "true" ]; then
    KIND="skip"
    REASON="draft"
    return 0
  fi

  c_clone="$(clone_for "$c_repo")"
  c_problem="$(clone_problem "$c_clone" "$c_base")"
  if [ -n "$c_problem" ]; then
    KIND="skip"
    REASON="$c_problem"
    return 0
  fi

  # The read is MATERIALIZED and its status CHECKED before anything is parsed. A command
  # substitution inside a here-document throws its exit status away, and an unread review
  # history then looks exactly like "no reviews yet" — which classifies `full` and would let
  # a rate limit or an outage start a third round. An unreadable queue is never an empty one
  # (PR134-001).
  c_reviews=""
  if ! c_reviews="$(reviewer_reviews "$c_repo" "$c_num")"; then
    KIND="error"
    REASON="could not read $REVIEWER's review history — refusing to classify from missing data"
    return 1
  fi

  c_count=0; c_approved_at_head=false; c_last_state=""; c_last_sha=""
  while IFS="$TAB" read -r r_id r_state r_sha r_at; do
    [ -n "${r_id:-}" ] || continue
    c_count=$((c_count + 1))
    c_last_state="$r_state"
    c_last_sha="$r_sha"
    if [ "$r_state" = "APPROVED" ] && [ "$r_sha" = "$c_head" ]; then c_approved_at_head=true; fi
  done <<REVIEWS
$c_reviews
REVIEWS

  if [ "$c_approved_at_head" = "true" ]; then
    KIND="done"
    REASON="APPROVE by $REVIEWER at the current head — the round is closed"
    return 0
  fi

  if [ "$c_count" -eq 0 ]; then
    KIND="full"
    REASON="no review by $REVIEWER yet"
  elif [ "$c_count" -ge "$ROUND_CAP" ]; then
    KIND="cap"
    REASON="$c_count submitted reviews and no APPROVE at the head — round cap reached, hand to the Admin"
    return 0
  elif [ "$c_last_state" = "CHANGES_REQUESTED" ]; then
    if has_label "$c_labels" "needs-ai-review"; then
      KIND="verification"
      REASON="CHANGES_REQUESTED at $(short_sha "$c_last_sha"), label still on"
    else
      KIND="skip"
      REASON="CHANGES_REQUESTED at $(short_sha "$c_last_sha") but needs-ai-review is off — hand over, the label is not this script's to touch"
      return 0
    fi
  elif [ "$c_last_state" = "APPROVED" ]; then
    KIND="full"
    REASON="APPROVE pinned to $(short_sha "$c_last_sha"), no longer the head — the round restarts (1 of $ROUND_CAP used)"
  else
    KIND="skip"
    REASON="unclassifiable: one $REVIEWER review in state ${c_last_state:-<none>}"
    return 0
  fi

  if [ "$KIND" = "verification" ]; then
    c_folder="$(find_run_folders "$c_clone" "$c_repo" "$c_num" "$c_last_sha")"
    if [ -z "$c_folder" ]; then
      KIND="skip"
      REASON="verification pass, but no run folder under $c_clone/.code-review-runs/ is for $c_repo#$c_num at $(short_sha "$c_last_sha") — locate the first pass by hand"
      return 0
    fi
    c_matches="$(printf '%s\n' "$c_folder" | grep -c .)"
    if [ "$c_matches" -ne 1 ]; then
      KIND="skip"
      REASON="verification pass, but $c_matches run folders under $c_clone/.code-review-runs/ are for $c_repo#$c_num at $(short_sha "$c_last_sha") ($(printf '%s' "$c_folder" | tr '\n' ' ')) — pick the first pass by hand"
      return 0
    fi
    RUN_REL=".code-review-runs/$c_folder"
    PROMPT="Use the wp-independent-review skill. Re-review PR #$c_num of $c_repo (head $c_head): verification pass, P0/P1 only, against findings.json and claude-review-response.json in this folder."
  else
    RUN_REL=".code-review-runs/$(repo_version "$c_clone")-$(date +%Y%m%d-%H%M)-$(slugify "$c_headref")"
    PROMPT="Use the wp-independent-review skill. Review PR #$c_num of $c_repo (head $c_head) against its acceptance criteria. The repository root is two levels above your working directory (../..): read it, never write it. Write findings.json, claude-summary.md, manifest.md here."
  fi
  return 0
}

# --- reporting and launching ---------------------------------------------------------------------

report() {  # $1=repo $2=number $3=head
  printf '%s#%s %s head=%s reason=%s\n' "$1" "$2" "$KIND" "$(short_sha "$3")" "$REASON"
  case "$KIND" in
    full|verification)
      printf '    cd %s\n' "$(clone_for "$1")"
      if [ "$KIND" = "full" ]; then printf '    mkdir -p %s\n' "$RUN_REL"; fi
      printf '    codex exec -p review -C "%s" "%s" < /dev/null\n' "$RUN_REL" "$PROMPT"
      ;;
  esac
}

# The live path branches on the classification exactly as the dry run does. A full pass creates
# its folder; a VERIFICATION PASS NEVER CREATES ANYTHING — it re-enters the first pass's folder,
# and if that folder or its handoff files have gone (archived, cleaned up, moved) between
# classification and launch, an unconditional `mkdir -p` would hand the reviewer an empty
# directory and a re-review prompt pointing at files that are not there. It fails closed
# instead (PR134-003).
launch() {  # $1=repo — one review, backgrounded, logged inside its own run folder
  l_clone="$(clone_for "$1")"
  (
    cd "$l_clone" || exit 1
    if [ "$KIND" = "verification" ]; then
      for l_need in "$RUN_REL/findings.json" "$RUN_REL/claude-review-response.json"; do
        if [ ! -f "$l_need" ]; then
          printf '    NOT launched — %s is missing; a verification pass re-enters the first pass folder and never recreates it\n' \
            "$l_need" >&2
          exit 1
        fi
      done
    else
      mkdir -p "$RUN_REL" || exit 1
    fi
    codex exec -p review -C "$RUN_REL" "$PROMPT" < /dev/null >> "$RUN_REL/codex-exec.log" 2>&1 &
    l_pid=$!
    printf '    launched pid %s — log %s/%s/codex-exec.log\n' "$l_pid" "$l_clone" "$RUN_REL"
    wait "$l_pid"
  )
}

process_queue() {
  pq_launched=0
  pq_rc=0

  # Same rule as the review history: materialize the queue read and check it. A failed
  # `gh search prs` that is piped straight into the loop prints its error and then looks
  # identical to an empty queue — it would read as nothing to do while reviews waited
  # (PR134-001).
  pq_queue=""
  if ! pq_queue="$(queue_lines)"; then
    printf 'review-queue: could not read the queue — nothing was classified.\n' >&2
    return 1
  fi

  while IFS="$TAB" read -r q_repo q_num; do
    [ -n "${q_repo:-}" ] || continue
    q_facts=""
    if ! q_facts="$(pr_facts "$q_repo" "$q_num")" || [ -z "$q_facts" ]; then
      printf '%s#%s error head=------- reason=could not read the pull request\n' "$q_repo" "$q_num"
      pq_rc=1
      continue
    fi
    IFS="$TAB" read -r f_head f_headref f_base f_draft f_fork f_labels f_url <<FACTS
$q_facts
FACTS
    classify "$q_repo" "$q_num" "$f_head" "$f_labels" "$f_draft" "$f_fork" "$f_base" "$f_headref" \
      || pq_rc=1
    report "$q_repo" "$q_num" "$f_head"
    if [ "$DO_RUN" = "true" ]; then
      case "$KIND" in
        full|verification)
          if [ "$pq_launched" -eq 0 ]; then
            launch "$q_repo" || pq_rc=1
            pq_launched=1
          else
            printf '    not launched — one review at a time; it stays in the queue\n'
          fi
          ;;
      esac
    fi
  done <<QUEUE
$pq_queue
QUEUE
  return "$pq_rc"
}

# --- self-test -------------------------------------------------------------------------------------
#
# Fixture-driven: a `gh` shim first on PATH answers the four call shapes this script makes, and a
# throwaway git repository stands in for the trusted clone. Every case drives the real argument
# parsing and the real classifier. Nothing here reaches the network.
#
# EVERY ORDINARY CASE RUNS WITH THE THREE CREDENTIAL SELECTORS CLEARED, and only the refusal
# cases set one. Otherwise the suite inherits whatever the launching session holds — and run from
# inside the Codex review profile, where `GH_CONFIG_DIR` is set on purpose, every classifier case
# stops at the real identity guard and the acceptance command fails for a reason that has nothing
# to do with the code under test (PR134-002). Clearing them is not weakening the guard: the
# refusal cases below set each variable explicitly and assert exit 2.

ST_FAIL=0
ST_CLEAN="env -u GH_TOKEN -u GITHUB_TOKEN -u GH_CONFIG_DIR"

st_case() {  # $1=name  $2=expected substring  $3..=argv
  st_name="$1"; st_want="$2"; shift 2
  st_got="$($ST_CLEAN PATH="$ST_BIN:$PATH" bash "$ST_SELF" "$@" 2>&1)"
  st_rc=$?
  if [ "$st_rc" -eq 0 ] && printf '%s' "$st_got" | grep -q -F -- "$st_want"; then
    printf 'ok   %s\n' "$st_name"
  else
    printf 'FAIL %s\n     want exit 0 and: %s\n     got  exit %s: %s\n' "$st_name" "$st_want" "$st_rc" "$st_got"
    ST_FAIL=$((ST_FAIL + 1))
  fi
}

st_absent() {  # $1=name  $2=substring that must NOT appear  $3..=argv
  # Asserts the exit status too: a child that aborted at the guard trivially "does not contain"
  # whatever was being looked for, which is how an absence check reports a false ok.
  st_name="$1"; st_want="$2"; shift 2
  st_got="$($ST_CLEAN PATH="$ST_BIN:$PATH" bash "$ST_SELF" "$@" 2>&1)"
  st_rc=$?
  if [ "$st_rc" -eq 0 ] && ! printf '%s' "$st_got" | grep -q -F -- "$st_want"; then
    printf 'ok   %s\n' "$st_name"
  else
    printf 'FAIL %s\n     want exit 0 and NOT: %s\n     got  exit %s: %s\n' "$st_name" "$st_want" "$st_rc" "$st_got"
    ST_FAIL=$((ST_FAIL + 1))
  fi
}

st_fails() {  # $1=name  $2=expected substring  $3=expected exit  $4..=argv
  st_name="$1"; st_want="$2"; st_want_rc="$3"; shift 3
  st_got="$($ST_CLEAN PATH="$ST_BIN:$PATH" bash "$ST_SELF" "$@" 2>&1)"
  st_rc=$?
  if [ "$st_rc" -eq "$st_want_rc" ] && printf '%s' "$st_got" | grep -q -F -- "$st_want"; then
    printf 'ok   %s (exit %s)\n' "$st_name" "$st_rc"
  else
    printf 'FAIL %s\n     want exit %s and: %s\n     got  exit %s: %s\n' \
      "$st_name" "$st_want_rc" "$st_want" "$st_rc" "$st_got"
    ST_FAIL=$((ST_FAIL + 1))
  fi
}

st_refusal() {  # $1=name  $2=VAR=value  $3=expected substring
  # Clear all three first, then set exactly the one under test, so the case proves that variable
  # and not whatever the launching session happened to be carrying.
  st_name="$1"; st_assign="$2"; st_want="$3"
  st_got="$($ST_CLEAN "$st_assign" PATH="$ST_BIN:$PATH" bash "$ST_SELF" --pr 'fake/repo#101' --clone-root "$ST_CLONES" 2>&1)"
  st_rc=$?
  if [ "$st_rc" -eq 2 ] && printf '%s' "$st_got" | grep -q -F -- "$st_want"; then
    printf 'ok   %s (exit 2)\n' "$st_name"
  else
    printf 'FAIL %s\n     want exit 2 and: %s\n     got  exit %s: %s\n' "$st_name" "$st_want" "$st_rc" "$st_got"
    ST_FAIL=$((ST_FAIL + 1))
  fi
}

st_write_shim() {
  cat > "$ST_BIN/gh" <<SHIM
#!/usr/bin/env bash
KNOWN_SHA="$ST_KNOWN_SHA"
HEAD_SHA="$ST_HEAD_SHA"
if [ "\${1-}" = "api" ] && [ "\${2-}" = "user" ]; then echo "$HUMAN"; exit 0; fi
if [ "\${1-}" = "search" ]; then
  if [ -n "\${ST_FAIL_QUEUE-}" ]; then echo "simulated queue read failure" >&2; exit 1; fi
  printf 'fake/repo\t101\n'
  exit 0
fi
if [ "\${1-}" = "pr" ] && [ "\${2-}" = "view" ]; then
  case "\${3-}" in
    101) printf '%s\tfeat/1-new-thing\tdevelop\tfalse\tfalse\tneeds-ai-review\thttps://x/101\n' "\$HEAD_SHA" ;;
    102) printf '%s\tfeat/2-fixed-up\tdevelop\tfalse\tfalse\tneeds-ai-review\thttps://x/102\n' "\$HEAD_SHA" ;;
    103) printf '%s\tfeat/3-approved\tdevelop\tfalse\tfalse\t\thttps://x/103\n' "\$HEAD_SHA" ;;
    104) printf '%s\tfeat/4-capped\tdevelop\tfalse\tfalse\tneeds-ai-review\thttps://x/104\n' "\$HEAD_SHA" ;;
    105) printf '%s\tchore/5-fanout\tdevelop\tfalse\tfalse\tsop-fanout,needs-ai-review\thttps://x/105\n' "\$HEAD_SHA" ;;
    106) printf '%s\tfeat/6-forked\tdevelop\tfalse\ttrue\tneeds-ai-review\thttps://x/106\n' "\$HEAD_SHA" ;;
    107) printf '%s\tfeat/7-draft\tdevelop\ttrue\tfalse\tneeds-ai-review\thttps://x/107\n' "\$HEAD_SHA" ;;
    108) printf '%s\tfeat/8-nofolder\tdevelop\tfalse\tfalse\tneeds-ai-review\thttps://x/108\n' "\$HEAD_SHA" ;;
    109) printf '%s\tfeat/9-noclone\tdevelop\tfalse\tfalse\tneeds-ai-review\thttps://x/109\n' "\$HEAD_SHA" ;;
    110) printf '%s\tfeat/10-labeloff\tdevelop\tfalse\tfalse\t\thttps://x/110\n' "\$HEAD_SHA" ;;
    111) printf '%s\tfeat/11-stale-approve\tdevelop\tfalse\tfalse\tneeds-ai-review\thttps://x/111\n' "\$HEAD_SHA" ;;
    112) printf '%s\tfeat/12-wrong-branch\tmain\tfalse\tfalse\tneeds-ai-review\thttps://x/112\n' "\$HEAD_SHA" ;;
    *)   exit 1 ;;
  esac
  exit 0
fi
if [ "\${1-}" = "api" ]; then
  if [ -n "\${ST_FAIL_REVIEWS-}" ]; then echo "simulated review-history failure" >&2; exit 1; fi
  case "\${3-}" in
    *pulls/102/reviews) printf '1\tCHANGES_REQUESTED\t%s\t2026-01-01T00:00:00Z\n' "\$KNOWN_SHA" ;;
    *pulls/103/reviews) printf '1\tCHANGES_REQUESTED\t%s\t2026-01-01T00:00:00Z\n' "\$KNOWN_SHA"
                        printf '2\tAPPROVED\t%s\t2026-01-01T01:00:00Z\n' "\$HEAD_SHA" ;;
    *pulls/104/reviews) printf '1\tCHANGES_REQUESTED\t%s\t2026-01-01T00:00:00Z\n' "\$KNOWN_SHA"
                        printf '2\tCHANGES_REQUESTED\t%s\t2026-01-01T01:00:00Z\n' "\$HEAD_SHA" ;;
    *pulls/108/reviews) printf '1\tCHANGES_REQUESTED\tcccccccccccccccccccccccccccccccccccccccc\t2026-01-01T00:00:00Z\n' ;;
    *pulls/110/reviews) printf '1\tCHANGES_REQUESTED\t%s\t2026-01-01T00:00:00Z\n' "\$KNOWN_SHA" ;;
    *pulls/111/reviews) printf '1\tAPPROVED\t%s\t2026-01-01T00:00:00Z\n' "\$KNOWN_SHA" ;;
    *) : ;;
  esac
  exit 0
fi
exit 1
SHIM
  chmod +x "$ST_BIN/gh"
}

st_run_folder() {  # $1=folder name  $2=the Commit: SHA  $3..=further manifest lines
  st_dir="$ST_CLONE/.code-review-runs/$1"; st_commit="$2"; shift 2
  mkdir -p "$st_dir"
  printf '%s\n' 'Repository: fake/repo' "Commit: $st_commit" "$@" > "$st_dir/manifest.md"
}

self_test() {
  ST_SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
  ST_ROOT="$(mktemp -d 2>/dev/null)"
  [ -n "${ST_ROOT:-}" ] || die "self-test: cannot create a scratch directory"
  trap 'rm -rf "$ST_ROOT"' EXIT
  ST_BIN="$ST_ROOT/bin"
  ST_CLONES="$ST_ROOT/clones"
  mkdir -p "$ST_BIN" "$ST_CLONES"

  ST_KNOWN_SHA="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  ST_HEAD_SHA="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

  # The trusted clone: on `develop`, clean, tagged, carrying one run folder pinning KNOWN_SHA.
  ST_CLONE="$ST_CLONES/repo"
  mkdir -p "$ST_CLONE"
  git -C "$ST_CLONE" init -q
  git -C "$ST_CLONE" symbolic-ref HEAD refs/heads/develop
  printf '.code-review-runs/\n' > "$ST_CLONE/.gitignore"
  git -C "$ST_CLONE" -c user.email=st@example.invalid -c user.name=selftest add .gitignore >/dev/null 2>&1
  git -C "$ST_CLONE" -c user.email=st@example.invalid -c user.name=selftest commit -qm init >/dev/null 2>&1
  git -C "$ST_CLONE" tag v9.9.9 >/dev/null 2>&1
  mkdir -p "$ST_CLONE/.code-review-runs/v9.9.9-20260101-0000-known"
  st_run_folder v9.9.9-20260101-0000-known "$ST_KNOWN_SHA" 'Pull request: #102'

  # A directory that is not a git repository, for the no-clone case.
  mkdir -p "$ST_CLONES/nocloner"

  # A `codex` shim, so the live launch path can be exercised without a model.
  cat > "$ST_BIN/codex" <<'CODEXSHIM'
#!/usr/bin/env bash
echo "fixture codex invoked: $*"
exit 0
CODEXSHIM
  chmod +x "$ST_BIN/codex"
  ST_LOCKS="$ST_ROOT/locks"

  st_write_shim

  printf 'review-queue self-test\n'

  st_case 'full — no review by the reviewer yet' \
    'fake/repo#101 full head=bbbbbbb reason=no review by main-wolfpack yet' \
    --pr 'fake/repo#101' --clone-root "$ST_CLONES"
  st_case 'full — prints a fresh run folder carrying the reviewed version' \
    'mkdir -p .code-review-runs/v9.9.9-' \
    --pr 'fake/repo#101' --clone-root "$ST_CLONES"
  st_case 'full — prints the review prompt of record' \
    'Use the wp-independent-review skill. Review PR #101 of fake/repo (head bbbbbbbbbb' \
    --pr 'fake/repo#101' --clone-root "$ST_CLONES"
  st_case 'verification — CHANGES_REQUESTED with the label still on' \
    'fake/repo#102 verification head=bbbbbbb reason=CHANGES_REQUESTED at aaaaaaa, label still on' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  st_case 'verification — reuses the first pass folder, and never mkdirs it (#92, D-219)' \
    'codex exec -p review -C ".code-review-runs/v9.9.9-20260101-0000-known" "Use the wp-independent-review skill. Re-review PR #102' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  st_absent 'verification — emits no mkdir at all' \
    'mkdir' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  st_absent 'dry run — launches nothing and prints no launch line' \
    'launched pid' \
    --pr 'fake/repo#101' --clone-root "$ST_CLONES"
  st_case 'done — an APPROVE at the current head closes the round' \
    'fake/repo#103 done head=bbbbbbb reason=APPROVE by main-wolfpack at the current head' \
    --pr 'fake/repo#103' --clone-root "$ST_CLONES"
  st_case 'cap — two submitted reviews, never a third round' \
    'fake/repo#104 cap head=bbbbbbb reason=2 submitted reviews and no APPROVE at the head' \
    --pr 'fake/repo#104' --clone-root "$ST_CLONES"
  st_case 'skip — sop-fanout, even with the label on' \
    'fake/repo#105 skip head=bbbbbbb reason=sop-fanout' \
    --pr 'fake/repo#105' --clone-root "$ST_CLONES"
  st_case 'skip — fork head' \
    'fake/repo#106 skip head=bbbbbbb reason=fork head' \
    --pr 'fake/repo#106' --clone-root "$ST_CLONES"
  st_case 'skip — draft' \
    'fake/repo#107 skip head=bbbbbbb reason=draft' \
    --pr 'fake/repo#107' --clone-root "$ST_CLONES"
  st_case 'skip — verification with no run folder pinning the reviewed SHA' \
    'no run folder under' \
    --pr 'fake/repo#108' --clone-root "$ST_CLONES"

  # #150 — the pass binds to its own pull request's folder, never to the newest mention of the SHA.
  ST_RUNS="$ST_CLONE/.code-review-runs"
  st_run_folder v9.9.9-20260102-0000-decoy "$ST_HEAD_SHA" 'Pull request: #59' "Comparison base: $ST_KNOWN_SHA"
  touch -t 203001010000 "$ST_RUNS/v9.9.9-20260102-0000-decoy/manifest.md"
  st_case 'verification — a newer manifest that only mentions the SHA is not picked (#150)' \
    'codex exec -p review -C ".code-review-runs/v9.9.9-20260101-0000-known"' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  st_run_folder v9.9.9-20260102-0000-decoy "$ST_KNOWN_SHA" 'Pull request: #59'
  touch -t 203001010000 "$ST_RUNS/v9.9.9-20260102-0000-decoy/manifest.md"
  st_case 'verification — another pull request at the same commit is not picked (#150)' \
    'codex exec -p review -C ".code-review-runs/v9.9.9-20260101-0000-known"' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  rm -rf "$ST_RUNS/v9.9.9-20260102-0000-decoy"
  st_run_folder v9.9.9-20260103-0000-second "$ST_KNOWN_SHA"
  st_case 'verification — a folder that states no pull request is not picked (#150)' \
    'codex exec -p review -C ".code-review-runs/v9.9.9-20260101-0000-known"' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  printf '{ "repository": "fake/repo", "pull_request": 102 }\n' > "$ST_RUNS/v9.9.9-20260103-0000-second/findings.json"
  st_case 'skip — two folders for the same pull request and commit are never guessed between (#150)' \
    'fake/repo#102 skip head=bbbbbbb reason=verification pass, but 2 run folders' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  mv "$ST_RUNS/v9.9.9-20260101-0000-known" "$ST_ROOT/known-aside"
  st_case 'verification — the pull request is read from findings.json when the manifest omits it (#150)' \
    'codex exec -p review -C ".code-review-runs/v9.9.9-20260103-0000-second"' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  sed 's|^Repository: .*|Repository: fake/other|' "$ST_ROOT/known-aside/manifest.md" \
    > "$ST_RUNS/v9.9.9-20260103-0000-second/manifest.md"
  st_case 'skip — a folder for another repository is not picked (#150)' \
    'fake/repo#102 skip head=bbbbbbb reason=verification pass, but no run folder under' \
    --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  rm -rf "$ST_RUNS/v9.9.9-20260103-0000-second"
  mv "$ST_ROOT/known-aside" "$ST_RUNS/v9.9.9-20260101-0000-known"

  st_case 'skip — no trusted local clone' \
    'reason=no trusted local clone at' \
    --pr 'fake/nocloner#109' --clone-root "$ST_CLONES"
  st_case 'skip — CHANGES_REQUESTED but the label is already off' \
    'needs-ai-review is off' \
    --pr 'fake/repo#110' --clone-root "$ST_CLONES"
  st_case 'full — a stale APPROVE restarts the round, still under the cap' \
    'fake/repo#111 full head=bbbbbbb reason=APPROVE pinned to aaaaaaa' \
    --pr 'fake/repo#111' --clone-root "$ST_CLONES"
  st_case 'skip — the clone is not on the pull request base branch' \
    'not the PR base branch main' \
    --pr 'fake/repo#112' --clone-root "$ST_CLONES"
  st_case 'queue read — the org queue is the default source' \
    'fake/repo#101 full' \
    --clone-root "$ST_CLONES"

  # PR134-001 — a GitHub read that fails is never an empty result.
  ST_FAIL_QUEUE=1; export ST_FAIL_QUEUE
  st_fails 'read failure — an unreadable queue is not an empty queue' \
    'could not read the queue' 1 \
    --clone-root "$ST_CLONES"
  unset ST_FAIL_QUEUE
  ST_FAIL_REVIEWS=1; export ST_FAIL_REVIEWS
  st_fails 'read failure — an unreadable review history never classifies full' \
    "fake/repo#101 error head=bbbbbbb reason=could not read $REVIEWER's review history" 1 \
    --pr 'fake/repo#101' --clone-root "$ST_CLONES"
  st_fails 'read failure — and it names no codex invocation to run' \
    'error head=' 1 \
    --pr 'fake/repo#104' --clone-root "$ST_CLONES"
  st_got="$($ST_CLEAN PATH="$ST_BIN:$PATH" bash "$ST_SELF" --pr 'fake/repo#104' --clone-root "$ST_CLONES" 2>&1)"
  if printf '%s' "$st_got" | grep -q -F -- 'codex exec'; then
    printf 'FAIL read failure — a failed read still printed a codex invocation\n'
    ST_FAIL=$((ST_FAIL + 1))
  else
    printf 'ok   read failure — a failed read prints no codex invocation\n'
  fi
  unset ST_FAIL_REVIEWS

  # PR134-003 — the live launcher never recreates a vanished first-pass folder.
  ST_VERIF="$ST_CLONE/.code-review-runs/v9.9.9-20260101-0000-known"
  printf '{}\n' > "$ST_VERIF/findings.json"
  printf '{}\n' > "$ST_VERIF/claude-review-response.json"
  WP_REVIEW_QUEUE_LOCK_ROOT="$ST_LOCKS"; export WP_REVIEW_QUEUE_LOCK_ROOT
  st_case 'live run — a verification pass with its evidence pack intact launches' \
    'launched pid' \
    --run --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  if grep -q 'fixture codex invoked' "$ST_VERIF/codex-exec.log" 2>/dev/null; then
    printf 'ok   live run — the launch log lands inside the run folder\n'
  else
    printf 'FAIL live run — no codex-exec.log inside the run folder\n'
    ST_FAIL=$((ST_FAIL + 1))
  fi
  rm -f "$ST_VERIF/findings.json"
  st_fails 'live run — a verification pass whose evidence pack vanished fails closed' \
    'NOT launched' 1 \
    --run --pr 'fake/repo#102' --clone-root "$ST_CLONES"
  if [ -f "$ST_VERIF/findings.json" ]; then
    printf 'FAIL live run — the vanished evidence pack was recreated\n'
    ST_FAIL=$((ST_FAIL + 1))
  else
    printf 'ok   live run — the vanished evidence pack was not recreated\n'
  fi
  unset WP_REVIEW_QUEUE_LOCK_ROOT
  printf '{}\n' > "$ST_VERIF/findings.json"

  st_fails 'retired — --watch is refused' '--watch is retired' 1 --run --watch 900

  st_refusal 'identity — GH_TOKEN set'      'GH_TOKEN=x'      'REFUSING TO START — GH_TOKEN is set'
  st_refusal 'identity — GITHUB_TOKEN set'  'GITHUB_TOKEN=x'  'REFUSING TO START — GITHUB_TOKEN is set'
  st_refusal 'identity — GH_CONFIG_DIR set' 'GH_CONFIG_DIR=x' 'REFUSING TO START — GH_CONFIG_DIR is set'

  # The wrong login: a shim answering with the reviewer's account instead of the human's.
  cat > "$ST_BIN/gh" <<'WRONGLOGIN'
#!/usr/bin/env bash
if [ "${1-}" = "api" ] && [ "${2-}" = "user" ]; then echo "main-wolfpack"; exit 0; fi
exit 1
WRONGLOGIN
  chmod +x "$ST_BIN/gh"
  st_got="$($ST_CLEAN PATH="$ST_BIN:$PATH" bash "$ST_SELF" --pr 'fake/repo#101' --clone-root "$ST_CLONES" 2>&1)"
  st_rc=$?
  if [ "$st_rc" -eq 2 ] && printf '%s' "$st_got" | grep -q -F -- 'gh api user is main-wolfpack, expected ryan-wolfpack'; then
    printf 'ok   identity — gh api user is the reviewer, not the human (exit 2)\n'
  else
    printf 'FAIL identity — gh api user is the reviewer, not the human\n     got exit %s: %s\n' "$st_rc" "$st_got"
    ST_FAIL=$((ST_FAIL + 1))
  fi

  if [ "$ST_FAIL" -eq 0 ]; then
    printf 'all self-test cases passed\n'
    exit 0
  fi
  printf 'self-test FAILED (%s case(s))\n' "$ST_FAIL" >&2
  exit 1
}

# --- main ------------------------------------------------------------------------------------------

if [ "$SELF_TEST" = "true" ]; then self_test; fi

guard_identity || exit 2

if [ "$DO_RUN" = "true" ]; then
  mkdir -p "$LOCK_ROOT" || die "cannot create $LOCK_ROOT"
  LOCK="$LOCK_ROOT/queue.lock"
  if ! mkdir "$LOCK" 2>/dev/null; then
    die "a review is already in flight (lock $LOCK). Remove it only when nothing is running."
  fi
  printf 'pid %s started %s\n' "$$" "$(date +%Y-%m-%dT%H:%M:%S%z)" > "$LOCK/owner"
  trap 'rm -rf "$LOCK"' EXIT INT TERM
fi

STATUS=0
process_queue || STATUS=1
exit "$STATUS"
