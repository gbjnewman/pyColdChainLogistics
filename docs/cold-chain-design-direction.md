# Cold-chain design direction

**Status:** Working design direction; not an implementation specification  
**Last updated:** 14 December 2026

## Purpose

pyColdChainLogistics should grow into a coherent refrigeration and cold-chain system for Pyanodons, with capabilities that become more sophisticated as the player progresses. Its identity should be more than a collection of equipment that slows spoilage: it should give players useful choices about preserving, handling, storing and moving perishable products.

This document records the current design direction. It does not authorise a particular implementation, recipe, balance value or technology layout.

## Core design distinction

The central distinction is between **preserving goods at a factory** and **preparing goods for logistics**.

- **Refrigeration is primarily local infrastructure.** Refrigerators and refrigerated equipment preserve products while they are stored or handled within a factory or production site. They reduce spoilage without requiring every product to be converted into a different transport form.
- **Deep freezing is a logistics capability.** The longer-term direction is to let players deep-freeze eligible products so they can be moved through the wider logistics network with much less concern about spoilage. At the destination, the goods can be returned to a usable state before production consumes them.

In short:

> Refrigeration keeps products usable within the factory. Deep freezing prepares products to travel through the logistics network.

The distinction is about purpose, not merely temperature or a larger preservation multiplier. Stationary refrigeration and transport-oriented freezing should complement one another.

## Candidate cold-chain logistics loop

A possible implementation of the logistics capability is:

1. Produce an eligible perishable item.
2. Freeze it using suitable equipment.
3. Package or crate it into a transport-ready form, if the chosen design requires packaging.
4. Move it through the player's normal logistics network.
5. Unpack and/or defrost it at the destination.
6. Supply the resulting usable item to downstream production.

Artichorse's December 2026 Mod Portal suggestion is one concrete proposal in this area. It describes freezing, crating and defrosting stages. It is useful community input and should be evaluated against this direction; it is **not yet an accepted implementation specification**. The exact machines, item forms and processing sequence remain open.

## Relationship to the existing mod

The current mod already provides refrigeration tiers and variants for supported storage and handling equipment, as well as powered deep-freezing storage and several logistics integrations.

The future direction should build on those systems rather than replace them:

- Refrigerated storage and handling remain useful for goods waiting within a factory.
- Existing transport integrations remain useful where they provide refrigerated storage or transit.
- Product-oriented freezing would add another option: prepare goods to survive movement through logistics that is not itself refrigerated.
- Powered deep-freezing warehouses remain useful as storage infrastructure; whether and how they participate in preparing transport-ready goods is an open design question.

The existing deep-freezing warehouse is not, by itself, the same mechanic as a portable frozen product state. That distinction should remain clear in future design and documentation.

## Progression principles

Progression should introduce meaningfully different capabilities, not only successive machines with larger numbers.

A broad conceptual progression is:

1. **Basic refrigeration:** preserve products locally.
2. **Industrial refrigeration:** improve the scale, capacity or efficiency of factory preservation.
3. **Freezing:** introduce the ability to prepare eligible products for more demanding preservation and transport.
4. **Deep freezing:** provide an advanced capability for longer or more demanding cold-chain journeys.

This is a design outline, not a fixed research tree. Exact tiers, unlocks, recipes, energy costs, throughput and preservation rates must be evaluated against Pyanodons progression and actual gameplay.

## Player experience goals

The system should:

- Create worthwhile factory-layout and logistics decisions.
- Give players alternatives: improve local refrigeration, change production layout, or invest in a frozen-goods route where it makes sense.
- Make transport-oriented preservation valuable when distance, travel time or spoilage pressure creates a real logistics problem.
- Avoid turning every perishable item movement into a compulsory sequence of extra machines and handling steps.
- Feel like a natural extension of Pyanodons rather than a separate technology tree bolted onto it.

The goal is interesting logistics, not routine temperature micromanagement.

## Design guardrails

- Do not make freezing mandatory for every transported perishable item by default. Establish where it provides a meaningful gameplay benefit.
- Keep stationary refrigeration useful; transport-oriented freezing should not make the existing refrigeration system obsolete.
- Preserve the behaviour of existing equipment, saves and integrations unless a deliberate change is designed and approved.
- Account for item quality, spoilage progress, spoil results and transformations when evaluating any frozen-item representation.
- Reuse existing Factorio and mod logistics systems where practical. Do not add a parallel logistics network without a demonstrated gameplay need.
- Keep runtime work bounded and compatible with the existing preservation scheduler.
- Keep implementation and testing proportionate to the value and risk of the feature.

## Open design questions

These questions need to be resolved before committing to an implementation:

1. **Frozen representation:** Is a frozen product a separate item, a packaged form, or another representation? What is the least fragile approach that works with Factorio inventories, quality and spoilage?
2. **Packaging:** Is crating necessary to make the mechanic understandable and balanced, or does it add handling steps without enough benefit?
3. **Freezing and thawing:** Which machines perform the work, and what are their throughput, energy and processing-time trade-offs?
4. **Spoilage semantics:** How are spoil timers, quality, spoil results and natural transformations handled while goods are frozen, during transit and after thawing?
5. **Logistics compatibility:** Which ordinary transport methods should carry frozen goods, and how should existing refrigerated wagons, platforms and Transport Drones integrations relate to the new capability?
6. **Eligibility:** Which spoilable products can be frozen, and which should retain their natural behaviour or be excluded?
7. **Progression and balance:** Where does the capability belong in Full Py and PyHardMode, and what costs make it a useful strategic choice without making it a tax on production?

These are genuine design decisions, not assumptions to fill in during implementation.

## Current decision record

**Agreed direction — 14 December 2026**

The maintainer supports the distinction between refrigeration for preservation within factories and deep freezing as a way to prepare products for logistics. The mod should develop toward a comprehensive, progressively more capable cold-chain system.

**Not yet decided**

- Whether Artichorse's proposed freezing/crating/defrosting machine sequence is the right implementation.
- Whether frozen products require separate item prototypes or packaging.
- Exact machine designs, recipes, technology unlocks, costs, rates and processing times.
- Which products are eligible and how every spoilage edge case should behave.

The next design step is to evaluate the community proposal against this direction, resolve the material gameplay and technical questions, and validate the smallest useful gameplay loop before expanding it.
