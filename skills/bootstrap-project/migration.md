# Migration detail (steps 1 and 3-7)

Same hard rules as SKILL.md: diff per file, "yes" per file. Tables: 4 narrow columns or fewer (wide ones break terminal redraw).

## Memory dirs

Auto-memory dir: `$HOME/.claude/projects/<enc>/memory/`, `<enc>` = realpath of the project dir with every `/` and `.` replaced by `-`. A worktree session uses the **main checkout's** dir. Main checkout = parent of `git rev-parse --path-format=absolute --git-common-dir`. Inventory that dir, then each path from `git worktree list` (usually empty). An archive goes next to the dir the entry came from.

## Classify

Compare CLAUDE.md and `.claude/skills/*` with the plugin (contract, `dev-flow`, `testing`). Show a table per file: item, class, proposal.

| Class | Meaning | Action |
|---|---|---|
| same | duplicates the plugin | propose removal (own diff, own "yes") |
| differs | contradicts or tunes the plugin | one question per item: config value (`.claude/dev-flow.json`), project rule (CLAUDE.md or L1 rule), or removed |
| project-only | no plugin counterpart | keep, or move to an L1 rule / L3 doc by topic |

Projects cannot override plugin agents by name; a `.claude/agents/implementer.md` is a separate agent. Customise through `dev-flow.json` (models) and CLAUDE.md / rules.

## Memory inventory

Apply [memory.md](../dev-flow/memory.md). One row per entry.

| Entry | Type | Verdict | Target |
|---|---|---|---|
| file name | user / feedback / project / reference | keep / transfer / already in / archive | file or place |

- **keep**: personal. **transfer**: a diff per target file (STATUS, `docs/decisions.md`, CLAUDE.md, a rule). **already in**: name the place. **archive**: obsolete.
- Order: transfer first (after the "yes" per target file), then `mv` the entry to `memory-archive-YYYY-MM-DD/` next to `memory/`, and remove its line from `MEMORY.md` (diff, "yes"). `mv` is outside the repo: expect a permission prompt. Never delete.

## STATUS

Propose the trimmed file from [templates/STATUS.md](templates/STATUS.md): about 30-40 lines.

- Every removed item names where it lives: commit, PR, doc or journal. Found nowhere: it stays, or goes to the backlog / roadmap doc.
- "Open questions" are questions needing an answer, never tasks or a backlog.
- Set `Updated:` to today's date (session-start warns when it is older than the file's last commit).

## Journals

For each `.superpowers/sdd/<plan>/` whose `progress.md` ends as finished: run [plan-close.md](../dev-flow/plan-close.md) (promote Rulings, STATUS, archive). If its Rulings were already promoted: only move the folder to `.superpowers/archive/<plan>/` and fix doc references. Unfinished: leave.

## Rules

One `.claude/rules/<topic>.md` per topic found while classifying (typical: ops, tests, db, domain, docs).

- `paths:` is a YAML list built from the real directory layout (check the directories exist), e.g. `src/db/**`. Docs: rules with `paths:` load only when a matching file is read, not at session start.
- At most 1.5 KB each: local rules plus "read <doc> section N". Shape: [templates/rule-example.md](templates/rule-example.md).
- Hard rules never live only in a rule (compaction can drop it): keep one line in CLAUDE.md.
- Validate the frontmatter YAML before writing (invalid YAML = the rule loads for every file). Show the check output.
