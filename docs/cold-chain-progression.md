# Unified cold-chain progression and stationary-storage migration

**Status:** Approved design direction; exact technology names, research costs and balance values remain open  
**Last updated:** 18 December 2026

## Objective

Replace separate MK1/MK2/MK3 stationary storage buildings with a research progression that improves existing cold-chain facilities in place. Use the same research model for portable pod capabilities, while keeping individual equipment quality as a separate source of capacity improvement.

The target is not to turn every ordinary vanilla chest into a refrigerator. Each supported cold-chain storage role retains one identifiable cold-chain prototype; research changes how effectively it preserves goods.

## Current implementation audit

The current implementation has two different thermal models.

### Generated thermal variants

- `shared/thermal.lua` defines three passive thermal tiers (preservation factors 5, 10 and 20) followed by powered deep freezing.
- `prototypes/thermal.lua` generates a separate item, entity and upgrade recipe for each available tier.
- The generated storage families include vanilla containers/logistic containers and the four PyIndustry storage families: shed, storehouse, warehouse and deposit, each with basic and logistic roles.
- The same generator also creates variants for inserters, cargo wagons and AAI loaders. Those are handling/transport equipment, not stationary storage, and are outside this storage conversion unless separately approved.
- Only the basic PyIndustry warehouse receives the generated freezing variant. Outside PyIndustry, a separate `freezing-warehouse` is created.
- `control.lua` assigns each generated variant a `fixed_rate` based on its prototype name. The executor therefore does not currently derive a stationary facility's rate from its force's research.
- `script/thermal-unlocks.lua` checks the sequential MK research chain and enables the corresponding upgrade recipes.

### Legacy stationary facilities

The following use separate legacy prototype, setting, research or power paths and must be reconciled rather than overlooked:

- `refrigerater` and its passive-provider, requester and buffer logistic variants;
- `preservation-warehouse` and its legacy `warehouse-power-proxy`;
- Space Age preservation cargo/unloading bays and their platform preservation rate;
- generated freezer variants and their `cold-chain-power-proxy`.

The old refrigerator, logistic refrigerator and warehouse research is hidden by `compatibility/retire-legacy-research.lua`. Existing saves may still contain the facilities, research, runtime rate settings and proxy energy.

## Target progression model

### 1. Stationary refrigeration

Create one canonical cold-chain prototype for each supported stationary storage role. Keep ordinary non-refrigerated base storage unchanged.

The force's thermal research level controls preservation performance for every canonical cold-chain facility owned by that force. Research upgrades the whole existing fleet; it does not require a new item, recipe, entity replacement or manual upgrade of each building.

The three current passive preservation levels are a useful starting balance reference, not a requirement to retain MK1/MK2/MK3 entity variants. The player-facing technology names should describe the capabilities, not equipment grades.

### 2. Deep freezing

Keep deep freezing as a distinct advanced capability rather than making every small storage container a powered freezer.

The initial target is:
- portable pods can use cryogenic preservation after the relevant research;
- the existing designated freezer-class stationary facilities retain their powered deep-freezing role;
- ordinary smaller cold-chain storage gains the research-driven refrigeration improvements but does not automatically acquire a full freezer power proxy.

If later gameplay evidence supports full cryogenic operation in every storage role, assess the power-proxy and scheduler cost separately. Do not add a proxy to every chest by assumption.

### 3. Portable energy storage

Portable pods share the research tree:

- thermal engineering improves preservation efficiency;
- energy-storage research increases the internal reserve and/or charging capability;
- cryogenic engineering unlocks complete spoilage preservation.

The packer charges the pod from factory electricity. Store the charge and the applicable research-derived operating parameters against the pod's stable item identity. Capture those parameters at dispatch so research completed during a journey does not retroactively change its preservation history.

### 4. Individual quality

Quality is independent of research:

- the pod's native item-with-inventory quality setting increases its nested inventory slots;
- the packer's maximum payload mass scales by the same ratio as the pod's actual quality-adjusted slot count;
- the packer enforces both slot and mass limits before completing a transfer.

Factorio 2.1.7 added `ItemWithInventoryPrototype.quality_affects_inventory_size`, which is available within the mod's minimum supported Factorio version (2.1.25). See the [Factorio 2.1.7 API change](https://forums.factorio.com/viewtopic.php?t=134095) and [ItemWithInventoryPrototype](https://lua-api.factorio.com/latest/prototypes/ItemWithInventoryPrototype.html).

The outer pod's native item weight remains fixed: the P0 test showed that nested cargo weight is not added to it, and the quality API exposes inventory-size scaling but no matching item-weight multiplier. Enforce the quality-scaled payload mass in the packer and use a conservative fixed outer weight representing the maximum allowed payload at the highest supported quality. This avoids a Space Age rocket-cargo bypass, at the cost of lower-quality pods counting as that same conservative weight.

## Runtime changes required

The runtime needs to move from prototype-tier rates to force-level research state.

1. Replace the generated storage variant's immutable `fixed_rate` with a storage progression descriptor and the owning `force_index`.
2. Cache each force's researched thermal capability. Do not query technologies for every slot or every tick.
3. Reuse the existing research-finished, research-reversed, force-created, force-reset and force-merge lifecycle handling. Refresh the cache when a relevant event occurs.
4. Record research-level changes with their tick. The executor must split elapsed preservation accounting at a research change so a new capability is never credited to time before it was researched.
5. Keep the existing bounded scheduler and slot walker. Research progression must not add a world scan, a second scheduler or unbounded work.
6. Ensure entity force changes and save/configuration reloads rebuild the correct force association and rate history.
7. For portable pods, store the dispatch-time thermal/energy parameters with the pod state. A later research change applies to subsequent charging/dispatch, not retroactively to a pod already in transit.

The current global runtime-setting history is not sufficient by itself for force-specific research progression. Add per-force history or an equivalent bounded representation that preserves the same no-retroactive-credit invariant.

## Prototype and recipe changes required

- Stop generating separate MK1/MK2/MK3 storage entity/item prototypes and their tier-upgrade recipes.
- Generate one canonical cold-chain entity/item/recipe per supported storage role.
- Keep each target's original entity type: container remains container; logistic-container remains logistic-container. Preserve the original inventory role, capacity, quality behaviour, logistic mode and other mechanical properties.
- Keep the cold-chain identity distinct from the ordinary non-refrigerated base building.
- Retain the current Full Py/PyHardMode science-pack adaptation and research-stage alignment. Rework effects and recipes without replacing them with generic vanilla science costs.
- Reconcile the existing legacy refrigerator/logistic refrigerator, preservation warehouse and platform bay paths with the same research model.
- Leave inserter, wagon and AAI loader MK variants unchanged in this task. They are not stationary storage and should not be silently converted as part of the storage migration. Their future progression can be assessed separately.

## Existing-save migration

Stationary cold-chain storage is already present in saves. Unlike portable pods, it requires a real migration.

### Entity and item names

Create a static JSON migration mapping every old tiered storage entity and item name to its canonical same-type cold-chain prototype.

This includes:
- the generated `refrigerated-…-mk1`, `refrigerated-…-mk2` and `refrigerated-…-mk3` storage variants;
- the generated `freezing-…` storage variants;
- any legacy refrigerator/storage prototypes that are deliberately folded into the canonical family.

Do not map a refrigerated variant directly to an ordinary non-refrigerated vanilla/PyIndustry chest. That would erase its cold-chain identity and make the research effect ambiguous.

Factorio's [JSON migration system](https://lua-api.factorio.com/latest/auxiliary/migrations.html) can rename entity and item prototypes. When an entity's name changes without changing its type, Factorio retains its `unit_number` and references to it in mod storage. Changing its entity type creates a new unit number and invalidates stored references. Use same-type targets so the engine can migrate the placed building rather than relying on a destroy-and-recreate script.

### Research and recipes

- Prefer retaining the existing `cold-chain-refrigeration-mk1`, `cold-chain-refrigeration-mk2`, `cold-chain-refrigeration-mk3` and `cold-chain-freezing` technology IDs, changing their player-facing names/effects as needed. This carries forward the research flags already stored in saves.
- Explicitly account for researched legacy technologies such as `refrigerater`, `logistic-refrigerater`, `preservation-warehouse-tech` and the old platform-warehouse research. Map their earned capability into the new progression or retain them as valid prerequisites; do not silently make players research an already-earned capability again.
- Migrate or retain old tier-upgrade recipe IDs so queued crafting, assembler state and existing recipe references do not point at removed prototypes.
- Decide how existing `cold-chain-cooling-unit-mk1/2/3` items are handled. If they no longer have a use, provide a deliberate conversion or salvage path rather than silently deleting player inventory.
- Factorio resets recipe and technology state when prototypes change and reapplies the resulting prototype state. Use the migration system for identifier changes; do not add unnecessary manual recipe/technology reset logic.

### Runtime settings and power proxies

- Audit existing global settings for refrigerator, wagon, inserter, warehouse and platform preservation rates. Preserve player-configured values or translate them into a documented baseline/override; do not silently discard them when research becomes authoritative.
- Preserve energy in both `warehouse-power-proxy` and `cold-chain-power-proxy` during the transition. If proxy names or ownership change, explicitly transfer the stored energy before the old proxy is removed.
- Rebuild scheduler entries using the migrated entity identity and the new force-level progression state.

### Generated-save verification

Create a generated upgrade save containing representative examples of:

- each supported PyIndustry storage family and logistic role;
- vanilla/logistic cold-chain storage variants;
- MK1/MK2/MK3 and freezer variants;
- non-empty inventories, mixed item quality and spoil metadata;
- logistic requests/sections and other relevant entity settings;
- each relevant researched/partially researched technology state;
- powered warehouse proxies with non-zero energy;
- platform cargo/unloading bays when Space Age is enabled.

Load it through the migration and verify entity identity, contents, quality, logistic behaviour, research progression, proxy energy and scheduler registration. Ghosts can fail to migrate in some cases, so include representative ghosts and blueprints where the old prototypes are referenced.

Portable pods have not been released. There is no portable-pod save migration to write; the new same-item lifecycle can be established before the first release.

## Recommended implementation order

1. Finalise the canonical storage-role list and the exact player-facing research branches.
2. Implement force-level research caching and elapsed-time history in the existing executor.
3. Generate one canonical cold-chain storage prototype per role and connect it to the new research progression.
4. Reconcile legacy refrigerators, warehouses, platform bays, runtime settings and proxy energy.
5. Generate the JSON prototype migration for old entity/item/recipe/technology IDs.
6. Run the generated-save migration test and the relevant Base, Full Py/PyHardMode and Space Age CI profiles.
7. Only after the portable system and stationary migration are proven, retire the Transport Drones integration.

## Open balance decisions

- Exact player-facing names and science costs for thermal engineering, energy storage and cryogenic engineering.
- Whether the old 5x/10x/20x preservation values remain the balance points or change after practical route measurements.
- Battery reserve, charging rate and preservation duration for the pod.
- The base pod slot count, base payload-mass limit and conservative fixed outer item weight.
- Exact compatibility treatment for legacy user-configured preservation rates and old cooling-unit inventory.
- Whether handling equipment (inserters, wagons and AAI loaders) should later move to the same global research progression.
