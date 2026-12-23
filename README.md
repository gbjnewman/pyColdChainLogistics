# Py Cold Chain Logistics

**Redesigned 2.0.0 development**

This repository retains the existing `pyColdChainLogistics` mod identity and Mod Portal listing. The next major release is **2.0.0**; this is not a second mod or a new listing.

The gameplay and implementation are being redesigned around local refrigeration, stationary deep freezing and full-load, cargo-specific reusable freezer pods for long-haul logistics in vanilla Factorio and Pyanodons. The old implementation is not the design reference. Its perishable eligibility policy is the approved data reuse.

- [SPEC.md](SPEC.md) — authoritative product and engineering specification.
- [TODO.md](TODO.md) — implementation worklist and acceptance criteria.
- [AGENTS.md](AGENTS.md) — repository development instructions.

The new implementation is not yet playable. Static equipment prototypes and recipes now exist for vanilla and Py configurations. The Refrigerated Shed is integrated with the shared refrigeration runtime; Storehouse integration, remaining building lifecycles, stationary deep-freezing and pod behaviour, and cargo-specific full-load recipe generation remain incomplete. Rocket weight will be enforced by the fixed native `weight` property on each filled-pod prototype, not by a custom calculation. Historical-save migration is deliberately deferred until the new 2.0.0 system is complete and verified; it must not constrain the new design.

## Py spoilage

With Py Alternative Energy installed, this mod sets the default for `py-enable-decay` to on. Factorio still uses your saved choice. The engine's spoilage feature alone does not activate Py's decay recipes and timers.

To enable decay, open **Settings → Mod settings → Startup**, enable decay under **Pyanodons Alternative Energy** and restart Factorio when prompted. The Factorio log reports the effective value as `[Py Cold Chain] py-enable-decay=true` or `false`.

## Development foundation

Factorio 2.1.25 is the initial minimum. The root is the mod root. Pod capacity and cargo recipe generation are not currently implemented. Equipment prototypes and recipes are present; the Refrigerated Shed runtime integration is implemented, while Storehouse integration, deep-freezing/pod behaviour and final loaded Full Py/PyHardMode verification remain pending. This is not a playable release.

GitHub Actions downloads the pinned headless engine. [Loading compatibility](.github/workflows/loading-compatibility.yml) installs the locked Py dependencies on the runners and reports map loading and Shed gameplay separately. No local game installation is needed for these checks.

Optional local checks with Python 3.10+ and Lua 5.2

```sh
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n 1 luac5.2 -p
lua5.2 tests/test_perishables.lua
lua5.2 tests/test_scheduler.lua
python3 tools/package_mod.py
```

Install `dist/pyColdChainLogistics_2.0.0.zip` into a **disposable** Factorio mods directory with the Space Age content enabled; create a fresh map. Do not load an existing save with this development build. The `.modfiles` allowlist excludes tests, tools and documentation. CI checks Lua syntax, packaging and a pinned Factorio headless fresh-map load with Space Age; that load does not establish Py compatibility or pod feasibility. No automatic publication.
