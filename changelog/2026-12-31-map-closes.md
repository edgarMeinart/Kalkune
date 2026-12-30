# The first pictures after the map draw only what shows

Date: 2026-12-31.

## The fault

While the map covers the picture, the game draws nothing of the world. But the page still counted these frames. After eight of them it forgot what the houses hide. So the first five pictures after the map drew all of it. In the yard that was about 2600 things in place of 2000.

## What changes

The count stands still while the map is open (`game/core/occlusion.gd`). A player can come to another place meanwhile. Then the jump of the camera makes all answers void, as before.

## Checks

Linux, NVIDIA, Chrome. The map was open for 6 s and closed. A script did this six times before and six times after, at three places.

- The first picture in the yard has 1968 and 2017 draw calls. Before, it had 2594 and 3025.
- The work of the first 14 pictures in the yard is 361 and 364 ms. Before, it was 442 and 403 ms.
- The other two places show no clear gain.

One long wait of 60 to 140 ms stays on this computer. While the map is open, the graphics card goes from 2505 MHz down to 270 MHz. Then it needs this time to wake. After a look of 0.3 s at the map no picture took more than 23 ms. Not measured: a Mac.
