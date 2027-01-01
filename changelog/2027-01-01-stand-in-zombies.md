# The dead of the first seconds walk

Date: 2027-01-01. Fault on the page of a player who joined a fight: `Invalid access to property or key 'Walk1' on a base object of type 'Dictionary'`, in each frame.

## What changes for the player

- A zombie that you see in the first seconds after you join moves its legs. Before, it slid over the ground without motion.
- When the right models arrive, such a zombie gets its own body. Before, it kept the wrong one until it died.

## The cause

The game starts after the first of the 18 skeletons. Until the others are here, each kind of zombie takes a body that is ready. The first skeleton is that of the runners, and it has no clip of a walker. `_go` in `game/zombies/zombies.gd` then took the first clip of the kind, which this skeleton does not have either, and the script stopped.

## The repair

- `ZombieRig.gait` gives a walk that the skeleton has: the clip that the game wants, else another one of the kind, else the walk of the kind that the body belongs to.
- `ZombieHorde.stands_in` says that a body is that of another kind and that its own models are here now. `_change_bodies` then changes it. Before, this was only for the specialists.
- The suites `specialists` and `zombies` test both, and that each kind and each specialist has all clips of its walk.
