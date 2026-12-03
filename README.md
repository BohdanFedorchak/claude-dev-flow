# dev-flow

A Claude Code plugin that adds a development workflow on top of `superpowers`: a PreToolUse gate (subagents stay git read-only, the `Risk:` label sets the model, non-read MCP tools ask), a session-start contract, project permission rules for outward actions (commit, push, deploy) written by a bootstrap skill, and skills for risk-labelled planning, review and testing.

What ships: skills `dev-flow`, `testing`, `bootstrap-project`; agent `risk-reviewer` (read-only security/DB reviewer); hooks `SessionStart` and `PreToolUse`.

## Install

Requirements: `jq` (the hooks use it). Without `jq` the gate fails open: it prints a warning and only Claude Code's normal permission prompts apply; session-start then prints the contract only. The plugin depends on `superpowers` and `context7` from the `claude-plugins-official` marketplace. Claude Code installs the declared dependencies; if `claude-plugins-official` is not added, install reports them unmet and dev-flow does not load.

```bash
claude plugin marketplace add anthropics/claude-plugins-official   # dependencies come from here
claude plugin marketplace add BohdanFedorchak/claude-dev-flow
claude plugin install dev-flow@dev-flow --scope project
```

No GitHub SSH key? Set `CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1` before these commands: `owner/repo` is cloned over SSH when an SSH probe succeeds, and installs from `/plugin` inside a session and plugin updates do not fall back to HTTPS.

`--scope project` writes `enabledPlugins` to the project's `.claude/settings.json`; commit that file so teammates get the plugin. `bootstrap-project` adds the marketplace entry (`extraKnownMarketplaces`) and the permission rules to the same file; a teammate cloning a bootstrapped project then only needs `claude plugin install`. Install alone adds no commit/push prompts.

Then, in each project, run the `bootstrap-project` skill (`/dev-flow:bootstrap-project`). It analyses the project first, then writes the project `CLAUDE.md` (with a Testing section), `docs/STATUS.md`, and `.claude/settings.json` from `skills/bootstrap-project/templates/settings.json`. **That settings file is what gives you commit/push prompts** (see below).

## Enforced vs advised

| Where | What | Kind |
|---|---|---|
| Plugin hook (`scripts/gate.sh`) | Agent call must start with `Risk: small\|ordinary\|risky\|none`; the model must match (`ordinary` = sonnet, `risky` = opus, `none` = set explicitly); `small` is refused for subagents | enforced (deny) |
| Plugin hook | Subagent Bash is git read-only: allow-list of read subcommands, fail-closed scan of the whole command text (any word `git` followed by a non-read subcommand is denied) | enforced (deny) |
| Plugin hook | MCP tools: allow-list of read verbs (the tool name's first word is get, list, read, search, find, fetch, describe, query or whoami; plus context7's `resolve-library-id` / `resolve_library_id` by exact name) gets no decision; every other MCP tool asks. A server name with `__` (e.g. `reports__v2`) makes the tool part ambiguous: every `__` segment of the tool part must be a read tool | enforced (ask) |
| Project settings from bootstrap (native `permissions`) | `git commit/push/merge/rebase/tag/reset --hard` (also with global options before the subcommand, e.g. `git -C dir push`), `gh pr create/merge`, `gh release`, package publish, `wrangler deploy/secret`, `docker push`, `terraform apply`, `kubectl apply/delete`, `drizzle-kit push/migrate`, `ssh`, `scp`, and more (full list in the template) | enforced (ask) |
| Project settings | `git add -A`, `git add --all`, `git add .`, `git add -u`, `git add --update`, also as `git -C <dir> add ...` | enforced (deny) |
| Project settings | Read of `.env` and `.env.*` | enforced (deny) |
| Skills and session-start contract | explicit "yes" before implementing; approval of each outward action, one per question; report format before "Commit?"; strict TDD; code written by an implementer subagent; test model and levels; review rules; context7 for APIs; journal and handoff; secrets never in chat or git | advised only |

Without the project settings there is **no commit/push prompt** at all: plugins cannot ship `permissions`, so these rules cannot come from the plugin itself. Session-start prints a warning (`commit/push/deploy prompts are not configured in .claude/settings.json - run /dev-flow:bootstrap-project`) when `.claude/settings.json` is absent or has no `Bash(git push` rule in `permissions.ask` or `deny`.

Hooks and native rules run inside Claude Code only. They do not cover your own terminal or other tools. Branch protection and CI on the remote are the backstop.

## How the project CLAUDE.md overrides the plugin

The session-start contract and the `dev-flow` skill both state it: the project `CLAUDE.md` overrides the plugin's defaults (approvers, language, test model, and so on). Personal settings may tighten the gates, never loosen them.

## Known limitations

The subagent git gate is a guard for an honest agent, not a sandbox.

- Gaps: `git log/diff/show --output=<file>` writes a file; `git grep -O` opens a pager/editor; `git -c core.fsmonitor=<cmd>` (also `core.pager`, `diff.external`) can run a command. Same class as plain Bash.
- False positives (denied for subagents although harmless): `ls .git`, `cat x.git`, URLs ending in `.git`, `git --bare log`, `git --no-optional-locks status`.
- Native `permissions` rules are not a security boundary (Claude Code docs): `env git push` is not matched. They are a prompt, not a lock.
- Obfuscated git spellings (`g\it`, `g''it`, `"g"it`) and git run indirectly (project scripts, `make`, npm scripts, git hooks) are not matched by the native rules or the subagent gate.
- The `git * <sub>` rules prompt on some harmless commands (`git log --grep push`); `git tag -l` prompts, because the rule is `git tag *`.
- The MCP gate judges the tool name's first word only. A write tool whose first word is a read verb passes without a prompt (`get_or_create_*`, a `query` tool that runs write SQL); read tools with other verbs (`show_*`, `view_*`, `check_*`) and tools of servers whose name contains `__` (`mcp__reports__v2__list_items`) get a harmless prompt.
- A `fork` subagent skips the model check (a fork always runs on the parent's model); its brief still needs a valid `Risk:` line.
- The `git add` deny covers `git -C <dir> add -A` (and `--all`, `.`, `-u`, `--update`), but not other global options before `add` (`git -c x add -A`): a deny is a hard block, so it uses the precise `git -C * add` form instead of `git * add`, which would also block e.g. a commit message containing "add .".
- A subagent's `git init` (even in a throwaway temp dir) is denied: the subagent gate allows read subcommands only.
- `Read(./.env)` / `Read(./.env.*)` blocks Claude's Read tool, not `cat .env` via Bash. It also blocks `.env.example` (a deny beats an allow, so the exception cannot be expressed); keep variable names in docs.
- The session-start settings check reads only `.claude/settings.json`. Rules kept in `settings.local.json` or user settings give a harmless false warning.
