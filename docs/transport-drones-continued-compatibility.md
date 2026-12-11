# Transport Drones (Continuous) compatibility

**Status:** Production integration for Transport Drones (Continuous) 2.1.14 was implemented in [PR #87](https://github.com/gbjnewman/pyColdChainLogistics/pull/87). The bounded discovery queue was optimized in [PR #88](https://github.com/gbjnewman/pyColdChainLogistics/pull/88). [PR #89](https://github.com/gbjnewman/pyColdChainLogistics/pull/89) adds combined Full Py and PyHardMode validation and fixes Py's multi-product mining-result representation. The combined profiles and existing regression suites passed on the PR #89 code head before this documentation update. Remaining acceptance work is actual drone delivery/transit spoilage, save/load of refrigerated depots with cargo, dedicated performance comparison, final recipe-cost approval and release documentation.


## 1. Objective

Add optional compatibility between pyColdChainLogistics and **Transport Drones (Continuous)** so perishable items stored in its two item-handling depot types can receive the existing pyColdChain refrigeration rates.

Initial scope:

- Supply depot (item cargo).
- Request depot (item cargo).
- Refrigeration Mk1, Mk2 and Mk3, using the existing 5x, 10x and 20x rates.
- Use Transport Drones' existing logistics implementation.
- Use pyColdChainLogistics' existing preservation scheduler and executor.
- Do not modify, fork, vendor or patch Transport Drones.
- Do not refrigerate drones, fuel, declaration/configuration chests, fluid depots or items while they are in transit.
- Do not add a second scheduler, a continuous map scan, or another per-tick inventory-processing loop.

This is optional compatibility. pyColdChainLogistics must continue to work unchanged when Transport Drones (Continuous) is absent.

## 2. Decision register

| ID | Decision | Status |
|---|---|---|
| D1 | Target the supply depot and request depot item variants only. | Agreed |
| D2 | Provide existing Mk1/Mk2/Mk3 refrigeration rates: 5x/10x/20x. | Agreed |
| D3 | Keep Transport Drones responsible for depot lifecycle, road networks, dispatch, reservations, delivery, blueprints and circuits. | Agreed |
| D4 | Reuse the existing pyColdChain scheduler/executor. | Agreed |
| D5 | Do not modify or fork Transport Drones. | Agreed |
| D6 | Do not preserve cargo while it is being carried by a drone. | Agreed |
| D7 | Initially support exactly Transport Drones (Continuous) 2.1.14. Absent is allowed; an enabled but unverified version must fail during settings loading with a clear diagnostic. Extend support only after source review and native verification. | Engineering policy; fixture verified |
| D8 | Recipe cooling-unit costs and exact player-facing names/order remain to be decided after prototype and balance inspection. | Open |
| D9 | Reuse Transport Drones' internal family modules and shared name tables; do not copy their logistics implementation. | Verified by the native integration suite across all five qualities; combined Py profiles verify normal-quality cargo preservation |

Do not silently convert an open item into a decision.

## 3. Source baseline and provenance

Research source:

- Archive: Transport_Drones_Continued_Fixed_2.1.14.zip
- Mod ID from its info.json: Transport_Drones_Continued_Fixed
- Display name: Transport Drones (Continuous)
- Version: 2.1.14
- Factorio version: 2.1
- Declared base dependency: Factorio 2.1.23 or later
- SHA-256: 6b5dd5771e6228b4c793d2d70b80a86b753443623490dc949e9d09255c9a4ebd

The archive is research material, not a file to commit to pyColdChainLogistics. Do not redistribute or vendor the upstream ZIP. If it is not available in a later chat, retrieve the same release from:

https://mods.factorio.com/mod/Transport_Drones_Continued_Fixed/downloads

Verify the checksum before relying on it. If the Mod Portal no longer provides that exact archive, record the new version and checksum and repeat the relevant source review.

Static source review and the native feasibility probe established the upstream extension seam. Production compatibility is implemented in PR #87; the native integration suite was expanded in PR #88 and the combined Py profiles are added in PR #89. The remaining delivery/transit and refrigerated-depot save/load acceptance is still open.

### Relevant Transport Drones source files

| File | Why it matters |
|---|---|
| script/depot_lifecycle/family_registry.lua | Registers entity names to depot libraries; processes startup settings prefixed transport_drones_add_. |
| reference/depot-lifecycle.md, section 1.2 | Documents the external depot-library registration contract. |
| script/depot_families/supply_depot.lua | Existing supply depot implementation. |
| script/depot_families/request_depot.lua | Existing request depot implementation. |
| script/depot_front.lua | Pairs a supply machine with its front chest. |
| script/depot_mixins/companion_chests.lua | Creates request depot drone, declaration and stock chests. |
| shared.lua | Name maps that determine front-chest pairing, quality and companion-family selection. |
| data/entities/transport_depot/depot_supply.lua | Supply depot machine, front chest prototypes, item and recipe. |
| data/entities/transport_depot/depot_request.lua | Legacy request depot prototype and recipe source. |
| data/entities/transport_depot/depot_pairs.lua | Creates the item/fluid split, including request-depot-item and its hidden stock/declaration chests. |
| data/entities/transport_depot/depot_chests.lua | Generates quality-scaled depot chest prototypes. |

### Confirmed Transport Drones mechanics

**Supply depot**

- Player-facing item: supply-depot.
- Place-result machine: supply-depot-machine.
- The visible/front cargo chest is a separate entity. Its quality is encoded in its prototype name, such as the quality-specific supply-depot-chest names.
- The machine and front chest are paired by script/depot_front.lua.
- The supply family stores the front chest as depot.entity and reads cargo from its output inventory.
- Relevant name maps include shared.chest_front_name, shared.chest_front_owner, shared.chest_front_level and shared.companion_family.

**Request depot**

- Item depot entity/item: request-depot-item.
- Runtime creation makes a drone chest and, for item depots, a declaration chest plus a stock chest.
- Actual cargo is in the hidden stock chest, whose quality-specific prototypes are based on request-depot-stock-chest.
- The declaration chest has inventory_size = 0; it holds request configuration, not cargo.
- The drone chest stores drones, not cargo.
- request_depot:get_output_inventory() returns the stock chest inventory when it exists.
- Relevant name maps include shared.item_depot_chests and shared.companion_family.

**Spoilage during transport**

- The supply implementation captures the cargo's spoil percentage when removing it from the supply inventory.
- The drone carries the spoilage value as delivery data rather than as a live Factorio inventory stack.
- The request implementation inserts the cargo using that spoilage value.
- Therefore this feature should preserve cargo only while it is in the depot inventory. Do not alter the drone's transit behaviour.

### Existing extension seam and its limitation

Transport Drones' family_registry.lua scans startup settings whose names begin with transport_drones_add_. The suffix is treated as an entity name, and the setting value is passed to require() to load a depot library. The library must provide:

- corpse_offsets table
- metatable table
- new() function
- on_removed() function
- update() function

Transport Drones' lifecycle assembly later injects its shared runtime dependencies into every registered library.

This is a real extension seam, documented in its own reference material. It does **not**, by itself, declare that a new name is an alias of the existing supply or request family. The current family implementations also consult Transport Drones' internal shared.lua name maps to find their paired and companion entities.

The feasibility fixture demonstrates that an adapter can:

1. Load the existing supply or request family library from the Transport Drones mod namespace.
2. Extend the appropriate Transport Drones shared name maps for the new refrigerated entity and companion names.
3. Return the existing family library through the transport_drones_add_<entity-name> startup setting.

This avoids reimplementing logistics behaviour, but relies on internal module paths and shared tables. The headless probe demonstrates the required runtime behaviour on exactly 2.1.14. This is a version-coupled integration, not a stable public API.

If this seam cannot be used safely, stop and reassess. Do not copy the supply/request depot implementation into pyColdChainLogistics. The alternatives are to request a small supported upstream extension point or abandon the integration.

## 4. pyColdChainLogistics integration points

The production integration is implemented as a narrow adapter around the existing Transport Drones family libraries and the existing pyColdChain preservation scheduler.

| File | Responsibility |
|---|---|
| shared/transport-drones.lua | Exact supported version, tier/quality names and cargo prototype mappings. |
| compatibility/transport-drones-continued/items.lua | Creates the refrigerated depot items early enough for Transport Drones' request-recipe generation. |
| compatibility/transport-drones-continued/prototypes.lua | Clones the final upstream supply/request prototypes for Mk1–Mk3, including quality-specific cargo chests, recipes, icons and mining metadata. |
| compatibility/transport-drones-continued/supply-adapter.lua | Extends the upstream supply pairing/quality/companion maps and returns its existing supply family library. |
| compatibility/transport-drones-continued/request-adapter.lua | Extends the upstream request stock/declaration/companion maps and returns its existing request family library. |
| settings.lua | Adds the hidden `transport_drones_add_*` startup registrations and rejects unsupported upstream versions. |
| data.lua and data-final-fixes.lua | Load the early item prototypes and late final-prototype generation in the required order. |
| script/thermal-unlocks.lua | Requires both the native Transport Drones depot recipe and the corresponding cumulative refrigeration tier. |
| control.lua | Tracks only supply front chests and request stock chests; discovers upstream-created companions through the bounded FIFO queue. |
| script/executor.lua and script/scheduler.lua | Existing inventory freshness processing and bounded scheduling; no second scheduler is added. |

The generic thermal prototype generator remains responsible for ordinary refrigeration equipment. Transport Drones needs a dedicated generator because the supply front chest and request stock chest are runtime cargo entities rather than independently crafted equipment.

Only the actual supply front chest and request stock chest enter the preservation scheduler, at their fixed Mk1–Mk3 rates. The supply/request machines, declaration chest, drone chest, fluids and drone cargo in transit are not tracked.

Transport Drones creates its cargo companions through `surface.create_entity()`, without a separate player/robot build event. The production integration queues a one-shot exact-position lookup from the original depot build event. The pending discoveries use a persistent FIFO linked by unit number, with at most 50 records processed per tick; this avoids rescanning and sorting the entire backlog. Existing configuration/load discovery remains responsible for entities already present in a save.

## 5. Implementation worklist

The [active backlog](../TODO.md) tracks these milestones. Work in this order.

### Block 1 — Prove the integration seam (verified in feasibility PR #86 and production PR #87)

Before building the prototype matrix:

1. Confirm optional dependency and load order when Transport Drones is installed, including that pyColdChain data-final-fixes runs after the depot prototypes.
2. Confirm how pyColdChain can add the required startup string-setting prototypes and how Transport Drones reads them.
3. Prove cross-mod require() can load the exact Transport Drones family module paths from an adapter in pyColdChain.
4. Prove the adapter sees and can extend the same Transport Drones shared tables used by its family implementation.
5. Register a temporary/test supply entity name and request entity name using the extension settings.
6. Verify each entity resolves to the correct existing family library, receives normal injected runtime dependencies and completes construction, road attachment, first update, removal and save/load.
7. Verify supply machine/front-chest pairing in both build orders (including chest-first blueprint ghost revival) and request stock/declaration/drone companion creation.
8. Verify unsupported or absent Transport Drones versions do not silently produce inert depots or missing prototypes.

**Gate result:** passed. The standalone `test-fixtures/transport-drones-seam` fixture, driven by `scripts/probe_transport_drones.sh`, demonstrated both original family libraries operating new names without copying or modifying their implementation on Factorio 2.1.25.

- [Core run 48743406801](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48743406801), commit `f225ce20088b371ca9983f4763c9e6212177f7f9`: archive checksum, absence control, cross-mod registration, shared-map visibility, injected dependency lookup, machine-first construction, chest-first ghost revival, request companion ownership, common road network, supply publication, explicit updates, populated save reload and removal all passed. All nine required CI jobs passed on that commit.
- [Core run 48746398616](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48746398616), commit `b77684fb1bddb3e43a0db167be22551f69b0f877`: the extended native probe passed the positive and absent cases and rejected the actual published 2.1.13 release during settings loading, both for a fresh game and a populated 2.1.14 save. The negative test uses a separate installation and requires the precise diagnostic, not merely a nonzero process exit.
- The production dependency and exact-version guard are implemented in `settings.lua`, `data.lua` and `data-final-fixes.lua`. Absence remains supported; an enabled version other than 2.1.14 is rejected with a clear diagnostic.
- Initial version policy: absence is allowed; an enabled unverified version is rejected explicitly before generating prototypes or loading a save. This deliberately prevents the mod combination from loading until the upstream version is supported, rather than silently dropping existing depot prototypes. Future versions require review and native tests before expanding the allowlist. Disabling Transport Drones in a save that contains refrigerated depots is a separate migration risk and is not established as safe.
- The test-only observer accesses actual upstream-owned companion references through the injected `get_depot` callback. No production remote observer is required by this experiment.

The original feasibility probe did not cover production prototypes or preservation. Those were implemented and tested in PR #87; PR #88 expanded the native workload to all five qualities and a 55-depot burst. The combined Py profiles in PR #89 test real acetaldehyde preservation in both depot cargo families. Actual drone dispatch/collection/delivery, cargo spoilage during transit, save/load of already-refrigerated depots, and several broader lifecycle cases remain unverified.

### Block 2 — Design and generate prototypes (implemented in PR #87; combined Py prototype validation in PR #89)

1. Define collision-free, consistent names for the refrigerated supply machine/item/front chest and refrigerated request item/entity/stock chest.
2. Create a dedicated compatibility prototype module loaded only when the supported Transport Drones dependency is present.
3. Generate supply variants as a coordinated machine/item/recipe plus front-chest prototype family. Preserve the existing machine/front-chest pairing model.
4. Generate request variants from the item half (request-depot-item), with their own item/recipe/entity and tier-specific stock chest prototypes.
5. Reuse the existing request declaration chest and drone chest. Do not create refrigerated variants of either.
6. Preserve the original depot collision, selection, health, direction, crafting, fuel, circuit, wire, animation, corpse and mining behaviour.
7. Preserve all Transport Drones quality levels. Supply front-chest names encode quality; request stock chest selection is based on the request entity's quality. Generate the correct tier/quality name maps and capacities.
8. Derive inventory capacities from the actual Transport Drones quality settings/prototypes, not copied constants.
9. Ensure the item mined from each refrigerated depot is the corresponding refrigerated item, and that blueprints can revive either half of the supply pair correctly.
10. Ensure no Transport Drones-specific prototypes or settings are emitted when that mod is absent.

**Gate result:** implemented. The native suite validates all five quality-specific cargo variants against final upstream prototypes. PR #89 additionally validates the generated supply/request depot matrix against Full Py and PyHardMode final prototype data, including preservation of Py mining byproducts represented through `minable.results`. The upstream source prototypes are not modified.

### Block 3 — Add the family adapters (implemented in PR #87)

1. Add one narrowly scoped supply adapter and one request adapter in pyColdChainLogistics.
2. Each adapter returns the existing Transport Drones family library; do not implement its new, update or on_removed behaviour again.
3. Extend only the required shared maps:
   - Supply: machine-to-front-chest names, front-chest-to-machine ownership, front-chest quality levels, and companion-family identification.
   - Request: item-depot-to-declaration/stock chest mapping and companion-family identification.
4. Add startup extension settings for every entity name that Transport Drones must recognise, including supply machine names and all front-chest quality names, plus each request item entity name.
5. Verify the startup setting value points to the correct adapter module and that the library registration is complete before any build event.
6. Apply a deliberate version-support policy. Do not silently bind an untested future Transport Drones release to private module paths.
7. Do not add a runtime remote interface unless the proof of concept demonstrates it is necessary.

**Gate result:** implemented and covered by the native seam tests. The adapters return the existing upstream family libraries; they do not reimplement depot lifecycle behaviour.

### Block 4 — Connect cargo inventories to pyColdChain (implemented in PRs #87 and #88)

1. Add only supply front-chest and request stock-chest prototypes to pyColdChain's runtime tracking map.
2. Assign each cargo entity the existing container inventory type and its fixed tier rate.
3. Resolve the tier/name mapping once; do not perform prototype lookups per slot or per tick.
4. Add targeted post-build discovery for the companion cargo entity created by Transport Drones. Prefer a one-shot deferred lookup at the depot's exact position and expected cargo prototype names over any map-wide scan; prove it works regardless of mod event-handler order.
5. Use the existing initial/configuration entity scan to discover existing cargo chests after load.
6. Let the existing executor invalidate destroyed inventories and clean stale entries. Add explicit cleanup only if a test demonstrates it is required.
7. Do not track declaration chests, drone chests, depot machines, fluids or drone cargo in transit.
8. Do not add another scheduler, queue per tier, inventory walk or per-tick search.

**Gate result:** the production tracking and bounded discovery path is implemented. PR #88 replaced repeated whole-backlog enumeration/sorting with an O(1) FIFO queue, capped at 50 discoveries per tick. The 55-depot burst test exercises the bounded discovery path. A dedicated post-save/reload test with refrigerated depots and nonempty cargo remains open.

### Block 5 — Recipes, progression, balance and presentation (implemented; cost decision remains open)

1. Reuse the existing Refrigeration Mk1/Mk2/Mk3 technologies and cooling-unit system.
2. Mk1 upgrades the ordinary depot; Mk2 upgrades Mk1; Mk3 upgrades Mk2. Do not consume a second ordinary depot for later tiers.
3. Preserve the native Transport Drones depot research gate as well as the relevant pyColdChain thermal gate. A thermal technology must not bypass the ordinary depot unlock.
4. Review cooling-unit quantities against Transport Drones' configured cargo capacity and the existing chest/warehouse costs. Do not choose a cost solely by analogy without checking capacity.
5. Confirm recipes remain valid when Transport Drones' optional dependencies and supported overhaul combinations alter its prototypes.
6. Reuse existing thermal icon/tint conventions where they fit the multi-entity depot art. Avoid unnecessary new art.
7. Add concise English names/descriptions and reconcile all shipped locale files.
8. Ensure Factoriopedia, recipe, technology and entity descriptions explain the refrigeration tier without implying that drones preserve items in transit.

**Gate result:** prototype and research-gate checks pass in the supported native, Full Py and PyHardMode configurations. The current eight-cooling-unit cost is explicitly a proposal based on normal-quality cargo capacity, not an approved final balance decision. Final cost/order review remains open.

### Block 6 — Automated integration and regression tests

Dedicated generated-world Factorio Test coverage exists for the exact supported Transport Drones version. The ordinary matrix remains independent; separate combined profiles add Full Py + Transport Drones and PyHardMode + Transport Drones.

Prototype coverage:

- Transport Drones absent: no extra prototypes/settings; existing configurations unchanged.
- Transport Drones present: all names unique and correctly paired.
- Supply machine/front-chest and request machine/stock-chest prototypes retain expected properties.
- Quality-specific capacities and name mappings are correct.
- Recipes, items, place results, mining results, ingredients and research gates are correct.
- No declaration/drone chest is refrigerated or altered.

Runtime coverage:

- Player build, robot build and script build.
- Supply machine-first and chest-first/blueprint revival orders.
- Request depot creates exactly the expected drone, declaration and stock companions.
- Road connection, registration, dispatch, collection and delivery work normally.
- Mk1/Mk2/Mk3 apply 5x/10x/20x preservation to cargo in the correct chest.
- Ordinary depots retain ordinary spoilage.
- Cargo freshness/spoilage is retained correctly through drone transit; transit is not refrigerated.
- Quality levels: normal, uncommon, rare, epic and legendary.
- Upgrade/downgrade tier transitions preserve inventory, quality and spoilage deadlines.
- Mining, death, robot mining, replacement and failed companion creation do not duplicate, delete or strand cargo.
- Rotation, flipping, circuits, wires, filters, request declarations and blueprints still work.
- Save/load, configuration change and supported Transport Drones version changes do not lose registration or scheduler state.
- Force/surface behaviour is correct where applicable.

**Current verified coverage:**

- Standalone Transport Drones integration runs with Quality enabled and tests normal, uncommon, rare, epic and legendary cargo across Mk1–Mk3 and both depot families.
- The native integration fixture exercises a 55-depot construction burst, supply/request lifecycle, road attachment, chest-first supply revival, request companion ownership, bounded discovery, preservation and teardown.
- Combined Full Py + Transport Drones and PyHardMode + Transport Drones profiles validate final prototypes and research, then preserve real Py acetaldehyde in both supply and request inventories. These Py profiles have Quality disabled, so their runtime quality case is normal; the standalone profile covers all five qualities.
- The combined Py profiles also run the existing Py preservation/freeze suite. On the PR #89 code head, Factorio reported both combined tests passed; the Full Py run passed at tick 27241 and the PyHardMode run at tick 54241.
- The Py prototype validator compares the generated mining definition with the final upstream definition after replacing only the depot item, preserving Py byproducts in `minable.results`.

**Still unverified acceptance:** actual drone dispatch/collection/delivery and normal spoilage during transit; save/load after refrigerated depots have been built and contain cargo; player/robot mining and replacement; tier transitions; and the remaining circuit/blueprint/force/surface cases listed above.

**Gate:** all relevant existing tests plus the dedicated integration suite pass; no tests are skipped or silently incomplete.

### Block 7 — Performance validation (remaining)

1. Measure baseline Transport Drones depots without pyColdChain and with ordinary (non-refrigerated) depots.
2. Measure refrigerated supply and request depots at all three tiers.
3. Use generated workloads at representative counts and inventory sizes, including a larger stress case and mixed tiers. Record cargo slots, tracked entries, scheduler work units, maximum refresh interval, queue size, memory and profiler timings.
4. Confirm each cargo chest enters the existing scheduler once and is processed within the existing slot budget.
5. Confirm ordinary Transport Drones depots incur no additional preservation work.
6. Confirm no extra per-tick surface/entity scans, duplicate inventory handles, per-slot prototype lookups or tier-multiplied scheduler work.
7. Compare equivalent workloads and report measured differences. Do not use machine-specific absolute timings as CI pass/fail thresholds.
8. Keep synthetic scheduler measurements distinct from whole-factory UPS measurements.

**Gate:** bounded work and no material regression relative to the equivalent existing scheduler workload.

### Block 8 — Documentation, release and handoff (remaining)

1. Update README compatibility information, changelog, in-game text and Mod Portal description.
2. Document the exact Transport Drones versions tested and any unsupported-version behaviour.
3. Document that only depot storage is refrigerated, not drone transit.
4. Verify the release ZIP contains the compatibility modules and no test fixtures or upstream Transport Drones source.
5. Run the full existing CI matrix and the dedicated integration configuration against the exact release commit.
6. Prepare a normal pull request. Do not merge or publish without the user's approval.
7. Update TODO milestones and this plan if implementation decisions or supported versions change.

**Completion:** the tested release package, documentation and advertised compatibility all describe the same behaviour.

## 6. Hard constraints

- Do not modify Transport Drones' repository or source archive.
- Do not copy its family implementation into pyColdChain.
- Do not rewrite the pyColdChain scheduler or executor for this feature.
- Do not add another per-tick inventory-processing loop or continuous entity scan.
- Do not refrigerate fluid depots, buffer/active/storage depots, dispatcher/fuel depots, drone inventories or cargo in transit.
- Do not test against the user's personal Factorio save.
- Do not invent test results. Static inspection, prototype validation and runtime testing must be reported separately.
- Find and fix root causes; no silent fallbacks that leave depots placed but nonfunctional.
- Keep changes on a feature branch and submit a PR. Do not merge without explicit approval.

