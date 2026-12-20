# Py Cold Chain 2 — Implementation worklist

**Baseline:** [SPEC.md](SPEC.md), draft 0.1, 20 December 2026.  
**Status:** Greenfield; all implementation tasks outstanding. No repository, branch, release or migration has been created by preparing this worklist.

Work in coherent feature blocks, not one commit per helper or an exhaustive test permutation. Start with the smallest native working implementation. Do not take the old mod as a template. Record meaningful findings and acceptance results. Do not merge or publish until authorised.

## A. Project setup and design gates

- [ ] Create a new independent repository (proposed `pyColdChain2`) and mod identity (display title **Py Cold Chain 2**, internal ID subject to name availability). Do not modify or fork the predecessor.
- [ ] Commit SPEC.md and TODO.md as the sources of product requirements; add concise AGENTS.md defining native-first, deletion-before-abstraction, one scheduler, scope/verification rules, and no version bump or publication without approval.
- [ ] Establish licence, author (`pybren`), supported stable Factorio version, spoiling feature/dependency requirements and primary Full Py/PyHardMode test configurations. Decide whether independent old/new coexistence is supported; no migration in this project scope.
- [ ] Set up minimal standard Factorio entry points and repository layout, a local dev install workflow, packaging validation and focused headless CI. No imported legacy workflows, adapters, fixtures or historical save migration.
- [ ] Make a compact design-decision record for choices not settled in SPEC.md (numeric refrigeration cap/curve, powered handling equipment, recipe progression, pod unlock, power/energy balance, supported quality). Keep explicit provisional values separate from approved constraints.

**Acceptance:** Independent skeleton loads on pinned engine; specification has priority over all code. No obsolete mod-specific files or gameplay systems copied.

## B. Native API feasibility experiments (release-critical)

Run minimal disposable experiments with actual Factorio, not just API documentation. Keep only tests that protect real implementation contracts.

- [ ] Confirm writable native item spoilage deadlines, freshness/quality preservation, spoil transformation and the available inventory/transfer event surface. Check whether any native local spoilage multiplier now exists. Establish how to distinguish arrivals and conservative polling limits.
- [ ] Confirm native electrical consumer/buffer behaviour, power input/maintenance, network accounting, brownouts, recharge and gradual discharge. Compare native entity sources and one EII only where necessary. Prove electricity-only operation, including Aquilo when available.
- [ ] Confirm native pod `item-with-inventory`, stable `LuaItem`/`item_number`, unstackability, quality-adjusted slots, true stack transfer, object cleanup and save/load.
- [ ] **Prove prevention of manual inventory access and payload bypass:** inspect native item flags, GUI/inventory APIs, script-only access, nesting restrictions, alternate transport and supported quality. Do not proceed to a release pod implementation if requirements cannot be enforced.
- [ ] Verify nested versus outer item mass, rocket payload and slot limits, native movement through inserters, belts, chests, wagons, rocket transit and platform cargo. Verify identity and cargo persist across a real in-transit save/reload.
- [ ] Evaluate packer/unpacker building prototypes for mixed arbitrary cargo, separate I/O, electrical charging, physically reserved footprint and native inserter targeting. Choose the smallest correct approach.
- [ ] Resolve stationary refrigeration power semantics and cold law; evaluate native power/limited insulation for inserters, AAI loaders and wagons. Record the chosen behaviour rather than invent another tier ladder.

**Acceptance:** Feasibility results establish a viable cold/pod model and document any genuine engine blocker. If an essential requirement cannot be met, halt the affected path and resolve the design, not a workaround that weakens it.

## C. Minimum preservation engine and local refrigeration

- [ ] Implement a small shared preservation law and native freshness accounting: elapsed time, partial ageing, no rejuvenation, conservative arrival baselines, correct treatment of merges/removals and normal spoil transformations.
- [ ] Audit spoilable items in Base/Full Py/PyHardMode; define eligibility policy for biological spoilage versus nuclear and other intended timed transformations. Keep it small and explicit.
- [ ] Implement one simple event-driven registration/lifecycle mechanism and one bounded due-work scheduler. Start with rotating buckets or equivalent simple work queue; use measured workload/deadlines to justify any added complexity. No per-tick world scans.
- [ ] Build one local refrigerated storage counterpart using native container semantics. Implement the selected electrical cold model, partial-only cold ceiling and native status display. Confirm ordinary chests unchanged.
- [ ] Establish a provisional local-production test scenario and choose a useful refrigeration cold ceiling/curve using measured shelf life and production buffers, not predecessor multipliers.
- [ ] Extend to vanilla logistic storage and PyIndustry roles using final ordinary prototypes. One counterpart per mechanical role; maintain native quality/capacity and logistic semantics.
- [ ] Implement the single Thermal Engineering capability unlock and gates based on ordinary equipment availability. No MK components or fixed multipliers as research.

**Acceptance:** Local storage extends useful life, cannot achieve complete preservation, respects its selected energy model and naturally spoils eligible cargo eventually. Observed arrivals are not retroactively preserved. Native ordinary storage remains unaffected. Focused headless scenarios verify function and workload.

## D. Stationary deep freezing

- [ ] Add one dedicated powered stationary freezer role (Py warehouse counterpart and minimal supported non-Py equivalent). Distinct capability, not replacement tiers for all refrigerated equipment.
- [ ] Implement gradual cold from 0 to −100 and warming on outage using the chosen native electrical model. Verify startup cooling uses more network power than fully cold maintenance, and electrical intake/consumption is physically accounted once.
- [ ] At maximum cold stop eligible ageing for observed cargo; below maximum cold apply the common law. No heat pipes, sensors, ambient-temperature dependencies or native heat reuse.
- [ ] Handle placement, removal, replacement, save/load, ownership and transient power loss without orphan helpers or artificial cold credit.
- [ ] Add Cryogenic Engineering as the distinct deep-freezing capability unlock. Initially use provisional costs justified by actual science prerequisites; no inherited ladder.

**Acceptance:** A normal refrigerator is never a deep freezer. Powered freezer reaches and holds maximum cold with correct network accounting, warms during outages, and recovers gradually; operation is independent of native heating/environmental freezing.

## E. Same-item portable pod and automated machines

- [ ] Implement the single unstackable inventory-bearing pod chosen in B. Use actual native cargo and stable per-item identity; no separate shell, virtual cargo ledger or frozen item variants.
- [ ] Implement the automated packer and unpacker using the smallest viable native building design. Inputs/outputs must be accessible to inserters, physically reserved and lifecycle-safe.
- [ ] Enforce both real nested slot count and total cargo mass. Scale maximum mass in proportion to actual quality-adjusted slots. Reject nested inventory-bearing cargo. Check unsupported qualities against conservative outer weight.
- [ ] Select provisional pod slots, mass and tare from realistic transport examples; size the outer native weight conservatively and verify normal rocket capacity.
- [ ] Implement reliable batch completion under continuous input: full admissible load or bounded partial dispatch. Support maximum quality capacity. No perpetual idle-timer reset or input-capacity limitation that negates quality.
- [ ] Preserve actual stack data through packing/unpacking and partial transfers. Blocked outputs retain pod, cargo and charge. The unpacker returns exactly the same empty pod.
- [ ] Implement the verified no-manual-access/no-payload-bypass method from B. This is mandatory; do not ship without it.

**Acceptance:** An automated round trip moves mixed cargo, respects both capacity constraints, handles backpressure and returns the same reusable item. No energy or freezing claims yet until F passes.

## F. Portable energy and cryogenic operation

- [ ] Attach remaining joules and current journey parameters to the actual pod item identity. Resolve transient stack/inventory handles only when needed; clean up state when item is destroyed.
- [ ] Use native electrical charging at the packer, topping up only missing energy. Capture dispatch-time operating cost and reserve capacity; account preparation/charging once and never create charge from item conversion.
- [ ] Schedule only pods with eligible cargo and usable charge. Account for elapsed ticks; split at depletion. Inactive/empty pods retain unused energy and no ongoing scheduler cost.
- [ ] Account up to the instant of unpacking before moving cargo; stop spending reserve when eligible cargo is gone. Non-spoilable-only cargo requires no preservation energy. Preserve data across save/reload, recharge and reuse.
- [ ] Verify depletion restores native spoilage; no retroactive credit due to packing, transfer, research or reload. Use one shared work scheduler.
- [ ] Unlock the pod, packer and unpacker through Cryogenic Engineering (proposed baseline); ensure all items are craftable in normal supported gameplay.

**Acceptance:** A charged production pod completes an automated native journey including blocked unloading, depletion and reuse, with correct joules and no identity/cargo loss. This is a functional replacement for special transport refrigeration.

## G. Research and balance

- [ ] Measure ordinary refrigerated production and stationary freezer electricity/cooling behaviour in representative Py/PyHard setups. Set refrigeration cap, maintenance demand, cold capacity and cooling/warming times from actual gameplay.
- [ ] Measure longest intended pod journeys (including queueing, train/rocket/platform legs and delivery/handling); select an explicit safety margin. Determine preservation operating cost, charging throughput and baseline reserve from those measurements. Do not reuse the predecessor's battery or duration constants.
- [ ] Implement finite Thermal Efficiency research. Initial accepted planning target: 10 effective levels, 25% proposed cost floor; validate the curve and actual per-level benefit. Apply to all applicable powered preservation, including stationary freezers and dispatch-time pod cost. No research that silently does nothing.
- [ ] Calculate finite Energy Storage cap from journey data and final efficiency; choose meaningful reserve increments. Size charger for maximum admissible top-up. Energy Storage increases reserve, not cold ceiling or an artificial spoilage multiplier.
- [ ] Apply research changes through force-level events/cached capability; handle reversal/ownership appropriately. In-flight pods retain captured dispatch parameters. Confirm frozen cargo benefits from both branches.
- [ ] Establish meaningful recipe costs and prerequisites using final native Base/Py/Space Age technology availability. Validate research stages, material gates and actual recipe unlocks. Do not invent a tiered cooling-component product family.
- [ ] Expose cold level, charge, capacity/payload and research effects clearly to the player, using native UI where practical. No mandatory temperature micromanagement.

**Acceptance:** Every offered research level has a real measurable effect, both capped branches end honestly, and no technology simply grants historical fixed refrigeration multipliers. Gameplay remains useful without compulsory cold-chain use for all products.

## H. Handling and optional integrations

- [ ] Implement one cold-chain inserter per actual supported ordinary class (including long-handed, fast, bulk and stack where available). Preserve mechanical reach/speed/stack semantics. Gate on ordinary availability plus refrigeration capability.
- [ ] Implement the chosen limited refrigerated wagon behaviour; normal train mechanics unchanged and pods remain the long-distance full-preservation solution.
- [ ] Implement AAI loader variants for actual available families and modes, without patching AAI internals or changing throughput/lubricant requirements. No variants for a mode that supplies no native loader.
- [ ] Measure residence time and real freshness benefit of ordinary inserter/loader transfer, not just blocked stacks. If native API cannot support useful normal transfer at viable cost, report the limitation and resolve design rather than blindly increasing polling frequency.
- [ ] Confirm research affects applicable equipment through the selected capability/energy model, not per-equipment MK tiers.
- [ ] Verify actual PyIndustry, Full Py/PyHardMode and Space Age prototypes and progression. No special drone adapter, platform freezer, or platform-only preservation logic.

**Acceptance:** Every supported handling counterpart retains its native job and has demonstrated preservation semantics. Ordinary counterparts unaffected. Optional integrations absent means the mod still loads.

## I. UI and temporary artwork

- [ ] Apply one universal plain snowflake to all player-facing cold-chain item/menu icons and placed facilities, including storage, freezer, inserters, wagon, loaders, pods, packer and unpacker.
- [ ] Use data-stage native overlay/graphics where supported; preserve direction, animation, shadows, quality tint, and upstream artwork. Hidden helpers need no marker.
- [ ] Add clear localisation for roles, cold level, status, reserve, quality/payload and research; avoid misleading MK terminology or false Celsius precision. No bespoke artwork pass or runtime rendering framework.

**Acceptance:** Consistent readable markers and accurate descriptions; no obsolete tier art or gameplay terminology.

## J. Whole-system verification and first release

- [ ] Run one representative complete local-production → pack → charge → transport → save/reload → unload → return/recharge scenario; include a real charged rocket/platform journey if supported. Verify identity, quality, native spoil result, residual energy, legal quality-scaled payload and blocked outputs.
- [ ] Verify representative native engine, Full Py/PyHardMode, Space Age and AAI configurations. Use only tests with distinct behaviour/risks. No Cartesian permutation matrix or inherited historical tests.
- [ ] Benchmark representative small and large factories, high-churn inventories, powered facilities, active/depleted/empty pods, and accelerated simulation where relevant. Report script time, peak work, discovery latency, memory and premature spoilage. Include costs outside slot processing. Compare simplest correct scheduler with any proposed optimisation.
- [ ] Review persistent state and entity lifecycle cleanup, determinism, save/load, multiplayer compatibility and research correctness. Audit all code paths for needless complexity and obsolete state before adding abstractions.
- [ ] Audit release against every requirement in SPEC.md; document polling/engine limitations and confirm no obsolete progression, heat mechanics, drone integration, platform freezer, or migration dependency.
- [ ] Prepare concise README, player-facing instructions, compatibility/support matrix, changelog, mod package and version only when release preparation is authorised. Keep old mod untouched. Verify exact release commit and actual CI results; publish only with explicit approval.

**Acceptance:** Fully working independent mod, not a refactor of the predecessor; measured balance and performance, honest limitations, actual tests passed. No historical save migration as part of this first release.

## Implementation rules

- Use the new specification as authority; old source can be evidence, not design. Never reintroduce a rejected feature to satisfy an old test.
- Keep work focused on cohesive blocks. Prefer native engine mechanisms and deletion over new scaffolding. Add modules only when they represent a real responsibility.
- Record what passed, failed, was skipped or could not run. Do not claim optimal performance without measurement. Do not use personal save games as CI fixtures.
- Where an essential API requirement is impossible or a material product decision is unconfirmed, record the evidence and resolve it explicitly before implementation of that feature. No silent substitution of old mechanics.
