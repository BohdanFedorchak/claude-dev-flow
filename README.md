# dev-flow

A Claude Code plugin that adds a development workflow on top of `superpowers`: a PreToolUse gate (subagents stay git read-only, dev-flow agents run on the configured model, memory/plan/journal guards, non-read MCP tools ask), a session-start contract, project permission rules for outward actions (commit, push, deploy) written by a bootstrap skill, and skills for planning, plan execution, review and testing.

What ships: skills `dev-flow`, `execute-plan`, `testing`, `bootstrap-project`; agents `implementer`, `task-reviewer`, `risk-reviewer`; hooks `SessionStart` and `PreToolUse`. Why each decision was made: [docs/decisions.md](docs/decisions.md).

## Install

Requirements: `jq` (the hooks use it). Without `jq` the gate fails open: it prints a warning and only Claude Code's normal permission prompts apply; session-start then prints the contract only. The plugin depends on `superpowers` and `context7` from the `claude-plugins-official` marketplace. Claude Code installs the declared dependencies; if `claude-plugins-official` is not added, install reports them unmet and dev-flow does not load.

```bash
claude plugin marketplace add anthropics/claude-plugins-official   # dependencies come from here
claude plugin marketplace add BohdanFedorchak/claude-dev-flow
claude plugin install dev-flow@dev-flow --scope project
```

No GitHub SSH key? Set `CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1` before these commands: `owner/repo` is cloned over SSH when an SSH probe succeeds, and installs from `/plugin` inside a session and plugin updates do not fall back to HTTPS.

`--scope project` writes `enabledPlugins` to the project's `.claude/settings.json`; commit that file so teammates get the plugin. `bootstrap-project` adds the marketplace entry (`extraKnownMarketplaces`) and the permission rules to the same file; a teammate cloning a bootstrapped project then only needs `claude plugin install`. Install alone adds no commit/push prompts.

Then, in each project, run the `bootstrap-project` skill (`/dev-flow:bootstrap-project`). It analyses the project first (and migrates an existing one: memory, STATUS, CLAUDE.md, journals), then writes the project `CLAUDE.md` (with a Testing section), `docs/STATUS.md`, `.claude/settings.json` and, where it detects them, `.claude/rules/*.md`. **The settings file is what gives you commit/push prompts.**

## Layers

Load only what the moment needs (design: [docs/design/2026-12-04-v1.2-design.md](docs/design/2026-12-04-v1.2-design.md), section 5.1).

- **L0, always:** the project `CLAUDE.md` (≤ 4 KB), `MEMORY.md` (personal only, ≤ 2 KB) and the session-start output (≤ 3000 chars): an 8-line contract, warnings, STATUS `Now` / `Next step` / `Blockers`, git branch, status and worktrees, open PRs.
- **L1, by path:** `.claude/rules/*.md` with `paths:` frontmatter, loaded when a matching file is read. Not re-injected after compaction, so hard rules never live only here.
- **L2, by task:** the skills; `dev-flow` routes to `plan-close.md`, `memory.md`, `review.md`, `report.md`.
- **L3, on demand:** project docs, pointed to from CLAUDE.md, never "read at start".

## Enforced vs advised

| Where | What | Kind |
|---|---|---|
| Plugin hook (`scripts/gate.sh`) | `Agent` with `dev-flow:<role>`: a missing `model` is set to the role default (`updatedInput`); a model outside the role's allowed list is denied | enforced (set / deny) |
| Plugin hook | Subagent Bash is git read-only: allow-list of read subcommands, fail-closed scan of the whole command text (any word `git` followed by a non-read subcommand is denied) | enforced (deny) |
| Plugin hook | `Skill` of `superpowers:subagent-driven-development` or `superpowers:executing-plans`: plans run through `dev-flow:execute-plan` | enforced (deny) |
| Plugin hook | `Write`/`Edit` under `~/.claude/projects/*/memory/` with a line `type: project`: project facts go to the repo | enforced (deny) |
| Plugin hook | `Write` over an existing `.superpowers/sdd/*/progress.md`: the journal is append-only | enforced (deny) |
| Plugin hook | `Write`/`Edit` of a file named in `.superpowers/sdd/*/plan-path`: a plan in execution | enforced (ask) |
| Plugin hook | MCP tools: the tool name's first word get, list, read, search, find, fetch, describe, query or whoami (plus context7 `resolve-library-id` by name) gets no decision; every other tool asks. With `__` in the server name every `__` segment of the tool part must be a read tool | enforced (ask) |
| Project settings from bootstrap (native `permissions`) | `git commit/push/merge/rebase/tag/reset --hard` (also with global options before the subcommand, e.g. `git -C dir push`), `gh pr create/merge`, `gh release`, `ssh`, `scp`, `docker push`, publish for the detected package manager; `ask` rules for detected stack tools only (wrangler, vercel, fly, terraform, kubectl, drizzle-kit; also `<pm> <tool> …` and `<pm> run <script>`) | enforced (ask) |
| Project settings | `git add -A`, `--all`, `.`, `-u`, `--update` (also as `git -C <dir> add ...`); Read of `.env`, `.env.*`; `cat .env*`, `printenv*`, `env` | enforced (deny) |
| Skills and session-start contract | explicit "yes" before implementing; approval of each outward action, one per question; report before "Commit?"; strict TDD; plan code written by `dev-flow:implementer`; test model and levels; review rules; context7 for APIs; secrets never in chat or git; STATUS/MEMORY/journal hygiene (warnings only) | advised only |

Without the project settings there is **no commit/push prompt**: plugins cannot ship `permissions`. Session-start warns (`commit/push/deploy prompts are not configured in .claude/settings.json - run /dev-flow:bootstrap-project`) when `.claude/settings.json` is absent or has no `Bash(git push` rule in `permissions.ask` or `deny`.

Hooks and native rules run inside Claude Code only. Branch protection and CI on the remote are the backstop.

## Agents and models

`execute-plan` dispatches `dev-flow:implementer` (TDD, never commits, stays in the brief's files) and `dev-flow:task-reviewer` (read-only, blind review of a diff against its brief); risky tasks add `dev-flow:risk-reviewer` (security and database, read-only). Risk tiers `small | ordinary | risky` are a plan concept: small tasks are done by the main session, risky ones run on `opus`. Other `subagent_type` values (Explore, general-purpose, fork, other plugins) get no decision.

Models per role come from the optional `.claude/dev-flow.json`; a role's entry is used only when valid as a whole (`allowed` a non-empty array of strings that holds `default`), else the built-in values apply. These are the defaults:

```json
{ "models": {
    "implementer":   { "default": "sonnet", "allowed": ["sonnet", "opus"] },
    "task-reviewer": { "default": "sonnet", "allowed": ["sonnet", "opus"] },
    "risk-reviewer": { "default": "opus",   "allowed": ["opus"] } } }
```

## What a project can override

Models per role in `.claude/dev-flow.json`, and instructions through the project `CLAUDE.md` and `.claude/rules/`. Agents are not overridable by name: a project `.claude/agents/implementer.md` is a different agent, and the gate matches only `dev-flow:<role>`. Everything else in the contract is the plugin's floor: the project may tighten it, never loosen it.

## Releasing

Bump `version` in `.claude-plugin/plugin.json` whenever skills, scripts, agents or hooks change; otherwise installs keep the cached old copy. Users get a new version with `/plugin update`. Session-start does not check dev-flow's own version; it only warns when the installed `superpowers` differs from the version dev-flow was tested with (`TESTED_SP` in `scripts/session-start.sh`).

## Known limitations

### Failure modes

What the gate (`scripts/gate.sh`) does when something is missing or broken:

- No `jq`: fail open, a warning on stderr, normal permission prompts.
- Invalid hook input JSON, or an unknown tool: no decision (normal prompts apply).
- Broken or invalid `.claude/dev-flow.json`, or an invalid role entry: that role's built-in defaults.
- Subagent git scan: fail closed (deny). Non-read MCP tool (also an unknown verb): fail closed (ask).
- Memory, plan and journal guards: no `file_path` → no decision; empty `HOME` skips only the memory guard; a relative path with no cwd falls back to `CLAUDE_PROJECT_DIR`, and with neither → no decision.

### Gaps

The subagent git gate is a guard for an honest agent, not a sandbox.

- Gaps: `git log/diff/show --output=<file>` writes a file; `git grep -O` opens a pager/editor; `git -c core.fsmonitor=<cmd>` (also `core.pager`, `diff.external`) can run a command. Same class as plain Bash.
- Known false positives (denied for subagents although harmless): `grep "git push" …` and any other command text with the word `git` before a non-read subcommand, `ls .git`, `cat x.git`, URLs ending in `.git`, `git --bare log`, `git --no-optional-locks status`, a subagent's `git init`.
- Native `permissions` rules are not a security boundary (Claude Code docs): `env git push` is not matched. Obfuscated spellings (`g\it`, `g''it`) and git run indirectly (scripts, `make`, git hooks) are not matched by the rules or the gate.
- The `git * <sub>` rules prompt on some harmless commands (`git log --grep push`); `git tag -l` prompts.
- The MCP gate judges the tool name's first word only: a write tool starting with a read verb passes (`get_or_create_*`, a `query` tool that runs write SQL); read tools with other verbs (`show_*`, `view_*`) and servers with `__` in the name get a harmless prompt.
- The `git add` deny covers `git -C <dir> add -A` but not other global options before `add` (`git -c x add -A`).
- `Read(./.env)` blocks Claude's Read tool, not `cat .env` via Bash (that has its own deny rule). It also blocks `.env.example`; keep variable names in docs.
- The memory guard passes `type: "project"` (quoted) and an Edit that flips `user` to `project` inside an existing line.
- The session-start settings check reads only `.claude/settings.json`; rules in `settings.local.json` or user settings give a harmless false warning.
