# Portable cold-chain containers

**Status:** P0 and P1 accepted; P2 implementation in progress  
**Decision date:** 18 December 2026  
**Implementation status:** P0 merged in PR #129. P1 merged in PR #130 and passed the post-merge Core Tests and AAI Loader Tests. P2 is integrating the finite charge reserve with the existing preservation executor.

## Objective

Add reusable portable cooler/freezer units for hauling spoilable goods over long distances. Players load them at a powered packing building, transport them through ordinary Factorio logistics, and unload them at a destination building.

The complete route must be automatable with inserters, belts, chests, trains and other native item logistics. Players must not need to open a pod or manually move its contents. This feature replaces the need for a special Transport Drones refrigeration integration; the existing integration is to be retired only after the replacement and save strategy are proven.

## Settled product requirements

- A reusable empty shell is supplied to a packing building.
- Mixed ordinary and spoilable goods enter the same building through ordinary inserter-compatible input. The charge/preservation layer applies only to cargo that is eligible for preservation.
- The building creates and outputs a loaded portable cooler/freezer.
- The loaded unit carries its actual contents and a finite charge reserve.
- It travels as an ordinary Factorio item.
- A destination unpacking building accepts the loaded unit, outputs its contents and returns an empty reusable shell.
- Both machines must handle blocked/full outputs without losing, duplicating or silently deleting cargo.
- The player can automate the complete loop without manual inventory management.
- The portable unit's cold reserve is charged from factory electricity at the packing building and drains during transport. It does not draw from the factory network while travelling.
- When its reserve is exhausted, its contents resume normal spoilage.
- Existing refrigeration remains useful for local factory storage. Portable deep freezing is a logistics capability, not a replacement for stationary refrigeration.

## Chosen technical candidate

### Loaded pod: item-with-inventory

Use Factorio's native **item-with-inventory** prototype for the loaded pod. Its nested inventory holds the real Factorio item stacks, preserving native item identity and metadata rather than serialising a custom cargo manifest.

Relevant Factorio 2.1 API facts:

- [ItemWithInventoryPrototype](https://lua-api.factorio.com/latest/prototypes/ItemWithInventoryPrototype.html) provides a fixed-size internal inventory and optional item/group/subgroup filters. Its stack size is fixed at one.
- [LuaItemCommon](https://lua-api.factorio.com/latest/classes/LuaItemCommon.html) exposes **get_inventory** for accessing an item's internal inventory; [LuaInventory](https://lua-api.factorio.com/latest/classes/LuaInventory.html) exposes **transfer_from_stack** and **transfer_from_inventory** for moving actual stacks.
- [LuaItem](https://lua-api.factorio.com/latest/classes/LuaItem.html) is bound to the specific item data and remains associated with it when it moves between entities or inventories. Its **item_number** remains the same when the item moves. Its **item_stack** property describes the current stack location when one can be found.
- [LuaItemStack](https://lua-api.factorio.com/latest/classes/LuaItemStack.html) usually refers to a particular inventory slot, not the item itself. Do not retain a **LuaItemStack** as the portable pod's long-lived identity.
- [Factorio storage](https://lua-api.factorio.com/latest/auxiliary/storage.html) can persist references to Factorio LuaObjects as well as ordinary Lua values. The proof of concept must still verify that a stored **LuaItem** reference remains valid across save/load in the supported engine.
- An equipment grid is not available on this item type. **item-with-inventory** and **item-with-entity-data** are distinct prototype types; **LuaItemStack.create_grid()** is only for an item-with-entity-data. The Spidertron/power-armour approach therefore does not meet the combined storage-and-equipment requirement.
- Item tags are not a shortcut for the charge field: **LuaItemCommon.get_tag/set_tag** are restricted to **item-with-tags**, not **item-with-inventory**.

The empty reusable shell should be a separate ordinary, stackable item. The loaded pod is necessarily unstackable. The packing building consumes an empty shell and produces the loaded inventory-bearing item; the unpacking building consumes the loaded item and returns an empty shell.

### Per-pod identity and charge

The selected runtime model is:

- Obtain the loaded pod's **LuaItem** reference from its output **LuaItemStack.item**.
- Use its stable **item_number** as the primitive key for scheduler and charge records. Prefix the scheduler key (for example, **portable:<item_number>**) so it cannot collide with entity unit numbers.
- Store the **LuaItem** reference as a value in persistent **storage**, not as a table key. Use that reference to access the pod's current nested inventory after it moves.
- Store charge and last-accounted tick in **storage** keyed by item number. Do not attempt to attach tags to the inventory-bearing item.
- Never persist a slot-bound **LuaItemStack** or a transient **LuaInventory**/stack cache. Rebuild runtime inventory and stack handles lazily, following the existing executor pattern.
- Unregister the pod before the unpacker clears or consumes it. Invalid/deleted item references must be cleaned up safely.

This is a strong API fit, but it remains a candidate until the proof of concept verifies item-number availability, identity through the actual transport paths, and save/load behaviour.

### Preservation and power

Reuse the existing scheduler and executor:

- Add a portable-item entry kind whose owner is a **LuaItem** rather than a **LuaEntity**.
- Resolve its internal inventory through **LuaItem.get_inventory(defines.inventory.item_main)**.
- Reuse the existing slot walker, spoilage eligibility rules, quality handling, spoil-tick logic and bounded slot chunks (currently at most 50 slots per entry).
- Keep the scheduler's one due-order queue and existing per-tick work budget. Do not add a second preservation scheduler, per-pod **on_tick** handler, per-tick world scan or repeated search for the pod's location.
- Account for charge use using elapsed ticks when a pod is visited. Preserve cargo only for the interval supported by the remaining reserve; if the reserve runs out during an interval, split the accounting at depletion so the remainder receives normal spoilage.
- Start with one understandable reserve model. Do not build a second continuous temperature simulation unless the simpler energy-reserve model proves insufficient.
- Charge the pod during packing using the building's electric supply. The loaded pod has no live electrical connection while in transit.

The existing powered warehouse already demonstrates the mod's native electric-proxy pattern. The packing machine should use its own native energy source if the chosen entity prototype supports the required scripted operation cleanly; otherwise evaluate the existing hidden energy-interface/proxy pattern.

### Packing and unpacking buildings

Use two dedicated, inserter-compatible buildings with clear input and output paths.

**Packing building**
- Accepts empty shells and ordinary item stacks, including spoilable and non-spoilable goods.
- Transfers actual input stacks into the loaded pod's nested inventory.
- Charges the pod from the factory power network.
- Outputs one loaded pod when its batch is complete.
- Must not consume inputs until it can safely produce the loaded output.
- Must expose a deterministic automatic batch-completion rule.

**Unpacking building**
- Accepts one loaded pod.
- Transfers its actual contents to the output inventory without resetting quality or spoilage.
- Returns an empty reusable shell.
- If output space is insufficient, retains the pod and all untransferred cargo until space becomes available.
- Does not require a player to open the pod.

A normal assembling-machine recipe must not be assumed to preserve arbitrary input stack metadata in a newly created nested inventory. Prototype the actual machine/inventory lifecycle. Prefer a native assembling-machine-derived entity if it offers clean input/output inventories and power behaviour. If it does not, use the smallest custom inventory entity and a hidden power interface. Do not add a broad machine framework.

### Cargo eligibility and limits

- Packing is general-purpose: accept ordinary item stacks, whether spoilable or not. The preservation eligibility rules do not restrict what can be transported.
- Reject all item-with-inventory cargo, including loaded pods, to prevent recursive storage and unbounded nested inventories.
- Apply the existing Py nuclear and natural-transformation exclusions only in the preservation/charge layer, not at the general packing boundary.
- Add any further cargo restrictions only when a specific gameplay or compatibility requirement justifies them.
- Set a fixed, deliberately conservative loaded-pod weight and finite inventory capacity. The engine does not dynamically add the contents' weight to the containing item; treat Space Age rocket transport as a balance constraint.
- The initial loaded pod is one item per unit. Do not assume loaded pods can stack.
- Decide whether the first release has one powered freezer or separate cooler/freezer variants only after the basic loop is measured.

## Staged implementation plan

### P0 — Native API and engine feasibility

Build one small headless proof of concept against the repository's minimum supported Factorio 2.1 engine version.

Verify together:

1. Create an **item-with-inventory** pod and insert ordinary and spoilable item stacks into its nested inventory.
2. Confirm native spoilage continues while the pod is packed, and determine how the mod's spoil-tick writes interact with that behaviour.
3. Preserve and inspect quality, spoil tick/percent, stack count and spoil-result metadata through native **LuaItemStack.transfer_stack** operations.
4. Obtain **LuaItem**, confirm **item_number** exists, move the pod through chest/entity inventories, belts and a cargo wagon, and confirm the same item reference/number still identifies it.
5. Store the **LuaItem** reference in **storage**, save/reload, and confirm it still resolves the nested inventory and current item state.
6. Confirm the loaded item remains a single transportable item and determine its fixed-weight behaviour in the relevant Space Age path.

**Acceptance:** passed in PR #129 on Factorio 2.1.25. The loaded item retained its nested cargo and identity through chest, cargo-wagon and belt movement and save/load; nested stacks retained quality and spoil deadlines and continued native spoilage. The API provides a direct nested-inventory handle without location scans. The measured outer pod weight stayed at 100 before and after loading cargo with a nested weight of 2,100, so payload weight is not automatically included. P3 must account for this with a deliberate fixed transport weight, capacity and recipe cost.

### P1 — Automated packing/unpacking loop (accepted)

Implement the empty shell, loaded pod and two dedicated buildings.

**Chosen batch rule:** a 120-tick (2-second) input-idle interval. The packer snapshots bounded input-slot signatures through the existing scheduler and seals only after no slot content, count, quality or spoil deadline has changed for 120 ticks. This exceeds the nominal 76-tick chest-to-chest cycle of a vanilla burner inserter, so a slow inserter has time to deliver its next item without the packer sealing between transfers. No manual seal action or circuit setup is required.

**Chosen inventory architecture:** the machine's visible container is its input inventory. A separate adjacent output chest is the actual output inventory and is created/managed by the module. This avoids overlapping input/output inventories and keeps the output directly accessible to inserters and players. Recipe crafting is avoided because it would reconstruct arbitrary cargo rather than transfer the original stacks and metadata. P2 will add the power interface once charge behaviour is specified.

The packer outputs one loaded pod. The unpacker transfers at most one cargo stack per scheduler visit. If output space runs out, the pod and all untransferred cargo remain intact. The empty shell is returned only after every nested stack has been transferred and output space exists.

**Acceptance:** passed in PR #130. The integrated Factorio 2.1.25 headless probe proved inserter-fed packing, native inserter delivery to the unpacker, mixed-cargo metadata preservation, partial unpacking under blocked output, and empty-shell return without loss or duplication. The exact post-merge Core Tests and AAI Loader Tests both passed.

### P2 — Charge and scheduler integration (implementation in progress)

Integrate loaded pods with the current preservation queue/executor. Add the minimum new entry fields and owner handling needed for a **LuaItem**. Use the item number as the key and retain the item reference as a stored value.

Charge the pod from the packing building. At each bounded scheduler visit, calculate the charge consumed since the previous visit and the portion of elapsed time for which preservation was available. When charge reaches zero, apply ordinary spoilage for the remaining interval. Before an unpacker transfers a stack, bring the same pod entry current so the final charged interval is not lost at the hand-off.

The initial engineering baseline is a 36,000-tick (10-minute) reserve, costing 1 kJ per preserved tick (36 MJ per loaded pod), with a 10 MW charger input limit. These are provisional mechanics values, not final gameplay balance; P3 will tune duration and power cost against actual route measurements. The packer charges only when a batch contains at least one eligible spoilable stack. Ordinary and excluded cargo remain packable without consuming a preservation charge.

The reserve provides a full spoilage pause while charged: this is the logistics/deep-freeze capability, distinct from the reduced spoilage rate used by in-factory refrigeration. P2 represents the battery as an internal finite charge reserve; a separate battery item in the shell recipe is not included yet and remains a P3 design/balance decision.

The packer uses a hidden roboport-derived electric buffer on an adjacent tile, clear of inserter drop positions. Its buffer is debited once per charged pod and refills from the factory network; the loaded pod has no live electrical connection in transit. The charge clock and stable LuaItem reference are stored by item number. Portable pod visits use the existing executor's slot walker and queue; no per-pod on_tick handler, location scan or second scheduler is added.

**Acceptance:** charged pods preserve their contents during transport; depleted pods stop preserving; no time before a newly observed/replaced stack is credited; existing scheduler bounds still hold; no new per-tick scan or duplicate scheduler is introduced.

### P3 — Gameplay progression and presentation

After the mechanics are proven, settle:
- one freezer versus separate cooler/freezer variants;
- capacity and fixed transport weight;
- battery capacity, charging power and preservation duration;
- packing/unpacking time and throughput;
- recipes, ingredients, technology placement and Full Py/PyHardMode progression;
- preservation eligibility and natural-transformation exclusions, kept separate from general cargo packing;
- sprites, menu icons, in-world appearance, descriptions and localisation.

Use practical route measurements and actual spoilage lifetimes. Do not choose balance values by intuition alone or introduce a tier ladder before one version is useful.

**Acceptance:** the loop is a worthwhile optional logistics choice, local refrigeration remains useful, and progression is consistent with the supported mod packs.

### P4 — Integrated correctness, save and performance verification

Use generated test worlds, never the maintainer's personal save. Keep verification focused on distinct risks:

- one end-to-end pack → transport → save/reload → preserve/deplete → unpack scenario;
- representative native movement through a belt, chest and cargo wagon; add bots/other transport only if their item path is materially different;
- quality and spoil metadata retention;
- a representative eligible spoil transformation and the existing Py exclusions;
- blocked output, partial unpacking, pod removal and invalid-reference cleanup;
- a generated save upgrade/reload with loaded pods present.

Run the existing required CI suite on the exact implementation commit. Use Base plus the relevant Full Py and Space Age profiles; do not create a full tier × quality × transport × mod-pack Cartesian matrix. Check deterministic work counts and the existing scheduler budget. Run manual performance comparisons only when the new workload or scheduler change warrants them; do not add hardware-dependent timing thresholds to routine CI.

**Acceptance:** no cargo loss/duplication, no invalid persisted references after reload, preservation semantics are correct, bounded scheduler work is maintained and representative supported configurations pass.

### P5 — Retire Transport Drones integration

Only after the portable system has passed P4:

1. Inventory the released Transport Drones prototypes, depot variants, recipes, startup settings, transit wrappers, saved runtime state, CI profiles and documentation.
2. Use generated saves to determine whether existing refrigerated depots can be safely converted to ordinary upstream depots while preserving cargo, quality, requests, force, position and other player state.
3. If conversion is not reliably safe, choose an explicit legacy-retention/deprecation policy rather than deleting persisted identifiers or silently losing depots.
4. Remove new refrigerated depot progression and special transit behaviour according to that policy.
5. Remove compatibility modules, obsolete startup settings, pinned drone CI inputs and tests only when no longer needed for migration or legacy saves.
6. Update README, mod portal description, TODO and compatibility documentation together. Do not claim that Transport Drones can carry loaded pods unless its virtual cargo path is independently shown to preserve the nested item data.

**Acceptance:** new gameplay uses portable pods and ordinary logistics; existing saves have a documented, tested outcome; no unsupported version acceptance or unsafe prototype deletion is introduced.

## Test and change-size policy

This is a Factorio mod, so verification should be proportionate to the actual risks.

- Prefer one integrated headless test for a complete behaviour over a separate test for every helper or trivial branch.
- Keep tests that protect distinct gameplay, save and scheduler behaviour; consolidate duplicate permutations.
- Do not create a Cartesian product of every tier, quality, transport type and mod pack.
- Use deterministic correctness and work-bound assertions in CI. Use manual benchmarks for performance questions; do not gate on machine-dependent timings.
- Keep each implementation block as one coherent review/commit. Do not split a feature into atomic commits for individual tests or tiny code edits.
- Do not make unrelated cleanup, release/version changes or changelog changes as part of the feature plan.

## Known limitations and risks

- The technical design depends on the Factorio engine preserving the **LuaItem** reference and item number through the chosen item movement and save/load paths; P0 must prove this.
- The nested inventory's native spoilage behaviour must be verified on the mod's minimum supported engine, not inferred only from another mod.
- A loaded pod has a fixed item weight and cannot inherit dynamic payload weight. Capacity and rocket balance need deliberate limits.
- A loaded pod is a mod-defined item with internal data. Disabling/removing the mod while loaded pods exist may destroy access to their contents; release documentation and a safe emptying/decommission path are required.
- Transport Drones (Continuous) virtual cargo currently tracks scalar item metadata rather than an opaque **LuaItem** reference. Do not assume it can preserve loaded pods. Its special integration is scheduled for retirement.
- P0 acceptance is complete. P1 implementation is underway; P2 remains gated on a merged and tested packing/unpacking loop.
