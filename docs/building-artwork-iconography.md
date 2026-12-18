# Universal snowflake placeholder

**Status:** Approved temporary visual standard; implementation outstanding  
**Decision date:** 18 December 2026  
**Scope:** All player-facing cold-chain items, technologies and placeable equipment

## Direction

Use one simple, plain **snowflake** marker everywhere in pyColdChainLogistics. This is deliberately temporary placeholder art. The maintainer will review and commission/improve equipment-specific artwork after the functional equipment and research system is complete and can be inspected in-game.

Do not continue the MK1/MK2/MK3/FREEZER badge system.

## Universal assignment

Use the same snowflake asset and visual treatment on:

- vanilla steel and logistic cold-chain storage;
- PyIndustry sheds, storehouses, warehouses and deposits;
- legacy refrigerators and logistic refrigerators;
- powered freezer warehouses;
- all cold-chain preservation inserters;
- refrigerated cargo wagons;
- AAI loader variants;
- legacy Space Age preservation cargo and unloading bays only while still player-visible pending safe retirement;
- portable pods;
- portable pod packer and unpacker buildings;
- any other player-facing cold-chain item or placeable prototype found during the final audit;
- cold-chain research/technology and recipe icons where a cold-chain marker is appropriate;
- legacy cooling-unit items while they remain player-visible;
- refrigerated Transport Drones supply/request depots while that transitional integration remains supported.

The snowflake does not encode equipment tier or distinguish refrigeration from freezing. It is simply the family identifier. There are no separate MK badges, freezer badges, tier colours or bespoke artwork per equipment family.

Do not badge unrelated ordinary vanilla equipment. Hidden helpers, internal quality chests, power proxies and other non-player-facing entities do not need independent marks. Apply the same snowflake to refrigerated Transport Drones depots while the transitional integration remains supported; remove those marks with the integration at P6. Apply it to old platform bays only while they remain player-visible pending safe retirement; do not create new platform-bay artwork.

## Placeholder asset and implementation

The current repository contains tier-labelled master badge PNGs, not a standalone plain snowflake asset. Create or select one simple snowflake placeholder asset and use it for every supported cold-chain prototype.

- Reuse one shared icon-layer and in-world-overlay helper.
- Keep the underlying equipment/menu icon recognisable; add the same snowflake marker rather than replacing the original equipment icon.
- For in-world sprites, adjust only scale and position to fit different footprints and preserve legibility.
- Preserve source artwork, animation, direction/rotation, shadows, lights, quality tint, cargo hatches and equipment-specific visuals.
- Do not add recurring runtime work; the marker is entirely a data-stage visual.
- Do not spend time on polished or unique artwork.

## Retiring the previous badge family

The previous `thermal-mk1.png`, `thermal-mk2.png`, `thermal-mk3.png` and `thermal-freezer.png` assets are superseded. The current production graphics helper still references them, so they must not be deleted until the universal snowflake replacement is implemented and a complete reference search confirms the old files are unused.

After that replacement:

- remove old badge references from `prototypes/thermal-graphics.lua` and every prototype builder;
- remove the obsolete tier badge master PNGs and duplicate root-level copies when no references remain;
- update the asset README and this document;
- verify that every cold-chain item/menu icon and placed entity uses the same snowflake.

## Verification

Use representative Base, Full Py/PyHardMode, AAI Loader and Space Age configurations. Check one example from each materially different sprite structure: container, logistic container, inserter, cargo wagon, AAI loader, warehouse, portable pod and packer/unpacker. Existing platform bays are transitional migration sources, not target equipment.

Prototype checks should establish that the snowflake layer is present and the retired badge paths are absent. Manual inspection should confirm basic size/placement and that source artwork remains visible. This is a placeholder/readability check, not a final art review.

The maintainer will revisit polished artwork after the equipment and research system is built.
