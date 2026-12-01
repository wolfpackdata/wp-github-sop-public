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
#                        [--run-url URL] [--owner wolfpackdata]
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
#                                   PENDING the 6.5 sweep · everything else, including
#                                   `source: missing …` and `?`, is DRIFT.
#
#   Workflows                       `stub`, `copy` and `source` are clean · `unswept: …` is
#                                   PENDING the 6.5 sweep · everything else — `drift:`,
#                                   `mismatch:`, `partial:`, `missing:`, `mixed:`, `none`, `?` —
#                                   is DRIFT.
#
#   Invariant                       `Y` is clean · `gap: #N` is DRIFT — a live violation of
#                                   topic 03's invariant, fixable with one `gh issue edit
#                                   --add-label` · `norefs: <n>` is INFORMATIONAL: it counts
#                                   merged pull requests that carried no `Refs` line, which
#                                   nothing can fix after the fact, and letting it open the issue
#                                   would put a permanent 30-row block in front of the reader and
#                                   train them to ignore all of it.
#
#   Default branch                  informational — it is context for the other columns, not a
#                                   verdict, and `main` is legitimate on a Lightweight repo.
#
#   ANY OTHER COLUMN                strict: `Y` is clean and anything else is DRIFT, plus a
#                                   loud note naming the column. `sop-audit.sh` grows columns
#                                   (a `reviewer` column is next), and the safe default for a
#                                   column this script has never heard of is to report it rather
#                                   than to swallow it. Teaching it a new column is one line in
#                                   `classify_cell`.
#
# THE PENDING SWITCH. `shadowing:` and `unswept:` are what every repo reads until the 6.5 fan-out
# sweep removes the local template copies and installs the caller stubs. They are scheduled work,
# not drift, so they are listed under their own heading and do not open the issue. The sweep's own
# pull request flips `SOP_SWEEP_COMPLETE` to `'true'` in `.github/workflows/sop-audit.yml` — one
# variable, in the same change that makes those values wrong — and from that run on they are drift
# like everything else.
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

# classify_cell <column key> <value> -> clean | drift | pending | info
#
# The whole rulebook, in one function, because a rulebook spread over three functions is a
# rulebook nobody can read in one sitting.
classify_cell() {
  local key="$1" value="$2" part
  case "$key" in
    repo|'default branch')
      printf 'info'; return 0 ;;
    templates)
      case "$value" in
        inherited|source)  printf 'clean' ;;
        shadowing:*)       [[ "$SWEEP_COMPLETE" == "true" ]] && printf 'drift' || printf 'pending' ;;
        *)                 printf 'drift' ;;
      esac
      return 0 ;;
    workflows)
      case "$value" in
        stub|copy|source)  printf 'clean' ;;
        unswept:*)         [[ "$SWEEP_COMPLETE" == "true" ]] && printf 'drift' || printf 'pending' ;;
        *)                 printf 'drift' ;;
      esac
      return 0 ;;
    invariant)
      # A compound cell: `gap: #30 · norefs:2 (PR #38 #37)`. The parts are judged separately and
      # the worst one wins, so a row whose only invariant content is `norefs:` stays quiet while
      # the same row with a `gap:` speaks.
      local verdict="clean"
      # `|| [[ -n "$part" ]]`: the last part carries no trailing newline (sed on some platforms
      # preserves its absence), and without this the final `norefs:` of a compound cell is read
      # and then discarded by read's EOF status — which is exactly the part that decides whether
      # the row is informational or clean.
      while IFS= read -r part || [[ -n "$part" ]]; do
        part="$(trim "$part")"
        [[ -n "$part" ]] || continue
        case "$part" in
          Y)        ;;
          norefs:*) [[ "$verdict" == "clean" ]] && verdict="info" ;;
          gap:*)    verdict="drift" ;;
          *)        verdict="drift" ;;
        esac
      done < <(printf '%s' "$value" | sed 's/ · /\n/g')
      printf '%s' "$verdict"
      return 0 ;;
    *)
      # Strict by default — including for a column added to sop-audit.sh after this script was
      # written. See the header: reporting an unknown column is recoverable, swallowing it is not.
      [[ "$value" == "Y" ]] && printf 'clean' || printf 'drift'
      return 0 ;;
  esac
}

KNOWN_COLUMNS="repo|default branch|rulesets|labels|codeowners|templates|claude.md|agents.md|.gitignore|ai-review|review gate|workflows|invariant"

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
      verdict="$(classify_cell "$key" "$value")"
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

  if [[ $pending -gt 0 ]]; then
    printf '### Pending the fan-out sweep — %s row(s), not drift\n\n' "$pending"
    printf '`shadowing:` (a repo still carrying local issue/PR templates) and `unswept:` (a repo still\n'
    printf 'carrying a standalone workflow instead of the caller stub) are what every repo reads until\n'
    printf 'the sweep runs. They are listed so they stay visible, and they do **not** open this issue.\n'
    printf 'The sweep flips `SOP_SWEEP_COMPLETE` to `true` in `.github/workflows/sop-audit.yml`, and from\n'
    printf 'that run on they are drift.\n\n'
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
    printf '`norefs:` counts merged pull requests that carried no `Refs #N` line. Nothing can fix that\n'
    printf 'after the merge, so it is reported and never escalated (docs/sop/03-issues-and-labels.md).\n\n'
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
  printf 'What counts as drift, and why these three tiers: `docs/sop/09-roles-and-permissions.md`,\n'
  printf '"The weekly fleet audit".\n'
}

# --- self-test ---------------------------------------------------------------------------------

self_test() {
  local tmp rc pass=0 fail=0
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' RETURN

  local header='| Repo | Default branch | Rulesets | Labels | `CODEOWNERS` | Templates | `CLAUDE.md` | `AGENTS.md` | `.gitignore` | AI-review | Review gate | Workflows | Invariant |'
  local sep='|---|---|---|---|---|---|---|---|---|---|---|---|---|'

  emit() { printf '# SOP audit\n\nblurb\n\n%s\n%s\n%s\n\nLegend — words.\n' "$header" "$sep" "$1" > "$2"; }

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

  run_case() {
    local row="$1"; shift
    emit "$row" "$tmp/audit.md"
    rc=0
    "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" "$@" || rc=$?
    printf '%s' "$rc"
  }

  # 1. A clean fleet is silent.
  rc="$(run_case '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y |')"
  check 'clean fleet exits 0' 0 "$rc"

  # 2. One drifted column speaks, and names the repo and the column.
  rc="$(run_case '| `o/bad` | `develop` | Y | missing: fixed-on-develop | Y | inherited | Y | Y | Y | Y | Y | stub | Y |')"
  check 'a missing label is drift' 10 "$rc" '| `o/bad` | labels | `missing: fixed-on-develop` |' "$tmp/body.md"

  # 3. shadowing/unswept/norefs alone stay quiet before the sweep...
  rc="$(run_case '| `o/pend` | `main` | Y | Y | Y | shadowing: ISSUE_TEMPLATE/ | Y | Y | Y | Y | Y | unswept: ai-review-gate.yml | norefs:3 (PR #3 #2 #1) |')"
  check 'shadowing + unswept + norefs alone are silent' 0 "$rc"
  grep -qF 'informational=1' "$tmp/status.env" \
    && { printf 'ok   norefs is counted as informational, not dropped\n'; pass=$((pass + 1)); } \
    || { printf 'FAIL norefs is counted as informational, not dropped\n'; fail=$((fail + 1)); }

  # 4. ...and speak once the sweep has landed.
  rc="$(run_case '| `o/pend` | `main` | Y | Y | Y | shadowing: ISSUE_TEMPLATE/ | Y | Y | Y | Y | Y | unswept: ai-review-gate.yml | norefs:3 (PR #3 #2 #1) |' --sweep-complete true)"
  check 'the sweep switch turns shadowing into drift' 10 "$rc" '| `o/pend` | templates | `shadowing: ISSUE_TEMPLATE/` |' "$tmp/body.md"

  # 5. An invariant gap is drift; the norefs beside it is not the reason.
  rc="$(run_case '| `o/gap` | `develop` | Y | Y | Y | source | Y | Y | Y | Y | Y | source | gap: #30 · norefs:2 (PR #38 #37) |')"
  check 'an invariant gap is drift' 10 "$rc" '| `o/gap` | invariant | `gap: #30 · norefs:2 (PR #38 #37)` |' "$tmp/body.md"

  # 6. An unreadable column is drift, never silence.
  rc="$(run_case '| `o/unk` | `main` | ? | Y | Y | inherited | Y | Y | Y | Y | Y | copy | Y |')"
  check 'an unreadable rulesets column is drift' 10 "$rc" '| `o/unk` | rulesets | `?` |' "$tmp/body.md"

  # 7. `flagged` on CLAUDE.md is drift — present is not the same as filled in.
  rc="$(run_case '| `o/flag` | `main` | Y | Y | Y | inherited | flagged | Y | Y | Y | Y | copy | Y |')"
  check 'a flagged CLAUDE.md is drift' 10 "$rc" '| `o/flag` | claude.md | `flagged` |' "$tmp/body.md"

  # 8. A column this script has never seen is judged strictly and named.
  local header_bak="$header" sep_bak="$sep"
  header='| Repo | Default branch | Rulesets | Reviewer | Invariant |'
  sep='|---|---|---|---|---|'
  rc="$(run_case '| `o/new` | `main` | Y | N | Y |')"
  check 'an unknown column is strict' 10 "$rc" '| `o/new` | reviewer | `N` |' "$tmp/body.md"
  grep -qF 'does not know the column' "$tmp/body.md" \
    && { printf 'ok   an unknown column is named in the body\n'; pass=$((pass + 1)); } \
    || { printf 'FAIL an unknown column is named in the body\n'; fail=$((fail + 1)); }
  rc="$(run_case '| `o/new` | `main` | Y | Y | Y |')"
  check 'an unknown column reading Y is clean' 0 "$rc"
  header="$header_bak"; sep="$sep_bak"

  # 9. `--force-drift` speaks even on a clean table (the credential-preflight path).
  rc="$(run_case '| `o/clean` | `develop` | Y | Y | Y | inherited | Y | Y | Y | Y | Y | stub | Y |' --force-drift)"
  check 'force-drift opens the issue on a clean table' 10 "$rc"

  # 10. A body that would not fit in an issue drops the full table rather than 422-ing.
  emit '| `o/bad` | `develop` | Y | N | Y | inherited | Y | Y | Y | Y | Y | stub | Y |' "$tmp/audit.md"
  rc=0
  BODY_LIMIT=200 "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" || rc=$?
  check 'an oversized body drops the full table' 10 "$rc" 'Omitted — with this many findings' "$tmp/body.md"

  # 11. An audit file with no table at all is drift, not silence.
  printf 'the audit died before it printed anything\n' > "$tmp/audit.md"
  rc=0
  "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" || rc=$?
  check 'a table-less audit is drift' 10 "$rc" 'could not be read' "$tmp/body.md"

  # 11. The status file is machine-readable and agrees with the exit code.
  emit '| `o/bad` | `develop` | Y | N | Y | inherited | Y | Y | Y | Y | Y | stub | Y |' "$tmp/audit.md"
  rc=0
  "$0" --audit "$tmp/audit.md" --out "$tmp/body.md" --status "$tmp/status.env" || rc=$?
  check 'status file says drift=true' 10 "$rc" 'drift=true' "$tmp/status.env"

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
    printf 'total=%s\n' "$TOTAL_ROWS"
    printf 'audit_readable=true\n'
    printf 'title=%s\n' "$TITLE"
  } > "$STATUS_OUT"
fi

if [[ "$DRIFT" == "true" ]]; then
  echo "drift: $FINDINGS finding(s) across $DRIFTED of $TOTAL_ROWS repositories" >&2
  exit 10
fi

echo "clean: $TOTAL_ROWS repositories, $PENDING pending, $INFORMATIONAL informational" >&2
exit 0
