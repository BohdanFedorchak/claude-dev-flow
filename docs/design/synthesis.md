# dev-flow — synthesis (ours + A minimal + B team + C quality)
> Historical — current behaviour: README + docs/decisions.md

Basis: the approved design (`our-design.md`) is the skeleton. From the competitors I took only what is cheap and what can be enforced in code. All three agree on four things, and v1 includes all four: (1) a **SessionStart hook** that injects the core gates, (2) a **PreToolUse hook that returns `ask`** for outward actions, (3) **superpowers SDD commits by itself**, so this has to be overridden, (4) **plugin CLAUDE.md is not loaded**, so rules go in skills and hooks.

Verified against the docs and installed superpowers 7.0.2:
- `dependencies` takes `"name"`, `"name@marketplace"` or `{name, marketplace, version}`.
- `userConfig` takes typed fields with `options`. Values are stored in the user's settings, so it is a personal setting, not project policy.
- Plugin agent frontmatter supports `model`, `tools`, `disallowedTools`, `skills` and `isolation: worktree`. It ignores `permissionMode`, `hooks` and `mcpServers`.
- PreToolUse `permissionDecision: ask` exists. Plugin hooks also fire for tool calls inside subagents, and the input carries `agent_id`.
- The subagent tool is named `Agent`, and its `tool_input.model` is visible to a hook.
- SessionStart `additionalContext` works (up to 10k characters).
- A plugin-root CLAUDE.md is not loaded.
- In superpowers, the SDD implementer prompt says "Commit your work", and the review package is built from `BASE..HEAD`.

**Not verified:**
- How `ask` behaves under `bypassPermissions`. Under auto mode, `ask` goes to the prompt.
- Stop `stop_hook_active`. Not needed in v1.
- `allowCrossMarketplaceDependenciesOn`. It comes from the approved design; check it with `claude plugin validate` during implementation.

---

## 1. File tree (~1,050 lines)

```
dev-flow/                                  (repo = marketplace)
├── .claude-plugin/
│   ├── marketplace.json        15   marketplace entry for the plugin
│   └── plugin.json             20   deps: superpowers, context7 (pinned); no userConfig
├── hooks/hooks.json            30   SessionStart + PreToolUse(Bash) + PreToolUse(Agent) + PreToolUse(mcp__.*)
├── scripts/
│   ├── session-start.sh        40   injects core contract + head of docs/STATUS.md / "no profile → bootstrap"
│   └── gate.sh                 90   ask / deny outward and git actions; requires `model` on Agent
├── tests/gate.bats             70   table tests for gate.sh (TDD: the hook is code)
├── skills/
│   ├── dev-flow/
│   │   ├── SKILL.md           150   process, gates, models, SDD overrides, principles (ours)
│   │   ├── review.md           55   reviewer and plan-auditor briefs (NEW: blind-first, scope creep)
│   │   └── report.md           40   «Commit?» report + checklist + "how to check locally"
│   ├── testing/SKILL.md       140   ours, plus a "break the code" probe (from C)
│   └── bootstrap-project/
│       ├── SKILL.md            90   new / existing project → profile in CLAUDE.md
│       └── templates/
│           ├── CLAUDE.project.md 50 sections: about, stack, commands, Testing, docs map, rules
│           ├── STATUS.md          15 Now / Next / Blockers / Pending decisions / date
│           └── settings.json      35 enabledPlugins, marketplace, permissions ask/deny, attribution
├── agents/risk-reviewer.md     55   Opus, read-only: security/PII/races/migrations/SQL (= "DB architect")
└── README.md                   60   install, teammate setup, "enforced vs advised" table
```

v1 has no commands/, bin/, MCP, output styles or userConfig. Skills are already invocable as `/dev-flow:…`.

---

## 2. Content by file

### plugin.json / marketplace.json
- `dependencies: [superpowers@claude-plugins-official (^7.0), context7@claude-plugins-official]`. Pinning matters: the SDD overrides depend on the text of superpowers prompts (risk noted by A and C).
- `version` is set explicitly, so process changes go through version bumps and PRs.

### hooks/hooks.json + scripts/gate.sh (NEW: enforcement instead of prose)
**Bash → `ask`** (native prompt, one per action) on:
- git: `git commit`, `git push`, `git merge`, `git rebase`, `git tag`, `git reset --hard`.
- GitHub CLI: `gh pr create|merge`, `gh release`.
- publish/deploy: `npm|pnpm|yarn publish`, `wrangler deploy|secret`, `vercel|fly deploy`, `docker push`, `terraform apply`, `kubectl apply|delete`.
- migrations: `drizzle-kit push|migrate`.
- remote shell: `ssh`, `scp`.

Project-specific commands (`ops/deploy.sh` and the like) go in the project's `permissions.ask`, not in the regex.

**Bash → `deny`:**
- `git add -A|--all|.`, with the message "stage explicit paths". This is an approved rule, now enforced.
- **Inside a subagent** (when `agent_id` is present), any git write: `commit|add|checkout|switch|pull|reset|stash|push|merge|rebase|restore|clean`. This enforces "subagents: git read-only". Message: "leave the changes in the working tree, the main session checkpoints them".

**Agent → `deny`** when `tool_input.model` is empty. Message: "set the model (see dev-flow: Models)". This enforces "model set explicitly in each subagent call" (from B).

**mcp__.* → `ask`** on tool names matching `(create|update|delete|merge|deploy|publish|send)` (from A). This covers "external services".

Bash is written to run on macOS bash 3.2 (no bash 4 features). A false positive costs one extra prompt.

### scripts/session-start.sh (consensus A/B/C)
Injects about 10 lines of contract, so the gates hold even if the skill doesn't trigger:
1. Nothing is implemented without an explicit "yes" to a stated plan. A general "go" is not a commit or deploy.
2. One outward action per question. The `/dev-flow:report` format comes before "Commit?".
3. Strict TDD: show the failing run first.
4. Code is written by an implementer subagent (except small tasks). The model is set on every call.
5. Check APIs with context7.
6. Secrets never go in chat or files.
7. Before any task, load `dev-flow`. Before tests, load `testing` and the project test skill.
8. The project CLAUDE.md overrides the plugin. Personal settings may tighten gates but never loosen them.

Then it prints the first 30 lines of `docs/STATUS.md`. If CLAUDE.md has no «Testing» section, it prints "run /dev-flow:bootstrap-project". It also prints `git status --short | head` and the current branch, so a tree shared with another session is visible.

### skills/dev-flow/SKILL.md
Gates, Execution, Git and Principles follow `our-design.md` unchanged (small-task exception, Ruling, fresh implementer for fixes, context7, cheap fixes, journal, a new session per long-plan task, KISS/DRY/ub-mode principles). **New or changed:**

- **Superpowers routing** (from A): new behaviour → brainstorming → writing-plans → approval → SDD; bug → systematic-debugging; done → verification-before-completion. Don't pick the `finishing-a-development-branch` options yourself; ask.
- **SDD override, written into the skill as a fixed Ruling** (codifies the current practice, Ruling R1 in plan-3b2b):
  - The implementer brief says "do not commit; git read-only; the hook will block it".
  - After each task, the main session checkpoints with `git add <explicit task paths>`.
  - The review package for the next task is `git diff` plus new files, not `BASE..HEAD`.
  - Brainstorming and writing-plans also don't commit the spec or plan. They wait for "Commit?".
- **Risk level per task is written in the plan** (from C): small / ordinary / risky, plus the reason. The plan auditor checks it. Raising the level is always allowed. Lowering it requires a Ruling.
- **Escalation** (from C): fix round 3 with no progress → stop and ask the human. This fits the approved rule "attack the premise after two failed fixes".
- **Inside an approved plan, Rulings decide only HOW, never WHAT** (from C). A change of scope, public API, schema or security boundary means stop and ask.
- **New dependency** only with one sentence on why, plus size and maintenance (from B and C). This adds to the approved "prefer ready-made tools".

### skills/dev-flow/review.md (NEW, from C, adapted)
**Every reviewer brief:**
- Read the spec, the brief and the diff, and write findings **before** reading the implementer's report. Then check each claim in the report against the diff. This strengthens the approved "never brief reviewers with the main session's conclusions".
- Files changed outside the task's `Files:` list → Important ("silent scope creep").
- A claim like "tests pass" without command output → not evidence.
- context7 for every third-party call, checked against the lockfile version. A stale API with a modern replacement → Important.
- Simplicity: an abstraction with one caller, an option nobody asked for, or a speculative extension point → finding.
- Severity is Critical / Important / Minor with file:line. Each finding is explained plainly as what happens → why it's bad → what we do (approved).
- Access is checked by permission, never by role. This applies when the project has access control.

**Plan-audit checklist** (Opus, from C, as prose rather than an agent). Every task names:
- `Files`, `Out of scope`, risk level, test level, and which breakage its test catches.
- An outcome that can be verified.
- An order that keeps the build green.

It also flags hidden migrations, gold-plating, and steps that skip a human gate.

### skills/dev-flow/report.md
The approved «Commit?» report, moved here unchanged:
- what was done, by module
- what it enables
- checks: RED→GREEN counts, typecheck/lint, findings fixed or deferred
- caveats
- ASCII tree with 🆕/✏️
- a flow diagram if there is a flow
- exactly one question.

Plus the ✅⏳⬜ checklist and the "How to check locally" block. **New** (from B): the same text, in English, becomes the PR body (What / Checks).

### skills/testing/SKILL.md
Follows `our-design.md` unchanged: presets, analysing the existing setup, rules 1–10, quality gates L1–L3, reviewer checklist. **New** (from C's test-auditor, as prose rather than an agent):
- For each new or changed test, the reviewer names the bug it should catch.
- On a risky task, the reviewer breaks the code by hand (flips a condition, drops a side effect, introduces an off-by-one), runs the test, then restores the code. If the test still passes, that's Critical. This is the cheap step before Stryker (L3).
- Added to the red flags: an expected value computed by the same code under test; a status-only assertion with no body or side-effect check; snapshot-only tests.

### skills/bootstrap-project/SKILL.md
Follows `our-design.md`. **Details from A, B and C:**
- **Existing project:** look at the lockfile and package manager, framework versions, tsconfig strictness, lint/format, CI, 3 sample tests per level, `git log -20` for commit style, and branch naming. Show the verdict with numbers and describe what exists rather than what "should" be. Disagreements go to STATUS «Pending decisions». Never overwrite anything. Append a 5-line pointer to an existing CLAUDE.md.
- **New project:** ask about the test model, e2e, gates and attribution, one question at a time. The first task is the test harness plus CI checks.
- `settings.json` template:
  - `extraKnownMarketplaces` + `enabledPlugins`
  - `permissions.ask` for the project's own deploy scripts
  - `permissions.deny: Read(./.env)`, `Read(./.env.*)` except `.env.example` (from B). This enforces "secrets never in chat".
  - `attribution` per the approved rule (default none).
  - Adds `.superpowers/` to `.gitignore`.

### agents/risk-reviewer.md (B reviewer + C risk-reviewer + our DB architect)
- `model: opus`, `tools: Read, Grep, Glob, Bash`. The hook blocks git writes, so Bash is safe.
- Checklist:
  - authorization by permission
  - a foreign tenant's id gets 404, not 403
  - PII in logs, errors and exports
  - injection
  - race windows (read-check-write without a lock or unique constraint)
  - idempotency of retries
  - migrations: locks on large tables, backfill separate from the constraint, expand/contract compatible with the deployed code, rollback or forward-fix
  - SQL: indexes and query plans.
- Every finding comes with a concrete failure scenario.
- Briefed only with brief + report + diff (approved rule).

### README.md
- Install: `/plugin marketplace add …`. A teammate runs `claude plugin install dev-flow@… --scope project` once.
- A table of what is **enforced** (hooks, deny) vs **advised** (TDD, review, simplicity) (from A and B).
- Hooks don't cover a human's own terminal. The backstop is branch protection plus CI.

---

## 3. Ideas → source → decision

| Idea | Source | Decision | Why |
|---|---|---|---|
| SessionStart contract + STATUS head | consensus A/B/C | taken | Gates must not depend on a skill triggering |
| PreToolUse `ask` on outward actions | consensus A/B/C | taken | Cheap enforcement of an approved gate |
| Override SDD auto-commit | consensus A/B/C (+ours) | taken, our way (index checkpoint) | Already proven in 20+ plans; see Decision 1 |
| Deny `git add -A` | B (+ours rule) | taken | Approved rule, one regex |
| Subagent git writes → deny via `agent_id` | ours rule, hook-enforced (new) | taken | Turns the "subagents never commit" prose into enforcement |
| Agent call without `model` → deny | B | taken | Approved rule, enforced cheaply |
| MCP write tools → ask | A | taken | "External services" gate |
| `.env` read deny in project settings | B | taken | Secrets rule, zero code |
| Templates for bootstrap | B, C | adapted (3 small files) | bootstrap needs them; ADR, work-item and engineering templates dropped |
| Blind-first review, scope creep, evidence claims | C | taken (review.md) | Cheap, strengthens our non-anchoring rule |
| Plan-auditor checklist | C | adapted (prose, no agent) | Approved "plan audit Opus" needed content, not an agent |
| Test-auditor "break the code" | C | adapted (testing skill, risky only) | Cheap step before Stryker |
| Risk tier recorded in plan | C | adapted to our 3 levels | Approved levels stay; only "written in plan + lowering = Ruling" added |
| risk-reviewer agent | B/C + our DB architect | taken (1 agent) | Fixed model + read-only + checklist reused across projects |
| Implementer/reviewer/re-reviewer agents | B | left out | SDD prompt templates + model hook cover it; agents would fork superpowers |
| convention-scout agent | B, C | left out | bootstrap skill does the scan; one-off |
| Report also = PR body | B | taken | Zero cost, team-ready |
| Superpowers routing table | A | taken | 5 lines |
| `userConfig.commit_gate` | A | left out | Conflicts with the approved gate; see Decision 1 |
| Project profile file (devflow.json / profile.md) | B, C | left out | CLAUDE.md «Testing» + settings `permissions.ask` are enough (ours + A) |
| docs/work/<slug>/ committed logs, no STATUS | B | left out (later) | Solo today; see Decision 3 |
| Active-work table in STATUS | A | deferred | Add when a 2nd person joins |
| `/doctor`, `bin/devflow-status` | B | later | `claude plugin validate` + bootstrap cover v1 |
| Evidence log (PostToolUse), Stop check/nudge | B, C | later | Nice, but extra hooks and state; review rule "no output = no evidence" covers it |
| guard-secrets Write hook | C | later | settings deny + rule first; add if a leak happens |
| ADRs | B, C | left out | Project decision; Ruling + vision §16 already serve |
| riskGlobs forcing Opus | C | later | Needs a profile file |
| Haiku for read-only search | A | adapted | Allowed if set explicitly (the hook only requires *some* model) |
| UI persona / mockup skills | ours | later | Already marked "later" in approved design |

---

## 4. Open decisions

**1. Commits inside SDD.** This conflicts with superpowers.
- (a) The approved rule: subagents never commit. Use an index checkpoint and a `git diff` review package, enforced by the hook.
- (b) A's option: implementers may commit locally on a feature branch, and the gate asks only on the default branch.
- (c) C's option: stash/ref snapshots.

**Recommendation: (a).** It is already the practice (Ruling R1), and the hook makes it hard rather than advisory. (b) is simpler for superpowers but contradicts an approved rule. (c) is C's own "riskiest mechanism".

**2. Model for ordinary task review.**
- The approved design says Sonnet (Opus for risky tasks).
- B and C say Opus for every task review.
- The project CLAUDE.md in job-radar-api still says "ревью задачи — Opus". The copies have already drifted.

**Recommendation:** keep Sonnet for ordinary tasks, and lean on the blind-first + scope-creep rules and the risk-reviewer for risky ones. Fix the project CLAUDE.md to point at the plugin (the source of truth) when adopting.

**3. Team handoff.** The journal is git-ignored (approved), so a teammate can't see it.
- (a) Keep it as it is. Rulings that matter go into the PR body.
- (b) A's "Active work" table in STATUS.
- (c) B's committed `docs/work/<slug>/log.md`.

**Recommendation:** (a) now, (b) when the first teammate arrives. (c) duplicates the journal and STATUS.

**4. How strict the Agent-model hook is.** Denying every `Agent` call without a model also hits quick Explore-style calls.

**Recommendation:** deny always. Simple, and the error message says which model to use. Revisit if it gets noisy.

---

## 5. Phasing

**v1 (~1,050 lines):**
- plugin.json and marketplace.json
- both hooks: session-start, plus gate.sh with bats tests written first
- the three approved skills, with the review.md and report.md additions
- the risk-reviewer agent
- bootstrap templates
- README
- Pilot on job-radar-api, then job-radar-web, replacing the copied CLAUDE.md process sections with a pointer.

**Later, each item only when a real need shows up:**
- Active-work table / per-branch status (when a teammate joins)
- Stop nudge for STATUS (when STATUS goes stale)
- evidence log and stop-check
- guard-secrets Write hook
- `/doctor`
- riskGlobs + profile file
- Stryker wiring (L3)
- UI persona / mockup / headless-browser skills
- `userConfig`, if a personal preference ever needs to reach a hook.

**Deliberately never (for now):**
- Custom TDD, debug or plan skills (superpowers owns them).
- Implementer agents (they would fork superpowers templates).
- ADR scaffolding.
- Format-on-edit hooks (left to the project's lint/prettier).
