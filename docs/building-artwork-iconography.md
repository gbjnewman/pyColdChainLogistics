# Building artwork iconography

**Status:** Initial building implementation merged; follow-up equipment audit remains  
**Scope:** pyColdChainLogistics placeable buildings and their generated variants  
**Last updated:** 15 December 2026

## Purpose

Give the mod's placeable buildings clear, size-appropriate in-world markings that connect their appearance to the existing item/menu icon language. These are small decals or identification plates on the building artwork, not full menu icons pasted over the sprite.

This is a visual/readability change only. It must not change gameplay, recipes, research progression, prototype identifiers, save data or runtime behaviour.

## Visual rules

- Reuse the existing `thermal-mk1.png`, `thermal-mk2.png`, `thermal-mk3.png` and `thermal-mk4.png` badges.
- Mk1–Mk3 identify refrigeration tiers. They do not use a snowflake.
- Mk4's existing `F + snowflake` badge identifies freezing/deep freezing. Reserve the snowflake for that capability.
- Place marks on the primary building body, normally near an upper corner. Scale and position from the entity footprint: compact on 1x1 containers, progressively larger on warehouses and cargo bays.
- Preserve the source artwork, tint, shadows, lights, animation and direction handling. Add a separate overlay layer rather than editing or recolouring the source image.
- For layered Space Age cargo-bay graphics, mark the main `object` layer only. Do not mark shadows, connection tiles or cargo hatches.
- Do not add recurring runtime work. Marks are data-stage sprite layers.

## Initial implementation (merged in PR #121)

The first implementation block covers the main storage-building families and freezing logistics structures:

- Mk1–Mk3 variants of vanilla steel/logistic chests and PyIndustry storage buildings.
- The PyIndustry deep-freezing warehouse and the non-Py fallback freezer.
- Refrigerated Transport Drones supply/request depot buildings (Mk1–Mk3).
- The legacy powered freezing warehouse.
- Space Age freezing cargo bay and unloading bay, including their platform artwork.
- The visible platform-freezing technology and the corresponding freezing item/menu icons.

The existing internal Transport Drones quality chests and the hidden warehouse power proxy are helper entities, not independently placeable player buildings, so they do not receive separate marks.

**Implementation record:** PR #121 merged on 15 December 2026 as `4745ae24f26d5be00566a4dcef108aaf440625c6`. All nine required CI jobs passed on PR head `a0f357fdfd86ac55772851b0cbd8297d1be7542e`. The prototype audit confirms that the expected menu and in-world badge layers are present in generated prototypes. It does not establish in-game placement or legibility; retain the normal-zoom visual inspection as a separate manual check.

## Follow-up audit

These are the remaining art tasks. Other placeable equipment uses different artwork structures and should be handled separately rather than forcing a generic badge onto unsuitable sprites:

- AAI loaders.
- Inserters.
- Cargo wagons and other rolling stock.
- The legacy refrigerator and its logistic variants.

Do not label un-tiered legacy refrigeration equipment as Mk1 merely because its default preservation rate matches Mk1. Its rate is configurable and the legacy item is not a thermal-tier prototype. Do not apply the snowflake to refrigeration-only equipment.

## Verification

The existing prototype audit should verify both menu badges and in-world sprite overlays for representative base, PyIndustry, Transport Drones and Space Age configurations. A passing prototype check confirms the badge layer is present in the generated prototype data; visual placement and legibility still require an in-game inspection at normal zoom.

No gameplay or save-compatibility tests are needed for a sprite-only change, but the repository's required CI matrix must pass on the exact pull-request commit.
