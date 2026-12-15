# Py spoilage decisions

The native audit in [PR #79](https://github.com/gbjnewman/pyColdChainLogistics/pull/79) found 97 spoilable items in both pinned Full Py and PyHardMode (PyAE 3.2.12, PyHardMode 1.3.39, decay enabled). All 97 logged item records matched. Previously 76 were eligible and 21 nuclear items excluded.

The maintainer agreed to the proposed natural-transformation exceptions on 11 December 2026. In the merged implementation 72 remain eligible and 25 are excluded:

| Item | Natural result | Duration | Decision |
| --- | --- | --- | --- |
| redhot-coke | coke | 2 hours | Natural cooling; neither slowed nor accelerated |
| time-crystal | time-crystal | 1 hour | Natural timer rollover |
| charged-auog | auog | 4 hours | Natural loss of energetic state |
| charged-dingrit | dingrits | 6 hours | Natural loss of energetic state |
| py-nuclear subgroup (21 items in pinned pack) | Various | Various | Existing exclusion retained |

The four named exclusions are scoped to PyAlternativeEnergy. All preservation paths consult the same cached eligibility: inventory ranges (including wagon and platform ranges), inserter hands, loader lines, and platform count probes. No recurring prototype scan, scheduler change, or saved-data migration is introduced. Existing items keep their current spoil ticks; the mod stops granting further extensions, rather than attempting to reconstruct past elapsed time.

Other items remain eligible, including acetaldehyde (30 seconds), deliberate biological maturation/drying, and fictional biomaterials. Ordinary storage remains available when a player wants a useful natural transformation. Erbium oxide currently becomes impure erbium oxide after an hour; the upstream washer recipe reverses this at a water/processing cost. Retain preservation until a separate gameplay decision is made. The upstream [intermetallics recipe](https://github.com/pyanodon/pyalternativeenergy/blob/2209166ec087cc500cba2a354bbb3700b4683f91/prototypes/recipes/recipes-intermetallics.lua) consumes time crystals for metastable quasicrystals; PyAE's [decay rules](https://github.com/pyanodon/pyalternativeenergy/blob/2209166ec087cc500cba2a354bbb3700b4683f91/prototypes/decay/decay-updates.lua) set ordinary recipe outputs always fresh. The self-transformation test must observe deadline rollover, not a changed item identifier.

Native tests exercise the actual Py items in the existing storage decay matrix, blocked refrigerated inserter hands and a powered deep freezer. Existing wagon, AAI and Space Age scenarios exercise their shared preservation paths, but the pinned Py profiles do not enable Space Age and the AAI profiles do not enable Py decay; the new exceptions are not independently exercised with actual Py items in those two paths. This is a shared-policy change, not an assertion that arbitrary mod-pack combinations are supported. The audit JSON and report remain reproducible in CI. These player-visible changes were included in the 1.4.0 changelog. The published 1.3.1 entry remains historical and must not be rewritten.

[PR #80](https://github.com/gbjnewman/pyColdChainLogistics/pull/80) passed all nine CI checks on `93a9d72c44bad888fe3f78625ab5ff8c07912afa` ([Core Tests](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48720098025), [AAI Loader Tests](https://github.com/gbjnewman/pyColdChainLogistics/actions/runs/48720097856)). The native verification task is closed; erbium oxide and balance remain unchanged.
