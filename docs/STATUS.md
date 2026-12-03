# dev-flow — status

**Updated:** 2026-12-03

## Active work
| Branch | Owner / session | Plan | Last done | Date |
|---|---|---|---|---|
| chore/v1.1-small-fixes | Bohdan + Claude | v1.1 small fixes | description in one place, HTTPS note, install block | 2026-12-03 |

## Now
Plan v1 is released: `main` at c09eccc on github.com/BohdanFedorchak/claude-dev-flow (public, MIT). Install from GitHub verified in an isolated config on 2026-12-03: dependencies (superpowers, context7) install automatically, and `--scope project` writes `enabledPlugins`. Small v1.1 fixes are on `chore/v1.1-small-fixes`.

## Next step
Step 4: pilot on job-radar-api in a worktree (branch `chore/dev-flow-pilot`) via `bootstrap-project`, live hook checks there, then trim process sections from the job-radar CLAUDE.md files.

## Deferred (v1.1)
- gate.sh: MCP names with 2+ `__` and a write verb in a middle segment pass silently (R35).
- session-start.sh: reads stdin with jq without a TTY guard (manual run waits; the harness never blocks) (R35).
- Live-session checks not yet done: `git -C dir push` prompt, deny rules, worktree `cwd`.

## Blockers
None. Commits and pushes only with the owner's explicit "yes".

## Pending decisions
None.
