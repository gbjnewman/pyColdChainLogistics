# Py Cold Chain 2

**Product and engineering specification — draft 0.1**  
**Date:** 20 December 2026  
**Status:** New standalone mod; design baseline for implementation. No code or numerical balance has been approved by this document alone.

## 1. Purpose and scope

Py Cold Chain 2 adds a coherent cold-chain system to Factorio, primarily for Pyanodons and PyHardMode. It distinguishes two useful activities:

- **Refrigeration:** preserving goods within production sites and short handling chains.
- **Deep freezing:** preparing and protecting goods for long-distance logistics through rechargeable portable freezer pods, with dedicated stationary freezers for local deep storage.

A player should be able to automate the entire cold chain, make meaningful decisions about energy, handling and transport, and improve infrastructure through research without replacing it with a succession of nominally better machines.

This is a greenfield mod. Its specification is independent of Py Cold Chain Logistics. Its predecessor's code, tests, settings, prototype names, research tiers, balance values and compatibility adapters are not requirements. Prior experiments may inform feasibility; they are not inherited implementation obligations.

### 1.1 Requirements that are not negotiable

- No MK1/MK2/MK3/freezer product ladder, or equivalent fixed spoilage-multiplier technology ladder under another name.
- No heat pipes, heat-network simulation, environmental heating dependency or use of native heat as cold. Electrical energy supplies active refrigeration/freezing.
- The cold scale is 0 to −100; cold builds and dissipates gradually in powered stationary equipment. Maintaining an already cold facility uses less electricity than cooling it down.
- Deep freezing is a different capability, not merely a stronger refrigerator upgrade. Maximum cold stops eligible spoilage.
- One reusable, unstackable pod throughout its entire lifecycle, including when empty. The same item retains identity, quality and remaining energy.
- Pod quality increases both cargo slots and allowed payload mass proportionally. Both constraints must be enforced.
- Packing and unpacking are automated buildings using ordinary inserters and transport. No manual cargo access or management inside pods.
- Thermal and energy-storage research must have meaningful finite caps. Frozen cargo benefits from both lower preservation energy cost and greater energy reserve.
- No special Transport Drones integration. No platform-specific freezer, cargo bay, unloading bay or bonus-slot preservation. Pods travel as ordinary rocket and platform cargo.
- One plain snowflake marker on all player-facing cold-chain equipment, inventory icons and placed buildings. Detailed art is deferred.
- Do not change ordinary Factorio/Py equipment, or require players to freeze every perishable item movement.

### 1.2 Decision boundaries

Sections below distinguish established requirements from **proposed engineering defaults** and **unresolved balance/feasibility gates**. No old numerical preservation rates, battery sizes, power draw, research costs or science stages are carried forward as defaults. Values must follow from the new model and representative gameplay measurements.

## 2. Equipment and player experience

| Equipment | Role | Capability |
|---|---|---|
| Refrigerated storage and logistic storage | Factory buffers | Partial preservation; never full freeze |
| Refrigerated PyIndustry sheds, storehouses, warehouses and deposits | Local bulk storage, including native logistic roles | Partial preservation |
| Cold-chain inserters | Local loading and unloading | Partial preservation while carrying eligible cargo |
| Cold-chain AAI loaders (optional) | Local handling | Partial preservation during observable residence |
| Refrigerated cargo wagons | Ordinary rail handling and limited preservation | Not a deep-freezing substitute |
| Dedicated stationary freezer warehouse | Specialised local deep storage | Gradually reaches complete preservation |
| Portable freezer pod | Long-haul cold-chain cargo | Complete preservation while adequately charged, subject to observation limits |
| Powered pod packer | Origin loading and charging | Packs real cargo and tops up the reusable pod |
| Pod unpacker | Destination unloading | Returns real cargo and the same pod |

One cold-chain counterpart per supported ordinary equipment type or storage role. Cold-chain inserters unlock only when their corresponding ordinary class is available. Preserve native mechanical roles, capacity/quality semantics, logistic modes, train behaviour, belt throughput and relevant upstream energy or lubricant contracts. Ordinary equipment is untouched.

There are no separate low/high-grade pod items and no disposable batteries. Refrigerated wagons remain useful for short transit; pods provide specialised long-haul freezing regardless of the native transport used. There is no requirement that frozen goods become separate item prototypes.

### 2.1 A normal journey

1. Goods are produced and buffered locally in refrigerated equipment if needed.
2. An inserter feeds an empty pod into a packer; other inserters supply cargo.
3. The packer selects an admissible load, checks output availability, transfers real stacks, prepares their cold state and charges the pod using factory electricity.
4. The same pod is dispatched into ordinary logistics (belt, chest, train, rocket, platform, etc.). It carries its cargo and energy independently of its location.
5. Eligible cargo receives preservation while reserve energy permits it; after exhaustion native spoilage resumes.
6. The unpacker transfers the real cargo into an output accessible to native logistics and returns the same empty pod when space permits.
7. The pod returns to a packer, which tops up only the missing energy. Repeat.

No separate thawing machine, frozen-item transformation recipe, or special transport mode is required for this first design.

## 3. Cold and preservation model

### 3.1 State and units

- Simulation time is measured in Factorio ticks; at nominal 60 UPS, 60 ticks represent one game second.
- Electrical power is watts, stored energy is joules. Keep explicit units in implementation.
- Let C denote normalised cold, in [0,1]. Display cold as −100 × C. This is a gameplay scale, not a claim about real thermodynamics or Celsius.
- C = 0 means no preservation; C = 1 means maximum cold and zero eligible ageing.
- Do not track a synthetic temperature on every ordinary item. Cold state belongs to the equipment or the individual pod, with native stack freshness remaining authoritative.

### 3.2 Proposed common preservation law

Use a continuous relationship between cold and elapsed ageing, not discrete research-defined spoilage rates. A simple initial candidate is:

```
relative_ageing(C) = 1 - C
age_ticks = integral(relative_ageing(C(t)), time)
recover_ticks = elapsed_ticks - age_ticks
```

The precise curve is a proposed engineering choice to validate, not a confirmed balance value. It must be monotonic, bounded, continuous, nonnegative and satisfy the endpoint requirements. Ordinary refrigeration has a design cold ceiling C_R strictly below 1; a deep freezer can reach 1. Determine C_R by measuring useful local production buffers and travel pressure. Do not back-solve it to reproduce historical multiplier tiers. Full preservation cannot be obtained from refrigeration research alone.

Only credit preservation for confirmed residence and eligible cargo. Preserve freshness, not rejuvenation: a perishable that entered at 40% remaining life may retain that life, never gain life it had already lost. An unobserved arrival does not inherit the entire preceding interval of cold credit. Native spoil transformations are never reversed. Partial preservation must still permit eventual spoilage.

### 3.3 Stationary electrical behaviour

**Proposed engineering baseline:** use one shared electrical cold-state model for powered stationary refrigeration and deep freezing; only equipment capability, capacity and maintenance requirements differ. Factorio's native electric network should be responsible for actual charging and consumption. A native electrical buffer is a candidate representation of cold storage, not an assumed required implementation.

- Warm/new equipment starts uncooled; cooling requires supplied power and time.
- Electrical intake during cooling exceeds steady maintenance intake when fully cold. Distinguish charging power from dissipative maintenance; never account for the same joule twice.
- Insufficient supply or an outage reduces cold gradually. Restoring power restores cold gradually, not instantly.
- Fully cold equipment may still consume maintenance power even when empty. Empty portable pods, in contrast, retain reserve without spending it.
- Thermal Efficiency reduces active preservation energy demand; it does not increase a refrigerator's permitted cold ceiling to deep-freezing capability.
- Show the cold level and whether the facility is cooling, maintaining, warming or unpowered, using lightweight native status/GUI facilities.

Evaluate a native `electric-energy-interface` where the visible inventory entity has no usable electric source. Prefer a native single entity when it can satisfy the required behaviour. At most one necessary electrical helper per facility; no sensors, heat entities, artificial heat networks or duplicate power simulations. Verify that real grid statistics and stored-energy accounting agree.

**Unresolved handling implementation:** stationary facilities can consume network power, but cargo wagons do not have a normal factory-network connection and loader modes differ. For handling equipment, compare native energy consumption and a limited insulated/resident-cargo refrigeration behaviour; do not silently assume free infinite cooling or introduce a second rechargeable transport system. An unpowered insulation behaviour, if selected, must be explicitly documented as a limited local preservation role with no deep freezing. Validate useful preservation for normal inserter/loader transfers, not just blocked equipment. Use existing mechanical energy where appropriate. This is a design/feasibility gate before implementation of those equipment types.

## 4. Research and quality

Research is force-wide, with orthogonal effects. It changes capabilities of existing equipment and never creates another MK equipment family.

| Research | Effect | Limit |
|---|---|---|
| Thermal Engineering | Establishes refrigeration capability and unlocks the appropriate available equipment | Proposed single initial capability unlock; no fixed preservation-tier sequence |
| Cryogenic Engineering | Enables specialised stationary deep freezing and portable freezer logistics | One capability unlock |
| Thermal Efficiency | Reduces energy consumed by powered preservation, including freezer maintenance and pod operation | Finite; accepted planning target 10 levels, proposed minimum cost 25% of baseline |
| Energy Storage | Increases usable portable energy reserve | Finite cap derived from measured longest intended journey and safety margin |
| Native quality | Individual pod slots and permissible payload mass | Native supported quality levels |

The initial Thermal Engineering design intentionally does not contain three or any other number of spoilage-multiplier research upgrades. Any additional capability research must establish an independently useful mechanic; it must not reproduce the rejected ladder. **Proposed release baseline:** pods and their packer/unpacker unlock with Cryogenic Engineering; no separate early cooler product or intermediate pod tier. Refrigeration precedes freezing. The exact prerequisites and science stages are new balance work, not inherited from the prior mod.

Thermal Efficiency's previously agreed planning target is 10 meaningful upgrades and a cost floor of 25%. The illustrative energy-use curve (percent of baseline) is 100, 89, 79, 69, 60, 52, 44, 37, 32, 27, 25. Validate diminishing returns and each level's material benefit; change the cap/curve only with evidence and an explicit design decision. No visible research that has no actual effect. Do not implement an infinite technology with a hidden clamp.

For a pod with reserve E and dispatch-time operating cost P in J/tick:

```
whole_preservation_ticks = floor(E / P)
E_required = ceil((longest_intended_journey_ticks + safety_margin_ticks) * P)
```

Size Energy Storage so its last level covers the intended journey envelope at the final efficiency level, accounting for actual waiting/handling/transit and any payload-dependent costs established by balance testing. Every preceding level must have a measurable effect. Do not copy a battery duration or impose a ten-level cap by symmetry. The packer must be able to charge the maximum supported reserve.

Research changes apply to future stationary operation. Pods capture dispatch-time energy cost and capacity parameters so research completed in transit does not rewrite their history. Remaining physical energy is independent of the research-derived operating cost. On reuse, update parameters and top up only missing energy, never duplicate or silently discard reserve.

## 5. Portable pod requirements

### 5.1 Native identity and contents

Candidate implementation: one `item-with-inventory` prototype, native quality-scaled slots and persistent item identity (`LuaItem`/`item_number`). Prior engine experiments established the feasibility of native nested cargo and identity across several logistics paths; repeat a minimal proof against this new mod's supported engine. No custom virtual cargo table or metadata reconstruction unless the native model is demonstrated incapable of meeting a required property.

Cargo must remain actual stacks with native count, quality, spoilage metadata and other applicable item data. Do not recursively pack other inventory-bearing items/pods. Non-spoilable cargo may be carried without consuming preservation energy. Excluded spoil transformations must age normally even inside a pod.

### 5.2 Slots, mass and rockets

Let S_0 be base slots, S_q the actual quality-adjusted slot capacity, and M_0 base allowed payload mass. Then:

```
M_q = floor(M_0 * S_q / S_0)
load_mass = sum(item_unit_mass * item_count)
load_mass <= M_q
occupied_slots <= S_q
```

Determine slot counts and masses from real game cargo and journey needs. Do not inherit provisional prior-mod values. Use engine-reported item weights in the correct units. If the API does not count nested cargo toward rocket payload mass, set a conservative fixed outer weight at least equal to maximum allowed payload plus pod tare, across supported quality levels. Verify rocket slot and weight constraints; an unsupported quality must fail safely rather than bypass the outer weight. Empty pods may consequently have a conservative native weight, an explicit engine trade-off.

### 5.3 Energy lifecycle

- Empty pod: no cargo preservation draw; retains unused joules.
- Loaded and charged pod: freezes eligible cargo, using its dispatch-time cost while preservation is active.
- Depleted pod: eligible cargo ages natively; the pod is not destroyed and can be recharged.
- Unpacking: account for elapsed preservation before transfer; preserve still-loaded cargo while output is blocked and reserve remains.
- Return: stop active processing when eligible cargo is gone; do not lose residual energy.
- Non-spoilable-only load: transportable without charging; no active preservation consumption.

The minimum release model prepares a pod to its active frozen state before dispatch and stops preservation at exhaustion. A gradual mobile cooldown/warmup mechanic is not assumed; it would need an explicit decision and additional energy accounting. Never grant preservation for an unpowered interval or create energy on reload, repacking or partial transfer.

### 5.4 Machines and automation

Packer and unpacker are normal visible buildings with native inserter-compatible inputs and outputs. A native machine with suitable inventory semantics is preferable to scripted companion ports; verify whether it can accept arbitrary mixed real stacks without reconstructing them. If not, use the smallest reliable composite design with a physically reserved footprint. No output port can be silently missing because another building occupies its tile.

Define an explicit dispatch rule that works under continuous input, not only once the input becomes idle. Proposed baseline: dispatch a full admissible pod immediately, or dispatch a nonempty partial load after a bounded dwell interval measured from first admissible cargo. Never wait indefinitely because inputs keep changing. Provide sufficient input capacity to exploit maximum supported pod quality, or prove a simpler incremental approach. No manual intervention is required for normal logistics.

The packer must not debit charge or irreversibly move cargo without a safe output/retention path. The unpacker must retain every untransferred stack when output is full and return the same item only after it is empty. Mining, destruction and surface changes must follow explicitly defined native-safe policies; do not silently delete nested cargo or duplicate items.

### 5.5 Critical feasibility gate: no manual bypass

The pod must not let players bypass the mass or charging constraints by manually opening its native inventory. The latest documented inventory-bearing item supports item/group filters but does not document an arbitrary mass-limit field or a simple player-access lock. Native API behaviour must be tested on the pinned stable version before committing to the prototype design. Examine native flags, GUI/input events and whether script-only transfers remain possible. A player must not be able to exploit insertion, extraction, nesting, cloning or alternate transport to circumvent the rules.

If no reliable mechanism exists, stop this implementation path at the feasibility gate and report the concrete limitation. Do not replace it with unrestricted world/player scans or silently weaken the product requirements.

## 6. Compatibility and eligibility

- Initial development target: Factorio 2.1.25 stable (or a newer stable version selected deliberately at project start). Validate every API contract against the actual pinned version. Primary supported gameplay is Full Py/PyHardMode; define a minimal Base/feature-enabled test profile and verify optional Space Age, PyIndustry and AAI Loader configurations. Exact dependency list and science gates are established through native prototype audits.
- Determine refrigeration equipment from the final loaded ordinary prototypes, not hard-coded vanilla capacities. Avoid changing upstream mods. Preserve their mechanics, research order, quality and logistics.
- Preserve eligible biological/perishable items. Do not alter nuclear decay or intentional timed material transformations (e.g. hot-material cooling, charging/discharging or purification timers) merely because the engine uses spoilage to implement them. Independently audit Py/PyHardMode spoilable prototypes to create a short, documented eligibility policy; do not assume old exclusion tables are exhaustive.
- Native rocket and platform logistics only. No integration with Transport Drones internals. No promise that third-party virtual cargo transports preserve nested item identity.
- New mod identifier and namespace; no save conversion, old-mod migration, shared mutable state or old-mod runtime dependencies in initial scope. Migration or coexistence policy can be separately designed later; never silently replace the predecessor in existing saves.

## 7. Implementation architecture and correctness

Native engine first. These are responsibilities, not a mandate for one file per bullet:

```
data stage:  equipment + recipes + technologies + optional compatibility
runtime:     lifecycle events -> work queue -> preservation operations
             native electrical state -> cold accounting
             native pod identity -> charge/accounting/pack/unpack
             force research events -> current capabilities
```

Use a single deterministic processing mechanism for work that requires polling. Do not import the predecessor's scheduler or executor by default. Begin with a small due-work scheduler (e.g. bounded rotating buckets), implement only the complexity justified by profiling and correctness. Separate engine events from polling; avoid per-tick world/inventory scans and technology lookups. Per-facility power sampling must be counted and justified, not hidden outside workload reporting. Native electrical state may require sampling; prove the frequency necessary to preserve correct outage behaviour.

Where native per-inventory spoilage controls are unavailable, candidate mechanism is to extend writable native `spoil_tick` by earned recovery without reconstructing cargo. Use slot observations and elapsed time; protect freshness and stack identity conservatively. Store only stable references and primitive data needed for correctness; resolve transient inventory/slot handles after load. No parallel persistence for cargo already owned by the engine.

Define discovery/refresh latency, per-visit work cap, maximum supported workload, and policy under overload. Do not claim a global CPU limit that grows with workload. A short-lived item may spoil before polling observes it; measure and document this constraint rather than promise impossible perfect preservation. If practical gameplay cannot meet its intended protection, adjust the actual implementation or product design explicitly.

Handle construction, removal, mining, destruction, cloning, ownership, save/load, configuration changes and research changes using available native contracts. Avoid accidental retroactive credit on any transition. No additional framework, service, registry or abstraction without demonstrated need. Maintain source code and documentation separately from the predecessor.

## 8. Release acceptance

A first release requires: reproducible build on the pinned stable engine; local refrigeration useful without deep freeze; powered stationary freezer cools/warms correctly; research affects energy and reserve meaningfully and stops at finite caps; all supported equipment has one counterpart and one snowflake; a real automated pod round trip including charge, native movement, save/load, depletion, blocked output and reuse preserves cargo/identity and obeys mass; normal gameplay recipes available at appropriate stages; no heat-network dependency, old tier ladder, drone-specific integration or platform-freezer feature; representative performance and compatibility checks pass. No historical-save migration is required for a new independent mod.

The numeric balance and API gates above must be resolved before declaring the release implementation complete.

## 9. Reference material for feasibility

Official Factorio API references (latest documentation was accessible at preparation; confirm against the stable pin before implementation):

- https://lua-api.factorio.com/ — version selector
- https://lua-api.factorio.com/latest/prototypes/ItemWithInventoryPrototype.html
- https://lua-api.factorio.com/latest/classes/LuaItemCommon.html
- https://lua-api.factorio.com/latest/classes/LuaItemStack.html
- https://lua-api.factorio.com/latest/prototypes/ElectricEnergyInterfacePrototype.html

Earlier native feasibility experiments may be consulted as evidence only. Do not copy the old architecture simply because those experiments passed.
