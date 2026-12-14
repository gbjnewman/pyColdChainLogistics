# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14 and 2.1.15. Refrigerated depot storage, selectable native/cold-chain transit, lifecycle handling and Full Py/PyHardMode cargo compatibility are implemented. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md); completed implementation details are in Git history.

- [ ] Revisit refrigerated depot cooling-unit cost and progression only if player feedback or practical balance measurements identify a problem; the initial eight-unit cost per tier shipped in 1.4.0.

### Deferred investigations — not routine CI or release blockers

- [ ] Genuine GUI blueprint selection and native `on_player_setup_blueprint` event dispatch. Existing tests cover the registered callback payload and engine blueprint build/revival; revisit the GUI path if upstream changes it or a reproducible player issue appears.
- [ ] Prolonged parked holds and failed contextual world-stack placement recovery. Investigate only if reproduced or reported; do not build long-running or failure-injection suites speculatively.
- [ ] Confirm whether upstream 2.1.14 can combine cargo from multiple suppliers in one trip. Add separate source provenance only if the actual dispatch path supports mixed-source batches.
- [ ] Run the existing performance comparisons manually when a scheduler or depot performance change warrants them. They are measurements, not routine release gates.

## 5. Post-release housekeeping

- [ ] Publish the prepared 1.4.0 Mod Portal summary and description using the **Update Mod Portal Information** workflow. The 1.4.0 ZIP and GitHub release are already published; this separate step updates the live listing.

