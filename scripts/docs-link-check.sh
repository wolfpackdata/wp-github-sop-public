#!/usr/bin/env bash
#
# docs-link-check.sh — READ-ONLY check that every internal Markdown link still resolves.
#
# The documentation audit for *internal* references: relative paths and heading anchors, in
# every tracked `*.md` file. A renamed heading or a moved file breaks a link silently — the
# text still reads fine and nothing fails until a reader clicks it. This script is what turns
# that into a check you can run before merging a rename (#50).
#
# Purely local: no network, no `gh`, no writes. It reads the working tree and `git ls-files`.
#
# What it checks, per inline link `[text](target)`:
#   * relative path       — resolves from the linking file's directory and is tracked in git.
#   * `path#anchor`       — the path resolves AND the anchor matches a heading in that file.
#   * `#anchor`           — matches a heading in the same file.
#
# What it skips, deliberately and silently:
#   * absolute URLs — anything with a scheme (`http:`, `https:`, `mailto:`, `notion:`, …).
#     Whether the outside world is reachable is not this script's job.
#   * root-relative targets beginning with `/` — GitHub reads those as site-root, not repo-root.
#   * targets carrying a placeholder (`<owner>`, `{{x}}`, `$VAR`) — templates, not references.
#   * anything inside a fenced code block or an inline code span, so the SOP's own examples of
#     links and commands are never mistaken for links. Delimiters are matched by LENGTH, per
#     CommonMark: an N-backtick span closes only on a run of exactly N, and a fence closes only
#     on a run of the same character at least as long as its opener — so ``a ` b`` stays whole
#     and a ``` line inside a ```` block does not end it early.
#   * reference-style links (`[text][ref]`) and bare autolinks — neither is used here.
#
# **Any finding is a broken reference, not a style nit.** Output is one line per break:
#
#   file:line: target — reason
#
# Exit 0 and silent when clean; exit 1 when anything is broken.
#
# Usage:
#   scripts/docs-link-check.sh
#   scripts/docs-link-check.sh docs/sop/runbooks/release.md   # only these files
#   scripts/docs-link-check.sh --anchors docs/sop/runbooks/release.md
#
# Options:
#   --anchors <file>  print every anchor GitHub would generate for <file>, then exit. This is
#                     how you get the slug for a heading you just renamed, instead of
#                     guessing at it and shipping a link nobody clicks until later.
#   --self-test       run the built-in regression cases (heading-collision suffixes and
#                     code-delimiter matching) and exit. 0 = all pass. Writes only to a
#                     temporary directory, never to the repository.
#   -h, --help        this usage block.
#
# File arguments resolve from the REPOSITORY ROOT, not your current directory, and a named
# file that cannot be read is a hard error (exit 2) — never a warning over an exit 0, which
# would report "clean" for a run that checked nothing.
#
# Anchors are slugged the way GitHub does it: drop the `#`s, strip markdown formatting
# (`**`, `*`, backticks, `~~`, and `[text](url)` down to its text), lowercase, delete every
# character that is not a letter, digit, `_`, or `-`, then turn spaces into hyphens. A
# heading repeated within one file gets `-1`, `-2`, … on the later copies, same as GitHub.
#
# Anchors are compared case-sensitively against those slugs. Since every generated slug is
# lowercase, an uppercase fragment is one github.com will not jump to, and it fails here.
#
# Known limitations, stated rather than hidden:
#   * non-ASCII characters are dropped rather than lowercased — right for the punctuation this
#     repo uses (em dashes, curly quotes, arrows), wrong for an accented word in a heading.
#   * **indented (4-space) code blocks are read as prose, not skipped** — only fenced blocks
#     and inline spans are. That is deliberate: in this repo a 4-space indent is almost always
#     a list continuation carrying real links (`docs/sop/02-commits-and-prs.md`,
#     `docs/sop/runbooks/release.md`), and skipping those would blind the checker to dozens of
#     live references to buy immunity from a form the SOP does not use. A genuine indented code
#     block containing a link-shaped string would be a false positive; wrap it in a fence.
#   * a link split across lines between `](` and its target is not seen.
#   * a target containing parentheses is not parsed.
#   * setext headings (underlined with `===` / `---`) are not collected; this repo has none.
#   * code-span delimiters are matched by length but NOT by escaping: a backslash-escaped
#     backtick (\`) still counts toward a run, so a line mixing escaped and real backticks can
#     pair them wrongly. Rare enough to leave; a wrong pairing shows up as a false positive,
#     never a missed break.
#   * a fence indented four or more spaces (a code block nested deep inside a list) is not
#     recognised as a fence, for the same reason indented blocks are read as prose.
#
# Requires: bash 4+, git. See docs/sop/07-sop-cross-links.md.

set -uo pipefail

die() { echo "error: $*" >&2; exit 2; }

ANCHORS_FOR=""
SELF_TEST=false
FILES=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --self-test) SELF_TEST=true; shift ;;
    --anchors) [[ -n "${2:-}" ]] || die "--anchors needs a file"; ANCHORS_FOR="$2"; shift 2 ;;
    # Delimited by markers, not line numbers: a hardcoded window silently drifts every time the
    # header above it grows, and prints the wrong block.
    -h|--help) awk '/^# Usage:/{f=1} /^# Anchors are slugged/{f=0} f' "$0" \
                 | sed 's/^#\{0,1\} \{0,1\}//'; exit 0 ;;
    -*) die "unknown argument: $1 (try --help)" ;;
    *) FILES+=("$1"); shift ;;
  esac
done

command -v git >/dev/null 2>&1 || die "git is not on PATH"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git repository"
cd "$ROOT" || die "cannot cd to $ROOT"

# A named file that cannot be read is an error, never a warning. Checking nothing and exiting
# 0 is the one outcome a link checker must never produce: a typo'd path in a pre-merge command
# would report "clean" and wave the rename through. Whole-repo mode is unaffected.
require_readable() {
  [[ -f "$1" ]] || die "cannot read '$1' — file arguments resolve from the repository root ($ROOT), not the current directory"
  [[ -r "$1" ]] || die "cannot read '$1' — permission denied"
}

# Every helper below assigns to a global rather than echoing into `$( )`. That is not style:
# a command substitution forks, and forking once per line of every doc makes this script take
# minutes on Windows instead of a second. Keep the hot path fork-free.

SLUG=""
NORMPATH=""
STRIPPED=""

# ----------------------------------------------------------------------------------------
# Slugging — GitHub's heading-anchor algorithm
# ----------------------------------------------------------------------------------------

SLUG_KEEP='abcdefghijklmnopqrstuvwxyz0123456789_-'

# slugify <heading text> -> SLUG
slugify() {
  local s="$1" out="" c i

  # [text](url) -> text, so a heading that links somewhere slugs on its words, not its href.
  while [[ "$s" =~ \[([^][]*)\]\([^()]*\) ]]; do
    s="${s/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}"}"
  done

  s="${s//\`/}"     # code spans
  s="${s//\*/}"     # bold / italic
  s="${s//\~/}"     # strikethrough

  # trim
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"

  s="${s,,}"        # lowercase (ASCII; bash leaves other scripts alone)

  # Keep letters, digits, `_` and `-`; spaces become hyphens; everything else — punctuation
  # and any non-ASCII character, which indexes as one character here — is dropped.
  for (( i = 0; i < ${#s}; i++ )); do
    c="${s:i:1}"
    if [[ "$c" == " " || "$c" == $'\t' ]]; then
      out+="-"
    elif [[ "$SLUG_KEEP" == *"$c"* ]]; then
      out+="$c"
    fi
  done

  SLUG="$out"
}

declare -A ANCHOR_CACHE=()

# load_anchors <markdown file> — fills ANCHOR_CACHE[file] with " a b c " for substring tests.
# ATX headings outside fenced code blocks, plus explicit HTML `name=` / `id=` anchors.
load_anchors() {
  local file="$1"
  [[ -z "${ANCHOR_CACHE[$file]:-}" ]] || return 0

  local line body run fence_ch="" fence_len=0 ch len result original list=" "

  # Collision bookkeeping, matching github-slugger: `occ` doubles as the set of anchors already
  # emitted (presence of the key) and the per-base counter (its value). Counting only repeats of
  # an identical source heading is NOT enough — an explicit heading can collide with a suffix a
  # different heading already generated (`Duplicate`, `Duplicate`, `Duplicate-1` must yield
  # `duplicate`, `duplicate-1`, `duplicate-1-1`), so every emitted anchor has to be reserved.
  declare -A occ=()

  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^[[:space:]]{0,3}(\`{3,}|~{3,}) ]]; then
      run="${BASH_REMATCH[1]}"
      ch="${run:0:1}"
      len="${#run}"
      if [[ -z "$fence_ch" ]]; then
        fence_ch="$ch"; fence_len="$len"
      elif [[ "$ch" == "$fence_ch" && "$len" -ge "$fence_len" ]]; then
        fence_ch=""; fence_len=0
      fi
      continue
    fi
    [[ -n "$fence_ch" ]] && continue

    if [[ "$line" =~ ^[[:space:]]{0,3}#{1,6}[[:space:]]+(.*)$ ]]; then
      body="${BASH_REMATCH[1]}"
      # closed ATX form: a trailing run of #
      while [[ "$body" == *'#' ]]; do body="${body%\#}"; done
      slugify "$body"
      [[ -n "$SLUG" ]] || continue
      result="$SLUG"
      original="$result"
      while [[ -n "${occ[$result]+set}" ]]; do
        occ[$original]=$(( ${occ[$original]:-0} + 1 ))
        result="$original-${occ[$original]}"
      done
      occ[$result]=0
      list+="$result "
    fi
  done < "$file"

  # Explicit HTML anchors, wherever they sit. One fork per target file, not per line.
  local a
  while IFS= read -r a; do
    [[ -n "$a" ]] && list+="${a,,} "
  done < <(grep -oE '(name|id)="[^"]+"' "$file" 2>/dev/null | sed -E 's/^(name|id)="//; s/"$//')

  ANCHOR_CACHE[$file]="$list"
}

if [[ -n "$ANCHORS_FOR" ]]; then
  require_readable "$ANCHORS_FOR"
  load_anchors "$ANCHORS_FOR"
  for a in ${ANCHOR_CACHE[$ANCHORS_FOR]}; do echo "$a"; done
  exit 0
fi

# ----------------------------------------------------------------------------------------
# Path handling
# ----------------------------------------------------------------------------------------

# normpath <path> -> NORMPATH, with . and .. folded away (lexical; the path need not exist)
normpath() {
  local part out=() parts
  IFS='/' read -ra parts <<< "$1"
  for part in "${parts[@]}"; do
    case "$part" in
      ''|'.') ;;
      '..')
        if [[ ${#out[@]} -gt 0 && "${out[${#out[@]}-1]}" != ".." ]]; then
          out=("${out[@]:0:${#out[@]}-1}")
        else
          out+=("..")
        fi
        ;;
      *) out+=("$part") ;;
    esac
  done
  local IFS='/'
  NORMPATH="${out[*]-}"
}

# strip_code_spans <line> -> STRIPPED, with `…` spans removed. A link written inside backticks
# is an example of a link, not one.
#
# Delimiter runs are matched by LENGTH, per CommonMark: a run of N backticks opens a span that
# only a run of exactly N closes. Pairing backticks one at a time instead would tear ``a ` b``
# in half and leave its contents scanned as prose — so a documented, correctly-escaped example
# of a link would be reported as a broken link. An unmatched run is literal text and stays.
strip_code_spans() {
  local s="$1" out="" cur="" i j k n bt
  local -a texts=() runs=()

  cur="$s"
  while [[ "$cur" == *'`'* ]]; do
    texts+=("${cur%%\`*}")
    cur="${cur#"${cur%%\`*}"}"
    n=0
    while [[ "${cur:n:1}" == '`' ]]; do n=$((n + 1)); done
    runs+=("$n")
    cur="${cur:n}"
  done
  texts+=("$cur")                      # always one more text piece than delimiter run

  if [[ ${#runs[@]} -eq 0 ]]; then STRIPPED="$s"; return; fi

  out="${texts[0]}"
  i=0
  while (( i < ${#runs[@]} )); do
    n=${runs[i]}
    j=-1
    for (( k = i + 1; k < ${#runs[@]}; k++ )); do
      if (( runs[k] == n )); then j=$k; break; fi
    done
    if (( j >= 0 )); then
      out+="${texts[j + 1]}"           # span opened at i, closed at j — drop it whole
      i=$((j + 1))
    else
      printf -v bt '%*s' "$n" ''       # unmatched run: literal backticks, keep scanning
      out+="${bt// /\`}${texts[i + 1]}"
      i=$((i + 1))
    fi
  done

  STRIPPED="$out"
}

# ----------------------------------------------------------------------------------------
# Self-test — the regression cases from the review of PR #60
# ----------------------------------------------------------------------------------------
#
# These live in the script rather than as fixture files because a tracked `*.md` full of
# deliberately broken links would be swept by the whole-repo run and fail it. Everything is
# written to a temp directory; the repository is never touched.

if $SELF_TEST; then
  ST_FAIL=0
  st_assert() {
    if [[ "$2" == "$3" ]]; then
      echo "  ok   — $1"
    else
      echo "  FAIL — $1"
      echo "         expected: [$2]"
      echo "         actual:   [$3]"
      ST_FAIL=1
    fi
  }
  st_has_link() { case "$1" in *']('*) echo present ;; *) echo absent ;; esac; }

  ST_DIR="$(mktemp -d)" || die "cannot create a temp directory"
  trap 'rm -rf "$ST_DIR"' EXIT

  echo "docs-link-check self-test"
  echo

  echo "PR60-001 — collision suffixes are reserved globally, not counted per source slug:"
  printf '## Duplicate\n\n## Duplicate\n\n## Duplicate-1\n' > "$ST_DIR/dup.md"
  load_anchors "$ST_DIR/dup.md"
  st_assert "Duplicate / Duplicate / Duplicate-1 -> duplicate, duplicate-1, duplicate-1-1" \
    " duplicate duplicate-1 duplicate-1-1 " "${ANCHOR_CACHE[$ST_DIR/dup.md]}"

  echo
  echo "PR60-002 — code delimiters match by length:"
  strip_code_spans '``[Inline-code link](missing-inline.md)``'
  st_assert "a double-backtick span is stripped whole" "absent" "$(st_has_link "$STRIPPED")"

  strip_code_spans '``a ` b`` then [keep](real.md)'
  st_assert "a span containing a lone backtick does not tear in half" \
    "present" "$(st_has_link "$STRIPPED")"

  printf '````\n```\n## Hidden Heading\n```\n````\n\n## Visible Heading\n' > "$ST_DIR/fence.md"
  load_anchors "$ST_DIR/fence.md"
  st_assert "a \`\`\` line does not close a \`\`\`\` fence" \
    " visible-heading " "${ANCHOR_CACHE[$ST_DIR/fence.md]}"

  echo
  echo "Negative cases — the stripper must not swallow real links:"
  strip_code_spans 'unmatched `` [keep](real.md)'
  st_assert "an unmatched backtick run stays literal and scanning continues" \
    "present" "$(st_has_link "$STRIPPED")"

  strip_code_spans 'prose [keep](real.md) with `code` after'
  st_assert "a link outside a span survives" "present" "$(st_has_link "$STRIPPED")"

  echo
  if [[ "$ST_FAIL" -eq 0 ]]; then echo "all self-test cases passed"; exit 0; fi
  echo "self-test FAILED" >&2
  exit 1
fi

# Tracked paths, so a case-only mismatch is caught here rather than on github.com — this repo
# is authored on a case-insensitive filesystem, where a plain existence test says yes anyway.
declare -A TRACKED=()
while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  TRACKED["$p"]=1
  while [[ "$p" == */* ]]; do p="${p%/*}"; TRACKED["$p"]=1; done   # ancestor directories
done < <(git ls-files)

# ----------------------------------------------------------------------------------------
# Sweep
# ----------------------------------------------------------------------------------------

if [[ ${#FILES[@]} -eq 0 ]]; then
  while IFS= read -r f; do
    [[ -n "$f" ]] && FILES+=("$f")
  done < <(git ls-files '*.md')
else
  # Validate every named file up front, so a bad path fails before any work rather than after
  # a partial sweep that would otherwise look like a pass.
  for f in "${FILES[@]}"; do require_readable "$f"; done
fi

[[ ${#FILES[@]} -gt 0 ]] || die "no Markdown files to check"

BROKEN=0
CHECKED=0

report() { printf '%s:%s: %s — %s\n' "$1" "$2" "$3" "$4"; BROKEN=$((BROKEN + 1)); }

# check_target <source file> <line no> <raw target>
check_target() {
  local src="$1" lineno="$2" t="$3"

  t="${t#"${t%%[![:space:]]*}"}"
  t="${t%"${t##*[![:space:]]}"}"
  [[ -n "$t" ]] || { report "$src" "$lineno" "(empty)" "empty link target"; return; }

  [[ "$t" == \<*\> ]] && t="${t:1:${#t}-2}"

  # strip an optional link title: target "Title" / target 'Title'
  if [[ "$t" =~ ^([^[:space:]]+)[[:space:]]+[\"\'].*[\"\']$ ]]; then t="${BASH_REMATCH[1]}"; fi

  [[ "$t" =~ ^[a-zA-Z][a-zA-Z0-9+.-]*: ]] && return          # absolute URL, any scheme
  [[ "$t" == /* ]] && return                                 # site-root on GitHub, not ours
  [[ "$t" == *'<'* || "$t" == *'{{'* || "$t" == *'$'* ]] && return   # template placeholder

  CHECKED=$((CHECKED + 1))

  local path="${t%%#*}" frag="" target_file dir want
  [[ "$t" == *'#'* ]] && frag="${t#*#}"
  path="${path//%20/ }"
  path="${path//%23/#}"

  if [[ -z "$path" ]]; then
    target_file="$src"                                       # same-file #anchor
  else
    dir="${src%/*}"
    [[ "$dir" == "$src" ]] && dir=""
    normpath "${dir:+$dir/}$path"
    target_file="$NORMPATH"

    if [[ -z "${TRACKED[$target_file]:-}" ]]; then
      if [[ -e "$target_file" ]]; then
        report "$src" "$lineno" "$t" \
          "resolves to '$target_file', which git does not track — untracked file, or a case mismatch that github.com would reject"
      else
        report "$src" "$lineno" "$t" "no such path: '$target_file'"
      fi
      return
    fi
  fi

  [[ -n "$frag" ]] || return
  [[ "$target_file" == *.md ]] || return                     # only Markdown grows anchors
  [[ -f "$target_file" ]] || return

  load_anchors "$target_file"
  # Compared case-SENSITIVELY. Generated slugs are always lowercase, so an uppercase fragment
  # is by definition a fragment github.com will not jump to — lowercasing it here would pass a
  # link that is broken in the browser, which is the exact failure this script exists to stop.
  want="$frag"
  if [[ "${ANCHOR_CACHE[$target_file]}" != *" $want "* ]]; then
    report "$src" "$lineno" "$t" "no heading in '$target_file' slugs to '#$want'"
  fi
}

for FILE in "${FILES[@]}"; do
  [[ -f "$FILE" ]] || { echo "warning: skipping missing file: $FILE" >&2; continue; }

  N=0
  FENCE_CH=""
  FENCE_LEN=0
  while IFS= read -r LINE || [[ -n "$LINE" ]]; do
    N=$((N + 1))

    # A fence is remembered by its character AND its opening length: only a run of the same
    # character, at least as long, closes it. Truncating every marker to three characters would
    # let a ``` line inside a ```` block close it early and spill the block's contents into the
    # scan as prose.
    if [[ "$LINE" =~ ^[[:space:]]{0,3}(\`{3,}|~{3,}) ]]; then
      RUN="${BASH_REMATCH[1]}"
      CH="${RUN:0:1}"
      LEN="${#RUN}"
      if [[ -z "$FENCE_CH" ]]; then
        FENCE_CH="$CH"; FENCE_LEN="$LEN"
      elif [[ "$CH" == "$FENCE_CH" && "$LEN" -ge "$FENCE_LEN" ]]; then
        FENCE_CH=""; FENCE_LEN=0
      fi
      continue
    fi
    [[ -n "$FENCE_CH" ]] && continue
    [[ "$LINE" == *"]("* ]] || continue

    strip_code_spans "$LINE"
    REST="$STRIPPED"

    while [[ "$REST" =~ \]\(([^()]*)\) ]]; do
      WHOLE="${BASH_REMATCH[0]}"
      check_target "$FILE" "$N" "${BASH_REMATCH[1]}"
      REST="${REST#*"$WHOLE"}"
    done
  done < "$FILE"
done

if [[ "$BROKEN" -gt 0 ]]; then
  echo >&2
  echo "$BROKEN broken internal reference(s); $CHECKED internal link(s) checked across ${#FILES[@]} file(s)." >&2
  exit 1
fi

exit 0
