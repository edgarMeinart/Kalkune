extends SceneTree
## The professions with real keys on a server of this computer (tools/jobs_play.mjs starts it): `-- join=Anna` looks how a friend works, then takes each profession and uses its tool. It
## writes what it sees as lines `play: {…}` and its pictures into `out=<directory>`.

var _opt := {}
var _net: Node
var _world: Node
var _jobs: Node
var _name := ""
var _busy := false
var _heard := {}                 ## event -> how often
var _last := {}                  ## event -> the last one


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		_opt[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	_name = _opt.get("join", "")
	change_scene_to_file("res://main.tscn")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	process_frame.connect(_frame)


func _say(what: Dictionary) -> void:
	print("play: " + JSON.stringify(what, "", false))


func _frame() -> void:
	if _net == null:
		var world: Variant = current_scene.get("world") if current_scene else null
		if world == null or world.module(&"net") == null:
			return
		_world = world
		_net = _world.module(&"net")
		_net.event.connect(func(ev: Dictionary) -> void:
			_heard[ev.t] = int(_heard.get(ev.t, 0)) + 1
			_last[ev.t] = ev)
	if _busy or _net.my_id == 0 or not _net.alive or _world.module(&"jobs") == null or _world.module(&"hud") == null or not _world.module(&"weapons").alive:
		return
	_busy = true
	_jobs = _world.module(&"jobs")
	_say({"welcome": _net.my_id, "jobs": not _jobs.rules.is_empty()})
	_say({"join": {"v": _net.PROTO, "n": _net.part_counts(_world.meta, _world.kv).map(func(n: Variant) -> int: return int(n))}})
	_act()


func _list(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _shot(title: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s-%s.jpg" % [_opt.out, _name.to_lower(), title], 0.9)


func _key(action: StringName, down: bool) -> void:
	var event := InputMap.action_get_events(action)[0].duplicate() as InputEventKey
	event.pressed = down
	Input.parse_input_event(event)


func _press(action: StringName) -> void:
	await _hold(action, 0.08)


func _hold(action: StringName, s: float) -> void:
	_key(action, true)
	await _wait(s)
	_key(action, false)


## He stands at `at` and looks at `to`.
func _stand(at: Vector3, to: Vector3) -> void:
	var player: Node = _world.player
	var way := to - (at + Vector3.UP * 1.6)
	player.place(at, atan2(-way.x, -way.z))
	player.pitch = atan2(way.y, Vector2(way.x, way.z).length())


func _ground(x: float, z: float) -> Vector3:
	var y: float = _world.module(&"territory").ground(x, z)
	var hit: Dictionary = _world.ray(Vector3(x, (0.0 if is_nan(y) else y) + 3.0, z), Vector3(x, -40, z), 1)
	return hit.position if hit else Vector3(x, 0.0 if is_nan(y) else y, z)


## Waits for the land round (x, z).
func _go(x: float, z: float) -> Vector3:
	_world.player.place(Vector3(x, 3.0, z), 0.0)
	for i in 200:
		await _wait(0.1)
		if _world.module(&"territory").ready_at(x, z):
			break
	await _wait(1.0)
	return _ground(x, z)


func _take(job: String, spec: String) -> void:
	var shop: Object = _world.module(&"people").shops.list[0]
	var at := await _go(shop.at.origin.x + 3.0, shop.at.origin.z + 3.0)
	_stand(at + Vector3.UP * 0.1, shop.at.origin)
	await _wait(0.6)
	var menu: Node = _world.module(&"menu")
	menu.open_over_game("book")
	await _wait(0.4)
	menu._book.open_job(job)
	menu._book.spec = spec
	menu._book.render()
	menu._book.stamp()
	await _wait(1.3)
	await _shot("book-" + job)
	menu.resume()
	await _wait(0.5)
	_say({"job": _jobs.job, "spec": _jobs.spec, "charges": _jobs.charges, "why": _last.get("notool", {}).get("why", "")})


func _act() -> void:
	_net.send({"t": "env", "hour": 13.0, "weather": 0})
	await _wait(3.0)
	var shop: Object = _world.module(&"people").shops.list[0]
	_say({"shop": _list(shop.at.origin + Vector3(2, 0, 2))})
	# a friend works before her
	var at := await _go(20.0, -30.0)
	var spot := _ground(at.x, at.z - 3.0)
	_stand(at, spot + Vector3.UP * 0.7)
	_say({"stage": {"at": _list(spot), "yaw": 2.6, "thing": _list(spot + Vector3(0.5, 0, 0.9))}})
	for job: String in ["feldsher", "poacher", "electrician", "walker"]:
		while _last.get("job", {}).get("job", [""])[0] != job:
			await _wait(0.1)
		await _wait(3.5)
		await _shot("wears-" + job)
		_say({"wears-" + job: true})
	while not _heard.has("toolwork"):
		await _wait(0.05)
	await _wait(0.6)
	await _shot("sees-work")
	while not _heard.has("jobput"):
		await _wait(0.05)
	await _wait(0.6)
	await _shot("sees-put")
	_say({"sawPut": _jobs.things.all.size(), "job": _jobs.job_of(_last.toolwork.id)})
	while not _heard.has("jobbang"):
		await _wait(0.01)
	await _wait(0.1)
	await _shot("sees-bang")
	await _wait(1.0)
	_say({"sawBang": _heard.jobbang})
	await _go(110.0, -30.0)              # his arrow lies over the sign of Home
	await _press(&"map")
	await _wait(2.0)
	await _shot("map")
	_say({"belief": _heard.get("belief", 0)})
	await _press(&"map")
	await _wait(1.0)
	_heard.clear()
	# the track walker on the road
	await _take("walker", "signalman")
	at = await _go(20.0, -30.0)
	_stand(at, at + Vector3(0, 0, -1.6))
	await _wait(1.0)
	_key(&"tool", true)
	await _wait(0.6)
	await _shot("walker-work")
	await _wait(0.8)
	_key(&"tool", false)
	await _wait(0.5)
	await _shot("walker-put")
	_say({"walker": _jobs.things.all.size(), "charges": _jobs.charges})
	_stand(at + Vector3(0, 0, 5), at + Vector3(0, 0, -1.6))
	await _wait(0.5)
	_key(&"detonate", true)
	await _wait(0.12)
	await _shot("walker-bang")
	_key(&"detonate", false)
	await _wait(0.6)
	_say({"bangs": _heard.get("jobbang", 0), "left": _jobs.things.all.size()})
	# his bottle is a tin
	_world.module(&"weapons")._nade = _world.module(&"weapons").grenades.BOTTLE
	_key(&"grenade", true)
	await _wait(1.2)
	await _shot("walker-tin")
	_key(&"grenade", false)
	for i in 120:
		if _heard.has("rattle"):
			break
		await _wait(0.1)
	_say({"rattles": _heard.get("rattle", 0)})
	# the electrician in the stair hall at night
	await _take("electrician", "line")
	_net.send({"t": "env", "hour": 21.5, "weather": 0})
	var lamps: Node = _world.module(&"lamps")
	var panel: Object = lamps.panels[0]
	for p: Object in lamps.panels:
		if lamps.circuit_lit(p.pos, 12.0, true):
			panel = p
			break
	await _wait(6.0)
	_stand(panel.pos + panel.normal * 1.3 - Vector3.UP * 1.5, panel.pos)
	await _wait(1.5)
	await _shot("electrician-before")
	var lit: bool = lamps.circuit_lit(panel.pos, 12.0, true)
	await _hold(&"tool", 2.4)
	await _wait(0.5)
	await _shot("electrician-after")
	_say({"electrician": [lit, lamps.circuit_lit(panel.pos, 12.0, true)], "charges": _jobs.charges, "why": _last.get("notool", {}).get("why", "")})
	await _press(&"device")
	await _wait(0.8)
	await _shot("electrician-red")
	await _press(&"device")
	_net.send({"t": "env", "hour": 13.0, "weather": 0})
	# a supply point gives the charges back after 90 s
	_stand(await _go(shop.at.origin.x + 3.0, shop.at.origin.z + 3.0), shop.at.origin)
	await _wait(75.0)
	_say({"charges": _jobs.charges, "back": _jobs.back.size()})
	# the poacher on held land: a resident comes at him and steps into the snare
	await _take("poacher", "tracker")
	var held := await _held_land()
	_stand(held, held + Vector3(0, 0, -1.4))
	await _wait(0.6)
	await _hold(&"tool", 1.4)
	await _wait(0.4)
	await _shot("poacher-snare")
	_say({"poacher": _jobs.things.all.size(), "charges": _jobs.charges, "why": _last.get("notool", {}).get("why", "")})
	_stand(held + Vector3(0, 0, 1.2), held + Vector3(0, 0.6, -10))
	for i in 60:
		if _heard.has("zheld"):
			break
		await _wait(0.5)
	await _wait(0.5)
	await _shot("poacher-held")
	_say({"held": _heard.get("zheld", 0), "hp": _world.module(&"weapons").hp})
	# the morgue orderly
	await _take("feldsher", "morgue")
	held = await _held_land()
	_stand(held, held + Vector3(0, 0, -1.4))
	await _wait(0.5)
	await _hold(&"tool", 1.4)
	await _wait(0.4)
	_say({"feldsher": _jobs.things.all.size(), "charges": _jobs.charges, "why": _last.get("notool", {}).get("why", "")})
	_stand(held + Vector3(0, 0, 14), held)
	await _wait(9.0)
	await _shot("feldsher-bait")
	var guests := 0
	for id: int in _world.module(&"zombies").all:
		guests += int(_jobs.sight_of(id) < 1.0)
	_say({"guests": guests, "zombies": _world.module(&"zombies").all.size()})
	_say({"done": true})
	await _wait(2.0)
	quit()


## A place on the land of the dead with a resident 12 to 30 m away.
func _held_land() -> Vector3:
	var sectors: Node = _world.module(&"sectors")
	for id: String in sectors.rows:
		var row: Object = sectors.rows[id]
		if row.ours():
			continue
		var p: Vector2 = row.at()
		await _go(p.x + 60.0, p.y)
		await _wait(6.0)
		var zombies: Node = _world.module(&"zombies")
		for z: Object in zombies.all.values():
			if z.act >= 0:
				var feet := _ground(z.draw.x, z.draw.z + 7.0)
				if absf(feet.y - z.draw.y) < 1.5:
					return feet
	return _world.player.global_position
