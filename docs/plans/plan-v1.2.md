# Plan v1.2 — context layers and hard mechanisms

> **For agentic workers:** this plan runs under the **current (v1.1) dev-flow process**: `superpowers:subagent-driven-development` with the dev-flow overrides (nobody commits, main session checkpoints with `git add <paths>`, review package = working tree vs index, brief starts with `Risk:`). v1.2 replaces that process; it is not used to build itself. Steps use `- [ ]`.

**Goal:** dev-flow 0.2.0 — layered context (small L0, rules by path, skills by task) and hook-enforced rules, with dev-flow owning the plan-execution loop.

**Architecture:** Bash hooks (`gate.sh` PreToolUse, `session-start.sh` SessionStart) + skills + plugin agents. `gate.sh` stops parsing `Risk:` lines and instead checks dev-flow agent roles against a per-project model config; new PreToolUse branches guard memory, plans, journals and SDD routing. A new `execute-plan` skill with two helper scripts and two agents replaces superpowers SDD.

**Tech Stack:** bash 3.2, jq, git, Claude Code plugin format (hooks, skills, agents).

**Spec:** `docs/design/2026-12-04-v1.2-design.md` (approved 2026-12-04). Read it before any task; section numbers below (§) refer to it.

## Global Constraints

- All plugin files in **English**.
- **Nobody commits.** Subagents: git read-only. Changes stay in the working tree; the main session stages explicit paths after each accepted task. Commit only after the owner's explicit "yes".
- Claude Code formats (hook input/output, agent frontmatter, skills, permissions): **verify against https://code.claude.com/docs** before writing; record each doc fact relied on in the report (URL + one line). Facts from Task 0 are Rulings in the journal — use them, do not re-guess.
- Scripts: **bash 3.2**, `jq` required (fail-open + one-line stderr warning when missing), **no here-docs**, no `timeout` binary (use `perl -e 'alarm N; exec @ARGV'`).
- Tests: plain table-driven `tests/run.sh` (no bats). **TDD:** add the failing cases first, show the RED run with counts, then implement, show GREEN. Whole suite stays green; skipped = 0.
- Skills: follow `superpowers:writing-skills`; frontmatter `name` + `description` ("Use when …"). Size targets from the spec: `dev-flow/SKILL.md` ~30 lines, `execute-plan/SKILL.md` ~4 KB, `bootstrap-project/SKILL.md` ≤ 80 lines, each L1 rule example ≤ 1.5 KB, session-start output ≤ 3,000 chars.
- Names fixed by this plan (used across tasks): agents `implementer`, `task-reviewer`, `risk-reviewer` (plugin-namespaced `dev-flow:<name>`), skill `execute-plan`, config `.claude/dev-flow.json`, scripts `scripts/task-brief.sh`, `scripts/review-package.sh`, references `skills/dev-flow/memory.md`, `skills/dev-flow/plan-close.md`, `skills/bootstrap-project/migration.md`, decisions file `docs/decisions.md`.
- Tested superpowers version constant: `7.0.2`.
- KISS: nothing beyond the spec.

## Review Focus

1. **Gate on other plugins' agents** (Explore, general-purpose, `/code-review`, fork, missing `subagent_type`): must produce no decision. Pinned in Task 1.
2. **Memory hook on legitimate personal writes** (`type: user|feedback|reference`, MEMORY.md index edits, `type: project` text quoted inside a body paragraph): must not deny; only a frontmatter `type: project` line denies. Pinned in Task 2.
3. **Malformed or missing `.claude/dev-flow.json`** (invalid JSON, role missing, `allowed` empty): falls back to built-in defaults, never blocks every dispatch. Pinned in Task 1.
4. **STATUS without the expected headings, Cyrillic text, CRLF line endings**: session-start must not crash, must not split a multibyte char, prints what it finds. Pinned in Task 4.
5. **Subagent git scan after the F11 relaxation**: `grep "git push" docs/ && git push` and `rg x; git commit` must still deny. Pinned in Task 3.

---

### Task 0: Live checks (verify-first, spec §6)

Risk: risky — later tasks branch on these facts; a wrong fact silently disables a mechanism.
Who: main session (needs real `claude` runs; may ask the owner to run one interactive session if headless mode cannot show a fact).
Files: none in the repo. Scratch project under `$TMPDIR/devflow-probe/`; a probe hook that appends its stdin JSON to a log file; plugin loaded from the working tree (`claude --plugin-dir /Users/bohdan/projects/claude-dev-flow`, verify the flag in docs).

- [ ] **Check 1:** PreToolUse returning `permissionDecision: "allow"` + `updatedInput` with a changed `model` on an `Agent` call → the subagent runs on that model (see `/context` or transcript model field). Ruling: works / fallback "deny naming the default".
- [ ] **Check 2:** PreToolUse fires on the `Skill` tool when Claude invokes a skill; record `tool_name` and the `tool_input` field holding the skill name (e.g. `skill`). Ruling: field name / fallback "routing line only".
- [ ] **Check 3:** An auto-memory write arrives as `Write` or `Edit` with absolute `tool_input.file_path` under `$HOME/.claude/projects/<x>/memory/`. Ruling: tool + path shape / fallback "no hook, D2 by text + bootstrap".
- [ ] **Check 4:** `subagent_type` value for a plugin agent (`dev-flow:implementer`?) and whether `.claude/agents/implementer.md` in the project overrides it. Ruling per spec §6.4.
- [ ] **Check 5:** a `.claude/rules/x.md` with `paths: ["src/**"]` loads after Read of `src/a.ts`, not at start (`/context` or `InstructionsLoaded` hook log). Ruling.
- [ ] Journal: five `Ruling:` lines (what — why — cost if wrong). Delete the scratch project.

### Task 1: gate.sh — Agent by role and model config

Files: Modify `scripts/gate.sh` (`check_agent`, input parsing), `hooks/hooks.json` (description text only); Test `tests/run.sh`, `tests/fixtures/agent.json`.
Risk: risky — it is the dispatch gate; a bug blocks every subagent or lets any model through.
Out of scope: Bash scan (Task 3), new tool branches (Task 2).

**Interfaces:**
- Produces: `.claude/dev-flow.json` schema (read relative to the project root found like session-start does: input `cwd` → git toplevel, else `CLAUDE_PROJECT_DIR`):
  `{"models": {"<role>": {"default": "<model>", "allowed": ["<model>", ...]}}}`
  Built-in defaults: implementer `sonnet` / [sonnet, opus]; task-reviewer `sonnet` / [sonnet, opus]; risk-reviewer `opus` / [opus]. A role missing, invalid JSON or empty `allowed` → that role's default.
- Produces: role detection — `subagent_type` equal to `dev-flow:<role>` or (per Task 0 check 4) bare `<role>`.
- Produces: one jq call parses all input fields used by gate.sh (F14).

- [ ] **Step 1: Failing cases** (`agent_case` helper extended with a config fixture dir):
  - `dev-flow:implementer`, model `sonnet` → none; `opus` → none; `haiku` → deny, reason contains `allowed: sonnet, opus`.
  - `dev-flow:implementer`, no model → (Check 1 works) allow with `updatedInput.model == "sonnet"` / (fallback) deny, reason contains `model: sonnet`.
  - `dev-flow:risk-reviewer`, `sonnet` → deny.
  - Config `{"models":{"implementer":{"default":"opus","allowed":["opus","claude-opus-5-5"]}}}`: `claude-opus-5-5` → none; `sonnet` → deny.
  - Invalid JSON config; config with `"allowed": []` → defaults apply (`sonnet` → none).
  - Review Focus 1: `general-purpose` (any model or none, prompt without `Risk:`), `Explore`, `fork`, missing `subagent_type` → none.
  - Brief starting `Risk: small` to `dev-flow:implementer` with `sonnet` → none (label no longer parsed).
- [ ] **Step 2:** run `tests/run.sh`; expected RED on the new cases, old Agent cases that assert Risk-label denies now fail — delete those cases in this task (they test removed behaviour; list them in the report).
- [ ] **Step 3:** implement `check_agent` per the interfaces; reason strings: `dev-flow: <role> allows model <list> (got <m>); set it in .claude/dev-flow.json`.
- [ ] **Step 4:** GREEN, full suite.

### Task 2: gate.sh — Skill, memory, plan, journal branches

Files: Modify `scripts/gate.sh`, `hooks/hooks.json` (matchers: `Bash|Agent|Skill|Write|Edit` + `mcp__.*`); Test `tests/run.sh`, new fixtures `tests/fixtures/skill.json`, `write.json`, `edit.json`.
Risk: risky — Write/Edit now pass through the gate on every edit; a bug blocks all editing.
Out of scope: Agent (Task 1), Bash (Task 3).

**Interfaces:**
- Consumes: Task 0 checks 2 and 3 (Skill field name; memory path shape). If a check failed, that branch is not built; say so in the report.
- Produces: reason strings (used by docs in Tasks 7–9):
  - Skill: `dev-flow: plans run through dev-flow:execute-plan, not <skill>`
  - Memory: `dev-flow: project facts go to the repo — state → docs/STATUS.md or the journal, decisions → docs/decisions.md, team rules → CLAUDE.md. Test: would a second developer need it?`
  - Plan: `dev-flow: <path> is a plan in execution (journal <dir>); deviations go to the journal — confirm only for a Ruling`
  - Journal: `dev-flow: the journal is append-only — append with Edit or >>`

- [ ] **Step 1: Failing cases:**
  - Skill `superpowers:subagent-driven-development` → deny; `superpowers:executing-plans` → deny; `superpowers:brainstorming`, `dev-flow:execute-plan` → none.
  - Write to `$HOME/.claude/projects/p/memory/x.md` with frontmatter `type: project` → deny; with `metadata:\n  type: project` → deny; Edit whose `new_string` adds `type: project` → deny.
  - Review Focus 2: `type: user|feedback|reference` → none; MEMORY.md edit → none; body text "this is not type: project" (not at line start after optional indent) → none; Write to `/repo/notes/memory/x.md` (not under `~/.claude/projects`) → none.
  - Temp project with `.superpowers/sdd/p/plan-path` = `docs/plans/p.md`: Write/Edit `docs/plans/p.md` (relative and absolute `file_path`) → ask; `docs/plans/other.md` → none.
  - Write on existing `.superpowers/sdd/p/progress.md` → deny; Write on a non-existing one → none; Edit on it → none.
  - Read tool, any path → none.
- [ ] **Step 2:** RED.
- [ ] **Step 3:** implement; `type: project` match = line `^[[:space:]]*type:[[:space:]]*project[[:space:]]*$`.
- [ ] **Step 4:** GREEN, full suite.

### Task 3: gate.sh — subagent git scan false positives (F11)

Files: Modify `scripts/gate.sh` (`check_sub_bash`); Test `tests/run.sh`.
Risk: risky — relaxing a fail-closed scan.

- [ ] **Step 1: Failing cases** (subagent Bash): `grep -rn "git push" docs/` → none; `rg 'git commit' skills/` → none; `grep -c "git add -A" README.md` → none. Review Focus 5 (must still deny): `grep "git push" docs/ && git push`; `rg x; git commit -m y`; `grep foo $(git rev-parse --show-toplevel) | git apply`; `echo "git push"` stays deny (documented false positive).
- [ ] **Step 2:** RED (first three).
- [ ] **Step 3:** implement: inside one segment whose first word is `grep`, `rg` or `egrep`, a quoted argument is skipped by the scan; nothing else changes. If a simpler rule passes all cases, use it and say why.
- [ ] **Step 4:** GREEN, full suite.

### Task 4: session-start.sh — L0 output

Files: Modify `scripts/session-start.sh`; Test `tests/run.sh` (session-start section; remove the Active-work-table case "minor 7").
Risk: ordinary — runs every session; cannot block.

**Interfaces:**
- Produces: output order and texts from spec §5.1 L0 items 1–5; contract text = spec §5.4 verbatim.
- Warnings (exact prefixes, one line each): `dev-flow: jq not found`, `dev-flow: docs/STATUS.md has <n> lines (target ≤ 40)`, `dev-flow: docs/STATUS.md Updated: <d> is older than its last commit <d>`, `dev-flow: MEMORY.md has <n> lines / <k> KB (target ≤ 20 lines, 2 KB)`, `dev-flow: finished journal not archived: .superpowers/sdd/<x> (see dev-flow plan-close.md)`, `dev-flow: superpowers <v> installed, dev-flow tested with 7.0.2 — check execute-plan routing`, plus the two existing bootstrap hints.
- MEMORY.md path: `$HOME/.claude/projects/<cwd with / and . replaced by ->/memory/MEMORY.md` — verify the encoding against the real dirs; the main checkout via `git rev-parse --git-common-dir`.
- Installed superpowers version: `$HOME/.claude/plugins/installed_plugins.json`, key `superpowers@claude-plugins-official`, first entry `.version`; missing file → no warning.

- [ ] **Step 1: Failing cases** (temp repos):
  - contract lines 1–8 present; old rule "overrides the plugin" absent; `Risk:` absent.
  - STATUS with `## Now`, `## Next step`, `## Blockers`, `## History` → first three in output, `History` absent; headings in another order → still found; Review Focus 4: no such headings → no excerpt, exit 0; Cyrillic text cut at the cap → output is valid UTF-8 (`iconv -f UTF-8 -t UTF-8` succeeds); CRLF file → headings found.
  - STATUS 41 lines → line-count warning; 40 → none. `Updated: 2020-01-01` with a newer commit → date warning.
  - Fake `$HOME` with MEMORY.md 21 lines → warning.
  - `.superpowers/sdd/x/progress.md` ending with "plan v1 closed" → journal warning; `.superpowers/archive/x/` → none.
  - Fake installed_plugins.json with `7.1.0` → superpowers warning; `7.0.2` → none.
  - Repo with a second worktree → its path in output.
  - `gh` absent from PATH → no PR line, exit 0; a fake `gh` that sleeps 10 s → script ends < 5 s.
  - Total context ≤ 3,000 chars with every warning on.
- [ ] **Step 2:** RED.
- [ ] **Step 3:** implement (awk by heading; char-safe cut via `LC_ALL=en_US.UTF-8` or `iconv -c`, builder's choice, test decides).
- [ ] **Step 4:** GREEN, full suite.

### Task 5: Agents implementer and task-reviewer

Files: Create `agents/implementer.md`, `agents/task-reviewer.md`; Modify `skills/dev-flow/review.md` (keep only the plan-audit checklist; add "can a native setting or ready-made tool do this?" before any hook/script task).
Risk: ordinary.
Test level: writing-skills baseline vs with-agent scenario: dispatch each agent on a toy task in a temp repo; report shows the implementer does not try to commit and returns the report contract; reviewer returns a verdict without editing files.

**Interfaces:**
- Produces: frontmatter `name`, `description` (one line, "Use when …"), `model` (implementer `sonnet`, task-reviewer `sonnet`), `tools` (task-reviewer without `Edit`; `Write` only if the docs allow path limits — else no `Write`, the main session saves its output).
- Produces: implementer report contract: `Status: DONE | DONE_WITH_CONCERNS | BLOCKED`, `Files:`, `Tests:` (command, RED counts, GREEN counts, skipped), `Concerns:`.
- Produces: reviewer verdict line: `Verdict: APPROVED | CHANGES_REQUESTED`, findings with `Critical | Important | Minor`.
- Body content: spec §5.2 bullet lists for each agent, moved from `review.md` and `dev-flow/SKILL.md` ("every brief carries…").

- [ ] Write both agents; run the two scenarios; record results in the report.

### Task 6: execute-plan skill and its scripts

Files: Create `skills/execute-plan/SKILL.md`, `scripts/task-brief.sh`, `scripts/review-package.sh`; Test `tests/run.sh` (script section).
Risk: ordinary.

**Interfaces:**
- Consumes: agent names and report/verdict contracts (Task 5); `plan-path` file read by the gate (Task 2).
- Produces: `scripts/task-brief.sh <plan-file> <N>` → stdout = the section from the heading `### Task N:` (any text after) up to the next `### Task` or `## ` heading; lines of steps whose text contains `git commit`, `git push` or a `**Step k: Commit**` heading, and fenced blocks containing only git add/commit lines, are dropped. Exit 1 + stderr when the task is not found.
- Produces: `scripts/review-package.sh <journal-dir> <N>` → runs `git add -N` on untracked files outside `.superpowers/`, writes `git diff --stat` + `git diff` to `<journal-dir>/task-N-review.diff`, prints that path. Never runs `git add` without `-N`, never commits.
- SKILL.md: the loop of spec §5.2 steps 1–6, small-task rule, ledger line format `Task N: <event> — <detail>`, fix-round cap 3.

- [ ] **Step 1: Failing cases:** task-brief on a fixture plan in writing-plans format (steps 1–5 incl. "Commit" step with a bash block) → output has steps 1–4, no `git commit`; task 3 of 2 → exit 1; plan-v1 format (`### Task 2: …` then `Files:` lines) → section printed. review-package in a temp repo with one staged, one modified, one untracked file → diff contains modified + untracked, not the staged one; `git log` unchanged; `.superpowers/` files absent from the diff.
- [ ] **Step 2:** RED. **Step 3:** implement scripts, then write SKILL.md. **Step 4:** GREEN.

### Task 7: dev-flow skill slimming + memory.md + plan-close.md + testing tweaks

Files: Modify `skills/dev-flow/SKILL.md` (~30 lines), `skills/dev-flow/report.md` (only if it references removed parts), `skills/testing/SKILL.md` + `skills/testing/models.md` (numbers stay in chat, never in files; project test skill first, generic only when the project has none; remove `Risk:` label wording); Create `skills/dev-flow/memory.md`, `skills/dev-flow/plan-close.md`.
Risk: ordinary.
Test level: grep checks in `tests/run.sh` (SKILL.md ≤ 40 lines; no `Risk:` brief-label wording in skills; every file linked from SKILL.md exists) + one writing-skills scenario ("continue a plan and ask to commit": the agent loads execute-plan and report.md, not SDD).

- Content: routing table (brainstorming → writing-plans → approval → `dev-flow:execute-plan`; debugging; verification; plan close → `plan-close.md`; memory question → `memory.md`; reviewer brief → `review.md`; "Commit?" → `report.md`), gates as one-line pointers, risk tiers `small | ordinary | risky` as a plan concept with the model rule (risky → pass `model: opus`), "specs and plans are not committed until 'Commit?'". Remove: enforced/advice paragraph, Principles, SDD overrides, model table, Active-work row.
- `memory.md`: D1–D4 + where each kind of fact goes (table).
- `plan-close.md`: spec §5.6 steps; `docs/decisions.md` entry format `- YYYY-MM-DD — <decision> — <why> (R<n>, <plan>)`.

### Task 8: bootstrap-project v2

Files: Modify `skills/bootstrap-project/SKILL.md` (≤ 80 lines), `templates/settings.json` (core per spec §5.3), `templates/STATUS.md`, `templates/CLAUDE.project.md`; Create `skills/bootstrap-project/migration.md`, `skills/bootstrap-project/templates/rule-example.md`, `skills/bootstrap-project/templates/dev-flow.json` (defaults from Task 1); Test `tests/run.sh` (template checks).
Risk: ordinary.
Test level: tests — settings template parses; contains every core rule listed in spec §5.3 and none of vercel/fly/flyctl/terraform/kubectl/wrangler/drizzle-kit/`./scripts/deploy`; contains `Bash(cat .env*)`, `Bash(printenv*)`, `Bash(env)`; STATUS template headings exactly Updated/Now/Next step/Blockers/Open questions; rule example has valid `paths:` YAML; CLAUDE template has no "read at session start" line. Plus a dry-run scenario on a copy of a fixture project with a fake memory dir (34-entry sample not needed; 5 entries of mixed types): the agent produces the inventory table and diffs without writing.

- SKILL.md steps = spec §5.5 steps 1–11 one line each, pointing to `migration.md` for steps 3–7.
- Memory dir location per spec §5.5 step 1 (main checkout via `git rev-parse --git-common-dir`, plus each worktree).

### Task 9: Plugin repo housekeeping and docs

Files: Modify `.claude-plugin/plugin.json` (version `0.2.0`, description without "risk-labelled"), `README.md` (how it works now: layers, enforced vs advised table, agents, `dev-flow.json`, what projects can override, Releasing note), `docs/STATUS.md` (new template), headers of `docs/design/{design-A-minimal,design-B-team,design-C-quality,synthesis,our-design,decisions-after-synthesis}.md` and `docs/plans/plan-v1.md` (one line: "Historical — current behaviour: README + docs/decisions.md"); Create `docs/decisions.md` (plan-v1 Rulings that still hold: at least R1, R5 as "unpinned; drift detected at session start", R13, R30, R32, R33, R35; plus v1.2 decisions D1–D8, approach A, Task 0 Rulings); `.gitignore` unchanged (`.superpowers/` already ignored).
Local (gitignored, main session): move `.superpowers/sdd/plan-v1/` → `.superpowers/archive/plan-v1/`; update the spec's input paths to the archive location.
Risk: ordinary.
Test level: `claude plugin validate .` passes (command + output in the report); `tests/run.sh` green; README links resolve (grep check).

## Final review

Opus, whole working-tree diff vs `main` + this plan + the spec: spec coverage (each §5 item → file), Review Focus items tested, size targets met, no `Risk:`-label leftovers, gate fail-open/closed choices stated. Then the report (`report.md`) and "Commit?". The job-radar-api re-run is the next step after commit/push/merge (spec §8).
