# <project> - instructions for Claude

This project uses the `dev-flow` plugin (process: `dev-flow` skill; tests: `testing` skill). This file overrides the plugin.

## Working rules

- Docs and journal language: <language>
- Approvers (who may say "yes" to a plan or a commit): <names>
- Docs to read at session start: `docs/STATUS.md`
- Secrets never go in chat or git.

## Testing

- Model: <pyramid | trophy> (see the plugin's `skills/testing/models.md`); chosen <new project | analysed existing: verdict with numbers>
- Levels and naming: <unit `*.test.ts`; integration `*.int.test.ts`; ...>
- e2e smoke: <yes: flows | no | later>
- Commands: <test, integration test, lint, typecheck>
- Quality gates: L1 <complexity limit; ratchet baseline file or none> / L2 <coverage, jscpd report> / L3 <mutation: on or off>
- Project test skill: <none | path>
