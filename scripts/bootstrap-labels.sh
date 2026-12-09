#!/usr/bin/env bash
#
# bootstrap-labels.sh — instantiate the Wolfpack GitHub SOP label set in a repo.
#
# Creates the five custom SOP labels (fixed-on-develop, critical, codex-review,
# needs-ai-review, sop-fanout) and ensures the three GitHub default classification labels (bug,
# enhancement, documentation) exist with their standard styling. Idempotent: uses
# `gh label create --force`, which creates a missing label or updates an existing one, so
# the script is safe to re-run.
#
# ⚠ `--force` is correct HERE and nowhere else. This script is the explicit bootstrap, so
# reconciling styling is its job. Adding one new SOP label across a fleet of existing repos is
# create-if-missing instead — a single `gh label create` per repo that lacks it — because a sweep
# with this script would silently re-style every label those repos already carry.
#
# Usage:
#   scripts/bootstrap-labels.sh                 # target the repo resolved from git
#   scripts/bootstrap-labels.sh owner/repo      # target an explicit repo
#   scripts/bootstrap-labels.sh -R owner/repo   # same, -R form
#
# Requires: gh (authenticated). See docs/sop/03-issues-and-labels.md and, for the
# AI-review labels, docs/sop/10-ai-review.md.
#
# Text of record: every color and description below copies the table in
# docs/sop/03-issues-and-labels.md, "Custom labels — create-if-missing summary". When this
# script and topic 03 differ, topic 03 wins: fix the script to match it, never the reverse
# (#191).
#
# Known open difference: needs-ai-review is deliberately NOT synced to topic 03's current text,
# whose apply and removal clauses name main-wolfpack. That description changes when the gate
# accepts the native Codex review (#209) and topic 10 moves to one path (#210); topic 03 and this
# script take the new text together, in that change.

set -euo pipefail

REPO="${1:-}"
[[ "$REPO" == "-R" ]] && REPO="${2:-}"

# Resolve the target repo from git rather than guessing (docs/sop/06-repo-resolution.md).
if [[ -z "$REPO" ]]; then
  REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
fi

echo "Bootstrapping SOP labels on: $REPO"

ensure_label() {
  local name="$1" color="$2" desc="$3"
  gh label create "$name" --color "$color" --description "$desc" --force -R "$REPO" >/dev/null
  echo "  ✓ $name (#$color)"
}

# --- Custom SOP labels ---------------------------------------------------------
# The trailing period is load-bearing: docs/sop/03-issues-and-labels.md is the text of record and
# .github/workflows/fixed-on-develop.yml creates the label with the same string. Without it, a
# repo bootstrapped here and one bootstrapped by the workflow differ by a character.
ensure_label "fixed-on-develop" "0e8a16" "Fix merged to develop; open pending verification against real data."
ensure_label "critical"         "b60205" "Blocks a core workflow or risks data loss; jumps the backlog."

# --- AI-review labels (docs/sop/10-ai-review.md) -------------------------------
ensure_label "codex-review"    "5319e7" "Filed by the AI Reviewer (Codex) from a review run — P0/P1 finding outside a PR's scope."
ensure_label "needs-ai-review" "fbca04" "PR requests the AI-review stage (topic 10) before merge"
# The fan-out marker: this PR inherits an already-merged review instead of requesting one, so it
# carries NEITHER needs-ai-review NOR a review request. Description text of record:
# docs/sop/03-issues-and-labels.md, "Custom labels — create-if-missing summary".
ensure_label "sop-fanout"      "bfdadc" "Byte-identical fan-out of a reviewed template; inherits the source PR's review (topic 10)."

# --- GitHub default classification labels (ensure they exist) ------------------
ensure_label "bug"           "d73a4a" "Something isn't working"
ensure_label "enhancement"   "a2eeef" "New feature or request"
ensure_label "documentation" "0075ca" "Improvements or additions to documentation"

echo "Done. SOP labels ensured on $REPO."
