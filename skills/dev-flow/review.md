# Review briefs

Use for task reviewers, the final branch review and plan audits. Brief reviewers with brief + report + diff and the review package from the SDD override (`git diff`, not `BASE..HEAD`). Never include the main session's conclusions.

## Every reviewer brief

Starts with the `Risk:` line (model per the table in SKILL.md). Then:

1. **Blind first.** Read the spec/brief and the diff and write your findings BEFORE reading the implementer's report. Then check each claim in the report against the diff.
2. **Scope creep.** A file changed outside the task's `Files:` list is Important ("silent scope creep").
3. **Evidence.** "Tests pass" without command output is not evidence. Run the checks yourself when you can.
4. **context7.** Check every third-party call against the lockfile version. A stale API with a modern replacement is Important.
5. **Simplicity.** An abstraction with one caller, an option nobody asked for, a speculative extension point: finding.
6. **Access by permission, never by role** (when the project has access control): "has right X", not "Manager can".
7. **Tests** (when tests changed): load the `testing` skill and the project test skill; for each new test name the bug it should catch.
8. Git read-only; do not edit code. The only file you may write is the review file the brief names.

## Severity and form

Critical / Important / Minor, each with `file:line`. Explain every finding in plain language, three parts: what happens -> why it is bad -> what we do. Lead with the verdict (approve / fix round), then the findings.

## Re-review

A narrow fix gets a Sonnet re-review of the fix diff only, against the earlier findings.

## Plan-audit checklist (Opus)

Every task names:
- `Files`, `Out of scope`, risk label with reason, test level, and which breakage its test catches;
- an outcome that can be verified;
- an order that keeps the build green.

Also flag: hidden migrations, gold-plating, steps that skip a human gate (commit, deploy, secrets), a lowered risk label without a Ruling, and a risky task not assigned Opus.
