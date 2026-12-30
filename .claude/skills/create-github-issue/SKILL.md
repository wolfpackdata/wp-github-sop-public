---
name: create-github-issue
description: File a well-formed, correctly-labeled GitHub issue in one of Ry's repos per the Wolfpack GitHub SOP. Use whenever Ry asks to file, open, or create an issue, or when a workflow needs one filed. Resolves the target repo from git, classifies with a label on creation, references other issues plainly, and stops after creating — it does not implement the fix.
---

# Create a GitHub issue — the Wolfpack SOP

Files a single, correctly-classified, **reviewable** issue — one the AI Reviewer can check a
PR against and the Reporter can close against. Source of truth:
[`wolfpackdata/wp-github-sop-public`](https://github.com/wolfpackdata/wp-github-sop-public)
(`docs/sop/03-issues-and-labels.md`, especially *Anatomy of a reviewable issue*). To then
*work* the issue — branch, PR, AI review, merge, label — use the **`github-gitflow`** skill.

> **Precedence.** A repo's own `CLAUDE.md` **wins** over this skill and the SOP docs.

## Roles — who to ask, who closes

The SOP names roles, not people (`docs/sop/09-roles-and-permissions.md`):

| Role | Here |
|---|---|
| **Requester** | Whoever asked for the issue. Every "stop and ask" below means **ask them**. |
| **Reporter** | Whoever the issue is filed for — they verify the fix and close it. |
| **Admin** | Fallback verifier/closer; the only role that closes an issue it did not report. |
| **AI Implementer** | This session, running under a human's own GitHub identity. It **files and labels; it never closes**. |
| **AI Reviewer** | Codex: its native GitHub review (`chatgpt-codex-connector[bot]`), or on the interim local route the account `main-wolfpack`, prefixing what it posts with `[codex]`. The local route files `[Codex Review]` issues — **you never do** (Steps 2.5 and 3). |

## Step 1 — Resolve the repo from git (always first)

**Never infer the repo from the selected folder or subfolder name.** Working in `blahpo`
with a subfolder `beepy` selected, the folder name is the most salient string in context and
is exactly the wrong answer.

```bash
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"   # -> owner/repo
```

- **Not in a git work tree, or no `origin` remote → stop and ask the Requester.** Never
  invent one.
- If the repo's `CLAUDE.md` pins a canonical `owner/repo`, it should agree — if it doesn't,
  surface the mismatch rather than silently picking one.
- Pass `-R "$REPO"` on every `gh` command below.

## Step 2 — Classify it (the label is not optional)

**Every issue is classified with a label at creation.** Pick from the three defaults; more
than one is allowed (e.g. `bug` + `enhancement` when a fix also changes behavior):

| Label | Use for | Title prefix |
|---|---|---|
| `bug` | Something is broken or behaving incorrectly | `bug: ` |
| `enhancement` | New feature or improvement to existing behavior | `feat: ` |
| `documentation` | Docs / help-text only, no behavior change | `docs: ` |

Then add **`critical`** (color `b60205`) **only** when the issue **blocks a core workflow or
risks data loss** — these jump the backlog. Don't reach for it as a synonym for "important";
it is a severity flag with a specific meaning. **A leaked credential is always `critical`**,
filed with the secret **redacted** (`docs/sop/09-roles-and-permissions.md`, *Secrets*).

### Ensure the label exists — create only what's missing

```bash
gh label list -R "$REPO" --json name -q '.[].name'          # read first
gh label create critical --color b60205 -R "$REPO" \
  --description "Blocks a core workflow or risks data loss; jumps the backlog."
```

**Never use `gh label create --force` here.** It reconciles (overwrites) an existing repo's
chosen label colors and descriptions as a side effect of filing an issue. Forced styling
belongs only to the explicit `scripts/bootstrap-labels.sh` bootstrap.

The four custom SOP labels, if a repo needs them created
(`docs/sop/03-issues-and-labels.md`):

| Label | Color | Description |
|---|---|---|
| `fixed-on-develop` | `0e8a16` | Fix merged to develop; open pending verification against real data |
| `critical` | `b60205` | Blocks a core workflow or risks data loss; jumps the backlog. |
| `codex-review` | `5319e7` | Filed by the **AI Reviewer** from a review run — **you never apply it** |
| `needs-ai-review` | `fbca04` | Goes on a **pull request**, not an issue — `github-gitflow` owns it |

## Step 2.5 — Search for an existing Codex finding before filing

**A review run may already have filed this.** Duplicating a Codex finding buries the
original's fingerprint and splits the discussion, so search **before** creating — the SOP's
dedup rule (`docs/sop/10-ai-review.md`, *Where findings land*: search before filing, the
fingerprint marker making that search exact) applied from this side of the same collision:

```bash
gh issue list -R "$REPO" --state open --search "<subject words>"   # same subject, any title
gh issue list -R "$REPO" --state open --search "[Codex Review]"    # the reviewer's issues
gh issue view <n> -R "$REPO" --json body -q .body | grep -F '<!-- codex-fingerprint:'
```

- **Read the hits, don't count them.** `--search` is a word search: it also returns issues that merely
  *mention* "Codex Review" or the marker name. A collision is only an open issue whose title starts
  with `[Codex Review] ` or whose body carries the literal `<!-- codex-fingerprint: … -->` line.
- The AI Reviewer's issues are titled **`[Codex Review] <claim>`**, carry `codex-review`, and
  their body's **first line is `<!-- codex-fingerprint: … -->`** — that marker is the exact
  match; the title prefix is the cheap one.
- **Match found → do not file.** Comment on the existing issue with whatever the Requester
  added (`gh issue comment <n> -R "$REPO"`), report its number and URL, and stop.
- **No match → file normally.** Say in your reply that the search ran — "no existing Codex
  finding on this subject" is part of the report, not a silent step.

## Step 3 — Write the title and body

**Title:** Conventional-style prefix matching the classification, then a concise imperative
summary — no trailing period.

```
bug: export drops the last row when the filter is active
feat: add a row-highlight toggle to the matrix view
docs: index the skills smoke-test doc in the SOP READMEs
```

> **`[Codex Review]` is reserved** for the AI Reviewer's finding issues
> (`docs/sop/03-issues-and-labels.md`, *Titles*). **No human and no AI Implementer ever
> titles an issue with it** — the prefix is how a reader knows a review run produced the
> issue.

**Body:** the issue is **the specification the PR is judged against**, so it carries the same
headings the repo's issue forms collect, **in the same order** — a `gh`-created issue must
read exactly like a form-created one (`docs/sop/03-issues-and-labels.md`, *A form issue and a
`gh issue create` issue read the same*):

| Label | Headings, in order |
|---|---|
| `bug` | What happened · Expected behavior · **Acceptance criteria** · **Verification plan** · Steps to reproduce · Environment · Out of scope · Affected area |
| `enhancement` | Problem / motivation · Proposed change · **Acceptance criteria** · **Verification plan** · Alternatives considered · Out of scope · Affected area |
| `documentation` | What needs documenting or correcting · **What a reader can now do** · Location · Verification plan · Out of scope · Affected area |

**Omit an optional section rather than renaming it, and never reorder the required ones.**

### The four review sections

| Section | Required on | What goes in it |
|---|---|---|
| **Acceptance criteria** | `bug`, `enhancement` — on `documentation` it takes the heading **"What a reader can now do"** | A checklist of **testable** statements — *"exporting with the filter active includes the last row"*. Not a restatement of the problem. |
| **Verification plan** | `bug`, `enhancement` (optional on `documentation`) | The commands, the data, and the expected result that prove each criterion. |
| **Out of scope** | Optional | What this issue deliberately does **not** change — it stops scope creep, and stops the reviewer flagging what was left alone on purpose. |
| **Affected area** | Optional — one line | The area touched (`export`, `matrix`, `sop`). It becomes the **Conventional Commit scope** on the branch's commits (`docs/sop/02-commits-and-prs.md`). |

Why these are not optional paperwork: the **AI Reviewer** checks the PR against the
acceptance criteria (`docs/sop/10-ai-review.md`) — an issue with none gives the review
nothing to check the diff against, so it falls back to taste — and the **Reporter** closes
the issue against those same criteria, running the verification plan the reviewer already
ran. Keep them short; four sections nobody fills in are worse than two that are honest.

### Derived criteria are marked — never passed off as the Requester's

When the Requester gives no acceptance criteria, **derive them from the description and tag
the block `(derived — confirm)`**:

```markdown
## Acceptance criteria (derived — confirm)

- [ ] Exporting with the filter active includes the last row.
- [ ] The footer's row count matches the exported file's row count.
```

- The marker says these are **your reading, not their words** — it stays in the filed issue,
  and you flag it in your reply so the Requester can correct it.
- Deriving criteria is **not** licence to invent the rest: **never manufacture repro steps,
  environments, or severity** you weren't given. Leave the section out and say what's missing.

**Reference other issues plainly — `#N` or `Refs #N`. Never `Closes` / `Fixes` /
`Resolves #N`**, in the body or anywhere else. Issues in these repos stay open until the
Reporter verifies them against real data; closing keywords would take that decision away.

**No credentials anywhere in the issue** — not in pasted output, not in a screenshot, not
"temporarily" (`docs/sop/09-roles-and-permissions.md`, *Secrets*).

## Step 4 — Create it

```bash
gh issue create -R "$REPO" \
  --title "bug: export drops the last row when the filter is active" \
  --label bug \
  --body "## What happened
Exporting a filtered view writes N-1 rows; the last row is missing.

## Expected behavior
The export contains every row the filtered view shows.

## Acceptance criteria (derived — confirm)
- [ ] Exporting with the filter active includes the last row.
- [ ] The footer's row count matches the exported file's row count.

## Verification plan
npm run test -- export.spec.ts   # expect: all green
Export the 500-row fixture with the date filter on -> the CSV has 500 data rows.

## Steps to reproduce
1. Open the matrix view and apply the date filter.
2. Export to CSV.
3. Compare the row count against the footer.

## Out of scope
The unfiltered export path — see #12.

## Affected area
export

Refs #12"
```

Report back with the **issue number and URL**, plus the two things the Requester can't see:
whether the acceptance criteria were **derived**, and that the Step 2.5 dedup search came
back clean.

## Step 5 — Stop

**Creating the issue is the whole job.** Do not branch, implement, or open a PR off the back
of it unless the Requester asks. "New issue" / "file an issue" is shorthand for **create and
stop** — they're capturing work, not dispatching it (`docs/sop/03-issues-and-labels.md`).

If they ask to file *and* work it, hand off to **`github-gitflow`** for the branch → PR →
(AI review, if the change is risk-tiered) → squash-merge → `fixed-on-develop` flow.

## What happens to the issue afterward (context, not your job here)

- It stays **open** until the **Reporter** — Admin as fallback — verifies the fix against
  real data. Merging its PR must not close it.
- When its PR merges to `develop`, it gets **`fixed-on-develop`** ("merged, awaiting
  verification"). That queue's owner is the Reporter, with the Admin as fallback.
- Invariant: every issue merged to `develop` is **either** labeled `fixed-on-develop` **or**
  closed.
- Closing is **release-gated** — after a `develop` → `main` release, the **Admin** is *asked*
  which shipped issues to close. Never automatic, and never by you.

## Never

- Guess the repo from the folder name, or invent an `origin` remote.
- File an issue with no classification label.
- **File a duplicate of a Codex finding** — run the Step 2.5 search first.
- **Use the `[Codex Review]` title prefix**, or apply the `codex-review` label. Both belong
  to the AI Reviewer alone.
- **File a `bug` or `enhancement` without acceptance criteria and a verification plan** — or
  a `documentation` issue without "what a reader can now do".
- **Present derived criteria as the Requester's** — the `(derived — confirm)` marker stays.
- Use `gh label create --force`.
- Use closing keywords (`Closes` / `Fixes` / `Resolves #N`).
- Apply `critical` to anything that doesn't block a core workflow or risk data loss.
- Invent repro steps, environments, or severity that weren't provided.
- Put a credential in an issue — body, comment, or pasted output.
- Close an issue, or start implementing the fix after filing.
