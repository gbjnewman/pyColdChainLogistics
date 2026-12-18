# Cold-chain visual identity and in-world badge standard

**Status:** Approved master artwork; badge assignment is being revised for unified stationary-storage progression  
**Scope:** Every player-facing cold-chain placeable entity and its associated item/menu representation  
**Last updated:** 18 December 2026

## Purpose

Give players an immediate, consistent visual way to recognise cold-chain equipment in menus and in the world. Badges identify the cold-chain family and, where a real equipment tier exists, its tier or freezing capability.

The new research progression removes separate MK1/MK2/MK3 stationary storage buildings. Their visual identity must therefore communicate "cold-chain storage" without falsely assigning a tier. Tier labels remain appropriate for handling/transport equipment that still has separate tiered prototypes.

## Approved badge artwork

The uploaded artwork remains the approved badge master family:

| Badge asset | Meaning |
| --- | --- |
| `thermal-mk1.png` | Refrigeration tier 1, only on equipment that retains an actual MK1 tier |
| `thermal-mk2.png` | Refrigeration tier 2, only on equipment that retains an actual MK2 tier |
| `thermal-mk3.png` | Refrigeration tier 3, only on equipment that retains an actual MK3 tier |
| `thermal-freezer.png` | Equipment whose actual role is freezing/deep-freezing |

The four supplied files are 512 × 512 RGBA PNGs with transparent backgrounds. They were uploaded on branch `art/archive-industrial-tier-badge-concepts` (commit `d815ea24c30b07adae802ff101b0780a7c0a6785`) and are preserved unchanged in `graphics/icons/new-icons/` on `main`.

The snowflake is an intentional shared motif across the new badge family. **It is not reserved exclusively for the freezer badge.** The MK1, MK2 and MK3 badges retain their snowflake artwork; the tier label and distinct badge construction communicate the tier. The freezer badge communicates the separate freezing/deep-freezing role.

Do not revert to the previous tiny badges or redesign the supplied artwork back into the old visual language. Preserve the uploaded master assets. Any technical scaling or derived output must retain the approved artwork and its visual identity.

### New stationary-storage mapping

Stationary cold-chain storage now has research progression rather than separate MK1/MK2/MK3 building variants. It needs one **untiered cold-chain identity badge**. The exact master asset/derived art for that identity is still an open artwork decision; do not invent a mapping by reusing MK1 or FREEZER.

- Use the untiered cold-chain mark on canonical refrigerated storage facilities and legacy refrigerator/logistic variants.
- Use the FREEZER mark only on a facility or item that actually provides the powered deep-freezing capability.
- Do not show MK1/MK2/MK3 on stationary storage merely because its preservation efficiency changes with force research.

The current production graphics helper assigns tier badges to generated tier variants. That mapping must be updated when the canonical stationary-storage prototypes are introduced. Tiered inserters, cargo wagons and AAI loaders retain their MK badges unless their progression is separately redesigned.

## Badge assignment

Assign badges from the actual cold-chain prototype role and capability:

- MK1, MK2 and MK3 identify corresponding refrigeration tiers only where distinct tiered equipment prototypes remain.
- The untiered cold-chain mark identifies stationary refrigerated storage whose performance changes through research.
- FREEZER identifies equipment whose role actually includes freezing/deep-freezing.
- Do not infer a tier solely from a default preservation rate or a technology level.
- Include untiered legacy refrigeration equipment in the audit, but do not silently label it MK1.
- If a prototype genuinely combines capabilities or does not fit these mappings, record the case during the audit instead of inventing a mapping.

## Coverage

The rollout covers every player-facing cold-chain placeable entity and its associated item/menu icon across supported configurations. Audit and mark, where present:

- Canonical vanilla steel and logistic cold-chain storage.
- Canonical PyIndustry shed, storehouse, warehouse and deposit storage roles.
- Deep-freezing warehouses and other freezer-class structures.
- Space Age freezing cargo bays, unloading bays and platform-facing artwork.
- AAI Loader cold-chain variants or equipment explicitly adapted by this mod.
- Cold-chain-specific inserter variants or inserter equipment that the mod makes part of its cold-chain offering.
- Cargo wagons and other rolling stock with cold-chain variants or functionality.
- The legacy refrigerator and its logistic variants.
- Any additional player-facing cold-chain buildings or equipment found by the prototype audit.

The Transport Drones refrigerated depot integration is scheduled for retirement after portable pods replace it and the existing-save policy is proven. Do not expand its artwork scope during that transition.

Do not badge unrelated vanilla equipment merely because it can interact with a cold-chain building. Hidden helpers, internal quality chests and power proxies are not independently player-facing entities and do not need their own marks.

The item/menu icon and the in-world representation should use the same badge assignment wherever both surfaces exist. The in-world mark is important: a player should be able to recognise the cold-chain role of the placed equipment without opening its menu.

## In-world artwork rules

- Put the badge on the primary visible body or another clear, player-visible part of the equipment.
- Adapt size, position and treatment to the actual sprite, footprint and equipment type. A building decal, inserter mark and rolling-stock plate need not use identical placement.
- Keep the badge recognisable at normal gameplay zoom and avoid obscuring important source-art details.
- Preserve the original artwork, animation, direction/rotation handling, visual variations, quality tint, shadows, lights, connection tiles and cargo hatches.
- Use a separate overlay or another Factorio-supported visual layer. Do not replace upstream artwork simply to make room for a badge.
- For sprites without a directly exposed body layer, use an appropriate supported visualisation mechanism while preserving existing visualisations.
- Keep this work in the data stage. Do not add recurring runtime scans, tick handlers or other runtime cost.
- Respect optional integrations and derive the final badge target from the prototypes actually loaded in each supported configuration.

## Implementation and verification

The work is split into reviewable blocks:

1. **Visual standard:** retain the approved master artwork and define truthful role/tier mappings.
2. **Shared integration:** preserve the uploaded master PNGs and use the shared graphics helper for menu icons and in-world marks.
3. **Stationary-storage remapping:** remove MK badges from canonical storage and apply the untiered cold-chain identity mark; reserve FREEZER for actual deep-freezing facilities.
4. **Tiered handling equipment:** retain MK badges on tiered inserters, cargo wagons and AAI loaders, including equipment-specific sprite structures.
5. **Visual verification:** inspect representative menu icons and in-world marks at actual UI size and normal gameplay zoom; verify placement on materially different sprite families.
6. **Closeout:** reconcile this document and `TODO.md` against the implementation.

Prototype checks can confirm that the correct badge layer is present in generated prototypes; they cannot prove that it is positioned well or legible in-game. Manual visual inspection remains necessary. Run the existing required CI matrix on the exact PR commit. Keep testing proportionate to this visual/readability work; no gameplay or save-migration test expansion is needed unless implementation evidence identifies a behavioural risk.

## Existing implementation status

PR #121 introduced the first storage/freezing in-world marks using the previous badge artwork. The shared graphics helper now selects the approved MK1/MK2/MK3/FREEZER assets. This rollout added entity-anchored in-world marks to generated tiered inserters, cargo wagons and AAI loaders while leaving their original directional, animated and rolling-stock artwork intact.

The old MK badge assignment to tiered stationary storage is superseded by the approved research progression. The canonical storage prototype work must replace those assignments with one untiered cold-chain identity mark. The exact mark is still to be selected. Untiered legacy refrigerators, logistic refrigerators, preservation wagons and preservation inserters remain in the audit because the supplied MK badge family does not truthfully identify them as a numbered tier.
