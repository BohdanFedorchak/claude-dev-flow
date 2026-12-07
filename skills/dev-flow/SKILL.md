---
name: dev-flow
description: Use when planning, dispatching subagents, asking to commit, push or deploy, closing a finished plan, or handling a memory question or "remember this".
---

# dev-flow

Process layer on top of superpowers. The SessionStart contract holds the gates; this skill routes. Projects set models per role in `.claude/dev-flow.json`; everything else here is the plugin's floor (CLAUDE.md may tighten, never loosen).

## Routing

| Doing | Load / read |
|---|---|
| New behaviour | `superpowers:brainstorming` -> `superpowers:writing-plans` -> approval -> `dev-flow:execute-plan` |
| Bug or failing test | `superpowers:systematic-debugging` |
| About to say "done" | `superpowers:verification-before-completion` |
| Writing or changing tests | the project test skill, else `dev-flow:testing` |
| Plan finished | [plan-close.md](plan-close.md) |
| Tidy the project, «уборка» | [cleanup-project](../cleanup-project/SKILL.md) |
| Memory question, "remember this" | [memory.md](memory.md) |
| Reviewer or plan-audit brief | [review.md](review.md) |
| "Commit?" | [report.md](report.md) |
| Any message to the person | [talk.md](talk.md) |
| Branch finished | ask the person; never pick a finishing option yourself |

## Gates (pointers; the contract has the rest)

- Attribution line: ask once per project, store it in `.claude/settings.json` `attribution`. Until answered: none.
- Decisions are discussed before docs change. Specs and plans are not committed until "Commit?".
- Rulings decide HOW, never WHAT: scope, public API, schema, security boundary -> ask.
- Commits, PRs and branch names in English; docs language is the project's call (CLAUDE.md).

## Risk tiers (a plan concept)

Each plan task carries `small | ordinary | risky` with a reason. Raising is always allowed; lowering needs a Ruling. Risky = security, PII, races, migrations, deploy, complex domain.

Models: the gate sets role defaults from `.claude/dev-flow.json`; for a risky task pass `model: opus`. Small tasks are done by the main session (rule in `dev-flow:execute-plan`).
