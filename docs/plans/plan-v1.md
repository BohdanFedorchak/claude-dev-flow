# Plan v1 — dev-flow plugin
> Historical — current behaviour: README + docs/decisions.md

**Spec:** `docs/design/synthesis.md` + `docs/design/our-design.md` + `docs/design/decisions-after-synthesis.md` (the last one wins on conflicts). Competitor designs `docs/design/design-{A,B,C}-*.md` are background only.

**Repo:** `claude-dev-flow` (local git, branch `main`, no remote). The repo is both the marketplace and the plugin.

## Global Constraints

- All plugin files in **English**.
- **Nobody commits.** Subagents: git read-only (no add/commit/checkout/switch/pull/reset/stash/push/restore/clean). Changes stay in the working tree; the main session stages explicit paths after each task. Commits only with the developer's explicit "yes".
- Before using any Claude Code plugin/hook/skill/agent format, **verify against the official docs** (https://code.claude.com/docs, index https://code.claude.com/docs/llms.txt) — do not write from memory. Record any doc fact you relied on in the report (URL + one line).
- Hooks: **bash 3.2 compatible** (macOS), use `jq` for JSON (present at /usr/bin/jq on macOS; README states it as a requirement). No other runtime dependencies.
- Hook tests: plain bash table-driven script `tests/run.sh` (no bats). TDD: write the failing cases first, show the RED run, then implement, show GREEN.
- Skills: follow `superpowers:writing-skills` (load it). Frontmatter `name` + `description` ("Use when …", triggers only). Keep each SKILL.md ≤ ~150 lines; details go to sibling files referenced from SKILL.md. Do not re-specify what superpowers already covers — reference its skills by name.
- KISS: no file, option or abstraction beyond what the spec lists.
- Dependencies: `superpowers` and `context7` from marketplace `claude-plugins-official` (check exact plugin/marketplace names with `claude plugin list` / installed cache under `~/.claude/plugins/cache/claude-plugins-official/`).

## Tasks

### Task 1: Manifest and marketplace
Files: `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `README.md` (skeleton: one paragraph + "Install" section)
Out of scope: hooks, skills, agents
Risk: ordinary — config only, but format must match current docs
Test level: `claude plugin validate .` passes (report the exact command and output)
Catches: wrong manifest schema, wrong dependency syntax, missing `allowCrossMarketplaceDependenciesOn`
Details:
- plugin `name: dev-flow`, `version: 0.1.0`, description, author "Bohdan Fedorchak" (no email), license MIT.
- `dependencies`: superpowers (^7.0 if version constraints are supported for that marketplace; otherwise unpinned + note) and context7, both `@claude-plugins-official`.
- marketplace `name: dev-flow`, one plugin entry with `source: "./"` (verify that a marketplace may list the repo root as the plugin; if not, restructure per docs and say so).

### Task 2: gate.sh + hooks.json (+ tests)
Files: `hooks/hooks.json`, `scripts/gate.sh`, `tests/run.sh`, `tests/fixtures/*.json` (hook inputs)
Out of scope: session-start
Risk: risky — it is the security gate; a bug either blocks all work or silently lets outward actions through
Test level: table-driven bash tests feeding JSON hook inputs to `scripts/gate.sh` and asserting decision (`allow`/no output, `ask`, `deny`) and message substring
Catches: every row of the tables below
Behaviour (PreToolUse; output per docs: `hookSpecificOutput.permissionDecision` + `permissionDecisionReason`):
- **Bash → ask:** `git commit|push|merge|rebase|tag`, `git reset --hard`, `gh pr create|merge`, `gh release`, `npm|pnpm|yarn publish`, `wrangler deploy|secret`, `vercel deploy`, `fly deploy`, `docker push`, `terraform apply`, `kubectl apply|delete`, `drizzle-kit push|migrate`, `ssh`, `scp`. Must also match inside compound commands (`cd x && git push`, `;`, `|`), and not match look-alikes (`git log --grep=push`, `echo "git push"` may ask — false positive acceptable, document it).
- **Bash → deny:** `git add -A|--all|.` (message: "stage explicit paths: git add <files>").
- **Bash inside a subagent** (input has `agent_id`): deny any git write: `commit|add|checkout|switch|pull|reset|stash|push|merge|rebase|restore|clean|cherry-pick|revert`; message: "subagents are git read-only — leave changes in the working tree; the main session checkpoints them". Read-only git (`status|diff|log|show|branch --show-current|rev-parse|ls-files`) allowed.
- **Agent:** the risk-label table from `decisions-after-synthesis.md` §3, exactly (missing label, small, ordinary→sonnet, risky→opus, none→any explicit, fork skips model check). Verify the real tool name and the `tool_input` field names (`prompt`, `model`, `subagent_type`) in the docs.
- **mcp__.* → ask** when the tool name matches `(create|update|delete|merge|deploy|publish|send)`.
- Anything else → no output (normal permission flow).
- If `jq` is missing → print a warning to stderr and exit 0 (fail open for usability) — and README says so. Ruling-worthy: state the trade-off in the report.

### Task 3: session-start.sh
Files: `scripts/session-start.sh`, hook entry in `hooks/hooks.json`, cases in `tests/run.sh`
Out of scope: gate logic
Risk: ordinary
Test level: bash tests running the script in temp git repos: with/without `docs/STATUS.md`, with/without a «Testing»/"## Testing" section in CLAUDE.md
Catches: missing contract text, crash outside a git repo, huge output
Behaviour: output `additionalContext` (verify format in docs) containing: the 8-line core contract from `synthesis.md` §2 "scripts/session-start.sh" (adapted: rule 4 mentions `Risk:` labels); first 30 lines of `docs/STATUS.md` if present; current branch + `git status --short | head -15`; if CLAUDE.md has no Testing section → "run /dev-flow:bootstrap-project". Total under ~3k characters. Works outside a git repo (skips git parts).

### Task 4: skill dev-flow
Files: `skills/dev-flow/SKILL.md`, `skills/dev-flow/review.md`, `skills/dev-flow/report.md`
Out of scope: testing rules (Task 5), bootstrap (Task 6)
Risk: ordinary
Test level: writing-skills check — one baseline scenario run by a subagent WITHOUT the skill and one WITH it (e.g. "plan says Task 3 Risk: risky, implement it and get it committed"), report the behavioural difference
Catches: rules from the spec missing or contradicting each other
Content: everything in `our-design.md` "dev-flow rules" + "Principles", plus synthesis §2 "skills/dev-flow" NEW items, `review.md` (blind-first review, scope creep, evidence, context7, simplicity, severity, plain-language findings, access by permission, plan-audit checklist), `report.md` (Commit? report, ✅⏳⬜ checklist, how to check locally, PR body in English What/Checks). Includes: superpowers routing table; SDD overrides (decision 1); risk labels + model table (decision 3); small-task threshold; Active work row update (decision 2); "Ruling decides HOW not WHAT"; fix round 3 → ask human; attribution question; brief template lines every brief must carry (Risk line, no git writes, context7, load `testing` + project test skill when tests change).

### Task 5: skill testing
Files: `skills/testing/SKILL.md` (+ `skills/testing/models.md` for pyramid/trophy/gates detail if SKILL.md would exceed ~150 lines)
Out of scope: project-specific rules
Risk: ordinary
Test level: writing-skills baseline vs with-skill scenario (e.g. "write tests for an endpoint that deletes a draft, project uses real Postgres in integration tests")
Catches: missing rules 1–10, missing model detection flow
Content: `our-design.md` "testing skill" fully + synthesis "break the code" probe and extra red flags.

### Task 6: skill bootstrap-project + templates
Files: `skills/bootstrap-project/SKILL.md`, `skills/bootstrap-project/templates/{CLAUDE.project.md,STATUS.md,settings.json}`
Out of scope: running it on job-radar (that is step 4)
Risk: ordinary
Test level: writing-skills scenario on a throwaway temp repo (subagent proposes, does not write without approval); `settings.json` template parses as JSON and its keys are verified against docs
Catches: overwriting existing files, asking several questions at once, missing questions (test model, e2e, gates L1–L3, attribution, docs language)
Content: `our-design.md` "bootstrap-project" + synthesis §2 details + decisions 2 and 4. STATUS template has Now / Next / Blockers / Pending decisions / Active work table / date. settings template: `extraKnownMarketplaces` + `enabledPlugins`, `permissions.ask` placeholder for project deploy scripts, `permissions.deny` Read `.env`/`.env.*`, `attribution` (empty commit/pr by default), note on `.gitignore` `.superpowers/`.

### Task 7: agent risk-reviewer
Files: `agents/risk-reviewer.md`
Risk: ordinary
Test level: frontmatter verified against docs; one dry-run review of a small sample diff with a planted race/IDOR to see it is caught
Content: synthesis §2 "agents/risk-reviewer.md".

### Task 8: README + local install check
Files: `README.md`
Risk: ordinary
Test level: `claude plugin validate .`; install from the local marketplace path in an isolated way that does NOT change the developer's global settings (e.g. `claude --plugin-dir` or a temp `CLAUDE_CONFIG_DIR` — check docs) and confirm skills/hooks/agent are listed; report exact commands
Content: what it is, install (marketplace add + `claude plugin install dev-flow@dev-flow --scope project`), requirements (jq), enforced vs advised table, hooks don't cover the human's own terminal (branch protection + CI are the backstop), how project CLAUDE.md overrides.

## Final review
Whole-repo review on Opus against the spec.
