#!/usr/bin/env bash
#
# bootstrap-org-rulesets.sh — apply the two SOP branch rulesets, `sop-main` and `sop-develop`.
#
# This script is the *executable copy* of the ruleset JSON that lives once in
# docs/sop/09-roles-and-permissions.md ("The two rulesets"). That topic is the source of
# truth; if the two ever disagree, the topic wins and this script is the bug.
#
#   sop-main     PR required · 1 approving review · from a Code Owner · stale reviews
#                dismissed on push · no force-push · no deletion · merge-commit only ·
#                the `needs-ai-review must be clear` status check required.
#   sop-develop  PR required · 0 approvals · no force-push · no deletion · squash only ·
#                the `needs-ai-review must be clear` status check required.
#
# That last rule is the AI-review merge gate (docs/sop/10-ai-review.md). **Install
# .github/workflows/ai-review-gate.yml in the repo BEFORE running this**, or every merge blocks
# on a check that is expected and never reports. The template is assets/workflows/ai-review-gate.yml.
#
# The rule asserts the CONTEXT NAME and nothing else -- never a state (#97). That is not an
# omission: while `needs-ai-review` is on a pull request the workflow publishes that context as a
# COMMIT STATUS with `state: pending`, and a pending required check is what blocks the merge. The
# context is the status CONTEXT the workflow publishes, not a job name -- the job is
# `publish-gate-status`, and renaming it is safe. (It was a Checks-API check run from #97 to #122;
# see docs/sop/10-ai-review.md for why that could not satisfy the ruleset.)
#
# Both target refs by name, so they are harmless on a repo that has no `develop` branch —
# the rule simply never matches. This script never creates branches and never touches files.
#
# Two modes, matching protection states (b) and (c) in topic 09:
#
#   --org  <org>          state (c), the target: POST orgs/<org>/rulesets, conditions carry
#                         `repository_name: ~ALL`, bypass actor OrganizationAdmin (1).
#                         Needs GitHub Team; a Free org answers 403 "Upgrade to GitHub Team".
#   --repo <owner/repo>   state (b), the interim: POST repos/<owner/repo>/rulesets, with the
#                         two documented deltas — no `repository_name` condition (a repo
#                         ruleset already scopes itself) and bypass actor RepositoryRole (5).
#
# The two modes send the SAME payload apart from those two deltas, and nothing else (#106) —
# that is what makes "the org layer replaces the per-repo layer" a checkable claim rather than a
# hope. Every behavioural field is stated here, including the two that GitHub would otherwise
# default for us: `require_extra_approval_for_unattributed_changes` (true) and
# `do_not_enforce_on_create` (TRUE since #156 — GitHub's default is false, and false is what the
# fleet carried until then). Neither was SENT before #106, so each held whatever GitHub defaults
# it to — and a default that changes would move the protection on every repo with nothing
# recording what was intended.
#
# WHAT COMES BACK IS NOT WHAT WENT OUT. A ruleset read from the API carries fields this script
# never sends and must never be diffed against as if it did:
#
#   * server metadata      id, node_id, source, source_type, created_at, updated_at, _links,
#                          current_user_can_bypass
#   * read-back-only empty `pull_request.parameters.required_reviewers: []` and
#     collections           `pull_request.parameters.dismissal_restriction:
#                            { "enabled": false, "allowed_actors": [] }`
#                          — echoes of "nothing configured", carrying no behaviour. Do not add
#                            them to the payload; do not report them as drift.
#
# Idempotent: an existing ruleset of the same name is reconciled with PUT, not duplicated.
#
# Usage:
#   scripts/bootstrap-org-rulesets.sh --org Wolfpack-Data-Strategy-LLC
#   scripts/bootstrap-org-rulesets.sh --repo wolfpackdata/wp-github-sop-public
#   scripts/bootstrap-org-rulesets.sh --repo wolfpackdata/wp-github-sop-public --dry-run
#   scripts/bootstrap-org-rulesets.sh --org <org> --remove --yes      # destructive
#
# Options:
#   --dry-run   print both JSON payloads and the exact `gh api` lines; make NO API call. With
#               --remove it instead READS the target's rulesets and lists exactly which ones
#               would be deleted, with each one's `source_type` - a GET only, nothing deleted.
#   --remove    delete `sop-main` and `sop-develop` from the target. Destructive; requires
#               --yes, and prints what it would delete first. Used by the org-migration
#               runbook (step 7) to drop the interim per-repo rulesets once the org
#               rulesets are live — see docs/sop/runbooks/org-migration.md.
#   --yes       confirm a --remove.
#
# Requires: gh (authenticated as the Admin). JSON is built with heredocs, so no local `jq`
# is needed; reads use `gh --jq`, which ships with gh.
#
# See docs/sop/09-roles-and-permissions.md and docs/sop/runbooks/org-migration.md.

set -euo pipefail

MODE=""
TARGET=""
DRY_RUN=false
REMOVE=false
YES=false

die() { echo "error: $*" >&2; exit 1; }

usage() {
  # Anchored on the header's own text, not on line numbers: a hardcoded range silently prints
  # the wrong paragraph the first time anyone edits the comment above it (#106).
  sed -n '/^# Usage:/,/^# Requires:/p' "$0" | sed '$d' | sed 's/^#\{0,1\} \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --org)
      [[ -n "${2:-}" ]] || die "--org needs an org name"
      [[ -z "$MODE" ]] || die "--org and --repo are mutually exclusive"
      MODE="org"; TARGET="$2"; shift 2 ;;
    --repo)
      [[ -n "${2:-}" ]] || die "--repo needs an owner/repo"
      [[ -z "$MODE" ]] || die "--org and --repo are mutually exclusive"
      MODE="repo"; TARGET="$2"; shift 2 ;;
    --dry-run) DRY_RUN=true; shift ;;
    --remove)  REMOVE=true;  shift ;;
    --yes)     YES=true;     shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done

[[ -n "$MODE" ]] || { usage >&2; die "one of --org <org> or --repo <owner/repo> is required"; }

if [[ "$MODE" == "repo" && "$TARGET" != */* ]]; then
  die "--repo takes owner/repo, got: $TARGET"
fi

command -v gh >/dev/null 2>&1 || die "gh is not on PATH"

# Every ruleset lookup below matches on `source_type` as well as on the name.
#
# Since the org rulesets went live (2026-09-03) `repos/<owner>/<repo>/rulesets` returns BOTH
# layers - the repo's own rulesets (`source_type: "Repository"`) and the org rulesets that apply
# to it (`source_type: "Organization"`) - under the SAME two names. Selecting by name alone
# therefore picks up ids this endpoint cannot write: `DELETE repos/<r>/rulesets/<org id>` answers
# 404 and, under `set -e`, aborts the run before the per-repo pair is touched (#110). The org
# endpoint only ever returns `Organization`, so the filter is a no-op there - it is stated anyway
# so the invariant is visible rather than inferred.
if [[ "$MODE" == "org" ]]; then
  BASE="orgs/$TARGET"
  EXPECT_SOURCE="Organization"
else
  BASE="repos/$TARGET"
  EXPECT_SOURCE="Repository"
fi

# The selector every lookup shares: our two names AND the layer this endpoint owns.
SOP_SELECT=".[] | select((.name==\"sop-main\" or .name==\"sop-develop\") and .source_type==\"$EXPECT_SOURCE\")"

# ---------------------------------------------------------------------------------------
# JSON construction — heredocs, matching the topic 09 payloads.
# ---------------------------------------------------------------------------------------

# ruleset_json <name> <branch> <approvals> <dismiss_stale> <require_code_owner> <merge_method>
#              <ai_review_gate>
ruleset_json() {
  local name="$1" branch="$2" approvals="$3" dismiss="$4" codeowner="$5" merge="$6"
  local gate="${7:-false}"
  local conditions bypass status_rule=""

  if [[ "$MODE" == "org" ]]; then
    conditions="\"ref_name\": { \"include\": [\"refs/heads/$branch\"], \"exclude\": [] },
    \"repository_name\": { \"include\": [\"~ALL\"], \"exclude\": [], \"protected\": false }"
    bypass='{ "actor_id": 1, "actor_type": "OrganizationAdmin", "bypass_mode": "pull_request" }'
  else
    # Per-repo delta 1: no `repository_name` condition — a repo ruleset scopes itself.
    conditions="\"ref_name\": { \"include\": [\"refs/heads/$branch\"], \"exclude\": [] }"
    # Per-repo delta 2: the bypass actor is the repository admin role (actor_id 5).
    bypass='{ "actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "pull_request" }'
  fi

  # The AI-review merge gate. The context is the COMMIT-STATUS CONTEXT that
  # assets/workflows/ai-review-gate.yml publishes -- not a job name (the job is
  # `publish-gate-status`, #97/#122) — change one and the other silently un-requires the check.
  # `strict_...policy` is false on purpose: requiring the branch be up to date before every merge
  # is a rebase queue, and is not what this check is for. `do_not_enforce_on_create` is TRUE
  # (#156): a required status check is evaluated on the CREATION of a matching ref too, and on a
  # brand-new repo nothing can ever have reported the context on the first commit — no workflow
  # runs on a repository with no refs — so with `false` the first push of `main` and `develop` is
  # rejected and the repo cannot be bootstrapped at all under org rulesets (measured on
  # wolfpackdata/private-repo, 2026-09-11). `true` exempts only the create; every
  # later push to an existing branch is still gated, and the `deletion` rule means a permanent
  # branch can never be re-created to reopen the window. See docs/sop/09-roles-and-permissions.md
  # ("Why do_not_enforce_on_create is true") and docs/sop/runbooks/new-repo-bootstrap.md.
  if [[ "$gate" == "true" ]]; then
    status_rule=',
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": false,
        "do_not_enforce_on_create": true,
        "required_status_checks": [
          { "context": "needs-ai-review must be clear" }
        ]
    } }'
  fi

  cat <<RULESET_JSON
{
  "name": "$name",
  "target": "branch",
  "enforcement": "active",
  "conditions": {
    $conditions
  },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": $approvals,
        "dismiss_stale_reviews_on_push": $dismiss,
        "require_code_owner_review": $codeowner,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "require_extra_approval_for_unattributed_changes": true,
        "allowed_merge_methods": ["$merge"]
    } }$status_rule
  ],
  "bypass_actors": [
    $bypass
  ]
}
RULESET_JSON
}

# Both rulesets require the gate check (#69, PR68-001): a release PR takes the AI review too
# (topic 10 — no risk tiering on `main`), and the Admin's approval bypass alone cannot show
# whether that stage ran. The workflow must be installed before either ruleset is applied.
main_json()    { ruleset_json "sop-main"    "main"    1 true  true  "merge"  true; }
develop_json() { ruleset_json "sop-develop" "develop" 0 false false "squash" true; }

# ---------------------------------------------------------------------------------------
# API helpers
# ---------------------------------------------------------------------------------------

# One read that doubles as the "can this target carry rulesets at all?" check.
preflight() {
  local out status
  set +e
  out="$(gh api "$BASE/rulesets" --jq 'length' 2>&1)"
  status=$?
  set -e
  if [[ $status -ne 0 ]]; then
    if echo "$out" | grep -qi "upgrade to .*github team"; then
      echo "error: $BASE/rulesets returned 403 - \"Upgrade to GitHub Team\"." >&2
      echo "       Organization rulesets are a GitHub Team feature and the org is on Free," >&2
      echo "       so there is nothing to apply here yet. That is protection state (a)/(b)" >&2
      echo "       in docs/sop/09-roles-and-permissions.md, not a bug in this script." >&2
      echo "       Either upgrade the org (org-migration runbook, step 1) or apply the" >&2
      echo "       per-repo interim instead:" >&2
      echo "         scripts/bootstrap-org-rulesets.sh --repo <owner/repo>" >&2
      exit 3
    fi
    echo "error: cannot read $BASE/rulesets:" >&2
    echo "$out" >&2
    exit 4
  fi
}

ruleset_id() {
  local name="$1"
  gh api "$BASE/rulesets"     --jq ".[] | select(.name==\"$name\" and .source_type==\"$EXPECT_SOURCE\") | .id"     2>/dev/null | head -n 1
}

apply_ruleset() {
  local name="$1" payload_fn="$2" tmp id

  tmp="$(mktemp)"
  "$payload_fn" > "$tmp"

  id="$(ruleset_id "$name")"
  if [[ -n "$id" ]]; then
    echo "  reconciling existing $name (id $id)"
    gh api -X PUT "$BASE/rulesets/$id" --input "$tmp" >/dev/null
    echo "  OK $name updated"
  else
    echo "  creating $name"
    gh api -X POST "$BASE/rulesets" --input "$tmp" >/dev/null
    echo "  OK $name created"
  fi
  rm -f "$tmp"
}

report() {
  echo
  echo "Rulesets now on $BASE:"
  gh api "$BASE/rulesets" --jq '.[] | "  \(.name) \(.enforcement) [\(.source_type)]"'
}

# ---------------------------------------------------------------------------------------
# --remove (destructive)
# ---------------------------------------------------------------------------------------

do_remove() {
  local ids id name source count=0

  preflight

  # `source_type` travels with every id, so the confirmation names the LAYER it is about to
  # delete rather than a name both layers share, and the selector keeps an org ruleset from ever
  # being addressed through the repo endpoint (#110).
  ids="$(gh api "$BASE/rulesets" --jq "$SOP_SELECT | \"\(.id) \(.name) \(.source_type)\"" || true)"

  if $DRY_RUN; then
    echo "DRY RUN - $EXPECT_SOURCE-sourced SOP rulesets on $BASE that would be deleted:"
    if [[ -z "$ids" ]]; then
      echo "  (none - nothing to remove)"
    else
      while read -r id name source; do
        [[ -n "$id" ]] || continue
        echo "  - $name (id $id, source_type $source)"
      done <<< "$ids"
    fi
    echo "with:"
    echo "  gh api \"$BASE/rulesets\" --jq '$SOP_SELECT | .id'"
    echo "  gh api -X DELETE \"$BASE/rulesets/<id>\"   # once per id listed above"
    echo "DRY RUN - read only; nothing was deleted."
    return 0
  fi

  if [[ -z "$ids" ]]; then
    echo "Nothing to remove: no $EXPECT_SOURCE-sourced sop-main / sop-develop ruleset on $BASE."
    return 0
  fi

  echo "DESTRUCTIVE - these rulesets on $BASE would be deleted:"
  while read -r id name source; do
    [[ -n "$id" ]] || continue
    echo "  - $name (id $id, source_type $source)"
    count=$((count + 1))
  done <<< "$ids"

  if ! $YES; then
    echo >&2
    echo "error: refusing to delete $count ruleset(s) without --yes." >&2
    echo "       Re-run with --remove --yes once you have read the list above." >&2
    exit 5
  fi

  while read -r id name source; do
    [[ -n "$id" ]] || continue
    gh api -X DELETE "$BASE/rulesets/$id" >/dev/null
    echo "  OK deleted $name (id $id, source_type $source)"
  done <<< "$ids"

  report
}

# ---------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------

echo "SOP rulesets - mode: $MODE | target: $TARGET | base: $BASE"

if $REMOVE; then
  do_remove
  exit 0
fi

if $DRY_RUN; then
  echo
  echo "----- sop-main payload -----"
  main_json
  echo "----- sop-develop payload -----"
  develop_json
  echo
  echo "----- commands that would run -----"
  echo "  gh api \"$BASE/rulesets\" --jq '.[] | select(.name==\"sop-main\" and .source_type==\"$EXPECT_SOURCE\") | .id'"
  echo "  gh api -X POST \"$BASE/rulesets\" --input <sop-main.json>       # or -X PUT \"$BASE/rulesets/<id>\" when it exists"
  echo "  gh api \"$BASE/rulesets\" --jq '.[] | select(.name==\"sop-develop\" and .source_type==\"$EXPECT_SOURCE\") | .id'"
  echo "  gh api -X POST \"$BASE/rulesets\" --input <sop-develop.json>    # or -X PUT \"$BASE/rulesets/<id>\" when it exists"
  echo "  gh api \"$BASE/rulesets\" --jq '.[] | \"\\(.name) \\(.enforcement)\"'"
  echo
  echo "DRY RUN - no API call made."
  exit 0
fi

preflight
apply_ruleset "sop-main"    main_json
apply_ruleset "sop-develop" develop_json
report
