# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14. PRs #87–#89 implement and validate refrigerated depot storage; PR #92 implements selectable native/cold-chain transit, including native spoil-result handling; PR #93 verifies refused cargo, partial deliveries, rerouting and reservation conservation; PR #94 verifies in-flight save/load and startup-mode changes; PR #95 verifies populated refrigerated depot reload and configuration rediscovery; PR #96 verifies source/destination rate separation, scripted mining and tier rebuilds, force merges, native blueprint/wire restoration and live surface deletion; PR #97 verifies genuine Mk2 construction-robot placement and populated mining, and empty-depot native death; PR #98 verifies engine rotation/flip, live inventory restrictions and declarations, and populated death against ordinary depots; PR #99 verifies circuit-gated delivery and script-created blueprint configuration parity; PR #100 verifies actual player build, mining, rotation/flipping in ordinary and Mk2 supply/request cases in both modes. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md).

- [ ] Finish depot lifecycle coverage: player blueprint setup/copy-paste (including declaration, filter and condition tags); failed companion creation. PR #100 verifies genuine player build, mining and player-associated rotation/flipping, exact cargo conservation and cleanup. PR #99 verifies real blocked/resumed supply and request circuit deliveries and script-created blueprint parity: supply filters/bar restore; ordinary and refrigerated request hidden declarations/stock configuration do not restore via script capture. Player blueprint setup remains necessary to establish native tag handling. PR #98 confirms Mk2-to-Mk3 placed-item replacement is unavailable for both native machine families; the supply cargo chest alone permits fast replacement, which is not proof of a safe full-depot upgrade. Retain native prototype behaviour; do not introduce automatic tier upgrades as incidental compatibility work. PRs #97–#98 cover Mk2 robot operations, engine orientation and populated death, not every tier, quality or player path.
- [ ] Finish transit edge-case verification: source tier change after pickup, actual Py cargo and natural-transformation exclusions in transit, prolonged parked holds, failed contextual world-stack placement recovery, and confirm the upstream single-payload/mixed-source contract. These remain release gates; existing successful delivery and refusal tests do not establish these cases.
- [ ] Complete a dedicated performance comparison of ordinary and refrigerated Mk1–Mk3 depots at representative and stress workloads. Record discovery backlog, tracked slots, scheduler work, refresh intervals, transit-wrapper work and profiler/memory results.
- [ ] Review and approve the cooling-unit cost and progression. Eight cooling units per depot is the current proposal, not an approved balance decision.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

