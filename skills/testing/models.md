# Test models, e2e and quality gates

Single source for `bootstrap-project` and the project's CLAUDE.md «Testing» section. Record the choice there as: model, levels, e2e, gates, commands.

## Presets

| | Pyramid | Trophy |
|---|---|---|
| Shape | many unit, fewer integration, very few e2e | few unit, MOST integration, thin e2e; static checks (types, lint) are the base |
| Unit | every rule and branch of pure logic | only pure logic with real branching (parsing, calculations, state machines) |
| Integration | key seams: repository + DB, one per query shape | main level: use case/endpoint through real wiring (real DB), all variants of a behaviour |
| DB in tests | mocked or in-memory at unit; real at integration | real at integration; never mocked |
| Fits | rich domain logic, many pure rules, slow/expensive infra | CRUD-ish backends, UI apps, thin domain; most bugs live in wiring |
| Cost | fast suite, risk of wiring bugs and mock drift | slower suite (needs DB container), fewer mock-drift bugs |

Choosing: ask the developer one question at a time; recommend with a reason. Rule of thumb: logic-heavy domain -> pyramid; endpoint/UI-heavy with thin logic -> trophy. Rule 1 of SKILL.md is applied per model: pyramid puts variants in unit, trophy puts them in integration.

## Analysing an existing project

Collect: test levels and file naming (`*.test.ts`, `*.int.test.ts`), runners and commands, real vs mocked DB, e2e presence, support/helpers folder, test and skipped counts, CI steps. Present the verdict with numbers in chat only, name the closest preset, record model, levels, e2e, gates and commands (never counts), then follow it. Disagreements with the model go to `docs/STATUS.md` «Open questions», not into the current task.

## e2e (part of the model choice)

Thin smoke: 3-5 critical user flows (login, the main create-and-see flow, payment-like flow) run before deploy. Answer is yes / no / later; record it. Variants, edge cases and error tables never go to e2e.

## Quality gates

Chosen at bootstrap or analysis, recorded next to the model: complexity check, coverage and duplication check, mutation testing.

- **Complexity check - always in CI, blocking.** Function complexity (ESLint `complexity` or equivalent), limit ~10-15. Existing project: ratchet baseline (record current violations, forbid new ones, shrink over time) instead of a big-bang fix.
- **Coverage and duplication check - report only.** Coverage and duplication (jscpd) are run by implementer/reviewer as information. No percentage threshold: chasing a number produces checkbox tests. The DRY rule decides: one decision in one place; merge places that change for the same reason; similar code that changes for different reasons is not duplication; unsure -> rule of three.
- **Mutation testing - on demand.** Run mutation testing with Stryker (incremental, changed files only) for risky/domain tasks at final review. A surviving mutant is fixed with a test or justified in writing (equivalent mutant). The manual "break the code" probe in SKILL.md comes first.
