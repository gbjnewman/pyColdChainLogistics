# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 2. Gameplay decisions

- [ ] Resolve erbium oxide's purification/impurity timer if a separate gameplay change is wanted; preserve existing behaviour pending that decision.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 3. Unified cold-chain progression and portable containers

The approved direction is one reusable, unstackable portable pod that remains the same **item-with-inventory** item while empty, loaded and unloaded. It has a rechargeable internal reserve; no separate shell or disposable battery is used. Research improves the whole cold-chain fleet, while individual pod quality improves both cargo slots and the permitted payload mass. Stationary cold-chain storage receives research progression rather than separate MK1/MK2/MK3 building variants. See [portable cold-chain containers](docs/portable-cold-chain-containers.md) and [unified cold-chain progression](docs/cold-chain-progression.md).

- [x] P0 — Prove the native item model in Factorio 2.1.25. Merged in PR #129; nested inventory access, native spoilage, quality/spoil metadata, **LuaItem** identity and **item_number** stability through chest/cargo-wagon/belt movement, and save/load persistence passed. The outer pod weight remains fixed when cargo is nested.
- [x] P1 initial implementation — The first automated shell-to-loaded-pod pack/unpack loop merged in PR #130 and its required CI checks passed. This implementation is a working baseline, not the final product lifecycle; the approved single-item design below supersedes its separate shell.
- [ ] P1.1 — Replace the separate stackable shell and loaded item with one unstackable **item-with-inventory** pod. Packing fills the same item's nested inventory; unpacking empties it and returns that same item. Preserve its item number, quality and charge. Keep it unstackable even when empty. Preserve safe partial transfers and blocked-output behaviour.
- [ ] P2 — Integrate rechargeable charge and preservation with the existing scheduler/executor around the single-item lifecycle. The internal reserve is retained while the pod is empty, is topped up by the powered packer, and is consumed only while eligible cargo is being preserved. Capture the applicable research-derived operating parameters when the pod is dispatched. Key state by the pod's unique item number and retain a stable **LuaItem** reference; never retain a slot-bound **LuaItemStack**. Keep the existing bounded slot/chunk budget and avoid per-tick scans. PR #131 is still open and must be revised against this lifecycle; its current Core Regression failure is the blocked-output unpacking assertion. Do not merge it until the root cause and the new lifecycle both pass.
- [ ] P3 — Implement the shared research and quality progression:
  - Replace separate MK1/MK2/MK3 storage building variants with one canonical cold-chain prototype per supported storage role. Research improves existing facilities in place for the owning force.
  - Use a thermal-engineering progression for stationary preservation, an energy-storage progression for pod reserve capacity, and cryogenic engineering for complete spoilage preservation.
  - Keep deep-freezing as a distinct advanced capability for portable pods and designated freezer-class stationary facilities; do not make every ordinary chest a powered freezer by default.
  - Enable native quality-based inventory capacity on the pod. Scale its enforced payload-mass limit by the same quality-adjusted capacity ratio; the packer must check both slot capacity and total cargo mass.
  - Factorio does not dynamically add nested cargo weight to the outer item or provide a quality-based item-weight multiplier. Set a conservative fixed outer pod weight for the maximum permitted payload to prevent Space Age rocket-cargo bypasses.
  - Retain Full Py/PyHardMode science-stage adaptation. Balance rates, battery capacity, charging power and recipes using practical route measurements rather than invented MK equipment tiers.
- [ ] P4 — Convert existing stationary cold-chain storage and progression safely:
  - Audit tiered vanilla/logistic and PyIndustry storage variants, legacy refrigerators/logistic refrigerators, preservation warehouses and Space Age platform bays.
  - Create one canonical cold-chain prototype for each supported storage role; keep ordinary non-refrigerated base storage unchanged.
  - Add explicit JSON entity/item migrations from old tiered variants to the canonical same-type prototypes. Preserve placed entities, inventories, quality, logistics configuration and unit identity; do not destroy/recreate buildings as the default migration.
  - Preserve existing research by reusing current thermal technology IDs where practical, and explicitly carry forward research from retired legacy technologies.
  - Reconcile old tier-upgrade recipes, cooling-unit items, runtime rate settings and both warehouse power-proxy types. Do not silently discard player-configured rates or stored freezer energy.
  - Test a generated upgrade save containing representative variants, contents, quality, logistic settings, researched technologies and powered warehouses. No portable-pod save migration is required because pods have not been released.
- [ ] P5 — Verify the complete automated route with generated test worlds: pack mixed cargo into the same pod, move it through representative native logistics, save/reload in transit, preserve while charged, allow spoilage after depletion, unpack without loss or duplication, and reuse/recharge the same empty pod. Cover quality-adjusted slots and mass limits, meaningful spoil transformations, blocked outputs and the stationary-storage save migration. Use representative Base and relevant Full Py/Space Age profiles, not a Cartesian product. Check deterministic scheduler work bounds; run manual performance comparisons only when warranted.
- [ ] P6 — Sunset the Transport Drones (Continuous) integration after portable containers provide the replacement logistics loop. Audit existing saves and choose a safe migration or legacy-retention policy for refrigerated depots, recipes, settings and runtime state before removing persisted prototypes or compatibility code. Then remove the special transit/depot integration, obsolete CI pins and documentation together. Do not break existing saves or assume Transport Drones' virtual cargo preserves nested item data.

## 4. Transport Drones (Continuous) compatibility

The current released integration remains in the mod during the transition. On 18 December 2026 the maintainer chose to sunset this special integration in favour of portable cold-chain containers carried through ordinary logistics. Do not expand supported versions or continue the superseded compatibility-hardening plan. Keep the current implementation and save behaviour until P6 has a verified retirement/migration path. The [previous compatibility plan](docs/transport-drones-contract-compatibility.md) is retained as historical reference, not an active worklist.

## 5. Building artwork and iconography

Follow [Cold-chain visual identity and in-world badge standard](docs/building-artwork-iconography.md). The uploaded MK1/MK2/MK3/FREEZER master assets remain approved, but their assignment must reflect the new progression: stationary storage is no longer tiered, while selected handling/transport equipment retains actual MK tiers. The snowflake remains a shared motif and is not exclusive to FREEZER.

- [ ] C — Reconcile badge assignment with unified storage progression. Remove MK1/MK2/MK3 labels from stationary cold-chain storage; use one honest, untiered cold-chain identity mark. Reserve FREEZER for equipment that actually provides deep freezing. Keep MK badges on genuinely tiered inserters, cargo wagons and AAI loaders. Preserve the uploaded master assets unchanged.
- [ ] C1 — Decide the single cold-chain identity badge for untiered stationary storage and legacy refrigerator/logistic variants. Do not label equipment MK1 solely because a configurable or historical preservation rate resembles MK1; do not use the freezer badge for ordinary refrigeration.
- [ ] D — Verify menu-icon assignment and in-world placement/legibility at actual UI size and normal gameplay zoom across representative sprite families and supported configurations. Prototype checks establish layer presence, not visual quality. Run the required CI matrix on the exact PR commit; do not add gameplay or save-migration test suites for a sprite-only change.
