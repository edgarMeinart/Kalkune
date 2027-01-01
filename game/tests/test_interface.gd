extends RefCounted
## The modules menu, hud, map and audio together in the real site: a player walks, opens a door, looks at the map.

var t: Object
var _world: World
## A player whom the server knows.
class Signed:
	var on := true
	var name := "Berta"
	var problem := ""


var _menu: Node
var _hud: Node
var _map: Node
var _audio: Node


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var read := func(name: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/%s" % name))
	_world.meta = read.call("k16_meta.json")
	_world.kv = read.call("kvartal.json")
	var pack := Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models"))
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(pack)
	_world.floors = Floors.open(pack)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.player = player
	_world.add_child(player)
	camera.current = true
	player.ladders = Player.ladders_of(_world.meta, _world.kv)
	player.site = _world.site
	player.place(Vector3(24, -0.9, -9), PI)
	for title: StringName in [&"menu", &"audio", &"hud", &"map"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		_world.modules[title] = node
		_world.add_child(node)
	_menu = _world.module(&"menu")
	_audio = _world.module(&"audio")
	_hud = _world.module(&"hud")
	_map = _world.module(&"map")
	Prefs.put(I18n.KEY, "en")
	_menu.open(_world)
	for title: StringName in [&"audio", &"hud", &"map", &"menu"]:
		await _world.module(title).setup(_world)
	for i in 600:
		if _audio.state().waiting == 0:
			break
		await tree.process_frame


func _run(seconds: float, held: Array[StringName] = []) -> void:
	for k in held:
		_world.player.keys[k] = true
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame
	_world.player.keys.clear()


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await (t as SceneTree).process_frame
	await (t as SceneTree).process_frame


func _played(title: String) -> int:
	return _audio.played.get(title, 0)


func test_the_first_page_asks_for_a_name_and_starts_the_game() -> bool:
	await _start()
	t.check(not _world.player.active, "the player waits for the menu")
	_menu.show_page("menu")
	var signed := Signed.new()
	_menu._start.show_profile(signed)
	_menu._start.show_buttons("", true, false, "", false)
	signed.on = false
	_menu._start.show_profile(signed)
	_menu._start.name_input.grab_focus()
	t.check(_menu._start.name_input.has_focus(), "after a sign-out he can type another name")
	_menu._start.name_input.text = ""
	_menu._start.name_input.grab_focus()
	await (t as SceneTree).process_frame
	t.check(_menu._start.name_input.is_editing(), "the name can be typed at once")
	_menu._start.button("play").pressed.emit()
	t.check(not _menu._running and _menu._start._net_status.visible, "no name: no game")
	_menu._start.say("", {}, true)
	_menu._start.name_input.unedit()      # as after Esc
	await _press(KEY_ENTER)
	t.check(_menu._start._net_status.visible and _menu._start.name_input.is_editing(), "Enter in a field without its cursor says it too")
	_menu._start.name_input.text = "Test"
	_menu._start.button("play").pressed.emit()
	await (t as SceneTree).process_frame
	t.check(_menu._running and _world.player.active and _menu.open_page == "", "the game runs")
	await _press(KEY_ESCAPE)
	t.check(_menu.open_page == "menu" and not _world.player.active, "Esc: the pause")
	_menu._start.button("page:settings").grab_focus()
	_menu._start.button("page:settings").pressed.emit()
	t.equal(_menu.open_page, "settings", "a page")
	await _press(KEY_ESCAPE)
	t.check(_menu.open_page == "menu" and _menu._start.button("page:settings").has_focus(), "Esc: back, with the focus where it was")
	_menu._start.button("resume").pressed.emit()
	await (t as SceneTree).process_frame
	t.check(_world.player.active, "back in the game")
	await _press(KEY_P)
	t.equal(_menu.open_page, "envpage", "P: time and weather")
	_menu.resume()
	return true


func test_the_first_page_changes_the_language_at_any_time() -> bool:
	await _start()
	_menu._running = false
	_menu.show_page("menu")
	var page: StartPage = _menu._start
	_menu._show_profile()
	page.say("load.model", {"n": 40})
	var told := [0]
	var count := func() -> void: told[0] += 1
	_menu.language_changed.connect(count)
	for b: WordButton in page._switch.get_children():
		var l: String = b.get_meta("language")
		b.pressed.emit()
		await (t as SceneTree).process_frame
		t.equal([I18n.language, Prefs.text(I18n.KEY)], [l, l], "%s is chosen and kept" % l)
		t.equal(page._switch.get_children().filter(func(n: WordButton) -> bool: return n.chosen), [b], "%s has the line" % l)
		t.check(_menu._settings._languages[l].chosen, "%s in the settings too" % l)
		t.equal(page._status.text, I18n.text("load.model", {"n": 40}), "the progress in %s" % l)
		for look: int in [0, 10, 12]:
			page.look = look
			t.check(I18n.name_key(page.looks[look]) != "" and page._look_name.text == I18n.named(page.looks[look]), "the look %d in %s" % [look, l])
	t.equal(told[0], 3, "the other modules hear of each language")
	_menu.language_changed.disconnect(count)
	page._choose_language("en")
	page.say("")
	_menu.resume()
	return true


func test_the_picture_moves_with_its_depth_and_never_shows_its_edge() -> bool:
	await _start()
	var front: FrontPicture = _menu._start._back
	var kept := front.size
	for window: Vector2 in [Vector2(1920, 1080), Vector2(2560, 1080), Vector2(1080, 1320)]:
		front.size = window
		for eye: Vector2 in [Vector2(-1, -1), Vector2(1, 1)]:
			front.eye = eye
			front._place()
			var last := 0.0
			for row: float in [FrontPicture.HORIZON, 117.0, 157.0, 223.0, FrontPicture.SIZE.y]:
				t.check(front.shift(row).length() > last, "row %d moves more than what is behind it" % row)
				last = front.shift(row).length()
			var k := front._picture.scale.x
			var free := -front._picture.position / k      # px of the picture outside of the window at the left and above
			t.check(front.shift(FrontPicture.SIZE.y).abs().x <= free.x and front.shift(FrontPicture.SIZE.y).abs().y <= free.y, "no edge at %s" % window)
	front.size = kept
	front.eye = Vector2.ZERO
	return true


func test_each_look_has_its_picture() -> bool:
	await _start()
	var page: StartPage = _menu._start
	var kept := page.look
	t.check(page.looks.size() >= StartPage.LOOKS, "a look of chars_meta.json for each picture")
	page.look = 0
	page.look -= 1
	t.equal(page.look, StartPage.LOOKS - 1, "before the first is the last")
	t.check(page._face.texture != null and page._look_name.text != "", "its picture and name")
	page.look += 1
	t.equal(page.look, 0, "after the last is the first")
	page.look = kept
	return true


func test_an_unfinished_page_asks_no_name_and_says_so() -> bool:
	await _start()
	var net: Node = load("res://net/net.gd").new()
	net._url = "ws://127.0.0.2:9/ws"      # not local: a server of players, but nobody is there
	net.modules = [&"net", &"not_written_yet"] as Array[StringName]
	_world.modules[&"net"] = net
	_world.add_child(net)
	net.setup(_world)
	_menu._running = false
	_menu.show_page("menu")
	t.check(not _menu._start.name_input.is_visible_in_tree() and not _menu._start.code_input.is_visible_in_tree(), "no name, no code word")
	t.check(_menu._start._alone.is_visible_in_tree(), "the door says why")
	_menu._start.name_input.text = ""
	_menu._start.button("play").pressed.emit()
	await _run(0.2)
	t.check(_world.player.active and net.mode == "play" and _hud._alone.is_visible_in_tree(), "Play without a name, the line in the game")
	t.check(not _hud._dead.visible and _hud._body.visible, "he lives")
	_menu._running = false
	_menu.show_page("menu")
	_menu._start.button("spectate").pressed.emit()
	await _run(0.2)
	t.check(net.mode == "spec" and _hud._alone.is_visible_in_tree() and not _hud._body.visible, "Spectate: no body, the same line")
	_world.modules.erase(&"net")
	net.free()
	_menu.show_page("menu")
	_menu.resume()
	return true


func test_the_next_code_word_replaces_the_wrong_one() -> bool:
	await _start()
	var net: Node = load("res://net/net.gd").new()
	net._url = "ws://127.0.0.1:9/ws"      # a server for tests: with names and code words
	_world.modules[&"net"] = net
	_world.add_child(net)
	net.profile.changed.connect(_menu._on_profile)
	net.mode_changed.connect(_menu._on_mode)
	_menu._running = false
	_menu.show_page("menu")
	_menu._start.code_input.text = "wrongword"
	net.mode = "play"
	net._text({"t": "auth", "ok": false, "why": "pass"})
	await _run(0.1)
	t.check(_menu.open_page == "menu" and _menu._start.code_input.has_focus(), "the door again, at the code word")
	t.equal(_menu._start.code_input.get_selected_text(), "wrongword", "what he types now replaces it")
	_world.modules.erase(&"net")
	net.free()
	_menu._start.code_input.text = ""
	_menu.show_page("menu")
	_menu.resume()
	return true


func test_a_window_that_a_death_closes_does_not_wake_the_dead() -> bool:
	await _start()
	var net: Node = load("res://net/net.gd").new()
	_world.modules[&"net"] = net
	_world.add_child(net)
	net.mode = "play"
	net.alive = true
	var ran: bool = _menu._running
	_menu._running = true
	_menu.take_mouse(self)
	t.check(not _world.player.active, "he stands while the window is open")
	_menu.give_back(self)
	t.check(_world.player.active, "he walks again")
	_menu.take_mouse(self)
	net.alive = false
	_menu.give_back(self)
	t.check(not _world.player.active, "a dead player waits for his spawn")
	_menu._running = ran
	_world.modules.erase(&"net")
	net.free()
	_menu.resume()
	return true


func test_a_new_key_is_taken_on_the_page() -> bool:
	await _start()
	_menu.show_page("controls")
	var page: ControlsPage = _menu._controls
	page.selected = "KeyR"
	page.capture = "KeyR"
	await _press(KEY_U)
	t.equal([Binds.label("KeyR"), page.capture, _menu.open_page], ["U", "", "controls"], "R -> U")
	page.capture = "KeyR"
	await _press(KEY_ESCAPE)
	t.equal([Binds.label("KeyR"), _menu.open_page], ["U", "controls"], "Esc leaves the key and the page")
	Binds.reset()
	_menu.resume()
	return true


func test_all_sounds_are_there() -> bool:
	await _start()
	var s: Dictionary = _audio.state()
	t.equal(s.waiting, 0, "nothing waits")
	var late := RegEx.create_from_string(_audio.LATE)
	for title: String in _audio._t.takes:
		if late.search(title) == null:
			t.check(_audio.has(title) and _audio._takes[title] == int(_audio._t.takes[title]), "takes of %s" % title)
	return true


func test_steps_sound_as_the_floor() -> bool:
	await _start()
	_world.player.place(Vector3(24, -0.9, -9), PI)
	await _run(0.5)
	var all := func() -> int: return _audio.played.keys().filter(func(title: String) -> bool: return title.begins_with("step_")).reduce(func(sum: int, title: String) -> int: return sum + _played(title), 0)
	var hard: int = all.call()
	var load_of := _played("gear_walk") + _played("gear_run")
	await _run(2.0, [&"back"])
	t.check(all.call() > hard and _played("gear_walk") + _played("gear_run") > load_of, "steps in the yard, and what he carries: %s" % _audio.played)
	# the room of a flat has parquet, the landing terrazzo
	t.equal(_audio.floor_at(Vector3(1.6, 2.8, 2.0)), "wood", "parquet of a room")
	t.check(_audio.floor_at(Vector3(8.0, 2.8, 4.2)) in ["plaster", "tile"], "the landing: %s" % _audio.floor_at(Vector3(8.0, 2.8, 4.2)))
	t.equal([_audio._step_of("tile", Vector3(8.0, 2.8, 4.2), false), _audio._step_of("soft", Vector3(8.0, 2.8, 4.2), false)], ["step_tile", "step_soft"], "tiles and a carpet")
	var tree: Array = _world.meta.trees.list[0]
	t.equal(_audio._step_of("grass", Vector3(tree[1], tree[2], tree[3]), false), "step_leaves" if _world.module(&"plants") else "step_grass", "the leaves lie under a tree")
	var wood := _played("step_wood")
	_audio.step("wood", Vector3(24, 0, -8))
	await _run(0.2)
	t.equal(_played("step_wood"), wood + 1, "a step of another player")
	return true


func test_a_door_sounds_and_a_wall_muffles() -> bool:
	await _start()
	_world.player.place(Vector3(8.0, 2.85, 4.2), PI)
	await _run(0.5)
	var index := -1
	for d in _world.site.doors:
		if d.house == 0 and d.kind == "apt_door" and d.closed.origin.distance_to(Vector3(8, 2.8, 4.9)) < 1.5:
			index = d.index
	var before := _played("door_flat_open")
	_world.site.use(index, _world.player.position)
	await _run(1.2)
	t.equal(_played("door_flat_open"), before + 1, "the latch at the start")
	_world.site.use(index, _world.player.position)
	var closed := _played("door_flat_close")
	await _run(1.2)
	t.equal(_played("door_flat_close"), closed + 1, "the latch at the end")
	before = _played("door_flat_open")
	_world.site.turn(index, 1.5, true)
	await _run(0.3)
	t.equal(_played("door_flat_open"), before, "a door of a join makes no sound")
	_world.site.turn(index, 0.0, true)
	await _run(0.2)
	t.check(_audio.inside and _audio.place == "room", "the reverb of a room")
	t.check(_audio.behind_wall(Vector3(24, 2, -9), _audio.ears().distance_to(Vector3(24, 2, -9))), "a wall between the landing and the yard")
	t.check(not _audio.behind_wall(_audio.ears() + Vector3(0, 0, -1), 1.0), "a free line")
	return true


func test_a_blast_of_others_dulls_the_ears_and_they_recover() -> bool:
	await _start()
	_audio.deaf = 0.0
	_audio.blast("rocket", _audio.ears() + Vector3(0, 1, 0), true)
	await _run(0.2)
	t.check(_audio.deaf < 0.01, "the own rocket")
	_audio.blast("c4", _world.player.position + Vector3(0, 1, 0))
	await _run(0.2)
	var dull: float = _audio.deaf
	t.check(dull > 0.7, "C4 beside the ears: %.2f" % dull)
	await _run(2.0)
	t.check(_audio.deaf < dull * 0.75, "it goes: %.2f" % _audio.deaf)
	_audio.deaf = 0.0
	return true


## The players of the app (game/audio/godot_sound.gd) that play the sound `title` now.
func _sounding(title: String) -> Array[AudioStreamPlayer]:
	var s: GodotSound = _audio._page
	var takes: Array = s._streams.get(title, [])
	var out: Array[AudioStreamPlayer] = []
	for p in s.get_children():
		if p is AudioStreamPlayer and p.playing and (p.stream in takes or takes.any(func(take: AudioStream) -> bool: return s._loops.get(take) == p.stream)):
			out.append(p)
	return out


## The way of the sound `title` that plays at a place.
func _way_of(title: String) -> GodotSound.Way:
	var s: GodotSound = _audio._page
	var players := _sounding(title)
	for w in s._busy:
		if w.player in players:
			return w
	return null


## The game says what sounds, and the app makes it heard: steps, a shot, a car that passes, a door behind a wall, a blast near the
## ears, a dive and rain in a house. The mixer of the engine runs (the driver Dummy), and the output is recorded.
func test_the_app_makes_heard_what_the_game_says() -> bool:
	await _start()
	var s: GodotSound = _audio._page
	t.check(s != null and s.echo != null, "without a page the game holds the player of the app, with the echo of the places")
	_world.player.place(Vector3(24, -0.9, -9), PI)
	await _run(0.5)
	_audio.deaf = 0.0
	var ears: Vector3 = _audio.ears()
	var eye: Basis = _world.player.get_node("Camera").global_transform.basis
	var right := eye.x
	var ahead := -eye.z
	s.tape(true)
	_audio.step("wood")
	var own := _sounding("step_wood")
	t.check(own.size() == 1 and own[0].bus == s._own, "an own step plays at once, on the bus with its part for the echo")
	_audio.step("wood", ears + ahead * 5.0 + right * 5.0)
	await _run(0.1)
	var way := _way_of("step_wood")
	t.check(way != null and way.placed and way.pan.pan > 0.2 and way.cut.cutoff_hz > 19000.0, "a step of another player, 7 m away on the right: the panner turns %.2f" % (way.pan.pan if way else 0.0))
	_audio.shot(1, ears - right * 30.0 + ahead * 2.0)
	await _run(0.15)
	var near := _way_of("ak")
	var mid := _way_of("ak_mid")
	t.check(near != null and mid != null and near.pan.pan < -0.5 and near.sent > 0.0, "a shot 30 m away on the left: the near and the middle recording, with the echo of the yard")
	var car: Voice = _audio.voice("car_pass", ears - right * 40.0 + ahead * 15.0, {"to": ears + right * 40.0 + ahead * 15.0, "outdoor": true, "rate": 4.0})
	var road: GodotSound.Way = s._held[car.id].way
	var seconds: float = s._streams.car_pass[0].get_length() / 4.0
	await _run(0.1 * seconds)
	var first := road.pan.pan
	await _run(0.75 * seconds)
	t.check(road.open and first < -0.3 and road.pan.pan > 0.3 and road.busy, "a car passes from the left to the right in %.1f s: the panner turns from %.2f to %.2f" % [seconds, first, road.pan.pan])
	var door := Vector3(8.0, 3.8, 4.2)
	t.check(_audio.behind_wall(door, ears.distance_to(door)), "a wall between the yard and the landing")
	_audio.play("door_open", door)
	await _run(0.2)
	way = _way_of("door_open")
	t.check(way != null and is_equal_approx(way.wall.cutoff_hz, s.numbers.wall[1]) and is_equal_approx(way.gain, _audio._t.mix.door_open[0] * s.numbers.wall[0]),
		"a door behind a wall: %.0f Hz, %.2f of its volume" % [way.wall.cutoff_hz if way else 0.0, s.numbers.wall[0]])
	var hear := AudioServer.get_bus_index(s._hear)
	_audio.blast("c4", ears + ahead * 3.0)
	await _run(0.3)
	t.check(_way_of("c4_blast") != null and _audio.deaf > 0.3 and s._hear_cut.cutoff_hz < 6000.0 and AudioServer.get_bus_volume_linear(hear) < 0.9 * s.numbers.master and not s._rings.is_empty(),
		"a blast 3 m from the ears: the hearing is dull (%.0f Hz, %.2f of the volume), the ears ring" % [s._hear_cut.cutoff_hz, AudioServer.get_bus_volume_linear(hear) / s.numbers.master])
	_audio.deaf = 0.0
	_audio._inside_at = 1e9      # the place of the ears stays as this test says
	_audio.submerge(true)
	await _run(0.5)
	t.check(s._hum.playing and absf(s._hear_cut.cutoff_hz - _audio.UNDER[0]) < 5.0, "a dive: the hum of the water, the world above at %.0f Hz" % s._hear_cut.cutoff_hz)
	_audio.submerge(false)
	s.indoors(true)
	s.rain(0.8)
	await _run(3.0)
	var rain: float = (s.numbers.rain + 0.8) * s.numbers.rainIndoors[0] * _audio._t.mix.rain_loop[0]
	t.check(s._rain.playing and absf(s._rain.volume_linear / rain - 1.0) < 0.02 and absf(s._rain_cut.cutoff_hz / s.numbers.rainIndoors[1] - 1.0) < 0.02 and not s._hum.playing and s._hear_cut.cutoff_hz > 19000.0,
		"rain in a house: %.3f of the volume, %.0f Hz" % [s._rain.volume_linear, s._rain_cut.cutoff_hz])
	s.rain(0.0)
	s.indoors(false)
	_audio._inside_at = 0.0
	await _run(0.5)
	var peak := 0.0
	for frame in s.tape(false):
		peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	t.check(peak > 0.1 and peak <= db_to_linear(GodotSound.CEILING) + 1e-5, "the record of all that has sound and no sample above the limit: %.3f" % peak)
	return true


func test_the_map_shows_the_plan_in_a_house_and_the_world_outside() -> bool:
	await _start()
	_world.player.active = true
	_world.player.place(Vector3(24, -0.9, -9), PI)
	await _press(KEY_M)
	t.check(_map.world_shown and _map.world_map.visible, "the yard: the world map")
	t.check(_world.player.blind.has(&"map"), "the view stands")
	_map.world_map.layer = 1
	await _press(KEY_2)
	t.equal(_map.world_map.layer, 2, "key 2: the crowds")
	await _press(KEY_1)
	_map.world_map.press()
	_map.world_map.release()
	t.check(not _map.world_map.way.is_empty(), "a click sets the way point")
	_map.world_map.move(Vector2(0, -18))
	_map.world_map.press()
	_map.world_map.release()
	_map.world_map.way = {}
	await _press(KEY_M)
	t.check(not _map.open and _world.player.blind.is_empty(), "closed")
	_world.player.place(Vector3(8.0, 5.65, 4.2), PI)
	await _run(0.4)
	await _press(KEY_M)
	t.check(not _map.world_shown and _map._sheet.visible and _map._caption.text.contains("Floor 3"), "the landing: the plan of floor 3: %s" % _map._caption.text)
	await _press(KEY_M)
	return true


## The card of the first evening on the real map: beside its panels and the ring, and a click on the ring hits the icon (#262).
func test_the_first_evening_on_the_map() -> bool:
	await _start()
	var tree: SceneTree = t
	var was := tree.root.size
	_world.player.active = true
	_world.player.place(Vector3(24, -0.9, -9), PI)
	_map.show_map(true)
	await Guide.load_pictures()
	var view_map: WorldMap = _map.world_map
	var shop: Dictionary = view_map.shops[1]
	for size: Vector2i in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440)]:
		tree.root.size = size
		for hud: int in [100, 130, 160]:
			Options.opts.hud = hud
			_menu.fit()
			_menu.options_changed.emit()
			for l: String in ["en", "lv", "ru"]:
				I18n.language = l
				_menu.language_changed.emit()
				view_map.reopen()
				view_map.show_goal({})
				view_map.show_goal({"kind": "shop", "x": shop.x, "z": shop.z})
				for i in 3:
					await tree.process_frame
				_hud._timers.clear()
				t.check(_hud.guide("pin"), "%s %s %d%%: the card has a place on the map" % [size, l, hud])
				_hud.guide_note(7, I18n.named(shop.name), false)
				for i in 20:
					await tree.process_frame
				var card: Rect2 = _hud._guide.get_global_rect()
				var on: Array = _map.areas().filter(func(p: Rect2) -> bool: return p.intersects(card))
				t.check(_hud._guide.get_parent() == _map._layer and _hud._guide.visible and on.is_empty(), "%s %s %d%%: %s lies on %s" % [size, l, hud, card, on])
				var at := view_map.goal_px()
				t.check(Rect2(Vector2.ZERO, view_map.size).grow(-WorldMap.RING).has_point(at), "%s: the ring is in the view: %s" % [size, at])
	view_map._cursor = view_map.goal_px()
	view_map._cursor_shown = true
	await tree.process_frame
	await tree.process_frame
	t.check(view_map.hover.get("x") == shop.x, "the icon is in the ring: %s" % view_map.hover)
	view_map.press()
	view_map.release()
	t.check(Vector2(view_map.way.x - shop.x, view_map.way.z - shop.z).length() < Evening.PIN, "the click")
	view_map.way = {}
	view_map.show_goal({})
	_hud.guide("")
	_map.show_map(false)
	tree.root.size = was
	Options.opts.hud = 100
	I18n.language = "en"
	_menu.fit()
	_menu.options_changed.emit()
	_menu.language_changed.emit()
	return true


func test_the_marks_of_goals_leave_the_hud_free() -> bool:
	await _start()
	var tree: SceneTree = t
	var was := tree.root.size
	var page := QuestPage.new(_world)
	_world.add_child(page)
	var camera := _world.player.camera
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]:
		tree.root.size = size
		await tree.process_frame
		for l: String in ["en", "lv", "ru"]:
			I18n.language = l
			_hud._view.visible = true
			_hud.body("stand", 100, 40)
			_hud.gun({"w": 1, "n": 30, "max": 30, "mode": "auto"})
			_hud.nades([1, 1, 1], 0, 5)
			await tree.process_frame
			await tree.process_frame
			_hud.body("stand", 100, 40)
			_hud.gun({"w": 1, "n": 30, "max": 30, "mode": "auto"})
			var parts: Array[Rect2] = page.areas()
			var view: Vector2 = page._marks.get_viewport_rect().size
			t.check(parts.size() >= 3, "%s %s: health, gun, grenades: %d parts" % [size, l, parts.size()])
			var box := Rect2(-34, -13, 68, 49)
			var covered := 0
			for i in 72:      # a goal all round the player, near and far
				var way := Vector3(sin(TAU * i / 72.0), -0.05, cos(TAU * i / 72.0))
				var at: Vector2 = QuestPage.pin(camera, camera.global_transform * (way * 700.0), view)[0]
				at = MarkPlace.clear_of(at, box, parts, view)
				var own := Rect2(at + box.position, box.size)
				covered += int(parts.any(func(p: Rect2) -> bool: return p.intersects(own)) or not Rect2(Vector2.ZERO, view).grow(0.1).encloses(own))
			t.equal(covered, 0, "%s %s: no mark on the HUD" % [size, l])
	tree.root.size = was
	I18n.language = "en"
	page.queue_free()
	return true


func test_a_mark_goes_the_shortest_way() -> bool:
	var view := Vector2(1000, 600)
	var box := Rect2(-20, -10, 40, 30)
	var parts: Array[Rect2] = [Rect2(700, 500, 280, 80), Rect2(760, 420, 220, 70)]
	t.equal(MarkPlace.clear_of(Vector2(300, 300), box, parts, view), Vector2(300, 300), "a free place stays")
	t.equal(MarkPlace.clear_of(Vector2(710, 540), box, parts, view), Vector2(700 - 20 - MarkPlace.GAP, 540), "out at the near side")
	var out := MarkPlace.clear_of(Vector2(900, 520), box, parts, view)
	t.check(not parts.any(func(p: Rect2) -> bool: return p.intersects(Rect2(out + box.position, box.size))), "not from one part into the other: %s" % out)
	return true


func test_the_siege_counts_down_and_beats() -> bool:
	await _start()
	var beats := [0]
	_hud.siege.beat.connect(func() -> void: beats[0] += 1)
	_hud.siege.show_state({"st": "prep", "next": 3.0, "wave": 0, "lives": 5, "from": [[24, 0, -80]]})
	t.equal(_hud.siege._digits.text, "0:03", "3 s")
	await _run(2.2)
	t.check(beats[0] == 3 and _hud.siege._digits.text == "0:01", "a beat each second: %s, %s" % [beats, _hud.siege._digits.text])
	_hud.siege.show_state({"st": "wave", "wave": 2, "waves": 5, "left": 7, "total": 14, "lives": 4})
	_hud.siege.show_bosses([{"name": "The Brute", "hp": 50, "max": 200}])
	await _run(0.1)
	t.equal([_hud.siege._wave.text, _hud.siege._info.text, _hud.siege._digits.visible], ["Wave 2 / 5", "Left: 7  ·  Lives: 4", false], "the wave")
	_hud.siege.show_state({"st": "idle"})
	t.check(not _hud.siege.visible, "over")
	return true


func test_the_death_screen_counts_and_knows_the_last_life() -> bool:
	await _start()
	_hud._dead_from = {"until": Time.get_ticks_msec() / 1000.0 + 2.5, "total": 5.0, "parts": [&"skull", "Boris", {"gun": 2}]}
	await _run(0.1)
	t.check(_hud._dead.visible and _hud.away() and _hud._dead.get_child_count() == 4, "who, with what, the time")
	var zombies := Node.new()
	zombies.set_script(load("res://tests/fake_zombies.gd"))
	_world.modules[&"zombies"] = zombies
	await _run(0.1)
	t.equal(_hud._dead.get_child_count(), 4, "the last life is gone: first who and the time")
	_hud._dead_from.until = Time.get_ticks_msec() / 1000.0 - 0.1
	await _run(0.1)
	t.equal(_hud._dead.get_child_count(), 2, "then he waits for the rest: no time to wait for")
	_hud.title("lost")
	await _run(0.1)
	t.check(not _hud._dead.visible, "a title has the place of this line")
	_hud._timers.erase(&"title")
	_world.modules.erase(&"zombies")
	zombies.free()
	_hud._dead_from = {}
	await _run(0.1)
	t.check(not _hud._dead.visible, "alive again")
	return true


func test_a_window_shows_its_keys() -> bool:
	await _start()
	var player := _world.player
	player.set_physics_process(false)      # it looks for a window itself
	var shown := func() -> int: return _hud._acts.get_child_count() if _hud._acts.visible else 0
	player.window = {"jump": true, "rest": true}
	_hud._show_window()
	t.equal(shown.call(), 2, "Space and the picture; no gun, so no sill")
	player.mounted = true
	_hud._show_window()
	t.equal(shown.call(), 5, "and V, which takes the gun off")
	player.mounted = false
	player.window = {}
	_hud._show_window()
	t.equal(shown.call(), 0, "no window, no keys")
	player.set_physics_process(true)
	return true


func test_the_crowd_needs_three() -> bool:
	t.equal(WorldMap.crowd_points(PackedVector2Array([Vector2.ZERO, Vector2(30, 0)])).size(), 0, "two are no crowd")
	t.equal(WorldMap.crowd_points(PackedVector2Array([Vector2.ZERO, Vector2(50, 0), Vector2(-50, 0), Vector2(400, 0)])).size(), 3, "three round one, and nobody far")
	return true


## Each frame of an icon lies in the atlas, is not empty, has no half transparent px, and does not touch its own edge on all sides (then it would be cut).
func test_the_frames_of_the_icons_are_whole() -> bool:
	var colours := {}
	var faults: Array[String] = []
	for name: String in Glyphs._icons:
		var row := Glyphs.info(name)
		if not Rect2i(Vector2i.ZERO, Glyphs._atlas.get_size()).encloses(Rect2i(int(row.at[0]), int(row.at[1]), (int(row.size[0]) + 1) * Glyphs.frames(name) - 1, int(row.size[1]))) or Glyphs.rest(name) >= Glyphs.frames(name):
			faults.append("%s: its place" % name)
			continue
		for i in Glyphs.frames(name):
			var image := Glyphs.picture(name, i)
			var full := 0
			for y in image.get_height():
				for x in image.get_width():
					var c := image.get_pixel(x, y)
					full += int(c.a == 1.0)
					if c.a > 0.0 and c.a < 1.0:
						faults.append("%s %d: a half transparent px" % [name, i])
					elif c.a == 1.0 and not name.get_slice(".", 0) in ["plate", "ink", "sign"]:
						colours[c.to_rgba32()] = true
			if full < 20 or full == image.get_width() * image.get_height():
				faults.append("%s %d: %d px" % [name, i, full])
	t.equal(faults, [], "whole frames")
	t.check(colours.size() <= 48, "one palette: %d colours" % colours.size())
	return true


## The game makes the picture of a gun with modules itself: whole px, the colours of the icons, a dark line round it, and nothing cut.
func test_a_gun_gets_the_pixels_of_the_icons() -> bool:
	var raw := Image.create_empty(GunIcons.SIZE.x, GunIcons.SIZE.y, false, Image.FORMAT_RGBA8)
	raw.fill_rect(Rect2i(80, 80, 200, 60), Color(0.42, 0.31, 0.22))
	raw.fill_rect(Rect2i(280, 100, 120, 20), Color(0.3, 0.3, 0.34))
	var image := GunIcons.pixels(raw)
	t.equal(image.get_size(), GunIcons.REAL, "its size")
	t.equal([image.get_pixel(19, 25), image.get_pixel(18, 25).a], [GunIcons.outline, 0.0], "one px of outline")
	t.check(image.get_pixel(30, 25) in Glyphs._palette and image.get_pixel(80, 27) in Glyphs._palette, "colours of the palette")
	for w in Arsenal.guns.size():
		t.check(Glyphs.SQUARE.has(w) or Glyphs.has("gun.%d" % Glyphs.drawn(w)), "a picture of %s" % Arsenal.guns[w].id)
	return true


func test_an_icon_moves_and_rests() -> bool:
	t.equal([Glyphs.frame_at("run", 0, 0), Glyphs.frame_at("run", 100, 0), Glyphs.frame_at("run", 8 * 1000 / 12 + 10, 0)], [0, 1, 0], "a loop has the clock of all")
	t.equal([Glyphs.frame_at("jump", 5000, 0), Glyphs.frame_at("jump", 5000, 200), Glyphs.frame_at("jump", 5000, 9000)], [0, 2, Glyphs.rest("jump")], "once, then it rests")
	var was: bool = Options.opts.still
	var n := Glyphs.icon("run")
	(t as SceneTree).root.add_child(n)
	Options.opts.still = true
	var seen := {}
	for i in 30:
		n._process(0.0)
		seen[n._frame] = true
		OS.delay_msec(10)
	t.equal(seen.keys(), [Glyphs.rest("run")], "less motion: it stands still")
	Options.opts.still = false
	for i in 30:
		n._process(0.0)
		seen[n._frame] = true
		OS.delay_msec(10)
	t.check(seen.size() >= 3, "it moves")
	Options.opts.still = was
	n.free()
	return true


## The next tests build the same site at the same place: this one must go.
func test_the_world_can_be_closed() -> bool:
	await _start()
	_world.queue_free()
	await (t as SceneTree).process_frame
	t.check(not is_instance_valid(_world), "closed")
	return true
