# Py Cold Chain Logistics 2.0.0 — design specification

**Project shorthand:** Py Cold Chain 2  
**Internal mod ID and Mod Portal listing:** `pyColdChainLogistics` (unchanged)  
**Current released version:** 1.4.1  
**Redesigned release target:** 2.0.0  
**Date:** 20 December 2026  
**Status:** Core API feasibility established; pod maximum-capacity rule and five-quality progression agreed. Vanilla equipment and progression are accepted design and its V2 static data-stage branch is implemented; runtime integration, cargo-specific recipe quantities and verification remain pending.

This document is the product and engineering authority for 2.0.0. The old implementation is not the design reference. The previous perishable eligibility policy is explicitly reused; old code, prototypes, research, architecture and tests are not requirements.

## 1. Identity and supported environment

- Keep the existing internal mod name, Mod Portal listing, display identity and author credits.
- Release the redesign as version **2.0.0**. Do not create a second mod ID, listing or repository.
- “Py Cold Chain 2” is project shorthand, not a separate installable mod.
- Required support: vanilla Factorio with the required spoilage feature enabled, vanilla Space Age, Full Py, PyHardMode, and Pyanodons-supported Space Age configurations. Vanilla compatibility is also needed for the later migration phase. AAI Loaders remain an optional compatibility target.
- Require only `base >= 2.1.25` and the spoilage feature (`spoiling_required`). Quality, Space Age, other expansion features and all Py modules are optional; preserve optional dependency ordering. Enable Py spoilage where applicable. Do not claim unsupported combinations of Py and vanilla Space Age.
- When Quality is absent, support normal-quality pods and cargo at the agreed normal-quality capacity. When Quality is enabled, support the five agreed qualities. Do not require the Quality mod or `quality_required`.
- Initial Factorio minimum: **2.1.25**. Validate APIs against that version, not only the latest documentation.

The new implementation is greenfield in design. Reuse proven game data or API facts where useful, but do not preserve old mechanics or architecture merely to ease the rewrite.

## 2. Gameplay model

### Refrigeration — local production

Refrigeration extends the useful life of eligible goods in factory buffers and local handling chains. It applies to the vanilla Refrigerated Steel Chest, appropriate PyIndustry storage roles and supported cold-chain inserters. Optional AAI Loader counterparts may be added where the native loader type supports the behaviour.

Refrigeration is not deep freezing. Its target temperature remains above 0°C at every research level, with fully cooled shelf life increasing from 5× to 20×. It is for production buffers and local handling, not indefinite storage or long-haul transport.

### Deep freezing — long-haul logistics

Deep freezing is a separate capability for specialised stationary storage and long-distance transport. Initial fully cooled freezing gives 100× shelf life; cryogenic stasis is the final Thermal Efficiency achievement, not an immediate unlock.

- One powered stationary freezer role provides local deep storage: the Freezer Steel Chest in vanilla configurations and the Freezer Warehouse in the Py configuration.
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

- Time is Factorio simulation ticks; 60 ticks = one nominal in-game second at 60 UPS. This is a unit conversion only; it does not prescribe a facility update interval or scheduler cadence.
- All gameplay timing uses simulation ticks exclusively. Measure elapsed time from differences between `game.tick` values. Do not use wall-clock time, measured UPS or `game.speed` to alter thermal, electrical, freshness or scheduling calculations. A lower achieved UPS or deliberately reduced game speed changes how quickly simulation ticks pass in real time; it does not change the in-game duration represented by those ticks. Express rates per simulation tick, or convert documented per-second rates using 60 ticks per nominal in-game second. Never multiply or divide those rates by `game.speed`.
- “Facility scheduling and workload” below describes the D4 scheduler and the changes planned in [Block S](TODO.md#s-scheduler-review).
- Power is watts; stored energy is joules.
- Use a simplified gameplay temperature in degrees Celsius, not the former abstract 0 to −100 scale. Fahrenheit equivalents may be displayed using the ordinary conversion; the underlying mechanic is unchanged. Do not imply real-world thermodynamic or biological accuracy.
- Stationary equipment starts at 28°C and warms towards that fixed temperature without sufficient electricity. No ambient-temperature simulation.
- Thermal state belongs to a facility or filled pod, not every ordinary item.
- Refrigerators always have a target above 0°C. Freezers have a target below 0°C; complete cryogenic stasis occurs only at −150°C (−238°F), reached at maximum Thermal Efficiency research.

### Temperature and research progression

Thermal Efficiency determines the achievable operating temperature and the fraction of baseline electrical demand. The shelf-life multipliers in this table are consequences of the shared temperature-dependent ageing curve at those targets, not separate research multipliers. Level 0 means no Thermal Efficiency research after the relevant equipment unlock.

| Thermal Efficiency level | Refrigerator (°C) | Shelf life | Freezer (°C) | Shelf life | Power demand (% of baseline) |
|---:|---:|---:|---:|---:|---:|
| 0 | 5.0 | 5× | −18 | 100× | 100 |
| 1 | 4.6 | 6× | −25 | 150× | 89 |
| 2 | 4.2 | 7× | −35 | 200× | 79 |
| 3 | 3.8 | 8× | −45 | 300× | 69 |
| 4 | 3.4 | 9× | −60 | 500× | 60 |
| 5 | 3.0 | 10× | −75 | 750× | 52 |
| 6 | 2.6 | 12× | −90 | 1,000× | 44 |
| 7 | 2.2 | 14× | −105 | 1,500× | 37 |
| 8 | 1.8 | 16× | −120 | 2,500× | 32 |
| 9 | 1.4 | 18× | −135 | 5,000× | 27 |
| 10 | 1.0 | 20× | −150 | Stasis | 25 |

Use the same freezer temperature progression for the Freezer Warehouse, Packer, Unpacker and powered filled pods. Detailed portable thermal/energy accounting remains in Block H. These are agreed initial balance parameters, to be evaluated during gameplay balancing rather than assumed to be measured results.

### Preservation law

Use one continuous temperature-dependent relative ageing rate. At 28°C the rate is 1 (ordinary ageing); at each temperature in the progression table it is the reciprocal of the stated shelf-life multiplier; at −150°C the rate is 0. Sort these temperature/rate anchor pairs and linearly interpolate **the ageing rate**, not the multiplier, between adjacent anchors. Clamp to the endpoint rates outside the defined range. Shelf-life multiplier is the reciprocal of the rate where positive; zero rate means stasis.

```
effective_age_ticks = integral(relative_ageing(T(t)), elapsed_ticks)
```

- Rate is monotonic with temperature, continuous, bounded between 0 and 1, and independent of the research level once the actual temperature is known.
- Use the shared eligibility predicate in §3. Excluded items age normally.
- Refrigeration and early freezing slow ageing; only −150°C stops eligible ageing. Warming increases the rate continuously.

### Stationary inventory freshness accounting

Prioritise UPS performance over exact item residence-time accounting. Factorio's native spoilage and inventory behaviour remain authoritative; do not replace ordinary items or control their transfers.

For each scheduled facility visit, account for actual supplied electricity and elapsed temperature evolution first. Calculate one preservation credit for the facility over the entire elapsed interval:

```
prevented_age_ticks = integral(1 - relative_ageing(T(t)), elapsed_interval)
```

Integrate the shared piecewise-linear ageing rate along the temperature trajectory represented by the electrical accounting model, including time spent at a temperature limit. Do not assume that the final temperature applied throughout the interval.

For this model, derive one interval-average thermal power fraction as `received_joules / (researched_full_cooling_watts * elapsed_seconds)`; clamp the fraction to 0–1. Treat that average fraction as constant over the interval and reconstruct the resulting linear temperature trajectory, stopping at the researched target when cooling or 28°C when warming. Integrate the remaining time at the reached temperature. This is an intentional approximation: do not record per-tick power delivery or temperature history. Because the temperature trajectory and ageing curve are piecewise linear, integrate exactly across crossed ageing-curve segments using precomputed segment slopes and cumulative areas built once at module initialisation.

- Apply that common credit once to every currently occupied eligible stack in the facility's relevant native inventories. Excluded items continue ageing normally.
- Deliberately accept visit-resolution approximation: recently inserted stacks may receive credit for time before entry; stacks removed between visits may miss credit. Minor errors caused by this approximation are acceptable; exact residence-time accounting is not a requirement. Do not add transfer detection to resolve it.
- Do not maintain historical inventory snapshots, per-slot or item identity records, or transfer-detection machinery.
- Apply fractional credit directly to the stack's native spoil percentage using its quality-specific spoil duration:

  ```
  new_spoil_percent = max(0, current_spoil_percent - preservation_credit / spoil_ticks)
  ```

  Write the fractional credit through [`spoil_percent`](https://lua-api.factorio.com/latest/classes/LuaItemStack.html). Zero is the full-freshness ceiling. Do not round the shared credit, write `spoil_tick` to apply preservation, or persist fractional remainders. Read the resulting native `spoil_tick` for scheduling. Factorio 2.1.25 accepted a fractional write in D5 but the observed credit differed from the requested credit by part of a tick. S6 must establish cumulative ageing at freezer temperatures before relying on sub-tick precision.
- Skip empty, non-perishable and already-spoiled stacks. Never reverse a completed spoil transformation, set freshness below zero, or apply the same facility interval twice.
- Apply the calculated preservation credit over the full elapsed interval, even when a visit is late. We deliberately accept the resulting additional over-preservation for items inserted during the interval; this is preferable to per-item residence tracking or an arbitrary credit cap. The zero-spoil-percent ceiling prevents an item from becoming fresher than new.
- Keep electricity and freshness accounting based on the same actual elapsed interval. D4 must manage late visits and electrical buffer saturation, but must not truncate freshness credit merely because the visit was delayed.

This policy governs ordinary perishable stacks in stationary refrigerated and frozen inventories, including the Packer/Unpacker input and output inventories when integrated. It does not change sealed-pod manifest accounting, exact pack/unpack metadata preservation, or the separate handling-equipment design.

### Facility scheduling and workload (D4)

The D4 scheduler charges each whole visit for the placed building's inventory capacity (S1). A cooling deadline (S2) lets the building switch to maintenance as soon as the scheduler confirms it reached its target.

- **Simulation-time determinism:** All due times, elapsed intervals, work ordering and scheduling decisions use `game.tick`. Never use wall-clock time, measured UPS, `game.speed`, CPU timing or supposed remaining Factorio engine tick-time as runtime inputs.
- **Fixed slot budget:** Set the per-tick allowance to exactly four times the largest complete facility scan:

  ```
  scan_cost(f, q) = sum_i S[f, i, q]
  S_max = max_(f, q) scan_cost(f, q)
  slots_per_tick = 4 * S_max
  ```

  Under **S1**, sum the capacities of all relevant inventories `i` for each loaded facility type `f` at each supported building quality `q`. Count empty and barred slots. Charge each visit the cached cost for the placed building's quality, regardless of cargo quality or occupancy. Keep the global maximum for both the tick budget and the early-visit lead.
- **Discover and cache capacities:** Calculate `S_max` from the final loaded entity prototypes during startup, using the largest supported quality-specific capacity where quality changes inventory size. Cache the resulting per-facility capacities and slot budget; do not hard-code building sizes or repeatedly query prototypes during scheduler operation. Refresh the cache when Factorio rebuilds the mod configuration. A crafting machine without a complete positive prototype inventory size is not schedulable yet; Block E/G must establish a complete recipe-aware bound before enabling its visits. This runtime calculation is the source of truth: no separate diagnostic mod, CI capacity audit or manually maintained capacity table is required.
- **Whole-facility visits:** Scan all relevant inventories of a facility in one visit. Any one complete scan fits a fresh budget. S1 caches eligible spoil durations by item and cargo quality at startup and configuration changes. With no eligible timers, skip inventory access but still charge the scan cost to bound thermal work and account for actual electricity.
- **Due-work priority:** Order due facilities by due tick, then unit number. To use residual capacity without allowing one oversized scan to waste it, inspect at most the next five due candidates in that order and process the first whose complete scan fits the remaining budget. Leave skipped candidates' due ticks unchanged. After a visit, restart selection from the heap. If none of the five candidates fits, stop due processing for that tick. Do not perform early visits while any due facilities remain pending.
- **Bounded early visits:** Only after all due work has been serviced, use remaining capacity for early visits. Derive the lead window from the remaining budget: `lead_window_ticks = ceil(remaining_slots / S_max)`, giving a maximum of four ticks and no extra cadence constant. Inspect at most the next five future candidates in heap order within that lead window; process the first complete scan that fits, leave skipped candidates unchanged, and repeat. If none of the five fits, stop early visits for that tick. Visit each facility at most once per simulation tick.
- **Actual-visit accounting:** An early visit accounts only for ticks elapsed since that facility's previous accounting visit, never future time. Set its next scheduling phase from the actual visit tick. Due visits use the same rule. Do not replay missed nominal visits.
- **Next due time:** During the same inventory pass that applies preservation, find the earliest future native `spoil_tick` among eligible stacks after applying the current credit. Do not perform a second inventory scan solely to discover deadlines. Set:
  ```
  deadline_due_tick = earliest_future_spoil_tick - 1
  discovery_due_tick = last_visit_tick + minimum_positive_spoil_ticks - 1
  ordinary_due_tick = min(deadline_due_tick, discovery_due_tick)
  ```

  Use the earliest available deadline. Derive `minimum_positive_spoil_ticks` from all eligible loaded items and supported qualities. The discovery deadline covers a fully fresh insertion just after a visit if the scheduler meets its deadlines. Partly spoiled arrivals can expire sooner. With no eligible prototypes, set `ordinary_due_tick` to the last visit tick plus the full-power duration from 28°C to target.
- **Cooling to maintenance (S2)** — Normally set `next_due_tick = ordinary_due_tick`. While above target, also consider the earliest tick at which full power could reach the target. At 0.5°C per second, cooling one degree takes 120 ticks.

  ```
  cooling_due_tick = last_visit_tick + max(1, ceil((temperature - target) * 120))
  next_due_tick = min(ordinary_due_tick, cooling_due_tick)
  ```

  If the cooling deadline is earlier than or equal to the ordinary deadline, wait until it is due. Skip that facility during early selection while counting it towards the five candidates. Use the same heap, budget, inventory pass and electrical window. Switch to maintenance only when the energy actually collected brings the facility to target. Allow 10⁻⁹°C for floating-point rounding when predicting arrival, settling at target and holding temperature. Leave measured joules unchanged.

  Allow at most one extra cooling check before the pending ordinary deadline. If power falls short at that check, keep requesting cooling power. Retain the pending ordinary deadline or any earlier deadline found during the visit. This prevents repeated one-tick cooling retries on a weak grid. If service was delayed past both deadlines, settle the elapsed interval once and schedule from the actual visit.
- **Near-expiry behaviour:** A facility may legitimately become due on successive ticks while its earliest stack approaches its effective spoil time. This is not an arbitrary cadence or a reason to add a fixed interval clamp: with fractional `spoil_percent` accounting, the stack continues ageing and eventually spoils. The per-tick slot budget bounds work. If too many facilities become due, some work will be delayed and already-spoiled items cannot be restored. Never run a second visit to the same facility in one tick.
- **Backlog:** If due work exceeds the per-tick allowance, leave the remaining facilities due and process them on following ticks. Do not replay every missed nominal visit or perform unbounded catch-up. When a delayed facility is visited, account for its full actual elapsed interval once. A scan that is no larger than `S_max` fits within a fresh tick budget; sustained overload can still delay deadlines.
- **Electrical collection:** Do not configure the next EEI collection window before the scheduler has selected `next_due_tick`. Separate accounting of the completed interval from configuration of the next interval. After the next due tick is known, set the input-flow limit from the current requested watts and size the buffer for the planned interval plus one tick of bounded scheduling slack. If actual service is later than that window, report the overdue/saturation risk and credit only energy actually received. Do not invent energy or add an unbounded reserve to hide sustained backlog. An early visit resets the next collection window from its actual visit tick.
- **Scope:** Visit registered facilities only. Do not scan the world or unrestricted inventories every tick. Keep scheduler selection, thermal/electrical accounting and native stack preservation as separate responsibilities connected at one facility visit.

### D4.2 accepted scheduler structure

Use one indexed binary min-heap containing one entry per registered facility. Order entries by `(next_due_tick, unit_number)`. The facility registry remains keyed by unit number; each facility entry stores its heap position, next due tick, last accounting tick and cached whole-facility scan cost. Update or remove an entry directly through its heap position. Do not create duplicate stale heap entries, split facilities into chunks, or maintain a second scheduling queue.

This is the simplest fit for arbitrary spoil deadlines and variable whole-facility scan costs:

- A **round-robin queue** is simple but cannot directly prioritise the earliest spoil deadline.
- A **timing wheel/circular bucket system** is useful for coarse fixed intervals, but this design has dynamically changing absolute deadlines and would need bucket resolution and overflow handling without removing the need for candidate-fit checks.
- A **binary min-heap** gives deterministic earliest-due selection and efficient insertion, rescheduling and removal in `O(log n)`, with a small, familiar implementation.
- A **hybrid** adds another structure without a requirement that justifies it.

The historical scheduler is reference material only. Reuse the heap concept if useful; do not carry over its chunked inventory entries, per-slot history, probes, adaptive global period, or `game.speed` adjustment.

The five-candidate selection rule is deliberately bounded. Temporarily inspect candidates in heap order, choose the first complete scan that fits, and restore all skipped entries unchanged. If none of the five fits, stop searching that queue for the tick. Due work always takes priority over early work. The early-visit lead window is derived from remaining slot budget, not a separate fixed cadence.

PR #186 established this structure. The first scan is due one tick after registration and can be delayed by backlog. Save/load preserves the heap. Do not mutate `storage` in `on_load`. Configuration changes rebuild the heap using the earlier of the saved and recalculated deadlines. Keep collected energy, the last accounting tick and the current electrical window intact until the next visit.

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

Packer and Unpacker charging demand is additional to cooling demand. Thermal Efficiency scales both active cooling and maintenance demand by the fraction in the progression table; it does not change the cooling or warming rates. The vanilla chest rows are implemented in the shared thermal model and facility registration path: the refrigerated chest uses the refrigerator progression at 100 kW baseline, and the freezer chest uses the freezer progression at 500 kW baseline. Their gameplay balance remains unmeasured and should be reviewed after in-game operation.

- Full-power cooling rate: 0.5°C per nominal game second (30°C/min).
- Unpowered warming rate: 1/6°C per nominal game second (10°C/min).
- Clamp cooling to the current research target and warming to 28°C.
- Maintenance demand is one quarter of active cooling demand. At the target, request maintenance power rather than full cooling power.
- Use actual thermal power received relative to the researched full cooling demand. At 100% the equipment cools at full speed, at 75% at two-thirds speed, at 50% at one-third speed, at 25% it holds temperature, and at 0% it warms at full speed. Interpolate proportionally between these points. At the target, adequate maintenance power holds temperature; a shortfall causes warming. Restoring power resumes cooling from the current temperature.
- Do not double-account energy between electrical buffers, thermal state and preservation.
- Prefer native electrical behaviour. Stationary refrigerated/freezer container entities, including both vanilla Steel Chest counterparts, use one hidden ElectricEnergyInterface (EEI) per parent building, since containers have no native electrical energy source. The interface is a native electrical consumer with a small buffer, no energy production or independent player interaction, and a lifecycle tied to its parent. Account for actual supplied energy exactly once, including changes in the buffer; do not rely on entity status as a measure of delivered power. Assess the native electrical interfaces of the Packer and Unpacker separately in Block E before deciding whether they need an additional interface.
- No heat entities, heat pipes, environmental sensors or duplicate electrical simulations.

At full power, cooling from 28°C takes 46 seconds to 5°C, 54 seconds to 1°C, 92 seconds to −18°C, and 356 seconds to −150°C. Unpowered warming back to 28°C takes three times those durations. These are calculated balance targets, not test results.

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
| Thermal Efficiency | Lower target temperatures, improve preservation and reduce power draw | 10 finite levels; refrigeration 5°C to 1°C, freezing −18°C to −150°C, final draw 25% of baseline; see §4 |
| Energy Storage | Increase pod reserve | 5 finite levels; +20% base reserve per level, reaching 2× |

### Py science-pack gates

The following are the agreed, complete science-pack requirements for the Py research branch. Pack abbreviations:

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

These are the full pack sets for each Py stage; do not implicitly add packs from earlier stages or substitute later packs. None of these Py research gates requires Space Science or Space Age-only research. A separate vanilla-only research progression is defined in §5.1; it uses only base-game science packs and does not alter the Py gates.

In the Py branch, the first pod is unlocked by Cryogenic Engineering at early Py1. Thermal Efficiency is split into five linked two-level research stages, and Energy Storage into five linked single-level stages. Each technology stage must have a fixed science-pack list: Factorio does not allow the required pack list to change between levels of one technology. Link the stages in order rather than trying to vary the packs inside a single multi-level technology.

### 5.1 Vanilla science-pack progression (accepted design)

This research branch is for vanilla Factorio without Pyanodons modules, including vanilla Space Age. It reuses the same Thermal Efficiency effects and Energy Storage effects defined above; only the science-pack costs and prerequisites differ from the Py branch. These are the accepted initial research costs; gameplay balance has not yet been measured.

**Capability unlocks**

| Research | Prerequisites | Unit count | Unit time | Science packs | Unlocks |
|---|---|---:|---:|---|---|
| Thermal Engineering (`cc-thermal-engineering`) | Steel Processing (`steel-processing`), Electronics (`electronics`) | 50 | 15 s | Automation | Cooling Unit, Refrigerated Steel Chest and available vanilla cold-chain inserters |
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

Use the Thermal Efficiency temperature and power-demand progression in §4. The nominal reserve durations below assume operation at the researched power draw; detailed portable thermal behaviour and baseline watts remain to be established in Block H.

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

Generate one packing/unpacking recipe pair for each eligible perishable item prototype and each supported pod quality. Each pod contains exactly one cargo item type and one cargo quality. The pod quality is fixed by the recipe variant; the machine's recipe-quality selection independently selects the cargo quality. Where Quality is enabled, each recipe prototype permits recipe-quality selection, so five recipe variants per cargo type cover the five pod-quality levels while the selected recipe quality determines cargo quality. Without Quality, generate only the normal-quality variant and accept normal-quality cargo. No mixed-cargo or mixed-quality pods and no partial-load recipes are permitted. When compatible stacks of the same item and quality merge, Factorio's native inventory behaviour averages their freshness. The pod stores that resulting single `spoil_percent` value; it does not preserve separate freshness batches. A packer waits for the exact recipe ingredients and never dispatches an underfilled pod.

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

Pod capacity is measured in stack slots; the full-load recipe determines the exact cargo quantity, and that quantity determines the filled pod's weight. For each cargo type and pod quality:

- Full-load quantity: `N = C(q) * cargo.stack_size`.
- Filled-pod weight: `W_filled = W_empty_pod + (N * W_cargo)`.
- Set `W_filled` once on that cargo-and-pod-quality-specific `item-with-tags` prototype's native `weight` property.

There is no separate weight progression or independently balanced per-quality weight. Higher-quality pods weigh more only because their full-load recipes contain more cargo. The empty pod contributes its own fixed prototype weight; the exact recipe quantity and cargo prototype weight supply the rest. Weight is not stored in tags and is never calculated per instance or at runtime. Do not leave filled-pod weight to Factorio's automatic recipe-weight heuristic: that heuristic applies its own ingredient coefficient and rocket-lift balancing, so it does not guarantee the exact empty-shell-plus-full-cargo weight. Do not reproduce Factorio's aggregate inventory or rocket-weight calculations; assign the explicit prototype weight and let Factorio enforce it natively.

With Quality enabled, the supported pod qualities are `normal`, `uncommon`, `rare`, `epic` and `legendary`; Factorio's internal `quality-unknown` prototype is not a player-facing tier. Without Quality, only `normal` is available, retaining its rank-1 capacity under the same formula.

### Sealed cargo-specific filled pod items

Use one sealed `item-with-tags` filled prototype for each eligible cargo prototype **and each supported pod-quality level**. It is not an `item-with-inventory`. Set each filled prototype's fixed `weight` from the empty-pod-plus-exact-full-load rule above; never store or derive that weight per item instance.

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
- During transit, powered loaded pods use the shared freezer temperature progression and temperature-dependent ageing law (§4). Early pods slow ageing; only the −150°C target enables stasis. At depletion, cargo resumes native ageing; the pod is not destroyed. Detailed portable cooling, warming and energy accounting are to be settled in Block H; the stationary cooling rates and power table do not automatically apply to pods.
- Do not consume cargo or release a filled pod without a safe output path and required charge.
- Empty pods retain energy and do not consume it.
- On unpack, account for elapsed time under the Unpacker's cold state before reconstructing cargo. Pod reserve remains unchanged while the pod is inside the Unpacker.
- Reproduce native spoil results and quality effects if cargo expires in transit.
- The returned empty pod retains its serial and residual energy. Either machine tops up only missing reserve when the pod is held inside it.
- Recipe conversion, save/load and repacking must never create or lose energy.

### Quality and capacity

Cargo quality must survive packing, transit and unpacking. Each pod contains exactly one cargo quality; the recipe-quality selector determines that cargo quality independently of pod quality. Pod quality is a separate progression: its five levels receive proportional slot budgets using the rank formula in Capacity and rocket transport. Higher pod quality therefore allows a larger full cargo load, up to the dynamic half-Steel-Chest ceiling. The actual item count for a cargo type is its quality-specific slot budget multiplied by that cargo prototype's native stack size. This is not an MK equipment ladder. Preserve the empty pod's quality through packing and unpacking.

## 7. Equipment and recipes

This section defines the equipment recipes only. Full-load cargo-specific pod packing and unpacking recipes are deliberately excluded and remain in the separate pod-capacity design block. Sections 7.1–7.6 describe the Py recipe branch unless stated otherwise. The vanilla alternatives in §7.7 use the same shared equipment identities where applicable; §7.8 records the Py research and ingredient progression. Load exactly one supported recipe branch, never both variants for the same output.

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

Unlock: Cryogenic Engineering. It uses the freezer temperature progression in §4 and the proposed 500 kW active / 125 kW maintenance demand in §4. Both chest variants inherit the final loaded Steel Chest inventory size; do not hardcode a slot count or create a different capacity progression.

#### 7.7.3 Vanilla cold-chain inserters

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

Both machines unlock through Cryogenic Engineering. They remain electrically powered machines; burner inserters are consumed as mechanical components only. Their runtime freezing and pod charging behaviour is identical to the Py branch.

#### 7.7.5 Vanilla research and unlock summary

The vanilla Thermal Engineering and Cryogenic Engineering prerequisites, science-pack sets, unit counts and times are defined in §5.1. Thermal Efficiency and Energy Storage retain the same ten-level and five-level effects and caps as the Py branch, using the vanilla science progression in §5.1. No Py science pack, Space Science or Space Age-specific science pack is required.

The recipe quantities and research costs above are accepted initial design values. The vanilla chest electrical demands are accepted initial values for V3 integration; all remain subject to gameplay balance review after implementation.

### 7.8 Research and ingredient progression

The Py science-pack gates remain exactly as agreed in §5.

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

### 7.9 Explicit scope

- One Cooling Unit item and one active recipe variant per supported configuration; no tiers or upgrades.
- Equipment recipes in this section only. Do not generate cargo-specific full-load pod packing/unpacking recipes here.
- No refrigerated cargo wagons, Transport Drones integration, platform-specific freezer facilities, heat systems or migration work.
- Optional AAI Loader compatibility remains a separate later decision.

## 8. Compatibility

- Required configurations and optional features are defined in §1, including vanilla Factorio, vanilla Space Age, Full Py, PyHardMode and supported Py/Space Age combinations.
- Support both normal-quality-only and Quality-enabled configurations.
- Optional AAI Loaders.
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

Version 2.0.0 is ready only when:
- The same mod identity loads as version 2.0.0 on the supported engine.
- Local refrigeration is useful but cannot reach complete preservation.
- Stationary freezing cools/warms gradually using electricity only, starts at a 100× fully cooled shelf-life multiplier at research level 0, and achieves stasis only at −150°C after maximum Thermal Efficiency research.
- Research has measurable effects and finite honest caps.
- Every eligible perishable has a full-load, one-item-type pod recipe and matching unpacking path.
- Filled variants preserve cargo quantity, quality and spoilage state.
- Empty/filled conversion preserves logical pod identity and remaining energy.
- Each filled-pod prototype's weight must equal its empty shell plus its exact full-load cargo; where rocket cargo is available, it must enforce that explicit prototype weight.
- Pods charge, preserve, deplete, unpack, return and recharge through native logistics, including Space Age rocket/platform journeys where available.
- No refrigerated wagons, drone integration, heat mechanics, MK progression or platform freezer system remain.
- The required configurations in §1, including vanilla and configurations without Quality, pass representative checks; optional AAI Loader integration is verified if implemented.
- Performance and save/load behaviour are measured.
- New gameplay is complete before migration begins; migration decisions are completed before publishing the update.

## 11. Factorio API references

Validate against Factorio 2.1.25 or later; 2.1.28 documentation is a current reference:

- https://lua-api.factorio.com/latest/prototypes/ItemWithTagsPrototype.html
- https://lua-api.factorio.com/latest/classes/LuaItemStack.html
- https://lua-api.factorio.com/latest/events.html (RecipeCraftedEvent)
- https://lua-api.factorio.com/latest/prototypes/RecipePrototype.html (raise_on_crafted)
- https://lua-api.factorio.com/latest/auxiliary/item-weight.html (automatic recipe-weight behaviour; filled pods use an explicit shell-plus-cargo weight instead)

Documentation establishes API mechanisms, not proof that the complete packer/unpacker works. The pod lifecycle, freshness capture and native rocket cargo-weight enforcement require actual headless experiments.
