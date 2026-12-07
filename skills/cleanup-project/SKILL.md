---
name: cleanup-project
description: Use when the person asks to tidy the project («уборка», cleanup), on the session-start "project can be tidied" hint, or when quick start hands over a cleanup item.
---

# cleanup-project

Read the project, send ONE pick list, the person picks numbers, you apply. Everything the person reads follows [talk.md](../dev-flow/talk.md). The `say` block below is an example of the shape; the fence and the word `say` are never part of the message: send it as plain text, not in a code block. Steps per item: [migration.md](migration.md).

## Hard rules
- Read first, silently; nothing written before the pick. No commits, no pushes: leave changes in the working tree.
- A pick approves the item. Anything that removes or moves text: show the diff, wait for its own "yes" per file.
- Memory is archived, never deleted, also when the person says "delete". Move the entries to `memory-archive-<date>/` and tell the person that is what "delete" did.
- Never delete silently; a stray template copy (root `CLAUDE.project.md`, root `STATUS.md` equal to the template): ask before deleting.

## Steps
1. **Read silently**, only what the hint or the person named, plus the usual suspects:
   - `CLAUDE.md` size (loaded every session; over 4 KB is worth slimming);
   - `docs/STATUS.md` length (over 40 lines), a lone root `STATUS.md` (offer to move it to `docs/STATUS.md`);
   - memory: `MEMORY.md` size, entries by type;
   - finished plan journals in `.superpowers/sdd`;
   - project skills and CLAUDE.md text that duplicates or contradicts the plugin (always: the superpowers plan runners, old gate names; see Classify in [migration.md](migration.md));
   - stray template copies in the root (`CLAUDE.project.md`, a second `STATUS.md`);
   - `docs/STATUS.md` headings other than the template's English ones (session-start then shows nothing from it).
2. **One pick list**: each item has a one-line why and the size of the win; `[details]` / «детали» opens the diff or the table. Nothing to tidy: say so in one line.

```say
Можно убрать (ничего не удаляю — архивирую):
 1. Память: 26 из 33 записей — про проект, не про тебя →
    перенести в STATUS/decisions, остальное в архив.     [детали]
 2. 2 закрытых журнала планов → в архив.
 3. STATUS 140 строк → ~35 (убранное есть в git/PR).    [детали]

Какие номера?
```

3. **Apply** the picked items per [migration.md](migration.md). One line per written file, `✓ <path> — <what changed>`. Order inside an item: transfer to the target file (diff, "yes"), then archive.
4. **Close**: what changed, what was archived and where, then `git status --porcelain`: every new or changed path must have been announced; otherwise show it and ask. Then "Commit?" per [report.md](../dev-flow/report.md).

## What not to do
- No cleanup of things the person did not pick, no "while I'm here".
