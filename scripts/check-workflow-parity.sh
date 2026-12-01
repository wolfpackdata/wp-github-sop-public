#!/usr/bin/env bash
#
# check-workflow-parity.sh — prove the public-repo standalone copies have not drifted from the
# reusable workflows they are copies of (#105).
#
# THE PROBLEM THIS EXISTS FOR
# Since #105 there is ONE copy of each workflow's logic, in `.github/workflows/`, as a reusable
# `on: workflow_call` workflow. The 32 private repos reach it through an eleven-line caller stub
# pinned `@workflows-v1`. The three PUBLIC repos — `setmaster`, `wp-website` and
# `wolfpackdata/.github` — cannot reach it at all: a public repository cannot resolve a reusable
# workflow in a private one, whatever the source's Actions access level (measured 2026-09-03,
# `Invalid workflow file … workflow was not found`). So they carry a STANDALONE copy from
# `assets/workflows-local/`, and that copy is a second place the logic lives.
#
# A second place the logic lives is exactly the failure the reusable design was built to remove.
# It is tolerable only while it is provably the SAME logic — so this script proves it, and
# `scripts/retrofit-repo.sh` refuses to run when it fails.
#
# WHAT IT COMPARES, AND WHAT IT DELIBERATELY DOES NOT
# Each pair is split by a marker line that appears, verbatim, in both files:
#
#   # ======================== SHARED BODY BEGIN ========================
#
# ABOVE it the two files legitimately differ: their banner comments, their `name:`, and their
# `on:` block — one is `workflow_call`, the other carries the real trigger list. That difference
# IS the exception; it is the whole reason two files exist.
#
# BELOW it — `permissions:`, `jobs:`, every line of the step script — the two files must be
# byte-identical. Comparison is on NORMALIZED bytes, and "normalized" means line endings and only
# line endings (`tr -d` of the carriage return), the same standard docs/sop/10-ai-review.md holds
# a byte-identity proof to. Nothing else is forgiven: not whitespace, not a trailing newline, not
# "semantically the same YAML". The moment this script starts forgiving a difference a human
# made, it stops proving anything.
#
# A missing marker is a FAILURE, not a skip. A file that lost its marker is a file whose parity
# nobody is checking any more, which is the same hole one commit later.
#
# Usage:
#   scripts/check-workflow-parity.sh            # quiet on success, exit 0
#   scripts/check-workflow-parity.sh --verbose  # print the compared byte counts too
#
# Exit: 0 every pair matches · 1 at least one pair drifted, or a file/marker is missing.
#
# Read-only. It writes nothing outside its own temp directory and touches no repository but this
# checkout. See docs/sop/10-ai-review.md ("The public-repo exception") and
# scripts/retrofit-repo.sh.

set -euo pipefail

VERBOSE=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --verbose|-v) VERBOSE=true; shift ;;
    -h|--help) sed -n '/^# Usage:/,/^# Exit:/p' "$0" | sed 's/^#\{0,1\} \{0,1\}//'; exit 0 ;;
    *) echo "error: unknown argument: $1 (try --help)" >&2; exit 1 ;;
  esac
done

# cd + pwd rather than `readlink -f`: absent on macOS, fussy under Git Bash on Windows.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

MARKER='# ======================== SHARED BODY BEGIN ========================'

# The pairs. Left: the reusable workflow, the one copy of the logic. Right: the standalone copy
# the three public repos carry. Add a workflow to the fleet and it belongs in both places and in
# this list — a pair that is not listed here is a pair nobody is checking.
PAIRS=(
  ".github/workflows/ai-review-gate.yml|assets/workflows-local/ai-review-gate.yml"
  ".github/workflows/fixed-on-develop.yml|assets/workflows-local/fixed-on-develop.yml"
)

TMP="$(mktemp -d)"
cleanup() { [[ -n "${TMP:-}" && -d "$TMP" ]] && rm -rf "$TMP"; return 0; }
trap cleanup EXIT

# shared_body <file> <out> -> 0 when the marker was found and the body was written to <out>
shared_body() {
  local f="$1" out="$2" n
  n="$(grep -nxF "$MARKER" "$f" | head -n 1 | cut -d: -f1 || true)"
  [[ -n "$n" ]] || return 1
  tail -n "+$n" "$f" | tr -d '\r' > "$out"
}

FAILED=0
for pair in "${PAIRS[@]}"; do
  src="${pair%%|*}"
  copy="${pair##*|}"

  for f in "$src" "$copy"; do
    if [[ ! -f "$ROOT/$f" ]]; then
      echo "PARITY FAIL: $f is missing from this checkout" >&2
      FAILED=1
      continue 2
    fi
  done

  if ! shared_body "$ROOT/$src" "$TMP/a"; then
    echo "PARITY FAIL: $src carries no '$MARKER' line — the shared body has no boundary, so nothing can be compared" >&2
    FAILED=1
    continue
  fi
  if ! shared_body "$ROOT/$copy" "$TMP/b"; then
    echo "PARITY FAIL: $copy carries no '$MARKER' line — the shared body has no boundary, so nothing can be compared" >&2
    FAILED=1
    continue
  fi

  if cmp -s "$TMP/a" "$TMP/b"; then
    $VERBOSE && echo "PARITY OK:   $src == $copy ($(wc -c < "$TMP/a") bytes below the marker)"
  else
    echo "PARITY FAIL: $copy has drifted from $src below the shared-body marker." >&2
    echo "             The three public repos would run a different gate from the other 32." >&2
    echo "             First difference:" >&2
    diff -u "$TMP/a" "$TMP/b" | sed -n '1,20p' | sed 's/^/             /' >&2
    FAILED=1
  fi
done

if [[ $FAILED -ne 0 ]]; then
  echo "" >&2
  echo "Fix: make the two files identical from the marker down. The reusable file in" >&2
  echo "\`.github/workflows/\` is the one that carries the logic; the \`assets/workflows-local/\`" >&2
  echo "copy exists only because the public repos cannot call it (docs/sop/10-ai-review.md)." >&2
  exit 1
fi

$VERBOSE && echo "All ${#PAIRS[@]} workflow pairs are byte-identical below the shared-body marker."
exit 0
