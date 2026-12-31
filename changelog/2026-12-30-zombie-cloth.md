# Keep the pose of a jumping zombie at every distance

[Client PR #305](https://github.com/edgarMeinart/Kalkune/pull/305) · [Issue #274](https://github.com/edgarMeinart/Kalkune/issues/274) · [Earlier change to distant crowds](2026-12-30-crowd.md) · [Replacement cast in Blender](https://github.com/edgarMeinart/kalkune-16/pull/102)

When the Siren crouched, the hem of her dress stretched into long spikes behind her. This happened with both the current and replacement models. At a distance, the shader kept only the strongest bone at each vertex. Cloth near the pelvis could lose almost half of its connection to the moving leg.

## Follow the jump

A walk can start at any frame so a crowd does not march in step. The game used the same random start for a jump. A body could begin with the legs tucked and reach the ground with both feet still in the air.

The page that moves a zombie now uses its progress on the arc to set the time of `Leap`. A page that watches gets the airborne state over the network without its exact duration. It starts at takeoff and holds the last pose if the landing is late. It uses 0.95 seconds for an obstacle and 0.58 seconds for a lurker. A real attack lasts 0.49 to 0.675 seconds. A distant observer can see a difference, particularly when a lurker crosses a fence.

On landing, the observer plays the same `LeapLand` as the owner. The first 0.16 seconds let the knees take the impact. If the zombie starts to run, the next stride takes over. A stationary zombie can finish the recovery.

The changes are in `game/zombies/body.gd` and `game/zombies/zombies.gd`. The test in `game/tests/test_zombies.gd` exercises both pages. It measures the owner at 10, 30 and 60 Hz with four flight times. It checks takeoff, the apex, a late packet, a change of owner, a landing at rest and the first stride. The original game files stay compatible. The separate Blender change matches the feet and hands at the transition between the two actions.

### Takeoff to impact

The browser took 240 pictures of three jumps with the original and revised models. Each test drove the same flight once as the local simulation and once as an observer. The camera follows the height of the body. The columns show the previous clock on the left and the new clock on the right. From the top down, the rows show lift-off, maximum height, the last percent of the descent and 67 ms after contact.

The Lurker jumps for 635 ms. At the top of the arc, the observer was 54.7% of the way through the clip because the estimate is 580 ms. The page that knows the flight duration reached exactly 50% on all three jumps.

![Lurker jump on the page that simulates it](img/2026-12-30-zombie-cloth/flight.webp)

![Siren jump on the observing page](img/2026-12-30-zombie-cloth/peer.webp)

## The same landing in the browser

The original is on the left in each pair. The fix is on the right. The first pair brings the far mesh up to 3.25 m for inspection. Both use the current game files and frame 5 of `LeapLand`.

![The far mesh on landing before and after the change](img/2026-12-30-zombie-cloth/hem.webp)

The two rows below use the levels the game chose at 9.6 m and 25.5 m. Both rows are enlarged crops of the 1600 × 1000 game. The gun is hidden in all the pictures.

![The same landing at both real distances](img/2026-12-30-zombie-cloth/distance.webp)

The following pairs use the replacement Siren at the same place. They show the far mesh at 3.25 m while she gets up from her back and while she lands.

![Getting up](img/2026-12-30-zombie-cloth/rise.webp)

![Landing](img/2026-12-30-zombie-cloth/landing.webp)

## How it works

The worker in `web/src/zombieRig.js` starts with the same cutoffs. The middle level keeps weights of one fifth or more. The far level keeps the strongest weight, including ties. It checks where taking away a weaker bone would pull the vertex. If the estimated displacement exceeds 36 mm or 96 mm, respectively, it tries again with the next bone. These distances each project to about two pixels at the start of the corresponding level at 720p and 72° vertical field of view.

The worker samples five poses per second and the last frame of each clip. For each pair of bones, it keeps the poses with the greatest difference in each of the three axis directions and the greatest difference in translation. The calculation runs once per mesh on load. `game/zombies/rig.gd` tells `body.gdshader` which rigs have already gone through this step. Older packs keep the previous shader rule. The game uses one shader as before.

## Checks and limits

- `tools/check.sh` passed 29,628 assertions across 76 Godot suites, 212 web tests, 13 MCP tests and 67 Python tests on main at `c59b958e` with this change. Debug and release web exports passed. New tests in `web/test/zombieRig.test.mjs` check a hem and a knee with the same weights, a translation, a tie, an unsorted blend and an unchanged near mesh. `game/tests/test_zombies.gd` checks the material on all three levels.
- The local browser captured 64 views at eight poses, two distances, two sets of models and two builds. The locked files, binary clips, near meshes, hit tables and animation palettes were identical within each comparison.
- A separate measurement applied all retained frames to each vertex of both lower levels. It compared each result with the full blend on the **same mesh**. There were 149,870,862 samples from the current cast and 135,964,977 from the replacements. The table shows the largest displacement in any frame. The last column counts the bone influences still removed out of the ones removed before.

| Cast | Level | Before | After | Savings retained |
|---|---|---:|---:|---:|
| Current | Middle | 378.6 mm | 52.5 mm | 22,757 / 25,674 |
| Current | Far | 788.3 mm | 135.9 mm | 21,720 / 23,938 |
| Replacement | Middle | 356.8 mm | 40.8 mm | 21,574 / 23,559 |
| Replacement | Far | 759.9 mm | 113.0 mm | 18,332 / 20,231 |

The worker estimates motion from samples. A frame between them can exceed the target. For these clips the largest measured displacement projects to 2.89 pixels or less at the nominal transitions. This estimate uses the length of the 3D displacement at the body’s distance. It excludes differences in topology between levels, additive hits and ragdolls. The game still uses a coarse mesh at long range.

## Cost in the browser

The same yard in Chromium drew 128 bodies, with 22 near, 58 middle and 48 far. Both builds used Godot 4.7.2 on `43cf9ce`, ANGLE OpenGL and an RTX 4060 Ti at 1280 × 720. The comparison used 7,000 frames per configuration with the order reversed halfway through. The table gives the median of fourteen groups of 500 frames. The test checked the size of the 3D viewport before the first group and after every group. Each arrow compares the original cutoff with the new filter.

| Models | Median frame | 95th percentile | Median change |
|---|---:|---:|---:|
| Current | 9.35 → 9.25 ms | 12.90 → 12.90 ms | -1.07% |
| Replacement | 9.40 → 9.30 ms | 13.15 → 13.00 ms | -1.06% |

In a separate test of the worker the median time to prepare all seven ordinary rigs changed from 1,045 to 1,077 ms over five warm pairs. The game pays this cost once when it loads the models.
