# The torch shows a friend as he is

Date: 2026-12-31.

## The fault

By night a friend 2 to 3 m away looked white and naked in the light of the torch. At 1 m he was a black figure.

His clothes were there. The light of the torch is one point, 1.5 m before the eye. A friend at 2 m stood half a metre from it, so his dark coat was white and the folds of the cloth went away. A friend at 1 m stood before this point, so it shone on his far side.

## What changes

- The light of a torch has a lower limit near its point (`lamplight.gdshaderinc`).
- The own torch shines from a place before each person who stands near in the view: a friend, a player or a zombie (`Devices.reach_to`). When he goes away, the light goes back to its place in half a second.

The old man and the old woman at 0.7, 1.1, 1.8 and 3 m. Before is above, now is below:

![](img/2026-12-31-torch-near/torch.webp)

## Checks

- We looked at all 22 bodies by day and in the torch. None had a missing picture.
- White walls in a room were too bright in the torch. They are now about 15 % darker, and the ground outside is 11 % darker near the player.
- `game/tests/test_weapons.gd`: the light stands before a friend at 1.1 m. A person at 3 m, behind the back, far to the side or on another storey changes nothing.
