# The walls round the player are there before he walks

Date: 2027-01-01.

## The fault

On a slow computer the collision of the town needed more than 2 minutes: one body came in each frame, about 2300 in all. A player could go through a wall or a fence that he saw.

## The causes and what changes

- **The time.** The work on new tiles had 2 ms of each frame, also when a frame took 50 ms. Now it has a share of the last frame: 12 %, and 35 % while the ground near the player is missing and until the whole neighbourhood is there for the first time (at most 20 ms). The bodies in the 9 squares of 32 m round the player get up to 6 ms of their own, whatever else the frame does.
- **The order.** The squares went in rings round the eye. Now the 9 squares round the player come first, the nearest one before the others, and then the rings round the place where he goes (at least 32 m before him).
- **The player waits for more.** He already stood still while the ground under him or the room was missing. It did not count: a fence, the tile beside his own, and a house of another tile that stands over its border. Now these count too (`ready_at` with a height in `game/territory/territory.gd`).
- **The wall that was hit opens first, always.** The physics engine tells the bodies near a hole in any order, and the lining of a wall lies within 0.3 m of it. So the lining opened first now and then, and a test failed on GitHub. Now the body at the place of the hit itself goes before those beside it.

## Measurement

The territory without a window, each frame with 40 ms of other work, the start in the street at (-60, -300):

| | Before | Now (two runs) |
| --- | --- | --- |
| All bodies round the player | after 117 frames, 6.7 s | after 6 and 8 frames, 0.5 and 0.6 s |
| All bodies of the 20 tiles | 1532 of 4776 after 3500 frames, 171 s | 4776 after 138 and 145 frames, 14 and 10 s |
| A frame on average | 49 ms | 66 to 102 ms until all is there |

The longer frames end when the neighbourhood is there for the first time. It was not measured in the browser.

## Checks

`game/tests/test_territory.gd`: the order of the squares and the share of the frame; a fence, and a wall of a house over the border that do not exist yet hold the player.

No screenshots: the change is not visible.
