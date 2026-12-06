# Plan-audit checklist

Reviewer rules for task diffs now live in `agents/task-reviewer.md` (and `agents/risk-reviewer.md`). This file is only the checklist for auditing a plan (Opus). Brief the auditor with the plan and spec, never with the main session's conclusions.

Before any hook/script task: can a native setting or a ready-made tool do this?

Every task names:
- `Files`, `Out of scope`, risk label (`small | ordinary | risky`) with reason, test level, and which breakage its test catches;
- an outcome that can be verified;
- an order that keeps the build green.

Also flag: hidden migrations, gold-plating, steps that skip a human gate (commit, deploy, secrets), a lowered risk label without a Ruling, and a risky task not assigned Opus.
