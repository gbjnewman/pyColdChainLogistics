# Cold-chain visual identity and in-world badge standard

**Status:** Approved visual direction; tiered inserter, cargo-wagon and AAI-loader world badges implemented; untiered legacy mapping and visual inspection outstanding  
**Scope:** Every player-facing cold-chain placeable entity and its associated item/menu representation  
**Last updated:** 15 December 2026

## Purpose

Give players an immediate, consistent visual way to recognise cold-chain buildings and equipment in menus and in the world. Badges identify the cold-chain family and its tier or freezing capability. Apply them across the mod's player-facing equipment, not only the original storage-building subset.

This is a visual/readability change. It must not change gameplay, recipes, research progression, prototype identifiers, save data, preservation behaviour or runtime scheduling.

## Approved badge artwork

The new uploaded artwork is the approved badge family and replaces the previous small badge designs as the visual standard:

| Badge asset | Meaning |
| --- | --- |
| `thermal-mk1.png` | Refrigeration tier 1 |
| `thermal-mk2.png` | Refrigeration tier 2 |
| `thermal-mk3.png` | Refrigeration tier 3 |
| `thermal-freezer.png` | Freezing / deep-freezing equipment |

The four supplied files are 512 × 512 RGBA PNGs with transparent backgrounds. They were uploaded on branch `art/archive-industrial-tier-badge-concepts` (commit `d815ea24c30b07adae802ff101b0780a7c0a6785`) and are now preserved unchanged in `graphics/icons/new-icons/` on `main`.

The snowflake is an intentional shared motif across the new badge family. **It is not reserved exclusively for the freezer badge.** The MK1, MK2 and MK3 badges retain their snowflake artwork; the tier label and distinct badge construction communicate the tier. The freezer badge communicates the separate freezing/deep-freezing role.

Do not revert to the previous tiny badges or redesign the supplied artwork back into the old visual language. Preserve the uploaded master assets. Any technical scaling or derived output must retain the approved artwork and its visual identity.

The production graphics helper uses these four master files directly for generated item/menu icons and in-world marks. Menu layers declare the source size as 512 pixels; in-world sprites use the full 512 × 512 source and scale it relative to the existing 64-pixel world-space reference so the artwork is not cropped. Tiered inserters, cargo wagons and AAI loaders use entity-anchored stateless overlays rather than rewriting their directional or moving artwork. Final placement and legibility still require in-game inspection. The earlier root-level badge files are retained during the wider audit; remove them only after a complete reference check proves they are unused.

## Badge assignment

Assign badges from the actual cold-chain prototype role and tier:

- MK1, MK2 and MK3 identify their corresponding refrigeration tiers.
- FREEZER identifies equipment whose role is freezing or deep-freezing.
- Do not infer a tier solely from a default preservation rate.
- Include untiered legacy refrigeration equipment in the full audit, but do not silently mislabel it as MK1. If none of the supplied badges truthfully represents an untiered prototype, record that mapping gap for an explicit design decision rather than assigning a misleading tier.
- If a prototype genuinely combines capabilities or does not fit these mappings, record the case during the audit instead of inventing a mapping.

## Coverage

The rollout covers every player-facing cold-chain placeable entity and its associated item/menu icon across supported configurations. Audit and mark, where present:

- Vanilla steel and logistic chest cold-chain variants.
- PyIndustry storage buildings and their generated cold-chain variants.
- Deep-freezing warehouses and other freezer structures.
- Refrigerated Transport Drones supply/request depots.
- Space Age freezing cargo bays, unloading bays and platform-facing artwork.
- AAI Loaders cold-chain variants or equipment explicitly adapted by this mod.
- Cold-chain-specific inserter variants or inserter equipment that the mod makes part of its cold-chain offering.
- Cargo wagons and other rolling stock with cold-chain variants or functionality.
- The legacy refrigerator and its logistic variants.
- Any additional player-facing cold-chain buildings or equipment found by the prototype audit.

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

1. **Visual standard (this document):** record the approved assets, meanings, mapping rules and full coverage.
2. **Shared integration (implemented):** preserve the uploaded master PNGs in the repository and use the approved badge mapping in the shared graphics helper for menu icons and in-world marks.
3. **Full entity audit and application:** cover all player-facing cold-chain buildings and equipment listed above, including equipment-specific sprite structures.
4. **Visual verification:** inspect representative menu icons and in-world marks at actual UI size and normal gameplay zoom; verify placement on materially different sprite families.
5. **Closeout:** reconcile this document and `TODO.md` against the implementation.

Prototype checks can confirm that the correct badge layer is present in generated prototypes; they cannot prove that it is positioned well or legible in-game. Manual visual inspection remains necessary. Run the existing required CI matrix on the exact PR commit. Keep testing proportionate to this visual-only change: no gameplay or save-migration test expansion is needed unless implementation evidence identifies a behavioural risk.

## Existing implementation status

PR #121 (`4745ae24f26d5be00566a4dcef108aaf440625c6`) introduced the first storage/freezing in-world marks using the previous badge artwork. The shared graphics helper now selects the approved MK1/MK2/MK3/FREEZER assets instead. This rollout adds entity-anchored in-world marks to generated tiered inserters, cargo wagons and AAI loaders, while leaving their original directional, animated and rolling-stock artwork intact. Prototype checks establish that the expected badge and source dimensions are present, but do not establish in-game placement or legibility. Untiered legacy refrigerators, logistic refrigerators, preservation wagons and preservation inserters remain in the audit because the supplied badge family does not yet have an agreed honest mapping for them.
