# Eight new guns: shotguns, a bolt, rounds one by one and a launcher

[Server](https://github.com/edgarMeinart/kalkune-16-server/pull/84) · Requirements 60, 88

On 2027-01-01 the owner asked for more weapons. The dealer sells eight new guns. A player carries them in the main places 1 and 2 of his kit.

| Gun | Price | What is special |
|---|---|---|
| АКМ | 1300 | 24 damage, more recoil than the АК-74М |
| СКС | 600 | 28 damage, 10 rounds from a clip |
| Винтовка Мосина | 900 | 95 damage, 5 rounds, a bolt, the scope ПУ 3,5× |
| ТОЗ-34 | 700 | 2 shots of 9 pellets |
| Сайга-12 | 1900 | 8 shots of 8 pellets |
| ППШ-41 | 950 | 71 rounds, 960 in a minute |
| ДП-27 | 2000 | 47 rounds, 27 damage, a bipod |
| РГ-6 | 4200 | 6 grenades that fly in an arc |

![The dealer with the new guns](img/2027-01-01-eight-guns/shop.webp)

![One shot of the ТОЗ-34 at 7 m: the first of four walkers lies](img/2027-01-01-eight-guns/shotgun.webp)

![The scope ПУ of the Mosin rifle](img/2027-01-01-eight-guns/mosin.webp)

![One grenade of the РГ-6 at 22 m killed four walkers; the smoke hangs before the door](img/2027-01-01-eight-guns/launcher.webp)

![The ППШ-41](img/2027-01-01-eight-guns/ppsh.webp)

![The rounds go in one by one](img/2027-01-01-eight-guns/rounds.webp)

The guns have the models of older guns in these pictures: their own ones come with the next pull request.

## What changes

- **Shotguns.** One shot is one message with all its pellets. The number of the shot makes the pattern, so the server and all pages have the same one. The server checks the line of each pellet. A pellet keeps its damage up to 9 m (Сайга-12: 8 m), and at the range it has a quarter of it. A body gets the sum as one hit, so a zombie near the muzzle staggers.
- **The bolt.** After a shot the hand works the bolt of the Mosin rifle. In this time (1.5 s) no shot goes out, the server refuses it too, and a reload waits.
- **Rounds one by one.** The Mosin rifle and the РГ-6 take their rounds one by one, so a reload of two rounds is shorter than one of five. The trigger ends such a reload: the hands close the gun, and then it fires.
- **The launcher.** The grenades of the РГ-6 fly at 76 m/s and burst where they hit: 130 damage to a player at 0 m, nothing at 7 m. They dig no hole. Two of them close a hole of the dead.
- The survivors carry СКС, Mosin rifle, ТОЗ-34 and ППШ-41 too. Two of three squads have other guns: ДП-27, АКМ, ППШ-41. The fights of the squads are as hard as before.
- The bots of the test tools (`tools/mcp`) can fire the shotguns and the launcher.
- The clips of a gun can move each part of it, and show a clip or a round in the hand. Until the models and the clips of the guns come (`arsenal2.glb`), a gun shows those of an older gun (`as` in `arsenal.json`).
- A page with an older server shows no gun that this server does not know. An older page does not show the new guns of the others, and hears nothing of their shots.

There is no loot of guns in the game: the dealer is the only source.

## Checks

- New tests in `test_weapons.gd`: the pattern of the server, one message for a shot of pellets, no shot and no reload while the bolt moves, rounds one by one, the grenade of the launcher. The suites weapons (1427 checks), players, people, menu, net, katana, zombies, fx and squads pass.
- A real run: the web build with a server on this computer, in a clean test room with 20,000 Ls. All eight guns were bought at the dealer, taken, fired and reloaded, and each killed a walker in the yard of house 16. The РГ-6 killed four with one grenade. The page had no fault.
- The page of the inventory had two rows with 17 guns. With 25 the names and the prices lay over each other at 1280 px, so the price is now under the name:

![The rack of the inventory with 25 guns](img/2027-01-01-eight-guns/rack.webp)

## Limits

- The models and the sounds of the guns come with their own pull requests.
- The pellets of the survivors are one hit with 0.7 of their damage: they have no page that could see the pellets.
