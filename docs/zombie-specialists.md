# The eleven specialists of the great siege

Issue [#274](https://github.com/edgarMeinart/Kalkune/issues/274). In each wave of the great siege (pause menu: **Call the horde here**) up to eleven of the arrivals
from the fields are specialists. The wave keeps its size, and the order rotates from wave to wave. The hordes, the assaults of the sectors, the residents of the
houses and the calls for help have only the ordinary dead. The server gives the roles (`src/game/siege/specialists.rs`), the page does what they do (`game/zombies/specialists.gd`).

[samples/zombies/index.html](../samples/zombies/index.html) shows all 28 looks without the game.

| Opponent | Warning and response |
| --- | --- |
| Sprinter | The orange shirt drops forward. A burst reaches 9.2 m/s for 1.4 seconds. Break its line of sight. |
| Jumper | It can leap from 9.5 m away with a 1.85 m apex. Move sideways before it lands. A low ceiling blocks takeoff. |
| Bog frog | Look for a low crouch, webbed fingers and short repeated hops. The jaws snap at the bite. |
| Spewer | The shoulders contract around the belly before it throws acid. Leave the splash area. |
| Fume carrier | A valve opens. Leave the yellow-green cloud. Its radius is 3.6 m and it lasts five seconds. Overlapping clouds share one damage interval. |
| Sharkhead | At half health the charge quickens from 3.9 to 6.8 m/s. Keep out of its bite. |
| Chainsaw head | The nearest motor is audible through walls at reduced volume. It revs before contact, spits sparks and cuts through barricades even after the creature loses its hands. |
| Pinhead giant | A small skull sits between two fans of pins. Sidestep the 9.4 m/s charge. A direct shoulder hit staggers the giant briefly. Move away before the two-handed slam. |
| Succubus | The wings fold inward before the bite. It recovers the health its victim actually loses. A katana parry prevents the drain. |
| Incubus | A call sends sparks to as many as five wounded allies within 8 m. It can restore 22 HP each. Bosses are excluded. |
| Swamp witch | A green flash precedes a call for six reinforcements. The new arrivals are ordinary enemies. |

Squad orders, the boss bar and the cause of death name the attacker in English, Latvian or Russian.

## Models and sounds

The models are `zombies_<role>.glb` in `models.lock.json`, their looks and clips are in `zombies_meta.json` with all others. They come from `web/public/` of `kalkune-16`
(`blender/build_specialists.py`). The clips at walls, doors and vehicles are those of the family (`web/src/specialists.js`). The page does not wait for them at the
join: they load after the ordinary ones, and a specialist who comes before his model has a body of his family until then. The sounds `z_sp_*` are in `data/sfx/`.

## Checks

`web/test/specialists.test.mjs` and `game/tests/test_specialists.gd` run with `tools/check.sh`. The others need a build with `tools/build.sh --debug`, the server
(`cargo build --locked`) and a `chrome` lease for each:

```sh
bun tools/specialist_play.mjs ../kalkune-16-server wave
bun tools/specialist_play.mjs ../kalkune-16-server encounter [role [--fire]]
bun tools/specialist_play.mjs ../kalkune-16-server peer gas
bun tools/specialist_play.mjs ../kalkune-16-server peer jumper
bun tools/specialist_looks.mjs [role ... | --parts | --combat [--ordinary] | --crowd [--wave]]
bun tools/specialist_physics.mjs
```
