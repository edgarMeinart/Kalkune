# The dead have new bodies, clothes and motion

[#274](https://github.com/edgarMeinart/Kalkune/issues/274) · the models are made in [kalkune-16 #96 to #102](https://github.com/edgarMeinart/kalkune-16/pull/102)

All 17 looks of the zombies are new: faces, hair, clothes, wounds and 215 clips. The owner said yes to them on 2026-12-31. The skeletons, the names, the sizes of the bodies and the times of the clips are the same, so neither the server nor the rules of the hits change.

![The 17 looks at 15 m](img/2026-12-31-realistic-dead/lineup.webp)

![Walkers in the web build](img/2026-12-31-realistic-dead/walkers.webp)

![The fat ones, the Brute, the Siren and the Glutton](img/2026-12-31-realistic-dead/bosses.webp)

## The clips of the holes, walls, doors and vehicles

The pull requests of the models left `clips_<rig>.bin` as they were. With the new models that was a fault: a climb out of the ground ends in the first pose of `Idle1`, and that pose is another one now. The gap was 28 to 78 cm at a hand or the head:

| Skeleton | Gap with the old libraries | With the new ones |
| --- | ---: | ---: |
| thin | 28.4 cm | 0.0 cm |
| avg | 31.2 cm | 0.0 cm |
| fat | 42.5 cm | 0.0 cm |
| fem | 33.5 cm | 0.0 cm |
| brute | 42.5 cm | 0.0 cm |
| siren | 77.7 cm | 0.0 cm |
| glutton | 45.6 cm | 0.0 cm |

`blender/build_clips.py` made the 7 libraries again from the new models. The numbers that the game and the server read (`climb.json`, `dodge_clips.json`, `wall_clips.json`, `car_clips.json`, `brute_clips.json`) are exactly the same. The clips at walls and on the BTR also have the better hands and feet of the new scripts.

## Files

- `models.lock.json`: 7 models, 7 libraries of clips, and the archive with `zombies_meta.json` and the licence.
- `game/tests/test_textures.gd`: the mean colours of the new skin of the Glutton, from the transcoder of Basis Universal. The same calculation gives the old numbers for the old file.

## Checks

- `tools/check.sh` is green. `blender/build_climb.py`, `build_dodge.py`, `build_walls.py`, `build_cars.py` and `build_heave.py` `check`: no fault with the new models.
- The web build: 233 MB in place of 241 MB. All looks were seen in it, without a fault in the log.
- 128 zombies in the picture, measured by the author of the models: a median frame of 9.35 ms before and 9.40 ms after.

## Limits

Some clips at walls and vehicles still go some centimetres into the thing, as before.
