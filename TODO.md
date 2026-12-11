# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Storage-only production integration for exactly Transport Drones (Continuous) 2.1.14 is implemented in PRs #87–#89. The maintainer has approved extending it to refrigerated transit through a narrow, version-locked runtime compatibility patch in pyColdChainLogistics; upstream source files will not be changed. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md) for the decision register, transit model and acceptance criteria.

- [ ] Inspect and test the actual 2.1.14 dispatch/collection/delivery lifecycle to establish whether elapsed transit time currently advances spoilage for ordinary cargo. Do not assume this from the pickup/delivery serialization alone.
- [ ] Implement per-cargo-batch transit spoilage at the existing pickup and delivery boundaries. Ordinary supply must use normal spoilage; refrigerated supply Mk1/Mk2/Mk3 must use 5x/10x/20x preservation based on the originating supply depot. The receiving depot tier applies only after delivery.
- [ ] Test source/destination tier combinations, source-tier changes after pickup, mixed-source cargo if supported by the upstream trip model, quality-adjusted spoil lifetimes, cargo expiry/spoil-result handling, Py natural-transformation exclusions and save/load while cargo is in flight.
- [ ] Test save/load with refrigerated supply and request depots containing cargo, verifying companion ownership and scheduler rediscovery after reload.
- [ ] Complete the depot lifecycle regression matrix, including actual collection/delivery, mining/replacement, tier transitions and remaining circuit/blueprint/force/surface cases.
- [ ] Complete a dedicated performance comparison of ordinary and refrigerated Mk1–Mk3 depots at representative and stress workloads. Record discovery backlog, tracked slots, scheduler work, refresh intervals, transit-wrapper work and profiler/memory results.
- [ ] Review and approve the cooling-unit cost and progression. Eight cooling units per depot is the current proposal, not an approved balance decision.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

