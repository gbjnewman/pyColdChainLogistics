# Pod feasibility lab

This is a disposable, independent Factorio test mod. It is not part of the gameplay implementation and must only be used in a new test save.

## Requirements

- Factorio **2.1.25 or later**
- Space Age enabled
- No Py mods are required for this API proof

## Install

Copy this directory to the Factorio mods directory and rename the destination folder to:

`pycoldchain-pod-feasibility_0.0.1`

Enable **Py Cold Chain Pod Feasibility Lab** and start a new test save. Do not load it into a live Py playthrough: the lab unlocks Space Age platform/quality capabilities for the player force and creates test entities around Nauvis coordinates 500,500.

The lab automatically tests:

1. Nested `item-with-tags` manifests through inventory insert, inventory transfer, export and import.
2. A script-controlled full-load pack/unpack round trip with one cargo quality and Factorio-native averaged freshness, plus reusable pod identity and stored energy.
3. Exact restoration of cargo quality and `spoil_percent`, including the native spoil result.
4. Factorio's use of fixed item-prototype `weight` values in inventory accounting and rocket cargo limits.
5. A normal assembling-machine recipe with `raise_on_crafted`: whether the input inventory can be snapshotted before crafting starts, when the output becomes visible to `RecipeCraftedEvent`, and whether the output's tags can be written in the event or on the following tick.
6. A real belt → burner inserter → chest transfer of a tagged filled pod.
7. Tagged pod insertion into the platform hub, platform structural mass reporting, and rocket cargo weight limits.
8. Save/load persistence of a tagged filled pod.

The recipe experiment checks that incompatible cargo quality is rejected, same-quality freshness values merge using Factorio's native average, and a rare pod can be packed with normal-quality cargo while retaining its rare item quality. The lab verifies engine behaviour only: distinct filled-pod prototypes contribute their explicitly assigned static `weight` values to inventory accounting, and rocket cargo rejects a deliberately overweight prototype. It does not define production pod capacity or calculate cargo weights. The event callback does not receive consumed ingredient stacks; the lab checks whether a pre-craft `on_tick` snapshot is available and whether the crafted output can be tagged.

## Commands

- `/cc-pod-proof-status` — print current PASS/FAIL/SKIP/PENDING results.
- `/cc-pod-proof-give` — put a tagged rare filled test pod in the player's inventory.
- `/cc-pod-proof-give-heavy` — put a deliberately overweight test item in the player's inventory.
- `/cc-pod-proof-inspect` — inspect tags, quality and native weight on the cursor, in player inventory, or in a selected entity's chest/cargo/rocket/platform inventory.

Search `factorio-current.log` for `[POD-FEASIBILITY]` for the full diagnostic output.

## Save/load check

1. Start a new test save and wait at least 25 seconds.
2. Run `/cc-pod-proof-status`. The `save-load-tags` check should still be PENDING.
3. Save the game and return to the main menu.
4. Reload that same save.
5. Run `/cc-pod-proof-status` again. The lab checks the tagged pod stored in the test chest and replaces PENDING with PASS or FAIL.

## Manual logistics checks

The automated belt/inserter test covers ordinary belt and chest movement. For the other native logistics paths:

1. Run `/cc-pod-proof-give`.
2. Put the pod in a cargo wagon, move the train, remove the pod and run `/cc-pod-proof-inspect` with the cargo wagon selected.
3. Put a tagged pod in a rocket silo, launch it to a platform, retrieve it from the platform hub and inspect it.
4. Run `/cc-pod-proof-give-heavy` and verify the overweight item is rejected by rocket cargo weight limits. The platform hub inventory does not expose `max_weight`; platform mass is structural mass, not cargo mass.

The lab attempts automatic checks against the rocket silo cargo inventory and the platform hub inventory. A SKIP means the required fixture was not available; it is not a pass.

## Interpretation

- **PASS** means the specific assertion ran successfully in the game.
- **FAIL** means the assertion ran and the requirement was not met, or the fixture failed to initialise.
- **SKIP** means the engine did not expose the relevant inventory in this fixture; perform the documented manual test.
- **PENDING** means the test needs a save/reload or its scheduled tick has not arrived.
- **INFO** records an observed engine behaviour or limitation; it is not a pass/fail assertion.

Do not treat documentation or static inspection as a runtime pass. The actual Factorio version and log must be recorded before accepting the feasibility gate.

## Headless CI

The repository CI creates a disposable save with only this lab and Space Age enabled, then reloads and runs 3700 ticks on the pinned Factorio 2.1.25 executable. It uploads the creation, runtime and extracted diagnostic logs. A failed assertion or missing required result fails the check; a recorded SKIP still leaves the corresponding logistics requirement unproven. The native recipe observation is not proof of correctness under all input timings. Manual logistics and final feasibility acceptance remain separate.
