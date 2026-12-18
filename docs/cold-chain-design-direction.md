# Cold-chain design direction

**Status:** Working design direction with an approved portable-logistics approach; detailed implementation remains subject to the proof of concept  
**Last updated:** 18 December 2026

## Purpose

pyColdChainLogistics should grow into a coherent refrigeration and cold-chain system for Pyanodons, with capabilities that become more sophisticated as the player progresses. Its identity should be more than a collection of equipment that slows spoilage: it should give players useful choices about preserving, handling, storing and moving perishable products.

This document records the product direction. The [portable cold-chain container plan](portable-cold-chain-containers.md) records the technical approach and staged work.

## Core design distinction

The central distinction is between **preserving goods at a factory** and **preparing goods for logistics**.

- **Refrigeration is primarily local infrastructure.** Refrigerators and refrigerated equipment preserve products while they are stored or handled within a factory or production site.
- **Deep freezing is a logistics capability.** Portable freezers let players prepare eligible products for movement through the wider logistics network, without requiring every transport method to have its own refrigeration integration.

In short:

> Refrigeration keeps products usable within the factory. Portable deep freezing prepares products to travel through the logistics network.

The distinction is about purpose, not merely temperature or a larger preservation multiplier. Stationary refrigeration and transport-oriented freezing should complement one another.

## Approved portable logistics loop

The agreed player experience is:

1. Produce eligible spoilable goods.
2. Feed the goods and an empty portable shell into a powered packing building.
3. The building automatically loads the goods into a portable cooler/freezer and outputs one loaded unit.
4. Move that unit through ordinary Factorio logistics.
5. Feed it into an unpacking building at the destination.
6. The building returns the goods and reusable empty shell to normal factory logistics.

Packing and unpacking must be automated with inserters and ordinary factory infrastructure. Players should not need to open the portable unit and manually manage its cargo.

The exact batch-sealing rule, machine prototype, capacity, charge duration and progression remain implementation decisions to be resolved in the technical plan. The first implementation should prove one useful portable freezer before adding multiple variants.

## Technical direction selected for validation

The preferred representation is a loaded **item-with-inventory** item containing the actual Factorio item stacks. This avoids serialising and reconstructing arbitrary cargo into a custom manifest.

The empty reusable shell can be an ordinary stackable item. A loaded pod is unstackable because Factorio's **item-with-inventory** prototype has a stack size of one. The packing building creates the loaded pod; the unpacking building empties it and returns an empty shell.

A loaded pod cannot also use an equipment grid: Factorio's inventory-bearing and entity-data-bearing item prototypes are distinct. Therefore, do not base the portable unit on Spidertron or power armour. The chosen direction is an internal battery/charge reserve represented in persistent mod state and charged by the powered packing building. This is a stored-energy gameplay model, not an equipment grid.

The runtime candidate is to track each loaded pod by its unique item number and retain its stable **LuaItem** reference. Factorio documents **LuaItem** as a reference to the specific item data even when the item moves between entities or inventories; a **LuaItemStack** normally refers to a slot and is not suitable as a long-lived identity. The proof of concept must verify the full movement and save/load lifecycle before this becomes production architecture.

The existing preservation scheduler and executor should process the pod's nested inventory. Do not add a second preservation scheduler, a per-tick world scan or per-pod tick handlers. Charge use and preservation recovery should be calculated from elapsed time during bounded scheduler visits.

## Relationship to the existing mod

- Refrigerated storage and handling remain useful for goods waiting within a factory.
- Powered deep-freezing warehouses remain useful as stationary storage infrastructure.
- Portable freezers provide a general logistics option that can travel through native item transport rather than requiring a separate refrigeration integration for each transport mod.
- The special Transport Drones (Continuous) integration is transitional and is planned for retirement after the portable-container replacement is implemented and existing-save handling is verified. The current released integration must remain safe during the transition.
- Do not claim that Transport Drones' virtual cargo can carry loaded nested-inventory items intact. No special support is planned; any such behaviour would need independent proof from the upstream cargo implementation.

## Progression principles

Progression should introduce meaningfully different capabilities, not only successive machines with larger numbers.

A broad conceptual progression remains:

1. **Basic refrigeration:** preserve products locally.
2. **Industrial refrigeration:** improve the scale, capacity or efficiency of factory preservation.
3. **Portable cooling/freezing:** prepare products for transport with a finite preservation reserve.
4. **Advanced deep freezing:** provide a longer-lasting or more efficient capability for demanding cold-chain journeys.

This is a design outline, not a fixed research tree. Exact tiers, unlocks, recipes, energy costs, throughput and preservation rates must be evaluated against Pyanodons progression and actual gameplay.

## Player experience goals

The system should:

- Create worthwhile factory-layout and logistics decisions.
- Let players automate the entire packing, transport and unpacking loop.
- Make transport-oriented preservation valuable when distance, travel time or spoilage pressure creates a real logistics problem.
- Avoid turning every perishable item movement into a compulsory sequence of extra machines and handling steps.
- Feel like a natural extension of Pyanodons rather than a separate logistics network.
- Avoid routine temperature micromanagement.

## Design guardrails

- Do not make freezing mandatory for every transported perishable item by default.
- Keep stationary refrigeration useful; transport-oriented freezing should not make existing refrigeration obsolete.
- Preserve existing equipment, saves and integrations until a deliberate replacement and migration are verified.
- Preserve actual item stacks and their metadata; do not recreate cargo from item names and counts.
- Account for quality, spoilage progress, spoil results and natural transformations.
- Reuse the existing preservation scheduler and keep work bounded.
- Set a deliberate capacity and fixed transport weight for loaded pods. The payload cannot be assumed to change the item's native weight dynamically; avoid turning the pod into an unlimited rocket-cargo exploit.
- Prevent recursive/nested portable pods unless a measured and balanced use case justifies them.
- Keep implementation and testing proportionate to the value and risk of the feature.

## Remaining design questions

These are the decisions the proof of concept and first gameplay pass still need to resolve:

1. **Packing completion:** Should a pod seal when full, after an input-idle interval, on a dedicated seal input, or through a circuit condition? The rule must be deterministic and fully automatable without a player GUI action.
2. **Machine implementation:** Can an assembling-machine-derived entity provide the required scripted input/output flow cleanly, or is a custom inventory entity with a hidden/native power interface simpler? A normal recipe alone must not be assumed to preserve arbitrary input stack metadata in a nested output inventory.
3. **Charge model:** What charge capacity and power draw give useful travel time? The first model should use elapsed-time accounting and a finite reserve; do not simulate every pod every tick.
4. **Product variants:** Does gameplay benefit from both a passive cooler and a powered deep freezer, or should the first release offer one portable freezer and defer variants?
5. **Capacity and weight:** What slot capacity and fixed item weight provide useful hauling without bypassing ordinary logistics or Space Age rocket constraints?
6. **Eligibility:** Which spoilable products can be packed, and which natural transformations or special items must remain excluded?
7. **Progression and balance:** Where does the capability belong in Full Py and PyHardMode, and what costs make it a strategic choice rather than a tax on production?

## Decision record

**14 December 2026 — Product direction**

The maintainer supports the distinction between refrigeration for preservation within factories and deep freezing as a way to prepare products for logistics.

**18 December 2026 — Portable logistics decision**

The maintainer approved a fully automated packing/transport/unpacking loop. Powered buildings load spoilable goods into reusable portable cooler/freezer units; destination buildings unpack them. The units travel as ordinary Factorio items. The special Transport Drones integration is to be sunset after the replacement is implemented and existing-save handling is safe.

The **item-with-inventory** plus **LuaItem** architecture is the selected technical candidate, not yet a proven implementation. The equipment-grid approach was rejected because it does not combine with the required inventory-bearing item type. The next step is the bounded Factorio 2.1 proof of concept described in the technical plan.
