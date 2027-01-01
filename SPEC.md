# Py Cold Chain Logistics 2.0.0 — design specification

**Project shorthand:** Py Cold Chain 2  
**Internal mod ID and Mod Portal listing:** `pyColdChainLogistics` (unchanged)  
**Current released version:** 1.4.1  
**Redesigned release target:** 2.0.0  
**Date** — 26 December 2026

**Status** — Design revised after the [scheduler experiments](TODO.md#s-scheduler-review). The development build refrigerates loose goods in Py Sheds and Storehouses. The accounting changes, vanilla integration, sealed storage and production pod journeys described below remain work for 2.0.0.

This document defines the product and engineering requirements. [TODO.md](TODO.md) separates completed work and measurements from the implementation plan. The released 1.4.1 architecture does not constrain the redesign.

## 1. Identity and supported environment

- Keep the existing internal mod name, Mod Portal listing, display identity and author credits.
- Release the redesign as version **2.0.0**. Do not create a second mod ID, listing or repository.
- “Py Cold Chain 2” is project shorthand, not a separate installable mod.
- Required support: vanilla Factorio with the required spoilage feature enabled, vanilla Space Age, Full Py, PyHardMode, and Pyanodons-supported Space Age configurations. Vanilla compatibility is also needed for the later migration phase. AAI Loaders remain an optional compatibility target.
- Require only `base >= 2.1.25` and the spoilage feature (`spoiling_required`). Quality, Space Age, other expansion features and all Py modules are optional; preserve optional dependency ordering. Enable Py spoilage where applicable. Do not claim unsupported combinations of Py and vanilla Space Age.
- Without Quality, support normal shells and normal cargo using the rank-1 ceiling in §6. With Quality, support all five player-facing qualities. Do not require the Quality mod or `quality_required`.
- Initial Factorio minimum: **2.1.25**. Validate APIs against that version, not only the latest documentation.

The new implementation is greenfield in design. Reuse proven game data or API facts where useful, but do not preserve old mechanics or architecture merely to ease the rewrite.

## 2. Gameplay model

### Local production

Use a Refrigerated Shed or Storehouse in Py, or a Refrigerated Steel Chest in vanilla, to slow spoilage in production buffers. Players use ordinary items, inserters, inventory bars and filters. Refrigeration stays above 0°C. Brief transfers may get little benefit. A loop between refrigerators must not repeatedly restore freshness.

### Deep storage and transport

Deep freezing requires a sealed pod. A Packer seals one full load and an Unpacker returns the cargo and reusable shell. The same pod travels on ordinary belts, in chests and trains, and through rocket and platform logistics where its weight permits.

For long-term storage, place filled pods in a powered Freezer Warehouse in Py or a Freezer Steel Chest in vanilla. The freezer replenishes their reserves. Loose items in these freezers age normally. For a loose buffer, use a refrigerator.

A sealed load spends reserve wherever it waits. When power fails, charging stops and each pod continues on its remaining reserve. Depleted cargo ages normally. Only powered cargo at −150°C after maximum Thermal Efficiency can enter stasis.

### Player information

Show operating temperature, cooling or holding state, power loss and disabled Py decay where applicable. Distinguish loose refrigeration from pod storage in equipment descriptions. For a sealed load show cargo, quantity, cargo and shell qualities, remaining charge and estimated protection time at the current draw. Explain when a load is too heavy for its intended rocket. Localise all player-facing text.

### Explicit exclusions

- No MK1/MK2/MK3 equipment ladder or equivalent fixed spoilage-multiplier ladder under different names.
- No heat pipes, heat networks, ambient heating, native heat reuse or environmental freezing dependency.
- No refrigerated cargo wagons, drone adapters or platform-specific preservation facilities.
- No requirement to freeze every perishable movement.
- Ordinary Factorio/Py equipment remains unchanged. Cold-chain counterparts preserve their native mechanical and logistic roles.

## 3. Perishable eligibility

### Loose refrigeration

1. Any item prototype with a positive spoil timer is eligible by default.
2. Exclude the `py-nuclear` subgroup.
3. When `pyalternativeenergy` is active, also exclude `redhot-coke`, `time-crystal`, `charged-auog` and `charged-dingrit`.

Keep these exclusions for intentional decay, cooling and charge loss. The [Py audit](TODO.md#c-perishable-eligibility-and-py-audit) found 72 eligible items and 25 exclusions with decay enabled. Recheck the loaded data before completion and document any change to the policy.

### Safe pod cargo

Start with the loose refrigeration list. A packing recipe is available only when the complete spoilage behaviour can be preserved inside a sealed load. Check result chains, quality effects, item counts and safe output capacity. Prevent generated pods from becoming cargo themselves.

Carry elapsed ageing through successive results, including Py sea sponge sprouts. A timer that triggers a world effect needs separate treatment. For example, [biter eggs hatch where they expire](https://wiki.factorio.com/Biter_egg). Resolving that event only at unpacking changes its time and location. Keep such cargo out of pod recipes until equivalent behaviour is demonstrated. Report excluded cargo and the reason. Its eligibility for loose refrigeration is unchanged.

## 4. Cold and preservation model

### State and units

- Time is Factorio simulation ticks; 60 ticks = one nominal in-game second at 60 UPS. This is a unit conversion only; it does not prescribe a facility update interval or scheduler cadence.
- All gameplay timing uses simulation ticks exclusively. Measure elapsed time from differences between `game.tick` values. Do not use wall-clock time, measured UPS or `game.speed` to alter thermal, electrical, freshness or scheduling calculations. A lower achieved UPS or deliberately reduced game speed changes how quickly simulation ticks pass in real time; it does not change the in-game duration represented by those ticks. Express rates per simulation tick, or convert documented per-second rates using 60 ticks per nominal in-game second. Never multiply or divide those rates by `game.speed`.
- Use a single deterministic scheduler for registered facilities. Its deadlines and work limits are defined below.
- Power is watts; stored energy is joules.
- Use a simplified gameplay temperature in degrees Celsius, not the former abstract 0 to −100 scale. Fahrenheit equivalents may be displayed using the ordinary conversion; the underlying mechanic is unchanged. Do not imply real-world thermodynamic or biological accuracy.
- Stationary equipment starts at 28°C and warms towards that fixed temperature without sufficient electricity. No ambient-temperature simulation.
- Thermal state belongs to a facility or filled pod, not every ordinary item.
- Refrigerators always have a target above 0°C. Freezers have a target below 0°C; complete cryogenic stasis occurs only at −150°C (−238°F), reached at maximum Thermal Efficiency research.

### Temperature and research progression

Retain the researched temperature targets and power fractions. Level 0 means the equipment has been unlocked with no Thermal Efficiency research. Use the refrigerator targets for loose buffers and the freezer targets for powered deep storage and sealed pods.

| Thermal Efficiency | Refrigerator (°C) | Freezer (°C) | Demand (% of baseline) |
|---:|---:|---:|---:|
| 0 | 5.0 | −18 | 100 |
| 1 | 4.6 | −25 | 89 |
| 2 | 4.2 | −35 | 79 |
| 3 | 3.8 | −45 | 69 |
| 4 | 3.4 | −60 | 60 |
| 5 | 3.0 | −75 | 52 |
| 6 | 2.6 | −90 | 44 |
| 7 | 2.2 | −105 | 37 |
| 8 | 1.8 | −120 | 32 |
| 9 | 1.4 | −135 | 27 |
| 10 | 1.0 | −150 | 25 |

**Balance proposal for measurement**

| Fully cooled cargo | Initial shelf life | Highest finite shelf life | Final level |
|---|---:|---:|---|
| Loose refrigerated goods | 3× | 10× at level 10 | Continues ageing |
| Sealed cargo with reserve | 20× | 100× at level 9 | Stasis at −150°C |

These are candidate endpoints. Select intermediate rates and final values using measured buffer times, journey lengths and consumption. Each level must have a useful effect. Keep the development curve as the comparison baseline until that decision. The earlier 5×–20× and 100×–5,000× ranges describe the model used for [S6](https://github.com/gbjnewman/pyColdChainLogistics/pull/200), which found that repeated native writes could give different targets the same effective rate.

### Preservation law

Use one continuous temperature-dependent relative ageing rate. At 28°C the rate is 1. At each finite balance anchor it is the reciprocal of the shelf-life multiplier. At −150°C it is 0. Sort the anchors by temperature and linearly interpolate the **rate** between them. Clamp to the endpoint rates outside the range. Research changes the target and power draw. It does not multiply preservation a second time.

```
effective_age_ticks = integral(relative_ageing(T(t)), elapsed_ticks)
```

- Rate is monotonic with temperature, continuous, bounded between 0 and 1, and independent of the research level once the actual temperature is known.
- Apply §3 to loose buffers and §6 to sealed cargo. Excluded goods age normally.
- Only powered sealed cargo at −150°C can stop ageing. Warming increases the rate continuously.

### Stationary inventory freshness accounting

Factorio owns ordinary items, transfers, stacking and completed spoil transformations. A visit can observe a stack but cannot establish its exact arrival time. [S4](https://github.com/gbjnewman/pyColdChainLogistics/pull/198) showed why giving every arrival a whole interval of preservation is unsafe. The same agar gained lifetime on eleven consecutive round trips.

**Account for temperature first.** At each electrical update, use the actual elapsed ticks and joules delivered. Divide those joules by the researched full cooling demand times elapsed seconds and clamp the resulting power fraction to 0–1. Treat this average as constant over the interval. Integrate the linear temperature trajectory until it reaches its limit, then integrate the remaining time at that temperature. Keep the precomputed slopes and cumulative areas for the ageing curve.

```
prevented_age_ticks = integral(1 - relative_ageing(T(t)), elapsed_interval)
```

Accumulate each interval once per facility until its next inventory scan. A power update alone never writes a cargo stack.

**Credit continued storage conservatively.** During one native inventory pass, remember only the last observation needed for each occupied eligible slot. Compare the item name, quality, count and absolute expiry after the previous write. Treat an unchanged name, quality and expiry with a count that has not increased as evidence of continued storage. An empty slot, changed stack, invalid observation or first sighting receives no past credit. Record the live expiry for scheduling even when no credit is due. Drop stale observations on removal or incompatible inventory changes.

This is a heuristic. Indistinguishable replacements can escape detection, and moved or merged goods can lose some benefit. Measure those cases, frequent transfers and save size. Do not track ordinary items across the factory or intercept their transfers.

**Apply whole ticks.** At the scan, combine the accumulated credit with one fractional remainder per facility. Take the whole ticks once, retain only the fraction and clear the accumulated intervals. For each matching live stack, advance its native `spoil_tick` by the whole credit, capped at the current tick plus its quality-specific spoil duration. Read back the resulting expiry. Never bank unused whole ticks, credit excluded or expired items, or reverse a transformation. Confirm write behaviour on Factorio 2.1.25. Sealed cargo keeps its own fractional age under §6.

### Facility scheduling and workload (D4)

Keep one indexed binary min-heap and one record per registered facility, ordered by next due tick and unit number. Keep the heap position on that record. Remove and reschedule directly without duplicate entries. Use simulation ticks exclusively. Keep the first scheduled service one tick after registration, subject to backlog.

**Separate power and inventory deadlines.** Track the last electrical update and last inventory scan independently. Schedule the earliest pending deadline in the same heap. The ordinary deadline is the inventory deadline, or the fallback power deadline if there is no inventory work.

- An earlier cooling check settles actual energy, temperature and accumulated credit, then configures the next electrical window. It leaves the inventory deadline and slot observations untouched.
- A due inventory scan settles any remaining elapsed interval first and applies the accumulated credit once. If both deadlines are due, combine the work. Never visit the same building twice in one tick or replay missed intervals.
- Bound power-only work separately so a burst of cooling checks cannot starve inventory scans. Establish the allowance and tie handling under congestion before enabling the change. No unbounded work outside the scheduler, including the provisional pass over all pod machines every 15 ticks.

**Inventory deadlines** come from the earliest live native expiry found in the same scan and the shortest eligible duration across loaded items and qualities.

```
expiry_due_tick    = earliest_future_spoil_tick - 1
discovery_due_tick = last_scan_tick + minimum_positive_spoil_ticks - 1
inventory_due_tick = min(expiry_due_tick, discovery_due_tick)
```

Use the available deadline if one is absent. Partly spoiled arrivals can expire before discovery. Allow successive near-expiry scans within budget. With no eligible timers, skip loose inventory reads and retain bounded power accounting using the full warm-to-target cooling duration as the fallback interval. Pod processing has separate work to schedule even when loose scans are unnecessary.

**Cooling deadlines** predict the earliest full-power transition to maintenance. At 0.5°C per second, one degree takes 120 ticks.

```
cooling_due_tick = last_power_tick + max(1, ceil((temperature - target) * 120))
```

Predict only above target. Wait until the cooling deadline before claiming arrival and confirm it using received energy. Retain the 10⁻⁹°C tolerance for numerical rounding. Allow at most one extra check before the pending ordinary deadline. On insufficient power, keep requesting cooling and preserve that deadline. Do not retry every tick.

**Bounded scans.** Cache the sum of relevant inventory capacities for each loaded facility and supported building quality. Count empty and barred slots. Establish recipe-aware bounds before scheduling crafting inventories. Cache eligible item durations by cargo quality. Refresh the caches on configuration changes.

```
scan_cost(f, q) = sum_i S[f, i, q]
S_max = max_(f, q) scan_cost(f, q)
slots_per_tick = 4 * S_max
```

Retain this scan allowance as the baseline. Charge the placed building's actual quality-specific cost for one complete scan. Inspect at most five candidates in due order and choose the first complete job that fits. Restore skipped entries with unchanged deadlines. Restart after service. Leave excess work due for the following tick. Only when due work is clear may spare scan capacity service inventory work early, within `ceil(remaining_slots / S_max)` ticks, at most four. Never service a predicted cooling transition early.

**Electrical collection.** After selecting the next deadline, set the input limit from requested power and size the collection buffer for the planned interval plus one tick of slack. A late visit must account for its full elapsed time but only the energy actually received. Report an overrun instead of inventing supply. The [S5 comparison](https://github.com/gbjnewman/pyColdChainLogistics/pull/199) found more overruns in 22 of 24 cases. It did not isolate the cause. Measure the change against both S1 and S2.

**Persistence.** Keep the registry in `storage` keyed by unit number. Preserve pending credit, remainder, observations and deadlines across save/load. Never mutate `storage` in `on_load`. On configuration change, rebuild heap membership using the earlier of the saved and recalculated deadlines. Preserve last accounting times, collected energy and the current electrical window until the next visit. Operate on registered facilities only.

### Stationary electrical behaviour

Use electricity only. The agreed baseline thermal demand, independent of cargo quantity and configured inventory capacity, is:

| Equipment | Cooling Units | Active cooling | Maintenance |
|---|---:|---:|---:|
| Refrigerated Shed | 1 | 200 kW | 50 kW |
| Refrigerated Storehouse | 2 | 400 kW | 100 kW |
| Freezer Warehouse | 4 | 2 MW | 500 kW |
| Packer | 1 | 500 kW | 125 kW |
| Unpacker | 1 | 500 kW | 125 kW |
| Refrigerated Steel Chest (vanilla design) | 1 | 100 kW | 25 kW |
| Freezer Steel Chest (vanilla design) | 1 | 500 kW | 125 kW |

The table gives the initial thermal budgets. Freezer and machine charging draws additional measured energy. Thermal Efficiency scales active and maintenance demand with the fractions above. It does not change heating or cooling speed. Establish the charging power, its relationship to freezer temperature and the power available to each pod under contention before balancing storage.

- Full-power cooling rate: 0.5°C per nominal game second (30°C/min).
- Unpowered warming rate: 1/6°C per nominal game second (10°C/min).
- Clamp cooling to the current research target and warming to 28°C.
- Maintenance demand is one quarter of active cooling demand. At the target, request maintenance power rather than full cooling power.
- Use actual thermal power received relative to the researched full cooling demand. At 100% the equipment cools at full speed, at 75% at two-thirds speed, at 50% at one-third speed, at 25% it holds temperature, and at 0% it warms at full speed. Interpolate proportionally between these points. At the target, adequate maintenance power holds temperature; a shortfall causes warming. Restoring power resumes cooling from the current temperature.
- Do not double-account energy between electrical buffers, thermal state and preservation.
- Retain one hidden ElectricEnergyInterface (EEI) per refrigerated or freezer container, including the vanilla counterparts. Tie its lifecycle to the parent, with no generation or player interaction. Account for actual supply once, including buffer changes. Evaluate the machines' native electrical supply before adding an interface. The provisional 200 kW machine input cannot meet the 500 kW thermal budget plus charging.
- No heat entities, heat pipes, environmental sensors or duplicate electrical simulations.

At full power, cooling from 28°C takes 46 seconds to 5°C, 54 seconds to 1°C, 92 seconds to −18°C, and 356 seconds to −150°C. Unpowered warming back to 28°C takes three times those durations. These are calculated balance targets, not test results.

### Packing, unpacking and stationary storage

The Packer and Unpacker handle loose items and sealed pods differently. Eligible partial inputs and unpacked outputs use the loose refrigeration rules, including the above-zero target. Both machines can replenish pods. The Freezer Warehouse and Freezer Steel Chest provide powered storage for sealed pods. Their cold state never grants preservation to loose stacks.

Apply §6 once to each sealed load, including time in machine queues. Replenish only from power actually supplied after thermal costs. A building cannot give a sealed pod an additional interval of preservation. Never charge through an outage.

### Handling equipment

Ordinary inserters remain the default. Defer refrigerated inserters from the initial release unless normal moving transfers show a meaningful preservation benefit at viable runtime cost. A blocked hand alone is insufficient evidence. Keep optional AAI Loader work deferred until the core system is complete.

## 5. Research and progression

Research changes capabilities and operating economics, not equipment tiers.

| Research | Purpose | Design |
|---|---|---|
| Thermal Engineering | Unlock local refrigeration | One capability unlock; no multiplier ladder |
| Cryogenic Engineering | Unlock deep freezing and pod logistics | One capability unlock |
| Thermal Efficiency | Lower target temperatures, improve preservation and reduce power draw | 10 finite levels; refrigeration 5°C to 1°C, freezing −18°C to −150°C, final draw 25% of baseline; see §4 |
| Energy Storage | Increase pod reserve | 5 finite levels; +20% base reserve per level, reaching 2× |

### Py science-pack gates

The table lists the science packs each Py technology consumes directly. Prerequisites and equipment ingredients determine when players can use the unlocks (§7.8).

**Pack abbreviations**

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

| Research | Level(s) | Science packs consumed directly |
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

These are the full pack sets for each Py stage; do not implicitly add packs from earlier stages or substitute later packs. None of these Py research gates requires Space Science or Space Age-only research. A separate vanilla-only research progression is defined in §5.1; it uses only base-game science packs and does not alter the Py gates.

Thermal Engineering unlocks Py refrigeration at early Py1 because it requires Py Warehouse Research. Cryogenic Engineering follows Thermal Engineering and unlocks the first pod at the same science stage.

Thermal Efficiency is split into five linked two-level research stages, and Energy Storage into five linked single-level stages. Each technology stage must have a fixed science-pack list: Factorio does not allow the required pack list to change between levels of one technology. Link the stages in order rather than trying to vary the packs inside a single multi-level technology.

### 5.1 Vanilla science-pack progression (accepted design)

This research branch is for vanilla Factorio without Pyanodons modules, including vanilla Space Age. It reuses the same Thermal Efficiency effects and Energy Storage effects defined above; only the science-pack costs and prerequisites differ from the Py branch. These are the accepted initial research costs; gameplay balance has not yet been measured.

**Capability unlocks**

| Research | Prerequisites | Unit count | Unit time | Science packs | Unlocks |
|---|---|---:|---:|---|---|
| Thermal Engineering (`cc-thermal-engineering`) | Steel Processing (`steel-processing`), Electronics (`electronics`) | 50 | 15 s | Automation | Cooling Unit and Refrigerated Steel Chest |
| Cryogenic Engineering (`cc-cryogenic-engineering`) | Thermal Engineering, Battery (`battery`), Chemical Science Pack (`chemical-science-pack`) | 100 | 30 s | Automation + Logistic + Chemical | Freezer Steel Chest, Empty Pod, Packer and Unpacker |

**Thermal Efficiency** uses five linked technologies, each granting two levels. Unit counts are per level.

| Technology | Thermal Efficiency levels | Unit count | Unit time | Science packs |
|---|---:|---:|---:|---|
| Thermal Efficiency 1 | 1–2 | 100 | 30 s | Automation + Logistic |
| Thermal Efficiency 3 | 3–4 | 150 | 30 s | Automation + Logistic + Chemical |
| Thermal Efficiency 5 | 5–6 | 200 | 30 s | Automation + Logistic + Chemical + Production |
| Thermal Efficiency 7 | 7–8 | 250 | 30 s | Automation + Logistic + Chemical + Production + Utility |
| Thermal Efficiency 9 | 9–10 | 300 | 30 s | Automation + Logistic + Chemical + Production + Utility |

The shared technology identities are `cc-thermal-efficiency-1`, `cc-thermal-efficiency-3`, `cc-thermal-efficiency-5`, `cc-thermal-efficiency-7` and `cc-thermal-efficiency-9`, in both Py and vanilla branches. The first stage requires `cc-thermal-engineering`. The second stage also requires `cc-cryogenic-engineering`; each later stage requires the preceding stage. This allows early refrigeration improvement before deep freezing is unlocked, while later research improves both capabilities.

**Energy Storage** uses five linked single-level technologies. Unit counts are per level.

| Technology | Energy Storage level | Unit count | Unit time | Science packs |
|---|---:|---:|---:|---|
| Energy Storage 1 | 1 | 100 | 30 s | Automation + Logistic |
| Energy Storage 2 | 2 | 150 | 30 s | Automation + Logistic + Chemical |
| Energy Storage 3 | 3 | 200 | 30 s | Automation + Logistic + Chemical + Production |
| Energy Storage 4 | 4 | 250 | 30 s | Automation + Logistic + Chemical + Production + Utility |
| Energy Storage 5 | 5 | 300 | 30 s | Automation + Logistic + Chemical + Production + Utility |

The shared technology identities are `cc-energy-storage-1` through `cc-energy-storage-5`, in both Py and vanilla branches. Energy Storage 1 requires `cc-cryogenic-engineering`; each later level requires the preceding level. The existing reserve effect remains unchanged: each level adds 20% of base reserve, reaching 2× at level 5.

The vanilla progression deliberately uses the ordinary base-game production science sequence. It does not require Military Science, Space Science or any Space Age-specific science pack. The final two stages of each research line use the same pack types but higher unit counts; Space Science is intentionally not introduced merely to distinguish the final stage.

### Proposed pod energy progression

Start with **10 minutes of preservation at baseline pod power draw**.

At 60 UPS:

```
base_reserve_joules = baseline_pod_power_watts * 600
```

Use the Thermal Efficiency targets and demand fractions in §4. The nominal durations below assume continuous operation at the researched draw. Establish actual baseline watts and portable temperature behaviour with a representative journey. Stationary cooling rates do not automatically apply to pods.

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

## 6. Portable pods and powered storage

### Player-facing lifecycle

A player selects a packing recipe, supplies one empty reusable shell and the exact quantity of a single cargo at one quality, then sends the sealed pod through ordinary logistics. The Packer waits for a full load, the required charge and a safe output. The Unpacker returns the same logical shell and the cargo in its current state.

```
empty shell + N items → charge and seal → one filled pod
filled pod → storage or transport → open → returned shell + cargo or spoil results
```

Prove one complete Py journey before generating the full catalogue. Include sealing, a real transfer, waiting, depletion, save/load, opening and reuse. Then integrate stationary charging and verify quality, spoilage and rocket limits before expanding to every supported cargo variant.

### Capacity and rocket transport

The pod's absolute cargo-capacity ceiling is **half of the effective Steel Chest inventory capacity** in the final loaded mod configuration. Capacity is measured in inventory stack slots, not physical dimensions and not weight.

Let `S` be the final `steel-chest` prototype's `inventory_size`, after the loaded mods and startup settings have applied.

- Maximum pod capacity in slots: `M = floor(S / 2)`. Rounding down ensures the pod never exceeds half the chest's capacity when `S` is odd.
- Assign the five supported pod qualities an ordinal rank: normal = 1, uncommon = 2, rare = 3, epic = 4, legendary = 5.
- Capacity for a pod quality with rank `q`: `C(q) = ceil(M * q / 5)` slots.
- Do not hardcode separate Full Py or PyHardMode capacities. Read the effective Steel Chest inventory size and derive every quality's slot budget from these two formulas.
- Standard Full Py without PyHardMode has a 48-slot Steel Chest: `M = 24`, producing normal/uncommon/rare/epic/legendary capacities of **5/10/15/20/24 slots**.
- PyHardMode sets the Steel Chest to 20 slots: `M = 10`, producing capacities of **2/4/6/8/10 slots**.
- The slot budget sets an upper bound on a full load. Its exact quantity also depends on the cargo and the transport limits below.
- If another mod reduces the maximum below five slots, adjacent pod qualities may receive the same integer slot budget after rounding. Never exceed `M` to force five distinct values.

Set an explicit positive empty-shell weight. For each safe cargo and shell quality choose **one fixed full load** of `N` items. Use the slot limit in all configurations. For a rocket-capable load also respect the intended silo's lift limit.

```
1 <= N <= C(q) * cargo.stack_size
W_filled = W_empty_pod + N * W_cargo
W_filled <= W_lift    (for a rocket-capable load)
```

For example, a [48-slot Steel Chest](https://github.com/wube/factorio-data/blob/2.1.25/base/prototypes/entity/entities.lua#L5208-L5232) gives a normal shell a five-stack ceiling. Five stacks of [agricultural science](https://github.com/wube/factorio-data/blob/2.1.25/space-age/prototypes/item.lua#L64-L77) already weigh 1,000 kg. A standard [rocket](https://wiki.factorio.com/Agricultural_science_pack) has no room left for the shell. A launchable recipe therefore needs a smaller fixed load. The production launch still needs verification.

Establish shell mass, available cargo weights, intended routes and exact quantities before catalogue generation. If no positive load fits a route, report that limit and make any surface-only restriction clear to players. Do not silently use a partial recipe or invent missing weights.

Assign `W_filled` once on the filled prototype. Leave aggregate weight enforcement to Factorio. Never store weight in tags, reproduce the automatic weight algorithm or infer an implicit cargo weight from a guessed recipe. Resolve unavailable data-stage weights before enabling affected variants.

### Shell and cargo quality

Generate a pack/unpack pair and one unstackable `item-with-tags` filled prototype for each supported cargo and shell quality. The recipe variant and filled prototype name identify the shell quality. The recipe quality selects the cargo quality, which is also the filled item's **native quality**. Ordinary filters must be able to route two grades of the same cargo in the same grade of shell.

Constrain the empty shell ingredient and returned shell to the recipe's shell quality. Confirm independent selection, native filtering and restoration on Factorio 2.1.25. Without Quality use only normal shells and cargo. With Quality use the five ranks above and exclude `quality-unknown`.

### Sealed manifest

The filled item has no manually accessible inventory. Its bounded tags carry the logical serial, shell quality, cargo name, count and quality, initial freshness and accumulated fractional age, remaining joules, last accounted tick and the thermal and draw parameters needed to settle the interval. Keep the native quality and manifest consistent. Empty shells are unstackable and keep their serial, shell quality and residual energy. They consume no reserve.

### Recipe execution and metadata preservation — critical feasibility gate

Factorio 2.1 provides `RecipePrototype::raise_on_crafted` and `RecipeCraftedEvent`. The event identifies the crafting entity and recipe, but does not provide the consumed ingredient stacks. An ordinary assembler recipe therefore cannot be assumed to transfer input spoilage/quality into its output.

Use a script-controlled transaction with the machine's native recipe input and output inventories. Capture the exact same-quality portions and their quantity-weighted native spoil percentage before consumption. Respect native merging. Never mix cargo types or qualities. Prevent alternate crafting or recycling paths that bypass the manifest.

Check the complete matching manifest before opening. A wrong load must neither be consumed nor indefinitely block a matching load. Establish a safe recovery path for a single incompatible input. Commit only with room for all outputs. A failed transaction leaves inputs, outputs, serials and energy intact. Ordinary elapsed ageing and legitimate charging continue during a blockage.

### One clock for each sealed load

1. **Seal.** Charge the shell from measured machine power, topping up only its missing reserve. Start the sealed interval when packing succeeds. Record the actual tick, cargo state, stored energy and applicable parameters.
2. **Travel or wait.** The same clock runs on belts, in trains, rockets, ordinary storage, freezers and both machines, including blocked outputs and outages. No transfer detection or periodic search of cargo in transit is needed.
3. **Account before a change.** At recharge or opening, settle elapsed simulation ticks once using the previous reserve, draw and thermal parameters. Apply §4 to the powered portion, then ordinary ageing for time after depletion. Retain fractional ageing in the manifest across updates. Advance through all elapsed spoil results under §3. A read-only status display may project the same calculation without committing it twice.
4. **Recharge.** A powered freezer or machine can replace missing energy incrementally. Debit actual available joules once. Limit each top-up to the missing reserve and the total to delivered charging energy. During an outage no energy is added. A later top-up or research change cannot improve past freshness or create stored energy.
5. **Open.** Restore the resulting items, counts, quality and remaining freshness once and return the same serial and shell quality with the settled residual energy. A depleted pod survives. Repacking must never refresh cargo or reset its reserve for free.

Settle only at known interactions. Define portable cooling, parameter changes, charger throughput and the allocation of limited power during the first journey and storage work. Keep the base reserve and research effects in §5 measurable.

## 7. Equipment and recipes

The equipment recipes below retain separate Py and vanilla ingredient lists and research gates. Share common recipe and unlock construction. Load exactly one branch per output. Cargo recipes belong to §6. The deferred inserter recipes are reference designs only.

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

This Py recipe set covers the basic shed and basic storehouse only. Vanilla steel-chest counterparts are specified in §7.7. PyIndustry deposit and logistic-role variants remain excluded. The latter are a separate design decision; PyIndustry's logistic-container research itself requires Automation, Logistic and Chemical science, so including those variants here would pull the local refrigeration equipment into a substantially later progression stage.

### 7.3 Cold-chain inserters (deferred)

Apply the following design only if the handling assessment in §4 justifies inclusion.

Each supported powered inserter counterpart consumes its corresponding ordinary inserter plus:

| Ingredient | Quantity |
|---|---:|
| Corresponding ordinary inserter | 1 |
| Steel plate | 2 |
| Electronic circuit | 1 |
| Capacitor 1 | 1 |
| Copper cable | 5 |
| Cooling Unit | 1 |

Apply this Py recipe to the supported source prototypes: `inserter`, `long-handed-inserter`, `fast-inserter`, `bulk-inserter`, and `py-stack-inserter` where that Py prototype is present. The vanilla counterpart list and recipe variant are specified in §7.7. Each gets one Cooling Unit; do not scale the component count by inserter throughput. The source inserter remains an ingredient, so its existing recipe and technology progression are preserved.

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

The basic Py warehouse retains its storage role and uses four of the same Cooling Unit. Cryogenic Engineering unlocks powered storage and recharging of sealed loads under §6. Loose goods age normally.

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

Packing and unpacking are two operations with shared thermal and charging rules (§§4 and 6). Keep the separate machine identities and recipes below as the baseline. Evaluate one machine with selectable recipes on the first journey. Decide whether to combine them after checking native filters, safe recipe changes and the player workflow.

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

Both unlock through Cryogenic Engineering. Each has one Cooling Unit and can recharge pods. The Packer's additional components do not change charging eligibility.

The earlier draft used Fast Inserters in these machine recipes. Use Burner Inserters instead: Py moves the ordinary inserter recipe to Logistics, so Fast Inserters would risk making the packer/unpacker unavailable at the agreed early-Py1 pod introduction. The burner inserters are consumed as mechanical handling components; the packer and unpacker themselves remain electrically powered.

### 7.7 Vanilla-only equipment recipe variants (accepted design)

The following recipes are selected when the supported configuration is vanilla without Pyanodons equipment prototypes. They use only base-game ingredients and technology. They do not alter the Py recipes above. The shared thermal, electrical, preservation, pod and scheduler mechanics remain the same.

If PyIndustry's required basic facility prototypes are present in a supported Full Py/PyHardMode configuration, use the Py recipe branch. If no PyIndustry content is installed, use this vanilla branch. If PyIndustry is active but its required supported facility prototypes are incomplete, report the unsupported partial configuration rather than silently substituting vanilla recipes into a partial Py installation. Never register two recipe variants for the same output.

#### 7.7.1 Cooling Unit — vanilla recipe

The output remains `cc-cooling-unit`; only the recipe ingredients differ from the Py variant.

| Ingredient | Quantity |
|---|---:|
| Steel plate | 2 |
| Electronic circuit | 2 |
| Iron gear wheel | 2 |
| Copper cable | 5 |

One recipe produces one Cooling Unit in 5 seconds. Thermal Engineering unlocks it.

#### 7.7.2 Vanilla stationary storage

**Refrigerated Steel Chest** — prototype `cc-refrigerated-steel-chest`.

Clone the vanilla Steel Chest's storage capacity and native container behaviour. Change only the prototype identity, localisation, recipe and cold-chain thermal role.

| Ingredient | Quantity |
|---|---:|
| Steel chest | 1 |
| Steel plate | 5 |
| Electronic circuit | 2 |
| Copper cable | 10 |
| Cooling Unit | 1 |

Unlock: Thermal Engineering. It uses the refrigerator temperature progression in §4 and the proposed 100 kW active / 25 kW maintenance demand in §4.

**Freezer Steel Chest** — prototype `cc-freezer-steel-chest`.

Clone the vanilla Steel Chest's storage capacity and native container behaviour. Change only the prototype identity, localisation, recipe and cold-chain thermal role.

| Ingredient | Quantity |
|---|---:|
| Steel chest | 1 |
| Steel plate | 10 |
| Electronic circuit | 4 |
| Battery | 2 |
| Copper cable | 20 |
| Iron gear wheel | 5 |
| Cooling Unit | 1 |

Cryogenic Engineering unlocks the Freezer Steel Chest. It replenishes sealed pods under §§4 and 6 with an initial thermal budget of 500 kW active and 125 kW maintenance. Both chest variants inherit the final loaded Steel Chest inventory size and behaviour.

#### 7.7.3 Vanilla cold-chain inserters (deferred)

Apply the following design only if the handling assessment in §4 justifies inclusion.

Create counterparts for the base-game powered inserters `inserter`, `long-handed-inserter`, `fast-inserter` and `bulk-inserter`. If the Space Age `stack-inserter` prototype is present, create its counterpart too. Do not require Space Age for the vanilla base-game branch. Do not create a burner-inserter counterpart.

Each counterpart recipe consumes:

| Ingredient | Quantity |
|---|---:|
| Corresponding ordinary inserter | 1 |
| Steel plate | 2 |
| Electronic circuit | 1 |
| Copper cable | 5 |
| Cooling Unit | 1 |

Thermal Engineering unlocks these recipes. Since each ordinary inserter remains an ingredient, its existing recipe and technology availability remain prerequisites in practice. The vanilla `bulk-inserter` is a base-game source; the separate `stack-inserter` is conditional on Space Age.

#### 7.7.4 Vanilla Empty Pod, Packer and Unpacker

These outputs retain the shared identities `cc-empty-pod`, `cc-packer` and `cc-unpacker`. Battery replaces Py's Capacitor 1 as the vanilla recipe component representing onboard or machine electrical storage; it is a recipe ingredient, not a separate runtime energy simulation.

**Empty Pod**

| Ingredient | Quantity |
|---|---:|
| Steel chest | 1 |
| Steel plate | 10 |
| Electronic circuit | 5 |
| Battery | 5 |
| Copper cable | 10 |
| Cooling Unit | 1 |

Unlock: Cryogenic Engineering.

**Packer**

| Ingredient | Quantity |
|---|---:|
| Assembling machine 1 | 1 |
| Burner inserter | 2 |
| Steel plate | 10 |
| Electronic circuit | 10 |
| Battery | 5 |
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
| Battery | 3 |
| Copper cable | 15 |
| Iron gear wheel | 10 |
| Cooling Unit | 1 |

Both machines unlock through Cryogenic Engineering and use the same loose refrigeration, sealing and charging rules as the Py branch. Burner inserters are mechanical components. The machines use electricity.

#### 7.7.5 Vanilla research and unlock summary

The vanilla Thermal Engineering and Cryogenic Engineering prerequisites, science-pack sets, unit counts and times are defined in §5.1. Thermal Efficiency and Energy Storage retain the same ten-level and five-level effects and caps as the Py branch, using the vanilla science progression in §5.1. No Py science pack, Space Science or Space Age-specific science pack is required.

The recipe quantities and research costs above are accepted initial design values. The vanilla chest electrical demands are accepted initial values for V3 integration; all remain subject to gameplay balance review after implementation.

### 7.8 Research and ingredient progression

The Py science-pack gates remain exactly as agreed in §5.

**Thermal Engineering**
- Each research unit costs one Automation Science Pack.
- Prerequisites: `ceramic`, `electronics`, and `py-warehouse-research`.
- Unlocks the Cooling Unit, Refrigerated Shed and Refrigerated Storehouse. See §7.3 for deferred inserters.

In Full Py and PyHardMode, Py Warehouse Research requires Py Science Pack 1 and unlocks the basic Shed, Storehouse and Warehouse. Keep this prerequisite and the basic buildings in the conversion recipes. Players can first build refrigerated storage at early Py1.

In Full Py, Ceramic unlocks `inductor1`. Electronics requires Sap Stage 1 and unlocks the electronic circuit and Capacitor 1. These technologies are available with Automation Science. All prerequisites and direct ingredient sources for refrigerated storage must be reachable with Automation and Py1.

**Cryogenic Engineering**
- Science packs: Automation Science + Py Science Pack 1.
- Prerequisites: Thermal Engineering and `py-science-pack-1`.
- Unlocks: Freezer Warehouse, Empty Pod, Packer and Unpacker.

This makes the first usable pod and both machines available at early Py1. Their ingredients are already available through the Thermal Engineering prerequisite chain; no Logistic, Chemical, Production, Utility or Space Science ingredient gate is introduced.

PyHardMode changes PyIndustry container inventory sizes through its setting, but does not change these basic building recipes. Keep the Cooling Unit counts fixed by equipment type; do not derive them from configured inventory capacity.

### 7.9 Explicit scope

- One Cooling Unit item and one active recipe variant per supported configuration; no tiers or upgrades.
- Equipment recipes in this section only. Do not generate cargo-specific full-load pod packing/unpacking recipes here.
- No refrigerated cargo wagons, Transport Drones integration, platform-specific freezer facilities, heat systems or migration work.
- Optional AAI Loader compatibility remains a separate later decision.

## 8. Compatibility

- Required configurations and optional features are defined in §1, including vanilla Factorio, vanilla Space Age, Full Py, PyHardMode and supported Py/Space Age combinations.
- Support both normal-quality-only and Quality-enabled configurations.
- AAI Loaders remain optional and deferred until the core system is complete.
- PyIndustry roles where their prototypes exist.
- Use final loaded prototypes and actual capabilities; do not hard-code assumptions about installed Py content.
- Ordinary equipment remains untouched.
- No refrigerated wagons, Transport Drones adapters or platform freezer entities.
- Each filled-pod prototype's explicit weight must equal the empty pod's weight plus the exact full-load cargo weight; where rocket cargo is available, Factorio must enforce that weight.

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

Version 2.0.0 requires the following outcomes.

- The same mod identity loads on the minimum supported engine in the configurations in §1. Ordinary equipment remains unchanged. Optional integrations are unnecessary for core gameplay.
- Local refrigeration measurably slows ageing in production buffers. Moving cargo between refrigerators does not repeatedly restore freshness. Excluded items transform normally.
- Power delivery, recovery, inventory work and save/load behaviour are measured under representative and congested workloads. The measurements cover the cost of slot observations and machine processing.
- Powered freezer storage sustains sealed loads within its charging capacity. Loose goods cannot enter stasis. Queued pods use the same clock during travel, storage and blackouts. Only powered sealed cargo at −150°C can stop ageing.
- Research has finite, measurable effects. Document the selected balance values, power costs and actual reserve durations. Show meaningful operating status and protection time.
- Every transport-safe cargo has the supported full-load recipes and a safe return path. Document exclusions. Preserve quality, freshness, spoil outcomes, logical identity and energy through the complete journey.
- Each filled pod has its explicit shell-plus-cargo weight. Verify launchable loads and rejection of overweight cargo through actual rocket and platform logistics where supported.
- Verify production, packing, blocked queues, recharge, transport, depletion, unloading and reuse in the required profiles. Confirm multiplayer determinism and measure performance.
- Maintain the exclusions in §2. Complete new gameplay before beginning §9 and resolve migration before publication.

## 11. Factorio API references

Use the current API as a reference. Confirm the required behaviour on Factorio 2.1.25.

- https://lua-api.factorio.com/latest/prototypes/ItemWithTagsPrototype.html
- https://lua-api.factorio.com/latest/classes/LuaItemStack.html
- https://lua-api.factorio.com/latest/events.html (RecipeCraftedEvent)
- https://lua-api.factorio.com/latest/prototypes/RecipePrototype.html (raise_on_crafted)
- https://lua-api.factorio.com/latest/auxiliary/item-weight.html
- https://lua-api.factorio.com/latest/prototypes/RocketSiloPrototype.html#lift_weight
- https://lua-api.factorio.com/latest/types/ItemIngredientPrototype.html#quality_min
- https://lua-api.factorio.com/latest/types/ItemProductPrototype.html#quality_min

Documentation establishes API mechanisms, not proof that the complete packer/unpacker works. The pod lifecycle, freshness capture and native rocket cargo-weight enforcement require actual headless experiments.
