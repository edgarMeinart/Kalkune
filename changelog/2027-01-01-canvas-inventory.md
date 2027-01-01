# The inventory is a kit on tent canvas, with all guns on one page

Date: 2027-01-01. Pull request: [#312](https://github.com/edgarMeinart/Kalkune/pull/312).

| Before | Now |
| --- | --- |
| ![](img/2027-01-01-canvas-inventory/before.webp) | ![](img/2027-01-01-canvas-inventory/after.webp) |
| ![](img/2027-01-01-canvas-inventory/before-sight.webp) | ![](img/2027-01-01-canvas-inventory/after-sight.webp) |

## What changes for the player, and why it is better

| Before | Now |
| --- | --- |
| The arsenal was under the edge: at 1280 × 720 a player saw 3 pistols and the tops of 3 rifles, and scrolled for the rest. | All 16 guns are on a rack of two rows. Nothing scrolls in a window of 16:9. |
| A gun of a dealer had only its price, not its name. | It has its name and a paper tag with the price. |
| A module was a word. | Each module has a pixel picture, drawn from its real model. An empty place shows faintly what fits it. |
| An open module moved all rows below it. | The values come out beside the rows. The rows stay. |
| Under a carried gun stood "Main 1", beside its key 1. | The rounds in its magazine. |
| "Save" stood beside each "Set": a wrong click wrote over a set. | To load and to save are two groups. |
| The shade lay over the gun too. | Only the world behind the gun is dark, and a player still sees who comes. |
| The gun turned round and round, also end-on. | It sways a little: its modules stay in the view. |
| The letters were small in a large window. | The page has the same form in each window, as the menu. |
| Thin round boxes round each thing, as on a web page. | Canvas with a hem, square corners, brass only for the choice and for the main button, the letters of the first page. |

The number of clicks: a gun into a slot 2 (as before), a stored set 1 (as before), a sight 2 (before: 1 when its list was open already, else 2).

## Research

Codex (`gpt-6.3-astra`) made a research of other games and four layouts; each one had to be attacked. What was kept and what was refused:

- **Kept: no more clicks than before.** The new interface of Hunt: Showdown 1896 pushed down its reviews because [it took more clicks](https://www.pcgamer.com/games/fps/hunt-showdown-enjoys-highest-ever-player-count-after-1896-update-but-player-complaints-about-ui-are-pushing-down-its-steam-review-score-ive-never-seen-such-a-bizarre-reaction-to-so-much-amazing-content), and Crytek [said that it lost functions of the PC](https://www.huntshowdown.com/news/developer-insight-upcoming-ui-improvements).
- **Kept: words of the good and the bad beside the numbers**, as in the Gunsmith of Call of Duty.
- **Refused: a grid of cells as in Tarkov or Resident Evil 4.** It is a puzzle of space, and the game has no weight and no space to run out of.
- **Refused: to take the large gun away.** Codex asked for an open view of the street. But it is the only place where a player sees his whole build. The world behind it stays visible instead.
- **Wrong in the research:** a fault of the index with seven or eight carried guns. `Arsenal.places` always gives six.

## How it works

- `game/weapons/art/canvas.webp`: a picture of Codex (prompt: worn army canvas from above, a hem with stitches, brass grommets, no objects), brought to 160 × 160 real pixels, a middle that repeats without a seam. The image generator refused pictures of the whole page because of the guns, so no gun or module comes from it.
- `GunIcons.module` draws a module alone. `GunModels.module_root` names its model.
- The dark plane has a depth just behind the gun (`DARK` in `game/weapons/inventory.gd`).

Files: `game/weapons/inventory.gd`, `look.gd`, `gun_icons.gd`, `gun_models.gd`, `game/menu/lang/kit.json`, `game/tests/test_katana.gd`.

## Checks

- The suites `weapons`, `katana`, `menu`, `binoculars`, `guide` and `interface` passed.
- The web build with real keys and clicks: I, a gun into slot 2, a sight, save and load a set, a gun of a dealer, Esc, Done. No script error.
- Pictures at 1280 × 720, 1920 × 1080 and 700 × 900, in English, Latvian and Russian.

![Full HD](img/2027-01-01-canvas-inventory/full-hd.webp)
![A gun of a dealer](img/2027-01-01-canvas-inventory/sold.webp)
![A pistol](img/2027-01-01-canvas-inventory/pistol.webp)
![A narrow window](img/2027-01-01-canvas-inventory/narrow.webp)

## Known limits

- In a window less wide than 1200 px of the page the long names on the rack are cut.
- The inventory was not opened with other players on a server for this change.
