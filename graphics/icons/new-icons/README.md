# Cold-chain badge artwork

These four PNGs are the approved master artwork for the mod's refrigeration and freezing badges:

- `thermal-mk1.png` — refrigeration tier 1
- `thermal-mk2.png` — refrigeration tier 2
- `thermal-mk3.png` — refrigeration tier 3
- `thermal-freezer.png` — freezing / deep-freezing

Each master is a 512 × 512 RGBA PNG with a transparent background. The production graphics helper uses these files directly.

Keep the master PNGs unchanged when adjusting their in-game presentation. Item/menu icon layers declare `icon_size = 512`; in-world sprite layers declare their 512 × 512 source dimensions and adjust `scale` to suit the entity footprint.

The original concept preview remains on the artwork source branch. It is not included in the mod's runtime graphics directory.
