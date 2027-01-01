# Pictures of the game from given points

Date: 2027-01-01. Pull request: [#327](https://github.com/edgarMeinart/Kalkune/pull/327).

`tools/views.mjs` takes pictures for the changelog and for the comparison with photos.

- The gun and the HUD stood in each picture. The tool hid the nodes of the modules, but the HUD is a layer below its node, and the hands hang on the camera. The tool hides these now.
- New tiles need no build of the game and no upload: with `--live <address> --tiles <web/public of kalkune-16>` the published page comes through a server of this computer, which puts the own tiles in the place of the published ones.
- The start may take 15 minutes: a Mac of GitHub needs more than the 2 minutes of before.
- `--weather` selects the weather. The default is `overcast`, as before.
- A tile that is not complete after 45 s is a fault in the list, but the picture is there. Before, the picture was missing.

Checked: 38 points with the tiles of the zone Centre on the published page. The round map in the corner stays in the pictures.

No screenshots: the change is not visible in the game.
