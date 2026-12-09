# Transport Drones (Continuous) compatibility

**Status:** Planned; implementation is blocked until the Priority 0 repository structural reorganisation in the tracked TODO is complete.  
**Last updated:** 2026-12-09  
**Repository:** gbjnewman/pyColdChainLogistics  
**Planning branch:** docs/transport-drones-compatibility-plan  
**Planning snapshot:** main at 17ac6859b6fec7f2c0a0e40c717fd079ec95f566. See the [engineering baseline](baselines/00c8ea48.md) for the pre-reorganisation evidence.

**Current pyColdChainLogistics version:** 1.3.1

> This is the handoff source of truth for this feature. A new chat should read this file and the matching section in the tracked TODO before proposing work or asking the user for context. The repository structural reorganisation in Priority 0 of the TODO is a prerequisite; do not start the implementation blocks below until it is complete.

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
| D7 | Initial source baseline is Transport Drones (Continuous) 2.1.14. | Research baseline only; support policy not final |
| D8 | Recipe cooling-unit costs and exact player-facing names/order remain to be decided after prototype and balance inspection. | Open |
| D9 | Reuse of Transport Drones' internal family modules and shared name tables must be proven in a headless integration test before implementation proceeds. | Blocking |

Do not silently convert an open item into a decision.

## 3. Source baseline and provenance

The user supplied:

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

Static source review has been completed. Runtime compatibility has **not** been demonstrated.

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

The proposed adapter may therefore need to:

1. Load the existing supply or request family library from the Transport Drones mod namespace.
2. Extend the appropriate Transport Drones shared name maps for the new refrigerated entity and companion names.
3. Return the existing family library through the transport_drones_add_<entity-name> startup setting.

This avoids reimplementing logistics behaviour, but relies on internal module paths and shared tables. Treat it as version-coupled until a headless test proves the require/cache/environment behaviour and the complete lifecycle. Do not claim this is a stable public API.

If this seam cannot be used safely, stop and reassess. Do not copy the supply/request depot implementation into pyColdChainLogistics. The alternatives are to request a small supported upstream extension point or abandon the integration.

## 4. pyColdChainLogistics integration points

Current code already provides the refrigeration rates and runtime machinery:

| File | Existing responsibility |
|---|---|
| shared/thermal.lua | Tier definitions, rates and ordinary equipment descriptors. |
| prototypes/thermal.lua | Generic refrigerated prototype generation. |
| data-final-fixes.lua | Late prototype compatibility work. |
| control.lua | Builds the TRACKED entity map, registers built entities and performs initial entity discovery. |
| script/executor.lua | Inventory processing, spoilage recovery and cached inventory access. |
| script/scheduler.lua | Bounded, scheduled work. |
| tests/storage.lua, tests/preservation.lua, tests/compatibility.lua | Existing test patterns. |
| .github/workflows/test.yml | Current regression workflow. |

The generic thermal prototype generator is not a direct fit. It expects an ordinary equipment prototype with a corresponding item and recipe whose place_result is the ordinary entity. The supply front chest and request stock chest are runtime cargo entities, not independently crafted equipment items. A dedicated Transport Drones prototype generator is therefore likely required.

Runtime preservation should register only the actual cargo chest entity names as ordinary container inventories with the appropriate fixed tier rate. Reuse the existing executor and scheduler. Do not track the supply machine, request machine, request declaration chest or drone chest as cargo.

A discovery issue must be solved explicitly: Transport Drones creates the supply front chest and request stock chest through surface.create_entity(). Those companion creations do not themselves provide the normal player/robot build event that pyColdChain can rely on. The likely low-cost solution is a targeted, one-shot discovery associated with the original depot build event, after the companion has been created. Existing initial/configuration scans can recover already-placed depots on load. Prove event ordering and discovery timing; do not add a continuous surface scan.

## 5. Implementation worklist

The authoritative checkboxes are in the Transport Drones section appended to TODO.md. Work in this order.

### Block 1 — Prove the integration seam (blocking)

Before building the prototype matrix:

1. Confirm optional dependency and load order when Transport Drones is installed.
2. Confirm how pyColdChain can add the required startup string-setting prototypes and how Transport Drones reads them.
3. Prove cross-mod require() can load the exact Transport Drones family module paths from an adapter in pyColdChain.
4. Prove the adapter sees and can extend the same Transport Drones shared tables used by its family implementation.
5. Register a temporary/test supply entity name and request entity name using the extension settings.
6. Verify each entity resolves to the correct existing family library and completes construction, update, removal and save/load.
7. Verify supply machine/front-chest pairing and request stock/declaration/drone companion creation.
8. Verify unsupported or absent Transport Drones versions do not silently produce inert depots or missing prototypes.

**Gate:** a small headless proof of concept demonstrates both existing family libraries can operate the new names without copying or modifying their implementations. If not, stop before the prototype matrix.

### Block 2 — Design and generate prototypes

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

**Gate:** prototype audits pass for all supported quality levels and the unmodified Transport Drones prototypes remain unchanged.

### Block 3 — Add the family adapters

1. Add one narrowly scoped supply adapter and one request adapter in pyColdChainLogistics.
2. Each adapter returns the existing Transport Drones family library; do not implement its new, update or on_removed behaviour again.
3. Extend only the required shared maps:
   - Supply: machine-to-front-chest names, front-chest-to-machine ownership, front-chest quality levels, and companion-family identification.
   - Request: item-depot-to-declaration/stock chest mapping and companion-family identification.
4. Add startup extension settings for every entity name that Transport Drones must recognise, including supply machine names and all front-chest quality names, plus each request item entity name.
5. Verify the startup setting value points to the correct adapter module and that the library registration is complete before any build event.
6. Apply a deliberate version-support policy. Do not silently bind an untested future Transport Drones release to private module paths.
7. Do not add a runtime remote interface unless the proof of concept demonstrates it is necessary.

**Gate:** the normal Transport Drones lifecycle owns all refrigerated depots, including both supply pair build orders and request companion creation.

### Block 4 — Connect cargo inventories to pyColdChain

1. Add only supply front-chest and request stock-chest prototypes to pyColdChain's runtime tracking map.
2. Assign each cargo entity the existing container inventory type and its fixed tier rate.
3. Resolve the tier/name mapping once; do not perform prototype lookups per slot or per tick.
4. Add targeted post-build discovery for the companion cargo entity created by Transport Drones. Prefer a one-shot deferred lookup at the depot's exact position over any map-wide scan.
5. Use the existing initial/configuration entity scan to discover existing cargo chests after load.
6. Let the existing executor invalidate destroyed inventories and clean stale entries. Add explicit cleanup only if a test demonstrates it is required.
7. Do not track declaration chests, drone chests, depot machines, fluids or drone cargo in transit.
8. Do not add another scheduler, queue per tier, inventory walk or per-tick search.

**Gate:** every live cargo chest is tracked exactly once, at the correct tier; no non-cargo companion is tracked.

### Block 5 — Recipes, progression, balance and presentation

1. Reuse the existing Refrigeration Mk1/Mk2/Mk3 technologies and cooling-unit system.
2. Mk1 upgrades the ordinary depot; Mk2 upgrades Mk1; Mk3 upgrades Mk2. Do not consume a second ordinary depot for later tiers.
3. Preserve the native Transport Drones depot research gate as well as the relevant pyColdChain thermal gate. A thermal technology must not bypass the ordinary depot unlock.
4. Review cooling-unit quantities against Transport Drones' configured cargo capacity and the existing chest/warehouse costs. Do not choose a cost solely by analogy without checking capacity.
5. Confirm recipes remain valid when Transport Drones' optional dependencies and supported overhaul combinations alter its prototypes.
6. Reuse existing thermal icon/tint conventions where they fit the multi-entity depot art. Avoid unnecessary new art.
7. Add concise English names/descriptions and reconcile all shipped locale files.
8. Ensure Factoriopedia, recipe, technology and entity descriptions explain the refrigeration tier without implying that drones preserve items in transit.

**Gate:** both research orders work, all ingredients are available at the intended stage, and the player-facing result is coherent.

### Block 6 — Automated integration and regression tests

Add a dedicated generated-world Factorio Test configuration with the exact supported Transport Drones version. Keep the normal test matrix independent of Transport Drones.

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

**Gate:** all relevant existing tests plus the dedicated integration suite pass; no tests are skipped or silently incomplete.

### Block 7 — Performance validation

1. Measure baseline Transport Drones depots without pyColdChain and with ordinary (non-refrigerated) depots.
2. Measure refrigerated supply and request depots at all three tiers.
3. Use generated workloads at representative counts, including a larger stress case. Record cargo slots, tracked entries, scheduler work units, maximum refresh interval, queue size, memory and profiler timings.
4. Confirm each cargo chest enters the existing scheduler once and is processed within the existing slot budget.
5. Confirm ordinary Transport Drones depots incur no additional preservation work.
6. Confirm no extra per-tick surface/entity scans, duplicate inventory handles, per-slot prototype lookups or tier-multiplied scheduler work.
7. Compare equivalent workloads and report measured differences. Do not use machine-specific absolute timings as CI pass/fail thresholds.
8. Keep synthetic scheduler measurements distinct from whole-factory UPS measurements.

**Gate:** bounded work and no material regression relative to the equivalent existing scheduler workload.

### Block 8 — Documentation, release and handoff

1. Update README compatibility information, changelog, in-game text and Mod Portal description.
2. Document the exact Transport Drones versions tested and any unsupported-version behaviour.
3. Document that only depot storage is refrigerated, not drone transit.
4. Verify the release ZIP contains the compatibility modules and no test fixtures or upstream Transport Drones source.
5. Run the full existing CI matrix and the dedicated integration configuration against the exact release commit.
6. Prepare a normal pull request. Do not merge or publish without the user's approval.
7. Update this handoff file and TODO checkboxes with actual PR, commit, CI and release evidence.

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

## 7. Resume procedure for a new chat

A new chat continuing this feature should:

1. Read this entire file.
2. Read the Transport Drones compatibility section at the end of TODO.md.
3. Check the current repository main commit, feature branch, open PRs and CI status. Do not assume this document's branch is still active.
4. Check the current CCL version and whether another change has altered shared/thermal.lua, prototypes/thermal.lua, control.lua, executor.lua, settings.lua or info.json.
5. If the source archive is needed, verify the exact version and SHA-256 above. Do not ask the user to upload it again if it is already available in the current Project/conversation context.
6. First complete Priority 0 — Repository structural reorganisation in the tracked TODO. Do not start Transport Drones implementation before that gate passes. Afterward, resume at the first unchecked task in the Transport Drones section; its Block 1 feasibility proof remains a hard gate.
7. Do not ask the user to repeat D1–D6. Ask only if an open decision (D8/D9) cannot be resolved by source inspection and a minimal proof of concept.
8. After each block, update TODO and this file with completed work, evidence, unresolved issues, and the next exact task.
9. Keep the user informed of what is happening now, what is complete, what remains and whether any action is required from them.

### Required session handoff update

At the end of each substantial work session, update the status section below using this format:

- **Current status:** planned / in progress / blocked / complete.
- **Last completed task:** exact TODO item and evidence.
- **Current branch/PR:** branch name, PR number and URL, or none.
- **Tests:** exact commands/configurations and pass/fail results.
- **Open blockers/decisions:** only unresolved items.
- **Next action:** one precise next task.

## 8. Session history

### 2026-12-09 — Initial research and planning

- Inspected the user-supplied Transport Drones (Continuous) 2.1.14 archive.
- Inspected its depot family registry, supply/request family implementations, front-chest pairing, companion chest creation, shared name maps and lifecycle reference.
- Inspected pyColdChainLogistics main at 17ac6859b6fec7f2c0a0e40c717fd079ec95f566, version 1.3.1, and its thermal prototype/runtime tracking architecture.
- Confirmed the supply cargo is held in the front chest and request cargo in the hidden stock chest.
- Confirmed request declaration and drone chests are not cargo inventories.
- Confirmed Transport Drones transfers spoilage information with cargo; no transit preservation is needed for this feature.
- Identified the existing transport_drones_add_<entity-name> family-library extension seam.
- Identified the need to prove cross-mod family-library reuse and shared-name-map extension before building prototypes.
- Created this implementation plan and handoff. **No implementation or gameplay code has been changed.**
- **Next action:** Complete Priority 0 — Repository structural reorganisation before beginning Transport Drones Block 1.
