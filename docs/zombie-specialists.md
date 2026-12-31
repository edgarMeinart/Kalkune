# A local siege with eleven new opponents

This is the optional companion to [Kalkune #274](https://github.com/edgarMeinart/Kalkune/issues/274).
You play a survivor. The game controls the attackers. The first great siege wave introduces one of each specialist in place of ordinary field arrivals. Later waves rotate the order. The wave keeps its original size. The inhabitants of the houses, surprise hordes and calls for help keep their usual enemies.

## See the actors offline

Open [samples/zombies/index.html](../samples/zombies/index.html) directly in a browser. The [gallery guide](../samples/zombies/README.md) lists the 17 ordinary appearances and the 11 specialists, with an animated AVIF and four still views of each. The same viewer and fonts are in `zombies-avif.zip` on the review draft. These Blender shots work without a game build or server.

## Play on this computer

Use the [matching server](https://github.com/edgarMeinart/kalkune-16-server/pull/70) and the [Blender assets](https://github.com/edgarMeinart/kalkune-16/pull/103).
The review models are on the [owner's draft release](https://github.com/edgarMeinart/kalkune-16/releases). The draft needs repository write access. You can also build the model pack from source. The [ordinary build instructions](../README.md) give the required engine and web templates.

On the releases page choose **Zombie realism · local owner review for Kalkune #274**. With the GitHub CLI you can also download the files by name. The first is required when using the prebuilt expansion. The other two give the optional 17 replacements and the offline gallery.

```sh
gh release download zombie-realism-review-274 -R edgarMeinart/kalkune-16 \
  -p specialists-pack.zip -p zombie-set-274.zip -p zombies-avif.zip
```

1. Unzip `specialists-pack.zip` to an empty folder, for example `../local-siege`. It contains `specialists.json` and eleven packed GLBs. For a build from Blender use the folder `data/glb/specialists/pack` in the authoring checkout instead.
2. Run these commands in the **client** checkout.

```sh
bun tools/models.mjs pull
tools/build.sh
bun tools/specialists.mjs ../local-siege
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/specialists
```

3. In a second terminal, start the **server** from the matching Rust checkout. The fast siege setting shortens the wait for testing. Leave it out to keep the usual countdown.

```sh
K16_SPECIALISTS=1 K16_SIEGE_FAST=1 K16_ADDR=127.0.0.1:9000 \
  K16_ORIGINS=http://127.0.0.1:8080 cargo run --locked --features specialists
```

4. Open [the local preview](http://127.0.0.1:8080/?server=ws://127.0.0.1:9000/ws&specialists=1), enter as a player, and press Esc. Choose **Call the horde here**. Wait for the countdown. Look toward the fields. Aim at a nearby specialist to see its translated name. **Stop the horde** ends the siege.

![The command at the bottom of the pause menu and the first wave in the local preview](../changelog/img/2026-12-30-zombie-specialists/call.webp)

[The chest and head correction in #296](https://github.com/edgarMeinart/Kalkune/pull/296) is now in the base game. A broad chest can no longer hide the Glutton’s whole face from a frontal shot. The eleven specialist targets use their own skull measurements.

To see the 17 replacement appearances and the 11 specialists together, unpack `zombie-set-274.zip` to `../ordinary-274`. Stop the local web server and use the following command in place of the installer in step 2. Serve the same preview folder again.

```sh
bun tools/specialists.mjs ../local-siege --base ../ordinary-274/models
```

## What to watch for

| Opponent | Warning and response |
| --- | --- |
| Sprinter | The orange shirt drops forward. A burst reaches 9.2 m/s for 1.4 seconds. Break its line of sight. |
| Jumper | It can leap from 9.5 m away with a 1.85 m apex. Move sideways before it lands. A low ceiling blocks takeoff. |
| Bog frog | Look for a low crouch, webbed fingers and short repeated hops. The jaws snap at the bite. |
| Spewer | The shoulders contract around the belly before it throws acid. Leave the splash area. |
| Fume carrier | A valve opens. Leave the yellow-green cloud. Its radius is 3.6 m and it lasts five seconds. Overlapping clouds share one damage interval. |
| Sharkhead | At half health the charge quickens from 3.9 to 6.8 m/s. Keep out of its bite. |
| Chainsaw head | The nearest motor is audible through walls at reduced volume. It revs before contact, spits sparks and cuts through barricades even after the creature loses its hands. |
| Pinhead giant | A small skull sits between two fans of pins. Sidestep the 9.4 m/s charge. A direct shoulder hit staggers the giant briefly. Move away before the two-handed slam. |
| Succubus | The wings fold inward before the bite. It recovers the health its victim actually loses. A katana parry prevents the drain. |
| Incubus | A call sends sparks to as many as five wounded allies within 8 m. It can restore 22 HP each. Bosses are excluded. |
| Swamp witch | A green flash precedes a call for six reinforcements. The new arrivals are ordinary enemies. |

Squad orders, the boss bar and the cause of death name the attacker in English, Latvian or Russian. A poison death names the fumes. Acid keeps its own message.

## Isolation and checks

The preview installer reads `build/web` and writes its sibling `build/specialists`. It verifies model hashes, the joint order, the three meshes, clip names, timings, secondary motion and the worker's GPU animation rows. Only the preview receives the extra models and sound pack. The optional base overlay checks the order, dimensions and animation contract and replaces only the seven ordinary models and their metadata. The existing interaction clips stay in place. The installer uses the same Meshopt compression as the web export, writes new checksums in the preview and verifies the result before replacing a previous preview. The review files stay unchanged.

The page requires a preview marker, the explicit query, a local page and a local game server. Test rooms stay outside this mode. The server requires the build feature and setting, a loopback listener and local origins. Only the server assigns roles. The two sides agree on specialists revision 1 during the join. A mismatched client receives the usual stale-build response.

To turn it off, stop both processes. Launch the regular server without the feature or flag, serve `build/web` and omit the preview query. No deployment configuration changes are required.

For the browser checks, use `tools/build.sh --debug` to see engine errors in the browser. Build the server with `cargo build --locked --features specialists` and install the preview above. Run each test command under its own `chrome` lease as in the repository instructions. Pass the server checkout as the first argument of the play test.

```sh
bun tools/specialist_play.mjs ../kalkune-16-server normal
bun tools/specialist_play.mjs ../kalkune-16-server unselected
bun tools/specialist_play.mjs ../kalkune-16-server preview
bun tools/specialist_play.mjs ../kalkune-16-server encounter
bun tools/specialist_play.mjs ../kalkune-16-server encounter pinhead
bun tools/specialist_play.mjs ../kalkune-16-server peer gas
bun tools/specialist_play.mjs ../kalkune-16-server peer jumper
bun tools/specialist_looks.mjs
bun tools/specialist_looks.mjs --combat
```

The play test launches a fresh local server with memory-only state. The first pair verifies the opt-out cases. The next two play runs check a real field wave and an encounter with a fume carrier. The giant test follows its roar, shoulder contact and recovery.

Each `peer` run starts a player and a spectator with separate profiles in the same Chrome lease. The spectator joins after the eleven arrivals. Both must see all eleven role names and corresponding meshes. The test checks for trees along the player’s and spectator’s lines of sight. In `peer gas`, a late spectator receives the time left in the cloud. The two packets must carry the same server expiry time. Before the first snapshot the page counts down the remaining seconds. After that it checks the server clock even when a frame stalls. The test polls both pages in parallel every 25 ms. Both the two remaining times and the times at which the two clients clear the cloud must agree within 0.4 seconds. In `peer jumper`, both pages must see a rise of at least 1.2 m, forward progress through the leap and a separate landing. The screenshots and jump traces go to `build/siege-check/peer/`.

The looks test stages fixed poses. Its combat mode tests local rays, wound and limb responses, a cloud and a rally with simulated incoming events. Captures go to `build/siege-check`.

After `encounter` you can supply any of `sprinter`, `jumper`, `frog`, `vomit`, `gas`, `sharkhead`, `chainsawhead`, `pinhead`, `succubus`, `incubus` or `witch`. The client places the player near a real arrival. It records actions, motion and pictures under `build/siege-check/field/<role>/`. The trace includes the wave total on either side of the action. The witch test expects six additional arrivals. The giant must land a shoulder hit, stagger and deal 38 damage. The motor test checks the actual loop on the saw. Terrain and other enemies can interrupt the encounter. Check the pictures and `field.json` if it fails.

Two more encounters use the player's gun. The test looks down the sights and fires at the chest until the server confirms the necessary damage. A different attacker can kill the shooter first. With `encounter sharkhead --fire` it waits for the acceleration at half health. With `encounter succubus --fire` it waits for the wounded attacker to regain health after a bite. Results go to `build/siege-check/wounded/<role>/`. Run each under a separate Chrome lease.

Run `bun tools/specialist_physics.mjs` after the Godot import to check the installed meshes. For every pose, two shots graze the edges of the fitted skull. The quick test that discards distant rays must give the same result as checking every body part.

The same tool bakes the five fragments per actor with the unpack worker. It tries 48 throws on level ground and 48 on slopes with eight frame intervals. Each part must stop within 20 seconds. At rest every vertex must clear the plane, with the lowest point within 0.1 mm of it.

Four more checks use the browser. Run each command under a separate Chrome lease. The measurements need an exclusive lease.

```sh
bun tools/specialist_looks.mjs --parts
bun tools/specialist_looks.mjs --combat --ordinary
bun tools/specialist_looks.mjs --crowd
bun tools/specialist_looks.mjs --crowd --wave
```

The first shows the head in flight and on the ground. The second runs the same five shots on each of the 28 appearances. Use both model packs for that check. Omit `--ordinary` to check only the eleven specialists. The third compares 128 ordinary attackers and 128 drawn from the entire roster on the same page. The last uses one of each specialist in the nearest 11 places and 117 regular attackers. Each comparison uses the same positions and camera, with a warm-up and seven sets of 500 frame times for each group. Add `--combined-first` to reverse the order. Use the optional base overlay for the combined run.
