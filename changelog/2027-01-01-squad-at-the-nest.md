# A squad mans the machine gun of a nest

Date: 2027-01-01. It needs the server of the same day: with an older one the squads stay at their walls.

## What changes for the player

- Build a nest at a strongpoint that has a squad. When the dead come, a rifleman of the squad goes to its gun and fires.
- You can take the gun from him at any time: press the use key. He goes back to his post.
- He also leaves the gun when the wall is a stump, when a zombie is behind him, when the squad falls back, and after 12 s without a target.

![Ainārs has the gun](img/2027-01-01-squad-at-the-nest/gunner.webp)
![He gave it to the player, with the 24 rounds that he left](img/2027-01-01-squad-at-the-nest/given.webp)

## How it works

- The server selects one of the two riflemen, when two people can fight and a zombie is in the arc of a free nest at most 20 m from the strongpoint. He goes round the walls. His rounds come from the belt of the gun, and the
  gun gets hot as in the hands of a player.
- `bgun.by` is then the id of the person, and `fpose` has the number 8 (`Survivor.Pose.MANS`). `folk.gd` gives his rounds (`fshot`) to `WorksNests.fires`: the flash, the sound, the cases and the bullet are those of the gun of the nest. A page of an older version
  shows a person who stands there and fires his rifle.

## The nest from far

From more than 40 m a nest is one mesh now, as all other walls are. Before, it was 61 sacks with 120 triangles each. `Sacks` makes the mesh in the page: two straight pieces of `sacks.glb` along the arc, with the heights of the nest in each of the five
stages. It needs no new file, texture, shader or pipeline.

![The sacks, and below them the far mesh from the same place, 5 m away: a player sees it only from more than 40 m](img/2027-01-01-squad-at-the-nest/far-mesh.webp)

## Checks

- `game/tests/test_nest.gd`: a person of a squad at the gun. `game/tests/test_works.gd`: the height, the triangles, the material and the vertex form of the far mesh.
- `tools/nest_play.mjs --squad`: real keys in the web build against a private server. A rifleman took the gun 68 s after the nest stood, when the first dead were in sight. In 6 s he fired 26 rounds, and the log of the server has a walker and a runner that he killed with it. Then the player took the gun.

## Known limits

- The server knows no houses. When something stands in the way of the rifleman, the page says so: he goes back, and the squad tries again after 20 s.
- On the far mesh the step from the shoulders to the front is a slope.
