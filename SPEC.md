# Py Cold Chain Logistics 2.0.0 — design specification

**Project shorthand:** Py Cold Chain 2  
**Internal mod ID and Mod Portal listing:** `pyColdChainLogistics` (unchanged)  
**Current released version:** 1.4.1  
**Redesigned release target:** 2.0.0  
**Date:** 20 December 2026  
**Status:** Core API feasibility, pod capacity rules and five-quality progression established; initial stationary refrigeration/deep-freezing runtime and in-machine pod charging implemented; gameplay balance, cargo-specific recipe generation and loaded Full Py/PyHardMode verification remain pending.

This document is the product and engineering authority for 2.0.0. The old implementation is not the design reference. The previous perishable eligibility policy is explicitly reused; old code, prototypes, research, architecture and tests are not requirements.

## 1. Identity and supported environment

- Keep the existing internal mod name, Mod Portal listing, display identity and author credits.
- Release the redesign as version **2.0.0**. Do not create a second mod ID, listing or repository.
- “Py Cold Chain 2” is project shorthand, not a separate installable mod.
- This is a Pyanodons mod. Support Full Py, PyHardMode and Space Age in a Pyanodons-supported configuration. AAI Loaders remain an optional compatibility target.
- Establish exact dependency declarations and data-stage ordering against current Py releases. Do not claim unsupported combinations of Py and vanilla Space Age.
- Initial Factorio minimum: **2.1.25**. Validate APIs against that version, not only the latest documentation.

The new implementation is greenfield in design. Reuse proven game data or API facts where useful, but do not preserve old mechanics or architecture merely to ease the rewrite.

## 2. Gameplay model

### Refrigeration — local production

Refrigeration extends the useful life of eligible goods in factory buffers and local handling chains. It applies to appropriate stationary storage roles, PyIndustry storage and cold-chain inserters. Optional AAI Loader counterparts may be added where the native loader type supports the behaviour.

Refrigeration is not deep freezing. Its maximum cold level remains below complete preservation. It is for production buffers and local handling, not indefinite storage or long-haul transport.

### Deep freezing — long-haul logistics

Deep freezing is a separate capability for specialised stationary storage and long-distance transport.

- One powered stationary freezer role provides local deep storage.
- Portable freezer pods are the long-haul solution.
- Pods use ordinary belts, chests, trains, rockets and Space Age platform logistics.
- **Refrigerated cargo wagons are removed from the design.**
- No Transport Drones integration.
- No platform-specific freezer, cargo bay, unloading bay or platform-only preservation system.

### Explicit exclusions

- No MK1/MK2/MK3 equipment ladder or equivalent fixed spoilage-multiplier ladder under different names.
- No heat pipes, heat networks, ambient heating, native heat reuse or environmental freezing dependency.
- No refrigerated cargo wagons, drone adapters or platform-specific preservation facilities.
- No requirement to freeze every perishable movement.
- Ordinary Factorio/Py equipment remains unchanged. Cold-chain counterparts preserve their native mechanical and logistic roles.

## 3. Perishable eligibility

Reuse the previous mod's eligibility policy:

1. Any item prototype with a positive spoil timer is eligible by default.
2. Exclude the `py-nuclear` subgroup.
3. When `pyalternativeenergy` is active, also exclude `redhot-coke`, `time-crystal`, `charged-auog` and `charged-dingrit`.

These are intentional timed transformations, not biological spoilage.

Run a fresh read-only spoilage audit against current Full Py and PyHardMode data before implementation is considered complete. Keep the policy above unless current prototype data demonstrates a concrete missing or obsolete exception. Document every change. Do not slow nuclear decay, heat-loss, charging/discharging or other intentional transformations simply because they use Factorio spoilage.

## 4. Cold and preservation model

### State and units

- Time is Factorio ticks; 60 ticks = one nominal game second at 60 UPS.
- Power is watts; stored energy is joules.
- Internal cold state (C\in[0,1]). Display it as (0) to (-100), using (-100C). This is a gameplay scale, not Celsius.
- (C=0): no preservation. (C=1): maximum cold and zero eligible ageing.
- Cold state belongs to a stationary facility or filled pod, not every ordinary item.

### Preservation law

Use a continuous cold-dependent ageing model, not research-defined spoilage multipliers. Initial candidate:

```
relative_ageing(C) = 1 - C
effective_age_ticks = integral(relative_ageing(C(t)), elapsed_ticks)
```

Validate the exact curve in gameplay. It must be monotonic, bounded, continuous and nonnegative.

- Refrigeration has a cold ceiling strictly below 1.
- Deep freezing can reach 1.
- Only award preservation for time the item was actually under the relevant cold capability.
- Preserve existing freshness; never rejuvenate an item or reverse a native spoil transformation.
- A newly arrived item receives no preservation for time before it entered the equipment.
- Below maximum cold, eligible goods continue ageing more slowly. At maximum cold, eligible goods stop ageing while the state is maintained.

### Stationary electrical behaviour

Use electricity only.

- Warm equipment starts at 0 and cools gradually when powered.
- Cooling draws more power than maintaining an already cold facility.
- Power loss causes gradual warming; restored power causes gradual recooling.
- Do not double-account energy between electrical buffers, cold state and preservation.
- Prefer native electrical behaviour. Use a hidden ElectricEnergyInterface for storage containers, which cannot declare an electric energy source. The script-controlled Packer/Unpacker also use a hidden interface for their variable freezing/charging load: their native crafting is disabled so the script retains transaction ownership. The interface is a network consumer, not a second preservation battery.
- No heat entities, heat pipes, environmental sensors or duplicate electrical simulations.

Thermal Efficiency reduces preservation energy demand; it does not turn ordinary refrigeration into deep freezing.

### Initial runtime defaults (provisional)

These are initial implementation values to make the systems functional. They are not final balance decisions; production-buffer and shelf-life measurements in Full Py/PyHardMode remain outstanding.

| Facility | Maximum cold | Full-power cooling time | Unpowered warming time | Cooling draw | Maintenance draw |
|---|---:|---:|---:|---:|---:|
| Refrigerated Shed | 0.75 (−75) | 60 s | 120 s | 20 kW | 5 kW |
| Refrigerated Storehouse | 0.75 (−75) | 60 s | 120 s | 40 kW | 10 kW |
| Freezer Warehouse | 1.0 (−100) | 120 s | 120 s | 80 kW | 20 kW |
| Packer / Unpacker | 1.0 (−100) | 120 s | 120 s | 20 kW | 5 kW |

- Cold is stored as a normalized value from 0 to 1 and corresponds to the intended 0 to −100 display scale. Ordinary refrigeration is capped below deep freezing.
- At full power, cold rises linearly to its facility ceiling over the stated cooling time. With no power, it warms to zero over the stated warming time. Partial supply is derived from Factorio's secondary-demand satisfaction and reduces cooling or causes warming according to available power.
- Power draw falls linearly from the cooling draw to the maintenance draw as the facility reaches its cold ceiling. It does not become a free permanent freezer.
- Each undercharged pod inside a Packer or Unpacker adds an initial 20 kW charging load. The base pod reserve is 120 kJ, so an empty pod takes six seconds to charge at full supply. Both values are provisional pending the Block H baseline measurement.
- Packing and unpacking wait until the pod is fully charged. This ensures a filled pod or returned empty pod cannot leave the machine with a partially charged reserve. A fully charged pod draws no additional charging load and remains full.
- The hidden interface has a one-tick electrical buffer; it is not an additional battery or preservation reserve. Pod charging energy is added only in proportion to the actual power supplied by the network. The same draw is not also added to a second machine-side energy store.
- Stationary storage inventories are checked every 15 ticks. Packer/Unpacker pod manifests are checked every tick, limited to those machines' small input/output inventories, so onboard reserve is never consumed while a pod is inside. There is no per-tick world scan. Raw perishable items in machine inventories are checked every 15 ticks.
- Inventory snapshots compare slot, item, quality, count and spoil tick. New or changed stacks receive no preservation for the preceding interval; fractional compensation is carried between scans. Factorio exposes no general inventory-change event, so an identical replacement with the same signature in the same slot cannot be distinguished from the original stack until the next scan.

### Packer and Unpacker — powered deep-freezing machines

The Packer and Unpacker are powered deep-freezing facilities as well as recipe-processing machines.

- Apply the machine's deep-freezing cold state to all eligible perishable items in both its input and output inventories.
- The Packer freezes partial cargo loads while waiting for the exact full-load recipe ingredients. The Unpacker freezes unpacked perishable cargo while it waits in the output inventory for collection.
- A filled pod held in either machine is preserved by the machine's cold state. Account for the cargo manifest's freshness while it is inside; do not also consume the pod's onboard reserve.
- Both machines cool gradually when powered, maintain maximum cold, and warm gradually on power loss. Restored power causes gradual recooling.
- The machine's electrical supply powers both its own freezing and pod charging. Any empty or filled pod held in either machine is recharged if below maximum; a fully charged pod remains fully charged.
- Never discharge a pod's onboard energy while it is inside either machine. If machine power is lost, charging stops and the pod's stored charge remains unchanged; the machine's cold state warms and its contents age according to the actual cold state.
- Do not double-account preservation or energy: while a pod is inside either machine, the machine's cold state preserves its cargo and the pod reserve is not consumed.

### Handling equipment

Inserters and loaders are local handling equipment, not long-haul freezers. Their preservation must help normal transfers without high-frequency polling of every inserter. Evaluate the least expensive native-compatible method. If useful preservation is not possible at viable runtime cost, report the limitation instead of silently increasing polling or adding a second portable-energy system.

## 5. Research and progression

Research changes capabilities and operating economics, not equipment tiers.

| Research | Purpose | Design |
|---|---|---|
| Thermal Engineering | Unlock local refrigeration | One capability unlock; no multiplier ladder |
| Cryogenic Engineering | Unlock deep freezing and pod logistics | One capability unlock |
| Thermal Efficiency | Reduce preservation power draw | 10 finite levels; proposed final draw 25% of baseline |
| Energy Storage | Increase pod reserve | 5 finite levels; +20% base reserve per level, reaching 2× |

### Science-pack gates

The following are the agreed, complete science-pack requirements for each research stage. Pack abbreviations:

- Automation = `automation-science-pack`
- Py1 = `py-science-pack-1`
- Logistic = `logistic-science-pack`
- Military = `military-science-pack`
- Py2 = `py-science-pack-2`
- Chemical = `chemical-science-pack`
- Py3 = `py-science-pack-3`
- Production = `production-science-pack`
- Py4 = `py-science-pack-4`
- Utility = `utility-science-pack`

| Research | Level(s) | Required science packs |
|---|---:|---|
| Thermal Engineering | Capability unlock | Automation |
| Cryogenic Engineering | Capability unlock | Automation + Py1 |
| Thermal Efficiency | 1–2 | Automation + Py1 |
| Thermal Efficiency | 3–4 | Automation + Logistic + Py2 |
| Thermal Efficiency | 5–6 | Automation + Py1 + Logistic + Py2 + Chemical + Py3 |
| Thermal Efficiency | 7–8 | Automation + Py1 + Logistic + Military + Py2 + Chemical + Py3 + Production + Py4 |
| Thermal Efficiency | 9–10 | Automation + Logistic + Chemical + Py3 + Production + Py4 + Utility |
| Energy Storage | 1 | Automation + Py1 |
| Energy Storage | 2 | Automation + Logistic + Py2 |
| Energy Storage | 3 | Automation + Py1 + Logistic + Py2 + Chemical + Py3 |
| Energy Storage | 4 | Automation + Py1 + Logistic + Military + Py2 + Chemical + Py3 + Production + Py4 |
| Energy Storage | 5 | Automation + Logistic + Chemical + Py3 + Production + Py4 + Utility |

These are the full pack sets for each stage; do not implicitly add packs from earlier stages or substitute later packs. None of these research gates requires Space Science or Space Age-only research.

The first pod is unlocked by Cryogenic Engineering at early Py1. Thermal Efficiency is split into five linked two-level research stages, and Energy Storage into five linked single-level stages. Each technology stage must have a fixed science-pack list: Factorio does not allow the required pack list to change between levels of one technology. Link the stages in order rather than trying to vary the packs inside a single multi-level technology.

### Proposed pod energy progression

Start with **10 minutes of preservation at baseline pod power draw**.

At 60 UPS:

```
base_reserve_joules = baseline_pod_power_watts * 600
```

Proposed Thermal Efficiency power-use curve:

```
Level:       0   1   2   3   4   5   6   7   8   9   10
Power (%): 100  89  79  69  60  52  44  37  32  27   25
```

Energy Storage reserve progression:

```
Level:          0    1    2    3    4    5
Capacity (E0): 1.0  1.2  1.4  1.6  1.8  2.0
```

Nominal full-reserve durations:

| Research | Duration |
|---|---:|
| Base pod, no research | 10 minutes |
| Maximum Thermal Efficiency only | 40 minutes |
| Maximum Energy Storage only | 20 minutes |
| Both branches at cap | 80 minutes |

These are balance targets, not measured results. Select actual joules after measuring baseline preservation power and representative journeys. If the cargo load changes energy demand, measure and account for it. Every level must have a real effect; no hidden clamps or infinite research with no benefit.

Refrigeration precedes deep freezing.

## 6. Portable pods: full-load recipe system

This is the approved pod gameplay model. It replaces the previous nested-inventory proposal.

### Player-facing lifecycle

Each pod is packed by recipe, contains one cargo item type, and must be completely filled.

```
1 empty pod + exact full-load quantity of fish
    -> 1 filled fish pod

1 filled fish pod
    -> 1 empty reusable pod + the same fish quantity
```

Generate one packing/unpacking recipe pair for each eligible perishable item prototype and each supported pod quality. Each pod contains exactly one cargo item type and one cargo quality. The pod quality is fixed by the recipe variant; the machine's recipe-quality selection independently selects the cargo quality. Each recipe prototype permits recipe-quality selection, so five recipe variants per cargo type cover the five pod-quality levels while the selected recipe quality determines cargo quality. No mixed-cargo or mixed-quality pods and no partial-load recipes are permitted. When compatible stacks of the same item and quality merge, Factorio's native inventory behaviour averages their freshness. The pod stores that resulting single `spoil_percent` value; it does not preserve separate freshness batches. A packer waits for the exact recipe ingredients and never dispatches an underfilled pod.

Each filled cargo-and-pod-quality-specific item is unstackable. Unpacking returns the empty reusable pod and its cargo. The logical pod identity and remaining energy survive the filled/empty conversion.

### Capacity and rocket transport

The pod's absolute cargo-capacity ceiling is **half of the effective Steel Chest inventory capacity** in the final loaded mod configuration. Capacity is measured in inventory stack slots, not physical dimensions and not weight.

Let `S` be the final `steel-chest` prototype's `inventory_size`, after the loaded mods and startup settings have applied.

- Maximum pod capacity in slots: `M = floor(S / 2)`. Rounding down ensures the pod never exceeds half the chest's capacity when `S` is odd.
- Assign the five supported pod qualities an ordinal rank: normal = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5.
- Capacity for a pod quality with rank `q`: `C(q) = ceil(M * q / 5)` slots.
- Do not hardcode separate Full Py or PyHardMode capacities. Read the effective Steel Chest inventory size and derive every quality's slot budget from these two formulas.
- Standard Full Py without PyHardMode has a 48-slot Steel Chest: `M = 24`, producing normal/uncommon/rare/epic/legendary capacities of **5/10/15/20/24 slots**.
- PyHardMode sets the Steel Chest to 20 slots: `M = 10`, producing capacities of **2/4/6/8/10 slots**.
- Each cargo-specific full-load recipe uses the allocated slot budget multiplied by that cargo prototype's native `stack_size`. A pod still contains exactly one cargo item type and one cargo quality.
- If another mod reduces the maximum below five slots, adjacent pod qualities may receive the same integer slot budget after rounding. Never exceed `M` to force five distinct values.

Pod capacity and rocket cargo weight are separate constraints. Each filled-pod item prototype (one per cargo type and pod quality) has a fixed `weight` property assigned in its prototype definition. That static prototype weight is what Factorio accounts for in inventory and rocket cargo-weight limits. The filled pod represents one complete, fixed load, so no per-instance weight is needed. The item tags preserve cargo identity, quantity, cargo quality, freshness, pod identity and energy; they do not add weight. Do not calculate weights at runtime or reproduce, approximate or maintain Factorio's weight calculations. The numeric weight assigned to each prototype remains a separate design value; do not derive it from slot capacity or cargo quantity, and do not invent a formula.

Supported pod qualities are exactly `normal`, `uncommon`, `rare`, `epic` and `legendary`; Factorio's internal `quality-unknown` prototype is not a player-facing tier.

### Sealed cargo-specific filled pod items

Use one sealed `item-with-tags` filled prototype for each eligible cargo prototype **and each supported pod-quality level**. It is not an `item-with-inventory`. Assign each filled prototype its own fixed `weight` in the prototype definition; never store or derive that weight per item instance.

Its tags contain a bounded manifest:
- logical pod serial;
- pod quality;
- cargo prototype and exact quantity;
- the single cargo quality;
- one `spoil_percent` freshness value, including Factorio's native average when compatible stacks merge;
- stored energy in joules;
- last accounted tick and parameters needed for energy accounting.

Weight is not part of the tag manifest; it belongs to the filled item prototype and is fixed for every instance of that prototype.

This preserves one cargo quality and its resulting freshness state while enforcing one cargo type per pod. It exposes no nested inventory for manual insertion or extraction. Empty pods are unstackable and retain their pod quality, serial and residual energy. The pack/unpack conversion must return the same logical pod at the same pod quality.

The cargo is represented by the filled pod's self-contained item data while in transit. On unpacking, reconstruct the original cargo stacks, quality and freshness. This is a deliberate recipe-container representation, not a mixed-cargo inventory.

### Recipe execution and metadata preservation — critical feasibility gate

Factorio 2.1 provides `RecipePrototype::raise_on_crafted` and `RecipeCraftedEvent`. The event identifies the crafting entity and recipe, but does not provide the consumed ingredient stacks. An ordinary assembler recipe therefore cannot be assumed to transfer input spoilage/quality into its output.

The packer uses a script-controlled transaction with native recipe input/output inventories, never native crafting. It captures the exact input cargo prototype, quantity, quality and quantity-weighted `spoil_percent` of the consumed same-quality stacks, then attaches them to the filled pod. Native merged stacks retain Factorio's own average. The unpacker reads the manifest and restores the cargo stack. Test event ordering, input snapshot, output availability and quality/spoilage restoration on the minimum supported version.

If a normal crafting-machine path cannot guarantee this, use a small script-controlled packer implementing the same generated full-load recipes and visible workflow. Do not alter freshness beyond Factorio's native stack-merging average; preserve the resulting single value through packing, transit and unpacking. Do not silently substitute a nested inventory. If neither approach preserves cargo correctly, stop and report the limitation.

### Charging and preservation

- Both the Packer and Unpacker charge any empty or filled pod held in their inventories, using the machine's electrical supply.
- If a pod is below its maximum reserve, top up only the missing joules. If it is fully charged, maintain full charge.
- A pod must not discharge its onboard energy while inside either machine. The machine's own freezer preserves the pod's cargo while it is held there; do not run a second pod-energy preservation draw.
- The Packer and Unpacker also freeze eligible perishable items in their input and output inventories. Partial pack loads and unpacked cargo waiting for collection remain preserved while the machine is at maximum cold.
- If machine power is lost, charging stops but the pod's stored charge remains unchanged. The machine warms gradually, and its contents age according to the actual cold state. Do not use the pod's onboard reserve to mask machine power loss.
- Base pod reserve is 10 minutes at baseline draw; research changes capacity and efficiency as specified above.
- During transit, loaded pods preserve eligible cargo while energy remains. At depletion, cargo resumes native ageing; the pod is not destroyed.
- Do not consume cargo or release a filled pod without a safe output path and required charge.
- Empty pods retain energy and do not consume it.
- On unpack, account for elapsed time under the Unpacker's cold state before reconstructing cargo. Pod reserve remains unchanged while the pod is inside the Unpacker.
- Reproduce native spoil results and quality effects if cargo expires in transit.
- The returned empty pod retains its serial and residual energy. Either machine tops up only missing reserve when the pod is held inside it.
- Recipe conversion, save/load and repacking must never create or lose energy.

### Quality and capacity

Cargo quality must survive packing, transit and unpacking. Each pod contains exactly one cargo quality; the recipe-quality selector determines that cargo quality independently of pod quality. Pod quality is a separate progression: its five levels receive proportional slot budgets using the rank formula in Capacity and rocket transport. Higher pod quality therefore allows a larger full cargo load, up to the dynamic half-Steel-Chest ceiling. The actual item count for a cargo type is its quality-specific slot budget multiplied by that cargo prototype's native stack size. This is not an MK equipment ladder. Preserve the empty pod's quality through packing and unpacking.

## 7. Equipment and recipes

This section defines the equipment recipes only. Full-load cargo-specific pod packing and unpacking recipes are deliberately excluded and remain in the separate pod-capacity design block.

There is exactly one shared **Cooling Unit**. It is a component used by equipment that actually performs refrigeration. There are no Cooling Unit tiers or MK variants.

### 7.1 Cooling Unit

Prototype name: `cc-cooling-unit`. Player-facing name: **Cooling Unit**.

| Ingredient | Quantity |
|---|---:|
| `small-parts-01` | 2 |
| `inductor1` | 1 |
| `ceramic` | 2 |
| `copper-plate` | 4 |

One recipe produces one Cooling Unit in 5 seconds. Thermal Engineering unlocks the recipe.

### 7.2 Refrigerated PyIndustry storage

These recipes produce new refrigerated counterparts by consuming the corresponding basic PyIndustry building and adding the refrigeration hardware. They retain the source building's storage role and mechanical properties. They are crafted conversions, not in-place upgrades.

**Refrigerated Shed**

| Ingredient | Quantity |
|---|---:|
| `py-shed-basic` | 1 |
| Steel plate | 5 |
| Electronic circuit | 2 |
| Capacitor 1 | 2 |
| Copper cable | 10 |
| Cooling Unit | 1 |

**Refrigerated Storehouse**

| Ingredient | Quantity |
|---|---:|
| `py-storehouse-basic` | 1 |
| Steel plate | 10 |
| Electronic circuit | 4 |
| Capacitor 1 | 4 |
| Copper cable | 20 |
| Cooling Unit | 2 |

Both recipes are unlocked by Thermal Engineering. The one-unit/two-unit distinction is a fixed equipment-size choice: a shed is the smaller facility; a storehouse is the larger one. These counts are not calculated from inventory slots and do not change with PyHardMode's inventory-size setting.

This recipe set covers the basic shed and basic storehouse only. It does not add vanilla storage-chest, PyIndustry deposit or PyIndustry logistic-role variants. The latter are a separate design decision; PyIndustry's logistic-container research itself requires Automation, Logistic and Chemical science, so including those variants here would pull the local refrigeration equipment into a substantially later progression stage.

### 7.3 Cold-chain inserters

Each supported powered inserter counterpart consumes its corresponding ordinary inserter plus:

| Ingredient | Quantity |
|---|---:|
| Corresponding ordinary inserter | 1 |
| Steel plate | 2 |
| Electronic circuit | 1 |
| Capacitor 1 | 1 |
| Copper cable | 5 |
| Cooling Unit | 1 |

Apply this recipe to the supported source prototypes: `inserter`, `long-handed-inserter`, `fast-inserter`, `bulk-inserter`, and `py-stack-inserter` where that Py prototype is present. Each gets one Cooling Unit; do not scale the component count by inserter throughput. The source inserter remains an ingredient, so its existing recipe and technology progression are preserved.

Thermal Engineering unlocks the cold-chain recipes. A recipe cannot be crafted until its corresponding ordinary inserter is also available. Do not create a burner-inserter counterpart; burner inserters have no electrical supply for active refrigeration.

### 7.4 Stationary freezer warehouse

**Freezer Warehouse**

| Ingredient | Quantity |
|---|---:|
| `py-warehouse-basic` | 1 |
| Steel plate | 20 |
| Electronic circuit | 10 |
| Capacitor 1 | 10 |
| Copper cable | 40 |
| Iron gear wheel | 10 |
| Cooling Unit | 4 |

Unlock: Cryogenic Engineering.

The basic Py warehouse is the structural base. The additional steel reinforces the large building; the circuits, capacitors and cable provide its electrical control and distribution; the gear wheels represent the larger mechanical assembly. Four of the same Cooling Unit modules suit the warehouse's larger scale. Deep-freezing capability comes from Cryogenic Engineering and the powered operating behaviour, not a stronger Cooling Unit or a second component type.

### 7.5 Empty reusable pod

**Empty Pod**

| Ingredient | Quantity |
|---|---:|
| Steel chest | 1 |
| Steel plate | 10 |
| Electronic circuit | 5 |
| Capacitor 1 | 5 |
| Copper cable | 10 |
| Cooling Unit | 1 |

Unlock: Cryogenic Engineering.

The steel chest and extra steel form the reusable shell; the electronic circuit and copper cable provide control and connections; the five Capacitor 1 components form the pod's onboard electrical reserve; the Cooling Unit provides refrigeration. Do not add a separate Battery MK00 to this recipe. The packer recharges the pod, and Energy Storage research affects its reserve. The filled-pod cargo recipes and their fixed native prototype weights are not part of this equipment recipe.

### 7.6 Packer and unpacker

Both machines are powered deep-freezing facilities and pod charging stations, not merely recipe converters. Each machine freezes eligible perishable items in its input and output inventories, including partial cargo loads waiting in the Packer and unpacked cargo waiting in the Unpacker. Each machine also charges empty or filled pods held in it. A pod below maximum charge is topped up from the machine's electrical supply; a fully charged pod remains full. The pod's onboard energy must never discharge while it is inside either machine. The machine's electricity supplies both its own freezing and pod charging.

**Packer**

| Ingredient | Quantity |
|---|---:|
| Assembling machine 1 | 1 |
| Burner inserter | 2 |
| Steel plate | 10 |
| Electronic circuit | 10 |
| Capacitor 1 | 5 |
| Copper cable | 20 |
| Iron gear wheel | 10 |
| Cooling Unit | 1 |

**Unpacker**

| Ingredient | Quantity |
|---|---:|
| Assembling machine 1 | 1 |
| Burner inserter | 2 |
| Steel plate | 10 |
| Electronic circuit | 8 |
| Capacitor 1 | 3 |
| Copper cable | 15 |
| Iron gear wheel | 10 |
| Cooling Unit | 1 |

Both unlock through Cryogenic Engineering. One Cooling Unit per machine provides its own deep-freezing capability; the pod's Cooling Unit remains a separate onboard component. The Packer's larger electrical/control component allowance is retained from the original recipe; both machines support pod charging, so this recipe difference does not imply different charging eligibility.

The earlier draft used Fast Inserters in these machine recipes. Use Burner Inserters instead: Py moves the ordinary inserter recipe to Logistics, so Fast Inserters would risk making the packer/unpacker unavailable at the agreed early-Py1 pod introduction. The burner inserters are consumed as mechanical handling components; the packer and unpacker themselves remain electrically powered.

### 7.7 Research and ingredient progression

The science-pack gates remain exactly as agreed in §5.

**Thermal Engineering**
- Science packs: Automation Science only.
- Prerequisites: `ceramic`, `electronics`, and `py-warehouse-research`.
- Unlocks: Cooling Unit, Refrigerated Shed, Refrigerated Storehouse and cold-chain inserter recipes.

These prerequisites keep every ingredient available without introducing a later science pack:
- Full Py moves the `inductor1` recipe to Ceramic; Ceramic uses Automation Science.
- Electronic circuit and Capacitor 1 recipes unlock through Electronics. Full Py makes Electronics depend on Sap Stage 1; that technology also uses Automation Science.
- Basic PyIndustry shed, storehouse and warehouse recipes unlock through Py Warehouse Research, which depends on Steel Processing and uses Automation Science.

**Cryogenic Engineering**
- Science packs: Automation Science + Py Science Pack 1.
- Prerequisites: Thermal Engineering and `py-science-pack-1`.
- Unlocks: Freezer Warehouse, Empty Pod, Packer and Unpacker.

This makes the first usable pod and both machines available at early Py1. Their ingredients are already available through the Thermal Engineering prerequisite chain; no Logistic, Chemical, Production, Utility or Space Science ingredient gate is introduced.

PyHardMode changes PyIndustry container inventory sizes through its setting, but does not change these basic building recipes. Keep the Cooling Unit counts fixed by equipment type; do not derive them from configured inventory capacity.

### 7.8 Explicit scope

- One Cooling Unit item and one recipe; no tiers or upgrades.
- Equipment recipes in this section only. Do not generate cargo-specific full-load pod packing/unpacking recipes here.
- No refrigerated cargo wagons, Transport Drones integration, platform-specific freezer facilities, heat systems or migration work.
- Optional AAI Loader compatibility remains a separate later decision.

## 8. Compatibility

- Full Py and PyHardMode.
- Space Age in a Pyanodons-supported configuration.
- Optional AAI Loaders.
- PyIndustry roles where their prototypes exist.
- Use final loaded prototypes and actual capabilities; do not hard-code assumptions about installed Py content.
- Ordinary equipment remains untouched.
- No refrigerated wagons, Transport Drones adapters or platform freezer entities.
- Factorio's rocket cargo inventory must enforce the fixed `weight` property assigned to each filled-pod prototype.

## 9. Migration — deliberately deferred

Migration is required eventually because the same mod identity and listing are retained. It must not influence the new implementation.

**Do not implement, prototype, test or accommodate old-save migration while building the new system.** Complete and verify the new 2.0.0 gameplay first.

Afterward:
1. Audit released 1.4.1 save assets.
2. Convert only assets with a clear semantic equivalent and preserve player value.
3. If an old asset has no sensible equivalent, prefer allowing the player to keep it as a legacy item/entity where Factorio permits.
4. Retain only minimum legacy prototype definitions needed to keep those assets loadable, and only in the separate migration phase. They must not reintroduce old gameplay or constrain the new architecture.
5. Remove or destroy player assets only if no safe preservation option exists, and obtain explicit approval.
6. Add focused migration tests only after migration decisions are made.

No old runtime state, compatibility branch, prototype family or save migration belongs in the new implementation blocks.

## 10. Release acceptance

Version 2.0.0 is ready only when:
- The same mod identity loads as version 2.0.0 on the supported engine.
- Local refrigeration is useful but cannot reach complete preservation.
- Stationary freezing cools/warms gradually using electricity only.
- Research has measurable effects and finite honest caps.
- Every eligible perishable has a full-load, one-item-type pod recipe and matching unpacking path.
- Filled variants preserve cargo quantity, quality and spoilage state.
- Empty/filled conversion preserves logical pod identity and remaining energy.
- Rocket cargo must enforce each filled-pod prototype's assigned fixed `weight` property.
- Pods charge, preserve, deplete, unpack, return and recharge through native logistics, including Space Age rocket/platform journeys.
- No refrigerated wagons, drone integration, heat mechanics, MK progression or platform freezer system remain.
- Full Py, PyHardMode, supported Space Age and optional AAI configurations pass representative checks.
- Performance and save/load behaviour are measured.
- New gameplay is complete before migration begins; migration decisions are completed before publishing the update.

## 11. Factorio API references

Validate against Factorio 2.1.25 or later; 2.1.28 documentation is a current reference:

- https://lua-api.factorio.com/latest/prototypes/ItemWithTagsPrototype.html
- https://lua-api.factorio.com/latest/classes/LuaItemStack.html
- https://lua-api.factorio.com/latest/events.html (RecipeCraftedEvent)
- https://lua-api.factorio.com/latest/prototypes/RecipePrototype.html (raise_on_crafted)

Documentation establishes API mechanisms, not proof that the complete packer/unpacker works. The pod lifecycle, freshness capture and native rocket cargo-weight enforcement require actual headless experiments.
