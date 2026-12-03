# dev-flow — status

**Updated:** 2026-12-03

## Active work
| Branch | Owner / session | Plan | Last done | Date |
|---|---|---|---|---|
| main | Bohdan + Claude | docs/plans/plan-v1.md | Plan v1 done: Tasks 1–8, final review, two fix rounds, re-reviews approved | 2026-12-03 |

## Now
Plan v1 is complete and ready for the first commit. Tests 277/0, `claude plugin validate .` passes. Repo will be public at `BohdanFedorchak/claude-dev-flow` (MIT).

## Next step
First commit → create the empty public GitHub repo → add remote and push (each with the owner's "yes") → check install from GitHub in an isolated config (incl. dependencies) → pilot on job-radar-api via bootstrap-project.

## Deferred (v1.1)
- gate.sh: MCP names with 2+ `__` and a write verb in a middle segment pass silently (R35).
- session-start.sh: reads stdin with jq without a TTY guard (manual run waits; the harness never blocks) (R35).
- Live-session checks not yet done: `git -C dir push` prompt, deny rules, worktree `cwd`, unmet-dependency behaviour.

## Blockers
None. Commits and pushes only with the owner's explicit "yes".

## Pending decisions
None.
