# The log says why a frame is slow

Date: 2026-12-30.

The line of the speed (`CLIENT what=perf`, once in a minute) has three more values:

- `work`: the mean time that the page works for a frame, in ms.
- `card`: the mean time of the graphics card for a frame, in ms. 0 = the browser does not tell it.
- `smaller=1/2`: how many trials of a smaller picture helped, and how many there were. With `0/1` and slow frames the pixels are not the reason.

Only the log changes. The picture has the same rule as before.

Since 2026-12-31 these values count only while the player plays. Before, the first line of a visit had the time of the loading in it, so `work` was too high.
