#!/bin/bash
# dev-flow PreToolUse gate (Bash, Agent, mcp__*). bash 3.2 compatible, needs jq.
# Reads the hook input JSON on stdin. Prints a hookSpecificOutput decision
# (ask | deny) or nothing (normal permission flow). Always exits 0.
# Main-session Bash gets no decision: outward actions are native `permissions`
# rules in the project settings (Ruling R13). The hook keeps what they cannot do:
# subagent git read-only, Agent Risk label -> model, MCP non-read tool -> ask.
# No here-docs or temp files: bash 3.2 writes here-docs to a temp file, and in a
# sandbox that fails silently (the gate would see no command and fail open).

if ! command -v jq >/dev/null 2>&1; then
  echo "dev-flow gate: jq not found - gate disabled, normal permission prompts only. Install jq." >&2
  exit 0
fi

INPUT=$(cat)
field() { printf '%s' "$INPUT" | jq -r "$1 // \"\"" 2>/dev/null; }

TOOL=$(field '.tool_name')
AGENT_ID=$(field '.agent_id')
nl=$'\n'

decide() {
  jq -n --arg d "$1" --arg r "$2" '{hookSpecificOutput: {
    hookEventName: "PreToolUse", permissionDecision: $d, permissionDecisionReason: $r}}'
  exit 0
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

check_agent() {
  prompt=$(field '.tool_input.prompt')
  model=$(field '.tool_input.model')
  stype=$(field '.tool_input.subagent_type')
  # Ruling R7: the label is the first non-empty line: `Risk: <level>` [ — reason]
  first=$(printf '%s\n' "$prompt" | grep -m 1 -v '^[[:space:]]*$')
  label=$(printf '%s\n' "$first" | sed -n 's/^[[:space:]]*Risk:[[:space:]]*\([a-z]*\)\([[:space:]].*\)\{0,1\}$/\1/p')
  case $label in
    small|ordinary|risky|none) ;;
    *) decide deny 'brief must start with a `Risk:` line; add `Risk: small|ordinary|risky|none` as the first line and set the model accordingly' ;;
  esac
  [ "$label" = small ] && decide deny 'small tasks are done by the main session (dev-flow: small-task threshold); use `Risk: none` for service calls'
  [ "$stype" = fork ] && exit 0                # fork ignores model
  case $label in
    ordinary) [ "$model" = sonnet ] || decide deny "Risk: ordinary requires model: sonnet (got ${model:-none}). Raising needs \`Risk: risky\` + a Ruling in the journal" ;;
    risky) [ "$model" = opus ] || decide deny "Risk: risky requires model: opus (got ${model:-none})" ;;
    none) [ -n "$model" ] || decide deny "set the model explicitly" ;;
  esac
}

case $TOOL in
  Bash) [ -n "$AGENT_ID" ] && check_sub_bash "$(field '.tool_input.command')" ;;
  Agent) check_agent ;;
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
