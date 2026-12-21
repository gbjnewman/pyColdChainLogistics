# Repository instructions

## Project guidance
- Read `SPEC.md` and `TODO.md` before starting work.
- `SPEC.md` is the authoritative source for product requirements and design decisions. `TODO.md` records outstanding work and status.
- Do not duplicate gameplay mechanics, feature requirements or implementation design in this file.

## Work approval
- Inspect the relevant repository files and current implementation before proposing changes.
- Before editing, explain the objective, the files to be changed, the intended changes and why they are necessary. Include any proposed tests or validation separately.
- Wait for the user's explicit approval before making repository changes. Questions, discussion or requests for an assessment are not approval to implement.
- After approval, stay within the approved scope. If additional work appears necessary, stop and ask before expanding scope.
- Do not add or modify tests, or run tests, benchmarks or other validation, unless the user explicitly approves them.

## Engineering conventions
- Prefer the smallest correct implementation. Prefer native Factorio APIs and removing unnecessary code over adding abstractions or frameworks.
- Use Lua 5.2-compatible syntax.
- Use `storage` for persistent runtime state.
- Keep Factorio entry points at the repository root.
- Respect the explicit `.modfiles` packaging allowlist. Keep development tools and test fixtures out of the distributed mod.
- Put player-facing text in locale files.
- Do not introduce features, compatibility work or migration scope that is not required by `SPEC.md` or explicitly approved.

## Reporting and repository operations
- Report exactly what changed and distinguish completed work from proposals.
- Report only checks that were actually run, with their results. Never imply that unrun checks passed.
- Report API limitations and unresolved assumptions; ask the user when a requirement cannot be met as specified.
- Do not merge, publish, change repository settings or modify secrets without explicit approval.
