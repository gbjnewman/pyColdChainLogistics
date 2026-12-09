# TODO

Outstanding work only. Completed work is recorded in Git history and the changelog. Follow [AGENTS.md](AGENTS.md) for standing engineering rules.

## 1. Runtime correctness

- [ ] **Bound Space Age platform visits.** A platform currently uses one scheduler entry for all freezing-bay ranges and can exceed the 50-slot `MAX_ENTRY_SLOTS` bound (the existing mixed-bay test covers 70 slots). Use bounded chunks or an incremental range cursor; preserve deterministic allocation, shared slot baselines, fairness and the global budget. Test large and multiple platforms with mixed bay qualities.
- [ ] **Invalidate platform mappings when hub geometry changes.** The layout signature includes connected bay identity, name, quality and capacity, but omits hub native/effective inventory size. Establish supported change paths, include relevant geometry, reset baselines when mappings change and test those paths.
- [ ] **Measure preservation in active inserter transfers.** Existing stationary held-stack tests do not establish preservation during normal operation. Measure actual spoil-tick recovery at representative rates; document short-transit limitations. Change polling only if the measurements justify it.
- [ ] **Check scheduler timing at accelerated game speeds.** Initial-arrival staggering uses the base slot budget while ongoing processing uses a speed-adjusted budget. Check fairness, refresh latency, adaptive intervals and probe pacing; fix demonstrated gaps.
- [ ] **Check remaining lifecycle/observation gaps.** Use the existing coverage for containers, logistic storage, wagons, inserters, loaders and platform ranges rather than repeating the whole audit. Investigate uncovered transfer or build/mine/rotate/upgrade, force and save/load paths where signatures or timing can grant unobserved recovery or lose tracking. Retain count-neutral replacement and SKIP_DRIFT invariants.
- [ ] Update scheduler entry schema comments: remove retired `full_freeze`, document loader kind/state and actual saved fields.

## 2. Powered freezing and performance

- [ ] **Measure thermal sampling separately.** `executor.check_warehouse_power()` visits every indexed powered warehouse every tick outside the inventory budget. Measure 40, 200 and 1,000 freezers at speeds 1, 2, 4 and 8. Report scaling and per-tick cost before deciding whether pacing or another bound is warranted.
- [ ] **Check electrical reporting.** Compare visible demand with actual energy use by freezers and supporting entities when charging, fully cold, underpowered and recovering.
- [ ] Review only uncovered thermal lifecycle cases: insufficient power, replacement/removal, configuration changes, upgrade/reload, shared charge across chunks and recovery across outages. Existing native charge/discharge/restoration tests already cover the ordinary cycles; do not rerun a separate general audit.
- [ ] **Assess practical logistics and factory-scale performance.** Use generated representative belt/train routes and factory workloads to measure dwell behaviour and UPS. Extend existing 50/10 and 200/40 refrigerator/warehouse and 100/1,000 AAI loader workloads only for meaningful gaps (including mixed tiers and accelerated speeds). Record work units, queue size, refresh delay, memory and profiler time; distinguish inventory and thermal costs and whole-factory UPS. Compare equivalent workloads without hardware-specific absolute timing gates.

## 3. Compatibility and migrations

- [ ] **Exercise original prototype IDs in shipped migrations.** Use generated fixtures with the actual pre-rename IDs in `migrations/coldchainrework-to-fridge.json` and `migrations/preservation-inserter-rename.json`; test pre-0.3.0 Space Age research restoration in `migrations/_pending.lua`. Assert entity identity, inventories, recipes, technologies and research after upgrade/reload. Existing 1.0.2/1.1.0/1.2.0 fixtures do not prove these mappings.
- [ ] **Establish the supported historical upgrade boundary.** Existing tests start at 1.0.2. Add older generated upgrade fixtures only where support is intended; reconcile any Cold Chain Rework compatibility claim.
- [ ] **Validate minimum Factorio version.** `info.json` declares base >= 2.1.2; CI uses 2.1.25. Test the declared minimum if available or raise it to the oldest version actually supported and tested.
- [ ] **Resolve optional Factorio-Tiberium support.** Test the fuel-cell recipe substitution in a dedicated configuration or narrow/remove the compatibility claim.
- [ ] Reconcile advertised configurations and any remaining progression/force-state coverage gaps. Existing base, Space Age, standalone PyIndustry, Full Py, PyHardMode and six AAI profiles already cover final prototypes and research gating; reuse that evidence. Check only unsupported or uncovered combinations, both unlock orders, late recipe unlocks, technology/recipe resets, force lifecycle and absence/graphics-only behaviour where not already covered. Keep AAI 0.3.0 minimum and pinned package aligned.

## 4. Gameplay decisions

- [ ] Decide how refrigeration should affect hot materials (including red-hot coke cooling into coke), time crystals, erbium oxide and acetaldehyde becoming a barrel. Classify transformations as slowed, stopped, ignored or otherwise handled; do not broaden eligibility before agreeing on semantics.
- [ ] Apply agreed semantics consistently to storage, inserters, wagons, AAI loaders and platform cargo; add focused regressions. Keep existing Py nuclear subgroup exclusion unless separately approved.
- [ ] Revisit storage, cooling-unit and research balance only when practical route measurements or player evidence identify a problem.

## 5. Testing and release integrity

- [ ] **Require every CI check for merges.** The last observed ruleset requires only the core regression job. Include Full Py, PyHardMode and all six AAI checks. Repository ruleset changes require approval; until then check all results before merging.
- [ ] **Require the expected named test set.** Replace minimum-count-only acceptance in `scripts/check_test_results.py` with explicit per-configuration expected paths; fail on missing, unexpected or renamed tests unless the manifest is intentionally updated.
- [ ] Ignore the missing generated base and standalone PyIndustry test data directories (`factorio-test-no-space-age-data-dir/`, `factorio-test-pyindustry-data-dir/`).
- [ ] **Enforce committed, tested release source.** The release builder currently reads working-tree bytes using Git-index paths. Refuse dirty tracked, staged and untracked changes; require the intended release ref and package its committed tree or prove identical contents. Print source commit and ZIP SHA-256; verify exact-source CI before publication.
- [ ] **Reconcile 1.3.1 publication evidence.** Verify Mod Portal upload, GitHub release/tag, metadata and archive checksum where evidence is available. Do not invent a missing historical checksum.
- [ ] Remove machine-specific source-path metadata from `graphics/preservation-warehouse-front.png` (formerly `large-chest-front.png`); inspect other shipped assets for the same issue. Preserve pixel data and required metadata.

## 6. Transport Drones (Continuous) compatibility

Planned, not started. See the [technical implementation plan](docs/transport-drones-continued-compatibility.md) for source findings, design decisions, constraints and acceptance criteria. Structural reorganisation is complete; implementation still requires authorisation. Prove the integration seam before building the prototype matrix.

- [ ] Prove cross-mod family-library reuse and shared name mappings in a small headless fixture; establish a supported-version policy. Stop if the seam is not reliable.
- [ ] Generate supply/request depot and cargo companion prototypes for Mk1–Mk3.
- [ ] Implement narrowly scoped family adapters without copying or modifying upstream.
- [ ] Track only actual depot cargo inventories through the existing bounded scheduler.
- [ ] Implement recipes, research, costs, icons and localisation.
- [ ] Run dedicated integration tests covering prototype and depot lifecycle, cargo transfer, quality, freshness and save compatibility.
- [ ] Measure bounded scheduler work and equivalent depot workloads.
- [ ] Prepare documentation and release candidate, including supported versions and storage-only refrigeration.

## 7. Release preparation

- [ ] Reconcile README, changelog, in-game descriptions, all locales and Mod Portal listing with actual implementation, supported configurations and limitations.
- [ ] Check the candidate ZIP for correct metadata, changelog, locale keys/placeholders and required assets/modules. Exclude standalone fixtures and developer-only files; retain runtime-required test modules. Establish that the package corresponds to the tested source.
- [ ] Run the relevant existing CI checks and publish manually when approved. Follow the README release process.

