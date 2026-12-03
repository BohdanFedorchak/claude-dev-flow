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

# run_case <name> <input-json> <expected: none|ask|deny> [reason substring]
run_case() {
  name=$1 input=$2 want=$3 sub=${4:-}
  # perl alarm: a hanging gate fails the case (exit 142) instead of blocking the suite
  out=$(printf '%s' "$input" | perl -e 'alarm 5; exec @ARGV' "$GATE" 2>/dev/null)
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

# agent_case <prompt> <model ("" = field absent)> <subagent_type> <expected> [substring]
agent_case() {
  input=$(jq -c --arg p "$1" --arg m "$2" --arg t "$3" '
    .tool_input.prompt = $p
    | .tool_input.subagent_type = $t
    | if $m == "" then del(.tool_input.model) else .tool_input.model = $m end' "$FIX/agent.json")
  run_case "Agent[$3/${2:-no model}] $(printf '%s' "$1" | tr '\n' '/')" "$input" "$4" "${5:-}"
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

# ---------- Agent: risk label -> model (decisions-after-synthesis §3, Ruling R7) ----------
NO_RISK='brief must start with a `Risk:` line; add `Risk: small|ordinary|risky|none` as the first line and set the model accordingly'
SMALL='small tasks are done by the main session (dev-flow: small-task threshold); use `Risk: none` for service calls'
agent_case 'Implement task 3.' sonnet general-purpose deny "$NO_RISK"
agent_case 'Risk: medium
Implement task 3.' sonnet general-purpose deny "$NO_RISK"
agent_case 'Risk:
Implement.' sonnet general-purpose deny "$NO_RISK"
agent_case 'Risk: small
Rename a variable.' sonnet general-purpose deny "$SMALL"
agent_case 'Risk: ordinary
Implement task 3.' sonnet general-purpose none
# R7: the label must be the first non-empty line
agent_case 'Task 3.
Risk: ordinary — config only
More text.' sonnet general-purpose deny "$NO_RISK"
agent_case 'Context: an earlier brief said
Risk: none
Real brief.' sonnet general-purpose deny "$NO_RISK"
agent_case '

Risk: ordinary — config only
More text.' sonnet general-purpose none
agent_case 'Risk: risky
Quoted context: Risk: none
Risk: none' sonnet general-purpose deny 'Risk: risky requires model: opus (got sonnet)'
agent_case 'Risk: Risky
Implement.' opus general-purpose deny "$NO_RISK"
agent_case '**Risk:** risky
Implement.' opus general-purpose deny "$NO_RISK"
agent_case 'Risk: riskyish
Implement.' opus general-purpose deny "$NO_RISK"
agent_case 'Risk: risky, security
Implement.' opus general-purpose deny "$NO_RISK"
agent_case 'Risk:risky
Implement.' opus general-purpose none
agent_case 'Risk: ordinary
Implement task 3.' opus general-purpose deny 'Risk: ordinary requires model: sonnet (got opus). Raising needs `Risk: risky` + a Ruling in the journal'
agent_case 'Risk: ordinary
Implement task 3.' '' general-purpose deny 'Risk: ordinary requires model: sonnet (got none)'
agent_case 'Risk: risky — security gate
Implement task 2.' opus general-purpose none
agent_case 'Risk: risky
Implement task 2.' sonnet general-purpose deny 'Risk: risky requires model: opus (got sonnet)'
agent_case '  Risk: risky
Implement task 2.' '' general-purpose deny 'Risk: risky requires model: opus (got none)'
agent_case 'Risk: none
Find the docs.' haiku Explore none
agent_case 'Risk: none
Find the docs.' '' Explore deny 'set the model explicitly'
# fork: Risk line still required, model check skipped
agent_case 'Risk: ordinary
Continue the task.' '' fork none
agent_case 'Risk: risky
Continue the task.' sonnet fork none
agent_case 'Continue the task.' '' fork deny "$NO_RISK"
agent_case 'Risk: small
Continue the task.' '' fork deny "$SMALL"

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
if [ -x "$GATE" ] \
  && jq -e '.hooks.PreToolUse | map(select(.hooks[].command == "\"${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh\"") | .matcher) | (any(.[]; . == "Bash|Agent") and any(.[]; . == "mcp__.*"))' "$HJ" >/dev/null 2>&1; then
  pass 'hooks.json wiring'
else
  fail 'hooks.json wiring' "want executable gate.sh and PreToolUse matchers 'Bash|Agent' and 'mcp__.*' -> \"\${CLAUDE_PLUGIN_ROOT}/scripts/gate.sh\""
fi

# ---------- session-start.sh (separate section, own helper) ----------
SS="$ROOT/scripts/session-start.sh"
SSTMP=$(mktemp -d "${TMPDIR:-/tmp}/devflow-ss.XXXXXX")
trap 'rm -rf "$SSTMP"' EXIT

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
  [ "$2" = yes ] && printf '# Status\nNow: task SS-MARKER in progress\n' > "$1/docs/STATUS.md"
  if [ "$3" = yes ]; then printf '# Project\n\n## Testing\nrun pnpm test\n' > "$1/CLAUDE.md"; else printf '# Project\nno tests section\n' > "$1/CLAUDE.md"; fi
  case "$4" in
    allow) printf '{"permissions":{"ask":["Bash(git push:*)"]}}' > "$1/.claude/settings.json" ;;
    deny) printf '{"permissions":{"deny":["Bash(git push *)"]}}' > "$1/.claude/settings.json" ;;
    empty) printf '{"permissions":{"allow":["Bash(ls:*)"]}}' > "$1/.claude/settings.json" ;;
  esac
  (cd "$1" && git add -A && git commit -q -m init) >/dev/null 2>&1
  printf 'x' > "$1/untracked-file.txt"
}

BOOT='run /dev-flow:bootstrap-project'
SETL='commit/push/deploy prompts are not configured in .claude/settings.json'

mkrepo "$SSTMP/full" yes yes allow
ss_ctx "$SSTMP/full"
if [ "$SS_CODE" -eq 0 ]; then pass 'ss full: exit 0'; else fail 'ss full: exit 0' "exit $SS_CODE"; fi
if printf '%s' "$SS_RAW" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' >/dev/null 2>&1; then pass 'ss full: hookEventName'; else fail 'ss full: hookEventName' "raw: $(printf '%s' "$SS_RAW" | head -c 200)"; fi
for s in 'Nothing is implemented without an explicit' 'Strict TDD' 'Risk: small|ordinary|risky|none' 'context7' 'Secrets never go in chat' 'load `dev-flow`' 'The project CLAUDE.md overrides the plugin'; do
  ss_has "ss contract: $s" has "$s"
done
ss_has 'ss full: STATUS included' has 'SS-MARKER'
ss_has 'ss full: STATUS heading is excerpt' has 'docs/STATUS.md (excerpt):'
ss_has 'ss full: STATUS heading has no 30 lines' no 'first 30 lines'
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

# contract wording (I3, minors 4/5)
ss_ctx "$SSTMP/full"
ss_has 'ss contract: report format points at report.md' has 'report format in the dev-flow skill (report.md)'
ss_has 'ss contract: no nonexistent /dev-flow:report command' no '/dev-flow:report'
ss_has 'ss contract: secrets "chat or git" (spec wording)' has 'Secrets never go in chat or git.'
n=$(printf '%s' "$SS_CTX" | grep -c 'overrides')
if [ "$n" -eq 1 ]; then pass 'ss contract: override rule stated once'; else fail 'ss contract: override rule stated once' "found $n lines with 'overrides'"; fi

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
for r in 'Bash(git add -u *)' 'Bash(git add -u)' 'Bash(git add --update *)' 'Bash(git add --update)'; do
  if jq -e --arg r "$r" '.permissions.deny | index($r) != null' "$TPL" >/dev/null 2>&1; then pass "template deny: $r"; else fail "template deny: $r" 'missing in permissions.deny'; fi
done
mkrepo "$SSTMP/tpl" yes yes none
cp "$TPL" "$SSTMP/tpl/.claude/settings.json"
ss_ctx "$SSTMP/tpl"
ss_has 'ss + bootstrap template: no settings line' no "$SETL"

# minor 7: the Active work table is inside the STATUS excerpt session-start prints, and comes
# before the free-text sections (they grow once filled and would push it past 900 chars)
STPL="$ROOT/skills/bootstrap-project/templates/STATUS.md"
ex=$(head -n 30 "$STPL" | cut -c1-120 | head -c 900)
case "$ex" in *'| Branch |'*) pass 'STATUS template: Active work table in excerpt' ;; *) fail 'STATUS template: Active work table in excerpt' 'table header not within the first 30 lines / 900 chars' ;; esac
aw=$(grep -n '^## Active work' "$STPL" | cut -d: -f1); nw=$(grep -n '^## Now' "$STPL" | cut -d: -f1)
if [ -n "$aw" ] && [ -n "$nw" ] && [ "$aw" -lt "$nw" ]; then pass 'STATUS template: Active work before Now'; else fail 'STATUS template: Active work before Now' "Active work at line ${aw:-?}, Now at ${nw:-?}"; fi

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
printf '# Status\nNow: task WT-A-MARKER\n' > "$SSTMP/wtA/docs/STATUS.md"
(cd "$SSTMP/wtA" && git checkout -q -b feat-wt-a) >/dev/null 2>&1
mkdir -p "$SSTMP/wtA/src/deep"
mkrepo "$SSTMP/wtB" yes no none
printf '# Status\nNow: task WT-B-MARKER\n' > "$SSTMP/wtB/docs/STATUS.md"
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
printf 'PLAIN-MARKER\n' > "$SSTMP/plain/docs/STATUS.md"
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

# W3: contract says `small` is for the main session only
ss_ctx "$SSTMP/full"
ss_has 'ss contract: small is main session only' has '`small` is for the main session only'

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
ss_has 'ss huge: contract survives truncation' has 'The project CLAUDE.md overrides the plugin'
ss_has 'ss huge: bootstrap line survives truncation' has "$BOOT"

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

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
