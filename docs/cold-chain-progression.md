# Unified cold-chain equipment progression and save migration

**Status:** Approved design direction; P3a–P3g are merged. P3h implements the runtime-adjustable freezer power interface and capped Thermal Efficiency research; exact-head Core, Pyanodons, PyHardMode and AAI CI passed, while in-game balance validation remains. Pod Energy Storage, dispatch-time efficiency and historical-save migration remain outstanding  
**Last updated:** 20 December 2026

## Objective

Replace separate MK1/MK2/MK3 cold-chain equipment variants with one shared force-level research progression. Research improves the preservation capability of the player's entire cold-chain fleet; it does not require players to manufacture and replace every chest, inserter, wagon or loader.

The target includes all cold-chain equipment, not just stationary storage. The portable pod's energy reserve and cryogenic capability are additional research branches within the same overall progression. Individual pod quality remains a separate per-unit capacity improvement.

## Implementation progress (P3a–P3e)

The existing three cumulative refrigeration research IDs now feed a force-scoped rate history for canonical passive storage, cargo wagons, inserters and AAI loaders. Rates are 1× without research, then 5×, 10× and 20× as the existing research chain is completed. The owning force’s current research is the sole rate source for research-driven equipment, regardless of prototype name. The same placed equipment benefits from higher research without replacement. Research reversals, force resets and merges refresh the cache; a changed owner observed during the existing visit conservatively resets elapsed timing. No technology polling or new scheduler is introduced.

P3b removes generated passive equipment MK variants and their tier-upgrade recipes. Each supported ordinary equipment role now has one generated refrigerated counterpart with an unsuffixed ID; AAI retains its native naming contract. Research level 1 and the ordinary equipment recipe unlock it; later research improves the same placed equipment. A powered warehouse freezer remains a distinct late-game capability. The existing three research IDs and cooling-unit recipes remain because Transport Drones still uses them.

P3c consolidates preservation inserters. Existing `preservation-*` prototype IDs are retained as the canonical fast, long-handed, bulk and Space Age stack inserters because they carry intentional additional electrical draw. The duplicate generated refrigerated versions are no longer created. The ordinary basic inserter retains its generated `refrigerated-inserter`. Each preservation-inserter recipe is gated by the matching ordinary inserter recipe and Thermal Engineering 1, and consumes the MK1 cooling unit rather than the legacy refrigerator. The separate Py preservation-inserter research and global inserter-rate setting are retired; Py and Space Age availability follows the ordinary inserter's native unlock.

P3d reuses the existing `preservation-wagon` prototype as the single canonical cold-chain cargo wagon. It is a direct clone of the ordinary cargo wagon; the new recipe consumes one ordinary cargo wagon and eight MK1 cooling units, and the normal thermal unlock synchronizer requires both the ordinary wagon recipe and Thermal Engineering 1. The generated `refrigerated-cargo-wagon` duplicate and the separate global wagon-rate setting are retired. The legacy wagon technology identifier remains hidden for explicit P4 research migration. Merged in PR #139.

P3e brings the existing `refrigerater` and three `logistic-refrigerater-*` prototypes into the same force-level thermal equipment table without renaming them. Their distinct capacities and logistic roles remain intact. Each recipe consumes its matching ordinary steel/logistic chest and four MK1 cooling units; the unlock synchronizer requires both that ordinary recipe and Thermal Engineering 1. The legacy refrigerator-rate setting remains registered for P4 settings migration but no longer controls these entities. The old refrigerator technology IDs remain hidden for explicit P4 research migration. Runtime coverage checks force isolation, research reversals and elapsed-time boundaries; the Py/PyHardMode decay matrix exercises the legacy refrigerator at each research level. Merged in PR #140.

P3f reuses the existing `preservation-warehouse` identity as the standalone powered freezer outside PyIndustry, rather than creating a duplicate `freezing-warehouse` item/entity. Its recipe now requires four refrigerated steel chests, heat exchangers, processing units and electric engine units, and is gated by Cryogenic Engineering (`cold-chain-freezing`). It uses the same cold-state proxy and gradual cooling/warming path as the PyIndustry freezer. PyIndustry continues to use `freezing-py-warehouse-basic`; the old `preservation-warehouse` and `warehouse-power-proxy` remain as the legacy runtime/migration path in Py configurations. Runtime tests and the prototype validator cover the standalone identity, recipe gate, power proxy, lifecycle and independence from the retired warehouse-rate setting.

P3g moved portable-pod reserve accounting to joules and captures the joules-per-tick preservation cost at dispatch. The same reserve can therefore support longer journeys as efficiency improves without rewriting its stored energy. The exact-head Core and AAI workflows passed for PR #142.
P3h uses a native `electric-energy-interface` as the powered freezer's only electrical proxy. Its static `secondary-input` energy source owns buffer charging, while Thermal Efficiency scales runtime maintenance `power_usage` from the immutable prototype baseline. The runtime input cap is left untouched; setting it to zero blocks network intake. The freezer is deliberately not a Space Age freezable entity: its cold level is determined solely by the EII's stored electrical charge, including on Aquilo. Neither environmental heating nor heat pipes are part of the cold-chain mechanic, and no sensor entity is needed. Thermal Efficiency is a finite, visible, 10-level upgrade gated behind Cryogenic Engineering, with the approved energy-use curve ending at 25% of baseline. The provisional science count is `50 * L`, using the final science stage for the loaded Base/Py progression. It affects powered freezers in this block; pod dispatch-time costs and Energy Storage capacity are still P3i work.
Historical save migration remains P4; intermediate development builds are not required to preserve old-save compatibility. The following implementation audit is a historical pre-P3 snapshot.

## Pre-P3 implementation audit (historical)

### Generated equipment tiers

`shared/thermal.lua` is the central inventory of generated thermal equipment. It currently includes:

- **Inserters:** ordinary, long-handed, fast, bulk and (with Space Age) stack inserters.
- **Vanilla storage:** steel chest and all five logistic-container roles.
- **Rail logistics:** cargo wagons.
- **PyIndustry storage:** sheds, storehouses, warehouses and deposits, each with basic and five logistic roles.
- **AAI Loaders:** available ordinary AAI `loader-1x1` prototypes discovered from the loaded mod set.

`prototypes/thermal.lua` creates separate MK1/MK2/MK3 items, entities and tier-upgrade recipes for those supported families. The basic PyIndustry warehouse also receives a generated freezing variant. Without PyIndustry, a separate `freezing-warehouse` is generated.

The generated variants are tracked at runtime by prototype name and receive an immutable `fixed_rate` from their MK tier. Research currently unlocks the next equipment recipe; it does not change the rate of an already placed lower-tier entity. This is the central behaviour to replace.

### Duplicate and legacy equipment families

The current implementation also has parallel legacy families that overlap with generated tiers:

- **Inserters:** `prototypes/inserters.lua` creates `preservation-fast-inserter`, `preservation-long-inserter`, `preservation-bulk-inserter` and (with Space Age) `preservation-stack-inserter`. These have their own energy use, recipes and research. Separately, `shared/thermal.lua` generates `refrigerated-…-inserter-mk1/2/3` variants. The old `preservation-inserter` identifier is already migrated to `preservation-fast-inserter`. The target must consolidate these into one canonical cold-chain inserter per supported base inserter type; do not preserve two parallel families.
- **Cargo wagons:** the legacy `preservation-wagon` coexists with generated `refrigerated-cargo-wagon-mk1/2/3` variants. Prefer the existing `preservation-wagon` identity as the canonical wagon if its mechanics remain suitable, avoiding an unnecessary rename of already-placed legacy wagons.
- **Refrigerators:** `refrigerater` and its passive-provider, requester and buffer logistic variants remain separate legacy cold-chain storage prototypes. Preserve their persisted identifiers where practical; the spelling is an established save-facing identifier.
- **Warehouses:** `preservation-warehouse` uses the legacy `warehouse-power-proxy`; the generated freezer path uses `cold-chain-power-proxy`. The non-Py fallback freezer is `freezing-warehouse`.
- **Space Age legacy facilities:** `preservation-platform-warehouse` and `preservation-platform-unloading-bay` add bonus capacity to the shared platform hub inventory. They are now approved for removal from the target design; the save migration must evacuate cargo from their bonus slots before retiring the entities and runtime path.
- **Transport Drones (Continuous):** refrigerated supply/request depot families are a separate optional integration. They are transitional and scheduled for retirement after portable pods replace the special transit integration; do not build them into the permanent equipment tree.

### Current runtime model

- Legacy refrigerators, preservation wagons, preservation inserters and warehouses use separate configurable global rate settings. The platform-bay rate setting and bonus-slot visitor are legacy paths to retire.
- Generated MK equipment receives immutable tier rates through `fixed_rate`.
- The executor has distinct paths for ordinary inventories, held inserter stacks, AAI loader lanes and powered warehouses. The Space Age platform bonus-slot range visitor is a legacy path to remove after save migration.
- The existing scheduler is bounded and should remain the single scheduling mechanism.
- The current rate history is global. A force-level research system needs per-force rate history so research changes cannot be applied retrospectively to elapsed intervals.

Existing inserter measurements are important: fast, bulk and stack transfers often finish before the scheduler can observe the same held stack twice. Blocked inserters are preserved reliably, but normal short transfers frequently receive little or no recovery. See [inserter preservation measurements](inserter-preservation.md). The progression refactor must not assume that tier removal or a faster polling interval automatically solves this limitation.

## Target progression model

### 1. Shared thermal research

Thermal engineering research controls preservation strength for all ordinary cold-chain equipment:

- stationary vanilla and logistic storage;
- PyIndustry storage roles;
- preservation inserters;
- refrigerated cargo wagons;
- AAI loader variants;
- legacy refrigerators and warehouses;
- portable pods while they are actively preserving cargo.

The player researches a capability once per force. Every eligible existing item of equipment owned by that force benefits without replacing the entity or crafting a higher MK version.

### Bounded research progression

Do not use unbounded infinite research for these systems. Every repeatable technology has a visible, finite maximum level and a measurable benefit at every level.

**Thermal Efficiency** is a finite repeatable technology with levels 1–10. Level 10 is the hard cap; no level 11 exists. The current balancing target is energy consumption relative to the initial baseline:

| Research level | Energy required |
|---:|---:|
| 0 | 100% |
| 1 | 89% |
| 2 | 79% |
| 3 | 69% |
| 4 | 60% |
| 5 | 52% |
| 6 | 44% |
| 7 | 37% |
| 8 | 32% |
| 9 | 27% |
| 10 | 25% |

Level 10 is the actual practical maximum, not a soft asymptote. The 25% floor and intermediate values are the accepted design target for balancing and must be validated against power draw, Py science progression and real preservation journeys before implementation is considered balanced. Thermal Efficiency never unlocks deep freezing and never reduces energy demand below its defined floor.

**Energy Storage** is also finite, not infinite. Its maximum level is deliberately not set to 10 by symmetry. Determine the cap from the longest intended pod journey (including rocket transit and platform handling), the pod's maximum supported payload, measured energy draw at the final Thermal Efficiency level, and an explicit safety margin. Each level must produce a measurable increase in usable pod reserve; the final level is the last one needed to cover the intended journey envelope. No further levels are offered beyond it.

**Cryogenic Engineering** is a finite capability unlock. It enables deep freezing for portable pods and the designated powered freezing warehouse; it does not receive infinite performance levels.

Frozen cargo benefits from both performance branches: Thermal Efficiency reduces the energy consumed per unit of preservation, while Energy Storage increases the total energy available in the pod. Research completed after dispatch does not retroactively alter a pod's journey.

#### Energy accounting implementation

- Store each pod's remaining reserve in joules, independently of its dispatch-time cost in joules per tick. Its maximum whole-tick preservation duration is floor(reserve / cost). Retain any remainder smaller than one operating tick for the next charge; do not keep a depleted pod scheduled.
- The packer debits exactly the missing joules, never the difference between old and new preservation durations. The current baseline remains 36 MJ and 1 kJ/tick (10 game minutes at 60 UPS); the approved level-10 efficiency multiplier of 0.25 would reduce the cost to 250 J/tick and extend the same reserve to 40 game minutes. These figures are engineering targets, not final balance.
- Capture dispatch-time cost when the packer successfully loads the same reusable pod. Future research changes must not reinterpret the energy already stored in a pod. Energy Storage increases capacity independently; the packer's buffer must support the largest permitted top-up before storage levels become visible.
- The stationary powered freezer uses one hidden ElectricEnergyInterface with a static secondary-input energy source. Its native energy buffer powers maintenance and recharges at the prototype-defined input limit; the EII runtime input cap is not forced to zero. In Space Age, neither the freezer container nor its power proxy is freezable or requires environmental heating. The same electrical-buffer cold model applies on Aquilo; no heat-pipe network is involved. Runtime tests cover network draw, buffer growth, low-power operation and electricity-only operation on Aquilo.
- Thermal Efficiency scales maintenance demand while leaving buffer capacity and maximum recharge throughput unchanged. This reduces total energy consumed per unit of preservation and means the freezer needs to recharge less often; it does not artificially throttle the charger. The level-10 25% floor is implemented; in-game balance and science-cost progression still require validation.
- The provisional Thermal Efficiency research cost is `50 * L` at the Cryogenic Engineering science stage. Validate its total lab time against the actual Py progression before release. The Energy Storage cap remains a journey-measurement decision; pod research effects remain P3i work.

P3g's physical pod energy accounting is merged in PR #142. P3h's native freezer power interface and finite Thermal Efficiency research are implemented in this work branch; exact-head Core, Pyanodons, PyHardMode and AAI CI passed, with in-game balance validation still outstanding. P3i still needs the journey-derived Energy Storage cap and pod dispatch-time research integration.

Thermal Engineering is the force-level progression that establishes and improves preservation capability across ordinary cold-chain equipment. Thermal Efficiency is a separate finite repeatable branch for powered preservation systems; it reduces the energy consumed for a fixed amount of active preservation, but does not turn ordinary refrigeration into deep freezing. Exact prerequisites, science costs and stage placement must adapt to Base, partial Py, Full Py and PyHardMode progression.

### 2. One canonical cold-chain variant per mechanical role

Remove the separate generated MK1/MK2/MK3 entity/item variants and their tier-upgrade recipes. Keep a distinct cold-chain variant where the cold-chain behaviour is materially different from ordinary equipment, but only one per supported mechanical type or storage role.

Preserve the base equipment's mechanics:

- inserter reach, speed, stack size, rotation/hand behaviour and energy characteristics;
- cargo-wagon inventory and train behaviour;
- AAI loader direction, belt throughput, lubricant mode and companion pipe/tank behaviour;
- container/logistic-container type, logistic mode, capacity and PyIndustry storage role;
- Space Age platform bays are legacy-only migration sources, not a target equipment role.

Do not convert ordinary non-cold-chain equipment into refrigerated equipment merely because it can handle spoilable items.

### 3. Inserter consolidation

There must be one cold-chain inserter product per supported base inserter class, not both the generated `refrigerated-…-mk1/2/3` variants and the legacy `preservation-…` variants.

The implementation should:

1. Map the ordinary inserter classes actually supported in the loaded game (including Space Age stack inserters where present).
2. Select one canonical prototype/item/recipe ID per class, preferring existing preservation IDs when their mechanical behaviour is suitable. Unlock each cold-chain inserter only after its corresponding ordinary inserter recipe/technology is available; preserve Py and Space Age stage gates.
3. Preserve intended additional power draw and base mechanical characteristics; do not silently replace a preservation inserter with an ordinary clone that loses its energy behaviour.
4. Apply the force's thermal research capability to the held-stack preservation rate.
5. Carry forward old inserter technology and recipe unlock state, including the historical `preservation-inserter` rename and the separate Py long/bulk inserter research.
6. Retain the existing scheduler observation model unless evidence justifies a measured change. Short active transfers currently receive little benefit; do not promise otherwise.

If testing shows the current held-stack preservation has too little practical value, make that a separate gameplay decision rather than disguising the limitation in the progression refactor.

### 4. Cargo wagons and AAI loaders

Use the existing `preservation-wagon` as the canonical cargo wagon. Preserve its cargo-wagon entity type and train mechanics, along with its established 40-slot capacity in Base and Space Age. Full Py continues to inherit the final ordinary cargo-wagon capacity through the existing compatibility path. The recipe consumes one ordinary cargo wagon and eight MK1 cooling units, and the runtime requires both the ordinary cargo-wagon recipe and Thermal Engineering 1. Do not generate a parallel `refrigerated-cargo-wagon`. P4 must map any historical `refrigerated-cargo-wagon-mk1/2/3` identifiers (and the unreleased intermediate unsuffixed variant if present in a development save) to `preservation-wagon` using same-type migration.

Each supported AAI loader family should have one cold-chain variant. Retain AAI's native loader naming contract and mechanical throughput. Include generated companion pipe/tank prototypes in the migration and prototype audit where present. Do not create new AAI speed tiers or alter AAI's loader implementation.

### 5. Deep freezing and portable energy

Keep four capability areas within the shared cold-chain progression:

- **Thermal Engineering:** establishes the shared force-level preservation capability across ordinary cold-chain equipment.
- **Thermal Efficiency:** a finite repeatable technology capped at level 10. It reduces energy consumed per unit of active preservation in powered systems, including portable pods and the powered freezing warehouse. It has diminishing returns and the proposed 25% minimum energy-use floor at level 10.
- **Energy Storage:** finite repeatable research that increases the portable pod's stored energy reserve. Its maximum level is selected from practical journey-duration testing, not assumed to be level 10.
- **Cryogenic Engineering:** a finite unlock for complete spoilage preservation in portable pods and the designated powered freezing warehouse.

Deep freezing remains specialised. Do not make every small logistic chest, inserter, wagon or loader a full powered freezer by default. Preserve the powered freezing warehouse's gradual cooling/warming and power requirements. Remove the Space Age platform preservation warehouse and unloading bay entirely from the target design. Portable pods are ordinary unstackable cargo items on rockets and platforms; no platform-specific freezer, bonus capacity or preservation visitor is required.

The portable pod is one unstackable item-with-inventory throughout its empty, loaded and unloaded lifecycle. Its charge remains attached to its item number; empty pods retain charge without consuming it. See [portable cold-chain containers](portable-cold-chain-containers.md) for the full lifecycle and payload rules.

### 6. Individual pod quality

Research improves the whole force's technology. Individual pod quality improves that pod's cargo capacity:

- use native quality-scaled nested-inventory capacity;
- increase the enforced payload-mass limit by the same ratio as actual quality-adjusted slots;
- enforce both slot and mass limits in the packer;
- use a conservative fixed outer item weight because nested cargo weight is not reflected in the outer item and quality does not provide a corresponding item-weight multiplier.

Do not apply pod inventory-quality mechanics to stationary storage or other equipment unless separately justified.

## Runtime changes required

1. Replace prototype-tier `fixed_rate` values with a capability descriptor and the owning entity's `force_index`.
2. Cache each force's thermal/cryogenic research capability. Refresh it on research-finished, research-reversed, force-created, force-reset, force-merge and relevant force-change events.
3. Record per-force rate history with tick boundaries. The executor must split elapsed preservation accounting at each research change so new rates never receive credit for time before the research was completed.
4. Apply the same rate-resolution path to inventory containers, warehouses, inserter-held stacks, loader lanes and cargo-wagon inventories. Portable pods use their item-number-keyed state and dispatch-time parameters.
5. Rebuild or refresh an entity's force association when it is captured, transferred or otherwise changes force.
6. Store dispatch-time research/energy parameters with portable pod state so research completed during transit does not retroactively change that journey.
7. Reuse the existing bounded scheduler, slot walker, loader-lane visitor and inserter visitor. Remove the platform-range visitor when the legacy platform bays are retired. No per-tick technology lookups, extra world scans, second scheduler or unbounded work.
8. Retain the existing no-retroactive-credit invariant for power loss/restoration, new arrivals and research changes.

## Prototype, recipe and technology changes required

- Stop generating MK1/MK2/MK3 cold-chain variants and their tier-upgrade recipes for storage, inserters, cargo wagons and AAI loaders.
- Generate one canonical cold-chain variant per supported role/type, retaining original entity types and mechanical behaviour.
- Consolidate generated refrigerated inserters with legacy preservation inserters; consolidate generated refrigerated cargo wagons with the legacy preservation wagon.
- Keep AAI loader variants optional and derive them from the prototypes actually loaded. Preserve companion pipe/tank behaviour.
- Keep Full Py/PyHardMode science-stage adaptation. Rework technology effects and unlocks without replacing Py progression with generic vanilla science costs.
- Reconcile legacy refrigerators, logistic refrigerators, warehouses and freezer variants with the same force-level progression. Retire the Space Age platform bays rather than adding them to the new progression.
- Reuse current thermal technology identifiers where practical so existing researched levels are retained. Carry forward the old refrigerator, logistic refrigerator, warehouse, wagon and inserter research explicitly. Audit and retire the old platform-bay technology and unlock effects.
- Retire cooling-unit MK1/MK2/MK3 items and tier-upgrade recipes only with a deliberate inventory/queued-crafting migration.
- Keep the special Transport Drones integration outside the permanent progression; retire it only after the portable replacement and existing-save policy are verified.

## Existing-save migration

Stationary storage and handling equipment are already present in saves. The migration must cover every existing cold-chain family, not only chests.

### Entity and item names

Create explicit JSON prototype migrations for all retired generated variants and any duplicate legacy family being consolidated:

- vanilla steel and logistic storage variants;
- PyIndustry shed, storehouse, warehouse and deposit variants, including logistic roles;
- generated cold-chain inserters and legacy preservation inserters;
- generated refrigerated cargo wagons and the legacy preservation wagon;
- AAI loader variants and their companion pipe/tank prototypes;
- legacy refrigerators/logistic refrigerators retain their established persisted IDs; migrate their research and rate-setting state rather than renaming the entities;
- legacy and generated freezer-class storage;
- legacy Space Age platform cargo and unloading bays, decommissioned after lossless evacuation of their bonus-slot cargo.

Keep the target prototype's entity type identical to the source for same-type renames: container remains container, logistic-container remains logistic-container, inserter remains inserter, cargo-wagon remains cargo-wagon and loader-1x1 remains loader-1x1. Same-type renames are required to preserve unit numbers and mod-storage references where Factorio supports that migration. The retired platform cargo/unloading bays are a decommission case, not a rename to an ordinary bay; evacuate their cargo before removing them. Do not map a cold-chain entity to an ordinary non-cold-chain prototype and silently remove its preservation identity.

Prefer established persisted IDs where they fit the target design. In particular, retain `preservation-wagon` as the likely canonical wagon and existing preservation-inserter IDs for their corresponding mechanical classes where their behaviour is suitable. Preserve the misspelled legacy IDs such as `refrigerater`; do not rename them as incidental cleanup.

Factorio's [JSON migration system](https://lua-api.factorio.com/latest/auxiliary/migrations.html) applies prototype migrations before Lua migrations. Same-type entity renames preserve unit numbers and mod-storage references; changing entity type does not. Validate ghosts, blueprints and less common entity states in generated upgrade saves.

### Research, recipes and materials

- Prefer reusing `cold-chain-refrigeration-mk1`, `cold-chain-refrigeration-mk2`, `cold-chain-refrigeration-mk3` and `cold-chain-freezing` as internal persisted technology IDs if they can safely represent the new thermal/cryogenic progression. Player-facing names and effects can change without discarding the researched flags.
- Explicitly carry forward `refrigerater`, `logistic-refrigerater`, `preservation-warehouse-tech`, `preservation-wagon`, `preservation-fast-inserter`, `preservation-long-inserter-tech` and `preservation-bulk-inserter-tech` research. Audit `preservation-platform-warehouse` research and retire its unlock effects and obsolete recipes without leaving orphaned technology references.
- Preserve the old `preservation-inserter` rename migration and verify its ordering with the new canonical inserter mapping.
- Migrate/retain recipe IDs for queued crafting and existing assembler references. Do not leave recipes pointing at removed tier variants.
- Decide how existing `cold-chain-cooling-unit-mk1/2/3` inventory is converted, refunded or salvaged. Do not silently delete player-held items.

### Settings, proxies and runtime state

- Audit the existing configurable rates for refrigerators and warehouses. Preserve player-configured values or map them to a documented compatibility override; retire the platform-specific rate setting with the platform-bay system. The former inserter and wagon rate settings are replaced by Thermal Engineering and are not migrated as separate overrides.
- Preserve charge in both `warehouse-power-proxy` and `cold-chain-power-proxy` when the warehouse/freezer paths are consolidated.
- Remove Space Age platform bay bonus capacity and rebuild the ordinary hub inventory state after migration. Verify every item formerly occupying bonus slots has been moved losslessly; if this cannot be guaranteed in one migration pass, retain the compatibility path until the player can empty the platform.
- Rebuild scheduler entries against migrated entity identities and owning forces. Preserve elapsed-time baselines conservatively; do not grant preservation retroactively during the update.

### Generated-save verification

Generate an upgrade save with representative examples of every family:

- each supported vanilla and PyIndustry storage role;
- legacy refrigerators and logistic refrigerators;
- legacy preservation warehouse and generated freezer;
- all relevant preservation inserter types and generated MK variants;
- legacy preservation wagon and generated refrigerated cargo wagons, with cargo present;
- AAI loaders in representative lubricated/expensive modes, including companion entities where applicable;
- legacy Space Age platform storage/unloading bays with cargo occupying their bonus slots and ordinary hub inventory;
- researched and partially researched old technologies, queued recipes, player inventories containing cooling units, legacy runtime settings and powered warehouse proxies with non-zero energy.

Load through the migration and verify entity identity, inventory/cargo, quality, spoil metadata, logistic requests, train state, loader throughput, lossless evacuation of platform bonus-slot cargo, removal of the obsolete bays, research progression, proxy energy and scheduler registration. Use generated saves, never the maintainer's personal save.

Portable pods have not been released, so no pod save migration is required. Their final single-item lifecycle must be established before the first release.

## Recommended implementation order

Follow TODO.md as the authoritative worklist:

1. Establish native item and rocket feasibility (P0/P0.1, passed).
2. Complete same-item packing, unpacking, reuse and payload limits (P1.1).
3. Implement rechargeable reserves and bounded preservation (P2).
4. Define canonical equipment IDs, implement force-level research caching and history, and consolidate equipment families (P3).
5. Convert old equipment, research, recipes, settings and power proxies safely; evacuate platform bonus-slot cargo before removing the old bays (P4).
6. Apply the universal snowflake placeholder to the final equipment set, then verify integrated routes, research balance and generated save migrations (P5).
7. Retire Transport Drones only after the replacement and existing-save policy are proven (P6).
8. Prepare release documentation and metadata only when requested (P7).

## Open balance and implementation decisions

- Exact player-facing research names, prerequisites, science costs and stage placement.
- Validation of the proposed Thermal Efficiency level 0–10 curve and its 25% minimum energy-use floor against actual equipment power draw and Py science progression.
- The Energy Storage maximum level, determined from the longest intended rocket/platform journey plus a measured safety margin.
- Exact per-family preservation rates and whether some equipment should have a capability cap.
- Whether existing preservation inserter energy draw remains appropriate after consolidation.
- The canonical identifier for each generated storage and AAI loader family.
- Cooling-unit conversion/refund policy and compatibility treatment for user-configured legacy rate settings.
- Battery reserve, charging rate, preservation duration, base pod slots, base payload mass and conservative outer item weight.
- The lossless migration/evacuation strategy for existing platform bay bonus-slot cargo in saves with more cargo than ordinary hub capacity.
