# Py Cold Chain Logistics 2.0.0 — implementation worklist

**Authority:** [SPEC.md](SPEC.md)  
**Identity:** Existing `pyColdChainLogistics` Mod Portal listing and internal ID.  
**Version target:** 2.0.0 (current released line: 1.4.1).  
**Status** — Py Sheds, Py Storehouses and the vanilla Refrigerated Steel Chest share [compact observations](https://github.com/gbjnewman/pyColdChainLogistics/pull/204), [whole-tick expiry credit](https://github.com/gbjnewman/pyColdChainLogistics/pull/205) and [separate power and inventory deadlines](https://github.com/gbjnewman/pyColdChainLogistics/pull/206).

**Next** — [G1](#g1-one-complete-py-journey) needs a Py cargo with a known weight, a fixed load and enough machine power for cooling and charging.

## Delivery order

| Order | Player outcome | Work |
|---|---|---|
| 1 | Moving goods between refrigerators cannot repeatedly restore freshness | [S7–S9](#refrigeration-corrections) address circulation, precision and recovery |
| 2 | Players can research, power and monitor local refrigeration in Py and vanilla | [D7–D8, V4–V5 and F](#local-refrigeration-and-progression) |
| 3 | One Py cargo can make a complete round trip in a reusable pod | [G1](#g1-one-complete-py-journey) |
| 4 | A powered freezer can maintain filled pods through storage and recovery | [E](#e-powered-pod-storage) |
| 5 | Cargo can be sorted, shipped and recovered safely | [G2](#g2-transport-limits-and-cargo-safety) establishes load, quality, weight and spoil rules |
| 6 | All supported cargo has working recipes | [G3](#g3-recipe-catalogue) |
| 7 | Research improves real production buffers and journeys | [H](#h-research-and-balance), then [I and J](#i-handling-and-integrations) |
| 8 | Integrated gameplay, compatibility and performance are established | [K](#k-integrated-verification-and-release-preparation) |
| 9 | Historical assets can be addressed safely | [L](#l-historical-save-migration--deferred-until-after-k), after K only |

Work in separate reviewable PRs. Checked entries below record work under the design in force at the time. The current [SPEC.md](SPEC.md) governs new work. Proposed verification is separate from implementation and requires explicit approval. Use GitHub-hosted runners to fetch Factorio 2.1.25 and the locked mod profiles. Keep fixtures and diagnostics outside the package.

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

**Limit of the evidence** — The lab established API feasibility. One production journey, exact loads and native rocket enforcement still need G1–G3 and K.

## C. Perishable eligibility and Py audit

- [x] Implement the shared eligibility predicate: positive spoil timer by default, excluding the `py-nuclear` subgroup.
- [x] Apply the conditional Py Alternative Energy exclusions: `redhot-coke`, `time-crystal`, `charged-auog` and `charged-dingrit`.
- [x] Add a data-stage audit that enumerates eligible and excluded prototypes after optional Py modules load, including spoil result.
- [x] Add a runtime audit of quality-specific spoil timers.
- [x] Restrict pod progression to the five player-facing qualities; exclude Factorio's internal `quality-unknown` prototype.
- [x] Review the Full Py/PyHardMode spoilage eligibility audits from PR #162 ([CI run #50849524010](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50849524010)). All four configurations (with and without Quality) report the same 72 eligible items and 25 exclusions (21 nuclear subgroup, four intentional Py Alternative Energy transformations). Data-stage and runtime item names, stack sizes, subgroups and normal-quality spoil timers agree; runtime reports one or five supported qualities as appropriate. No exclusion changes are warranted by the audit.
- [x] Keep concise audit totals for CI. Move detailed per-item logging to diagnostics outside the shipped package and retain access to item names, exclusions and quality-specific timers for compatibility reviews.

**Scope** — The audit establishes eligibility for loose refrigeration. It does not establish safe pod transport. Keep the shared exclusions. G2 reviews result chains and triggered effects separately before G3 generates recipes.

## V. Vanilla equipment and progression

V1–V3 established the original equipment and thermal foundations. The live refrigerator and freezer now have different jobs.

- [x] V1 — Prepare and document the accepted vanilla equipment, recipe, research and initial electrical-demand design in SPEC.md.
- [x] V2 — Implement the mutually exclusive vanilla data-stage branch: Cooling Unit, Refrigerated Steel Chest, Freezer Steel Chest, base-game powered inserter counterparts, optional Space Age Stack Inserter counterpart, vanilla recipe variants for Empty Pod, Packer and Unpacker, and the hidden native refrigeration electrical interface. Add the agreed Thermal Engineering and Cryogenic Engineering capability unlocks. Preserve shared output identities; keep the Py branch unchanged; do not require Py prototypes in vanilla or register duplicate recipe variants.
- [x] V3 — Add the vanilla Refrigerated Steel Chest and Freezer Steel Chest to the shared thermal model and EEI-backed facility registration lifecycle. The refrigerated chest uses the existing refrigerator progression at 100 kW baseline; the freezer chest uses the existing freezer progression at 500 kW baseline. Reuse the existing accounting and hidden EEI; retain V2's clone of the final loaded Steel Chest prototype and its inherited inventory size/behaviour. No separate thermal implementation, inventory scan, scheduler or build/removal event wiring is added here; those remain separate work.
V4–V5 continue under [local refrigeration](#local-refrigeration-and-progression). Enable the Freezer Steel Chest with [powered pod storage](#e-powered-pod-storage). The original inserter prototypes remain subject to the decision in I.

## D. Local refrigeration

D1–D6 record the implemented baseline and its original scope. S7–S9 supersede the assumptions about unrestricted freshness credit, fractional native writes and mandatory scans at cooling checks. The D5 and D6 results describe the baseline only.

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
- [x] Reuse each eligible stack’s quality-specific spoil duration and each facility’s research level within a visit. The scheduler test covers lookup counts, fractional credit, deadlines and electrical demand.

D7–D8 continue [after the refrigeration corrections](#local-refrigeration-and-progression). Retain only the basic PyIndustry Shed and Storehouse for loose Py refrigeration.

**D5 evidence** — [CI](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51252574344) and [hosted gameplay checks](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51252574183) on `cd10f75` passed. Full Py and PyHardMode each loaded with and without Quality. Both reported 72 eligible items with decay enabled and zero with an explicit opt-out. Vanilla and Space Age passed loading and prototype checks only.

The [electrical comparison](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51251386562) showed a connected, fixed-priority interface collecting zero joules despite a positive runtime limit. The dynamic interface configured as a secondary consumer delivered 200 kW for cooling, 100 kW on a half-powered network and 50 kW at 5°C. Outage and recovery checks passed.

**D5 limitations** — At 5°C the Shed credited 1,437 ticks over a 1,795-tick interval. A separate 1,149.6-tick request read back as 1,149 ticks. Native fractional writes do not guarantee sub-tick precision. Inserter-fed agar gained 0, 1,437 or 4,308 ticks relative to the ordinary shed in the three D5.5 cases. Timing can therefore restore nearly 24 seconds of freshness to a recent arrival. Evaluate this trade-off during D8. The reload checks cover a newly placed facility. Mid-collection configuration changes use simulated inputs. The D5 gameplay measurements cover the Shed only.

## S. Scheduler review

S1 and S2 changed the scheduler. S3–S6 measured its behaviour. Preserve the evidence and original comparison points below. [SPEC.md §4](SPEC.md#facility-scheduling-and-workload-d4) defines the revised scheduler.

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
  - The inserters followed observed visits. Always-on transfers and indefinite storage were outside this experiment. The measured implementation had no slot history or transfer tracking.
- [x] **S5 — Factory workload.** The [hosted comparison](.github/workflows/scheduler-workload.yml) pairs D6 (`a5a591a`) with the revised scheduler at 100, 1,000 and 10,000 facilities. The [fixture](tests/workload/control.lua) builds mixed Sheds and Storehouses together or over 1,800 ticks. Each group has empty, half-filled and full inventories. Bacteria share a native expiry tick. Agar tracks preservation through power loss and recovery.
  - [S5 measurements and limits](https://github.com/gbjnewman/pyColdChainLogistics/pull/199) cover whole-game update times, worst ticks, repeat variability, charged slots, deadline delays, electrical overruns and cargo outcomes. Run the workflow manually to repeat it. Each job archives the raw logs and JSON results. Timings are diagnostic only. D8 covers gameplay balance and K covers integrated factories.
  - All runs stayed within budget. Electrical overruns increased in 22 of 24 comparisons. In PyHardMode with Quality off, 6,120 of 10,000 buildings reached 5°C after 5,400 ticks of restored power in the batch case and 6,014 in the staggered case. D6 recorded all 10,000 at 5°C in both. The comparison did not isolate the cause.
- [x] **S6 — Freezer precision.** The [diagnostic](tests/shed/precision.lua) applied the packaged preservation code to partly spoiled `rich-biocrud` at all 22 refrigerator and freezer targets for 107,700 ticks. [Full Py and PyHardMode](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51893985468) gave identical readings with Quality off and on. Both native measurements agreed. Untreated cargo aged by 107,700 ticks.
  - **Visit frequency changed the achieved rate.** At −135°C (5,000×), the model predicted 0.359 ticks per 1,795-tick visit, or 21.54 ticks total. Native cargo aged by 60 ticks, the same as at −120°C (2,500×). With visits every 60 ticks, all finite freezer targets aged by 1,795 ticks. With visits every tick, all finite targets aged at the untreated rate.
  - At −150°C the uncommon sample aged by one tick with 60-tick visits in both profiles. All other stasis readings were zero. The [complete results](https://github.com/gbjnewman/pyColdChainLogistics/pull/200) cover one cargo type at constant temperatures in script inventories. They do not establish stasis for a working freezer or sealed pod.

### Refrigeration corrections

Keep the existing indexed heap, deterministic order, whole scans and scan budget as the comparison baseline. Isolate each change so the results can be attributed to it.

- [x] **S7 — Credit observed storage.** Keep the last name, quality, count and post-write expiry for each eligible slot. Withhold past credit on first sight, changed identity or expiry, and increased count. Retain the native deadline even without credit. Clear stale records and discard observations on inventory resize.
  - [Hosted gameplay](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51929685582) on `5b5fd9c` covered Full Py and PyHardMode with Quality off and on. The timed S4 loop gained lifetime on zero of four complete trips per map and spoiled after 9,200–9,202 ticks. Always-on circulation completed 137 trips and spoiled after 3,600 ticks, matching ordinary storage. One chilled Shed lasted 10,726–10,735 ticks, down from 17,902 in S4.
  - Transfers with zero or one visit saved zero ticks. Three visits saved 2,870–2,872 ticks. Reload preserved the resident's credit and withheld it from an arrival. Moves, splits, merges and near-expiry scheduling passed. An identical replacement still received 48 ticks in the controlled example. Matching observable fields cannot prove exact residence.
  - The [first comparison](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/51929685569) against `aae36b4` used a table per occupied slot. At 1,000 buildings that version added 44,722–105,301 compressed bytes. At 10,000 buildings a Full Py update took 1,505 ms after construction. S7 switched to one flat observation table per building. See [PR #202](https://github.com/gbjnewman/pyColdChainLogistics/pull/202) for the repeat measurements, save sizes and limitations.
  - **Stalls under load.** The [repeat comparison](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/52084282986) found 275 updates of at least 200 ms across 16 S7 replays at 10,000 buildings, versus zero before S7. Neither build reached 200 ms at 100 or 1,000 buildings. All counts exclude placement and cover ticks 1,801–14,400 per replay.
  - In [Full Py with Quality on](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/52084282986/job/161048029906), two mixed-fill batch replays per build recorded similar total incremental Lua garbage collection time (21.32 s before S7 and 21.16 s with S7). The peak rose from 167 to 717 ms in one update. Of 45 S7 stalls, 33 had at least 200 ms of collection. The other 12 had 216–520 ms of script time and under 1.4 ms of collection. In the separate instrumented replay, each build recorded 128,865 visits and 14,496,825 charged slots through tick 14,400.
  - Emptying all 10,000 buildings removed the 200 ms stalls in this case. It also removed cargo writes and expiry deadlines and reduced visits to 120,000. The counters cover all mods. [PR #203](https://github.com/gbjnewman/pyColdChainLogistics/pull/203) leaves the cost of the observation records and the source of the script pauses unresolved.

- [x] **S8 — Whole-tick expiry credit.** Each facility carries one fractional remainder between scans. Apply whole ticks to each matching live stack, cap the extension at the quality-specific fresh expiry and read back the native deadline. Discard unused whole ticks.
  - [Factorio 2.1.25 results](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/52534359076) covered Full Py and PyHardMode with Quality off and on. Each map tested `rich-biocrud` and `animal-sample-01` together at 22 temperatures with visits every 1, 60 and 1,795 ticks. After 107,700 ticks both native measurements agreed across all 1,584 treated samples. Untreated controls aged by 107,700 ticks.
  - At −135°C, every visit interval produced 22 ticks of ageing against 21.54 expected. At −150°C all samples aged by zero ticks. These are constant-temperature script inventories. Working freezers and sealed pods remain unverified. The largest difference from the model was one extra tick of ageing when floating-point credit fell just short of a whole tick.
  - The first-tick fraction survived a server save and reload. The resident gained 467 ticks on its next visit and the arrival gained zero. Half-power credit matched the measured temperature trajectory. The near-expiry checks recorded 24–25 one-tick intervals before the bacteria transformed. The timed loop gained lifetime on zero of four complete trips per map. [PR #205](https://github.com/gbjnewman/pyColdChainLogistics/pull/205) records the measurements and limits.

- [x] **S9 — Separate power and inventory deadlines.** One heap schedules both. An early cooling check leaves observations and the scan deadline intact. The next scan settles accumulated credit once. A tie or a backlog spanning both deadlines costs one scan. No balance changes.
  - Limit power-only visits to 64 per tick alongside the existing slot allowance. A scan behind four blocked power checks can still run. A scan behind five waits because the scheduler only inspects five candidates. Skipped work keeps its original deadline.
  - The [paired workload](.github/workflows/scheduler-workload.yml) compares S1 (`7196fb9`) with S2 (`2b5da7e`) and S8 (`e05162f`) with S9. At 100, 1,000 and 10,000 buildings, recovery requires a post-restoration visit to every building, all at 5°C and no overdue work. Record the first such tick or a timeout after 5,400 ticks. A clear queue at one tick does not guarantee sustained recovery.
  - See [PR #206](https://github.com/gbjnewman/pyColdChainLogistics/pull/206) for electrical overruns, recovery, cargo outcomes, peak work and slow ticks. The [gameplay checks](tests/shed/) also cover weak grids and native saves during a backlog and between cooling and the next scan.
  - All 24 S9 maps recovered within 5,400 ticks, including the two 10,000-building PyHardMode maps that timed out on S8. At 1,000 buildings, all eight maps recorded more electrical overruns (15,239 → 16,345 total). Before changing the limit of 64, compare power-only and combined overruns separately and measure cargo after the next scan.

Review remaining errors and performance before applying the model to more buildings. Keep failures, skipped cases and inconclusive measurements visible.

## Local refrigeration and progression

- [x] **[D7](https://github.com/gbjnewman/pyColdChainLogistics/pull/207)** — Py and vanilla share recipe and unlock construction with separate ingredients and research costs. Thermal Engineering costs one Automation pack per unit. In [Full Py](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/52746618412/job/163252829950) and [PyHardMode](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/52746618412/job/163252829655), its prerequisite Py Warehouse Research requires Py1 and unlocks both basic buildings, placing refrigeration at early Py1.
  - [CI](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/53108025363) and [Loading compatibility](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/53108025354) passed on Factorio 2.1.25. All ten prototype maps passed progression checks. Saved-map gameplay covered both Py profiles only.
- [x] **[V4](https://github.com/gbjnewman/pyColdChainLogistics/pull/209)** — The Refrigerated Steel Chest uses the shared build, removal, reconciliation, electrical and scheduling lifecycle. [Saved-map checks](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/53111541674/job/164466393124) covered thermal operation without eligible timers in vanilla and fish freshness in Space Age.
- [x] **Player status** — All three refrigerators show the last sampled temperature and operating state in Factorio's localised status display. Scheduled visits update the reading, so it can lag grid changes. The Py decay warning follows the startup setting independently of item timers.
  - Equipment descriptions distinguish loose refrigeration from sealed-pod storage. Cryogenic Engineering and pod equipment stay hidden until [G1](#g1-one-complete-py-journey), and freezers until [E](#e-powered-pod-storage). D7 recipes and research costs are retained.
- [x] **[D8 and V5](https://github.com/gbjnewman/pyColdChainLogistics/pull/211)** — The [saved-map comparison](tests/shed/buffers.lua) establishes a level 0 baseline for [H](#h-research-and-balance). The development curve is unchanged.

### Buffer measurements at 5°C

[Factorio 2.1.25 results](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/53136984591) cover Full Py and PyHardMode with decay enabled and Quality off and on, plus base vanilla and Space Age. Buildings and cargo were normal quality. Each ordinary control received matching cargo on the same tick.

With 7,200 ticks left, ordinary cargo spoiled after 7,201 ticks. The table shows time to native spoilage for arrivals immediately after a scan and 30 ticks before a scheduled scan. Each building had its own precharged source. Its energy loss gives the cooling cost over 46 game seconds and average maintenance power over the next 60 seconds. Ordinary storage drew 0 J.

| Refrigerator and cargo | After scan (ticks) | Before scan (ticks) | Cooling (MJ) | Maintenance (kW) |
|---|---:|---:|---:|---:|
| Shed, agar | 28,816 | 35,892 | 9.2 | 50 |
| Storehouse, agar | 28,816 | 35,892 | 18.4 | 100 |
| Steel Chest, Space Age raw fish | 21,617 | 35,892 | 4.6 | 25 |

- **Discovery matters for H.** After a scan, agar waited 1,795 ticks and fish 3,595 ticks for discovery. That gave about 4× and 3× ordinary life respectively. Arrivals just before a scan waited 26 ticks and reached 4.98×. The 5× shelf-life multiplier applies only during observed storage.
- **Near expiry.** With 120 ticks left, each refrigerator lost 3 of 4 samples within 240 ticks, versus 4 of 4 in ordinary storage. Arrivals just after a scan or 180 ticks before the deadline spoiled unseen. A 100-tick lead gave 211–212 ticks of life and a 30-tick lead gave 492. These four timings illustrate sensitivity to arrival time and cannot predict a factory loss rate.
- **Throughput.** After metering, one fast inserter on each side delivered 100 fresh items in 2,405 ticks (2.49 items per game second) through every refrigerated and ordinary building. This measures one batch including startup. Base vanilla matched the Steel Chest power and throughput results and had no eligible spoilage timer.

**Proposed verification** — Check loaded ingredients, unlocks, placement, filtering, power, recovery, removal and save/load on Full Py, PyHardMode, vanilla with spoilage and vanilla Space Age. Include Quality off and on where supported. Distinguish prototype loading from gameplay.

### F. Py recipes, equipment and progression

The original recipe and prerequisite work is recorded here. Static prototypes alone do not establish gameplay support. G1, E and H own the remaining integration.

- [x] Audit the Full Py source for Cooling Unit ingredients, electronics unlocks, basic PyIndustry building recipes and their research gates.
- [x] Check PyHardMode's relevant container changes; its inventory-size setting does not change these basic building recipes.
- [x] Specify one non-tiered Cooling Unit: small parts 01 ×2, inductor 1 ×1, ceramic ×2, copper plate ×4; one output, five seconds.
- [x] Specify the Refrigerated Shed and Refrigerated Storehouse using their basic PyIndustry buildings plus the original steel/electronics/capacitor/cable recipe materials and fixed Cooling Unit counts.
- [x] Specify cold-chain inserter counterparts with one Cooling Unit each, preserving each source inserter's own availability.
- [x] Specify the Freezer Warehouse from Py Warehouse Basic plus the original structural/electrical/mechanical materials and four Cooling Units.
- [x] Specify the Empty Pod, Packer and Unpacker equipment recipes with one Cooling Unit per shell or machine.
- [x] Specify the direct costs of Thermal Engineering (Automation) and Cryogenic Engineering (Automation + Py1). D7 established that Py Warehouse Research places both unlocks at early Py1.
- [x] Record the original machine design. The new §§4 and 6 supersede its deep freezing of loose inputs and outputs and its exemption from pod discharge while queued.
- [x] Implement the original equipment prototypes and recipes for the Cooling Unit, basic refrigerated storage, powered inserter counterparts, Freezer Warehouse, Empty Pod, Packer and Unpacker.

## G1. One complete Py journey

Before expanding the catalogue, make a single representative Py perishable travel through the production machinery. Start with a normal shell, a fixed positive load within its slot ceiling and known weights. Record the chosen item, quantities and power assumptions.

- [x] **[Machine comparison](https://github.com/gbjnewman/pyColdChainLogistics/pull/212)** — Keep the Packer and Unpacker separate for the first journey. One combined item would simplify stocking, but simultaneous packing and unpacking still need two machines. Switching operations on a loaded machine can feed its previous output straight into the reverse operation.
  - The [isolated comparison](tests/shed/machines.lua) used a tagged shell and ten normal agar in [Full Py](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/53142892462/job/164564454065) and [PyHardMode](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/53142892462/job/164564453963) on Factorio 2.1.25. With Quality off and on, both designs had two input slots and one output for packing, reversed for unpacking. Inserters left incompatible pods in the source, including uncommon pods on normal recipes with Quality enabled. A seeded output held for 120 ticks and then cleared by inserter retained the pod serial and 42 kJ charge. The waiting input stayed in place.
  - On the combined machine, switching recipes moved a waiting filled pod or the returned shell and agar into the new input with tags and expiry intact. Clearing either design's occupied recipe or switching with only input present removed the stacks. `set_recipe` returned names, counts and qualities without tags or expiry. No stacks remained in the machine or on nearby ground in those cases. Avoid scripted changes while loaded. Player and circuit changes still need separate checks.
  - With native crafting disabled, each machine held 256 kJ at idle. Draining the buffer every tick for 60 ticks yielded 200 kJ, matching the isolated source loss. Another 60 ticks without supply yielded 0 J. This leaves a 300 kW shortfall against the 500 kW cooling budget before charging. The comparison measured electrical supply only. The diagnostic recipes bypassed the provisional conversion code.
  - Agar had a runtime weight of 10,000 but no explicit `data.raw.item.agar.weight` in the diagnostic. Resolve the data-stage weight or select another cargo before enabling a production recipe. The ten-item sample does not set the full load.
- [ ] Expose the first full-load pair through Cryogenic Engineering. Use script-controlled transactions with native recipe inventories and an unstackable sealed manifest. Preserve the original quantity-weighted freshness, shell identity, quality and charge.
- [ ] Replace the provisional `packed_tick` calculation. Run one clock from successful sealing to opening, including machine queues. Account powered ageing and ordinary ageing after depletion. Keep fractional age in the manifest and never grant stasis below the final target.
- [ ] Charge incrementally from supplied energy. Establish a sufficient electrical input and distinguish thermal costs from charging. Resolve the current 200 kW machine input against the 500 kW thermal budget before adding charging demand.
- [ ] Bound processing by the relevant recipe inventories. Replace the pass over every machine every 15 ticks. Refrigerate loose partial inputs and waiting outputs under §4.
- [ ] Show cargo, quantity, quality, reserve and estimated protection remaining. Explain blocked transactions and insufficient charge.

**Proposed verification** — Pack partly spoiled goods, move the pod by inserter and belt through ordinary storage, save, reload, unpack and reuse the same shell. Repeat with blocked outputs, insufficient supply and reserve depletion. Compare cargo, serial, freshness and joules before and after each operation. Establish a safe first journey before wider generation.

## E. Powered pod storage

- [ ] Connect the Freezer Warehouse and vanilla Freezer Steel Chest to the shared lifecycle and scheduler. Retain their native inventory behaviour. Loose cargo receives no freezer credit.
- [ ] Define how operating temperature affects charging, how much power is available and how multiple pods share limited delivery. Settle elapsed pod ageing and reserve use before adding measured joules. Never charge the same energy twice.
- [ ] Apply the same charging rules to machines and freezers. Continue discharge during blocked queues and outages. Empty shells retain charge without drawing reserve. Show freezer status and charging limits.

**Proposed verification** — Compare powered storage, an unpowered freezer, ordinary storage and machine queues over identical intervals. Include partial supply, multiple loads, full reserves, depletion, recharge, removal, reload and transfer between buildings. Confirm energy conservation, ordinary loose ageing and no overlapping preservation.

## G2. Transport limits and cargo safety

- [ ] Derive slot ceilings from the final Steel Chest size. Retain 5/10/15/20/24 for a 48-slot chest and 2/4/6/8/10 for 20 slots. Include an odd size and normal-only operation. Keep the exact recipe load separate from the ceiling.
- [ ] Establish an explicit positive shell mass and reliable data-stage cargo weights. Report unavailable weights before enabling those variants. Select a fixed full load per cargo and shell quality. Document route limits and assign the exact native shell-plus-load weight. Leave rocket enforcement to Factorio.
- [ ] Encode shell quality in the recipe and filled prototype. Use native filled-item quality for cargo. Establish independent shell ingredient and return constraints. Recover safely from incompatible inputs, including a wrong-quality load occupying the only slot.
- [ ] Audit transport safety separately from loose refrigeration. Carry elapsed age through successive spoil results. Identify triggers and unsafe chains, document the reason and withhold those recipes until equivalent behaviour is established.

**Proposed verification** — Check normal and mixed quality combinations with native filters. Compare a depleted pod against ordinary `sea-sponge-sprouts-mk04` through `mk03` and `mk02`, including output size, count, quality and remaining freshness. Include hatching eggs in the exclusion review. Demonstrate launch and return with an actual rocket and platform where supported. Include agricultural science, an overweight rejection and a load whose slot ceiling exceeds its rocket allowance.

## G3. Recipe catalogue

- [ ] Generate one sealed variant and one full-load pack/unpack pair per safe cargo and supported shell quality. Prevent manual opening, partial loads, mixed qualities, recursive packing and alternate conversion paths.
- [ ] Review recipe visibility, research reachability, localised names and icons, automatic recycling, load time and menu usability. The 72-item Py audit would imply up to 360 filled items and 720 recipes with all five qualities before transport exclusions.

**Proposed verification** — Compare generated quantities, weight, unlocks, supported variants and missing recipes against the final cargo audit in each profile. Confirm the normal-only catalogue and check for accidental access to later cargo.

## H. Research and balance

- [ ] Implement the ten Thermal Efficiency levels in five two-level stages and the five Energy Storage levels with the exact Py and vanilla science gates in §5. Retain a single Cooling Unit. Never require Space Science or an expansion-only pack.
- [ ] Compare the proposed 3×–10× loose and 20×–100× finite sealed ranges with measured buffer and journey needs. Select intermediate ageing anchors and record the resulting curve. Reserve stasis for powered sealed loads at −150°C.
- [ ] Measure baseline pod draw and set reserve from 600 seconds of that draw. Evaluate load dependence, 25% final demand, capacity increases of 20% of base per level, and the nominal 10/40/20/80-minute combinations in §5. Specify when changed research takes effect without retroactive credit.
- [ ] Reflect the measured effects in localised research descriptions, temperature and charge displays. Avoid promising unverified precision.

**Proposed verification** — Measure every level with representative cargo, power interruption, late visits, a research change in transit and a full return journey. Check finite ageing, powered stasis, depletion, residual energy, recharge and save/load. Report levels with no meaningful benefit.

## I. Handling and integrations

- [x] [D7](https://github.com/gbjnewman/pyColdChainLogistics/pull/207) removes cold-chain inserter recipes and unlocks. Hidden item and entity definitions retain the development prototype names. Ordinary inserters remain available. Reconsider refrigerated handling only if preservation during normal transfers is meaningful at viable runtime cost.
- [ ] Keep optional AAI Loader integration deferred until core gameplay is complete and the integration is separately approved. No refrigerated wagons, drone support or platform-specific preservation.

**Proposed verification if reconsidered** — Compare moving and blocked transfers, mechanical behaviour, energy demand and update cost with ordinary equipment. Verify operation without optional integrations.

## J. UI, artwork and localisation

- [x] Give the Empty Pod, Packer and Unpacker one English definition per locale key.
- [ ] Finish the status displays introduced with local refrigeration, G1 and E. Check power, decay opt-out, charge, cargo, weight, protection time, research and error text for both branches.
- [ ] Apply a plain snowflake to cold-chain equipment and menu icons. Preserve directionality, animations, shadows and original art.

## K. Integrated verification and release preparation

- [ ] Exercise production, loose refrigeration, packing, powered pod storage, transport, unpacking, empty return and recharge with production recipes. Include belts, inserters, chests, wagons, rockets and platform hubs where available. Compare cargo and energy through outages, blocked queues, destruction, save/load and successive reuse.
- [ ] Verify vanilla with spoilage, vanilla Space Age, Full Py, PyHardMode and Pyanodons-supported Space Age bridge configurations. Include supported Quality modes, explicit decay opt-out and any approved optional integration. Report loading and gameplay results separately.
- [ ] Measure representative factories with high turnover, empty and occupied buffers, active chargers and depleted pods. Review update times, backlog, recovery, save size, multiplayer determinism, lifecycle cleanup and the generated catalogue.
- [ ] Review the shipped package against [SPEC.md §10](SPEC.md#10-release-acceptance). Remove unnecessary code and prepare documentation, compatibility notes, changelog and packaging when authorised. Keep the explicit `.modfiles` allowlist.

**Acceptance** — Complete and verify the new gameplay before L. Migration decisions must be complete before publishing.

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
- Preserve the existing loose refrigeration exclusions. Apply the additional transport safety rules in §3 to pods.
- Prefer native Factorio mechanisms, proof before implementation and deletion before abstraction.
- Stop and report an engine limitation, or ask when an essential requirement cannot be enforced or is materially ambiguous.
- Report actual tests, failures, skips and limitations.
- Migration is forbidden until Block K is complete.
- Do not merge, publish or change Mod Portal settings without explicit approval.
