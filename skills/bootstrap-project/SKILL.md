---
name: bootstrap-project
description: Use when setting up dev-flow in a project, on the session-start hint "run /dev-flow:bootstrap-project", when CLAUDE.md has no Testing section or .claude/settings.json no commit/push prompts, or when migrating an existing project to the v1.2 layers.
---

# bootstrap-project

Sets a project up for dev-flow: slim CLAUDE.md with a Testing section, `.claude/settings.json`, `docs/STATUS.md`, `.claude/rules/`, `.gitignore`. Templates: [templates/](templates/). Test models and gates L1-L3 live in the plugin's `skills/testing/models.md`: read it, do not restate it. Memory and plan-close rules: `skills/dev-flow/memory.md`, `skills/dev-flow/plan-close.md`: link, do not restate.

## Hard rules

- **Analyse first, ask second, write last.** Read the project before the first question.
- **One question per turn.** Recommend an option with a reason.
- **Diff per file, write after "yes" for that file.** Nothing is written before approval.
- **Never delete content silently.** Removing text that duplicates the plugin or another file is allowed, as its own diff after its own "yes". Memory entries are archived, never deleted.
- No commits, no pushes. Leave changes in the working tree.
- Secrets: never read `.env*` values; names only.

## Steps

1. **Detect.** `CLAUDE.md` (size, "read at start" lines), `.claude/{settings.json,skills,rules}`, `docs/STATUS.md`, `.gitignore`, `.superpowers/sdd/*` journals, tests, lockfile, untracked template copies at the root. Auto-memory dirs of the main checkout and each worktree ([migration.md](migration.md#memory-dirs)). Source files present = existing project; else new. Say which and why.
2. **Analyse** (existing). Package manager, framework, lint, CI, test levels and runners, real vs mocked DB, e2e, `git log -20`. Verdict with numbers **in chat only**; files record the model and commands, never counts. Follow the project's model; disagreements become Open questions. Almost no tests: treat as new. Then ask the Questions below (one per turn) before any proposal.
3. **Classify** CLAUDE.md and project skills against the plugin: same / differs / project-only ([migration.md](migration.md#classify)).
4. **Memory inventory**: keep / transfer / already in / archive ([migration.md](migration.md#memory-inventory)).
5. **STATUS trim** to about 30-40 lines ([migration.md](migration.md#status)).
6. **Journals**: finished ones are closed or archived ([migration.md](migration.md#journals)).
7. **Rules (L1)**: `.claude/rules/*.md` per topic ([migration.md](migration.md#rules)); example: [templates/rule-example.md](templates/rule-example.md).
8. **Settings.** [templates/settings.json](templates/settings.json) core, plus `ask` rules for stack tools detected (lockfile, `package.json` scripts, `ops/`): every form, `<tool> ...`, `<pm> <tool> ...`, `<pm> run <script>` (e.g. `pnpm drizzle-kit migrate`, `pnpm run db:migrate`). A rule ending in ` *` (its only wildcard) also matches the bare command: no bare duplicates. Keep only the detected package manager's `publish` line. Existing file: merge diff, keep every existing key and rule, union arrays. `attribution` follows question 6 (none = empty, default = omit the key). [templates/dev-flow.json](templates/dev-flow.json) only when the project wants different models. After writing either file run `jq .` on it; show the output and stop on failure.
9. **CLAUDE.md** from [templates/CLAUDE.project.md](templates/CLAUDE.project.md), at most 4 KB, no numbers: one diff that also carries step 3's decisions (removals, kept project-only text). The heading must be exactly `## Testing` (`###`-`######` also count; `# Testing` or `## Testing & CI` do not: session-start checks it and otherwise shows the bootstrap hint).
10. **.gitignore**: `.superpowers/sdd/` and `.superpowers/archive/` (journals stay local; promoted decisions are committed).
11. **Report** what changed and ask "Commit?" per dev-flow `report.md`. Offer `/context` before and after for the numbers. Bump `Updated:` in STATUS.

## Questions (one per turn, in order)

Skip what the project already answers; confirm it.

1. Test model: pyramid or trophy (existing: confirm the verdict). Recommend by the rule of thumb in `models.md`.
2. e2e smoke before deploy: yes / no / later (3-5 critical flows).
3. Gates: L1 complexity (existing: ratchet baseline), L2 coverage + duplication, L3 mutation on demand. yes/no each, L1 first.
4. Docs and journal language (plugin files are English).
5. Approvers: who may say "yes" to a plan or a commit.
6. Attribution (AI co-author line): none / default Claude lines / custom text.
7. Models per role, only if they differ from the defaults.

Stack tools found in step 8 are shown as a proposal, not asked one by one. Keep proposal tables to 4 narrow columns or fewer.

## What the rules do

`ask` prompts before commit, push, tag, publish and other outward actions, even in auto mode. `deny` blocks `git add -A`/`--all`/`.`/`-u`/`--update` (also `git -C <dir> add ...`) and Claude's Read of `.env`, `.env.*` (`.env.example` too: put variable names in docs), plus `cat .env*`, `printenv`, `env` via Bash. The `git * <sub>` forms catch global options (`git -C dir push`) at the price of some false prompts. Rules match the command as written (`env git push` slips through): guard rails, not a security boundary.

Tell the person: the hint disappears next session; teammates must trust the folder before `extraKnownMarketplaces` applies; `.claude/settings.local.json` is personal.
