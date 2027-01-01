# The quiet mode

Date: 2027-01-01. Issue: [311](https://github.com/edgarMeinart/Kalkune/issues/311), part A. Pull requests: [314](https://github.com/edgarMeinart/Kalkune/pull/314), [330](https://github.com/edgarMeinart/Kalkune/pull/330), [338](https://github.com/edgarMeinart/Kalkune/pull/338). Server: [kalkune-16-server 81](https://github.com/edgarMeinart/kalkune-16-server/pull/81).

The dead of a held sector already heard and saw by exact rules, and the game never showed them. Now who crouches or lies and is not hunted is in the quiet mode: it shows the rules, and each player has three tools for them.

## What changes for the player

- **The eye.** A resident does not see you at once any more. It is sure after 0.35 s with your face before it and after 2 s at the end of its sight. After a break of 0.25 s it forgets you in 1 s. One eye at the lower edge shows the resident that is
  nearest to seeing you: shut, half open, open, with a bar. Beside it is the cause: the light of a lamp, the shade, or the day.
- **The heads.** Over a resident that you see: it sleeps, it listens, it hunts. Never through a wall.
- **Light.** At night they see you in the light of a street lamp, of a room or of a stair hall as far as by day. In a stair hall without light they see you by day as little as by night.
- **The bottle.** You have two, in the cycle of the grenades (`H`, then hold `G`). A ring on the ground shows how far it will be heard (8 m), and an ear stands over each one that will hear it. It flies at most 12 m. A bottle comes back in 90 s
  in the yard or at the crate of a free strongpoint. It also pulls the guards of a hole, at most 10 m from their places.
- **The sapper shovel.** Crouch 1 to 2 m behind a resident that does not hunt and hold the use key (`F`) for 0.6 s. Nobody farther than 3 m hears it. Not for bosses, specialists, the guards of a hole and the fat one, which bursts.
- **The back.** From behind, a crouched player wakes one by his touch at 1 m, no longer at 2 m.
- **The tag.** `Tab` marks the place that you look at for all, for 10 s, in the world and on the maps. A new one after 5 s, never on a player.
- The rim of the picture loses its colour, the music goes back, and the breath and the steps of the dead come forward.

## Files

New: the module `game/quiet/` (`docs/modules.md`, "The quiet mode"), `tools/quiet_kit.py` with `game/weapons/quiet.json` (the shovel MPL-50 and the bottle), `tools/quiet_play.mjs`, `game/tests/test_quiet.gd`. Changed: the sight of the residents
in `game/zombies/brain.gd` and `zombies.gd`, the bottle in `game/weapons/`, the rim in `game/environment/final.gdshader`, the music and the steps in `game/zombies/voices.gd`, the key in `game/menu/`, the mark in `game/map/`, and 42 pictures of the branch
`issue-assets/professions` in the atlas of the icons, those of the professions too.

The night of the senses is now that of the server (16:40 to 7:20). Before, the page took the light of its picture, so in the dusk it told the server of sights that the server refused.

An old page plays on with the new server. This page plays with an old server without the shovel, the bottle and the tag.

## Checks

- `game/tests/test_quiet.gd`, 30 checks: the sense is full after 0.35 s in the face and 2 s at the edge, by day and by night, and empty 1 s after a break; the light; the distances of the ring (8 m, 5.6 m for one that sleeps, 3 m for the shovel); the back
  of a resident; the longest throw of a bottle (at most 12 m). The server has 8 tests of its own for the same rules.
- The suites `zombies` (5704 checks), `weapons`, `binoculars`, `map`, `menu` and `environment` are green.
- **A real run** in the held sector Dārza iela (`tools/quiet_play.mjs`, real keys, a private server). A crouched player comes before a resident that walks alone: the eye goes to 0.38 and shuts again behind its back. He throws a bottle 4 m beside it: it
  listens, goes there and looks round. He kills it from behind, and nobody hunts. The tag comes to all. The run with a browser made the pictures below. After the merge with the new guns the same run was all right without a browser, against the server binary of
  the release.
- That run also found a fault of release 1: the launcher and the bottle had taken the same number, so a throw of the bottle sent an unknown action and the server ended the link. [330](https://github.com/edgarMeinart/Kalkune/pull/330) repaired it on
  the same day, and the page no longer sends an action that it does not know.

![The eye](img/2027-01-01-quiet-mode/eye.webp)

A resident begins to see him: the eye is half open, and the head over the resident listens. (Before this change, nothing showed it, and it hunted after 0.35 s.)

![The ring of a bottle](img/2027-01-01-quiet-mode/bottle.webp)

The ring of the bottle in the grass. The resident in it has an ear: it will hear it.

![It listens](img/2027-01-01-quiet-mode/listens.webp)

The bottle broke: it turns its head.

## Known limits

- The three cards of the guide and the back lane with two sleepers (part C of the issue) are not here.
- The server does not know which lamp burns: at night it believes the page within 22 m of a road and at a house. The page speaks only of its own player.
- The ear over a head does not know the houses between, which halve a sound on the server.
