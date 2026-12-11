# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production integration for exactly version 2.1.14 is implemented (PR #87); the depot-discovery backlog was changed to a bounded FIFO in PR #88. PR #89 adds combined Full Py and PyHardMode validation, including preservation of real Py spoilable cargo in both depot families. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md) for evidence and remaining acceptance criteria.

- [ ] Test actual supply/request dispatch, collection and delivery with perishable cargo. Verify preservation applies only while cargo is in depot inventories and normal spoilage continues while it is carried or in transit.
- [ ] Test save/load with refrigerated supply and request depots containing cargo, verifying companion ownership and scheduler rediscovery after reload.
- [ ] Complete a dedicated performance comparison of ordinary and refrigerated Mk1–Mk3 depots at representative and stress workloads. Record discovery backlog, tracked slots, scheduler work, refresh intervals and profiler/memory results.
- [ ] Review and approve the cooling-unit cost and progression. Eight cooling units per depot is the current proposal, not an approved balance decision.
- [ ] Complete player-facing and maintainer documentation and prepare the release candidate. Confirm supported-version behaviour, storage-only refrigeration and package contents.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

