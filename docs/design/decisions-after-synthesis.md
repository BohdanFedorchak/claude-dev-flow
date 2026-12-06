# Decisions after synthesis (approved by the developer, 2026-12-03)
> Historical — current behaviour: README + docs/decisions.md

These override `synthesis.md` where they differ. Spec = `synthesis.md` + `our-design.md` + this file.

1. **Commits during plan execution — option (a).** Subagents never commit and never write to git; the main session checkpoints after each task with `git add <explicit task paths>`; review package is `git diff` (+ new files), not `BASE..HEAD`. Brainstorming / writing-plans do not commit spec or plan either — they wait for "Commit?". Enforced by `gate.sh`.

2. **Team handoff — "Active work" table in `docs/STATUS.md` from day one** (not deferred). One row per branch: branch, owner/session, plan file, last done task, date. Rule: update your row after each task and at session end. Reason: the developer already runs several sessions in parallel in one repo. The STATUS template includes the table.

3. **Model gate by risk label (replaces "deny Agent without model").** Every `Agent` call's prompt must START with a line `Risk: small|ordinary|risky|none` (first non-empty line, optionally ` — reason`; Ruling R7 — a label elsewhere in the text does not count). `gate.sh` (PreToolUse on `Agent`):

   | Risk label | Required model | Otherwise |
   |---|---|---|
   | missing / not the first line / unparseable | — | deny: "brief must start with a `Risk:` line; add `Risk: small|ordinary|risky|none` as the first line and set the model accordingly" |
   | `small` | — | deny: "small tasks are done by the main session (dev-flow: small-task threshold); use `Risk: none` for service calls" |
   | `ordinary` | `sonnet` | deny: "Risk: ordinary requires model: sonnet (got X). Raising needs `Risk: risky` + a Ruling in the journal" |
   | `risky` | `opus` | deny: "Risk: risky requires model: opus (got X)" |
   | `none` (service: search, docs lookup) | any, but explicitly set | deny if model empty: "set the model explicitly" |

   - Deviation (e.g. Opus on an ordinary task) = write a Ruling and label the brief `Risk: risky`.
   - `subagent_type: "fork"` ignores `model` → still needs a `Risk:` line, model check skipped.
   - The plan records `Risk:` per task with a reason; plan audit (Opus) checks labels.
   - Messages are in English (read by the agent).

4. **Language.** Plugin files (skills, agents, hooks messages, README, templates) are in **English**. The language of a project's docs/journal is asked at `bootstrap-project` and recorded in the project's CLAUDE.md. Chat language is personal (`~/.claude/CLAUDE.md`), not plugin.

5. Ordinary task review model = **Sonnet** (confirmed); risky review = Opus + `risk-reviewer` agent.
