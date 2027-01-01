# The wall that you hit opens first, and the switch that you look at works

Date: 2027-01-01. The walking bot (`tools/walk.mjs`) found these faults in the houses of the town.

## What changes for the player

- The wall that a rocket hits opens before all other parts of the house. Before, the hole was visible at once, but the wall could stop a shot or a player for 5 to 7 more frames.
- The switch in the middle of the view works. Before, a switch beside it could turn instead: the switch of the hall and that of the bathroom are 14 cm apart.

## The causes

**The hole.** Since 2026-12-30 the bodies of a house get their holes one after the other, one in a frame, so that a shell does not stop the picture. The order was that of the lists: the floors and the inner walls came first, and the outer wall came last. Now `_cut_first` in `game/territory/houses.gd` asks the physics what stands at the middle of the hole and puts it first. In 20 houses the wall was the 2nd to the 7th body.

**The bot and the hole.** The bot looked after 5 frames. Now it waits until `is_cut()` says that all bodies are ready.

**The switch.** `aim_switch` took the switch that was nearest to the eye, when the view passed it within 12 cm. From the side this was the neighbour. Now it takes the one nearest to the line of the view, and only a switch that looks at the eye: two switches can be back to back in one wall.

**Two wrong questions of the bot.**

- It looked for a place to press a switch at the very end of the reach (1.6 m), stopped 5 cm too far and told a fault. Now it goes to 1.35 m.
- It started its run against the wall in a wing of house 7001 that is a part of the bedroom, and so it was "in the house". Now it starts outside the plan of the building.

## Checks

- `game/tests/test_territory.gd`: the wall that was hit is the first body with a hole; two switches 14 cm apart and two switches back to back.
- The bot in 20 houses with faults (3236, 283, 617, 1435, 7001, 3359, 3547, 3130, 3417, 3221, 2697, 1973, 2055, 1084, 1713, 553, 6870, 4614, 819, 7479): 23 faults before, 2 now.

## Still open

Nobody comes from the road to the houses 3130 and 3359: an invisible wall stands along the middle of the road. It comes from the tile, where a hedge was planned on the road: the bushes were left out, but not their collision. The correction is in `kalkune-16` (`blender/detail_yard.py`).

No screenshots: the change is not visible.
