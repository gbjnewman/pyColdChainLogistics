# Transport Drones (Continuous) compatibility

**Status:** Refrigerated Transport Drones (Continuous) 2.1.14 depot storage is implemented in PRs #87–#89. Selectable native/cold-chain transit, source-tier preservation and native spoil-result handling are implemented in PR #92. Native refused/partial delivery, rerouting and reservation conservation are verified in PR #93. PR #94 verifies in-flight cargo save/load and startup-mode transitions. PR #95 verifies populated refrigerated supply/request depots across ordinary reload and configuration rediscovery. PR #96 verifies source/destination preservation independently, populated script-mining and tier rebuilding, force merging, red/green wire connections and script-created blueprint restoration, and deletion of live depot surfaces. PR #97 verifies actual construction-robot placement and populated mining at Mk2, and empty-depot death. PR #98 verifies engine orientation, live inventory configuration and populated-depot death against ordinary depots. PR #99 verifies circuit-gated delivery and script-created blueprint configuration parity. PR #100 verifies actual player build/mining and player-associated rotation/flipping. PR #101 verifies native player settings paste and upstream blueprint tag serialization. PR #102 verifies the registered upstream blueprint setup callback, engine blueprint build and tagged-ghost restoration for ordinary and Mk2 supply/request depots, plus injected upstream companion-creation failure and cleanup paths, in both transit modes. Because the headless fixture invokes the setup callback directly, genuine GUI blueprint selection and native `on_player_setup_blueprint` event dispatch remain manual limitations. PR #104 verifies actual Mk1 → Mk3 and Mk3 → Mk1 supply-depot replacement after drone pickup: the old depot and companions are removed, the replacement rejoins the same road network, and the in-flight cargo retains its identity, count, quality and pickup-time provenance. Cold-chain mode retains the original 5×/20× rate and pickup tick; native mode acquires no cold-chain metadata. Both Core Tests and AAI Loader Tests passed on exact PR head `af89e5ea7c33e92034f588eb62e4fd815043e8de` ([Core run 49113096094](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49113096094); [AAI Loader run 49113096083](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49113096083)). PR #106 verifies actual Py cargo in transit in both Full Py and PyHardMode. Its native and cold-chain 28-case matrices cover three eligible biological items (acetaldehyde, petri-dish bacteria and agar) across Mk1/Mk2/Mk3, all 21 spoilable items in the `py-nuclear` subgroup, and four natural-transformation exclusions (red-hot coke, time crystal, charged auog and charged dingrit). In native mode all 28 cases retain upstream transit freshness semantics. In cold-chain mode the three eligible items receive the expected 5×/10×/20× preservation over the measured 380-tick route; all 25 excluded items transform after pickup and before delivery, with result identity and residual spoil timing checked. The exact PR head passed all five Core jobs and all six AAI Loader jobs ([Core run 49121120611](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49121120611); [AAI Loader run 49121120649](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49121120649)). The merged commit is `7b9f54a4ffdcdfc06e280c4e3d4f232056149ec7`; its post-merge Core and AAI workflows also passed ([Core run 49123707063](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49123707063); [AAI Loader run 49123707059](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49123707059)).

Remaining transit edge cases are prolonged parked holds, failed contextual world-stack placement recovery, and confirmation of the upstream single-payload/mixed-source contract. Performance comparison, final recipe-cost approval and release documentation also remain outstanding.


## 1. Objective

Add optional compatibility between pyColdChainLogistics and **Transport Drones (Continuous)** so perishable item cargo receives the existing refrigeration rates while stored in supported supply/request depots and, when the cold-chain transit mode is selected, while carried by a drone from a refrigerated supply depot.

Initial scope:

- Supply depot (item cargo).
- Request depot (item cargo).
- Refrigeration Mk1, Mk2 and Mk3, using the existing 5x, 10x and 20x rates.
- Keep Transport Drones responsible for depot lifecycle, routing, dispatch, reservations, drone movement and delivery.
- Reuse pyColdChainLogistics' existing preservation eligibility rules and inventory scheduler for depot storage.
- Apply transit preservation at the existing cargo pickup/serialization and delivery/rehydration boundaries; do not model drones as refrigerated inventories.
- Do not edit, fork, vendor or redistribute Transport Drones source files. A narrow runtime wrapper around private 2.1.14 internals inside pyColdChainLogistics is explicitly approved.
- Do not refrigerate drone fuel, declaration/configuration chests, fluid cargo or unrelated depot families.
- Do not add a second scheduler, a per-tick drone scan, a continuous map scan or another per-tick inventory-processing loop.

This is optional compatibility. pyColdChainLogistics must continue to work unchanged when Transport Drones (Continuous) is absent.

## 2. Decision register

| ID | Decision | Status |
|---|---|---|
| D1 | Target the supply depot and request depot item variants only. | Agreed |
| D2 | Provide existing Mk1/Mk2/Mk3 refrigeration rates: 5x/10x/20x. | Agreed |
| D3 | Keep Transport Drones responsible for depot lifecycle, road networks, dispatch, reservations, delivery, blueprints and circuits. | Agreed |
| D4 | Reuse the existing pyColdChain scheduler/executor for depot inventories. Transit spoilage is calculated at existing cargo pickup/delivery boundaries, not by extending the inventory scheduler. | Agreed |
| D5 | Do not edit, fork, vendor or redistribute Transport Drones source files or archive. A narrow runtime compatibility wrapper inside pyColdChainLogistics may call and wrap private internals of the explicitly supported version. | Agreed |
| D6 | The player selects native or cold-chain transit spoilage. Native mode retains upstream's unchanged spoilage percentage during transport. In cold-chain mode, ordinary supply uses normal spoilage; refrigerated Mk1/Mk2/Mk3 supply applies 5x/10x/20x preservation from pickup until delivery. The destination request depot's tier applies only after cargo enters its stock inventory. | Implemented in PR #92; routing and startup-mode transitions verified in PRs #93–#94 |
| D7 | Initially support exactly Transport Drones (Continuous) 2.1.14. Absent is allowed; an enabled but unverified version must fail during settings loading with a clear diagnostic. Extend support only after source review and native verification. | Engineering policy; fixture verified |
| D8 | Retain eight tier-specific cooling units per depot for the initial release, consistent with cargo wagon and shed costs. | Release proposal |
| D9 | Reuse Transport Drones' internal family modules and shared name tables; do not copy their logistics implementation. | Verified by the native integration suite across all five qualities; combined Py profiles verify normal-quality cargo preservation |
| D10 | Implement transit handling by narrowly wrapping the exact 2.1.14 cargo pickup/serialization and delivery/rehydration paths in pyColdChainLogistics. Preserve per-pickup-batch provenance and use the existing cargo lifecycle; do not poll drones or add a second scheduler. | Implemented in PR #92; refusal and rerouting verified in PR #93; in-flight save/load and startup-mode changes verified in PR #94 |
| D11 | Expose a Transport Drones-specific startup string setting, identifier `pycc-transport-drones-transit-spoilage`, with `native` (default) and `cold-chain` choices, only when the supported upstream mod is enabled. Native mode must not install the transit wrappers. Depot storage refrigeration is unaffected by the choice. | Implemented in PR #92; startup-mode transitions verified in PR #94 |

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

Static source review and the native feasibility probe established the depot-family extension seam. Production storage compatibility is implemented in PR #87; the native integration suite was expanded in PR #88 and combined Py profiles were added in PR #89. PR #91 established the ordinary cargo transit baseline on the pinned 2.1.14 implementation. PR #92 implements selectable transit modes using the pinned upstream runtime methods. No upstream API change was requested. Re-inspect the checksum-verified source before changing the private integration seam.

### Relevant Transport Drones source files

| File | Why it matters |
|---|---|
| script/depot_lifecycle/family_registry.lua | Registers entity names to depot libraries; processes startup settings prefixed transport_drones_add_. |
| reference/depot-lifecycle.md, section 1.2 | Documents the external depot-library registration contract. |
| script/depot_families/supply_depot.lua | Existing supply depot implementation. |
| script/depot_families/request_depot.lua | Existing request depot implementation; `take_item` restores cargo spoilage. |
| script/transport_drone/arrival.lua | `process_pickup` records held cargo after collection. |
| script/transport_drone/refused_cargo.lua | `hand_cargo_to` transfers held cargo and accounts for partially accepted deliveries. |
| script/transport_drone/trip_start.lua, script/transport_drone.lua, script/bridge_import.lua | Other held-cargo creation, clearing and transfer paths; review before wrapping. |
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

- The supply implementation captures cargo spoilage information when removing cargo from the supply inventory.
- The drone carries cargo as delivery data rather than as a live Factorio inventory stack.
- The request implementation restores cargo from that delivery data when inserting it into the request stock inventory.
- Native dispatch/delivery was verified on Factorio 2.1.25 in [Core run 48827081022](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48827081022), commit `b29f8e9e3228c1384f495a77e0b140c8dabfa36c` (all eleven CI jobs passed). One ordinary supply/request pair 96 tiles apart transported 100 normal-quality test items (36,000-tick lifetime). Pickup tick 1931, arrival tick 3266, elapsed 1335 ticks; original spoil deadline 29700, arrival deadline 31035. Deadline extension exactly equals elapsed transport time: zero effective ageing. This demonstrates frozen freshness on the tested ordinary pull route, not on every possible upstream cargo lifecycle path.
- Native mode retains that upstream behaviour. Cold-chain mode deliberately introduces transit ageing for supported ordinary supply cargo and reduced ageing at the originating refrigerated supply tier. Apply elapsed ageing exactly once. Other supply families are outside the approved refrigerated-depot scope; do not change their native transit behaviour without a separate decision.
- Transit preservation is per cargo pickup batch, not per drone or destination depot. A drone may carry cargo with different source tiers, pickup times, qualities or freshness; those batches must not be merged in a way that loses their individual spoilage history.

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

The maintainer has explicitly approved a version-locked runtime compatibility patch for the current 2.1.14 implementation; no upstream change or extension request is in scope. Wrap the narrowest existing pickup/serialization and delivery/rehydration functions from pyColdChainLogistics' adapters, preserving the original functions' behaviour and call order. Do not edit the upstream archive or files, copy the upstream family implementation, or add a parallel drone lifecycle. If the exact 2.1.14 source does not provide a safe, testable interception point, stop and report the concrete blocker rather than silently broadening the patch.

## 4. pyColdChainLogistics integration points

The existing depot-storage integration is implemented as a narrow adapter around the existing Transport Drones family libraries and the pyColdChain preservation scheduler. PR #92 added the approved pickup/delivery wrappers to these adapters.

| File | Responsibility |
|---|---|
| shared/transport-drones.lua | Exact supported version, tier/quality names and cargo prototype mappings. |
| compatibility/transport-drones-continued/items.lua | Creates the refrigerated depot items early enough for Transport Drones' request-recipe generation. |
| compatibility/transport-drones-continued/prototypes.lua | Clones the final upstream supply/request prototypes for Mk1–Mk3, including quality-specific cargo chests, recipes, icons and mining metadata. |
| compatibility/transport-drones-continued/supply-adapter.lua | Extends the upstream supply pairing/quality/companion maps, returns its existing supply family library, and installs the shared transit integration once in the upstream runtime context. |
| compatibility/transport-drones-continued/request-adapter.lua | Extends the upstream request stock/declaration/companion maps, returns its existing request family library, without separately installing transit hooks. |
| compatibility/transport-drones-continued/transit.lua | Wraps `process_pickup` and `hand_cargo_to` in cold-chain mode and handles configuration boundaries in both modes. |
| settings.lua | Adds the hidden `transport_drones_add_*` startup registrations and rejects unsupported upstream versions; defines the optional startup transit-mode setting. |
| data.lua and data-final-fixes.lua | Load the early item prototypes and late final-prototype generation in the required order. |
| script/thermal-unlocks.lua | Requires both the native Transport Drones depot recipe and the corresponding cumulative refrigeration tier. |
| control.lua | Tracks only supply front chests and request stock chests; discovers upstream-created companions through the bounded FIFO queue. |
| script/executor.lua and script/scheduler.lua | Existing inventory freshness processing and bounded scheduling; no second scheduler is added. |

The generic thermal prototype generator remains responsible for ordinary refrigeration equipment. Transport Drones needs a dedicated generator because the supply front chest and request stock chest are runtime cargo entities rather than independently crafted equipment.

Only the actual supply front chest and request stock chest enter the existing preservation scheduler, at their fixed Mk1–Mk3 rates. Transit cargo is not tracked as an inventory and is not added to the scheduler; in cold-chain mode its spoilage is adjusted at the existing pickup and delivery boundaries. The supply/request machines, declaration chest, drone chest and fluid cargo remain outside refrigeration.

Transport Drones creates its cargo companions through `surface.create_entity()`, without a separate player/robot build event. The production storage integration queues a one-shot exact-position lookup from the original depot build event. The pending discoveries use a persistent FIFO linked by unit number, with at most 50 records processed per tick; this avoids rescanning and sorting the entire backlog. Existing configuration/load discovery remains responsible for entities already present in a save.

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

The original feasibility probe did not cover production prototypes or preservation. Those were implemented and tested in PR #87; PR #88 expanded the native workload to all five qualities and a 55-depot burst. The combined Py profiles in PR #89 test real acetaldehyde preservation in both depot cargo families. PR #91 additionally verifies ordinary native dispatch, collection, delivery and frozen transit freshness. PRs #92–#94 extend the verified transit coverage, and PR #95 verifies populated refrigerated depot reload in the standalone native profile. Broader lifecycle cases remain outstanding.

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
7. Do not track declaration chests, drone chests, depot machines, fluids or drone cargo in the inventory scheduler. Transit cargo is handled only at its existing pickup/delivery boundaries.
8. Do not add another scheduler, queue per tier, inventory walk, per-tick drone scan or per-tick search.

**Gate result:** the production tracking and bounded discovery path is implemented. PR #88 replaced repeated whole-backlog enumeration/sorting with an O(1) FIFO queue, capped at 50 discoveries per tick. The 55-depot burst test exercises the bounded discovery path. PR #95 saves the settled 55-depot network on a native headless server, then reloads the identical save with unchanged startup settings and with cold-chain transit enabled. Both reloads verify the original depot and companion identities, ownership, network supply, cargo count/quality and freshness, followed by 7,200 ticks of continued preservation checked against the corresponding tier recovery rate (within the configured refresh gap plus two ticks). The dedicated native seam stage passed on `d508aaf19a814be2e36c2b77e89f9d546b298236` ([Core run 48984556842](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48984556842)).

### Block 4A — Implement selectable refrigerated transit (implemented in PR #92; native routing regression in PR #93)

Implement this against the checksum-verified Transport Drones (Continuous) 2.1.14 source snapshot. Do not request upstream changes.

1. Re-read the exact 2.1.14 supply/request runtime functions that remove cargo from a supply inventory, construct or update delivery data, and restore cargo to the request inventory. Record the exact private call sites and payload structure in the implementation PR.
2. Identify the narrowest pickup/serialization and delivery/rehydration boundaries. Add the D11 startup setting with localized names, descriptions and options in all shipped locales, only alongside functioning mode selection. Install pickup/delivery wrappers only in cold-chain mode. Install the one-shot configuration-boundary hook in both modes so existing metadata can be finalized or retired safely when the startup mode changes. Call each original upstream method exactly once and preserve its ordering, return values, error behaviour and all unrelated delivery metadata.
3. At pickup, associate each cargo batch with its originating supply tier and departure tick. Retain the batch's initial spoil progress and enough information to calculate its quality-adjusted spoil lifetime. Reuse the existing item eligibility policy; excluded natural transformations and nuclear items must retain their normal timers.
4. Keep provenance per pickup batch. Do not attach one rate to the drone or whole trip if a drone can collect cargo from more than one supplier. Do not merge batches with different source tiers, pickup ticks or freshness in a way that loses their individual history.
5. At delivery, calculate elapsed game ticks from pickup. For a live pickup stack with spoil progress `p0` and `spoil_tick` at pickup tick `t0`, derive its quality-adjusted full spoil lifetime as `L = (spoil_tick - t0) / (1 - p0)`. The required arrival progress is `p1 = p0 + (t1 - t0) / (L * M)`, where `t1` is the delivery tick and `M` is 1 for ordinary supply, 5 for Mk1, 10 for Mk2 and 20 for Mk3. Restore the equivalent arrival spoil deadline from `p1`; validate the exact Factorio rounding and API semantics in the native tests. Do not assume normal-quality duration for quality cargo.
6. Native mode leaves upstream pickup and delivery methods untouched. On a cold-chain → native startup transition, finalize the accrued cold-chain interval at the configuration boundary, then discard transit metadata so upstream native freezing applies only to the remaining journey. On native → cold-chain, existing in-flight cargo has no trustworthy pickup provenance and remains native until delivery; only later pickups receive cold-chain metadata. A same-mode cold-chain configuration change rebases elapsed spoilage and retains provenance.
7. If cargo reaches or passes expiry before delivery, reproduce Factorio's spoil-result behaviour without reviving it. Account for spoil-result items that themselves spoil during the remaining transit interval; verify the actual Factorio semantics with focused tests.
8. Persist only primitive cargo metadata needed across save/load. Never retain LuaEntity, LuaInventory or LuaItemStack references in transit state. The metadata must survive a save/reload in the same mode and be finalized or ignored safely across a mode transition.
9. Do not run a per-tick drone scan, add a transit scheduler, or walk drone inventories. The additional calculation must occur only at the existing cargo pickup and delivery operations.

**Gate:** actual 2.1.14 dispatch and delivery prove unchanged native transit in the default mode, and normal transit spoilage for ordinary supply plus 5x/10x/20x transit preservation for refrigerated supply in cold-chain mode. Test both startup settings, absent dependency, mode changes with in-flight cargo, and unchanged depot storage behaviour. Mixed-source batches, quality, expiry, save/load in flight and all existing depot lifecycle tests pass. The implementation remains optional when Transport Drones is absent and rejects every unverified version.

### Block 5 — Recipes, progression, balance and presentation (implemented; initial release balance proposed)

1. Reuse the existing Refrigeration Mk1/Mk2/Mk3 technologies and cooling-unit system.
2. Mk1 upgrades the ordinary depot; Mk2 upgrades Mk1; Mk3 upgrades Mk2. Do not consume a second ordinary depot for later tiers.
3. Preserve the native Transport Drones depot research gate as well as the relevant pyColdChain thermal gate. A thermal technology must not bypass the ordinary depot unlock.
4. Review cooling-unit quantities against Transport Drones' configured cargo capacity and the existing chest/warehouse costs. Do not choose a cost solely by analogy without checking capacity.
5. Confirm recipes remain valid when Transport Drones' optional dependencies and supported overhaul combinations alter its prototypes.
6. Reuse existing thermal icon/tint conventions where they fit the multi-entity depot art. Avoid unnecessary new art.
7. Add concise English names/descriptions and reconcile all shipped locale files.
8. Ensure Factoriopedia, recipe, technology and entity descriptions accurately explain both transit modes and that in cold-chain mode the originating refrigerated supply depot controls transit preservation; the destination request tier controls storage after delivery.

**Gate result:** prototype and research-gate checks pass in the supported native, Full Py and PyHardMode configurations. Retain the tested eight-unit cost per tier for the initial release: the original 80-slot versus 48-slot steel-chest comparison scales four units to approximately 6.7, rounded to eight, matching cargo wagons and Py sheds. Costs stay fixed across quality and mod-pack capacity changes, like other refrigeration equipment. This is a balance recommendation for maintainer approval with the release, not a measured playthrough optimum.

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
- Default native mode preserves upstream's frozen transit freshness; cold-chain mode advances ordinary supply cargo at the normal rate from pickup through delivery.
- In cold-chain mode refrigerated supply Mk1/Mk2/Mk3 cargo advances spoilage at 5x/10x/20x preservation respectively, based on its originating supply tier; the destination tier applies only after delivery. In native mode, no transit wrapper changes freshness.
- In cold-chain mode explicit source/destination combinations behave correctly: ordinary supply to Mk3 request uses normal transit then Mk3 storage; Mk1 supply to Mk3 request uses Mk1 transit then Mk3 storage; Mk3 supply to ordinary request uses Mk3 transit then normal storage.
- In cold-chain mode the source tier is captured at pickup; upgrading or downgrading the source depot after pickup does not change an in-flight batch's rate.
- Mixed source tiers and pickup times remain distinct when a drone carries multiple cargo batches; verify whether 2.1.14 can combine multiple suppliers in one trip and preserve separate provenance if it can.
- Expiry during transit produces the correct spoil result and never revives cargo.
- Save/load while a drone carries cargo preserves its source tier, pickup time and spoilage state.
- Combined Full Py/PyHardMode profiles preserve eligible Py spoilable cargo in transit while Py nuclear and approved natural-transformation exclusions keep their normal timers. PR #106 tests three eligible biological items across Mk1/Mk2/Mk3, all 21 spoilable `py-nuclear` items and four natural-transformation exclusions in both native and cold-chain modes. Native mode retains upstream transit freshness semantics; cold-chain mode applies 5×/10×/20× preservation to eligible cargo and verifies all 25 excluded items actually transform after pickup and before delivery, including result identity and residual spoil timing. Both Full Py and PyHardMode matrices passed on exact PR head `2254d942f1e831b1d039985a65cf4f4b51194425` ([Core run 49121120611](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49121120611); [AAI Loader run 49121120649](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49121120649)).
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

**Verified transit acceptance:** PR #92 covers native/cold-chain mode selection, ordinary and Mk1–Mk3 source-tier transit, quality-adjusted spoilage, ordinary spoil chains, natural decay, contextual spoil triggers and native biter-egg hatching. PR #93 covers full refusal, consecutive partial handoffs, rerouting, reservation transfer/clearance, and cargo/freshness conservation. PR #94 passed the generated in-flight server-save matrix in cold-chain → cold-chain, cold-chain → native and native → cold-chain modes. PR #95 additionally verifies save/load with populated refrigerated depot inventories and scheduler rediscovery after a startup-setting change in the standalone native profile. PR #96 extends the dedicated standalone native fixture in both transit modes. The ordinary → Mk3, Mk1 → Mk3 and Mk3 → ordinary routes verify exact arrival freshness followed by 3,600 ticks of destination storage against the destination rate (ordinary unchanged deadline; refrigerated recovery within one configured refresh gap plus two ticks). A separate fixture script-mines populated supply and request depots at Mk1, revives Mk3 and then Mk1 via engine ghosts, accounts for returned and spilled rare-quality cargo, checks its unchanged deadline, and verifies preservation resumes. Force merging preserves owned companions, cargo and both red/green wires. Native engine blueprint capture/build/revival restores both depot families and wires without duplicating cargo, and live surface deletion removes native registrations while the independent copied network continues to preserve cargo. The dedicated integration stage passed on `2ed4abffa9e9566f2740bb8f56f5e00b5ebf2d0d` ([Core run 48986857462](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48986857462)). PR #97 verifies actual construction robots place and mine populated Mk2 supply/request depots in both transit modes, with an ordinary supply depot control, and verifies engine death of empty Mk2 depots. The robot fixture checks genuine pre-mining attempts, exactly one returned depot product, cargo quantity and quality conservation, removal of the owner and companions, and clearance of the native registration. Both ordinary and refrigerated supply depots produce multiple pre-mining events and a native mining product without a matching valid-entity completion observation in this fixture; the product and removal checks establish completion independently. The request depot also produces the entity completion event. Core Tests and AAI Loader Tests passed all eleven jobs on `83b93a7df0ca6e0641a11c895e0557a1a294765c` ([Core run 48998233255](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48998233255)); no production code change was necessary. PR #98 compares ordinary and Mk2 depots in both transit modes: engine rotation/flip and restored orientation preserve companion ownership and road registration; inventory bars, quality filters and request declarations persist, and refrigeration continues to operate. Populated native death matches ordinary depots (zero surviving supply items and seven surviving request items in the tested cases). Authored fast-replacement groups and next-upgrade fields match upstream; runtime machine groups resolve to their own prototype names. Native Mk2-to-Mk3 placed-machine replacement is unavailable for both families, although the supply front chest itself permits a fast replacement. That chest-only capability does not establish safe full-depot automatic upgrading; no automatic tier-upgrade mechanism is introduced. Both workflows passed on `2e7438ea6e9cbf455bc00886302fdc8da68e4ba4` ([Core run 49062437005](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49062437005)). PR #99 passes real circuit-disabled and resumed deliveries in ordinary and Mk2 supply/request cases in both transit modes. Script-created blueprint capture/revival restores the supply bar and both exact quality filters, while the ordinary and Mk2 request copies both have the default stock bar (81), no stock filters and no request declaration slots. This is parity for script capture, not evidence of player-generated hidden tags. Both workflows passed on `d589be817f9effa31c4711579aa708f1ec200dad` ([Core run 49066914036](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49066914036)). PR #100 runs an isolated Factorio 2.1.25 headless player scenario in both transit modes. Ordinary and Mk2 supply/request depots pass actual placement, player-associated orientation, preservation, pre-mining and completion events, mining item and exact cargo quantity/quality/freshness conservation, and full registration and companion cleanup. Both pre-merge and post-merge workflows passed; main commit `d6f16589fe789b78a110b2906aa746e1b212c05e` ([Core run 49072826579](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49072826579)). PR #101 verifies genuine player settings paste through the native event and upstream blueprint tag serialization. PR #102 invokes the registered upstream blueprint setup callback with a real player and blueprint stack, verifies the resulting tag payload through engine blueprint build and tagged-ghost revival for ordinary and Mk2 supply/request depots in both transit modes, and injects failures into the upstream drone-chest, item-companion and front-pair constructors, including partial item-companion cleanup. Both Core Tests and AAI Loader Tests passed on exact head `d1c979d432faaf270d9d5fc110aa51bbeeed9a6c` ([Core run 49108626240](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49108626240); [AAI Loader run 49108626233](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49108626233)). The headless fixture directly invokes the registered blueprint setup callback; genuine GUI blueprint selection and native `on_player_setup_blueprint` event dispatch remain manual limitations. PR #104 exercises actual source-depot mining and engine-ghost revival after a real drone pickup in both directions (Mk1 → Mk3 and Mk3 → Mk1). It verifies old companion and registration cleanup, same-network replacement registration, unchanged in-flight item/count/quality, the original pickup tick and 5×/20× rate in cold-chain mode, no transit metadata in native mode, and the final delivery checks. Both Core Tests and AAI Loader Tests passed on exact PR head `af89e5ea7c33e92034f588eb62e4fd815043e8de` ([Core run 49113096094](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49113096094); [AAI Loader run 49113096083](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/49113096083)). Prolonged parked holds, failed contextual world-stack placement recovery, and confirmation of the upstream single-payload/mixed-source contract remain open.

**Gate:** all relevant existing tests plus the dedicated integration suite pass; no tests are skipped or silently incomplete.

### Block 7 — Optional performance investigation (deferred; not a release blocker)

1. Measure baseline Transport Drones depots without pyColdChain and with ordinary (non-refrigerated) depots.
2. Measure refrigerated supply and request depots at all three tiers.
3. Use generated workloads at representative counts and inventory sizes, including a larger stress case and mixed tiers. Record cargo slots, tracked entries, scheduler work units, maximum refresh interval, queue size, memory and profiler timings.
4. Confirm each cargo chest enters the existing scheduler once and is processed within the existing slot budget.
5. Confirm ordinary Transport Drones depots incur no additional inventory preservation work, native mode has no transit wrapper work, and cold-chain mode adds only bounded pickup/delivery work.
6. Measure the additional work at actual cargo pickup and delivery, and confirm it scales with cargo batches processed rather than drones per tick.
7. Confirm no extra per-tick surface/entity/drone scans, duplicate inventory handles, per-slot prototype lookups or tier-multiplied scheduler work.
8. Compare equivalent workloads and report measured differences. Do not use machine-specific absolute timings as CI pass/fail thresholds.
9. Keep synthetic scheduler measurements distinct from whole-factory UPS measurements.

**Gate:** bounded work and no material regression relative to the equivalent existing scheduler workload.

### Block 8 — Documentation, release and handoff (candidate 1.4.0)

1. Version 1.4.0 candidate updates README, changelog, in-game setting descriptions and Mod Portal listing files. The live listing and publication remain pending maintainer approval.
2. Document the exact Transport Drones versions tested and any unsupported-version behaviour.
3. Document both transit modes, the native default, and that in cold-chain mode the originating refrigerated supply depot determines transit preservation while the destination request depot's tier applies after delivery.
4. Verify the release ZIP contains the compatibility modules and no test fixtures or upstream Transport Drones source.
5. Run the full existing CI matrix and the dedicated integration configuration against the exact release commit.
6. Prepare a normal pull request. Do not merge or publish without the user's approval.
7. Update TODO milestones and this plan if implementation decisions or supported versions change.

**Completion:** the tested release package, documentation and advertised compatibility all describe the same behaviour.

## 6. Hard constraints

- Do not edit, fork, vendor or redistribute Transport Drones' repository, source files or source archive.
- The approved implementation may wrap private runtime functions from exactly Transport Drones (Continuous) 2.1.14 inside pyColdChainLogistics adapters. Keep the wrappers narrow, install them once, and reject unverified versions.
- Do not copy its supply/request family implementation into pyColdChain.
- Do not rewrite the pyColdChain scheduler or executor for transit; use the scheduler only for actual depot inventories.
- Do not add another per-tick inventory-processing loop, drone scan or continuous entity scan.
- Refrigerate only item cargo from the supported supply/request depot families. Native transit mode preserves upstream behaviour. In cold-chain mode apply transit preservation only to cargo originating at a refrigerated supply depot; supported ordinary supply uses the normal spoilage rate. The destination request tier applies after delivery.
- Do not refrigerate fluid cargo, drone fuel, declaration/configuration chests, drone inventories or unrelated depot families.
- Do not test against the user's personal Factorio save.
- Do not invent test results. Static inspection, prototype validation and runtime testing must be reported separately.
- Find and fix root causes; no silent fallbacks that leave depots placed but nonfunctional.
- Keep changes on a feature branch and submit a PR. Do not merge without explicit approval.

