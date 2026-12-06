# Design B (lens: TEAM) — report of blind designer, condensed faithfully
> Historical — current behaviour: README + docs/decisions.md

Facts it checked (superpowers 7.0.2 + plugin manifest docs):
- superpowers SDD ledger `.superpowers/sdd/` is git-ignored → teammates on other machines can't see it; handoff needs a committed record.
- superpowers SDD implementer commits by itself; brainstorming commits the spec → bypasses "human approves commits"; a hook must catch it.
- superpowers covers model selection only as guidance, nothing enforces.
- plugin: `dependencies`; `userConfig` stored in user's settings (personal prefs, not project policy); hooks can return ask/deny and apply inside subagents; `bin/` on Bash PATH; plugin-root CLAUDE.md is NOT loaded → instructions must live in skills.

## Tree
devflow/
- .claude-plugin/plugin.json — deps [superpowers, context7], userConfig (personal prefs only)
- skills/devflow (entry: step order, approval gates, which superpowers skill when), adopt (existing repo → project profile), bootstrap (new project → profile), testing-approach (choose or respect; write down), simplicity, model-routing, work-items (docs/work/<slug>/), ready-to-ship ("commit?" report), doctor (/devflow:doctor: setup identical to team)
- agents/ implementer.md (sonnet, TDD, never commits), implementer-risky.md (opus), reviewer.md (opus, task + final), re-reviewer.md (sonnet, narrow fix), convention-scout.md (sonnet, read-only, builds profile)
- hooks/hooks.json — SessionStart, PreToolUse(Bash), PreToolUse(Agent), Stop
- scripts/ session-brief.sh (active work items, owners, branch, dirty tree, missing profile), outward-gate.sh (commit/push/deploy/external → ask; secret reads → deny), agent-gate.sh (deny subagent call without explicit model), log-nudge.sh (Stop: code changed but log untouched → one reminder)
- bin/devflow-status — lists docs/work/* items and branches
- templates/ CLAUDE.project.md, devflow.json (project policy), settings.team.json (enabledPlugins + extraKnownMarketplaces + permissions), engineering/{conventions,testing}.md, work-item/{brief,log}.md, adr.md
No commands/ (skills are slash-invocable), no MCP, no output styles.

## Rules
devflow: idea → brainstorming → spec → writing-plans → human yes → SDD with devflow agents → requesting-code-review → ready-to-ship → human approves each outward action. Override superpowers: don't commit specs/plans/code until human approves. Outward actions one per question (commit, push, PR, merge, deploy, migrations on shared DB, external accounts). context7 before library API; outdated API = finding. Read CLAUDE.md → docs/engineering/* → docs/work/<active>/.
adopt: convention-scout reads package manager/lockfile, scripts, lint/format, test runner/layout, folders, commit style from git log, CI, ADRs; writes docs/engineering/conventions.md + testing.md describing CURRENT practice; inconsistencies → list options and ask; never "fix" toward plugin taste; create .claude/devflow.json with real commands and protected branches.
bootstrap: brainstorm stack → short ADR per choice; testing-approach "choose" mode; generate profile from templates.
testing-approach: existing approach wins; change only via ADR. New default: unit for domain, integration vs real Postgres for SQL, a few HTTP contract tests per route, Vue component tests + thin E2E. RED → GREEN shown. Per kind of change list required cases (happy, validation, access denied, not found, tenant/user isolation).
simplicity: simplest design passing today's tests (YAGNI); third duplicate extracted, not second; one reason to change per module; package by feature; logic independent of framework/IO (light ports & adapters); no new dependency without a sentence why; delete before adding; "clever" code = Important finding.
model-routing: main = human's choice; implementer Sonnet; risky implementer Opus (auth, PII, concurrency, migrations, money, deploys, tricky domain); design/plan audit/task review/final review Opus; re-review Sonnet; every subagent call names model (enforced by agent-gate); fix rounds fresh implementer with brief+report+findings+diff; deviation → `Ruling: what — why — cost if wrong`.
work-items: one unit = docs/work/<yyyy-mm-dd>-<slug>/ with brief.md, plan.md, log.md; one branch; worktree when parallel. brief header: owner, branch, status (proposed|active|blocked|review|done), next step. log.md append-only, COMMITTED (outlives git-ignored ledger). Update "Next step" at session end/handoff. Never edit another owner's active item. NO shared global STATUS file (merge conflicts) — devflow-status builds overview.
ready-to-ship: 5 parts (what per module & why; what it enables; checks RED→GREEN counts, typecheck/lint, findings fixed/deferred; caveats & extra files; tree of changed files + flow diagram) → exactly one question "Commit?"; same text reused as PR body in project's PR language; stage explicit paths only.
doctor: plugin version vs pinned in devflow.json; superpowers/context7 enabled; profile files exist; test/typecheck/lint commands run; no personal settings weaken project deny.
Agents shared body: read brief + profile, only listed commands; context7; load project skills the profile names (e.g. writing-tests); never commit/push/external; report files, RED then GREEN runs, open questions. reviewer: Critical/Important/Minor with file:line; spec compliance, simplicity, required test cases, access by permission not role. scout read-only.

## Where rules live
Plugin: process, gates, agents+models, hooks, templates. Repo CLAUDE.md (≤80 lines): product, stack, commands, links, project bans. Repo .claude/settings.json: extraKnownMarketplaces + enabledPlugins; permissions.deny .env*/secrets; ask for push/deploy CLIs — enforcement independent of plugin. Repo .claude/devflow.json: commands, protected branches, extra outward patterns (wrangler deploy, ssh prod, drizzle-kit push), risk paths forcing Opus implementer, pinned plugin version. Repo docs/: engineering/, decisions/ (ADR), work/. Personal ~/.claude + userConfig: chat language, explanation depth, reading list; hooks ensure personal can't weaken gates. Example: "commit?" report format → team-wide (doubles as PR body); "name the pattern, suggest reading" → personal.

## Behaviour
New: SessionStart sees no profile → suggests /devflow:bootstrap; ADRs; templates; first work item "walking skeleton + CI".
Existing: SessionStart → "run /devflow:adopt"; code-writing skills refuse until profile exists; profile = current practice, human approves; existing CLAUDE.md gets short devflow section; repo conventions win; gaps proposed as separate work items.

## Team
Onboarding: clone → trust → plugins; /devflow:doctor; devflow-status. Hooks/models/policy from repo+plugin. Handoff brief+log+branch; Stop nudge. Parallel: worktree per item; `git add -A`/`.` denied; SessionStart warns same item active elsewhere; draft PR as claim. Traceability: ADRs, Ruling lines, PR bodies. Enforced: outward ask, secrets deny, model required, blanket staging deny. Instructed: TDD, simplicity, review grading, log discipline.

## Risks
Hook regex gaps (scripts, npx) → project patterns + branch protection/CI backstop; hooks don't cover human terminals. superpowers implementer says "commit" → our agents override + hook asks; pin versions. Docs stale → nudge max once/session. Profile drift → doctor + reviewer. Cost: Opus every review expensive → devflow.json may lower default (project ADR). Tiny changes → "small change" path: one test, Sonnet implementer, Sonnet review, same gates. Personal vs project hooks: all run, deny wins.
Size ≈ 2,100 lines (≈1,000 skill text; skills ≤150 lines each).
