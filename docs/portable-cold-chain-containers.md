# Portable cold-chain containers

**Status:** P0, P0.1 and P1.1 passed (PRs #129, #133 and #134). P2 charging is under implementation.  
**Decision date:** 19 December 2026  
**Implementation status:** P0 merged in PR #129, P0.1 in PR #133. PR #130 provided the initial automated loop. The single-item lifecycle is P1.1; the earlier charging PR #131 is superseded and must not be merged as written.

## Objective

Provide reusable portable cold-chain equipment for moving spoilable goods through ordinary Factorio logistics. A powered packing building loads and charges a pod; a destination building unloads it. The pod itself remains the same physical item throughout its life.

The complete route must be automatable with inserters, belts, chests, trains and other native item logistics. Players must not open a pod or manually manage its internal cargo. The portable system replaces the special Transport Drones refrigeration integration after the replacement and existing-save strategy are proven.

## Approved product requirements

- There is one portable pod item, implemented as **item-with-inventory**. It is the same item when empty, loaded and unloaded.
- The pod is unstackable even when empty. There is no separate stackable shell item.
- Packing fills the existing pod's nested inventory; unpacking empties that inventory. Neither operation destroys the pod and creates a replacement.
- The pod retains its item identity, item number, quality and remaining charge across repeated journeys.
- The pod has a rechargeable internal energy reserve. No separate disposable battery or removable battery cartridge is required.
- The powered packer tops up the reserve from the factory electric network before dispatch. The pod has no live electrical connection while travelling.
- Remaining charge is retained while the pod is empty. Charge is consumed only while the pod contains eligible cargo that is receiving preservation. Non-spoilable-only cargo remains transportable without needing charge.
- When charge is exhausted, eligible cargo resumes native spoilage for the remainder of the elapsed interval.
- The pod shares the force's bounded thermal, energy-storage and cryogenic research progression. Thermal Efficiency has a hard cap at level 10; Energy Storage has a finite cap set by measured maximum journey duration plus a safety margin; Cryogenic Engineering is a finite deep-freezing unlock. Its dispatch-time operating parameters are captured when it leaves the packer.
- Pod quality increases both internal cargo slots and the enforced maximum payload mass. The mass limit scales in proportion to the pod's actual quality-adjusted inventory capacity.
- The packer checks both available slots and total cargo mass. It must not load cargo that exceeds either limit.
- The pod travels as an ordinary Factorio item. The player never manually opens or empties it.
- Blocked/full outputs retain the same pod and all untransferred cargo. No cargo or charge may be lost or duplicated.

## Native item and identity model

Use one Factorio **item-with-inventory** prototype for the empty and loaded states. An empty pod has an empty nested inventory; a loaded pod has actual item stacks in that same inventory. Its stack size remains one throughout its lifecycle.

Relevant Factorio API facts:

- [ItemWithInventoryPrototype](https://lua-api.factorio.com/latest/prototypes/ItemWithInventoryPrototype.html) provides a nested inventory and a stack size of one.
- Factorio 2.1.7 added **ItemWithInventoryPrototype.quality_affects_inventory_size**. The mod's minimum supported Factorio version is 2.1.25, so native quality-scaled pod slots are available. Use the actual nested inventory size at runtime rather than hard-coding a quality table.
- [LuaItemCommon](https://lua-api.factorio.com/latest/classes/LuaItemCommon.html) exposes **get_inventory** for accessing an item's internal inventory. [LuaInventory](https://lua-api.factorio.com/latest/classes/LuaInventory.html) provides native stack-transfer operations.
- [LuaItem](https://lua-api.factorio.com/latest/classes/LuaItem.html) identifies the item data independently of its current inventory slot. Its **item_number** is the persistent primitive key for runtime state.
- [LuaItemStack](https://lua-api.factorio.com/latest/classes/LuaItemStack.html) usually refers to a particular inventory slot. Treat it as a transient handle and never retain it as the pod's long-lived identity.
- Factorio's item-with-inventory prototype cannot also have an equipment grid. **item-with-inventory** and **item-with-entity-data** are distinct prototype types; the Spidertron/power-armour equipment-grid approach is not compatible with the required nested cargo inventory.
- Item tags are not available as a charge-storage shortcut on this prototype type. Keep charge in persistent mod state keyed by item number.

The P0 proof of concept in PR #129 established that the nested inventory can be accessed directly, the same **LuaItem** and **item_number** survive chest/cargo-wagon/belt movement and save/load, and native cargo metadata/spoilage remains intact.

## Same-item packing and unpacking lifecycle

**Packing building**

1. Accept an empty portable pod and ordinary cargo through inserter-compatible input.
2. Confirm output capacity before changing the pod.
3. Transfer actual cargo stacks into that pod's nested inventory.
4. Calculate cargo mass and reject/retain any cargo that would exceed the pod's quality-adjusted mass limit or remaining slots.
5. Charge the pod from the factory network, up to the capacity allowed by current research and the pod's quality.
6. Output the same pod item with the same item number and quality.

The existing 120-tick input-idle rule remains the initial batch-completion candidate. It must be validated with the same-item lifecycle and may be adjusted if the integrated route shows a real throughput problem.

**Unpacking building**

1. Accept one loaded pod.
2. Transfer its actual nested stacks to the output inventory without reconstructing them.
3. If output space runs out, retain the pod and every untransferred stack.
4. Once the nested inventory is empty, output that same pod as an empty, reusable unit.
5. Retain its remaining charge and item identity.

Do not call **clear** on the pod to replace it with a shell. Do not create a new pod or shell at the end of unloading. The same item must complete repeated pack → transport → unpack → recharge cycles.

## Per-pod charge and scheduler state

Reuse the existing preservation scheduler and executor. Do not add a second scheduler, a per-tick world scan or per-pod tick handlers.

- Obtain the pod's **LuaItem** reference and use its **item_number** as the primitive state key.
- Store the stable **LuaItem** reference as a value in persistent **storage**, not as a table key.
- Store remaining charge, last-accounted tick and the research-derived operating parameters with that item-number entry.
- Retain the charge entry when the pod becomes empty, but remove its scheduler work while no eligible cargo is present. Empty pods do not consume charge.
- When the pod is loaded again, top up its reserve from the packer's power supply and resume scheduler processing.
- If charge reaches zero, stop preserving the cargo but retain the pod itself. A depleted pod remains reusable and can be recharged on a later packing cycle.
- If the item is destroyed or its reference becomes invalid, remove its persistent state and scheduler entry safely.
- Never persist a slot-bound **LuaItemStack**, transient **LuaInventory** or nested stack cache. Resolve fresh inventory/stack handles for each bounded visit.
- Account for elapsed time at scheduler visits. Split the interval at charge depletion so no unpowered time receives preservation credit.
- Preserve only eligible cargo. Keep Py nuclear and natural-transformation exclusions in the preservation layer, not at the general packing boundary.
- Non-spoilable-only cargo can be packed without charge. Reject nested item-with-inventory cargo to prevent recursive pods and unbounded nested inventories.

The current PR #131 uses the earlier shell-to-loaded-item design. Its charge/scheduler work must be reconciled with the same-item lifecycle; the open PR's blocked-output failure must be fixed at its root, not hidden by weakening the assertion.

## Quality, capacity and payload mass

Quality and research are separate progression systems:

- Research improves thermal performance, battery capacity and access to cryogenic preservation for the owning force.
- The quality of an individual pod increases its native nested-inventory slot count through **quality_affects_inventory_size**.
- The pod's maximum payload mass increases in the same proportion as its actual quality-adjusted slot capacity. For example, if quality increases available slots by 30%, the enforced payload-mass allowance also increases by 30%.
- The packer calculates the weight of the actual cargo stacks and checks the total before completing a transfer. It must handle mixed items and stack counts.
- Do not increase slots without increasing the permitted payload mass. Conversely, do not allow higher-quality pods to carry extra mass without checking their slot capacity.

**Space Age weight limitation:** P0 established that Factorio does not add nested cargo weight to the outer pod's native item weight. Factorio's quality system also provides inventory-size scaling but no corresponding item-weight multiplier. Therefore, enforce the quality-scaled payload mass in the packer, and give the outer pod a conservative fixed native weight representing the maximum permitted payload at the highest supported quality. This is intentionally conservative for lower-quality pods but prevents nested cargo from bypassing Space Age rocket payload limits. The fixed outer weight counts against the rocket's payload-weight limit, reducing the number of pods per launch; the rocket's cargo-slot capacity may impose an additional limit. Do not claim that the outer item's displayed/native weight dynamically changes with quality.

### Rocket and platform logistics

Portable pods are ordinary unstackable cargo items. A rocket carries them according to normal cargo-slot and payload-weight limits; the pod's fixed outer weight is what Factorio counts, so it must conservatively represent the maximum allowed nested payload. On arrival, pods enter ordinary platform cargo inventory and can be moved onward or unpacked using the same buildings. No Space Age-specific preservation warehouse, unloading bay, bonus-capacity slot or platform preservation runtime is part of the target design.

PR #133 proved native rocket payload enforcement, transit save/load, nested cargo and item identity, arrival and scripted platform offload. Its charge record is test-only. P5 must still verify an actual charged production pod, practical weight and slot limits, and legal player-built platform handling.

## Shared cold-chain research

The pod is part of the same force-level thermal progression as stationary storage, inserters, cargo wagons and AAI loaders. Space Age platform preservation bays are removed; pods use ordinary platform cargo storage.

- Thermal Efficiency is a finite repeatable technology with levels 1–10. The proposed energy-use curve is 100%, 89%, 79%, 69%, 60%, 52%, 44%, 37%, 32%, 27% and 25% of baseline from levels 0–10; Level 10 is a hard cap and no further levels are available. The curve and 25% floor require balance validation.
- Energy Storage is finite, not infinite. Its maximum level is chosen from the longest intended rocket/platform journey, maximum supported pod payload, measured consumption at maximum Thermal Efficiency and a safety margin. Each level increases the usable pod reserve.
- Cryogenic Engineering is a finite capability unlock for deep freezing; it does not have infinite levels.
- Frozen cargo benefits from both research branches: Thermal Efficiency reduces energy consumed per unit of preservation, while Energy Storage increases the total energy reserve. The two effects combine to extend preservation duration.
- Research completed during transit does not retroactively change a pod's journey; dispatch-time operating parameters are captured when it leaves the packer.
- The pod stores the applicable research-derived operating parameters at dispatch. Research completed during the journey does not retroactively change its preservation history.

The equipment-wide scope and existing-save conversion are documented in [unified cold-chain equipment progression](cold-chain-progression.md).

## Existing equipment and save migration

Portable pods have not been released, so there are no existing pod inventories to migrate. Existing stationary and handling equipment is already present in saves and requires deliberate migration.

The migration covers more than storage:

- vanilla and PyIndustry cold-chain storage;
- the overlapping generated and legacy preservation inserter families;
- generated refrigerated cargo wagons and the legacy preservation wagon;
- AAI loader variants and companion pipe/tank prototypes;
- legacy refrigerators, warehouses, freezer facilities and power proxies;
- legacy Space Age preservation cargo/unloading bays and their shared hub bonus-slot ranges, which must be safely evacuated and retired without losing cargo.

Use same-type prototype migrations where possible. Preserve equipment identity, inventories/cargo, quality, logistic configuration, research, recipes, runtime rate settings and stored warehouse energy. Generated historical saves must verify the migration before persisted prototypes are removed.

The special Transport Drones (Continuous) integration remains transitional and is retired only after the portable replacement and its existing-save policy are proven.

## Current implementation and staged work

### P0 — Native API and engine feasibility

**Passed:** PR #129 on Factorio 2.1.25. The loaded item retained nested cargo, quality/spoil metadata and identity through chest, cargo-wagon and belt movement and save/load. The measured outer pod weight stayed at 100 before and after loading cargo with a nested weight of 2,100.

### P0.1 — Rocket and platform feasibility

**Passed:** PR #133. Three pods fit the test rocket's weight limit and a fourth insertion is rejected. Item numbers, quality, nested cargo and fixture charge records survive transit save/load and delivery.

### P1 — Initial automated packing/unpacking loop

**Merged:** PR #130. The initial implementation uses a stackable empty shell and a separate unstackable loaded item. Its required CI checks passed.

**Superseded before release:** replace this with the approved single unstackable item-with-inventory lifecycle. The existing packer/unpacker buildings and bounded idle-batch approach are the starting point, not a requirement to preserve the shell conversion.

### P1.1 — Single reusable pod

Replace the shell with the same unstackable pod through pack, unload and reuse. Enable native quality-scaled slots and proportional payload mass. Provisional engineering values are 15 normal-quality slots, 100 kg normal payload, 300 kg fixed outer weight and 10 kg reserved tare; verify actual quality-adjusted slots at runtime. If a modded quality exceeds the fixed weight allowance, packing fails safely instead of allowing an excessive payload. These are not final balance values.

### P2 — Rechargeable charge and preservation

Integrate the same-item lifecycle with the existing scheduler/executor. Keep the reserve while empty, top it up at the packer, consume it only while eligible cargo is being preserved, and resume native spoilage at depletion.

**Current status:** PR #131 is superseded; P2 builds on the verified same-item lifecycle from PR #134. Provisional reserve: 36 MJ at 1 kJ/tick (10 game minutes), charged by a 10 MW buffer. Force-level research, cryogenic unlock, quality/energy balance and final power curve remain P3; this engineering baseline uses full preservation for the charged interval.

### P3 — Unified equipment research and quality progression

Convert all generated tiered equipment families (storage, inserters, cargo wagons and AAI loaders) to one canonical variant per supported role/type. Consolidate duplicate legacy preservation inserters and wagons. Apply force-level research to every permanent equipment visitor in the existing executor, including storage, held inserter stacks, loader lanes and wagon inventories. Remove the platform bonus-slot visitor with the retired platform bays. Keep pod energy and cryogenic capability as specialised branches.

### P4 — Existing-equipment migration

Create same-type JSON migrations for retired storage/inserter/wagon/loader variants, carry forward research, recipes and settings, preserve proxy energy and test representative generated historical saves. Separately decommission legacy Space Age platform bays only after every bonus-slot item has been evacuated losslessly; retain a compatibility path if required. No pod migration is needed before release.

### P5 — Integrated correctness, save and performance verification

Use generated test worlds, never the maintainer's personal save. Keep verification focused on distinct risks:

- one end-to-end pack → transport → save/reload → preserve/deplete → unpack → reuse/recharge scenario;
- representative movement through a belt, chest and cargo wagon;
- quality and spoil metadata retention;
- quality-scaled slots and payload mass;
- a representative eligible spoil transformation and the existing Py exclusions;
- blocked output, partial unpacking, pod removal and invalid-reference cleanup;
- representative research changes affecting storage, inserter, loader, wagon and pod preservation;
- a rocket launch and platform-arrival round trip, including pod-count enforcement from cargo slots and fixed outer weight;
- generated save migration for the old equipment families, research, settings and powered warehouse energy.

Run the existing required CI suite on the exact implementation commit. Use representative Base, Full Py/PyHardMode, AAI and Space Age profiles. Do not create a tier × quality × transport × mod-pack Cartesian matrix. Check deterministic work counts and the existing scheduler budget. Run manual performance comparisons only when warranted.

### P6 — Retire Transport Drones integration

Only after the portable system and existing-equipment migration have passed P5:

1. Inventory the released Transport Drones prototypes, depot variants, recipes, startup settings, transit wrappers, saved runtime state, CI profiles and documentation.
2. Use generated saves to determine whether existing refrigerated depots can be safely converted to ordinary upstream depots while preserving cargo, quality, requests, force, position and other player state.
3. If conversion is not reliably safe, choose an explicit legacy-retention/deprecation policy rather than deleting persisted identifiers or silently losing depots.
4. Remove refrigerated depot progression and special transit behaviour according to that policy.
5. Remove compatibility modules, obsolete startup settings, pinned drone CI inputs and tests only when no longer needed for migration or legacy saves.
6. Update README, Mod Portal description, TODO and compatibility documentation together. Do not claim that Transport Drones can carry loaded pods unless its virtual cargo path is independently shown to preserve nested item data.

## Test and change-size policy

- Prefer one integrated headless test for a complete behaviour over a separate test for every helper or trivial branch.
- Keep tests that protect distinct gameplay, save and scheduler behaviour; consolidate duplicate permutations.
- Do not create a Cartesian product of every quality, transport type and mod pack.
- Use deterministic correctness and work-bound assertions in CI. Use manual benchmarks for performance questions; do not gate on machine-dependent timings.
- Keep each implementation block as one coherent review/commit. Do not split a feature into atomic commits for individual tests or tiny code edits.
- Do not make unrelated cleanup, release/version changes or changelog changes as part of the feature plan.

## Known limitations and risks

- P0 and P0.1 established native item transport and rocket feasibility. The production charged pod still needs integrated route validation, including normal player-accessible platform handling and prevention of manual packing bypass.
- The outer pod's native item weight is fixed and does not include nested cargo weight. The runtime payload-mass limit and conservative outer weight must be validated together in Space Age.
- The pod's charge is mod state keyed by item number, not a visible physical battery item. A charge display is a later presentation decision, not required for the first working system.
- A pod is a mod-defined item with internal data. Disabling/removing the mod while pods contain cargo may destroy access to their contents; release documentation and a safe emptying/decommission path are required.
- Existing cold-chain storage and handling equipment already exist in saves. Do not remove or rename persisted prototypes without explicit same-type migrations and generated-save tests. Legacy platform bays require a lossless evacuation of bonus-slot cargo before decommissioning.
- Inserter preservation is observation-based; short transfers may receive little or no benefit. Any scheduler-frequency change requires evidence of sufficient benefit to justify its ongoing cost.
- Transport Drones (Continuous) virtual cargo tracks scalar item metadata rather than an opaque **LuaItem** reference. Do not assume it can preserve loaded pods. Its special integration is scheduled for retirement.
