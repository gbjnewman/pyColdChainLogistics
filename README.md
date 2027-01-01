# Py Cold Chain Logistics

**Redesigned 2.0.0 development**

This repository retains the existing `pyColdChainLogistics` mod identity and Mod Portal listing. The next major release is **2.0.0**; this is not a second mod or a new listing.

The gameplay and implementation are being redesigned around local refrigeration, stationary deep freezing and full-load, cargo-specific reusable freezer pods for long-haul logistics in vanilla Factorio and Pyanodons. The old implementation is not the design reference. Its perishable eligibility policy is the approved data reuse.

- [SPEC.md](SPEC.md) — authoritative product and engineering specification.
- [TODO.md](TODO.md) — implementation worklist and acceptance criteria.
- [AGENTS.md](AGENTS.md) — repository development instructions.

## Local refrigeration

Research **Thermal Engineering** to slow spoilage of loose goods. Each refrigerator keeps the capacity, filters and inventory bar of its ordinary counterpart. At base efficiency, all three cool to 5°C.

| Refrigerator | Cooling | Maintaining 5°C |
|---|---:|---:|
| Refrigerated Steel Chest (vanilla) | 100 kW | 25 kW |
| Refrigerated Shed (Py) | 200 kW | 50 kW |
| Refrigerated Storehouse (Py) | 400 kW | 100 kW |

Hover over a refrigerator to see its temperature in °C and operating state in Factorio's status display. The first power reading is pending until the scheduler visits the building. Each visit updates the reading using power received since the previous visit, so changes on the grid can take time to appear. The display distinguishes cooling, maintenance, partial power and power loss.

Deep freezing is reserved for sealed pods. This development build hides Cryogenic Engineering, freezers and pod equipment from normal progression until packing and powered storage are ready. Each filled-pod prototype will have a fixed native `weight` for rocket cargo restrictions. This build does not migrate existing saves.

## Py spoilage

With Py Alternative Energy installed, this mod sets the default for `py-enable-decay` to on. Factorio still uses your saved choice. The engine's spoilage feature alone does not activate Py's decay recipes and timers. Refrigerators show a separate warning when this setting is off, even if other items can still spoil.

To enable decay, open **Settings → Mod settings → Startup**, enable decay under **Pyanodons Alternative Energy** and restart Factorio when prompted. The Factorio log reports the effective value as `[Py Cold Chain] py-enable-decay=true` or `false`.

## Development foundation

Factorio 2.1.25 is the initial minimum. The repository root is the mod root. This development build is for testing on fresh maps only.

GitHub Actions downloads the pinned headless engine. [Loading compatibility](.github/workflows/loading-compatibility.yml) installs the locked Py dependencies on the runners and reports map loading separately from refrigerator gameplay in vanilla, Space Age, Full Py and PyHardMode. No local game installation is needed for these checks.

Optional local checks with Python 3.10+ and Lua 5.2

```sh
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n 1 luac5.2 -p
lua5.2 tests/test_perishables.lua
lua5.2 tests/test_scheduler.lua
python3 tools/package_mod.py
```

Install `dist/pyColdChainLogistics_2.0.0.zip` into a **disposable** Factorio mods directory with the Space Age content enabled; create a fresh map. Do not load an existing save with this development build. The `.modfiles` allowlist excludes tests, tools and documentation. CI checks Lua syntax, packaging and a pinned Factorio headless fresh-map load with Space Age; that load does not establish Py compatibility or pod feasibility. No automatic publication.
