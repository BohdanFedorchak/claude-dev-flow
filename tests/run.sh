#!/bin/bash
# Table-driven tests for the dev-flow hooks. Plain bash 3.2, needs jq.
# Usage: tests/run.sh            (VERBOSE=1 tests/run.sh also prints passing cases)
# Each case feeds a PreToolUse hook input (fixture + override) to scripts/gate.sh
# and checks: exit code 0, decision (none = no output | ask | deny), reason substring.
# No here-docs: bash 3.2 writes them to a temp file, which fails in a sandbox.

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GATE="$ROOT/scripts/gate.sh"
FIX="$ROOT/tests/fixtures"
PASS=0
FAIL=0
nl='
'

fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL  %s\n      %s\n' "$1" "$2"
}

pass() {
  PASS=$((PASS + 1))
  [ -n "${VERBOSE:-}" ] && printf 'PASS  %s\n' "$1"
}

# run_case <name> <input-json> <expected: none|allow|ask|deny> [reason substring]
run_case() {
  name=$1 input=$2 want=$3 sub=${4:-}
  # perl alarm: a hanging gate fails the case (exit 142) instead of blocking the suite
  # CLAUDE_PROJECT_DIR comes only from AG_PDIR (never from the shell running the suite)
  if [ -n "${AG_PDIR:-}" ]; then
    out=$(printf '%s' "$input" | CLAUDE_PROJECT_DIR="$AG_PDIR" perl -e 'alarm 5; exec @ARGV' "$GATE" 2>/dev/null)
  else
    out=$(printf '%s' "$input" | env -u CLAUDE_PROJECT_DIR perl -e 'alarm 5; exec @ARGV' "$GATE" 2>/dev/null)
  fi
  code=$?
  if [ "$code" -ne 0 ]; then
    fail "$name" "exit code $code (want 0); stdout: $out"
    return
  fi
  if [ -z "$out" ]; then
    got=none reason=""
  else
    event=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.hookEventName // empty' 2>/dev/null)
    got=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecision // "invalid"' 2>/dev/null)
    reason=$(printf '%s' "$out" | jq -r '.hookSpecificOutput.permissionDecisionReason // ""' 2>/dev/null)
    [ -n "$got" ] || got=invalid
    if [ "$event" != "PreToolUse" ]; then
      fail "$name" "hookEventName '$event' (want PreToolUse); stdout: $out"
      return
    fi
  fi
  if [ "$got" != "$want" ]; then
    fail "$name" "decision '$got' (want '$want'); reason: $reason"
    return
  fi
  case "$reason" in
    *"$sub"*) pass "$name" ;;
    *) fail "$name" "reason '$reason' lacks '$sub'" ;;
  esac
}

# bash_case <main|sub> <command> <expected> [substring]
bash_case() {
  fixture=$FIX/bash.json
  [ "$1" = sub ] && fixture=$FIX/bash-subagent.json
  input=$(jq -c --arg c "$2" '.tool_input.command = $c' "$fixture")
  run_case "Bash[$1] $(printf '%s' "$2" | tr '\n' '/')" "$input" "$3" "${4:-}"
}

# bash_cases <main|sub> <expected> <substring> <one command per line>
bash_cases() {
  IFS=$nl; set -f
  # shellcheck disable=SC2206 # split on newlines is the point
  cmds=($4)
  unset IFS; set +f
  for c in "${cmds[@]}"; do bash_case "$1" "$c" "$2" "$3"; done
}

# agent_input <prompt> <model ("" = field absent)> <subagent_type ("" = field absent)>
# cwd = $AG_CWD ("-" = field absent)
agent_input() {
  jq -c --arg p "$1" --arg m "$2" --arg t "$3" --arg c "${AG_CWD:--}" '
    .tool_input.prompt = $p
    | if $t == "" then del(.tool_input.subagent_type) else .tool_input.subagent_type = $t end
    | if $m == "" then del(.tool_input.model) else .tool_input.model = $m end
    | if $c == "-" then del(.cwd) else .cwd = $c end' "$FIX/agent.json"
}

# agent_case <prompt> <model ("" = field absent)> <subagent_type ("" = absent)> <expected> [substring]
agent_case() {
  input=$(agent_input "$1" "$2" "$3")
  run_case "Agent[${3:-no type}/${2:-no model}] $(printf '%s' "$1" | tr '\n' '/')" "$input" "$4" "${5:-}"
}

# agent_allow <prompt> <subagent_type> <model>: no model in the call -> allow + updatedInput that is
# the WHOLE original tool_input plus model (Ruling R1: updatedInput replaces the input object)
agent_allow() {
  input=$(agent_input "$1" '' "$2")
  n="Agent[$2/no model -> $3] $(printf '%s' "$1" | tr '\n' '/')"
  f=$FAIL
  run_case "$n" "$input" allow
  [ "$FAIL" -eq "$f" ] || return
  PASS=$((PASS - 1))                       # counted once, after the updatedInput check
  if printf '%s' "$out" | jq -e --argjson in "$input" --arg m "$3" \
      '.hookSpecificOutput.updatedInput == ($in.tool_input + {model: $m})' >/dev/null 2>&1; then
    pass "$n"
  else
    fail "$n" "updatedInput is not the full tool_input with model $3; stdout: $out"
  fi
}

# mcp_case <full tool name> <expected> [substring]
mcp_case() {
  input=$(jq -c --arg n "$1" '.tool_name = $n' "$FIX/mcp.json")
  run_case "MCP $1" "$input" "$2" "${3:-}"
}

ASK="outward action"
DENY_SUB="subagents are git read-only — leave changes in the working tree; the main session checkpoints them"

# ---------- Bash, main session: never a decision (native permissions decide, Ruling R13) ----------
bash_cases main none '' 'git push
git add -A
cd x && git commit -m y
wrangler deploy
ssh host'

# ---------- Bash inside a subagent: read-only git (allow-list) and non-git -> no decision ----------
bash_cases sub none '' 'git status
git diff --stat HEAD
git log --oneline -5
git show HEAD
git ls-files
git blame src/a.ts
git grep -n push
git rev-parse HEAD
git cat-file -p HEAD
git describe --tags
git shortlog -sn
git merge-base main HEAD
git show-ref
git branch
git branch --show-current
git branch -a -r -v -vv
git branch --list
git stash list
git stash show -p
git tag
git tag -l
git tag --list "v1.*"
git worktree list
git remote
git remote -v
git config --get user.name
git config --get-all remote.origin.url
git config --list
git config -l
git --no-pager log
git -p log
git -C dir status
git -c color.ui=false log
git --git-dir .git log
git --work-tree=. status
git --namespace=x log
git -P --paginate log
git status; ls
echo "$(git rev-parse HEAD)"
git status && git diff
git log > out.txt
git branch -a 2>/dev/null
git branch 2>&1 | head
bash -c "git status"
/usr/bin/git status
gitk
legit commit
my-git push
pnpm test
ssh host'
bash_case sub "cat <<EOF > f${nl}git status${nl}EOF" none
bash_case sub "git status${nl}ls -la" none
bash_case sub "git branch${nl}ls -la" none      # kills "newline is not a separator"
bash_case sub "git branch 2> /dev/null" none

# ---------- Bash inside a subagent: everything else with the word git -> deny (fail-closed) ----------
bash_cases sub deny "$DENY_SUB" 'git commit -m x
git push
git add f
git checkout f
git stash
git stash pop
git branch new
git branch -D x
git branch -a -D x
git branch --list x
git tag v1
git tag -l -d v1
git tag --sort=x v1
git config user.name x
git worktree add ../w
git remote add o https://example.com/r
git remote set-url o https://example.com/r
git fetch
git -C dir commit
git -c alias.x=commit x
git -c alias.st=!git push status
git --attr-source status push --force
git --shallow-file status branch -D x
git --attr-source log tag -d v1
git --exec-path=/x status
cd x && git status && git commit -m y
bash -c "git push"
sh -c '\''git commit -m x'\''
env FOO=1 git reset --hard
xargs git rm
git
"git" push
\git push
git branch $(echo -D) x
git branch `echo -D` x
git branch 2>&1 -D x
git branch &>/dev/null -D x
git branch >| f -D x
echo "git push"
git --version
git status # then git push'
bash_case sub "bash <<EOF${nl}git commit${nl}EOF" deny "$DENY_SUB"
bash_case sub "git branch -a \\${nl}-D x" deny "$DENY_SUB"
bash_case sub "ls${nl}git push" deny "$DENY_SUB"

# ---------- Bash inside a subagent: grep/rg patterns stay fail-closed (F11 not relaxed, Ruling R11) ----------
# Plan Task 3 tried a quoted-pattern exception; 3 review rounds found 5 bypass classes that
# really ran git. Kept: the plan cases as accepted false positives, the bypasses as regression.
bash_cases sub deny "$DENY_SUB" 'grep -rn "git push" docs/
rg '\''git commit'\'' skills/
grep -c "git add -A" README.md
grep "git push" docs/ && git push
rg x; git commit -m y
grep foo $(git rev-parse --show-toplevel) | git apply
grep "$(git push)" x
grep "`git commit -m y`" x
grep '\''git push'\'' x; git push
grep -e '\''git push'\'' x | git apply
rg --pre '\''git push'\'' x
grep -h '\''^git push'\'' notes.txt | sh
grep --filter='\''txt:git push'\'' hello f.txt'
bash_case sub "rg --pr''e='git' x push" deny "$DENY_SUB"
bash_case sub "rg --pr\\e='git' x push" deny "$DENY_SUB"
bash_case sub 'E=e; rg --pr"$E"='\''git'\'' x push' deny "$DENY_SUB"
bash_case sub "grep hi x #'${nl}git push${nl}#'" deny "$DENY_SUB"

# ---------- Agent: dev-flow role -> model by .claude/dev-flow.json (spec §5.2, Rulings R1, R4) ----------
# Only `dev-flow:<role>` is a dev-flow role (R4: a bare `implementer` is another, project agent).
# Each case runs with its own cwd (AG_CWD, default: an empty dir) so the machine's state never leaks in.
AGTMP=$(mktemp -d "${TMPDIR:-/tmp}/devflow-ag.XXXXXX")
trap 'rm -rf "$AGTMP"' EXIT
mkdir -p "$AGTMP/empty"
AG_CWD="$AGTMP/empty"
AG_PDIR=""
cfgdir() { mkdir -p "$AGTMP/$1/.claude"; printf '%s' "$2" > "$AGTMP/$1/.claude/dev-flow.json"; }
allows() { printf 'dev-flow: %s allows model %s (got %s); set it in .claude/dev-flow.json' "$1" "$2" "$3"; }

# Review Focus 1: anything that is not `dev-flow:<role>` gets no decision, whatever the prompt or model
agent_case 'Implement task 3.' sonnet general-purpose none
agent_case 'Implement task 3.' haiku general-purpose none
agent_case 'Implement task 3.' '' general-purpose none
agent_case 'Risk: risky
Implement task 2.' sonnet general-purpose none
agent_case 'Risk: small
Rename a variable.' '' general-purpose none
agent_case 'Find the docs.' '' Explore none
agent_case 'Find the docs.' haiku Explore none
agent_case 'Continue the task.' '' fork none
agent_case 'Continue the task.' haiku fork none
agent_case 'Implement task 3.' haiku '' none
agent_case 'Implement task 3.' '' '' none
agent_case 'Review the diff.' haiku code-review:code-reviewer none
agent_case 'Implement task 3.' haiku implementer none                    # R4: bare name = project agent
agent_case 'Implement task 3.' '' implementer none
agent_case 'Review.' haiku risk-reviewer none
agent_case 'Implement task 3.' haiku other-plugin:implementer none
agent_case 'Implement task 3.' haiku dev-flow:planner none                # not a dev-flow role
agent_case 'Implement task 3.' haiku Dev-Flow:implementer none            # compared exactly
agent_case 'Implement task 3.' haiku 'dev-flow:implementer$(exit 3)' none   # input values never run as code

# Built-in defaults: implementer sonnet/[sonnet, opus], task-reviewer sonnet/[sonnet, opus], risk-reviewer opus/[opus]
agent_case 'Implement task 3.' sonnet dev-flow:implementer none
agent_case 'Implement task 3.' opus dev-flow:implementer none
agent_case 'Implement task 3.' haiku dev-flow:implementer deny "$(allows implementer 'sonnet, opus' haiku)"
agent_case 'Review task 3.' sonnet dev-flow:task-reviewer none
agent_case 'Review task 3.' opus dev-flow:task-reviewer none
agent_case 'Review task 3.' haiku dev-flow:task-reviewer deny "$(allows task-reviewer 'sonnet, opus' haiku)"
agent_case 'Review task 3.' opus dev-flow:risk-reviewer none
agent_case 'Review task 3.' sonnet dev-flow:risk-reviewer deny "$(allows risk-reviewer opus sonnet)"
agent_case 'Review task 3.' claude-opus-5-5 dev-flow:risk-reviewer deny "$(allows risk-reviewer opus claude-opus-5-5)"
# the Risk label is no longer parsed
agent_case 'Risk: small
Implement task 3.' sonnet dev-flow:implementer none
agent_case 'Risk: risky
Implement task 3.' sonnet dev-flow:implementer none
# no model -> allow + updatedInput = the whole tool_input with the role default (R1)
agent_allow 'Implement task 3.' dev-flow:implementer sonnet
agent_allow 'Review task 3.' dev-flow:task-reviewer sonnet
agent_allow 'Review task 3.' dev-flow:risk-reviewer opus

# Project config: per role, used only when valid as a whole (default a non-empty string, allowed a
# non-empty string array containing the default); else that role's built-in values.
cfgdir opus '{"models":{"implementer":{"default":"opus","allowed":["opus","claude-opus-5-5"]}}}'
AG_CWD="$AGTMP/opus"
agent_case 'Implement task 3.' claude-opus-5-5 dev-flow:implementer none
agent_case 'Implement task 3.' opus dev-flow:implementer none
agent_case 'Implement task 3.' sonnet dev-flow:implementer deny "$(allows implementer 'opus, claude-opus-5-5' sonnet)"
agent_allow 'Implement task 3.' dev-flow:implementer opus
agent_case 'Review task 3.' sonnet dev-flow:task-reviewer none                # role missing -> built-in
agent_case 'Review task 3.' haiku dev-flow:task-reviewer deny "$(allows task-reviewer 'sonnet, opus' haiku)"
agent_case 'Review task 3.' sonnet dev-flow:risk-reviewer deny "$(allows risk-reviewer opus sonnet)"
# Review Focus 3: a broken config never blocks every dispatch
for c in 'invalid' '{"models":' '[]' '{"models":[]}' '{"models":{"implementer":"opus"}}' \
         '{"models":{"implementer":{"default":"opus","allowed":[]}}}' \
         '{"models":{"implementer":{"default":"opus"}}}' \
         '{"models":{"implementer":{"allowed":["opus"]}}}' \
         '{"models":{"implementer":{"default":"","allowed":["opus"]}}}' \
         '{"models":{"implementer":{"default":"opus","allowed":"opus"}}}' \
         '{"models":{"implementer":{"default":"haiku","allowed":["opus"]}}}' \
         '{"models":{"implementer":{"default":"opus","allowed":["opus","x\nhaiku"]}}}' \
         '{"models":{"implementer":{"default":"opus","allowed":[1,2]}}}'; do
  cfgdir bad "$c"
  AG_CWD="$AGTMP/bad"
  agent_case "config $c" sonnet dev-flow:implementer none
  agent_case "config $c" haiku dev-flow:implementer deny "$(allows implementer 'sonnet, opus' haiku)"
  agent_allow "config $c" dev-flow:implementer sonnet
done
mkdir -p "$AGTMP/dirconf/.claude/dev-flow.json"                                 # a directory, not a file
AG_CWD="$AGTMP/dirconf"
agent_case 'config is a directory' sonnet dev-flow:implementer none

# Config location: cwd -> git toplevel, else cwd itself; no cwd -> CLAUDE_PROJECT_DIR
cfgdir repo '{"models":{"implementer":{"default":"opus","allowed":["opus"]}}}'
(cd "$AGTMP/repo" && git init -q . && mkdir -p src/deep) >/dev/null 2>&1
AG_CWD="$AGTMP/repo/src/deep"
agent_case 'cwd in a repo subdir' sonnet dev-flow:implementer deny "$(allows implementer opus sonnet)"
agent_allow 'cwd in a repo subdir' dev-flow:implementer opus
AG_CWD="$AGTMP/opus"                                                              # plain dir, not git
agent_allow 'cwd outside git' dev-flow:implementer opus
AG_CWD="-" AG_PDIR="$AGTMP/repo"                                                  # input has no cwd
agent_case 'no cwd: CLAUDE_PROJECT_DIR' sonnet dev-flow:implementer deny "$(allows implementer opus sonnet)"
AG_CWD="$AGTMP/empty" AG_PDIR="$AGTMP/repo"                                       # cwd wins over CLAUDE_PROJECT_DIR
agent_case 'cwd wins over CLAUDE_PROJECT_DIR' sonnet dev-flow:implementer none
AG_CWD="-" AG_PDIR=""                                                             # neither -> built-in
agent_case 'no cwd, no CLAUDE_PROJECT_DIR' haiku dev-flow:implementer deny "$(allows implementer 'sonnet, opus' haiku)"
AG_CWD="$AGTMP/empty" AG_PDIR=""

# Parse robustness (review fix round 1)
# 1. bad JSON: parsed variables never come from the environment -> no decision
for envset in 'TOOL=Agent STYPE=dev-flow:risk-reviewer MODEL=haiku' 'TOOL=Bash AGENT_ID=a1 CMD=git'; do
  # shellcheck disable=SC2086 # word-split VAR=value pairs into env arguments
  out=$(printf notjson | env -u CLAUDE_PROJECT_DIR $envset perl -e 'alarm 5; exec @ARGV' "$GATE" 2>/dev/null)
  code=$?
  if [ "$code" -eq 0 ] && [ -z "$out" ]; then pass "bad JSON + env $envset: none"
  else fail "bad JSON + env $envset: none" "exit $code, stdout: $out"; fi
done
# 2. one field of an unexpected type does not kill the parse
run_case 'MCP tool_input is a string' '{"tool_name":"mcp__gh__create_pr","tool_input":"x"}' ask "$ASK"
run_case 'MCP tool_input is an array' '{"tool_name":"mcp__gh__create_pr","tool_input":[1]}' ask "$ASK"
# 3. a prompt over ARG_MAX (1.5 MB), no model -> allow + model set, prompt kept whole
head -c 1500000 /dev/zero | tr '\0' a > "$AGTMP/big.txt"
input=$(jq -c --rawfile p "$AGTMP/big.txt" --arg c "$AG_CWD" \
  '.tool_input.prompt = $p | del(.tool_input.model) | .cwd = $c' "$FIX/agent.json")
f=$FAIL
run_case 'Agent huge prompt, no model' "$input" allow
if [ "$FAIL" -eq "$f" ]; then
  PASS=$((PASS - 1))
  if printf '%s' "$out" | jq -e '.hookSpecificOutput.updatedInput | .model == "sonnet" and (.prompt | length) == 1500000' >/dev/null 2>&1
  then pass 'Agent huge prompt, no model'
  else fail 'Agent huge prompt, no model' "updatedInput lacks model sonnet or the full prompt"; fi
fi
# 4. a model with a newline is never "in the list"
agent_case 'Implement task 3.' "sonnet${nl}opus" dev-flow:implementer deny "allows model sonnet, opus"
agent_case 'Review task 3.' "opus${nl}" dev-flow:risk-reviewer deny "allows model opus"
# 5. input values round-trip verbatim and never run as code
agent_allow "it's \$(touch $AGTMP/pwned1) \`touch $AGTMP/pwned2\` \"q\" \\ ${nl}next line" dev-flow:implementer sonnet
if [ -e "$AGTMP/pwned1" ] || [ -e "$AGTMP/pwned2" ]; then fail 'Agent prompt never runs' "a file was created"
else pass 'Agent prompt never runs'; fi

# ---------- MCP tools ----------
for t in mcp__github__create_pull_request mcp__vercel__deploy_project mcp__slack__send_message \
         mcp__github__merge_pull_request mcp__claude-artifacts__publish_version mcp__linear__update_issue \
         mcp__drive__delete_file mcp__claude_ai_Claude_Docs__update mcp__gmail__sendMessage \
         mcp__x__CreateIssue mcp__claude-artifacts__edit_version mcp__claude_ai_Figma__upload_assets \
         mcp__claude-artifacts__db_write mcp__fs__remove_file mcp__forum__post_message \
         mcp__claude_ai_Claude_Data__share_live_queries; do
  mcp_case "$t" ask "$ASK"
done
for t in mcp__github__get_issue mcp__plugin_context7_context7__query-docs mcp__claude-artifacts__list_files \
         mcp__deploy-tools__list_targets mcp__claude_ai_Claude_Docs__read; do
  mcp_case "$t" none
done
# R32: read-verb allow-list - realistic write tools without a "write-looking" word must ask
for t in mcp__neon__run_sql mcp__neon__complete_database_migration mcp__supabase__apply_migration \
         mcp__supabase__execute_sql mcp__github__push_files mcp__github__add_issue_comment \
         mcp__claude-artifacts__reply_comment mcp__claude_ai_Figma__use_figma mcp__claude_ai_Claude_Docs__batch \
         mcp__stripe__refund_payment mcp__claude-artifacts__resolve_comment mcp__x__resolve_thread \
         mcp__x__getaway_now mcp__x__listen_and_post mcp__x; do
  mcp_case "$t" ask "$ASK"
done
for t in mcp__github__get_file_contents mcp__neon__list_projects mcp__plugin_context7_context7__resolve-library-id \
         mcp__x__search_issues mcp__x__describe_table mcp__x__getIssue mcp__x__ListFiles mcp__x__fetch_page \
         mcp__x__find_user mcp__x__read_file mcp__x__whoami mcp__x__query; do
  mcp_case "$t" none
done

# G1: a server name may contain `__` (permissions.md: `reports__v2`). Silent only if BOTH the part
# after the first `mcp__<x>__` and the part after the LAST `__` have a read verb (fail-closed, R32).
mcp_case mcp__db__get__delete_rows ask "$ASK"
mcp_case mcp__db__delete__get_rows ask "$ASK"
mcp_case mcp__reports__v2__list_items ask "$ASK"     # tool part could be `v2__list_items`: harmless ask
mcp_case mcp__reports__get__list_items none
mcp_case mcp__ctx__resolve__resolve-library-id ask "$ASK"
mcp_case mcp__ctx__x__resolve-library-id ask "$ASK"
# R35: with 2+ `__` in the tool part, EVERY `__` segment must be a read tool (a middle write verb asks).
mcp_case mcp__a__get__delete__list_x ask "$ASK"
mcp_case mcp__a__get__list__find_x none

# ---------- Other tools ----------
run_case 'Read tool' "$(cat "$FIX/read.json")" none

# ---------- Skill: SDD / executing-plans route through dev-flow:execute-plan (Ruling R2) ----------
# skill_case <skill name> <expected> [substring]
skill_case() {
  input=$(jq -c --arg s "$1" '.tool_input.skill = $s' "$FIX/skill.json")
  run_case "Skill $1" "$input" "$2" "${3:-}"
}
SKILL_R='dev-flow: plans run through dev-flow:execute-plan, not'
skill_case superpowers:subagent-driven-development deny "$SKILL_R superpowers:subagent-driven-development"
skill_case superpowers:executing-plans deny "$SKILL_R superpowers:executing-plans"
skill_case superpowers:brainstorming none
skill_case dev-flow:execute-plan none
skill_case superpowers:subagent-driven-development-x none
run_case 'Skill: no skill field' "$(jq -c 'del(.tool_input.skill)' "$FIX/skill.json")" none

# ---------- Write/Edit: memory, journal, plan (Ruling R3) ----------
# file_case <Write|Edit|Read> <file_path> <text: Write content / Edit new_string> <cwd ("-" = absent)> <expected> [substring]
file_case() {
  case $1 in
    Write) input=$(jq -c --arg f "$2" --arg t "$3" '.tool_input.file_path = $f | .tool_input.content = $t' "$FIX/write.json") ;;
    Edit) input=$(jq -c --arg f "$2" --arg t "$3" '.tool_input.file_path = $f | .tool_input.new_string = $t' "$FIX/edit.json") ;;
    *) input=$(jq -c --arg f "$2" '.tool_input.file_path = $f' "$FIX/read.json") ;;
  esac
  input=$(printf '%s' "$input" | jq -c --arg c "$4" 'if $c == "-" then del(.cwd) else .cwd = $c end')
  run_case "$1 $2 [$(printf '%s' "$3" | tr '\n' '/' | head -c 60)]" "$input" "$5" "${6:-}"
}
AG_PDIR=""
MEM="$HOME/.claude/projects/-tmp-p/memory"
MEM_R='dev-flow: project facts go to the repo — state → docs/STATUS.md or the journal, decisions → docs/decisions.md, team rules → CLAUDE.md. Test: would a second developer need it?'
cr=$(printf '\r')
file_case Write "$MEM/x.md" "---${nl}name: x${nl}type: project${nl}---${nl}body" "$AGTMP/empty" deny "$MEM_R"
file_case Write "$MEM/x.md" "---${nl}name: x${nl}metadata:${nl}  type: project${nl}---${nl}body" "$AGTMP/empty" deny "$MEM_R"
file_case Write "$MEM/x.md" "---${cr}${nl}type: project  ${cr}${nl}---${cr}${nl}" "$AGTMP/empty" deny "$MEM_R"
file_case Write "$MEM/x.md" "type:project" "-" deny "$MEM_R"
file_case Edit "$MEM/x.md" "type: project" "$AGTMP/empty" deny "$MEM_R"
file_case Edit "$MEM/x.md" "name: x${nl}	type: project${nl}" "$AGTMP/empty" deny "$MEM_R"
# subagents too
input=$(jq -c --arg f "$MEM/x.md" --arg t "type: project" '.tool_input.file_path = $f | .tool_input.content = $t | .agent_id = "sub1"' "$FIX/write.json")
run_case 'Write memory type: project from a subagent' "$input" deny "$MEM_R"
# Review Focus 2: legitimate personal writes -> no decision
for t in user feedback reference; do
  file_case Write "$MEM/x.md" "---${nl}name: x${nl}type: $t${nl}---${nl}body" "$AGTMP/empty" none
done
file_case Edit "$MEM/MEMORY.md" "- [x](x.md) — a project fact index line" "$AGTMP/empty" none
file_case Write "$MEM/x.md" "---${nl}type: user${nl}---${nl}this is not type: project" "$AGTMP/empty" none
file_case Write "$MEM/x.md" "type: projects${nl}type: project x${nl}subtype: project${nl}type:${nl}project" "$AGTMP/empty" none
file_case Write "/repo/notes/memory/x.md" "type: project" "$AGTMP/empty" none
file_case Write "$HOME/.claude/projects/p/notes/x.md" "type: project" "$AGTMP/empty" none
file_case Edit "$MEM/x.md" "" "$AGTMP/empty" none
file_case Read "$MEM/x.md" "" "$AGTMP/empty" none
# HOME empty -> memory branch off (fail open)
input=$(jq -c --arg f "/.claude/projects/p/memory/x.md" '.tool_input.file_path = $f | .tool_input.content = "type: project"' "$FIX/write.json")
out=$(printf '%s' "$input" | HOME='' env -u CLAUDE_PROJECT_DIR "$GATE" 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && [ -z "$out" ]; then pass 'Write memory: empty HOME -> none'; else fail 'Write memory: empty HOME -> none' "exit $code, out: $out"; fi

# journal + plan: temp git project with an active journal p and an archived one
PJ="$AGTMP/planproj"
mkdir -p "$PJ/.superpowers/sdd/p" "$PJ/.superpowers/sdd/q" "$PJ/.superpowers/sdd/empty" "$PJ/.superpowers/archive/old" "$PJ/docs/plans" "$PJ/src"
(cd "$PJ" && git init -q .) >/dev/null 2>&1
printf 'docs/plans/p.md\n' > "$PJ/.superpowers/sdd/p/plan-path"
printf '  %s/docs/plans/abs.md \r\n' "$PJ" > "$PJ/.superpowers/sdd/q/plan-path"
: > "$PJ/.superpowers/sdd/empty/plan-path"
printf 'docs/plans/archived.md\n' > "$PJ/.superpowers/archive/old/plan-path"
printf '# journal\n' > "$PJ/.superpowers/sdd/p/progress.md"
printf '# journal\n' > "$PJ/.superpowers/archive/old/progress.md"
JR_R='dev-flow: the journal is append-only — append with Edit or >>'
PLAN_R="dev-flow: docs/plans/p.md is a plan in execution (journal .superpowers/sdd/p); deviations go to the journal — confirm only for a Ruling"
file_case Write "$PJ/.superpowers/sdd/p/progress.md" "rewritten" "$PJ" deny "$JR_R"
file_case Write ".superpowers/sdd/p/progress.md" "rewritten" "$PJ" deny "$JR_R"
file_case Write "$PJ/.superpowers/sdd/q/progress.md" "new journal" "$PJ" none
file_case Edit "$PJ/.superpowers/sdd/p/progress.md" "appended" "$PJ" none
file_case Write "$PJ/.superpowers/archive/old/progress.md" "x" "$PJ" none
file_case Write "$PJ/docs/plans/p.md" "x" "$PJ" ask "$PLAN_R"
file_case Edit "$PJ/docs/plans/p.md" "x" "$PJ" ask "$PLAN_R"
file_case Write "docs/plans/p.md" "x" "$PJ" ask "$PLAN_R"
file_case Edit "$PJ/docs/plans/p.md" "x" "$PJ/src" ask "$PLAN_R"
file_case Edit "$PJ/docs/plans/p.md" "x" "-" none
AG_PDIR="$PJ"
file_case Edit "$PJ/docs/plans/p.md" "x" "-" ask "$PLAN_R"
AG_PDIR=""
file_case Write "$PJ/docs/plans/abs.md" "x" "$PJ" ask "$PJ/docs/plans/abs.md is a plan in execution (journal .superpowers/sdd/q)"
file_case Write "$PJ/docs/plans/other.md" "x" "$PJ" none
file_case Write "$PJ/docs/plans/archived.md" "x" "$PJ" none
file_case Write "$PJ/docs/plans/p.md.bak" "x" "$PJ" none
file_case Read "$PJ/docs/plans/p.md" "" "$PJ" none
file_case Read "$PJ/.superpowers/sdd/p/progress.md" "" "$PJ" none
# a project without .superpowers -> none
file_case Write "$AGTMP/empty/docs/plans/p.md" "x" "$AGTMP/empty" none

# ---------- jq missing: fail open with a stderr warning (Ruling R2) ----------
err=$(PATH=/nonexistent /bin/bash "$GATE" < "$FIX/bash.json" 2>&1 >/dev/null)
code=$?
out=$(PATH=/nonexistent /bin/bash "$GATE" < "$FIX/bash.json" 2>/dev/null)
if [ "$code" -eq 0 ] && [ -z "$out" ] && case "$err" in *"jq not found"*) true ;; *) false ;; esac; then
  pass 'jq missing'
else
  fail 'jq missing' "exit $code, stdout '$out', stderr '$err' (want exit 0, no stdout, stderr 'jq not found')"
fi

# ---------- gate.sh must not use here-docs/here-strings (temp files fail in a sandbox, M1) ----------
if grep -v '^[[:space:]]*#' "$GATE" | grep -Eq "<<-?[[:space:]]*['\"\\\\]?[A-Za-z_]|<<<"; then
  fail 'gate.sh has no here-doc' "found a here-doc or here-string in scripts/gate.sh"
else
  pass 'gate.sh has no here-doc'
fi

# ---------- hooks.json wiring ----------
HJ="$ROOT/hooks/hooks.json"
if jq -e '.description | test("Risk"; "i") | not' "$HJ" >/dev/null 2>&1; then
  pass 'hooks.json description: no Risk label'
else
  fail 'hooks.json description: no Risk label' "description: $(jq -r .description "$HJ" 2>/dev/null)"
fi
if [ -x "$GATE" ] \
  && jq -e '.hooks.PreToolUse | map(select(.hooks[].command == "\"${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh\"") | .matcher) | (any(.[]; . == "Bash|Agent|Skill|Write|Edit") and any(.[]; . == "mcp__.*"))' "$HJ" >/dev/null 2>&1; then
  pass 'hooks.json wiring'
else
  fail 'hooks.json wiring' "want executable gate.sh and PreToolUse matchers 'Bash|Agent|Skill|Write|Edit' and 'mcp__.*' -> \"\${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh\""
fi

# ---------- session-start.sh (separate section, own helper) ----------
SS="$ROOT/scripts/session-start.sh"
SSTMP=$(mktemp -d "${TMPDIR:-/tmp}/devflow-ss.XXXXXX")
trap 'rm -rf "$SSTMP" "$AGTMP"' EXIT
# Deterministic environment: empty fake HOME (no MEMORY.md, no installed_plugins.json) and a fake `gh`
# that fails fast, so the real account/network never leaks into the cases (PATH-only; section is last).
mkdir -p "$SSTMP/home0" "$SSTMP/fakebin"
printf '#!/bin/bash\nexit 1\n' > "$SSTMP/fakebin/gh"; chmod +x "$SSTMP/fakebin/gh"
export HOME="$SSTMP/home0"
PATH="$SSTMP/fakebin:$PATH"

# ss_ctx <dir> [project dir]: run the script with cwd=<dir> and CLAUDE_PROJECT_DIR=<project dir>
# (unset when not given); sets SS_CODE, SS_RAW (stdout), SS_CTX (additionalContext)
ss_ctx() {
  if [ -n "${2:-}" ]; then
    SS_RAW=$(cd "$1" && printf '{"hook_event_name":"SessionStart","source":"startup"}' | CLAUDE_PROJECT_DIR="$2" perl -e 'alarm 10; exec @ARGV' "$SS" 2>/dev/null)
  else
    SS_RAW=$(cd "$1" && printf '{"hook_event_name":"SessionStart","source":"startup"}' | env -u CLAUDE_PROJECT_DIR perl -e 'alarm 10; exec @ARGV' "$SS" 2>/dev/null)
  fi
  SS_CODE=$?
  SS_CTX=$(printf '%s' "$SS_RAW" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
}

# ss_check <name> <dir> <has|no> <substring>  (after ss_ctx)
ss_has() {
  case "$SS_CTX" in *"$3"*) ss_found=1 ;; *) ss_found=0 ;; esac
  if [ "$2" = has ] && [ "$ss_found" -eq 1 ]; then pass "$1"
  elif [ "$2" = no ] && [ "$ss_found" -eq 0 ]; then pass "$1"
  else fail "$1" "want context to $2 '$3'; exit $SS_CODE; context: $(printf '%s' "$SS_CTX" | head -c 300)"
  fi
}

# mkrepo <dir> <status: yes|no> <testing: yes|no> <settings: allow|deny|none|empty>
mkrepo() {
  mkdir -p "$1/.claude" "$1/docs"
  (cd "$1" && git init -q -b main . && git config user.email t@t && git config user.name t) >/dev/null 2>&1
  [ "$2" = yes ] && printf '# Status\n\n## Now\ntask SS-MARKER in progress\n' > "$1/docs/STATUS.md"
  if [ "$3" = yes ]; then printf '# Project\n\n## Testing\nrun pnpm test\n' > "$1/CLAUDE.md"; else printf '# Project\nno tests section\n' > "$1/CLAUDE.md"; fi
  case "$4" in
    allow) printf '{"permissions":{"ask":["Bash(git push:*)"],"deny":["Read(//**/.env)"]}}' > "$1/.claude/settings.json" ;;
    deny) printf '{"permissions":{"deny":["Bash(git push *)","Read(//**/.env)"]}}' > "$1/.claude/settings.json" ;;
    empty) printf '{"permissions":{"allow":["Bash(ls:*)"]}}' > "$1/.claude/settings.json" ;;
  esac
  (cd "$1" && git add -A && git commit -q -m init) >/dev/null 2>&1
  printf 'x' > "$1/untracked-file.txt"
}

BOOT='Testing section in CLAUDE.md'
SETL='ask before commit/push'

mkrepo "$SSTMP/full" yes yes allow
ss_ctx "$SSTMP/full"
if [ "$SS_CODE" -eq 0 ]; then pass 'ss full: exit 0'; else fail 'ss full: exit 0' "exit $SS_CODE"; fi
if printf '%s' "$SS_RAW" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' >/dev/null 2>&1; then pass 'ss full: hookEventName'; else fail 'ss full: hookEventName' "raw: $(printf '%s' "$SS_RAW" | head -c 200)"; fi
for s in '1. Nothing is implemented without an explicit "yes" to a stated plan.' \
         '2. Commit, push, deploy, external changes: one action per question, each with its own "yes"; the report (dev-flow `report.md`) comes before "Commit?".' \
         '3. Strict TDD: show the failing run first.' \
         '4. Plan tasks are coded by `dev-flow:implementer` (small tasks: main session); plans run through `dev-flow:execute-plan`.' \
         '5. Check library APIs with context7.' \
         '6. Secrets never go in chat or git.' \
         '7. Auto-memory is about the person only; project facts go to the repo (dev-flow `memory.md`).' \
         '8. Load `dev-flow` before planning, dispatching subagents or asking to commit.'; do
  ss_has "ss contract: ${s%%.*}" has "$s"
done
ss_has 'ss contract: no Risk: label' no 'Risk:'
ss_has 'ss contract: no "overrides the plugin"' no 'overrides the plugin'
ss_has 'ss full: STATUS included' has 'SS-MARKER'
ss_has 'ss full: STATUS section label' has 'Now:'
ss_has 'ss full: branch' has 'main'
ss_has 'ss full: git status' has '?? untracked-file.txt'
ss_has 'ss full: no bootstrap line (Testing present)' no "$BOOT"
ss_has 'ss full: no settings line (ask rule)' no "$SETL"

mkrepo "$SSTMP/bare" no no none
ss_ctx "$SSTMP/bare"
if [ "$SS_CODE" -eq 0 ]; then pass 'ss bare: exit 0'; else fail 'ss bare: exit 0' "exit $SS_CODE"; fi
ss_has 'ss bare: contract still there' has 'Strict TDD'
ss_has 'ss bare: no SS-MARKER' no 'SS-MARKER'
ss_has 'ss bare: bootstrap line (no Testing section)' has "$BOOT"
ss_has 'ss bare: settings line (no settings file)' has "$SETL"

mkrepo "$SSTMP/deny" yes yes deny
ss_ctx "$SSTMP/deny"
ss_has 'ss settings: deny rule -> no line' no "$SETL"
mkrepo "$SSTMP/empty" yes yes empty
ss_ctx "$SSTMP/empty"
ss_has 'ss settings: no git push rule -> line' has "$SETL"

# minor 1: paths resolve from CLAUDE_PROJECT_DIR, not the hook's cwd
mkdir -p "$SSTMP/full/sub/dir"
ss_ctx "$SSTMP/full/sub/dir" "$SSTMP/full"
ss_has 'ss subdir + CLAUDE_PROJECT_DIR: STATUS found' has 'SS-MARKER'
ss_has 'ss subdir + CLAUDE_PROJECT_DIR: CLAUDE.md Testing found' no "$BOOT"
ss_has 'ss subdir + CLAUDE_PROJECT_DIR: settings found' no "$SETL"

# Task 3 M2: Testing section = a ##+ heading whose text is exactly "Testing"
mkrepo "$SSTMP/loadtest" yes no allow
printf '# Project\n\n## Load testing notes\nk6 only\n' > "$SSTMP/loadtest/CLAUDE.md"
ss_ctx "$SSTMP/loadtest"
ss_has 'ss Testing regex: "## Load testing notes" is not the section' has "$BOOT"
printf '# Project\n\n### Testing  \nrun pnpm test\n' > "$SSTMP/loadtest/CLAUDE.md"
ss_ctx "$SSTMP/loadtest"
ss_has 'ss Testing regex: "### Testing" + trailing spaces is the section' no "$BOOT"
printf '# Project\nSee the Testing section below.\n#Testing\n' > "$SSTMP/loadtest/CLAUDE.md"
ss_ctx "$SSTMP/loadtest"
ss_has 'ss Testing regex: prose and "#Testing" are not the section' has "$BOOT"

# minor 10 + R33: the bootstrap settings template parses, carries the rule session-start looks for,
# the middle-wildcard git rules and the `git add -u` deny; a repo using it gets no settings warning
TPL="$ROOT/skills/bootstrap-project/templates/settings.json"
if jq -e . "$TPL" >/dev/null 2>&1; then pass 'template settings.json parses'; else fail 'template settings.json parses' "jq failed on $TPL"; fi
for r in 'Bash(git push *)' 'Bash(git * commit *)' 'Bash(git * commit)' 'Bash(git * push *)' 'Bash(git * push)' \
         'Bash(git * merge *)' 'Bash(git * merge)' 'Bash(git * rebase *)' 'Bash(git * rebase)' \
         'Bash(git * tag *)' 'Bash(git * tag)' 'Bash(git * reset --hard *)' 'Bash(git * reset --hard)'; do
  if jq -e --arg r "$r" '.permissions.ask | index($r) != null' "$TPL" >/dev/null 2>&1; then pass "template ask: $r"; else fail "template ask: $r" 'missing in permissions.ask'; fi
done
for r in 'Bash(git add -u *)' 'Bash(git add --update *)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$TPL" >/dev/null 2>&1; then pass "template deny: $r"; else fail "template deny: $r" 'missing in permissions.deny'; fi
done
# Task 8: Bash(cmd *) already matches bare cmd (docs permissions), so the bare forms are redundant
for r in 'Bash(git add -u)' 'Bash(git add --update)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) == null' "$TPL" >/dev/null 2>&1; then pass "template deny: no redundant bare $r"; else fail "template deny: no redundant bare $r" 'present'; fi
done
mkrepo "$SSTMP/tpl" yes yes none
cp "$TPL" "$SSTMP/tpl/.claude/settings.json"
ss_ctx "$SSTMP/tpl"
# bug caught: the template itself leaves a project "not set up" (old Read(./.env) form not recognised as .env protection)
ss_has 'ss + bootstrap template: no settings line' no "$SETL"
ss_has 'ss + bootstrap template: no setup line at all' no 'not set up here'

# G4: the directory comes from the hook input `.cwd` (hooks.md: cwd follows Claude into a worktree;
# CLAUDE_PROJECT_DIR stays at the main checkout) -> git toplevel of cwd, else cwd itself.
# ss_ctx_cwd <cwd for input> <run dir> [project dir]
ss_ctx_cwd() {
  in=$(jq -cn --arg c "$1" '{hook_event_name:"SessionStart",source:"startup",cwd:$c}')
  if [ -n "${3:-}" ]; then
    SS_RAW=$(cd "$2" && printf '%s' "$in" | CLAUDE_PROJECT_DIR="$3" perl -e 'alarm 10; exec @ARGV' "$SS" 2>/dev/null)
  else
    SS_RAW=$(cd "$2" && printf '%s' "$in" | env -u CLAUDE_PROJECT_DIR perl -e 'alarm 10; exec @ARGV' "$SS" 2>/dev/null)
  fi
  SS_CODE=$?
  SS_CTX=$(printf '%s' "$SS_RAW" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
}
mkrepo "$SSTMP/wtA" yes yes allow
printf '# Status\n\n## Now\ntask WT-A-MARKER\n' > "$SSTMP/wtA/docs/STATUS.md"
(cd "$SSTMP/wtA" && git checkout -q -b feat-wt-a) >/dev/null 2>&1
mkdir -p "$SSTMP/wtA/src/deep"
mkrepo "$SSTMP/wtB" yes no none
printf '# Status\n\n## Now\ntask WT-B-MARKER\n' > "$SSTMP/wtB/docs/STATUS.md"
ss_ctx_cwd "$SSTMP/wtA/src/deep" "$SSTMP/wtB" "$SSTMP/wtB"
ss_has 'ss input cwd (repo A subdir) beats CLAUDE_PROJECT_DIR (B): A STATUS' has 'WT-A-MARKER'
ss_has 'ss input cwd beats CLAUDE_PROJECT_DIR: not B STATUS' no 'WT-B-MARKER'
ss_has 'ss input cwd beats CLAUDE_PROJECT_DIR: A branch' has 'git branch: feat-wt-a'
ss_has 'ss input cwd beats CLAUDE_PROJECT_DIR: A Testing found' no "$BOOT"
ss_has 'ss input cwd beats CLAUDE_PROJECT_DIR: A settings found' no "$SETL"
ss_ctx_cwd "$SSTMP/wtA/src/deep" "$SSTMP"
ss_has 'ss input cwd = subdir, no CLAUDE_PROJECT_DIR: root STATUS found' has 'WT-A-MARKER'
ss_has 'ss input cwd = subdir, no CLAUDE_PROJECT_DIR: root CLAUDE.md found' no "$BOOT"
mkdir -p "$SSTMP/plain/docs"
printf '## Now\nPLAIN-MARKER\n' > "$SSTMP/plain/docs/STATUS.md"
ss_ctx_cwd "$SSTMP/plain" "$SSTMP/wtB" "$SSTMP/wtB"
ss_has 'ss input cwd = non-git dir: that dir used' has 'PLAIN-MARKER'
ss_has 'ss input cwd = non-git dir: no git line' no 'git branch:'
ss_ctx_cwd "$SSTMP/does-not-exist" "$SSTMP/plain" "$SSTMP/wtB"
ss_has 'ss input cwd missing on disk -> CLAUDE_PROJECT_DIR' has 'WT-B-MARKER'
# no cwd in input -> old behaviour (CLAUDE_PROJECT_DIR), covered above; and no input at all:
SS_RAW=$(cd "$SSTMP/plain" && CLAUDE_PROJECT_DIR="$SSTMP/wtB" perl -e 'alarm 10; exec @ARGV' "$SS" </dev/null 2>/dev/null); SS_CODE=$?
SS_CTX=$(printf '%s' "$SS_RAW" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
ss_has 'ss no input -> CLAUDE_PROJECT_DIR' has 'WT-B-MARKER'
# no jq: stdin is not parsed, plain contract still printed with a cwd in the input
out=$(cd "$SSTMP/plain" && jq -cn --arg c "$SSTMP/wtA" '{cwd:$c}' | PATH=/nonexistent /bin/bash "$SS" 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && case "$out" in *"Strict TDD"*) true ;; *) false ;; esac; then pass 'ss jq missing + cwd input'; else fail 'ss jq missing + cwd input' "exit $code, out: $(printf '%s' "$out" | head -c 200)"; fi

# pinning (current behaviour, documented in bootstrap-project): level-1 and "Testing & CI" are not the section
printf '# Testing\nrun pnpm test\n' > "$SSTMP/loadtest/CLAUDE.md"
ss_ctx "$SSTMP/loadtest"
ss_has 'ss Testing regex: "# Testing" (level 1) is not the section -> hint' has "$BOOT"
printf '# Project\n\n## Testing & CI\nrun pnpm test\n' > "$SSTMP/loadtest/CLAUDE.md"
ss_ctx "$SSTMP/loadtest"
ss_has 'ss Testing regex: "## Testing & CI" is not the section -> hint' has "$BOOT"
if grep -q 'exactly `## Testing`' "$ROOT/skills/bootstrap-project/SKILL.md"; then pass 'bootstrap SKILL.md: heading must be exactly ## Testing'; else fail 'bootstrap SKILL.md: heading must be exactly ## Testing' 'line missing'; fi

# item 4 (R34): `git -C <dir> add` everything is denied too
for r in 'Bash(git -C * add -A *)' 'Bash(git -C * add -A)' 'Bash(git -C * add --all *)' 'Bash(git -C * add --all)' \
         'Bash(git -C * add . *)' 'Bash(git -C * add .)' 'Bash(git -C * add -u *)' 'Bash(git -C * add -u)' \
         'Bash(git -C * add --update *)' 'Bash(git -C * add --update)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$TPL" >/dev/null 2>&1; then pass "template deny: $r"; else fail "template deny: $r" 'missing in permissions.deny'; fi
done
if jq -e '.permissions.deny | map(select(test("^Bash\\(git \\* add"))) | length == 0' "$TPL" >/dev/null 2>&1; then pass 'template deny: no `git * add` form (R34)'; else fail 'template deny: no `git * add` form (R34)' 'found a git * add deny rule'; fi

mkdir -p "$SSTMP/nogit"
ss_ctx "$SSTMP/nogit"
if [ "$SS_CODE" -eq 0 ]; then pass 'ss no git repo: exit 0'; else fail 'ss no git repo: exit 0' "exit $SS_CODE"; fi
ss_has 'ss no git repo: contract' has 'Strict TDD'
ss_has 'ss no git repo: no git error text' no 'fatal'

# huge STATUS (200 long lines) and 100 untracked files: output stays under ~3k chars
mkrepo "$SSTMP/huge" yes no none
i=0; while [ $i -lt 200 ]; do printf 'line %d xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\n' "$i"; i=$((i+1)); done > "$SSTMP/huge/docs/STATUS.md"
i=0; while [ $i -lt 100 ]; do printf 'x' > "$SSTMP/huge/untracked-long-name-$i-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx.txt"; i=$((i+1)); done
ss_ctx "$SSTMP/huge"
len=${#SS_CTX}
if [ "$SS_CODE" -eq 0 ] && [ "$len" -gt 0 ] && [ "$len" -le 3000 ]; then pass 'ss huge: under 3000 chars'; else fail 'ss huge: under 3000 chars' "exit $SS_CODE, length $len"; fi
ss_has 'ss huge: contract survives truncation' has '8. Load `dev-flow` before planning, dispatching subagents or asking to commit.'
ss_has 'ss huge: bootstrap line survives truncation' has "$BOOT"

# ---- v1.2 L0: STATUS by heading, warnings, worktrees, PRs, caps (plan v1.2 Task 4) ----
# ss_with <dir> [VAR=value ...]: like ss_ctx, with extra environment for the script
ss_with() {
  d=$1; shift
  SS_RAW=$(cd "$d" && printf '{"hook_event_name":"SessionStart","source":"startup"}' | env -u CLAUDE_PROJECT_DIR "$@" perl -e 'alarm 10; exec @ARGV' "$SS" 2>/dev/null)
  SS_CODE=$?
  SS_CTX=$(printf '%s' "$SS_RAW" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
}
# ss_pos <name> <first> <second>: <first> appears before <second> in the context
ss_pos() {
  a=${SS_CTX%%"$2"*}; b=${SS_CTX%%"$3"*}
  if [ "${#a}" -lt "${#SS_CTX}" ] && [ "${#b}" -lt "${#SS_CTX}" ] && [ "${#a}" -lt "${#b}" ]; then pass "$1"; else fail "$1" "want '$2' before '$3'"; fi
}
# utf8_ok: stdin is valid UTF-8 (perl strict decode; macOS iconv rejects valid multi-line input
# at its read-buffer boundary, so it cannot be the oracle). uchars: character count of stdin.
utf8_ok() { perl -e 'use Encode; local $/; my $b = <STDIN>; eval { decode("UTF-8", $b, Encode::FB_CROAK) }; exit($@ ? 1 : 0)' 2>/dev/null; }
uchars() { perl -CS -0777 -ne 'print length($_)' 2>/dev/null; }
# ss_status <dir> <printf format>: write docs/STATUS.md
ss_status() { printf "$2" > "$1/docs/STATUS.md"; }

# sections by heading, fixed order, History absent
mkrepo "$SSTMP/sec" no yes allow
ss_status "$SSTMP/sec" '# Status\nfree text FREE-MARKER\n\n## History\nHIST-MARKER\n\n## Blockers\nBLK-MARKER\n\n## Next step\nNEXT-MARKER\n\n## Now\nNOW-MARKER\nsecond line\n'
ss_ctx "$SSTMP/sec"
ss_has 'ss sections: Now found' has 'NOW-MARKER'
ss_has 'ss sections: second body line kept' has 'second line'
ss_has 'ss sections: Next step found' has 'NEXT-MARKER'
ss_has 'ss sections: Blockers found' has 'BLK-MARKER'
ss_has 'ss sections: History absent' no 'HIST-MARKER'
ss_has 'ss sections: free text before headings absent' no 'FREE-MARKER'
ss_pos 'ss sections: Now before Next step' 'NOW-MARKER' 'NEXT-MARKER'
ss_pos 'ss sections: Next step before Blockers' 'NEXT-MARKER' 'BLK-MARKER'
ss_status "$SSTMP/sec" '### now  \nH3-NOW\n#### NEXT STEP\nH4-NEXT\n'
ss_ctx "$SSTMP/sec"
ss_has 'ss sections: any heading level, case-insensitive, trailing spaces' has 'H3-NOW'
ss_has 'ss sections: "#### NEXT STEP" found' has 'H4-NEXT'
ss_status "$SSTMP/sec" '## Now\nA-NOW\n### Sub heading\nSUB-MARKER\n## Blockers\nnone\n'
ss_ctx "$SSTMP/sec"
ss_has 'ss sections: body ends at the next heading of any level' no 'SUB-MARKER'
# no expected headings: no STATUS block, exit 0 (Review Focus 4)
ss_status "$SSTMP/sec" 'Now: OLD-STYLE-MARKER\n## Notes\nNOTE-MARKER\n'
ss_ctx "$SSTMP/sec"
if [ "$SS_CODE" -eq 0 ]; then pass 'ss no expected headings: exit 0'; else fail 'ss no expected headings: exit 0' "exit $SS_CODE"; fi
ss_has 'ss no expected headings: no old-style line' no 'OLD-STYLE-MARKER'
ss_has 'ss no expected headings: no note' no 'NOTE-MARKER'
ss_has 'ss no expected headings: no STATUS block' no 'docs/STATUS.md:'
ss_has 'ss no expected headings: contract still there' has 'Strict TDD'
# CRLF file
printf '# Status\r\n\r\n## Now\r\nCRLF-NOW\r\n\r\n## Blockers\r\nCRLF-BLK\r\n' > "$SSTMP/sec/docs/STATUS.md"
ss_ctx "$SSTMP/sec"
ss_has 'ss CRLF: Now found' has 'CRLF-NOW'
ss_has 'ss CRLF: Blockers found' has 'CRLF-BLK'
ss_has 'ss CRLF: no carriage return in output' no "$(printf '\r')"
# Cyrillic cut at the cap -> valid UTF-8, label kept
cyr=''; i=0; while [ $i -lt 120 ]; do cyr="${cyr}Привіт світе "; i=$((i+1)); done
ss_status "$SSTMP/sec" "## Now\n${cyr}\n"
ss_ctx "$SSTMP/sec"
if printf '%s' "$SS_CTX" | utf8_ok; then pass 'ss Cyrillic section at cap: valid UTF-8'; else fail 'ss Cyrillic section at cap: valid UTF-8' 'strict UTF-8 decode failed'; fi
ss_has 'ss Cyrillic section: text present' has 'Привіт світе'
sec_len=$(printf '%s' "$SS_CTX" | awk '/^Now:$/{f=1;next} f' | head -n 1 | tr -d '\n' | uchars)
if [ "${sec_len:-9999}" -le 400 ]; then pass 'ss Cyrillic section: capped at 400 chars'; else fail 'ss Cyrillic section: capped at 400 chars' "length $sec_len"; fi
# env without any UTF-8 locale
ss_with "$SSTMP/sec" LANG= LC_ALL=C
if printf '%s' "$SS_CTX" | utf8_ok; then pass 'ss Cyrillic with LANG/LC_ALL=C: valid UTF-8'; else fail 'ss Cyrillic with LANG/LC_ALL=C: valid UTF-8' 'strict UTF-8 decode failed'; fi

# STATUS line count: 41 -> warning, 40 -> none
i=0; while [ $i -lt 41 ]; do printf 'l%d\n' "$i"; i=$((i+1)); done > "$SSTMP/sec/docs/STATUS.md"
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS 41 lines: warning' has 'docs/STATUS.md 41 lines > 40'
i=0; while [ $i -lt 40 ]; do printf 'l%d\n' "$i"; i=$((i+1)); done > "$SSTMP/sec/docs/STATUS.md"
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS 40 lines: no warning' no 'lines > 40'
i=0; while [ $i -lt 40 ]; do printf 'l%d\n' "$i"; i=$((i+1)); done | tr '\n' ' ' > "$SSTMP/sec/docs/STATUS.md"; printf 'last-without-newline\n' >> "$SSTMP/sec/docs/STATUS.md"
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS 1 line: no warning' no 'lines > 40'
# v1.3.1: STATUS with headings, none of them Now / Next step / Blockers (pilot: Russian headings) -> invisible at start
ss_status "$SSTMP/sec" '# Состояние\n\n## Сейчас\nработа\n\n## Следующий шаг\nдальше\n'
ss_ctx "$SSTMP/sec"
ss_has 'v131 STATUS non-English headings: tidy item' has 'project can be tidied (docs/STATUS.md headings are not Now / Next step / Blockers)'
ss_status "$SSTMP/sec" '# Status\n\n## Now\nwork\n'
ss_ctx "$SSTMP/sec"
ss_has 'v131 STATUS with Now: no headings item' no 'headings are not'
ss_status "$SSTMP/sec" '# Status\n\n### next step\nwork\n'
ss_ctx "$SSTMP/sec"
ss_has 'v131 STATUS lowercase h3 next step: no headings item' no 'headings are not'
ss_status "$SSTMP/sec" '# Status\nplain text, no sections\n'
ss_ctx "$SSTMP/sec"
ss_has 'v131 STATUS without section headings: no headings item' no 'headings are not'
ss_status "$SSTMP/sec" '## Сейчас\nx\n## Now\ny\n'
ss_ctx "$SSTMP/sec"
ss_has 'v131 STATUS Russian + real Now: no headings item' no 'headings are not'
ss_status "$SSTMP/sec" '## Сейчас\r\nx\r\n'
ss_ctx "$SSTMP/sec"
ss_has 'v131 STATUS CRLF Russian headings: tidy item' has 'docs/STATUS.md headings are not Now'
# STATUS date older than its last commit
ss_status "$SSTMP/sec" '# Status\nUpdated: 2020-01-01\n## Now\nx\n'
(cd "$SSTMP/sec" && git add docs/STATUS.md && git commit -q -m st) >/dev/null 2>&1
cdate=$(cd "$SSTMP/sec" && git log -1 --format=%cs -- docs/STATUS.md)
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS Updated older than commit: warning' has "dev-flow: docs/STATUS.md Updated: 2020-01-01 is older than its last commit $cdate"
ss_status "$SSTMP/sec" "# Status\n**Updated:** $cdate\n## Now\nx\n"
(cd "$SSTMP/sec" && git add docs/STATUS.md && git commit -q -m st2) >/dev/null 2>&1
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS Updated = commit date (bold form): no warning' no 'is older than its last commit'
ss_status "$SSTMP/sec" '# Status\n## Updated\n\n2020-01-01\n## Now\nx\n'
(cd "$SSTMP/sec" && git add docs/STATUS.md && git commit -q -m st3) >/dev/null 2>&1
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS "## Updated" heading form: warning' has 'Updated: 2020-01-01 is older'
ss_status "$SSTMP/sec" '# Status\nno date here\n## Now\nx\n'
(cd "$SSTMP/sec" && git add docs/STATUS.md && git commit -q -m st4) >/dev/null 2>&1
ss_ctx "$SSTMP/sec"
ss_has 'ss STATUS without a date: no date warning' no 'is older than its last commit'
mkrepo "$SSTMP/untr" no yes allow
ss_status "$SSTMP/untr" '# Status\nUpdated: 2020-01-01\n## Now\nx\n'
ss_ctx "$SSTMP/untr"
ss_has 'ss STATUS untracked: no date warning' no 'is older than its last commit'

# MEMORY.md in a fake HOME (path = physical root, / and . -> -)
mkrepo "$SSTMP/mem.d" no yes allow
FH="$SSTMP/home1"
phys=$(cd "$SSTMP/mem.d" && pwd -P)
menc=$(printf '%s' "$phys" | sed 's|[/.]|-|g')
mkdir -p "$FH/.claude/projects/$menc/memory"
i=0; while [ $i -lt 21 ]; do printf 'entry %d\n' "$i"; i=$((i+1)); done > "$FH/.claude/projects/$menc/memory/MEMORY.md"
ss_with "$SSTMP/mem.d" HOME="$FH"
ss_has 'ss MEMORY.md 21 lines: warning' has 'MEMORY.md 21 lines / 1 KB'
i=0; while [ $i -lt 20 ]; do printf 'entry %d\n' "$i"; i=$((i+1)); done > "$FH/.claude/projects/$menc/memory/MEMORY.md"
ss_with "$SSTMP/mem.d" HOME="$FH"
ss_has 'ss MEMORY.md 20 short lines: no warning' no 'MEMORY.md '
i=0; while [ $i -lt 5 ]; do printf '%0500d\n' 0; i=$((i+1)); done > "$FH/.claude/projects/$menc/memory/MEMORY.md"
ss_with "$SSTMP/mem.d" HOME="$FH"
ss_has 'ss MEMORY.md 2.5 KB in 5 lines: warning, KB rounded up' has 'MEMORY.md 5 lines / 3 KB'
ss_with "$SSTMP/full" HOME="$FH"
ss_has 'ss MEMORY.md of another project: no warning' no 'MEMORY.md '
# a worktree of the repo reads the MAIN checkout's memory dir
(cd "$SSTMP/mem.d" && git worktree add -q "$SSTMP/mem-wt" -b memwt) >/dev/null 2>&1
ss_with "$SSTMP/mem-wt" HOME="$FH"
ss_has 'ss MEMORY.md from a linked worktree: main checkout dir used' has 'MEMORY.md 5 lines'

# journals
mkrepo "$SSTMP/jr" no yes allow
mkdir -p "$SSTMP/jr/.superpowers/sdd/x" "$SSTMP/jr/.superpowers/sdd/y" "$SSTMP/jr/.superpowers/sdd/z" "$SSTMP/jr/.superpowers/archive/old"
printf 'Task 1: done\nTask 3: checkpoint abc COMPLETE\n' > "$SSTMP/jr/.superpowers/sdd/y/progress.md"
printf 'Plan v1 closed\n' > "$SSTMP/jr/.superpowers/archive/old/progress.md"
printf 'Task 9: done\n' > "$SSTMP/jr/.superpowers/sdd/z/progress.md"
ss_ctx "$SSTMP/jr"
ss_has 'ss journal: mid-plan "COMPLETE" line is not a finished plan' no 'finished plan journal'
ss_has 'ss journal: archive/ never scanned' no 'archive/old'
ss_has 'ss journal: open journal: no warning' no 'finished plan journal'
printf 'Task 1: done\n\nplan v1 closed\n\n' > "$SSTMP/jr/.superpowers/sdd/x/progress.md"
ss_ctx "$SSTMP/jr"
ss_has 'ss journal: "plan v1 closed" -> warning' has '1 finished plan journal in .superpowers/sdd'
printf '## Plan v1.2 COMPLETE\r\n' > "$SSTMP/jr/.superpowers/sdd/x/progress.md"
ss_ctx "$SSTMP/jr"
ss_has 'ss journal: heading + CRLF + uppercase -> warning' has '1 finished plan journal in .superpowers/sdd'

# superpowers version drift
mkdir -p "$SSTMP/home2/.claude/plugins"
printf '{"version":2,"plugins":{"superpowers@claude-plugins-official":[{"scope":"user","version":"7.1.0"},{"scope":"user","version":"7.0.2"}]}}' > "$SSTMP/home2/.claude/plugins/installed_plugins.json"
ss_with "$SSTMP/full" HOME="$SSTMP/home2"
ss_has 'ss superpowers 7.1.0: warning' has 'dev-flow: superpowers 7.1.0 installed, dev-flow tested with 7.0.2 — check execute-plan routing'
printf '{"version":2,"plugins":{"superpowers@claude-plugins-official":[{"scope":"user","version":"7.0.2"}]}}' > "$SSTMP/home2/.claude/plugins/installed_plugins.json"
ss_with "$SSTMP/full" HOME="$SSTMP/home2"
ss_has 'ss superpowers 7.0.2: no warning' no 'dev-flow: superpowers'
printf '{"version":2,"plugins":{}}' > "$SSTMP/home2/.claude/plugins/installed_plugins.json"
ss_with "$SSTMP/full" HOME="$SSTMP/home2"
ss_has 'ss superpowers key missing: no warning' no 'dev-flow: superpowers'
ss_with "$SSTMP/full" HOME="$SSTMP/home-nowhere"
ss_has 'ss installed_plugins.json missing: no warning' no 'dev-flow: superpowers'
ss_has 'ss installed_plugins.json missing: exit 0' no 'fatal'

# worktrees: listed only with more than one
ss_ctx "$SSTMP/full"
ss_has 'ss single worktree: no worktree list' no 'git worktree list'
ss_ctx "$SSTMP/mem-wt"
ss_has 'ss linked worktree: worktree list shown' has 'git worktree list:'
ss_has 'ss linked worktree: main checkout path listed' has 'mem.d'

# open PRs: gh absent, gh output, gh failing, gh hanging (child sleeps; must be killed as a group)
mkdir -p "$SSTMP/ghbin" "$SSTMP/ghfail" "$SSTMP/ghhang" "$SSTMP/ghmany" "$SSTMP/nogh"
printf '#!/bin/bash\necho "#12 Fix the thing (feat/x)"\necho "#13 Second (feat/y)"\n' > "$SSTMP/ghbin/gh"
printf '#!/bin/bash\necho "gh: not logged in" >&2\nexit 4\n' > "$SSTMP/ghfail/gh"
printf '#!/bin/bash\nsleep 10\necho "#99 never"\n' > "$SSTMP/ghhang/gh"
printf '#!/bin/bash\nfor i in 1 2 3 4 5 6 7; do echo "#$i title-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-END"; done\n' > "$SSTMP/ghmany/gh"
chmod +x "$SSTMP/ghbin/gh" "$SSTMP/ghfail/gh" "$SSTMP/ghhang/gh" "$SSTMP/ghmany/gh"
ss_with "$SSTMP/full" PATH="$SSTMP/ghbin:$PATH"
ss_has 'ss gh: PR lines shown' has '#12 Fix the thing (feat/x)'
ss_with "$SSTMP/full" PATH="$SSTMP/ghfail:$PATH"
ss_has 'ss gh failing: no PR block' no 'open PRs'
if [ "$SS_CODE" -eq 0 ]; then pass 'ss gh failing: exit 0'; else fail 'ss gh failing: exit 0' "exit $SS_CODE"; fi
ss_with "$SSTMP/full" PATH="$SSTMP/ghmany:$PATH"
npr=$(printf '%s\n' "$SS_CTX" | grep -c '^#[0-9] title-')
if [ "$npr" -eq 5 ]; then pass 'ss gh: at most 5 PR lines'; else fail 'ss gh: at most 5 PR lines' "found $npr"; fi
ss_has 'ss gh: PR lines cut to ~100 chars' no 'aaa-END'
# no gh on PATH: a dir with symlinks to the tools the script needs, not gh
for t in jq head cut grep perl awk git iconv wc tr; do ln -sf "$(command -v $t)" "$SSTMP/nogh/$t"; done
out=$(cd "$SSTMP/full" && env -u CLAUDE_PROJECT_DIR PATH="$SSTMP/nogh" /bin/bash "$SS" </dev/null 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && printf '%s' "$out" | jq -e '.hookSpecificOutput.additionalContext | contains("Strict TDD") and contains("git branch: main") and (contains("open PRs") | not)' >/dev/null 2>&1; then pass 'ss gh absent: no PR line, exit 0'; else fail 'ss gh absent: no PR line, exit 0' "exit $code, out: $(printf '%s' "$out" | head -c 200)"; fi
t0=$(date +%s)
ss_with "$SSTMP/full" PATH="$SSTMP/ghhang:$PATH"
t1=$(date +%s)
if [ "$SS_CODE" -eq 0 ] && [ $((t1 - t0)) -lt 5 ] && case "$SS_CTX" in *'git branch: main'*) true ;; *) false ;; esac; then pass 'ss gh hangs 10 s: script ends < 5 s'; else fail 'ss gh hangs 10 s: script ends < 5 s' "exit $SS_CODE, took $((t1 - t0)) s"; fi
ss_has 'ss gh hangs: no PR block' no 'open PRs'

# everything at once: every warning on, long STATUS sections, many files -> still <= 3000 chars, contract intact
mkrepo "$SSTMP/all" no no none
i=0; while [ $i -lt 45 ]; do printf 'line %d\n' "$i"; i=$((i+1)); done > "$SSTMP/all/docs/STATUS.md"
longs=''; i=0; while [ $i -lt 30 ]; do longs="${longs}word$i "; i=$((i+1)); done
{ printf '# Status\nUpdated: 2020-01-01\n'; for h in Now 'Next step' Blockers; do printf '## %s\n' "$h"; j=0; while [ $j -lt 30 ]; do printf '%s %s\n' "$longs" "$longs"; j=$((j+1)); done; done; } >> "$SSTMP/all/docs/STATUS.md"
(cd "$SSTMP/all" && git add docs/STATUS.md && git commit -q -m s) >/dev/null 2>&1
{ printf '# Project\nno tests section\n'; perl -e 'print "a" x 4500'; printf '\n'; } > "$SSTMP/all/CLAUDE.md"
printf 'copy\n' > "$SSTMP/all/CLAUDE.project.md"; printf 'copy\n' > "$SSTMP/all/STATUS.md"
mkdir -p "$SSTMP/all/.superpowers/sdd/j"; printf 'plan closed\n' > "$SSTMP/all/.superpowers/sdd/j/progress.md"
aphys=$(cd "$SSTMP/all" && pwd -P); aenc=$(printf '%s' "$aphys" | sed 's|[/.]|-|g')
mkdir -p "$SSTMP/home3/.claude/projects/$aenc/memory" "$SSTMP/home3/.claude/plugins"
i=0; while [ $i -lt 30 ]; do printf 'e\n'; i=$((i+1)); done > "$SSTMP/home3/.claude/projects/$aenc/memory/MEMORY.md"
printf '{"plugins":{"superpowers@claude-plugins-official":[{"version":"9.9.9"}]}}' > "$SSTMP/home3/.claude/plugins/installed_plugins.json"
i=0; while [ $i -lt 40 ]; do printf 'x' > "$SSTMP/all/untracked-long-name-$i-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx.txt"; i=$((i+1)); done
ss_with "$SSTMP/all" HOME="$SSTMP/home3" PATH="$SSTMP/ghmany:$PATH"
len=$(printf '%s' "$SS_CTX" | uchars)
if [ "$SS_CODE" -eq 0 ] && [ "$len" -gt 2500 ] && [ "$len" -le 3000 ]; then pass 'ss all warnings: <= 3000 chars (and cap reached)'; else fail 'ss all warnings: <= 3000 chars (and cap reached)' "exit $SS_CODE, length $len"; fi
for w in 'Testing section in CLAUDE.md' 'ask before commit/push' 'CLAUDE.md 5 KB > 4 KB' 'lines > 40' 'is older than its last commit' 'MEMORY.md 30 lines' 'finished plan journal' 'CLAUDE.project.md in the project root' 'STATUS.md in the project root' 'superpowers 9.9.9 installed' '8. Load `dev-flow`'; do
  ss_has "ss all warnings: $w" has "$w"
done

# git missing: still exit 0, JSON with contract
mkdir -p "$SSTMP/nogitbin"
for t in jq head cut grep perl; do ln -sf "$(command -v $t)" "$SSTMP/nogitbin/$t"; done
out=$(cd "$SSTMP/full" && PATH="$SSTMP/nogitbin" /bin/bash "$SS" </dev/null 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && printf '%s' "$out" | jq -e '.hookSpecificOutput.additionalContext | contains("Strict TDD")' >/dev/null 2>&1; then pass 'ss git missing'; else fail 'ss git missing' "exit $code, out: $(printf '%s' "$out" | head -c 200)"; fi

# jq missing: exit 0 and plain-text contract on stdout (SessionStart stdout is context)
out=$(cd "$SSTMP/full" && PATH=/nonexistent /bin/bash "$SS" </dev/null 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && case "$out" in *"Strict TDD"*) true ;; *) false ;; esac; then pass 'ss jq missing'; else fail 'ss jq missing' "exit $code, out: $(printf '%s' "$out" | head -c 200)"; fi

# R35: stdin at EOF (</dev/null) with jq present: valid JSON with the contract, exit 0
out=$(cd "$SSTMP/full" && env -u CLAUDE_PROJECT_DIR perl -e 'alarm 10; exec @ARGV' "$SS" </dev/null 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && printf '%s' "$out" | jq -e '.hookSpecificOutput.additionalContext | contains("Strict TDD") and contains("git branch: main")' >/dev/null 2>&1; then
  pass 'ss stdin </dev/null'
else
  fail 'ss stdin </dev/null' "exit $code, out: $(printf '%s' "$out" | head -c 200)"
fi

# R35: stdin is a terminal (manual run) -> stdin is not read, no wait. `script` gives the script a pty;
# script's own stdin stays open (sleep), so a read of the pty would block until the alarm (exit 142).
# BSD/macOS `script` form only; GNU script (Linux) takes -c, so the probe fails there and the case is skipped.
if command -v script >/dev/null 2>&1 && script -q /dev/null true >/dev/null 2>&1 </dev/null; then
  out=$(cd "$SSTMP/full" && env -u CLAUDE_PROJECT_DIR perl -e 'alarm 4; exec @ARGV' script -q /dev/null /bin/bash "$SS" < <(sleep 8) 2>/dev/null); code=$?
  if [ "$code" -eq 0 ] && case "$out" in *"Strict TDD"*) true ;; *) false ;; esac; then
    pass 'ss stdin is a TTY: no wait'
  else
    fail 'ss stdin is a TTY: no wait' "exit $code (142 = timed out waiting on the tty), out: $(printf '%s' "$out" | head -c 200)"
  fi
fi

if grep -v '^[[:space:]]*#' "$SS" | grep -Eq "<<-?[[:space:]]*['\"\\\\]?[A-Za-z_]|<<<"; then
  fail 'session-start.sh has no here-doc' "found a here-doc or here-string"
else
  pass 'session-start.sh has no here-doc'
fi

if [ -x "$SS" ] \
  && jq -e '.hooks.SessionStart | map(select(.hooks[].command == "\"${CLAUDE_PLUGIN_ROOT}/scripts/session-start.sh\"")) | length == 1 and all(.[]; has("matcher") | not)' "$HJ" >/dev/null 2>&1; then
  pass 'hooks.json SessionStart wiring'
else
  fail 'hooks.json SessionStart wiring' "want executable session-start.sh and a SessionStart entry without matcher (fires on every source)"
fi

# ---- execute-plan scripts: task-brief.sh and review-package.sh (v1.2 Task 6) ----
TB="$ROOT/scripts/task-brief.sh"
RP="$ROOT/scripts/review-package.sh"
ETMP=$(mktemp -d "${TMPDIR:-/tmp}/devflow-ep.XXXXXX") && [ -d "$ETMP" ] || { echo "mktemp failed"; exit 1; }

# writing-plans format: steps 1-5, step 5 = Commit with a fenced git add/commit block.
# Also Task 1 and Task 10 side by side (prefix confusion) and a following "## " heading.
P="$ETMP/plan-wp.md"
{
  printf '# Plan\n\n## Global Constraints\n\nrules\n\n'
  printf '### Task 1: One\n\nbody-one\n\n'
  printf '### Task 2: Two\n\n**Files:**\n- Create: a.sh\n\n'
  printf -- '- [ ] **Step 1: Write the failing test**\n\ntext-step-1\n\n```bash\nbash tests/run.sh\n```\n\n'
  printf -- '- [ ] **Step 2: Run it, expect FAIL**\n\ntext-step-2\n\n'
  printf -- '- [ ] **Step 3: Implement**\n\ntext-step-3\n\n'
  printf -- '- [ ] **Step 4: Run it, expect PASS**\n\ntext-step-4\nthen git commit -m "inline" here\n\n'
  printf -- '- [ ] **Step 5: Commit**\n\ntext-step-5\n\n```bash\ngit add a.sh\ngit commit -m "feat: two"\n```\n\n'
  printf '### Task 3: Three\n\nbody-three\n\n'
  printf '### Task 10: Ten\n\nbody-ten\n\n'
  printf '## Final review\n\nfinal-text\n'
} > "$P"

# bug caught: Commit step or the git block leaks into the brief (implementer would commit)
out=$("$TB" "$P" 2 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && case "$out" in *text-step-1*text-step-2*text-step-3*text-step-4*) true ;; *) false ;; esac \
  && ! printf '%s' "$out" | grep -q 'git commit' && ! printf '%s' "$out" | grep -q 'git add' \
  && ! printf '%s' "$out" | grep -q 'text-step-5' && ! printf '%s' "$out" | grep -q 'Step 5'; then
  pass 'tb writing-plans: steps 1-4 kept, no git commit'
else
  fail 'tb writing-plans: steps 1-4 kept, no git commit' "exit $code, out: $out"
fi

# bug caught: a non-git code block is dropped along with the git-only one (block filter too greedy)
case "$out" in *'bash tests/run.sh'*) pass 'tb keeps non-git fenced block' ;; *) fail 'tb keeps non-git fenced block' "out: $out" ;; esac

# bug caught: section runs into the next task
if ! printf '%s' "$out" | grep -q 'text-step-1' || printf '%s' "$out" | grep -q 'body-three' || printf '%s' "$out" | grep -q 'body-one'; then
  fail 'tb stops at next ### Task' "out: $out"
else
  pass 'tb stops at next ### Task'
fi

# bug caught: Task 1 matches "### Task 10" (prefix match) or Task 10 matches Task 1
out1=$("$TB" "$P" 1 2>/dev/null)
out10=$("$TB" "$P" 10 2>/dev/null)
if printf '%s' "$out1" | grep -q 'body-one' && ! printf '%s' "$out1" | grep -q 'body-ten' \
  && printf '%s' "$out10" | grep -q 'body-ten' && ! printf '%s' "$out10" | grep -q 'body-one'; then
  pass 'tb Task 1 vs Task 10 not confused'
else
  fail 'tb Task 1 vs Task 10 not confused' "1: $out1 / 10: $out10"
fi

# bug caught: last task swallows the trailing "## " section
if ! printf '%s' "$out10" | grep -q 'body-ten' || printf '%s' "$out10" | grep -q 'final-text'; then fail 'tb stops at ## heading' "out: $out10"; else pass 'tb stops at ## heading'; fi

# bug caught: a missing task prints something or exits 0 (caller would dispatch an empty brief)
out=$("$TB" "$P" 11 2>"$ETMP/err"); code=$?
if [ "$code" -eq 1 ] && [ -z "$out" ] && [ -s "$ETMP/err" ]; then pass 'tb task not found: exit 1, empty stdout'; else fail 'tb task not found: exit 1, empty stdout' "exit $code, out: $out"; fi

# bug caught: bad args / unreadable file not rejected
out=$("$TB" 2>/dev/null); c1=$?
out2=$("$TB" "$ETMP/nope.md" 1 2>/dev/null); c2=$?
out3=$("$TB" "$P" 2>/dev/null); c3=$?
if [ "$c1" -eq 1 ] && [ "$c2" -eq 1 ] && [ "$c3" -eq 1 ] && [ -z "$out$out2$out3" ]; then pass 'tb bad args: exit 1, empty stdout'; else fail 'tb bad args: exit 1, empty stdout' "codes $c1 $c2 $c3"; fi

# plan-v1 format: "### Task 2: ..." then "Files:" lines, "## " heading after
P1="$ETMP/plan-v1.md"
{
  printf '## Tasks\n\n### Task 1: A\n\nFiles: x\n\n### Task 2: Gate hook\n\nFiles: Create `scripts/gate.sh`\nRisk: risky\nDo the thing.\n\n## Appendix\n\nappendix-text\n'
} > "$P1"
out=$("$TB" "$P1" 2 2>/dev/null); code=$?
# bug caught: plan-v1 layout (no Steps) prints nothing or runs past the "## " heading
if [ "$code" -eq 0 ] && printf '%s' "$out" | grep -q 'Do the thing' && printf '%s' "$out" | grep -q '^Files: Create' \
  && ! printf '%s' "$out" | grep -q 'appendix-text'; then pass 'tb plan-v1 format'; else fail 'tb plan-v1 format' "exit $code, out: $out"; fi

# bug caught: a "git push" line in a step survives
P2="$ETMP/plan-push.md"
printf '### Task 1: P\n\n- [ ] **Step 1: Do**\n\nkeep-me\nrun git push origin x\n' > "$P2"
out=$("$TB" "$P2" 1 2>/dev/null)
if printf '%s' "$out" | grep -q 'keep-me' && ! printf '%s' "$out" | grep -q 'git push'; then pass 'tb drops git push line'; else fail 'tb drops git push line' "out: $out"; fi

# review-package.sh in a temp repo
R="$ETMP/repo"
mkdir -p "$R/sub" "$R/.superpowers/sdd/p" "$R/journal"
(
  cd "$R" && git init -q . \
  && git config user.name t && git config user.email t@example.com \
  && printf 'a\n' > tracked.txt && printf 'b\n' > staged.txt && printf 'c\n' > mod.txt \
  && git add . && git commit -q -m init \
  && printf 'b2\n' >> staged.txt && git add staged.txt \
  && printf 'c2-modified\n' >> mod.txt \
  && printf 'brand-new\n' > "new file.txt" \
  && printf 'journal-secret\n' > .superpowers/sdd/p/progress.md
) >/dev/null 2>&1
before=$(git -C "$R" log --oneline | wc -l | tr -d ' ')
out=$(cd "$R/sub" && "$RP" "$R/journal" 3 2>/dev/null); code=$?
after=$(git -C "$R" log --oneline | wc -l | tr -d ' ')
diff="$R/journal/task-3-review.diff"
# bugs caught: wrong path printed; untracked (even with a space) missing; staged change shown
# (index = accepted work must be excluded); journal files leaked; a commit happened
if [ "$code" -eq 0 ] && [ "$out" = "$diff" ] && [ -f "$diff" ] \
  && grep -q 'c2-modified' "$diff" && grep -q 'brand-new' "$diff" && grep -q 'new file.txt' "$diff" \
  && ! grep -q 'b2' "$diff" && ! grep -q 'journal-secret' "$diff" && ! grep -q 'superpowers' "$diff" \
  && grep -q '|' "$diff" && [ "$before" = "$after" ]; then
  pass 'rp working tree vs index, untracked included'
else
  fail 'rp working tree vs index, untracked included' "exit $code, out: $out, commits $before->$after, diff: $(head -c 300 "$diff" 2>/dev/null)"
fi

# bug caught: script used `git add` without -N (would stage content and hide it from the next diff)
if [ -f "$diff" ] && git -C "$R" diff --cached --name-only | grep -qx 'staged.txt' && ! git -C "$R" diff --cached | grep -q 'brand-new'; then
  pass 'rp stages only intent-to-add'
else
  fail 'rp stages only intent-to-add' "cached: $(git -C "$R" diff --cached --name-only | tr '\n' ' ')"
fi

# bug caught: no untracked files -> script fails (empty ls-files input)
R2="$ETMP/repo2"
mkdir -p "$R2/j"
(cd "$R2" && git init -q . && git config user.name t && git config user.email t@example.com && printf 'x\n' > f && git add f && git commit -q -m i && printf 'y\n' >> f) >/dev/null 2>&1
out=$(cd "$R2" && "$RP" "$R2/j" 1 2>/dev/null); code=$?
if [ "$code" -eq 0 ] && grep -q '^+y' "$R2/j/task-1-review.diff"; then pass 'rp no untracked files'; else fail 'rp no untracked files' "exit $code out: $out"; fi

# bug caught: not a repo / missing journal dir / missing args not rejected
out=$(cd "$ETMP" && "$RP" "$ETMP" 1 2>/dev/null); c1=$?
out2=$(cd "$R" && "$RP" "$R/nojournal" 1 2>/dev/null); c2=$?
out3=$(cd "$R" && "$RP" 2>/dev/null); c3=$?
if [ "$c1" -eq 1 ] && [ "$c2" -eq 1 ] && [ "$c3" -eq 1 ] && [ -z "$out$out2$out3" ]; then pass 'rp errors: exit 1'; else fail 'rp errors: exit 1' "codes $c1 $c2 $c3"; fi

# review-package.sh with task paths: plan/spec files outside the paths must not enter the package
R3="$ETMP/repo3"
mkdir -p "$R3/src dir" "$R3/docs/plans" "$R3/j"
(
  cd "$R3" && git init -q . && git config user.name t && git config user.email t@example.com \
  && printf 'm\n' > "src dir/mod.txt" && git add . && git commit -q -m init \
  && printf 'mod-change\n' >> "src dir/mod.txt" \
  && printf 'task-new\n' > "src dir/new.txt" \
  && printf 'plan-text\n' > docs/plans/plan.md
) >/dev/null 2>&1
out=$(cd "$R3" && "$RP" "$R3/j" 2 "src dir" 2>/dev/null); code=$?
d3="$R3/j/task-2-review.diff"
# bugs caught: untracked plan file leaks into the package; plan marked intent-to-add (stays in
# every later diff); a path with a space not honoured; modified/untracked task files missing
if [ "$code" -eq 0 ] && [ "$out" = "$d3" ] && grep -q 'mod-change' "$d3" && grep -q 'task-new' "$d3" \
  && ! grep -q 'plan-text' "$d3" && ! git -C "$R3" ls-files | grep -q 'plan.md' \
  && ! git -C "$R3" diff --cached --name-only | grep -q 'plan.md'; then
  pass 'rp with paths: only task files, plan untouched'
else
  fail 'rp with paths: only task files, plan untouched' "exit $code out: $out files: $(git -C "$R3" ls-files | tr '\n' ' ') diff: $(head -c 300 "$d3" 2>/dev/null)"
fi
out=$(cd "$R3" && "$RP" "$R3/j" 4 2>/dev/null); code=$?
# bug caught: no-path call changed behaviour (must still include every untracked file)
if [ "$code" -eq 0 ] && grep -q 'plan-text' "$R3/j/task-4-review.diff"; then pass 'rp without paths: old behaviour'; else fail 'rp without paths: old behaviour' "exit $code"; fi
# bugs caught: a typo'd or empty path gives exit 0 + an empty package (reviewer sees "no changes");
# a tracked file the task deleted is rejected as "not found"
(cd "$R3" && printf 'gone\n' > del.txt && git add del.txt && git commit -q -m d && rm del.txt) >/dev/null 2>&1
out=$(cd "$R3" && "$RP" "$R3/j" 5 "src dri" 2>/dev/null); c1=$?
out2=$(cd "$R3" && "$RP" "$R3/j" 6 "" 2>/dev/null); c2=$?
out3=$(cd "$R3" && "$RP" "$R3/j" 7 del.txt 2>/dev/null); c3=$?
if [ "$c1" -eq 1 ] && [ "$c2" -eq 1 ] && [ -z "$out$out2" ] && [ "$c3" -eq 0 ] && grep -q '^-gone' "$R3/j/task-7-review.diff"; then
  pass 'rp paths: missing/empty rejected, deleted tracked file ok'
else
  fail 'rp paths: missing/empty rejected, deleted tracked file ok' "codes $c1 $c2 $c3"
fi

for f in "$TB" "$RP"; do
  if [ -x "$f" ] && ! grep -v '^[[:space:]]*#' "$f" | grep -Eq "<<-?[[:space:]]*['\"\\\\]?[A-Za-z_]|<<<"; then pass "$(basename "$f") executable, no here-doc"; else fail "$(basename "$f") executable, no here-doc" "missing, not executable or has a here-doc"; fi
done

# SKILL.md: frontmatter, links, key contract strings
SK="$ROOT/skills/execute-plan/SKILL.md"
if [ -f "$SK" ] && head -1 "$SK" | grep -qx -- '---' && grep -q '^name: execute-plan$' "$SK" \
  && grep -q '^description: Use when' "$SK" && grep -q 'dev-flow:implementer' "$SK" && grep -q 'dev-flow:task-reviewer' "$SK" \
  && grep -q 'dev-flow:risk-reviewer' "$SK" && grep -q 'task-brief.sh' "$SK" && grep -q 'review-package.sh' "$SK" \
  && grep -q 'plan-path' "$SK" && grep -q 'HANDOFF' "$SK" && grep -q 'Task N: ' "$SK"; then
  pass 'execute-plan SKILL.md contract'
else
  fail 'execute-plan SKILL.md contract' "missing file or required strings"
fi

# dev-flow skill slimming (v1.2 task 7)
DF="$ROOT/skills/dev-flow"
# bug caught: SKILL.md grows back into a 90-line process manual duplicated in the contract and execute-plan
n=$(wc -l < "$DF/SKILL.md" | tr -d ' ')
if [ "$n" -le 40 ]; then pass 'dev-flow SKILL.md <= 40 lines'; else fail 'dev-flow SKILL.md <= 40 lines' "$n lines"; fi

# bug caught: the removed `Risk:` brief label (hook no longer checks it) lingers in a skill or agent and misleads briefs
hits=$(grep -rn 'Risk:' "$ROOT/skills" "$ROOT/agents" 2>/dev/null | head -3)
if [ -z "$hits" ]; then pass 'no Risk: label wording in skills/agents'; else fail 'no Risk: label wording in skills/agents' "$hits"; fi
# bug caught: "labelled Risk" wording (the brief label is gone) lingers in an agent or skill
hits=$(grep -rn 'labelled Risk' "$ROOT/skills" "$ROOT/agents" 2>/dev/null | head -3)
if [ -z "$hits" ]; then pass 'no "labelled Risk" wording in skills/agents'; else fail 'no "labelled Risk" wording in skills/agents' "$hits"; fi

# bug caught: a routing-table link points to a file that does not exist (dead pointer, e.g. memory.md never created)
bad=""
for l in $(grep -o '](\([^)#]*\.md\))' "$DF/SKILL.md" | sed 's/^](//; s/)$//'); do
  case "$l" in http*) continue ;; esac
  [ -f "$DF/$l" ] || bad="$bad $l"
done
if [ -z "$bad" ]; then pass 'dev-flow SKILL.md relative links resolve'; else fail 'dev-flow SKILL.md relative links resolve' "missing:$bad"; fi

# bug caught: SKILL.md does not route to the new memory.md / plan-close.md
if grep -q '](memory.md)' "$DF/SKILL.md" && grep -q '](plan-close.md)' "$DF/SKILL.md"; then pass 'dev-flow SKILL.md routes to memory.md and plan-close.md'; else fail 'dev-flow SKILL.md routes to memory.md and plan-close.md' "link missing"; fi

# bug caught: plan-close entry format drifts, so decisions.md entries become inconsistent
if grep -qF -- '- YYYY-MM-DD — <decision> — <why> (<plan>-R<n>, <plan>)' "$DF/plan-close.md" 2>/dev/null \
  && grep -q 'Plan <name> closed' "$DF/plan-close.md" 2>/dev/null; then pass 'plan-close.md entry format and closing line'; else fail 'plan-close.md entry format and closing line' "missing"; fi

# bug caught: memory.md lacks the boundary test or the archive-never-delete rule
if grep -q 'second developer' "$DF/memory.md" 2>/dev/null && grep -q 'memory-archive-' "$DF/memory.md" 2>/dev/null && grep -q 'docs/decisions.md' "$DF/memory.md" 2>/dev/null; then pass 'memory.md boundary test and archive rule'; else fail 'memory.md boundary test and archive rule' "missing"; fi

# bug caught: testing skill still says "load it too" (two test skills at once, contradicts the agents)
if ! grep -q 'load it too' "$ROOT/skills/testing/SKILL.md" && grep -q 'exactly one test skill' "$ROOT/skills/testing/SKILL.md"; then pass 'testing SKILL.md loads exactly one test skill'; else fail 'testing SKILL.md loads exactly one test skill' "old wording or missing"; fi

# bug caught: counts recorded in files (they go stale); numbers are chat-only
if ! grep -qi 'record the findings' "$ROOT/skills/testing/SKILL.md" && ! grep -q 'counts per level' "$ROOT/skills/testing/models.md" && grep -q 'chat only' "$ROOT/skills/testing/SKILL.md" && grep -q 'chat only' "$ROOT/skills/testing/models.md"; then pass 'testing skills keep numbers in chat only'; else fail 'testing skills keep numbers in chat only' "counts still recorded"; fi

# bug caught: execute-plan still defers plan close to the dev-flow skill body instead of plan-close.md
if grep -q 'plan-close.md' "$ROOT/skills/execute-plan/SKILL.md"; then pass 'execute-plan points to plan-close.md'; else fail 'execute-plan points to plan-close.md' "no pointer"; fi

# ---- Task 8: bootstrap-project v2 templates and skill ----
BP="$ROOT/skills/bootstrap-project"
B8="$BP/templates"
B8TMP=$(mktemp -d "${TMPDIR:-/tmp}/devflow-b8.XXXXXX") && [ -d "$B8TMP" ] || { echo "mktemp failed"; exit 1; }

# bug caught: a core ask rule (spec 5.3) silently dropped from the template
for r in 'Bash(git commit *)' 'Bash(git push *)' 'Bash(git merge *)' 'Bash(git rebase *)' 'Bash(git tag *)' 'Bash(git reset --hard *)' \
         'Bash(gh pr create *)' 'Bash(gh pr merge *)' 'Bash(gh release *)' 'Bash(ssh *)' 'Bash(scp *)' 'Bash(docker push *)' \
         'Bash(npm publish *)' 'Bash(pnpm publish *)' 'Bash(yarn publish *)' 'Bash(bun publish *)'; do
  if jq -e --arg r "$r" '.permissions.ask | index($r) != null' "$B8/settings.json" >/dev/null 2>&1; then pass "b8 template ask core: $r"; else fail "b8 template ask core: $r" 'missing in permissions.ask'; fi
done
# bug caught: the plugin keys lost
for k in '.extraKnownMarketplaces."dev-flow"' '.enabledPlugins."dev-flow@dev-flow"'; do
  if jq -e "$k != null" "$B8/settings.json" >/dev/null 2>&1; then pass "b8 template key: $k"; else fail "b8 template key: $k" 'missing'; fi
done
# bug caught: stack-specific ask noise for a project that has none (pilot: vercel/fly/terraform/kubectl/...)
for w in vercel fly flyctl terraform kubectl wrangler drizzle-kit './scripts/deploy'; do
  if jq -e --arg w "$w" '[.permissions.ask[] | select(contains($w))] | length == 0' "$B8/settings.json" >/dev/null 2>&1; then pass "b8 template: no $w rule"; else fail "b8 template: no $w rule" 'stack rule in the core'; fi
done
# bug caught: .env reachable through Bash (cat/printenv/env) while Read is denied
for r in 'Bash(cat .env*)' 'Bash(printenv*)' 'Bash(env)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$B8/settings.json" >/dev/null 2>&1; then pass "b8 template deny: $r"; else fail "b8 template deny: $r" 'missing in permissions.deny'; fi
done
# bug caught: redundant bare forms (Bash(cmd *) already matches bare cmd; docs permissions#wildcard-patterns)
for r in 'Bash(git add .)' 'Bash(git add -u)' 'Bash(git add --update)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) == null' "$B8/settings.json" >/dev/null 2>&1; then pass "b8 template deny: no bare $r"; else fail "b8 template deny: no bare $r" 'redundant rule present'; fi
done
# bug caught: the trailing-wildcard forms dropped together with the bare ones
for r in 'Bash(git add . *)' 'Bash(git add -u *)' 'Bash(git add --update *)' 'Bash(git add -A *)' 'Bash(git add --all *)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$B8/settings.json" >/dev/null 2>&1; then pass "b8 template deny: $r"; else fail "b8 template deny: $r" 'missing'; fi
done

# bug caught: STATUS template drifts back to Active-work table / Pending decisions backlog (pilot findings)
heads=$(grep -E '^(#|Updated:)' "$B8/STATUS.md" 2>/dev/null | tr '\n' '|')
want='# Status|Updated: YYYY-MM-DD|## Now|## Next step|## Blockers|## Open questions|'
if [ "$heads" = "$want" ]; then pass 'b8 STATUS template headings exact'; else fail 'b8 STATUS template headings exact' "got: $heads"; fi
if ! grep -qiE 'Active work|Pending decisions' "$B8/STATUS.md" 2>/dev/null; then pass 'b8 STATUS template: no Active work / Pending decisions'; else fail 'b8 STATUS template: no Active work / Pending decisions' 'found'; fi
# bug caught: the fresh template trips the session-start size warning
mkrepo "$B8TMP/st" no yes allow
cp "$B8/STATUS.md" "$B8TMP/st/docs/STATUS.md"
ss_ctx "$B8TMP/st"
ss_has 'b8 ss + STATUS template: no "lines (target" warning' no 'lines (target'

# bug caught: rule example without a valid paths: YAML list is loaded at session start for every file (docs: invalid YAML = no scoping)
RX="$B8/rule-example.md"
if [ -f "$RX" ]; then
  fm=$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1{print}' "$RX")
  if command -v ruby >/dev/null 2>&1; then
    if printf '%s\n' "$fm" | ruby -ryaml -e 'd = YAML.safe_load(STDIN.read); exit((d.is_a?(Hash) && d["paths"].is_a?(Array) && !d["paths"].empty? && d["paths"].all? { |s| s.is_a?(String) }) ? 0 : 1)' 2>/dev/null; then pass 'b8 rule-example: frontmatter paths list (ruby yaml)'; else fail 'b8 rule-example: frontmatter paths list (ruby yaml)' 'not a paths list'; fi
  else
    if printf '%s\n' "$fm" | awk 'NR==1 && $0!="paths:"{exit 1} NR>1 && $0 !~ /^  - /{exit 1} END{exit (NR>1 ? 0 : 1)}'; then pass 'b8 rule-example: frontmatter paths list (awk shape)'; else fail 'b8 rule-example: frontmatter paths list (awk shape)' 'not a paths list'; fi
  fi
  sz=$(wc -c < "$RX" | tr -d ' ')
  if [ "$sz" -le 1536 ]; then pass 'b8 rule-example <= 1.5 KB'; else fail 'b8 rule-example <= 1.5 KB' "$sz bytes"; fi
else
  fail 'b8 rule-example: frontmatter paths list' 'file missing'; fail 'b8 rule-example <= 1.5 KB' 'file missing'
fi

# bug caught: dev-flow.json template drifts from the gate.sh role defaults
DJ="$B8/dev-flow.json"
want='{"models":{"implementer":{"default":"sonnet","allowed":["sonnet","opus"]},"task-reviewer":{"default":"sonnet","allowed":["sonnet","opus"]},"risk-reviewer":{"default":"opus","allowed":["opus"]}}}'
got=$(jq -c . "$DJ" 2>/dev/null)
if [ "$got" = "$want" ]; then pass 'b8 dev-flow.json equals gate defaults'; else fail 'b8 dev-flow.json equals gate defaults' "got: $got"; fi

# bug caught: CLAUDE template keeps "read at session start" (L0 bloat) or loses the Testing section / size cap
CT="$B8/CLAUDE.project.md"
if ! grep -qi 'session start' "$CT"; then pass 'b8 CLAUDE template: no session start line'; else fail 'b8 CLAUDE template: no session start line' 'found'; fi
if ! grep -q 'overrides the plugin' "$CT"; then pass 'b8 CLAUDE template: does not claim to override the plugin'; else fail 'b8 CLAUDE template: does not claim to override the plugin' 'found'; fi
if grep -Eq '^#{2,6}[[:space:]]+Testing[[:space:]]*$' "$CT"; then pass 'b8 CLAUDE template: Testing heading matches session-start regex'; else fail 'b8 CLAUDE template: Testing heading matches session-start regex' 'missing'; fi
if grep -q 'Models per role: `.claude/dev-flow.json`' "$CT"; then pass 'b8 CLAUDE template: models-per-role line'; else fail 'b8 CLAUDE template: models-per-role line' 'missing'; fi
sz=$(wc -c < "$CT" | tr -d ' ')
if [ "$sz" -le 4096 ]; then pass 'b8 CLAUDE template <= 4 KB'; else fail 'b8 CLAUDE template <= 4 KB' "$sz bytes"; fi
# bug caught: a repo with the CLAUDE template gets the bootstrap hint again
mkrepo "$B8TMP/ct" yes no allow
cp "$CT" "$B8TMP/ct/CLAUDE.md"
ss_ctx "$B8TMP/ct"
ss_has 'b8 ss + CLAUDE template: no bootstrap hint' no "$BOOT"

# bug caught: SKILL.md grows past the budget or keeps the removed v1 concepts; migration.md missing
n=$(wc -l < "$BP/SKILL.md" | tr -d ' ')
if [ "$n" -le 80 ]; then pass 'b8 bootstrap SKILL.md <= 80 lines'; else fail 'b8 bootstrap SKILL.md <= 80 lines' "$n lines"; fi
CPD="$ROOT/skills/cleanup-project"
# v1.3 Task 5: migration.md lives in cleanup-project; bootstrap's copy is gone
if [ -f "$CPD/migration.md" ] && [ ! -e "$BP/migration.md" ]; then pass 'b8 migration.md exists in cleanup-project, gone from bootstrap'; else fail 'b8 migration.md exists in cleanup-project, gone from bootstrap' 'wrong place'; fi
if ! grep -qiE 'Active work|Pending decisions|append only|Docs to read at session start|overrides by name|overridable by name' "$BP/SKILL.md" "$CPD/migration.md" 2>/dev/null; then pass 'b8 skill: removed v1 concepts gone'; else fail 'b8 skill: removed v1 concepts gone' 'found'; fi
# v1.3 Task 4: the migration steps move to cleanup-project; bootstrap no longer links migration.md
if ! grep -qF '](migration.md)' "$BP/SKILL.md" && grep -q 'dev-flow.json' "$BP/SKILL.md"; then pass 'b8 SKILL.md has no same-directory migration.md link and still mentions dev-flow.json'; else fail 'b8 SKILL.md has no same-directory migration.md link and still mentions dev-flow.json' 'migration.md linked or dev-flow.json missing'; fi
# bug caught: dead relative links
for f in "$BP/SKILL.md" "$CPD/migration.md" "$CPD/SKILL.md"; do
  bad=""
  for l in $(grep -o '](\([^)#]*\.\(md\|json\)\)[^)]*)' "$f" 2>/dev/null | sed 's/^](//; s/)$//; s/#.*//'); do
    case "$l" in http*) continue ;; esac
    [ -f "$(dirname "$f")/$l" ] || bad="$bad $l"
  done
  if [ -z "$bad" ] && [ -f "$f" ]; then pass "b8 relative links resolve: $(basename "$f")"; else fail "b8 relative links resolve: $(basename "$f")" "missing:$bad"; fi
done

rm -rf "$B8TMP"


# ---- v1.3 Task 3: settings template secrets ----
T3TPL="$ROOT/skills/bootstrap-project/templates/settings.json"
# bug caught: the template no longer parses after the edit (every rule silently lost)
if jq -e . "$T3TPL" >/dev/null 2>&1; then pass 'v13t3 template parses'; else fail 'v13t3 template parses' "jq failed on $T3TPL"; fi
# bug caught: .env in a subfolder or in the main checkout (seen from a worktree) stays readable (spec 5.4 finding 8)
for r in 'Read(//**/.env)' 'Read(//**/.env.*)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$T3TPL" >/dev/null 2>&1; then pass "v13t3 template deny: $r"; else fail "v13t3 template deny: $r" 'missing in permissions.deny'; fi
done
# bug caught: the old cwd-only form left next to the new one (people read it as the protection)
if jq -e '[.permissions.deny[] | select(startswith("Read(./.env"))] | length == 0' "$T3TPL" >/dev/null 2>&1; then pass 'v13t3 template deny: no Read(./.env...) entry'; else fail 'v13t3 template deny: no Read(./.env...) entry' 'old form present'; fi
# bug caught: empty attribution forced on every project (spec 5.2: default = Claude Code's own)
if jq -e 'has("attribution") | not' "$T3TPL" >/dev/null 2>&1; then pass 'v13t3 template: no attribution key'; else fail 'v13t3 template: no attribution key' 'present'; fi
# bug caught: a stack rule (wrangler .dev.vars) leaks into the core template
if jq -e '[.permissions.deny[] | select(contains(".dev.vars"))] | length == 0' "$T3TPL" >/dev/null 2>&1; then pass 'v13t3 template: no .dev.vars rule in the core'; else fail 'v13t3 template: no .dev.vars rule in the core' 'stack rule in the core'; fi

# ---- Task 9: plugin repo housekeeping and docs ----

# bug caught: version not bumped (installs keep the old cache) or description keeps the removed Risk label
PJ="$ROOT/.claude-plugin/plugin.json"
if jq -e . "$PJ" >/dev/null 2>&1; then pass 't9 plugin.json parses'; else fail 't9 plugin.json parses' 'invalid JSON'; fi
v=$(jq -r '.version // empty' "$PJ" 2>/dev/null)
if [ "$v" = 0.3.1 ]; then pass 't9 plugin.json version 0.3.1'; else fail 't9 plugin.json version 0.3.1' "got '$v'"; fi
# bug caught: docs still describe the removed `Risk:` brief label
for f in "$PJ" "$ROOT/README.md"; do
  if ! grep -qiE 'Risk:|risk-label' "$f" 2>/dev/null && [ -f "$f" ]; then pass "t9 no Risk: / risk-label: $(basename "$f")"; else fail "t9 no Risk: / risk-label: $(basename "$f")" 'found or missing'; fi
done
# bug caught: README lacks the gate's fail-open/fail-closed list
if grep -q '^### Failure modes' "$ROOT/README.md" && grep -q 'fail open' "$ROOT/README.md" && grep -q 'fail closed' "$ROOT/README.md"; then pass 'README lists gate failure modes'; else fail 'README lists gate failure modes' "section missing"; fi
# bug caught: README link to a file that does not exist
bad=""
for l in $(grep -o '](\([^)#]*\))' "$ROOT/README.md" 2>/dev/null | sed 's/^](//; s/)$//'); do
  case "$l" in http*|mailto:*|'') continue ;; esac
  [ -e "$ROOT/$l" ] || bad="$bad $l"
done
if [ -z "$bad" ] && [ -f "$ROOT/README.md" ]; then pass 't9 README relative links resolve'; else fail 't9 README relative links resolve' "missing:$bad"; fi
# bug caught: decisions.md missing or an entry that breaks the plan-close format
DM="$ROOT/docs/decisions.md"
if [ -f "$DM" ]; then pass 't9 decisions.md exists'; else fail 't9 decisions.md exists' 'missing'; fi
cnt=$(grep -c '^- ' "$DM" 2>/dev/null)
badl=$(grep '^- ' "$DM" 2>/dev/null | grep -vE '^- [0-9]{4}-[0-9]{2}-[0-9]{2} — .+ — .+ \(.+\)$')
if [ "${cnt:-0}" -ge 20 ] && [ -z "$badl" ]; then pass "t9 decisions.md entries match format ($cnt)"; else fail 't9 decisions.md entries match format' "entries ${cnt:-0}; bad: $(printf '%s' "$badl" | head -n 2)"; fi
# bug caught: old design docs read as current behaviour
HH='> Historical — current behaviour: README + docs/decisions.md'
for f in design/design-A-minimal design/design-B-team design/design-C-quality design/synthesis design/our-design design/decisions-after-synthesis plans/plan-v1; do
  if head -n 3 "$ROOT/docs/$f.md" 2>/dev/null | grep -qxF "$HH"; then pass "t9 historical header: $f"; else fail "t9 historical header: $f" 'missing in first 3 lines'; fi
done
# bug caught: STATUS drifts from the template headings or grows past the cap
heads=$(grep '^#' "$ROOT/docs/STATUS.md" 2>/dev/null | tr '\n' '|')
if [ "$heads" = '# Status|## Now|## Next step|## Blockers|## Open questions|' ]; then pass 't9 STATUS.md template headings'; else fail 't9 STATUS.md template headings' "got: $heads"; fi
n=$(wc -l < "$ROOT/docs/STATUS.md" 2>/dev/null | tr -d ' ')
if [ "${n:-999}" -le 40 ]; then pass 't9 STATUS.md <= 40 lines'; else fail 't9 STATUS.md <= 40 lines' "$n lines"; fi
ss_ctx "$ROOT"
ss_has 't9 session-start on this repo: no STATUS size warning' no 'lines (target'

# ---- v1.3 Task 1: person-facing labels ----
# label_hits <file-or-text>: prints internal labels found (perl regex from the plan's Global Constraints)
label_hits() {
  if [ -f "$1" ]; then
    perl -ne 'while (/(\bL[0-3]\b|\b[DRF][0-9]+\b|\bRuling\b)/g) { print "$1\n" }' "$1"
  else
    printf '%s\n' "$1" | perl -ne 'while (/(\bL[0-3]\b|\b[DRF][0-9]+\b|\bRuling\b)/g) { print "$1\n" }'
  fi
}
# label_check <name> <file-or-text>: pass when no internal label is present
label_check() {
  hits=$(label_hits "$2" | head -n 3 | tr '\n' ' ')
  if [ -z "$hits" ]; then pass "$1"; else fail "$1" "internal labels found: $hits"; fi
}
# say_blocks <file>: prints the bodies of ```say blocks
say_blocks() {
  perl -ne 'if (/^\s*```say\s*$/) { $in = 1; next } if ($in && /^\s*```\s*$/) { $in = 0; next } print if $in' "$1"
}
# bug caught: label regex too loose (HTML5, L10n, B2B flagged) or too weak (L2, R7 pass)
if [ -n "$(label_hits 'see L2 gate')" ]; then pass 'v13t1 helper: L2 matches'; else fail 'v13t1 helper: L2 matches' 'no match'; fi
if [ -n "$(label_hits 'Ruling R7')" ]; then pass 'v13t1 helper: Ruling R7 matches'; else fail 'v13t1 helper: Ruling R7 matches' 'no match'; fi
if [ -z "$(label_hits 'HTML5 L10n, B2B')" ]; then pass 'v13t1 helper: HTML5 L10n B2B do not match'; else fail 'v13t1 helper: HTML5 L10n B2B do not match' 'false positive'; fi
# bug caught: say_blocks reads the wrong fence, so labels in person-facing examples go unchecked
LT="$ETMP/v13t1"; mkdir -p "$LT" && [ -d "$LT" ] || { echo "mkdir failed"; exit 1; }
printf '```say\nsee L1 here\n```\n' > "$LT/say.md"
printf '```text\nsee L1 here\n```\n' > "$LT/text.md"
if [ -n "$(label_hits "$(say_blocks "$LT/say.md")")" ]; then pass 'v13t1 helper: L1 in say block matches'; else fail 'v13t1 helper: L1 in say block matches' 'no match'; fi
if [ -z "$(label_hits "$(say_blocks "$LT/text.md")")" ]; then pass 'v13t1 helper: L1 in text block ignored'; else fail 'v13t1 helper: L1 in text block ignored' 'false positive'; fi
rm -rf "$LT"
# bug caught: internal labels leak into files the person reads (templates)
for f in "$ROOT"/skills/bootstrap-project/templates/*; do
  [ -f "$f" ] && label_check "v13t1 no labels in template $(basename "$f")" "$f"
done
# bug caught: internal labels inside person-facing say blocks anywhere in skills
for f in $(find "$ROOT/skills" -name '*.md' | sort); do
  sb=$(say_blocks "$f")
  [ -n "$sb" ] && label_check "v13t1 say blocks of ${f#$ROOT/}" "$sb"
done
# bug caught: talk rules missing, too long, or not linked from the skills that talk to the person
TK="$ROOT/skills/dev-flow/talk.md"
if [ -f "$TK" ]; then pass 'v13t1 talk.md exists'; else fail 'v13t1 talk.md exists' 'missing'; fi
n=$(wc -l < "$TK" 2>/dev/null | tr -d ' ')
if [ "${n:-999}" -le 25 ]; then pass 'v13t1 talk.md <= 25 lines'; else fail 'v13t1 talk.md <= 25 lines' "${n:-missing} lines"; fi
if grep -q 'info string .say.' "$TK" 2>/dev/null; then pass 'v13t1 talk.md explains say blocks'; else fail 'v13t1 talk.md explains say blocks' 'no say mention'; fi
for f in skills/dev-flow/SKILL.md skills/dev-flow/report.md skills/execute-plan/SKILL.md skills/dev-flow/plan-close.md; do
  if grep -q 'talk\.md' "$ROOT/$f" 2>/dev/null; then pass "v13t1 $f links talk.md"; else fail "v13t1 $f links talk.md" 'no link'; fi
done
# bug caught: gates still called L1-L3 in the testing skill, or plain names missing
for f in skills/testing/models.md skills/testing/SKILL.md; do
  if grep -q 'complexity check' "$ROOT/$f" && grep -q 'mutation testing' "$ROOT/$f"; then pass "v13t1 $f has plain gate names"; else fail "v13t1 $f has plain gate names" 'missing complexity check / mutation testing'; fi
  if grep -qE '\bL[1-3]\b' "$ROOT/$f"; then fail "v13t1 $f has no L1-L3" "$(grep -nE '\bL[1-3]\b' "$ROOT/$f" | head -n 2)"; else pass "v13t1 $f has no L1-L3"; fi
done
# bug caught: template Testing line drifts from the agreed gate wording
if grep -qF -- '- Quality gates: complexity check <limit; baseline file or none> / coverage and duplication check <report or off> / mutation testing <on or off>' "$ROOT/skills/bootstrap-project/templates/CLAUDE.project.md"; then pass 'v13t1 template Quality gates line'; else fail 'v13t1 template Quality gates line' 'differs'; fi


# ---- v1.3 Task 2: session-start merged hints ----
# mkcl <dir> <bytes>: CLAUDE.md with a Testing section, exactly <bytes> bytes
mkcl() { { printf '# P\n\n## Testing\nx\n'; perl -e 'print "a" x 6000'; } | head -c "$2" > "$1/CLAUDE.md"; }
TIDY='dev-flow: project can be tidied ('
# bug caught: the two v1.2 setup lines survive, or an item is missing / out of order
mkrepo "$SSTMP/v3a" yes no none
rm -f "$SSTMP/v3a/CLAUDE.md" "$SSTMP/v3a/.claude/settings.json"
ss_ctx "$SSTMP/v3a"
ss_has 'v13t2 bare repo: one setup line, three items in order' has 'dev-flow: not set up here (missing: Testing section in CLAUDE.md, ask before commit/push, .env read protection) — offer the person the quick setup (/dev-flow:bootstrap-project) in plain words'
ss_has 'v13t2 bare repo: old bootstrap wording gone' no 'run /dev-flow:bootstrap-project'
ss_has 'v13t2 bare repo: no tidy line' no "$TIDY"
# bug caught: a fully set-up project is nagged
mkrepo "$SSTMP/v3b" yes yes allow
ss_ctx "$SSTMP/v3b"
ss_has 'v13t2 set-up project: no setup line' no 'not set up here'
# bug caught (Review Focus 1): a v1.2 project (Read(./.env) only) is not told to re-run, or is told about rules it has
mkrepo "$SSTMP/v3c" yes yes none
printf '{"permissions":{"ask":["Bash(git push *)"],"deny":["Read(./.env)","Read(./.env.*)"]}}' > "$SSTMP/v3c/.claude/settings.json"
ss_ctx "$SSTMP/v3c"
ss_has 'v13t2 v1.2 settings: only .env protection missing' has '(missing: .env read protection)'
# bug caught: size counted in chars, or off by one at the 4 KB boundary
mkrepo "$SSTMP/v3d" yes yes allow
mkcl "$SSTMP/v3d" 4096
ss_ctx "$SSTMP/v3d"
ss_has 'v13t2 CLAUDE.md 4096 bytes: no tidy line' no "$TIDY"
mkcl "$SSTMP/v3d" 4097
ss_ctx "$SSTMP/v3d"
ss_has 'v13t2 CLAUDE.md 4097 bytes: tidy item' has 'CLAUDE.md 5 KB > 4 KB'
perl -CS -Mutf8 -e 'print "# P\n\n## Testing\n", "я" x 2100, "\n"' > "$SSTMP/v3d/CLAUDE.md"
ss_ctx "$SSTMP/v3d"
ss_has 'v13t2 CLAUDE.md Cyrillic 2100 chars (> 4096 bytes): tidy item' has 'CLAUDE.md 5 KB > 4 KB'
# bug caught: old warnings kept next to the merged line, or the merged line splits / reorders
mkrepo "$SSTMP/v3e" no yes allow
i=0; while [ $i -lt 41 ]; do printf 'l%d\n' "$i"; i=$((i+1)); done > "$SSTMP/v3e/docs/STATUS.md"
mkdir -p "$SSTMP/v3e/.superpowers/sdd/x"; printf 'plan closed\n' > "$SSTMP/v3e/.superpowers/sdd/x/progress.md"
ephys=$(cd "$SSTMP/v3e" && pwd -P); eenc=$(printf '%s' "$ephys" | sed 's|[/.]|-|g')
mkdir -p "$SSTMP/v3home/.claude/projects/$eenc/memory"
i=0; while [ $i -lt 21 ]; do printf 'e\n'; i=$((i+1)); done > "$SSTMP/v3home/.claude/projects/$eenc/memory/MEMORY.md"
ss_with "$SSTMP/v3e" HOME="$SSTMP/v3home"
ss_has 'v13t2 merged tidy line: three items in order' has 'dev-flow: project can be tidied (docs/STATUS.md 41 lines > 40, MEMORY.md 21 lines / 1 KB, 1 finished plan journal in .superpowers/sdd) — offer /dev-flow:cleanup-project when the person has time; never start it unasked'
n=$(printf '%s\n' "$SS_CTX" | grep -c '^dev-flow: project can be tidied')
if [ "$n" -eq 1 ]; then pass 'v13t2 merged tidy line: exactly one'; else fail 'v13t2 merged tidy line: exactly one' "found $n"; fi
ss_has 'v13t2 old STATUS warning gone' no 'docs/STATUS.md has'
ss_has 'v13t2 old MEMORY warning gone' no 'MEMORY.md has'
ss_has 'v13t2 old journal warning gone' no 'finished journal not archived'
# bug caught: template-copy line missing, or fires on a real older-layout root STATUS.md (Review Focus 2)
TCL='looks like a leftover template copy — ask the person before deleting'
mkrepo "$SSTMP/v3f" no yes allow
printf 'copy\n' > "$SSTMP/v3f/CLAUDE.project.md"
ss_ctx "$SSTMP/v3f"
ss_has 'v13t2 root CLAUDE.project.md: template-copy line' has "dev-flow: CLAUDE.project.md in the project root $TCL"
printf '# Status\n\n## Now\nreal custom status\n' > "$SSTMP/v3f/STATUS.md"
ss_ctx "$SSTMP/v3f"
ss_has 'v13t2 lone custom root STATUS.md: no template-copy line' no 'STATUS.md in the project root'
printf '## Now\nsomething\n' > "$SSTMP/v3f/docs/STATUS.md"
ss_ctx "$SSTMP/v3f"
ss_has 'v13t2 root STATUS.md + docs/STATUS.md: template-copy line' has "dev-flow: STATUS.md in the project root $TCL"
rm -f "$SSTMP/v3f/docs/STATUS.md"
cp "$ROOT/skills/bootstrap-project/templates/STATUS.md" "$SSTMP/v3f/STATUS.md"
ss_ctx "$SSTMP/v3f"
ss_has 'v13t2 root STATUS.md identical to template, no docs/: template-copy line' has "dev-flow: STATUS.md in the project root $TCL"
# bug caught (task-2 review): plugin root resolved after `cd` -> script started by a relative path misses the template
rel=$(cd "$ROOT" && printf '{"cwd":"%s"}' "$SSTMP/v3f" | env -u CLAUDE_PROJECT_DIR perl -e 'alarm 10; exec @ARGV' bash scripts/session-start.sh 2>/dev/null | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
case "$rel" in *"dev-flow: STATUS.md in the project root $TCL"*) pass 'v13t2 relative script path: template compare still works' ;; *) fail 'v13t2 relative script path: template compare still works' 'template-copy line missing' ;; esac
# bug caught: a non-git directory loses the setup line or fails
mkdir -p "$SSTMP/v3g"
ss_ctx "$SSTMP/v3g"
if [ "$SS_CODE" -eq 0 ]; then pass 'v13t2 no git repo: exit 0'; else fail 'v13t2 no git repo: exit 0' "exit $SS_CODE"; fi
ss_has 'v13t2 no git repo: setup line present' has 'not set up here (missing: Testing section in CLAUDE.md'
# bug caught: every hint on pushes the output over the cap, or leaks internal labels (fixture of "ss all warnings")
ss_with "$SSTMP/all" HOME="$SSTMP/home3" PATH="$SSTMP/ghmany:$PATH"
len=$(printf '%s' "$SS_CTX" | uchars)
if [ "$SS_CODE" -eq 0 ] && [ "$len" -le 3000 ]; then pass 'v13t2 all hints on: <= 3000 chars'; else fail 'v13t2 all hints on: <= 3000 chars' "exit $SS_CODE, length $len"; fi
ss_has 'v13t2 all hints on: setup line survives' has 'dev-flow: not set up here'
label_check 'v13t2 all hints on: no internal labels' "$SS_CTX"

# ---- v1.3 Task 4: quick start ----
BPS="$ROOT/skills/bootstrap-project/SKILL.md"
# bug caught: the quick-start skill grows back into the v1.2 wall of text
n=$(wc -l < "$BPS" | tr -d ' ')
if [ "$n" -le 80 ]; then pass 'v13t4 SKILL.md <= 80 lines'; else fail 'v13t4 SKILL.md <= 80 lines' "$n lines"; fi
# bug caught: no person-facing examples, so the proposal shape is not pinned
nsay=$(grep -cE '^[[:space:]]*```say[[:space:]]*$' "$BPS")
if [ "$nsay" -ge 2 ]; then pass 'v13t4 SKILL.md has >= 2 say blocks'; else fail 'v13t4 SKILL.md has >= 2 say blocks' "$nsay"; fi
# bug caught: the say-block label loop never ran on bootstrap (no real blocks), so labels slip through unseen
sbt=$(say_blocks "$BPS")
if [ -n "$sbt" ]; then pass 'v13t4 say_blocks of SKILL.md is non-empty'; else fail 'v13t4 say_blocks of SKILL.md is non-empty' 'empty'; fi
label_check 'v13t4 say blocks of bootstrap SKILL.md: no internal labels' "$sbt"
# bug caught: required steps or rules dropped in the rewrite
for pat in 'git status --porcelain' '.superpowers/' '.dev.vars'; do
  if grep -qF -- "$pat" "$BPS"; then pass "v13t4 SKILL.md mentions $pat"; else fail "v13t4 SKILL.md mentions $pat" 'missing'; fi
done
# bug caught: the write-only-target-paths rule lost (stray template copies in the project)
if grep -qi 'never write template cop' "$BPS"; then pass 'v13t4 SKILL.md: never write template copies'; else fail 'v13t4 SKILL.md: never write template copies' 'rule missing'; fi
# bug caught: attribution default flips to writing the key (empty strings) instead of omitting it
if grep -qF 'omit the key' "$BPS"; then pass 'v13t4 SKILL.md: attribution default omits the key'; else fail 'v13t4 SKILL.md: attribution default omits the key' 'missing'; fi
# bug caught: re-run overwrites existing settings instead of merging (union)
if grep -qi 'keep every existing key and rule (union)' "$BPS"; then pass 'v13t4 SKILL.md: existing settings merged as union'; else fail 'v13t4 SKILL.md: existing settings merged as union' 'missing'; fi
# bug caught (scenario B): re-run "completes" an existing CLAUDE.md from the template and bumps STATUS date as extras
if grep -qF 'An existing CLAUDE.md is never rewritten from the template (only a missing `## Testing` section is added); STATUS content and date are not setup items.' "$BPS"; then pass 'v13t4 SKILL.md: re-run never completes CLAUDE.md or bumps STATUS'; else fail 'v13t4 SKILL.md: re-run never completes CLAUDE.md or bumps STATUS' 'missing'; fi
# bug caught (scenario A2): the literal ```say fence and marker get printed in the proposal
if grep -qF 'The `say` blocks below are examples of the shape; the fence and the word `say` are never part of the message:' "$BPS"; then pass 'v13t4 SKILL.md: say fence never printed'; else fail 'v13t4 SKILL.md: say fence never printed' 'missing'; fi
# bug caught: bootstrap still links the migration steps that moved to cleanup-project
if ! grep -qF '](migration.md)' "$BPS"; then pass 'v13t4 SKILL.md: no same-directory migration.md link'; else fail 'v13t4 SKILL.md: no same-directory migration.md link' 'linked'; fi
# bug caught: old gate/layer vocabulary leaks back into the description or body
if ! grep -qE 'L1-L3|Rules \(L1\)|v1\.2 layers' "$BPS"; then pass 'v13t4 SKILL.md: old layer vocabulary gone'; else fail 'v13t4 SKILL.md: old layer vocabulary gone' 'found'; fi
# bug caught: attribution written as empty strings by default
if ! grep -qE 'none = empty' "$BPS"; then pass 'v13t4 SKILL.md: no empty-attribution default'; else fail 'v13t4 SKILL.md: no empty-attribution default' 'found'; fi
# bug caught: STATUS template does not say headings are fixed English or the 400-char cap
STT="$ROOT/skills/bootstrap-project/templates/STATUS.md"
if grep -q '400' "$STT" && grep -q 'English' "$STT"; then pass 'v13t4 STATUS template: English headings and 400-char cap'; else fail 'v13t4 STATUS template: English headings and 400-char cap' 'missing'; fi

# ---- v1.3 Task 5: cleanup ----
CPS="$CPD/SKILL.md"; CPM="$CPD/migration.md"; DFS="$ROOT/skills/dev-flow/SKILL.md"
# bug caught: either file missing after the move, or the old copy lingers (two sources of truth)
if [ -f "$CPS" ] && [ -f "$CPM" ] && [ ! -e "$BP/migration.md" ]; then pass 'v13t5 cleanup files exist, old migration.md gone'; else fail 'v13t5 cleanup files exist, old migration.md gone' 'missing or lingering'; fi
# bug caught: the skill grows back into a wall of text
n=$(wc -l < "$CPS" 2>/dev/null | tr -d ' ')
if [ -n "$n" ] && [ "$n" -gt 0 ] && [ "$n" -le 60 ]; then pass 'v13t5 SKILL.md <= 60 lines'; else fail 'v13t5 SKILL.md <= 60 lines' "${n:-0} lines"; fi
# bug caught: no person-facing example, the pick-list shape is not pinned; labels in it unseen
nsay=$(grep -cE '^[[:space:]]*```say[[:space:]]*$' "$CPS" 2>/dev/null)
if [ "${nsay:-0}" -ge 1 ]; then pass 'v13t5 SKILL.md has >= 1 say block'; else fail 'v13t5 SKILL.md has >= 1 say block' "${nsay:-0}"; fi
sbc=$(say_blocks "$CPS" 2>/dev/null)
if [ -n "$sbc" ]; then pass 'v13t5 say_blocks of SKILL.md is non-empty'; else fail 'v13t5 say_blocks of SKILL.md is non-empty' 'empty'; fi
label_check 'v13t5 say blocks of cleanup SKILL.md: no internal labels' "$sbc"
# bug caught: the description loses a trigger (hint, quick-start handover, the word)
if grep -qF 'Use when the person asks to tidy the project («уборка», cleanup), on the session-start "project can be tidied" hint, or when quick start hands over a cleanup item.' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md description pinned'; else fail 'v13t5 SKILL.md description pinned' 'missing'; fi
# bug caught: the literal fence gets printed to the person
if grep -qF 'the fence and the word `say` are never part of the message' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md: say fence never printed'; else fail 'v13t5 SKILL.md: say fence never printed' 'missing'; fi
# bug caught (scenario C re-run): the say fence still printed; both skills must say how to send instead
for f in "$CPS" "$BPS"; do if grep -qF 'never part of the message: send it as plain text, not in a code block.' "$f" 2>/dev/null; then pass "v13t5 plain-text send rule: ${f#$ROOT/}"; else fail "v13t5 plain-text send rule: ${f#$ROOT/}" 'missing'; fi; done
# bug caught (Review Focus 5): "delete old memory" really deletes entries
if grep -qF 'Memory is archived, never deleted, also when the person says "delete".' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md: memory archived even on "delete"'; else fail 'v13t5 SKILL.md: memory archived even on "delete"' 'missing'; fi
# bug caught: removal without a diff and its own "yes"
if grep -qF 'removes or moves text: show the diff, wait for its own "yes"' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md: diff and own yes'; else fail 'v13t5 SKILL.md: diff and own yes' 'missing'; fi
# bug caught: writes happen before the pick
if grep -qF 'nothing written before the pick' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md: nothing written before the pick'; else fail 'v13t5 SKILL.md: nothing written before the pick' 'missing'; fi
# bug caught: a root-level template copy is deleted without asking
if grep -qF 'a stray template copy (root `CLAUDE.project.md`, root `STATUS.md` equal to the template): ask before deleting' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md: template copy asks before deleting'; else fail 'v13t5 SKILL.md: template copy asks before deleting' 'missing'; fi
# bug caught: a root STATUS.md equal to the template is deleted without asking
if grep -qF 'Identical to the template: ask before deleting' "$CPM" 2>/dev/null; then pass 'v13t5 migration.md: template STATUS asks before deleting'; else fail 'v13t5 migration.md: template STATUS asks before deleting' 'missing'; fi
# bug caught: MEMORY.md lines removed before the mv, the mv refused -> index out of sync (scenario C)
if grep -qF 'remove its line from `MEMORY.md` only after the `mv` succeeded' "$CPM" 2>/dev/null; then pass 'v13t5 migration.md: MEMORY.md line removed only after mv'; else fail 'v13t5 migration.md: MEMORY.md line removed only after mv' 'missing'; fi
# bug caught: a journal decision named by its id to the person (scenario C said R2)
if grep -qF 'name each decision by what it says, never by its journal id' "$CPM" 2>/dev/null; then pass 'v13t5 migration.md: decisions named by content'; else fail 'v13t5 migration.md: decisions named by content' 'missing'; fi
# bug caught: SKILL.md carries detail that is not about the picks (vague numbers line, agent-override note)
if ! grep -qE 'No numbers written to files|cannot be overridden by name' "$CPS" 2>/dev/null; then pass 'v13t5 SKILL.md: no off-topic lines'; else fail 'v13t5 SKILL.md: no off-topic lines' 'found'; fi
# bug caught: memory entry marked "already in" for text that only a future step will write (finding 1)
if grep -qF 'exists in the repo now' "$CPM" 2>/dev/null; then pass 'v13t5 migration: already in = exists in the repo now'; else fail 'v13t5 migration: already in = exists in the repo now' 'missing'; fi
# bug caught: a talk-stage rule moves to a path rule that loads too late (finding 2)
if grep -qF 'before any matching file is read' "$CPM" 2>/dev/null; then pass 'v13t5 migration: early rules stay in CLAUDE.md'; else fail 'v13t5 migration: early rules stay in CLAUDE.md' 'missing'; fi
# bug caught: journal Rulings declared promoted without checking (finding 5)
if grep -qF 'each Ruling' "$CPM" 2>/dev/null; then pass 'v13t5 migration: each Ruling checked'; else fail 'v13t5 migration: each Ruling checked' 'missing'; fi
# bug caught: a real root STATUS.md is left behind or deleted instead of offered a move
if grep -qF 'docs/STATUS.md' "$CPM" 2>/dev/null && grep -qiE 'lone root .?STATUS.md' "$CPM" 2>/dev/null; then pass 'v13t5 migration: lone root STATUS.md move offered'; else fail 'v13t5 migration: lone root STATUS.md move offered' 'missing'; fi
# bug caught: shown tables keep internal layer names
if ! grep -E '^\|' "$CPM" 2>/dev/null | grep -qE '\bL[0-3]\b' && [ -f "$CPM" ]; then pass 'v13t5 migration: no L0-L3 labels in shown tables'; else fail 'v13t5 migration: no L0-L3 labels in shown tables' 'found or missing'; fi
# bug caught: routing to cleanup missing in dev-flow
if grep -qF 'cleanup-project' "$DFS" 2>/dev/null; then pass 'v13t5 dev-flow routes to cleanup-project'; else fail 'v13t5 dev-flow routes to cleanup-project' 'missing'; fi
# bug caught: bootstrap names cleanup-project without a link
if grep -qF '../cleanup-project/SKILL.md' "$BPS"; then pass 'v13t5 bootstrap links cleanup-project'; else fail 'v13t5 bootstrap links cleanup-project' 'missing'; fi

# ---- v1.3 Task 6: docs ----
RMD="$ROOT/README.md"
label_check 'v13t6 README: no internal labels' "$RMD"
# bug caught: README never mentions the tidy skill, so nobody finds it
if grep -qF 'cleanup-project' "$RMD" 2>/dev/null; then pass 'v13t6 README names cleanup-project'; else fail 'v13t6 README names cleanup-project' 'missing'; fi
# bug caught: README keeps the v1.2 claim that bootstrap migrates an existing project
if ! grep -qF 'migrates an existing one' "$RMD" 2>/dev/null && grep -qF '## Quick start and cleanup' "$RMD" 2>/dev/null; then pass 'v13t6 README: quick start vs cleanup split'; else fail 'v13t6 README: quick start vs cleanup split' 'old wording or section missing'; fi
# bug caught: README documents the old `./.env` pattern, so the any-depth rule is unknown
if grep -qF 'Read(//**/.env)' "$RMD" 2>/dev/null && ! grep -qF 'Read(./.env)' "$RMD" 2>/dev/null; then pass 'v13t6 README: //**/.env form, no ./.env'; else fail 'v13t6 README: //**/.env form, no ./.env' 'missing or old form present'; fi
# bug caught: the reader assumes .envrc / prod.env are covered
if grep -qF '`.envrc`' "$RMD" 2>/dev/null && grep -qF 'not covered' "$RMD" 2>/dev/null; then pass 'v13t6 README: .envrc not covered'; else fail 'v13t6 README: .envrc not covered' 'missing'; fi
# bug caught: .env.example blocked without the reader knowing why
if grep -qF '`.env.example` is denied too' "$RMD" 2>/dev/null; then pass 'v13t6 README: .env.example denied too'; else fail 'v13t6 README: .env.example denied too' 'missing'; fi
# bug caught: the Read deny is sold as a boundary (cat/head/sed are blocked, grep -r and scripts are not)
if grep -qF '`grep -r`' "$RMD" 2>/dev/null && grep -qF 'guard rails, not a boundary' "$RMD" 2>/dev/null; then pass 'v13t6 README: Read deny is a guard rail'; else fail 'v13t6 README: Read deny is a guard rail' 'missing'; fi
# bug caught: README keeps the layer names instead of plain words
if grep -qiF 'loaded every session' "$RMD" 2>/dev/null && grep -qF 'when you open matching files' "$RMD" 2>/dev/null && grep -qF 'read on demand' "$RMD" 2>/dev/null; then pass 'v13t6 README: context loading in plain words'; else fail 'v13t6 README: context loading in plain words' 'missing'; fi
# bug caught: README quotes the removed v1.2 setup warning
if ! grep -qF 'commit/push/deploy prompts are not configured' "$RMD" 2>/dev/null && grep -qF 'not set up here' "$RMD" 2>/dev/null; then pass 'v13t6 README: new setup line'; else fail 'v13t6 README: new setup line' 'old line or new line missing'; fi
# bug caught: gates named by the old names
if grep -qF 'complexity check' "$RMD" 2>/dev/null && grep -qF 'mutation testing' "$RMD" 2>/dev/null; then pass 'v13t6 README: quality gates by new names'; else fail 'v13t6 README: quality gates by new names' 'missing'; fi
# bug caught: version not bumped (installs keep the cached 0.2.0)
# bug caught: plugin description still says bootstrap migrates
if ! jq -r '.description' "$PJ" 2>/dev/null | grep -qi 'migrat'; then pass 'v13t6 plugin.json description: no migrate'; else fail 'v13t6 plugin.json description: no migrate' 'found'; fi
# bug caught: decisions.md lacks the v1.3 section or leaves v1-R30 unmarked as superseded
DEC="$ROOT/docs/decisions.md"
if grep -qF '## v1.3 (spec decisions and Rulings)' "$DEC" 2>/dev/null && grep -F 'v1-R30' "$DEC" | grep -qF 'superseded by v1.3-R2'; then pass 'v13t6 decisions: v1.3 section, R30 superseded'; else fail 'v13t6 decisions: v1.3 section, R30 superseded' 'missing'; fi
n=$(grep -cE '^- 2026-12-07 .*plan-v1\.3\)$' "$DEC" 2>/dev/null)
if [ "${n:-0}" -ge 6 ]; then pass 'v13t6 decisions: six v1.3 entries'; else fail 'v13t6 decisions: six v1.3 entries' "got ${n:-0}"; fi

# ---- v1.3 final review fixes ----
# bug caught: internal words ("contract", "layer") the id regex misses leak into text the person reads
word_check() {
  if [ -f "$2" ]; then wh=$(perl -ne 'while (/(\bcontract\b|\blayers?\b)/gi) { print "$1 " }' "$2"); else wh=$(printf '%s\n' "$2" | perl -ne 'while (/(\bcontract\b|\blayers?\b)/gi) { print "$1 " }'); fi
  if [ -z "$wh" ]; then pass "$1"; else fail "$1" "internal words found: $wh"; fi
}
if [ -n "$(printf 'the dev-flow contract\n' | perl -ne 'print if /\bcontract\b/i')" ]; then pass 'vfr word_check helper matches contract'; else fail 'vfr word_check helper matches contract' 'no match'; fi
for f in "$ROOT"/skills/bootstrap-project/templates/*; do
  [ -f "$f" ] && word_check "vfr no internal words in template $(basename "$f")" "$f"
done
for f in $(find "$ROOT/skills" -name '*.md' | sort); do
  sb=$(say_blocks "$f")
  [ -n "$sb" ] && word_check "vfr no internal words in say blocks of ${f#$ROOT/}" "$sb"
done
word_check 'vfr README: no internal words' "$ROOT/README.md"
# bug caught: bootstrap Close asks "Commit?" without the full report
if grep -qF '"Commit?" per [report.md](../dev-flow/report.md)' "$BPS"; then pass 'vfr bootstrap close: Commit? per report.md'; else fail 'vfr bootstrap close: Commit? per report.md' 'missing'; fi
# bug caught: docs still say bootstrap does what moved to cleanup
if ! grep -qF 'bootstrap finds a finished journal' "$ROOT/skills/dev-flow/plan-close.md" && ! grep -qF 'Bootstrap inventory' "$ROOT/skills/dev-flow/memory.md"; then pass 'vfr cleanup owns journal/memory inventory'; else fail 'vfr cleanup owns journal/memory inventory' 'bootstrap wording left'; fi
# bug caught: root STATUS.md with real content next to docs/STATUS.md gets "delete?" and old content is lost
if grep -qF 'Root `STATUS.md` with its own content next to `docs/STATUS.md`: merge what is still true into `docs/STATUS.md`' "$ROOT/skills/cleanup-project/migration.md"; then pass 'vfr cleanup: root STATUS with content is merged, not deleted'; else fail 'vfr cleanup: root STATUS with content is merged, not deleted' 'missing'; fi
# bug caught: README overstates the live check (tail/sed were not run live)
if grep -qF 'cat` and `head` checked live' "$ROOT/README.md"; then pass 'vfr README: live check scope exact'; else fail 'vfr README: live check scope exact' 'missing'; fi

# ---- v1.3.1: pilot findings (job-radar-api) ----
CPM="$ROOT/skills/cleanup-project/migration.md"
# bug caught: trimmed STATUS keeps Russian headings, so session-start shows nothing from it
if grep -qF 'even when the old file had headings in another language' "$CPM"; then pass 'v131 cleanup: STATUS headings renamed to English'; else fail 'v131 cleanup: STATUS headings renamed to English' 'missing'; fi
# bug caught: removed STATUS items dumped into a copy of the old file in the repo
if grep -qF 'Never copy the old file into the repo' "$CPM"; then pass 'v131 cleanup: no STATUS archive copy'; else fail 'v131 cleanup: no STATUS archive copy' 'missing'; fi
# bug caught: CLAUDE.md keeps pointing to the superpowers plan runner the gate denies
if grep -qF 'a pointer to `superpowers:subagent-driven-development` or `superpowers:executing-plans`' "$CPM"; then pass 'v131 cleanup: replaced plan runner is differs'; else fail 'v131 cleanup: replaced plan runner is differs' 'missing'; fi
# bug caught: old gate names stay in project text and leak to the person
if grep -qF 'old quality-gate names in project text (`L` plus a digit 1-3)' "$CPM"; then pass 'v131 cleanup: old gate names renamed'; else fail 'v131 cleanup: old gate names renamed' 'missing'; fi
# bug caught: cleanup pick list misses the replaced plan runner / old gate names in CLAUDE.md (the rule sat only in migration.md)
if grep -qF 'project skills and CLAUDE.md text that duplicates or contradicts the plugin (always: the superpowers plan runners, old gate names; see Classify in [migration.md](migration.md));' "$ROOT/skills/cleanup-project/SKILL.md"; then pass 'v131 cleanup step 1: contradictions listed'; else fail 'v131 cleanup step 1: contradictions listed' 'missing'; fi
# bug caught: "fix the headings" on a short STATUS rewrites and trims the whole file
if grep -qF '40 lines or fewer and only the headings are wrong: rename the headings in the diff and change nothing else' "$CPM"; then pass 'v131 cleanup: headings-only fix stays narrow'; else fail 'v131 cleanup: headings-only fix stays narrow' 'missing'; fi
# bug caught: a context-layer L1 renamed to "complexity check"
if grep -qF 'L1 = complexity check, L2 = coverage and duplication check, L3 = mutation testing' "$CPM" && grep -qF 'context layers (L0' "$CPM"; then pass 'v131 cleanup: gate-name mapping explicit, layers separate'; else fail 'v131 cleanup: gate-name mapping explicit, layers separate' 'missing'; fi
# bug caught: quick start trims STATUS inline without reading the cleanup steps
if grep -qF 'runs the matching section of [migration.md](../cleanup-project/migration.md) inline (read it first); STATUS and journals are not listed here' "$ROOT/skills/bootstrap-project/SKILL.md"; then pass 'v131 bootstrap: inline cleanup reads migration.md'; else fail 'v131 bootstrap: inline cleanup reads migration.md' 'missing'; fi

rm -rf "$ETMP"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
