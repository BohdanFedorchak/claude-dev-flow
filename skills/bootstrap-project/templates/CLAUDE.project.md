# <project> - instructions for Claude

Uses the `dev-flow` plugin (process: `dev-flow` skill; tests: `testing` skill).
Models per role: `.claude/dev-flow.json`; the plugin's other rules are the minimum: this file may add rules, never remove them.

## Product

<2-3 lines: what it is, for whom.>

## Hard rules

- <one line each, e.g. "No raw SQL outside repositories.">
- Docs and journal language: <language>. Approvers (who may say "yes" to a plan or a commit): <names>.
- Secrets never go in chat or git.

## Stack and commands

- <runtime, framework, package manager>
- Run / build / lint / typecheck: <commands>

## Where things are

| What | Where | Read when |
|---|---|---|
| State, next step | `docs/STATUS.md` | resuming work |
| Decisions | `docs/decisions.md` | changing behaviour |
| <topic> | `<doc or dir>` | <task type> |

## Testing

- Model: <pyramid | trophy> (see the plugin's `skills/testing/models.md`)
- Levels and naming: <unit `*.test.ts`; integration `*.int.test.ts`; ...>
- e2e smoke: <yes: flows | no | later>
- Commands: <test, integration test>
- Quality gates: complexity check <limit; baseline file or none> / coverage and duplication check <report or off> / mutation testing <on or off>
- Project test skill: <none | path>
