#!/bin/bash
# dev-flow SessionStart hook: injects the contract, warnings, project state (L0).
# Output: hookSpecificOutput.additionalContext JSON (plain text if jq is missing).
# Never fails and never waits: always exit 0. Output is capped at 3000 chars (char-safe).
# Any piece whose tool is missing or fails is skipped silently. No here-docs (bash 3.2, sandbox).

NL='
'
MAX=3000
TESTED_SP='7.0.2'

# Paths are relative to the project root. The hook input's `cwd` follows Claude
# (into a worktree, after `cd`), while CLAUDE_PROJECT_DIR stays at the checkout
# where the session started (hooks docs). So: input cwd -> its git toplevel (or
# the dir itself outside git); CLAUDE_PROJECT_DIR only when the input has no cwd.
# The input is read only with jq present; without jq it stays unread. A terminal
# on stdin (manual run) is never read, so the script does not wait (R35).
# Plugin root = this script's own ../, resolved before any `cd` (a relative $0 breaks after it).
pr=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd)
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
ctx="$ctx$NL"'1. Nothing is implemented without an explicit "yes" to a stated plan.'
ctx="$ctx$NL"'2. Commit, push, deploy, external changes: one action per question, each with its own "yes"; the report (dev-flow `report.md`) comes before "Commit?".'
ctx="$ctx$NL"'3. Strict TDD: show the failing run first.'
ctx="$ctx$NL"'4. Plan tasks are coded by `dev-flow:implementer` (small tasks: main session); plans run through `dev-flow:execute-plan`.'
ctx="$ctx$NL"'5. Check library APIs with context7.'
ctx="$ctx$NL"'6. Secrets never go in chat or git.'
ctx="$ctx$NL"'7. Auto-memory is about the person only; project facts go to the repo (dev-flow `memory.md`).'
ctx="$ctx$NL"'8. Load `dev-flow` before planning, dispatching subagents or asking to commit.'

emit() {
  if command -v jq >/dev/null 2>&1; then
    jq -n --arg c "$1" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}' 2>/dev/null \
      || printf '%s\n' "$1"
  else
    printf '%s\n' "$1"
  fi
}

# Without jq or head/cut/grep there is nothing safe to add: contract + one warning.
if ! command -v jq >/dev/null 2>&1 || ! command -v head >/dev/null 2>&1 \
   || ! command -v cut >/dev/null 2>&1 || ! command -v grep >/dev/null 2>&1; then
  emit "$ctx${NL}${NL}dev-flow: jq not found"
  exit 0
fi

has() { command -v "$1" >/dev/null 2>&1; }

# cut_chars <n>: stdin -> first n CHARACTERS (never a split multibyte char).
# perl decodes UTF-8 itself, so it does not depend on LANG (hook env may have none).
# Fallback: n bytes, then iconv -c drops an incomplete trailing sequence.
cut_chars() {
  if has perl; then
    N="$1" perl -CS -0777 -ne 'print substr($_, 0, $ENV{N})' 2>/dev/null && return 0
  fi
  if has iconv; then
    head -c "$1" | iconv -c -f UTF-8 -t UTF-8 2>/dev/null
  else
    head -c "$1"
  fi
}

# clip_lines <n>: stdin -> every line cut to n characters
clip_lines() {
  if has perl; then
    N="$1" perl -CS -pe 's/\r?\n\z//; $_ = substr($_, 0, $ENV{N}) . "\n"' 2>/dev/null && return 0
  fi
  cut -c1-"$1"
}

# Output lines before the STATUS excerpt, in this order (kept before the variable-size
# parts so truncation never drops them): setup, tidy, template copies, other warnings.
# Setup: Testing section = a ##..###### heading whose text is exactly "Testing".
miss=""
if [ -f CLAUDE.md ] && grep -Eq '^#{2,6}[[:space:]]+Testing[[:space:]]*$' CLAUDE.md 2>/dev/null; then
  :
else
  miss="Testing section in CLAUDE.md"
fi
if ! jq -e '[(.permissions.ask // [])[], (.permissions.deny // [])[]] | any(type == "string" and startswith("Bash(git push"))' .claude/settings.json >/dev/null 2>&1; then
  miss="${miss:+$miss, }ask before commit/push"
fi
if ! jq -e '(.permissions.deny // []) | any(type == "string" and startswith("Read(//**/.env"))' .claude/settings.json >/dev/null 2>&1; then
  miss="${miss:+$miss, }.env read protection"
fi
setup=""
[ -n "$miss" ] && setup="dev-flow: not set up here (missing: $miss) — offer the person the quick setup (/dev-flow:bootstrap-project) in plain words"

# Tidy items (merged into one line below), in order: CLAUDE.md size, STATUS lines, MEMORY, journals.
tidy=""
add_tidy() { tidy="${tidy:+$tidy, }$1"; }
warns=""

# CLAUDE.md size in bytes (not chars)
if [ -f CLAUDE.md ] && has wc; then
  cb=$(wc -c < CLAUDE.md 2>/dev/null | tr -d ' ')
  if [ -n "$cb" ] && [ "$cb" -gt 4096 ] 2>/dev/null; then
    add_tidy "CLAUDE.md $(( (cb + 1023) / 1024 )) KB > 4 KB"
  fi
fi

in_git=0
if has git && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then in_git=1; fi

# docs/STATUS.md: size and freshness warnings
if [ -f docs/STATUS.md ] && has awk; then
  n=$(awk 'END{print NR}' docs/STATUS.md 2>/dev/null)
  if [ -n "$n" ] && [ "$n" -gt 40 ] 2>/dev/null; then
    add_tidy "docs/STATUS.md $n lines > 40"
  fi
  # Section headings (## and deeper) exist, but none is one the excerpt below reads
  hk=$(awk '
    { sub(/\r$/, "") }
    /^##+[ \t]/ { h++; t = $0; sub(/^#+[ \t]+/, "", t); gsub(/[ \t]+$/, "", t); t = tolower(t)
      if (t == "now" || t == "next step" || t == "blockers") k++ }
    END { print (h > 0 && k == 0) ? 1 : 0 }
  ' docs/STATUS.md 2>/dev/null)
  [ "$hk" = 1 ] && add_tidy "docs/STATUS.md headings are not Now / Next step / Blockers"
  # Updated value: first date on an `Updated:` / `**Updated:**` line, or on the
  # first non-empty line under an `Updated` heading
  upd=$(awk '
    function d(s) { if (match(s, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) return substr(s, RSTART, RLENGTH); return "" }
    { sub(/\r$/, "") }
    /^(\*\*)?Updated:/ { v = d($0); if (v != "") { print v; exit } }
    /^#+[ \t]+Updated[ \t]*$/ { want = 1; next }
    NF { if (want) { v = d($0); if (v != "") { print v; exit } } want = 0 }
  ' docs/STATUS.md 2>/dev/null)
  if [ -n "$upd" ] && [ "$in_git" -eq 1 ]; then
    cd_=$(git log -1 --format=%cs -- docs/STATUS.md 2>/dev/null)
    if printf '%s' "$cd_" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' && [[ "$upd" < "$cd_" ]]; then
      warns="$warns$NL""dev-flow: docs/STATUS.md Updated: $upd is older than its last commit $cd_"
    fi
  fi
fi

# MEMORY.md of this project: auto-memory dir is keyed by the physical path of the
# MAIN checkout root (worktrees write to the main checkout's dir), "/" and "." -> "-".
root=""
if [ "$in_git" -eq 1 ]; then
  gc=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  if [ -z "$gc" ]; then
    gc=$(git rev-parse --git-common-dir 2>/dev/null)
    case "$gc" in /*) ;; *) [ -n "$gc" ] && gc=$(cd "$gc" 2>/dev/null && pwd -P) ;; esac
  fi
  case "$gc" in */.git) root=${gc%/.git} ;; esac
fi
[ -z "$root" ] && root=$(pwd -P 2>/dev/null)
if [ -n "$root" ] && [ -n "${HOME:-}" ]; then
  root=$(cd "$root" 2>/dev/null && pwd -P)
  mem="$HOME/.claude/projects/${root//[\/.]/-}/memory/MEMORY.md"
  if [ -f "$mem" ] && has awk && has wc; then
    ml=$(awk 'END{print NR}' "$mem" 2>/dev/null)
    mb=$(wc -c < "$mem" 2>/dev/null | tr -d ' ')
    if [ -n "$ml" ] && [ -n "$mb" ] && { [ "$ml" -gt 20 ] || [ "$mb" -gt 2048 ]; } 2>/dev/null; then
      add_tidy "MEMORY.md $ml lines / $(( (mb + 1023) / 1024 )) KB"
    fi
  fi
fi

# Journals: a progress.md whose last non-empty line says the plan is closed/complete.
# Narrow on purpose: mid-plan lines like "Task 3: checkpoint ... COMPLETE" must not match.
# .superpowers/archive/ is never scanned.
jn=0
if has awk; then
  for pf in .superpowers/sdd/*/progress.md; do
    [ -f "$pf" ] || continue
    fin=$(awk '
      { sub(/\r$/, "") }
      NF { l = $0 }
      END { l = tolower(l); if (l ~ /^(#+ *)?plan([^a-z0-9_].*)?[^a-z0-9_](closed|complete)/) print "y" }
    ' "$pf" 2>/dev/null)
    if [ "$fin" = y ]; then
      jn=$((jn + 1))
    fi
  done
fi
if [ "$jn" -eq 1 ]; then add_tidy "1 finished plan journal in .superpowers/sdd"
elif [ "$jn" -gt 1 ]; then add_tidy "$jn finished plan journals in .superpowers/sdd"; fi

# Template copies left in the project root. A lone root STATUS.md may be a real older
# layout (cleanup offers to move it), so it counts only next to docs/STATUS.md or when
# it equals the plugin template. Plugin root = this script's own ../ (not CLAUDE_PLUGIN_ROOT).
tcl=""
tpl_note() { tcl="$tcl$NL""dev-flow: $1 in the project root looks like a leftover template copy — ask the person before deleting"; }
[ -f CLAUDE.project.md ] && tpl_note CLAUDE.project.md
if [ -f STATUS.md ]; then
  if [ -f docs/STATUS.md ] || { [ -n "$pr" ] && cmp -s STATUS.md "$pr/skills/bootstrap-project/templates/STATUS.md" 2>/dev/null; }; then
    tpl_note STATUS.md
  fi
fi

# superpowers drift: installed version vs the one dev-flow was tested with
ip="${HOME:-}/.claude/plugins/installed_plugins.json"
if [ -f "$ip" ]; then
  spv=$(jq -r '.plugins["superpowers@claude-plugins-official"][0].version // empty' "$ip" 2>/dev/null)
  if [ -n "$spv" ] && [ "$spv" != "$TESTED_SP" ]; then
    warns="$warns$NL""dev-flow: superpowers $spv installed, dev-flow tested with $TESTED_SP — check execute-plan routing"
  fi
fi

[ -n "$tidy" ] && tidy="dev-flow: project can be tidied ($tidy) — offer /dev-flow:cleanup-project when the person has time; never start it unasked"
[ -n "$setup" ] && ctx="$ctx$NL$setup"
[ -n "$tidy" ] && ctx="$ctx$NL$tidy"
[ -n "$tcl" ] && ctx="$ctx$tcl"
[ -n "$warns" ] && ctx="$ctx$NL$warns"

# STATUS sections by heading, fixed order, each capped by characters.
# Section = lines up to the next heading of any level. No such headings -> no block.
if [ -f docs/STATUS.md ] && has awk; then
  st=""
  for sec in 'now|Now' 'next step|Next step' 'blockers|Blockers'; do
    body=$(awk -v want="${sec%%|*}" '
      { sub(/\r$/, "") }
      match($0, /^#+/) && RLENGTH <= 6 && substr($0, RLENGTH + 1, 1) ~ /^[ \t]$/ {
        t = substr($0, RLENGTH + 1); gsub(/^[ \t]+|[ \t]+$/, "", t)
        inh = (tolower(t) == want); next
      }
      /^#+[ \t]*$/ { inh = 0; next }
      inh && (started || $0 !~ /^[ \t]*$/) { started = 1; print }
    ' docs/STATUS.md 2>/dev/null | cut_chars 400)
    [ -n "$body" ] && st="$st$NL${sec##*|}:$NL$body"
  done
  [ -n "$st" ] && ctx="$ctx$NL${NL}docs/STATUS.md:$st"
fi

# git: branch, short status, worktrees (only when there is more than one)
if [ "$in_git" -eq 1 ]; then
  br=$(git branch --show-current 2>/dev/null)
  [ -z "$br" ] && br="(detached HEAD)"
  gs=$(git status --short 2>/dev/null | head -n 15 | clip_lines 80)
  ctx="$ctx$NL${NL}git branch: $br"
  if [ -n "$gs" ]; then
    ctx="$ctx${NL}git status --short (first 15; a dirty tree may belong to another session):$NL$gs"
  else
    ctx="$ctx${NL}git status: clean"
  fi
  wt=$(git worktree list 2>/dev/null)
  wn=$(printf '%s\n' "$wt" | grep -c .)
  if [ "$wn" -gt 1 ] 2>/dev/null; then
    ctx="$ctx${NL}git worktree list:$NL$(printf '%s\n' "$wt" | head -n 8 | clip_lines 120)"
  fi

  # Open PRs: only with gh on PATH, 3 s limit for gh AND its children (own process
  # group, killed as a group), silent on error, timeout or empty output.
  if has gh && has perl; then
    prs=$(perl -e '
      my $p = fork();
      exit 1 unless defined $p;
      if (!$p) { setpgrp(0, 0); exec @ARGV; exit 127 }
      $SIG{ALRM} = sub { kill "KILL", -$p; exit 124 };
      alarm 3;
      waitpid($p, 0);
      exit($? ? 1 : 0);
    ' gh pr list --limit 5 --json number,title,headRefName \
      --template '{{range .}}#{{.number}} {{.title}} ({{.headRefName}}){{"\n"}}{{end}}' </dev/null 2>/dev/null) || prs=""
    prs=$(printf '%s\n' "$prs" | grep . | head -n 5 | clip_lines 100)
    [ -n "$prs" ] && ctx="$ctx${NL}${NL}open PRs:$NL$prs"
  fi
fi

ctx=$(printf '%s' "$ctx" | cut_chars "$MAX")
emit "$ctx"
exit 0
