# Status

Updated: 2026-12-07

## Now
v1.3 implemented on `feat/v1.3` (plugin 0.3.0), not committed: plain-language rule, quick start / cleanup split, `//**/.env` rules. Plan v1.3 closed (final review: changes requested, fixed). Tests: `tests/run.sh` 698/0.

## Next step
Commit and PR on the owner's yes. After merge: pilot quick start on job-radar-api: re-run keeps every existing settings rule (union), and the memory archive move works in an interactive session (not observed live: nested headless claude cannot write there).

## Blockers
None. Commits and pushes only with the owner's explicit "yes" for that action.

## Open questions
- v1.4 idea: `skills/dev-flow/spec.md` — what a good spec contains (sections, person-facing screens, out-of-scope list). Today only the order spec → plan → code is written down. Raised 2026-12-07.
- Idea: tell the person when to clear the session. `execute-plan` already says "one task per session" + HANDOFF, but only as a rule for Claude — the person never hears it. Wanted: after `Task N: complete` (always on a long plan) write HANDOFF and end the message with "Task N closed, state is in the journal; next — Task N+1 in a new session: `/clear`, then 'continue the plan'"; the same hint in `plan-close.md` after a plan closes. Optional later: a Stop hook that reminds when the last ledger line is `Task N: complete` with no HANDOFF after it — only if HANDOFF gets skipped in practice. Raised by Bohdan 2026-12-07 (job-radar-api, plan CRM).
