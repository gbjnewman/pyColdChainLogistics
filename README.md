# Py Cold Chain Logistics

[![Factorio 2.1](https://img.shields.io/badge/Factorio-2.1-blue)](https://mods.factorio.com/mod/pyColdChainLogistics)
[![Core Tests](https://github.com/gbjnewman/pyColdChainLogistics/actions/workflows/core-tests.yml/badge.svg?branch=main&event=push)](https://github.com/gbjnewman/pyColdChainLogistics/actions/workflows/core-tests.yml)
[![AAI Loader Tests](https://github.com/gbjnewman/pyColdChainLogistics/actions/workflows/aai-loader-tests.yml/badge.svg?branch=main&event=push)](https://github.com/gbjnewman/pyColdChainLogistics/actions/workflows/aai-loader-tests.yml)
[![Licence: MIT](https://img.shields.io/badge/Licence-MIT-blue)](LICENSE.txt)

Refrigeration and preservation logistics for spoilable items in Factorio, from storage and automated handling to rail transport and Space Age platforms.

[Mod Portal](https://mods.factorio.com/mod/pyColdChainLogistics) · [Changelog](changelog.txt) · [TODO](TODO.md)

## Features

- Refrigerated inserters, steel and logistic chests, cargo wagons, PyIndustry storage, optional AAI loaders and Transport Drones supply/request depots.
- Three passive refrigeration research levels with no additional electrical supply.
- Powered deep-freezing warehouses that cool and warm gradually.
- Freezing cargo bays and, where supported, unloading bays for Space Age platforms.
- Work distributed across ticks to reduce the impact on UPS.

PyIndustry storage includes sheds, storehouses, warehouses and deposits, in both ordinary and all five logistic roles. Steel chests and all five ordinary logistic chest roles are supported too. Refrigerated equipment inherits the capacity, quality scaling and mechanical properties of its ordinary counterpart.

## Refrigeration and freezing

| Research | Spoilage slowdown | Full Py / PyHardMode | Standard science |
|---|---:|---|---|
| Refrigeration Mk1 | 5× | Py1 | Logistic |
| Refrigeration Mk2 | 10× | Logistic | Chemical |
| Refrigeration Mk3 | 20× | Py2 | Production |
| Freezing | Up to stopped | Py3 | Utility |

In the unreleased development version, Thermal Engineering 1 unlocks one refrigerated counterpart for each available ordinary equipment recipe. Either research order works. Later research improves the same placed equipment without crafting replacements. Research and ingredient prerequisites depend on the loaded mod pack. Historical-save migration is outstanding; do not use development builds in existing saves.

### Powered deep freezing

Freezing research unlocks a deep-freezing warehouse based on the Py basic warehouse, or a standalone warehouse without PyIndustry. Preservation increases as the warehouse cools and decreases as it warms.

| Temperature | Spoilage slowdown |
|---|---:|
| 0°C | Normal |
| −50°C | 2× |
| −90°C | 10× |
| −95°C | 20× |
| −100°C | Stopped |

Default power and thermal behaviour:

| | Standard | PyHardMode |
|---|---:|---:|
| Maximum charging power | 30 MW | 45 MW |
| Maintenance power | 10 MW | 15 MW |
| Energy capacity | 3 GJ | 9 GJ |
| Cooling time | ~150 s | ~300 s |
| Unpowered warming time | ~300 s | ~600 s |

Times are game seconds, assuming full power when cooling. Native heating requirements still apply on freezing planets.

## Compatibility

- **Factorio 2.1.25 or later (2.1 series):** the minimum matches the engine version used by the full CI matrix. Earlier 2.1 releases are not supported.
- **Space Age:** optional. Freezing bays preserve their allocated bonus slots, not the hub's native inventory or ordinary bay slots.
- **PyIndustry:** works independently of the full Py pack; warehouse capacity is inherited from the ordinary Py warehouse.
- **Full Pyanodons / PyHardMode:** Py-specific research progression and inherited equipment capacities. Enable PyAE's `py-enable-decay` startup setting for optional Py spoilage. Legacy chest and wagon capacity overrides use PyAlienLife and PyPostProcessing.
- **AAI Loaders 0.3.0+:** One refrigerated variant for each available speed in lubricated and expensive modes. Lubricant requirements are unchanged; graphics-only mode adds no variants.
- **Factorio-Tiberium:** optional fuel-cell substitution in the legacy refrigerator recipe outside full Py progression. CI verifies Tiberium 2.1.17 with flib 0.17.2 in a dedicated Base configuration; other Tiberium mod-pack combinations are not verified.

### Transport Drones (Continuous)

Optional compatibility with **Transport Drones (Continuous) 2.1.14 and 2.1.15**. Adds refrigerated supply and request depots in Mk1–Mk3, slowing item spoilage in storage by factors of 5, 10 and 20. Each tier costs eight matching cooling units plus the ordinary depot (Mk1) or the previous refrigerated tier (Mk2/Mk3). Both the ordinary recipe and refrigeration research must be unlocked. Capacities and quality scaling are inherited from upstream. Upgrade by crafting the next tier; automatic placed-depot tier replacement is not provided.

The startup setting **Transport Drones (Continuous): transit spoilage** offers two modes:

- **Native (default):** cargo keeps upstream's unchanged in-flight freshness. Refrigerated depot storage still works.
- **Cold chain:** ordinary supply cargo ages normally in transit; eligible cargo collected from a refrigerated supply depot ages at that depot's 5×/10×/20× preservation rate. The pickup tier determines the rate until delivery, after which the destination's own storage rate applies. Py nuclear and natural-transformation exclusions age normally in this mode.

Only item cargo is refrigerated, not fuel, fluid cargo or depot configuration inventories. Unsupported versions of Transport Drones are rejected at startup to protect the integration; use 2.1.14 or 2.1.15 when playing with this mod. The mod works without Transport Drones installed.

### Existing saves

Existing legacy equipment and earned recipe access are retained. Legacy rates, inventories, quality, requests, blueprints and warehouse charge are preserved; no equipment is automatically converted or new research granted. Retired research is hidden from new progression.

Release-source upgrade and reload tests target the Factorio 2.1 releases 1.0.1, 1.0.2, 1.1.0 and 1.2.0. Separate synthetic historical saves exercise the original preservation-inserter rename, pre-0.3 Space Age recipe access and the Cold Chain Rework prototype mappings. These synthetic tests do not establish full compatibility with the old releases or their original mod packs.

The published 0.4.0 Py Cold Chain Logistics release and Cold Chain Rework 1.0.x target Factorio 2.0. Their complete saves, including a game-engine upgrade from 2.0 to 2.1, are outside the release-source verification boundary. Historical migrations remain installed; no older save is deliberately blocked. Back up saves before upgrading or switching related mods. See [historical upgrade coverage](docs/historical-upgrade-coverage.md) for tested sources and limitations.

### Preservation limitations

- Items in the Pyanodons `py-nuclear` subgroup decay normally, regardless of refrigeration or freezing. With PyAlternativeEnergy, red-hot coke, time crystals, charged auogs and charged dingrits also retain their natural transformation timers. Refrigeration does not accelerate cooling; it simply leaves these timers alone. Other spoilable Py items, including acetaldehyde, remain eligible. Transport Drones native transit retains upstream freshness behaviour; cold-chain transit applies these exclusions.
- AAI loaders preserve observed resident stacks on their own lines, not connected belts. Inserters only recover spoilage when the same stack remains held across multiple scheduler checks. Quick transfers may finish before a second check and receive little or no benefit; blocked hands are more likely to benefit. See [inserter preservation measurements](docs/inserter-preservation.md).
- Space Age uses a shared hub inventory. Bay ranges are assigned in ascending entity unit-number order; this is a mod convention, not native bay-to-slot ownership.
- Polling cannot guarantee preservation of items that spoil before their first observation. The optional large-factory optimisation may further delay detection of count-neutral replacements.

## In-game settings

Legacy equipment and Space Age storage use configurable rates (0 stops spoilage, 1 is normal, 2–100 slows by the selected factor). Research-driven refrigeration and temperature-based deep freezing do not use those rates. Legacy capacity settings may be hidden when Py overrides them; generated equipment inherits its ordinary counterpart's capacity.

| Setting | Default | Purpose |
|---|---:|---|
| Small Fridge Capacity | 24 slots | Legacy refrigerator and logistic variants. |
| Large Fridge Capacity | 200 slots | Legacy freezing warehouse. |
| Space Freezing Warehouse Bonus Capacity | 20 slots | Freezing cargo bay bonus slots. |
| Refrigerator Preservation Rate | 5 | Legacy refrigerators. |
| Preservation Wagon Rate | 10 | Legacy preservation wagons. |
| Preservation Inserter Rate | 20 | Legacy held-stack preservation. |
| Freezing Warehouse Rate | 0 | Legacy powered warehouse preservation. |
| Space Age Storage Rate | 0 | Freezing bay bonus-slot preservation. |
| Power Consumption | 10 MW | Base freezer maintenance demand. |
| Power Capacity | 3000 MJ | Base stored energy. |
| Preservation Budget per Tick | 200 slots | Target inventory-processing work per tick. |
| Longest Refresh Gap | 300 ticks | Target upper interval for preservation passes; actual timing depends on workload and item spoilage. |
| Reaction Window | 30 ticks | Target interval for count checks that detect unannounced arrivals; may be shortened for fast-spoiling items. |
| Large Factory Optimisation | Off | Skip some full scans when item counts are unchanged. |
| Transport Drones (Continuous): transit spoilage | Native | Optional startup setting: native frozen freshness or cold-chain ageing based on the supply depot at pickup. |

Leave Large Factory Optimisation off unless the processing savings justify the risk of delayed item detection.

## Development

### Local testing on Windows

Use a portable Factorio installation separate from Steam. For an installation at `%USERPROFILE%\factorio-dev` and repository at `%USERPROFILE%\repos\github\pyColdChainLogistics`, create a junction in Command Prompt:

```bat
mklink /J "%USERPROFILE%\factorio-dev\mods\pyColdChainLogistics" "%USERPROFILE%\repos\github\pyColdChainLogistics"
```

Portable installation `config.ini`:

```ini
config-path=__PATH__executable__/../../config
use-system-read-write-data-directories=false
```

Launch the isolated installation:

```bat
cd /d "%USERPROFILE%\factorio-dev"
bin\x64\factorio.exe
```

The junction loads the working tree directly; no packaging step is required.

### Repository layout

Factorio loads the root entry points. `prototypes/` contains data-stage code, `shared/` cross-stage definitions, `script/` runtime logic and `compatibility/` integrations. Tests are in `tests/`, profiles and scenarios in `test-configs/`, standalone fixture mods in `test-fixtures/`, and developer tools in `scripts/`.

See [AGENTS.md](AGENTS.md) for contribution constraints and [TODO.md](TODO.md) for outstanding work.

### Automated tests

All nine required CI jobs run on every pull request and push to `main`, including documentation-only changes, to satisfy branch protection with genuine test results.

CI uses [Factorio Test](https://github.com/GlassBricks/FactorioTest) CLI 3.7.0, Node.js 22 and Factorio 2.1.25. Base, Space Age and standalone PyIndustry use the integration suite; Full Py and PyHardMode cover native and cold-chain drone transit. The standalone and Full Py Transport Drones profiles test upstream 2.1.15; PyHardMode retains 2.1.14 so both supported upstream versions are exercised. AAI prototype coverage spans six supported configurations, with runtime checks in representative profiles. CI checks historical save upgrades, release packaging and deterministic scheduler bounds. Performance comparisons and whole-factory UPS measurements are opt-in: dispatch **Core Tests** manually when a performance-sensitive change warrants them.

To run the Space Age suite locally with Node.js installed:

```bat
npm install --global factorio-test-cli@3.7.0
factorio-test run --config test-configs/space-age/factorio-test.json --factorio-path "%USERPROFILE%\factorio-dev\bin\x64\factorio.exe"
```

Each profile has a configuration and pinned mod lockfile under `test-configs/`. To download test mods, supply `FACTORIO_USERNAME` and `FACTORIO_TOKEN` (account token from [factorio.com/profile](https://factorio.com/profile)) as environment variables locally or repository Actions secrets in CI. These are not the Mod Portal edit API key.

Results, logs and benchmark reports are available from the workflow runs. Use generated test worlds, not personal saves.

## Releases

A deliberate version bump is the publication trigger. Prepare `info.json` and the matching player-facing `changelog.txt` in an approved release pull request. Once merged, the Release workflow runs after either Core Tests or AAI Loader Tests completes. It publishes only when both workflows have passed for the same main-branch push and all nine required checks pass for that exact commit. Ordinary merges without a version change do not publish anything.

The workflow builds the validated ZIP, uploads it to the Factorio Mod Portal, then creates the GitHub release and `v<version>` tag at the tested commit. GitHub receives the same ZIP and `release-source.txt` alongside the changelog-derived release notes. No version or changelog is generated automatically.

One-time setup: create a Factorio API key with **ModPortal: Upload Mods** permission at [factorio.com/profile](https://factorio.com/profile), and store it as the repository Actions secret `FACTORIO_MOD_PORTAL_UPLOAD_API_KEY`. The built-in GitHub token handles GitHub releases. The existing Edit Mods key remains separate.

If the release workflow fails, inspect the failed step and rerun it on the same commit. If the portal already contains the identical ZIP, upload is skipped and GitHub publication can continue; a conflicting ZIP or tag is an error, not something to overwrite. Review/remove an incomplete GitHub release draft before retrying. Do not start another version while a release is unresolved. Normal publication is automatic after an approved version bump is merged and both CI workflows pass for that exact main commit. The manual **Run workflow** input is reserved for an explicitly approved version already on `main` or recovery; it must match `info.json`. Ordinary merges without a version change do not publish.

#### Manual fallback


1. Update `info.json` and the matching entry in `changelog.txt`.
2. Merge after the required tests pass. Check the CI results for the resulting commit on `main` too; passing checks on the pull request head do not prove a different merge commit.
3. Update your clean local checkout and build:

   ```bat
   git switch main
   git pull --ff-only
   python scripts/release.py prepare --ref main
   ```

4. Only after the command succeeds, upload `build/release/pyColdChainLogistics_<version>.zip` to the [Factorio Mod Portal](https://mods.factorio.com/mod/pyColdChainLogistics/downloads). Keep `release-source.txt` with the publication record and use its exact commit when tagging the GitHub release.

The command uses Python's standard library and Git. It requires an explicit ref matching the checked-out commit, rejects tracked/staged/non-ignored untracked changes, and checks all nine required GitHub Actions results for that exact SHA through the public GitHub API. It packages committed Git blobs rather than working-tree files, including on Windows with line-ending conversion. It records the source commit and ZIP SHA-256 in `build/release/release-source.txt` and generates release notes for a manual GitHub release. The `prepare` command does not publish anything.

If the API is unavailable or any required check is not successful, preparation fails. Do not upload an older archive left in the output directory after a failed command. If required check names change, update the release verifier and the branch ruleset together.

### Mod Portal listing

Edit `mod-portal/metadata.json` and `mod-portal/description.md`. The release workflow uploads the mod ZIP and changelog; it does not update the listing summary or description. After a release is live, run [**Update Mod Portal Information**](https://github.com/gbjnewman/pyColdChainLogistics/actions/workflows/update-mod-portal-info.yml). Preview is the default; select **Publish** only after reviewing the preview.

Publishing requires a Factorio API key with **ModPortal: Edit Mods** permission stored as the repository Actions secret `FACTORIO_MOD_PORTAL_EDIT_API_KEY`. No release-upload permission is needed. Never commit credentials.

Preview locally:

```bat
python -m pip install -r scripts/requirements.txt
python scripts/update_mod_portal_info.py
```

## Origins and credits

This is an independent fork and continuation, not an official collaboration with or endorsement by the upstream projects unless explicitly stated.

- **[LightningMaster](https://github.com/lmst2/Fridge)** — creator of the original Fridge / Cold Chain Logistics mod and its refrigeration mechanics.
- **[Kabury](https://github.com/Kabury/coldchainrework)** — creator of Cold Chain Rework, a subsequent fork with Pyanodons compatibility and balancing work.
- **pybren** — Pyanodons adaptation and maintainer of Py Cold Chain Logistics.
- **Upstream Fridge contributors** — preservation features, fixes, and performance work incorporated into the current continuation.

The project draws on code, fixes, compatibility work, and ideas from those development lines. Original copyright and licence notices are retained. The copyright notice for pybren applies to their own contributions, not inherited code or artwork.

The refrigerator and warehouse sprites, shadows, icons and mod thumbnail are inherited from Fridge. Their original artwork provenance has not been independently established. Factorio assets and other third-party material remain subject to their respective rights and terms.

## Licence

MIT. See [LICENSE.txt](LICENSE.txt). Third-party rights are unaffected.
