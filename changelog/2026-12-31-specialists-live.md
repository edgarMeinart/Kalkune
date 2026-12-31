# Eleven new enemies in the great siege, for all players

[#274](https://github.com/edgarMeinart/Kalkune/issues/274) · [What each one does](../docs/zombie-specialists.md) · [Server](https://github.com/edgarMeinart/kalkune-16-server/pull/80) · [Models](https://github.com/edgarMeinart/kalkune-16/pull/103)

The sprinter, the jumper, the bog frog, the spewer, the fume carrier, the sharkhead, the chainsaw head, the pinhead giant, the succubus, the incubus and the swamp witch come in each wave of the great siege (pause menu: **Call the horde here**). On 2026-12-31 the owner asked for them in the live game. #306 had them only for a page and a server on one computer.

![The fume carrier in its cloud](img/2026-12-31-specialists-live/fumes.webp)

![The jumper](img/2026-12-31-specialists-live/leap.webp)

![The charge of the pinhead giant](img/2026-12-31-specialists-live/giant.webp)

## What changes

- The parameter `specialists=1`, the mark in the page and the field in `join` are gone. Protocol 20: a page from before loads itself again.
- The 11 models are in `models.lock.json`, their looks in `zombies_meta.json`, their 9 sounds in `data/sfx/` and `game/audio/mix.json`. `tools/specialists.mjs`, which made the build for one computer, is gone.
- The join does not wait for the new models: it waits for one model, as before. They load after the ordinary ones. A specialist who comes before his model has a body of his family, and gets his own when it is there.
- Fault of #306: a specialist at a closed door stopped the script of the doors (`doors.gd` asked for the place of a skeleton with his name). He now stands where his family does. For the same reason the succubus and the witch died with the voice of a man.

## Checks

- `tools/check.sh` is green. `tools/specialist_physics.mjs`: 45,660 shots at the edges of the heads, 5,280 drops of torn parts.
- `tools/specialist_play.mjs` with a server on this computer: `wave`, `encounter gas`, `witch`, `pinhead`, `succubus --fire` and `peer jumper` pass, with all 11 roles and no fault in the log.
- 4 minutes of a siege in a flat, on the stairs and in the yard, with 16 damaged doors: no fault.

## Limits

- The web build is 24 MB larger. The files load once and stay in the cache of the browser.
- The first wave has all eleven, also the giant with 680 HP: a great siege is harder than before. The hordes and the assaults of the sectors have only the ordinary dead.
