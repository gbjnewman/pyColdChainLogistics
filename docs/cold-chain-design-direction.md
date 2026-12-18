# Cold-chain design direction

**Status:** Approved product direction for unified research progression and reusable portable pods; balance and implementation details remain in the technical plans  
**Last updated:** 18 December 2026

## Purpose

pyColdChainLogistics should be a coherent refrigeration and cold-chain system for Pyanodons, with capabilities that become more sophisticated as the player progresses. It should give players useful choices about preserving, handling, storing and moving perishable products, rather than presenting a collection of unrelated machines with larger numbers.

This document records the product direction. The [portable cold-chain container plan](portable-cold-chain-containers.md) records the portable item lifecycle. [Unified cold-chain progression](cold-chain-progression.md) records the research model and stationary-storage migration.

## Core design distinction

The central distinction is between **preserving goods at a factory** and **preparing goods for logistics**.

- **Refrigeration is primarily local infrastructure.** Stationary cold-chain facilities preserve products while they are stored or handled within a factory or production site.
- **Deep freezing is a logistics capability.** Portable pods prepare eligible products for movement through the wider logistics network without requiring every transport method to have its own refrigeration integration.
- **Powered freezer-class stationary storage** remains useful for large-scale local preservation and demanding production buffers.

In short:

> Refrigeration keeps products usable within the factory. Portable deep freezing prepares products to travel through the logistics network.

The distinction is about purpose, not merely temperature or a larger preservation multiplier. Stationary refrigeration and transport-oriented freezing should complement one another.

## Approved portable logistics loop

The agreed player experience is:

1. Produce eligible spoilable goods.
2. Feed the goods and an empty, reusable pod into a powered packing building.
3. The building loads the goods into that pod's internal inventory and charges its internal reserve.
4. Move that same pod through ordinary Factorio logistics.
5. Feed it into an unpacking building at the destination.
6. The building returns the goods and the same empty pod, retaining its quality, identity and remaining charge.
7. Reuse the pod; the powered packer tops up its reserve for the next journey.

Packing and unpacking must be automated with inserters and ordinary factory infrastructure. Players should not need to open the pod or manually manage its cargo. The pod remains unstackable even when empty; there is no separate shell item.

## Unified progression

Research improves the cold-chain capabilities available to a force. It does not require players to replace every building or manufacture a succession of MK storage variants.

The progression has three capability areas:

1. **Thermal engineering:** improves preservation efficiency across stationary cold-chain facilities and portable pods.
2. **Energy storage:** increases the portable pod's internal energy reserve and/or charging capability.
3. **Cryogenic engineering:** unlocks complete spoilage preservation for portable pods and designated powered freezer-class stationary facilities.

Existing stationary cold-chain facilities improve automatically when their force researches the relevant technology. Their entity identity, inventory and location remain unchanged. Ordinary non-refrigerated base storage remains ordinary storage; dedicated cold-chain variants retain their identity.

The final cryogenic capability remains specialised. It should not turn every small logistic chest into a powered deep freezer by default. The existing large freezer-class storage and portable pods are the natural places for this capability.

The exact research names, prerequisites, science costs, rates, charging values and Full Py/PyHardMode placement are documented as implementation work in [unified cold-chain progression](cold-chain-progression.md).

## Individual equipment quality

Research and quality serve different purposes:

- Research improves the technology available to the whole force.
- The quality of an individual portable pod improves that unit's cargo capacity.

The pod uses Factorio's native quality-scaled item-with-inventory capacity. Its enforced maximum payload mass increases in the same proportion as its actual quality-adjusted slot capacity. The packer must enforce both limits.

Factorio does not add nested cargo weight to the outer pod's native weight, and item quality does not provide a matching native item-weight multiplier. The outer pod therefore uses a conservative fixed weight representing the maximum permitted payload. This is a deliberate Space Age rocket-balance constraint.

## Technical architecture

The portable pod is one **item-with-inventory** item throughout its lifecycle:

- Empty and loaded are states of the same item, distinguished by whether its nested inventory contains cargo.
- The item is unstackable in both states.
- Packing fills its nested inventory; unpacking empties it. Neither operation creates a replacement shell or pod.
- Its unique **item_number** and stable **LuaItem** reference identify it while it moves between inventories.
- Its internal rechargeable reserve is stored in persistent mod state keyed by item number. It is not an equipment grid, item tag or separate disposable battery.
- Remaining charge is retained while empty. Charge is consumed only while eligible cargo is being preserved.
- The existing preservation scheduler and executor perform bounded nested-inventory work. No second scheduler, per-pod tick handler or per-tick world scan is introduced.

The equipment-grid approach is rejected because Factorio's inventory-bearing and entity-data-bearing item prototype types are distinct.

## Existing stationary storage and migration

The current MK1/MK2/MK3/freezing storage variants should become one canonical cold-chain prototype per supported storage role. Research progression determines preservation performance for the owning force; researching a new capability does not replace the entity.

Existing saves require an explicit migration:

- Map old tiered entity and item names to canonical same-type prototypes.
- Preserve placed buildings, inventories, quality, logistic configuration and unit identity.
- Carry forward existing research and custom preservation settings.
- Preserve stored warehouse power-proxy energy.
- Reconcile old tier-upgrade recipes and cooling-unit items.
- Verify the migration using generated saves.

Portable pods have not been released, so there is no existing portable-pod save data to migrate. The stationary storage migration is still required because those facilities are already used in saves.

Do not remove persisted prototype identifiers or rely on a runtime destroy-and-recreate pass where Factorio's same-type JSON prototype migration can preserve the existing entity. See the [migration design](cold-chain-progression.md).

## Relationship to other equipment and integrations

- Dedicated stationary cold-chain storage and portable pods use the unified research progression.
- Existing tiered inserters, cargo wagons and AAI loaders are handling/transport equipment, not stationary storage. Their progression is not silently changed as part of the storage conversion; revisit them separately if a unified equipment progression is wanted.
- Powered freezer-class warehouses and Space Age platform storage remain part of stationary infrastructure, with their power and inventory behaviour explicitly preserved.
- The special Transport Drones (Continuous) integration is transitional and is planned for retirement after portable containers replace it and existing-save handling is verified.
- Do not claim that Transport Drones' virtual cargo can carry nested-inventory pods intact. No special support is planned.

## Player experience goals

The system should:

- Create worthwhile factory-layout and logistics decisions.
- Let players automate the entire packing, transport, unpacking and recharging loop.
- Make transport-oriented preservation valuable when distance, travel time or spoilage pressure creates a real logistics problem.
- Avoid turning every perishable item movement into a compulsory sequence of extra machines and handling steps.
- Feel like a natural extension of Pyanodons rather than a separate logistics network.
- Avoid routine temperature micromanagement.
- Make higher-quality portable equipment meaningfully better without creating unlimited payload or rocket-cargo exploits.

## Design guardrails

- Do not make freezing mandatory for every transported perishable item by default.
- Keep stationary refrigeration useful; transport-oriented freezing should not make it obsolete.
- Preserve existing equipment, saves and integrations until a deliberate replacement and migration are verified.
- Preserve actual item stacks and their metadata; do not recreate cargo from item names and counts.
- Account for quality, spoilage progress, spoil results and natural transformations.
- Reuse the existing preservation scheduler and keep work bounded.
- Enforce both slot capacity and payload mass; quality improves both in proportion.
- Keep the outer pod's native weight conservative because nested cargo is not included automatically.
- Prevent recursive/nested portable pods unless a measured and balanced use case justifies them.
- Keep implementation and testing proportionate to the value and risk of the feature.

## Decision record

**14 December 2026 — Product direction**

The maintainer supports the distinction between refrigeration for preservation within factories and deep freezing as a way to prepare products for logistics.

**18 December 2026 — Portable logistics decision**

The maintainer approved a fully automated packing/transport/unpacking loop. Powered buildings load spoilable goods into reusable portable cooler/freezer units; destination buildings unpack them. The units travel as ordinary Factorio items. The special Transport Drones integration is to be sunset after the replacement is implemented and existing-save handling is safe.

**18 December 2026 — Unified progression and same-item lifecycle**

The maintainer approved research-based progression and native item quality as complementary systems, and approved keeping the same unstackable item-with-inventory pod through empty, loaded and unloaded states. Quality must increase both cargo slots and the permitted payload mass. No separate shell or disposable battery is used. Existing stationary storage is to move from separate MK1/MK2/MK3/freezing building variants to research progression, with an explicit save migration.
