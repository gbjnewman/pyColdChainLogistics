# Repository instructions

This repository retains the existing `pyColdChainLogistics` mod identity and Mod Portal listing. The redesigned major release is version 2.0.0. Read [SPEC.md](SPEC.md) and [TODO.md](TODO.md) before changes.

The new specification, not the 1.4.1 implementation, defines the product. The old perishable eligibility policy is explicitly reused; other old code, prototypes, research, settings, tests and architecture are not requirements. Do not restore old features to satisfy historical tests.

Non-negotiable: no heat pipes/heat networks; no MK-equivalent preservation ladder; no refrigerated cargo wagons; no Transport Drones integration; no platform-specific freezer facilities or Space Age platform logistics. Portable pods are full-load, one-cargo-type, one-cargo-quality recipes with explicit native rocket weights. Use Factorio's native freshness averaging when compatible stacks merge, and preserve the resulting freshness through transit and unpacking.

Supported environment: Full Py and PyHardMode only. Require `Enable All Feature Flags` >= 1.1.0 and the Factorio `quality` mod. The Space Age DLC is required by Enable All Feature Flags, but the `space-age` mod itself is explicitly unsupported and must remain disabled. Do not implement or claim Space Age platform support.

Work on cohesive blocks. Prove API feasibility before committing to essential mechanics. Prefer native Factorio APIs, deletion and simple designs. Report real engine limitations and ask the maintainer where a requirement cannot be met.

**Migration is deferred.** Do not implement, prototype, test or accommodate old-save migration while building the new system. Complete and verify new 2.0.0 gameplay first. Afterwards, convert clear equivalents, preserve non-equivalent legacy assets where practical, and obtain approval before destructive migration.

Report actual checks and limitations. Do not claim tests passed unless they ran. Do not merge, publish, alter repository settings or change secrets without explicit approval.

Keep Factorio entry points at repository root and use the explicit `.modfiles` allowlist. Add cohesive modules only when needed. Keep all diagnostic mods, tests and development scripts outside the package. Use Lua 5.2 syntax, `storage` for persistent runtime state, and locale files for player-facing text. Run focused checks and inspect actual CI results. Do not treat a skeleton smoke test as gameplay or compatibility verification.
