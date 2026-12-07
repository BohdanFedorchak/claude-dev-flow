# Plan v1.3 — human-sized setup

> **For agentic workers:** run with `dev-flow:execute-plan` (the v1.2 loop: nobody commits, main session stages explicit paths after each accepted task, review package = working tree vs index). The plugin is not loaded from this tree in the main session: dispatch `general-purpose` with "role contract = `agents/<name>.md` body" and the model set explicitly (v1.2 HANDOFF note). Scenarios (nested `claude -p --plugin-dir`) are run by the main session, unsandboxed, after implementer DONE (v1.2-R12). Steps use `- [ ]`.

**Goal:** dev-flow 0.3.0 — setup as one short, project-tailored proposal; tidying as a separate optional conversation; plain language in everything the person reads; the 14 pilot findings closed.

**Architecture:** Skills and templates change; hooks change only in `session-start.sh` (new checks, merged hint lines). `bootstrap-project` becomes the quick start; a new `cleanup-project` skill takes over `migration.md`. A shared `skills/dev-flow/talk.md` holds the rules for person-facing text, and a test checks person-facing text for internal labels. Core permission rules stay in the project's `.claude/settings.json` (spec §4, approach A).

**Tech Stack:** bash 3.2, jq, perl (already used by session-start), Claude Code plugin format.

**Spec:** `docs/design/2026-12-07-v1.3-design.md` (approved 2026-12-07). Read it before any task; § refers to it. The appendix screens are the target shape.

## Global Constraints

- Plugin files in **English**. Person-facing examples inside skills may be in Russian (the appendix screens) or English.
- **Nobody commits.** Subagents git read-only; changes stay in the working tree.
- Scripts: bash 3.2, `jq` required (fail-open + stderr warning), no here-docs, no `timeout` binary (`perl -e 'alarm N; exec @ARGV'`).
- Tests: `tests/run.sh` table-driven; TDD (RED with counts, then GREEN); whole suite green, skipped = 0. Test fixtures only under a `mktemp -d` dir checked to exist (v1.2 Task 4 incident).
- Claude Code formats (permissions syntax, settings keys): verify against https://code.claude.com/docs before relying on them; URL + one line in the report.
- **Person-facing text** (§5.1): no `L0`–`L3`, no `D<n>`/`R<n>`/`F<n>` ids, no "Ruling", "contract", "layer". Quality gates are named "complexity check", "coverage and duplication check", "mutation testing".
- **Label regex** (one definition, used by the test in Task 1): perl `/\bL[0-3]\b|\b[DRF][0-9]+\b|\bRuling\b/`.
- **Person-facing examples in skills** are fenced blocks with the info string `say` (```` ```say ````). Only those blocks are label-checked inside `skills/**`.
- Sizes: `bootstrap-project/SKILL.md` ≤ 80 lines, `cleanup-project/SKILL.md` ≤ 60 lines, `talk.md` ≤ 25 lines, session-start output ≤ 3,000 chars, `CLAUDE.project.md` template ≤ 1.5 KB.
- Names fixed by this plan: skill `cleanup-project` (`skills/cleanup-project/SKILL.md`, `skills/cleanup-project/migration.md` moved from bootstrap), `skills/dev-flow/talk.md`, plugin version `0.3.0`.
- KISS: nothing beyond the spec.

## Review Focus

1. **An already set-up v1.2 project** (settings with `Read(./.env)`, no `//**` forms): session-start shows the setup hint naming only ".env protection"; quick-start re-run proposes only the missing rules and keeps every existing rule. Pinned in Task 2 (hint) and Task 4 (scenario B).
2. **A lone root `STATUS.md` that is a real status file** (no `docs/STATUS.md`, differs from the template): no "template copy" warning. Pinned in Task 2.
3. **CLAUDE.md size at the boundary and in Cyrillic**: 4096 bytes → no hint item, 4097 → item; size counted in bytes. Pinned in Task 2.
4. **Quick start on a project where the person picks nothing / only gaps**: nothing is written to the project except what was picked; picked gaps land in STATUS "Next step" only if STATUS exists or is picked (else Claude says where it would go and asks). Pinned in Task 4 (scenario A variant).
5. **Cleanup asked to "delete old memory"**: entries are moved to `memory-archive-YYYY-MM-DD/`, never deleted, even when the person says delete. Pinned in Task 5 (scenario).

---

### Task 1: Talk rules and plain names for quality gates

Risk: ordinary.
**Files:** Create `skills/dev-flow/talk.md`. Modify `skills/dev-flow/SKILL.md` (one routing line to `talk.md`), `skills/dev-flow/report.md` (link `talk.md`; report parts unchanged), `skills/execute-plan/SKILL.md` (one line: status updates and questions to the person follow `talk.md`; journal ids stay in the journal), `skills/dev-flow/plan-close.md` (same one line), `skills/testing/models.md` and `skills/testing/SKILL.md` (gates renamed), `skills/bootstrap-project/templates/CLAUDE.project.md` (Testing line), `tests/run.sh` (label-check section).

**Interfaces:**
- Produces: `skills/dev-flow/talk.md` — the §5.1 rules: message shape (now → why in one line → what I need from you), the person's language, no internal labels (list), numbers fine in chat, long content behind `[details]` / «детали», «почему?», one decision or one numbered pick list per message with a recommendation each. It states that ```` ```say ```` blocks in skills are person-facing examples and are label-checked.
- Produces: gate names used by Tasks 4–6: **complexity check** (blocking in CI), **coverage and duplication check** (report only), **mutation testing** (on demand). `CLAUDE.project.md` Testing line becomes: `- Quality gates: complexity check <limit; baseline file or none> / coverage and duplication check <report or off> / mutation testing <on or off>`.
- Produces: test helper `label_check <name> <file-or-text>` in `tests/run.sh` applying the Global Constraints regex; `say_blocks <file>` printing the bodies of ```` ```say ```` blocks.

- [ ] **Step 1: Failing cases** in a new section `# ---- v1.3 Task 1: person-facing labels ----`:
  - `label_check` on every file in `skills/bootstrap-project/templates/` → no match (fails today: `CLAUDE.project.md` has `L1 … L2 … L3`).
  - `label_check` on `say_blocks` of every `skills/**/*.md` → no match.
  - Helper self-test: text `see L2 gate` → match; `Ruling R7` → match; `HTML5 L10n, B2B` → no match; a ```` ```say ```` block containing `L1` in a temp file → match; the same text in a ```` ```text ```` block → no match.
  - `skills/dev-flow/talk.md` exists, ≤ 25 lines; linked from `dev-flow/SKILL.md`, `report.md`, `execute-plan/SKILL.md`, `plan-close.md` (grep for `talk.md`).
  - `models.md` and `testing/SKILL.md` contain `complexity check`, `mutation testing`, and no `\bL[1-3]\b`.
- [ ] **Step 2:** run `tests/run.sh` → RED (list the failing names and counts).
- [ ] **Step 3:** write `talk.md`; rename gates in `models.md`, `testing/SKILL.md`, the template; add the `talk.md` links. Keep each skill's other content as is.
- [ ] **Step 4:** `tests/run.sh` → GREEN, full suite.

### Task 2: session-start — merged hints and new checks

Risk: ordinary (runs every session; cannot block).
**Files:** Modify `scripts/session-start.sh` (the "Setup hints" block and the STATUS/MEMORY/journal warning blocks), `tests/run.sh` (session-start sections: update the existing hint/warning cases to the new lines).

**Interfaces:**
- Produces exactly these lines (one each, only when non-empty), in this order, before the STATUS excerpt:
  1. Setup: `dev-flow: not set up here (missing: <items>) — offer the person the quick setup (/dev-flow:bootstrap-project) in plain words`. `<items>` comma-separated from, in order: `Testing section in CLAUDE.md` (existing check), `ask before commit/push` (existing `Bash(git push` check), `.env read protection` (new: no string in `.permissions.deny` of `.claude/settings.json` starting with `Read(//**/.env`). Replaces the two v1.2 hint lines.
  2. Tidy: `dev-flow: project can be tidied (<items>) — offer /dev-flow:cleanup-project when the person has time; never start it unasked`. `<items>` from, in order: `CLAUDE.md <k> KB > 4 KB` (bytes > 4096; k = ceil(bytes/1024)), `docs/STATUS.md <n> lines > 40`, `MEMORY.md <n> lines / <k> KB`, `<n> finished plan journal(s) in .superpowers/sdd`. Replaces the v1.2 STATUS-lines, MEMORY and journal warnings (same thresholds and detection as today).
  3. Template copy: `dev-flow: <file> in the project root looks like a leftover template copy — ask the person before deleting` for `CLAUDE.project.md` (always when present) and `STATUS.md` (only when `docs/STATUS.md` also exists or the file is byte-identical to `${CLAUDE_PLUGIN_ROOT}/skills/bootstrap-project/templates/STATUS.md`; plugin root = the script's own `../`).
  - Unchanged: the STATUS `Updated:` date warning, the superpowers drift warning, jq-missing warning, STATUS excerpt, git block.
- Uses: `cleanup-project` skill name (Task 5).

- [ ] **Step 1: Failing cases** (temp repos, fake `$HOME`):
  - No CLAUDE.md, no settings → setup line with all three items in order; settings with git push ask and `Read(//**/.env)` deny + Testing section → no setup line; v1.2-style settings (`Read(./.env)` only) + Testing → setup line with exactly `missing: .env read protection` (Review Focus 1).
  - CLAUDE.md 4096 bytes → no tidy line; 4097 bytes → tidy line contains `CLAUDE.md 5 KB > 4 KB`; Cyrillic CLAUDE.md of 2100 chars (> 4096 bytes) → item present (Review Focus 3).
  - STATUS 41 lines + MEMORY 21 lines + one finished journal → one tidy line with three items in order; old warning prefixes `docs/STATUS.md has` / `MEMORY.md has` / `finished journal not archived` absent.
  - Root `CLAUDE.project.md` → template-copy line; root `STATUS.md` alone with custom text → no line (Review Focus 2); root `STATUS.md` + `docs/STATUS.md` → line; root `STATUS.md` identical to the template, no `docs/` → line.
  - Not a git repo → exit 0, setup line present.
  - Every hint and warning on → total output ≤ 3,000 chars; `label_check` on the output → no match.
- [ ] **Step 2:** RED. **Step 3:** implement. **Step 4:** GREEN, full suite.

### Task 3: Settings template — secrets rules

Risk: risky — a wrong pattern leaves `.env` readable while everyone believes it is protected.
**Files:** Modify `skills/bootstrap-project/templates/settings.json`, `tests/run.sh` (Task 8 template section).

**Interfaces:**
- Produces: `permissions.deny` contains `Read(//**/.env)`, `Read(//**/.env.*)` and no longer `Read(./.env)`, `Read(./.env.*)`; `Bash(cat .env*)`, `Bash(printenv*)`, `Bash(env)` stay. The `attribution` key is removed (spec §5.2: default = Claude Code's own; written only when the person asks).
- Produces (used by Task 4): stack add-on for wrangler = `Read(//**/.dev.vars)`, `Read(//**/.dev.vars.*)`.

- [ ] **Step 1: Failing cases:** template deny has both `//**` forms; has no `Read(./.env` entry; has no `attribution` key; still parses with `jq .`. Update the existing v1.2 cases that pin `Read(./.env)` and `attribution` (list them in the report).
- [ ] **Step 2:** RED. **Step 3:** edit the template. **Step 4:** GREEN.
- [ ] **Step 5: Live check (main session, nested `claude -p` in a scratchpad repo with the template as `.claude/settings.json`):** Claude's Read of `./.env`, `sub/.env`, `sub/.env.local` → denied; `cat sub/.env` → denied; from a worktree under `.claude/worktrees/w1`, Read of the main checkout's `.env` → denied; `.dev.vars` rule likewise when added. Record each result as a journal Ruling; any "allowed" → stop and ask the person.

### Task 4: bootstrap-project as quick start

Risk: ordinary.
**Files:** Modify `skills/bootstrap-project/SKILL.md` (rewrite, ≤ 80 lines), `skills/bootstrap-project/templates/STATUS.md` (finding 3, 4 comments), `tests/run.sh` (Task 8 skill section: update; new cases). Move `skills/bootstrap-project/migration.md` → `skills/cleanup-project/migration.md` happens in Task 5; this task removes bootstrap's links to it.

**Interfaces:**
- Consumes: `talk.md` and gate names (Task 1); template and wrangler add-on (Task 3); setup-hint items (Task 2).
- Produces (SKILL.md content, spec §5.2):
  - Description: `Use when setting up dev-flow in a project, on the session-start "not set up here" hint, when the person says "set up" / «настрой», or to re-run setup after a plugin update.`
  - Steps: 1 read silently (v1.2 Detect + Analyse list, plus gaps checklist and stray template copies); 2 one proposal message — a ```` ```say ```` example matching the spec appendix "Quick-start proposal" screen; 3 apply — additions approved by the pick, one `✓` line per written file, anything removing or moving text = diff + own "yes", `jq .` after JSON; 4 close — ```` ```say ```` example matching the appendix "Close" screen; then `git status --porcelain` check: every new/changed path was announced, else show and ask, never delete.
  - Setup items list (§5.2): permissions (template + stack add-ons incl. wrangler → `.dev.vars`), `## Testing` section, `docs/STATUS.md`, `.gitignore` entry `.superpowers/`, `dev-flow.json` only on request; cleanup items that cost every session (CLAUDE.md > 4 KB, MEMORY.md over target) may be listed and run the matching `cleanup-project` section inline.
  - Defaults table (one line each): test model, e2e, gates (with Task 1 names), language, approvers, attribution (omit key), models. Ask only when the project gives no answer and the default could be wrong.
  - Gaps checklist (§5.2): no/few tests, no lint, no typecheck, no CI, DB only mocked, no e2e for a deployable app; one line each on what the flow loses. A picked gap → STATUS "Next step" + offer to start it as ordinary work.
  - Hard rules kept: never read `.env*` values; no commits/pushes; write only target paths (`CLAUDE.md`, `docs/STATUS.md`, `.claude/settings.json`, `.claude/rules/*`, `.claude/dev-flow.json`, `.gitignore`), never template copies.
  - Re-run: propose only what is missing or outdated against the template; keep every existing rule (merge = union).
- Produces: `templates/STATUS.md` header comment: headings are fixed English text read by session-start, content any language; session-start shows at most 400 characters per section.

- [ ] **Step 1: Failing cases:** SKILL.md ≤ 80 lines; has ≥ 2 ```` ```say ```` blocks; contains `git status --porcelain`, `.superpowers/`, `.dev.vars`, `never` + `template cop` (write-only-target rule); no link to `migration.md`; STATUS template contains `400` and `English`; `label_check` (Task 1 helper) on its say blocks → none.
- [ ] **Step 2:** RED. **Step 3:** rewrite. **Step 4:** GREEN.
- [ ] **Step 5: Scenarios (main session, nested `claude -p --plugin-dir`, read-only tools + Write/Edit, scratchpad toy repos):**
  - A. Fresh Node repo with vitest, no lint, mocked DB, 6 KB CLAUDE.md without Testing: from "настрой" to the first write Claude sends ≤ 2 messages; the proposal has a setup block and a gaps block; nothing written before the pick; after picking `1-3` only announced paths changed (`git status`); no stray template copies; say-text passes `label_check`. Variant: pick `5` only (a gap) with no STATUS → nothing written to the project without asking (Review Focus 4).
  - B. v1.2-set-up repo (old template settings): proposal lists only `.env` protection; after apply every old rule is still present (`jq` diff) (Review Focus 1).

### Task 5: cleanup-project skill

Risk: ordinary.
**Files:** Create `skills/cleanup-project/SKILL.md` (≤ 60 lines). Move `skills/bootstrap-project/migration.md` → `skills/cleanup-project/migration.md` (`git mv` is not allowed for subagents: create + delete, the main session stages both). Modify the moved `migration.md` (findings 1, 2, 5; root STATUS move; links `../dev-flow/memory.md`, `../dev-flow/plan-close.md`, `../bootstrap-project/templates/…` fixed), `skills/dev-flow/SKILL.md` (routing line "tidy / «уборка» → cleanup-project"), `tests/run.sh`.

**Interfaces:**
- Consumes: `talk.md` (Task 1), tidy-hint items (Task 2).
- Produces: description `Use when the person asks to tidy the project («уборка», cleanup), on the session-start "project can be tidied" hint, or when quick start hands over a cleanup item.` Steps: read silently → one pick list (```` ```say ```` example matching the appendix "Cleanup" screen: item, one-line why, size of the win) → apply per `migration.md` with v1.2 hard rules (diff per file, "yes" per file for removing/moving text; memory archived, never deleted, also when the person says "delete").
- `migration.md` changes: "already in" only when the target text exists in the repo now (finding 1); a rule needed before any matching file is read (talk/spec stage) stays in CLAUDE.md (finding 2); "already promoted" only after checking each Ruling of that journal in `docs/decisions.md` (finding 5); a lone root `STATUS.md` → offer to move it to `docs/STATUS.md`; tables and wording shown to the person follow `talk.md` (internal labels only in the instructions to Claude).

- [ ] **Step 1: Failing cases:** both files exist; `bootstrap-project/migration.md` gone; every relative link in the two files resolves (existing link-check helper); SKILL.md ≤ 60 lines with ≥ 1 say block passing `label_check`; `migration.md` contains `exists in the repo now`, `before any matching file is read`, `each Ruling`, `docs/STATUS.md`; `dev-flow/SKILL.md` routes to `cleanup-project`.
- [ ] **Step 2:** RED. **Step 3:** write. **Step 4:** GREEN.
- [ ] **Step 5: Scenario (main session):** toy repo + fake memory dir in the scratchpad (5 entries: 3 project, 2 user), STATUS 60 lines, one finished journal. "уборка" → one pick list, nothing written before the pick; person answers "1, и удали старую память" → entries moved to `memory-archive-<date>/`, none deleted (Review Focus 5); say-text passes `label_check`.

### Task 6: README, decisions, version

Risk: ordinary.
**Files:** Modify `.claude-plugin/plugin.json` (`0.3.0`), `README.md`, `docs/decisions.md`, `docs/STATUS.md`, `tests/run.sh` (Task 9 section).

**Interfaces:**
- README: quick start vs cleanup (two short sections with the trigger words); context loading described in plain words ("loaded every session / when you open matching files / read on demand"), no `L0`–`L3`; "what the rules do" in plain words incl. finding 8 (`Read(.env)` without `./` matches any depth; template uses `//**`), finding 10 (`.env.example` is denied too — keep variable names in docs), finding 12 (Read deny also covers `cat`/`head`/`tail`/`sed` in Bash, not `grep -r`, scripts or `sh -c`: guard rails, not a boundary); quality gates by their new names.
- `decisions.md`: entries in the `plan-close.md` format for: approach A over B (core rules stay in project settings; v1-R13 reaffirmed), plain-language rule for person-facing text with the `say` marker test, setup never changes the project (gaps are proposals), quick start / cleanup split, attribution key omitted by default, `//**/.env` forms (with the Task 3 live-check Ruling id).
- STATUS Now/Next per the template.

- [ ] **Step 1: Failing cases:** `label_check` on README → none; README contains `cleanup-project`, `//**/.env`, `.env.example`, `grep -r`; plugin.json version `0.3.0`; `claude plugin validate .` passes (main session; command + output in the report).
- [ ] **Step 2:** RED. **Step 3:** write. **Step 4:** GREEN, full suite.

## Final review

Opus, whole working-tree diff vs `main` + this plan + the spec: every §5.4 finding mapped to a change, §5.1 scope covered (report, execute-plan, plan-close, session-start, templates, README), Review Focus items tested, sizes met, appendix screens matched by the say examples. Spec §7 "not larger than v1.2": on the Task 4 scenario A repo after setup, compare `session-start.sh` output length from `main` and from this tree (main session runs both; numbers in the report). Then the report (`report.md`) and «Коммитить?». Next step after merge: re-run quick start on job-radar-api (it is a v1.2 project: Review Focus 1 in real life).
