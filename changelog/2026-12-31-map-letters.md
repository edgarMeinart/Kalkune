# The first look at the map holds the picture less

Date: 2026-12-31.

## The fault

The first time that you opened the map, the picture stood for 60 ms. Later it needs 21 to 24 ms. The engine draws each letter of a font, a size and an edge once, and the first map needed about 380 of them in one frame.

## What changes

- While the page loads, the map opens once and is fully transparent. So most of its letters are ready (`map.gd`, `warm_up`).
- The names of the war come when you join. The game draws their letters in small parts, 12 in a frame (`map_letters.gd`). It does the same after a new language or a new size of the window.

## Checks

A private server with a war, Linux, two visits of each version:

| | Before | Now |
| --- | --- | --- |
| The longest frame of the first opening | 59 and 60 ms | 42 and 41 ms |
| New letters in this frame | 378 and 377 | 142 and 142 |

- The other letters belong to panels that get their text only when the map opens.
- The time of the loading did not change: 22.6 and 23.0 s before, 22.6 and 22.9 s now.
- While the small parts come, no frame was longer than 6 to 7 ms.
- Pictures of the loading show no map.
- `game/tests/test_map.gd`: each letter comes once for each size, and in parts.
