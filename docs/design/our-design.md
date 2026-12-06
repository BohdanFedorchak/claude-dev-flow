# Our design (approved by the developer, 2026-12-03) — dev-flow plugin
> Historical — current behaviour: README + docs/decisions.md

Context: developer (frontend background, learning backend/architecture) works solo on two repos (API: Hono + Drizzle + Postgres; Web: Vue 3 + PrimeVue + TanStack Query), process grew in their CLAUDE.md files and per-project memory, copies already drifted. Goal: one plugin usable on any project, ready for teammates.

## Three levels
1. Personal (~/.claude/CLAUDE.md, only the developer): who they are; explain decisions & name patterns, link to known concepts; reading list; chat in Russian, short, one question at a time; "lf" = "да" (wrong keyboard layout); explain server/ops steps before doing them; term "staging"; notification hooks.
2. Plugin (generic, for anyone) — skills `dev-flow`, `testing`, `bootstrap-project`; dependencies superpowers + context7 (plugin.json `dependencies`, marketplace `allowCrossMarketplaceDependenciesOn`).
3. Project repo (in git): CLAUDE.md (about, stack, commands, doc tables "what to read when / how to update", project rules e.g. access by permission not role, prettier scope, contract generation), `.claude/settings.json` (ask-permissions on commit/push/deploy/migrations, `attribution`, `extraKnownMarketplaces` + `enabledPlugins`; teammate still runs `claude plugin install … --scope project` once — README), `.claude/skills/` (project test skill with specifics), `docs/` (STATUS, roadmap, architecture, deploy, plans).

## dev-flow rules
Gates:
- No implementation without explicit approval of the person running the session (project-specific approvers — in project CLAUDE.md).
- Commit / push / deploy / external services — only with approval of that specific action; subagents never commit (changes stay in working tree).
- Decisions discussed first; docs changed only after approval, saying what else it affects.
- Secrets never in chat or git; human enters values.
Execution:
- Strict TDD: show failing test run first.
- Code is written by an implementer subagent. EXCEPTION small task — ALL of: no new behaviour (typo/text/doc/config/rename/dep bump/one-line fix with existing test), 1–2 files, not risky (security, PII, races, migrations, deploy) → main session does it after approval, TDD if code, no reviewer, typecheck/lint/tests instead.
- Models: main session Opus; implementer Sonnet; risky task implementer Opus via Ruling; analysis/design/plan audit/final branch review Opus; ordinary task review Sonnet; re-review Sonnet; risky task review Opus. Model set explicitly in each subagent call; deviation = Ruling.
- Review fixes → fresh implementer subagent (brief + report + review findings + diff), never resume the old one (anchoring, bloated context).
- context7 when writing and reviewing; stale API = finding (Important if modern replacement); enable lint rule where one exists; every brief says "check API with context7".
- Specialist reviewers by risk (e.g. DB architect on Opus for SQL/schema/migrations, also at spec time), briefed with brief+report+diff, never with main session's conclusions.
- Cheap review fixes proposed before commit; "cheap" = fits the same fix round; otherwise journal as deferred with reason.
- Prefer ready-made tools; honest size estimate before approval.
- Journal `.superpowers/sdd/<plan>/progress.md` (gitignored) + briefs/reports/diffs; decisions as `Ruling: what — why — cost of error`; done tasks never rerun; plan files immutable after start.
- Long plan: new main session per task; handoff through docs/STATUS.md + journal.
Git:
- Commits/PR/branches in English (What / Checks); docs language = project decision.
- Stage explicit paths only, never `git add -A`; check `git status` (other sessions share the tree).
- Subagents: git read-only (no checkout/switch/pull/reset/stash/commit/push); check current branch before commit.
- Folder busy with another session → propose sibling worktree.
- AI attribution: ask per project before first commit/PR, record in project `.claude/settings.json` `attribution`; default until answered — none.
Reports:
- Before "commit?": what was done per module, what it enables, checks (tests RED→GREEN counts, typecheck/lint, review findings fixed/deferred), caveats, ASCII tree of changed files (🆕/✏️ + purpose), flow diagram if relevant, then "Commit?".
- Task checklist ✅⏳⬜ in every plan-execution status.
- "How to check locally" block with every "done".
- Review findings explained plainly: what happens → why bad → what we do.
Principles:
- KISS: simplest solution that solves today's task; YAGNI; first remove / reuse / ready-made; if not explainable in two sentences — look for simpler; size estimated before approval.
- DRY: one decision lives in one place; merge when places change for the same reason; similar code changing for different reasons is not duplication; when unsure — rule of three.
- From unclebob/ub-mode: subtract before you add; make illegal states impossible; parse at the boundary, trust inside; idempotent operations; test behaviour not implementation; attack the premise after two failed fixes sharing one premise. (ub-mode itself not installed: its "commit often, push to main" conflicts with gates; rest duplicates superpowers.)
Optional UI skills (later): persona reviews (salesperson, newcomer, UX expert) of mockups; mockups on the project's design system / snapshots of real screens; headless browser check with mocked /api.

## testing skill
Model: presets pyramid / trophy. New project → choose at bootstrap. Existing → analyse (levels, real vs mocked DB, e2e, runners, naming), show verdict with numbers, record, then FOLLOW the project's model; changing model = separate decision; almost no tests → choose like new. e2e is part of the choice: thin smoke 3–5 critical flows before deploy — yes/no/later. Recorded in project CLAUDE.md «Testing» (model, levels, commands); project test skill only when rules grow.
Rules: 1 level by model, all variants at the lowest level, one representative case above; 2 each test catches its own breakage, one test one rule, variants via table, don't test libraries field by field, no checkbox tests, test behaviour not implementation (if it passes when functions return nothing — delete); 3 after error nothing changed (data, events, sent), side effects by type + key fields + exactly one, access table 403/404 + error code if project has access control; 4 mock only external/uncontrollable, own module mock needs a comment, DB real or not per model; 5 determinism: explicit order, time as parameter/fixed, no sleep, poll async; 6 isolation: own data, unique tag per file, clean only own; 7 run one file then all, report skipped count = 0; 8 shared helpers from support folder, no copies, names "condition → result", no task numbers, split big files; 9 UI: query as the user sees (role/text), mock network at the boundary not own composables; 10 test library API via context7. Reviewer checklist mirrors 1–10. With a project test skill: generic = principles, project = specifics. Without: find 2–3 recent test files as samples, follow them, offer to record findings in CLAUDE.md.
Quality gates (chosen at bootstrap/analysis, recorded next to model): L1 always in CI, blocking — function complexity (~10–15), existing project via ratchet baseline; L2 report only — coverage and duplication (jscpd) for implementer/reviewer, no % threshold, DRY rule decides; L3 on demand — mutation testing (Stryker incremental, changed files) for risky/domain tasks at final review; surviving mutant → fix or justify.

## bootstrap-project
New project: create CLAUDE.md template, .claude/settings.json, docs/STATUS.md, journal .gitignore; ask test model, e2e, gates, attribution. Existing project: analyse, verdict, record; nothing overwritten without approval.
