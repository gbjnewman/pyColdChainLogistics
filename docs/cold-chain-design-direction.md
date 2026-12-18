# Cold-chain design direction

**Status:** Approved product direction for unified cold-chain equipment progression and reusable portable pods  
**Last updated:** 19 December 2026

## Purpose

pyColdChainLogistics should be a coherent refrigeration and cold-chain system for Pyanodons, with capabilities that become more sophisticated as the player progresses. It should provide useful choices about preserving, handling, storing and moving perishable products, rather than a collection of unrelated machines with larger numbers.

The design applies to the permanent cold-chain equipment family: storage, inserters, wagons, AAI loaders and portable pods. Space Age-specific preservation platform bays are removed from the target design. The [unified equipment progression and migration plan](cold-chain-progression.md) records the implementation audit and save-conversion requirements.

## Core design distinction

The central distinction is between **preserving goods within a factory** and **preparing goods for logistics**.

- **Refrigeration is primarily local infrastructure.** Stationary cold-chain facilities preserve products while stored or handled within a factory or production site.
- **Deep freezing is a logistics capability.** Portable pods prepare eligible products for movement through the wider logistics network without requiring every transport method to have its own refrigeration integration.
- **Powered freezer-class stationary storage** remains useful for large-scale local preservation. Space platforms use portable pods in their ordinary cargo inventory; they do not have a separate freezer building or bonus-capacity bay.
- **Cold-chain inserters, cargo wagons and AAI loaders** extend preservation through handling and transport interfaces. They share thermal research progression, but retain their own mechanical roles.

The distinction is about purpose, not merely temperature or a larger preservation multiplier. Stationary refrigeration and transport-oriented freezing should complement one another.

### Space Age logistics

Do not build a separate preservation warehouse or unloading bay for space platforms. Portable pods travel as ordinary cargo in rockets and are stored as ordinary items in platform cargo inventory. Their fixed outer item weight counts against rocket payload capacity and therefore limits how many pods fit in a launch; cargo-slot limits may constrain the count as well. The nested cargo is not separately counted by Factorio, so the conservative outer weight must represent the maximum permitted payload. No platform-specific preservation bonus slots or runtime visitor are required.

## Approved portable logistics loop

1. Produce eligible spoilable goods.
2. Feed the goods and an empty reusable pod into a powered packing building.
3. The building loads the goods into that pod's internal inventory and charges its internal reserve.
4. Move that same pod through ordinary Factorio logistics.
5. Feed it into an unpacking building at the destination.
6. The building returns the goods and the same empty pod, retaining its quality, identity and remaining charge.
7. Reuse the pod; the powered packer tops up its reserve for the next journey.

Packing and unpacking must be automated with inserters and ordinary factory infrastructure. Players should not need to open the pod or manually manage its cargo. The pod remains unstackable even when empty; there is no separate shell item.

## Unified equipment progression

Research improves the cold-chain capabilities available to a force. It does not require players to replace every cold-chain building or machine with a succession of MK variants.

The shared thermal research progression covers:

- vanilla steel and logistic cold-chain storage;
- PyIndustry sheds, storehouses, warehouses and deposits, including supported logistic roles;
- preservation inserters for supported fast, long-handed, bulk and stack inserter classes;
- refrigerated cargo wagons;
- AAI loader variants;
- legacy refrigerators and logistic refrigerators;
- preservation warehouses and designated powered freezer facilities;
- portable pods while they actively preserve cargo.

Each supported mechanical type or storage role has one canonical cold-chain prototype. Research improves its preservation capability for the owning force. It does not replace the entity or require the player to craft a higher MK version.

### Capability areas

1. **Thermal Engineering:** establishes the shared force-level preservation capability across ordinary cold-chain equipment.
2. **Thermal Efficiency:** finite repeatable research capped at level 10. It reduces energy consumed per unit of active preservation in powered systems, with diminishing returns. The proposed energy-use curve is 100%, 89%, 79%, 69%, 60%, 52%, 44%, 37%, 32%, 27% and 25% of baseline from levels 0–10.
3. **Energy Storage:** finite repeatable research that increases the portable pod's internal reserve. Its maximum level is selected from measured journey duration plus a safety margin.
4. **Cryogenic Engineering:** a finite unlock for deep freezing in portable pods and the designated powered freezing warehouse.

The research progression is bounded, not infinitely repeatable. Thermal Efficiency has a hard maximum of level 10; the proposed energy-use curve is 100%, 89%, 79%, 69%, 60%, 52%, 44%, 37%, 32%, 27% and 25% of baseline from levels 0–10. Level 10 is the actual cap. Energy Storage also has a finite cap, chosen from the longest intended journey plus a measured safety margin rather than arbitrarily matching level 10. Cryogenic Engineering is a finite unlock. Thermal Efficiency reduces energy required per unit of preservation; Energy Storage increases the pod's stored reserve, so frozen cargo benefits from both. Final costs and the proposed curve still require validation against actual power draw, rocket routes and Full Py/PyHardMode science progression.

Ordinary non-refrigerated storage and equipment remain unchanged. The final cryogenic capability remains specialised; it should not turn every small logistic chest, inserter, wagon or loader into a powered freezer.

## Individual pod quality

Research and quality serve different purposes:

- Research improves the technology available to the whole force.
- The quality of an individual portable pod improves that unit's cargo capacity.

The pod uses Factorio's native quality-scaled item-with-inventory capacity. Its enforced maximum payload mass increases in the same proportion as its actual quality-adjusted slot capacity. The packer enforces both limits.

Factorio does not add nested cargo weight to the outer pod's native item weight, and item quality does not provide a matching native item-weight multiplier. The outer pod therefore uses a conservative fixed weight representing the maximum permitted payload. This weight counts against rocket payload capacity and limits the number of pods per launch. This is a deliberate Space Age rocket-balance constraint.

## Inserter design constraint

Cold-chain inserters remain a supported equipment family, with one canonical variant per supported base inserter class. The generated refrigerated MK variants and the older preservation inserter family must be consolidated rather than retained as parallel products. Each cold-chain inserter should unlock only when its corresponding ordinary inserter is available, preserving Py and Space Age technology-stage gates.

Existing measurements show that fast, bulk and stack inserter transfers often complete before the scheduler observes the same held stack twice. Blocked inserters are more likely to receive preservation. The new research progression does not, by itself, remove this observation limitation. Any change to the polling interval or inserter mechanic must be justified by a measured gameplay benefit and scheduler cost. See [inserter preservation measurements](inserter-preservation.md).

## Technical architecture

- The portable pod is one **item-with-inventory** item throughout its lifecycle. Empty and loaded are states of the same unstackable item.
- Its unique **item_number** and stable **LuaItem** reference identify it while it moves between inventories.
- Its rechargeable reserve is stored in persistent mod state keyed by item number.
- Remaining charge is retained while empty; charge is consumed only while eligible cargo is being preserved.
- Research-derived operating parameters are captured at dispatch for pods.
- Force-level thermal research is cached and applied to all cold-chain equipment through the existing preservation scheduler/executor.
- The runtime records per-force rate history so research changes do not grant preservation retroactively.
- The existing bounded scheduler and equipment-specific visitors remain the single processing system. No second scheduler, per-tick world scan or per-pod tick handler is introduced.

## Existing equipment and save migration

Cold-chain storage, inserters, wagons, loaders and legacy platform bays already exist in saves. They require an explicit migration from the old tiered/parallel product families; platform bays are to be retired rather than converted into permanent equipment.

The migration must:

- map old MK1/MK2/MK3/freezer variants to one canonical cold-chain prototype per mechanical role;
- consolidate generated refrigerated inserters with legacy preservation inserters;
- consolidate generated refrigerated cargo wagons with the legacy preservation wagon;
- preserve AAI loader companion pipe/tank prototypes;
- preserve entity type, unit identity, inventory/cargo, quality, logistic settings and train state;
- evacuate all cargo from legacy platform bonus slots without loss before removing the old bays and their runtime path;
- carry forward research from old thermal and legacy technologies;
- reconcile old tier-upgrade recipes, cooling-unit inventory, runtime rate settings and warehouse proxy energy;
- verify the result using generated historical saves.

Prefer established persisted identifiers where they fit the new design. Keep legacy identifiers such as `refrigerater` intact. Do not destroy and recreate placed equipment as the default migration strategy.

Portable pods have not been released, so no pod save migration is required. The Transport Drones (Continuous) special integration is scheduled for retirement only after the portable replacement and existing-save policy are proven.

## Universal snowflake placeholder

The temporary visual standard is deliberately simple: use the **same plain snowflake marker on every player-facing cold-chain item/menu icon and placed entity**.

- No MK1/MK2/MK3 badges.
- No separate freezer badge.
- No unique artwork per equipment family.
- Use the same snowflake on storage, refrigerators, warehouses, inserters, wagons, AAI loaders, portable pods and packer/unpacker buildings. Keep it on legacy cooling-unit items, refrigerated Transport Drones depots and old platform bays only while those remain player-visible pending safe retirement. Do not create or polish new platform-bay art; those facilities are being removed.
- Keep original equipment sprites, animations, directions, shadows, lights and mechanical visuals. Add the snowflake as a small overlay with only the placement/scale needed to fit the source.
- Hidden helpers and power proxies do not need player-facing marks.
- Detailed artwork is deferred until the functional system is built and the maintainer has inspected it in-game.

## Player experience goals

The system should:

- create worthwhile factory-layout and logistics decisions;
- let players automate the complete pod packing, transport, unpacking and recharging loop;
- make transport-oriented preservation valuable when distance, travel time or spoilage pressure creates a real problem;
- avoid making every perishable item movement a compulsory chain of extra machines;
- make existing cold-chain equipment improve through research rather than requiring repeated replacement;
- preserve useful distinctions between stationary refrigeration, handling equipment and transport-oriented freezing;
- use portable pods as ordinary rocket and platform cargo rather than adding platform-specific preservation facilities;
- avoid routine temperature micromanagement;
- avoid unlimited payload and Space Age rocket-cargo exploits.

## Design guardrails

- Do not make freezing mandatory for every transported perishable item by default.
- Keep stationary refrigeration useful; transport-oriented freezing should complement it.
- Apply the shared research progression to all permanent cold-chain equipment, including inserters, wagons and AAI loaders; do not retain platform-specific freezer facilities.
- Consolidate duplicate equipment families rather than carrying both old and new variants forward.
- Preserve existing equipment, saves, research, settings and integrations until deliberate migration is verified.
- Preserve actual item stacks and their metadata; do not recreate cargo from item names and counts.
- Account for quality, spoilage progress, spoil results and natural transformations.
- Reuse the existing preservation scheduler and keep work bounded.
- Enforce both pod slot capacity and payload mass; quality improves both in proportion.
- Keep the outer pod's native weight conservative because nested cargo is not included automatically.
- Keep the placeholder snowflake consistent and defer polished art.

## Decision record

**14 December 2026 — Product direction**

The maintainer supports the distinction between refrigeration for preservation within factories and deep freezing as a way to prepare products for logistics.

**18 December 2026 — Portable logistics decision**

The maintainer approved a fully automated packing/transport/unpacking loop. Powered buildings load spoilable goods into reusable portable cooler/freezer units; destination buildings unpack them. The units travel as ordinary Factorio items. The special Transport Drones integration is to be sunset after the replacement is implemented and existing-save handling is safe.

**18 December 2026 — Unified progression and same-item lifecycle**

The maintainer approved research-based progression and native item quality as complementary systems, and approved keeping the same unstackable item-with-inventory pod through empty, loaded and unloaded states. Quality must increase both cargo slots and the permitted payload mass. No separate shell or disposable battery is used. Existing stationary storage is to move from separate MK1/MK2/MK3/freezing building variants to research progression, with an explicit save migration.

**18 December 2026 — Complete equipment scope**

The maintainer extended the shared research progression to cold-chain inserters and the rest of the cold-chain equipment family. Generated MK tiers and overlapping legacy families are to be consolidated, including preservation inserters and cargo wagons. The temporary visual standard is one universal snowflake marker; detailed artwork is deferred until the functional system is complete.

**19 December 2026 — Bounded research and Space Age pod logistics**

The maintainer approved removing Space Age preservation platform warehouses and unloading bays. Portable pods are to travel as ordinary rocket cargo and use ordinary platform cargo storage. Their conservative fixed outer weight counts against rocket payload capacity and limits pods per launch. Thermal Efficiency is capped at level 10 with a proposed 25% minimum energy-use floor; Energy Storage is also finite, with its maximum level determined by measured journey requirements and a safety margin. Cryogenic Engineering is a finite unlock. Frozen cargo benefits from both lower thermal energy consumption and increased stored pod energy. No unbounded infinite research is to be offered.
