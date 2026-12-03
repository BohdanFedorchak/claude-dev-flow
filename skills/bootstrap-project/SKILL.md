---
name: bootstrap-project
description: Use when setting up dev-flow in a project, on the session-start hint "run /dev-flow:bootstrap-project", or when a project has no Testing section in CLAUDE.md or no commit/push prompts in .claude/settings.json - new or existing repository.
---

# bootstrap-project

Sets a project up for dev-flow: project CLAUDE.md (with a «Testing» section), `.claude/settings.json`, `docs/STATUS.md`, `.gitignore`. Templates live in [templates/](templates/). The test models, e2e choice and gates L1-L3 are defined once in the plugin's `skills/testing/models.md` - read it, do not restate it here or in your questions beyond one line per option.

## Hard rules

- **Analyse first, ask second, write last.** Read the project before the first question.
- **One question at a time.** Wait for the answer; recommend an option with a reason.
- **Never overwrite or delete anything.** Existing file: show a diff (merge or append), write only after an explicit "yes" for that file. One file, one approval.
- **Write nothing before approval.** Until then the output is analysis, questions and proposed diffs.
- No commits, no pushes. Leave changes in the working tree.
- Secrets: never read `.env*` values; names of variables only.

## Step 1 - Detect

Check what exists: `CLAUDE.md`, `.claude/settings.json`, `docs/STATUS.md`, `.gitignore`, test files, lockfile. Source files (not just config) present = **existing project**; empty or scaffold-only = **new**. Say which one you decided and why.

## Step 2a - Existing project: analyse

Look, do not assume. Collect, with numbers:

- package manager (lockfile), framework and key library versions, `tsconfig` strictness, lint/format config, CI steps;
- test levels and file naming, runners and commands, real vs mocked DB, e2e presence, support folder, count per level, skipped count; read ~3 sample tests per level;
- `git log -20` for commit style; branch names in use.

Present a **verdict**: what exists (not what "should" be), the closest preset from `models.md`, the numbers. Then FOLLOW the project's model. Disagreements go to STATUS «Pending decisions», not into the current task. Almost no tests: treat as new.

## Step 2b - New project

Ask the Step 3 questions in order. The first task of the project is the test harness plus the CI checks that run L1.

## Step 3 - Questions (one per turn, in this order)

Skip a question the project already answers; confirm it instead.

1. Test model: pyramid or trophy (new project; existing - confirm the verdict). Recommend from the rule of thumb in `models.md`.
2. e2e smoke before deploy: yes / no / later (3-5 critical flows).
3. Quality gates: L1 complexity limit (existing: ratchet baseline), L2 coverage + duplication report, L3 mutation on demand. Ask yes/no per level, L1 first.
4. Docs and journal language (project decision; plugin files are English; chat language is personal).
5. Approvers: who may give the "yes" to a plan or a commit.
6. Attribution (AI co-author line): none / default Claude lines / custom text. Until answered the template keeps it empty = none.
7. Project deploy scripts to add to `permissions.ask` (replace the `./scripts/deploy *` placeholder or remove it).

## Step 4 - Propose (still nothing written)

For each target show the exact content or diff:

- **`CLAUDE.md`**: none -> create from [templates/CLAUDE.project.md](templates/CLAUDE.project.md) filled with the answers. Exists -> append a short pointer block (about 5 lines: uses dev-flow, Testing section, docs language, approvers) with the «Testing» section; never rewrite existing text. The section heading must be exactly `## Testing` (`###`-`######` also count; `# Testing` or `## Testing & CI` do not - session-start checks it and otherwise shows the bootstrap hint).
- **`.claude/settings.json`**: none -> [templates/settings.json](templates/settings.json). Exists -> **merge diff**: add the template's `extraKnownMarketplaces`, `enabledPlugins`, `permissions.ask`/`deny` entries that are missing; keep every existing key and rule (e.g. `allow`); union the arrays, no duplicates; `attribution` is added only per the Step 3 attribution answer (none = empty value, default = omit the key), shown as its own diff line - never added silently on merge. Drop the `./scripts/deploy *` placeholder if the project has no deploy script (or replace it with the real script from the deploy question).
- **`docs/STATUS.md`**: none -> [templates/STATUS.md](templates/STATUS.md) (date / Active work table / Now / Next step / Blockers / Pending decisions; the table comes first so the session-start excerpt keeps it). Exists -> only propose adding a missing "Active work" table and "Pending decisions" section.
- **`.gitignore`**: add `.superpowers/` (the journal is not committed) if absent; append only.

Explain what the permission rules do: `ask` prompts before commit/push/deploy, even in auto mode; `deny` blocks `git add -A`/`--all`/`.`/`-u`/`--update` (also as `git -C <dir> add ...`; not `git -c x add -A`) and Claude's Read tool on `.env` and `.env.*` in every mode (not `cat .env` via Bash). `.env.example` is blocked too (a deny cannot be overridden) - put variable names in docs. They enforce "nothing outward without approval" and "secrets never in chat or git". The `git * <sub>` rules also catch global options before the subcommand (`git -C dir push`), at the cost of some false prompts (`git log --grep push`). A rule still matches only the command as written (`env git push`, `/usr/bin/git push` slip through) - rules are guard rails, not a security boundary.

## Step 5 - Write

After an explicit "yes" per file, write exactly the approved content. Then:

1. Validate settings: `jq . .claude/settings.json`.
2. Tell the person: the SessionStart hint disappears on the next session; teammates must trust the folder before `extraKnownMarketplaces` applies; `.claude/settings.local.json` is personal.
3. Existing project: list what went to «Pending decisions». New project: name the first task (test harness + CI).
4. Do not commit. Ask "Commit?" only per the dev-flow report format.
