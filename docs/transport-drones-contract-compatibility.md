# Transport Drones compatibility layer and contract validation

**Status:** Planned, not implemented. Current production support remains locked to Continuous 2.1.14 and 2.1.15. This is a successor plan to the released integration described in [transport-drones-continued-compatibility.md](transport-drones-continued-compatibility.md). Its proposed policy supersedes the historical exact-version restriction only after Block 5 passes. Complete one block per review; no upstream modification, new gameplay or release is authorised by this worklist.

## Objective

Keep pyColdChainLogistics independent of any one logistics provider's private internals. Accept an installed Continuous version when the integration contract can be established reliably, rather than rejecting it solely because the release number changed. Retain strict rejection if any required contract has changed or cannot be validated. A structural match is not proof of behavioural equivalence; distinguish contract-accepted versions from versions actually tested in Factorio.

## Block 1 — Inventory the contract and prove validation feasibility

- Audit the genuine, checksum-verified 2.1.14 and 2.1.15 release archives, current adapters, entry points and existing tests. Record required startup family settings, loader paths and ordering, prototype identities and companion maps, callbacks, original functions, indirect helpers, captured state and persisted payload/reservation contracts. Identify dependencies in both native and cold-chain modes, including the configuration-boundary hook in native mode.
- Trace the actual callers and downstream helpers of process_pickup, hand_cargo_to, on_configuration_changed and get_all_drones, including clear_reservations, update_sticker, cargo fields, source/target identity, quality, partial/refused delivery, expiry, and network/lifecycle behaviour. Check the depot family registry and library registration dependencies too.
- In a small native Factorio feasibility probe, establish what function metadata and deterministic fingerprints are available in normal settings/data/control contexts and the actual upstream runtime context. Evaluate string.dump (including build/platform and source-line metadata sensitivity), debug.getinfo for function shape if supported, and stable canonical representations. Do not assume filesystem/source access, arbitrary upvalue inspection or unsafe debug flags. See [Factorio Lua library restrictions](https://lua-api.factorio.com/latest/auxiliary/libraries.html) and [data lifecycle](https://lua-api.factorio.com/latest/auxiliary/data-lifecycle.html).
- Demonstrate identical-contract acceptance and changed-contract rejection, including an unchanged wrapped function with a changed transitive dependency. Establish deterministic behaviour across supported engine builds and multiplayer platforms; compare differing builds where necessary. Do not treat a raw bytecode hash, signature, version number or presence check alone as a semantic guarantee.
- Identify any dependencies that cannot be observed reliably at startup. Use offline archive/source comparisons in CI as additional evidence; these cannot validate an arbitrary installed archive at player startup. If adequate runtime detection is infeasible, retain the version gate for unverifiable cases and document why. No unsafe bypass.

**Acceptance:** documented contract inventory and native feasibility evidence, with limitations and a recommended validation policy; no relaxation of the current allowlist.

## Block 2 — Isolate provider-specific integration

- Keep the existing compatibility/transport-drones-continued directory and make it the sole boundary for private upstream paths, settings, mapping mutations, family registration, runtime wrappers and provider-specific checks. Centralise provider identity and contract definitions where appropriate; keep shared cross-stage definitions stage-safe.
- Give the core preservation code only the minimal depot/cargo capabilities it actually needs, such as storage inventory discovery and transit preservation support. Avoid an abstract framework or speculative support for other forks; a single adapter is sufficient until a second provider is authorised.
- Preserve existing prototype names, startup settings, modes, saved metadata, quality, inventory capacities, lifecycle, wrapper order and return/error behaviour. Keep upstream files untouched, optional dependency absence supported, and existing scheduler unchanged.
- Validate existing contracts before mutating any map or installing wrappers; handle deterministic registration ordering and idempotence. Do not silently omit prototypes or leave partially registered depots.

**Acceptance:** existing integration behaviour and save compatibility are unchanged, dependencies are explicit and isolated, and existing representative tests pass.

## Block 3 — Stage-appropriate contract checks and diagnostics

- Validate the required family settings/registration during settings loading, source and final prototype contracts during the appropriate data phases, and runtime mappings, libraries, function shapes and reliable implementation fingerprints before binding adapters in the upstream Lua context. Do not load runtime modules during data stages or access unavailable globals on load. Revalidate as appropriate on save load and configuration changes before using the integration, without mutating persisted state in on_load.
- Validate quality-specific supply/request companion associations, mining/placement identity, registry collisions and inherited inventory behaviour. Permit legitimate changes to capacities and other values intentionally inherited from final prototypes. Validate transitive dependency contracts identified in Block 1, not merely the four function names.
- Maintain a small versioned manifest of verified contract evidence, with a reproducible generation/review procedure using genuine upstream archives. Do not automatically approve a new fingerprint. Keep mode-specific checks only where safe; shared lifecycle dependencies still apply in both modes.
- Produce concise, deterministic, actionable errors with a stable diagnostic code, Cold Chain and upstream versions, execution stage, mode where available, exact module/function/table key/prototype, expected versus actual value/type/fingerprint (bounded summaries), and a safe next action. Distinguish missing, changed, collision, unavailable validation, and unsupported contract. Preserve original error context and stack where useful; do not mask exceptions or log credentials. Log a one-time success summary including whether the version has been natively tested or is only contract-accepted. No per-tick logging.
- Example proposed diagnostic (not an existing error): `[PYCC-TD-CONTRACT-FUNCTION] stage=control; upstream=2.1.x; pycc=<version>; mode=cold-chain; module=script/transport_drone; symbol=hand_cargo_to; expected=<verified fingerprint>; actual=<observed fingerprint>; action=keep your save backed up, use a tested compatible release, and report this log with mod versions.` Do not tell players to remove a dependency from a populated save or force compatibility.

**Acceptance:** failures name the exact failing contract and provide enough context to reproduce and repair it; validation runs only at load/configuration boundaries, not in the tick hot path.

## Block 4 — Focused native tests and CI evidence

- Retain checksum/pinned versions in CI for reproducibility (2.1.14 and 2.1.15 initially); runtime acceptance is a separate policy. Use the existing test profiles and generated saves; do not add another routine CI matrix or redundant quality/tier permutations.
- Exercise both genuine supported releases, missing optional dependency, and an unchanged contract with an altered version label using a clearly identified synthetic fixture. Separately exercise one representative benign unrelated change and deliberate contract failures: missing/changed function, changed indirect dependency, incompatible depot mapping or prototype/registration, and unavailable validation. Use synthetic fixtures for fault cases; do not redistribute modified upstream source. Require the expected diagnostic code and relevant expected/actual details, not just nonzero exit.
- Verify native and cold-chain mode behaviour via existing dispatch, storage, spoilage/exclusion, reservation/partial-delivery, configuration transition, and save/reload coverage. Include a populated-save rejection case before any simulation or unsafe mutation. Keep Full Py/PyHardMode and representative Space Age coverage in existing jobs.
- Assert deterministic validation and no new recurring tick handler, scans, scheduler, or hot-path work. Run additional manual performance measurements only if implementation changes warrant them.
- Record genuine archive versions/checksums, engine versions and test results; report failed/skipped/unavailable checks. For future upstream releases, compare source contracts offline and run focused native tests before labelling them tested; retain the existing CI pins until intentionally updated.

**Acceptance:** meaningful positive and negative cases pass, diagnostics are asserted, existing required checks pass on the exact commit, and no steady-state UPS cost is introduced.

## Block 5 — Activate contract-based acceptance

- Only after Blocks 1–4 demonstrate adequate detection, replace duplicate exact-version assertions in settings.lua, data.lua, compatibility/transport-drones-continued/items.lua and prototypes.lua with the validated policy; audit data-final-fixes.lua and any dependency metadata, fixtures, scripts and other guards for consistency.
- Allow a different version when all required contracts are verifiably compatible; reject changed or unverifiable contracts regardless of version, with precise diagnostics. No blanket allow-unknown option, silent fallback or removal of depot prototypes. If runtime evidence cannot establish safety for a dependency, keep the conservative version restriction for that case.
- Update README, this plan, the existing integration document and test expectations to distinguish tested releases, contract-accepted releases and rejected contracts. Document troubleshooting and how to review a newly incompatible archive. Keep the current native default and cold-chain mechanics unchanged; no release/version change until separately authorised.

**Acceptance:** compatible version-only updates no longer cause needless failures, incompatible changes stop safely with actionable errors, and the existing integration remains correct. If this cannot be demonstrated, record the blocker and retain the exact-version policy.

## Future upstream API (separate investigation)

If HellWatcher offers a supported extension API, evaluate replacing private seams with public depot-variant registration, version/capability discovery and cargo-handling policy or transport-unit registration. Treat refrigerated truck types, dispatch policy and other forks as separate gameplay/integration proposals requiring approval. Do not depend on upstream accepting changes to deliver this plan.
