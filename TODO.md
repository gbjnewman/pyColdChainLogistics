# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Production support is version-locked to Transport Drones (Continuous) 2.1.14. PRs #87–#89 implement and validate refrigerated depot storage; PR #92 implements selectable native/cold-chain transit, including native spoil-result handling; PR #93 verifies refused cargo, partial deliveries, rerouting and reservation conservation; PR #94 verifies in-flight save/load and startup-mode changes; PR #95 verifies populated refrigerated depot reload and configuration rediscovery; PR #96 verifies source/destination rate separation, scripted mining and tier rebuilds, force merges, native blueprint/wire restoration and live surface deletion; PR #97 verifies genuine Mk2 construction-robot placement and populated mining, and empty-depot native death; PR #98 verifies engine rotation/flip, live inventory restrictions and declarations, and populated death against ordinary depots; PR #99 verifies circuit-gated delivery and script-created blueprint configuration parity; PR #100 verifies actual player build, mining, rotation/flipping in ordinary and Mk2 supply/request cases in both modes; PR #101 verifies native player settings paste and blueprint tag serialization; PR #102 verifies the upstream blueprint setup callback, engine blueprint ghost restoration and injected companion-creation failure paths in both transit modes; PR #104 verifies source-tier upgrades and downgrades after actual drone pickup, including depot mining/rebuild, cargo and quality conservation, and unchanged pickup-time provenance in native and cold-chain modes. Upstream files remain untouched. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md).

- [ ] Manually validate genuine GUI blueprint selection and native `on_player_setup_blueprint` event dispatch. PR #101 verifies native player settings paste and blueprint tag serialization. PR #102 invokes the registered upstream blueprint setup callback with a real player and blueprint stack, verifies its exact tag payload through engine blueprint build and tagged-ghost revival for ordinary and Mk2 supply/request depots in both transit modes, and injects failures into upstream drone-chest, item-companion and front-pair constructors, including partial item-companion cleanup. The headless fixture invokes the callback directly because it cannot perform GUI selection or dispatch the native setup event. PR #98 confirms Mk2-to-Mk3 placed-item replacement is unavailable for both native machine families; the supply cargo chest alone permits fast replacement, which is not proof of a safe full-depot upgrade. Retain native prototype behaviour; do not introduce automatic tier upgrades as incidental compatibility work. PRs #97–#98 cover Mk2 robot operations, engine orientation and populated death; PRs #100–#102 extend actual player lifecycle, settings and blueprint coverage at ordinary and Mk2 tiers.
- [ ] Finish transit edge-case verification: actual Py cargo and natural-transformation exclusions in transit, prolonged parked holds, failed contextual world-stack placement recovery, and confirm the upstream single-payload/mixed-source contract. These remain release gates; existing successful delivery and refusal tests do not establish these cases.
- [ ] Complete a dedicated performance comparison of ordinary and refrigerated Mk1–Mk3 depots at representative and stress workloads. Record discovery backlog, tracked slots, scheduler work, refresh intervals, transit-wrapper work and profiler/memory results.
- [ ] Review and approve the cooling-unit cost and progression. Eight cooling units per depot is the current proposal, not an approved balance decision.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

