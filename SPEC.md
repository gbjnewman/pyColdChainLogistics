# Py Cold Chain Logistics 2.0.0 — design specification

**Project shorthand:** Py Cold Chain 2  
**Internal mod ID and Mod Portal listing:** `pyColdChainLogistics` (unchanged)  
**Current released version:** 1.4.1  
**Redesigned release target:** 2.0.0  
**Date:** 20 December 2026  
**Status:** Core API feasibility established in PR #146; first recipe-pod implementation in progress.

This document is the product and engineering authority for 2.0.0. The old implementation is not the design reference. The previous perishable eligibility policy is explicitly reused; old code, prototypes, research, architecture and tests are not requirements.

## 1. Identity and supported environment

- Keep the existing internal mod name, Mod Portal listing, display identity and author credits.
- Release the redesign as version **2.0.0**. Do not create a second mod ID, listing or repository.
- “Py Cold Chain 2” is project shorthand, not a separate installable mod.
- This is a Pyanodons mod. Support Full Py and PyHardMode. Require `Enable All Feature Flags` >= 1.1.0 and the Factorio `quality` mod. AAI Loaders remain an optional compatibility target.
- The Space Age DLC is required by Enable All Feature Flags, but the `space-age` mod is explicitly unsupported and must remain disabled with Py. Space Age platform logistics are outside the 2.0.0 compatibility target.
- Establish exact dependency declarations and data-stage ordering against current Py releases; do not claim compatibility with the Space Age mod.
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
- Pods use ordinary belts, chests, trains and base-game rocket cargo. Space Age platform logistics are unsupported.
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
- Prefer native electrical behaviour. Use an ElectricEnergyInterface only where the visible storage entity cannot provide the required electrical interface.
- No heat entities, heat pipes, environmental sensors or duplicate electrical simulations.

Thermal Efficiency reduces preservation energy demand; it does not turn ordinary refrigeration into deep freezing.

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

These are balance targets, not measured results. Select actual joules after measuring baseline preservation power and representative journeys. If payload mass changes energy demand, account for it and recalculate. Every level must have a real effect; no hidden clamps or infinite research with no benefit.

The base pod must be useful at an early-to-mid Py stage, once its materials and energy infrastructure are practical. It must not require late-game research. Audit current Py/PyHM technology trees to choose exact prerequisites and science packs. Refrigeration precedes deep freezing.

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

### Full-load quantity and native rocket weight

Use final Factorio item prototype weights and stack sizes after all Py prototypes are loaded. Supported pod qualities are exactly `normal`, `uncommon`, `rare`, `epic` and `legendary`; Factorio's internal `quality-unknown` prototype is not a player-facing tier. A data-stage `weight` may be omitted while Factorio resolves it from recipes. The data-stage generator reproduces Factorio's documented item-weight algorithm and compares its result against runtime prototype weights in the pinned Full Py and PyHardMode profiles. Do not change cargo prototypes' native weights. If a result cannot be resolved safely or exceeds every pod quality's payload, skip that cargo rather than guessing.

Pod quality is an approved capacity progression: higher-quality pods gain both cargo slots and permitted payload mass. These two limits scale together, not independently.

Let:
- `S_0` = normal-quality cargo stack slots.
- `M_0` = normal-quality maximum cargo payload mass.
- `S_q` = actual slot capacity at pod quality `q`.
- `M_q` = maximum payload mass at pod quality `q`.
- `w_i` = final native item weight of cargo item `i`.
- `b_i` = native stack size of cargo item `i`.

Maintain proportional scaling:

```
M_q = M_0 * S_q / S_0
N_i,q = min(S_q * b_i, floor(M_q / w_i))
```

Each recipe consumes exactly `N_i,q` items of one cargo prototype for one pod quality. Generate the matching filled cargo variant for that cargo type and pod quality. If the result is zero or cannot be represented safely, do not generate a recipe; report the item for review.

Set each filled variant's native item weight explicitly:

```
filled_pod_weight_i,q = pod_tare_weight + (N_i,q * w_i)
```

The empty pod weighs its tare. Tare includes the reusable shell and energy-storage hardware. Energy Storage research improves energy capacity/density; it does not silently add cargo mass.

**Do not rely on automatic recipe-derived item weight.** Factorio applies `ingredient_to_weight_coefficient` and recipe-ordering rules to automatic weight. A single item prototype has one static weight; it cannot represent different payload weights for different stack quality values. Use a distinct filled prototype per cargo type and pod-quality level (or prove an equally exact native representation), with explicit weight on each. Verify actual base-game rocket cargo loading at every supported pod quality. The full cargo payload must never disappear because it is represented by a pod item.

Initial development balance: 15 normal slots, 100,000 native payload units and 10,000 native tare units. Slot counts by quality are 15/20/24/29/38 (rounded native-style +30% per quality level); payload scales with those slot counts. These are provisional pending representative Py journeys. Filled weight is rounded upward by less than one native unit to prevent underweight quantisation. Recipes with missing or unsafe weights are skipped; the runtime must reject any generated recipe whose resolved cargo weight no longer agrees.

### Sealed cargo-specific filled pod items

Candidate representation: one sealed `item-with-tags` filled prototype for each eligible cargo prototype **and each supported pod-quality level**. It is not an `item-with-inventory`.

Its tags contain a bounded manifest:
- logical pod serial;
- pod quality/capacity level;
- cargo prototype and exact quantity;
- the single cargo quality;
- one `spoil_percent` freshness value, including Factorio's native average when compatible stacks merge;
- stored energy in joules;
- last accounted tick and parameters needed for energy accounting.

This preserves one cargo quality and its resulting freshness state while enforcing one cargo type per pod. It exposes no nested inventory for manual insertion or extraction. Empty pods are unstackable and retain their pod quality, serial and residual energy. The pack/unpack conversion must return the same logical pod at the same pod quality.

The cargo is represented by the filled pod's self-contained item data while in transit. On unpacking, reconstruct the original cargo stacks, quality and freshness. This is a deliberate recipe-container representation, not a mixed-cargo inventory.

### Recipe execution and metadata preservation — critical feasibility gate

Factorio 2.1 provides `RecipePrototype::raise_on_crafted` and `RecipeCraftedEvent`. The event identifies the crafting entity and recipe, but does not provide the consumed ingredient stacks. An ordinary assembler recipe therefore cannot be assumed to transfer input spoilage/quality into its output.

The packer uses a script-controlled transaction with native recipe input/output inventories, never native crafting. It captures the exact input cargo prototype, quantity, quality and quantity-weighted `spoil_percent` of the consumed same-quality stacks, then attaches them to the filled pod. Native merged stacks retain Factorio's own average. The unpacker reads the manifest and restores the cargo stack. Test event ordering, input snapshot, output availability and quality/spoilage restoration on the minimum supported version.

If a normal crafting-machine path cannot guarantee this, use a small script-controlled packer implementing the same generated full-load recipes and visible workflow. Do not alter freshness beyond Factorio's native stack-merging average; preserve the resulting single value through packing, transit and unpacking. Do not silently substitute a nested inventory. If neither approach preserves cargo correctly, stop and report the limitation.

### Charging and preservation

- The packer charges the full-load pod from factory electricity.
- Base reserve is 10 minutes at baseline draw; research changes capacity and efficiency as specified above.
- Do not consume cargo or release a filled pod without a safe output path and required charge.
- Empty pods retain energy and do not consume it.
- Loaded pods preserve eligible cargo while energy remains. At depletion, cargo resumes native ageing; the pod is not destroyed.
- On unpack, account for elapsed time and energy before reconstructing cargo.
- Reproduce native spoil results and quality effects if cargo expires in transit.
- The returned empty pod retains its serial and residual energy. The packer tops up only missing reserve.
- Recipe conversion, save/load and repacking must never create or lose energy.

### Quality and capacity

Cargo quality must survive packing, transit and unpacking. Each pod contains exactly one cargo quality; the recipe-quality selector determines that cargo quality independently of pod quality. Pod quality is a separate, approved progression: higher pod quality increases both cargo slots and permitted payload mass proportionally. The exact full-load quantity therefore depends on both cargo prototype and pod quality. This is not an MK equipment ladder; it is the agreed native-quality capacity progression. Each filled cargo/pod-quality variant must have an explicit weight matching its exact payload. Preserve the empty pod's quality through packing and unpacking.

## 7. Equipment and recipes

| Equipment | Purpose |
|---|---|
| Refrigerated storage and supported PyIndustry roles | Local partial preservation |
| Cold-chain inserters | Local handling preservation |
| Optional AAI Loader counterparts | Local handling preservation |
| Stationary freezer warehouse | Local complete preservation at maximum cold |
| Empty reusable pod | Insulated reusable shell and energy storage |
| Filled cargo-specific pod variants | Full-load long-haul cargo |
| Packer | Full-load recipe, metadata capture and charging |
| Unpacker | Reverse recipe, cargo restoration and empty-pod return |

Recipe design must fit the actual Py economy:
- Refrigerated storage: corresponding ordinary storage role plus appropriate insulation, cooling and control components.
- Stationary freezer: suitable Py warehouse role plus cryogenic/electrical machinery and insulation.
- Pod shell: insulated enclosure plus compact energy-storage and cryogenic components.
- Packer/unpacker: appropriate Py industrial machinery, handling, control and power components.
- Filled pod recipes: generated from the eligible perishable list, pod-quality capacity and full-load formula.
- Unpacking recipes: exact reverse quantity, returning the empty pod.

Audit current Full Py/PyHardMode recipes, technology availability and science stages before choosing ingredients. No MK cooling components or tiered pod products. Base pods must be available at a useful early-to-mid stage.

## 8. Compatibility

- Full Py and PyHardMode.
- Required `Enable All Feature Flags` >= 1.1.0 and `quality` mod; the Space Age DLC is required, but the `space-age` mod is unsupported and must remain disabled.
- Optional AAI Loaders.
- PyIndustry roles where their prototypes exist.
- Use final loaded prototypes and actual capabilities; do not hard-code assumptions about installed Py content.
- Ordinary equipment remains untouched.
- No refrigerated wagons, Transport Drones adapters or platform freezer entities.
- Filled pods are ordinary cargo items. Their explicit native weight enforces rocket payload mass.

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
- Rocket weight includes pod tare and exact cargo payload; no filled variant bypasses the limit.
- Pods charge, preserve, deplete, unpack, return and recharge through native logistics, including base-game rocket cargo journeys.
- No refrigerated wagons, drone integration, heat mechanics, MK progression or platform freezer system remain.
- Full Py and PyHardMode, plus optional AAI configurations, pass representative checks. Space Age mod and platform compatibility are not claimed.
- Performance and save/load behaviour are measured.
- New gameplay is complete before migration begins; migration decisions are completed before publishing the update.

## 11. Factorio API references

Validate against Factorio 2.1.25 or later; 2.1.28 documentation is a current reference:

- https://lua-api.factorio.com/latest/prototypes/ItemWithTagsPrototype.html
- https://lua-api.factorio.com/latest/classes/LuaItemStack.html
- https://lua-api.factorio.com/latest/events.html (RecipeCraftedEvent)
- https://lua-api.factorio.com/latest/prototypes/RecipePrototype.html (raise_on_crafted)
- https://lua-api.factorio.com/latest/prototypes/ItemPrototype.html (weight)
- https://lua-api.factorio.com/latest/auxiliary/item-weight.html

Documentation establishes API mechanisms, not proof that the complete packer/unpacker works. The recipe-pod round trip, freshness capture and rocket-weight enforcement require actual headless experiments.
