# The eight new guns have their own models and hands

[Server](https://github.com/edgarMeinart/kalkune-16-server/pull/91) · [Sources of the models](https://github.com/edgarMeinart/kalkune-16/pull/114) · Requirements 60, 80, 88

The guns of [the other entry](2027-01-01-eight-guns.md) looked like the АК-74М and other older guns. Now each of the eight is a model of its own, with the sizes of the real gun.

![The eight guns in the hands](img/2027-01-01-gun-models/hands.webp)
![Through the sights](img/2027-01-01-gun-models/sights.webp)

## What changes

- **Models.** АКМ, СКС, the Mosin rifle with the scope ПУ, ТОЗ-34, Сайга-12, ППШ-41, ДП-27 and РГ-6 (`arsenal2.glb`): worn blued steel, birch, walnut, moving bolts, triggers and magazines.
- **Hands.** Six of them have their own hold and their own reloads: the bolt of the Mosin rifle after each shot, its rounds one by one, the clip of the СКС, the barrels of the ТОЗ-34 that break open, the drum of the ППШ-41, the pan of the ДП-27, six grenades for the РГ-6. АКМ and Сайга-12 use the hands of the АК-74М.
- **The scope stays at the eye.** The bolt of the Mosin rifle no longer throws the scope out of the view.
- **The others.** A gun that leaves the right hand of another player during a reload or a bolt stays at his chest when he crouches or looks up. Before, it hung in the air beside him (the АК-74М with an empty magazine too).
- **Pictures.** The shop, the wheel and the HUD show the eight guns (`tools/icons.py`, branch `issue-assets/icon-art`).

![A reload of each gun](img/2027-01-01-gun-models/reloads.webp)

## Limits

- The chambers of the РГ-6 look empty: the front disc covers them. The grenades show only in the hand.
- The eight guns add 38 MB to the models before the build. The game takes their textures with 512 px, as for the other guns.
