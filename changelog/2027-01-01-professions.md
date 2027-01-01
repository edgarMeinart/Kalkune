# Four professions with a tool

Date: 2027-01-01. Issue: [#311](https://github.com/edgarMeinart/Kalkune/issues/311), part B.

## What changes for the player

- The menu has a **record book**. A player chooses a profession and one of its two specializations, before a game or at a supply point. The device keeps the choice.
- The key `7` uses the tool of the profession. A player has 2 charges. A used charge is ready after 90 s, and he gets it at an open dealer or at the crate of a free sector.
- The others see who works, what stands on the map, and the profession over the head of a friend within 30 m.

| Profession | Tool | Specializations |
| --- | --- | --- |
| Track walker | A signal detonator: a bang without harm. The dead within 85 m go to it. | Signalman: he fires it by hand, from 90 m. Night shift: three quiet knocks, 25 m. |
| Electrician | A fuse: one circuit of a stair hall or of street lamps goes off or on. | Line: 35 s in place of 20 s. Power station: also a searchlight for 12 s. |
| Poacher | A wire snare: it holds one ordinary zombie for 8 s, one that attacks for 4 s. | Hide: he sets it lying down. Tracker: the binoculars show the look of a resident to all. |
| Feldsher | A bag: it gives a quarter of the health back to one of a squad. | Ambulance: he lifts one who lies. Morgue orderly: bait for three residents. |

Each first use in a sector gives a stamp in the book.

| A friend works | His detonator goes off |
| --- | --- |
| ![](img/2027-01-01-professions/kneels.webp) | ![](img/2027-01-01-professions/bang.webp) |
| The stair hall before | The same after the fuse |
| ![](img/2027-01-01-professions/light.webp) | ![](img/2027-01-01-professions/dark.webp) |
| A resident in the snare | The bait |
| ![](img/2027-01-01-professions/snare.webp) | ![](img/2027-01-01-professions/bait.webp) |

## How it works

The server decides the charges, the time of the work and each effect (README of `kalkune-16-server`, "The professions"). With an older server the professions are off. The models are in `job_kit.glb` (`blender/build_job_kit.py` of
`kalkune-16`). The pictures of the book are our own. See "The professions" in `docs/modules.md`.
