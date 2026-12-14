# Transport Drones contract-validation feasibility (C1 evidence)

Status: preliminary source review and native probe prepared; C1 is not complete. The production exact-version restriction remains unchanged. The planning PR #119 must be reconciled before progressing to C2.

## Observability and contract inventory

The following inventory was obtained from the Cold Chain production adapter and existing integration fixture on main (201b6acfce0950ca95fa71e249f9b0e99a163796), not a fresh complete trace of the two upstream archives.

| Area | Required contract and current evidence |
|---|---|
| Settings | Optional mod identity Transport_Drones_Continued_Fixed; hidden startup string settings transport_drones_add_<entity> specify a library path. Supply machine and quality-specific front chests share the supply adapter; request entities use the request adapter. Registry must interpret these settings as family registrations in its own Lua state. |
| Data | Base items/recipes supply-depot and request-depot-item; assembling-machine supply-depot-machine and request-depot-item; quality-specific container supply-depot-chest and request-depot-stock-chest. Early item creation precedes request-recipe generation; final-fixes clones final prototypes and validates mining/placement identity. Quality levels 0,1,2,3,5; preserve actual inherited capacities, not a hard-coded inventory size. |
| Family registration | shared.lua and script/depot_families/{supply_depot,request_depot}; library new, update, on_removed, corpse_offsets, metatable; lifecycle-injected get_depot and other private dependencies. Source-side chest_front_name, chest_front_owner, chest_front_level and companion_family; destination-side item_depot_chests (declaration and quality-specific stock), requester_depot_names and companion_family. Maps and callback references must be those used by the upstream runtime, not a separate mod's copy. |
| Pickup | script/transport_drone.process_pickup; existing source markers identify script/transport_drone/arrival.lua and supply_depot:give_item. Adapter captures supply_depot.entity.name before original pickup, detects held_item transition, and persists pycc_transit = {tick, rate, item}. Native mode does not wrap pickup. |
| Handoff | script/transport_drone.hand_cargo_to (source marker in script/transport_drone/refused_cargo.lua); request_depot:take_item(name,count,temperature,spoil_percent,quality). Adapter ages cargo before original handoff, preserves returns and remaining payload on refusal; original reservation key must stay valid even if the item transforms. |
| Expiry | clear_reservations and update_sticker are also dependencies. Adapter releases original reservation before clearing held_item, held_count, held_quality, held_spoil_percent, held_temperature, items_reserved_key, refused_by, hold_alerted and pycc_transit. Contextual spoilage uses live drone/depot position and native world stacks. |
| Configuration | Both modes wrap on_configuration_changed; get_all_drones returns live records. The adapter reads persisted pycc_transit, held_item, entity.valid, target_depot; advances outstanding elapsed time and then calls original configuration handler. Native mode clears the Cold Chain interval; do not assume native mode has no private runtime dependencies. |
| Lifecycle and storage | Existing seam tests exercise construction, network attachment, cargo ownership, pickup, refusal/rerouting, save/load, removal and both modes; these prove specific pinned scenarios, not future archive compatibility. |

Existing archive markers are in scripts/probe_transport_drones.sh. Archive identity, complete transitive caller/helper trace and native cross-platform evidence remain outstanding; obtain genuine pinned 2.1.14 and 2.1.15 archives using the existing CI installer and checksum verification. No upstream files should be redistributed or modified.

## Feasibility experiment

Factorio's [Lua library documentation](https://lua-api.factorio.com/latest/auxiliary/libraries.html) says normal debug access is restricted to getinfo and traceback; source file I/O and binary chunk loading are restricted. Do not enable unsafe debug options. Standard Lua bytecode dumping does not serialize the values of captured upvalues. Consequently, a closure can retain the same implementation while the captured helper behaves differently. A metadata/signature comparison also cannot establish helper identity or state. This is a limitation to test in Factorio, not a claim that the native probe has already run.

The test-only contract-feasibility.lua module executes in settings, data, fixture control and the actual upstream registry adapter context. It logs availability, repeated full-byte equality, captured-helper change equality, same-source direct body change versus line-placement change, optional stripping behaviour and metadata. The small byte checksum is only for log comparison, not a secure production acceptance fingerprint. It records exported upstream symbols and source metadata; registry ordering may expose a wrapper rather than the original. A missing or rejected dump is an observation, not a failed compatibility test. The only new assertions confirm the synthetic controls and that the probe actually ran in all four contexts.

Review the TD-CONTRACT log lines from the existing native seam CI job. Compare both pinned releases and engine/platform runs before trusting byte stability; one Linux run cannot establish cross-platform determinism. Do not approve unknown versions solely because a function dump or its signature matches.

## Preliminary policy

Retain the existing version gate. Structural validation with actionable diagnostics can catch missing mappings, prototypes, registration settings or functions, but cannot by itself establish behavioural equivalence. If an essential private helper or captured state cannot be observed under the normal sandbox, an unknown release must remain rejected unless another safe, independently verified contract mechanism covers that dependency. Offline source/archive review and targeted native tests can qualify a new release; they do not inspect arbitrary installed player archives at startup. A stable upstream extension API remains preferable.

No production code, release metadata, scheduler, persistent state, or version policy changes in this probe. C1 remains open until the native observations, genuine archive trace and policy decision are recorded.
