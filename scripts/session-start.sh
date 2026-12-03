#!/bin/bash
# dev-flow SessionStart hook: injects the core contract, project state and setup hints.
# Output: hookSpecificOutput.additionalContext JSON (plain text if jq is missing).
# Never fails: always exit 0. Output is capped at ~3000 chars. No here-docs (sandbox, bash 3.2).

NL='
'
MAX=3000

# Paths are relative to the project root. The hook input's `cwd` follows Claude
# (into a worktree, after `cd`), while CLAUDE_PROJECT_DIR stays at the checkout
# where the session started (hooks docs). So: input cwd -> its git toplevel (or
# the dir itself outside git); CLAUDE_PROJECT_DIR only when the input has no cwd.
# The input is read only with jq present; without jq it stays unread. A terminal
# on stdin (manual run) is never read, so the script does not wait (R35).
dir=""
if [ ! -t 0 ] && command -v jq >/dev/null 2>&1; then
  dir=$(jq -r '.cwd // empty' 2>/dev/null)
fi
if [ -n "$dir" ] && [ -d "$dir" ]; then
  top=""
  command -v git >/dev/null 2>&1 && top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
  [ -n "$top" ] && dir=$top
else
  dir=${CLAUDE_PROJECT_DIR:-.}
fi
cd "$dir" 2>/dev/null || true

ctx='dev-flow working contract for this session:'
ctx="$ctx$NL"'1. Nothing is implemented without an explicit "yes" to a stated plan. A general "go" is not a commit or deploy.'
ctx="$ctx$NL"'2. One outward action per question. The report format in the dev-flow skill (report.md) comes before "Commit?".'
ctx="$ctx$NL"'3. Strict TDD: show the failing run first.'
ctx="$ctx$NL"'4. Code is written by an implementer subagent (except small tasks). Every Agent call brief starts with a `Risk: small|ordinary|risky|none` line and the model follows the label; `small` is for the main session only (subagent briefs use ordinary, risky or none).'
ctx="$ctx$NL"'5. Check APIs with context7.'
ctx="$ctx$NL"'6. Secrets never go in chat or git.'
ctx="$ctx$NL"'7. Before any task, load `dev-flow`. Before tests, load `testing` and the project test skill.'
ctx="$ctx$NL"'8. The project CLAUDE.md overrides the plugin. Personal settings may tighten gates but never loosen them.'

emit() {
  if command -v jq >/dev/null 2>&1; then
    jq -n --arg c "$1" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}' 2>/dev/null \
      || printf '%s\n' "$1"
  else
    printf '%s\n' "$1"
  fi
}

# Without jq or head/cut/grep there is nothing safe to add: contract only.
if ! command -v jq >/dev/null 2>&1 || ! command -v head >/dev/null 2>&1 \
   || ! command -v cut >/dev/null 2>&1 || ! command -v grep >/dev/null 2>&1; then
  emit "$ctx"
  exit 0
fi

# Setup hints (kept before the variable-size parts so truncation never drops them).
# Testing section = a ##..###### heading whose text is exactly "Testing".
if [ -f CLAUDE.md ] && grep -Eq '^#{2,6}[[:space:]]+Testing[[:space:]]*$' CLAUDE.md 2>/dev/null; then
  :
else
  ctx="$ctx$NL${NL}dev-flow: CLAUDE.md has no Testing section - run /dev-flow:bootstrap-project"
fi
if ! jq -e '[(.permissions.ask // [])[], (.permissions.deny // [])[]] | any(type == "string" and startswith("Bash(git push"))' .claude/settings.json >/dev/null 2>&1; then
  ctx="$ctx$NL${NL}dev-flow: commit/push/deploy prompts are not configured in .claude/settings.json - run /dev-flow:bootstrap-project"
fi

# docs/STATUS.md: excerpt (first 30 lines, long lines cut, total capped)
if [ -f docs/STATUS.md ]; then
  st=$(head -n 30 docs/STATUS.md 2>/dev/null | cut -c1-120 | head -c 900)
  [ -n "$st" ] && ctx="$ctx$NL${NL}docs/STATUS.md (excerpt):$NL$st"
fi

# git: branch and short status (skipped outside a git repo or without git)
if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  br=$(git branch --show-current 2>/dev/null)
  [ -z "$br" ] && br="(detached HEAD)"
  gs=$(git status --short 2>/dev/null | head -n 15 | cut -c1-80 | head -c 600)
  ctx="$ctx$NL${NL}git branch: $br"
  if [ -n "$gs" ]; then
    ctx="$ctx${NL}git status --short (first 15; a dirty tree may belong to another session):$NL$gs"
  else
    ctx="$ctx${NL}git status: clean"
  fi
fi

if [ "${#ctx}" -gt "$MAX" ]; then
  ctx="${ctx:0:$MAX}"
fi
emit "$ctx"
exit 0
