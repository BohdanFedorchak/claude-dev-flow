---
name: bootstrap-project
description: Use when setting up dev-flow in a project, on the session-start "not set up here" hint, when the person says "set up" / «настрой», or to re-run setup after a plugin update.
---

# bootstrap-project (quick start)

Read the project, send ONE proposal, the person picks numbers, you apply. Everything the person reads follows [talk.md](../dev-flow/talk.md). The `say` blocks below are examples of the shape; the fence and the word `say` are never part of the message: send it as plain text, not in a code block. Templates: [templates/](templates/). Test models and quality gates: `skills/testing/models.md` (read it, do not restate).

## Hard rules
- Read first, silently. No questions before the proposal (a needed one becomes a numbered item in it); nothing written before the pick.
- Never read `.env*` values (names only). No commits, no pushes: leave changes in the working tree.
- Write only target paths: `CLAUDE.md`, `docs/STATUS.md`, `.claude/settings.json`, `.claude/rules/*`, `.claude/dev-flow.json`, `.gitignore`. Read templates from the plugin; never write template copies into the project.
- A pick approves additions. Anything that removes or moves text: show the diff, wait for its own "yes". Never delete silently; memory is archived, never deleted.

## Steps
1. **Read silently.** `CLAUDE.md` (bytes), `.claude/{settings.json,rules,skills}`, `docs/STATUS.md`, `.gitignore`, memory size, lockfile and package manager, framework, tests and runners, real vs mocked DB, lint, typecheck, CI, e2e, `git log -20`, stray template copies at the root (`CLAUDE.project.md`, `STATUS.md`). Numbers stay in chat, never in files.
2. **One proposal message** (setup block, gaps block, pick line). `[детали]`/`[почему?]` expand on request: the ask list, the deny list, then «full file — N lines, show?»:

```say
Посмотрел проект: Node + pnpm, Hono, vitest (≈120 тестов, БД
мокается), CI есть, CLAUDE.md 9 KB, перед push не спрашивает.

Настройка Claude (рекомендую все):
 1. Спрашивать перед commit/push/publish, не читать .env.   [детали]
 2. Как запускать тесты → в CLAUDE.md; модель: пирамида.     [почему?]
 3. docs/STATUS.md — один короткий файл «где мы сейчас».
 4. CLAUDE.md 9 KB грузится в каждую сессию → сжать до ~3 KB. [детали]

Пробелы в проекте (не трогаю, если не выберешь):
 5. Нет проверки типов в CI — ошибки типов доходят до ревью.
 6. БД в тестах только мокается — миграции не проверяются.

Какие номера? (по умолчанию 1–4)
```

3. **Apply** what was picked. One line per written file, `✓ <path> — <what it does>`; anything that removes or moves text: diff + own "yes". After JSON run `jq .`; stop on failure.
4. **Close** (offer `/context` before and after), then run `git status --porcelain`: every new or changed path must have been announced; otherwise show it and ask, never delete. Then "Commit?" per [report.md](../dev-flow/report.md).

```say
Готово. Claude теперь спрашивает перед commit/push, тесты: pnpm test.

Пробел 6 (миграции не проверяются) записал в STATUS → «Next».
Начать его сейчас? Это отдельная задача: обсудим → план → работа.

Ещё можно навести порядок: старая память (33 записи), 2 закрытых
журнала. Скажи «уборка», когда захочешь.

Коммитить?
```

## Setup items (only when needed)
- **Permissions**: [templates/settings.json](templates/settings.json) plus `ask` rules for detected stack tools (lockfile, `package.json` scripts, `ops/`): every form `<tool> ...`, `<pm> <tool> ...`, `<pm> run <script>`; a rule ending in ` *` also matches the bare command; only the detected package manager's `publish` line. Wrangler (`wrangler.toml` / `wrangler.jsonc` / dependency) adds `Read(//**/.dev.vars)`, `Read(//**/.dev.vars.*)`. Existing file: merge, keep every existing key and rule (union).
- **`## Testing`** in CLAUDE.md from [templates/CLAUDE.project.md](templates/CLAUDE.project.md), at most 4 KB, no numbers. The heading must be exactly `## Testing` (`###`-`######` also count; `# Testing` or `## Testing & CI` do not: session-start checks it).
- **`docs/STATUS.md`** from [templates/STATUS.md](templates/STATUS.md); bump `Updated:` only when creating it.
- **`.gitignore`**: one entry `.superpowers/` (journals stay local).
- **`.claude/dev-flow.json`** ([template](templates/dev-flow.json)): only when asked for other models.
- **Cleanup items that cost every session** (CLAUDE.md > 4 KB, MEMORY.md over target) may be listed; picking one runs the matching section of [migration.md](../cleanup-project/migration.md) inline (read it first); STATUS and journals are not listed here: name [`cleanup-project`](../cleanup-project/SKILL.md) for them.

## Defaults (shown inside the items, changeable; ask only if the project gives no answer and the default could be wrong)
| What | Default |
|---|---|
| Test model | the project's own; new: by the rule of thumb in `models.md` |
| e2e smoke | later |
| Quality gates | complexity check / coverage and duplication check / mutation testing: off (complexity check offered as "later" for existing projects) |
| Language | the person's |
| Approvers | the person running setup |
| Attribution | omit the key (Claude Code's own lines); write it only when asked, never empty strings |
| Models per role | plugin defaults |

## Gaps (one line each on what the flow loses)
No or few tests, no lint, no typecheck, no CI, DB only mocked, no e2e for a deployable app. Quick start never changes the project for a gap. A picked gap goes to STATUS "Next step" (STATUS missing and not picked: say where it would go and ask), then offer to start it as ordinary work.

## What the rules do
`ask` prompts before commit, push, tag, publish and other outward actions, even in auto mode. `deny` blocks `git add -A`/`--all`/`.`/`-u` and Claude's Read of `.env` and `.env.*` at any depth (`.env.example` too: keep variable names in docs; `.envrc`, `prod.env` are not covered). Guard rails, not a security boundary. Teammates must trust the folder before the plugin's marketplace entry in the settings applies.

**Re-run**: propose only what is missing or outdated against the template: permission rules (new `.env` forms, stack add-ons), `## Testing`, `docs/STATUS.md`, the `.gitignore` entry; keep every existing rule. An existing CLAUDE.md is never rewritten from the template (only a missing `## Testing` section is added); STATUS content and date are not setup items.
