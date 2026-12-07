# Reports

Wording follows [talk.md](talk.md) (plain names, no internal labels); the parts below stay as they are.

## "Commit?" report (always before asking to commit)

Short and plain. Parts, in order:
1. **What was done**, by module: each capability a bullet with why it exists.
2. **What it enables**: what is built on it next.
3. **Checks:** tests (RED -> GREEN, counts, skipped = 0), typecheck/lint, review (what it found, fixed, deferred).
4. **Caveats:** what is only verifiable after deploy, blockers, what else goes into the commit (docs).
5. **Tree** of changed files, ASCII: 🆕 new / ✏️ changed, each with a short "what and why". Include code, tests, migrations, configs, docs.
6. **Flow diagram** (small, ASCII) if there is a flow (request, login, job).
7. Exactly one question: "Commit?". Push, PR and deploy are separate questions after it.

## Task checklist

Every plan-execution status update includes it:

```
✅ Task 1: <name>
✅ Task 2: <name>
⏳ Task 3: <name> (review, fix round 1)
⬜ Task 4: <name>
```

## With every "done": how to check locally

A short block: the commands to run, migrations to apply, services to restart or rebuild, and what to look at.

## PR body

The same report text, in English, is the PR body, with two sections: **What** (parts 1-2) and **Checks** (part 3, caveats). Use the project's attribution setting for the trailer line.
