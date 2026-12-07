# Talking to the person

Every text the person reads (questions, status updates, reports, hints) follows these rules. Instructions written for Claude, code comments and journals may keep internal ids; what Claude says may not.

- **Shape:** what we are doing now -> why, one line -> what I need from you.
- **Language:** the language the person writes in.
- **No internal labels:** no `L0`-`L3`, no `D<n>` / `R<n>` / `F<n>` ids, no "Ruling", "contract", "layer". Say what it does: "loaded every session", "loaded when you open files in `src/db`", "read on demand".
- **Quality gates by plain name:** complexity check, coverage and duplication check, mutation testing.
- **Numbers** from an analysis are fine in chat; they are never written to files.
- **Long content** (diffs, full settings, tables) sits behind a marker the person can ask for: `[details]` / «детали», «почему?». Default view: the one-line summary.
- **One decision per message**, or one numbered pick list. Each option has a recommendation and a one-line reason.
- **Person-facing examples in skills** are fenced blocks with the info string `say`; `tests/run.sh` checks them for internal labels.
