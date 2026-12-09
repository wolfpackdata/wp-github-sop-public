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
#   scripts/sop-audit.sh --self-test                          # the pure checks, no network
#
# Options:
#   --owner <owner>   GitHub owner to enumerate. Default: wolfpackdata.
#   --only a,b,c      only these repo names (bare names, not owner/repo).
#   --exclude a,b,c   skip these repo names.
#   --out <file>      ALSO write the Markdown table to <file>. Default `-`: stdout only. This
#                     script creates no file unless you name one.
#   --self-test       run the marker checks against fixtures and exit. No API call, no file
#                     written. Exists because #133's defect was invisible to every other test:
#                     the logic was right and the pipeline under it was not.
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
#               `bypass_mode` of `always` or an empty list. · Where the gate rule is present, its
#               `do_not_enforce_on_create` is `true` (#156): `false` re-evaluates the check on the
#               CREATION of `main` / `develop`, which on a brand-new repo no workflow can ever
#               have satisfied, so the first push is rejected and the repo cannot be bootstrapped
#               under org rulesets at all. Reported as `on_create=false (want true — #156)`.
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
#   labels      `Y` when all eight SOP labels exist, else the missing ones. The set is
#               `SOP_LABELS` below, which mirrors scripts/bootstrap-labels.sh (#152).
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
#   invariant   Topic 03's invariant, measured instead of assumed. WHAT IT MEASURES, precisely:
#               over the last 30 merged PRs into the default branch, the issues each one
#               DELIVERS — its `Delivers: #N` lines when it carries any, else its head branch's
#               number under `prefix/N-slug` (topic 03, "What a merged PR delivers"; #197, the
#               Admin's ruling on #142, 2026-10-22) — that are neither labeled `fixed-on-develop`
#               nor closed. `Refs #N` is a citation and is not read: a PR that CITES, DEFERS or
#               FILES an issue no longer reads here like one that fixed it.
#               `.github/workflows/fixed-on-develop.yml` labels exactly that same set, so this
#               column and the automation agree BY CONSTRUCTION (#51). Before 2026-10-22 both
#               keyed on `Refs #N`; #137 records what that cost, and the long-lived references it
#               produced are accepted BY NAME in `scripts/sop-invariant-accepted.txt` — the record
#               of the past, expected to go stale and shrink — which `scripts/sop-drift.sh` reads
#               when it judges. This script never reads it: it measures, the classifier judges.
#               Reports `gap: #N …` for any delivered issue still OPEN and still UNLABELED,
#               plus `nodeliv:<count> (PR #M …)` for merged PRs that deliver nothing (unnumbered
#               branch and no `Delivers:` line). **Only `Y` is clean.** A no-delivery merge is a
#               gap too, not a footnote: the workflow labels nothing for such a PR, so if it fixed
#               an issue, that issue is sitting open and unlabeled right now and nothing else
#               will ever notice.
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

SELF_TEST="false"

die() { echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner)   [[ -n "${2:-}" ]] || die "--owner needs a value";   OWNER="$2"; shift 2 ;;
    --only)    [[ -n "${2:-}" ]] || die "--only needs a value";    ONLY="$2"; shift 2 ;;
    --exclude) [[ -n "${2:-}" ]] || die "--exclude needs a value"; EXCLUDE="$2"; shift 2 ;;
    --out)     [[ -n "${2:-}" ]] || die "--out needs a value";     OUT="$2"; shift 2 ;;
    --self-test) SELF_TEST="true"; shift ;;
    -h|--help) sed -n '21,36p' "$0" | sed 's/^#\{0,1\} \{0,1\}//'; exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done

# The self-test touches no forge, so it must not require a credential to run.
[[ "$SELF_TEST" == "true" ]] || command -v gh >/dev/null 2>&1 || die "gh is not on PATH"

# WHAT GOVERNS MEMBERSHIP (#152): this array is EXACTLY the label set scripts/bootstrap-labels.sh
# creates, its three default classification labels plus its custom labels, and that script follows
# the topic 03 table (docs/sop/03-issues-and-labels.md, "Custom labels — create-if-missing
# summary"). A label added to topic 03 and the bootstrap script is added here in the same change.
# Otherwise the audit certifies `Y` on a repo that cannot carry it, which is how `sop-fanout` (the
# fan-out PR's marker since v1.3.0) went unaudited until #152.
#
# Deliberately NOT audited: `sop-drift`. It is not part of the fleet baseline. The weekly
# `.github/workflows/sop-audit.yml` creates it on demand, create-if-missing, in wp-github-sop
# alone, where the one drift issue lives. A fleet repo never needs it, so requiring it would turn
# every row red.
SOP_LABELS=(bug enhancement documentation critical fixed-on-develop codex-review needs-ai-review sop-fanout)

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

# One detail GET per ruleset, flattened by jq to eleven SPACE-separated fields:
#
#   enforcement · ref includes · ref excludes · rule types · approvals · code-owner ·
#   merge methods · bypass actors · gate-context-required (true/false) · number of
#   required checks · on-create exemption (`do_not_enforce_on_create`: true/false, or `-`
#   when there is no status-check rule to carry it)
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
    ($sc | length | tostring),
    (($r | map(select(.type=="required_status_checks")) | first
        | .parameters.do_not_enforce_on_create) | s)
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
  local enf refs excl types appr codeowner merges bypass gate nchecks oncreate bad="" b
  read -r enf refs excl types appr codeowner merges bypass gate nchecks oncreate <<< "$6"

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

  # The create-time exemption (#156). Only a status-check rule carries it (`-` = no such rule,
  # which is `nogate`'s business, not this check's). With `false` the gate is evaluated on the
  # CREATION of `main` / `develop`, and on a brand-new repo nothing can have reported the context
  # on that commit — so the first push is rejected and the repo cannot be bootstrapped under org
  # rulesets. Topic 09 sends `true`; anything else is a regression to GitHub's default.
  if [[ "$oncreate" != "-" && "$oncreate" != "true" ]]; then
    bad="${bad:+$bad; }on_create=$oncreate (want true — #156)"
  fi

  printf '%s' "$bad"
}

# ruleset_nogate <field-line>  -> 0 when the ruleset requires no status check whatsoever
ruleset_nogate() {
  local enf refs excl types appr codeowner merges bypass gate nchecks oncreate
  read -r enf refs excl types appr codeowner merges bypass gate nchecks oncreate <<< "$1"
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

# --- Transient read failures: retry before reporting `?` (#145) ----------------------------
#
# Since #129 an unreadable file or endpoint is `?`, never a false `N`, and that stays true. But a
# fleet run makes hundreds of reads, and every run since showed one or two `?` cells on different
# repos that read cleanly on an immediate `--only <repo>` re-run: transient API failures, not
# drift. Each one counted against the row and could hold the drift issue open.
#
# So every `gh` call in this script goes through `gh_read`, which re-runs a FAILED read up to
# SOP_AUDIT_READ_ATTEMPTS times in total (default 3), sleeping SOP_AUDIT_READ_BACKOFF × attempt
# seconds between tries (default 2, so 2 s then 4 s). Only a failure is retried, and never a
# 404: a confirmed 404 is the ANSWER (absent), and retrying it would only slow the run down.
# After the last attempt the original exit status and stderr pass through unchanged, so every
# caller's own reading of them (`(HTTP 404)` → absent, anything else → `?`) works exactly as it
# did. Each read that needed a retry is logged to the run log (stderr), with its retry count and
# whether it recovered, and the sweep prints the run's total at the end.
#
# The script is read-only — every call is a GET — so re-running any of them is safe. The retry
# log goes to fd 3, a copy of stderr, because callers such as `probe_path` capture the read's
# own stderr (`2>&1`) to look for the HTTP code, and a log line there would corrupt it.
SOP_AUDIT_READ_ATTEMPTS="${SOP_AUDIT_READ_ATTEMPTS:-3}"
SOP_AUDIT_READ_BACKOFF="${SOP_AUDIT_READ_BACKOFF:-2}"
GH_RETRY_TALLY=""   # set by the sweep to a temp file: one line per retried read
exec 3>&2

# _gh_backend — the real CLI. A seam, so `--self-test` can stand in a shim without a network.
_gh_backend() { command gh "$@"; }

# gh_read <gh args...> — `gh "$@"`, retried on a transient failure as described above.
gh_read() {
  local attempt=1 out status err had_e=0 what="$1 ${2:-}" a prev=""
  for a in "$@"; do [[ "$prev" == "-R" ]] && what+=" -R $a"; prev="$a"; done
  [[ $- == *e* ]] && had_e=1
  set +e
  err="$(mktemp)"
  while :; do
    out="$(_gh_backend "$@" 2>"$err")"
    status=$?
    if [[ $status -eq 0 ]] || grep -qF '(HTTP 404)' "$err" \
       || (( attempt >= SOP_AUDIT_READ_ATTEMPTS )); then
      break
    fi
    sleep $(( SOP_AUDIT_READ_BACKOFF * attempt ))
    attempt=$((attempt + 1))
  done
  if (( attempt > 1 )); then
    local retries=$((attempt - 1)) result="recovered"
    [[ $status -eq 0 ]] || result="still unreadable — reported as ?"
    printf '    read retried %d time(s), %s: gh %s\n' "$retries" "$result" "$what" >&3
    [[ -n "$GH_RETRY_TALLY" ]] && printf '%d %s\n' "$retries" "$status" >> "$GH_RETRY_TALLY"
  fi
  cat "$err" >&2
  rm -f "$err"
  [[ -n "$out" ]] && printf '%s\n' "$out"
  (( had_e )) && set -e
  return "$status"
}

# Every call site below says `gh`; this makes each of them a retried read without editing them.
gh() { gh_read "$@"; }

# probe_path <repo> <ref> <path>  -> prints `yes` | `no` | `err`, and never conflates them.
#
# TRI-STATE, AND THAT IS THE WHOLE POINT (PR102-002, #128). The boolean this replaced returned
# false for a 404 and for a 403, a rate limit, or a dropped connection alike, and every caller
# then had to decide which of those it had. The templates column is the place where "no" is the
# CLEAN answer, so there the conflation failed OPEN: a repo whose contents could not be read was
# reported as `inherited`, asserting an inheritance nobody established. `CODEOWNERS` is the place
# where "no" is the GAP, so there it failed the other way — `missing:` on a repo that has the
# file. Both are the same defect and both are wrong: only a confirmed 404 means absent, anything
# else is `err`, and `err` becomes `?` in the table (#128).
#
# It also answers for a DIRECTORY, which a `--jq .path` probe cannot: the contents endpoint
# returns an ARRAY for one, so `--jq .path` errors and a fully populated folder reads as absent.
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

# check_codeowners <repo> <ref>  -> Y | missing: <files> | ?
#
# `?` on an unreadable probe, never `missing:` (#128): "the API would not answer" and "the repo
# has no code owners" are different facts, and reporting the first as the second files a drift
# row against a repo that is fine.
check_codeowners() {
  local repo="$1" ref="$2" missing="" p r
  for p in "${CONFIG_PATHS[@]}"; do
    r="$(probe_path "$repo" "$ref" "$p")"
    [[ "$r" == "err" ]] && { echo "?"; return 0; }
    [[ "$r" == "yes" ]] || missing="${missing:+$missing }$(basename "$p")"
  done
  if [[ -z "$missing" ]]; then echo "Y"; else echo "missing: $missing"; fi
}

# fetch_file <repo> <ref> <path>
#   stdout: the raw file (empty when the file is absent, or when it could not be read)
#   exit:   0 = read it · 1 = MEASURED ABSENCE (a 404 from the forge) · 2 = COULD NOT READ
#
# TRI-STATE, FOR THE SAME REASON `probe_path` IS (#128). This used to `return 0` always and hand
# back an empty body for a 404, a 403, a rate limit, a 502 and a dropped connection alike, so
# every caller below turned "we could not check" into "it is not there" — an `N`, in a table
# whose whole contract is that `N` is a measurement. It bit for real: two of five audit runs on
# 2026-09-04 reported this very repo's `Review gate` as `N` while
# `.github/workflows/ai-review-gate.yml` was present and matching on `develop` throughout, purely
# because the Contents call failed that minute. A false `N` on a green fleet is worse than a `?`:
# `?` sends a reader to re-run the audit, `N` sends them to fix a file that is already correct.
#
# The distinguisher is the HTTP code `gh` prints on stderr (`gh: Not Found (HTTP 404)`), read the
# same way `probe_path` reads it. Anything without a 404 in it — including a transport error that
# never reached GitHub and so has no code at all — is `could not read`.
FETCH_ABSENT=1
FETCH_UNREADABLE=2
fetch_file() {
  local body status err
  set +e
  err="$(mktemp)"
  body="$(gh api "repos/$1/contents/$3?ref=$2" -H "Accept: application/vnd.github.raw" 2>"$err")"
  status=$?
  set -e
  if [[ $status -eq 0 ]]; then
    rm -f "$err"
    printf '%s' "$body"
    return 0
  fi
  if grep -qF '(HTTP 404)' "$err"; then
    rm -f "$err"
    return "$FETCH_ABSENT"
  fi
  rm -f "$err"
  return "$FETCH_UNREADABLE"
}

# WHY NO BODY IS PIPED INTO `grep -q` ANYWHERE BELOW (#133)
#
# Every check from here down asks the same shape of question: does this file's text contain this
# marker? The obvious way to ask it is `echo "$body" | grep -q …`, and that is what this script
# did until #133. It is wrong, and it is wrong in the worst available way — intermittently, in
# the direction of a finding that is not there.
#
# `grep -q` exits the instant it matches. When the body is larger than the OS pipe buffer
# (64 KiB on Linux and on Git Bash) `echo` cannot finish its write before that happens: `grep`
# matches an early line, exits, and `echo`'s next write hits a closed pipe and dies with
# `SIGPIPE`, exit 141. This script runs under `set -euo pipefail`, so 141 becomes the PIPELINE's
# status, the `||` fires, and a marker that WAS found is recorded as missing. Whether the race is
# lost depends on scheduling, so the same repository audits `Y` on one run and `stale:` on the
# next with nothing changed in between:
#
#     $ B="$(cat wp-website-CLAUDE.md)"        # 66 199 bytes, marker on line 15
#     $ for i in $(seq 1 10); do ( set -euo pipefail; echo "$B" | grep -qF "AI-review stage" ); #         echo -n "$? "; done
#     0 0 0 141 141 0 0 141 141 0
#
# That is a false finding on a green fleet, which #128 already established is worse than a
# missing one: it sends a reader to fix a file that is already correct. So:
#
#   * a FIXED string is tested with bash's own `[[ "$body" == *"$marker"* ]]` — no subprocess,
#     no pipe, nothing to break;
#   * a PATTERN is tested with `grep -qE … <<<"$body"` — a here-string, which bash backs with a
#     temp file (or with a write that always completes), never with a pipe the reader can close
#     early.
#
# `--self-test` asserts this over a body deliberately larger than the pipe buffer, many times, so
# a future rewrite that reintroduces the pipeline fails there instead of in a fleet audit. Only
# `wp-website`'s `CLAUDE.md` exceeds 64 KiB in the fleet today; the workflow files are at 41 KiB
# and rising, and a check that is correct only while its input stays small is not a check.

# doc_state <body> <fetch status>  -> Y | N | flagged | ?
#
# The status is not optional and not a nicety: without it an unreadable `CLAUDE.md` renders as
# `N`, which is the same false measurement #128 is about.
doc_state() {
  local body="$1" fetch_status="${2:-0}"
  if [[ "$fetch_status" == "$FETCH_UNREADABLE" ]]; then echo "?"; return 0; fi
  if [[ -z "$body" ]]; then echo "N"; return 0; fi
  # A bash pattern test, not a pipeline: see "WHY NO BODY IS PIPED INTO grep -q" (#133).
  if [[ "$body" == *"<REQUIRED"* ]]; then echo "flagged"; else echo "Y"; fi
}

# check_gitignore <repo> <ref>  -> Y | N | ?
# Y when the default branch ignores `.code-review-runs/` (docs/sop/10-ai-review.md). Rolled
# out one repo at a time by the Admin (R-0.4) — this column measures that, nothing sweeps it.
# `?` when the file could not be read at all (#128) — `N` is reserved for a file that is absent
# or that does not carry the entry.
check_gitignore() {
  local body status=0
  body="$(fetch_file "$1" "$2" ".gitignore")" || status=$?
  [[ $status -eq $FETCH_UNREADABLE ]] && { echo "?"; return 0; }
  if [[ -n "$body" ]] \
    && grep -qE '^[[:space:]]*\.code-review-runs/?[[:space:]]*$' <<<"$body"; then
    echo "Y"
  else
    echo "N"
  fi
}

# check_review_gate <repo> <ref>  -> Y | N | ?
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
# `?` WHEN THE FILE COULD NOT BE READ (#128). `N` here means "the gate is not installed", which
# is a drift row someone has to act on; a transient Contents-API failure is not that, and this
# column reported it as that twice in five runs on 2026-09-04.
check_review_gate() {
  local body status=0
  body="$(fetch_file "$1" "$2" ".github/workflows/ai-review-gate.yml")" || status=$?
  [[ $status -eq $FETCH_UNREADABLE ]] && { echo "?"; return 0; }
  if [[ -n "$body" ]] \
    && grep -qE 'needs-ai-review|ai-review-gate\.yml@' <<<"$body"; then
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
  local repo="$1" ref="$2" vis="$3" name path body tpl_stub tpl_copy fstat
  local seen="" missing="" drift="" unswept="" modes="" bad=""

  vis="$(printf '%s' "$vis" | tr 'A-Z' 'a-z')"

  # --- the source repo: verify the four files, never infer from the name --------------
  case " ${WORKFLOW_SOURCE_REPOS[*]} " in
    *" ${repo##*/} "*)
      for name in "${WORKFLOW_NAMES[@]}"; do
        fstat=0
        body="$(fetch_file "$repo" "$ref" ".github/workflows/$name.yml")" || fstat=$?
        [[ $fstat -eq $FETCH_UNREADABLE ]] && { echo "?"; return 0; }
        if [[ -z "$body" ]] || ! grep -qE '^[[:space:]]*workflow_call:' <<<"$body"; then
          bad="${bad:+$bad }$name.yml"
        fi
        fstat=0
        body="$(fetch_file "$repo" "$ref" ".github/workflows/$name-source.yml")" || fstat=$?
        [[ $fstat -eq $FETCH_UNREADABLE ]] && { echo "?"; return 0; }
        if [[ -z "$body" ]] \
          || ! grep -qE "^[[:space:]]*uses:[[:space:]]*\./\.github/workflows/$name\.yml[[:space:]]*\$" <<<"$body"; then
          bad="${bad:+$bad }$name-source.yml"
        fi
      done
      if [[ -n "$bad" ]]; then echo "source-broken: $bad"; else echo "source"; fi
      return 0 ;;
  esac

  for name in "${WORKFLOW_NAMES[@]}"; do
    path=".github/workflows/$name.yml"
    fstat=0
    body="$(fetch_file "$repo" "$ref" "$path")" || fstat=$?
    # Unreadable is not `missing:` and not `none` (#128): both of those are verdicts about the
    # repo, and this is a verdict about the connection. `?` is drift in sop-drift.sh, so the row
    # is still reported — it just says the true thing.
    [[ $fstat -eq $FETCH_UNREADABLE ]] && { echo "?"; return 0; }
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
    elif grep -qE '^[[:space:]]*uses:[[:space:]]*wolfpackdata/wp-github-sop-public/\.github/workflows/' <<<"$body"; then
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
  local ref="$1" body verdict memo status=0
  # One file per ref. Anything outside the safe set becomes `_` so a ref like `refs/heads/x`
  # cannot address a path of its own; refs are read off checked-in stub files, but a cache key
  # that can contain a slash is a bug waiting for the first branch-pinned stub.
  memo="$REVIEWER_REF_MEMO_DIR/${ref//[^A-Za-z0-9._-]/_}"
  if [[ -f "$memo" ]]; then
    cat "$memo"
    return 0
  fi

  body="$(fetch_file "$OWNER/${WORKFLOW_SOURCE_REPOS[0]}" "$ref" ".github/workflows/ai-review-gate.yml")" \
    || status=$?
  # Absent at that ref and unreadable at that ref are BOTH `?` here, and deliberately so: a stub
  # pinned to a ref where the gate is not present is a ref nobody can vouch for, not a measured
  # "this gate makes no request". The memo caches the verdict, not the reason (#128).
  if [[ $status -ne 0 || -z "$body" ]]; then
    verdict="?"
  elif grep -qE "^[[:space:]]*$REQUEST_JOB_MARKER[[:space:]]*\$" <<<"$body"; then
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
  local repo="$1" ref="$2" body used_ref has_job perm status fstat=0

  body="$(fetch_file "$repo" "$ref" ".github/workflows/ai-review-gate.yml")" || fstat=$?
  # `no-job` is a measurement — "nothing in this repo will ever request the review" — and since
  # #128 it is only ever reached from a measured absence. An unreadable gate is `?` (#128).
  if [[ $fstat -eq $FETCH_UNREADABLE ]]; then
    echo "?"; return 0
  fi
  if [[ -z "$body" ]]; then
    echo "no-job"; return 0
  fi

  if grep -qE "^[[:space:]]*$REQUEST_JOB_MARKER[[:space:]]*\$" <<<"$body"; then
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

# check_ai_review_sentence <claude-body> <agents-body> [<claude fetch status> <agents fetch status>]
#   -> Y | stale: <files> | ?
# TEMPLATE CURRENCY. Both bootstrap templates carry the AI-review sentence; a repo retrofitted
# before topic 10 existed has the files but not the stage, and presence alone cannot see that.
# `stale:` says the file WAS READ and does not carry the sentence. A file that could not be read
# carries nothing either, and grepping it would report exactly the same string for a completely
# different fact — so the fetch statuses come in and produce `?` instead (#128).
AI_REVIEW_MARKER="AI-review stage"
check_ai_review_sentence() {
  local stale="" cstat="${3:-0}" astat="${4:-0}"
  if [[ "$cstat" == "$FETCH_UNREADABLE" || "$astat" == "$FETCH_UNREADABLE" ]]; then
    echo "?"; return 0
  fi
  [[ "$1" == *"$AI_REVIEW_MARKER"* ]] || stale="CLAUDE.md"
  [[ "$2" == *"$AI_REVIEW_MARKER"* ]] || stale="${stale:+$stale }AGENTS.md"
  if [[ -z "$stale" ]]; then echo "Y"; else echo "stale: $stale"; fi
}

# delivered_from_pr <head_ref> <body>  -> one issue number per line, deduped and sorted
#
# (It replaced `refs_from_body`, the pre-2026-10-22 parser that read every `Refs #N`.)
#
# The VISIBLE, MARKED and BRANCH_N pipelines and the `${MARKED:-$BRANCH_N}` choice are
# character-for-character the step script in .github/workflows/fixed-on-develop.yml (and its
# byte-identical public copy, assets/workflows-local/fixed-on-develop.yml) — only the wrapper
# differs (a function here that binds its positional arguments to the same PR_HEAD_REF / PR_BODY
# names the workflow reads from its env). The audit and the automation must agree on what a PR
# delivered, or the column would report gaps the workflow never had a chance to close, and hide
# the ones it did (#51). Change one, change both; the self-test compares the whole block,
# leading whitespace aside, against the workflow's.
#
# The rule (topic 03, "What a merged PR delivers"; #197, the Admin's ruling on #142):
#   1. `Delivers: #N[, #M…]` lines — a line that STARTS with the keyword (after only whitespace
#      and `-` `*` `>` `_` decoration; `**Delivers:**` counts), case-insensitive, colon optional,
#      multiple lines union — are the COMPLETE delivered set whenever at least one names an
#      issue; the branch is not added. Fenced code blocks and HTML comments are stripped first;
#      fences follow CommonMark (block-quoted and up-to-3-space-indented fences count, and a
#      fence closes only on the same character repeated at least as long — PR198-001).
#   2. Otherwise the head branch's number under `prefix/N-slug` (`^[A-Za-z]+/([0-9]+)(-|$)`).
# `Refs #N` and a bare `#N` deliver nothing — `Refs` is a citation. Closing keywords are not
# parsed because the SOP bans them; a cross-repo `owner/repo#N` never matches.
delivered_from_pr() {
  local PR_HEAD_REF="$1" PR_BODY="$2" VISIBLE MARKED BRANCH_N
  VISIBLE="$(printf '%s\n' "$PR_BODY" | tr -d '\r' | awk '
    { t = $0; while (sub(/^ ? ? ?> ?/, "", t)) {}; sub(/^ ? ? ?/, "", t) }
    f { m = t; sub(/[ \t]+$/, "", m)
        if (substr(m, 1, 1) == fc && length(m) >= n && (m ~ /^`+$/ || m ~ /^~+$/)) f = 0
        next }
    !c && match(t, /^(```+|~~~+)/) && !(substr(t, 1, 1) == "`" && index(substr(t, RLENGTH + 1), "`")) {
        fc = substr(t, 1, 1); n = RLENGTH; f = 1; next }
    { o = ""; s = $0
      while (s != "") {
        if (c) { i = index(s, "-->"); if (!i) s = ""; else { s = substr(s, i + 3); c = 0 } }
        else { i = index(s, "<!--"); if (!i) { o = o s; s = "" } else { o = o substr(s, 1, i - 1); s = substr(s, i + 4); c = 1 } }
      }
      print o }' || true)"
  MARKED="$(printf '%s\n' "$VISIBLE" \
    | grep -oiE '^[[:space:]>*_-]*delivers[*_]*:?[*_]*[[:space:]]*#[0-9]+([[:space:]]*,[[:space:]]*#[0-9]+)*' \
    | grep -oE '#[0-9]+' | tr -d '#' | sort -un || true)"
  BRANCH_N="$(printf '%s\n' "$PR_HEAD_REF" \
    | grep -oE '^[A-Za-z]+/[0-9]+(-|$)' \
    | grep -oE '[0-9]+' | sort -un || true)"
  printf '%s' "${MARKED:-$BRANCH_N}"
}

# check_invariant <repo> <default-branch>  -> Y | gap: #N … | nodeliv:<n> (PR #M …) | ?
#
# Topic 03: every issue whose fix merged to the integration branch is either labeled
# `fixed-on-develop` or closed. On 2026-08-31 that invariant broke silently in this very repo —
# it held only when an agent ran the merge. A rule nothing measures is a rule nothing keeps, so
# it gets a column.
#
# WHAT THIS FUNCTION CAN KNOW is what each merged PR DELIVERED, by the rule in
# `delivered_from_pr`: its `Delivers:` lines, else its head branch's number. That is the same
# language `.github/workflows/fixed-on-develop.yml` speaks, deliberately (#51). Until 2026-10-22
# both read every `Refs #N`, so a PR that cited, deferred or filed an issue read exactly like one
# that fixed it; #137 is the record of the rows that cost, and #197 / the ruling on #142 is why
# `Refs` is no longer read at all. Judging what is left — which gaps are accepted long-lived ones
# from before the ruling — belongs to `scripts/sop-drift.sh` and its
# `sop-invariant-accepted.txt`, on the other side of the measure/judge split. Nothing about that
# list is read here; this function reports what it saw.
#
# **Anything other than `Y` is a gap**, including `nodeliv:` on its own. An earlier draft rendered
# a no-reference merge as `Y · norefs:1` and excluded it from the gap tally as "informational",
# which quietly reinstated the defect this column exists to find: a PR that fixes #52 on an
# unnumbered branch without a `Delivers: #52` line is invisible to the workflow AND would pass the
# audit, so #52 would sit open and unlabeled while the summary reported zero gaps. A no-delivery
# merge is not a clean row; it is a row a human has to look at. The PR numbers are named so that
# look-up is one click.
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
  # list. That silently changed the parser's language: a keyword at the end of one line and `#52`
  # at the start of the next is nothing to the workflow, which greps the real multiline body, but
  # became a match to the audit, which had joined the two. The audit would then report a
  # gap for an issue the workflow never had a chance to label — a false alarm that reads exactly
  # like a real one. Preserving the line breaks is what makes "the same parser" true end to end
  # rather than only from the first `grep` onward.
  #
  # The head branch rides the SAME list call (`headRefName`, the field the workflow reads as
  # `pull_request.head.ref`), so the delivered set costs no per-PR request. It sits between the
  # number and the body; a git ref cannot contain a tab (git-check-ref-format forbids control
  # characters), so the second tab is unambiguously the start of the body.
  prs="$(gh pr list -R "$repo" --state merged --base "$base" --limit "$MERGED_PR_LIMIT" \
          --json number,headRefName,body \
          --jq '.[] | "\(.number)\t\(.headRefName // "")\t\(.body // "")\u001e"' 2>/dev/null)"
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

  local rec num rest head body delivered r gaps="" nodeliv=0 nodeliv_prs=""
  while IFS= read -r -d $'\036' rec; do
    # jq writes a newline after each record, so every record after the first opens with one.
    # The PR number is the digits before the first tab; reducing it to digits absorbs that
    # leading whitespace without touching the body.
    num="${rec%%$'\t'*}"
    num="${num//[^0-9]/}"
    [[ -n "$num" ]] || continue
    rest="${rec#*$'\t'}"
    head="${rest%%$'\t'*}"
    body="${rest#*$'\t'}"

    delivered="$(delivered_from_pr "$head" "$body")"
    if [[ -z "$delivered" ]]; then
      nodeliv=$((nodeliv + 1))
      nodeliv_prs="${nodeliv_prs:+$nodeliv_prs }#$num"
      continue
    fi
    for r in $delivered; do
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
  if [[ $nodeliv -gt 0 ]]; then
    out="${out:+$out · }nodeliv:$nodeliv (PR $nodeliv_prs)"
  fi
  echo "${out:-Y}"
}

# ---------------------------------------------------------------------------------------
# Self-test
# ---------------------------------------------------------------------------------------
#
# Only the checks that are PURE — body in, verdict out. Everything else here talks to the forge
# and belongs to the audit, not to a test. The point of this mode is #133: the marker logic was
# always right, and the pipeline carrying the body into it silently lost a race on any input
# larger than the pipe buffer. No assertion about the logic could see that. These assertions run
# the real functions over a body deliberately built past 64 KiB, enough times that a
# reintroduced pipeline fails here rather than in a fleet audit at 15:00 UTC on a Monday.
#
# Exit 0 all passed · 1 something failed. Calls nothing; writes nothing but the temp files the
# retry cases (2b, #145) use as a call counter, removed before it returns.
run_self_test() {
  local pass=0 fail=0

  ok() { printf 'ok   %s
' "$1"; pass=$((pass + 1)); }
  bad() { printf 'FAIL %s
     want: %s
     got:  %s
' "$1" "$2" "$3" >&2; fail=$((fail + 1)); }
  eq() { # eq <name> <expected> <actual>
    if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1" "$2" "$3"; fi
  }

  # A body far past the 64 KiB pipe buffer whose marker is on the FIRST line — the exact shape
  # that loses the race, because `grep -q` can match and exit while the writer still has ~130 KiB
  # left to push.
  local big filler i
  filler="$(printf 'x%.0s' $(seq 1 200))"
  big="a line carrying the $AI_REVIEW_MARKER sentence"
  for ((i = 0; i < 1000; i++)); do big+=$'
'"$filler"; done
  local big_size=${#big}
  [[ $big_size -gt 65536 ]] || die "self-test fixture is only $big_size bytes; it must exceed the 64 KiB pipe buffer to be meaningful"

  local small_yes="carries the $AI_REVIEW_MARKER sentence"
  local small_no="carries nothing of the sort"

  # 1. The regression itself, asserted 200 times. One run proves nothing about a race.
  local flakes=0 r
  for ((i = 0; i < 200; i++)); do
    r="$(check_ai_review_sentence "$big" "$small_yes")"
    [[ "$r" == "Y" ]] || flakes=$((flakes + 1))
  done
  eq "a >64 KiB CLAUDE.md with the marker on line 1 reads Y, 200 times running" "0" "$flakes"

  flakes=0
  for ((i = 0; i < 200; i++)); do
    r="$(doc_state "$big")"
    [[ "$r" == "Y" ]] || flakes=$((flakes + 1))
  done
  eq "doc_state on a >64 KiB body is stable, 200 times running" "0" "$flakes"

  local big_placeholder="<REQUIRED — supplied by the user>$big"
  flakes=0
  for ((i = 0; i < 200; i++)); do
    r="$(doc_state "$big_placeholder")"
    [[ "$r" == "flagged" ]] || flakes=$((flakes + 1))
  done
  eq "a placeholder early in a >64 KiB body is still flagged, 200 times running" "0" "$flakes"

  # 2. The verdicts themselves, so the fix cannot be "make it always say Y".
  eq "both contracts carry the sentence"          "Y"                        "$(check_ai_review_sentence "$small_yes" "$small_yes")"
  eq "CLAUDE.md alone is missing it"              "stale: CLAUDE.md"         "$(check_ai_review_sentence "$small_no" "$small_yes")"
  eq "AGENTS.md alone is missing it"              "stale: AGENTS.md"         "$(check_ai_review_sentence "$small_yes" "$small_no")"
  eq "both are missing it"                        "stale: CLAUDE.md AGENTS.md" "$(check_ai_review_sentence "$small_no" "$small_no")"
  eq "an unreadable contract is ? and never stale:" "?"                      "$(check_ai_review_sentence "" "$small_yes" "$FETCH_UNREADABLE" 0)"
  eq "an unreadable AGENTS.md is ? too"            "?"                       "$(check_ai_review_sentence "$small_yes" "" 0 "$FETCH_UNREADABLE")"

  eq "an absent doc is N"                          "N"                       "$(doc_state "")"
  eq "an unreadable doc is ?, never N"             "?"                       "$(doc_state "" "$FETCH_UNREADABLE")"
  eq "a present doc is Y"                          "Y"                       "$(doc_state "$small_yes")"
  eq "a placeholder is flagged"                    "flagged"                 "$(doc_state "<REQUIRED — a description>")"

  # 2b. Transient read failures are retried before they become `?` (#145). `_gh_backend` is
  #     replaced by a shim that replays a script of outcomes — `fail` (no HTTP code, like a
  #     dropped connection), `404`, `ok` or `true` — counting its calls in a temp file, because each
  #     read runs in a subshell. No network; no sleeping (backoff 0); the temp dir is removed.
  local shim_dir r_body r_st r_log
  shim_dir="$(mktemp -d)"
  shim_read() { # shim_read <outcomes...> -> runs fetch_file under the shim; sets r_body r_st r_log
    printf '%s\n' "$@" > "$shim_dir/plan"; : > "$shim_dir/calls"; : > "$shim_dir/log"
    _gh_backend() {
      local n step; n=$(( $(wc -l < "$shim_dir/calls") + 1 )); echo x >> "$shim_dir/calls"
      step="$(sed -n "${n}p" "$shim_dir/plan")"
      case "$step" in
        ok)   printf 'shim body\n' ;;
        true) printf 'true\n' ;;   # what probe_path's --jq prints for a present file
        404) echo 'gh: Not Found (HTTP 404)' >&2; return 1 ;;
        *)   echo 'error connecting to api.github.com' >&2; return 1 ;;
      esac
    }
    r_st=0
    r_body="$(SOP_AUDIT_READ_BACKOFF=0 fetch_file o/r main CLAUDE.md 3>"$shim_dir/log")" || r_st=$?
    r_log="$(<"$shim_dir/log")"
  }
  shim_read fail ok
  eq "a read that fails once then succeeds is read, not ?"  "0 shim body" "$r_st $r_body"
  eq "...after exactly one retry"                           "2" "$(wc -l < "$shim_dir/calls" | tr -d ' ')"
  eq "...and the run log says so"                           "yes" \
    "$([[ "$r_log" == *"read retried 1 time(s), recovered"* ]] && echo yes || echo no)"
  shim_read 404 ok
  eq "a 404 is the answer: absent, never retried"           "$FETCH_ABSENT 1" "$r_st $(wc -l < "$shim_dir/calls" | tr -d ' ')"
  eq "...and leaves nothing in the run log"                 "" "$r_log"
  shim_read fail fail fail ok
  eq "three failures in a row are still unreadable (?)"     "$FETCH_UNREADABLE 3" "$r_st $(wc -l < "$shim_dir/calls" | tr -d ' ')"
  eq "...and the run log says it did not recover"           "yes" \
    "$([[ "$r_log" == *"read retried 2 time(s), still unreadable"* ]] && echo yes || echo no)"
  printf '%s\n' fail true > "$shim_dir/plan"; : > "$shim_dir/calls"
  eq "probe_path's captured stderr is not polluted by the retry log" "yes" \
    "$(SOP_AUDIT_READ_BACKOFF=0 probe_path o/r main CLAUDE.md 3>/dev/null)"
  rm -rf "$shim_dir"
  _gh_backend() { command gh "$@"; }

  # 3. `delivered_from_pr` is the parser the fixed-on-develop workflow must agree with (#51), so
  #    its language is pinned here rather than only in prose — #197's fixtures, (a)–(j).
  local nl=$'\n' cited='Refs #73. Also Refs #58, #71, #72.'
  eq "(a) Refs-only body on an unnumbered branch delivers nothing" "" \
    "$(delivered_from_pr "docs/add-migration-runbook" "$cited")"
  eq "(b) the same body on a numbered branch delivers only the branch issue" "73" \
    "$(delivered_from_pr "fix/73-migration-runbook" "$cited")"
  eq "(c) a Delivers: line overrides the branch, and Refs adds nothing" "11" \
    "$(delivered_from_pr "fix/10-x" "Refs #10${nl}Delivers: #11")"
  eq "(d) a comma-continued Delivers: list is one issue each, sorted" "$(printf '25\n36')" \
    "$(delivered_from_pr "fix/36-x" "Delivers: #36, #25")"
  eq "(e) lower-case delivers with no colon still counts" "7" \
    "$(delivered_from_pr "" "delivers #7")"
  eq "(f) undelivers #7 is not the keyword (word boundary)" "" \
    "$(delivered_from_pr "" "undelivers #7")"
  eq "(g) the template's blank Delivers: # falls back to the branch" "9" \
    "$(delivered_from_pr "fix/9-x" "Delivers: #${nl}Refs #3")"
  eq "(h) a bare #12 on an unnumbered branch delivers nothing" "" \
    "$(delivered_from_pr "chore/sweep" "see #12 for context")"
  eq "(i) a cross-repo Delivers: owner/repo#12 never matches" "" \
    "$(delivered_from_pr "" "Delivers: owner/repo#12")"
  eq "(j) two Delivers: lines union" "$(printf '4\n5\n6')" \
    "$(delivered_from_pr "fix/1-x" "Delivers: #5${nl}text${nl}DELIVERS: #4, #6")"
  eq "a keyword at a line end does not reach #N on the next line" "2" \
    "$(delivered_from_pr "feat/2-y" "Delivers:${nl}#52")"
  eq "release/v1.6.0 carries no issue number" "" \
    "$(delivered_from_pr "release/v1.6.0" "")"
  eq "a numbered branch with nothing after the number still counts" "8" \
    "$(delivered_from_pr "fix/8" "")"
  eq "a digit-only first segment is not prefix/N-slug" "" \
    "$(delivered_from_pr "fix/8x-y" "")"

  # #197 review: a marker override REPLACES the branch number, so a stray match must not count.
  # Only a line that starts with the keyword is a `Delivers:` line, and fences and HTML
  # comments are stripped before matching.
  local cr=$'\r' fence='```'
  eq "a Delivers: example inside a fenced block does not count" "197" \
    "$(delivered_from_pr "fix/197-x" "Example:${nl}${fence}${nl}Delivers: #198${nl}${fence}")"
  eq "a marker after a closed fence still counts" "4" \
    "$(delivered_from_pr "fix/197-x" "${fence}${nl}x${nl}${fence}${nl}Delivers: #4")"
  eq "inline-code Delivers: mid-sentence does not count" "197" \
    "$(delivered_from_pr "fix/197-x" 'a PR whose body says `Delivers: #198` delivers only #198')"
  eq "a one-line HTML comment does not count" "197" \
    "$(delivered_from_pr "fix/197-x" "<!-- Delivers: #5 -->")"
  eq "a multi-line HTML comment does not count" "197" \
    "$(delivered_from_pr "fix/197-x" "<!--${nl}Delivers: #5${nl}-->${nl}Refs #3")"
  eq "negated prose 'no longer delivers #5' does not count" "197" \
    "$(delivered_from_pr "fix/197-x" "This no longer delivers #5; it only cites it.")"
  eq "deferral prose 'the PR that delivers #73' does not count" "" \
    "$(delivered_from_pr "chore/sweep" "The follow-up PR that delivers #73 lands next week.")"
  eq "**Delivers:** #12 counts" "12" \
    "$(delivered_from_pr "fix/197-x" "**Delivers:** #12")"
  eq "a list item and a quote line count" "$(printf '12\n13')" \
    "$(delivered_from_pr "fix/197-x" "- Delivers: #12${nl}> Delivers: #13")"
  eq "a link-wrapped number falls back to the branch (the workflow warns)" "197" \
    "$(delivered_from_pr "fix/197-x" "Delivers: [#12](https://example.invalid/12)")"
  eq "delivering the branch issue and another lists both" "$(printf '197\n198')" \
    "$(delivered_from_pr "fix/197-x" "Delivers: #197, #198")"
  eq "a CRLF body parses like LF" "12" \
    "$(delivered_from_pr "fix/197-x" "Delivers: #12${cr}${nl}Refs #3${cr}")"

  # PR198-001: fences are CommonMark fences, not "any ``` line toggles". A block-quoted or
  # indented fence is still a fence, a shorter or different-character line does not close one,
  # and a marker after a properly closed block-quoted fence still counts.
  local fence4='````' tfence='~~~'
  eq "a block-quoted fence hides its marker" "197" \
    "$(delivered_from_pr "fix/197-x" "> ${fence}${nl}> Delivers: #99${nl}> ${fence}")"
  eq "a 3-backtick line does not close a 4-backtick fence" "197" \
    "$(delivered_from_pr "fix/197-x" "${fence4}${nl}${fence}${nl}Delivers: #77${nl}${fence}${nl}${fence4}")"
  eq "backticks do not close a tilde fence" "197" \
    "$(delivered_from_pr "fix/197-x" "${tfence}${nl}${fence}${nl}Delivers: #66${nl}${tfence}")"
  eq "a 3-space-indented fence hides its marker" "197" \
    "$(delivered_from_pr "fix/197-x" "   ${fence}${nl}Delivers: #55${nl}   ${fence}")"
  eq "a marker after a closed block-quoted fence counts" "44" \
    "$(delivered_from_pr "fix/197-x" "> ${fence}${nl}> x${nl}> ${fence}${nl}Delivers: #44")"

  # The pipelines above are copied, not shared, so prove the copy is still a copy: the whole
  # VISIBLE / MARKED / BRANCH_N block (leading whitespace aside) must equal the workflow's step
  # script, and the choice line must match. A change to one side only fails here, not after a
  # month of the audit and the labeller quietly disagreeing.
  local wf="$SOP_ROOT/.github/workflows/fixed-on-develop.yml" wf_body=""
  [[ -r "$wf" ]] && wf_body="$(<"$wf")"
  local blk_awk='/^[[:space:]]*VISIBLE="\$\(/ { f = 1 }
    /^[[:space:]]*(DELIVERS=|printf .%s. "\$\{MARKED)/ { if (f) exit }
    f { sub(/^[[:space:]]+/, ""); print }'
  local blk_wf="" blk_self=""
  [[ -r "$wf" ]] && blk_wf="$(tr -d '\r' < "$wf" | awk "$blk_awk")"
  blk_self="$(tr -d '\r' < "$SOP_ROOT/scripts/sop-audit.sh" | awk "$blk_awk")"
  eq "the parser block is non-empty in this script" "yes" \
    "$([[ -n "$blk_self" ]] && echo yes || echo no)"
  eq "the workflow carries the same VISIBLE / MARKED / BRANCH_N block" "yes" \
    "$([[ -n "$blk_wf" && "$blk_wf" == "$blk_self" ]] && echo yes || echo no)"
  eq "the workflow makes the same Delivers:-else-branch choice" "yes" \
    "$([[ "$wf_body" == *'DELIVERS="${MARKED:-$BRANCH_N}"'* ]] && echo yes || echo no)"

  # 4. The create-time exemption (#156, PR157-001). `validate_ruleset` is pure — a field line
  #    in, a deviation list out — so the eleventh field is pinned here: a line that drops it, or
  #    a comparison that stops rejecting `false`, fails this before it fails a fleet audit. The
  #    lines are exactly what RULESET_FIELDS_JQ emits for the topic 09 payloads, per layer.
  local rt="deletion;non_fast_forward;pull_request;required_status_checks"
  local dev_repo_ok="active refs/heads/develop - $rt 0 false squash RepositoryRole:5:pull_request true 1 true"
  local dev_repo_no="active refs/heads/develop - $rt 0 false squash RepositoryRole:5:pull_request true 1 false"
  local main_org_ok="active refs/heads/main - $rt 1 true merge OrganizationAdmin:null:pull_request true 1 true"
  local main_org_no="active refs/heads/main - $rt 1 true merge OrganizationAdmin:null:pull_request true 1 false"
  local dev_repo_nogate="active refs/heads/develop - deletion;non_fast_forward;pull_request 0 false squash RepositoryRole:5:pull_request false 0 -"
  local want_oc="on_create=false (want true — #156)"

  eq "sop-develop@repo with on-create true matches the record"   ""          "$(validate_ruleset sop-develop develop 0 false squash "$dev_repo_ok" repo)"
  eq "sop-develop@repo with on-create false is the #156 deviation" "$want_oc" "$(validate_ruleset sop-develop develop 0 false squash "$dev_repo_no" repo)"
  eq "sop-main@org with on-create true matches the record"       ""          "$(validate_ruleset sop-main main 1 true merge "$main_org_ok" org)"
  eq "sop-main@org with on-create false is the #156 deviation"   "$want_oc"  "$(validate_ruleset sop-main main 1 true merge "$main_org_no" org)"
  eq "no status-check rule is nogate, not an on-create deviation" ""         "$(validate_ruleset sop-develop develop 0 false squash "$dev_repo_nogate" repo)"
  if ruleset_nogate "$dev_repo_nogate"; then ok "ruleset_nogate still reads the count with the eleventh field present"; else bad "ruleset_nogate still reads the count with the eleventh field present" "0" "1"; fi
  if ruleset_nogate "$dev_repo_ok"; then bad "a gated ruleset is not nogate" "1" "0"; else ok "a gated ruleset is not nogate"; fi

  # 5. The label set (#152). `check_labels` reads one `gh label list`; a subshell-scoped `gh`
  #    function stands in for it, so nothing is called and nothing leaks into later cases.
  local all_labels="bug,enhancement,documentation,critical,fixed-on-develop,codex-review,needs-ai-review,sop-fanout"
  local no_fanout="bug,enhancement,documentation,critical,fixed-on-develop,codex-review,needs-ai-review,sop-drift"
  eq "a repo carrying every SOP label is Y" "Y" \
    "$( gh() { echo "$all_labels"; }; check_labels o/r )"
  eq "a repo without sop-fanout fails the Labels verdict" "missing: sop-fanout" \
    "$( gh() { echo "$no_fanout"; }; check_labels o/r )"
  # Membership is written down as "exactly what bootstrap-labels.sh creates", so hold it to that:
  # a label added to one list and not the other fails here, not in a fleet sweep.
  local boot_labels=""
  boot_labels="$(grep -oE '^ensure_label "[^"]+"' "$SOP_ROOT/scripts/bootstrap-labels.sh" \
                 | sed -E 's/^ensure_label "([^"]+)"/\1/' | sort | tr '\n' ' ')"
  eq "SOP_LABELS is exactly the set scripts/bootstrap-labels.sh creates" "$boot_labels" \
    "$(printf '%s\n' "${SOP_LABELS[@]}" | sort | tr '\n' ' ')"

  printf '
%d passed, %d failed
' "$pass" "$fail"
  [[ $fail -eq 0 ]]
}

if [[ "$SELF_TEST" == "true" ]]; then
  run_self_test
  exit $?
fi

# ---------------------------------------------------------------------------------------
# Sweep
# ---------------------------------------------------------------------------------------

echo "SOP audit (read-only) — owner: $OWNER" >&2

# The retry tally (#145): `gh_read` runs inside command substitutions, so a shell counter would
# be lost with each subshell (the same reason as REVIEWER_REF_MEMO_DIR); a temp file is the
# shared count. The trap keeps the memo dir's cleanup and adds this file to it.
GH_RETRY_TALLY="$(mktemp)"
trap 'rm -rf "$REVIEWER_REF_MEMO_DIR"; rm -f "$GH_RETRY_TALLY"' EXIT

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
  # The fetch STATUS is carried alongside the body (#128): an unreadable `CLAUDE.md` is `?` in
  # both columns, never `N` and never `stale:`, because neither of those was measured.
  CLAUDE_STATUS=0; AGENTS_STATUS=0
  CLAUDE_BODY="$(fetch_file "$REPO" "$DEFAULT" "CLAUDE.md")" || CLAUDE_STATUS=$?
  AGENTS_BODY="$(fetch_file "$REPO" "$DEFAULT" "AGENTS.md")" || AGENTS_STATUS=$?
  R_CLAUDE="$(doc_state "$CLAUDE_BODY" "$CLAUDE_STATUS")"
  R_AGENTS="$(doc_state "$AGENTS_BODY" "$AGENTS_STATUS")"
  R_IGNORE="$(check_gitignore "$REPO" "$DEFAULT")"
  R_AIREV="$(check_ai_review_sentence "$CLAUDE_BODY" "$AGENTS_BODY" "$CLAUDE_STATUS" "$AGENTS_STATUS")"
  R_GATE="$(check_review_gate "$REPO" "$DEFAULT")"
  R_WFMODE="$(check_workflow_mode "$REPO" "$DEFAULT" "$VISIBILITY")"
  R_REVIEWER="$(check_reviewer "$REPO" "$DEFAULT")"
  R_INV="$(check_invariant "$REPO" "$DEFAULT")"

  # `GAPS` COUNTS ROWS THAT ARE NOT CLEAN IN EVERY COLUMN. It is NOT a drift count and the
  # rendered header no longer calls it one (PR129-001). This script measures and `sop-drift.sh`
  # judges — that split is the whole reason the judgement can be unit-tested on a laptop with no
  # token — so teaching this condition which non-clean values are informational or pending would
  # put the rulebook in two files, and a reader finding them disagreeing could not tell which one
  # was lying. The header says what this number is instead, and points at the classifier.
  #
  # The invariant column is treated like every other: anything other than `Y` is not clean. That
  # includes `nodeliv:` on its own — the whole point of issue #51 is that a PR delivering no
  # issue (unnumbered branch, no `Delivers:` line) is invisible to the workflow, so an audit that
  # let it pass silently would be measuring the easy half of the rule. The cost is that a repo with old pre-convention merges reads as non-clean
  # until someone looks; that is the correct direction to be wrong in.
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

# The run log says how many retries the run needed, and how many reads they did not save (#145).
RETRIED_READS=0; RETRIES=0; UNRECOVERED=0
while read -r n st; do
  [[ -n "$n" ]] || continue
  RETRIED_READS=$((RETRIED_READS + 1)); RETRIES=$((RETRIES + n))
  [[ "$st" == "0" ]] || UNRECOVERED=$((UNRECOVERED + 1))
done < "$GH_RETRY_TALLY"
echo "  transient read retries: $RETRIES across $RETRIED_READS read(s); $UNRECOVERED still unreadable (shown as ?)" >&2

render() {
  echo "# SOP audit — \`$OWNER\`"
  echo
  echo "Read-only verification produced by \`scripts/sop-audit.sh\` on $(date '+%Y-%m-%d %H:%M %Z')."
  echo "Repos audited: $TOTAL · rows not clean in **every** column: $GAPS."
  echo
  echo "**That count is not a drift count** (PR129-001). This script measures; \`scripts/sop-drift.sh\`"
  echo "judges, and it is the only thing that decides what opens the fleet's drift issue. Two"
  echo "non-clean values are deliberately **not** drift: \`shadowing:\` is informational and permanent"
  echo "(templates stay per-repo where they exist — Admin ruling, 2026-09-03), and \`unswept:\` with"
  echo "Reviewer's \`no-job\` are pending the fan-out sweep. See"
  echo "\`docs/sop/09-roles-and-permissions.md\`, \"The weekly fleet audit — what counts as drift\"."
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
  echo "**\`?\` MEANS NOT MEASURED, IN EVERY COLUMN, AND IT IS NEVER AN \`N\` (#128).** Every"
  echo "file-reading check distinguishes a **404** — the forge said the file is not there, which is"
  echo "a measurement and renders as \`N\` / \`missing:\` / \`none\` — from a call that **failed**: a 403,"
  echo "a rate limit, a 502, a dropped connection. The second renders \`?\` and nothing else. Reading"
  echo "the two alike is how this audit reported its own \`Review gate\` as \`N\` in two of five runs on"
  echo "2026-09-04 while the file was present and matching the whole time. \`?\` is still drift in"
  echo "\`scripts/sop-drift.sh\` — the row is reported either way; it just says the true thing, and"
  echo "the true thing is \"re-run the audit\", not \"go fix a file that is already correct\"."
  echo "**\`CODEOWNERS\`:** \`Y\` the repo carries its own \`.github/CODEOWNERS\`. GitHub never"
  echo "inherits that file, so an \`N\` means the repo has **no code owners at all** and"
  echo "\`sop-main\`'s code-owner requirement can be satisfied by nobody (\`?\` if the probe failed)."
  echo "The issue forms and the"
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
  echo "column never reports an unreadable repo as clean. **Only \`inherited\` and \`source\` are clean**,"
  echo "but \`shadowing:\` is INFORMATIONAL and never drift: templates stay per-repo where they exist"
  echo "(Admin ruling, 2026-09-03 — no fan-out will remove them), so this column reports which way"
  echo "round each repo is rather than metering a sweep (\`docs/sop/07-sop-cross-links.md\`). Root and \`docs/\` copies are legal"
  echo "for GitHub but are not scanned; nothing in this fleet puts them there."
  echo "**CLAUDE.md / AGENTS.md:** \`Y\` present · \`N\` absent · \`flagged\` present"
  echo "but still carrying a \`<REQUIRED …>\` placeholder · \`?\` unreadable. **\`.gitignore\`:** \`Y\` the repo ignores"
  echo "\`.code-review-runs/\`, so a review run leaves nothing to commit · \`?\` unreadable. **AI-review:** template"
  echo "currency — \`Y\` both agent contracts carry the AI-review sentence, \`stale: <files>\` names"
  echo "the ones written before the review stage existed, \`?\` one of them could not be read (an"
  echo "unread file carries no sentence either, and reporting that as \`stale:\` would be the same"
  echo "false measurement). **Review gate:** \`Y\` the repo carries"
  echo "\`.github/workflows/ai-review-gate.yml\` — **installed**, which is only half the gate; \`N\` it"
  echo "is measurably absent; \`?\` the read failed. Whether"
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
  echo "\`mixed:\` one stub and one copy · \`none\` neither is present · \`?\` one of the files could"
  echo "not be read, so no carrier was established. **Only \`stub\`, \`copy\` and"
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
  echo "the moment of labelling, in a run log nobody reads · \`?\` a half could not be read — which"
  echo "since #128 includes the installed gate itself, where an unreadable file used to render as"
  echo "\`no-job\`. \`no-job\` is now only ever reached from a measured absence."
  echo "**Only \`Y\` is clean**, and this column is deliberately NOT folded into \`Review gate\`:"
  echo "that one says the gate is installed, this one says the request will be made, and a merged"
  echo "verdict would hide which half is missing — the same reason \`nogate:\` lives in"
  echo "\`Rulesets\`."
  echo "**Invariant:** topic 03's \`$FIXED_LABEL\` rule. **What this column measures, exactly:** over"
  echo "the last $MERGED_PR_LIMIT merged PRs into the default branch, the issues each one **delivers**"
  echo "that are **neither labeled \`$FIXED_LABEL\` nor closed**. A merged PR delivers the issues its"
  echo "\`Delivers: #N\` lines name when it carries any (the complete set), and otherwise the issue its"
  echo "head branch carries under \`prefix/N-slug\` — topic 03, *\"What a merged PR delivers\"*"
  echo "(\`docs/sop/03-issues-and-labels.md\`; #197, the Admin's ruling on #142, 2026-10-22)."
  echo "**\`Refs #N\` is a citation and is not read**: a PR that CITES, DEFERS or FILES an issue no"
  echo "longer puts it in the verification queue, and no longer reads here like one that fixed it."
  echo "\`.github/workflows/fixed-on-develop.yml\` labels exactly the same set, so this column and"
  echo "the automation agree BY CONSTRUCTION, which is the property #51 was after. Before 2026-10-22"
  echo "both read every \`Refs #N\`; #137 records what that cost, and the long-lived references it"
  echo "produced are accepted BY NAME in \`scripts/sop-invariant-accepted.txt\` — the record of the"
  echo "past, expected to go stale and shrink — which \`scripts/sop-drift.sh\` lists under its own"
  echo "heading instead of counting as drift. **This script never reads that list** — it measures,"
  echo "the classifier judges."
  echo "Values — \`Y\` every issue the merged PRs deliver is closed or labeled · \`gap: #N\` a"
  echo "delivered issue still open and still unlabeled: the exact 2026-08-31 failure ·"
  echo "\`nodeliv:<n> (PR #M …)\` merged PRs that deliver nothing (unnumbered branch and no"
  echo "\`Delivers:\` line), which \`fixed-on-develop.yml\` labels nothing for."
  echo "**Only \`Y\` is clean here — \`nodeliv:\` counts as a gap too**, because a PR that fixed"
  echo "something without saying so leaves an issue open and unlabeled that nothing else will ever"
  echo "notice. Open the named PRs, and either label what they fixed or confirm they fixed no issue."
  echo
  echo "**Any \`N\`, \`?\`, \`missing:\`, \`flagged\`, \`stale:\`, \`procedural\`, \`misconfigured:\`, or"
  echo "\`nogate:\` is a"
  echo "follow-up, not a silent skip** (D-5.6). \`shadowing:\` is **not** on that list any more"
  echo "(PR129-001): templates stay per-repo where they exist, so it is a reported fact and there is"
  echo "nothing to remediate. \`unswept:\` and Reviewer's \`no-job\` are the fan-out sweep's work, not a"
  echo "per-repo follow-up. A \`?\` is a follow-up of one kind only: **re-run the audit** — it means the"
  echo "read failed, never that the file is wrong. Fix \`CODEOWNERS\`/labels/docs with"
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
