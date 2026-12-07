---
name: testing
description: Use when writing, changing or reviewing automated tests (unit, integration, e2e), choosing a test level, setting up a project's test model or quality gates, or analysing an existing test setup. Triggers - "write tests", "add a test", "test strategy", pyramid vs trophy, coverage, mutation testing, flaky test, review of tests.
---

# Testing

Generic testing rules for any project. For the red-green-refactor loop itself use `superpowers:test-driven-development`; this skill decides WHICH tests, at WHICH level, and how a reviewer judges them. Project specifics (commands, helpers, naming) live in the project's CLAUDE.md «Testing» section and, if it has one, a project test skill (create one only when the project's rules grow beyond CLAUDE.md): generic = principles, project = specifics; on conflict the project wins.

## Step 0: find the project's model (before writing any test)

1. Read CLAUDE.md «Testing». Found a recorded model, levels and commands: FOLLOW it. Changing the model is a separate decision with the developer, never a side effect of a task.
2. Load exactly one test skill: the project's own if it has one; `dev-flow:testing` (this skill) only when it has none.
3. No «Testing» section: analyse the setup. Find 2-3 recent test files per level as samples; note levels, real vs mocked DB, e2e, runners, naming, helpers dir. Show the verdict with numbers in chat only (e.g. "41 unit, 12 integration on real Postgres, 0 e2e"). Follow what exists; offer to record model, levels, e2e, gates and commands in CLAUDE.md, never the counts.
4. Almost no tests: treat it like a new project (next line).
5. New project: choose a preset at bootstrap (`bootstrap-project`).

Presets (pyramid / trophy), the e2e choice and quality gates (complexity check, coverage and duplication check, mutation testing): see [models.md](models.md). They are recorded in CLAUDE.md «Testing» as: model, levels, e2e yes/no/later, gates, commands (never counts).

## Rules (reviewer checklist mirrors 1-10)

1. **Level by model.** Test each rule at one level. All variants at the lowest level that can prove it; one representative case above it.
2. **Each test catches its own breakage.** One test = one rule; variants via a table (`test.each`). Do not test libraries field by field. No checkbox tests (status 200 only). Test behaviour, not implementation: if it still passes when the functions return nothing, delete it.
3. **After an error nothing changed:** data, events, sent messages. Side effects asserted by type + key fields + exactly one. If the project has access control, an access table: 403 vs 404 and the error code per case.
4. **Mock only the external or uncontrollable** (network, clock, mail). A mock of an own module needs a comment why. DB real or not: as the model says.
5. **Determinism:** explicit ordering in queries and assertions; time is a parameter or fixed, never "now"; no `sleep`, poll async conditions instead.
6. **Isolation:** own data per test, a unique tag per file, clean only what you created (no truncate, no unfiltered delete).
7. **Run one file, then everything.** Report the skipped count; it must be 0 (a silently skipped integration suite is a green lie).
8. **Shared helpers** come from the support folder, no copies. Test names read "condition -> result", no task numbers. Split big files.
9. **UI:** query as the user sees it (role, text, label). Mock the network at the boundary, not own composables or hooks.
10. **Test library API via context7** (current docs), not from memory.

## Reviewing tests

- For every new or changed test, name the bug it would catch. Cannot name one: finding.
- Red flags: an expected value computed by the code under test; status-only assertion with no body or side-effect check; snapshot-only test; mock of the thing being tested; test that passes on an empty implementation; `skip`/`only`/`todo` left in; assertion inside a `catch` that never runs when nothing throws.
- Risky tasks (the plan's risk tier says risky): break the code by hand. Flip a condition, drop a side effect (the event insert), introduce an off-by-one, run the test, then restore the code exactly; `git diff` must show no change afterwards. Test still passes: Critical. This is the cheap step before mutation testing. A read-only reviewer does not run the probe; it asks the main session or implementer to run it.
- Severity: Critical = rule 3 broken (state changed after an error) or a test survives the probe. Important = rules 1, 2, 4, 5, 6, 7, 9 broken. Minor = rules 8 and 10 (naming, helper copies, docs source).

## Quality gates

The complexity check (blocking), the coverage and duplication check (report only) and mutation testing (on demand, risky tasks) are defined only in [models.md](models.md): what each gate is, how to read it and what to record.

## Common mistakes

| Mistake | Fix |
|---|---|
| Added an e2e or DB-mocked test the model does not call for | Re-read the model; lower the level |
| Wrote tests after the code and they pass at once | Apply `superpowers:test-driven-development`: see it fail first |
| Only the happy path | Rule 3: error path leaves nothing changed; access table |
| Copied a helper into the test file | Rule 8: move to support, reuse |
| Declared "tests pass" without a run | Run, report counts and skipped = 0 (`superpowers:verification-before-completion`) |
