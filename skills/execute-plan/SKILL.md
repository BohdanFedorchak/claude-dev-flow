---
name: execute-plan
description: Use when executing an approved implementation plan task by task, or continuing a plan after a session reset or context loss.
---

# Execute a plan

Main session = controller. It dispatches agents, checks, decides. Subagents write code. Nobody commits before the person's "yes".

## 1. Setup

- Read the plan and its spec. Journal dir: `.superpowers/sdd/<plan file name without .md>/`.
- `progress.md` there is append-only (`>>` or Edit, never overwrite; the gate denies it). Write `plan-path` once: one line, the plan path relative to the repo root (the gate reads it).
- Resume: trust the ledger plus `git status` and the index. Never rerun a task the ledger marks complete.
- Ledger line: `Task N: <event> — <detail>`. A decision: `Ruling Rk: <what> — <why> — <cost if wrong>`. Never start a task line with "Plan" (session-start reads that as a closed plan).

## 2. Per task (one implementer at a time)

- Small task (no new behaviour, 1-2 files, not risky): do it yourself, no subagent, run the tests, go to step 5.
- Brief file `task-N-brief.md` = output of `scripts/task-brief.sh <plan> N` plus your additions: verified facts, rulings, the report path `task-N-report.md`.
- Dispatch `dev-flow:implementer` with the brief path. Risky task: pass `model: opus`; otherwise the gate picks the model from `.claude/dev-flow.json`.
- The report ends with: Status, Files, **test skill loaded**, tests with counts and skipped.
- Claude Code may refuse the subagent's file write. Then the report arrives as text; save it yourself as `task-N-report.md` (same for `task-N-review.md`).

## 3. On DONE

- DONE_WITH_CONCERNS or BLOCKED: read the concerns, answer or rule (ledger), then continue.
- Re-run the tests yourself. Run `scripts/review-package.sh <journal-dir> N <task Files paths>`; it prints the diff path (working tree vs index, untracked files included). Pass the paths: an uncommitted spec or plan would otherwise enter every package.
- Dispatch `dev-flow:task-reviewer` with paths only: brief, report, diff. Never your conclusions. Ask it to check that the report names a loaded test skill. Risky task: also `dev-flow:risk-reviewer`.

## 4. Findings

- A **fresh** `dev-flow:implementer` gets brief + report + findings + diff. Never resume the old one.
- Then a narrow re-review: rename the old package to `task-N-review-rK.diff` (K = round), run `review-package.sh <journal-dir> N <task paths>` again (it rebuilds the whole task diff — nothing was staged in between), and give the re-reviewer the earlier findings plus both packages; it checks only the findings and what changed. A risky task is re-reviewed on the same strong model (`model: opus`), not the cheap one.
- Cap: 3 fix rounds. Round 3 without progress: stop, ledger it, ask the person.

## 5. Approved

- `git add <explicit task paths>`. Never `-A` or `.`: the index is everything accepted so far, and the next review diff depends on it.
- Ledger: `Task N: complete — <tests, review verdict>`.

## 6. After all tasks

- Final review: Opus, whole working-tree diff vs the base branch + plan + spec (spec coverage, Review Focus items tested, size targets).
- Then the report (dev-flow `report.md`) and "Commit?". Plan close: dev-flow `plan-close.md`.

## Long plans

One task per session. After a checkpoint append a block to the ledger:
`HANDOFF: state — <what is done, what is in the index>; next — Task N`.

Status updates and questions to the person follow [talk.md](../dev-flow/talk.md); journal ids stay in the journal.
