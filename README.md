# Py Cold Chain Logistics

**Redesigned 2.0.0 development**

This repository retains the existing `pyColdChainLogistics` mod identity and Mod Portal listing. The next major release is **2.0.0**; this is not a second mod or a new listing.

The gameplay and implementation are being redesigned around local refrigeration, stationary deep freezing and full-load, cargo-specific reusable freezer pods for long-haul logistics in vanilla Factorio and Pyanodons. The old implementation is not the design reference. Its perishable eligibility policy is the approved data reuse.

- [SPEC.md](SPEC.md) — authoritative product and engineering specification.
- [TODO.md](TODO.md) — implementation worklist and acceptance criteria.
- [AGENTS.md](AGENTS.md) — repository development instructions.

The 2.0.0 build is still in development. The Refrigerated Shed and Refrigerated Storehouse use the same refrigeration system and retain the inventory capacity, slot filters and bar of their PyIndustry counterparts. At base efficiency, the Storehouse draws 400 kW while cooling and 100 kW to maintain 5°C. The Shed draws 200 kW and 50 kW respectively.

Research progression, vanilla chest integration, stationary deep freezing and full-load pod recipes remain unfinished. Each filled-pod prototype will have a fixed native `weight` for rocket cargo restrictions. Historical-save migration is deferred until the new system is complete and verified.

## Py spoilage

With Py Alternative Energy installed, this mod sets the default for `py-enable-decay` to on. Factorio still uses your saved choice. The engine's spoilage feature alone does not activate Py's decay recipes and timers.

To enable decay, open **Settings → Mod settings → Startup**, enable decay under **Pyanodons Alternative Energy** and restart Factorio when prompted. The Factorio log reports the effective value as `[Py Cold Chain] py-enable-decay=true` or `false`.

## Development foundation

Factorio 2.1.25 is the initial minimum. The repository root is the mod root. This development build is for testing on fresh maps only.

GitHub Actions downloads the pinned headless engine. [Loading compatibility](.github/workflows/loading-compatibility.yml) installs the locked Py dependencies on the runners and reports map loading separately from Shed and Storehouse gameplay in Full Py and PyHardMode. No local game installation is needed for these checks.

Optional local checks with Python 3.10+ and Lua 5.2

```sh
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n 1 luac5.2 -p
lua5.2 tests/test_perishables.lua
lua5.2 tests/test_scheduler.lua
python3 tools/package_mod.py
```

Install `dist/pyColdChainLogistics_2.0.0.zip` into a **disposable** Factorio mods directory with the Space Age content enabled; create a fresh map. Do not load an existing save with this development build. The `.modfiles` allowlist excludes tests, tools and documentation. CI checks Lua syntax, packaging and a pinned Factorio headless fresh-map load with Space Age; that load does not establish Py compatibility or pod feasibility. No automatic publication.
