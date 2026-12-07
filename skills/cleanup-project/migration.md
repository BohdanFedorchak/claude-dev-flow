# Cleanup steps (classify, memory, STATUS, journals, rules)

Same hard rules as [SKILL.md](SKILL.md): diff per file, "yes" per file. Tables: 4 narrow columns or fewer (wide ones break terminal redraw). Tables and wording shown to the person follow [talk.md](../dev-flow/talk.md); the labels in these instructions (Ruling, class names) are for Claude and are never said as is.

## Memory dirs

Auto-memory dir: `$HOME/.claude/projects/<enc>/memory/`, `<enc>` = realpath of the project dir with every `/` and `.` replaced by `-`. A worktree session uses the **main checkout's** dir. Main checkout = parent of `git rev-parse --path-format=absolute --git-common-dir`. Inventory that dir, then each path from `git worktree list` (usually empty). An archive goes next to the dir the entry came from.

## Classify

Compare CLAUDE.md and `.claude/skills/*` with the plugin (its start-of-session rules, `dev-flow`, `testing`). Show a table per file: item, what it is, proposal.

| What it is | Meaning | Action |
|---|---|---|
| duplicate | repeats the plugin | propose removal (own diff, own "yes") |
| differs | contradicts or tunes the plugin | one question per item: config value (`.claude/dev-flow.json`), project rule (CLAUDE.md or a path rule), or removed |
| project-only | no plugin counterpart | keep, or move to a path rule / a doc read on demand, by topic |

Projects cannot override plugin agents by name; a `.claude/agents/implementer.md` is a separate agent. Customise through `dev-flow.json` (models) and CLAUDE.md / rules.

Always **differs**, whatever the wording: a pointer to `superpowers:subagent-driven-development` or `superpowers:executing-plans` (plans run through `dev-flow:execute-plan`; the gate denies those two), and old quality-gate names in project text (`L` plus a digit 1-3): propose the current names, L1 = complexity check, L2 = coverage and duplication check, L3 = mutation testing. The same letters as context layers (L0-L3: loaded every session, by path, by task, on demand) are not gates: rewrite them in those plain words.

## Memory inventory

Apply [memory.md](../dev-flow/memory.md). One row per entry.

| Entry | Type | Verdict | Target |
|---|---|---|---|
| file name | user / feedback / project / reference | keep / transfer / already in / archive | file or place |

- **keep**: personal. **transfer**: a diff per target file (STATUS, `docs/decisions.md`, CLAUDE.md, a rule). **already in**: only when the target text exists in the repo now (grep it; name the file); text that a later step of this cleanup would write is **transfer**, not "already in". **archive**: obsolete.
- Order: transfer first (after the "yes" per target file), then `mv` the entry to `memory-archive-YYYY-MM-DD/` next to `memory/`; remove its line from `MEMORY.md` only after the `mv` succeeded (diff, "yes"). `mv` is outside the repo: expect a permission prompt; refused: stop, leave `MEMORY.md` as is, give the person the commands. Never delete, even when asked to: archiving is the "delete".

## STATUS

Propose the trimmed file from [templates/STATUS.md](../bootstrap-project/templates/STATUS.md): about 30-40 lines.

- Every removed item names where it lives: commit, PR, doc or journal. Found nowhere: it stays, or goes to the backlog / roadmap doc.
- "Open questions" are questions needing an answer, never tasks or a backlog.
- The trimmed file uses the template's English headings (`Updated:`, `## Now`, `## Next step`, `## Blockers`, `## Open questions`), even when the old file had headings in another language: rename them in the diff; the content keeps its language.
- Never copy the old file into the repo (no archive or history copy): its git history keeps it.
- A file of 40 lines or fewer and only the headings are wrong: rename the headings in the diff and change nothing else.
- Session-start reads the headings by exact match and shows at most 400 characters per section: keep the first lines of each section the important ones.
- Set `Updated:` to today's date (session-start warns when it is older than the file's last commit).
- A lone root `STATUS.md` (no `docs/STATUS.md`) that is not the template: offer to move it to `docs/STATUS.md` (own diff, own "yes"); fix links to it. Identical to the template: ask before deleting. Root `STATUS.md` with its own content next to `docs/STATUS.md`: merge what is still true into `docs/STATUS.md` (own diff, own "yes"), then ask before deleting the root file.

## Journals

For each `.superpowers/sdd/<plan>/` whose `progress.md` ends as finished: run [plan-close.md](../dev-flow/plan-close.md) (promote Rulings, STATUS, archive). "Already promoted" only after checking each Ruling of that journal in `docs/decisions.md`: one not found there is promoted now. Only when all are there: move the folder to `.superpowers/archive/<plan>/` and fix doc references. Unfinished: leave. To the person, name each decision by what it says, never by its journal id.

## Rules

One `.claude/rules/<topic>.md` per topic found while classifying (typical: ops, tests, db, domain, docs).

- `paths:` is a YAML list built from the real directory layout (check the directories exist), e.g. `src/db/**`. Docs: rules with `paths:` load only when a matching file is read, not at session start.
- A rule needed before any matching file is read (talk or spec stage, before code is opened) stays in CLAUDE.md: a path rule would load too late.
- At most 1.5 KB each: local rules plus "read <doc> section N". Shape: [templates/rule-example.md](../bootstrap-project/templates/rule-example.md).
- Hard rules never live only in a rule (compaction can drop it): keep one line in CLAUDE.md.
- Validate the frontmatter YAML before writing (invalid YAML = the rule loads for every file). Show the check output.
