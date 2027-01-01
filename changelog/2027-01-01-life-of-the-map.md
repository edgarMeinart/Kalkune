# The life of the map

Date: 2027-01-01.

The map moves now, also where nobody fights. What counts in a fight is the same for all players, because the server decides it.

## For all players the same

- **Crows** sit on wires, on roofs and in the fields. They fly up when somebody runs at 20 m, walks at 12 m or creeps at 4.5 m, and at a shot or a blast. Who sees them rise knows that somebody comes: a player, or the dead. The dead hear them too. They come back when it is calm.
- **A cat and a dog** sit at the houses and run round the corner.
- **Radios** stand on benches and chopping blocks. Who switches one on draws the dead to it. A bullet breaks it.
- **Bottles of gas** stand at walls. The first bullet makes a flame at the valve, 2.5 to 4 s later the bottle bursts, and it sets off the next one.
- **Wells** give a wounded player 20 health, once in a minute. **Swings** swing.

![](img/2027-01-01-life/crows.webp)

![](img/2027-01-01-life/gas.webp)

![](img/2027-01-01-life/animals.webp)

## For the eye and the ear

- Laundry hangs between two posts and takes the wind.
- 24 letters, school books and photographs lie in the houses and yards. Each one tells of the people who lived there, in three languages. The sheet says how many of them the player found.
- Smoke stands over some chimneys in the morning and in the evening. Behind some windows a television flickers. Some street lamps are worn and drop out.
- Dry leaves and some newspapers lie round the player, and a gust lifts them.

![](img/2027-01-01-life/yard.webp)

![](img/2027-01-01-life/notes.webp)

## How

- The module `game/life/` (`docs/modules.md`, "The life of the map"). `tools/life_places.mjs` found the places with rays in the real world: 338 of them round all 29 strongpoints.
- New models `life_props.glb` and `life_animals.glb` (kalkune-16, `blender/build_life_props.py` and `build_life_animals.py`). They have the shader of the other models, so the page makes no new program.
- The server part is `src/game/life.rs` of `kalkune-16-server`. With an older server the crows, the animals, the radios, the bottles, the wells and the swings do not show. An older page ignores the new messages.

## Checks

- `game/tests/test_life.gd`: an old server, the way of a flock up and back to its places, the cat round the corner, the hand at the radio, and the file of the places with its texts.
- `tools/life.mjs` played it in a window on a private server: the crows flew up at 19.2 m before a player who ran, and a bottle burned and burst after one shot. No fault in the log. The pictures are from this run.

## Limits

- A village without houses near its strongpoint (Ziedoņi, Jeruzāleme) has few of these things.
