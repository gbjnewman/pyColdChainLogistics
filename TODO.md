# Py Cold Chain Logistics 2.0.0 — implementation worklist

**Authority:** [SPEC.md](SPEC.md)  
**Identity:** Existing `pyColdChainLogistics` Mod Portal listing and internal ID.  
**Version target:** 2.0.0 (current released line: 1.4.1).  
**Status** — [D6](https://github.com/gbjnewman/pyColdChainLogistics/pull/193) is merged. The Shed and Storehouse share the refrigeration system. The pod capacity rule is agreed, with implementation and cargo recipe generation pending in Block G.

**Next steps** — Review the [scheduler findings](#s-scheduler-review) on circulating cargo, recovery under load and native spoilage precision before D7. Vanilla chest integration remains in V4.

Work in cohesive blocks. The new specification is authoritative. Do not use the old implementation as a template. The old perishable eligibility policy is the approved data reuse. Do not implement old-save migration until the new 2.0.0 system is complete and verified.

## A. Project identity and minimal skeleton

- [x] Preserve internal mod name, Mod Portal listing, display identity and author credits.
- [x] Set redesigned release target to 2.0.0. Do not create a second mod ID, listing or repository.
- [x] Establish Factorio 2.1.25 as the initial minimum; feasibility lab verified core API contracts.
- [x] Define required support: vanilla Factorio with spoilage, vanilla Space Age, Full Py, PyHardMode and Pyanodons-supported Space Age configurations; AAI Loaders are optional. Quality is optional, with normal-quality-only operation when absent. Vanilla support is required for later migration.
- [x] Retain the existing `info.json` requirements: `base >= 2.1.25`, `spoiling_required`, and optional dependencies for Quality, Space Age, other expansion mods, Py gameplay modules, PyHardMode, Py post-processing and AAI Loaders. No additional mandatory feature flags or mod dependencies are needed.
- [x] Establish basic loading compatibility for vanilla with spoilage and without Quality, vanilla Space Age, Full Py and PyHardMode (both with and without Quality). All six configurations passed on Factorio 2.1.25 in PR #162 ([CI run #50849524010](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50849524010)). Pyanodons-supported Space Age bridge compatibility and full gameplay compatibility are deferred to Block K.
- [x] Create minimal Factorio skeleton, packaging validation, local dev installation instructions and focused headless CI configuration from the repository template.
- [x] Observe passing packaging and pinned headless fresh-map smoke checks (PR #147); this is not a Py compatibility or pod feasibility test.
- [x] Maintain repository-wide working instructions in AGENTS.md, with product design and migration scope governed by SPEC.md.

**Acceptance:** Same mod identity loads as a minimal 2.0.0 development package. No obsolete gameplay or migration scaffolding copied.

## B. Recipe-pod and API feasibility — complete

The standalone feasibility lab established the core API contracts on Factorio 2.1.25. Historical evidence: [CI run #50624748650](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50624748650), `[POD-FEASIBILITY]` results. The disposable lab was subsequently removed in PR #161.

- [x] Establish unstackable empty and cargo-specific filled `item-with-tags` prototypes.
- [x] Establish tagged inventory transfer, belt/inserter/chest transfer, platform hub insertion and save/load persistence. Direct inventory transfer preserved item quality; export/import retained tags but the imported stack had normal quality, so do not rely on export/import to preserve quality.
- [x] Establish script-controlled full-load pack/unpack preserving cargo count, cargo quality, freshness, pod quality, serial and energy, with native same-quality freshness averaging.
- [x] Establish quality and `spoil_percent` reconstruction with equivalent native spoil results.
- [x] Establish independent pod and cargo qualities.
- [x] Establish crafting-event timing and output-tag mutation: `RecipeCraftedEvent` fires after consumption and does not expose consumed ingredients. Select script-controlled conversion over relying on a pre-craft snapshot race.
- [x] Establish that fixed native prototype weights contribute to inventory weight and that rocket cargo `max_weight` rejects overweight items. Platform hub inventory has no exposed cargo max-weight limit.

**Acceptance:** Core API feasibility is established for the selected recipe-pod representation. Production recipe quantities, generation, sealed-pod enforcement and conversion belong to Block G. End-to-end logistics, production rocket weight enforcement and prototype/recipe generation impact belong to Block K. This is not a claim that production pods or actual train and rocket journeys have been verified.

## C. Perishable eligibility and Py audit

- [x] Implement the shared eligibility predicate: positive spoil timer by default, excluding the `py-nuclear` subgroup.
- [x] Apply the conditional Py Alternative Energy exclusions: `redhot-coke`, `time-crystal`, `charged-auog` and `charged-dingrit`.
- [x] Add a data-stage audit that enumerates eligible and excluded prototypes after optional Py modules load, including spoil result.
- [x] Add a runtime audit of quality-specific spoil timers.
- [x] Restrict pod progression to the five player-facing qualities; exclude Factorio's internal `quality-unknown` prototype.
- [x] Review the Full Py/PyHardMode spoilage eligibility audits from PR #162 ([CI run #50849524010](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50849524010)). All four configurations (with and without Quality) report the same 72 eligible items and 25 exclusions (21 nuclear subgroup, four intentional Py Alternative Energy transformations). Data-stage and runtime item names, stack sizes, subgroups and normal-quality spoil timers agree; runtime reports one or five supported qualities as appropriate. No exclusion changes are warranted by the audit.
- [x] Keep concise audit totals for CI. Move detailed per-item logging to diagnostics outside the shipped package and retain access to item names, exclusions and quality-specific timers for compatibility reviews.

**Design constraint:** Change exclusions only for a documented prototype-level reason. Reuse the shared eligibility predicate in the gameplay implementation (Blocks D, E and G).

**Acceptance:** Shared eligibility policy and audits are established and reviewed. Enforcement during preservation and recipe generation remains part of the respective implementation blocks.

## V. Vanilla equipment and progression

This block establishes a complete vanilla-only equipment path without changing the Py recipe progression. The accepted vanilla design is recorded in SPEC.md §§4, 5.1 and 7.7.

- [x] V1 — Prepare and document the accepted vanilla equipment, recipe, research and initial electrical-demand design in SPEC.md.
- [x] V2 — Implement the mutually exclusive vanilla data-stage branch: Cooling Unit, Refrigerated Steel Chest, Freezer Steel Chest, base-game powered inserter counterparts, optional Space Age Stack Inserter counterpart, vanilla recipe variants for Empty Pod, Packer and Unpacker, and the hidden native refrigeration electrical interface. Add the agreed Thermal Engineering and Cryogenic Engineering capability unlocks. Preserve shared output identities; keep the Py branch unchanged; do not require Py prototypes in vanilla or register duplicate recipe variants.
- [x] V3 — Add the vanilla Refrigerated Steel Chest and Freezer Steel Chest to the shared thermal model and EEI-backed facility registration lifecycle. The refrigerated chest uses the existing refrigerator progression at 100 kW baseline; the freezer chest uses the existing freezer progression at 500 kW baseline. Reuse the existing accounting and hidden EEI; retain V2's clone of the final loaded Steel Chest prototype and its inherited inventory size/behaviour. No separate thermal implementation, inventory scan, scheduler or build/removal event wiring is added here; those remain separate work.
- [ ] V4 — Reuse the verified Shed lifecycle for build, removal and configuration-change reconciliation of both vanilla Steel Chest variants. Share the thermal registry and scheduler without chest-specific polling.
- [ ] V5 — Verify the vanilla-only and vanilla Space Age data-stage configurations after implementation, including optional Quality behaviour. Obtain separate approval before running validation.

**Acceptance:** A player using vanilla Factorio with the required spoilage feature can use local refrigeration, stationary deep freezing, cold-chain inserters and the complete reusable pod/packer/unpacker logistics path without installing Pyanodons. Vanilla and Py recipe branches share the same underlying thermal, electrical, freshness and pod mechanics.

## D. Local refrigeration

Work through these steps in order, reviewing each before proceeding. SPEC.md governs the design; retain existing code only where it is appropriate to the agreed mechanic.

- [x] D1 — Establish the refrigeration mechanic in SPEC.md §4: temperature-based continuous ageing curve, research progression, stationary cooling/warming rates, electrical demand and partial-power behaviour. Initial balance parameters agreed; gameplay measurement remains D8.
- [x] D2 — Implement the temperature and electrical foundation in the following work packages, in order:
  - [x] D2.1 — Shared thermal model (`shared/thermal.lua`): represent the agreed equipment demands and research progression from SPEC.md §4; implement the elapsed-time temperature calculation from actual supplied thermal power, including partial power, maintenance and temperature limits. Keep this independent of Factorio entity access, inventory handling and scheduling. Accept research level as an input; do not create research prototypes here.
  - [x] D2.2 — Native electrical interface (`prototypes/equipment.lua`): define `cc-refrigeration-power`, an invisible, non-interactive native consumer with no production, drain or automatic consumption. Default buffer 1 J and zero input/output limits; D2.3 configures the bounded accounting buffer and input flow at runtime, consumes actual received joules once and clears any initial charge before use. The [2.1 version history](https://wiki.factorio.com/Version_history/2.1.0) establishes that writable `LuaEntity::input_flow_limit` and `output_flow_limit` predate 2.1.25. The current API documents writable `electric_buffer_size` and energy in joules, input flow in joules per tick. No in-game validation performed; exact 2.1.25 archived API pages were unavailable. Confirm real delivery behaviour when validation is authorised.
  - [x] D2.3 — Electrical accounting (`runtime/thermal.lua`): implement the native EEI adapter that requests researched cooling/maintenance power, accounts for the actual energy supplied over the elapsed interval, and passes that energy to the shared thermal model. The caller supplies the collection window selected by the scheduling policy; no default interval is prescribed. Start with zero stored energy, limit native input in joules per tick, and consume the accumulated buffer exactly once at each update. Use the previous interval's research parameters for the elapsed time and the new level for the next interval. Report an overdue window to the caller: a full buffer cannot collect more energy, so actual collected energy alone is credited. D4 must choose a bounded scheduling/collection-window contract; no inventory access, scheduler or in-game validation here.
  - [x] D2.4 — Facility state and lifecycle (`runtime/thermal.lua`, `control.lua`): initialise a persistent unit-number-indexed registry without resetting existing state; register each refrigerated container with one hidden EEI, initial temperature and electrical accounting; provide idempotent registration/removal, lookup and scheduler-facing update functions. Failed initialisation cleans up the new EEI; an invalid parent encountered during an update is removed, while an unexpectedly missing EEI on a live parent is reported as an error rather than silently resetting its temperature. Registration currently accepts only Shed/Storehouse; callers supply research level and collection window. Actual Shed/Storehouse registration/removal event wiring and reconciliation of entity movement/force changes remain D5/D6. No live lifecycle or save/load verification performed.

  **D2 boundary:** No freshness changes (D3), polling or scheduler (D4), live equipment integration (D5/D6), research prototypes, freezer/pod charging integration, GUI or migration work. D2 completion means the foundation is implemented, not that complete refrigeration or partial-power behaviour has been verified in-game. Propose any validation separately and obtain approval before running it.
- [x] D3 — Implement the shared preservation calculation and simple per-visit native inventory freshness accounting from SPEC.md §4. Prioritise UPS over exact item residence times.
  - [x] D3.1 — Temperature-to-ageing-rate curve (`shared/thermal.lua`): implement the continuous piecewise-linear relative ageing rate from the agreed warm, refrigeration, freezing and stasis anchors. Keep the calculation independent of Factorio entity and inventory APIs.
  - [x] D3.2 — Elapsed-time preservation credit (`shared/thermal.lua`, `runtime/thermal.lua`): reconstruct the temperature trajectory from interval-average actual supplied power; integrate relative ageing exactly across piecewise-linear curve segments using module-initialised slopes and cumulative areas; account for time at the researched target or 28°C limit; return fractional prevented-ageing ticks as the third result of runtime accounting. The existing facility accounting timestamp prevents repeat credit. No scheduler or inventory access.
  - [x] D3.3 — Revise native stack preservation (`runtime/preservation.lua`): scan the supplied native inventory once; use the Block C eligibility predicate and each stack's quality-specific spoil duration; apply fractional credit through writable native `spoil_percent` (`max(0, current_spoil_percent - preservation_credit / spoil_ticks)`) rather than rounding credit or writing `spoil_tick`. Confirmed `spoil_percent` is a writable `double` in the Factorio 2.1.25 runtime API. Skip empty, non-perishable and already-spoiled stacks. No per-slot history, item identities, transfer tracking, fractional remainder or duplicate inventory. No in-game validation or tests run.

  **D3 boundary:** No scheduler selection or event wiring, live building integration, portable pod manifest accounting or handling-equipment changes. D4 determines facility deadlines and workload policy and connects the accounting functions. Fractional native spoil percentage is used to avoid whole-tick rounding during short deadline-driven visits; no per-slot state or persisted fractional remainder is added. D3 completion means the components are implemented, not that gameplay accuracy or UPS has been verified. Obtain separate approval for tests or benchmarks.
- [x] D4 — Design and implement one bounded scheduler for temperature, electrical and freshness accounting. Building-specific event wiring remains D5/D6/V4/E.
  - [x] D4.1 — Establish the initial quantitative workload contract in SPEC.md §4. Use a fixed per-tick slot budget of `4 × S_max`, where `S_max` is the largest complete facility scan (the sum of all relevant inventories on that facility). Derive capacities from final loaded prototypes at startup, account for the largest supported quality where relevant, and cache the result. Count empty slots. Use simulation ticks only, process due facilities before early visits, prefer whole-facility scans, and account for the full actual elapsed interval on each visit. This is the initial policy and may be adjusted after implementation if evidence warrants it. No separate capacity audit, hard-coded sizes, tests or scheduler data-structure decision.
  - [x] D4.2 — Document and review the proposed scheduler in SPEC.md §4. Accepted in PR #186. Use one indexed binary min-heap, one entry per facility, ordered by `(due_tick, unit_number)`; compare round-robin and timing-wheel alternatives and explain why a hybrid is unnecessary. Define the next due tick from the earliest eligible stack's native spoil deadline (one tick before) and a discovery deadline derived from the shortest positive eligible spoil duration across supported qualities. During one inventory pass, apply fractional `spoil_percent` credit and capture the earliest future spoil deadline. Define due-first selection and the user's bounded five-candidate fit search. Derive early-visit lead from remaining slot budget, cap it at four ticks, and prevent repeat visits to one facility in the same tick. Define the EEI accounting/configuration order and one tick of bounded buffer slack. The proposal was accepted in PR #186; do not benchmark.
  - [x] D4.3 — Implement the scheduler core in `runtime/scheduler.lua`. Use the existing `storage.thermal_facilities` registry keyed by unit number; add one indexed binary min-heap entry per scheduled facility. Derive each facility's complete scan cost from loaded entity prototypes across supported qualities, sum all relevant inventories (including Packer/Unpacker input and output for their later integration), and set the per-tick budget to exactly `4 × S_max`. Derive the shortest eligible positive spoil duration across loaded item prototypes and supported qualities. Implement deterministic `(due_tick, unit_number)` ordering, the five-candidate fit search, due-work priority, budget-derived early-visit lead capped at four ticks, and at most one visit per facility per tick. Reschedule from the earliest future spoil deadline and discovery deadline. No chunking, per-slot state, duplicate heap entries, fixed cadence, CPU-time feedback or unbounded catch-up. D4.4 owns the shared tick handler and visit callback; building lifecycle events remain D5/D6/V4/E. No tests or benchmarks run.
  - [x] D4.4 — Connect the scheduler to the existing stationary container registry, electrical accounting and fractional preservation. Split completed-interval accounting from next-window configuration. Return the earliest eligible native spoil deadline after any preservation write, including zero-credit visits. Register the shared on_tick handler; initialise prototype caches and rebuild heap membership on configuration changes, preserving thermal state and collected energy. Register/remove scheduler membership with the thermal owner. Use the existing five two-level Thermal Efficiency technology identities (levels 1, 3, 5, 7, 9); absent technologies mean level 0. Configure the next EEI window only after scheduling, with one tick of slack. Log entry into an overdue collection-window condition; account only received energy. No additional inventory pass, item history or world polling. D5/D6/V4 still own actual building placement/removal wiring; Block E owns freezer warehouse and machine integration. No gameplay tests or benchmarks run.

  **D4 limitations** — The first scan is due one tick after placement. Backlog can delay it. D4 charges the maximum supported quality for each container type and changes power demand at the next visit. With no eligible timers it schedules visits a full warm-to-target cooling duration apart. S1–S3 address these costs and timing. Recently inserted near-expiry items may spoil before discovery. Scripted resizing remains unsupported. Block E/G must establish a complete scan bound for crafting inventories that depend on recipes.
- [x] D5 — Integrate the Refrigerated Shed from SPEC.md §7 using native/Py storage semantics.
  - [x] Reuse the existing PyIndustry container clone and its native chest inventory, inherited capacity, filters and inventory bar; do not hardcode storage dimensions or add a second inventory.
  - [x] Dispatch the Shed's player, robot, script, revive, clone and Space Platform build events through the existing pod build handler without registering a competing handler for those events.
  - [x] Register the parent with Factorio's object-destruction notification and remove its EEI, scheduler entry and thermal registry record when destroyed.
  - [x] Reconcile the hidden EEI's position/surface and force with its parent; script-raised teleports reconcile immediately, while other changes are reconciled at the next scheduled visit.
  - [x] Reconcile already-placed sheds and existing thermal records on init/configuration change, without resetting saved thermal state or unaccounted energy.
  - [x] Reuse the existing whole-container scheduler visit and fractional native preservation pass.
- [x] D5.1 — Correct equipment cloning in both recipe branches. Py can supply mining drops in `minable.results`, which takes precedence over `minable.result`. Replace inherited drops with exactly one cold-chain item and retain mining time. Cover containers and inserters. Set `selectable_in_game = false` on the hidden electrical interface. Share identical cloning and interface definitions where this removes duplication.
- [x] D5.2 — Keep the next visit within the existing electrical collection window when rebuilding the scheduler. Use the earlier of the saved and recalculated deadlines until the next budgeted visit. Preserve the first scan due one tick after placement, the last accounting tick and collected joules. Resume normal scheduling after that visit.
- [x] D5.3 — Set the default for Py Alternative Energy's `py-enable-decay` startup setting when that mod is present. Leave saved choices to Factorio. The [setup notes](README.md#py-spoilage) explain how to enable decay. The packaged default runs without the former CI settings override.
- [x] D5.4 — Extend [Loading compatibility](.github/workflows/loading-compatibility.yml) to cover PRs changing shipped Lua, dependencies or package contents. Use GitHub-hosted runners to fetch Factorio 2.1.25 and the locked Full Py/PyHardMode dependencies. Keep diagnostic mods and saves outside the ZIP. Report fresh-map loading and gameplay results separately, with links to the runs and any skips.
- [x] D5.5 — Exercise the following cases in GitHub Actions before D6 and V4.
  - [x] Load Full Py and PyHardMode with and without Quality. Check the shipped startup behaviour without the fixture, then check enabled decay and an explicit opt-out. Confirm the expected equipment and unlocks exist. With decay enabled, check a known eligible timer and the intentional exclusions.
  - [x] Inspect mining products in both equipment branches. Place, mine and robot-deconstruct a Refrigerated Shed. Confirm the correct item returns, exactly one non-selectable interface exists per live shed and removal leaves no interface or scheduled visit.
  - [x] Compare eligible and excluded stacks with an ordinary shed under full power, partial power, outage and recovery. Measure delivered joules, temperature and fractional freshness during cooling, maintenance and save/load. Check the level 0 targets of 5°C, 200 kW cooling, 50 kW maintenance and 5× shelf life once cooled. Include near-expiry stacks and short visits.
  - [x] Check an in-engine configuration change before the first scan. Use the [Lua scheduler test](tests/test_scheduler.lua) to simulate shorter, longer and overdue intervals during collection and check preservation of the original deadline, stored joules and accounting state.
  - [x] Compare inserter-fed stacks that leave between visits, arrive just before a visit or stay for several visits. Record the spread in freshness at exit against an ordinary shed. Retain the §4 scheduling policy and visit-resolution approximation while assessing the results.
- [x] D6 — Integrate the Refrigerated Storehouse using the verified Shed mechanic and native/Py storage semantics. Use one list of active container roles for build events and configuration reconciliation.
  - [x] Reuse the scheduler, removal handling and preservation pass. At base efficiency the Storehouse draws 400 kW while cooling and 100 kW at 5°C.
  - [x] Extend the hosted Full Py and PyHardMode checks to compare both buildings with ordinary Py storage at the same quality. Cover capacity, the inventory bar, a filtered slot near the end of the inventory, power, freshness, expiry, reload, configuration changes, mining and robot deconstruction.
- [ ] D7 — After [Block S](#s-scheduler-review), complete recipe and research integration for both buildings, including Thermal Engineering with the Automation-only science gate and ingredient prerequisites in SPEC.md §7.
- [ ] D8 — Measure production buffers and shelf life; balance cooling rates, electrical consumption and refrigeration effectiveness through gameplay, not inherited multipliers.
  - [x] Reuse each eligible stack’s quality-specific spoil duration and each facility’s research level within a visit. The scheduler test checks lookup counts, fractional credit, deadlines and electrical demand. Use the S4 and S5 results when assessing production buffers.

**Scope constraint:** This D block's refrigerated storage recipes cover only basic PyIndustry shed/storehouse; no PyIndustry deposit or logistic-role variants unless separately approved. Vanilla chest counterparts are handled separately in Block V.

**Acceptance:** Useful local preservation, no complete freezing, correct power behaviour and no changes to ordinary equipment.

**D5 evidence** — [CI](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51252574344) and [hosted gameplay checks](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51252574183) on `cd10f75` passed. Full Py and PyHardMode each loaded with and without Quality. Both reported 72 eligible items with decay enabled and zero with an explicit opt-out. Vanilla and Space Age passed loading and prototype checks only.

The [electrical comparison](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51251386562) showed a connected, fixed-priority interface collecting zero joules despite a positive runtime limit. The dynamic interface configured as a secondary consumer delivered 200 kW for cooling, 100 kW on a half-powered network and 50 kW at 5°C. Outage and recovery checks passed.

**D5 limitations** — At 5°C the Shed credited 1,437 ticks over a 1,795-tick interval. A separate 1,149.6-tick request read back as 1,149 ticks. Native fractional writes do not guarantee sub-tick precision. Inserter-fed agar gained 0, 1,437 or 4,308 ticks relative to the ordinary shed in the three D5.5 cases. Timing can therefore restore nearly 24 seconds of freshness to a recent arrival. Evaluate this trade-off during D8. The reload checks cover a newly placed facility. Mid-collection configuration changes use simulated inputs. The D5 gameplay measurements cover the Shed only.

## S. Scheduler review

Work in separate PRs against [SPEC.md §4](SPEC.md#facility-scheduling-and-workload-d4). Keep one indexed heap, deterministic ordering by due tick and unit number, whole-facility visits, due work first, the five-candidate search and one visit per facility per tick.

**Baseline** — [D6 gameplay checks](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51264770564) covered small networks. Normal and legendary Storehouses held 150 and 375 slots in Full Py, 80 and 200 in PyHardMode. Both buildings saved 1,437 ticks of ageing over 1,795 ticks at 5°C. These runs did not measure a congested queue or circulating cargo.

### Implementation

- [x] **S1 — Reduce scheduler overhead.** Return before allocating visit lists when the first deadline is more than four ticks away. Initialise the registry once and allocate a skipped list only on a skip. Cache eligibility and spoil duration by item and cargo quality during the existing prototype pass. Refresh caches on configuration changes. Skip preservation when no eligible timers exist. Charge the building's actual quality-specific scan cost while retaining the global `4 × S_max` budget.
- [x] **S2 — Switch to maintenance on time.** Schedule the earliest full-power arrival at target in the existing heap. Keep the ordinary deadline if an extra check falls short. Preserve the first placement deadline, one tick of electrical slack and the existing window across configuration changes.

### GitHub Actions checks and experiments

Use GitHub-hosted runners to fetch Factorio 2.1.25 and the locked Full Py and PyHardMode profiles. Include Quality off and on for gameplay checks. Keep fixtures, saves and diagnostics outside the packaged mod. Link runs and record failures, skips and limits separately from measured results.

- [x] **S1 checks** — The [Lua scheduler tests](tests/test_scheduler.lua) check the D4 visit order and deadlines through idle ticks, mixed costs, cache rebuilds, budget use and zero inventory reads with no eligible timers. In [both Py profiles](https://github.com/gbjnewman/pyColdChainLogistics/pull/195), scan costs matched native capacities and all 76 small-map observations matched D6.
- [x] **S2 checks** — The [transition fixture](tests/shed/transition.lua) measured energy from isolated supplies at tick 2,760 and after 8,400 more ticks with decay on and off. On [all eight maps](https://github.com/gbjnewman/pyColdChainLogistics/pull/196), both buildings cooled from 28°C to 5°C in 2,760 ticks. The Shed switched from 200 to 50 kW and the Storehouse from 400 to 100 kW.
  - Check retries at 25% supply just above target, half power, outage, recovery, reload and rounding during maintenance. The [transfer fixture](tests/shed/transfers.lua) follows actual visits. Lua tests cover configuration changes, competing deadlines and delayed service.
- [x] **S3 — Congestion and electrical saturation.** The [Lua tests](tests/test_scheduler.lua) cover tied deadlines, mixed costs, a fit only in fifth or sixth place, removal of skipped buildings and successive near-expiry deadlines. Check the budget, due-work priority, one visit per tick per facility and fractional freshness over a delayed interval.
  - The [backlog fixture](tests/shed/congestion.lua) places `2Q + 1` normal Storehouses on a fresh powered map, with `Q = floor(slots_per_tick / scan_cost)`. A private loopback server saves after the first `Q` visits. On [all four reloads](https://github.com/gbjnewman/pyColdChainLogistics/pull/197), the last building used two ticks of stored energy over three elapsed ticks, reported one overdue window and returned to ordinary service.
- [x] **S4 — Circulating cargo.** The [circulation experiment](tests/shed/circulation.lua) starts identical partly spoiled agar in an ordinary Shed, one cooled Shed and a pair of cooled Sheds with staggered visits. Two fast inserters alternate after each occupied visit. Record pickup, delivery, remaining lifetime after each visit and the outcome after 20,000 ticks.
  - **Repeated freshness restoration confirmed.** In [all four Py runs](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51784983972), the agar started with 3,599 ticks left. It spoiled after 3,600 ticks in ordinary storage and 17,902 ticks in one cooled Shed. The loop gained lifetime on all 11 round trips and still had 15,179–15,185 ticks left after 20,000 ticks.
  - The inserters followed observed visits. Always-on transfers and indefinite storage remain untested. Review the overlapping credits before revising §4's transfer approximation. Keep per-slot history, transfer tracking and credit caps out of the runtime.
- [x] **S5 — Factory workload.** The [hosted comparison](.github/workflows/scheduler-workload.yml) pairs D6 (`a5a591a`) with the revised scheduler at 100, 1,000 and 10,000 facilities. The [fixture](tests/workload/control.lua) builds mixed Sheds and Storehouses together or over 1,800 ticks. Each group has empty, half-filled and full inventories. Bacteria share a native expiry tick. Agar tracks preservation through power loss and recovery.
  - [S5 measurements and limits](https://github.com/gbjnewman/pyColdChainLogistics/pull/199) cover whole-game update times, worst ticks, repeat variability, charged slots, deadline delays, electrical overruns and cargo outcomes. Run the workflow manually to repeat it. Each job archives the raw logs and JSON results. Timings are diagnostic only. D8 covers gameplay balance and K covers integrated factories.
  - All runs stayed within budget. Electrical overruns increased in 22 of 24 comparisons. In PyHardMode with Quality off, 6,120 of 10,000 buildings reached 5°C after 5,400 ticks of restored power in the batch case and 6,014 in the staggered case. D6 recorded all 10,000 at 5°C in both. The comparison did not isolate the cause.
- [x] **S6 — Freezer precision.** The [diagnostic](tests/shed/precision.lua) applied the packaged preservation code to partly spoiled `rich-biocrud` at all 22 refrigerator and freezer targets for 107,700 ticks. [Full Py and PyHardMode](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51893985468) gave identical readings with Quality off and on. Both native measurements agreed. Untreated cargo aged by 107,700 ticks.
  - **Visit frequency changed the achieved rate.** At −135°C (5,000×), the model predicted 0.359 ticks per 1,795-tick visit, or 21.54 ticks total. Native cargo aged by 60 ticks, the same as at −120°C (2,500×). With visits every 60 ticks, all finite freezer targets aged by 1,795 ticks. With visits every tick, all finite targets aged at the untreated rate.
  - At −150°C the uncommon sample aged by one tick with 60-tick visits in both profiles. All other stasis readings were zero. The [complete results](https://github.com/gbjnewman/pyColdChainLogistics/pull/200) cover one cargo type at constant temperatures. Treat sub-tick preservation and exact stasis as unresolved for Block E.

**Review before D7** — Decide how to handle S4's overlapping credits, S5's recovery backlog and S6's loss of precision. The measurements leave §4 unchanged. Changes to the preservation law require separate review.

## E. Stationary deep freezing

- [ ] Add one dedicated powered freezer warehouse role using an appropriate Py warehouse.
- [ ] Extend the shared temperature and electrical model from D to freezing equipment, using the −18°C to −150°C research targets and stationary power requirements in SPEC.md §4.
- [ ] Implement the same powered deep-freezing behaviour for the Packer and Unpacker.
- [ ] Bound Packer and Unpacker processing when integrating their inventories. Replace the current scan of every pod machine every 15 ticks and measure machine work alongside thermal visits.
- [ ] Freeze eligible perishable items in both machines' input and output inventories, including partial Packer loads and unpacked Unpacker output waiting for collection.
- [ ] Apply freshness accounting to filled-pod cargo manifests while pods are inside either machine; do not consume pod reserve there.
- [ ] Verify network draw and energy accounting; machine freezing and pod charging must not be double-counted.
- [ ] Apply the shared temperature-dependent ageing law and eligibility predicate from Block C. Initial fully cooled freezing yields 100× shelf life; only −150°C at maximum Thermal Efficiency stops eligible ageing. Excluded items must age normally.
- [ ] No heat pipes, heat networks, environmental dependencies or platform freezer.
- [ ] Add Cryogenic Engineering as the distinct capability unlock using Automation Science + Py Science Pack 1; this makes the first pod available at early Py1 (SPEC.md §5).

**Acceptance:** Stationary freezer, Packer and Unpacker use the researched freezing temperature and continuous ageing model using electricity alone; complete preservation occurs only at −150°C.

## F. Py recipes, equipment and progression

The equipment recipe design is recorded in SPEC.md §7. This block now adds the static data-stage equipment prototypes, recipes and research unlocks. Runtime refrigeration, deep-freezing, charging and pod lifecycle behaviour remain separate work. Cargo-specific full-load pod packing/unpacking recipes remain deferred to Block G.

- [x] Audit the Full Py source for Cooling Unit ingredients, electronics unlocks, basic PyIndustry building recipes and their research gates.
- [x] Check PyHardMode's relevant container changes; its inventory-size setting does not change these basic building recipes.
- [x] Specify one non-tiered Cooling Unit: small parts 01 ×2, inductor 1 ×1, ceramic ×2, copper plate ×4; one output, five seconds.
- [x] Specify the Refrigerated Shed and Refrigerated Storehouse using their basic PyIndustry buildings plus the original steel/electronics/capacitor/cable recipe materials and fixed Cooling Unit counts.
- [x] Specify cold-chain inserter counterparts with one Cooling Unit each, preserving each source inserter's own availability.
- [x] Specify the Freezer Warehouse from Py Warehouse Basic plus the original structural/electrical/mechanical materials and four Cooling Units.
- [x] Specify the Empty Pod, Packer and Unpacker equipment recipes. The pod contains one Cooling Unit; the Packer and Unpacker each contain one Cooling Unit for their own deep-freezing capability.
- [x] Verify that the Thermal Engineering prerequisite chain remains Automation-science-only and that Cryogenic Engineering is Automation + Py1, keeping the first pod and its machines available at early Py1.
- [x] Specify both Packer and Unpacker as powered deep-freezing machines and pod charging stations; each freezes its input/output inventories and recharges or maintains pods held inside.
- [x] Implement the equipment prototypes and recipes from SPEC.md §7: one Cooling Unit, basic refrigerated shed/storehouse, supported powered inserter counterparts, Freezer Warehouse, Empty Pod, Packer and Unpacker.
- [ ] Verify the final loaded Full Py/PyHardMode prototypes and recipe unlocks before implementation is considered complete.
- [ ] Implement Thermal Efficiency as five linked two-level research stages and Energy Storage as five linked single-level stages, using the exact science-pack sets in SPEC.md §5.
- [ ] Do not require Space Science or Space Age-only research for these systems.
- [ ] Generate cargo-specific full-load packing/unpacking recipe pairs only in Block G, after capacity is agreed.
- [ ] No MK cooling components or tiered pod products.

**Acceptance:** Static equipment prototypes, recipes and science unlocks match SPEC.md §7. Runtime cold/charging behaviour and final loaded Full Py/PyHardMode validation remain outstanding; no cargo packing recipes are included in this block.

## G. Pod capacity and recipe machinery

- [x] Agree the capacity design in SPEC.md §6. The ceiling in stack slots is `M = floor(S / 2)`, and each supported quality gets `ceil(M × rank / 5)` slots for ranks 1–5.
- [ ] Read `S` from the final loaded `steel-chest` prototype's `inventory_size` and implement the slot budgets. Verify 5/10/15/20/24 for standard Full Py and 2/4/6/8/10 for PyHardMode. Without Quality, use only the normal rank. Include an odd inventory size to check rounding.
- [ ] Calculate each full-load recipe quantity from the allocated slot budget multiplied by that cargo prototype's native `stack_size`.
- [ ] Verify that the effective native weights of the empty pod and eligible cargo prototypes are available to the data-stage generator. If any are implicit and unavailable at that stage, stop and establish the smallest correct source for those values rather than reimplementing Factorio's weight algorithm.
- [ ] Set each filled-pod prototype's fixed native `weight` to `empty_pod.weight + (full_load_quantity * cargo.weight)` once during data-stage generation. Never store weight in tags, calculate it at runtime or reproduce Factorio's automatic or aggregate weight calculations.
- [ ] Verify that each generated filled-pod prototype has exactly the empty-shell-plus-full-load weight and that rocket cargo `max_weight` enforces it.
- [ ] Generate a packing/unpacking recipe pair for each eligible cargo type and supported pod quality using the shared eligibility predicate from Block C, once full-load quantities are established. Each full-load recipe creates the corresponding filled variant and its reverse restores the exact cargo and empty reusable pod.
- [ ] Enforce sealed filled pods with no manual inventory access or alternate payload bypass.
- [ ] Ensure each recipe contains one cargo type and one cargo quality.
- [ ] Ensure packer never mixes cargo types or emits partial pods.
- [ ] Ensure mixed input inventories cannot make it consume the wrong cargo or deadlock indefinitely.
  - [ ] Select an unpacker input by the complete matching manifest, including cargo quality. Verify that an incompatible pod of the same shell quality ahead of a matching pod cannot block it. Establish safe recovery for an incompatible pod occupying the only input slot.
- [ ] Capture the single cargo quality and native averaged `spoil_percent` before packing and store them in filled-item tags.
- [ ] Preserve pod quality, logical pod serial and energy through conversion.
- [ ] Ensure blocked outputs retain cargo, metadata and energy.
- [ ] Restore cargo and return the same logical empty pod on unpack.
  - [ ] Prove that elapsed ageing carries through successive native spoil results. Compare a depleted pod with ordinary cargo across multiple transformations, including `sea-sponge-sprouts-mk04` → `sea-sponge-sprouts-mk03` → `sea-sponge-sprouts-mk02`. Verify the resulting item, count, quality and remaining freshness. Report any engine limitation before enabling those recipes.

**Acceptance:** No filled pod exceeds the dynamically derived half-Steel-Chest ceiling. Each recipe is one complete load of one item type at one pod quality. Higher pod quality receives a proportionally larger slot budget up to the ceiling; cargo quantity uses native stack size. Each filled-pod prototype's static weight equals the empty pod's weight plus the exact cargo quantity multiplied by the cargo prototype's weight, and rocket cargo enforces it natively. No underfilled, mixed or manually opened pod.

## H. Pod energy and research

- [ ] Measure baseline active pod preservation power (P_0) for a full load.
- [ ] Set base reserve to (E_0=P_0\times600) joules: 10 minutes at 60 UPS.
- [ ] Implement finite Thermal Efficiency: 10 levels lowering target temperatures, improving preservation and ending at 25% of baseline draw, as specified in SPEC.md §4, with the exact staged science gates in §5; measure every level.
- [ ] Implement finite Energy Storage: five levels, +20% base reserve each, ending at 2×, with the exact staged science gates in SPEC.md §5.
- [ ] Verify target durations: 10 min base, 40 min maximum efficiency, 20 min maximum storage, 80 min both capped.
- [ ] Account for load-dependent power demand if measurements show it matters.
- [ ] Both Packer and Unpacker charge pods from their own electrical supply; top up only missing joules.
- [ ] A pod below maximum charge recharges inside either machine; a fully charged pod remains full.
- [ ] Never consume a pod's onboard reserve while it is inside the Packer or Unpacker. Machine power loss stops charging but does not drain the pod.
- [ ] While a pod is inside either machine, machine freezing preserves its cargo; do not also run pod-energy preservation or double-count energy.
- [ ] Outside these machines, apply the shared researched freezing temperature/ageing progression while pod energy remains; resume native ageing at depletion. Establish portable-specific cooling/warming and energy accounting here without assuming stationary rates or demand.
  - [ ] Replace the provisional `packed_tick` calculation in `shared/pods.lua`. Distinguish transit from time waiting in either machine, including blocked Packer output and Unpacker input. Verify that charged pods still age above −150°C, that only maximum cooling provides stasis and that machine waits never drain reserve, even across a power outage or save/load.
- [ ] Preserve residual energy on unpack/return; empty pods do not consume reserve.
- [ ] Verify save/load, movement, recipe conversion, depletion and reuse.
- [ ] No hidden research clamps or levels with no real effect.

**Acceptance:** Efficiency and storage have distinct measurable effects; both machines recharge/hold pods correctly; base pods are useful; no energy created or lost in the lifecycle.

## I. Local handling and integrations

- [ ] Implement cold-chain counterparts for the supported powered inserters listed in SPEC.md §7, preserving native reach/speed/stack behaviour and using one Cooling Unit per counterpart.
- [ ] Do not create a burner-inserter preservation counterpart.
- [ ] Implement optional AAI Loader counterparts only as a separate compatibility decision for actual available families and modes.
- [ ] Measure normal transfer preservation, not just blocked inserters/loaders.
- [ ] Implement only the basic PyIndustry Refrigerated Shed and Refrigerated Storehouse recipes specified in SPEC.md §7 in this equipment block; no deposit or logistic-role variants.
- [ ] Verify Full Py, PyHardMode and supported Pyanodons Space Age.
- [ ] No refrigerated cargo wagons.
- [ ] No Transport Drones integration.
- [ ] No platform-specific preservation entities; pods use ordinary cargo logistics.

**Acceptance:** Local handling preservation is useful at viable UPS cost; optional integrations absent means the mod still loads.

## J. UI, artwork and localisation

- [ ] Apply one plain snowflake to all player-facing cold-chain buildings and item/menu icons.
- [ ] Preserve original art, directionality, shadows and animation; detailed artwork is deferred.
- [ ] Show stationary temperature and status in meaningful temperature units (Celsius or equivalent Fahrenheit), not the former abstract cold scale.
- [ ] Show filled pod cargo type, quantity and charge.
- [ ] Show accurate research effects on target temperatures, preservation and power demand; no MK terminology or misleading temperature precision.
- [ ] Localise equipment, recipes, status, tooltips and errors.
  - [x] Give the Empty Pod, Packer and Unpacker one English definition per locale key. Reconcile duplicate item and entity names in `locale/en/base.cfg` and `locale/en/locale.cfg`.

**Acceptance:** Consistent markers and accurate player information.

## K. Integrated verification and release preparation

- [ ] Verify production → refrigeration → full-load pack → charge → belt/train/rocket/platform transit → save/load → unpack → return/recharge, using actual production pods. Verify tag preservation through inventory transfers, belts, inserters, chests, cargo wagons, rocket cargo, platform hubs and save/load where available.
- [ ] Verify cargo type/count, single cargo quality and freshness, native spoil result, pod serial, residual energy, sealed contents, and production filled-pod weight enforcement by native rocket cargo limits where available. Verify exact full loads, no mixed cargo or quality and no partial output.
- [ ] Review generated filled-pod prototype and recipe counts against the eligible cargo and available pod qualities; assess data-stage load and recipe UI impact.
- [ ] Test blocked outputs, insufficient power, depletion, mixed inputs and item destruction.
- [ ] Verify Packer/Unpacker deep-freeze partial inputs and waiting outputs, including filled-pod cargo freshness.
- [ ] Verify both machines recharge undercharged pods, keep full pods full, never drain pod reserve while stored, and handle power loss without double-counting.
- [ ] Verify representative required configurations in SPEC.md §1, including vanilla and configurations without Quality, and optional AAI Loader integration if implemented.
- [ ] Establish loading and gameplay compatibility with Pyanodons-supported Space Age bridge configurations (deferred from Block A; not covered by PR #162).
- [ ] Benchmark representative small/large factories, high-churn storage, stationary freezers and active/depleted/empty pods.
- [ ] Review save/load, multiplayer determinism, lifecycle and data-stage generation.
- [ ] Audit implementation against SPEC.md; delete unnecessary code before adding abstractions.
- [ ] Prepare documentation, compatibility matrix, changelog and package when release preparation is authorised.

**Acceptance:** New 2.0.0 gameplay is complete, measured and verified. Only then may migration begin.

## L. Historical-save migration — deferred until after K

Do not work on this block during A–K.

- [ ] Audit released 1.4.1 save assets after the new system is complete.
- [ ] Convert only assets with a clear semantic equivalent.
- [ ] Preserve assets without a sensible equivalent as legacy items/entities where Factorio permits.
- [ ] Add only the minimum legacy prototype definitions needed for safe loading, in this separate phase.
- [ ] Do not force old wagons, drone depots or obsolete equipment into unrelated new systems.
- [ ] Obtain explicit approval before any destructive migration.
- [ ] Add focused tests for the migration decisions actually made.

**Acceptance:** Clear equivalents are migrated; non-equivalent player assets are retained where practical; old design constraints do not leak into the new system.

## Working rules

- SPEC.md is authoritative. Explicit maintainer decisions override previous drafts or code.
- The old perishable eligibility policy is the approved reuse; old architecture is not.
- Prefer native Factorio mechanisms, proof before implementation and deletion before abstraction.
- Stop and report an engine limitation, or ask when an essential requirement cannot be enforced or is materially ambiguous.
- Report actual tests, failures, skips and limitations.
- Migration is forbidden until Block K is complete.
- Do not merge, publish or change Mod Portal settings without explicit approval.
