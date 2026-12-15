# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14 and 2.1.15. Refrigerated depot storage, selectable native/cold-chain transit, lifecycle handling and Full Py/PyHardMode cargo compatibility are implemented. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md); completed implementation details are in Git history.

- [ ] Revisit refrigerated depot cooling-unit cost and progression only if player feedback or practical balance measurements identify a problem; the initial eight-unit cost per tier shipped in 1.4.0.

### Compatibility layer and startup contract validation — planned (production allowlist unchanged)

The production release-version lock remains in place. Structural checks may provide actionable diagnostics but cannot certify transitive compatibility; reconsider version acceptance only if a reliable public API or equivalent authoritative upstream contract becomes available. See the [staged technical plan](docs/transport-drones-contract-compatibility.md).

- [ ] C1 — Complete the side-by-side 2.1.14/2.1.15 source and dependency comparison, plus the remaining Factorio build/platform observations relevant to any proposed structural checks. PR #120 established that `string.dump` omits captured upvalue values and remains source-line-sensitive even with stripped debug data; function fingerprints cannot certify transitive compatibility. Keep the exact-version allowlist. Structural checks may improve diagnostics, but must not approve unknown versions.
- [ ] C2 — Isolate provider-specific integration behind a minimal compatibility boundary, preserving existing gameplay, saves and scheduler behaviour.
- [ ] C3 — Add stage-appropriate validation and actionable failure diagnostics (exact stage, versions, mode, symbol/key, expected versus actual and remediation).
- [ ] C4 — Add focused positive/negative native tests for structural diagnostics, reuse existing integration coverage and reproducible CI pins, and verify save safety and no recurring UPS overhead.
- [ ] C5 — Reassess version acceptance only if a reliable public API or equivalent authoritative upstream compatibility contract becomes available and focused native tests pass; otherwise retain the exact-version lock. Do not treat structural checks as semantic approval.
- [ ] Evaluate a supported upstream extension API if offered (depot variants, capability discovery and cargo/transport-unit registration); not a dependency of C1–C5. New truck types and support for other forks require separate approval.

### Deferred investigations — not routine CI or release blockers

- [ ] Genuine GUI blueprint selection and native `on_player_setup_blueprint` event dispatch. Existing tests cover the registered callback payload and engine blueprint build/revival; revisit the GUI path if upstream changes it or a reproducible player issue appears.
- [ ] Prolonged parked holds and failed contextual world-stack placement recovery. Investigate only if reproduced or reported; do not build long-running or failure-injection suites speculatively.
- [ ] Confirm whether upstream 2.1.14 can combine cargo from multiple suppliers in one trip. Add separate source provenance only if the actual dispatch path supports mixed-source batches.
- [ ] Run the existing performance comparisons manually when a scheduler or depot performance change warrants them. They are measurements, not routine release gates.

## 5. Building artwork and iconography

Follow [Cold-chain visual identity and in-world badge standard](docs/building-artwork-iconography.md). The new uploaded MK1/MK2/MK3/FREEZER badge family is the approved visual standard; the snowflake is shared across the family and is not exclusive to FREEZER. This remains a visual/readability project only.

- [ ] B — Integrate the approved artwork from `graphics/icons/new-icons/` into the production graphics helper. Replace the previous badge references consistently for item/menu icons and in-world marks; preserve the supplied artwork and retain old files until no production references remain.
- [ ] C — Audit and badge every player-facing cold-chain placeable entity and its associated item/menu icon across supported configurations. Cover storage and logistic chests, PyIndustry buildings, freezer structures, Transport Drones depots, Space Age cargo buildings, AAI Loader integrations, cold-chain-specific inserters, cargo wagons/rolling stock, legacy refrigerators and logistic variants, plus any other cold-chain placeables discovered. Adapt the in-world mark to each equipment/sprite structure; do not badge unrelated vanilla equipment or hidden helper entities.
- [ ] C1 — Resolve any honest badge-mapping gaps found by the audit. In particular, do not label untiered legacy refrigeration as MK1 solely because its default preservation rate matches MK1; record the case for an explicit design decision if none of the supplied badges accurately represents it.
- [ ] D — Verify menu-icon assignment and in-world placement/legibility at actual UI size and normal gameplay zoom across representative sprite families and supported configurations. Prototype checks establish layer presence, not visual quality. Run the required CI matrix on the exact PR commit; do not add gameplay or save-migration test suites for a sprite-only change.

