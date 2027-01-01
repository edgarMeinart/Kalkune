# Blasts, hits and the air look real

Date: 2027-01-01.

## What changes

- **Blasts.** C4, a car, a rocket and a hand grenade have stages now: a flash, lumps of fire that fly apart and tear, jets of earth, dust that the shock drives over the ground, smoke that the fire lights from inside, pieces with tails of smoke, and glowing bits. After that the smoke rises and goes with the wind. Before, a blast was one round ball of fire in round black clouds.
- **Smoke and dust.** All clouds have new pictures: the smoke of blasts, shots, engines and hits. They come from our own gas simulations. A cloud ends in rags and does not only become pale. Inside a building it does not go with the wind.
- **Hits.** Each surface answers in its own way. Plaster and brick throw thin jets of dust and pieces. Earth goes up as a narrow fountain with grass. Metal gives sparks that jump, tiles give white splinters, wood gives long ones. The pieces lie on the floor for 5 to 9 seconds. On wet ground water jumps up.
- **Holes and stains.** The holes have depth, broken edges and cracks. The splinters of wood lie along the grain, sand runs out of a hole in a sack, and blood on a wall runs down.
- **The air.** Rain splashes on the ground, and drops fall from the edges of roofs and canopies, also for some time after the rain. Leaves fall from the trees, and a gust lifts those that lie. Fog has slow patches. In the cold you see the breath of each player. Dust shines where the sun comes into a room.

## How

- No new shader: all of it uses the two shaders of the particles and the shader of the marks, which the loading prepares already. So nothing compiles in a fight.
- The pictures are in the build (`game/fx/`, 0.6 MB). The page does not download `volumes.png`, `particles.png` and `decals_n.png` (3 MB) any more.
- A particle can wait for its birth. A blast makes all of its stages in one frame.
- `tools/flames.py --set blast` makes the flipbooks, `tools/marks.py` the two atlases, and `game/tests/fx_look.gd` makes the pictures of this page.

## Pictures

Left before, right now, from the same place.

C4, 0.25 s after the blast, by day and at night:

![C4 by day](img/2027-01-01-blasts-and-air/c4-day.webp)
![C4 at night](img/2027-01-01-blasts-and-air/c4-night.webp)

C4, 1.5 s:

![The smoke of C4](img/2027-01-01-blasts-and-air/c4-smoke.webp)

F-1, 0.3 s:

![A hand grenade](img/2027-01-01-blasts-and-air/grenade.webp)

A rocket in a wall, 0.1, 0.8 and 5 s (now):

![A rocket](img/2027-01-01-blasts-and-air/rocket.webp)

Hits on brick, plaster, wood, metal and tile, 0.12 s:

![Hits](img/2027-01-01-blasts-and-air/hits.webp)

The new holes and stains:

![The atlas of the marks](img/2027-01-01-blasts-and-air/marks.webp)

## Checks

- The suite `fx` is green with two new tests: water falls from the edge of a canopy and not where the roof goes on, and a particle that is born later is not lost.
- The game without a page (Godot 4.7.2, Compatibility, RTX 4060) made the pictures above. Its log has no error.

