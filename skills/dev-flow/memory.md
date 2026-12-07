# Memory

## Rules

- **D1.** Auto-memory holds the person only: role, preferences, feedback, external references. Never project state.
- **D2.** Enforced by the SessionStart contract, this file and the gate hook. The hook denies a memory Write/Edit that has a `type: project` line, including a body line that is only `type: project` (an indented YAML example: rephrase it). The cleanup inventory is the safety net.
- **D3.** Boundary test: "would a second developer need it?" Yes = it goes in the repo, not memory.
- **D4.** Project facts already in memory: transfer them first, then archive the file next to `memory/` as `memory-archive-YYYY-MM-DD/`. Never delete.

## Known gaps of the guard

It is a nudge, not a wall. Passes: `type: "project"` (quoted value), and an Edit that changes only `user` to `project` inside an existing line. The session-start MEMORY.md size warning catches growth.

## Where a fact goes

| Fact | Place |
|---|---|
| Preference, feedback, role | auto-memory (`type: user`, `feedback` or `reference`) |
| Current state, next step, blockers | `docs/STATUS.md` |
| In-plan progress, Rulings | journal `progress.md` |
| Decision beyond one task | `docs/decisions.md` |
| Team rules, commands | CLAUDE.md or `.claude/rules/*.md` |
| Secrets | nowhere |
