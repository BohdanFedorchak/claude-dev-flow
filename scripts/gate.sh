#!/bin/bash
# dev-flow PreToolUse gate (Bash, Agent, Skill, Write, Edit, mcp__*). bash 3.2, needs jq.
# Reads the hook input JSON on stdin. Prints a hookSpecificOutput decision
# (allow | ask | deny) or nothing (normal permission flow). Always exits 0.
# Main-session Bash gets no decision: outward actions are native `permissions`
# rules in the project settings (Ruling R13). The hook keeps what they cannot do:
# subagent git read-only, dev-flow agent role -> model, MCP non-read tool -> ask.
# No here-docs or temp files: bash 3.2 writes here-docs to a temp file, and in a
# sandbox that fails silently (the gate would see no command and fail open).

if ! command -v jq >/dev/null 2>&1; then
  echo "dev-flow gate: jq not found - gate disabled, normal permission prompts only. Install jq." >&2
  exit 0
fi

# F14: ONE jq call parses every input field the gate uses; @sh quotes each value
# for eval. Bad JSON -> jq prints nothing -> all fields empty (reset first, so
# nothing comes from the environment) -> no decision.
# A non-string value is kept as its JSON text (never silently empty). A top level
# or tool_input that is not an object counts as {} (one bad field never kills
# the parse: tool_name still decides).
TOOL='' AGENT_ID='' CWD='' CMD='' MODEL='' STYPE='' TOOL_INPUT='{}'
SKILL='' FPATH='' CONTENT='' NEW_STRING=''
eval "$(jq -r 'def s: if . == null then "" elif type == "string" then . else tojson end;
  def o: if type == "object" then . else {} end;
  o as $in | ($in.tool_input | o) as $ti
  | @sh "TOOL=\($in.tool_name | s) AGENT_ID=\($in.agent_id | s) CWD=\($in.cwd | s)
  CMD=\($ti.command | s) MODEL=\($ti.model | s)
  STYPE=\($ti.subagent_type | s) TOOL_INPUT=\($ti | tojson)
  SKILL=\($ti.skill | s) FPATH=\($ti.file_path | s)
  CONTENT=\($ti.content | s) NEW_STRING=\($ti.new_string | s)"' 2>/dev/null)"

nl=$'\n'

decide() {
  jq -n --arg d "$1" --arg r "$2" '{hookSpecificOutput: {
    hookEventName: "PreToolUse", permissionDecision: $d, permissionDecisionReason: $r}}'
  exit 0
}

# project_root: sets PROOT like session-start does: input cwd -> its git
# toplevel, else cwd; no usable cwd -> CLAUDE_PROJECT_DIR; neither -> empty.
project_root() {
  PROOT=$CWD
  local top=""
  if [ -n "$PROOT" ] && [ -d "$PROOT" ]; then
    command -v git >/dev/null 2>&1 && top=$(git -C "$PROOT" rev-parse --show-toplevel 2>/dev/null)
    [ -n "$top" ] && PROOT=$top
  else
    PROOT=${CLAUDE_PROJECT_DIR:-}
  fi
}

SUB_DENY="subagents are git read-only — leave changes in the working tree; the main session checkpoints them"

# git_ok <words after "git">: true only for the read-only allow-list.
git_ok() {
  while [ $# -gt 0 ]; do                       # global options: allow-list (R17)
    case $1 in
      -C|-c|--git-dir|--work-tree|--namespace) shift; [ $# -gt 0 ] && shift ;;
      --git-dir=*|--work-tree=*|--namespace=*|--no-pager|-P|--paginate|-p) shift ;;
      -*) return 1 ;;                          # unknown option may eat a word
      *) break ;;
    esac
  done
  [ $# -gt 0 ] || return 1                     # `git`, `git --version`: no subcommand
  sub=$1; shift
  case $sub in
    status|diff|log|show|ls-files|blame|grep|rev-parse|cat-file|describe|shortlog|merge-base|show-ref) ;;
    branch) for a; do case $a in -a|-r|-v|-vv|--list|-l|--show-current) ;; *) return 1 ;; esac; done ;;
    stash) case ${1:-} in list|show) ;; *) return 1 ;; esac ;;
    tag)
      [ $# -eq 0 ] && return 0
      list=""
      for a; do case $a in -l|--list) list=1 ;; -*) return 1 ;; esac; done
      [ -n "$list" ] ;;
    worktree) [ "${1:-}" = list ] ;;
    remote) [ $# -eq 0 ] || [ "$*" = -v ] ;;
    config) for a; do case $a in --get|--get-all|--list|-l) return 0 ;; esac; done; return 1 ;;
    *) return 1 ;;
  esac
}

# check_sub_bash <command text>: fail-closed scan of the WHOLE text (no quote,
# here-doc or segment parsing). Every word `git` must be followed by a read-only
# subcommand, else deny. False positives (`echo "git push"`) are accepted.
check_sub_bash() {
  set -f
  t=$1
  t=${t//>&/>}; t=${t//<&/<}; t=${t//&>/>}; t=${t//>|/>}   # redirects are not separators
  re='(^|[^A-Za-z0-9_-])git([[:space:]"'\'']|$)'
  while [[ $t =~ $re ]]; do
    t=${t#*"${BASH_REMATCH[0]}"}
    cmd=${t%%[;&|)$nl]*}                       # this git call ends at a separator
    cmd=${cmd//[\"\'\`]/}
    words=() skip=""
    for w in $cmd; do
      if [ -n "$skip" ]; then skip=""; continue; fi
      case $w in
        '<('*|'>('*) ;;                        # process substitution: an argument
        [0-9]'>'*|[0-9]'<'*|'>'*|'<'*)         # redirect: drop it (and its target word)
          w=${w#[0-9]}; w=${w#[<>]}; w=${w#[<>]}
          [ -n "$w" ] || skip=1
          continue ;;
      esac
      words[${#words[@]}]=$w
    done
    git_ok ${words[@]+"${words[@]}"} || decide deny "$SUB_DENY"
  done
  set +f
}

# Agent: model by dev-flow role (spec §5.2). Only `dev-flow:<role>` is a role
# (Ruling R4: a bare `implementer` is a different, project agent). Every other
# subagent_type (general-purpose, Explore, fork, other plugins, none) -> no decision.
# Model absent -> allow + updatedInput = the whole tool_input with the role
# default (Ruling R1: updatedInput replaces the input object). Model not in the
# allowed list -> deny. Values are compared exactly as given.
check_agent() {
  case $STYPE in
    dev-flow:implementer|dev-flow:task-reviewer) role=${STYPE#dev-flow:}; def=sonnet; allowed="sonnet${nl}opus" ;;
    dev-flow:risk-reviewer) role=risk-reviewer; def=opus; allowed=opus ;;
    *) return 0 ;;
  esac
  # no project root -> built-in values only.
  project_root; dir=$PROOT
  conf=$dir/.claude/dev-flow.json
  # A role's config is used only when valid AS A WHOLE: `allowed` an array of
  # non-empty one-line strings that holds `default` (so neither can be empty). Anything else (no file, bad JSON, role missing, `allowed: []`,
  # default outside allowed) -> that role's built-in values: a broken config
  # never blocks every dispatch and never auto-sets a model it does not allow.
  if [ -n "$dir" ] && [ -f "$conf" ]; then
    eval "$(jq -r --arg r "$role" '.models[$r] as $c
      | select(($c | type) == "object" and ($c.allowed | type) == "array"
        and all($c.allowed[]; type == "string" and . != "" and (test("\n") | not))
        and any($c.allowed[]; . == $c.default))
      | @sh "def=\($c.default) allowed=\($c.allowed | join("\n"))"' "$conf" 2>/dev/null)"
  fi
  if [ -z "$MODEL" ]; then
    # tool_input goes in on stdin (printf is a builtin): a big prompt as an
    # argument would hit ARG_MAX and print nothing.
    printf '%s' "$TOOL_INPUT" | jq --arg m "$def" --arg r "$role" '{hookSpecificOutput: {
      hookEventName: "PreToolUse", permissionDecision: "allow",
      permissionDecisionReason: ("dev-flow: \($r) called without a model; set to its default \($m)"),
      updatedInput: (. + {model: $m})}}' 2>/dev/null
    exit 0
  fi
  # A model with a newline would match across two list entries -> never allowed.
  case "$MODEL" in *"$nl"*) ok="" ;; *) ok=1 ;; esac
  case "$nl$allowed$nl" in
    *"$nl$MODEL$nl"*) [ -n "$ok" ] && return 0 ;;
  esac
  decide deny "dev-flow: $role allows model ${allowed//$nl/, } (got $MODEL); set it in .claude/dev-flow.json"
}

# phys <path>: the path with its directory resolved by `pwd -P` (symlinks such as
# /var -> /private/var, so a git toplevel and a cwd-based path compare equal).
# Directory missing -> the path unchanged.
phys() {
  local d b r
  d=${1%/*} b=${1##*/}
  [ -n "$d" ] || d=/
  r=$(cd "$d" 2>/dev/null && pwd -P) || { printf '%s' "$1"; return; }
  printf '%s/%s' "${r%/}" "$b"
}

# check_file: Write/Edit (spec §5.3). Order: memory deny, journal deny, plan ask;
# first decision wins. Any missing field or unreadable file -> no decision.
check_file() {
  [ -n "$FPATH" ] || return 0
  # Memory (Ruling R3): a project fact written to auto-memory. Text = Write content
  # or Edit new_string; denies only on a whole line `type: project` (optional
  # blanks around, trailing CR tolerated), never on prose that mentions it.
  if [ -n "${HOME:-}" ]; then
    case $FPATH in
      "${HOME%/}"/.claude/projects/*/memory/*)
        text=$CONTENT
        [ "$TOOL" = Edit ] && text=$NEW_STRING
        sp="[ "$'\t\r\v\f'"]"
        re="$nl$sp*type:$sp*project$sp*$nl"
        [[ "$nl$text$nl" =~ $re ]] && decide deny "dev-flow: project facts go to the repo — state → docs/STATUS.md or the journal, decisions → docs/decisions.md, team rules → CLAUDE.md. Test: would a second developer need it?"
        ;;
    esac
  fi
  # Absolute path: a relative file_path joins the input cwd (else the project root).
  f=$FPATH
  case $f in
    /*) ;;
    *) base=$CWD; [ -n "$base" ] || { project_root; base=$PROOT; }
       [ -n "$base" ] || return 0
       f=${base%/}/$f ;;
  esac
  # Journal: overwriting an existing progress.md of an active journal (Write only).
  if [ "$TOOL" = Write ]; then
    case $f in
      */.superpowers/sdd/*/progress.md)
        j=${f%/progress.md}; j=${j##*/.superpowers/sdd/}
        case $j in */*) ;; *) [ -f "$f" ] && decide deny "dev-flow: the journal is append-only — append with Edit or >>" ;; esac ;;
    esac
  fi
  # Plan: file_path is the plan of an active journal (<root>/.superpowers/sdd/*/plan-path).
  # Cheap pre-check, no git: some ancestor of cwd (or CLAUDE_PROJECT_DIR) has .superpowers/sdd.
  d=${CWD:-${CLAUDE_PROJECT_DIR:-}} found=""
  while [ -n "$d" ]; do
    [ -d "$d/.superpowers/sdd" ] && { found=1; break; }
    case $d in /) break ;; */*) ;; *) break ;; esac   # relative cwd: no loop
    d=${d%/*}; [ -n "$d" ] || d=/
  done
  [ -n "$found" ] || return 0
  project_root
  [ -n "$PROOT" ] && [ -d "$PROOT/.superpowers/sdd" ] || return 0
  fp=""
  for pp in "$PROOT"/.superpowers/sdd/*/plan-path; do
    [ -f "$pp" ] && [ -r "$pp" ] || continue
    IFS= read -r plan < "$pp" || [ -n "$plan" ] || continue
    plan=${plan%$'\r'}
    plan=${plan#"${plan%%[![:space:]]*}"}; plan=${plan%"${plan##*[![:space:]]}"}
    [ -n "$plan" ] || continue
    case $plan in /*) target=$plan ;; *) target=${PROOT%/}/$plan ;; esac
    [ -n "$fp" ] || fp=$(phys "$f")
    if [ "$f" = "$target" ] || [ "$fp" = "$(phys "$target")" ]; then
      jd=${pp%/plan-path}; jd=.superpowers/sdd/${jd##*/}
      decide ask "dev-flow: $plan is a plan in execution (journal $jd); deviations go to the journal — confirm only for a Ruling"
    fi
  done
}

case $TOOL in
  Bash) [ -n "$AGENT_ID" ] && check_sub_bash "$CMD" ;;
  Agent) check_agent ;;
  Skill)
    # Ruling R2: skill name in tool_input.skill. Plans run through execute-plan.
    case $SKILL in
      superpowers:subagent-driven-development|superpowers:executing-plans)
        decide deny "dev-flow: plans run through dev-flow:execute-plan, not $SKILL" ;;
    esac ;;
  Write|Edit) check_file ;;
  mcp__*)
    # Ruling R32: read-verb ALLOW-list, fail-closed. The verb is the tool part's
    # leading letters up to the first character that is not a lowercase letter
    # (the first letter's case is ignored): get_file -> get, getIssue -> get,
    # query-docs -> query, ListFiles -> list, getaway_now -> getaway.
    # Verb in the list -> no decision; anything else -> ask.
    # `resolve` is not a read verb (resolve_comment writes); only context7's
    # `resolve-library-id` is allowed, by name.
    # A server name may contain `__` (permissions docs: `reports__v2`), so the
    # tool part is ambiguous: every `__` segment of the part after the first
    # `mcp__<x>__` must be a read tool (R35). mcp__db__get__delete_rows asks,
    # mcp__a__get__delete__list_x asks, mcp__reports__v2__list_items asks too.
    rest=${TOOL#mcp__}
    p=$rest
    case $rest in *__*) p=${rest#*__} ;; esac
    parts=()
    while [[ $p == *__* ]]; do parts[${#parts[@]}]=${p%%__*}; p=${p#*__}; done
    parts[${#parts[@]}]=$p
    for part in "${parts[@]}"; do
      case $part in resolve-library-id|resolve_library_id) continue ;; esac
      verb=""
      [[ $part =~ ^[[:alpha:]][[:lower:]]* ]] && verb=$(printf '%s' "${BASH_REMATCH[0]}" | tr '[:upper:]' '[:lower:]')
      case $verb in
        get|list|read|search|find|fetch|describe|query|whoami) ;;
        *) decide ask "dev-flow gate: possible outward action (MCP $TOOL is not a get/list/read/search/find/fetch/describe/query/whoami tool) - confirm before it runs" ;;
      esac
    done ;;
esac
exit 0
