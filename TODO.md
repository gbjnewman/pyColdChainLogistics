# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14. PRs #87–#89 implement and validate refrigerated depot storage; PR #92 implements selectable native/cold-chain transit, including native spoil-result handling; PR #93 verifies refused cargo, partial deliveries, rerouting and reservation conservation; PR #94 verifies in-flight save/load and startup-mode changes; PR #95 verifies populated refrigerated depot reload and configuration rediscovery; PR #96 verifies source/destination rate separation, scripted mining and tier rebuilds, force merges, native blueprint/wire restoration and live surface deletion; PR #97 verifies genuine Mk2 construction-robot placement and populated mining, and empty-depot native death. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md).

- [ ] Finish depot lifecycle coverage: actual player build and mining, automatic fast replacement/upgrade where supported by the native depot prototypes, populated-depot death and failed companion creation, rotation/flipping, and circuit condition/blueprint declaration and filter semantics. PR #97 covers actual robot build/mining at Mk2 and empty-depot death; those checks do not establish every tier, quality or player path.
- [ ] Finish transit edge-case verification: source tier change after pickup, actual Py cargo and natural-transformation exclusions in transit, prolonged parked holds, failed contextual world-stack placement recovery, and confirm the upstream single-payload/mixed-source contract. These remain release gates; existing successful delivery and refusal tests do not establish these cases.
- [ ] Complete a dedicated performance comparison of ordinary and refrigerated Mk1–Mk3 depots at representative and stress workloads. Record discovery backlog, tracked slots, scheduler work, refresh intervals, transit-wrapper work and profiler/memory results.
- [ ] Review and approve the cooling-unit cost and progression. Eight cooling units per depot is the current proposal, not an approved balance decision.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

