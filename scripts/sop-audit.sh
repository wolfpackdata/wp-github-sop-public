#!/usr/bin/env bash
#
# sop-audit.sh — READ-ONLY verification that every repo carries the SOP baseline.
#
# Produces the D-5.6 verification table, one row per non-archived repo:
#
#   repo | default branch | rulesets apply | labels | CODEOWNERS | templates | CLAUDE.md |
#   AGENTS.md |
#   .gitignore | AI-review sentence | review gate | workflow mode | fixed-on-develop invariant
#
# Every GitHub call is a GET: no label create, no file copy, no PR, no ruleset call other than
# a read. **Nothing is written to disk either, unless you ask for it** — the table goes to
# stdout and `--out <path>` is the only thing that ever creates a file. (Until #46 the script
# defaulted to writing ./sop-audit.md while this header said it never writes.)
#
# It is the independent check on what scripts/retrofit-all.sh and
# scripts/bootstrap-org-rulesets.sh did — run it after both, and again whenever you want to
# know the real state rather than the intended one.
#
# **Any `N` is a follow-up, not a silent skip.**
#
# Usage:
#   scripts/sop-audit.sh                                     # table on stdout, no file
#   scripts/sop-audit.sh --owner wolfpackdata --out audit.md  # ...and written to audit.md
#   scripts/sop-audit.sh --only wp-github-sop
#
# Options:
#   --owner <owner>   GitHub owner to enumerate. Default: wolfpackdata.
#   --only a,b,c      only these repo names (bare names, not owner/repo).
#   --exclude a,b,c   skip these repo names.
#   --out <file>      ALSO write the Markdown table to <file>. Default `-`: stdout only. This
#                     script creates no file unless you name one.
#
# Column meanings:
#   rulesets    CONTENTS, not names. Both `sop-main` and `sop-develop` are fetched in full and
#               checked against the JSON of record in docs/sop/09-roles-and-permissions.md
#               ("The two rulesets"). A name proves nothing: before #46 this column read
#               `map(.name)` off the list endpoint, so a ruleset set to `disabled`, pointed at
#               the wrong ref, or stripped of its `pull_request` rule audited green. The list
#               endpoint also returns `conditions: null`, so the per-ruleset detail call is the
#               only way to see the conditions at all. Cost per repo: one list GET plus at most
#               four detail GETs — up to two rulesets on each of the two layers below.
#
#               Checked on each ruleset: `enforcement` is `active` · the ref condition is
#               EXACTLY `refs/heads/<branch>` with no exclusions — containment is not enough,
#               since a `sop-main` that also includes `refs/heads/develop` is applying the
#               release policy to the integration branch · the `deletion` and `non_fast_forward`
#               rules are present · a `pull_request` rule whose approval count, code-owner
#               requirement and sole allowed merge method match the branch (`sop-main`
#               1 / yes / `merge`; `sop-develop` 0 / no / `squash`) · EXACTLY ONE bypass actor,
#               equal to one of the two documented forms in `pull_request` mode —
#               `RepositoryRole:5` on a `Repository`-sourced ruleset, `OrganizationAdmin:1` on an
#               `Organization`-sourced one — which the org endpoint echoes back as
#               `actor_id: null`, the same singleton actor and not a third form. The check is PER
#               LAYER, not a union: each form is WRONG on the other layer, and accepting either
#               everywhere would let a green row certify a ruleset that does not equal the JSON of
#               record. A ruleset carrying BOTH matches neither payload and is reported, as is a
#               `bypass_mode` of `always` or an empty list.
#
#               `repository_name` is deliberately not checked: this endpoint is
#               `repos/<repo>/rulesets`, which returns only the rulesets that actually apply to
#               that repo, so an org ruleset scoped away from it never appears here at all.
#
#               SOURCE ATTRIBUTION, and the three states it names (#110). That endpoint returns
#               BOTH layers: the repo's own rulesets (`source_type: "Repository"`) and the org
#               rulesets that apply to it (`source_type: "Organization"`), under the SAME two
#               names. A name no longer identifies a ruleset, so this column names the state:
#
#                 `repo-only`    the per-repo pair alone — topic 09 state (b), the interim.
#                 `both-layers`  both pairs in force at once, duplicate names coexisting. It is
#                                what a repo looks like after the org rulesets exist and before
#                                its own pair is removed: TRANSITIONAL, always flagged, never
#                                green — "these rules are correct" and "the migration is done
#                                here" are different claims.
#                 `org-only`     the org layer alone — topic 09 state (c), the TARGET.
#
#               `Y` both `sop-main` and `sop-develop` apply from the ORG layer only AND each one
#               passes every check above · `procedural` neither is on the repo, so nothing is
#               enforced and the SOP is held up by discipline alone · otherwise the state name,
#               followed by whatever else applies, each tagged with the layer it came from:
#               `partial:<name>@<layer>` only that one of the pair is on that layer ·
#               `misconfigured:<name>@<layer>` it IS there and it is WRONG — the specific
#               deviations are printed to stderr as the sweep runs · `nogate:<name>@<layer>` see
#               below · `?:<name>@<layer>` that ruleset's detail could not be read, so its
#               contents are UNKNOWN and nothing is claimed about them · `?` the rulesets
#               endpoint itself could not be read (needs admin). Values combine with ` · ` when
#               more than one applies.
#
#               `nogate:<name>@<layer>` is its own outcome and NOT `misconfigured`: that ruleset passes
#               every check above but carries no `required_status_checks` rule for the AI-review
#               gate — both rulesets require it (#69, PR68-001), so either can report it.
#               The JSON of record does include that rule, but topics 09 and 10 both require the
#               workflow to be installed BEFORE the check is required — require it first and
#               every merge blocks on a check that is expected and never reports. Its absence is
#               therefore an expected waypoint in the Admin's rollout, not a broken ruleset.
#               It still marks the row as a gap, exactly like `.gitignore`: a next step that is
#               measured rather than remembered.
#   labels      `Y` when all seven SOP labels exist, else the missing ones.
#   CODEOWNERS  `Y` when `.github/CODEOWNERS` is on the default branch, else `missing:`.
#               THE ISSUE FORMS AND PR TEMPLATE ARE NOT CHECKED, AND THEIR ABSENCE IS NOT
#               DRIFT. They are GitHub *default community health files*, served to every repo
#               in the org by `wolfpackdata/.github`, so a repo that carries none is correct
#               — it is inheriting (docs/sop/07-sop-cross-links.md, "Inherited from the org").
#               `CODEOWNERS` is the opposite case and is why this column still exists: GitHub
#               never inherits it, there is no org-level substitute, and a repo without one has
#               NO code owners at all — so `sop-main`'s code-owner requirement can be satisfied
#               by nobody and the `main` gate is silently empty. An `N` here is a real hole in
#               the Admin gate, not a cosmetic one.
#   templates   WHICH WAY ROUND THE TEMPLATES ARE, which is the opposite question from the one
#               this column used to ask. `inherited` the repo carries NO local issue-template
#               folder and no local PR template, so GitHub serves it the org defaults from
#               `<owner>/.github` — the correct state · `shadowing: <paths>` it still carries
#               local copies, which SUPPRESS the org defaults entirely (GitHub: a valid local
#               `.github/ISSUE_TEMPLATE` folder means "none of the contents of the default
#               folder will be used"), so contributors there see whatever those stale files say
#               · `source` this is one of the repos whose copies ARE the canonical set
#               (TEMPLATE_SOURCE_REPOS) and still holds them · `source: missing <paths>` such a
#               repo that has LOST part of the canonical set — the one failure that empties
#               every repo's forms at once · `?` the contents could not be read, so nothing was
#               established. Absence is only believed on a confirmed 404: this column is the
#               one place where "not there" is the CLEAN answer, so a 403 or a transient
#               failure must never be allowed to read as `inherited` (PR102-002).
#               Only `inherited` and `source` are clean. This column exists because dropping
#               the old template check made a missing template correct AND made the opposite
#               invalid state invisible (PR102-001): a repo the removal sweep skipped, or one
#               where a local form is reintroduced later, would otherwise audit clean while
#               silently overriding the org's forms. It is also the sweep's progress meter:
#               every repo reads `shadowing:` until the fan-out removes its copies.
#               Scope: `.github/ISSUE_TEMPLATE/` and `.github/PULL_REQUEST_TEMPLATE.md`
#               (either filename case). Copies in the repo root or `docs/` are legal for
#               GitHub but are not where anything in this fleet puts them, and are not
#               scanned — two API calls per repo, not five.
#   CLAUDE.md / AGENTS.md
#               `Y` present · `N` absent · `flagged` present but still carrying a
#               `<REQUIRED …>` placeholder that nobody has filled in.
#   .gitignore  `Y` when the default branch's `.gitignore` ignores `.code-review-runs/`, else
#               `N`. The AI Reviewer (`main-wolfpack`) writes its evidence packs into the repo
#               it reviews and
#               they are never committed (docs/sop/10-ai-review.md). Per ruling R-0.4 the
#               Admin adds this line ONE REPO AT A TIME — nothing sweeps it — so this column
#               is how that rollout is measured rather than remembered. An `N` means: add the
#               line before that repo's first review.
#   AI-review   TEMPLATE CURRENCY: `Y` when BOTH `CLAUDE.md` and `AGENTS.md` carry the
#               AI-review sentence the bootstrap templates ship (the literal phrase
#               "AI-review stage"), else which of the two is stale. A repo retrofitted before
#               topic 10 existed still has `CLAUDE.md`/`AGENTS.md` = `Y` while pointing its
#               agents at a contract with no review stage in it — this column is what catches
#               that, since presence alone cannot.
#   workflows   WHICH SHAPE the repo's two SOP workflows are in, and whether they have drifted
#               from the template of that shape (#105). Since #105 there is one copy of each
#               workflow's logic, in `wp-github-sop`, as a reusable `on: workflow_call` workflow:
#               `stub` the repo carries the eleven-line CALLER STUBS from `assets/workflows/`,
#               pinned `@workflows-v1` — what every PRIVATE repo should read · `copy` it carries
#               the STANDALONE copies from `assets/workflows-local/`, which is what the three
#               PUBLIC repos must carry, since a public repository cannot resolve a reusable
#               workflow in a private one (recommendation J, docs/sop/10-ai-review.md) ·
#               `source` this IS `wp-github-sop`, and its two reusable workflows AND both
#               local-path callers were verified present — not inferred from the repository name
#               (PR112-001) · `source-broken: <files>` the source repo is missing or has malformed
#               one of those four · `mismatch: <shape>/<visibility>` the carrier is a legitimate
#               shape but the WRONG one for this repo: a stub in a public repo is a workflow that
#               cannot start (the run fails before any job, so the required context is
#               expected-and-never-reported and every merge blocks), and a standalone copy in a
#               private repo is a second copy of the logic that nothing keeps current ·
#               `unswept: <file>` a STANDALONE
#               workflow that is not the current standalone template — before the fan-out sweep
#               that is every repo in the fleet, still on the pre-#105 full copy, working and
#               simply not converted yet; this column is that sweep's progress meter ·
#               `drift: <file>` a file that CALLS the source repo and yet does not equal the stub
#               template — a swept repo running its own edition of the caller (a wrong ref, an
#               edited trigger list, a missing permission), which presence alone can never see ·
#               `partial: <file>` one of the two is missing · `mixed: <detail>` one workflow is a
#               stub and the other a copy, which no repo should ever be · `none` neither is
#               present. **Only `stub`, `copy` and `source` are clean, and only the one that
#               matches the repo's visibility.** `unswept:` and `drift:` are deliberately
#               different words for different facts: reporting both as drift would make the whole
#               fleet read broken on the day this lands and bury the one row that is. The
#               templates are read out of THIS checkout, so the column measures the fleet against
#               the SOP you are standing in — run it from a current `develop`.
#   reviewer    CAN THIS REPO ASK FOR THE AI REVIEW BY ITSELF (#116)? Two independent facts,
#               reported as one verdict because either one alone leaves the request undone:
#               (1) the gate the repo ACTUALLY RUNS carries the `request-review` job, and
#               (2) `main-wolfpack` has at least `triage` on the repo, so the POST does not 422.
#               Fact (1) is followed THROUGH THE CARRIER rather than guessed from the repo's own
#               file: a caller stub contains no jobs at all, so the column resolves the `uses:`
#               ref (`@workflows-v1` for the fleet) and reads the reusable file AT THAT REF. That
#               is why the fleet reads `pending-tag` between the merge of #116 and the Admin's
#               tag move, and why `wp-github-sop` reads `Y` immediately — its local-path caller
#               always runs the branch, so the source proves a gate change before the fleet
#               receives it. Values: `Y` both halves hold · `pending-tag: <ref>` the repo calls
#               the source at a ref whose gate has no request job yet, so the label still gates
#               and still does not assign — the state the whole fleet is in until the tag moves ·
#               `no-job` the installed workflow neither carries the job nor calls anything that
#               could · `access: <perm>` the job is there and `main-wolfpack` is at `<perm>`
#               rather than `triage` or better, so every request 422s (the exact failure task 9
#               asked to see BEFORE it bites) · `?` a half could not be read. **Only `Y` is
#               clean.** Presence of the LABEL is not measured here — that is the `Review gate`
#               column's job; this one measures whether labelling actually reaches the reviewer.
#   invariant   Topic 03's invariant, measured instead of assumed: every issue whose fix merged
#               to the default branch is either labeled `fixed-on-develop` or closed. Reads the
#               last 30 merged PRs, parses their `Refs #N` lines exactly as the workflow does,
#               and reports `gap: #N …` for any referenced issue still OPEN and still UNLABELED,
#               plus `norefs:<count> (PR #M …)` for merged PRs carrying no `Refs` line at all.
#               **Only `Y` is clean.** A no-reference merge is a gap too, not a footnote: the
#               workflow cannot see such a PR, so if it fixed an issue, that issue is sitting
#               open and unlabeled right now and nothing else will ever notice.
#               Two API calls per repo, whatever the repo's size.
#
# Requires: gh (authenticated). See docs/sop/09-roles-and-permissions.md and
# docs/sop/runbooks/org-migration.md (step 8).

set -euo pipefail

OWNER="wolfpackdata"
ONLY=""
EXCLUDE=""

# `-` is stdout only, and it is the DEFAULT. A read-only audit that silently drops a file into
# the caller's working directory is a write nobody asked for, and it contradicted this script's
# own header (#46). Persisting the table is now an explicit `--out <path>`.
OUT="-"

die() { echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner)   [[ -n "${2:-}" ]] || die "--owner needs a value";   OWNER="$2"; shift 2 ;;
    --only)    [[ -n "${2:-}" ]] || die "--only needs a value";    ONLY="$2"; shift 2 ;;
    --exclude) [[ -n "${2:-}" ]] || die "--exclude needs a value"; EXCLUDE="$2"; shift 2 ;;
    --out)     [[ -n "${2:-}" ]] || die "--out needs a value";     OUT="$2"; shift 2 ;;
    -h|--help) sed -n '21,31p' "$0" | sed 's/^#\{0,1\} \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done

command -v gh >/dev/null 2>&1 || die "gh is not on PATH"

SOP_LABELS=(bug enhancement documentation critical fixed-on-develop codex-review needs-ai-review)

# --- the workflow templates, read out of THIS checkout (#105) ---------------------------
# cd + pwd rather than `readlink -f`: absent on macOS, fussy under Git Bash on Windows.
# Read-only, like everything else here: the templates are loaded into shell variables and no
# temporary file is written, which is what lets the comparison below stay honest about this
# script never touching the disk.
SOP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# The two workflows the fleet carries, and the two shapes each can be in.
WORKFLOW_NAMES=(ai-review-gate fixed-on-develop)
STUB_DIR="$SOP_ROOT/assets/workflows"
COPY_DIR="$SOP_ROOT/assets/workflows-local"

# `wp-github-sop` itself matches neither template: it holds the reusable workflows and its own
# local-path callers. Reporting it as `drift` would be wrong and would train the reader to ignore
# the column. Bare repo name, matched against the part of `<owner>/<repo>` after the slash.
WORKFLOW_SOURCE_REPOS=(
  "wp-github-sop"
)

# norm <text> -> the text with carriage returns removed, and nothing else changed.
# "Normalized" means line endings and only line endings (docs/sop/10-ai-review.md). The moment
# this starts forgiving a difference a human made, a `stub` verdict stops meaning anything.
norm() { printf '%s' "${1//$'\r'/}"; }

# How far back the invariant check looks. Bounded on purpose: the column is a smoke test for a
# live rule, not an archaeology tool, and every repo must cost the same two API calls.
MERGED_PR_LIMIT=30
FIXED_LABEL="fixed-on-develop"

# Per-repo `.github/` files whose absence IS drift. The issue forms and the PR template are
# deliberately absent from this list: they are inherited org-wide from `wolfpackdata/.github`,
# so a repo without them is correct, and a repo WITH them is merely shadowing the org default
# until the fan-out sweep removes it (docs/sop/07-sop-cross-links.md).
CONFIG_PATHS=(
  ".github/CODEOWNERS"
)

# Where the canonical issue/PR templates legitimately live as files. Everywhere else in the org
# a local copy is shadowing, not carrying: `wp-github-sop` is the canonical set and `.github` is
# the repo GitHub actually serves to the org. Bare repo names, matched against the part of
# `<owner>/<repo>` after the slash.
TEMPLATE_SOURCE_REPOS=(
  "wp-github-sop"
  ".github"
)

SHADOW_ISSUE_DIR=".github/ISSUE_TEMPLATE"
# GitHub honors the PR template under either filename case, so a repo carrying the lowercase
# name is shadowing just as effectively as one carrying the canonical case.
SHADOW_PR_PATHS=(
  ".github/PULL_REQUEST_TEMPLATE.md"
  ".github/pull_request_template.md"
)

# list_has <list> <needle> [separator]  -> 0 when <list> contains <needle> as a whole item.
# The separator is explicit because the ruleset checks below split on `;` over values that
# contain spaces (a status-check context is `needs-ai-review must be clear`), which a
# comma/whitespace split would shred.
list_has() {
  local list="$1" needle="$2" item
  [[ -n "$list" ]] || return 1
  local IFS="${3:-,}"
  for item in $list; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

csv_has() { list_has "$1" "$2" ","; }

# list_only <list> <needle> [separator]  -> 0 when <list> is non-empty and EVERY item is <needle>.
# Containment is the wrong test for a ruleset's ref condition: `refs/heads/main` is *in*
# `[refs/heads/main, refs/heads/develop]`, but a `sop-main` scoped that way is applying the
# release policy to the integration branch as well. The record names one ref, so the include set
# has to be that ref and nothing else (PR61-001).
list_only() {
  local list="$1" needle="$2" item
  [[ -n "$list" && "$list" != "-" ]] || return 1
  local IFS="${3:-,}"
  for item in $list; do
    [[ "$item" == "$needle" ]] || return 1
  done
  return 0
}

# list_count <list> [separator]  -> how many items the list holds (`-` and empty are 0)
list_count() {
  local list="$1" item n=0
  [[ -n "$list" && "$list" != "-" ]] || { echo 0; return 0; }
  local IFS="${2:-,}"
  for item in $list; do n=$((n + 1)); done
  echo "$n"
}

# ---------------------------------------------------------------------------------------
# Per-repo checks — all GET
# ---------------------------------------------------------------------------------------

# --- rulesets: the contents, not the names ---------------------------------------------
#
# docs/sop/09-roles-and-permissions.md ("The two rulesets") is the JSON of record; everything
# below is that JSON expressed as assertions. When the two disagree, the topic wins and this is
# the bug — the same contract scripts/bootstrap-org-rulesets.sh states about itself.

# The gate context is the COMMIT-STATUS CONTEXT that assets/workflows/ai-review-gate.yml
# publishes -- not a job name (the job is `publish-gate-status`, #97/#122). Change one and the
# other silently stops matching, in both this audit and the bootstrap script.
#
# This is a CONTEXT assertion and nothing more. The audit never asserts a state, because the
# gate's blocking state is deliberately not a failure: while `needs-ai-review` is on a PR the
# context sits at `state: pending`, and that pending check is what blocks the merge. Asserting a
# state here would encode the old failing-job design that #97 removed.
AI_GATE_CONTEXT="needs-ai-review must be clear"

# The documented bypass actor, always in `pull_request` mode, PER LAYER — because topic 09
# documents exactly one form for each and they are not interchangeable (PR111-001). Checking
# against the union would pass an org ruleset carrying `RepositoryRole:5` and a per-repo ruleset
# carrying `OrganizationAdmin:1`: each is somebody's documented form, neither is the form for the
# layer it is on, and the audit's `Y` would then certify a ruleset that does not equal the JSON
# of record — the exact claim the 36/36 migration gate rests on.
#
# `always` would let the Admin push straight to a permanent branch, which topic 09 explicitly
# rules out, so it is on neither list and is reported like any other deviation.
#
# `OrganizationAdmin:null` is the same actor as `OrganizationAdmin:1`, not a third form. The org
# endpoint accepts `actor_id: 1` on the way in and echoes `actor_id: null` on the way back out --
# the type is a singleton, so the id carries no information and GitHub drops it. Measured on org
# rulesets 22233372 / 22233374, 2026-09-03. Rejecting it would report every org ruleset we
# ourselves created as misconfigured (#110); topic 09 records it under "Comparing a payload you
# sent with a ruleset you read".
EXPECTED_BYPASS_ORG="OrganizationAdmin:1:pull_request;OrganizationAdmin:null:pull_request"
EXPECTED_BYPASS_REPO="RepositoryRole:5:pull_request"

# One detail GET per ruleset, flattened by jq to ten SPACE-separated fields:
#
#   enforcement · ref includes · ref excludes · rule types · approvals · code-owner ·
#   merge methods · bypass actors · gate-context-required (true/false) · number of
#   required checks
#
# Items inside a field are joined with `;`, an empty field renders as `-`, and no field can
# contain a space — which is what makes a plain `read` a safe parser here. The one value that
# does contain spaces, the status-check context, is compared inside jq and crosses as a
# boolean; the count crosses with it so that "no required checks at all" (an expected rollout
# waypoint) can be told apart from "checks required, but not this one" (a real
# misconfiguration). `tostring` is what keeps a legitimate `false` or `0` from collapsing into
# the "absent" branch of `//`.
RULESET_FIELDS_JQ='def s: if . == null then "-" else tostring end;
def d: if . == "" then "-" else . end;
(.rules // []) as $r
| ($r | map(select(.type=="pull_request")) | first | .parameters) as $pr
| (($r | map(select(.type=="required_status_checks")) | first
      | .parameters.required_status_checks) // []) as $sc
| [ (.enforcement | s),
    ((.conditions.ref_name.include // []) | join(";") | d),
    ((.conditions.ref_name.exclude // []) | join(";") | d),
    ([$r[].type] | join(";") | d),
    ($pr.required_approving_review_count | s),
    ($pr.require_code_owner_review | s),
    (($pr.allowed_merge_methods // []) | join(";") | d),
    ([(.bypass_actors // [])[] | "\(.actor_type):\(.actor_id):\(.bypass_mode)"] | join(";") | d),
    (($sc | map(.context) | index("'"$AI_GATE_CONTEXT"'")) != null | tostring),
    ($sc | length | tostring)
  ] | join(" ")'

# ruleset_detail <repo> <id>  -> the flattened field line, or empty (and non-zero) on failure
ruleset_detail() {
  local out status
  set +e
  out="$(gh api "repos/$1/rulesets/$2" --jq "$RULESET_FIELDS_JQ" 2>/dev/null)"
  status=$?
  set -e
  [[ $status -eq 0 && -n "$out" ]] || return 1
  printf '%s' "$out"
}

# bypass_problems <bypass-field>  -> a problem string, empty when the actors are exactly right
#
# EXACTLY ONE actor, equal to one of the two documented forms. Both topic 09 payloads carry a
# single-element `bypass_actors`, and "every actor I found is on the allowlist" is not the same
# assertion: a ruleset carrying BOTH documented forms matches neither payload and hands a second
# principal the ability to bypass the merge gate (PR61-002). Cardinality is the check.
# bypass_problems <bypass-field> <layer>   layer: `org` | `repo` (anything else = union fallback)
bypass_problems() {
  local field="$1" layer="${2:-}" want want_msg n

  case "$layer" in
    org)  want="$EXPECTED_BYPASS_ORG"
          want_msg="want exactly one: OrganizationAdmin:1 (read back as null), mode pull_request" ;;
    repo) want="$EXPECTED_BYPASS_REPO"
          want_msg="want exactly one: RepositoryRole:5, mode pull_request" ;;
    *)    want="$EXPECTED_BYPASS_ORG;$EXPECTED_BYPASS_REPO"
          want_msg="want exactly one: RepositoryRole:5 or OrganizationAdmin:1 (read back as null), mode pull_request" ;;
  esac

  # `-` is the jq encoding of an empty list. An empty `bypass_actors` is a deviation too, not a
  # stricter-is-fine case: with no bypass, a release PR on a one-person team cannot be merged at
  # all, which is the situation topic 09's bypass exists to solve.
  if [[ "$field" == "-" ]]; then printf '%s' "no bypass actor ($want_msg)"; return 0; fi

  n="$(list_count "$field" ";")"
  if [[ "$n" -gt 1 ]]; then
    printf '%s' "$n bypass actors [$field] ($want_msg)"
  elif ! list_has "$want" "$field" ";"; then
    printf '%s' "bypass=[$field] ($want_msg)"
  fi
}

# validate_ruleset <name> <branch> <approvals> <code-owner> <merge-method> <field-line> <layer>
#   -> a `; `-joined list of deviations, empty when the ruleset matches the JSON of record
#
# <layer> is `org` or `repo` and is REQUIRED for a correct verdict: it selects which bypass actor
# topic 09 documents for this ruleset. Omitting it falls back to the union of both forms, which
# cannot tell an org ruleset carrying the per-repo actor from a correct one (PR111-001).
validate_ruleset() {
  local branch="$2" want_appr="$3" want_co="$4" want_merge="$5" layer="${7:-}"
  local enf refs excl types appr codeowner merges bypass gate nchecks bad="" b
  read -r enf refs excl types appr codeowner merges bypass gate nchecks <<< "$6"

  [[ "$enf" == "active" ]] || bad="${bad:+$bad; }enforcement=$enf"

  # EXACTLY the documented ref, and no exclusions. Containment would pass a `sop-main` that also
  # includes `refs/heads/develop` — a ruleset applying the release policy to the integration
  # branch, which is not what the record says and not what the row's `Y` would be claiming
  # (PR61-001). A non-empty `exclude` is off-record for the same reason: it carves a hole in the
  # branch the ruleset exists to protect, and neither topic 09 payload has one.
  list_only "$refs" "refs/heads/$branch" ";" \
    || bad="${bad:+$bad; }ref include=[$refs] (want exactly refs/heads/$branch)"
  [[ "$excl" == "-" ]] || bad="${bad:+$bad; }ref exclude=[$excl] (want none)"

  list_has "$types" "deletion" ";"         || bad="${bad:+$bad; }no deletion rule"
  list_has "$types" "non_fast_forward" ";" || bad="${bad:+$bad; }no non_fast_forward rule"

  if ! list_has "$types" "pull_request" ";"; then
    bad="${bad:+$bad; }no pull_request rule"
  else
    [[ "$appr" == "$want_appr" ]]      || bad="${bad:+$bad; }approvals=$appr (want $want_appr)"
    [[ "$codeowner" == "$want_co" ]]   || bad="${bad:+$bad; }code_owner=$codeowner (want $want_co)"
    # Exact match, not containment: `allowed_merge_methods` is what makes the merge-method
    # discipline enforced, so a second permitted method is a hole, not a bonus.
    [[ "$merges" == "$want_merge" ]]   || bad="${bad:+$bad; }merge_methods=[$merges] (want $want_merge)"
  fi

  b="$(bypass_problems "$bypass" "$layer")"
  [[ -n "$b" ]] && bad="${bad:+$bad; }$b"

  # A required check that is NOT the gate context is a misconfiguration: something is being
  # required, and it is not the thing topic 10 says to require. Having NO required check at all
  # is the other case entirely — that is `nogate`, decided by the caller, and it is not a
  # deviation (the workflow has to be installed first).
  if [[ "$gate" != "true" && "$nchecks" != "0" ]]; then
    bad="${bad:+$bad; }$nchecks required check(s), none of them \"$AI_GATE_CONTEXT\""
  fi

  printf '%s' "$bad"
}

# ruleset_nogate <field-line>  -> 0 when the ruleset requires no status check whatsoever
ruleset_nogate() {
  local enf refs excl types appr codeowner merges bypass gate nchecks
  read -r enf refs excl types appr codeowner merges bypass gate nchecks <<< "$1"
  [[ "$gate" != "true" && "$nchecks" == "0" ]]
}

# check_rulesets <repo>
#   -> Y | procedural | ? | <state> [· partial:<name>@<layer>] [· ?:<name>@<layer>]
#           [· misconfigured:<name>@<layer>] [· nogate:<name>@<layer>]
#      (values combined with ` · `)
#
# Names alone certified nothing (#46), and since the org rulesets went live a name does not even
# identify a ruleset uniquely (#110): `repos/<repo>/rulesets` returns BOTH layers — the repo's own
# rulesets (`source_type: "Repository"`) and the org rulesets that apply to it
# (`source_type: "Organization"`) — under the same two names. So this function reads the source
# attribution first, names the STATE the repo is in, and then checks every ruleset it found in
# full, tagging each verdict with the layer it came from.
#
#   repo-only    the per-repo pair alone — topic 09 state (b), the interim.
#   both-layers  both pairs in force at once, duplicate names coexisting. Transitional and
#                flagged: it is what a repo looks like after the org rulesets exist and before
#                its per-repo pair is removed. Never green.
#   org-only     the org layer alone — topic 09 state (c), the TARGET. Green when the org
#                rulesets' contents also equal the JSON of record.
#
# `Y` therefore means state `org-only` AND both org rulesets matching. A repo still carrying its
# own pair reports the state it is in, however correct that pair is, because "correct rules" and
# "the migration is finished here" are different claims.
#
# Detail reads go through `repos/<repo>/rulesets/<id>` for BOTH layers: the repo endpoint serves an
# org ruleset's detail too, scoped to this repo (it omits `repository_name`, which this audit
# deliberately does not check anyway). That keeps the audit working with repo-level access alone.
# Bounded at five GETs per repo — one list, at most four details.
check_rulesets() {
  local repo="$1" found status name id source line
  set +e
  found="$(gh api "repos/$repo/rulesets" \
    --jq '.[] | select(.name=="sop-main" or .name=="sop-develop")
          | "\(.name) \(.id) \(.source_type)"' 2>/dev/null)"
  status=$?
  set -e
  if [[ $status -ne 0 ]]; then echo "?"; return 0; fi

  local repo_main="" repo_dev="" org_main="" org_dev=""
  while read -r name id source; do
    [[ -n "$id" ]] || continue
    case "$source/$name" in
      Repository/sop-main)      repo_main="$id" ;;
      Repository/sop-develop)   repo_dev="$id"  ;;
      Organization/sop-main)    org_main="$id"  ;;
      Organization/sop-develop) org_dev="$id"   ;;
    esac
  done <<< "$found"

  local have_repo=false have_org=false state
  [[ -n "$repo_main$repo_dev" ]] && have_repo=true
  [[ -n "$org_main$org_dev" ]]   && have_org=true

  if   $have_repo && $have_org; then state="both-layers"
  elif $have_org;               then state="org-only"
  elif $have_repo;              then state="repo-only"
  else echo "procedural"; return 0
  fi

  # `partial:` is per layer: one of the pair present on that layer and not the other. A repo in
  # `both-layers` can be partial on one layer and complete on the other, and saying which is the
  # whole point of the tag.
  local out=""
  if   [[ -n "$org_main" && -z "$org_dev" ]];  then out="partial:sop-main@org"
  elif [[ -z "$org_main" && -n "$org_dev" ]];  then out="partial:sop-develop@org"
  fi
  if   [[ -n "$repo_main" && -z "$repo_dev" ]]; then out="${out:+$out · }partial:sop-main@repo"
  elif [[ -z "$repo_main" && -n "$repo_dev" ]]; then out="${out:+$out · }partial:sop-develop@repo"
  fi

  # A detail GET that fails is UNKNOWN, not wrong. It gets its own bucket (PR61-003): a transient
  # 5xx or a missing permission says nothing about the ruleset's contents, and reporting
  # `misconfigured:` for it would assert a defect nobody measured — the exact overclaim this
  # column was rewritten to stop making. It reports `?:<name>@<layer>`, matching the bare `?` this
  # script already uses for an unreadable rulesets endpoint.
  #
  # `nogate:<name>` is a rollout waypoint rather than a misconfiguration — the workflow has to be
  # installed before the check is required, or every merge blocks on a check that is expected and
  # never reports (topics 09 and 10). Both rulesets carry the gate in the JSON of record (#69), so
  # both are measured. Some OTHER check required instead is a deviation, and validate_ruleset has
  # already said so.
  local slot layer sname sid bad
  for slot in "org:sop-main:$org_main"   "org:sop-develop:$org_dev" \
              "repo:sop-main:$repo_main" "repo:sop-develop:$repo_dev"; do
    IFS=: read -r layer sname sid <<< "$slot"
    [[ -n "$sid" ]] || continue
    if line="$(ruleset_detail "$repo" "$sid")"; then
      case "$sname" in
        sop-main)    bad="$(validate_ruleset sop-main    main    1 true  merge  "$line" "$layer")" ;;
        sop-develop) bad="$(validate_ruleset sop-develop develop 0 false squash "$line" "$layer")" ;;
      esac
      if [[ -n "$bad" ]]; then
        out="${out:+$out · }misconfigured:$sname@$layer"
        echo "      $sname@$layer (id $sid): $bad" >&2
      fi
      if ruleset_nogate "$line"; then out="${out:+$out · }nogate:$sname@$layer"; fi
    else
      out="${out:+$out · }?:$sname@$layer"
      echo "      $sname@$layer (id $sid): detail not readable — contents unknown, not judged" >&2
    fi
  done

  if [[ "$state" == "org-only" && -z "$out" ]]; then
    echo "Y"
  else
    echo "$state${out:+ · $out}"
  fi
}

check_labels() {
  local repo="$1" present missing="" l
  set +e
  present="$(gh label list -R "$repo" --limit 200 --json name --jq '[.[].name] | join(",")' 2>/dev/null)"
  local status=$?
  set -e
  if [[ $status -ne 0 ]]; then echo "?"; return 0; fi

  for l in "${SOP_LABELS[@]}"; do
    csv_has "$present" "$l" || missing="${missing:+$missing }$l"
  done
  if [[ -z "$missing" ]]; then echo "Y"; else echo "missing: $missing"; fi
}

# path_exists <repo> <ref> <path>
path_exists() {
  gh api "repos/$1/contents/$3?ref=$2" --jq '.path' >/dev/null 2>&1
}

# probe_path <repo> <ref> <path>  -> prints `yes` | `no` | `err`, and never conflates them.
#
# TRI-STATE, AND THAT IS THE WHOLE POINT (PR102-002). `path_exists` above answers a boolean and
# returns false for a 404 and for a 403, a rate limit, or a dropped connection alike. Every
# other caller of it fails SAFE, because a false there produces `missing:` — a gap. The
# templates column is the one place where "no" is the CLEAN answer, so the same conflation would
# fail OPEN: a repo whose contents could not be read would be reported as `inherited`, asserting
# an inheritance nobody established. Only a confirmed 404 means absent; anything else is `err`.
#
# It also answers for a DIRECTORY, which `path_exists` cannot: the contents endpoint returns an
# ARRAY for one, so `--jq .path` errors and a fully populated folder would read as absent.
probe_path() {
  local out status
  set +e
  out="$(gh api "repos/$1/contents/$3?ref=$2" \
          --jq 'if type=="array" then (length > 0) else true end' 2>&1)"
  status=$?
  set -e
  if [[ $status -eq 0 ]]; then
    [[ "$out" == "true" ]] && echo "yes" || echo "no"
  elif [[ "$out" == *"(HTTP 404)"* ]]; then
    echo "no"
  else
    echo "err"
  fi
}

# check_templates <repo> <ref>  -> source | inherited | shadowing: <paths> | source: missing … | ?
check_templates() {
  local repo="$1" ref="$2" name="${1#*/}" shadow="" missing="" is_source="" s p r
  for s in "${TEMPLATE_SOURCE_REPOS[@]}"; do
    [[ "$name" == "$s" ]] && { is_source=1; break; }
  done

  r="$(probe_path "$repo" "$ref" "$SHADOW_ISSUE_DIR")"
  [[ "$r" == "err" ]] && { echo "?"; return 0; }
  [[ "$r" == "yes" ]] && shadow="ISSUE_TEMPLATE/" || missing="ISSUE_TEMPLATE/"

  local found_pr=""
  for p in "${SHADOW_PR_PATHS[@]}"; do
    r="$(probe_path "$repo" "$ref" "$p")"
    [[ "$r" == "err" ]] && { echo "?"; return 0; }
    if [[ "$r" == "yes" ]]; then
      found_pr="$(basename "$p")"
      break
    fi
  done
  if [[ -n "$found_pr" ]]; then
    shadow="${shadow:+$shadow }$found_pr"
  else
    missing="${missing:+$missing }PULL_REQUEST_TEMPLATE.md"
  fi

  # A source repo is only a source while it still HOLDS the canonical set. Asserting `source`
  # from the name alone would report the org defaults repo as clean on the day it lost the
  # very files it serves — the one failure that empties every repo's forms at once.
  if [[ -n "$is_source" ]]; then
    if [[ -z "$missing" ]]; then echo "source"; else echo "source: missing $missing"; fi
    return 0
  fi

  if [[ -z "$shadow" ]]; then echo "inherited"; else echo "shadowing: $shadow"; fi
}

check_codeowners() {
  local repo="$1" ref="$2" missing="" p
  for p in "${CONFIG_PATHS[@]}"; do
    path_exists "$repo" "$ref" "$p" || missing="${missing:+$missing }$(basename "$p")"
  done
  if [[ -z "$missing" ]]; then echo "Y"; else echo "missing: $missing"; fi
}

# fetch_file <repo> <ref> <path>  -> the raw file on stdout, empty if absent/unreadable
fetch_file() {
  local body status
  set +e
  body="$(gh api "repos/$1/contents/$3?ref=$2" -H "Accept: application/vnd.github.raw" 2>/dev/null)"
  status=$?
  set -e
  [[ $status -eq 0 ]] && printf '%s' "$body"
  return 0
}

# doc_state <body>  -> Y | N | flagged
doc_state() {
  local body="$1"
  if [[ -z "$body" ]]; then echo "N"; return 0; fi
  if echo "$body" | grep -q "<REQUIRED"; then echo "flagged"; else echo "Y"; fi
}

# check_gitignore <repo> <ref>  -> Y | N
# Y when the default branch ignores `.code-review-runs/` (docs/sop/10-ai-review.md). Rolled
# out one repo at a time by the Admin (R-0.4) — this column measures that, nothing sweeps it.
check_gitignore() {
  local body
  body="$(fetch_file "$1" "$2" ".gitignore")"
  if [[ -n "$body" ]] \
    && echo "$body" | grep -qE '^[[:space:]]*\.code-review-runs/?[[:space:]]*$'; then
    echo "Y"
  else
    echo "N"
  fi
}

# check_review_gate <repo> <ref>  -> Y | N
# PRESENCE ONLY -- it never inspects a status, a run conclusion, or a PR. The gate's blocking
# state is a PENDING commit status published by the workflow (#97, #122), and a fleet audit that
# read states would report every open, correctly-blocked PR as a failure.
# Y when the AI-review merge gate workflow is present on the default branch. Presence is not
# enforcement: the check must ALSO be marked required in the repo's sop-develop ruleset. That
# half now IS measured -- it is the rulesets column's `nogate` (#46) -- but it is deliberately
# reported there rather than folded in here, because the two halves have to be installed in
# that order and a single merged verdict would hide which one is missing. So `Y` here still
# means "installed", never "enforced": read this column together with Rulesets.
# Since #105 the installed file is usually a CALLER STUB rather than the gate itself, so the test
# is deliberately loose about shape and strict about identity: either the gate's own check-run
# name appears, or the file calls the reusable gate in the source repo. WHICH shape it is, and
# whether it drifted, is the `Workflows` column's job — kept separate on purpose, exactly as the
# `nogate` half is, so one verdict never hides which thing is missing.
check_review_gate() {
  local body
  body="$(fetch_file "$1" "$2" ".github/workflows/ai-review-gate.yml")"
  if [[ -n "$body" ]] \
    && echo "$body" | grep -qE 'needs-ai-review|ai-review-gate\.yml@'; then
    echo "Y"
  else
    echo "N"
  fi
}

# check_workflow_mode <repo> <ref> <visibility>
#   -> stub | copy | source | mismatch: <shape>/<visibility> | source-broken: <f …>
#      | unswept: <f> | drift: <f> | partial: <f> | mixed: <detail> | none
#
# WHICH CARRIER the repo is on, measured against the templates in this checkout (#105).
#
# The fleet runs one gate. It runs it three ways: the private repos call it through an
# eleven-line stub pinned `@workflows-v1`, the three public repos carry a standalone copy because
# they CANNOT call it, and `wp-github-sop` holds the reusable file itself. Those are the only
# three finished states.
#
# THE TWO KINDS OF NOT-FINISHED ARE DIFFERENT FACTS AND MUST NOT RENDER ALIKE.
#   * `unswept:` — the repo carries a STANDALONE workflow that is not the current standalone
#     template. Before the fan-out sweep that is every repo in the fleet, and it means "still on
#     the pre-#105 full copy": working, gating, and simply not converted yet. This column is that
#     sweep's progress meter, exactly as the Templates column is the shadowing sweep's.
#   * `drift:` — the repo carries a file that CALLS the source repo (so it has been swept, or was
#     written by hand to look swept) and yet does not equal the stub template. That is a repo
#     running its own edition of the caller: a wrong ref, an edited trigger list, a missing
#     permission. Presence alone can never see it, and it is the failure this column exists for.
# Reporting both as "drift" would have made the whole fleet read broken on the day this landed,
# and would have buried the one row that actually is.
#
# `stub` and `copy` are both clean SHAPES, but only one of them is clean for a given repo, and
# the deciding fact is the repo's own **visibility** — so this reads it rather than leaving it to
# whoever scans the table (PR112-001). A stub in a public repo is a workflow that cannot start:
# the run fails before any job, so the required context is expected-and-never-reported and every
# merge blocks. A standalone copy in a private repo is a second copy of the logic that nothing
# keeps current. Both are `mismatch:`, and neither is clean.
#
# `source` is likewise VERIFIED rather than assumed from the repository name (PR112-001). The
# source repo's four files — two reusable workflows and two local-path callers — are what make
# every other carrier work and what gates this repo's own pull requests; a `source` verdict
# reached without looking at them would report the one repo that must not break as clean while
# its gate no longer fires at all.
check_workflow_mode() {
  local repo="$1" ref="$2" vis="$3" name path body tpl_stub tpl_copy
  local seen="" missing="" drift="" unswept="" modes="" bad=""

  vis="$(printf '%s' "$vis" | tr 'A-Z' 'a-z')"

  # --- the source repo: verify the four files, never infer from the name --------------
  case " ${WORKFLOW_SOURCE_REPOS[*]} " in
    *" ${repo##*/} "*)
      for name in "${WORKFLOW_NAMES[@]}"; do
        body="$(fetch_file "$repo" "$ref" ".github/workflows/$name.yml")"
        if [[ -z "$body" ]] || ! echo "$body" | grep -qE '^[[:space:]]*workflow_call:'; then
          bad="${bad:+$bad }$name.yml"
        fi
        body="$(fetch_file "$repo" "$ref" ".github/workflows/$name-source.yml")"
        if [[ -z "$body" ]] \
          || ! echo "$body" | grep -qE "^[[:space:]]*uses:[[:space:]]*\./\.github/workflows/$name\.yml[[:space:]]*\$"; then
          bad="${bad:+$bad }$name-source.yml"
        fi
      done
      if [[ -n "$bad" ]]; then echo "source-broken: $bad"; else echo "source"; fi
      return 0 ;;
  esac

  for name in "${WORKFLOW_NAMES[@]}"; do
    path=".github/workflows/$name.yml"
    body="$(fetch_file "$repo" "$ref" "$path")"
    if [[ -z "$body" ]]; then
      missing="${missing:+$missing }$name.yml"
      continue
    fi
    seen="${seen:+$seen }$name.yml"

    tpl_stub=""; tpl_copy=""
    [[ -f "$STUB_DIR/$name.yml" ]] && tpl_stub="$(<"$STUB_DIR/$name.yml")"
    [[ -f "$COPY_DIR/$name.yml" ]] && tpl_copy="$(<"$COPY_DIR/$name.yml")"

    if [[ -n "$tpl_stub" && "$(norm "$body")" == "$(norm "$tpl_stub")" ]]; then
      modes="${modes:+$modes }stub"
    elif [[ -n "$tpl_copy" && "$(norm "$body")" == "$(norm "$tpl_copy")" ]]; then
      modes="${modes:+$modes }copy"
    elif echo "$body" | grep -qE '^[[:space:]]*uses:[[:space:]]*wolfpackdata/wp-github-sop-public/\.github/workflows/'; then
      # It calls the source and is not the stub template: a caller nobody reviewed.
      drift="${drift:+$drift }$name.yml"
    else
      # Standalone and not the current standalone template: not converted yet.
      unswept="${unswept:+$unswept }$name.yml"
    fi
  done

  if [[ -z "$seen" ]]; then echo "none"; return 0; fi
  if [[ -n "$drift" ]]; then echo "drift: $drift"; return 0; fi
  if [[ -n "$unswept" ]]; then echo "unswept: $unswept"; return 0; fi
  if [[ -n "$missing" ]]; then echo "partial: $missing"; return 0; fi

  local shape
  case "$modes" in
    "stub stub") shape="stub" ;;
    "copy copy") shape="copy" ;;
    *)           echo "mixed: $modes"; return 0 ;;
  esac

  # The shape is only clean if it is the shape this repo's visibility calls for. An unreadable
  # visibility is reported, not defaulted — the same refusal to guess that retrofit-repo.sh
  # makes, for the same reason: a wrong guess here reads as a clean row.
  case "$vis" in
    public)           [[ "$shape" == "copy" ]] && echo "copy" || echo "mismatch: stub/public" ;;
    private|internal) [[ "$shape" == "stub" ]] && echo "stub" || echo "mismatch: copy/$vis" ;;
    *)                echo "mismatch: $shape/visibility-unknown" ;;
  esac
}

# The AI Reviewer's GitHub account, and the minimum permission a review can be requested from.
# `main-wolfpack` is the one account (docs/sop/09-roles-and-permissions.md); `triage` is the
# documented ceiling AND the documented floor — the SOP grants it through the `ai-reviewers` team
# and grants nothing more, so a repo where the account sits at bare `read` is drift even though
# GitHub would technically accept the request.
REVIEWER_LOGIN="main-wolfpack"
# The roles a review can be requested from. Compared against `role_name`, NEVER `permission` —
# see check_reviewer for why that distinction is the whole of issue #120.
REVIEWER_OK_ROLES="triage write maintain admin"

# The marker that says a gate carries the automatic request. It is the JOB KEY in the reusable
# workflow, not a job `name:` and not a comment — grepping for prose would go green on a file that
# only mentions the feature.
REQUEST_JOB_MARKER="request-review:"

# Memo for ref -> verdict, ON DISK. Every stub in the fleet pins the same tag, so without a memo
# this column refetches one identical file once per repository.
#
# IT HAS TO BE A FILE, NOT A SHELL VARIABLE (PR117-001). Every check in this script is called
# through a command substitution — `R_REVIEWER="$(check_reviewer …)"` — and Bash runs each of
# those in a SUBSHELL. A variable assigned inside a subshell is discarded when it exits, so a
# string memo looked correct, cost nothing to read, and cached nothing at all: 32 stubs on one tag
# would have made 32 identical GETs while the parent's memo stayed empty. A file written by a
# subshell survives it, which is the whole reason this is a directory and not a variable.
REVIEWER_REF_MEMO_DIR="$(mktemp -d)"
trap 'rm -rf "$REVIEWER_REF_MEMO_DIR"' EXIT

# reusable_gate_has_request <ref>  -> yes | no | ?
# Reads THIS SOP repo's reusable gate at <ref> and says whether it carries the request job.
reusable_gate_has_request() {
  local ref="$1" body verdict memo
  # One file per ref. Anything outside the safe set becomes `_` so a ref like `refs/heads/x`
  # cannot address a path of its own; refs are read off checked-in stub files, but a cache key
  # that can contain a slash is a bug waiting for the first branch-pinned stub.
  memo="$REVIEWER_REF_MEMO_DIR/${ref//[^A-Za-z0-9._-]/_}"
  if [[ -f "$memo" ]]; then
    cat "$memo"
    return 0
  fi

  body="$(fetch_file "$OWNER/${WORKFLOW_SOURCE_REPOS[0]}" "$ref" ".github/workflows/ai-review-gate.yml")"
  if [[ -z "$body" ]]; then
    verdict="?"
  elif echo "$body" | grep -qE "^[[:space:]]*$REQUEST_JOB_MARKER[[:space:]]*\$"; then
    verdict="yes"
  else
    verdict="no"
  fi
  printf '%s' "$verdict" > "$memo"
  printf '%s' "$verdict"
}

# check_reviewer <repo> <ref>
#   -> Y | pending-tag: <ref> | no-job | access: <perm> | ?
#
# WHETHER LABELLING A PR IN THIS REPO ACTUALLY REACHES THE REVIEWER (#116).
#
# Before #116 the review request was the second half of a two-flag command a human typed, and
# forgetting it failed in the quietest way this SOP has: the gate still blocked, the PR still
# looked correctly labelled, and the review was simply never assigned. Moving the request into the
# workflow fixes the forgetting; it does not fix the two ways the automation itself can be absent,
# and both of them are invisible from a PR. This column is those two ways.
#
# HALF ONE — the gate the repo RUNS, followed through the carrier.
# A caller stub is eleven lines with no jobs in it: grepping the installed file for the job would
# report `no-job` for all 32 private repos forever. So when the installed file CALLS the source,
# the ref is read off its own `uses:` line and the reusable gate is fetched AT THAT REF. That is
# also the only honest way to report the interval this SOP is in right now: #116 merges to
# `develop`, the source repo runs it immediately through its local-path caller, and the fleet
# keeps running whatever `workflows-v1` still points at until the Admin moves the tag. Reading the
# ref rather than assuming it also catches a repo parked on a staging tag (`workflows-v1-next`).
#
# HALF TWO — access. `main-wolfpack` can only be requested on a repository it can already see,
# which the SOP grants through the `ai-reviewers` team at `triage`. Without it every request 422s
# — at the moment of labelling, in a workflow log nobody is watching. Task 9 asked for exactly
# this: see it before it bites, on every repo, on a schedule.
#
# Read-only, two API calls per repo (one of them memoized across the whole sweep).
check_reviewer() {
  local repo="$1" ref="$2" body used_ref has_job perm status

  body="$(fetch_file "$repo" "$ref" ".github/workflows/ai-review-gate.yml")"
  if [[ -z "$body" ]]; then
    echo "no-job"; return 0
  fi

  if echo "$body" | grep -qE "^[[:space:]]*$REQUEST_JOB_MARKER[[:space:]]*\$"; then
    # A standalone copy, or the source's own reusable file: the job is right there.
    has_job="yes"
    used_ref=""
  elif used_ref="$(echo "$body" \
      | sed -nE "s#^[[:space:]]*uses:[[:space:]]*$OWNER/${WORKFLOW_SOURCE_REPOS[0]}/\.github/workflows/ai-review-gate\.yml@([^[:space:]]+)[[:space:]]*\$#\1#p" \
      | head -n 1)" && [[ -n "$used_ref" ]]; then
    has_job="$(reusable_gate_has_request "$used_ref")"
  else
    # Neither the job nor a call to anything that could have it — the pre-#105 standalone gate,
    # or something hand-written. `Review gate` and `Workflows` already say which; this column
    # only reports that no request will ever be made from here.
    echo "no-job"; return 0
  fi

  case "$has_job" in
    no) echo "pending-tag: $used_ref"; return 0 ;;
    \?) echo "?"; return 0 ;;
  esac

  # The job is in place. Now: would the POST it makes be accepted?
  #
  # `role_name`, NOT `permission` (#120). This endpoint returns BOTH, and `permission` is the
  # LEGACY COARSE field: it only ever answers `admin` / `write` / `read` / `none`, so it collapses
  # `triage` — the exact role this SOP grants the reviewer — down to `read`. Reading it made the
  # accepted set unmatchable and the column returned `access: read` for all 36 repositories
  # regardless of the real grant, which #108's weekly audit would have reported as fleet-wide
  # drift on its first run. Measured 2026-09-03 on two repos:
  #     {"permission":"read","role_name":"triage"}
  # `role_name` is the accurate one and is what a human sees in the repository's Access settings.
  set +e
  perm="$(gh api "repos/$repo/collaborators/$REVIEWER_LOGIN/permission" \
    --jq '.role_name // empty' 2>/dev/null)"
  status=$?
  set -e
  if [[ $status -ne 0 ]]; then
    # A 404 here is the ANSWER, not a read failure: GitHub returns it when the user is not a
    # collaborator at all, which is precisely the state that 422s. It is reported as `access:`
    # rather than `?` so it counts as a gap, because it is one.
    echo "access: none"; return 0
  fi
  if [[ -z "$perm" ]]; then
    # The call succeeded and carried no `role_name`. That is a forge that predates the field, not
    # a permission answer — and the legacy `permission` field CANNOT distinguish `triage` from
    # `read`, so falling back to it would produce exactly the wrong verdict this issue is about.
    # Report the ambiguity instead of resolving it wrongly: `?` says "not measured", which is
    # true, where `access: read` would have said something false.
    echo "?"; return 0
  fi
  case " $REVIEWER_OK_ROLES " in
    *" $perm "*) echo "Y" ;;
    *)           echo "access: $perm" ;;
  esac
}

# check_ai_review_sentence <claude-body> <agents-body>  -> Y | stale: <files>
# TEMPLATE CURRENCY. Both bootstrap templates carry the AI-review sentence; a repo retrofitted
# before topic 10 existed has the files but not the stage, and presence alone cannot see that.
AI_REVIEW_MARKER="AI-review stage"
check_ai_review_sentence() {
  local stale=""
  echo "$1" | grep -qF "$AI_REVIEW_MARKER" || stale="CLAUDE.md"
  echo "$2" | grep -qF "$AI_REVIEW_MARKER" || stale="${stale:+$stale }AGENTS.md"
  if [[ -z "$stale" ]]; then echo "Y"; else echo "stale: $stale"; fi
}

# refs_from_body <body>  -> one issue number per line, deduped and sorted
#
# From the first `grep` onward this is character-for-character the pipeline in
# assets/workflows/fixed-on-develop.yml — only the wrapper differs (a function here, an
# assignment there). The audit and the automation must agree on what counts as a reference, or
# the column would report gaps the workflow never had a chance to close, and hide the ones it
# did. Change one, change both.
#
# `Refs #N` only — case-insensitive, optional colon, repeated keywords and comma-continued lists
# (`Refs #36, #25`) included. A bare `#N` is deliberately NOT a reference: PR bodies name other
# PRs in prose constantly, including inside the "Related issues" section. Closing keywords are
# not parsed because the SOP bans them (docs/sop/03-issues-and-labels.md).
refs_from_body() {
  printf '%s\n' "$1" \
    | grep -oiE '(^|[^[:alnum:]])refs:?[[:space:]]*#[0-9]+([[:space:]]*,[[:space:]]*#[0-9]+)*' \
    | grep -oE '#[0-9]+' | tr -d '#' | sort -un || true
}

# check_invariant <repo> <default-branch>  -> Y | gap: #N … | norefs:<n> (PR #M …) | ?
#
# Topic 03: every issue whose fix merged to the integration branch is either labeled
# `fixed-on-develop` or closed. On 2026-08-31 that invariant broke silently in this very repo —
# it held only when an agent ran the merge. A rule nothing measures is a rule nothing keeps, so
# it gets a column.
#
# **Anything other than `Y` is a gap**, including `norefs:` on its own. An earlier draft rendered
# a no-reference merge as `Y · norefs:1` and excluded it from the gap tally as "informational",
# which quietly reinstated the defect this column exists to find: a PR that fixes #52 without
# writing `Refs #52` is invisible to the workflow AND passed the audit, so #52 sat open and
# unlabeled while the summary reported zero gaps. A no-reference merge is not a clean row; it is
# a row a human has to look at. The PR numbers are named so that look-up is one click.
#
# Two GETs, regardless of repo size: the merged PRs, and the open issues that lack the label.
# Anything not in that second list is either closed or already labeled — both of which satisfy
# the invariant — so no per-issue lookup is ever needed.
check_invariant() {
  local repo="$1" base="$2" prs open_unlabeled status
  set +e
  # Records are terminated by RS (0x1e) instead of a newline, and bodies are passed through
  # UNCHANGED — no flattening, no normalization of any kind.
  #
  # An earlier draft replaced every CR/LF with a space so a plain `read` loop could walk the
  # list. That silently changed the parser's language: `Refs` at the end of one line and `#52` at
  # the start of the next is nothing to the workflow, which greps the real multiline body, but
  # became a reference to the audit, which had joined the two. The audit would then report a
  # gap for an issue the workflow never had a chance to label — a false alarm that reads exactly
  # like a real one. Preserving the line breaks is what makes "the same parser" true end to end
  # rather than only from the first `grep` onward.
  prs="$(gh pr list -R "$repo" --state merged --base "$base" --limit "$MERGED_PR_LIMIT" \
          --json number,body \
          --jq '.[] | "\(.number)\t\(.body // "")\u001e"' 2>/dev/null)"
  status=$?
  set -e
  if [[ $status -ne 0 ]]; then echo "?"; return 0; fi
  if [[ -z "$prs" ]]; then echo "Y"; return 0; fi

  set +e
  open_unlabeled="$(gh issue list -R "$repo" --state open --limit 300 --json number,labels \
    --jq "[.[] | select(([.labels[].name] | index(\"$FIXED_LABEL\")) | not) | .number] | join(\",\")" \
    2>/dev/null)"
  status=$?
  set -e
  if [[ $status -ne 0 ]]; then echo "?"; return 0; fi

  local rec num body refs r gaps="" norefs=0 norefs_prs=""
  while IFS= read -r -d $'\036' rec; do
    # jq writes a newline after each record, so every record after the first opens with one.
    # The PR number is the digits before the first tab; reducing it to digits absorbs that
    # leading whitespace without touching the body.
    num="${rec%%$'\t'*}"
    num="${num//[^0-9]/}"
    [[ -n "$num" ]] || continue
    body="${rec#*$'\t'}"

    refs="$(refs_from_body "$body")"
    if [[ -z "$refs" ]]; then
      norefs=$((norefs + 1))
      norefs_prs="${norefs_prs:+$norefs_prs }#$num"
      continue
    fi
    for r in $refs; do
      if csv_has "$open_unlabeled" "$r"; then
        case " $gaps " in
          *" #$r "*) ;;
          *) gaps="${gaps:+$gaps }#$r" ;;
        esac
      fi
    done
  done <<< "$prs"

  local out=""
  [[ -n "$gaps" ]] && out="gap: $gaps"
  if [[ $norefs -gt 0 ]]; then
    out="${out:+$out · }norefs:$norefs (PR $norefs_prs)"
  fi
  echo "${out:-Y}"
}

# ---------------------------------------------------------------------------------------
# Sweep
# ---------------------------------------------------------------------------------------

echo "SOP audit (read-only) — owner: $OWNER" >&2

# `visibility` rides along because the workflow-carrier column cannot be judged without it
# (PR112-001): the same file is correct in a private repo and broken in a public one. It costs
# nothing — the same list call already runs — and it is read from the forge rather than guessed.
REPO_LIST="$(gh repo list "$OWNER" --limit 100 --json name,isArchived,defaultBranchRef,visibility \
  --jq '.[] | select(.isArchived | not) | "\(.name) \(.defaultBranchRef.name // "-") \(.visibility // "-")"')" \
  || die "cannot enumerate repos for $OWNER"

[[ -n "$REPO_LIST" ]] || die "no non-archived repos found for $OWNER"

ROWS=()
GAPS=0
TOTAL=0

while read -r NAME DEFAULT VISIBILITY; do
  [[ -n "$NAME" ]] || continue
  if [[ -n "$ONLY" ]]    && ! csv_has "$ONLY" "$NAME";    then continue; fi
  if [[ -n "$EXCLUDE" ]] &&   csv_has "$EXCLUDE" "$NAME"; then continue; fi

  TOTAL=$((TOTAL + 1))
  REPO="$OWNER/$NAME"
  echo "  auditing $REPO ..." >&2

  if [[ "$DEFAULT" == "-" ]]; then
    # 13 cells, matching the header below. Adding a column without extending this row shifts
    # every later value under the wrong heading and drops the last one (PR102-003).
    ROWS+=("| \`$REPO\` | (empty repo) | ? | ? | ? | ? | N | N | N | N | N | none | no-job | ? |")
    GAPS=$((GAPS + 1))
    continue
  fi

  R_RULES="$(check_rulesets "$REPO")"
  R_LABELS="$(check_labels "$REPO")"
  R_CODEOWNERS="$(check_codeowners "$REPO" "$DEFAULT")"
  R_TMPL="$(check_templates "$REPO" "$DEFAULT")"

  # Fetch the two agent contracts once — both the presence check and the currency check read them.
  CLAUDE_BODY="$(fetch_file "$REPO" "$DEFAULT" "CLAUDE.md")"
  AGENTS_BODY="$(fetch_file "$REPO" "$DEFAULT" "AGENTS.md")"
  R_CLAUDE="$(doc_state "$CLAUDE_BODY")"
  R_AGENTS="$(doc_state "$AGENTS_BODY")"
  R_IGNORE="$(check_gitignore "$REPO" "$DEFAULT")"
  R_AIREV="$(check_ai_review_sentence "$CLAUDE_BODY" "$AGENTS_BODY")"
  R_GATE="$(check_review_gate "$REPO" "$DEFAULT")"
  R_WFMODE="$(check_workflow_mode "$REPO" "$DEFAULT" "$VISIBILITY")"
  R_REVIEWER="$(check_reviewer "$REPO" "$DEFAULT")"
  R_INV="$(check_invariant "$REPO" "$DEFAULT")"

  # The invariant column is treated like every other: anything other than `Y` is a gap. That
  # includes `norefs:` on its own — the whole point of issue #51 is that the no-`Refs` path is
  # invisible to the workflow, so an audit that let it pass silently would be measuring the easy
  # half of the rule. The cost is that a repo with old pre-convention merges reads as a gap until
  # someone looks; that is the correct direction to be wrong in.
  if [[ "$R_RULES" != "Y" || "$R_LABELS" != "Y" || "$R_CODEOWNERS" != "Y" \
     || ( "$R_TMPL" != "inherited" && "$R_TMPL" != "source" ) \
     || "$R_CLAUDE" != "Y" || "$R_AGENTS" != "Y" \
     || "$R_IGNORE" != "Y" || "$R_AIREV" != "Y" || "$R_GATE" != "Y" \
     || ( "$R_WFMODE" != "stub" && "$R_WFMODE" != "copy" && "$R_WFMODE" != "source" ) \
     || "$R_REVIEWER" != "Y" \
     || "$R_INV" != "Y" ]]; then
    GAPS=$((GAPS + 1))
  fi

  ROWS+=("| \`$REPO\` | \`$DEFAULT\` | $R_RULES | $R_LABELS | $R_CODEOWNERS | $R_TMPL | $R_CLAUDE | $R_AGENTS | $R_IGNORE | $R_AIREV | $R_GATE | $R_WFMODE | $R_REVIEWER | $R_INV |")
done <<< "$REPO_LIST"

render() {
  echo "# SOP audit — \`$OWNER\`"
  echo
  echo "Read-only verification produced by \`scripts/sop-audit.sh\` on $(date '+%Y-%m-%d %H:%M %Z')."
  echo "Repos audited: $TOTAL · rows with at least one gap: $GAPS."
  echo
  echo "| Repo | Default branch | Rulesets | Labels | \`CODEOWNERS\` | Templates | \`CLAUDE.md\` | \`AGENTS.md\` | \`.gitignore\` | AI-review | Review gate | Workflows | Reviewer | Invariant |"
  echo "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|"
  for r in "${ROWS[@]}"; do echo "$r"; done
  echo
  echo "Legend — **Rulesets:** the rulesets are read IN FULL and checked against the JSON of record"
  echo "in \`docs/sop/09-roles-and-permissions.md\`; a matching name proves nothing on its own."
  echo "\`repos/<repo>/rulesets\` returns **both layers** under the same two names, so each verdict"
  echo "is tagged with the layer it came from — \`@org\` (\`source_type: Organization\`) or \`@repo\`"
  echo "(\`source_type: Repository\`) — and the column names the state the repo is in:"
  echo "\`repo-only\` the per-repo pair alone (topic 09 state (b)) · \`both-layers\` both pairs in"
  echo "force at once, the **transitional** state between them, never green · \`org-only\` the org"
  echo "layer alone (topic 09 state (c), the **target**)."
  echo "\`Y\` **\`org-only\`** AND both \`sop-main\` and \`sop-develop\` are \`active\`, scoped to **exactly**"
  echo "their own branch with no exclusions, and carry \`deletion\`, \`non_fast_forward\`, and a"
  echo "\`pull_request\` rule with the documented approvals / code-owner requirement / sole merge"
  echo "method, behind **exactly one** documented bypass actor in \`pull_request\` mode ·"
  echo "\`procedural\` neither ruleset is there, so nothing is"
  echo "enforced · \`partial:<name>@<layer>\` only that one of the pair is on that layer ·"
  echo "\`misconfigured:<name>@<layer>\` it is there and"
  echo "it is **wrong** — the specific deviations were printed to stderr by the run that produced"
  echo "this table, so re-run the audit to see them · \`nogate:<name>@<layer>\` that ruleset is otherwise"
  echo "correct but requires no status check, so the AI-review gate is **not enforced** on it; that is the"
  echo "expected state until the workflow is installed (requiring the check first blocks every"
  echo "merge on a check that never reports), and it is still a row to act on, not a clean one ·"
  echo "\`?:<name>@<layer>\` that ruleset's detail could not be read, so its contents are **unknown** — this"
  echo "is not a claim that it is wrong · \`?\` the rulesets endpoint itself is not readable (needs"
  echo "admin). Values combine with \` · \`."
  echo "**\`CODEOWNERS\`:** \`Y\` the repo carries its own \`.github/CODEOWNERS\`. GitHub never"
  echo "inherits that file, so an \`N\` means the repo has **no code owners at all** and"
  echo "\`sop-main\`'s code-owner requirement can be satisfied by nobody. The issue forms and the"
  echo "PR template are **not** checked here: they are inherited from \`wolfpackdata/.github\`, so a"
  echo "repo carrying none of them is correct — the **Templates** column is where they are measured,"
  echo "and it asks the opposite question."
  echo "**Templates:** which way round they are. \`inherited\` no local issue-template folder and no"
  echo "local PR template, so GitHub serves this repo the org defaults from \`<owner>/.github\` ·"
  echo "\`shadowing: <paths>\` local copies are present and **suppress the org defaults entirely**, so"
  echo "contributors see whatever those files say, however stale · \`source\` one of the repos whose"
  echo "copies ARE the canonical set, **and still holds them** · \`source: missing <paths>\` a source repo"
  echo "that has LOST part of the canonical set, which is how the org's forms would empty everywhere at"
  echo "once · \`?\` the repo's contents could not be read, so nothing was established either way — this"
  echo "column never reports an unreadable repo as clean. **Only \`inherited\` and \`source\` are clean.** Every repo reads"
  echo "\`shadowing:\` until the byte-identical fan-out removes its copies, so this column is that"
  echo "sweep's progress meter (\`docs/sop/07-sop-cross-links.md\`). Root and \`docs/\` copies are legal"
  echo "for GitHub but are not scanned; nothing in this fleet puts them there."
  echo "**CLAUDE.md / AGENTS.md:** \`Y\` present · \`N\` absent · \`flagged\` present"
  echo "but still carrying a \`<REQUIRED …>\` placeholder. **\`.gitignore\`:** \`Y\` the repo ignores"
  echo "\`.code-review-runs/\`, so a review run leaves nothing to commit. **AI-review:** template"
  echo "currency — \`Y\` both agent contracts carry the AI-review sentence, \`stale: <files>\` names"
  echo "the ones written before the review stage existed. **Review gate:** \`Y\` the repo carries"
  echo "\`.github/workflows/ai-review-gate.yml\` — **installed**, which is only half the gate. Whether"
  echo "the check is also *required* is the Rulesets column's \`nogate:<name>\`: read the two together, and"
  echo "install the workflow before requiring the check, never the other way round."
  echo "**Workflows:** WHICH CARRIER the repo is on, compared against the templates in THIS"
  echo "checkout as normalized bytes (#105) — \`stub\` the caller stubs from \`assets/workflows/\`,"
  echo "pinned \`@workflows-v1\`, which is what a PRIVATE repo should read · \`copy\` the standalone"
  echo "copies from \`assets/workflows-local/\`, the forced shape for the three PUBLIC repos, which"
  echo "cannot resolve a reusable workflow in a private one at all (recommendation J,"
  echo "\`docs/sop/10-ai-review.md\`) · \`source\` this is \`wp-github-sop\` and all four of its files —"
  echo "two reusable workflows, two local-path callers — were verified present, not inferred from the"
  echo "name · \`source-broken: <f>\` one of those four is missing or malformed ·"
  echo "\`mismatch: <shape>/<visibility>\` a legitimate shape in the WRONG repo — a stub in a public"
  echo "repo is a workflow that cannot start, and a standalone copy in a private repo is a second"
  echo "copy of the logic nothing keeps current · \`unswept: <f>\` a STANDALONE workflow that is not the current"
  echo "standalone template — the pre-#105 full copy, working and not converted yet, which is what"
  echo "every repo reads until the fan-out sweep runs · \`drift: <f>\` a file that CALLS the source"
  echo "repo and still does not equal the stub template — a swept repo running its own edition of"
  echo "the caller, which presence alone can never see · \`partial: <f>\` one of the two is missing ·"
  echo "\`mixed:\` one stub and one copy · \`none\` neither is present. **Only \`stub\`, \`copy\` and"
  echo "\`source\` are clean**, and the visibility test is applied here rather than left to the reader."
  echo "\`unswept:\`, \`drift:\` and \`mismatch:\` are three different words for three different facts,"
  echo "on purpose — collapsing them would make the whole fleet read broken on the day the stubs land"
  echo "and bury the rows that are."
  echo "**Reviewer:** whether labelling a PR here actually REACHES the reviewer (#116), which is"
  echo "two facts and needs both — the gate the repo RUNS carries the \`request-review\` job, and"
  echo "\`main-wolfpack\` holds at least \`triage\` so the request does not 422. Fact one is followed"
  echo "THROUGH the carrier, never guessed from the installed file: a caller stub has no jobs in"
  echo "it at all, so the \`uses:\` ref is read off the stub and the reusable gate is fetched AT"
  echo "THAT REF. \`Y\` both hold · \`pending-tag: <ref>\` the repo calls the source at a ref whose"
  echo "gate has no request job yet — the label gates and does not assign, which is the whole"
  echo "fleet's state between the merge of #116 and the Admin moving \`workflows-v1\`, and it"
  echo "clears for every repo at once when the tag moves · \`no-job\` the installed workflow"
  echo "neither carries the job nor calls anything that could · \`access: <perm>\` the job is there"
  echo "and the reviewer is at \`<perm>\` instead of \`triage\` or better, so every request 422s at"
  echo "the moment of labelling, in a run log nobody reads · \`?\` a half could not be read."
  echo "**Only \`Y\` is clean**, and this column is deliberately NOT folded into \`Review gate\`:"
  echo "that one says the gate is installed, this one says the request will be made, and a merged"
  echo "verdict would hide which half is missing — the same reason \`nogate:\` lives in"
  echo "\`Rulesets\`."
  echo "**Invariant:** topic 03's \`fixed-on-develop\` rule, measured over the last"
  echo "$MERGED_PR_LIMIT merged PRs into the default branch — \`Y\` every issue they \`Refs\` is closed or"
  echo "labeled · \`gap: #N\` an issue whose fix is already merged is still open and still unlabeled,"
  echo "the exact 2026-08-31 failure · \`norefs:<n> (PR #M …)\` merged PRs carrying no \`Refs\` line,"
  echo "which \`.github/workflows/fixed-on-develop.yml\` cannot see at all. **Only \`Y\` is clean —"
  echo "\`norefs:\` counts as a gap too**, because a PR that fixed something without saying so leaves"
  echo "an issue open and unlabeled that nothing else will ever notice. Open the named PRs, and"
  echo "either label what they fixed or confirm they fixed no issue."
  echo
  echo "**Any \`N\`, \`missing:\`, \`shadowing:\`, \`flagged\`, \`stale:\`, \`procedural\`, \`misconfigured:\`, or"
  echo "\`nogate:\` is a"
  echo "follow-up, not a silent skip** (D-5.6). Fix \`CODEOWNERS\`/labels/docs with"
  echo "\`scripts/retrofit-repo.sh\`; fix rulesets by re-running \`scripts/bootstrap-org-rulesets.sh\`,"
  echo "which reconciles an existing ruleset in place rather than duplicating it."
  echo
  echo "**The \`.gitignore\` column is not fixed by a sweep.** Per ruling R-0.4 the Admin adds"
  echo "\`.code-review-runs/\` one repo at a time; \`retrofit-repo.sh\` appends it only when it is"
  echo "already touching a repo, never as a standalone reason to open a PR. This column is how"
  echo "that rollout is measured rather than remembered."
}

render
if [[ "$OUT" != "-" ]]; then
  render > "$OUT"
  echo >&2
  echo "Written to: $OUT" >&2
fi
