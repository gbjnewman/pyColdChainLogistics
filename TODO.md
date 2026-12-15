# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14 and 2.1.15. Refrigerated depot storage, selectable native/cold-chain transit, lifecycle handling and Full Py/PyHardMode cargo compatibility are implemented. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md); completed implementation details are in Git history.

- [ ] Revisit refrigerated depot cooling-unit cost and progression only if player feedback or practical balance measurements identify a problem; the initial eight-unit cost per tier shipped in 1.4.0.

### Compatibility layer and startup contract validation — planned

Replace the release-version lock only after proving that the actual upstream contracts can be validated safely. See the [staged technical plan](docs/transport-drones-contract-compatibility.md).

- [ ] C1 — Audit private seams and transitive dependencies; prove deterministic function/contract fingerprint feasibility in normal Factorio loading contexts.
- [ ] C2 — Isolate provider-specific integration behind a minimal compatibility boundary, preserving existing gameplay, saves and scheduler behaviour.
- [ ] C3 — Add stage-appropriate validation and actionable failure diagnostics (exact stage, versions, mode, symbol/key, expected versus actual and remediation).
- [ ] C4 — Add focused positive/negative native contract tests, reuse existing integration coverage and reproducible CI pins, and verify save safety and no recurring UPS overhead.
- [ ] C5 — Replace the runtime exact-version lock only after the validation gate passes; retain conservative rejection for unverifiable contracts and document tested versus contract-accepted versions.
- [ ] Evaluate a supported upstream extension API if offered (depot variants, capability discovery and cargo/transport-unit registration); not a dependency of C1–C5. New truck types and support for other forks require separate approval.

### Deferred investigations — not routine CI or release blockers

- [ ] Genuine GUI blueprint selection and native `on_player_setup_blueprint` event dispatch. Existing tests cover the registered callback payload and engine blueprint build/revival; revisit the GUI path if upstream changes it or a reproducible player issue appears.
- [ ] Prolonged parked holds and failed contextual world-stack placement recovery. Investigate only if reproduced or reported; do not build long-running or failure-injection suites speculatively.
- [ ] Confirm whether upstream 2.1.14 can combine cargo from multiple suppliers in one trip. Add separate source provenance only if the actual dispatch path supports mixed-source batches.
- [ ] Run the existing performance comparisons manually when a scheduler or depot performance change warrants them. They are measurements, not routine release gates.

## 5. Building artwork and iconography

- [ ] Create a consistent in-world icon/marking treatment for every placeable building prototype and variant introduced by pyColdChainLogistics. Audit the full set across supported configurations, then add marks to the placed building artwork using the corresponding item/menu icon language as the visual reference. Adapt each mark's size and position to the building's footprint, sprite composition and orientation; keep it legible at normal gameplay zoom and integrated with the artwork without obscuring important details. Distinguish refrigeration from deep freezing (reserve the snowflake for freezing, incorporating Artichorse's icon request), and include tier identification where it materially improves recognition. Check related item/menu and technology icons for consistency. This is an art/readability task only; Artichorse's separate gameplay proposal is not included.
