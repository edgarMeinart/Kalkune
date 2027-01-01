# The modules of the game

`game/main.gd` loads the site and starts the modules in the order of `MODULES`. A module is `game/<name>/<name>.gd`: a `Node`
with `func setup(world: World) -> void` (it may wait). It finds the others with `world.module(&"fx")`, which is `null` while
that module is not in the project **or starts later in the order**: connect to the signals of a later module after `world.built`
(`_listen` of `plants`, `lamps`, `fx`). A module must work without the others. A module changes only its own directory, its own
tests (`game/tests/test_<name>.gd`) and its own shader file. `world.ray` is the first solid thing on a way, `world.touch` that for a hand
(it goes through the wire of a fence). Units: metres, seconds, radians, the game axes of the old game
(x east, y up, z = plan y). All numbers of the game (damage, speed, sizes) come from the old code, not from memory.

| Module | Old files | Gives |
| --- | --- | --- |
| `net` | `net.js`, `remote.js`, `profile.js` | Protocol of the server. Signals `opened`, `closed(reason)`, `joining_again` (the link broke in the first 20 s of the game: one more try by itself, `mode` stays "play"), `mode_changed(mode, problem)` (text keys of the old game or ""), `welcomed`, `event(ev: Dictionary)`, `snapshot(data: PackedByteArray)`, `cars(data)`, `zombies(data)`; the frames of types 3, 4, 5 come as `event`. `send(ev: Dictionary)`, `send_bytes(data)`, `send_car(frame)`, `send_part(kind, index, value)` (tables `sw`, `panel`, `meter`, `curtain`), `my_id: int`, `welcome: Dictionary`, `mode: String` ("menu", "play", "spec"), `alive: bool`, `play(name, look, access)`, `settled()` (await: 30 frames in a row came in time; the link opens only then), `spectate()`, `leave()`, `forget()`, `profile: Profile` (the name and the token: in `localStorage` of the page; in the app in the file `user://profile/profile.json`, for this user of the computer only; nothing stays in a test and in a test room), `signed`, `ping: float` (ms, −1 = none), `time: float` = the server time to show in this frame (for `Track`, `PoseTrack`). The others set: `weapon`, `kit`, `device` (`weapons`), `language` (`menu`), `seated`, `lean` (`vehicles`). It sends the own state at 30 Hz. Doors: `set` of table `door` in both directions, `gates`. `alone`: he plays without a server and without `welcome`, because this build may not join the players (`is_alone()`: it has not all modules, or it is not the published page and not the app of the owner, `official`, with the open gate `APP_PLAYS`), or because no server answered 2 calls of 10 s (`unreached`). `NetLink` (`link.gd`) is the WebSocket: the worker of the page, or without a page a thread (`Wire`) with the same pings and the same limit for old poses; `origin` is `APP` in the app. `closed("net.staleApp")`: the server has another protocol and this is no page; `newer` opens the page of the new build (`AppUpdate.get_newest`). |
| `environment` | `autumn.js`, `vertexLight.js`, `resolution.js` | The clock and the weather: `hour`, `abs` (hours since the first midnight), `goal`, `clock: String`, `rushing`, `night` (0..1), `wet`, `rain`, `fog`, `weather` (id), `wind: Vector3`, `light: Color` (linear, for smoke), `exposure`, `sun: DirectionalLight3D`. `set_env({hour, rate, weather}, now, run)`, `choose({hour, weather})` (a player: the clock runs there), `set_clock(hour, rate, weather)`, `set_graphics(options)`, `set_aim(a, scoped, lens_radius)`. The 3D picture is in its SubViewport `view`. Only `update_view()` switches it on and off: `cover(on)` = something opaque lies over the window, `rests()` = nothing is drawn now. A picture that the world shows goes through `feed(port)`: it rests with it. Shader globals `env_*`. Files `world/weather.gdshaderinc` (`env_surface`, `ENV_OUTPUT`), `world/light.gdshaderinc`, `world/mirror.gdshaderinc`. `Lit.from(material)` = a standard material in the light of the game; `EnvironmentWeather.row(name)`, `.dress(material, name)`. |
| `lamps` | `lights.js`, `beacon.js`, `curtains.js` | Lamps, switches, panels, meters, `curtains`. `flash(at, kind, strength, also) -> Object` (`position`, `gain`, `end()`), `usable(from, to) -> {kind, i, parts, use, dist, on}`, `lamp_at(at) -> PackedInt32Array`, `lamps[i].lit`, `units`, `windows()`. Damage: `shot(from, to)`, `blast(at, radius, hole)` -> `{l, m}` for the server, `break_list({l, m}, way)`, `break_lamps(at, radius) -> Array`, `rebuild(house)`. File `world/lamplight.gdshaderinc` (`lamp_surface`, `lamp_yard`); `world/lamp_rules.gdshaderinc` comes from `tools/lamp_rules.mjs`. |
| `audio` | `audio.js`, `ambience.js` | `play(sound: String, at: Variant = null, volume := 1.0)`, `step(surface, at)`; more below. |
| `fx` | `fx.js`, `rubble.js`, `pits.js`, `soot.js` | `impact(at, normal, surface, w, way, thing)`, `ricochet(at, normal, way, surface, thing) -> bool` (sparks), `glance(...)`, `blood(at, way, size)`, `armor_hit(at, normal, way)`, `blast(at, kind, surface, normal, jet, ground, hole)` with `kind` heat, c4, car, frag, collapse, `trail(from, to, stage, head)`, `muzzle(at, way, w, own, mods)`, `flash_at(at, way, look)`, `gas(at, way, look)`, `torch(at, way, seconds, strength, near)`, `flare_smoke(at, way, alpha)`, `particles(spec)`, `flash(at, kind, strength, also) -> Object`, `marks` (`wipe(gone: Callable)`), `air` (`air.gd`: rain on the ground, drops from the edges of roofs, leaves, patches of fog, breath, dust in the sun; each page makes its own), `wind() -> Vector3` (m/s), `clear()`. A hit throws out as much as its gun says (`_weight`: a pellet little, the heavy gun of a vehicle much). |
| `territory` | `town.js`, `townWorker.js`, `detail.js`, `city.js`, `siteRoads.js`, `things.js` | The map outside the site. `ready_at(x, z, y := NAN) -> bool` (with `y` the rooms of a house too), `ground(x, z) -> float`, `water_depth(at) -> float`, `address(from, to) -> String`; `built(x, z)`, `room_at(at) -> {house, name}`, `aim_house(from, to) -> int`, `usable(from, to) -> {kind, open, wait, dist, use}`, `use(from, to)`, `ground_grid(x, z)`, `blocks()`, `stream(x, z, r)`; for weapons `shot(from, to, damage)`, `blast(at, radius, own, hole)`, `add_hole(at, radius)`, `glass_between(from, to)`; for `glass` `panes_near(feet, radius)`, `smash(index, way)`; for cars `things.drive(…)`, `velocity`. Signals `tile_loaded(key, rect)`, `tile_unloaded(key)`. Bodies have the metas `surface`, `ground`, `tile`. File `territory/town.gdshaderinc`. |
| `plants` | `trees.js`, `grass.js`, `reeds.js`, `treeFall.js`, `pond.js`, `props.js`, `furniture.js` | Trees, grass, reeds, willows, the water, the furniture of the planner. `add_trees(key, rows)`, `add_reeds`, `add_ground(key, meshes)` and `remove_*` for the tiles; `shot(from, to, damage) -> {tr}`, `wall(from, to) -> float`, `blast(at, radius, own)`, `vehicle(id, kind, own, mass, pose, velocity, delta) -> Vector3` (each vehicle in each physics step), `set_vehicles([[place, nose, kind]])` (the lawn under them), `set_bare([Vector3(x, z, radius)])` (no lawn there), `set_sight(half field)`, `water_depth(at)`, `trees_near(x, z, reach)`. Static: `plants/water.gd` `material("river"/"lake"/"flow")`. |
| `destruction` | `destruction.js`, `terrain.js`, `plans.js`, `ground.js` | See "Holes, craters, glass" below. File `world/holes.gdshaderinc`. |
| `glass` | `glass.js`, `windows.js` | See "Holes, craters, glass" below. |
| `players` | `actors.js`, `ride.js`, `deathView.js` | The other players and the bodies. `list: Dictionary[int, RemotePlayer]`, `get_player(id)`, `name_of(id)`, `online()`, `crowd()`, `plan_dots()`, `living() -> Array[Dictionary]`, `hit(from, to, skip_vehicle) -> Dictionary` ({id, part, position, dist}), `struck(id, part, at, way, w)`, `fired(id, w)`, `muzzle(id)`, `blasted(at)`, `planted(id)`, `act(name)` (Actor.ACTS), `mods(id, w)`, `body(look) -> Node3D`, `first_person(look) -> Arms` (`pose(gun, idle_t, still, clip, clip_t, w)`), `vest_item()`, `throw_data()`, `set_shadows(on)`. Signals `killed(by, id, w)`, `died(by, w, seconds)`, `revived`, `hurt(by, damage, way)`, `grade(gray, flash)`. It asks `weapons` for `fitted(w, mods)` and `held_model(name)`; `vehicles` for `pose(c)`, `kind(c)`, `flood(c)`, `seat_pose(c, s, lean)`, `foot_points(c, s)`, `exit_point(c, s)`, `facing(c, s)`, `hold_door(c, s, seconds)`, `pull_pose(id)` and `pulls` (`CarPulls`: a zombie pulls a player out of a car, both bodies by the clock of the server; `players/pulls.json` from `blender/build_pulls.py` of kalkune-16), `lower_window(c, s, down)`, `throw_point(c, s, way, v)`. The event `linger {id, s}` = player `id` left the game and his body stands for `s` seconds more: `RemotePlayer.gone` is the mark above his name (`hud.gone`, the seconds by the clock of the page), null for all others. `left` or his death take it away. The body is a player as each other for `hit`. |
| `weapons` | `game.js`, `arsenal.*`, `ballistics.js`, `scope.js`, `attachments.js`, `devices.js`, `inventory.js`, `wheel.js`, `grenades.js`, `throwView.js` | The guns of the own player, bullets, rockets, C4, grenades, armor. State: `alive`, `hp`, `armor`, `money`, `kit`, `current` (255 = none), `aimed`, `state_flags()`. Life: `revive()`, `die()`. For the player: `sensitivity`, `move_factor`, `aiming`, `view_offset`, `wheel_open`, `page_open`, `sill_gun()`. For the other players: `fitted(w, mods) -> {node, S}`, `held_model(name)`. For the HUD: `shots.streak(a, b, bright, seconds)` (the line of a round of another module), `gun_state()`, `nades_state()`, `breath_state()`, `slots_state()`, `usable(from, to)`. Input: `trigger(down)`, `hold_aim(down)`, `select(w)`, `grip(down)`, `detonate()`, `light_torch()`. Files `weapons/first_person.gdshaderinc` (own hands over the world), `weapons/arsenal.gd`, `weapons/ballistics.gd`. |
| `vehicles` | `vehicles.js`, `drive.js`, `dent.js`, `dash.js`, `btr.js`, `btrGuns.js`, `tracks.js` | Moskvich (vehicles 0 to 12), BTR-80, and the tractors, cars and lorries of the land ("Kinds of vehicles" below). `list: Array[Vehicle]`, `pose(c)`, `kind(c)`, `flood(c)`, `velocity` of a `Vehicle`; `near(at, reach)`, `aimed(from, way, reach)`; `seat_state() -> {c, s, view, lean, btr}` ({} = on foot; `view` is board, fp, sight, tp or drone), `eye_of(seat)`, `seat_pose(c, s, lean)`, `foot_points(c, s)`, `exit_point(c, s)`, `facing(c, s)`, `hold_door(c, s, seconds)`, `throw_point(c, s, way, v)`; `ray(from, way, length, skip) -> Array` of {dist, car, kind (pane, body, wheel), pane, part, position, normal, armour, burning, node}, the last one stops the bullet; `skip` −1 = also the own car, as for the shot of a passenger; `break_pane(c, pane, at, way)`, `body_of(c) -> Node3D` (what is stuck to it goes with it), `blast(at, radius, own)`, `map_marks()`, `seated()`. Signals `seat_changed(c, s)`, `exploded(c, at)`. It has the guns of the BTR with their own flight of the bullets. `probe({"put": [c, x, y, z, yaw, m/s, roll]})` for the checks in a browser. It asks `plants`, `territory` (`water_depth`, `ready_at`, `ground`), `lamps` (`flash`), `fx`, `audio`, `hud`. |
| `garages` | `garages.js` | The 117 boxes: `boxes`, `box_at(p)`, `inside(p)`, `openness(box)`, `hides(at, eye)` (a car in a shut box is not drawn). The leaves of a gate turn together: `Site.gates`. It gives `lamps.set_sky(lamp, part)` the day in a box and hears `hole_made` and `restored` of `destruction`. |
| `works` | new | The sandbag walls of the players and squads; see "The sandbag walls" below. |
| `turrets` | new | The turrets of the players: models, motion, fire, the menu, the plan; see "The turrets" below. |
| `gear` | new | Claymores, fast travel, artillery, the binoculars, the tools of the world map; see "The field kit" below. |
| `zombies` | `zombies.js`, `zombieNav.js`, `zombieActors.js`, `zombieKinds.js` | The siege; see "The siege and the people" below. |
| `quiet` | new | The quiet mode: the eye, the heads, the ring of a sound, the silent kill, the tag; see "The quiet mode" below. |
| `folk` | `folk.js` | The survivors, their shots, the signal rockets; see "Ambushes and survivors". |
| `jobs` | new | The four professions: the record book, the tools, their charges; see "The professions" below. |
| `people` | `quests.js`, `shops.js`, `shopView.js` | Missions, their cards and marks, crates, dealers, the war report, the lines for a new player; see below. |
| `ambush` | `ambush.js` | The ambushes on the road; see "Ambushes and survivors". |
| `sectors` | new | The war for the sectors as the server tells it; see "The front" below. Without data of the server it is empty, and nothing of the front shows. |
| `battles` | new | The battles far away in light, sound, figures and smoke; see "Battles far away" below. `far_shot(from, to)` for a shot that is too far for the flame of a gun. |
| `life` | new | The small life of the map: crows, animals, radios, bottles of gas, wells, swings, laundry, notes, smoke, televisions, leaves; see "The life of the map" below. |
| `hud` | `hud.js`, `glyphs.js`, `siegeHud.js` | `note(parts)`, `feed(parts)`, `hint(action, parts, text)`; more below. |
| `map` | `worldMap.js`, `mapWorker.js`, `signs.js`, HUD places of `main.js` | `place_of(at) -> String`, `address_of(house, seen) -> String`, `indoors(at) -> bool`, `show_map(on)`, `open`, `world_shown`. |
| `menu` | `menu.js`, `start.js`, `binds.js`, `i18n.js`, `lang/` | Entry, options, keys, languages. `text(key, params) -> String`; more below. |

The own player (`game/player/player.gd`, `world.player`; `main.js`) reads `glass` (windows), `territory` and `plants`
(`water_depth(at)`) and `weapons` (`sensitivity`, `move_factor`, `aiming`, `view_offset`, `wheel_open`, `page_open`, `sill_gun()`). Its
fields for all: `position` (the feet), `velocity`, `yaw`, `pitch`, `crouched`, `prone`, `on_floor`, `on_ladder`, `peek` (−1 left .. 1 right),
`seat` (the seat that moves him, module `vehicles`; null = on foot), `swims`, `under`, `air` (s, 20 = full), `mounted` and `sill` (the gun lies on a sill, m over the feet, else NAN), `window` (the window before
him, {} = none), `flies` (spectator), `active` (the keys work), `punch` (the view after a hit).

`?debug` in the address gives `kalkune.debug(command)` (`game/net/debug.gd`; on a server of this computer `{"run": code}` runs a GDScript expression on the `world`), `?join=<name>&look=<n>` enters without the menu and
`?server=<ws url>` or the environment variable `KALKUNE_SERVER` selects a server. `?room=<id>` opens a test room (`net.tests`, `net.room`): `Prefs.apart` keeps all choices in the memory of the page.
Without a page the same parameters come after `--`: `godot --path game -- join=Anna room=r7` (`page_of` in `net.gd`). `tools/app_play.mjs --server <dir of the server>` plays two such games on a server of this computer: both see each other, the zombies and the car of a hidden window go on, and the link lives while the thread of the game stands still for 40 s (`game/tests/app_play.gd`).
Use `push_error` and `push_warning` for faults: `game/net/report.gd` and `web/src/faults.js` send them to the server (`clog`). A game without a page has `game/net/faults.gd` (`Faults`) in place of `faults.js`: the same limits (one message in 5 s, 40 in a visit) and the same cleaning. They are twins: `web/test/faults.cases.json` has the cases that both pass, so change a rule in both files and write the answers again (`FAULTS_WRITE=1 bun test test/faults.test.mjs`). The load line of the app ends with `version=<commit> on app run <n> / <system> / <graphics card>` (`Report.app_of`).

Collision layers: 1 world, 2 door leaves, 4 panes, 8 players, 16 vehicles, 32 debris, 64 zombies, 128 things of the streets,
256 trunks round the player, 512 trunks that stop a vehicle and logs that lie, 1024 the shore where nobody goes on, 2048 the bodies
of the vehicles for the players (they stand on them, and do not hold them up), 4096 the bumper of a BTR (only for cars).

## The sandbag walls

The module `works` (`game/works/`) shows the walls of the server: `welcome.works`, `bnew`, `bhp`, `bgone` (README of `kalkune-16-server`, "Sandbag walls").

- `works.gd` has the list `pieces: Dictionary[int, Piece]`, a `StaticBody3D` for each piece (layer 1, metas `surface` = "sandbag" and `work` = its number) and the levels of
  detail. For the others: `piece_at(at) -> int` (0 = none), `near(at, radius) -> Array[Piece]`, `top_at(at) -> float` (NAN = no wall), the signals `changed(id)` and `gone(id)`,
  `on` (the server has walls), `walls` (`data/prices.json` of the server), `demo(rows)` for walls without a server.
- `rest_at(feet, forward)` = the wall before a player with the keys of `glass.window_at` and `work`. `core/ledge.gd` asks both modules and takes the nearer one.
- Without a window or a wall there `core/fence.gd` looks for a low fence. It uses only rays and the form (0.5 to 1.55 m high, at most 0.6 m thick), so a new fence needs nothing but its collision.
- `shot(id, at, way, sand, list)` = a round at a piece: where it comes out, or {}. `drive(…)` = a vehicle at the walls, as `TownThings.drive`. Both only show what the server decides (`land.b`, `bcar`).
- `collapse.gd` shows the sacks that fall (at most 40 in the air) and the sand of new tears. A sack in the air ends exactly at its place of `layout.gd`, and until then the picture of the wall leaves
  it out (`Piece.lies`). What fell first stays where it is: a later stage only adds sacks. A piece that comes with `welcome` shows no fall.
- `layout.gd` computes the sacks and the boxes of a piece. Its functions are pure and the numbers come from the number of the piece, so each page sees the same wall. A change
  there changes the walls of all players: a page with the old rule and one with the new rule see other sacks, but the same boxes.
- `heap.gd` draws a cell of 32 m: one MultiMesh for each mesh and level. Boxes inside the sacks (`WorksLayout.shade_of`) cast the shadow, the sacks do not. `Occlusion` has one box for each cell.
- **Pipelines.** Chrome on a Mac keeps 96 (program, vertex form, blending and target). All of a wall has `sack.gdshader` and one vertex form: 2 pipelines (depth, colour), also with sites. The shadow comes from a mesh of corners without a material, and its pipeline is there for the houses too. Make
  a new part with `Sacks.alike(points)`, in a MultiMesh with custom data. The outline has 1 more while the build mode is on.
- `builder.gd` is the build mode of the own player (#125): `mode` (off, wheel, outline), `aim(eye, way, feet, yaw, snap)` gives the place of the outline, `plan()` sends `bplan`,
  `begin_work(id, apart)` sends `bwork` or `bfree` while the use key is down. The server decides: a site shows only after `bnew`, and `bno` gives the reason.
- `ground.gd`: `check(kind, pose, feet, money) -> StringName`, `&""` = a piece can stand there, else the text `works.why.<reason>`. A new thing with a foot on the ground
  can use the same function with its own row in `walls.kinds`. The places where players come (`YARD`) are a copy of the list in `src/game.rs` of the server.
- `work_view.gd` moves the own hands over `ThrowView`. `weapons.lend(view)` gives the hands away: no shot, no aim and no grenade until `view.active` is false.
- A change of the stage makes new shape resources: `WayFinder` compares the resource and not its size.
- `sacks.gd` loads `sacks.glb` when the first piece comes; the file is not in `EARLY`. `sack(shape, level)` is one of `SHAPES`, `piece(kind, stage)` a whole piece for more than
  40 m (`stage` 0 whole, 1 torn, 2 half, 3 stump, 4 heap). In a MultiMesh `INSTANCE_CUSTOM` of `sack.gdshader` is tone (−1..1), dirt, sag and wear (0..1).
- **The nest** is the kind 4, a half circle of sacks (`WorksLayout.is_round`: `s` runs along the arc, `top_of` = the height there). Its row comes from `welcome.prices.nests`; an older server has none.
  It has no joints, and `Sacks` bends two straight pieces along the arc for its far mesh. `nest.gd` (`works.nests`) has the guns: `posts` by the number of the piece, `own` = the piece whose gun the own player has, `grips_of(id)` = the places for the hands of
  another player. While the own player has a gun, `player.seat` is this module: it sets his feet, his look and the camera. The use key sends `bman`, and only `bgun` of the server gives him the gun.
  `nest_gun.gd` draws and turns the gun (`nest.glb`, 3 levels, the materials of the guns), `nest_shots.gd` are its bullets on the way of `VehicleGuns` with the weapon number 103, and `nest_view.gd` holds
  the own hands at the grips. The others get the turn of the gun from the look of its gunner: no message goes out for it. The gunner can be a
  person of a squad (`bgun.by` from 60000, `Survivor.Pose.MANS`): `folk.gd` gives his `fshot` to `nests.fires`, and the use key takes the gun from him. `tools/nest_play.mjs` plays all of it on a private server.
- `blender/build_sacks.py` of `kalkune-16` makes the models. `tools/sacks.mjs` takes pictures of the models, `tools/works.mjs` pictures of walls, and with `--frames` the time of a frame.

## The turrets

The module `turrets` (`game/turrets/`) shows the turrets of the server: `welcome.turrets`, `turret`, `turs`, `turaim`, `turshot`, `turgone` and more (README of `kalkune-16-server`, "The turrets").
All numbers come from `welcome.turretkinds` and `welcome.prices.turrets`. Without `welcome.turrets` the module is off: it sends nothing and the wheel and the dealers show no turret.

- `turrets.gd` has the list `all: Dictionary[int, Turret]`, the own `stock`, the events, the use key and the hands. For the others: `prey(id)` (a zombie attacks the turret `id`), `stocked(kind)`,
  `map_marks()` for the map, `usable(from, to)` for the use key, `take(ev)` for one event, also without a server.
- The server turns the heads and rolls the dice. A page draws. One page is the keeper of a turret (`keeper`): its `turret_eyes.gd` looks for the best zombie that the turret sees, 5 times a second,
  and says `turfire`. The rules are a copy of `turret_choice` of the server with a margin, because a wrong `turfire` counts against the page. `turkeep` tells the server which turrets this page can keep.
- `turret_body.gd` moves the parts. The way of a head without a target comes from `net.server_time()`, so all pages show the same. A head has a limited speed and acceleration. The states are
  `building`, `scan`, `hot`, `empty`, `off` and `wreck`. The lamp tells them apart by its rhythm, not by its colour alone.
- `turret_models.gd` loads `turrets.glb` when the first turret comes. From 25 m a turret is 2 draw calls, near 5: foot, head, cradle, gun and lamp. The loose parts show only while it is built, open or a wreck.
- **Pipelines.** All parts have the shader and the vertex form of the guns: a turret needs no new pipeline. `turret_smoke.gd` draws the smoke of a wreck with `mark.gdshader`, the shader of the bullet
  marks, which each frame draws. That shader has no alpha for one instance, so the 16 tiles of `smoke.webp` (`tools/turret_smoke.py`) are 16 moments of a puff.
- `turret_warn.gd` is for the modes `players` and `both` (#143). `step` looks if a turret sees the own player and sends `turseen`. `warn` takes `turwarn`. `show` makes the tones and the dashes, and fills
  `hud.aims` (`hud/turret_aims.gd`). `peace(at)` gives `home`, `dealer`, `truce` or nothing, and `words(at)` has the text for the menu and the outline.
- On held land (#222) a turret has residents that `idles()` as targets, when `rules.target.calm` is there. `held(at)` says if the land is held or contested. `rules.hole_r` replaces the refusal `held`.
- `_own_blow` shows the blow of a zombie of this page at the contact. The `turhit` of the server for the same blow then does nothing.
- `turret_plan.gd` is the outline with the arc on the ground, and it checks the place. `WorksBuilder` has the key, the wheel and the turn for walls and turrets: `place(plan, kind, of)`.
- `turret_page.gd` is the menu at the turret, `turret_hud.gd` the list of the own turrets beside the map. `turret_fire.gd` makes the flash, the tracer, the cases and the sounds.
- The numbers 59000 to 59255 are turrets where a message has the number of a player. `kill.w` 220 to 222 are their guns.
- `blender/build_turrets.py` of `kalkune-16` makes the models. `tools/turrets.mjs` takes pictures by day, at night, in rain and in fog, and with `--frames` the time of a frame.
  `--brute` films a Brute that breaks a turret. `tools/turrets_play.mjs` plays all of it with real keys on a private server, and with `--strangers` on two pages.

## The field kit

The module `gear` (`game/gear/`) has what a player carries besides his guns: Claymores, fast travel and artillery (README of `kalkune-16-server`, "The field kit"). All numbers come
from `welcome.field`, the counts from `purse.bag` (`weapons.bag`). Without `welcome.field` the module is off.

- `gear.gd` takes the events and has the rules of a journey (`travel_stop(p) -> String`, "" = it can begin) and `travel(to)`. `map_marks()` has the mines and the strikes for the map.
- `claymores.gd`: hold the key `claymore` for the outline, let go to place it. The page measures the free way of 9 rays in the arc and sends it (`mine {p, yaw, f}`), so the server knows
  the walls. The server decides when a mine explodes and whom it hits. `usable(from, to)` takes an own mine back.
- `strikes.gd`: `stop(p) -> String` says why the battery cannot fire there: the range, the pause, and the land. Only sectors that the dead hold or that are contested count, for the middle and for
  each shell. The server has the same rule and the last word. `call_at(p)` finds the roofs or the ground below the 8 shells and sends `strike`. The server gives the times; all pages show the same.
- `shell_sound.gd` (`ShellSound.plan`) picks the sound of a shell in flight by the distance from the ear to the impact: the near one is short and rises, the far one is a long rustle. The end of the sound is the
  moment of the impact plus the way of the sound. It uses only `audio.far` and `audio.blast`. `tools/shell_sounds.py` makes the takes.
- `land.gd` (`GearLand`) knows the ground, the roofs, the waters and the roads also where no tile is loaded. `spot(p)` = the place beside the nearest road where a journey ends, `{}` = none.
- `map_tools.gd` (`MapTools`) is the panel below the world map. The first click shows the place and what is wrong with it, a second one does it.
- `binoculars.gd`: `up`, `busy`, `power`, `raise()`, `lower()`, `target()`, the signal `called(position)` (the artillery takes it). The acts `Glass` and `Unglass` of `Actor` show it to the others.
- The journey itself is in `players`: `travel` and `arrive` use the camera of a death (`_start_flight`), without the body and the words of a death.
- `blender/build_field_kit.py` of `kalkune-16` makes the models of `field_kit.glb`: `claymore`, `claymore_far` (from 8 m) and `binoculars`.

## The life of the map

The module `life` (`game/life/`) shows what moves and lies around the houses. `places.json` has a row for each thing: its number `i`, its kind `k`, its place `p`. `tools/life_places.mjs` finds the places with rays
in the loaded world (`game/tests/life_survey.gd`); after it copy the file to `data/life.json` of the server.

- The server owns crows, cats, dogs, radios, bottles of gas, wells and swings (README of `kalkune-16-server`, "The life of the map"): `welcome.life`, `lset`, `lused`, `luse`. Without `welcome.life` these do not show.
- Each thing is a `LifeThing` in reach of the eye: `make()`, `change(state, from, by)`, `used(by)`, `usable(from, to)`. A new kind is one file and one row of `KINDS` in `life.gd`.
- `life_models.gd` reads `life_props.glb` and `life_animals.glb` (`blender/build_life_props.py`, `build_life_animals.py` of `kalkune-16`) in the turn `life` of `Files.REST`. An animal has no skeleton: each pose
  is a mesh, and `flock.gd` and `runner.gd` show the next one. All have the shader of `Lit`, so they need no new program.
- `laundry.gd`: a net of 4 x 5 points for each cloth; the points are the bones of its mesh.
- `life_screens.gd` lights a television where `Ambience` plays one; `windows.gdshaderinc` does it for the far houses. `Lamps.worn` lets some street lamps drop out, the same ones on each page.
- Notes: `NOTES` of the tool says which text of `menu/lang/life.json` lies where; what a player found is in `Prefs` (`kalkune.notes`).
- `tools/life.mjs --binary <k16-server>` plays all of it in a window and takes pictures.

## The quiet mode

The module `quiet` (`game/quiet/`) is part A of #311: who crouches or lies and is not hunted sees the senses of the dead. The server has the rules (README of `kalkune-16-server`, "The quiet
mode"), and all numbers come from `welcome.quiet`. Without them (an old server) the eye and the heads are there, but no shovel, no bottle and no tag.

- `sight.gd` (`Sight`) has the pure rules: `reach(stance, night, light)` = how far a resident sees, `full_in(d, far)` = s until it is sure, `step(...)` = the sense from 0 to 1, `behind(...)`. `ZombieBrain.watch`
  fills `Zombie.noticed` with them and sends `zwake` at 1. The night is that of the server (`is_dark`, 16:40 to 7:20), not the light of the picture.
- `quiet.gd`, for the others: `on` (the mode), `level` (0..1, how much of it shows), `eye` and `eye_of` (the resident that is nearest to seeing him), `light_at(feet) -> Sight.Light` (`DARK` a hall without a lamp,
  `AS_HOUR`, `LAMP`), `ring(at, radius)` in each frame while a ring shall show, `reveal(zid, seconds)` = the state and the look of one resident, `mark(at)` = the tag of the own player, the signal `hushed(id)`.
- `light_at` reads the rooms of the houses (`Room.lit`, `Room.stair`), the lamps of the site (`lamps.lamp_at`, `Lamp.lit`), the lamps of the roads (`territory.street_lamp_near`) and `jobs.lit_at`. It
  makes no light.
- `heads.gd` shows no head through a wall: 3 rays in a frame, and a clear sight is good for 0.35 s. An ear beside a head = this one hears the sound of the ring (without the houses between, which only the server knows).
- `noise_ring.gd` lies on the ground of the page. It has the paint of `WorksOutline`, so it needs no program of its own.
- `shovel_view.gd` moves the own hands over `ThrowView`, and `weapons.lend` gives them away. `tools/quiet_kit.py` makes `weapons/quiet.json`: `mpl50` and `bottle`, with the texture of the PKP and paints of `GunModels.SKINS`.
- The bottle is `Grenades.BOTTLE` = 5 in the cycle of the grenades. `weapons.bottles` is its number (-1 = the server has none), `weapons.bottle_end()` the place where the one in the hand would break.
- The picture: `environment.set_quiet(k)` takes the colour out of the rim. The sound: `ZombieVoices.calm` makes the breath and the steps of the dead louder and the music lower.
- The icons come from the branch `issue-assets/professions` (`tools/icons.py` takes its directory `icons/` as the second argument).

## The quiet mode

The module `quiet` (`game/quiet/`) is part A of #311: who crouches or lies and is not hunted sees the senses of the dead. The server has the rules (README of `kalkune-16-server`, "The quiet
mode"), and all numbers come from `welcome.quiet`. Without them (an old server) the eye and the heads are there, but no shovel, no bottle and no tag.

- `sight.gd` (`Sight`) has the pure rules: `reach(stance, night, light)` = how far a resident sees, `full_in(d, far)` = s until it is sure, `step(...)` = the sense from 0 to 1, `behind(...)`. `ZombieBrain.watch`
  fills `Zombie.noticed` with them and sends `zwake` at 1. The night is that of the server (`is_dark`, 16:40 to 7:20), not the light of the picture.
- `quiet.gd`, for the others: `on` (the mode), `level` (0..1, how much of it shows), `eye` and `eye_of` (the resident that is nearest to seeing him), `light_at(feet) -> Sight.Light` (`DARK` a hall without a lamp,
  `AS_HOUR`, `LAMP`), `ring(at, radius)` in each frame while a ring shall show, `reveal(zid, seconds)` = the state and the look of one resident, `mark(at)` = the tag of the own player, the signal `hushed(id)`.
- `light_at` reads the rooms of the houses (`Room.lit`, `Room.stair`), the lamps of the site (`lamps.lamp_at`, `Lamp.lit`), the lamps of the roads (`territory.street_lamp_near`) and `jobs.lit_at`. It
  makes no light.
- `heads.gd` shows no head through a wall: 3 rays in a frame, and a clear sight is good for 0.35 s. An ear beside a head = this one hears the sound of the ring (without the houses between, which only the server knows).
- `noise_ring.gd` lies on the ground of the page. It has the paint of `WorksOutline`, so it needs no program of its own.
- `shovel_view.gd` moves the own hands over `ThrowView`, and `weapons.lend` gives them away. `tools/quiet_kit.py` makes `weapons/quiet.json`: `mpl50` and `bottle`, with the texture of the PKP and paints of `GunModels.SKINS`.
- The bottle is `Grenades.BOTTLE` = 5 in the cycle of the grenades. `weapons.bottles` is its number (-1 = the server has none), `weapons.bottle_end()` the place where the one in the hand would break.
- The picture: `environment.set_quiet(k)` takes the colour out of the rim. The sound: `ZombieVoices.calm` makes the breath and the steps of the dead louder and the music lower.
- The icons come from the branch `issue-assets/professions` (`tools/icons.py` takes its directory `icons/` as the second argument).

## The professions

The module `jobs` (`game/jobs/`, #311) shows what the server decides (README of `kalkune-16-server`, "The professions"): `welcome.jobs`, `job`, `duty`, `toolwork`, `jobput` and more. Without `welcome.jobs` it is off.

- `job_book.gd` (`JobBook`) has the rows of `professions.json`, a copy of `data/professions.json` of the server, and the choice of the player on this device (`k16.job`, sent as `join.job`). `job_page.gd` is the
  page `book` of the menu, `start_page.gd` has the line that opens it. The pictures in `art/` are the cards of the branch `issue-assets/professions`.
- `jobs.gd` has the key `tool` (slot `Digit7`): `target()` says what the tool does here, `{k, at, i, on}` or `{no: why}`. The server has the time of the work: the page only sends `tool` and `toolstop`. For the others:
  `is_job(id)`, `has_spec(id)`, `job_of(player)`, `lit_at(p)` (a searchlight shines there), `sight_of(zombie)` (the part of its usual sight).
- `job_things.gd` shows what stands on the map, with the models of `job_kit.glb` (`blender/build_job_kit.py` of `kalkune-16`) in the materials of the guns: no new program. The roots are in its tables `MODELS` and `HELD`.
- `job_hands.gd` moves the own hands over `WorkView`. The others kneel (`RemotePlayer.tooling`, the clip `LiftKneel`).
- `job_hud.gd`: the charges over the grenades, the ring of the work, and pictures in the world: the job over friends within 30 m, the wounds of a squad for a feldsher, the lamps of the nearest panel for an electrician.
- A circuit: `lamps.cut(id, at, radius, on, storey)` and `uncut(id)`. `lamps.cut_at(p)` is −1 in the dark part, 1 in the lit part. `houses.gd` and the road lamps of `territory` ask it too, so `Lamp.lit` and `Room.lit` are true for all
  who look at them. `territory.lamp_post(p, reach)` finds the head of a street lamp.
- `job_outfits.gd` dresses the others: one skinned mesh for each body and profession (`job_outfits.glb`, `blender/build_job_outfits.py`) on the bones of the actor, `Actor.wear`, in the shader of the clothes: no new program.
- What everybody can do, he does in another way (`twist` of `professions.json`): the bottle of a track walker is `job_tin` and rattles again (`rattle`), the torch of an electrician is the light `torch_red`, the ring of the shovel of
  a poacher is 0 m, and the tag of a feldsher on a wounded person is a bandage that all see through the walls (`tag.f`).
- `belief` of the server goes to `sectors` (`Sector.belief`): the map shows over the sign of a sector what a detonator made the commander believe.
- A zombie in a snare has `Zombie.snared` (ms): `zombies.gd` leaves `brain.think` out until then.

## The squads of the strongpoints

The people of a squad are survivors of the module `folk` with a sector (`Survivor.sec`). The server decides where they stand, what they do and whom they hit (README of
`kalkune-16-server`, "The squads"); the page draws them and answers what only a page can know.

- `game/folk/squads.gd` has what belongs to a whole squad: `of(sec) -> Array[Survivor]`, `points[sec]` (the crate, the yaw of the front), `stores`, `rounds`, `orders`, `watch`,
  the lines over the heads, `card(n)` and `rank(battles)`. `strongpoints.json` and `menu/lang/barks.json` are copies: after a change of the server run
  `bun tools/squad_data.mjs ../kalkune-16-server`.
- `lines.gd` (`FolkLines`) does the same for the people without a squad: `fsee` with an empty sector, from the page of the nearest player. `FolkLines.line()` is the only test for a free line of a gun, also for the
  squads. Without a line it looks for a corner; the server sends him there with the poses `CORNER` and `LEANS`, and `Survivor` leans with `Actor.State.peek`, as a player does.
- `watch.gd` answers `fwatch` with `fsee` two times a second. Without this answer a squad does not shoot. Houses, doors and vehicles stop a ray, the wall before a person does not, and a
  player within 0.6 m closes the line. At most 6 rays in a frame.
- `survivor.gd` makes the state of the body from `fpose` (`_act`): `State.cover` (1 = hidden), `mounted` and `sill` (the gun rests on the wall), `task` (a clip for the whole body),
  `low` (a bent run), `calm` (the gun on the back), `wall` (the feet keep this yaw), `face` (the head turns to a place).
- `cover_clips.gd` makes the clips `CoverIdle`, `CoverRise`, `CoverRun`, `SackLift`, `SackCarry`, `SackPut0..2`, `LiftKneel` from the clips of the body, with key poses and inverse
  kinematics, when the first squad comes. A bone of these poses is up to half a turn from its rest: `Actor` goes to them and from them with `_melt`, and not with the mix of the engine.
- `store.gd` draws the cart, the crate and all loose sacks of a strongpoint in 2 draw calls, with the meshes, the materials and the vertex form of the walls.
- `orders.gd`: `look()` = the order for what the player looks at, `press()` sends `forder`. `hud.offer(action, icon, class, text)` shows a key with words for one frame.
- `tools/squads.mjs` takes pictures of all poses, measures the time of a frame, and plays an assault on a private server with real keys.

## Rules of the shaders

- The page compiles a program after its first draw call, and leaves its draw calls out until it is ready (`web/src/shaders.js`).
  A picture that is made only once must wait for `await Shaders.settle(get_tree())` before it counts.
- A module with new materials has `func warm_up() -> void`: it shows a grain of each before the eye and removes it after
  `Shaders.settle`. `Shaders.grains(self, camera, materials, instanced)` does this. A mesh and a MultiMesh are two programs.
- Every call to WebGL that needs an answer waits until the graphics process has done all calls before it, and the end of a program is up to 0.3 s of
  its work. So `shaders.js` ends one heavy program at a time, `glState.js` answers what it knows itself, and nobody may take
  `KHR_parallel_shader_compile` on Linux. A module that reads a picture or a mesh back calls `await Shaders.quiet(get_tree())` first.
- The first draw call of a program costs the driver time again (15 ms with NVIDIA, 0.2 s on a Mac). A frame measures it and leaves the rest for the
  next one: 100 ms while the page loads, 20 ms in the game (`BUDGET` in `shaders.js`). On a Mac the first draw calls come after all programs are made.
- `Shaders.reveal` shows the world of the first picture 2 shaders a frame. `main.gd` reads the scripts of the modules while the site downloads:
  a new module needs nothing for this. A file with large textures calls `await glb.unpack(get_tree())` before its materials.
- A loop with a constant end in a shader stays a loop (`steady` in `passes.js`): the driver of NVIDIA copied its body before. The same function
  called 4 times in a row is 4 copies too: write a loop.
- Each new shader costs about 4 programs at the first visit: use a uniform in place of a new shader when the render modes are the same.
- A loop over a table for each pixel needs a cheap test before it, so most pixels leave it out (`lamp_cell`: a box round all zones, then one round each building).
  The loop over its 30 zones took 23 of 27 ms at the lake road, where no zone is.
- A view has at most 96 render pipelines. A pipeline is one program with one form of the vertices, one blending, one colour mask and one format of the target.
  Chrome on a Mac (ANGLE with Metal) has a list of them for each WebGL context: at 96 it drops all but the 64 that it used last. A frame uses its pipelines in the
  same order as the frame before. So a view with more than 96 finds none of them and makes all of them again in each frame: 10 ms on an M1 Pro.
  A view that draws the world a second time (`Scope`) has the same samples as the main view (`msaa_3d`), else a Mac makes each program again at the first look: 3.4 s in one frame.
  A new shader costs 2 pipelines (depth and colours), and 1 more when it has a shadow. To have few:
  - Use a uniform in place of a `#define` when the render modes are the same. `cull_disabled` alone makes no other program (`join` in `passes.js`).
  - All meshes of a shader have the same vertex data (colour, UV2, CUSTOM), and all its MultiMeshes have the same flags `use_colors` and `use_custom_data`.
  - A shader that does not write VERTEX and has no `discard` and no ALPHA_SCISSOR shares its depth with all others like it (`plainDepth` in `passes.js`).
  - A shader with `unshaded` has no depth of its own: its colours write the depth. So does a shader with `const bool OWN_DEPTH = true` that uses this name (`game/territory/town.gdshaderinc`): for things that hide little behind them.
    Its shadow keeps its holes: a ground without the hole of a crater in its shadow makes the bowl dark.
  - Words over a thing of the world are text of the HUD (`game/folk/squad_tags.gd`), not a `Label3D`.
  - Interiors and outer walls of the tiles are one shader. Its uniform `solid` says which (`SOLID` in `game/territory/materials.gd`). The ground has its own (`GROUND`), and only it reads the crater map there:
    with this read and the uniform in one program, the driver of NVIDIA drew none of the three with OpenGL ES, without an error. Do not put them together again.
  - The dead, the stumps of their limbs and the torn parts are one shader, by `form` (`game/zombies/body.gdshader`). The pieces that a blast throws have the shader of
    the holes of the dead, by `loose` (`game/zombies/burrow.gdshader`). Flames, smoke and sparks are one shader with a premultiplied colour, by `look` (`game/fx/particles.gd`).
    The panes, the far windows and the film of the lake are one, by `pane_kind`. All cut-out things of the site, the willow too, are one with two sides, by `one_side`. A card of the willow has one face and ends where its strand ends (`strands` in `web/src/site.js`).
  - A mesh that is alone in a shader of MultiMeshes is a MultiMesh of one (`FxMarks.single`). A shape of the engine in a material of `Lit` gets colours (`Lit.painted`).
  - Hide what draws nothing: a light that is off, a thing that is all behind the far plane (`_choose` in `game/territory/city.gd`).
  - `tools/pipelines.mjs --profile <directory> --tiles <directory>` counts them at the 6 places with the most things over a turn of 360 degrees, with 8 walls and a squad round the player, with SwiftShader or a
    graphics card, and fails above `LIMIT` (`web/src/pipelines.js`). Run it for each new shader or form of a mesh.
    Its place `assault` is a fight at house 16 with the dead, holes, C4 in the hand, fire of the guns, flares and a blast; for the 5 s after the blast the limit is 94.
  - A change that draws or makes something in a fight also needs `tools/pipelines.mjs --only assault --memory 3`: the player walks among the squad for 3 minutes, the heads at
    0.3 to 1 m, with blasts and torn parts. The memory must stay flat after the first minute. Both runs end red at a SCRIPT ERROR; only a build of
    `tools/build.sh --debug` tells all of them, a release build is silent about most. Never make a resource (a font size, a mesh, a shader) for a distance or another
    value that changes in each frame: a name in the HUD with a new size of the font for each distance filled 1 GB in a minute, and the page died. `?pipelines` in the address has the same counter.
- **The pictures of the effects are files of `game/fx/`**: `tools/flames.py` makes the flipbooks (`flames.webp`, and `blasts.webp` with `--set blast`), `tools/marks.py` the atlas of the holes and stains
  (`marks.webp`, `marks_n.webp`) and that of the particles (`particles.webp`). A new effect is a recipe with these tiles and no new shader. A particle can be born later (`later` in `FxParticles.add`),
  so a blast makes all of its stages in one frame, also the tails of its flying pieces. Smoke that fire lights from inside gets its colour from `_lit`.
- `game/tests/fx_look.gd` makes pictures of the effects and of the weather in the game without a page, always from the same places with the same random numbers. Use it for before and after.
- **The age of the houses** is a function of the place (`game/territory/age.gdshaderinc`): damp, dirt, streaks under the eaves, fallen plaster, peeled paint, moss, rust. `AGES` in `materials.gd` says which
  material has which kind. The shader needs the ground and the eaves of the house: the worker packs them into the number of the material of each outside vertex (`web/src/territory/age.js`, the same format of
  the mesh). The streaks under the windows are faces in the layer `decal` with a `uv` from 10 on: only the worker knows where a window is, and a hole in the wall takes them away.
- Give each sampler a texture, also a 1 x 1 one. The engine has one white texture for all samplers without one. The filter belongs to the texture, so two
  samplers with different hints change it at each draw call, and each change costs a Mac time: 3 to 4 ms in a frame.
- `web/src/passes.js` makes one program of the variants that the engine has for each light pass, for the shadow and for a MultiMesh.
  It edits the text of the shader of Godot 4.7; when a place in the text is missing (another engine version) the variant stays alone.
- **The page keeps its files by their content** (`web/src/kept.js`). GitHub Pages gives each file a new ETag at each release, so a visit after a release loaded all files again. `files.json` of the build
  (`tools/hashes.mjs`, the last step of `tools/build.sh`) has the hash of each file, and the page takes a file with a known hash from the Cache API. It keeps a file only when the hash of the bytes is right,
  and 20 s after the first picture it takes out what the list does not have. A file of the build that changes after `files.json` is loaded again at each visit. A worker that reads files gives `kept` to `createGet`.
- **The line `load` of the event log** tells where the time of a visit goes. `game/net/report.gd` (`load_of`) has the seconds after Play, one after the other: `file` (waits for the site), `site` (builds it), `modules` with the
  three longest, `shaders` (programs and first draw calls), `calm`, `click` (the world is ready, the page waits for the click that takes the mouse), `join`. `web/src/stages.js` has the page: `engine` (runs after), `net` (MB that the page asked for, with the tiles of the town and what the cache of the browser gave, and seconds), `kept` (MB of an earlier visit), `unpack` (the site),
  `programs` (number and the seconds of the page between which the driver made them) and `hidden` (nobody saw the tab, so the loading stood). Both parts are 300 letters at most.
- `programs.bin` in the web build has the texts of the programs that the first picture needs. The driver makes them while the world is
  built. It is a head start and no more: a program that is not in it, or has another text, compiles as before, and nothing waits for
  a text that no draw call uses. `tools/programs.mjs` makes it (it opens the build with `?collect`, SwiftShader is enough), and
  `tools/build.sh` calls it on GitHub from the same build, or stops. The tool opens the page a second time with the limits of a Mac (`tools/card.mjs`) and
  fails when that first picture asks for a program that is not in the file. A `#define` that the engine writes by a limit of the card goes into `fit` (`shaderStore.js`). On a computer of a developer: `tools/build.sh --programs <profile>`.
  The tool also shows the first hit on the player, the start of a siege, the map and the settings, because their small programs have no warm-up, and the far town by day and by night, which comes some seconds after the start.
- **What a program costs at a first visit.** NVIDIA needs 0.03 to 1 s for each, and most of it in the one thread of the graphics process that also takes the meshes and the pictures: 163 programs were 14 of 15 s there.
  The length of the text costs little, the code that `main` reaches costs all. So a table or a list of boxes that many materials read is data in a texture (the zones of the lamps: column 10 of `lamp_data`), and a
  small difference between two materials is a value and no second shader (`leaf` in `town.gdshaderinc`). The queue in `shaders.js` gives the graphics process as much work as the page itself was away (`STEP`).
- **Rare programs.** The warm-ups show each material in each pass, so they ask for some 60 programs that no scene draws: 0.2 s for each at the first visit on a Mac.
  `data/rare.json` has their names (the values of the material and the switches of the engine). `tools/programs.mjs` marks them in `programs.bin`, and the loading does
  not wait for them (`rare` in `web/src/shaders.js`). The game makes such a program when a draw call needs it, with one long frame. A new shader is not in the list, so the loading waits for it.
  `tools/rare.mjs` makes the list: it draws the strongpoints with all that can stand and burn there, the guns, the vehicles, the weathers, a walk and a drive through new streets by day and by night. A program with colours is never in the list.
  Run it after new scenes or materials: `--part 0` makes a new list, `--part 1` to `3` take programs out of it.
  With `?debug` the log has a line `programs:`: how many are in the file, how many of them no draw call used, how many it does not have.
- A copy of a mesh for `warm_up` takes `material_override` and the material of each surface (`get_surface_override_material`). Without them the engine draws
  its grey material, makes programs that nobody needs, and does not prepare the right one.
- A frame can have the depth of a thing whose colours are not ready: a black shape, or a black world after a change of the light. `shaders.js` does not show such a frame:
  the last picture stays, and the next 6 frames draw no depth first. A new pass that draws to the screen needs nothing for this.
- `game/environment/picture_size.gd` sets the size of the 3D picture, 60 to 100 %. The free time of a frame belongs to the picture: the aim is 14.5 ms, so 60 frames in a second with
  some time left. All numbers are the mean of the frames of 3 s after the last change. Long frames do not count if they are at most 6 % (a tile, the memory); more of them do.
  OpenGL and Direct3D in Chrome tell the time of the card (`web/src/cardTime.js`): then the card decides, at once. With Metal this time is wrong (90 ms at 60 frames in a second), and Firefox
  tells none. There the work of the page has its waits for the card in it, so a trial finds the cause. When the mean is over 18 ms for 6 s, the picture is 30 % smaller for 4 s.
  It stays smaller if the frames got shorter by a third of what the pixels can give, and the two sizes tell the one between them. Else the old size comes back,
  and the next trial waits 1, 2, then 4 minutes. A larger size that does not hold waits 20, 40, then 80 s. No trial begins in the first 20 s of play or while a tile or a program loads.
  The tests play it with simulated players (`_player` in `test_picture.gd`).
- Without a page the driver makes the programs of a shader in the frame that draws it first. So `Shaders.waiting()` is there the number of shaders that `reveal` did
  not show yet, the picture rests until `reveal` (`Shaders.holds()`), and `reveal` shows one shader in a frame. The engine keeps the programs in `user://shader_cache`.
- A lamp that keeps its shadow is in the group `Shaders.SHADOWS`: `Shaders.renew_shadows()` draws the shadows again.
- **A worker makes the pictures of the models ready** (`web/src/basis.js`): KTX2 becomes the format that the graphics card reads, so the game only gives the bytes to the card. The engine needs 100 ms for a picture of 2048 px, in one
  frame. A pack then has `raw` beside `run`, and `Pack.image` and `Glb.texture` take both forms. `Pack.formats` has the choice of the format, the same as in the engine. The bodies of the players and all runs without a page still use the engine.
- **The files after the first picture stand in one line** (`turn`, `over` and `pass_on` of `game/core/files.gd`). `EARLY` has only what the first picture shows. All else has a name in `JOIN`, `HORDE` or `REST`, and
  comes in that order from the moment when all modules are there: the driver then makes programs for some seconds, and the line is free. The page joins the server only when all of `JOIN` is over
  (`Files.is_whole`), so nobody is invisible and no gun is missing. `REST` comes while he plays, never in a fight, and not more than one picture or mesh in a frame. A new file that can wait: `await Files.turn(&"name")`,
  read and build it, then `Files.over(&"name")`, also after a fault: without it the page never joins. Without a page `turn` does not wait.
- A file of the start belongs into `EARLY` (`game/main.gd`), in the order in which the modules take it: it comes beside the building of the site. In a worker
  use `createGet` (`web/src/again.js`) and not `fetch`: it asks again after a fault of the host. A new sound needs no work: `tools/build.sh` puts it into a pack.
- The web build and `tools/models.mjs native` pack the vertices of all models anew (`tools/geometry.mjs`): positions to 0.12 mm in the yard and 0.008 mm in a small model,
  normals to 0.02 degrees, texture coordinates to 1/32 texel. The reader still gets 32-bit floats. Two faces that must not flicker need more than 0.25 mm between them.
- The web build and `tools/models.mjs native` use the small textures of `tools/textures.mjs` (table `CAPS`); `models/` keeps the full ones. A shader for a model of that table
  reads its textures with `NEAR_TEXELS(map, UV)` (`world/texels.gdshaderinc`): the texels show near the eye (requirement 80).
- A long loop of the loading calls `await Pace.rest(get_tree())` (`game/core/pace.gd`) after each thing that it made: the page gets a frame each 0.12 s. Never inside the `setup` of a module: `_process`, `_draw` and signals would find it half made.
- A work that comes again and again (a look each 0.1 to 1 s) asks `Pace.turn()` first. Only one of all of them runs in a frame. When the answer is false, it asks again in the next frame.
- **A run without a page** (the app, the editor, the tests) gets from `game/core/` what the page gives a browser:
  - The loading bar: `main.gd` tells `menu.progress` the steps of the start (`APP_FILES`, `APP_SITE`, the parts of `Site.STAGES`), because nothing is downloaded. `menu.progressed` has each value.
  - `Files.stop(file)` shows the text `load.failed` and a button that ends the app (`core/app_sign.gd`). A page says `load.failedReload`: do not use that key without a page.
  - `Helper` (`core/helper.gd`) runs a worker as a process of Bun. A process that ends is started again once. A process that keeps nothing (`plain`: the tiles) gets the questions that waited. Another one
    gets empty answers for them, and its owner hears `again` and tells it all once more (`WayFinder._tell_again`, `Destruction._tell_again`). After the second end each answer is empty and the player reads `app.lost.<title>` (`Files.warn`).
  - The list of the first page and of the pause has the line `menu.quit` (`StartPage.new(page)`).
- `?plainshaders` in the address = the page without `shaders.js` and `glState.js`, to look for the cause of a fault in a browser.
- What walls hide is not drawn: `game/core/occlusion.gd` gives the page a box for each house, section, tile, person and vehicle, and
  `web/src/occlusion.js` asks the graphics card between the depth and the colours of a frame. When the answers take more than 3 ms in 60 frames (Firefox: each waits for its
  graphics process), `counts.dear` is true: a fence, one call for each answer, half the questions, and larger boxes for a camera that moves. A hidden thing has only the visual layer
  `Occlusion.HIDDEN`: no camera sees it, and its shadow stays. A box is larger than its things by 0.4 % of its distance when the camera stands, and by up to 2 % when it moves (who runs past a corner must not
  see a far house come late). So `node.layers` of such a thing is not always its own: a copy asks `Occlusion.layers_of(node)`.
  A sight with a black ring (the BTR, the binoculars) tells its round fields (`hud.sight_field()`, `binoculars.open_fields()`). The page puts the nearest depth on the rest after the questions and
  before the colours (`mask`), so nothing is made there. A new sight that is fully black outside of a circle belongs into `_fields` of `occlusion.gd`.
  A new way to look through a wall at once (a door, a hole) must hold it: `_opens` and `_hold`. `Occlusion.enabled = false` draws all.
- Without a page the engine does this itself (`game/core/occluders.gd`, occlusion culling; a web build does not have it). The occluders are the bodies of the
  collision of the houses that `web/src/site.js` marks with `hides`: drawn and opaque. One occluder for each house (never more than 120: with more, the
  engine of 4.7.2 can wait for ever). `destruction` tells each body that it cut (`solid_cut`) and the time in which a hole shows before its bodies are there
  (`cutting`): then, and 0.3 s after a change, all is drawn. A door, a pane and a curtain are no occluders. The ground and the yard are none: a crater opens them
  and their bodies do not follow. `Occluders.enabled = false` draws all. A window is needed to see it: `game/tests/app_walls.gd`.
- Visual layer 1 << 16 (`Site.SEEN_OUTSIDE`): lamps with a shadow leave it out; such a shader has `#define NO_REAL_LAMPS`.
- `tools/app_speed.mjs` measures the same places in the game without a page (the editor of Godot runs the checkout in a window; `game/tests/app_speed.gd`):
  the first start without shader caches (`--fresh`), the long frames of a walk (`--walk`), one part switched off in turn (`--compare`), another renderer (`--method`).
- `game/tests/texture_units.gd` counts the textures of each material that is drawn after the opaque things and fails above 9. A Mac gives a program 16 units, and
  the depth has unit 9 there. The page hides this fault of the engine (`web/src/glState.js`), a run without a page cannot.
- `tools/speed.mjs` measures the frame time in the same places here and in the old game, `tools/visits.mjs` the first and the return
  visit (`--calls` names the WebGL call that waited in each frame over 0.5 s). Both give no number and fail when the world is not in the picture (`tools/picture.mjs`: refused draw calls, draw calls and
  triangles, the stored pictures of `tools/pictures.json`).

- Leaves near the eye fade by a dither, and the crowns before the vehicle that the camera looks at from outside open:
  `plants/veil.gdshaderinc`. A new shader of leaves calls `veil(place in the view)` in the pictures and never in a shadow map.
- A near tree and its picture change places by one rule, `tree_far` in `plants/leaf.gdshaderinc`, also down a magnifying sight.
  `_place` of `plants/trees.gd` has the same rule with a margin: a tree that the shader draws near must be in the near list.
- **Kinds of vehicles.** A kind is a row: `VehicleKind.ROWS` (what differs from the Moskvich: mass, wheels with `radii`, `drives`, `engine`, `grip`, seats, doors, sounds, `trees`), its file in `CarModel.FILES`, and the
  row with the same number in `KINDS` of cars.rs of the server. No other code compares kinds: `armour`, `crushes`, `smoky` and `clips` say what is special. `clips` = whose clips of the dead fit it (0 Moskvich, 1 BTR, −1 none:
  the dead stand round it and do not climb on it, no Brute lifts it, nobody is pulled out). `CarModel` reads doors, panes, seats (`seat_N`, `eye_N`, `lean_N`, `exit_N`) and needles by the names of the nodes of car.glb: what a kind
  does not have is not in its file. The file comes with the first vehicle of the kind; what the server says of the vehicle until then waits in `_late`. Without the file the Moskvich stands for it.
- **Parked vehicles.** The server makes a tractor of a field or an old car of a yard a vehicle when a player comes near (`cpark`, `cparkoff`, `cplace`, `welcome.parked`, `welcome.places`). `TownThings.hide_at(place, hidden)` finds
  the thing of the tile at this place, so a tile knows nothing of vehicles. The machines of Selhoztekhnika are faces of kvartal.glb: `web/src/parkedCars.js` takes them out of the site. `tools/fleet_views.mjs` plays two players at them.
- The camera behind a vehicle goes along `CameraBoom` (`game/vehicles/boom.gd`): walls, doors, panes, the ground and vehicles stop it;
  posts, wires, rails, trunks and the things of the streets do not.

## Rules of the light

- Compatibility adds a light with a shadow after the conversion to sRGB. `world/light.gdshaderinc` corrects this, but the shader
  cannot see which light it has. So `light_specular` is 1 for a light with a shadow and 0.5 for a light without one.
- The ground of the tiles has two looks of its own (`world/paving.gdshaderinc`): old asphalt and loose stones, the last two numbers of a row in `weather_table.gd`.
  In `k16_dt_rd_tar` the blue of the vertex colour is no colour: how far it is below red is the wear of the asphalt.
- Models of other modules get their materials from `Lit.from(material)`: the lamps of the rooms, the fog and the sky of the game.
- A shader of a module ends with `ENV_OUTPUT(at, color, rough, metal, sky, lamp)`; its colours are linear.

## The siege and the people

- **`zombies`**, for the weapons: `hit(from, to) -> {id, part, position, dist}`, `shot(target, way, gun) -> [id, part]` (the wound at once; the answer
  is `land.z` for the server), `blast(at, radius, own)` (throws the bodies of those who die of it). For the vehicles: `car_bodies() -> [{id, feet, velocity,
  crouched}]`; a car that hits one sends `zrun`. For the HUD: `state` (the great siege or a horde), `assaults` (the live assaults by their
  sector), `fight()` (that of them in which this player is), `bosses(fight) -> [{id, name, hp, max, shut}]` (`shut`: nothing hurts it yet), `kills`, `heads`,
  signal `siege_changed(state)`; the module calls `hud.siege.show_state`, `show_bosses`, `show_raid`, `hud.title`, `hud.hit`. For the menu: `siege_can()
  -> "start" | "stop" | ""`, `siege(on)`. `set_shadows(on)`, `stats()`. `ZombieKinds.killer(w)` = the text key of
  what killed a player.
- **Bodies** (`horde.gd`): all bodies of one look at one level are one MultiMesh. A body is a row of the texture `state`
  (`skin.gdshaderinc`): the frames of two clips, the swing after a hit, the lost parts, the wounds, the moves of a dead body.
  The clips are a texture of bone matrices (`web/src/zombieRig.js`, `Files.RIG`). There are no skeletons and no animation nodes.
- **Cuts** (`slice.gd`): `horde.slice(body, plane, at, way) -> pieces` divides a dead body by a plane of the world. A piece is a body of the same mesh
  with up to 4 planes (`Slice.PLANES`), in one of the 16 rows for cuts of `state`. `body.gdshader` drops what is behind a plane and draws the wet face. `[]` = the
  plane does not go through it. Any tool with an edge can use it: `Zombies.blade` for a body that lives, `b` in `zhurt` and `zdie` for what the server says.
- **The guns 17 to 24** (`arsenal.json`): a gun with `as` takes the poses and clips of that gun, and its model too until its own file is there. The clips of `weapon_anims.json` move each node
  with a `role` that they have a track for, and `show: {role: [from, to]}` shows a `clip` or a `round` in the hand; both are hidden at all other times. A gun with `bolt` has its work in the clip `fire`, and a reload
  waits for it. A gun with `first` and `each` takes its rounds one by one (`Arsenal.Load`): the clip plays up to the last missing round and jumps to its end, and the trigger ends it early.
  A shot of a gun with `pellets` is one `Shots.Volley` and one message `pelt`. Its pattern comes from the number of the shot (`Ballistics.pellet_way`, `Fan` on the server: twins). A gun with `lob`
  throws grenades of the kind `Grenades.LOB`. `Arsenal.known` = how many guns the server knows: the dealer and the inventory show no others.
- **The chainsaw** (`weapons/chainsaw.gd`): `look()` says what the bar is in: a body, a player, a door, a fence, a tree (also one that lies), metal, a wall. It goes
  to the server ten times a second (`saw`), and `sawst` brings the engine back. `Zombies.saw` shows one tenth of a second in a body, `zdie` with `b` divides it.
  `tree_fall.gd`: `notch`, `crack`, `lying`, `saw_part`. `Trees.bark_at` = where the crooked trunk really is. `Trees.saw_cuts` tells `bark.gdshader` what to leave out (4 trees),
  `Trees.ring_at` gives the mesh of a kind a ring at the cut. `tools/chainsaw.py` makes the model,
  `tools/chainsaw_sounds.py` the sounds in `data/sfx/`: sounds of our own that `build.sh` puts beside those of the model archive.
- **The trunks that lie** (`plants/logs.gd`): the page measures a trunk for the server (`logs`) and gives it bodies: a round one in `LAYER_WORLD` for people, the
  dead, their ways and bullets, and an upright side in `LAYER_STOPS` for vehicles. `parts()` says what the cuts leave; the server has the same rule.
  A part draws with the bark of its tree (`Trees.bark_parts`), so it needs no pipeline of its own.
- **Holes** (`burrows.gd`): `welcome.burrows`, `welcome.scars` and `burrow` give the holes of an assault and of a held sector. The page puts them on its
  own ground. For a `sign` the page of the nearest player looks with one ray if somebody can climb out there; else it says `bblock`. One material
  (`burrow.gdshader`) draws the cracks, the mound, the plates, the soil and the crows of the signs, near the eye with a fine mesh, else with a coarse one. The hole in the ground is a matter
  of `destruction` (`prepare_burrow`). `tools/burrows.mjs` opens all spots of `data/sectors.json` once in the web build.
- **The climb** (`climb.gd`, `climb.json`): a chain of short clips that meet in the same poses. `ZombieClimb.new(kind, id, v, start).at(s)` gives the clip, its
  second, the phase and how far the root is from the hole, `s` seconds after `up` by `net.server_time()`: all pages and the server count the same.
  **The rim** is a circle of 0.55 m (boss 1.10 m) round the middle of the hole at the height of the ground: the palms lie on it, and the soil has its edge
  there. `climb.json` comes from `blender/build_climb.py make` of `kalkune-16` and the clips from `blender/build_clips.py`:
  change them together. `clips_<rig>.bin` holds all clips that came after `zombies_<rig>.glb`: a new group is one module of `build_clips.py`, not a new
  file. A rig has 3072 rows in its texture; the script counts them.
- **Blasts in a hole** (`zombies/burrows.gd`): `mouth(at)` = the open hole that a thing over `at` falls into, `aimed(from, way)` = the hole that a charge can
  fly into, `cave_in(id)` = C4 closed it. `burrow.d` = the grenades that hit it, `burrow.x` = a blast closed it and its earth stays until `healed`.
  `fx.column` has the earth that shoots up, `destruction.debris.fountain` the stones, `audio.deep_blast` the sound.
- **The signs** (`assault/signs.gd`): all of them come from the time of the first hand and the breach place. `assault/voices.gd`: which climbs sound.
  `tools/climbs.mjs` shows climbs in the web build without a server, and measures a frame.
- **Ways** (`way_finder.gd`): the worker `waysWorker.js` searches. It gets each `CollisionShape3D` of layer 1 round the player by itself,
  also those that come later; a new shape on the same node or a new layer counts as a change, so no module must tell of a hole or a tile. A
  door leaf is a body with the meta `door` or `town_door`. Headless Godot starts the same code with Bun.
- **The dead at walls** (`zombies/at_walls.gd`, `wall_clips.json`): `brain.walls` decides who climbs, leaps or tears, and moves the root along the clip. `way_finder.gd` sends the walls as
  lines `[id, m that it is worth, y, top, ends …]` and not as triangles, and a point of a way has −2 − id where it goes over one. `wall_clips.json` comes from `blender/build_walls.py` of `kalkune-16`.
- **The dead on vehicles** (`zombies/on_cars.gd`, `car_clips.json`): the server decides who is on which place (event `mount`), and `riders.pose(z)` gives the place, the clip and its second in
  this frame from the clock of the server and the drawn vehicle. `car_ring.gd` says who asks for a place. The clips, the places, the ways of the root and the seconds of the blows come from
  `blender/build_cars.py make` of `kalkune-16`, and `tools/mounts.py` of the server reads the same file: change all three together. `tools/riders.mjs` takes pictures of each climb, blow and fall without a server.
- **The Brute at vehicles** (`zombies/heaves.gd`, `brute_clips.json`): the event `heave` starts a scene on the clock of the server. `heaves.pose(z)` = the place and the clip of the Brute, `heaves.roll_of(c)` = the
  pose of the vehicle in his hands, or null; `Vehicle._in_hands` draws it and gives the physics its turn at the end. The hands stay on the sill because the clip and the vehicle use the same `roll`: both come from
  `blender/build_heave.py make` of `kalkune-16`, and the server has its table from the same file. `Vehicle._bend_guns` bends the barrels from `gun_broken` and `turret_yaw`. `tools/heaves.mjs` takes pictures of each scene without a server.
- **The Brute at vehicles** (`zombies/heaves.gd`, `brute_clips.json`): the server decides on the blow (event `heave`). `brain._heave` brings him to `BruteHeaves.start_of`, `heaves.pose(z)` gives his place and clip, and
  `heaves.roll_of(c)` the pose of the vehicle in his hands on all pages. After that the physics of the page with the authority goes on (`Vehicle.shoved`, `_in_hands`). `tools/heaves.py` of the server reads the same json.
  `vehicles/work.gd` is the held use key: back on its wheels, the gun, the engine. The clock of the work is that of the server.
- **What a free sector gives (#112)**: `sectors.gifts` = the server has it (`welcome.dealers`). `people.shops` has the dealers of the sectors after those of the yard (`Shop.sec`, `open`), `people.supplies`
  (`sectors/supplies.gd`) the crates of the strongpoints; `people.shop_places()` = the dealers for the map. `players.back` (`ComeBack`) = the choice of the place after a death, `hud.back` its cards.
- **`people`**: `usable(from, to)` gives the use key for a mission, a crate, a survivor or a dealer before the doors. The server says who takes part in
  a mission (`mine`): who is within 60 m of its goal. `Quests.shown(feet)` = the order of the missions on the screen: the nearest own one, the nearest
  other one, the rest by distance. The first 2 have a card. The view has at most 3 marks, those of wounded survivors first. A step that the page does
  not know has its text and its mark, but no use key. The page ignores `npcs`, `talk` and `reveal` of a server that still has people of the yard;
  who stands in the yard is a survivor of `folk`. `map_marks()`, `shop_open()`, `shop_places()` for the map, `purse` = the last one of the server,
  `stats()`. `QuestPage.show_report(title, items)` = the war report of the event `news`: 12 s of the screen, not of a hidden tab, a menu or the map. The event `report` comes after it: `Away.lines(ev, sectors)` gives its lines about a long absence, sectors without a road and the weak neighbour.
  The rules of the shop are static functions of `Shops`. It uses `players.folk_body(look)`, `weapons.fitted`, `set_kit`, `flush_kit`, `select`, `kit`, `armor`, `lamps.flash(at, "shoplamp")`, `menu.take_mouse`
  and `give_back`.
- **The first steps** (`game/people/first_steps.gd`): the only place that decides what teaches the player, one thing at a time: the first evening, then
  three lines in a fight and the cards of the guide. The browser keeps in `k16.hints` what the player saw or did himself, and that never comes again
  (`seen` = how often a card came, at most 2 times). The server tells who is new (`welcome.beginner`). With a server that does not say it, 5 kills in the
  profile or a used purse mean "not new". Who is not new sees only cards without `basic`. The rules look 4 times in a second.
  `Quests.first` = his first call for help: it always has a card, and its mark comes before those of the other missions. The option `hints`
  (page Screen, page Guide, the key `hints_off` while a card shows) switches all of it off.
- **The first evening** (`game/guide/evening.gd`, #262): eight steps in the real yard for who never played. `look` says which step shows. A step ends only by the
  deed (`_try`, `take`). `k16.hints` has a record for each name under `evening`: `{step: s of play}`, `over` = `done` or `skip`, `assist` = a friend ended the
  kill, `no_fight` = nobody came. While it runs, only the cards that save the life come between. A zombie within 40 m brings the step of the fight, and the
  progress stays. The words are `evening.<step>`, at most 8 in each language. The pictures are `data/ui/evening.webp`, 4 x 2 in the order of `Guide.STEPS`.
  On the world map the same card lies in `map.guide_layer()`, and `WorldMap.show_goal` draws the ring and brings the goal into the view.
- **The guide** (`game/guide/`, #225): `Guide.CARDS` is the table of the cards. A new card needs a row there, its place in `ORDER`, the texts `guide.<id>` and
  `guide.<id>.text` in `menu/lang/guide.json` (`{use}` = the key of the action `use`), a condition in `GuideWatch.wants`, a proof that he did it in `done`,
  `of_key` or `of_event`, and a picture. A card that only tells a rule (`told`, the card `leave`: who leaves the game stays on the map for 10 s) has no such proof:
  `FirstSteps` stores it when it showed for its full 9 s. A String in `keys` is a key that nobody can change (`Binds.FIXED`, the cap "Esc") or a pictogram.
  Do not show another text that teaches beside it. `hud.guide(id)` shows a card: `GuideCard.place` looks for a free place at the right or left, never in the
  middle, and gives false when there is none. The pictures are `data/ui/guide.webp`: 5 x 4 of 120 x 68 real pixels in one palette of at most 64 colours; all 20 cells are used. `tools/build.sh`
  copies the file, and the page loads it when the player is in the game. `tools/guide_play.mjs` plays it with real keys.
- `kalkune.debug({"call": [module, function, arguments]})` calls a function of a module, only with a server on this computer.

- **The siege is anywhere**: `zombies.here()` = the horde is within `r` of `at` round the eye. The HUD, the titles and the death screen
  ask it. `light_lamp()`, `daze(k)` and `lured()` (the woman in the fog still weeps) are for `ambush`.
- **Doors** (`zombies/doors.gd`, `door_view.gd`): `zombies.doors.all` = the damaged doors by the news `breach` of the server; the key is the
  number of a door of the site, or −1 − key of one of the territory. The brain brings a zombie to its place at the leaf, the server
  decides the blows (`at`). `lets_through(body, from, to)`: a hole or a fallen leaf lets a shot out. `web/src/destruction/leaf.js` cuts a leaf.
- **Victims**: a zombie with `target` hunts a survivor (`tgt`, `ztgt` of the server): `folk.prey(id)` gives him as a `ZombieBrain.Prey`, and it goes
  straight on. A zombie with `deep` wakes only by the server; `How.STAND` = it stands in the fog.
- **The dead of held land**: a zombie with `act` >= 0 is a resident (`Act` in `zombies.gd`, the numbers of the server). With a `stroll` no page moves it: `ZombieStroll.at(time)`
  gives its place from the server time, with the same result as `Walk::at` of the server (`game/tests/data/walk.json` checks both). `zactivity` changes what it does, `zlost` tells the server
  that this page lost the player, `torch` tells it that the lamp is on. `tools/horde_ways.py` makes the ways from the map for `data/horde.json` of the server.
- **Heights**: away from its ground grid the server knows only the height of a player. Zombies, survivors, things and a spawn look for
  the ground of this page (rays from 1, 5 and 14 m over the place), also later when it was not loaded yet.

## Ambushes and survivors

- **`ambush`** (`ambush.js`): the bank of fog, its sounds, the figures. `chokes` = the engine of the own car misses now: the module `vehicles`
  gives no throttle in these frames. `inside` 0..1, `map_marks()`.
- **The bank** is in `env_fog_at` (`world/bank.gdshaderinc`, `environment.set_bank(at, radius, color, density)`), so each surface with
  `ENV_OUTPUT` has it, and the sky, the city and the particles too. A shader with its own fog code needs `env_bank_at(at, eye)`.
- **`folk`** (`folk.js`): `all: Dictionary[int, Survivor]`, `prey(id)`, `name_of(id)`, `use_at(feet)` (for `people`), `wounded() -> Array[Survivor]`, `left()` of each one = the s to his death. A survivor has the body of
  `players.folk_body(look)`: the number of the server gets a look of its own (`folk` of `chars_meta.json`), so nobody of them has the face of a player. Numbers from 60000 are survivors, also in the seats of cars. `people.quests.leads(id)` and `needs_bag(id)` tell it what
  the use key does.

## The menu, the HUD and the sounds for the other modules

- **Texts**: `I18n.text(key, params)`, `I18n.plural(key, n)`, `I18n.named(russian)` (static, the same functions are in `menu`).
  All texts are in `game/menu/lang/`, the same keys for each language. `menu.language_changed` tells of a new language.
- **Keys**: a module reads the actions of the InputMap, never a key. `Binds` puts the keys of the player into the InputMap.
  `menu.key_label(action)` is the text for the screen.
- **Options**: `Options.opts` (volume, sensitivity, HUD) with `menu.options_changed`, `Options.gfx` (graphics) with
  `menu.graphics_changed`.
- **Small windows**: the canvas has 1080 px in the height of each window. A page over the whole window calls `Stage.fit_page(page, least)`:
  its px are those of the page of the browser. A part of the HUD has the scale `menu.hud_scale`. `Stage.sharpen(node, k)` makes the letters
  for the page that shows; the menu does it for its pages and for the HUD.
- **The mouse**: a page of a module calls `menu.take_mouse(self)` and later `menu.give_back(self)`; the menu then keeps the
  player still, wakes him and catches the mouse again. If the browser refuses it, the menu asks again for 2 s, then at each key and
  click. `tools/mouse.mjs` tests each such page in the web build.
- **Parts** of a line of the HUD (`note`, `tip`, `feed`, `hint`): a String is a text, a StringName is a pictogram, `{icon, cls}`,
  `{gun, cls}`, `{key: action}`, `{text, cls}` or a Control. `cls` has the words `ban`, `bad`, `dim`, `off`.
- **Icons** (`hud/art/`, made by `tools/icons.py`): `Glyphs.icon(name, side, cls)` is a Control that moves by itself, `Glyphs.stamp` draws a still one, `Glyphs.mask` is its white
  outline. An icon has its own colours: a tint changes only its alpha, and `bad` gives a red edge. For less than 26 px on a coloured plate take `ink.<name>`, 24 px in white. A new icon needs a
  sheet on the branch `issue-assets/icon-art`, a row in `tools/icons.py` and a run of it. All icons share 48 colours (`palette.json`).
  The guns are the models of the game in these pixels: `GunIcons.of(w, mods)` draws one with its modules and its finish, `tools/guns.mjs` takes the plain ones for the atlas (`gun.<w>`). Run it after a change of a gun.
- **HUD states**: `body`, `gun`, `nades`, `slots`, `purse`, `acts`, `car`, `crew`, `sight`, `breath`, `air`, `dead`, `title`,
  `tip` (one line of advice until the next call), `siege.show_state`, `siege.show_bosses`, `siege.show_raid`. The comment above each function in `game/hud/hud.gd` gives
  its fields. The HUD draws only when a value changes, so a module may call it each frame.
- **Marks**: only `aim_marks` in `game/hud/hud.gd` decides if the dot, the ring of the BTR and the X of a hit show. `seats.aim_state()` gives it the seat.
- **Sounds**: `audio.gd` has a function for each kind of event: `shot`, `foley`, `impact`, `ricochet`, `flyby`, `blast`,
  `deafen`, `submerge`, `loop` (a sound that moves: `move`, `rate`, `gain`, `stop`), `voice` (a sound of the place), `walker(own)` (the steps of
  one body). `audio.play` takes a name of `game/audio/mix.json`. `ambience.hush(s)`: the place falls silent. `load_siege()` loads the sounds of the zombies.
  A shot of a near gun is up to five layers: `near` (the blow), `mech` (the own bolt), `tail_room`, `tail_yard` or `tail_field` (`answer_of`: what stands round the ears), `clank`, and the
  `case` on the floor; farther away `mid` and `far`. A blast adds what falls down again, by the ground below it (`dirt_rain`, `rubble_rain`, `metal_rain`).
- **New sounds** come from `tools/world_sounds.py` (recipes in `tools/world_sounds/`, files in `data/sfx`, licences in `data/sfx/LICENSE_world.txt`). A file there takes the place of the file with
  the same name in the model archive. Give a title its loudness in the recipe (`Sound(loud, takes)`), so all its takes are equally loud, and its volume in `mix.json`: LUFS + 20 log10(volume) is what the
  player hears. Guide: a pistol -18, a rifle -14 to -16, a heavy gun -12, a blast -11, the hands at a gun -26, a step -32, the tone of a room -38.
- **Memory**: the page keeps the files as they are (Vorbis) and decodes a take when it plays (`web/src/takes.js`), at most 64 MB (`BUDGET` in `web/src/audio.js`); over that the takes that
  were not heard for the longest time go. So a new title costs only its file. A take that is not ready begins some ms late, one that is more than 0.6 s late does not come.
- **What is heard**: in the web build the page plays all sounds (`web/src/audio.js`), not the engine: add no `AudioStreamPlayer` to code that the web build
  runs. The app has no page: `GodotSound` (`game/audio/godot_sound.gd`) has the same functions (`open`, `load`, `play`, `far`, `voice`, `loop`, `mix`, `move`, `rate`, `wall`, `stop`,
  `ears`, `indoors`, `rain`, `hearing`, `under`, `ring`, `volume`, `state`) in the mixer of the engine, and `audio.gd` holds one of the two in `_page`. A number of the sound graph
  that both need is in `game/audio/graph.json`. A new function of the page needs its twin in `GodotSound`, and a row in `tools/sound_ways.mjs` if it changes a volume or a cut-off.
  The buses of the app: `Out` (limiter, the option of the player), `Hear` (echo, hearing), `Ring`, `Open`, `Rain`, `Own`, and 64 ways, one for each sound with a place. When all
  48 ways of the single sounds play, a louder sound takes the way of the quietest one; a sound of the own player needs no way. The echo is the library `native/k16sound.c`
  (`K16Send` on each way, `K16Echo` on `Hear`); without it (`tools/sound_lib.sh` did not run) the app is dry and says so in its log. A take shorter than 6 s is kept as samples.
  `tools/hear.mjs` records this game and the old one at the same places and measures the echo, the levels and "indoors or not"; `--app` does it for the app, without a browser.
- **`usable(from: Vector3, to: Vector3) -> Dictionary`** of any module: the thing in front of the eye that the use key uses, `{}` =
  nothing. `dist` (m) is necessary; `parts` and `text` are for the hint, `use: Callable` is what the key does. `main.gd` takes the nearest one.
- The map asks these functions when a module has them: `players.plan_dots()`, `plan_marks(z)`, `map_marks()` ({kind, x, z, name}; the kinds
  are in `WorldMap.KINDS`).
- The default keys: F uses, Q and E look round a corner, X fires the radio charges, E takes the other gun of a BTR. The slots keep
  their old names (`KeyE` = use; `Binds.MOVED`): the texts show `menu.key_label(action)`, never a letter.
- `Access.less_motion()` (`game/core/access.gd`) = the system of the player asks for less motion: the page asks the browser, a run without a page asks
  Godot (an answer only on macOS and Windows). A new motion that runs by itself asks it and the option `Options.opts.still`. `Access.say(words)` gives words to a
  screen reader: the element of the page, or the line `Access.said()` without a page. `Hud.say` calls it.
- `?debug` in the address starts without the menu, `?debug&menu` with it. A local server also gives the page
  `k16(code)` (`game/core/probe.gd`) and `kalkune.debug(command)` (`game/net/debug.gd`).
- A run without a page (`godot --path game`, the app) has the same commands through a port: `KALKUNE_PORT=<port>` (0 = a free one; the log says
  `probe: 127.0.0.1:<port>`) is its `?debug`. `game/core/probe_door.gd` listens only at 127.0.0.1 and only in a debug build (`Probe.port_of`); a release
  export has no listener. A line of JSON `{"do": "k16" | "debug" | "town", "text": words}` gets `{"answer": words}`, the words of the page. `k16` needs a
  server of this computer (`KALKUNE_SERVER`), as in the page. `tools/native.mjs` starts such a run or speaks to one; `tools/tour.mjs --native` uses it.
  A module with a new command of the page gives it to the door too: `Probe.door(world).commands[name]`.

## The front

- `sectors` (`game/sectors/sectors.gd`) hears `welcome.sectors`, `welcome.war`, `sectors`, `sector` and `war`. Its first comment gives their form.
- `rows` has a `Sector` for each id: the fixed data and the state. `row(id)`, `sector_at(at)`, `left(until)`, `front()` (the borders between
  our land and theirs), `barred(sector)` (why nobody can take it), `is_safe(sector)` (nobody attacks it while nobody plays), `urgent(own)`. Signals `changed(id)`, `war_changed`.
- `now()` is a clock and not a sum of frames, so a hidden tab stays right. After a lost link it stands until the next `welcome`.
- The event `siege` with `sec` is the live assault of a sector: it goes to its `fight` here and to `assaults` of `zombies`. `st` = `idle` without
  `assault_end`: the fight goes on as numbers, and no title says that somebody won.
- `stage` of a sector is an attempt to take it back (#110); in `holes` 1 = open. `SectorWork` knows what the use key does there: `dig` and `flare` while it is
  down (the server counts the time and the hands), `ready` once. `usable` with `last` = only when the key has nothing else to do.
- `SectorWatch` selects one thing for the HUD, 10 times a second and at each news. `SectorHud` writes it. `SectorMarks` draws the holes and the strongpoint.
- `FrontSigns` has the outlines, the pictograms and the palettes for the HUD and both maps. Take a colour of a state only from there.
- `FrontView` draws the areas, the line, the arrows and the signs of the world map, and the line of the minimap. Its layers `signs` and
  `titles` are drawn again only after a change: a new thing in them must be part of what they compare.
- Texts: `game/menu/lang/war.json`. Made events for a test: `game/tests/front_ground.gd`.

## The pages of the menu

- One look: the picture of the first page behind a dark sheet (`Stage.sheet`), the title or the tabs in the letters of the first page (`Stage.head`, `Stage.tabs`). A new page
  begins with these two, and `menu.gd` gets it in `_pages` and in the list of `fit`. A key in the top of a page needs letters that Press Start 2P has: `test_menu.gd` looks.
- **Credits** (`credits_page.gd`): the engine, the letters and the land are a table in the file. The models and the sounds come from the `LICENSE*.txt` of the model archive:
  `tools/credits.mjs` writes `models/ui/credits.json` in each build. A new model needs a line `What: "Title" by Author` with its address below it. Other text shows as a paragraph.
- **Before the engine**: `shell.html` has the picture `front.webp`, its letters `front.woff2` and its words in three languages. `tools/front.py` makes both files and `share.png`
  (the picture of a shared link). Run it after a change of `menu/art` or of these words. `loader.js` takes the words from `FRONT_WORDS`.
- **The language of a first visit** is the first one of the browser that the game has (`I18n.first_of`). The player still says yes to it.
- **The sound behind the first page** is `web/src/menuSound.js`, with a sound graph of its own. It begins after a click or a key and ends when the game starts. In the app it is
  `MenuSound` (`game/audio/menu_sound.gd`), which needs no click; `menu.gd` calls `front(volume)` of the one it holds.
- **The line below the title** (`StartPage.tell_front`) comes from `/healthz` of the server: who plays, and how many sectors are free. The page asks once at the start and after
  a game. It waits for 3 s at most, and nothing waits for it. An older server, no answer or a page that plays alone has no line. Without a page the engine asks (`HTTPRequest`), with the same rule:
  a build that may not join the players (`net.is_alone()`) asks nobody.
- `tools/menu.mjs` takes pictures of all these pages in three languages and two sizes.

## The commander of the horde

- `commander` (`game/commander/commander.gd`) hears `horde`, `roadblock`, `raid`, `war` and `welcome`, after `sectors`, and looks at the rows of `sectors`. Its first
  comment gives their form. `who` = "" means that the server has no commander, or one that this page does not know: then nothing of him shows.
- It writes `nest` and `sign` of a `Sector` and emits `sectors.changed`. The maps, the card of a sector and the HUD read only these two.
  `sectors.marks` = its marks in the view. `map_marks()` gives the cut roads, `legend()` what the legend of the map explains.
- A feint has its name only when the server says so (`siege.kind` or `assault_end.why` = `feint`). `siege.chief` = the warning tells of a boss.
- `CommanderRadio` selects a line on the page: at least 5 min between two lines, none during an assault, none after 20 s of waiting, none in a hidden tab. A line of
  somebody else goes first (`QuestPage.speaks()`). All pages take the same seed, so they get the same line. The option `hordeVoice` stops the sound or all of it.
- Texts: `menu/lang/commander.json`, the lines in `menu/lang/commander_lines.json`. `menu/lang/commanders.json` is a copy: `tools/commanders.mjs <server>` makes it.
- `tools/commander.mjs` plays a feint, a cut road, a lost link and a boss on a private server.
- **The journal (#161)**: `clues`, `post` and `saw` of `horde`. `JournalCard` is his notebook on the world map. `Sector.post` = his command post is in this sector. The page
  says that he fell only when that sector is ours. For all other ends it says that he commands no more.

## The end of a war

- `campaign` (`game/campaign/campaign.gd`) hears `welcome.campaign` and the event `campaign`. Its first comment gives their form. `st` = "" means a server without it: nothing shows.
- `Sector.last` = `open`, `runs` or `shut` at the gate of the final operation. The gate stays a free sector, and its `stage` has `last`. So `SectorWatch` and `SectorHud` ask for
  `stage.last` before the state of the sector. The stages come in the order 3 (flare), 4 (counter attack), 2 (the source).
- `CampaignCard` on the world map: the safe sectors, the gate, or the rest of the peace. In the peace the card of the commander is away.
- The victory has flares, sound, voices and a red light at the top of the view. It does not change the clock: the server owns it.
- `Wars` keeps the last ten records in the browser, because the first page has no server. `WarsPage` is the page of the menu. It opens by itself after a victory, but only when
  no zombie is near the player. The names of the sectors in `menu/lang/campaign.json` are a copy of `data/sectors.json`, and a test compares them.
- The pictures are one late file, `data/ui/wars.webp`. `Wars.PARTS` has the place of each one.
- `tools/campaign.mjs` plays the operation, the victory, the peace and the next war on a private server.

## Another task in a sector, and a group on its way

- **The task (#158)**: `stage.task` of a sector = `{k, p, on, gate, folk, failed}`, only in stages 1 and 2. `SectorTask.state` (`game/sectors/sector_task.gd`) makes the points and the step
  of it for the line, the marks and the maps. A task that the page does not know shows only the holes. The holes stay beside each task, because shutting them wins the stage too.
- A switch is a hole for the server: hole 8 is the first one and hole 9 the second one. `SectorWork` sends `dig` with this number, and the row `work` has the seconds that are left.
- The server does not say what won stage 2. `SectorTask.won` finds it: both switches are on or in work, or a living survivor was at the gate at the last look. Else the holes won it.
- The cabinets and the gate are boxes in the material of the walls (`Boards` in `game/works/boards.gd`, as the crates of `supplies.gd`): no new pipeline.
- **The group (#160)**: `battles` hears `march` = `{p, yaw, n, v, way}`, each 4 s, for players within 600 m. `FarMarch` (`game/battles/march.gd`) moves it between two messages.
  Its figures are those of `BattleFigures`. They fade out between 290 m and 252 m from the head, because the server has real zombies there. 12 s without news remove the group.

## Small details
- `HordeSound` (`game/zombies/horde_sound.gd`, #256): the ten nearest zombies call, all others are in one loop for each of four sides, with borders of 20°. The sides stand still in the world, so a turn
  of the head moves no sound. Four loops and 5 calls in a second are not more voices than the one loop and 7 calls before.
- `GunWeight` (`game/vehicles/gun_weight.gd`): `VehicleGuns` calls it for each round of the heavy gun and once in a frame. Only the nodes of the hull tilt, so the turret, the sight and the shots stay where they are.
- `GiantSteps` (`game/zombies/giant_steps.gd`): each step of a Brute shakes the view within 40 m and lets up to 6 light things hop within 15 m. A hop is only the picture of the thing. `ZombieVoices.roar`
  makes the calls and loops of the zombies 8 dB quieter, and the roar comes 0.4 s later. The clip opens his mouth at 0.8 s.
- `FolkWarnings` (`game/folk/warnings.gd`): a survivor within 14 m warns of an awake zombie that is within 6 m and more than 100° from the middle of the view, when no wall hides it from him or from the
  player. There are 3 s between two warnings, and 12 s for the same zombie. `Squads.speak` shows the words.

## Local events

- `local` (`game/local/local.gd`, #163) hears `local` = `{id, k, sec, p, cause, pay, n?, road?, waits?, left?, why?, who?}` after `sectors`. `k` = `rounds`, `convoy` or `group`. With `why` it is
  over. A kind or a sector that the page does not know shows nothing.
- `QuestPage.show_event` has the card, below the cards of the missions. It shows for 25 s and again within 80 m of the place. It stays away when the missions leave no room.
- The line on the radio comes once for each event, when nobody else speaks and no page is open. It waits at most 40 s.
- Marks of the maps: `rounds`, `convoy`, and `march` when `battles` has no group. `covers` takes away the mark of the cut road below the one of the convoy.
- `RoadBlock` (`game/local/road_block.gd`) stands on each blocked road that the commander or the event names. It is made of `Boards`. A half that stands has the layers of a trunk (`Trees`): it stops players and vehicles, and the zombies and their ways do not know it. A BTR throws a half aside, which each page finds by itself. A gap for a car is in the middle. When the road
  is open, both halves lie beside it until the player is 140 m away.
- `purse` with `why` = `event` gives a short line with the money.

## Battles far away

- `battles` (`game/battles/battles.gd`) hears `welcome.war.battles`, `battle` and `battleoff`. `FarBattle` makes the list of events of a step from its numbers and
  its seed: each page has the same list. All of it runs on `clock()`, the time of the server that the page shows. It has no `randf()` where two pages must agree.
- `FarBattle.Walk` is the twin of `place` in `src/game/battles.rs` of the server. `game/tests/data/battle.json` is a copy of its test file.
- The nearest battle has figures, two more have only light and sound. Within 250 m of the strongpoint nothing of the numbers shows.
- A figure of a fight that goes live waits for its zombie (`battleoff` with `live`), and the card follows it until the body shows. Each other zombie farther
  than 214 m is a card too: `ZombieHorde` draws no body from 220 m on.
- `BattleSparks` has all tracers, flashes and glows, `BattleFigures` all cards: one draw call each. The camera sees 1200 m, so farther light is drawn at 1100 m,
  smaller. `BattleRelief` knows what hides a place that is farther than that.
- The row of a sector has its new state at the start of the last step. `BattleNews` (in `Sectors.fights`) keeps the row until that step is over.
- `audio.far(title, at, heard, hidden)` plays a sound of a battle with a given volume at the ears. The page plays at most 8 of them at one time, the loudest.
- The survivors of a call for help fire by `clock()` while its step is `reach`: the server lets them fight only from 110 m on.
- `tools/figures.mjs` draws `figures.webp` from the rigs of the zombies.

## The ground of the map

`web/src/map/ground.js` draws the ground of the world map and of the minimap as tiles of 512 px, with the calls of a 2D canvas. It
has all rules of the look: colours, widths, the levels from which a thing shows. A change of the look goes there and nowhere else.

- **The page:** `web/src/mapWorker.js` gives it an `OffscreenCanvas` and sends the pixels of a tile.
- **Without a page** (`MapGround`, `game/map/ground.gd`): a process of Bun (`web/src/map/native.js`) gives it a pen (`web/src/map/pen.js`)
  in the place of a canvas. The pen makes triangles of the calls: `libtess` cuts a path with holes or one that crosses itself, and a
  transparent line becomes one area or a group with a mask, so that it covers itself once. `pen.js` describes the records. It throws at
  a call that it does not know: a new call in `ground.js` needs its part in `pen.js`.
- `MapGround` draws the records 4 times larger in one viewport, at most 24 000 vertices and 6 groups in a frame, and brings the result
  to 512 px in the viewport of the tile. The texture of that viewport is the tile: no pixel comes back from the graphics card. A tile
  needs 2 MB there (the page: 1 MB). The records come as a file that a `Thread` reads: megabytes through the pipe of `Helper` were up
  to 20 ms of a frame. A run without a window (the tests) has the names of the map and asks for no tile.
- `init` is `names` (places, streets, waters, the fence: no canvas) and `pictures` (the relief, the fog). The app has the names at once.
- A process that `Helper` started again knows nothing: `MapGround` gives it `init` again, and the pen sends each picture again with the
  first tile that uses it. `tile()` gives null for a question of the old process; `WorldMap` asks again while `MapGround.failed` is false.
- `tools/map_ground.mjs` draws 12 places at 7 levels with both and fails when a tile differs by more than its limits. Run it after a
  change of `ground.js`, `pen.js` or `ground.gd`: `app` needs a window on a graphics card, `page` a place `chrome` of the queue.
  `tools/map_ground.gd -- play` measures the frames while the map opens, moves and zooms, and the minimap in a fast car.
- The project has the interpolation of the physics. A canvas item that jumps (the sheet of `MapGround`) must have it off, by the
  `RenderingServer` too: else the engine draws it on its way, and a part of a tile lies at a wrong place.

## Holes, craters, glass

The rules and the geometry are in the worker that built the site (`web/src/destruction/`; without a page: the same code in a
process of Bun, `native.js`). `game/destruction/cutter.gd` asks it with JSON and gets a Pack with all that changed.

`destruction`:

- `blast(at, hole, crater, kind, jet) -> int`: a blast of the server. `kind`: `&"heat"` (rocket), `&"c4"`, `&"brute"`, `&"car"`. The pieces fly at once, the hole comes some frames later. Returns the kind of the ground that it dug (0 earth, 1 asphalt, 2 sett, 3 paver, 4 concrete, 5 gravel, 6 sand, 7 a crater), else −1. `digs(at, radius) -> bool` asks only.
- `set_state(holes, craters)`, `restore(house := -1)`. The events `welcome` and `rebuild` of module `net` call them.
- `in_hole(at) -> bool`, `sdf(at) -> float` (m to the nearest hole, negative inside), `dug(x, z) -> bool`, `surface(x, z) -> float`, `is_free(x, z) -> bool`, `ground_kind(at, radius) -> int`, `crater_list()` ({at, radius, bowl, kind}).
- `await faces_near(at, radius)`: the triangles there after the cut (marks on walls). `await cut(faces, holes, slab)`: a body of a house of the territory without its holes.
- `prepare_burrow(id, at, radius) -> bool`, `open_burrow(id)`, `close_burrow(id)`: a hole of the dead. It is not in the list of the craters, because it can close; the craters beside it stay.
- `quake(at, power)`: the camera shakes, by the option `shake` of the player. `debris.throw(kind, at, speed, size)`, `shapes` ({mesh, material} of each piece).
- `warm(materials)`: compiles the shaders of materials before they are needed. `give_rules(material, house)`: a material of `Site.material()` that is made later.
- Signals `hole_made(house, at, radius)`, `crater_made(at, radius, bowl, kind)`, `restored(house)`; `gates.gate_torn(index)`: a gate of the garages flew off. A lamp, a mark or a curtain in a hole asks `in_hole` or `sdf` after them.
- The physics has the holes: each ray, body and player meets what is left. The body meta `ground` = the kind of the ground (100 = a curb), `pit` = the soil of a crater.
- A shader of the ground: `#include "res://world/holes.gdshaderinc"`, then `if (dug(game_at, 0.45, cover)) discard;` and `mix(color, thrown(game_at, crater_tone), cover)`. It uses one texture unit. `holed()` is only for the materials of `Site.material()`.
- From `territory`: `ground_grid(x, z)`, `blocks()`, `tile_loaded(key, rect)`, `tile_unloaded(key)`; a body of its ground has the metas `ground` and `tile` and one `ConcavePolygonShape3D`.

`glass` (the number of a pane = that of the server):

- `shot(from, to) -> Array` of {index, position, t, door}, the nearest first; `first_pane(from, to)`; `panes_near(at, radius)` (in sight of a blast); `leaf_open(door, from, to)`: the way goes through the glass opening of a leaf; `is_broken(index)`.
- `break_pane(index, at, way, power := 1.0, from := null, clear := false)`, `knock_out(index)`, `mend(index)`, `set_broken(list)`. The events `welcome`, `mend` and `smash` call them. Signals `broke(index, at, still)`, `mended(index)`.
- `window_at(feet, forward) -> Dictionary`, {} = none: `index`, `centre`, `along` (unit, along the sill), `out` (unit, the way through), `width`, `height`, `dist` (m to the glass), `lat` (the place along `along`, beside a bar), `sill` (game height), `rest` (a gun can lie there), `jump` (the way is free), `land` (the feet behind it), `town` (a pane of the territory). `window_point(win, out, lat, up)`, `window_gone(win)`, `smash(win, at, way)`.
- From `territory`: `panes_near(feet, radius) -> Array` of {town: true, index, centre, along, normal, width, height} and `smash(index, way)`.

## The check runs in parts

`tools/check.sh` gives each suite of the game a process of its own, three at a time (`JOBS`). A suite must pass alone: it makes its own world, camera and stubs. On GitHub four machines share the suites (`tools/suites.mjs`, `PART=2/4`), and the job `check` sums them up. A new suite that needs more than 10 s gets its time in `tools/suites.mjs`.
