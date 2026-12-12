# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14. PRs #87–#89 implement and validate refrigerated depot storage; PR #92 implements selectable native/cold-chain transit, including native spoil-result handling; PR #93 verifies refused cargo, partial deliveries, rerouting and reservation conservation. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md).

- [ ] Verify in-flight save/load and startup-mode transitions. A cold-chain save reloaded in cold-chain mode must retain pickup provenance and freshness; cold-chain to native must finalize accrued cold-chain ageing at the configuration boundary before native transit resumes; native to cold-chain must not retroactively refrigerate cargo already in flight.
- [ ] Test save/load with refrigerated supply and request depots containing cargo, verifying companion ownership and scheduler rediscovery after reload.
- [ ] Complete the depot lifecycle regression matrix, including actual collection/delivery, mining/replacement, tier transitions and remaining circuit/blueprint/force/surface cases.
- [ ] Complete a dedicated performance comparison of ordinary and refrigerated Mk1–Mk3 depots at representative and stress workloads. Record discovery backlog, tracked slots, scheduler work, refresh intervals, transit-wrapper work and profiler/memory results.
- [ ] Review and approve the cooling-unit cost and progression. Eight cooling units per depot is the current proposal, not an approved balance decision.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

