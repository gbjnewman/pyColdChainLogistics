# Repository instructions

These instructions apply to the entire `pyColdChainLogistics` repository.

## 1. Project purpose and scope

pyColdChainLogistics is a Factorio 2.1 mod that adds refrigeration and preservation for spoilable items. It supports multiple Factorio and mod-pack configurations, including optional Space Age, Pyanodons and AAI Loaders integrations.

Work on this repository must preserve the mod's existing gameplay, save compatibility, performance characteristics and supported integrations unless the user explicitly approves a change to them.

## 2. Sources of truth and task selection

Before making changes:

1. Read this file.
2. Read the current tracked worklist (`TODO.txt` at present; Priority 0 includes renaming it to `TODO.md`).
3. Read the relevant README, design/handoff documents and existing code.
4. Inspect the current branch, working-tree status and recent changes.
5. Identify the exact task the user has authorised.

Use the following precedence:

1. Explicit decisions and constraints given by the user.
2. The currently authorised task and its acceptance criteria.
3. This file for standing engineering rules.
4. The tracked worklist and relevant project documentation.
5. Existing implementation, tests and established repository conventions.

If these sources conflict, do not silently choose a direction. Explain the conflict and ask for clarification when it materially affects correctness or scope.

The worklist records what is outstanding; it is not blanket permission to execute every task. Work only on the task or block currently authorised.

**Current sequencing decision:** Priority 0 — Repository structural reorganisation in the worklist is the first implementation priority. Complete its six blocks and overall acceptance criteria before beginning other outstanding audit work or Transport Drones compatibility implementation. Do not treat the planning/research work for Transport Drones as authorisation to begin implementation.

## 3. Engineering principles

- Prefer the smallest coherent change that correctly solves the identified problem.
- Understand the existing design before changing it. Trace the relevant code paths, callers, data flow and lifecycle.
- Find and fix root causes. Do not conceal failures with fallbacks, arbitrary retries, weakened assertions, skipped tests or unrelated workarounds.
- Do not introduce abstractions, frameworks, dependencies, registries or layers without a demonstrated need.
- Avoid both oversized catch-all modules and excessive fragmentation into tiny files.
- Keep responsibilities explicit and dependencies understandable.
- Preserve existing behaviour by default. Treat behaviour changes as deliberate product decisions, not incidental consequences of refactoring.
- Do not perform unrelated cleanup or broaden scope while implementing a task.
- Do not claim that a change is simpler, faster, safer or more reliable without evidence appropriate to that claim.

## 4. Factorio-specific constraints

Factorio imposes conventions and lifecycle constraints that take precedence over generic repository preferences.

- Keep required root entry points and conventional paths where Factorio expects them, including `info.json`, `settings.lua`, `data.lua`, `data-final-fixes.lua`, `control.lua`, `locale/` and `migrations/`.
- Respect the separation and load order of settings, data, data-final-fixes and runtime stages.
- A module shared across stages must use only APIs and globals available in every stage that loads it. Do not introduce runtime-only dependencies into data-stage code or data-stage assumptions into runtime code.
- Preserve optional-dependency behaviour: the mod must continue to load and operate when an optional integration is absent.
- Derive compatibility decisions from the final loaded prototypes and the actual supported dependency interfaces; do not assume prototype values from an unmodified base game when other mods can alter them.
- Do not rename or alter existing prototype, item, recipe, technology, setting, migration or other persisted/external identifiers as incidental cleanup.
- Existing misspelled identifiers (including legacy identifiers such as `refrigerater` and `fridge-space-plantform-capacity`) must remain intact unless a separately designed and tested compatibility migration is explicitly authorised.
- Preserve existing saves, inventories, quality, research state, settings, blueprints and migration behaviour.
- Any necessary identifier migration must be explicit, backward-compatible where possible, and tested against representative generated historical saves.
- Do not modify, vendor, fork or patch another mod's implementation when building optional compatibility unless the user explicitly approves that approach.

## 5. Runtime performance and correctness

Performance is a design constraint, not an afterthought.

- Reuse the existing preservation scheduler and executor for new inventory integrations unless evidence demonstrates that they cannot support the requirement.
- Do not add per-tick world scans, inventory scans, duplicate schedulers or unbounded work loops.
- Keep work bounded and account for all relevant inventory slots, chunks and entity classes.
- Avoid retaining transient Factorio object references across save/load boundaries where the existing design uses primitive identifiers and re-resolves objects.
- Preserve lifecycle handling for entity creation, removal, replacement, configuration changes and save/load.
- Do not grant preservation retroactively across an interval in which an item or entity's state was not reliably observed.
- Benchmark suspected performance problems using representative generated workloads. Separate scheduler work, thermal sampling and other costs where possible.
- Do not make hardware-dependent timing assertions in CI unless the test environment explicitly supports them. Prefer deterministic work counts, bounds and regression invariants.
- A structural move or rename must not introduce additional tick handlers, scans, lookups or runtime work.

## 6. Tests and verification

Tests are part of the implementation, not optional documentation.

- Inspect existing tests before changing code and identify the regressions they protect.
- Add or update focused tests for each changed behaviour, lifecycle path, compatibility case or migration.
- Preserve all existing test cases and assertions during refactoring. Record and compare test inventories when splitting or moving suites.
- Never weaken an assertion, reduce coverage, skip a failing test or alter expected results merely to obtain a passing run.
- When a test fails, investigate the failure and fix its root cause. Do not report a workaround as a fix.
- Use generated test worlds, fixtures and historical-save upgrade/reload tests. **Do not use the maintainer's personal Factorio save.**
- Run the narrowest relevant tests during development, then the full supported regression matrix before declaring the task complete.
- The supported matrix includes the applicable base Factorio, Space Age, standalone PyIndustry, Full Py, PyHardMode and AAI Loaders configurations, plus historical migration tests. Use the exact configurations currently defined by the repository and worklist.
- Run prototype audits, result validators and release-package checks where relevant.
- Report the exact commands/configurations run and their actual results. Distinguish passed, failed, skipped and unavailable tests.
- If a test cannot be run locally, state why and arrange or await the appropriate CI evidence. Never imply that an unrun test passed.
- Verify the exact commit under review has passing required checks; results from an earlier commit do not validate later changes.

## 7. Repository organisation and naming

Follow the approved target structure and migration sequence in Priority 0 of the worklist.

The intended responsibilities are:

- `shared/`: code deliberately shared across Factorio execution stages.
- `prototypes/`: data-stage prototype construction and generation.
- `compatibility/`: adaptations for other mods and legacy installations.
- `script/`: runtime-only logic.
- `tests/`: test modules and test support, not standalone fixture mods.
- `test-configs/`: test profiles and scenario configuration.
- `test-fixtures/`: standalone mods and fixtures used by automated tests.
- `scripts/`: developer and CI tooling.
- `.github/`: GitHub-specific configuration and workflows.
- `docs/`: project and integration documentation.

Naming conventions after the approved reorganisation:

- Lua source filenames: kebab-case.
- Python source filenames: snake_case.
- Keep Factorio-required filenames and paths unchanged.
- Keep persisted or externally referenced identifiers unchanged unless a separately approved migration is implemented.

Do not move or rename files solely to make the tree look symmetrical. Update every import, workflow, test configuration, script, documentation link and release rule affected by an authorised move.

## 8. Documentation and worklist discipline

- Keep documentation concise, accurate and written for maintainers and players, not as notes addressed to an AI.
- Update documentation when the implemented behaviour, supported compatibility or developer workflow changes.
- Keep the worklist's existing history and completed items. Do not discard or rewrite unrelated backlog entries.
- Mark a task complete only after its acceptance criteria have been met and the required verification evidence exists.
- Record unresolved limitations honestly.
- Keep handoff documents aligned with the actual repository state, branch and commit. Do not leave stale baseline SHAs or claim planned work is implemented.
- Keep the changelog focused on player-visible changes; do not use it as an internal development diary.

## 9. Git and pull-request workflow

- Start from the latest `main` and create a dedicated task branch.
- Check `git status` before starting. Preserve and do not overwrite unrelated user changes.
- Do not work directly on `main`.
- Keep changes scoped to the authorised task. Prefer one cohesive pull request per logical task or approved block.
- Review the complete diff for accidental changes, generated files, stale paths and unrelated edits before committing.
- Use clear, factual commit and pull-request descriptions.
- Push the task branch and open a pull request against `main` when authorised to prepare the work for review.
- Do not merge pull requests, publish releases, upload to the Mod Portal, change repository settings or alter secrets without explicit user approval.
- Never force-push, reset, clean or discard user work to make a branch or working tree appear tidy. Explain the issue and obtain approval before any destructive action.
- Do not claim a pull request is ready until its exact head commit has the required successful checks and the diff has been reviewed.

## 10. Completion report

At the end of an authorised task, provide a concise but complete report containing:

1. What changed and why.
2. Important files/directories created, moved, renamed, modified or removed.
3. Any decisions or assumptions made, clearly distinguished from verified facts.
4. Tests and validation actually run, including exact configurations and results.
5. CI status for the exact proposed commit.
6. Acceptance criteria satisfied and any that remain incomplete.
7. Known limitations, risks or follow-up work.
8. Commit SHA and pull-request URL, when applicable.

Do not say "complete", "fixed", "verified" or "passed" unless the corresponding evidence supports that statement.
