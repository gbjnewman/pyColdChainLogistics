# Transport Drones contract-validation feasibility (C1 evidence)

**Status:** 2.1.15 source call graph and native feasibility-probe results recorded. C1 remains open pending a fresh 2.1.14 side-by-side source/dependency graph and the remaining build/platform evidence relevant to any proposed runtime checks. The probe establishes that function fingerprints cannot certify transitive compatibility; do not use them to relax the production exact-version allowlist. Planning PR #119 has been merged.

## Source snapshot and scope

This pass analysed the exact Transport_Drones_Continued_Fixed_2.1.15.zip archive used by the repository's integration probe.

- SHA-256: 33e4f6d678abad23a93668cb9291e3a04e7b4d71f36a4de643d893d28b510801
- 300 Lua files in the archive.
- 203 Lua modules under script/, containing 34,866 source lines.
- All 300 Lua files passed a Lua 5.4 syntax-load check. This is a parser check, not a Factorio runtime test.

The earlier project audit records a checksum-verified 2.1.14 archive and the same 203 runtime modules / 34,866 runtime source lines. Its raw ZIP bytes were not available for a fresh pass here, so this report does **not** claim that the 2.1.14 and 2.1.15 runtime source or call graphs are identical. The 2.1.14 comparison remains required before C1 closes.

## Lifecycle and family-registration contract

The integration does not simply call three independent functions. The upstream depot lifecycle dynamically loads a library and dispatches its methods:

    startup setting transport_drones_add_<entity>
        -> family_registry: require(provider library)
        -> validate corpse_offsets, metatable, new, update, on_removed
        -> inject road_network, transport_drone, transport_technologies,
           get_depot, add_to_update_bucket, mark_bucket_dirty
        -> on_built: depot_lib.new(entity, tags)
        -> bucketed per_tick: depot.update()
        -> on_removed: depot.on_removed(event)

The required library interface is five fields: corpse_offsets (table), metatable (table), new (function), update (function), and on_removed (function). The lifecycle injects six further values used by depot methods. These table shapes, injected dependencies, registry mappings and method dispatch are part of the compatibility contract.

The 2.1.15 mixin manifest declares exact method sets:

| Mixin group | Methods |
|---|---:|
| common | 31 |
| drone | 26 |
| requester | 64 |
| supplier | 3 |

A request depot composes common + drone + requester: **121 mixin methods**, before its own methods. A supply depot composes common + supplier: **34 mixin methods**, before its own methods. The request depot's on_removed is inherited from the drone mixin; supply has its own teardown implementation.

## Static call-graph results

This is a source-level, over-approximate call graph, not a trace of one execution. The analysis resolves local and qualified calls, maps self calls through the relevant depot class and its declared mixins, and expands dynamic depot receivers to their possible family implementations. Optional branches and alternative receiver implementations are included.

The final column is the longest acyclic path in the graph after collapsing recursive strongly connected components. It counts function bodies along a possible path; it is **not** a measured Lua stack depth or a claim that every function executes for every delivery.

| Root function | Reachable function bodies | Runtime files | Longest acyclic path |
|---|---:|---:|---:|
| transport_drone:process_pickup | 206 | 51 | 22 |
| transport_drone:hand_cargo_to | 40 | 14 | 10 |
| transport_drone.on_configuration_changed | 197 | 51 | 23 |
| transport_drone.get_all_drones | 1 | 1 | 1 |
| transport_drone:clear_reservations | 13 | 6 | 8 |
| transport_drone:update_sticker | 4 | 2 | 2 |
| supply_depot:give_item | 4 | 2 | 3 |
| supply_depot.new | 26 | 9 | 11 |
| supply_depot:update | 42 | 11 | 7 |
| supply_depot:on_removed | 2 | 2 | 2 |
| request_depot:take_item | 24 | 6 | 9 |
| request_depot.new | 47 | 15 | 10 |
| request_depot:update | 311 | 62 | 27 |
| inherited drone:on_removed on request depot | 196 | 53 | 24 |

Across these 14 roots, the over-approximate union contains **371 distinct function bodies across 70 runtime files** (about 35% of the 203 runtime modules). The graph contains hundreds of dynamic method-dispatch sites. These are candidate dependency bodies, not a count of functions executed in a normal trip.

### What the graph shows

- **Pickup is not an isolated inventory call.** process_pickup reaches supply inventory removal and spoilage helpers, request-line and capacity logic, reservation accounting, drone state transitions, return/reroute behaviour, speed handling, road routing and portal routing. The path to supply_depot:give_item includes contents_inventory, stack_spoil_percent and item spoilage calculation.
- **Handoff is dynamically dispatched.** hand_cargo_to calls depot:take_item. The possible item-delivery implementations include active, buffer, dispatcher, request and storage depots. The request depot's item branch inserts into its output inventory; its fluid branch additionally uses requester-fluid and tank helpers. The static count includes those alternative/fluid branches even though Cold Chain spoilage handling concerns item cargo.
- **Configuration handling is broad.** on_configuration_changed traverses the live drone records and touches cargo identity, timestamps, target/source references, reservations, routing and drone lifecycle methods. The wrapper therefore depends on more than the existence of that one function.
- **The accessor is shallow but its data contract is not.** get_all_drones is only a two-line accessor returning the live script_data.drones table, not a copy. A caller can iterate and mutate the underlying drone records. Validating this function's bytecode would not validate the returned record shape or lifecycle semantics.
- **Reservation cleanup is a separate seam.** clear_reservations reaches the captured reservation-release helper, supplier reservation accounting, drone inventory and return-to-depot logic.
- **Depot lifecycle is substantial.** Request depot construction/update/removal pulls in many mixin, declaration, circuit, drone, fluid and network helpers. Its update graph is the broadest root in this inventory. Supply depot teardown is comparatively small; request depot teardown is inherited from the drone mixin and is much broader.

The static graph intentionally does not pretend to resolve every dynamically stored callback, every function passed through a closure, or Factorio engine API internals. The counts are useful upper-bound evidence for dependency surface, not proof that every candidate is invoked in every scenario.

## Native Lua feasibility probe

The probe was run by the existing Core Regression job on PR #120 commit 53ad99bf373f3eb172c88248fc3dac0e1d04854c. Core Tests passed 3/3 jobs and AAI Loader Tests passed 6/6 jobs: **9/9 required CI jobs passed**. No additional CI matrix was added.

The Factorio log observations were consistent in settings, data, control and the upstream-control fixture context:

- Repeated dumps of the same synthetic closure were equal.
- A closure capturing increment and an otherwise identical closure capturing decrement had equal dumps: changed_capture_equal=true.
- The same result held with string.dump(fn, true): stripped_changed_capture_equal=true.
- debug.getupvalue was unavailable: getupvalue=false.
- Changing a direct function body changed its dump.
- Moving an otherwise identical function to a different source line changed both raw and stripped dumps: raw_equal=false, stripped_equal=false.

This establishes the key limitation in the actual Factorio test environment: a function dump can distinguish some direct body changes, but it does not encode the values of captured upvalues, and the strip option did not make this probe insensitive to source-line placement. Function metadata exposes source/line/arity/upvalue count, not the captured helper values. A function hash therefore cannot certify the transitive behaviour of these seams.

The probe also logged source metadata and dumps for the six upstream symbols. Those values are observations for this archive and CI engine build only; they are not a portable fingerprint or cross-platform guarantee.

## Feasibility conclusion and policy

**Fingerprinting only the wrapper functions is insufficient. Fingerprinting every statically reachable function is also insufficient.** It still misses captured upvalue values, dynamically composed metatables, runtime data contracts, callbacks and Factorio API semantics. The static graph also shows that attempting to fingerprint the whole reachable surface would cover a substantial part of the upstream runtime.

Retain the exact-version allowlist. Stage-appropriate structural checks can still provide useful, actionable diagnostics for missing registration settings, prototypes, maps, library fields and functions. They must not be presented as proof that an unknown upstream release is behaviourally compatible.

For a future upstream release, the safe evidence path is:
1. Compare the exact release archive and the relevant transitive source changes offline.
2. Update the reviewed contract inventory and compatibility evidence.
3. Run focused native tests against that exact archive and representative supported configurations.
4. Add the version to the tested allowlist only after review and successful tests.

A supported upstream extension API remains preferable to depending on private runtime implementation details.

No production code, release metadata, scheduler, persistent state or version policy was changed by this analysis. C1 remains open pending the 2.1.14 side-by-side source graph and the remaining build/platform evidence relevant to any proposed structural diagnostics.
