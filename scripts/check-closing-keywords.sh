#!/usr/bin/env bash
#
# check-closing-keywords.sh — the closing-keyword scanner the AI-review gate runs (#144), usable
# locally and proven by a self-test.
#
# The gate (`.github/workflows/ai-review-gate.yml`, publish-gate-status) turns the required
# context `needs-ai-review must be clear` to `failure` when a pull request's title, body or (on a
# default-branch base) commit messages use a GitHub closing keyword against an issue. The scanner
# lives INSIDE the workflow, between the `# >>> closing-keyword-scan` and
# `# <<< closing-keyword-scan` markers, because the fleet's stubs and the public repos' standalone
# copies cannot reach a script in this repository. This script does not carry a second copy: it
# EXTRACTS that block from the workflow and runs it, so the self-test exercises the exact bytes
# the gate runs, and a scanner edited into a regression fails here, on the pull request
# (`.github/workflows/script-self-tests.yml`).
#
# Usage:
#   scripts/check-closing-keywords.sh --self-test   # run the fixtures; exit 0 when all pass
#   scripts/check-closing-keywords.sh < text        # print each hit as LINE:TEXT; exit 1 on a hit
#
# Exit: 0 no hit / self-test passed · 1 a hit / a fixture failed · 2 usage or a missing block.
#
# Read-only and offline: it reads this checkout and stdin, and writes nothing.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/ai-review-gate.yml"

load_scanner() {
  local block
  block="$(tr -d '\r' < "$WORKFLOW" \
    | sed -n '/# >>> closing-keyword-scan/,/# <<< closing-keyword-scan/p')"
  if [[ -z "$block" ]] || ! grep -q 'closing_keyword_hits()' <<<"$block"; then
    echo "error: no closing-keyword-scan block in $WORKFLOW" >&2
    exit 2
  fi
  eval "$block"
}

self_test() {
  local pass=0 fail=0
  # expect HIT|MISS TEXT — one fixture per call.
  expect() {
    local want="$1" text="$2" got
    if [[ -n "$(printf '%s\n' "$text" | closing_keyword_hits)" ]]; then got=HIT; else got=MISS; fi
    if [[ "$got" == "$want" ]]; then
      pass=$((pass + 1))
    else
      fail=$((fail + 1))
      echo "FAIL: want $want, got $got: $text"
    fi
  }

  # Every keyword GitHub honours, in every case, with each reference form.
  local kw
  for kw in close closes closed fix fixes fixed resolve resolves resolved; do
    expect HIT "$kw #12"
    # `tr`, not ${kw^^}: macOS ships bash 3.2.
    expect HIT "$(tr '[:lower:]' '[:upper:]' <<<"$kw") #12"
    expect HIT "$(tr '[:lower:]' '[:upper:]' <<<"${kw:0:1}")${kw:1} #12"
  done
  expect HIT 'Closes: #7'
  expect HIT 'closes:#7'
  expect HIT 'fixes   #7'
  expect HIT 'Fixes wolfpackdata/wp-github-sop-public#119'
  expect HIT 'resolves https://github.com/wolfpackdata/wp-github-sop-public/issues/119'
  # The #141 incident: ordinary prose, mid-sentence.
  expect HIT 'This rewords the section so we can close #119 once verified.'
  expect HIT '(fixes #3)'
  expect HIT '- Resolves #4'
  # Fail closed: no stripping, so a quoted or code-span keyword still counts.
  expect HIT 'Write `Closes #12` and GitHub closes it.'
  expect HIT '> fixed #9'

  # What the SOP asks for, and the words that only look like keywords.
  expect MISS 'Refs #119'
  expect MISS 'Delivers: #144, #145'
  expect MISS '#119'
  expect MISS 'Never use closing keywords (`Closes` / `Fixes` / `Resolves #N`).'
  expect MISS 'closes the gap described in #12'
  expect MISS 'prefix #12'
  expect MISS 'unfixed #12'
  expect MISS 'fixed-on-develop #12'
  expect MISS 'close-out #12'
  expect MISS 'Fixes the parser'
  expect MISS 'fix(gate): scan PR bodies (#144)'
  expect MISS 'closed PR #12'
  expect MISS ''

  # Hit lines carry their line number, which is what the gate's annotation names.
  local multi
  multi="$(printf 'Summary\n\nRefs #1\nthis will close #2\n' | closing_keyword_hits)"
  if [[ "$multi" == '4:this will close #2' ]]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    echo "FAIL: line-numbered hit, got: $multi"
  fi

  echo "closing-keyword self-test: $pass passed, $fail failed"
  [[ "$fail" -eq 0 ]]
}

case "${1:-}" in
  --self-test)
    load_scanner
    self_test
    ;;
  -h|--help)
    sed -n '/^# Usage:/,/^# Exit:/p' "$0" | sed 's/^#\{0,1\} \{0,1\}//'
    ;;
  '')
    load_scanner
    hits="$(tr -d '\r' | closing_keyword_hits)"
    if [[ -n "$hits" ]]; then
      printf '%s\n' "$hits"
      exit 1
    fi
    ;;
  *)
    echo "error: unknown argument: $1 (try --help)" >&2
    exit 2
    ;;
esac
