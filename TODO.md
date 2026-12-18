# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 3. Portable cold-chain containers

The approved direction is reusable portable coolers/freezers, loaded and unloaded automatically by powered buildings. Loaded units travel as ordinary Factorio items; players do not manually manage their internal cargo. The selected technical candidate is an **item-with-inventory** loaded pod, with its actual cargo stacks preserved inside it. See the [portable cold-chain container plan](docs/portable-cold-chain-containers.md) for the architecture, API evidence, constraints and acceptance criteria.

- [ ] P0 — Prove the native item model in Factorio 2.1. Verify nested inventory access, spoilage while packed, quality/spoil metadata, **LuaItem** identity and **item_number** stability while moving through inventories and supported transport, and persistence across save/load. Confirm that a **LuaItem** reference can be held safely in storage. Do not start the production implementation until this passes.
- [ ] P1 — Build the automated packing/unpacking loop. Add a stackable empty shell, an unstackable loaded pod, and inserter-compatible packing and unpacking buildings. Transfer actual stacks into/out of the nested inventory without reconstructing item metadata. Resolve a deterministic automatic batch-sealing rule and safe partial-output behaviour; no manual inventory operation.
- [ ] P2 — Integrate portable charge and preservation with the existing scheduler/executor. Charge pods from the packing building's electric supply; account for reserve depletion by elapsed time; preserve nested cargo only for the powered interval; resume normal spoilage when depleted. Key entries by the pod's unique item number and use a stable **LuaItem** reference, not a slot-bound **LuaItemStack**. Retain the existing bounded slot/chunk budget.
- [ ] P3 — Complete gameplay design after the loop works: eligible-item filtering and Py exclusions, pod capacity and fixed transport weight, cooler versus deep-freezer variants, charge capacity/draw, recipes, technology progression, graphics and localisation. Avoid introducing several tiers before one useful version is balanced.
- [ ] P4 — Verify the complete automated route with generated test worlds: pack mixed cargo, move the pod through representative native logistics, save/reload in transit, preserve while charged, allow spoilage after depletion, and unpack without loss or duplication. Cover quality and meaningful spoil transformations. Use representative Base and relevant Full Py/Space Age profiles, not a Cartesian product. Check deterministic scheduler work bounds; run manual performance comparisons only when warranted.
- [ ] P5 — Sunset the Transport Drones (Continuous) integration after portable containers provide the replacement logistics loop. Audit existing saves and choose a safe migration or legacy-retention policy for refrigerated depots, recipes, settings and runtime state before removing persisted prototypes or compatibility code. Then remove the special transit/depot integration, obsolete CI pins and documentation together. Do not break existing saves or assume Transport Drones' virtual cargo preserves nested item data.

## 4. Transport Drones (Continuous) compatibility

The current released integration remains in the mod during the transition. On 18 December 2026 the maintainer chose to sunset this special integration in favour of portable cold-chain containers carried through ordinary logistics. Do not expand supported versions or continue the superseded compatibility-hardening plan. Keep the current implementation and save behaviour until P5 has a verified retirement/migration path. The [previous compatibility plan](docs/transport-drones-contract-compatibility.md) is retained as historical reference, not an active worklist.

## 5. Building artwork and iconography

Follow [Cold-chain visual identity and in-world badge standard](docs/building-artwork-iconography.md). The new uploaded MK1/MK2/MK3/FREEZER badge family is the approved visual standard; the snowflake is shared across the family and is not exclusive to FREEZER. This remains a visual/readability project only.

- [ ] C — Finish the player-facing cold-chain artwork audit and application. Tiered storage, depot and freezer marks are already implemented; this rollout adds in-world marks to tiered inserters, cargo wagons and AAI loaders. Remaining coverage includes untiered legacy refrigerators and logistic variants, the preservation wagon, legacy preservation inserters and any further player-facing entities found by audit. Do not badge unrelated vanilla equipment or hidden helpers.
- [ ] C1 — Decide how to identify untiered legacy refrigeration/preservation equipment. Do not label it MK1 solely because a configurable or historical preservation rate resembles MK1; use an explicit mapping decision rather than inventing a tier.
- [ ] D — Verify menu-icon assignment and in-world placement/legibility at actual UI size and normal gameplay zoom across representative sprite families and supported configurations. Prototype checks establish layer presence, not visual quality. Run the required CI matrix on the exact PR commit; do not add gameplay or save-migration test suites for a sprite-only change.
