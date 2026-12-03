---
name: dev-flow
description: Use when starting, planning, executing, reviewing or reporting any development task in a project that uses dev-flow - implementing a plan task, dispatching an implementer or reviewer subagent, asking to commit, push or deploy, or deciding how much process a change needs.
---

# dev-flow

The process layer on top of superpowers. The SessionStart contract holds the one-line summary of each gate; this skill holds the detail. The project CLAUDE.md overrides this skill; personal settings may tighten gates, never loosen them.

## Gates

- **No implementation without an explicit "yes"** from the person running the session to a stated plan (project CLAUDE.md may name approvers). Say what will be done first, then wait.
- **Commit, push, deploy, external services: only with approval of that specific action.** A general "go" on the task is not one. One outward action per question. Before "Commit?" show the report ([report.md](report.md)).
- **Decisions are discussed first.** Docs change only after approval; say what else the change affects.
- **Secrets never go in chat or git.** The human enters values; chat carries variable names only.
- **Attribution** (AI co-author line): ask once per project before the first commit or PR, record it in the project `.claude/settings.json` `attribution`. Until answered: none.

What is enforced and what is advice: the plugin hook enforces only the `Risk:` line and model on Agent calls, subagent git read-only, and ask on every MCP tool that is not a read tool (get, list, read, search…). The prompts on commit/push/deploy and the `git add -A` deny live in the project `.claude/settings.json` (written by `bootstrap-project`). Everything else here is advice you must follow yourself.

## Superpowers routing

| Situation | Use |
|---|---|
| New behaviour or feature | `superpowers:brainstorming` -> `superpowers:writing-plans` -> approval -> `superpowers:subagent-driven-development` |
| Bug or failing test | `superpowers:systematic-debugging` |
| About to say "done" | `superpowers:verification-before-completion` |
| Branch finished | ask the human; never pick a `finishing-a-development-branch` option yourself |

## SDD overrides (fixed Ruling)

Superpowers' SDD prompts say "commit your work" and build the review package from `BASE..HEAD`. Here:

1. Nobody commits during a plan. Brainstorming and writing-plans do not commit the spec or plan either; they wait for "Commit?".
2. The implementer brief says: do not commit, git is read-only, the hook will block writes.
3. **Checkpoint:** after a task passes review, the main session runs `git add <explicit task paths>`. The index holds everything accepted so far.
4. **Review package** for the next task: `git add -N <new files>`, then `git diff` (working tree vs index) and `git diff --stat`, saved as `task-N-review.diff` in the journal folder.
5. Stage explicit paths only, never `git add -A` / `.`. Check `git status` first: other sessions may share the tree. If the folder is busy, propose a sibling worktree.

## Execution

- **Strict TDD:** show the failing run first, then code (`superpowers:test-driven-development`).
- **Code is written by an implementer subagent.** Exception, the **small task** - ALL of: no new behaviour (typo, text, doc, config, rename, dependency bump, one-line fix with an existing test), 1-2 files, not risky. Then the main session does it after approval (TDD if code), no reviewer, run typecheck/lint/tests instead.
- **Risk label per task**, written in the plan with a reason: `small | ordinary | risky`. The plan audit checks labels. Raising is always allowed; lowering needs a Ruling. Risky = security, PII, races, migrations, deploy, complex domain.
- **Models** (set explicitly in every Agent call; deviation = Ruling and label `risky`):

| Work | Risk label | Model |
|---|---|---|
| Main session | - | Opus |
| Implementer, ordinary | `ordinary` | Sonnet |
| Implementer, risky | `risky` | Opus (via Ruling) |
| Analysis, design, plan audit, final branch review | `risky` | Opus |
| Task review, ordinary | `ordinary` | Sonnet |
| Task review, risky | `risky` | Opus, plus the `risk-reviewer` agent |
| Re-review of a narrow fix | `ordinary` | Sonnet |
| Search, docs lookup | `none` | any, set explicitly |

- **Every brief** starts with the line `Risk: small|ordinary|risky|none` (first non-empty line; the hook checks it). `small` is never a subagent brief label (small tasks are done by the main session, the hook refuses it); service calls use `none`. Then it carries: no git writes (leave changes in the working tree); "check APIs with context7"; if tests are written or changed, "load the `testing` skill and the project test skill"; Files / Out of scope; the test level and what breakage the test catches.
- **Review fixes go to a fresh implementer** (new call: brief + report + findings + diff). Never resume the old one (anchoring, bloated context).
- **Fix round 3 with no progress: stop and ask the human.** After two failed fixes sharing one premise, attack the premise.
- **Cheap review fixes** are proposed before commit; "cheap" = fits the same fix round. Otherwise journal as deferred with the reason.
- **Rulings decide HOW, never WHAT.** Change of scope, public API, schema or security boundary: stop and ask.
- **Specialist reviewers by risk** (e.g. the `risk-reviewer` for SQL, schema, migrations; also at spec time), briefed with brief + report + diff only. Never with the main session's conclusions. Reviewer briefs: [review.md](review.md).
- **context7 when writing and reviewing.** A stale API with a modern replacement is a finding. Turn on the lint rule where one exists.
- **Prefer ready-made tools.** Estimate size honestly before approval. A new dependency needs one sentence: why, size, maintenance.

## Journal and handoff

- `.superpowers/sdd/<plan>/progress.md` (gitignored) plus briefs, reports, diffs. Append, never rewrite. Decisions as `Ruling: what - why - cost if wrong`. Tasks marked complete are never rerun; check `git log` and the journal on resume.
- Plan files are immutable after execution starts; deviations go to the journal.
- Long plan: new main session per task. Handoff through `docs/STATUS.md` and the journal.
- **Active work row:** `docs/STATUS.md` has an "Active work" table, one row per branch: branch, owner/session, plan file, last done task, date. Update your row after each task and at session end.

## Git and language

- Commits, PRs and branches in English (What / Checks). Docs language is a project decision (project CLAUDE.md).
- Subagents: read-only git only (status, diff, log, show…). Check the current branch before any commit.

## Principles

- **KISS / YAGNI:** the simplest thing that solves today's task; first remove, reuse, or use a ready-made tool. If you cannot explain it in two sentences, look for something simpler.
- **DRY:** one decision lives in one place. Merge places that change for the same reason; similar code changing for different reasons is not duplication. Unsure: rule of three.
- Subtract before you add. Make illegal states impossible. Parse at the boundary, trust inside. Make operations idempotent. Test behaviour, not implementation.

## Reference

- [review.md](review.md): reviewer brief, severity, plain-language findings, plan-audit checklist.
- [report.md](report.md): the "Commit?" report, task checklist, how-to-check block, PR body.
