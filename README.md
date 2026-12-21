# Py Cold Chain Logistics

**Redesigned 2.0.0 development**

This repository retains the existing `pyColdChainLogistics` mod identity and Mod Portal listing. The next major release is **2.0.0**; this is not a second mod or a new listing.

The gameplay and implementation are being redesigned around local refrigeration, stationary deep freezing and full-load, cargo-specific reusable freezer pods for long-haul logistics. The old implementation is not the design reference. Its perishable eligibility policy is the approved data reuse.

- [SPEC.md](SPEC.md) — authoritative product and engineering specification.
- [TODO.md](TODO.md) — implementation worklist and acceptance criteria.
- [AGENTS.md](AGENTS.md) — repository development instructions.

The new implementation is not yet playable. Static equipment prototypes/recipes and the initial powered refrigeration, deep-freezing and in-machine charging runtime are implemented in development. Cargo-specific full-load recipe generation, energy research, gameplay balance and final loaded Full Py/PyHardMode verification remain outstanding. Rocket weight will be enforced by the fixed native `weight` property on each filled-pod prototype, not by a custom calculation. Historical-save migration is deliberately deferred until the new 2.0.0 system is complete and verified; it must not constrain the new design.

## Development foundation

Factorio 2.1.25 is the initial minimum. The root is the mod root. Pod capacity rules and equipment prototypes/recipes are specified or implemented. Initial powered preservation and in-machine charging are implemented; cargo-specific recipe generation, energy research, gameplay balance and final loaded Full Py/PyHardMode verification remain pending. This is not a playable release.

Run locally with Python 3.10+ and Lua 5.2:

```sh
find . -type f -name '*.lua' -not -path './.git/*' -print0 | xargs -0 -r -n 1 luac5.2 -p
python3 -m unittest discover -s tests -p 'test_*.py' -v
python3 tools/package_mod.py
```

Install `dist/pyColdChainLogistics_2.0.0.zip` into a **disposable** Factorio mods directory with the Space Age content enabled; create a fresh map. Do not load an existing save with this development build. The `.modfiles` allowlist excludes tests, tools and documentation. CI checks Lua syntax, packaging and a pinned Factorio headless fresh-map load with Space Age; that load does not establish Py compatibility or pod feasibility. No automatic publication.
