# Fewer late frames in a drive through the town

Date: 2026-12-30.

## The fault

In a drive at 20 m/s about 7 to 10 % of the frames were late. Two works made most of the avoidable part:

- The grass wants to know how high the ground of each patch of 4 m is. It sent a ray of 80 m through the whole world for each new patch. A full row of patches is new at one time. After a crater it measured all patches again in one step.
- The inside of the houses: the plan of the rooms, the panes, the lamps and the doors often ran in the same frame. The list of the lamps read all rooms again for each kind of lamp.

## What changes

- The grass measures 3 patches in a step of the physics, the nearest first. Until then a patch has the height of its neighbour, or its own old height after a crater. Only the distance to the patch uses this number.
- One large work for the houses runs in a frame. The panes become solid house by house, the nearest first. A house nearer than 10 m does not wait. A door that turns still moves in each frame.
- The list of the lamps reads the rooms once.

## Checks

A flight of 60 s over 1200 m of the town at 20 m/s, the same way each time. Linux, Chrome, half speed of the processor, three times before and three times after, in turn. The time is what the long frames have more than a usual frame.

| | before | after |
| --- | --- | --- |
| inside of the houses | 357, 387, 435 ms | 45, 48, 43 ms |
| plants in the physics step | 206, 270, 206 ms | 23, 16, 14 ms |
| late frames of 2111 | 140, 138, 156 | 105, 94, 99 |

- No other part grew. The mean frame is as long as before.
- The old and the new list of the lamps are equal in 60 random states of the rooms.
- The grass looks the same from the ground and from 14 m above it.
- Tests: `territory`, `plants`, `lamps`, `doors`.

Not measured: a real drive in a vehicle, and a Mac.

## Repair on the same day

When a tile of the town came or went, the grass lost the heights of its patches and did not measure them again. So it used a guess for the distance to a patch. Now the old heights hold until the new ones are measured, as after a crater. The test `plants` does this with a tile that comes and one that goes.
