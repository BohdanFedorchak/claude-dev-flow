# Design A (lens: MINIMALISM) — condensed faithfully
> Historical — current behaviour: README + docs/decisions.md

Idea: superpowers covers process, context7 docs; plugin adds only mechanical gates, concrete model policy, committed handoff file, project onboarding. 2 skills + 2 hooks, ~400 lines.
Facts: plugin `dependencies`, `userConfig` (incl. `options` pickers), hooks, agents, skills; plugin-root CLAUDE.md not loaded → rules via skills or hook-injected context; plugin agents ignore permissionMode and hooks. superpowers 7.0.2 SDD implementers commit per task (review package diffs BASE..HEAD); ledger in git-ignored .superpowers/sdd/; generic model-tier advice exists.

## Tree
devflow/
- .claude-plugin/plugin.json — deps [superpowers, context7] pinned; userConfig.commit_gate
- hooks/hooks.json; hooks/session-start.sh (injects 8-line core contract + head of docs/STATUS.md, or "run /devflow:setup"); hooks/gate.sh (PreToolUse → permissionDecision "ask" for outward/irreversible)
- skills/workflow/SKILL.md (gates, routing to superpowers, models, handoff, principles); skills/setup/SKILL.md (onboard new or existing: detect, propose, write after approval)
- README.md (install, enforced vs advised); marketplace.json alongside.

## Content
gate.sh (Bash + mcp__.* matchers): returns "ask" (native permission prompt; fires inside subagents). Bash: git push, git commit (per commit_gate), git merge|rebase onto default branch, git reset --hard, git tag, gh pr create|merge, gh release, npm/pnpm/yarn publish, wrangler deploy|secret, docker push, terraform apply, kubectl apply|delete, drizzle-kit push|migrate. MCP: mcp__*__(create|update|delete|merge|deploy|publish|send)*. commit_gate userConfig: `always` or `default-branch` (local feature-branch commits reversible, keeps SDD per-task commits smooth). False positive = one extra prompt. Plain bash/grep.
session-start core contract (so gates hold even if no skill triggers): 1 build nothing without explicit yes to a stated plan; general "go" ≠ commit/push/deploy; 2 one outward action per question, before asking show what changed, checks with output, git diff --stat; 3 test first, project test approach from CLAUDE.md; 4 context7 vs lockfile version before writing/reviewing; 5 follow existing conventions — propose, don't apply; 6 update docs/STATUS.md after each task and at session end; 7 project CLAUDE.md overrides plugin; personal may tighten gates, never loosen; 8 never secret values in chat/files/commits. Then prints first 40 lines of STATUS.
workflow skill: routing new behaviour → brainstorming → writing-plans (plan committed to docs/plans/) → SDD; bug → systematic-debugging; done → verification-before-completion, then ask human; don't call finishing-a-development-branch options yourself. Model policy (always pass model): implementer Sonnet; risky implementer (auth/security, PII, money, concurrency, migrations/data-destructive, deploy/infra) Opus; analysis/plan audit/risky review/final branch review Opus; routine task review + narrow re-review Sonnet; read-only search Haiku allowed. Deviation → ledger line what/why/cost. Briefs: obey gate, no push, context7, project test style. Principles (7): match surrounding code over "better" patterns; smallest change that passes; no abstraction before third use; no dependency without asking; validate at boundaries, core pure; prefer deleting; one way to do each thing. Handoff: ledger personal scratchpad; docs/STATUS.md shared truth: Now, Next, Blockers, Pending decisions, Active work table (branch, owner, plan file, last done task), date; ≤40 lines, rewrite not append. Decisions: suggest; record after approval, say what else affected.
setup skill: detect package manager/lockfile, framework versions, tsconfig strictness, lint/format, test runner/config, read 3 existing tests (level, naming, DB strategy), CI, existing CLAUDE.md/README, commit style git log -20, branch naming. Existing: describe, never "should"; test approach as is; disagreements → STATUS "Pending decisions". New: offer 2–3 test approaches with recommendation (Vitest; unit for pure domain; integration on real Postgres in Docker for repos+HTTP; Vue component tests; few e2e); human picks. Proposal first; after yes writes: CLAUDE.md "Engineering" section ≤40 lines (commands, test approach, conventions, project rules); docs/STATUS.md; .claude/settings.json (enabledPlugins, marketplace, permissions.ask for project's own deploy/release scripts); .gitignore .superpowers/.

## Where
Plugin: generic process. Project CLAUDE.md: stack, commands, test approach, conventions, domain rules, docs map. Project settings.json: plugin enablement + marketplace, permissions ask/deny for project deploy. docs/STATUS.md + docs/plans/: committed handoff. .superpowers/sdd ignored: per-run ledger. ~/.claude/CLAUDE.md: language, explanation depth, "explain before commit" format, reading list. userConfig commit_gate: personal risk preference needing a hook.

## Team
Committed settings → teammates prompted; deps. Pinned version → process changes via PR. STATUS Active work table one row per branch/owner. PR = shared human gate. Hard rule → CI or permissions.deny, not more prose.

## Deliberately left out
Agents (superpowers ships prompt templates; model per dispatch); read-only reviewer agent; commands; custom TDD/debug/review skills; templates dir (STATUS inline); stack-specific skills; format/lint-on-edit hooks; ADR/roadmap/vision scaffolding; "fresh implementer for fix rounds" (belongs in project/personal CLAUDE.md); MCP, monitors, output styles.

## Risks
Gate bypass via wrapper scripts/aliases → setup adds project scripts to permissions.ask; verify hook "ask" under auto/bypass modes per version. SDD friction with commit_gate=always. Skill not triggering → session-start contract covers gates/handoff, model policy/principles depend on skill loading. superpowers drift → pin. STATUS stale/conflicts → later Stop hook. Context cost ~50 lines/session. Opus cost limited. finishing-a-development-branch offers merge/PR → workflow says ask, gate catches.
Size ~380 lines (+15 marketplace).
