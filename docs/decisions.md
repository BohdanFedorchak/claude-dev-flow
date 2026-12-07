# Decisions

Current decision log of the dev-flow plugin. Behaviour is described in [README.md](../README.md); this file keeps the why. Format, same as `skills/dev-flow/plan-close.md`: `- YYYY-MM-DD — <decision> — <why> (<ref>, <plan>)`, with `<ref>` as `<plan>-R<n>` (e.g. `v1.2-R4`) or `D<n>`.

Two Ruling series exist and both restart at R1. Refs are disambiguated: `v1-R<n>` is a plan-v1 Ruling, `v1.2-R<n>` a plan-v1.2 Ruling, `D<n>` a decision from the v1.2 spec section 4 (`docs/design/2026-12-04-v1.2-design.md`). Rulings that were superseded or purely procedural are not listed.

## plan-v1 (still true of the current code)

- 2026-12-03 — Review package without commits: everything accepted so far is staged (the index is the checkpoint); the package is `git add -N` of new files + `git diff` + `--stat` — subagents never commit, so the diff of the working tree against the index is exactly the current task (v1-R1, plan-v1)
- 2026-12-03 — The gate fails open when `jq` is missing (warning on stderr, normal permission prompts only) — it is a second line behind Claude Code permissions; failing closed would block every Bash call on a machine without jq (v1-R2, plan-v1)
- 2026-12-03 — superpowers is unpinned; drift is detected at session start — its repo tags `vX.Y.Z` while Claude Code resolves ranges against `<plugin>--vX.Y.Z` tags, so a range would fail install; session-start warns when the installed version differs from the tested one (v1-R5, plan-v1)
- 2026-12-03 — Main-session Bash gets no decision from the hook; outward actions are native `permissions` rules written into the project settings by bootstrap — ready-made beats an own shell parser; plugins cannot ship `permissions`, so a project without the template has no commit/push prompt (v1-R13, plan-v1)
- 2026-12-03 — Subagent git is read-only through an allow-list with a fail-closed scan of the whole command text; global options before the subcommand are allow-listed too, any other `-*` denies — a false deny costs a retry, a bypass costs the guarantee (v1-R13 and v1-R17, plan-v1)
- 2026-12-03 — Session-start warns when `.claude/settings.json` has no `Bash(git push` rule in `ask` or `deny`; it reads only that file (rules in `settings.local.json` give a harmless false warning) — the file bootstrap writes and the team shares (v1-R15 and v1-R21, plan-v1)
- 2026-12-03 — The contract is injected on every SessionStart source, so the SessionStart hook has no matcher — gates must not depend on how a session began (v1-R20 and v1-R22, plan-v1)
- 2026-12-03 — Read of `.env` and `.env.*` is denied; `.env.example` stays blocked too because a deny beats an allow, so keep variable names in docs; the deny covers Claude's Read tool, not `cat` through Bash (superseded by v1.3-R2: the Read deny also blocks `cat`/`head`/`tail`/`sed` in Bash, not `grep -r`, scripts or `sh -c`) — fail closed for secrets (v1-R30, plan-v1)
- 2026-12-03 — MCP tools: a read-verb allow-list (get, list, read, search, find, fetch, describe, query, whoami, plus context7 `resolve-library-id` by name), every other `mcp__` tool asks — fail closed like subagent git; the verb is the tool part's leading letters (v1-R32, plan-v1)
- 2026-12-03 — The `ask` rules also cover global options between `git` and the subcommand (`git * push *` plus the bare `git * push`) — recall over precision for prompts; cost: harmless prompts such as `git log --grep push` (v1-R33, plan-v1)
- 2026-12-03 — The `git add -A` deny uses the precise `git -C * add …` forms, not `git * add …` — a deny is a hard block, so a commit message containing "add ." must not trigger it; cost: `git -c x add -A` is not denied (v1-R34, plan-v1)
- 2026-12-03 — With a server name containing `__` the tool part is ambiguous, so every `__` segment of it must be a read tool, else ask — fail closed; cost: a harmless prompt on `mcp__reports__v2__list_items` (v1-R34/R35, plan-v1)

## v1.2 spec decisions (Bohdan, 2026-12-04)

- 2026-12-04 — Auto-memory holds facts about the person only; project facts live in the repo — auto-memory became a second STATUS in the pilot (26 of 34 entries were `type: project`) (D1, plan-v1.2)
- 2026-12-04 — D1 is enforced by contract + skill + a PreToolUse hook; the bootstrap memory inventory is the safety net — prose alone drifts, the hook is a nudge, not a wall (D2, plan-v1.2)
- 2026-12-04 — Boundary test for where a fact goes: "would a second developer need it?" — one question that sorts memory, STATUS, decisions and CLAUDE.md (D3, plan-v1.2)
- 2026-12-04 — Memory migration: transfer first, then archive the file next to `memory/`, never delete — no information is lost, the move is reversible (D4, plan-v1.2)
- 2026-12-04 — `docs/STATUS.md` is ~30-40 lines; an item is removed only if found in git, a PR, docs or the journal; history is the file's git history — STATUS had become a changelog of 71 KB (D5, plan-v1.2)
- 2026-12-04 — CLAUDE.md and project skills are classified against the plugin as same / differs / project-only; each difference is an explicit decision — duplicated rules drift (D6, plan-v1.2)
- 2026-12-04 — Finished journals move to `.superpowers/archive/`, after promoting Rulings that change WHAT or HOW beyond one task to this file — journals stay local, decisions are committed (D7, plan-v1.2)
- 2026-12-04 — Context layers L0 (always) / L1 (by path) / L2 (by task) / L3 (docs on demand) plus hard mechanisms (hooks, permissions) instead of prose where possible; L0 target ≤ 5k tokens — the pilot started at ~40k before any work (D8, plan-v1.2)
- 2026-12-04 — dev-flow owns the plan-execution loop (approach A): own `implementer` and `task-reviewer` agents plus the `execute-plan` skill; superpowers stays for brainstorming, writing-plans, TDD, debugging — keeps the owner's "no commit without yes" rule, saves ~35 KB of loaded-then-overridden SDD text, loose coupling; B (subagents commit) conflicts with the owner's rule, C (pin + CI grep) cannot pin (approach A, plan-v1.2)

## plan-v1.2 Rulings

- 2026-12-04 — The gate sets the role default model through `allow` + `updatedInput` instead of deny-and-retry — verified live: the hook replaced the caller's model and the subagent ran on it (v1.2-R1, plan-v1.2)
- 2026-12-04 — The gate acts on `Skill` calls and reads the skill name from `tool_input.skill`; `superpowers:subagent-driven-development` and `superpowers:executing-plans` are denied with "use dev-flow:execute-plan" — verified live that PreToolUse fires on Skill (v1.2-R2, plan-v1.2)
- 2026-12-04 — The memory guard matches `Write`/`Edit` under `$HOME/.claude/projects/*/memory/*` — auto-memory writes arrive as Write with an absolute path (v1.2-R3, plan-v1.2)
- 2026-12-04 — A plugin agent is addressed as `dev-flow:<role>` and a project `.claude/agents/<role>.md` does not override it; customisation is `.claude/dev-flow.json` (models per role) plus CLAUDE.md and `.claude/rules` — verified live; the gate matches only `dev-flow:<role>` (v1.2-R4, plan-v1.2)
- 2026-12-04 — `.claude/rules/*.md` with a valid `paths:` list loads only when a matching file is read, not at session start — verified live; L1 rules hold, and hard rules never live only in L1 (v1.2-R5, plan-v1.2)
- 2026-12-04 — A body line that is only `type: project` is denied by the memory guard, even in a quoted YAML example — the rule is any whole line; Claude sees the reason and can rephrase (v1.2-R6, plan-v1.2)
- 2026-12-04 — Known gaps of the memory guard are accepted and listed in `memory.md`: a quoted value `type: "project"` and an Edit that flips `user` to `project` inside an existing line pass — the guard is a nudge for D2, the session-start MEMORY.md size warning catches growth (v1.2-R7, plan-v1.2)
- 2026-12-04 — A narrow re-review of a fix that relaxes a security check runs on the strong model (Opus), not the cheap one — a missed bypass costs the guarantee, extra tokens cost little (v1.2-R8, plan-v1.2)
- 2026-12-04 — The subagent git scan stays fail-closed for grep/rg patterns, so `grep "git push" …` in a subagent is denied (known false positive) — three rounds found five bypass classes that really ran git; a blocklist over shell parsing never converges, a false deny costs one retry (v1.2-R11, plan-v1.2)
- 2026-12-04 — Claude Code may refuse report files from subagents: the implementer writes its report to the named path, else returns it in the reply, and the main session saves it — one extra line of text instead of a blocked task (v1.2-R13, plan-v1.2)
- 2026-12-04 — The test-skill rule in both agents is unconditional ("always load exactly one test skill; a one-line case is no exception") — a softer wording was skipped in a live scenario; the agent `skills:` preload was not used because it would load the generic skill even when the project has its own (v1.2-R14, plan-v1.2)

<!-- Skipped as procedural: v1.2-R9 and v1.2-R10 (rounds of the abandoned grep rule, folded into v1.2-R11), v1.2-R12 (who runs scenario tests). -->

## v1.3 (spec decisions and Rulings)

- 2026-12-07 — Approach A over B: core permission rules (commit/push/deploy asks, `.env` denies) stay in the project's `.claude/settings.json`, not in the hook — native rules are ready-made and shared with the team; B would need an own shell parser in the hook, and without jq every prompt would disappear (the hook fails open);  v1-R13 reaffirmed (v1.3 spec §4, plan-v1.3)
- 2026-12-07 — Plain-language rule for text shown to the person: `skills/dev-flow/talk.md`; internal labels (layer names, decision and Ruling ids) are never shown; person-facing examples in skills are ```say blocks and a test label-checks them — the `say` fence is a marker for that test and is never printed (v1.3 spec §5.1, plan-v1.3)
- 2026-12-07 — Setup never changes the project's own code or tests: a gap (no tests, lint, CI) is a proposal recorded in STATUS "Next step", started only as ordinary work after a yes — a setup skill that rewrites code is a surprise diff (v1.3 spec §5.2, plan-v1.3)
- 2026-12-07 — Quick start (`bootstrap-project`) and cleanup (`cleanup-project`) are split — writing what is missing is cheap and safe, tidying an old project is a larger decision with its own pick list; session-start only hints at cleanup (v1.3 spec §5.2 and §5.3, plan-v1.3)
- 2026-12-07 — The template no longer writes the `attribution` key — the default is Claude Code's own; the key is written only when the person asks, so setup does not override a choice nobody made (v1.3 spec §5.2, plan-v1.3)
- 2026-12-07 — Secret-file rules use `Read(//**/.env)` and `Read(//**/.env.*)` (wrangler: `.dev.vars` forms) — live check showed `Read(//**/.env*)` denies Read and `cat`/`head` of `.env` files at any depth, case variants, and from a worktree by absolute path; `.envrc` and `prod.env` are not covered (v1.3-R2, plan-v1.3)
