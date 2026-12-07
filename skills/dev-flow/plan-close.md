# Plan close

When: the last task is accepted, or cleanup finds a finished journal (session-start warns).

1. **Promote Rulings.** Rulings that change WHAT or HOW beyond one task go to `docs/decisions.md`, one line each, exactly:
   `- YYYY-MM-DD — <decision> — <why> (<plan>-R<n>, <plan>)`, e.g. `(v1.2-R4, plan-v1.2)`
   Task-local Rulings stay in the journal.
2. **Update `docs/STATUS.md`:** Now, Next step.
3. **Archive.** Append `Plan <name> closed YYYY-MM-DD` as the last line of `progress.md` (session-start reads it as finished). Move `.superpowers/sdd/<plan>/` to `.superpowers/archive/<plan>/`. Fix doc references to the old path.
4. Show the diff, then ask "Commit?" ([report.md](report.md)).

Messages to the person follow [talk.md](talk.md); journal ids stay in the journal.
