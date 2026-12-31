# Eleven specialists for a local siege

[Client PR #306](https://github.com/edgarMeinart/Kalkune/pull/306) · [Jump timing and clothing](https://github.com/edgarMeinart/Kalkune/pull/305) · [Issue #274](https://github.com/edgarMeinart/Kalkune/issues/274) · [Blender models](https://github.com/edgarMeinart/kalkune-16/pull/103) · [Companion server](https://github.com/edgarMeinart/kalkune-16-server/pull/70) · [Play and test locally](../docs/zombie-specialists.md)

Play as a survivor. Call a great siege from the pause menu and watch the fields. Up to eleven of the scheduled arrivals have new abilities. A full first wave includes all eleven and keeps the usual number of enemies. The regular [17 replacement appearances](https://github.com/edgarMeinart/kalkune-16/pull/102) work independently.

## All 28 in motion

Open `samples/zombies/index.html` from the checkout or extract `zombies-avif.zip` from the review draft first. The [offline gallery](../samples/zombies/README.md) has an animated AVIF for each of the 17 ordinary appearances and 11 specialists. A moving camera makes a full turn around each actor before cutting to an action. Blender renders the game’s skinned meshes and clips in a loading bay. Some shots slow the movement to show the contact. The comparisons in the yard below come from the game.

![The worker in the offline gallery](img/2026-12-30-zombie-specialists/gallery.webp)

Choose **Four views** and click a still or press 1–4 to enlarge it. The arrow keys keep that angle as you change actors. The gallery starts with the stills when the device requests reduced motion.

![The swamp witch in four views and the enlarged fourth view on a phone](img/2026-12-30-zombie-specialists/phone.webp)

The [64 shots](../samples/zombies/cameras.json) contain 6,318 distinct frames at 1080 × 1350 and 30 fps. The looping animations total 210.6 seconds and 99,950,189 bytes. `tools/zombie_gallery.mjs` checks the hashes, timing and controls. Both Chromium and Firefox played all 28 files in an offline copy extracted from the ZIP. I checked the layout from 320 to 1920 pixels wide. The game export includes none of these files.

Chromium used to replace the gallery when it followed a local download link. **Open AVIF** now opens a separate tab when reading from disk. Touch, mouse and keyboard tests kept the same actor selected in both browsers. When the gallery runs on a web server, **Save AVIF** downloads the animation. In both browsers the saved file matched the original byte for byte.

## In the yard

Each pair uses the same camera at 1.5 m. The existing outfit is on the left. The specialist is on the right. The full gallery on the [review draft for #274](https://github.com/edgarMeinart/kalkune-16/releases) also has 3, 9, 15, 24 and 60 m, the two detail transitions, darkness, the flashlight and the five cuts. Draft downloads require repository write access.

| Sprinter | Jumper |
|---|---|
| ![Runner and sprinter](img/2026-12-30-zombie-specialists/sprinter.webp) | ![Runner and jumper](img/2026-12-30-zombie-specialists/jumper.webp) |
| The orange shirt dips before the burst. Break line of sight. | Move out of the landing area. A low ceiling prevents takeoff. |

| Bog frog | Sharkhead |
|---|---|
| ![Lurker and bog frog](img/2026-12-30-zombie-specialists/frog.webp) | ![Runner and sharkhead](img/2026-12-30-zombie-specialists/sharkhead.webp) |
| Short, low hops end in a bite. | Below half health its run quickens. |

![Frog bite, open and at contact](img/2026-12-30-zombie-specialists/frog-bite.webp)
![Shark bite, open and at contact](img/2026-12-30-zombie-specialists/sharkhead-bite.webp)

| Spewer | Fume carrier |
|---|---|
| ![Heavy figure and spewer](img/2026-12-30-zombie-specialists/vomit.webp) | ![Heavy figure and masked carrier](img/2026-12-30-zombie-specialists/gas.webp) |
| Acid leaves the mouth and splashes down. | The broken valve leaves a poison cloud for five seconds. |

| Chainsaw head | Pinhead giant |
|---|---|
| ![Worker and chainsaw head](img/2026-12-30-zombie-specialists/chainsawhead.webp) | ![Brute and giant](img/2026-12-30-zombie-specialists/pinhead.webp) |
| The motor revs before a cut. The blade works even after the attacker loses both hands. | Dodge the shoulders. A hit makes the giant stagger before the next slam. |

![The guide, chain and motor from two angles](img/2026-12-30-zombie-specialists/saw-profile.webp)

| Succubus | Incubus |
|---|---|
| ![Sportswear and folded wings](img/2026-12-30-zombie-specialists/succubus.webp) | ![Jacket and horns](img/2026-12-30-zombie-specialists/incubus.webp) |
| A bite restores the life it takes. A parry stops it. | The call restores up to 22 HP each to five wounded allies within 8 m. |

| Swamp witch | Two jumps |
|---|---|
| ![Screamer and swamp witch](img/2026-12-30-zombie-specialists/witch.webp) | ![Jumper and frog in the air](img/2026-12-30-zombie-specialists/leap.webp) |
| The witch calls six more enemies. | The high jump rises 1.85 m and the low one rises 0.89 m. |

## Playing the encounter

I also used the release web build with a fresh browser profile, without the debug console. I selected English, typed a name, entered the yard and used **Esc → Call the horde here**. All eleven specialists arrived in the first wave of 44. The page loaded the eleven extra models and their sound pack. Its only game connection was the local WebSocket.

![Calling the siege from the pause menu and the start of the first wave in the release build](img/2026-12-30-zombie-specialists/call.webp)

These frames come from the local game and its Rust server. The test moves the player near one arrival. The client runs the AI, sends its actions and listens for damage, summons and healing. The fixed-pose comparisons above run separately.

| The high jump | The short hop |
|---|---|
| ![Jumper in flight by the garages](img/2026-12-30-zombie-specialists/jumper-live.webp) | ![Bog frog just after landing](img/2026-12-30-zombie-specialists/frog-live.webp) |
| The jumper closed from 11 m and landed a 21-point hit. | The frog stopped 1.19 m from the player and bit for 12. |

| The saw | The jaw |
|---|---|
| ![The blade at contact](img/2026-12-30-zombie-specialists/chainsawhead-live.webp) | ![The jaws behind the sights](img/2026-12-30-zombie-specialists/sharkhead-live.webp) |
| The motor was running. Two hits dealt 22 damage each at 1.67 m. | The shark stopped at 1.31 m and delivered two 24-point bites. |

| The giant | The carrier |
|---|---|
| ![The giant recoils on impact](img/2026-12-30-zombie-specialists/pinhead-live.webp) | ![The carrier just before opening the valve](img/2026-12-30-zombie-specialists/gas-live.webp) |
| The giant charged at 9.40 m/s and stopped 1.60 m away. A shoulder hit cost the player 38 HP. The giant staggered for about 0.81 seconds. | Three five-point damage events followed the cloud release in this fight. A separate run below timed the cloud from release to expiry. |

At a 10 Hz simulation rate, a long step and a skid could previously bring the giant within 0.66 m of the player. The last approach step now leaves space for the skid. Its initial speed during recovery depends on how much space remains. The ordinary Brute still runs through. The new tests cover head-on contact from five distances and sidesteps at 10, 30 and 60 Hz.

The sprinter reached 9.17 m/s. The witch raised the count of scheduled attackers from 44 to 50. The incubus issued a call in the field. The controlled browser test shows the rally on a wounded ally. The server tests also cover the range, number of recipients and closed doors.

Two extra runs used the player's gun and normal bullet damage. A sharkhead took three hits. Its life went from 148 to 131, 121 and 70 HP. It reached 6.73 m/s and bit for 24. A succubus took a 17-point hit, then bit for 16. The server sent the new value of 133 HP, up from 117.

| Ordinary bite | A bite after a wound |
|---|---|
| ![The succubus after the player took 16 damage](img/2026-12-30-zombie-specialists/succubus-live.webp) | ![Light returns to the wounded succubus in an earlier run](img/2026-12-30-zombie-specialists/drain.webp) |

![The poison cloud in an actual siege](img/2026-12-30-zombie-specialists/fumes.webp)

The server sends the radius, remaining lifetime and expiry on its clock. Two overlapping clouds share the damage timer. The client clears the cloud and stops its hiss when it expires. The following controlled comparisons show the same effects in daylight and darkness.

![Poison in daylight and darkness](img/2026-12-30-zombie-specialists/cloud.webp)
![A rally in daylight and darkness](img/2026-12-30-zombie-specialists/rally.webp)

In this encounter the player stayed in the cloud while other attackers closed in. The first poison tick took five HP. The fourth arrived at 2.47 s and finished the player. The kill feed and respawn screen both identified the fumes.

![The carrier after the first poison tick, then the poison message during respawn](img/2026-12-30-zombie-specialists/poison.webp)

## A late spectator

Two browsers joined a local wave as a player and a late spectator. The spectator received all eleven roles in the greeting. Both clients drew the corresponding meshes. The jump rose 1.66 m on the player’s screen and 1.68 m on the spectator’s. Both went forward through the leap and into the landing. In a separate wave the spectator received 4.28 s of a five-second cloud. The two clocks read 3.494 s and 3.512 s when sampled together. Both clouds cleared.

![The jumper from the player on the left and the spectator on the right](img/2026-12-30-zombie-specialists/peer-jumper.webp)
![The same cloud on both screens](img/2026-12-30-zombie-specialists/peer-gas.webp)

A later test after the update to medium crowds measured a difference of 217 ms between the two countdowns. A page could keep counting after a slow frame had already spent that time on the server. The server now gives all viewers the same expiry time. The page uses the remaining seconds only while it waits for its first snapshot. The test pauses the clock of the picture, advances server time and checks the end of the last puffs and the hiss.

In two more local waves the spectator received 4.33 and 4.14 s of the five-second cloud. The release and the late arrival had exactly the same server expiry in each pair of messages. The test polled both pages in parallel every 25 ms. It observed the two removals 13.5 ms apart in the first wave and 12.1 ms apart in the second. These intervals include time to read each page.

The test cameras in `tools/specialist_play.mjs` now check for trees along their sight lines. A physics ray can miss the branches between the camera and a jumping actor. On the repeated run the player and spectator each saw 31 flight poses, rising 1.70 and 1.66 m respectively, and both saw the landing.

## How the bodies work

- `game/zombies/brain.gd`, `specialists.gd` and `zombies.gd` time the approach, burst, jump, recoil and landings. The sprinter can cover most of a metre between simulation steps. The final step stops short of the player to leave room for the attack itself. At full extension the chainsaw reaches 1.436 m from the root. The root stops 1.66 m away.
- `web/src/zombieRig.js`, `game/zombies/rig.gd`, `body.gd` and `body.gdshader` keep the existing crowd shader and bone palette. The chain travels around its guide. The bite bends the lower jaw with the motion of the head. Both use a second pair of texture coordinates on the affected vertices. The hit test follows the skull. Horns, the blade and wings add no head target.
- `game/zombies/horde.gd` lets other game files load while the preview prepares all 18 rigs. A specialist needs its own body to show the player how it attacks. The ordinary game can still join with just the first rig.
- `web/src/specialistPieces.js` extracts five pieces per specialist from the near mesh. `game/zombies/horde.gd` and `specialist_piece.gd` carry the pose and material into the throw. A piece turns on its contact points, rebounds and settles on the local slope. The chain and jaws stop when detached.
- `game/audio/audio.gd`, `game/zombies/effects.gd`, `game/lamps/lamps.gd` and [the sound pack](../data/specialists/README.md) add nine cues, the nearest motor, a timed hiss, flashes and particles. The spewer and shark use the game's existing spit and bite sounds.
- `game/folk/orders.gd`, `game/hud/hud.gd`, `game/zombies/kinds.gd` and `game/menu/lang/siege.json` name the attackers in English, Latvian and Russian. A poison death has its own message.

In the first 128-body test the names of the fume carrier and spewer overlapped. Both were close to the crosshair. The preview now shows one role at a time. A small change of aim between adjacent heads keeps the same name. The same list of specialists selects the nearest running motor. Named residents keep their own labels.

![Two labels over the crosshair on the left and the shared role label on the right](img/2026-12-30-zombie-specialists/aim.webp)

The earlier local preview dropped the same generic head from each body. On the right the engine and antlers now come away with their heads.

| Chainsaw head | Swamp witch |
|---|---|
| ![Generic head and matching motor](img/2026-12-30-zombie-specialists/chainsawhead-piece.webp) | ![Generic head and matching antlers](img/2026-12-30-zombie-specialists/witch-piece.webp) |

## Isolation

The texture worker of `b88c6f9` converted 116 images with 1,274 mip levels in four format configurations (BPTC, S3TC, ETC2 and ETC2 with ASTC). Its GPU output matched byte for byte before and after normal-map compression and after the web export. This checks the codecs on one machine.

The model list in `models.lock.json` stays unchanged. `tools/specialists.mjs` builds a separate `build/specialists` with its own hashes, models and sound pack. `game/net/net.gd` requires the local page, its marker, an explicit `specialists=1` and a loopback server. Only a separate, explicitly enabled, loopback-only server accepts the preview revision. Ordinary, published and test-room pages cannot negotiate it. No workflow or live service changes.

## Checks on this computer

- On main at `c59b958e`, `tools/check.sh` passed 30,101 assertions in 77 Godot suites, including 490 in the new suite, plus 220 web tests, 13 MCP tests and 67 Python tests. Debug and release web exports passed.
- Two installs from the review ZIP files passed. One used the original seventeen bodies and one used the new models. The 148 files in the standard web build and the model lock kept their SHA-256 digests.
- The Rust tests passed 1,004 cases in each build, with 22 ignored. The WebSocket test confirmed both join modes and a late spectator. The local browser recorded 336 views and 22 detached heads in flight or at rest. The game applied six five-point poison ticks over five seconds and stopped on expiry.
- The web test fired at the head, both forearms and both calves, checked the outgoing part, applied the corresponding wound and verified the next ray. The specialist run covered 55 hits. The joint build with [#296](https://github.com/edgarMeinart/Kalkune/pull/296) and all 28 appearances covered 140. This separate correction lets headshots reach the Glutton above its chest.
- A headless replay of the packed poses tested six angles, four distances, four clips and four times per clip. Of 4,224 rays toward the face, 3,888 hit the head. Rays toward the eyes hit the head 4,062 times. An arm or another nearer body part can occlude the target.
- `tools/specialist_physics.mjs` fires two grazing shots per pose, 2 mm inside the ends of the fitted head. Applying the new distance filter from main with only the human dimensions lost 1,257 valid shots at the sharkhead’s snout. The filter now includes the two ends of the fitted capsule and its radius. All 45,660 shots matched a full test of the parts. A separate replay of 136,980 rays over sloping ground, previous poses, wounds and transitions also gave no differences.
- The same tool checked 5,280 throws of the 55 parts over level and sloping surfaces. The slowest stop was 3.103 s on the level and 9.095 s on a slope. The largest final contact error was below 0.001 mm.

The comparison used a client based on `43cf9ce`. Each run drew 128 bodies in the same yard at 1280 × 720, with 22 near, 58 middle and 48 far. The first number uses the 17 new ordinary appearances. The second swaps in specialists. The test used Chromium with ANGLE OpenGL and an RTX 4060 Ti. Each number is the median of fourteen groups of 500 frames, with the run order reversed halfway through. The test read the 3D viewport size before the first group and after every group.

| Local preview | Median frame | 95th percentile | Draw calls | Median change |
|---|---:|---:|---:|---:|
| 11 specialists | 9.55 → 9.75 ms | 13.25 → 13.60 ms | 826 → 792 | +2.09% |
| 44 specialists | 9.85 → 10.30 ms | 13.55 → 14.45 ms | 824 → 840 | +4.57% |

| Ordinary roster | One of each specialist and 117 ordinary actors |
|---|---|
| ![128 ordinary](img/2026-12-30-zombie-specialists/wave-ordinary.webp) | ![128 with specialists](img/2026-12-30-zombie-specialists/wave-combined.webp) |

## Limits

The expansion adds 26,031,404 bytes of packed models (24,281,824 after web compression) and 176,156 bytes of individual sound files to the local setup. Movement still uses the family's navigation capsule. A wing, antler or blade can pass through a narrow doorway. Individual encounters vary with the terrain and nearby attackers. The timing figures describe this GPU and camera. The separate [ordinary roster measurements](https://github.com/edgarMeinart/kalkune-16/blob/feat/zombie-realism-glutton/changelog/2026-12-30-zombie-glutton.md#cost-and-contact) cover the ticket's 5% and 45 MB limits.
