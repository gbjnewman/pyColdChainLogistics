# Py Cold Chain Logistics 2.0.0 — implementation worklist

**Authority:** [SPEC.md](SPEC.md)  
**Identity:** Existing `pyColdChainLogistics` Mod Portal listing and internal ID.  
**Version target:** 2.0.0 (current released line: 1.4.1).  
**Status:** Pod API feasibility, equipment prototypes and recipes, and dynamic half-Steel-Chest capacity progression established; powered preservation, cargo recipe generation, pod energy/research and full Py/PyHardMode verification remain pending.

Work in cohesive blocks. The new specification is authoritative. Do not use the old implementation as a template. The old perishable eligibility policy is the approved data reuse. Do not implement old-save migration until the new 2.0.0 system is complete and verified.

## A. Project identity and minimal skeleton

- [x] Preserve internal mod name, Mod Portal listing, display identity and author credits.
- [x] Set redesigned release target to 2.0.0. Do not create a second mod ID, listing or repository.
- [x] Establish Factorio 2.1.25 as the initial minimum; feasibility lab verified core API contracts.
- [ ] Establish supported configurations: Full Py, PyHardMode, Pyanodons-supported Space Age and optional AAI Loaders.
- [x] Add optional load-order dependencies for current Py gameplay modules, PyHardMode, Pyanodons post-processing, AAI Loaders and Space Age. Actual Full Py/PyHM runtime compatibility audit remains pending.
- [x] Create minimal Factorio skeleton, packaging validation, local dev installation instructions and focused headless CI configuration from the repository template.
- [x] Observe passing packaging and pinned headless fresh-map smoke checks (PR #147); this is not a Py compatibility or pod feasibility test.
- [x] Keep AGENTS.md aligned with the new specification and deferred-migration rule.

**Acceptance:** Same mod identity loads as a minimal 2.0.0 development package. No obsolete gameplay or migration scaffolding copied.

## B. Recipe-pod and API feasibility — first critical gate

Use minimal disposable headless experiments. Do not build the full pod system until these contracts are proven.

- [x] Prototype an empty unstackable `item-with-tags` pod and a cargo-specific filled `item-with-tags` variant in the standalone feasibility lab.
- [x] Run the standalone `tests/pod-feasibility` lab on the minimum supported Factorio version (Factorio 2.1.25); CI run [#50624748650](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50624748650) records the `[POD-FEASIBILITY]` results.
- [ ] Verify nested tags through inventory transfer, belts/inserters, cargo wagons, rocket cargo, platform hubs and save/load.
- [x] Verify cargo quality/freshness reconstruction and native spoil-result equivalence in the standalone lab.
- [x] Observe `RecipeCraftedEvent` timing, pre-craft input snapshot availability and output-tag mutation in the Factorio 2.1.25 feasibility lab. The event fires after consumption; a pre-craft `on_tick` snapshot is available and output tags are writable.
- [x] Verify Factorio uses each item's fixed prototype `weight` for inventory accounting and enforces rocket cargo `max_weight` (distinct fixed-weight test prototypes; Factorio 2.1.25, CI run [#50624748650](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50624748650)).
- [ ] Verify production filled-pod prototypes are enforced by rocket cargo `max_weight` once those prototypes are generated. Platform hub inventory has no exposed cargo max-weight limit.
- [ ] Once prototype/recipe generation exists, count filled prototypes and recipes per eligible cargo and pod quality; measure data-stage load and recipe UI impact.
- [ ] Prove tags retain pod serial, cargo manifest, quality/freshness batches and energy through belts, inserters, chests, trains, rockets, platform logistics and save/load.
- [ ] Prove a full-load recipe creates the filled variant and a reverse recipe restores cargo and the empty pod.
- [x] Test `RecipePrototype::raise_on_crafted` and `RecipeCraftedEvent` on Factorio 2.1.25. Establish event timing and output mutation.
- [x] Prove a pre-craft snapshot captures the recipe's cargo quality and freshness before consumption. The crafting event itself does not provide consumed ingredient stacks.
- [x] Prove script-controlled conversion in the standalone lab; choose it over relying on a pre-craft snapshot race.
- [x] Prove script-controlled unpacking reconstructs the single cargo quality and freshness value after Factorio-native same-quality stack merging.
- [x] Prove an `ItemStackDefinition` restored with the same cargo quality and `spoil_percent` produces the same native spoil result.
- [ ] Prove one cargo type and one cargo quality per pod, with Factorio-native freshness averaging when compatible stacks merge; verify exact full load and no partial output.
- [ ] Define exact full-load recipe quantities for each cargo type and pod quality, and how higher pod quality improves both available cargo space and permitted load. Do not use physical dimensions or introduce custom weight calculations.
- [ ] Prove sealed pods have no manual inventory access or alternate payload bypass.
- [x] Prove script-controlled empty/filled conversion preserves pod serial, quality and remaining energy.
- [ ] If any essential requirement cannot be enforced, stop and report the engine limitation.

**Acceptance:** Minimal pack/unpack preserves cargo and energy, and Factorio enforces each filled prototype's fixed weight in rocket cargo. No full pod implementation before this gate passes.

## C. Perishable eligibility and Py audit

- [x] Implement the shared eligibility predicate: positive spoil timer by default, excluding the `py-nuclear` subgroup.
- [x] Apply the conditional Py Alternative Energy exclusions: `redhot-coke`, `time-crystal`, `charged-auog` and `charged-dingrit`.
- [x] Add a data-stage audit that enumerates eligible and excluded prototypes after optional Py modules load, including spoil result.
- [x] Add a runtime audit of quality-specific spoil timers.
- [x] Restrict pod progression to the five player-facing qualities; exclude Factorio's internal `quality-unknown` prototype.
- [ ] Run the current Full Py/PyHardMode spoilage eligibility audit and review the results against the approved cargo list.
- [ ] Change exclusions only for a documented prototype-level reason.
- [ ] Reuse this same predicate in recipe generation and runtime preservation.

**Acceptance:** Intentional timed transformations remain unaffected and every generated recipe references a valid eligible prototype.

## D. Local refrigeration

- [x] Implement the shared continuous preservation law and elapsed-time freshness accounting.
- [x] Implement bounded preservation scheduling without per-tick world scans.
- [x] Implement the Refrigerated Shed and Refrigerated Storehouse counterparts from SPEC.md §7 using their native/Py storage semantics.
- [x] Implement electricity-only gradual cooling and warming, with a cold ceiling below deep freezing.
- [ ] Measure production buffers and shelf life; tune the refrigeration curve from Full Py/PyHardMode gameplay rather than inherited multipliers.
- [ ] Expose the current cold level to players in the agreed 0 to −100 representation using a lightweight status/tooltip presentation.
- [x] Keep this recipe block limited to the basic PyIndustry shed/storehouse; no deposit or logistic-role variants.
- [x] Implement Thermal Engineering with the Automation-only science gate and ingredient prerequisites specified in SPEC.md §7.

**Acceptance:** Local refrigeration preserves eligible perishables proportionally to the achieved cold level, never becomes deep freezing, and uses electricity alone. Initial power/time values remain provisional until measured in gameplay.


## E. Stationary deep freezing

- [x] Add the dedicated powered Freezer Warehouse role using the appropriate Py warehouse.
- [x] Implement the 0 to −100 cold state, gradual cooling, maintenance draw and warming during power loss.
- [x] Implement the same powered deep-freezing behaviour for the Packer and Unpacker.
- [x] Freeze eligible perishable items in both machines' input and output inventories, including partial Packer loads and unpacked Unpacker output waiting for collection.
- [x] Apply freshness accounting to filled-pod cargo manifests while pods are inside either machine; do not consume pod reserve there.
- [x] Charge underfilled pods inside either machine; fully charged pods remain full and draw no charging load.
- [x] Require a full pod reserve before packing/unpacking completes, so outputs leave the machine fully charged.
- [x] Use actual Factorio secondary-demand satisfaction for cooling and charging; charge energy and electrical draw use the same supplied-power fraction.
- [x] Stop eligible ageing at maximum cold; use the common preservation law below maximum.
- [x] No heat pipes, heat networks, environmental dependencies or platform freezer.
- [x] Add Cryogenic Engineering as the distinct capability unlock using Automation Science + Py Science Pack 1; this makes the first pod available at early Py1 (SPEC.md §5).

**Acceptance:** Stationary freezer, Packer and Unpacker provide powered preservation using electricity alone. Pods do not consume onboard reserve while inside either machine. Initial power and timing values remain provisional pending gameplay measurement.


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

- [x] Set the absolute pod capacity ceiling to half the effective Steel Chest inventory size: `M = floor(S / 2)`, where `S` is the final loaded `steel-chest` prototype's `inventory_size`.
- [x] Define capacity in inventory stack slots, not dimensions or weight; resolve the final prototype value after loaded mods/settings rather than hardcoding configuration-specific values.
- [x] Set the five pod-quality slot budgets proportionally: normal/uncommon/rare/epic/legendary use `ceil(M × rank / 5)` for ranks 1–5. This yields 5/10/15/20/24 slots for standard Full Py and 2/4/6/8/10 for PyHardMode.
- [ ] Define the exact full-load recipe quantity for each cargo type and pod quality: allocated slot budget multiplied by that cargo prototype's native `stack_size`.
- [ ] Assign each filled-pod prototype a separate fixed native `weight` property in its prototype definition. Do not derive it from slot capacity or cargo quantity, calculate it at runtime, store it in tags or reproduce Factorio's weight calculations.
- [ ] Verify that rocket cargo `max_weight` enforces each production filled-pod prototype's assigned `weight`.
- [ ] Generate a packing/unpacking recipe pair for each eligible cargo type and supported pod quality once cargo eligibility and full-load quantities are established.
- [ ] Ensure each recipe contains one cargo type and one cargo quality.
- [ ] Ensure packer never mixes cargo types or emits partial pods.
- [ ] Ensure mixed input inventories cannot make it consume the wrong cargo or deadlock indefinitely.
- [ ] Capture the single cargo quality and native averaged `spoil_percent` before packing and store them in filled-item tags.
- [ ] Preserve pod quality, logical pod serial and energy through conversion.
- [ ] Ensure blocked outputs retain cargo, metadata and energy.
- [ ] Restore cargo and return the same logical empty pod on unpack.

**Acceptance:** No filled pod exceeds the dynamically derived half-Steel-Chest ceiling. Each recipe is one complete load of one item type at one pod quality. Higher pod quality receives a proportionally larger slot budget up to the ceiling; cargo quantity uses native stack size. Each filled-pod prototype has a separate fixed native weight enforced by rocket cargo. No underfilled, mixed or manually opened pod.

## H. Pod energy and research

- [ ] Measure baseline active pod preservation power (P_0) for a full load.
- [ ] Set base reserve to (E_0=P_0\times600) joules: 10 minutes at 60 UPS; replace the provisional 200 W baseline only after measurement.
- [ ] Implement finite Thermal Efficiency: 10 levels ending at 25% of baseline draw, with the exact staged science gates in SPEC.md §5; measure every level.
- [ ] Implement finite Energy Storage: five levels, +20% base reserve each, ending at 2×, with the exact staged science gates in SPEC.md §5.
- [ ] Verify target durations: 10 min base, 40 min maximum efficiency, 20 min maximum storage, 80 min both capped.
- [ ] Account for load-dependent power demand if measurements show it matters.
- [x] Both Packer and Unpacker charge pods from their own electrical supply; top up only missing joules.
- [x] A pod below maximum charge recharges inside either machine; a fully charged pod remains full.
- [x] Never consume a pod's onboard reserve while it is inside the Packer or Unpacker. Machine power loss stops charging but does not drain the pod.
- [x] While a pod is inside either machine, machine freezing preserves its cargo; do not also run pod-energy preservation or double-count energy.
- [x] Outside these machines, preserve cargo while pod energy remains; resume native ageing at depletion.
- [x] Preserve residual energy on unpack/return; empty pods do not consume reserve.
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
- [ ] Show stationary cold level and status.
- [ ] Show filled pod cargo type, quantity and charge.
- [ ] Show accurate research effects; no MK terminology or false Celsius precision.
- [ ] Localise equipment, recipes, status, tooltips and errors.

**Acceptance:** Consistent markers and accurate player information.

## K. Integrated verification and release preparation

- [ ] Verify production → refrigeration → full-load pack → charge → belt/train/rocket/platform transit → save/load → unpack → return/recharge.
- [ ] Verify cargo type/count, quality/freshness, native spoil result, pod serial, residual energy and rocket weight.
- [ ] Test blocked outputs, insufficient power, depletion, mixed inputs and item destruction.
- [ ] Verify Packer/Unpacker deep-freeze partial inputs and waiting outputs, including filled-pod cargo freshness.
- [ ] Verify both machines recharge undercharged pods, keep full pods full, never drain pod reserve while stored, and handle power loss without double-counting.
- [ ] Test representative Full Py, PyHardMode, supported Space Age and optional AAI configurations.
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
- Ask when an essential requirement is impossible or materially ambiguous.
- Report actual tests, failures, skips and limitations.
- Migration is forbidden until Block K is complete.
- Do not merge, publish or change Mod Portal settings without explicit approval.
