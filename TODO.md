# TODO

## Priority 0 — Repository structural reorganisation (do this first)

**Status:** Implemented and verified on the reorganisation branch. See [PR #54](https://github.com/gbjnewman/pyColdChainLogistics/pull/54).
**Priority:** This is the first implementation work. Complete all six blocks and their acceptance criteria before starting any other unchecked repository-audit task or Transport Drones compatibility implementation. Existing completed work remains completed; do not discard or rewrite the backlog.

**Objective:** Establish clear boundaries between Factorio data-stage code, shared definitions, runtime code, compatibility integrations, tests, test fixtures and developer tooling. This is a moderate structural reorganisation, not a rewrite.

**Constraints**
- Keep Factorio-required entry points and conventional directories at the repository root: `info.json`, `settings.lua`, `data.lua`, `data-final-fixes.lua`, `control.lua`, `locale/` and `migrations/`.
- Do not rename existing Factorio prototype, item, recipe, technology, setting or migration IDs as part of this work. In particular, retain legacy IDs such as `refrigerater` and `fridge-space-plantform-capacity`; any future ID migration requires a separate compatibility decision.
- Do not change gameplay behaviour, preservation rates, recipe balance, technology progression, save data or runtime semantics.
- Do not rewrite the scheduler or executor, introduce a framework/module registry, or split files into tiny modules merely to reduce line counts.
- Preserve all current functionality and test coverage. Update every Lua require, Python path, Factorio configuration, workflow, documentation link and release-packaging rule affected by a move or rename.
- Use generated test worlds and the existing CI matrix. Do not use the maintainer's personal save.

**Target directory responsibilities**
- `shared/`: definitions and helpers intentionally used by more than one Factorio execution stage.
- `prototypes/`: data-stage prototype construction and generation.
- `compatibility/`: adaptations for other mods and legacy installations only.
- `script/`: runtime-only logic.
- `tests/`: Factorio Test modules and test helpers, not standalone fixture mods.
- `test-configs/`: test configuration profiles and scenario scripts.
- `test-fixtures/`: standalone fixture mods used by automated tests.
- `scripts/`: developer and CI tooling.
- `.github/`: GitHub-specific configuration and workflows.
- `docs/`: project and integration documentation.

### Block 1 — Correct the directory boundaries

- [x] Create `shared/` and move the cross-stage thermal definitions from `script/thermal.lua` to `shared/thermal.lua`. Update both data-stage and runtime imports; verify the module remains valid in every stage that loads it.
- [x] Create `prototypes/` and move `compatibility/thermal-prototypes.lua` to `prototypes/thermal.lua`. It generates this mod's thermal equipment; it is not an external compatibility adapter.
- [x] Keep `compatibility/` for actual integrations. Retain the Pyanodons progression and legacy research compatibility modules there, with naming cleanup deferred to Block 5.
- [x] Move `.github/factorio-dev.code-workspace` to the repository root as `factorio-dev.code-workspace`. Update its relative paths and verify the workspace opens correctly.
- [x] Keep `data.lua` and `data-final-fixes.lua` as root Factorio entry points. Preserve the required data-stage ordering, including late prototype generation and compatibility adjustments.

**Completion:** data-stage, runtime and shared modules have explicit homes; all stages load the correct shared definitions; the workspace works; no gameplay or prototype identity changes.

### Block 2 — Separate test suites, configurations and fixture mods

- [x] Create `test-fixtures/` and move the standalone AAI probe mod from `tests/aai-probe/` to `test-fixtures/aai-probe/`.
- [x] Move `test-configs/py-decay-fixture/` to `test-fixtures/py-decay/` and `test-configs/release-upgrade-fixture/` to `test-fixtures/release-upgrade/`.
- [x] Keep actual Factorio Test modules under `tests/`; keep test profiles under `test-configs/`; keep standalone fixture mods under `test-fixtures/`.
- [x] Organise test profiles consistently. Rename `pyhard` to `pyhardmode` and assess/rename `py` to `full-py` if this can be done without ambiguity. Update every workflow, script, README reference and local command.
- [x] Move AAI validation and thermal benchmark scenario scripts into `test-configs/scenarios/`, keeping executable developer tooling in `scripts/` only where it is genuinely shared CI/developer tooling.
- [x] Update `scripts/release.py` and release-package checks so no standalone test fixture can enter the published ZIP. Explicitly inspect the treatment of test support files rather than silently changing otherwise intended package contents.
- [x] Update CI paths, fixture mod dependencies, test commands and generated-world setup to use the new locations.

**Completion:** every test file has one clear role; all configurations still run; all three fixture mods work from their new locations; fixture mods are excluded from release archives.

### Block 3 — Split data-stage prototype construction

- [x] Turn root `data.lua` into a small Factorio entry point that loads the prototype modules in a deliberate, documented order.
- [x] Extract `prototypes/helpers.lua` for genuinely shared prototype-generation helpers.
- [x] Extract `prototypes/storage.lua` for refrigerators, logistic storage, warehouses, power proxies and platform storage prototypes.
- [x] Extract `prototypes/inserters.lua` for preservation inserter prototypes.
- [x] Extract `prototypes/recipes.lua` for recipe definitions.
- [x] Extract `prototypes/technologies.lua` for technology definitions.
- [x] Place generated thermal tier variants in `prototypes/thermal.lua` (moved in Block 1). Keep each module focused; do not create wrappers that merely forward one function.
- [x] Preserve prototype registration dependencies and the boundary between `data.lua` and `data-final-fixes.lua`. Keep final-prototype compatibility adjustments in the appropriate late stage.
- [x] Run prototype audits for base Factorio, Space Age, standalone PyIndustry, Full Py, PyHardMode and the supported AAI configurations.

**Completion:** root data-stage entry points remain valid; prototype definitions are separated by responsibility; every supported configuration produces the same intended prototypes, recipes, technologies, capacities and graphics as before.

### Block 4 — Split and organise the preservation test suite

- [x] Split the large `tests/preservation.lua` suite into focused modules under `tests/preservation/`, using responsibility-based boundaries such as `inventory.lua`, `thermal.lua`, `logistics.lua`, `platforms.lua` and `scheduler.lua`.
- [x] Extract only genuinely shared fixture/setup functions into `tests/support/`; avoid building a generic test framework.
- [x] Keep the top-level Factorio Test registration and configuration-specific suite selection straightforward.
- [x] Retain every existing named regression and its assertions. Record the before/after test inventory and prove no test was lost, weakened, skipped or silently omitted.
- [x] Standardise Lua source filenames on kebab-case, including `tests/py_decay.lua` to `tests/py-decay.lua` and `tests/thermal_research.lua` to `tests/thermal-research.lua`; update all `require` paths.

**Completion:** the same regression coverage runs from focused test modules, with no reduction in assertions or supported test configurations.

### Block 5 — Consistent internal naming, assets and documentation

- [x] Rename `TODO.txt` to `TODO.md` and update every repository link, handoff reference, workflow and script that reads it. Keep the existing task history and status intact.
- [x] Use kebab-case for Lua filenames and snake_case for Python filenames. Review all internal module names for consistency.
- [x] Rename ambiguous runtime modules only after confirming their actual responsibilities: assess `script/cold.lua` for `script/thermal-state.lua` and `script/legacy.lua` for `script/legacy-recipe-access.lua`. Update all imports and document any name that is intentionally retained.
- [x] Rename compatibility modules to describe their purpose consistently, including `compatibility/py-progression.lua` and `compatibility/retire-legacy-research.lua`, and update imports.
- [x] Rename the graphics directory `graphics/icon/` to `graphics/icons/` and update all references.
- [x] Review private graphics filenames for spelling and descriptive accuracy, including `refrigerater.png`, `hr-refrigerater.png`, `hr-refrigerater-shadow.png` and the `large-chest-*` assets. Correct filenames only with all references updated; do not rename prototype IDs or public-facing identifiers.
- [x] Retain Factorio-compatible filenames such as `changelog.txt` and `LICENSE.txt`.
- [x] Update README, TODO, handoff documents and developer instructions to describe the resulting structure in concise, human-oriented language.

**Completion:** internal filenames and paths are consistent; all references resolve; Factorio-persisted identifiers and compatibility-sensitive names remain unchanged.

### Block 6 — Full structural and behavioural verification

- [x] Search the entire repository for every old and new path, module name and fixture name. Confirm there are no stale imports, workflow paths, documentation links or release-script exclusions.
- [x] Validate Factorio stage loading and module availability, including shared modules loaded from both data stage and runtime.
- [x] Run the complete existing regression matrix: base game, Space Age, standalone PyIndustry, Full Py, PyHardMode and all supported AAI configurations, plus historical save-upgrade/reload fixtures.
- [x] Run prototype audits, test-result validation, release archive checks and any relevant static checks after the final move/rename.
- [x] Compare the final release archive contents with the pre-reorganisation baseline. Confirm no test fixture or unintended developer-only file is included and all required runtime assets/files remain present.
- [x] Verify all existing Factorio prototype IDs, item/recipe/technology IDs, setting names, migration behaviour and saved-state semantics are unchanged.
- [x] Confirm no runtime performance regression has been introduced. Structural moves alone must not add tick handlers, scans, lookups or work.
- [x] Update the repository documentation and this TODO with exact test configurations, commands, CI runs, commit and any remaining limitations.

**Completion:** the complete test matrix passes; release contents are correct; no behaviour, save compatibility, identifiers, test coverage or runtime performance has regressed.

### Runtime decomposition review — assess, do not pre-emptively rewrite

- [x] After the structural work, review `control.lua` and `script/executor.lua` for cohesive responsibilities that genuinely warrant extraction. The executor currently combines inventory processing, rate history, platform ranges, inserters/loaders, warehouse power and probes; control.lua combines event handling, tracking, migrations and lifecycle setup.
- [x] Identify concrete coupling, ownership and testability problems before proposing module boundaries. Keep `script/scheduler.lua` cohesive unless evidence shows a specific problem.
- [x] Do not split these files as part of the directory moves merely because they are large. Any runtime decomposition must be a separately reviewed change with unchanged behaviour and focused regression coverage.

**Overall acceptance criteria**
- [x] All six blocks are complete and verified.
- [x] Every directory has a clear responsibility and Factorio entry points remain where the game expects them.
- [x] No test fixture is included in the release ZIP.
- [x] All existing tests and assertions are retained and pass.
- [x] No prototype IDs, setting IDs, recipe/technology IDs, save migrations or gameplay mechanics have changed.
- [x] Documentation, workflows, test configuration and release packaging agree with the new structure.
- [x] No runtime performance regression is introduced.

### Verification evidence

- Baseline: [00c8ea48](docs/baselines/00c8ea48.md). The eleven Factorio 2.1.25 prototype dumps match after substituting the renamed graphics paths. The VS Code workspace opened both documented folders.
- The candidate package contains 60 files. All original members are accounted for except the five AAI probe files. The graphics, locales and migrations are byte-identical. The existing test suites and support modules remain in the package.
- Local Python checks used `python -B -m unittest discover -s scripts -p "test_*.py" -v`. All ten passed. Both Py decay scenarios passed with a generated seed of 12345. The stationary inserter fixture preserves the original expiry checks and additionally requires scheduler observation.
- CI on `971470b2703ab9cd5702d5099c7f4f5a5f34c416` passed base (4), Space Age (30) and standalone PyIndustry (4) via Factorio Test, Full Py and PyHardMode via native dumps and decay runs, and 15 generated historical seed, upgrade and reload cases. The reported test paths and nine deterministic benchmark reports match the baseline. See [Factorio Tests](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48333234313).
- The six AAI modes and profiles passed the existing probe checks, including the five additional Space Age validation scenarios. See [AAI Loader Compatibility](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48333234319). The exact workflow commands are in `.github/workflows/test.yml` and `.github/workflows/aai-compatibility.yml`. See the [PR checks](https://github.com/gbjnewman/pyColdChainLogistics/pull/54/checks) for the current head.
- Runtime review found that tracking, queue updates and save migration share lifecycle state in `control.lua`. Inventory visits share timing, cache invalidation and slot accounting in `script/executor.lua`. The current tests cover these paths together. Neither review exposed a boundary that warrants extraction in this reorganisation.

**Sequencing rule:** do not begin the remaining repository-audit work below or the Transport Drones implementation plan until this Priority 0 reorganisation is complete. The Transport Drones research already completed may be retained; its first implementation block is deferred until this gate passes.

## Release 1.3.0 — complete refrigerated storage coverage

Player testing on an established PyHardMode save found missing equipment after Refrigeration Mk1 research.

- [x] **Complete ordinary logistic chest coverage.** Added Storage and Active provider chests to all three passive Mk tiers with four cooling units per tier.
- [x] **Add all basic PyIndustry storage sizes.** Mk1–Mk3 Shed, Storehouse, Warehouse and Deposit use the existing ordinary recipe gate and scheduler. Upstream PyIndustry 3.1.6 defines the four basic sizes at 75/150/450/800 slots with respective basic recipe steel costs of 20/40/60/80. Cooling costs follow that relative construction cost (8/16/24/32 units), keeping the existing 24-unit warehouse cost and not reducing costs based on PyHardMode capacity reductions. Capacities and mechanical properties come from the final loaded prototypes.
- [x] **Extend all PyIndustry logistic storage counterparts.** All five logistic roles of each size support Mk1–Mk3, using the same cooling-unit cost as the equivalent ordinary size. The underlying logistic building is itself a recipe ingredient, so its own logistics hardware and research remain required. No new powered Freezing variants.
- [x] **Validate the expanded storage matrix in automated tests.** Added final-prototype assertions for the complete explicit matrix, inherited capacity, role/request fields, recipes, icons and research gates; placed-entity tests cover quality, working logistic requests and bounded scheduler ranges. Research tests exercise both unlock orders for the entire matrix; historical upgrade tests include the published 1.2.0 source with already-earned Mk1/Mk2. Full Py/PyHardMode decay cases include the new storage sizes and representative logistic roles and tail chunks. Base and Space Age local prototype, native research/placement and actual 1.2.0 save upgrade/reload checks passed; Space Age tail-slot recovery passed at all three tiers for both new chest types. All five pinned regression configurations, historical save upgrades, six AAI configurations and candidate packaging passed before PR #28 and again after PR #29. Real-factory smoke testing remains separate. Documentation and the live listing were updated for 1.3.0.

## Gameplay balance and release readiness

- [x] **Review the actual storage-family costs.** The loaded PyHardMode prototypes have 20/40/80/120/160 normal-quality slots for the chest/shed/storehouse/warehouse/deposit. The 4/8/16/24/32 cooling-unit cost is exactly one unit per five slots in every case, independent of logistic role. Full Py has 48/75/150/450/800 slots and retains the ordinary larger buildings' economies of scale. Retain those costs; changing them based on ordinary Full Py capacities would disrupt the consistent PyHard balance.
- [x] **Audit actual research quantities and material costs.** The existing pinned-prototype report prints the exact thermal science costs, same-stage finite visible technology medians, nearby equipment research, per-batch cooling unit inputs and final storage capacities. The pre-adjustment Full Py/PyHardMode cycle medians were 90/225/900/1500 and 90/330/650/1300 respectively. Mk2 (100) and Mk3 (200) fell below every same-stage peer in both packs. Set Full Py/PyHardMode cycles to 50/160/450/1500 and time per cycle to 45/60/90/120 seconds, retaining the early warehouse-sized Mk1 and existing Freezing count but matching the lower end of Py's actual later research. Adopt the ordinary Py-stage pack ratios (Mk1 adds the second automation pack per cycle), without adding research prerequisites or changing non-full-Py costs. Keep the Py1/logistic/Py2/Py3 gates and cumulative recipe chain; research access and actual materials are checked against the final prototype tree. Stage comparators inform balance but do not establish the cost of building an entire Py production chain.
- [x] **Measure useful preservation in a controlled route.** Existing native four-item decay and powered freezer tests measure actual spoilage and cold/rewarming cycles in both modpacks. The route test now measures remaining freshness after 10 seconds warm plus 60 seconds refrigerated, then verifies ordinary decay resumes after transfer out. PyHardMode returned 468/826/1002 ticks of useful acetaldehyde life from Mk1/Mk2/Mk3 (7.8/13.8/16.7 seconds); higher tiers are useful without removing ordinary transport decay. Retain 5/10/20x. It is a scripted dwell scenario, not a measurement of player belt/train transit or a whole factory.
- [x] **Validate release readiness with generated test worlds only.** All five pinned Factorio configurations, 37 standard regression tests, 15 historical-release upgrade/reload scenarios, six AAI configurations and candidate packaging passed on PR #30. No personal save is needed or used for the current release. Whole-factory gameplay balance, practical player routes and overall UPS remain unmeasured; revisit balance only when independent evidence identifies a problem. These are limitations, not release gates.

## Optional AAI Loaders compatibility

- [x] **Implement refrigerated AAI loader variants.** The optional dependency is AAI Loaders 0.3.0+. The authenticated test runner verified the official 0.3.0 package checksum and actual AAI runtime naming contract. Generate Mk1–Mk3 for the final ordinary loader prototypes rather than making new mechanical speed tiers. Clone each final loader, item and existing lubricant companion tank; keep ordinary speed, filter count, stacking properties and AAI behavior. Mk1 uses the ordinary loader; subsequent recipes use the previous variant and tier cooling units (2 for 15 items/s, one more per additional 15 items/s). Require both ordinary recipe and refrigeration research. No freezer variants, assets copied into the mod, or variants when AAI is absent/graphics-only.
- [x] **Preserve stationary items through the existing scheduler.** Factorio 2.1.25 headless testing proved local line reads/writes do not affect adjacent belts. Track only placed refrigerated loaders, charging both local lines and actual stack count against the existing slot budget. Retain only primitive lane/position/name/count/quality/spoil-tick signatures, never transport-line/stack handles. A detectable changed stack or changed loader direction/type gets no retroactive recovery. Short-transit items can pass between scheduled observations and may receive less than nominal cooling; document this in the in-game description and README.
- [x] **Run actual AAI regression configurations.** All six dedicated configurations passed: lubricated, expensive, graphics-only, expensive with Space Age, lubricated with Full Py, and lubricated with PyHardMode (the latter enforces lubricant mode). Prototype audits cover all available ordinary speed counterparts; the native runtime fixture checks the ordinary and each Mk basic loader, both research orders, cumulative-tier gating and technology reset, matching throughput, lubricant requirement and consumption, saved-world reload and backed-up items. In the Full Py and PyHardMode fixtures over 600 ticks the ordinary loader gained zero freshness; Mk1/Mk2/Mk3 recovered 480/540/570 ticks respectively and adjacent belt spoil ticks were unchanged.
- [x] **Extend the automated AAI gameplay regression suite.** Check native input/output connections and script-build snapping parity with ordinary AAI, whitelist filtering, paired transfer and stopped-wagon loading/unloading with item conservation, lubricant loss/restoration, and four-item stacked Space Age input. Test native lane signatures directly: count-neutral freshness replacement and changed position/direction must not receive retrospective recovery, while a stationary unchanged Mk2 stack recovers 18 of 20 elapsed ticks. The actual AAI 0.3.0 Space Age expensive-mode benchmark (half backed-up/half empty) measures 20/200 scheduler work units per tick and a 20-tick maximum refresh gap for 100/1,000 refrigerated loaders; ordinary counterparts incur zero preservation work. The test reports scheduler timings without hardware-dependent assertions.
- [x] **Document the scope of AAI validation.** Native scripted placement, rotation/direction changes and snapping, save reload, lubricant recovery and synthetic scheduler workloads have been tested. Manual UI placement and whole-factory AAI/world UPS have not been measured; neither is a release gate. Use generated fixtures, never the maintainer's personal save. README and tracked Mod Portal information describe the supported modes and short-transit limitation.

## Release 1.3.0 — published

- [x] Generate the minor version increment and changelog from the published 1.2.0 baseline using the existing preparation script; review the generated descriptions against the actual player-facing changes.
- [x] Merge after all generated-world regression, historical-release upgrade/reload, AAI compatibility and ZIP checks pass. PR #31 and Factorio Tests on exact release commit `439faba3cdba990443ca2d5b3f7422e5e9761010` passed (Actions run 46255539966).
- [x] Published 1.3.0 to the Factorio Mod Portal and GitHub on 2026-11-29 using Release Mod (run 46257093264); the published ZIP matches the candidate SHA-256. Update Mod Portal Information (run 46257171082) confirmed the listing update.

## Previous release — refrigeration progression and cold storage

**Baseline:** 1.1.0. Implement the following in order; do not start by rewriting the preservation scheduler. Release the redesign only after balance, compatibility, performance and migration checks pass.

- [x] **1. Confirm the thermal progression and equipment matrix.** Use one research chain, independent of mechanical equipment research: Refrigeration Mk1 (Py1, 5x), Mk2 (logistic science, 10x), Mk3 (Py2, 20x), then powered Freezing (Py3, complete preservation when sufficiently cold). These are initial balance targets, not measured final values. For non-Py and partial-Py installations choose equivalent science prerequisites after checking the final modded technology tree. Start with refrigerated variants of the currently supported chests, logistic chests, wagons and inserters (add the missing ordinary yellow inserter; stack only with Space Age). Include refrigerated warehouses where an appropriate base warehouse exists. Keep deep freezing initially limited to the existing warehouse and supported Space Age storage roles; do not add freezing inserters or wagons without a gameplay case. Keep ordinary capacities, reach, speed and other mechanical characteristics appropriate to the actual counterpart.
- [x] **2. Design and validate recipes.** Each Mk1 build uses the ordinary equipment plus suitably sized cooling/insulation components; Mk2 and Mk3 consume the preceding variant plus upgraded components, not another ordinary machine. Use a small common set of components only where it simplifies the recipes. Do not require a complete refrigerator for an inserter arm. Derive Py and PyHard prerequisites and component quantities from the final ingredient unlocks and relative equipment costs, including standalone PyIndustry, other supported configurations and Tiberium compatibility. Verify that every required ingredient can be produced at the intended tier. Research enables production; it never silently upgrades built equipment.

### Initial Full Py / PyHardMode design (prototype audit complete)

The pinned Factorio 2.1.25 CI runs for both packs agree on the following mechanical unlocks. These are the ordinary equipment's own research gates; the actual refrigerated variant requires the later of this gate and its thermal tier.

| Equipment | Ordinary unlock | Cooling units per tier |
|---|---|---:|
| Yellow inserter | Automation (logistics) | 1 |
| Long-handed inserter | Py1 (rubber) | 1 |
| Fast inserter | Logistic science | 1 |
| Bulk inserter | Py2 | 2 |
| Steel chest | Automation (steel-processing) | 4 |
| Passive provider / requester / buffer chest | Logistic science | 4 each |
| Cargo wagon | Py1 (railway) | 8 |
| Py basic warehouse | Py1 (py-warehouse-research) | 24 |

This gives ten mechanical counterparts and thirty refrigerated variants in full Py. No freezing variant for inserters or wagons initially. Space Age stack inserters and cargo storage remain optional, and non-Py/partial-Py science and ingredient equivalents must be validated in the prototype batch.

**Starting recipe costs (provisional gameplay balance):** craft four cooling units per batch. Mk1 adds its units to the ordinary equipment; Mk2 and Mk3 each consume one previous-tier machine plus the corresponding number of units of the new tier. No second ordinary machine is consumed.

| Cooling unit batch (4 output) | Initial ingredients | Thermal science |
|---|---|---|
| Mk1 | 1 engine-unit, 2 electronic-circuit, 10 plastic-bar | Py1 |
| Mk2 | 1 pump, 4 rubber, 2 niobium-plate | Logistic science |
| Mk3 | 1 electric-engine-unit, 1 advanced-circuit, 4 niobium-plate | Py2 |

Mk1 preserves the current refrigerator's cooling ingredient cost, while an inserter needs a quarter of that bundle instead of a whole chest. Bulk inserters handle larger stacks, wagons carry moving equipment, and warehouses have a much greater volume. The actual Full Py / PyHardMode capacities are 48/20 slots for steel and logistic chests, 20/20 for wagons and 450/120 for basic warehouses. Fixed equipment-family costs avoid making PyHard machines cheaper solely because their inherited capacity is lower; tune after gameplay tests.

**Freezing warehouse starting recipe:** one Mk3 refrigerated warehouse plus 2 heat-exchanger, 2 processing-unit and 4 electric-engine-unit. Reserve powered deep freezing for Py3; use the existing warehouse energy system until the thermal-buffer work. This is an initial upgrade cost, not a final balance promise.

The final prototype dump confirms all selected inputs have research unlocks at or before their proposed tiers: engine-unit/electronic-circuit/plastic-bar/pump at automation, rubber at Py1, niobium at logistic, electric-engine-unit/advanced-circuit/heat-exchanger at Py2, and processing-unit at Py3. The actual Py cryocooler, cryostat and fan are production-science items, so do not use them to gate Py3 freezing. The audit asserts these equipment and material research bounds in both pinned packs. Nominal research gates do not prove the complete production chain or final generated recipe balance; test emitted recipes and explicit component prerequisites in the next batch. Keep this design as a starting point, not a reason to introduce further intermediates.

- [x] **3. Implement one data-driven variant definition.** Use a small shared Lua definition table (ordinary entity/item/recipe, supported thermal tiers, variant IDs, recipe costs and preservation kind/rate key). Generate the new item, entity, recipe, tier technology, distinct Mk icons and valid same-equipment upgrade paths in the data stage. Apply final prototype capacity/compatibility adjustments after other mods, as the existing Py compatibility code does. Keep explicit entries for supported equipment; do not generate a cross-product of every modded logistics prototype. Reuse textures and tier badges/tints instead of duplicating artwork. Ensure all generated recipes and entities have localised names and descriptions.
The shared definition lives in `shared/thermal.lua`; `prototypes/thermal.lua` clones the final ordinary prototypes and generates Mk1–Mk3 recipes, common cooling units, and the optional Py warehouse freezer. Non-Py/standalone PyIndustry use red+green / chemical / production / utility science, with Mk2 plastic and batteries and Mk3 low-density structures instead of Py materials. The Space Age stack inserter uses four cooling units per tier. Existing freezer and platform recipes remain unchanged; the three passive tiers are now active; only the powered freezing technology and its new warehouse recipe remain staged. The native upgrade planner deliberately has no automatic cargo wagon upgrade (Factorio limitation). All new names are separate from the 1.1.0 IDs.

- [x] **4. Implement conditional unlocks without tick work.** A variant is craftable only when its required thermal technology AND its ordinary equipment recipe are unlocked; include any additional ingredient prerequisites that would otherwise gate production. Synchronise only the small supported-variant list for the affected force when research finishes/reverses, technology effects reset, forces are created/merged/reset, or mod configuration changes; initialise at new game creation. Use the actual final recipe state rather than guessing Py technology names. Treat an absent optional prototype as unsupported. Update Factoriopedia/research descriptions and verify both research orders, late equipment unlocks, multiplayer force isolation, and vanilla/Space Age behaviour. Replace the old separate equipment-specific preservation research without losing earned progress.
- [x] **5. Extend the existing scheduler/executor, not the tick architecture.** Resolve each entity's thermal tier once on registration from the shared descriptor map; store its rate key/effective tier on the existing scheduler entry. Fixed-rate variants reuse the existing elapsed-tick recovery and stack signatures; do not add per-tier queues, per-item jobs, per-tick prototype lookups, or extra entities for passive refrigeration. Keep the existing slot budget, adaptive intervals, count probes, warehouse chunking, and conservative changed-stack handling. Use tier rate settings (defaults 5/10/20) if retaining runtime configurability; reuse the existing tick-boundary rate history for setting changes and keep the constant-rate path cheap. Do not let tier count multiply work per placed entity. Resolve Space Age preservation per connected bay/range, cache quality-adjusted capacity and layout, and do not preserve ordinary hub slots or assume the whole hub has one rate if mixed thermal tiers are ever supported.
The passive thermal recipes start disabled, and their availability is synchronized from the force's actual ordinary recipe state, cumulative Mk research and cooling-unit recipe state on research finish/reversal, force creation/reset/merge, technology-effect reset and initialization/configuration changes. Technology and recipe Factoriopedia descriptions explain the AND gate. Direct recipe edits made by other mods without an event are reconciled at the next supported event. Legacy equipment and acquired research stay intact until the explicit migration/retirement work in step 7.

The active Mk1–Mk3 variants store their fixed 5/10/20x rate once on the existing scheduler entry (including large-inventory chunks). They use direct elapsed-tick recovery, bypass legacy configurable rate history and use the existing build, train, removal, probe and visit paths. Passive Py warehouses are ordinary container chunks, not powered freezers; the old platform range and warehouse power behavior is unchanged. Mk3 warehouse does not automatically upgrade to the staged freezer. CI exercises both research orders, late ordinary unlocks, force isolation, research reversal, resets and merge, fixed held-stack/wagon/chest recovery and real Py decay at every tier (including warehouse tail chunks). At this design stage, migration, balance and synthetic large-factory profiling were still outstanding; the subsequent automated validation is recorded below.

- [x] **6. Implement the PyHard-style powered cold system.** Research PyHard's actual heat-building behaviour and test Factorio's native heat/energy buffer before choosing the thermal mechanism. Prefer engine-managed simulation if it can represent cold accumulation, warming and energy consumption correctly: internally a positive cold magnitude may be displayed as a temperature from 0 to -100 degrees C. Separate thermal charge (per building) from spoilage recovery (per scheduled inventory visit). Specify the preservation-versus-temperature curve, cooling/rewarming times, loss of power, and lower maintenance power once cold; tune the PyHard-specific profile after measuring its heat timing. Start with one thermal state/buffer per powered freezer, not per inventory slot or chunk; reuse the existing proxy and power-transition handling where practical. If native heat cannot deliver the required behaviour, use elapsed-time analytical updates with recorded transitions, not a second unconditional global tick scan. Account for time spent at each effective rate across a visit interval; prove that intermediate outages/temperature changes cannot grant retroactive preservation. Retain planet heating requirements and normal Space Age behaviour.
The powered freezer stores one native electric-buffer-backed cold state per building. A separate proxy inherits the existing footprint and planet-heating behavior; no second unconditional tick scan, native heat network or per-slot thermal state is needed. Base/Space Age without PyIndustry get a new deep-freezing warehouse crafted from four Mk3 steel chests and the same freezing-specific components. PyIndustry gets its own upgraded warehouse. The old warehouse, platform bays and legacy rates are unchanged. Freezing research requires Mk3 and the underlying equipment recipe (the Mk3 chest recipe outside PyIndustry).

Measured native proxy behavior in Factorio 2.1.25: 3 GJ capacity, about 20 MW net charging, 10 MW unpowered discharge, full capacity maintained under power. With default settings the new standard profile draws up to 30 MW while charging and 10 MW at full charge; it cools 0 to -100°C in approximately 150 seconds and warms back over 300 seconds. The PyHardMode profile triples capacity (9 GJ) and increases maintenance 50% (15 MW), so it draws up to 45 MW, cools in 300 seconds and warms in 600 seconds. These scale with the existing startup power settings. The PyHard heat audit on the pinned packs found 1 MJ/°C heat buffers in its heat-requiring foundries, refiners and other machines (advanced foundry Mk1 working minimum 450°C; its theoretical stored energy from 15°C to operating temperature is 435 MJ). Full Py's electric furnace has a 500°C minimum at 1 MJ/°C. These aren't actual warm-up times (heat supply and conductive transfer matter); the freezer times are provisional gameplay balance.

At cold magnitude c = 0 to 1, the nominal spoilage fraction is 1-c (0°C: 1x; -50°C: 2x; -90°C: 10x; -95°C: 20x; -100°C: stopped). The existing warehouse scan samples native charge once per building per tick. Cumulative recovery integrates the lesser of adjacent sampled magnitudes; missed intervals earn no recovery. Each scheduled chunk consumes only the recovery recorded since its last real visit, rounded to whole ticks. Slot signatures still reject recoveries for detectable changed stacks, and the normal scheduler and count probes remain in place. Frozen (unheated) native proxies grant no recovery. Temperature status updates only when the displayed whole degree changes. Configuration rebuilds retain native charge but restart elapsed recovery baselines. At this design stage, migration and representative large-factory thermal profiling were still outstanding; the subsequent automated validation is recorded below.

- [x] **7. Migrate 1.1.0 and earlier saves safely.** Keep the existing item/entity IDs and previously placed equipment, inventories, spoil ticks, quality, logistics requests, blueprints and train contents intact. Default 1.1.0 refrigerator/wagon/inserter rates correspond to Mk1/Mk2/Mk3; do not infer that a player has earned a higher thermal tier merely because old equipment used a higher category-wide rate. Preserve already-earned recipe access/research and existing custom rates using legacy descriptors/settings until an explicit upgrade; keep old IDs usable without forcing early players to research late tiers again. Define deterministic one-time technology/recipe migration and update timing baselines at the migration tick, preserving warehouse charge. Test both real 1.0.2 and 1.1.0 saves, including custom rates and large established factories. Avoid mass replacement of entities.
The redesign retains every 1.1.0 item, entity, recipe and technology ID, including previously earned recipes and research. Superseded legacy technologies are hidden and disabled by default; Space Age bays receive a separate visible research and recipes using the new freezer, without changing legacy recipe IDs or ingredients. Nothing is fast-replaced or automatically mapped to a Mk tier, and the migration grants no new refrigeration or freezing research. Direct pre-1.1 upgrades retain the old shared Py inserter recipe access even when the newly split research prerequisites are incomplete; the previous prerequisite-based technology migration still only researches the split technologies when earned. Entitlements are per force, restored after technology effects reset and discarded on force reset/removal. The known pre-0.3 Space Age recipe entitlement uses the same mechanism. Rate settings migrate only once; separate 1.1.0 custom rates are untouched.

The preservation timing schema now restarts recovery at the upgrade tick. Configuration rebuilds keep existing warehouse charge, including a physical matching proxy when the old queue lacks a saved charge. CI creates populated worlds with the actual 1.0.2 source and v1.1.0 release tag, advances and saves them, upgrades using a temporary newer mod version, saves again and reloads. The fixture asserts unchanged entity identity, inventories/quality/spoil ticks at upgrade, logistic requests, blueprints, train cargo, supported platform cargo, charge, rates and earned research; the 1.1.0 case contains 50 refrigerators and 10 warehouses. Exact older release versions before 1.0.2 were not directly tested in these fixtures. Real gameplay and further performance profiling remain limitations rather than gates for the current release; do not use a personal save.

- [x] **8. Validate balance, correctness, and performance before release.** Extend the existing CI for base, Space Age, standalone PyIndustry, full Py and PyHardMode. Assert the recipe/research matrix (both research orders, missing prerequisite lockouts, upgrades, retention of existing technology), actual decay times at each tier, inserter held-stack behaviour, temperature transitions, power demand and outage recovery, mixed platform ranges, capacity and quality, and save reload/migration. Compare with the 1.1.0 scheduler profiler on identical representative workloads (including 50 refrigerators and 10 warehouses, larger stress workloads and equal placed-entity counts across tiers); report slot work/tick, queue size, refresh latency, CPU/profile time and thermal-state overhead. Fail correctness/workload invariants, investigate reproducible performance regressions, and avoid hardware-dependent absolute timing thresholds. Update all locales, README and Mod Portal listing, audit the release ZIP, then publish manually. No version increment or publication until release approval.

Implementation and validation: CI compares the actual v1.1.0 source with the candidate on the same Factorio 2.1.25 runner, in fully occupied 50/10 and 200/40 refrigerator/warehouse factories. It also compares matching new-freezer factories and equal placed counts across Mk1, Mk2 and Mk3. Deterministic slot-work, queue, refresh and one-state-per-freezer invariants are enforced; native profiler timings are diagnostic. Full Py and PyHardMode now run complete native charge, discharge and restored-power cycles rather than extrapolating from a short sample. Historical migration saves include a new partially cooled freezer before reload. All 11 locales are translated, and the candidate ZIP audit checks thermal assets, locale keys/placeholders and exclusion of development-only folders. README and tracked Mod Portal information describe the redesign.

Results: all five configurations, 33 standard regression tests and ten historical upgrade/reload scenarios passed. The matched 50/10 and 200/40 refrigerator/warehouse workloads retained identical slot work and refresh latency; 40 deep freezers added approximately 0.029 ms/tick to the power-sampling pass on the CI runner. The maintainer's existing-save smoke test looked good; extended real-factory UPS measurements have not been made. Legacy technologies are now hidden in new games, and legacy recipe access survives upgrades. Version 1.2.0 was subsequently prepared and published; the current release checklist is above.

## Release process

- [x] Use manual release uploads; keep local ZIP packaging and normal CI validation.

## Preservation behaviour

- [x] **Fix the rate-1 scheduler early exit.** Removed the early return from `OnTick`. Ordinary storage receives no recovery at rate 1, while full-freeze warehouses and Space Age platform storage continue to be processed.
- [x] **Correct elapsed-time accounting for newly inserted items.** Refrigerators, logistic refrigerators, preservation wagons, warehouses, inserters, and Space Age platform bonus slots retain per-slot/held-stack signatures (item name, count, and spoil tick). A detectable changed stack receives no recovery for the interval before it was observed; its new signature becomes the next baseline. This is conservative: a merged or changed stack can lose one interval of recovery for its existing contents too.
- [x] **Handle runtime preservation-rate changes at the correct time.** Runtime rate changes are stored as tick/rate boundaries. Recovery is calculated piecewise using the rate that applied during each part of the elapsed interval.
- [x] **Detect warehouse power transitions between inventory visits.** The energy proxy is sampled each tick. A transition across the existing power threshold resets every warehouse chunk's timing baseline, preventing recovery from spanning an observed outage.
- [x] **Separate preservation-rate settings.** Refrigerators and logistic refrigerators, preservation wagons, preservation inserters, powered freezing warehouses, and Space Age storage now have independent runtime-global rates. A value of 0 stops spoilage, 1 is normal spoilage, and 2–100 slow spoilage by that factor. Existing saves copy the former shared rate into the new wagon and inserter settings once. Regression coverage checks all five categories and the one-time migration.
- [x] **Expand core preservation regression coverage.** The Factorio Test workflow runs three configurations: Space Age, the base game alone, and standalone PyIndustry without PyAlienLife. The Space Age suite covers stack replacement/removal, the player fast-transfer event, the count-probe path used for unannounced inserter/robot/script deliveries, preservation wagons discovered through train creation, simulated old-save timing migration, platform cargo-bay layout changes, and scheduler workload invariants. A diagnostic profiler pass exercises 50 refrigerators and 10 powered warehouses; its timing is saved in the workflow artifact rather than used as a machine-dependent pass/fail threshold.
- [x] **Assess the optional large-factory optimisation's count-neutral replacement delay.** The count probe does not detect a count-neutral replacement; a full walk is deferred while elapsed ticks multiplied by `SKIP_DRIFT` remain below the previously observed earliest spoil deadline's remaining time. With `SKIP_DRIFT = 20`, the next full walk is triggered at approximately 5% of that prior remaining freshness, subject to scheduler granularity. This bound is based on the previous contents, not the replacement's spoil life, so a shorter-lived replacement can spoil before detection. A replacement with the same item name, count, and spoil tick has the same preservation-relevant state. The setting is off by default and its in-game description documents the trade-off; a regression test now checks the drift threshold.

## Space Age storage

- [x] **Track only cargo bays connected to the platform hub.** Platform entries are rebuilt from `hub.get_cargo_bays()`; disconnected bays and bays attached to cargo landing pads are excluded. Cargo-bay build/removal events refresh the connected set, including when an ordinary bay connects or disconnects a freezing bay.
- [x] **Allocate platform bonus slots deterministically.** Factorio exposes one shared hub inventory rather than bay-owned slots. The mod assigns each connected bay a contiguous block in ascending entity unit-number order; ordinary bays advance the cursor without being preserved. Integration coverage includes a legendary freezing bay, an ordinary bay between freezing bays, and a normal-quality freezing bay.
- [x] **Account for the initial platform workload.** The scheduler is given the total number of freezing-bay slots when the platform entry is created or its connected bays change, rather than starting at one slot.

## Pyanodons compatibility

- [x] **Support standalone PyIndustry.** PyIndustry can be installed without PyAlienLife. Its warehouse capacity is now inherited independently of the full PyAlienLife/PyPostProcessing chest-capacity compatibility block. A dedicated CI configuration verifies the freezing warehouse matches `py-warehouse-basic` while PyAlienLife is absent.
- [x] **Align full Py and PyHardMode recipes and technology progression.** Gate preservation equipment at Py1, logistic science, Py2 and Py3 according to its ordinary counterparts and actual ingredient unlocks. Both full-pack CI configurations verify these prerequisites and capacities.
- [x] **Review preservation gameplay balance.** Retain inherited capacities and powered freezing mechanics. Decay-enabled Full Py and PyHardMode tests confirm refrigerator slowdown at 1×, 5×, 10× and 20×. Reduce refrigerator and logistic refrigerator defaults to 5× and preservation wagon default to 10×; retain inserters at 20× and full freezing at 0.

## Repository maintenance

- [x] **Configure Factorio Test CI credentials.** Added `FACTORIO_USERNAME` and `FACTORIO_TOKEN` as GitHub Actions repository secrets. The successful regression run confirms that the workflow can download the test framework.
- [x] **Show CI and individual test results.** The README links to the Factorio Tests workflow; each run publishes a summary with test counts and individual outcomes.
- [x] **Remove the obsolete Factorio 2.0 cargo-bay fallback.** The mod declares Factorio 2.1; cargo-bay capacity now comes from the Factorio 2.1 `get_inventory_size_bonus` API with no 2.0 approximation.
- [x] **Reconcile localisation files.** Renamed the old `Fridge` keys in every non-English locale to `pyColdChainLogistics` and updated the translated mod descriptions. Added the four performance-setting translations where missing, and added the freezing unloading-bay names and description to every locale that lacked them. German already had the unloading-bay strings; Chinese did not.
- [x] **Remove obsolete release-workflow exclusions from `.gitignore`.** Removed the old release scratch-file exclusions; the current Mod Portal workflow uses only repository files and GitHub Actions secrets.
- [x] **Delete merged feature branch refs.** Deleted all merged feature branches; retained only `main` and `archive/pyccl-legacy-2025-03`.

## Remaining work — repository audit

**Current baseline:** PR #39 (scheduler budget and release recovery), PR #40 (dynamic Py nuclear subgroup regression coverage) and PR #41 (artifact action and CI trigger maintenance) are merged. The latest main-branch Factorio regression and both Py progression jobs passed. The following blocks are the remaining audit and validation work; they are not a proposal to redesign working systems.

Use generated test worlds and known release sources, not the maintainer's personal save. Reproduce defects and establish their cause before changing code. Do not change gameplay behaviour merely to make a test pass.

### Block 1 — Release process

- [x] Remove the automatic release workflows. Build and publish releases manually as described in the README.

- [ ] **Confirm the 1.3.1 publication record.** The Mod Portal reports 1.3.1, while the GitHub Releases list observed during the audit stopped at v1.3.0. Verify the 1.3.1 GitHub release/tag, Mod Portal upload, repository metadata and release ZIP all refer to the same version and archive SHA-256.
- [ ] **Make release packaging enforce committed, tested source.** `scripts/release.py` currently reads tracked paths from the working directory after obtaining their names from the Git index. Refuse dirty tracked, staged or untracked changes; require the intended release ref; package the committed tree (or prove the working tree exactly matches it); and print the source commit SHA alongside the archive SHA-256. Verify the exact source commit passed the required CI checks before publishing.

### Block 2 — Audit CI and test-harness integrity

- [x] **Audit the workflows and test harness.** Factorio Tests runs on main pushes, main-targeted pull requests and manual dispatch; AAI runs on main-targeted pull requests and manual dispatch. Obsolete concurrent runs are cancelled. Factorio 2.1.25, CLI 3.7.0, frozen mod locks, AAI 0.3.0 hash and historical source commits are pinned. Retain diagnostic logs/reports, not downloaded mods or generated saves. Disposable historical sources and server processes are cleaned up on exit.
- [x] **Check that tests prove runtime behaviour.** The three standard configurations must report at least 30/4/4 completed tests, no failures, skips, TODOs or describe errors. Native Py and AAI cases require their actual configuration and completion markers. An intentional skipped test returned success from the pinned CLI but failed the new required report validator; the skip was removed.
- [x] **Close material harness gaps.** Test the validator's negative cases, require fresh results, and retain the existing runtime, migration and deterministic workload assertions. No gameplay changes.
- [ ] **Make all CI checks mandatory in the main ruleset.** The ruleset currently requires only the core regression job; Full Py, PyHardMode and all six AAI checks must also pass before merging. Administrative access is needed to change the ruleset; until then, verify every check before merging.
- [ ] **Require the expected test set, not only minimum test counts.** `scripts/check_test_results.py` accepts any suite with at least its configured minimum number of passing tests. Maintain an explicit expected test-path manifest per configuration and fail if a test disappears, is unexpectedly added, or is reported under a different path without an intentional manifest update.
- [ ] **Ignore every generated Factorio Test data directory.** `.gitignore` currently omits `factorio-test-no-space-age-data-dir/` and `factorio-test-pyindustry-data-dir/`; add them alongside the existing Space Age, Py and PyHardMode test-data exclusions.

### Block 3 — Audit preservation runtime and scheduler

- [ ] **Trace the complete item/stack lifecycle.** Review registration, observation, signature changes and removal for ordinary and logistic inventories, inserter-held stacks, AAI loader lines, cargo wagons and allocated Space Age platform slots. Include player, robot, train, script and other supported transfer paths, plus build/mine/rotate/upgrade, force changes and save/load.
- [ ] **Verify scheduler invariants.** Audit queue construction/rebuild, chunk accounting, slot budgets, accelerated game speed, probe pacing, adaptive intervals, count-neutral replacement handling and `SKIP_DRIFT`. Confirm that work remains bounded and that no entity or inventory class can be starved or receive recovery for an unobserved interval. Check initial-arrival staggering at accelerated game speeds as well; its current calculation uses the base slot budget while the ongoing scheduler budget is speed-adjusted.
- [ ] **Bound Space Age platform processing.** A platform currently uses one scheduler entry for all freezing-bay ranges. The ordinary container path is split at `MAX_ENTRY_SLOTS` (50), but the platform path walks every allocated freezing range in one visit; the existing mixed-bay test already exercises 70 slots in one entry. Introduce bounded platform chunks or an equivalent incremental range cursor so a large platform cannot create an unbounded single-visit scan. Preserve deterministic bay allocation, shared slot baselines, fairness and the global work budget. Add generated tests for workloads above 50 slots, multiple platforms and mixed bay qualities.
- [ ] **Include hub inventory geometry in platform layout invalidation.** The current platform signature records connected bay identity, name, quality and capacity, but not the hub's native inventory size or effective inventory size. Establish whether a hub capacity/quality/prototype change can shift bonus-slot ranges without changing the bay signature; include the relevant geometry in the signature and reset slot baselines whenever the actual slot mapping changes. Add a regression for every supported change path, or document why such a runtime change cannot occur.
- [ ] **Validate active inserter preservation under real transfers.** The current held-stack regression manually places an item in an inserter hand and leaves it there; it does not exercise a continuously operating inserter. Build a generated active transfer line with spoilable items, measure actual spoil-tick recovery at representative tiers/settings, and decide whether polling provides meaningful preservation in normal operation. Document any short-transit limitation. Do not add per-tick scans unless measurements demonstrate they are necessary.
- [ ] **Refresh the scheduler entry schema comments.** The entry documentation still lists the retired `full_freeze` field and omits the current `loader` kind and loader-specific state. Update it to match the actual saved entry shape and current runtime kinds.
- [ ] **Fix only reproducible defects.** Add the smallest regression that demonstrates each confirmed root cause; do not replace the scheduler architecture without evidence that the current design cannot meet its invariants.

**Completion:** every supported storage/transport path has a documented observation and invalidation path, with regression coverage for any identified edge case.

### Block 4 — Audit powered freezing and thermal state

- [ ] **Trace thermal charge and spoilage recovery.** Verify cold accumulation, warming, temperature-to-spoilage interpolation, energy-buffer behaviour, sampling and chunk consumption across the full operating range.
- [ ] **Verify power and lifecycle transitions.** Test power loss/restoration, insufficient power, entity removal/replacement, configuration changes, save/load and upgrades. Confirm no recovery is credited across an observed outage, no charge is lost or duplicated, and all chunks use the same building thermal state.
- [ ] **Measure thermal sampling independently of inventory work.** `executor.check_warehouse_power()` visits every indexed powered warehouse on every game tick outside the inventory slot budget. Benchmark 40, 200 and 1,000 powered freezers at game speeds 1, 2, 4 and 8; report thermal-pass cost separately from inventory scheduling, plus scaling and total per-tick overhead. Determine whether thermal sampling needs pacing or another bound before changing it; do not optimise on speculation.
- [ ] **Check power reporting against actual demand.** Confirm the visible electrical demand and measured energy use agree for the freezer and its supporting entities in the relevant operating states.

**Completion:** thermal and energy invariants are covered by generated-world runtime tests, including complete charge, discharge and restoration cycles.

### Block 5 — Audit mod compatibility, progression and migrations

- [ ] **Reconcile the supported compatibility matrix.** Audit final loaded prototypes, recipes, technology prerequisites, capacities and optional-mod behaviour for base Factorio, Space Age, standalone PyIndustry, Full Py, PyHardMode and the six AAI configurations. Identify any other compatibility still claimed by the mod (including Tiberium or Cold Chain Rework, if retained) and either test it or correct the support claim.
- [ ] **Verify progression and force state.** Check both research orders, late ordinary-equipment unlocks, recipe/technology resets, force creation/merge/reset, optional dependency absence and graphics-only modes. Confirm no refrigerated variant is craftable before both required gates are met.
- [ ] **Audit historical save support.** Test migrations from the actual release sources the mod claims to support. The current fixtures do not directly cover releases earlier than 1.0.2; establish the supported upgrade boundary and add generated upgrade/reload fixtures where needed. Do not use a personal save.
- [ ] **Exercise the shipped prototype-rename migrations with original IDs.** Generate upgrade fixtures containing the actual pre-rename entity/item/recipe/technology names mapped by `migrations/coldchainrework-to-fridge.json` and `migrations/preservation-inserter-rename.json`. Also test the pre-0.3.0 Space Age research restoration in `migrations/_pending.lua`. Upgrade and reload each save, then assert entity identity, inventories, recipes, technologies and research access. The existing 1.0.2/1.1.0/1.2.0 fixtures do not by themselves prove these distinct migration mappings.
- [ ] **Validate declared minimum dependency versions.** `info.json` declares `base >= 2.1.2`, while CI is pinned to Factorio 2.1.25. Test the declared minimum where the runner permits it, or raise the minimum to the oldest version actually supported and tested. Add a dedicated Factorio-Tiberium configuration for the optional fuel-cell recipe substitution, or narrow/remove that compatibility claim. Keep the AAI 0.3.0 minimum explicit and verify the pinned test package matches it.

**Completion:** every advertised configuration and supported upgrade path has a clear test result; unsupported combinations are not implied to be supported.

### Block 6 — Decide temperature- and time-dependent item semantics

- [ ] **Classify non-biological transformations.** Assess hot materials entering refrigerators/freezers (including red-hot coke cooling into coke), time crystals, erbium oxide and acetaldehyde becoming a barrel. Determine whether refrigeration should slow, stop, ignore or otherwise affect each transformation.
- [ ] **Check consistency across logistics.** For each case, establish the intended behaviour in storage, inserters, wagons, AAI loaders and Space Age platform cargo. Record the decision and its rationale before implementation.
- [ ] **Implement only after the behaviour is agreed and tested.** Do not change these transformations as a side effect of broadening preservation eligibility.

**Completion:** each identified transformation has an explicit expected behaviour and regression coverage. No speculative changes.

### Block 7 — Validate performance and practical gameplay scale

- [ ] **Extend generated stress workloads where they add evidence.** Go beyond the existing 50/10 and 200/40 refrigerator/warehouse comparisons and 100/1,000 AAI loader workloads only where the audit identifies a meaningful scale gap. Include mixed tiers and accelerated game speed where relevant.
- [ ] **Measure the right performance properties.** Record work units per tick, queue size, maximum refresh delay, memory and profiler time for scheduler and thermal sampling. Compare equivalent workloads against the current baseline; do not use machine-specific absolute timing as a pass/fail gate.
- [ ] **Assess practical routes and whole-factory impact.** Use generated representative factories to assess belt/train dwell behaviour and overall UPS. Keep synthetic scheduler benchmarks distinct from whole-factory measurements; do not use the maintainer's personal save.

**Completion:** documented measurements identify the workload, configuration and limits; any optimisation is justified by a reproducible regression or material bottleneck.

### Block 8 — Reconcile documentation and release contents

- [ ] **Audit user-facing documentation.** Check README, changelog, in-game descriptions/tooltips, all locales and the Mod Portal listing against the actual implementation, supported configurations and known limitations. Keep the writing concise and intended for players.
- [ ] **Audit the release package.** Verify version metadata, changelog entries, locale keys/placeholders, required assets and scripts, and exclusion of tests/development files. Confirm the packaged ZIP matches the artifact tested by CI.

**Completion:** repository documentation, in-game text, Mod Portal information and the tested release ZIP describe the same behaviour and version.

## Preservation eligibility

- [x] **Exclude Pyanodons nuclear materials from preservation.** Items in the `py-nuclear` subgroup are not slowed or frozen by refrigerators, inserters, wagons, warehouses, loaders or platform storage. Eligibility is cached from loaded item prototypes. The regression test discovers all spoilable items in the subgroup (21 in the current tested Py data) rather than relying only on a fixed list. Existing stacks whose spoil ticks were already extended before upgrading retain their current deadlines; the original deadlines cannot be reconstructed reliably.


## Optional compatibility — Transport Drones (Continuous) refrigerated item depots

**Status:** Planned; implementation is blocked until Priority 0 — Repository structural reorganisation above is complete. Detailed handoff and technical source notes: [docs/transport-drones-continued-compatibility.md](docs/transport-drones-continued-compatibility.md).

**Objective:** Add refrigerated variants of the Transport Drones (Continuous) supply depot and request depot for item cargo, using pyColdChainLogistics' existing Mk1/Mk2/Mk3 preservation rates (5x/10x/20x).

**Agreed scope and constraints**
- Support only the item supply depot and item request depot initially.
- Keep Transport Drones responsible for depot construction/lifecycle, road networks, dispatch, reservations, delivery, blueprints and circuits.
- Keep pyColdChainLogistics responsible for refrigeration and spoilage preservation.
- Reuse the existing pyColdChain scheduler/executor. No second scheduler, continuous map scan or additional per-tick inventory-processing loop.
- Refrigerate only the supply depot's front cargo chest and the request depot's hidden stock chest.
- Do not refrigerate request declaration chests, drone chests, depot machines, fuel, fluids, other depot families or cargo while carried by a drone.
- Do not modify, fork, vendor or patch Transport Drones. Do not test against the user's personal save.
- Initial source baseline: Transport Drones (Continuous) 2.1.14, mod ID Transport_Drones_Continued_Fixed. The supplied archive SHA-256 and exact source findings are recorded in the handoff document.
- The integration currently depends on a proof that Transport Drones' external family-library registration can safely reuse its existing supply/request family modules and extend the required internal shared name maps. This is a blocking feasibility check, not an established stable public API.
- Cooling-unit costs and exact names/order remain open until prototype capacities and recipes have been audited.

### Block 0 — Research baseline (complete)

- [x] Inspect the supplied Transport Drones 2.1.14 source archive and record mod ID, version, Factorio requirement and SHA-256.
- [x] Identify the supply depot's machine/front-chest pairing and actual cargo inventory.
- [x] Identify the request depot's item entity, hidden stock chest, declaration chest and drone chest.
- [x] Trace Transport Drones' spoilage handoff between supply inventory, drone delivery data and request inventory.
- [x] Inspect the external depot-family extension seam and the existing pyColdChain prototype, tracking and scheduler integration points.
- [x] Record scope, decisions, constraints and chat-resume procedure in docs/transport-drones-continued-compatibility.md.

### Block 1 — Prove the integration seam (blocking; after Priority 0)

- [ ] Confirm optional dependency and mod load ordering when Transport Drones is installed; ensure pyColdChain data-final-fixes runs after its depot prototypes.
- [ ] Confirm how pyColdChain declares the transport_drones_add_<entity-name> startup string settings and the exact module-path format expected by Transport Drones' family registry.
- [ ] Build a minimal supply adapter that loads the existing Transport Drones supply family library from its mod namespace. Prove cross-mod require() and module-cache behaviour in Factorio, not just plain Lua.
- [ ] Build a minimal request adapter that loads the existing request family library in the same way.
- [ ] Prove each adapter can access and extend the same Transport Drones shared tables used by its family code.
- [ ] Verify the required supply mappings: machine-to-front-chest names, front-chest-to-machine ownership, quality level for each front chest name, and companion-family identification.
- [ ] Verify the required request mappings: request-entity-to-declaration/stock chest names and companion-family identification.
- [ ] Verify every new entity name is registered before build/revive events, and the existing libraries receive their injected runtime dependencies.
- [ ] Build a temporary generated-world proof of concept for one supply and one request variant. Verify creation, road attachment, first update, removal and save/load.
- [ ] Verify both supply build orders, including chest-first blueprint ghost revival.
- [ ] Define and test an explicit supported-version policy. Do not silently use private module paths with untested Transport Drones versions.
- [ ] If existing-family reuse cannot be proven reliable, stop. Do not duplicate the family implementation; reassess an upstream extension request or abandon the feature.

**Completion gate:** both existing family libraries successfully manage new entity names in a headless Factorio test, including their companion entities and save/load lifecycle. No prototype-matrix implementation before this gate passes.

### Block 2 — Design and generate depot prototypes

- [ ] Define collision-free names for each refrigerated supply machine/item/front chest and request item/entity/stock chest.
- [ ] Add a dedicated Transport Drones prototype generator. Do not force these runtime cargo chests through the generic thermal generator, which expects ordinary equipment items and recipes.
- [ ] Generate supply depot variants as coordinated machine/item/recipe prototypes plus tier- and quality-specific front cargo chest prototypes.
- [ ] Generate request depot variants from request-depot-item, with corresponding item/recipe/entity and tier- and quality-specific stock chest prototypes.
- [ ] Reuse the existing request declaration chest and drone chest; do not create refrigerated variants of them.
- [ ] Preserve native entity properties: collision/selection, health, direction, graphics, corpse offsets, fuel handling, crafting categories, circuits, wires, filters, mining results and blueprint behaviour.
- [ ] Preserve all Transport Drones quality levels. Supply front-chest prototype names encode quality; request stock chest selection is based on request entity quality.
- [ ] Derive inventory capacities from Transport Drones' loaded prototypes/settings, not hardcoded assumptions.
- [ ] Ensure mining and replacement return the correct refrigerated item and never strand cargo between the supply machine and front chest.
- [ ] Ensure no Transport Drones-specific prototypes or settings are generated when Transport Drones is absent.
- [ ] Audit prototype uniqueness, item place results, recipe results, entity ownership maps and hidden companion relationships.

**Completion:** prototype assertions pass with and without Transport Drones, at every supported quality level, with original Transport Drones prototypes unchanged.

### Block 3 — Implement the depot-family adapters

- [ ] Add a narrowly scoped supply adapter and request adapter under compatibility/transport-drones/.
- [ ] Each adapter returns the existing Transport Drones family library; do not reimplement new, update, on_removed, dispatch or road-network behaviour.
- [ ] Extend only the required Transport Drones shared maps for the refrigerated names.
- [ ] Add the required startup settings for each new depot entity name. Include supply machine variants and every supply front-chest quality name, plus each request depot entity variant.
- [ ] Verify the settings point to the correct adapter and are loaded before the family registry consumes them.
- [ ] Verify the existing Transport Drones library is fully initialised with its normal runtime dependencies after registration.
- [ ] Add explicit compatibility/version guards for any private module or shared-table dependency.
- [ ] Confirm the integration is inert when the optional mod is absent.

**Completion:** Transport Drones owns the complete lifecycle of all refrigerated variants, including blueprint revival and companion creation.

### Block 4 — Register only cargo inventories with pyColdChain

- [ ] Add supply front cargo chest names and request stock chest names to pyColdChain's TRACKED map as ordinary container inventories with the correct fixed Mk tier rate.
- [ ] Resolve entity-name-to-tier mappings once; do not look up prototypes or rates per slot/per tick.
- [ ] Add targeted one-shot discovery after the original depot build event because Transport Drones creates the cargo companions through surface.create_entity() without normal build events.
- [ ] Prove the deferred discovery works regardless of mod event-handler ordering. Search only the exact depot position and expected cargo prototype names.
- [ ] Use the existing initial/configuration entity scan to discover already-placed refrigerated cargo chests after load.
- [ ] Reuse existing cached inventory handles, slot budgets, adaptive intervals, spoilage signatures and invalid-entity cleanup.
- [ ] Ensure each cargo inventory is tracked once and stale entries disappear after depot removal/replacement.
- [ ] Do not track the supply/request machine, declaration chest, drone chest, fuel inventory, fluid inventory or in-transit cargo.
- [ ] Do not add another scheduler, a per-tier queue, a recurring map scan or an unbounded event-triggered inventory walk.

**Completion:** only the two cargo inventory types are tracked; every built or loaded refrigerated depot is discovered exactly once and processed by the existing bounded scheduler.

### Block 5 — Recipes, research, balance and presentation

- [ ] Reuse existing Refrigeration Mk1/Mk2/Mk3 technologies and cooling-unit progression.
- [ ] Mk1 upgrades the ordinary depot; Mk2 upgrades Mk1; Mk3 upgrades Mk2. Later tiers must not consume another ordinary depot.
- [ ] Preserve both unlock conditions: the native Transport Drones depot recipe must be available and the relevant pyColdChain refrigeration tier must be researched.
- [ ] Review cooling-unit quantities against actual Transport Drones cargo capacity and existing chest/warehouse costs. Do not assume the ordinary steel-chest cost is automatically balanced for a much larger depot.
- [ ] Confirm ingredients and technology gates in supported base, Space Age and Pyanodons configurations where Transport Drones itself is compatible.
- [ ] Reuse existing tier icons/tints where practical; preserve the depot's multi-entity artwork.
- [ ] Add English item/entity/recipe/technology names and descriptions, then reconcile all shipped locales.
- [ ] State clearly that refrigeration applies to depot storage, not drone transit.

**Completion:** both research orders work, ingredients are available at the intended stage, and player-facing descriptions accurately describe the feature.

### Block 6 — Automated integration and regression tests

- [ ] Add a dedicated generated-world Factorio Test configuration pinned to the supported Transport Drones release. Keep existing standard configurations independent of Transport Drones.
- [ ] Assert no extra prototypes/settings are generated when Transport Drones is absent.
- [ ] Assert unique names, correct supply machine/front-chest pairing, request stock/declaration mapping, recipe results, mining results and all quality capacities.
- [ ] Test player, robot and script builds.
- [ ] Test supply machine-first and chest-first/blueprint ghost revival.
- [ ] Test request depot creation and exactly one expected drone, declaration and stock companion.
- [ ] Test road attachment, depot registration, dispatch, collection and delivery.
- [ ] Test Mk1/Mk2/Mk3 spoilage preservation at 5x/10x/20x; ordinary depots must remain unchanged.
- [ ] Test freshness/spoilage handoff through drone transit; confirm transit itself receives no preservation.
- [ ] Test normal, uncommon, rare, epic and legendary quality.
- [ ] Test tier upgrade/downgrade, inventory conservation and spoilage deadline conservation.
- [ ] Test mining, death, robot mining, replacement, rotation, flipping, circuits, wires, filters, request declarations and blueprints.
- [ ] Test save/load, configuration change and supported version upgrade behaviour.
- [ ] Test failed or missing companion creation without silent item loss or a permanently inert depot.
- [ ] Require complete test reports: no skips, TODOs, missing completion markers or silently incomplete configurations.

**Completion:** the dedicated integration suite and all existing regression configurations pass on the exact candidate commit.

### Block 7 — Performance validation

- [ ] Establish a baseline with Transport Drones alone, ordinary depots and the same generated workload.
- [ ] Measure refrigerated supply and request depots at all tiers and representative inventory sizes.
- [ ] Include a larger stress workload and mixed depot tiers.
- [ ] Record cargo inventory count/slots, tracked entry count, scheduler work units, maximum refresh delay, queue size, memory and profiler timings.
- [ ] Verify each cargo chest is registered once and stays within the existing scheduler slot budget.
- [ ] Verify ordinary Transport Drones depots add zero preservation work.
- [ ] Verify there are no additional per-tick map scans, duplicate inventory handles, per-slot prototype lookups or work multiplied by tier count.
- [ ] Compare equivalent workloads; do not use hardware-specific absolute timing as a CI pass/fail threshold.
- [ ] Keep synthetic scheduler benchmarks distinct from whole-factory UPS measurements.

**Completion:** work remains bounded and no material regression is observed relative to equivalent existing scheduler workloads.

### Block 8 — Documentation, release and handoff

- [ ] Update README, changelog, in-game text, locales and Mod Portal information.
- [ ] Document tested Transport Drones versions and unsupported-version behaviour.
- [ ] Document the storage-only preservation scope and normal spoilage during drone transit.
- [ ] Verify the candidate ZIP contains required compatibility files but no test fixtures or upstream Transport Drones source.
- [ ] Run the full existing CI matrix and dedicated integration tests against the exact release commit.
- [ ] Open a normal pull request. Do not merge or publish without the user's approval.
- [ ] Update this handoff document and the TODO status with exact commits, PR, CI runs, evidence and the next task.

**Completion:** the tested release, repository documentation, in-game text and Mod Portal listing agree.

**Next action:** start Block 1, task 1. No implementation is authorised by this plan alone.
