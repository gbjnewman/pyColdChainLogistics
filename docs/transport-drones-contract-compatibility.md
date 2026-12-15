# Transport Drones compatibility layer and contract validation

**Status:** Planned, not implemented. The C1 feasibility investigation is partially complete; its native probe found that Lua function fingerprints cannot certify transitive compatibility. Production support remains locked to Continuous 2.1.14 and 2.1.15. This plan covers future validation and adapter hardening for the released integration documented in the [README's Transport Drones (Continuous) section](../README.md#transport-drones-continuous). Structural checks may improve diagnostics, but they do not supersede the version allowlist. Complete one block per review; no upstream modification, new gameplay or release is authorised by this worklist.

## Objective

Improve adapter isolation and failure diagnostics without assuming that runtime introspection can prove arbitrary upstream compatibility. The current exact-version allowlist remains the production safety boundary. A future version may be accepted only when a documented public API or equivalent authoritative compatibility contract defines the required behaviour and focused native tests verify the integration. Structural matches and function fingerprints alone are not proof of behavioural equivalence.

## Block 1 — Inventory the contract and establish validation limits

- Audit the genuine, checksum-verified 2.1.14 and 2.1.15 release archives, current adapters, entry points and existing tests. The 2.1.15 source graph and native probe are recorded in [the C1 feasibility report](transport-drones-contract-feasibility.md); complete the fresh 2.1.14 side-by-side dependency/source comparison before closing C1.
- Trace the actual callers and downstream helpers of `process_pickup`, `hand_cargo_to`, `on_configuration_changed` and `get_all_drones`, including reservation cleanup, cargo fields, source/target identity, quality, partial/refused delivery, expiry, network/lifecycle behaviour, depot family registration and captured helper dependencies.
- Preserve the PR #120 Factorio-native probe result: `string.dump` omits captured upvalue values, `debug.getupvalue` is unavailable, and stripped dumps remain source-line-sensitive. Function fingerprints cannot certify the transitive behaviour of these seams. Do not continue treating bytecode hashes or function metadata as a viable semantic compatibility gate.
- Evaluate stage-appropriate structural checks for missing settings, prototypes, mappings, library fields and required functions. Treat these as actionable diagnostics only; they cannot approve an unknown upstream version or prove that unchanged interfaces retain their behaviour.
- Identify dependencies that cannot be observed reliably at startup. Use offline source/archive comparison and focused native tests as evidence for each explicitly reviewed release. If no reliable public or authoritative compatibility contract exists, retain the exact-version allowlist.

**Acceptance:** the 2.1.14/2.1.15 source comparison, dependency inventory and native feasibility limitations are recorded; the recommended policy remains the exact-version allowlist. No relaxation of production support is authorised by C1.

## Block 2 — Isolate provider-specific integration

- Keep the existing compatibility/transport-drones-continued directory and make it the sole boundary for private upstream paths, settings, mapping mutations, family registration, runtime wrappers and provider-specific checks. Centralise provider identity and contract definitions where appropriate; keep shared cross-stage definitions stage-safe.
- Give the core preservation code only the minimal depot/cargo capabilities it actually needs, such as storage inventory discovery and transit preservation support. Avoid an abstract framework or speculative support for other forks; a single adapter is sufficient until a second provider is authorised.
- Preserve existing prototype names, startup settings, modes, saved metadata, quality, inventory capacities, lifecycle, wrapper order and return/error behaviour. Keep upstream files untouched, optional dependency absence supported, and existing scheduler unchanged.
- Validate existing contracts before mutating any map or installing wrappers; handle deterministic registration ordering and idempotence. Do not silently omit prototypes or leave partially registered depots.

**Acceptance:** existing integration behaviour and save compatibility are unchanged, dependencies are explicit and isolated, and existing representative tests pass.

## Block 3 — Stage-appropriate structural checks and diagnostics

- Validate required family settings/registration during settings loading, source and final prototype contracts during the appropriate data phases, and runtime mappings, libraries and required function/table shapes before binding adapters in the upstream Lua context. Do not load runtime modules during data stages or access unavailable globals on load. Revalidate at safe load/configuration boundaries without mutating persisted state in `on_load`.
- Validate quality-specific supply/request companion associations, mining/placement identity, registry collisions and inherited inventory behaviour. Permit legitimate changes to capacities and other values intentionally inherited from final prototypes.
- Maintain a small versioned manifest of reviewed upstream release evidence, including archive checksums, source comparison, tested engine/configuration and native CI results. Do not automatically approve a new version or treat a structural manifest match as behavioural compatibility.
- Produce concise, deterministic, actionable errors with a stable diagnostic code, Cold Chain and upstream versions, execution stage, mode where available, exact module/function/table key/prototype, expected versus actual structural value/type, and a safe next action. Distinguish missing, changed, collision, unavailable validation and unsupported-version cases. Preserve original error context and stack where useful; do not mask exceptions or log credentials. Log a one-time success summary identifying the upstream version as explicitly tested. No per-tick logging.
- Example proposed diagnostic (not an existing error): `[PYCC-TD-CONTRACT-FUNCTION] stage=control; upstream=2.1.15; pycc=1.4.1; mode=cold-chain; module=script/transport_drone; symbol=hand_cargo_to; expected_type=function; actual_type=nil; action=use a tested compatible release and report this log with mod versions.` Do not tell players to remove a dependency from a populated save or force compatibility.

**Acceptance:** structural failures identify the exact missing or incompatible contract shape and provide enough context to reproduce and repair it. These checks improve diagnostics only; the exact-version allowlist remains in force. Validation runs only at load/configuration boundaries, not in the tick hot path.

## Block 4 — Focused native tests and CI evidence

- Retain checksum-pinned 2.1.14 and 2.1.15 CI inputs for reproducibility; runtime acceptance is a separate policy. Reuse existing test profiles and generated saves; do not add another routine CI matrix or redundant quality/tier permutations.
- Exercise both genuinely supported releases, missing optional dependency and rejection of an unallowlisted version. Use focused synthetic fixtures for structural failures such as missing/changed functions, mappings, prototypes or registration fields. Do not claim that a fixture with matching visible structure proves an altered transitive dependency or captured upvalue is safe.
- Retain the PR #120 native probe as evidence of the fingerprint limitation; do not duplicate it with a broader bytecode-hash matrix. If a proposed structural check is added, assert its specific diagnostic code and expected/actual shape rather than merely expecting a nonzero exit.
- Verify native and cold-chain mode behaviour via existing dispatch, storage, spoilage/exclusion, reservation/partial-delivery, configuration transition and save/reload coverage. Include a populated-save rejection case before any simulation or unsafe mutation. Keep Full Py/PyHardMode and representative Space Age coverage in existing jobs.
- Assert deterministic structural diagnostics and no new recurring tick handler, scans, scheduler or hot-path work. Run additional manual performance measurements only if implementation changes warrant them.
- Record genuine archive versions/checksums, engine versions and test results; report failed/skipped/unavailable checks. For future upstream releases, compare source contracts offline and run focused native tests before labelling them tested; retain the current CI pins until intentionally updated.

**Acceptance:** meaningful structural positive/negative cases pass, the version gate rejects unallowlisted releases, existing required checks pass on the exact commit, and no steady-state UPS cost is introduced. Tests must not imply that structural checks prove semantic compatibility.

## Block 5 — Reassess version acceptance only with a reliable upstream contract

- Do not replace the runtime exact-version assertions in `settings.lua`, `data.lua`, `compatibility/transport-drones-continued/items.lua` or `prototypes.lua` merely because structural checks pass. Structural presence cannot establish behavioural equivalence for the private integration.
- Reconsider the allowlist only if upstream provides a supported public API/capability contract, or an equivalent authoritative compatibility guarantee, that defines the required depot lifecycle and cargo semantics. Review the exact release source and run focused native tests against that release before adding it to the tested allowlist.
- If no such contract is available, retain the exact-version policy. Structural diagnostics may still explain missing or malformed integration points, but must not silently accept an unknown version, omit depot prototypes or provide an unsafe bypass.
- If a reliable acceptance mechanism is eventually established, audit all duplicate version guards, fixtures, dependency metadata and documentation together. Distinguish releases tested in Factorio from any additional support claimed through an authoritative public contract.
- Keep the current native default and cold-chain mechanics unchanged; no release/version change until separately authorised.

**Acceptance:** a new version is accepted only when its compatibility is supported by an authoritative contract and focused native evidence. Otherwise, the exact-version restriction remains and the blocker is documented.

## Future upstream API (separate investigation)

If HellWatcher offers a supported extension API, evaluate replacing private seams with public depot-variant registration, version/capability discovery and cargo-handling policy or transport-unit registration. Treat refrigerated truck types, dispatch policy and other forks as separate gameplay/integration proposals requiring approval. Do not depend on upstream accepting changes to deliver this plan.
