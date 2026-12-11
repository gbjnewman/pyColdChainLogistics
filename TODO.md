# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 4. Transport Drones (Continuous) compatibility

Feasibility verified for 2.1.14 at normal quality. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md) for the evidence, version policy, remaining constraints and acceptance criteria. Production implementation has not started and still requires authorisation.

- [ ] Generate supply/request depot and cargo companion prototypes for Mk1–Mk3.
- [ ] Implement narrowly scoped family adapters without copying or modifying upstream.
- [ ] Track only actual depot cargo inventories through the existing bounded scheduler.
- [ ] Implement recipes, research, costs, icons and localisation.
- [ ] Run dedicated integration tests covering prototype and depot lifecycle, cargo transfer, quality, freshness and save compatibility.
- [ ] Measure bounded scheduler work and equivalent depot workloads.
- [ ] Prepare documentation and release candidate, including supported versions and storage-only refrigeration.

## 5. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

