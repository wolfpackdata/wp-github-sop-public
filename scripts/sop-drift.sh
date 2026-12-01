#!/usr/bin/env bash
#
# sop-drift.sh — decide what in a `scripts/sop-audit.sh` table is DRIFT, and write the body of
# the one issue the scheduled audit keeps (#113).
#
# `sop-audit.sh` measures. This script judges. They are deliberately two files: the measurement
# is expensive, needs a credential and hits ~200 endpoints, while the judgement is pure text and
# can therefore be run against fixtures on a laptop with no network and no token —
# `scripts/sop-drift.sh --self-test` does exactly that. A judgement embedded in YAML could only
# ever be tested by merging it and waiting for a scheduled run.
#
# READ-ONLY over its input, and it writes only the files you name with `--out` / `--status`.
# It makes no network call of any kind.
#
# Usage:
#   scripts/sop-drift.sh --audit audit.md --out body.md [--status status.env] \
#                        [--notes notes.md] [--force-drift] [--sweep-complete true|false] \
#                        [--run-url URL] [--owner wolfpackdata] [--accepted FILE]
#   scripts/sop-drift.sh --print-marker drift|expiry
#   scripts/sop-drift.sh --self-test
#
# Exit status:
#   0   the fleet is CLEAN — the caller opens nothing and says nothing.
#   10  DRIFT — `--out` holds the issue body to publish.
#   2   usage error, or an audit file with no table in it (which is itself reported as drift
#       when `--out` was given, because "we could not read the audit" must never render as
#       "clean").
#
# ---------------------------------------------------------------------------------------------
# WHAT COUNTS AS DRIFT
#
# The rules below are the ones written down in docs/sop/09-roles-and-permissions.md, "The weekly
# fleet audit". If you change one here, change it there in the same pull request — the doc is the
# rule and this script is its implementation, and a reader who finds them disagreeing has no way
# to tell which one is lying.
#
#   Rulesets · Labels · CODEOWNERS · CLAUDE.md · AGENTS.md · .gitignore · AI-review ·
#   Review gate                     `Y` is clean, everything else is DRIFT.
#
#   Templates                       `inherited` and `source` are clean · `shadowing: …` is
#                                   INFORMATIONAL, permanently (#128) · everything else,
#                                   including `source: missing …` and `?`, is DRIFT.
#
#   Workflows                       `stub`, `copy` and `source` are clean · `unswept: …` is
#                                   PENDING while `--sweep-complete` is false and DRIFT once it
#                                   is true, which it has been since 2026-09-04 · everything
#                                   else — `drift:`, `mismatch:`, `partial:`, `missing:`,
#                                   `mixed:`, `none`, `?` — is DRIFT.
#
#   Reviewer                        `Y` (and `source`) are clean · `no-job` rides the SAME switch
#                                   as `unswept:` — a caller stub is what makes the request job
#                                   reachable, so the two clear together — and is therefore DRIFT
#                                   today · everything else, `pending-tag:`, `access:` and `?`,
#                                   is DRIFT.
#
#   Invariant                       `Y` is clean · `gap: #N` is DRIFT — a live violation of
#                                   topic 03's invariant, fixable with one `gh issue edit
#                                   --add-label` — UNLESS `owner/repo #N` is named in
#                                   `scripts/sop-invariant-accepted.txt`, in which case that ONE
#                                   issue is ACCEPTED: listed under its own heading, counted
#                                   toward neither `findings` nor `drift_repos` (#137) ·
#                                   `nodeliv: <n>` is INFORMATIONAL: it counts merged pull
#                                   requests that delivered no issue (unnumbered branch and
#                                   no `Delivers:` line; it was `norefs:` before #197), which
#                                   nothing can fix
#                                   after the fact, and letting it open the issue would put a
#                                   permanent 30-row block in front of the reader and train them
#                                   to ignore all of it.
#
#   Default branch                  informational — it is context for the other columns, not a
#                                   verdict, and `main` is legitimate on a Lightweight repo.
#
#   ANY OTHER COLUMN                strict: `Y` is clean and anything else is DRIFT, plus a
#                                   loud note naming the column. `sop-audit.sh` grows columns,
#                                   and the safe default for a column this script has never
#                                   heard of is to report it rather than to swallow it. Teaching
#                                   it a new column is one line in `classify_cell` and one entry
#                                   in `KNOWN_COLUMNS`.
#
# THE SWEEP SWITCH, THROWN 2026-09-04. `unswept:` (and, on the same switch, `no-job`) is what
# every repo read until the 6.5 fan-out sweep installed the caller stubs — scheduled work, not
# drift, listed under its own heading and unable to open the issue. The sweep completed on
# 2026-09-04 across all 35 non-source repositories, and the pull request that recorded that set
# `SOP_SWEEP_COMPLETE` to `'true'` in `.github/workflows/sop-audit.yml` (#132) — one variable, in
# the same change that made those values wrong. Both are DRIFT from that run on: a repo reading
# either has moved backwards.
#
# Nothing turns the variable back to `'false'` for THIS sweep — there is no state in which
# `unswept:` becomes scheduled work again, which is what the workflow's header means by "it does
# not go back". The MECHANISM is another matter and stays, along with the pending tier it feeds:
# the next fleet-wide rollout sets the variable to `'false'` in the pull request that starts it
# and back to `'true'` in the one that finishes it. `--sweep-complete` keeps both paths under test
# in `--self-test`, which is why neither side of the switch can rot between rollouts.
#
# `shadowing:` USED TO BE ON THAT SWITCH AND IS NOT ANY MORE (#128). The 6.5 sweep never removed
# the per-repo issue and PR templates — `scripts/retrofit-repo.sh` says so in its own comments —
# and the Admin has ruled that no separate fan-out will:
#
#     "no separate fan-out to remove the 34 repos' shadowing issue/PR templates"
#         — Ry, 2026-09-03 9:12 PM PT
#
# So templates stay per-repo where they exist, `shadowing:` is a permanent, reported FACT rather
# than scheduled work, and it is INFORMATIONAL: counted, listed, and never able to open this
# issue — including after the sweep switch flips, which under the old rule would have dropped 34
# rows of non-drift into the issue on one day.
#
# THE ACCEPTED LIST — `scripts/sop-invariant-accepted.txt` (#137). `Refs #N` in a merged pull
# request is a plain cross-reference, not a claim that the pull request fixed `#N` — the SOP bans
# closing keywords precisely so it stays one. Until 2026-10-22 the audit (and the labeller) read
# every `Refs #N` anyway, so a pull request that CITES, DEFERS or FILES an issue was
# indistinguishable, to this column, from one that fixed it. Twelve such rows across three
# repositories held the fleet's drift issue open with no work behind any of them, and the Admin
# ruled:
#
#     "option 4, accept and annotate."
#         — Ry, 2026-09-04 1:35 PM PT
#
# ACCEPT AND ANNOTATE, NOT SUPPRESS. A named issue's `gap:` is still parsed, still attributed to
# its repository, and still printed in the issue under "Known long-lived references (accepted,
# #137)" with the reason it was accepted. What it loses is only the power to open or hold the
# issue. A fleet whose only invariant rows are accepted references is therefore CLEAN and silent,
# and the run closes the drift issue.
#
# It is a LIST, not a heuristic: option 3 of #137 — infer acceptance from an issue's labels or the
# prose of its body — was deliberately not taken, because the value of every cell in this pipeline
# is that it is a measurement, and an entry somebody wrote and merged is one. An issue NOT on the
# list is drift exactly as before, so the 2026-08-31 failure the column exists to catch — a real
# fix merged, the issue left open and unlabelled — is still caught.
#
# THE LIST IS NOW THE RECORD OF THE PAST (#197; the Admin's ruling on #142, 2026-10-22). The audit
# no longer reads `Refs` at all: it keys on what a merged pull request DELIVERS — its
# `Delivers: #N` lines, else its head branch's number under `prefix/N-slug` (topic 03, "What a
# merged PR delivers"). The ruling dates from 2026-10-22, so the list records the
# references of before; entries the narrower parser no longer matches go STALE below and are
# pruned when seen. The file format and every rule here are unchanged — the list is simply
# expected to shrink.
#
# The list is measured too. An entry this run's audit did not match — its issue closed or labelled
# `fixed-on-develop`, or the pull request that referenced it rolled out of the 30-PR window the
# column looks back over — is reported as a STALE ENTRY, informational, so the list cannot rot in
# silence. A malformed line is a hard error (exit 2), never a silently skipped entry.
#
# STALE IS ONLY EVER SAID ABOUT A MEASURED REPOSITORY (PR141-001). An entry whose repository is
# absent from this run's table, or whose Invariant cell read `?`, is reported as NOT CHECKED THIS
# RUN — never as stale. `?` means the audit did not know; calling that stale would tell the reader
# to delete an entry on the strength of a failed read, and the next successful run would report
# the reference it protected as drift. Same rule as everywhere else in this pipeline: "we could
# not check" and "it is gone" are different sentences.
#
# A `?` IS ALWAYS DRIFT. An unreadable column means the audit does not know. "We could not check"
# and "it is fine" are different sentences and this script never confuses them.
# ---------------------------------------------------------------------------------------------

set -euo pipefail

AUDIT=""
NOTES=""
OUT=""
STATUS_OUT=""
RUN_URL=""
OWNER="wolfpackdata"
SWEEP_COMPLETE="false"
FORCE_DRIFT="false"
# The accepted long-lived references (#137). Defaults to the copy that ships beside this script,
# so the workflow needs no new argument and the list travels with the rules it changes.
ACCEPTED_FILE="$(dirname "$0")/sop-invariant-accepted.txt"

# The hidden markers that make the two issues findable. `sop-audit.yml` asks for them with
# `--print-marker` instead of hard-coding its own copy: two copies of a marker string is one
# typo away from a second issue being filed every week, which is the one outcome #113 forbids.
MARKER_DRIFT='<!-- sop-audit-drift: v1 -->'
MARKER_EXPIRY='<!-- sop-audit-token-expiry: v1 -->'

die() { echo "error: $*" >&2; exit 2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --audit)          [[ -n "${2:-}" ]] || die "--audit needs a value"; AUDIT="$2"; shift 2 ;;
    --notes)          [[ -n "${2:-}" ]] || die "--notes needs a value"; NOTES="$2"; shift 2 ;;
    --out)            [[ -n "${2:-}" ]] || die "--out needs a value"; OUT="$2"; shift 2 ;;
    --status)         [[ -n "${2:-}" ]] || die "--status needs a value"; STATUS_OUT="$2"; shift 2 ;;
    --run-url)        [[ -n "${2:-}" ]] || die "--run-url needs a value"; RUN_URL="$2"; shift 2 ;;
    --owner)          [[ -n "${2:-}" ]] || die "--owner needs a value"; OWNER="$2"; shift 2 ;;
    --sweep-complete) [[ -n "${2:-}" ]] || die "--sweep-complete needs a value"; SWEEP_COMPLETE="$2"; shift 2 ;;
    --accepted)       [[ $# -ge 2 ]] || die "--accepted needs a value"; ACCEPTED_FILE="$2"; shift 2 ;;
    --force-drift)    FORCE_DRIFT="true"; shift ;;
    --print-marker)
      case "${2:-}" in
        drift)  printf '%s\n' "$MARKER_DRIFT"; exit 0 ;;
        expiry) printf '%s\n' "$MARKER_EXPIRY"; exit 0 ;;
        *) die "--print-marker takes drift or expiry" ;;
      esac ;;
    --self-test)      SELF_TEST="true"; shift ;;
    -h|--help) sed -n '3,30p' "$0" | sed 's/^#\{0,1\} \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done

case "$SWEEP_COMPLETE" in
  true|false) ;;
  *) die "--sweep-complete takes true or false, not '$SWEEP_COMPLETE'" ;;
esac

# --- the judgement --------------------------------------------------------------------------

# norm_col <header cell> -> a stable key: lowercased, backticks and surrounding spaces gone.
norm_col() {
  local c="${1//\`/}"
  c="$(printf '%s' "$c" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  printf '%s' "$c" | tr '[:upper:]' '[:lower:]'
}

trim() { printf '%s' "$1" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }

# --- the accepted long-lived references (#137) ------------------------------------------------
#
# One entry per line: `owner/repo #N — reason — YYYY-MM-DD`, three fields separated by a
# space-em dash-space. `#`-led lines are comments, blank lines are ignored, and a line that does
# not parse is a hard error — a typo that silently accepted nothing would look exactly like a
# working list, which is the one way this file could lie.
ACC_REPO=(); ACC_NUM=(); ACC_REASON=(); ACC_DATE=(); ACC_MATCHED=()

load_accepted() {
  local file="$1" line lineno=0
  local re='^([^[:space:]]+/[^[:space:]]+)[[:space:]]+#([0-9]+)[[:space:]]+—[[:space:]]+(.+)[[:space:]]+—[[:space:]]+([0-9]{4}-[0-9]{2}-[0-9]{2})$'
  [[ -n "$file" ]] || return 0
  if [[ ! -f "$file" ]]; then
    # The safe direction: with no list, every `gap:` is drift again. Said out loud rather than
    # assumed, because a missing list is a repository that has lost a file.
    echo "warning: no accepted-list file at '$file' — every gap: is judged strictly" >&2
    return 0
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    lineno=$((lineno + 1))
    line="${line%$'\r'}"
    line="$(trim "$line")"
    [[ -n "$line" ]] || continue
    [[ "$line" == '#'* ]] && continue
    if [[ ! "$line" =~ $re ]]; then
      die "$file:$lineno is not 'owner/repo #N — reason — YYYY-MM-DD': $line"
    fi
    # Copied out before anything else runs: BASH_REMATCH is global state and the next `[[ =~ ]]`
    # anywhere would overwrite it.
    local m_repo="${BASH_REMATCH[1]}" m_num="${BASH_REMATCH[2]}"
    local m_reason="${BASH_REMATCH[3]}" m_date="${BASH_REMATCH[4]}"
    ACC_REPO+=("$m_repo")
    ACC_NUM+=("$m_num")
    ACC_REASON+=("$(trim "$m_reason")")
    ACC_DATE+=("$m_date")
    ACC_MATCHED+=(0)
  done < "$file"
}

# measured_invariant <repo> -> true when this run actually READ that repository's Invariant cell.
# `MEASURED_REPOS` is filled in by run_report from the raw cell, before any judgement: a row whose
# Invariant is `?` is not in it, and neither is a repository the table never carried.
measured_invariant() {
  case $'\n'"$MEASURED_REPOS"$'\n' in
    *$'\n'"$1"$'\n'*) return 0 ;;
  esac
  return 1
}

# accepted_counts -> sets ACC_HIT (entries this run's audit matched), ACC_STALE (entries whose
# repository WAS measured and that matched nothing) and ACC_UNMEASURED (entries this run could not
# check at all).
#
# A stale entry is not an error: the issue may have been closed or labelled, or the pull request
# that referenced it may simply have rolled out of the 30-PR window. Either way the entry is no
# longer doing anything and should be deleted, and saying so is what keeps the list from rotting.
#
# The third bucket exists because those two sentences are only true about a repository this run
# actually read (PR141-001). An absent row, or an Invariant cell reading `?`, means the audit did
# not know — and "delete the entry" is exactly the wrong instruction to hand someone on the
# strength of a failed read: the next successful run would report the protected reference as
# drift. So it is counted and named separately, and never called stale.
accepted_counts() {
  local i
  ACC_HIT=0; ACC_STALE=0; ACC_UNMEASURED=0
  for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
    if [[ "${ACC_MATCHED[$i]}" == "1" ]]; then
      ACC_HIT=$((ACC_HIT + 1))
    elif measured_invariant "${ACC_REPO[$i]}"; then
      ACC_STALE=$((ACC_STALE + 1))
    else
      ACC_UNMEASURED=$((ACC_UNMEASURED + 1))
    fi
  done
}

# accepted_index <repo> <issue number> -> prints the entry's index, or fails.
accepted_index() {
  local repo="$1" num="$2" i
  for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
    if [[ "${ACC_REPO[$i]}" == "$repo" && "${ACC_NUM[$i]}" == "$num" ]]; then
      printf '%s' "$i"; return 0
    fi
  done
  return 1
}

# classify_cell <column key> <value> <repo>
#
# The whole rulebook, in one function, because a rulebook spread over three functions is a
# rulebook nobody can read in one sitting.
#
# It SETS globals rather than printing a verdict, and is therefore called plainly, never in a
# command substitution (#137): one invariant cell can now split into an accepted part and a
# drifting part, and marking an accepted entry as matched — which is what the stale check reads —
# has to survive the call.
#
#   CELL_VERDICT   clean | drift | pending | info
#   CELL_VALUE     the part of the cell that verdict is about. Identical to <value> for every
#                  column except `invariant`, where an accepted issue is taken out of it so the
#                  drift row names only what is still drift.
classify_cell() {
  local key="$1" value="$2" repo="${3:-}" part
  CELL_VERDICT="clean"; CELL_VALUE="$value"
  case "$key" in
    repo|'default branch')
      CELL_VERDICT='info'; return 0 ;;
    templates)
      case "$value" in
        inherited|source)  CELL_VERDICT='clean' ;;
        # Informational, on no switch at all (#128). See THE PENDING SWITCH in the header for
        # the ruling this implements.
        shadowing:*)       CELL_VERDICT='info' ;;
        *)                 CELL_VERDICT='drift' ;;
      esac
      return 0 ;;
    workflows)
      case "$value" in
        stub|copy|source)  CELL_VERDICT='clean' ;;
        unswept:*)         if [[ "$SWEEP_COMPLETE" == "true" ]]; then CELL_VERDICT='drift'; else CELL_VERDICT='pending'; fi ;;
        *)                 CELL_VERDICT='drift' ;;
      esac
      return 0 ;;
    reviewer)
      # Whether labelling a PR in that repo actually reaches `main-wolfpack` (#116, #120).
      # `no-job` rides the SWEEP SWITCH with `unswept:` because it has the same cause: a repo
      # still on the pre-#105 standalone gate carries no `request-review` job and calls nothing
      # that does, and installing the caller stub is what fixes both. Judging it strictly before
      # the sweep put 35 rows — 35 of 39 findings — into the drift issue for work already
      # scheduled. `pending-tag:` and `access:` are NOT on the switch: those are a repo that has
      # been swept and still cannot reach the reviewer.
      case "$value" in
        Y|source)  CELL_VERDICT='clean' ;;
        no-job)    if [[ "$SWEEP_COMPLETE" == "true" ]]; then CELL_VERDICT='drift'; else CELL_VERDICT='pending'; fi ;;
        *)         CELL_VERDICT='drift' ;;
      esac
      return 0 ;;
    invariant)
      # A compound cell: `gap: #30 · nodeliv:2 (PR #38 #37)`. The parts are judged separately and
      # the worst one wins, so a row whose only invariant content is `nodeliv:` stays quiet while
      # the same row with a `gap:` speaks.
      #
      # Since #137 the `gap:` part is judged ISSUE BY ISSUE against the accepted list, because a
      # single cell routinely mixes the two: `gap: #190 #263 #299`, where the first two are
      # long-lived references somebody accepted by name and the third is a real fix left open and
      # unlabelled. The accepted numbers drop out of the value, so the drift row names only what
      # is still drift, and the cell goes clean only when nothing is left.
      local verdict="clean" kept="" nums one keep_nums acc_nums idx
      # `|| [[ -n "$part" ]]`: the last part carries no trailing newline (sed on some platforms
      # preserves its absence), and without this the final `nodeliv:` of a compound cell is read
      # and then discarded by read's EOF status — which is exactly the part that decides whether
      # the row is informational or clean.
      while IFS= read -r part || [[ -n "$part" ]]; do
        part="$(trim "$part")"
        [[ -n "$part" ]] || continue
        case "$part" in
          Y)        ;;
          nodeliv:*)
            if [[ "$verdict" == "clean" ]]; then verdict="info"; fi
            kept="${kept:+$kept · }$part" ;;
          gap:*)
            nums="${part#gap:}"; keep_nums=""; acc_nums=""
            for one in $nums; do
              one="${one//[^0-9]/}"
              [[ -n "$one" ]] || continue
              if idx="$(accepted_index "$repo" "$one")"; then
                ACC_MATCHED[$idx]=1
                acc_nums="${acc_nums:+$acc_nums }#$one"
              else
                keep_nums="${keep_nums:+$keep_nums }#$one"
              fi
            done
            if [[ -n "$keep_nums" ]]; then
              verdict="drift"
              kept="${kept:+$kept · }gap: $keep_nums"
            fi ;;
          *)
            verdict="drift"
            kept="${kept:+$kept · }$part" ;;
        esac
      done < <(printf '%s' "$value" | sed 's/ · /\n/g')
      CELL_VERDICT="$verdict"
      CELL_VALUE="${kept:-$value}"
      return 0 ;;
    *)
      # Strict by default — including for a column added to sop-audit.sh after this script was
      # written. See the header: reporting an unknown column is recoverable, swallowing it is not.
      if [[ "$value" == "Y" ]]; then CELL_VERDICT='clean'; else CELL_VERDICT='drift'; fi
      return 0 ;;
  esac
}

KNOWN_COLUMNS="repo|default branch|rulesets|labels|codeowners|templates|claude.md|agents.md|.gitignore|ai-review|review gate|workflows|reviewer|invariant"

# --- parse ------------------------------------------------------------------------------------

run_report() {
  local audit_file="$1"

  COL_KEYS=()
  FIND_REPO=(); FIND_COL=(); FIND_VAL=()
  PEND_REPO=(); PEND_COL=(); PEND_VAL=()
  INFO_REPO=(); INFO_COL=(); INFO_VAL=()
  TABLE_LINES=()
  UNKNOWN_COLS=()
  DRIFT_REPOS=(); TOTAL_ROWS=0
  MEASURED_REPOS=""

  local in_table=0 line
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ $in_table -eq 0 ]]; then
      # The audit table is the one that starts with `| Repo |`. Nothing else in the document does.
      if [[ "$line" == '| Repo |'* ]]; then
        in_table=1
        TABLE_LINES+=("$line")
        local cells=() c key
        IFS='|' read -r -a cells <<< "${line:1:${#line}-2}"
        for c in "${cells[@]}"; do
          key="$(norm_col "$c")"
          COL_KEYS+=("$key")
          if [[ "|$KNOWN_COLUMNS|" != *"|$key|"* ]]; then UNKNOWN_COLS+=("$key"); fi
        done
      fi
      continue
    fi

    # Inside the table. It ends at the first line that is not a table row.
    if [[ "$line" != '|'* ]]; then break; fi
    TABLE_LINES+=("$line")
    [[ "$line" == '|---'* ]] && continue

    local repo_name="" i value key verdict row_drifted=0
    cells=()
    IFS='|' read -r -a cells <<< "${line:1:${#line}-2}"

    repo_name="$(trim "${cells[0]//\`/}")"
    [[ -n "$repo_name" ]] || continue
    TOTAL_ROWS=$((TOTAL_ROWS + 1))

    for ((i = 1; i < ${#COL_KEYS[@]} && i < ${#cells[@]}; i++)); do
      key="${COL_KEYS[$i]}"
      value="$(trim "${cells[$i]}")"
      value="${value//\`/}"
      # Recorded from the RAW cell, before any judgement: an Invariant that reads `?` was not
      # measured, and the accepted list's stale check is not allowed to speak about it
      # (PR141-001).
      if [[ "$key" == "invariant" && "$value" != "?" ]]; then
        MEASURED_REPOS="${MEASURED_REPOS}${MEASURED_REPOS:+$'\n'}$repo_name"
      fi
      # Sets CELL_VERDICT and CELL_VALUE, and marks any accepted entry it matched. Deliberately
      # not a command substitution — see classify_cell's own comment.
      classify_cell "$key" "$value" "$repo_name"
      verdict="$CELL_VERDICT"
      value="$CELL_VALUE"
      case "$verdict" in
        drift)
          FIND_REPO+=("$repo_name"); FIND_COL+=("${key}"); FIND_VAL+=("$value"); row_drifted=1 ;;
        pending)
          PEND_REPO+=("$repo_name"); PEND_COL+=("${key}"); PEND_VAL+=("$value") ;;
        info)
          if [[ "$key" != "default branch" && "$value" != "Y" ]]; then
            INFO_REPO+=("$repo_name"); INFO_COL+=("${key}"); INFO_VAL+=("$value")
          fi ;;
      esac
    done
    [[ $row_drifted -eq 1 ]] && DRIFT_REPOS+=("$repo_name")
  done < "$audit_file"

  [[ ${#COL_KEYS[@]} -gt 0 ]]
}

# --- render -----------------------------------------------------------------------------------

md_escape_pipes() { printf '%s' "${1//|/\\|}"; }

render_body() {
  local findings=${#FIND_REPO[@]} pending=${#PEND_REPO[@]} info=${#INFO_REPO[@]}
  local drifted=${#DRIFT_REPOS[@]} i

  printf '%s\n\n' "$MARKER_DRIFT"
  printf '**SOP fleet drift.** Audit of `%s` — %s of %s repositories carry at least one finding.\n\n' \
    "$OWNER" "$drifted" "$TOTAL_ROWS"
  printf 'This body is rewritten by every run of `.github/workflows/sop-audit.yml`, and it is the **only**\n'
  printf 'issue that workflow ever opens. The run that finds a clean fleet closes it; the next drift\n'
  printf 'reopens this same issue rather than filing a new one. Fix the rows below and the next run is\n'
  printf 'silent — that silence is the whole point.\n\n'

  if [[ -n "$NOTES" && -s "$NOTES" ]]; then
    cat "$NOTES"
    printf '\n'
  fi

  if [[ ${#UNKNOWN_COLS[@]} -gt 0 ]]; then
    printf '> **This classifier does not know the column(s) `%s`.** They are being judged strictly\n' \
      "$(IFS=', '; printf '%s' "${UNKNOWN_COLS[*]}")"
    printf '> (`Y` clean, anything else drift). If that is wrong for one of them, teach\n'
    printf '> `classify_cell` in `scripts/sop-drift.sh` about it and say so in\n'
    printf '> `docs/sop/09-roles-and-permissions.md`.\n\n'
  fi

  if [[ $findings -gt 0 ]]; then
    printf '### Drift — %s finding(s) across %s repo(s)\n\n' "$findings" "$drifted"
    printf '| Repo | Column | What the audit read |\n|---|---|---|\n'
    for ((i = 0; i < findings; i++)); do
      printf '| `%s` | %s | `%s` |\n' "${FIND_REPO[$i]}" "$(md_escape_pipes "${FIND_COL[$i]}")" \
        "$(md_escape_pipes "${FIND_VAL[$i]}")"
    done
    printf '\n'
  else
    printf '### Drift\n\nNone in the table. This issue is open because of the run health above.\n\n'
  fi

  accepted_counts
  if [[ $ACC_HIT -gt 0 || $ACC_STALE -gt 0 || $ACC_UNMEASURED -gt 0 ]]; then
    printf '### Known long-lived references (accepted, #137) — %s row(s), never opens this issue\n\n' "$ACC_HIT"
    printf 'Before 2026-10-22 the Invariant column read every `Refs #N`, so a merged pull request that\n'
    printf '**cites**, **defers** or **files** an issue read exactly like one that fixed it. Since the\n'
    printf 'ruling on #142 (#197) `Refs` is a citation only, and the column keys on what a pull request\n'
    printf '**delivers** — its `Delivers: #N` lines, else its head branch number (`prefix/N-slug`). The\n'
    printf 'rows below are named one by one in `scripts/sop-invariant-accepted.txt`, the record of that\n'
    printf 'past, and were ruled accepted rather than labelled — *"option 4, accept and annotate"*\n'
    printf '(Admin, 2026-09-04; the evidence for each is in issue #137). They are listed every run and\n'
    printf 'counted toward neither the findings nor the drifted-repo tally. **A `gap:` that is not on\n'
    printf 'that list is still drift**, including one sitting in the same cell as an accepted issue.\n\n'
    if [[ $ACC_HIT -gt 0 ]]; then
      printf '| Repo | Issue | Why the reference is not a fix | Accepted |\n|---|---|---|---|\n'
      for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
        [[ "${ACC_MATCHED[$i]}" == "1" ]] || continue
        printf '| `%s` | #%s | %s | %s |\n' "${ACC_REPO[$i]}" "${ACC_NUM[$i]}" \
          "$(md_escape_pipes "${ACC_REASON[$i]}")" "${ACC_DATE[$i]}"
      done
      printf '\n'
    fi
    if [[ $ACC_STALE -gt 0 ]]; then
      printf '**%s stale allow-list entry(ies).** Listed in `scripts/sop-invariant-accepted.txt`, but this\n' "$ACC_STALE"
      printf 'run reported no `gap:` for them: the issue has been closed or labelled `fixed-on-develop`,\n'
      printf 'the pull request that referenced it has rolled out of the 30-PR window the column looks back\n'
      printf 'over, or — since 2026-10-22 (#197) — that pull request only cited it with `Refs`, which the\n'
      printf 'column no longer reads. Nothing is broken — the entry is simply no longer doing anything, and\n'
      printf 'the list is meant to shrink: the next pull request that touches the file should delete it.\n'
      printf 'Reported so the list cannot rot in silence.\n\n'
      printf '| Repo | Issue | Entry | Accepted |\n|---|---|---|---|\n'
      for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
        [[ "${ACC_MATCHED[$i]}" == "1" ]] && continue
        measured_invariant "${ACC_REPO[$i]}" || continue
        printf '| `%s` | #%s | %s | %s |\n' "${ACC_REPO[$i]}" "${ACC_NUM[$i]}" \
          "$(md_escape_pipes "${ACC_REASON[$i]}")" "${ACC_DATE[$i]}"
      done
      printf '\n'
    fi
    if [[ $ACC_UNMEASURED -gt 0 ]]; then
      printf '**%s allow-list entry(ies) were not checked this run — NOT stale.** Their repository is\n' "$ACC_UNMEASURED"
      printf 'absent from the table above, or its Invariant cell read `?`. A `?` means the audit did not\n'
      printf 'know, which is not the same as the reference being gone, so nothing here should be deleted\n'
      printf 'on the strength of it — the follow-up is to re-run the audit\n'
      printf '(`docs/sop/09-roles-and-permissions.md`, "A `?` is never rendered as an `N`").\n\n'
      printf '| Repo | Issue | Entry | Accepted |\n|---|---|---|---|\n'
      for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
        [[ "${ACC_MATCHED[$i]}" == "1" ]] && continue
        measured_invariant "${ACC_REPO[$i]}" && continue
        printf '| `%s` | #%s | %s | %s |\n' "${ACC_REPO[$i]}" "${ACC_NUM[$i]}" \
          "$(md_escape_pipes "${ACC_REASON[$i]}")" "${ACC_DATE[$i]}"
      done
      printf '\n'
    fi
  fi

  if [[ $pending -gt 0 ]]; then
    printf '### Pending the fan-out sweep — %s row(s), not drift\n\n' "$pending"
    printf '`unswept:` (a repo still carrying a standalone workflow instead of the caller stub) and\n'
    printf '`no-job` in Reviewer (the same repo, whose standalone gate therefore makes no review\n'
    printf 'request) are what every repo reads until the sweep runs. They are listed so they stay\n'
    printf 'visible, and they do **not** open this issue. The sweep flips `SOP_SWEEP_COMPLETE` to `true`\n'
    printf 'in `.github/workflows/sop-audit.yml`, and from that run on they are drift.\n\n'
    printf '<details><summary>%s pending row(s)</summary>\n\n' "$pending"
    printf '| Repo | Column | Value |\n|---|---|---|\n'
    for ((i = 0; i < pending; i++)); do
      printf '| `%s` | %s | `%s` |\n' "${PEND_REPO[$i]}" "$(md_escape_pipes "${PEND_COL[$i]}")" \
        "$(md_escape_pipes "${PEND_VAL[$i]}")"
    done
    printf '\n</details>\n\n'
  fi

  if [[ $info -gt 0 ]]; then
    printf '### Informational — %s row(s), never opens this issue\n\n' "$info"
    printf 'Facts, not work. Nothing here can open or hold this issue, and no switch turns any of it\n'
    printf 'into drift.\n\n'
    # `printf '- …'` would be read as an option, so every line that starts with a bullet goes
    # through `%s\n`.
    printf '%s\n' '- `shadowing:` — the repo carries its own issue/PR templates instead of inheriting the'
    printf '%s\n' '  org defaults. **Templates stay per-repo where they exist:** the Admin ruled on'
    printf '%s\n' '  2026-09-03 that there is *"no separate fan-out to remove the 34 repos'"'"' shadowing'
    printf '%s\n' '  issue/PR templates"*, so this is a reported fact about the fleet, not a queue of'
    printf '%s\n' '  pending work.'
    printf '%s\n' '- `nodeliv:` — merged pull requests that delivered no issue: an unnumbered head branch'
    printf '%s\n' '  and no `Delivers: #N` line (`Refs #N` is a citation and delivers nothing). Nothing can fix that'
    printf '%s\n' '  after the merge, so it is reported and never escalated'
    printf '%s\n\n' '  (docs/sop/03-issues-and-labels.md).'
    printf '<details><summary>%s informational row(s)</summary>\n\n' "$info"
    printf '| Repo | Column | Value |\n|---|---|---|\n'
    for ((i = 0; i < info; i++)); do
      printf '| `%s` | %s | `%s` |\n' "${INFO_REPO[$i]}" "$(md_escape_pipes "${INFO_COL[$i]}")" \
        "$(md_escape_pipes "${INFO_VAL[$i]}")"
    done
    printf '\n</details>\n\n'
  fi

  if [[ "${OMIT_FULL_TABLE:-false}" == "true" ]]; then
    printf '### The full audit table\n\nOmitted — with this many findings the body would exceed the %s-character limit GitHub puts on an\n' "$BODY_LIMIT"
    printf 'issue. The complete table is `audit.md` in the run artifact.\n\n---\n\n'
  else
    printf '### The full audit table\n\n<details><summary>%s repositories, every column</summary>\n\n' "$TOTAL_ROWS"
    local l
    for l in "${TABLE_LINES[@]}"; do printf '%s\n' "$l"; done
    printf '\n</details>\n\n---\n\n'
  fi
  if [[ -n "$RUN_URL" ]]; then
    printf 'Produced by [this workflow run](%s).\n' "$RUN_URL"
  fi
  printf 'Re-run on demand: `gh workflow run sop-audit.yml -R %s/wp-github-sop`. Locally:\n' "$OWNER"
  printf '`scripts/sop-audit.sh --owner %s --out audit.md && scripts/sop-drift.sh --audit audit.md --out body.md`.\n' "$OWNER"
  printf 'What counts as drift, and why these four tiers: `docs/sop/09-roles-and-permissions.md`,\n'
  printf '"The weekly fleet audit".\n'
}

# --- self-test ---------------------------------------------------------------------------------

self_test() {
  local tmp rc pass=0 fail=0
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' RETURN

  # The fixture header mirrors the real table `sop-audit.sh` renders, `Reviewer` included — a
  # fixture that is a column short cannot test the column (#128).
  local header='| Repo | Default branch | Rulesets | Labels | `CODEOWNERS` | Templates | `CLAUDE.md` | `AGENTS.md` | `.gitignore` | AI-review | Review gate | Workflows | Reviewer | Invariant |'
  local sep='|---|---|---|---|---|---|---|---|---|---|---|---|---|---|'

  emit() { printf '# SOP audit\n\nblurb\n\n%s\n%s\n%s\n\nLegend — words.\n' "$header" "$sep" "$1" > "$2"; }

  # EVERY case runs against a fixture accepted list, empty unless the case writes one. Without
  # this the cases below would read the real `scripts/sop-invariant-accepted.txt`, and a rule
  # proved against a file somebody edits for unrelated reasons is not proved (#137).
  local ACC_FIXTURE="$tmp/accepted.txt"
  : > "$ACC_FIXTURE"

  check() {
    local name="$1" want_rc="$2" got_rc="$3" want_grep="${4:-}" body="${5:-}"
    if [[ "$got_rc" != "$want_rc" ]]; then
      printf 'FAIL %s: expected exit %s, got %s\n' "$name" "$want_rc" "$got_rc"; fail=$((fail + 1)); return
    fi
    if [[ -n "$want_grep" ]] && ! grep -qF "$want_grep" "$body"; then
      printf 'FAIL %s: body does not contain "%s"\n' "$name" "$want_grep"; fail=$((fail + 1)); return
    fi
    printf 'ok   %s\n' "$name"; pass=$((pass + 1))
  }

  # An assertion about what is NOT in the body. "It exited 10" cannot tell a row that opened the
  # issue from a row that merely rode along in it, and every rule below is about exactly that
  # difference.
  check_absent() {
    local name="$1" unwanted="$2" body="$3"
    if grep -qF "$unwanted" "$body"; then
      printf 'FAIL %s: body still contains "%s"\n' "$name" "$unwanted"; fail=$((fail + 1)); return
    fi
    printf 'ok   %s\n' "$name"; pass=$((pass + 1))
  }

  run_case() {
    local row="$1"; shift
    emit "$row" "$tmp/audit.md"
    rc=0
    "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" \
      --accepted "$ACC_FIXTURE" "$@" || rc=$?
    printf '%s' "$rc"
  }

  # 1. A clean fleet is silent.
  rc="$(run_case '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |')"
  check 'clean fleet exits 0' 0 "$rc"

  # 2. One drifted column speaks, and names the repo and the column.
  rc="$(run_case '| `o/bad` | `develop` | Y | missing: fixed-on-develop | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |')"
  check 'a missing label is drift' 10 "$rc" '| `o/bad` | labels | `missing: fixed-on-develop` |' "$tmp/body.md"

  # 3. shadowing/unswept/no-job/nodeliv alone stay quiet before the sweep...
  rc="$(run_case '| `o/pend` | `main` | Y | Y | Y | shadowing: ISSUE_TEMPLATE/ | Y | Y | Y | Y | Y | unswept: ai-review-gate.yml | no-job | nodeliv:3 (PR #3 #2 #1) |')"
  check 'shadowing + unswept + no-job + nodeliv alone are silent' 0 "$rc"
  check 'unswept and no-job are the two pending rows' 0 "$rc" 'pending=2' "$tmp/status.env"
  check 'shadowing and nodeliv are counted as informational, not dropped' 0 "$rc" 'informational=2' "$tmp/status.env"

  # 4. ...and the SWEEP rows speak once the sweep has landed — but `shadowing:` is not one of
  #    them any more (#128): findings=2 is `unswept:` and `no-job`, and templates is not in it.
  rc="$(run_case '| `o/pend` | `main` | Y | Y | Y | shadowing: ISSUE_TEMPLATE/ | Y | Y | Y | Y | Y | unswept: ai-review-gate.yml | no-job | nodeliv:3 (PR #3 #2 #1) |' --sweep-complete true)"
  check 'the sweep switch turns unswept into drift' 10 "$rc" '| `o/pend` | workflows | `unswept: ai-review-gate.yml` |' "$tmp/body.md"
  check 'the sweep switch turns reviewer no-job into drift' 10 "$rc" '| `o/pend` | reviewer | `no-job` |' "$tmp/body.md"
  check 'the sweep switch leaves shadowing out of the findings' 10 "$rc" 'findings=2' "$tmp/status.env"

  # 5. An invariant gap is drift; the nodeliv beside it is not the reason.
  rc="$(run_case '| `o/gap` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | Y | gap: #30 · nodeliv:2 (PR #38 #37) |')"
  check 'an invariant gap is drift' 10 "$rc" '| `o/gap` | invariant | `gap: #30 · nodeliv:2 (PR #38 #37)` |' "$tmp/body.md"

  # 5b. The pre-#197 token `norefs:` is no longer a known part, so a table from an older audit is
  #     reported, never silently read as informational under a name this script no longer speaks.
  rc="$(run_case '| `o/old` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | Y | norefs:2 (PR #38 #37) |')"
  check 'a pre-#197 norefs: token is drift, not informational' 10 "$rc" '| `o/old` | invariant | `norefs:2 (PR #38 #37)` |' "$tmp/body.md"

  # 6. An unreadable column is drift, never silence.
  rc="$(run_case '| `o/unk` | `main` | ? | Y | Y | inherited | Y | Y | Y | Y | Y | copy | Y | Y |')"
  check 'an unreadable rulesets column is drift' 10 "$rc" '| `o/unk` | rulesets | `?` |' "$tmp/body.md"

  # 7. `flagged` on CLAUDE.md is drift — present is not the same as filled in.
  rc="$(run_case '| `o/flag` | `main` | Y | Y | Y | inherited | flagged | Y | Y | Y | Y | copy | Y | Y |')"
  check 'a flagged CLAUDE.md is drift' 10 "$rc" '| `o/flag` | claude.md | `flagged` |' "$tmp/body.md"

  # 8. A column this script has never seen is judged strictly and named. (`Reviewer` used to be
  #    the example here and is now a KNOWN column, which is case 18.)
  local header_bak="$header" sep_bak="$sep"
  header='| Repo | Default branch | Rulesets | Widgets | Invariant |'
  sep='|---|---|---|---|---|'
  rc="$(run_case '| `o/new` | `main` | Y | N | Y |')"
  check 'an unknown column is strict' 10 "$rc" '| `o/new` | widgets | `N` |' "$tmp/body.md"
  grep -qF 'does not know the column' "$tmp/body.md" \
    && { printf 'ok   an unknown column is named in the body\n'; pass=$((pass + 1)); } \
    || { printf 'FAIL an unknown column is named in the body\n'; fail=$((fail + 1)); }
  rc="$(run_case '| `o/new` | `main` | Y | Y | Y |')"
  check 'an unknown column reading Y is clean' 0 "$rc"
  header="$header_bak"; sep="$sep_bak"

  # 9. `--force-drift` speaks even on a clean table (the credential-preflight path).
  rc="$(run_case '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |' --force-drift)"
  check 'force-drift opens the issue on a clean table' 10 "$rc"

  # 10. A body that would not fit in an issue drops the full table rather than 422-ing.
  emit '| `o/bad` | `develop` | Y | N | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |' "$tmp/audit.md"
  rc=0
  BODY_LIMIT=200 "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" \
    --accepted "$ACC_FIXTURE" || rc=$?
  check 'an oversized body drops the full table' 10 "$rc" 'Omitted — with this many findings' "$tmp/body.md"

  # 11. An audit file with no table at all is drift, not silence.
  printf 'the audit died before it printed anything\n' > "$tmp/audit.md"
  rc=0
  "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" \
    --accepted "$ACC_FIXTURE" || rc=$?
  check 'a table-less audit is drift' 10 "$rc" 'could not be read' "$tmp/body.md"

  # 12. The status file is machine-readable and agrees with the exit code.
  emit '| `o/bad` | `develop` | Y | N | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |' "$tmp/audit.md"
  rc=0
  "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" \
    --accepted "$ACC_FIXTURE" || rc=$?
  check 'status file says drift=true' 10 "$rc" 'drift=true' "$tmp/status.env"

  # --- #128: the Admin's ruling on `shadowing:`, and the `reviewer` column ---------------------

  # 13. `shadowing:` on its own is INFORMATIONAL: silent, counted, and listed by repo and column.
  rc="$(run_case '| `o/shadow` | `main` | Y | Y | Y | shadowing: ISSUE_TEMPLATE/ PULL_REQUEST_TEMPLATE.md | Y | Y | Y | Y | Y | stub | Y | Y |')"
  check 'shadowing alone is silent' 0 "$rc" 'findings=0' "$tmp/status.env"
  check 'shadowing is listed as informational' 0 "$rc" '| `o/shadow` | templates | `shadowing: ISSUE_TEMPLATE/ PULL_REQUEST_TEMPLATE.md` |' "$tmp/body.md"

  # 14. And it stays informational AFTER the sweep switch — the ruling, in one assertion. Under
  #     the old rule this row opened the issue, and 34 like it opened it on the same day.
  rc="$(run_case '| `o/shadow` | `main` | Y | Y | Y | shadowing: ISSUE_TEMPLATE/ PULL_REQUEST_TEMPLATE.md | Y | Y | Y | Y | Y | stub | Y | Y |' --sweep-complete true)"
  check 'shadowing is still not drift after the sweep switch' 0 "$rc" 'drift_repos=0' "$tmp/status.env"

  # 15. `reviewer: no-job` is PENDING before the switch — the 35 rows that held the issue open.
  rc="$(run_case '| `o/rev` | `main` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | no-job | Y |')"
  check 'reviewer no-job is pending, not drift, before the sweep' 0 "$rc" 'pending=1' "$tmp/status.env"

  # 16. ...and DRIFT after it, on the same switch as `unswept:`.
  rc="$(run_case '| `o/rev` | `main` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | no-job | Y |' --sweep-complete true)"
  check 'reviewer no-job is drift after the sweep' 10 "$rc" '| `o/rev` | reviewer | `no-job` |' "$tmp/body.md"

  # 17. `?` in reviewer is drift on both sides of the switch — never pending, never informational.
  rc="$(run_case '| `o/rev` | `main` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | ? | Y |')"
  check 'reviewer ? is drift before the sweep' 10 "$rc" '| `o/rev` | reviewer | `?` |' "$tmp/body.md"
  rc="$(run_case '| `o/rev` | `main` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | ? | Y |' --sweep-complete true)"
  check 'reviewer ? is drift after the sweep too' 10 "$rc" '| `o/rev` | reviewer | `?` |' "$tmp/body.md"

  # 18. `reviewer` is a KNOWN column now: `Y` is clean and the strict-unknown warning is gone.
  rc="$(run_case '| `o/rev` | `main` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |')"
  check 'reviewer Y is clean' 0 "$rc"
  check_absent 'reviewer is no longer judged as an unknown column' 'does not know the column' "$tmp/body.md"

  # 19. A swept repo that still cannot reach the reviewer is drift immediately — `access:` and
  #     `pending-tag:` are NOT on the sweep switch.
  rc="$(run_case '| `o/rev` | `main` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | access: read | Y |')"
  check 'reviewer access: read is drift before the sweep' 10 "$rc" '| `o/rev` | reviewer | `access: read` |' "$tmp/body.md"

  # --- #137: the accepted long-lived references ------------------------------------------------

  # 20. An ACCEPTED gap is not drift: silent, counted, and listed with the reason it was accepted.
  #     This is the whole ruling in one case — "accept and annotate", not suppress.
  printf '%s\n' 'o/gap #30 — PR #31 deferred it rather than fixing it — 2026-09-04' > "$ACC_FIXTURE"
  rc="$(run_case '| `o/gap` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | Y | gap: #30 |')"
  check 'an accepted gap does not open the issue' 0 "$rc" 'findings=0' "$tmp/status.env"
  check 'an accepted gap is counted' 0 "$rc" 'accepted=1' "$tmp/status.env"
  check 'an accepted gap is listed under its own heading' 0 "$rc" \
    'Known long-lived references (accepted, #137)' "$tmp/body.md"
  check 'an accepted gap carries its reason and date' 0 "$rc" \
    '| `o/gap` | #30 | PR #31 deferred it rather than fixing it | 2026-09-04 |' "$tmp/body.md"

  # 21. A gap that is NOT on the list is still drift — the 2026-08-31 failure stays caught.
  printf '%s\n' 'o/gap #30 — PR #31 deferred it rather than fixing it — 2026-09-04' > "$ACC_FIXTURE"
  rc="$(run_case '| `o/gap` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | Y | gap: #99 |')"
  check 'an unlisted gap is still drift' 10 "$rc" '| `o/gap` | invariant | `gap: #99` |' "$tmp/body.md"

  # 22. A MIXED cell: the accepted issues drop out of the drift row and the unlisted one still
  #     opens the issue. A cell-level rule would have accepted all three or none.
  {
    printf '%s\n' 'o/mix #190 — accepted risk that shipped, named in PR #273 — 2026-09-04'
    printf '%s\n' 'o/mix #263 — fixed in the artifact, not in the generator — 2026-09-04'
  } > "$ACC_FIXTURE"
  rc="$(run_case '| `o/mix` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | Y | gap: #190 #263 #299 · nodeliv:2 (PR #38 #37) |')"
  check 'a mixed cell drifts on the unlisted issue only' 10 "$rc" \
    '| `o/mix` | invariant | `gap: #299 · nodeliv:2 (PR #38 #37)` |' "$tmp/body.md"
  check 'both accepted issues in a mixed cell are counted' 10 "$rc" 'accepted=2' "$tmp/status.env"
  check_absent 'an accepted issue is never named in the drift row' \
    '| `o/mix` | invariant | `gap: #190' "$tmp/body.md"

  # 23. A STALE entry — one this run matched nothing for — is reported, and reports nothing else:
  #     it never opens the issue and never turns a clean fleet loud.
  printf '%s\n' 'o/clean #7 — the referencing PR has rolled out of the window — 2026-09-04' > "$ACC_FIXTURE"
  rc="$(run_case '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |')"
  check 'a stale entry does not open the issue' 0 "$rc" 'stale_accepted=1' "$tmp/status.env"
  check 'a stale entry is named in the body' 0 "$rc" 'stale allow-list entry' "$tmp/body.md"
  check 'a stale entry is not counted as accepted' 0 "$rc" 'accepted=0' "$tmp/status.env"

  # 24. An entry whose repository's Invariant cell reads `?` is NOT stale (PR141-001). The audit
  #     did not know; telling the reader to delete the entry would turn the reference it protects
  #     into drift on the next successful run.
  printf '%s\n' 'o/gap #30 — PR #31 deferred it rather than fixing it — 2026-09-04' > "$ACC_FIXTURE"
  rc="$(run_case '| `o/gap` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | Y | ? |')"
  check 'an unreadable Invariant cell does not make an entry stale' 10 "$rc" 'stale_accepted=0' "$tmp/status.env"
  check 'an unchecked entry is counted separately' 10 "$rc" 'unmeasured_accepted=1' "$tmp/status.env"
  check 'an unchecked entry says so in the body' 10 "$rc" 'were not checked this run — NOT stale' "$tmp/body.md"
  check_absent 'an unchecked entry is never called stale' 'stale allow-list entry' "$tmp/body.md"

  # 25. Same for an entry whose repository is not in the table at all — a filtered or partial
  #     audit must not condemn the entries it never looked at.
  printf '%s\n' 'o/absent #30 — PR #31 deferred it rather than fixing it — 2026-09-04' > "$ACC_FIXTURE"
  rc="$(run_case '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |')"
  check 'an entry for a repo the table never carried is not stale' 0 "$rc" 'stale_accepted=0' "$tmp/status.env"
  check 'that entry is counted as unchecked' 0 "$rc" 'unmeasured_accepted=1' "$tmp/status.env"

  # 26. A genuinely stale entry — measured repository, nothing matched — is NAMED on stderr, not
  #     merely counted (PR141-002). On a clean fleet the body is never published and the workflow
  #     uploads nothing, so stderr is the only place the identity can be read.
  printf '%s\n' 'o/clean #30 — PR #31 deferred it rather than fixing it — 2026-09-04' > "$ACC_FIXTURE"
  emit '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |' "$tmp/audit.md"
  rc=0
  "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" \
    --accepted "$ACC_FIXTURE" 2> "$tmp/err.txt" || rc=$?
  check 'a stale entry on a clean fleet still exits 0' 0 "$rc" 'stale_accepted=1' "$tmp/status.env"
  check 'the stale entry is NAMED on stderr, not only counted' 0 "$rc" 'stale o/clean #30' "$tmp/err.txt"

  # 27. A malformed line is a HARD ERROR. A silently skipped entry would look exactly like a
  #     working list while accepting nothing, and the row it should have accepted would be drift
  #     for a reason nobody could see.
  printf '%s\n' 'o/clean 7 no em dashes here' > "$ACC_FIXTURE"
  emit '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y | Y |' "$tmp/audit.md"
  rc=0
  "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --accepted "$ACC_FIXTURE" 2>/dev/null || rc=$?
  check 'a malformed accepted-list line is a usage error' 2 "$rc"
  : > "$ACC_FIXTURE"

  printf '\n%s passed, %s failed\n' "$pass" "$fail"
  [[ $fail -eq 0 ]]
}

if [[ "${SELF_TEST:-false}" == "true" ]]; then
  self_test
  exit $?
fi

# --- main --------------------------------------------------------------------------------------

[[ -n "$AUDIT" ]] || die "--audit is required (or --self-test / --print-marker)"
[[ -n "$OUT" ]] || die "--out is required"

# Before anything is judged: a malformed entry is a usage error, not a silently dropped line.
load_accepted "$ACCEPTED_FILE"

TOTAL_ROWS=0
UNKNOWN_COLS=()
TABLE_PARSED=1
if [[ ! -s "$AUDIT" ]] || ! run_report "$AUDIT"; then
  TABLE_PARSED=0
fi

if [[ $TABLE_PARSED -eq 0 ]]; then
  # No table. Something went wrong upstream — an unauthenticated `gh`, a rate limit, a script
  # that died mid-sweep. Whatever it was, the honest report is that the fleet's state is UNKNOWN.
  {
    printf '%s\n\n' "$MARKER_DRIFT"
    printf '**SOP fleet drift — the audit itself did not complete.**\n\n'
    printf 'The audit table could not be read from `%s`, so nothing is known about the fleet this run.\n' "$AUDIT"
    printf 'That is reported as drift on purpose: an audit that cannot run must never be indistinguishable\n'
    printf 'from an audit that came back clean.\n\n'
    if [[ -n "$NOTES" && -s "$NOTES" ]]; then cat "$NOTES"; printf '\n'; fi
    if [[ -n "$RUN_URL" ]]; then printf 'Run log and artifact: %s\n' "$RUN_URL"; fi
  } > "$OUT"
  if [[ -n "$STATUS_OUT" ]]; then
    {
      printf 'drift=true\n'
      printf 'findings=0\n'
      printf 'drift_repos=0\n'
      printf 'pending=0\n'
      printf 'informational=0\n'
      printf 'accepted=0\n'
      printf 'stale_accepted=0\n'
      printf 'unmeasured_accepted=0\n'
      printf 'total=0\n'
      printf 'audit_readable=false\n'
      printf 'title=SOP fleet drift — the audit did not complete\n'
    } > "$STATUS_OUT"
  fi
  exit 10
fi

# GitHub refuses an issue body over 65536 characters, and it refuses it with a 422 that would
# make a drifted fleet silent — the one failure mode this whole design exists to prevent. A fleet
# drifting in every column would clear that limit, so the body is measured and the full table (the
# one section that is pure duplication of the run artifact) is dropped if it does not fit.
# Overridable only so `--self-test` can prove the fallback without building a 60 KB fixture.
BODY_LIMIT="${BODY_LIMIT:-60000}"
render_body > "$OUT"
if [[ "$(wc -c < "$OUT")" -gt "$BODY_LIMIT" ]]; then
  OMIT_FULL_TABLE=true render_body > "$OUT"
fi

accepted_counts
i=0
FINDINGS=${#FIND_REPO[@]}
DRIFTED=${#DRIFT_REPOS[@]}
PENDING=${#PEND_REPO[@]}
INFORMATIONAL=${#INFO_REPO[@]}

DRIFT="false"
if [[ $FINDINGS -gt 0 || "$FORCE_DRIFT" == "true" ]]; then DRIFT="true"; fi

TITLE="SOP fleet drift — $DRIFTED repo(s), $FINDINGS finding(s)"
if [[ $FINDINGS -eq 0 && "$FORCE_DRIFT" == "true" ]]; then
  TITLE="SOP fleet drift — the audit could not be trusted this run"
fi

if [[ -n "$STATUS_OUT" ]]; then
  {
    printf 'drift=%s\n' "$DRIFT"
    printf 'findings=%s\n' "$FINDINGS"
    printf 'drift_repos=%s\n' "$DRIFTED"
    printf 'pending=%s\n' "$PENDING"
    printf 'informational=%s\n' "$INFORMATIONAL"
    printf 'accepted=%s\n' "$ACC_HIT"
    printf 'stale_accepted=%s\n' "$ACC_STALE"
    printf 'unmeasured_accepted=%s\n' "$ACC_UNMEASURED"
    printf 'total=%s\n' "$TOTAL_ROWS"
    printf 'audit_readable=true\n'
    printf 'title=%s\n' "$TITLE"
  } > "$STATUS_OUT"
fi

# Said on BOTH paths, and to stderr rather than only into the issue body: on a clean fleet the
# body is never published and the workflow uploads no artifact, so an entry that only ever appears
# in that unpublished file is a measurement nobody can read (PR141-002).
#
# EACH ENTRY IS NAMED, not just counted. "1 entry matched nothing" plus a twelve-line file is not
# a report — the reader still has to re-derive which one, from evidence the clean run threw away.
if [[ $ACC_STALE -gt 0 ]]; then
  echo "note: $ACC_STALE accepted-list entry(ies) matched nothing this run (stale — delete them from $ACCEPTED_FILE):" >&2
  for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
    [[ "${ACC_MATCHED[$i]}" == "1" ]] && continue
    measured_invariant "${ACC_REPO[$i]}" || continue
    echo "note:   stale ${ACC_REPO[$i]} #${ACC_NUM[$i]} — ${ACC_REASON[$i]} — ${ACC_DATE[$i]}" >&2
  done
fi
if [[ $ACC_UNMEASURED -gt 0 ]]; then
  echo "note: $ACC_UNMEASURED accepted-list entry(ies) could not be checked this run (absent row or Invariant '?') — NOT stale, re-run the audit:" >&2
  for ((i = 0; i < ${#ACC_REPO[@]}; i++)); do
    [[ "${ACC_MATCHED[$i]}" == "1" ]] && continue
    measured_invariant "${ACC_REPO[$i]}" && continue
    echo "note:   unchecked ${ACC_REPO[$i]} #${ACC_NUM[$i]}" >&2
  done
fi

if [[ "$DRIFT" == "true" ]]; then
  echo "drift: $FINDINGS finding(s) across $DRIFTED of $TOTAL_ROWS repositories" >&2
  exit 10
fi

echo "clean: $TOTAL_ROWS repositories, $PENDING pending, $INFORMATIONAL informational, $ACC_HIT accepted" >&2
exit 0
