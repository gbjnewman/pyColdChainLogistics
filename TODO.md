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
- [x] Define required support: vanilla Factorio with spoilage, vanilla Space Age, Full Py, PyHardMode and Pyanodons-supported Space Age configurations; AAI Loaders are optional. Quality is optional, with normal-quality-only operation when absent. Vanilla support is required for later migration.
- [x] Retain the existing `info.json` requirements: `base >= 2.1.25`, `spoiling_required`, and optional dependencies for Quality, Space Age, other expansion mods, Py gameplay modules, PyHardMode, Py post-processing and AAI Loaders. No additional mandatory feature flags or mod dependencies are needed.
- [x] Establish basic loading compatibility for vanilla with spoilage and without Quality, vanilla Space Age, Full Py and PyHardMode (both with and without Quality). All six configurations passed on Factorio 2.1.25 in PR #162 ([CI run #50849524010](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/50849524010)). Pyanodons-supported Space Age bridge compatibility and full gameplay compatibility are deferred to Block K.
- [x] Create minimal Factorio skeleton, packaging validation, local dev installation instructions and focused headless CI configuration from the repository template.
- [x] Observe passing packaging and pinned headless fresh-map smoke checks (PR #147); this is not a Py compatibility or pod feasibility test.
- [x] Maintain repository-wide working instructions in AGENTS.md, with product design and migration scope governed by SPEC.md.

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
- [ ] Define exact full-load recipe quantities for each cargo type and pod quality from the agreed slot budget multiplied by native cargo stack size. Higher pod quality increases the full load through its slot budget; the resulting weight follows directly from that recipe.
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

- [ ] Implement the simplest shared continuous preservation law.
- [ ] Implement elapsed-time freshness accounting without rejuvenation or retroactive credit.
- [ ] Implement one bounded scheduler; no per-tick world/inventory scans.
- [ ] Implement the Refrigerated Shed and Refrigerated Storehouse counterparts from SPEC.md §7 using native/Py storage semantics.
- [ ] Implement electricity-only gradual cooling/warming with a cold ceiling below deep freezing.
- [ ] Measure production buffers and shelf life; choose refrigeration curve from gameplay, not inherited multipliers.
- [ ] Keep this recipe block limited to basic PyIndustry shed/storehouse; no deposit or logistic-role variants unless separately approved.
- [ ] Implement Thermal Engineering with the Automation-only science gate and ingredient prerequisites specified in SPEC.md §7.

**Acceptance:** Useful local preservation, no complete freezing, correct power behaviour and no changes to ordinary equipment.

## E. Stationary deep freezing

- [ ] Add one dedicated powered freezer warehouse role using an appropriate Py warehouse.
- [ ] Implement 0 to −100 cold, gradual cooling, maintenance and warming during power loss.
- [ ] Implement the same powered deep-freezing behaviour for the Packer and Unpacker.
- [ ] Freeze eligible perishable items in both machines' input and output inventories, including partial Packer loads and unpacked Unpacker output waiting for collection.
- [ ] Apply freshness accounting to filled-pod cargo manifests while pods are inside either machine; do not consume pod reserve there.
- [ ] Verify network draw and energy accounting; machine freezing and pod charging must not be double-counted.
- [ ] Stop eligible ageing at maximum cold; use the common law below maximum.
- [ ] No heat pipes, heat networks, environmental dependencies or platform freezer.
- [ ] Add Cryogenic Engineering as the distinct capability unlock using Automation Science + Py Science Pack 1; this makes the first pod available at early Py1 (SPEC.md §5).

**Acceptance:** Stationary freezer, Packer and Unpacker provide complete preservation using electricity alone while powered.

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
- [ ] Set each filled-pod prototype's fixed native `weight` to `empty_pod.weight + (full_load_quantity * cargo.weight)`. The full-load quantity is already defined by the quality slot budget multiplied by native cargo stack size. Set it once during data-stage generation; do not store it in tags or calculate it at runtime. Do not create a separate weight progression or reproduce Factorio's automatic/aggregate weight calculations.
- [ ] Verify that the effective native weights of the empty pod and eligible cargo prototypes are available to the data-stage generator. If any are implicit and unavailable at that stage, stop and establish the smallest correct source for those values rather than reimplementing Factorio's weight algorithm.
- [ ] Verify that each generated filled-pod prototype has exactly the empty-shell-plus-full-load weight and that rocket cargo `max_weight` enforces it.
- [ ] Generate a packing/unpacking recipe pair for each eligible cargo type and supported pod quality once cargo eligibility and full-load quantities are established.
- [ ] Ensure each recipe contains one cargo type and one cargo quality.
- [ ] Ensure packer never mixes cargo types or emits partial pods.
- [ ] Ensure mixed input inventories cannot make it consume the wrong cargo or deadlock indefinitely.
- [ ] Capture the single cargo quality and native averaged `spoil_percent` before packing and store them in filled-item tags.
- [ ] Preserve pod quality, logical pod serial and energy through conversion.
- [ ] Ensure blocked outputs retain cargo, metadata and energy.
- [ ] Restore cargo and return the same logical empty pod on unpack.

**Acceptance:** No filled pod exceeds the dynamically derived half-Steel-Chest ceiling. Each recipe is one complete load of one item type at one pod quality. Higher pod quality receives a proportionally larger slot budget up to the ceiling; cargo quantity uses native stack size. Each filled-pod prototype's static weight equals the empty pod's weight plus the exact cargo quantity multiplied by the cargo prototype's weight, and rocket cargo enforces it natively. No underfilled, mixed or manually opened pod.

## H. Pod energy and research

- [ ] Measure baseline active pod preservation power (P_0) for a full load.
- [ ] Set base reserve to (E_0=P_0\times600) joules: 10 minutes at 60 UPS.
- [ ] Implement finite Thermal Efficiency: 10 levels ending at 25% of baseline draw, with the exact staged science gates in SPEC.md §5; measure every level.
- [ ] Implement finite Energy Storage: five levels, +20% base reserve each, ending at 2×, with the exact staged science gates in SPEC.md §5.
- [ ] Verify target durations: 10 min base, 40 min maximum efficiency, 20 min maximum storage, 80 min both capped.
- [ ] Account for load-dependent power demand if measurements show it matters.
- [ ] Both Packer and Unpacker charge pods from their own electrical supply; top up only missing joules.
- [ ] A pod below maximum charge recharges inside either machine; a fully charged pod remains full.
- [ ] Never consume a pod's onboard reserve while it is inside the Packer or Unpacker. Machine power loss stops charging but does not drain the pod.
- [ ] While a pod is inside either machine, machine freezing preserves its cargo; do not also run pod-energy preservation or double-count energy.
- [ ] Outside these machines, preserve cargo while pod energy remains; resume native ageing at depletion.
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
- Ask when an essential requirement is impossible or materially ambiguous.
- Report actual tests, failures, skips and limitations.
- Migration is forbidden until Block K is complete.
- Do not merge, publish or change Mod Portal settings without explicit approval.
