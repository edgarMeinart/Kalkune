extends RefCounted
## The turrets: the models, the messages, the place, the eyes, the hands, the menu, the marks. `KINDS`, `RULES` and `COST` are data/turrets.json and
## data/prices.json of the server at the day of this test: the page reads them from `welcome`.

const Module := preload("res://turrets/turrets.gd")
const Works := preload("res://works/works.gd")
const Map := preload("res://map/world_map.gd")
const LIMITS: Array[int] = [9000, 2500, 700]

const RULES := {"owned": 3, "world": 2, "sector": 4, "apart": 3, "spare": 2, "put_r": 4, "hand_r": 2.5, "build_s": 4, "free_r": 0.7, "safe_r": 25, "zombie_r": 6, "fill_s": 3, "repair_s": 6,
	"turn_s": 1, "take_s": 2, "height": 1.3, "same": 2, "least": 0.8, "line": 0.6, "smoke": 4.6, "bank": 15}
const KINDS := [
	{"id": "broom", "for_sale": true, "health": 500, "box": 40, "range": 14, "least": 0, "arc": 140, "turn": 160, "burst": 1, "burst_s": 0, "pellets": 8, "first": false},
	{"id": "mg", "for_sale": true, "health": 400, "box": 150, "range": 45, "least": 0, "arc": 120, "turn": 90, "burst": 6, "burst_s": 0.5, "pellets": 1, "first": false},
	{"id": "marksman", "for_sale": true, "health": 300, "box": 40, "range": 90, "least": 10, "arc": 70, "turn": 40, "burst": 1, "burst_s": 0, "pellets": 1, "first": true}]
const COST := {"repair": 0.5, "wreck": 0.4, "kinds": [{"id": "broom", "item": "tur_sg", "price": 1200, "round": 4}, {"id": "mg", "item": "tur_mg", "price": 2400, "round": 0.3}, {"id": "marksman", "item": "tur_mk", "price": 3200, "round": 6}]}

var t: Object

var _room: SubViewport
var _world: World
var _turrets: Module
var _net: Server
var _dead: Dead

class Server:
	extends Node
	signal event(ev: Dictionary)
	signal closed(reason: String)
	var mode := "play"
	var alive := true
	var seated := false
	var signed := false
	var my_id := 3
	var time := 100.0
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

	func server_time() -> float:
		return time

	func of(title: String) -> Array[Dictionary]:
		return sent.filter(func(e: Dictionary) -> bool: return e.t == title)

class Fake:
	extends Node
	var shops := {"list": []}
	var st := "free"
	var stage := {}
	var breach: Array = []
	const FIGHTS: Array[String] = ["assault", "contested", "threatened"]

	func shop_open() -> bool:
		return false

	func ours() -> bool:
		return st != "held" and st != "contested"

	func at() -> Vector2:
		return Vector2(14, -23)        # the strongpoint of Home

	func sector_at(_at: Vector3) -> String:
		return "manor"

	func row(_title: String) -> Variant:
		return self

class Head:
	extends RefCounted
	signal says(event: Dictionary)

class Dead:
	extends Node
	var brain := Head.new()
	var all: Dictionary[int, Zombie] = {}

	func put(id: int, k: int, at: Vector3) -> Zombie:
		var z := Zombie.new({"id": id, "k": k, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0.0, "hp": 100, "max": 100, "own": 3, "how": 0})
		z.mode = ZombieKinds.Mode.WALK
		all[id] = z
		return z


func _open() -> void:
	_room = SubViewport.new()
	_room.own_world_3d = true
	(t as SceneTree).root.add_child(_room)
	_world = World.new()
	_room.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	player.set_physics_process(false)
	player.set_process(false)
	player.active = true
	player.position = Vector3(-60, 0, 2.0)
	player.camera.position = Vector3(0, 1.62, 0)
	_solid(Vector3(200, 1, 200), Vector3(0, -0.5, 0))
	_net = _module(&"net", Server.new())
	var works := _module(&"works", Works.new())
	works.setup(_world)
	works.builder.set_process(false)
	_dead = _module(&"zombies", Dead.new())
	_turrets = _module(&"turrets", Module.new())
	_turrets.setup(_world)
	_turrets.set_process(false)
	_turrets.set_physics_process(false)
	await _steps(2)


func _module(title: StringName, node: Node) -> Node:
	node.name = title
	_world.modules[title] = node
	_world.add_child(node)
	return node


func _solid(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	_world.add_child(body)
	return body


func _steps(n: int) -> void:
	for i in n:
		await (t as SceneTree).physics_frame
	await (t as SceneTree).process_frame


func _close() -> void:
	Shops.set_turrets([], 0)
	_room.free()
	await (t as SceneTree).process_frame


static func _row(id: int, k: int, x: float, z: float, more := {}) -> Dictionary:
	return {"id": id, "k": k, "own": "Anna", "me": true, "name": "", "p": [x, 0.0, z], "yaw": 0.0, "aim": 0.0, "hp": KINDS[k].health, "n": KINDS[k].box, "box": 0, "heat": 0, "mode": "zombies", "st": "scan", "kills": 0}.merged(more, true)


func _hello(rows: Array) -> void:
	_net.event.emit({"t": "welcome", "id": 3, "turrets": rows, "turretkinds": {"rules": RULES, "kinds": KINDS}, "prices": {"walls": WorksLayout.WALLS, "turrets": COST}})


## The frames of `s` seconds.
func _run(s: float, dt := 1.0 / 60.0) -> void:
	for i in roundi(s / dt):
		_net.time += dt
		_turrets._process(dt)


# ---------------------------------------------------------------- the models

static func _triangles(node: Node) -> int:
	var n := 0
	for m: MeshInstance3D in [node] + node.find_children("*", "MeshInstance3D", true, false):
		n += m.mesh.surface_get_array_index_len(0) / 3
	return n


func _models() -> TurretModels:
	var world := World.new()
	var out: TurretModels = await TurretModels.open(world)
	world.free()
	return out


func test_the_parts_have_their_names_and_their_triangles() -> bool:
	var models := await _models()
	t.check(models != null, "turrets.glb opens (tools/models.mjs native)")
	for gun in TurretModels.GUNS:
		var levels := [["tur_base", "tur_head", "tur_pitch", "tur_lamp", "tur_gun_" + gun], ["tur_base_1", "tur_head_1", "tur_pitch_1", "tur_lamp", "tur_gun_" + gun + "_1"], ["far_base", "far_" + gun]]
		for i in 3:
			var n := 0
			for title: String in levels[i]:
				var node := models.part(title)
				n += _triangles(node)
				node.free()
			t.check(n <= LIMITS[i], "%s, level %d: %d triangles, at most %d" % [gun, i, n, LIMITS[i]])
	return true


func test_the_muzzle_is_130_cm_over_the_ground() -> bool:
	var models := await _models()
	for k in 3:
		var body := TurretBody.new(models, k)
		(t as SceneTree).root.add_child(body)
		t.check(absf(body.muzzle().y - 1.30) < 0.02, "kind %d: the muzzle is at %.3f m" % [k, body.muzzle().y])
		t.check(body.muzzle().z < -0.3, "kind %d: it looks to −z" % k)
		for role: String in ["muzzle", "case", "laser", "label"]:
			t.check(body._marks.has(role), "kind %d has the place `%s`" % [k, role])
		body.free()
	return true


## A Mac keeps few render pipelines: all of a turret has the shader and the vertex form of a gun, its plan those of the outline of a wall.
func test_a_turret_needs_no_pipeline_of_its_own() -> bool:
	var guns := GunModels.new()
	guns.add_file("arsenal", await Files.fetch("models/arsenal.glb", Files.FLAT))
	var whole := guns.model("w_pkp")
	var gun := GunModels.part(whole, "body") as MeshInstance3D
	var form := (gun.mesh as ArrayMesh).surface_get_format(0)
	var models := await _models()
	var body := TurretBody.new(models, 1)
	(t as SceneTree).root.add_child(body)
	body._make_loose()
	body.paint("Anna")
	for node: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		t.equal((node.mesh as ArrayMesh).surface_get_format(0), form, "%s has the vertex form of a gun" % node.name)
		t.equal((node.get_surface_override_material(0) as ShaderMaterial).shader.code, (gun.get_surface_override_material(0) as ShaderMaterial).shader.code, "%s has its shader" % node.name)
	body.free()
	var outline := WorksOutline.new()
	outline.shape(WorksLayout.WALLS.kinds[0], Transform3D.IDENTITY, PackedFloat32Array([0, 0, 0, 0, 0, 0, 0]))
	t.equal(TurretPlan._pale(models.corners(1)).surface_get_format(0), (outline.mesh as ArrayMesh).surface_get_format(0), "the pale picture has the vertex form of an outline")
	outline.free()
	whole.free()
	return true


# ---------------------------------------------------------------- the messages

func test_a_server_without_turrets_hears_nothing() -> bool:
	await _open()
	_net.event.emit({"t": "welcome", "id": 3, "prices": {"walls": WorksLayout.WALLS}, "works": []})
	_net.event.emit({"t": "turret", "list": [_row(59000, 1, -60, 0)]})
	_run(3.0)
	_turrets._physics_process(0.1)
	t.equal([_turrets.on, _turrets.all.size(), _net.sent.size()], [false, 0, 0], "no turret, no event")
	t.equal(_turrets.usable(Vector3(-60, 1.6, 2), Vector3(-60, 1, 0)), {}, "the use key has nothing")
	t.equal(Shops.turret_goods(), [] as Array[String], "the dealer has none")
	var builder: WorksBuilder = _world.module(&"works").builder
	builder.open()
	t.equal([builder.mode, builder.wheel.count()], [WorksBuilder.WHEEL, 5], "the wheel has only the walls")
	builder.end(true)
	await _close()
	return true


func test_the_rows_of_the_server() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0), _row(59001, 0, -50, 0, {"me": false, "own": "Janis"})])
	t.equal([_turrets.on, _turrets.all.size()], [true, 2], "two turrets")
	_run(1.1)
	var keep := _net.of("turkeep")
	t.check(keep.size() in [1, 2] and keep[0].l == [59000, 59001], "it says at which turrets it has the ground: %s" % [keep])
	_net.event.emit({"t": "turs", "l": [[59000, 250, 12, 1, 40, 7, "scan"]]})
	var a: Turret = _turrets.all[59000]
	t.equal([a.hp, a.n, a.box, a.kills], [250.0, 12, 1, 7], "new numbers")
	t.equal(a.bill(COST), {"fill": 42, "spare": 45, "fix": 75, "wreck": 960}, "the prices; a round can cost a part of a lat")
	_net.event.emit({"t": "turown", "l": [[59000, 3], [59001, 9]]})
	_net.event.emit({"t": "turaim", "g": 59000, "z": 5})
	t.equal([a.keeper, a.target], [3, 5], "the keeper and the target")
	_net.event.emit({"t": "turs", "l": [[59000, 0, 0, 0, 0, 7, "wreck"]]})
	t.equal([a.wreck(), a.target, _turrets.prey(59000)], [true, 0, null], "a wreck hunts nobody, and nobody hunts it")
	t.check(_turrets.prey(59001) != null and _turrets.prey(59001).thing, "the other one can be hunted")
	_net.event.emit({"t": "turgone", "g": 59000, "why": "lost"})
	t.equal(_turrets.all.keys(), [59001], "one is gone")
	_net.event.emit({"t": "turshot", "g": 59001, "id": 9, "h": [1, 0]})      # a later server: a burst at a player
	_run(0.5)
	_net.closed.emit("")
	t.equal([_turrets.on, _turrets.all.size()], [false, 0], "nothing stays after a lost link")
	await _close()
	return true


## A crater opened under it: the server sends the row again.
func test_a_turret_falls_with_the_ground() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0)])
	_net.event.emit({"t": "turret", "list": [_row(59000, 1, -60, 0, {"p": [-60, -1.2, 0]})]})
	_run(0.05)
	var body: TurretBody = _turrets.all[59000].body
	t.check(body.position.y > -1.2, "it is on its way: %.2f" % body.position.y)
	_run(1.0)
	t.check(absf(body.position.y + 1.2) < 0.01, "it stands in the hole: %.2f" % body.position.y)
	await _close()
	return true


# ---------------------------------------------------------------- the motion

func test_the_head_looks_round_and_turns_to_its_target() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0), _row(59002, 1, -40, 0, {"mode": "off", "st": "off"})])
	await _wait_models()
	var a: Turret = _turrets.all[59000]
	var most := 0.0
	var fastest := 0.0
	for i in 60 * 9:
		_run(1.0 / 60.0)
		most = maxf(most, absf(wrapf(a.body.turn, -PI, PI)))
		fastest = maxf(fastest, absf(a.body.speed))
	t.check(most > deg_to_rad(50) and most < deg_to_rad(63), "it looks to both sides: %.0f degrees" % rad_to_deg(most))
	t.check(fastest <= deg_to_rad(90) + 0.01, "never faster than its motor")
	t.check(absf(_turrets.all[59002].body.turn) < 0.01, "one that is off stands still")
	# two pages at the same time of the server show the same
	t.equal(TurretBody.sweep(a, 1234.5), TurretBody.sweep(a, 1234.5 + 8.0), "the sweep hangs on the clock of the server")
	var z := _dead.put(5, 0, Vector3(-52, 0, -8))
	_net.event.emit({"t": "turaim", "g": 59000, "z": 5})
	_run(2.0)
	var want := atan2(-8.0, 8.0)
	t.check(absf(wrapf(a.body.turn - want, -PI, PI)) < 0.03, "it looks at the zombie: %.2f, not %.2f" % [a.body.turn, want])
	t.check(a.body.lit > 0.0, "the lamp stays on")
	z.draw = Vector3(-60, 0, -3)
	_run(2.0)
	t.check(a.body.pitch < -0.02, "near ones are below: %.2f" % a.body.pitch)
	for row: Array in [["hot", -15.0], ["empty", -25.0]]:
		_net.event.emit({"t": "turs", "l": [[59000, 400, 0, 0, 0, 0, row[0]]]})
		_run(1.5)
		t.check(absf(rad_to_deg(a.body.pitch) - row[1]) < 1.0, "%s: the muzzle hangs by %.0f degrees" % [row[0], rad_to_deg(a.body.pitch)])
	await _close()
	return true


## Without colours: how often the lamp changes in 4 s tells the states apart.
func test_each_state_has_its_own_rhythm() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0)])
	await _wait_models()
	var a: Turret = _turrets.all[59000]
	var seen: Array[int] = []
	for st: String in ["scan", "hot", "empty", "off"]:
		a.st = StringName(st)
		var changes := 0
		var was := -1.0
		var until := Time.get_ticks_msec() + 3700
		while Time.get_ticks_msec() < until:
			_run(1.0 / 60.0)
			changes += int(was >= 0.0 and a.body.lit != was)
			was = a.body.lit
			OS.delay_msec(12)
		seen.append(changes)
	t.check(seen[1] > 20 and seen[2] in range(6, 11) and seen[0] in range(2, 6) and seen[3] == 0, "changes of the lamp for scan, hot, empty, off: %s" % [seen])
	await _close()
	return true


func _wait_models() -> void:
	for i in 200:
		if _turrets.models:
			return
		await (t as SceneTree).process_frame


func test_the_legs_fold_out_and_a_wreck_falls() -> bool:
	await _open()
	_hello([])
	_net.event.emit({"t": "turret", "list": [_row(59000, 0, -60, 0, {"st": "building"})]})
	await _wait_models()
	var a: Turret = _turrets.all[59000]
	_run(0.2)
	t.check(a.body._apart and absf(a.body._legs[0].rotation.x) > 0.4, "the legs lie at the tube")
	_run(3.9)
	t.check(absf(a.body._legs[0].rotation.x) < 0.1, "the legs are out")
	_net.event.emit({"t": "turs", "l": [[59000, 500, 40, 0, 0, 0, "scan"]]})
	_run(0.5)
	t.check(not a.body._apart, "the whole of it is few draw calls again")
	t.check(a.body.solid.collision_layer == Site.LAYER_WORLD, "it is solid")
	_net.event.emit({"t": "turs", "l": [[59000, 0, 0, 0, 0, 0, "wreck"]]})
	_run(1.5)
	t.check(a.body._apart and a.body.basis.y.y < 0.96, "it leans")
	t.equal(a.body.solid.collision_layer, 0, "nobody bumps into a wreck")
	_net.event.emit({"t": "turs", "l": [[59000, 250, 0, 0, 0, 0, "empty"]]})
	_run(2.5)
	t.check(a.body.basis.y.y > 0.999 and not a.body._apart, "after the repair it stands")
	await _close()
	return true


# ---------------------------------------------------------------- the eyes

func test_a_wall_hides_a_zombie() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0)])
	_net.event.emit({"t": "turown", "l": [[59000, 3]]})
	_dead.put(5, 0, Vector3(-60, 0, -15))
	var wall := _solid(Vector3(6, 3, 0.3), Vector3(-60, 1.5, -8))
	await _steps(2)
	_turrets._physics_process(0.3)
	t.equal(_net.of("turfire").size(), 0, "a wall is between them")
	wall.position.y = -20
	await _steps(2)
	_turrets._physics_process(0.3)
	t.equal(_net.of("turfire"), [{"t": "turfire", "g": 59000, "z": 5}] as Array[Dictionary], "in the open it sees it")
	_turrets._physics_process(0.05)
	t.equal(_net.of("turfire").size(), 1, "5 looks in a second")
	# a low wall hides the chest but not the head
	wall.position.y = -0.35
	await _steps(2)
	_turrets._physics_process(0.3)
	t.equal(_net.of("turfire").size(), 2, "the head is over a wall of 1.15 m")
	# another page sees for it
	_net.event.emit({"t": "turown", "l": [[59000, 9]]})
	_turrets._physics_process(0.3)
	t.equal(_net.of("turfire").size(), 2, "it is not the keeper")
	await _close()
	return true


func test_the_choice_of_a_target() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0), _row(59001, 1, -70, 0), _row(59002, 1, -50, 0), _row(59003, 2, -60, 20)])
	var a: Turret = _turrets.all[59000]
	var eyes := _turrets.eyes
	var walker := _dead.put(1, 0, Vector3(-60, 0, -10))
	var runner := _dead.put(2, 1, Vector3(-60, 0, -20))
	for z: Zombie in [walker, runner]:
		z.pace = 1.0
	await _steps(2)
	var fast := float(runner.kind.speed) > 2.0 * float(walker.kind.speed)
	t.check(fast, "kind 1 is a runner")
	t.equal(eyes.look(a, _turrets.all), runner, "a runner at 20 m before a walker at 10 m")
	for row: Array in [[59001, 2], [59002, 2]]:
		_turrets.all[row[0]].target = row[1]
	t.equal(eyes.look(a, _turrets.all), walker, "two others have the runner")
	runner.mode = ZombieKinds.Mode.DEAD
	walker.draw = Vector3(-60, 0, 10)
	t.equal(eyes.look(a, _turrets.all), null, "one plays dead, one is behind it")
	walker.draw = Vector3(-60, 0, -44.8)
	t.equal(eyes.look(a, _turrets.all), null, "at the end of its range the page is silent: the server counts faults")
	walker.draw = Vector3(-60, 0, -20)
	t.equal(eyes.look(a, _turrets.all), walker, "in range")
	# the player stands in the line
	_world.player.position = Vector3(-60, 0, -5)
	t.equal(eyes.look(a, _turrets.all), null, "a friend is in the line")
	eyes._clock += 1.5
	eyes.look(a, _turrets.all)
	t.check(eyes._shun.has(59000), "after 1 s it takes another target")
	_world.player.position = Vector3(-60, 0, 2)
	eyes._clock += 3.0
	t.equal(eyes.look(a, _turrets.all), walker, "the line is free")
	var mk: Turret = _turrets.all[59003]
	walker.draw = Vector3(-60, 0, 14)
	t.equal(eyes.look(mk, _turrets.all), null, "the marksman does not see what is nearer than 10 m")
	await _close()
	return true


func test_a_burst_is_seen_once() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0), _row(59001, 0, -50, 0)])
	_dead.put(5, 0, Vector3(-60, 0, -15))
	_net.event.emit({"t": "turshot", "g": 59000, "z": 5, "h": [1, 0, 2, 0, 1, 1]})
	t.equal(_turrets.all[59000].n, 144, "6 rounds are gone")
	_run(0.1)
	t.check(_turrets.fire.fired in [1, 2], "they go out one after the other: %d" % _turrets.fire.fired)
	_run(0.6)
	t.equal(_turrets.fire.fired, 6, "the whole burst")
	_net.event.emit({"t": "turshot", "g": 59001, "z": 5, "h": [1, 0, 0, 0, 1, 1, 0, 0]})
	t.equal(_turrets.all[59001].n, 39, "8 pellets are one shell")
	_dead.all.clear()      # the target died before the picture
	_run(0.2)
	t.equal(_turrets.fire.fired, 14, "a burst without its zombie")
	await _close()
	return true


# ---------------------------------------------------------------- the place

func test_the_place_and_its_reasons() -> bool:
	await _open()
	_hello([])
	_net.event.emit({"t": "turstock", "list": [[1, 150, 0, 400]]})
	var plan := _turrets.plan
	var feet := _world.player.position
	plan.begin(1)
	plan.pose = Transform3D(Basis.IDENTITY, Vector3(-60, 0, 0))
	await _steps(2)
	t.equal(plan.check(feet), &"", "a good place")
	plan.k = 0
	t.equal(plan.check(feet), &"stock", "no Broom in the stock")
	plan.k = 1
	plan.pose.origin = Vector3(-60, 0, -3)
	t.equal(plan.check(feet), &"far", "5 m away")
	plan.pose.origin = Vector3(-60, 0, 0)
	_dead.put(5, 0, Vector3(-60, 0, -5))
	t.equal(plan.check(feet), &"zombie", "a zombie at 5 m")
	_dead.all.clear()
	var box := _solid(Vector3(1, 1, 1), Vector3(-59.0, 0.5, 0.0))
	await _steps(2)
	t.equal(plan.check(feet), &"ground", "a thing beside it")
	box.position = Vector3(-60, 2.6, 0)
	await _steps(2)
	t.equal(plan.check(feet), &"roof", "a roof over it")
	box.queue_free()
	var ramp := _solid(Vector3(8, 0.2, 8), Vector3(-60, 0.0, 0))
	ramp.rotation.x = deg_to_rad(16)
	await _steps(2)
	plan.pose.origin.y = WorksGround.land(_world, plan.pose.origin)[0]
	t.equal(plan.check(feet), &"steep", "16 degrees")
	ramp.rotation.x = deg_to_rad(8)
	await _steps(2)
	plan.pose.origin.y = WorksGround.land(_world, plan.pose.origin)[0]
	t.equal(plan.check(feet), &"", "8 degrees")
	ramp.queue_free()
	await _steps(2)
	plan.pose.origin.y = 0.0
	_net.event.emit({"t": "turret", "list": [_row(59000, 1, -62, 0)]})
	await _steps(2)
	t.equal(plan.check(feet), &"near", "another turret at 2 m")
	_net.event.emit({"t": "turret", "list": [_row(59001, 1, -80, 0)]})
	t.equal(plan.check(feet), &"limit", "two in the world")
	for why: String in ["far", "stock", "wait", "held", "limit", "sector", "near", "safe", "ground", "owner", "hit", "mode", "full", "money", "wreck", "door"]:      # README of the server
		t.check(I18n.has("turret.why." + why), "a text for the reason `%s`" % why)
	await _close()
	return true


class Roads:
	extends Node
	var meta := {"roads": [{"cls": "street", "w": 5.5, "pts": [-700, 0, -500, 0]}, {"cls": "path", "w": 1.5, "pts": [-700, 100, -500, 100]}]}


func test_no_turret_on_a_road() -> bool:
	await _open()
	_world.modules[&"territory"] = Roads.new()
	t.check(TurretPlan.on_road(_world, Vector3(-60, 0, 3.0)), "at the edge of a street")
	t.check(not TurretPlan.on_road(_world, Vector3(-60, 0, 4.0)), "beside it")
	t.check(not TurretPlan.on_road(_world, Vector3(-60, 0, 10.0)), "a path is no road")
	_world.modules[&"territory"].free()
	_world.modules.erase(&"territory")
	await _close()
	return true


func test_the_fan_ends_at_a_wall() -> bool:
	await _open()
	_hello([])
	_net.event.emit({"t": "turstock", "list": [[1, 150, 0, 400]]})
	_solid(Vector3(60, 3, 0.4), Vector3(-60, 1.5, -10))
	var low := _solid(Vector3(60, 1.1, 0.4), Vector3(-60, 0.55, -5))
	await _steps(2)
	var plan := _turrets.plan
	plan.begin(1)
	plan.visible = true
	plan.pose = Transform3D(Basis.IDENTITY, Vector3(-60, 0, 0))
	plan._fresh = plan.pose
	plan._next = 0
	for i in 5:
		plan._physics_process(0.016)
		t.check(plan.rays <= TurretPlan.EACH, "at most %d rays in a step" % TurretPlan.EACH)
	t.equal(plan._next, TurretPlan.RAYS, "the fan is complete")
	t.check(absf(plan.reach[TurretPlan.RAYS / 2] - 9.8) < 0.1, "the ray over a wall of 1.1 m ends at the high one: %.1f m" % plan.reach[TurretPlan.RAYS / 2])
	low.scale.y = 1.4
	low.position.y = 0.77
	await _steps(2)
	plan._next = 0
	for i in 5:
		plan._physics_process(0.016)
	t.check(absf(plan.reach[TurretPlan.RAYS / 2] - 4.8) < 0.1, "a wall of 1.5 m stops it: %.1f m" % plan.reach[TurretPlan.RAYS / 2])
	await _close()
	return true


func _key(action: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func test_a_player_places_one_with_his_keys() -> bool:
	await _open()
	_hello([])
	_net.event.emit({"t": "turstock", "list": [[1, 150, 0, 400]]})
	var builder: WorksBuilder = _world.module(&"works").builder
	_world.player.camera.rotation.x = -0.7
	builder._unhandled_input(_key(&"build"))
	t.equal([builder.mode, builder.wheel.count()], [WorksBuilder.WHEEL, 8], "the wheel has the walls and the turrets")
	builder.choose(5)
	t.equal(builder.mode, WorksBuilder.WHEEL, "no Broom in the stock: the wheel stays")
	var seven := InputEventKey.new()
	seven.physical_keycode = KEY_7
	seven.pressed = true
	builder._unhandled_input(seven)
	t.equal([builder.mode, builder.thing, _turrets.plan.k], [WorksBuilder.PLACE, _turrets.plan, 1], "the key 7 takes the machine gun")
	await _steps(2)
	builder._move_outline(0.2)
	t.equal(builder.why, &"", "a good place in front of him")
	t.check(_turrets.plan.visible and not builder.outline.visible, "the pale turret, not the outline of a wall")
	var yaw := builder.pose.basis.get_euler().y
	builder._unhandled_input(_key(&"previous_weapon"))
	builder._move_outline(0.2)
	t.check(absf(wrapf(builder.pose.basis.get_euler().y - yaw, -PI, PI) - PI / 12.0) < 0.001, "the wheel of the mouse turns it")
	builder._unhandled_input(_key(&"fire"))
	builder._unhandled_input(_key(&"fire"))
	var put := _net.of("turput")
	t.equal([put.size(), put[0].k], [1, 1], "one event for two clicks")
	_net.event.emit({"t": "noturret", "why": "near"})
	builder.look()
	t.equal([builder.why, builder.mode], [&"near", WorksBuilder.PLACE], "the reason of the server at the plan")
	builder._refused = &""
	builder._again = 0.0
	builder._unhandled_input(_key(&"fire"))
	_net.event.emit({"t": "turstock", "list": []})
	_net.event.emit({"t": "turret", "list": [_row(59000, 1, put[0].p[0], put[0].p[2], {"st": "building"})]})
	t.equal([builder.mode, _turrets._built], [WorksBuilder.OFF, 59000], "he builds it")
	_run(4.0)
	_net.event.emit({"t": "turs", "l": [[59000, 400, 150, 0, 0, 0, "scan"]]})
	t.equal(_turrets._built, 0, "it stands")
	await _close()
	return true


# ---------------------------------------------------------------- the hands, the menu

func test_the_held_key_fills_it() -> bool:
	await _open()
	_hello([_row(59000, 0, -60, 0.6, {"n": 12, "hp": 315})])
	var player := _world.player
	var from := player.camera.global_position
	var to := Vector3(-60, 0.9, 0.6)
	var found := _turrets.usable(from, from + from.direction_to(to) * Player.REACH)
	t.check(found.has("use"), "it is in reach")
	t.check(found.text.contains("12/40") and found.text.contains("63 %") and found.text.contains(Shops.price(112 + 93)), "the line at the key: %s" % found.text)
	_net.sent.clear()
	player.keys[&"use"] = true
	found.use.call()
	t.equal(_net.of("turhand"), [{"t": "turhand", "g": 59000, "on": true}] as Array[Dictionary], "the hands begin at once")
	_run(2.9)
	t.equal(_net.of("turuse").size(), 0, "not before 3 s")
	_run(0.3)
	t.equal(_net.of("turuse"), [{"t": "turuse", "g": 59000, "fill": true, "fix": true}] as Array[Dictionary], "after 3 s")
	_run(4.0)
	t.equal([_net.of("turuse").size(), _turrets.work], [1, {}], "once for a press")
	# he lets go
	_net.sent.clear()
	found.use.call()
	_run(1.0)
	player.keys[&"use"] = false
	_run(0.1)
	t.equal([_net.of("turuse").size(), _net.sent[-1]], [0, {"t": "turhand", "g": 59000, "on": false}], "the key is up: nothing happens")
	t.check(not _turrets.page.visible, "a long press opens no menu")
	# he goes away
	player.keys[&"use"] = true
	found.use.call()
	player.position.z = 5.0
	_run(0.1)
	t.equal(_turrets.work, {}, "4 m away the work ends")
	player.position.z = 2.0
	# a hit stops the clock of the server
	found.use.call()
	_net.event.emit({"t": "turhand", "id": 3, "g": 59000, "on": false})
	t.equal(_turrets.work, {}, "the server stopped his hands")
	# a short press
	found.use.call()
	player.keys[&"use"] = false
	_run(0.05)
	t.equal([_turrets.page.visible, _turrets.page.of], [true, 59000], "a short press opens the menu")
	_turrets.page.close()
	await _close()
	return true


func _find(title: String) -> Button:
	return _turrets.page.find_child(title, true, false) as Button


func test_the_menu() -> bool:
	var was := I18n.language
	await _open()
	_hello([_row(59000, 0, -60, 0.6, {"n": 12, "hp": 315}), _row(59001, 1, -60, 0.6, {"me": false, "own": "Janis", "n": 10}), _row(59002, 1, -60, 0.6, {"st": "wreck", "hp": 0, "n": 0})])
	var page := _turrets.page
	for language: String in ["en", "lv", "ru"]:
		I18n.language = language
		for id: int in [59000, 59001, 59002]:
			page.open(id)
			await _steps(1)
			var box: Vector2 = page._root.size
			t.check(box.x <= TurretPage.WIDE + 1.0 and box.y <= TurretPage.HIGH, "%s, turret %d: the menu is %s px" % [language, id, box])
			page.close()
	I18n.language = was
	page.open(59000)
	for title: String in ["fill", "fix", "mode_off", "name", "turn", "take", "close"]:
		var b := _find(title)
		t.check(b != null and not b.disabled and b.focus_mode == Control.FOCUS_ALL, "the button `%s` works, also with the keyboard" % title)
	t.check(_find("spare").disabled, "no money for a box here")
	_net.sent.clear()
	_find("fill").pressed.emit()
	_run(3.2)
	t.equal(_net.of("turuse"), [{"t": "turuse", "g": 59000, "fill": true}] as Array[Dictionary], "only the rounds")
	t.check(page.visible, "the menu stays")
	_find("mode_off").pressed.emit()
	t.equal(_net.sent[-1], {"t": "turset", "g": 59000, "mode": "off"}, "off")
	_find("name").pressed.emit()
	page._name.text = "  Vecmāmiņa "
	page._keep_name()
	t.equal(_net.sent[-1], {"t": "turset", "g": 59000, "name": "Vecmāmiņa"}, "the name")
	page._process(0.0)
	_find("take").pressed.emit()
	_run(2.2)
	t.equal(_net.sent[-1], {"t": "turtake", "g": 59000}, "the pick up after 2 s")
	_net.event.emit({"t": "noturret", "why": "hit", "g": 59000})
	t.equal(page._note.text, I18n.text("turret.why.hit"), "the reason stands in the menu")
	_net.event.emit({"t": "turgone", "g": 59000, "why": "taken"})
	t.check(not page.visible, "it is gone: the menu closes")
	page.open(59001)
	t.check(_find("fill") != null and _find("name") == null and _find("take") == null and _find("mode_off").disabled, "a stranger fills it, and no more")
	page.close()
	# another direction
	_net.event.emit({"t": "turret", "list": [_row(59000, 1, -60, 0.6)]})
	page.open(59000)
	_find("turn").pressed.emit()
	var builder: WorksBuilder = _world.module(&"works").builder
	t.equal([page.visible, builder.mode, _turrets.plan.of], [false, WorksBuilder.PLACE, 59000], "the fan of the turret that stands")
	builder._unhandled_input(_key(&"previous_weapon"))
	builder._move_outline(0.2)
	builder._unhandled_input(_key(&"fire"))
	_run(1.2)
	t.equal(_net.of("turturn").size(), 1, "the turn after 1 s")
	t.check(absf(_net.of("turturn")[0].yaw - PI / 12.0) < 0.002, "by one step of the wheel")
	await _close()
	return true


# ---------------------------------------------------------------- the dealer, the map, the HUD

func test_the_dealer_sells_them() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0)])
	t.equal(Shops.turret_goods(), ["tur_sg", "tur_mg", "tur_mk"] as Array[String], "three kinds")
	var rich := {"money": 3000, "own": 0, "gren": [0, 0, 0]}
	t.equal([Shops.item("tur_mg").price, Shops.count("tur_mg", rich), Shops.stop("tur_mg", rich, 0), Shops.stop("tur_mk", rich, 0)], [2400, 1, "", "money"], "prices of the server")
	_net.event.emit({"t": "turstock", "list": [[0, 40, 0, 500], [0, 40, 0, 500]]})
	t.equal(Shops.stop("tur_sg", rich, 0), "full", "nobody has more than 3")
	for id in Shops.turret_goods():
		t.check(I18n.has("shop." + id) and Glyphs.has(id), "%s has a text and a pictogram" % id)
	await _close()
	return true


func test_the_marks_of_the_map() -> bool:
	await _open()
	_hello([_row(59000, 0, -60, 0, {"n": 0, "st": "empty"}), _row(59001, 1, -50, 0, {"me": false}), _row(59002, 2, -40, 0, {"st": "wreck", "hp": 0})])
	var marks := _turrets.map_marks()
	t.equal(marks.map(func(m: Dictionary) -> Array: return [m.kind, m.icon, m.sign]), [["turret", &"tur_sg", "empty"], ["turret_other", &"tur_mg", ""], ["turret", &"tur_mk", "wreck"]], "own ones, others, their signs")
	t.check(marks.all(func(m: Dictionary) -> bool: return Map.KINDS.has(m.kind) and m.arc > 0.0 and m.range > 0.0), "each has its fan")
	await _close()
	return true


func test_the_hud_line_comes_at_30_percent() -> bool:
	await _open()
	var hud := TurretHud.new()
	_room.add_child(hud)
	var holder := Node.new()
	holder.set_script(load("res://tests/hud_with_turrets.gd"))
	holder.turrets = hud
	_module(&"hud", holder)
	_hello([_row(59000, 0, -60, 0, {"n": 12})])
	_run(0.3)
	t.equal(hud.words, [] as Array[String], "30 %: nothing")
	_net.event.emit({"t": "turs", "l": [[59000, 500, 11, 0, 0, 0, "scan"]]})
	_run(0.3)
	t.equal(hud.words, ["11"] as Array[String], "under 30 %: the number")
	_net.event.emit({"t": "turs", "l": [[59000, 500, 0, 0, 0, 0, "empty"]]})
	_run(0.3)
	t.equal(hud.words, [I18n.text("turret.hud.empty")] as Array[String], "a word for an empty one")
	_net.event.emit({"t": "turs", "l": [[59000, 500, 40, 0, 0, 0, "scan"]]})
	_run(0.3)
	t.equal(hud.words, [] as Array[String], "full again")
	await _close()
	return true


## `main.gd` drops what is behind the first solid thing: that is the body of the turret itself.
func test_its_own_body_does_not_hide_it_from_the_hand() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0)])
	await _steps(2)
	for from: Vector3 in [Vector3(-60, 1.62, 1.6), Vector3(-58.6, 1.62, 1.2), Vector3(-61.9, 1.62, 0.4)]:
		_world.player.position = Vector3(from.x, 0, from.z)
		var to := from + from.direction_to(Vector3(-60, 0.95, 0)) * Player.REACH
		var hit := _world.touch(from, to)
		var found: Array[Dictionary] = [_turrets.usable(from, to)]
		t.check(not UseKey.choose(found, from.distance_to(hit.position) if hit else Player.REACH, false).is_empty(), "from %s the key is for the turret" % from)
	await _close()
	return true


# ---------------------------------------------------------------- strangers (#143)

const PEOPLE := {"warn_s": 1.5, "memory_s": 3, "said_s": 0.8, "part": 0.34, "blast": 0.8, "peace_s": 10, "truce_s": 60, "home_r": 90, "dealer_r": 40, "kills": 2, "kills_s": 600, "tell_r": 100, "friends": 16, "body": [0.7, 1.7]}

func _hello_people(rows: Array) -> void:
	_net.event.emit({"t": "welcome", "id": 3, "turrets": rows, "turretkinds": {"rules": RULES.merged({"people": PEOPLE}), "kinds": KINDS}, "prices": {"walls": WorksLayout.WALLS, "turrets": COST}})


func _seconds(s: float) -> void:
	for i in roundi(s * 60.0):
		_turrets.warns.step(1.0 / 60.0, _net)


func _seen() -> Array:
	return _net.of("turseen").map(func(e: Dictionary) -> Array: return [int(e.g), e.on])


## A turret 12 m behind him that looks at him.
static func _hostile(more := {}) -> Dictionary:
	return _row(59000, 1, -60, 14.0, {"me": false, "mode": "both"}.merged(more, true))


func test_the_page_of_a_stranger_says_that_a_turret_sees_him() -> bool:
	await _open()
	_hello_people([_hostile()])
	await _steps(2)
	_seconds(9.5)
	t.equal(_seen(), [], "10 s of peace after he comes to life")
	_seconds(1.0)
	t.equal(_seen()[0], [59000, true], "then the turret sees him")
	_net.sent.clear()
	_seconds(2.0)
	t.check(_seen().size() in [3, 4, 5] and _seen().all(func(e: Array) -> bool: return e[1]), "the word comes each 0.5 s while it lasts: %s" % [_seen()])
	t.check(_turrets.warns.rays <= 4, "at most 4 rays in a look")
	var wall := _solid(Vector3(6, 6, 0.4), Vector3(-60, 3, 8))
	await _steps(2)
	_net.sent.clear()
	_seconds(3.0)
	t.equal(_seen(), [[59000, false]], "behind a wall: one word, that it is over")
	wall.free()
	await _steps(2)
	_seconds(0.3)
	_net.sent.clear()
	_net.seated = true
	_seconds(1.0)
	t.equal(_seen(), [[59000, false]], "in a vehicle he is no target")
	_net.seated = false
	for more: Dictionary in [{"me": true}, {"mode": "zombies"}, {"mode": "off", "st": "off"}, {"n": 0, "st": "empty"}, {"st": "wreck", "hp": 0}, {"yaw": PI}, {"st": "building"}]:
		_net.event.emit({"t": "turret", "list": [_hostile(more)]})
		_seconds(0.3)
		_net.sent.clear()
		_seconds(1.0)
		t.equal(_seen(), [], "not with %s" % more)
	_net.event.emit({"t": "turret", "list": [_hostile({"mode": "players"})]})
	_seconds(0.5)
	t.check(not _seen().is_empty(), "the mode `players` too")
	await _close()
	return true


func test_a_server_without_strangers_gets_no_word_of_them() -> bool:
	await _open()
	_hello([_hostile()])
	await _steps(2)
	_seconds(12.0)
	t.equal(_seen(), [], "no `turseen`")
	_net.event.emit({"t": "turret", "list": [_row(59001, 1, -60, 0.6)]})
	_net.signed = true
	_turrets.page.open(59001)
	t.check(_find("mode_players") == null and _find("friends") == null and _find("mode_off") != null, "the menu has the two old modes")
	await _close()
	return true


func test_the_zones_and_the_truce() -> bool:
	await _open()
	var people: Fake = _module(&"people", Fake.new())
	var sectors: Fake = _module(&"sectors", Fake.new())
	_hello_people([_hostile()])
	await _steps(2)
	var warns := _turrets.warns
	t.equal([warns.zone_of(Vector3(-57.9, 0, 4.9)), warns.zone_of(Vector3(-58.1, 0, 4.9))], [&"home", &""], "90 m round house 16")
	people.shops.list = [{"at": Transform3D(Basis.IDENTITY, Vector3(-60, 0, 40))}]
	t.equal([warns.zone_of(Vector3(-60, 0, 0.1)), warns.zone_of(Vector3(-60, 0, -0.1))], [&"dealer", &""], "40 m round a dealer")
	_seconds(11.0)
	t.equal(_seen(), [], "the turret is near a dealer: no word")
	people.shops.list = []
	_seconds(0.5)
	t.check(not _seen().is_empty(), "without the dealer it sees him")
	sectors.st = "assault"
	_seconds(0.3)
	_net.sent.clear()
	_seconds(1.0)
	t.equal([_seen(), warns.peace(Vector3(-60, 0, 14))], [[], &"truce"], "in a fight all are friends")
	sectors.st = "free"
	_seconds(58.0)
	t.equal(warns.peace(Vector3(-60, 0, 14)), &"truce", "and 60 s after it")
	_seconds(3.0)
	t.equal(warns.peace(Vector3(-60, 0, 14)), &"", "then no more")
	# the outline says it, and the place is good all the same
	_turrets.plan.pose.origin = Vector3(-50, 0, 0)
	t.equal(_turrets.plan.note(), I18n.text("turret.peace.home", {"m": 90}), "the words at the outline")
	_turrets.plan.pose.origin = Vector3(-70, 0, 0)
	t.equal(_turrets.plan.note(), "", "none where it can fire")
	await _close()
	return true


func test_the_warning_is_words_form_and_sound() -> bool:
	await _open()
	var aims := TurretAims.new()
	aims.size = Vector2(1280, 720)
	_room.add_child(aims)
	var holder := Node.new()
	holder.set_script(load("res://tests/hud_with_turrets.gd"))
	holder.aims = aims
	_module(&"hud", holder)
	_hello_people([_hostile()])
	_net.event.emit({"t": "turwarn", "g": 59000, "id": 3, "left": 1.5})
	t.equal(_turrets.warns._beeps.size(), TurretWarn.TONES.size(), "the tones")
	var gaps := range(1, TurretWarn.TONES.size()).map(func(i: int) -> float: return TurretWarn.TONES[i] - TurretWarn.TONES[i - 1])
	t.check(range(1, gaps.size()).all(func(i: int) -> bool: return gaps[i] < gaps[i - 1]) and TurretWarn.TONES[-1] < 1.5, "they get faster and end before the first burst")
	_run(0.02)
	t.check(aims.visible and aims.words[0] == "%s · %s" % [I18n.text("turret.of", {"name": "Anna"}), I18n.text("turret.in", {"s": I18n.number(1.5, 1)})], "who and when, in words: %s" % [aims.words])
	t.check(absf(aims._rows[0].yaw - PI) < 0.01 or absf(aims._rows[0].yaw + PI) < 0.01, "the arrow goes to the turret behind him")
	t.check(holder.said.has(I18n.text("turret.warn", {"who": I18n.text("turret.of", {"name": "Anna"})})), "for a screen reader too")
	for i in 100:
		_turrets.warns.step(1.0 / 60.0, _net)
		_turrets._process(1.0 / 60.0)
	t.check(aims.words[0].ends_with(I18n.text("turret.fires")), "after 1.5 s the word changes")
	t.equal(_turrets.warns._beeps, [], "all tones went out")
	var body: TurretBody = _turrets.all[59000].body
	t.check(absf(wrapf(body.turn, -PI, PI)) < 0.05, "the head looks at him: %.3f" % body.turn)
	t.equal(body.lit, 1.0, "the lamp is steady")
	_net.event.emit({"t": "turwarn", "g": 59000, "id": 3, "left": -1})
	_run(0.05)
	t.check(not aims.visible and _turrets.all[59000].aims.is_empty(), "out of sight: all of it goes")
	_net.event.emit({"t": "turwarn", "g": 59000, "id": 3, "left": 0.4})
	t.check(_turrets.warns._beeps.size() < TurretWarn.TONES.size() and not _turrets.warns._beeps.is_empty(), "it knows him: only the last tones")
	_net.event.emit({"t": "turwarn", "g": 59000, "id": 9, "left": 1.5})
	_net.event.emit({"t": "turwarn", "g": 59000, "id": 3, "left": -1})
	_run(0.05)
	t.check(not aims.visible, "a warning for another player has no arrow here")
	await _close()
	return true


func test_the_dashes_run_to_him() -> bool:
	var one := TurretWarn.dashes(20.0, 0.0)
	var two := TurretWarn.dashes(20.0, 0.05)
	t.check(one.size() > 8 and one.size() < 14, "%d dashes on 20 m" % one.size())
	t.check(Array(two).any(func(d: Vector2) -> bool: return absf(d.x - one[1].x - 0.05 * TurretWarn.RUN) < 0.001), "they go away from the turret")
	for d in one + two:
		t.check(d.x >= 0.3 and d.y <= 20.0 and d.y > d.x, "on the line: %s" % d)
	return true


func test_a_burst_at_the_own_player() -> bool:
	await _open()
	_hello_people([_hostile()])
	_run(0.1)
	_net.event.emit({"t": "turwarn", "g": 59000, "id": 3, "left": 0.0})
	_net.event.emit({"t": "turshot", "g": 59000, "id": 3, "h": [1, 0, 0, 1, 0, 0]})
	_run(0.7)
	t.equal([_turrets.fire.fired, _turrets.all[59000].n, _turrets.all[59000].target], [6, 144, 0], "6 rounds, no zombie")
	await _close()
	return true


func test_the_modes_and_the_friends() -> bool:
	var was := I18n.language
	await _open()
	var people: Fake = _module(&"people", Fake.new())
	_hello_people([_row(59000, 0, -60, 0.6)])
	var page := _turrets.page
	page.open(59000)
	t.check(_find("mode_players").disabled and _find("mode_both").disabled and not _find("mode_off").disabled and _find("friends") == null, "a guest cannot fire at players")
	t.equal((page.find_child("peace", true, false) as Label).text, I18n.text("turret.peace.guest"), "and reads why")
	_net.signed = true
	page.draw()
	page._process(0.0)
	t.check(not _find("mode_players").disabled and page.find_child("peace", true, false) == null, "with a profile he can")
	var off := _find("mode_off")
	t.equal([off.get_node(off.focus_neighbor_bottom), _find("friends").get_node(_find("friends").focus_neighbor_top)], [_find("name"), _find("mode_zombies")], "the arrows leave no row out")
	_find("mode_both").pressed.emit()
	t.equal(_net.sent[-1], {"t": "turset", "g": 59000, "mode": "both"}, "the event")
	_net.event.emit({"t": "noturret", "why": "safe", "g": 59000})
	t.equal(page._note.text, I18n.text("turret.why.mode.safe"), "the reason of the server, for a mode")
	_net.event.emit({"t": "turret", "list": [_row(59000, 0, -60, 0.6, {"mode": "both"})]})
	page._process(0.0)
	t.equal((page.find_child("peace", true, false) as Label).text, I18n.text("turret.armed"), "what the mode does")
	people.shops.list = [{"at": Transform3D(Basis.IDENTITY, Vector3(-60, 0, 20))}]
	page.draw()
	page._process(0.0)
	t.check(_find("mode_players").disabled, "near a dealer he cannot")
	t.equal((page.find_child("peace", true, false) as Label).text, I18n.text("turret.peace.dealer", {"m": 40}), "and reads why")
	# the friends
	_net.event.emit({"t": "friends", "l": ["Oskars"]})
	_find("friends").pressed.emit()
	t.check(_find("out_Oskars") != null, "the list")
	page._name.text = " Ilze "
	_find("add").pressed.emit()
	t.equal(_net.sent[-1], {"t": "friend", "name": "Ilze", "on": true}, "one more")
	_net.event.emit({"t": "noturret", "why": "name"})
	t.equal([page._note.text, page.visible], [I18n.text("turret.why.friend.name"), true], "nobody has this name")
	page._name.text = "Jan"
	_net.event.emit({"t": "friends", "l": ["Oskars", "Ilze"]})
	page._process(0.0)
	t.equal([_find("out_Ilze") != null, page._name.text], [true, "Jan"], "the new list keeps the letters that he writes")
	_find("out_Oskars").pressed.emit()
	t.equal(_net.sent[-1], {"t": "friend", "name": "Oskars", "on": false}, "and one out")
	_net.event.emit({"t": "friends", "l": range(16).map(func(i: int) -> String: return "Aleksandrs %05d" % i)})
	for language: String in ["en", "lv", "ru"]:
		I18n.language = language
		for circle: bool in [true, false]:
			page._circle = circle
			page._fill()
			await _steps(1)
			page.fit()
			var box: Vector2 = page._root.size
			t.check(box.x <= TurretPage.WIDE + 1.0 and box.y <= TurretPage.HIGH, "%s, friends %s: the menu is %s px" % [language, circle, box])
		for key: String in ["home", "dealer", "truce", "guest"]:
			t.check(I18n.has("turret.peace." + key), "words for `%s`" % key)
	I18n.language = was
	await _close()
	return true


func test_a_turret_that_fires_at_strangers_is_on_the_map() -> bool:
	await _open()
	_hello_people([_hostile(), _row(59001, 1, -50, 0, {"me": false})])
	t.equal(_turrets.map_marks().map(func(m: Dictionary) -> Array: return [m.sign, m.note]), [["armed", I18n.text("turret.map.armed")], ["", ""]], "a sign and words")
	await _close()
	return true


# ---------------------------------------------------------------- blows, the smoke of a wreck

func test_the_blow_of_an_own_zombie_shows_at_once() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0)])
	var z := _dead.put(7, ZombieKinds.BRUTE, Vector3(-60, 0, 2.2))
	_run(0.05)
	var body: TurretBody = _turrets.all[59000].body
	_turrets._physics_process(0.0)
	_dead.brain.says.emit({"t": "zhit", "z": 7, "id": 59000, "a": 4})
	t.check(body._rock == 1.0 and body._push.distance_to(Vector3.FORWARD) < 0.01, "it rocks away from him: %s" % body._push)
	_run(0.1)
	var tilt := body.basis.y
	t.check(tilt.z < -0.05, "the mount leans away from the Brute: %s" % tilt)
	var left := body._rock
	_net.event.emit({"t": "turhit", "g": 59000, "z": 7})
	t.equal(body._rock, left, "the word of the server is the same blow")
	_run(1.3)
	_net.event.emit({"t": "turhit", "g": 59000, "z": 7})
	t.equal(body._rock, 1.0, "the next one counts")
	_net.event.emit({"t": "turs", "l": [[59000, 0, 0, 0, 0, 0, "wreck"]]})
	_run(1.0)
	t.check(body.basis.y.z < -0.2, "it falls the same way: %s" % body.basis.y)
	# from the other side
	_net.event.emit({"t": "turret", "list": [_row(59001, 1, -60, 9)]})
	z.draw = Vector3(-60, 0, 6.8)
	_run(0.05)
	_net.event.emit({"t": "turhit", "g": 59001, "z": 7})
	_net.event.emit({"t": "turs", "l": [[59001, 0, 0, 0, 0, 0, "wreck"]]})
	_run(1.0)
	t.check(_turrets.all[59001].body.basis.y.z > 0.1, "and here to the other side: %s" % _turrets.all[59001].body.basis.y)
	await _close()
	return true


func test_the_smoke_of_a_wreck_has_the_pipeline_of_the_marks() -> bool:
	await _open()
	_hello([_row(59000, 1, -60, 0, {"st": "wreck", "hp": 0, "n": 0})])
	_run(3.0)
	var smoke := _turrets.smoke
	t.check(smoke.visible and smoke.puffs.size() > 4 and smoke.puffs.size() <= TurretSmoke.MOST, "%d puffs" % smoke.puffs.size())
	var material: ShaderMaterial = smoke.multimesh.mesh.surface_get_material(0)
	t.equal(material.shader, preload("res://fx/mark.gdshader"), "the shader of the marks")
	t.check(smoke.multimesh.mesh is QuadMesh and smoke.multimesh.use_custom_data and not smoke.multimesh.use_colors, "and their vertex form")
	_net.event.emit({"t": "turgone", "g": 59000, "why": "lost"})
	_run(0.1)
	t.check(not smoke.visible, "it goes with the turret")
	await _close()
	return true


# ---------------------------------------------------------------- held land (#222)

func _hello_held(new := true) -> void:
	var more := {"people": PEOPLE}
	if new:
		more.merge({"hole_r": 3, "alone_r": 300, "target": TurretEyes.DEFAULTS.target.merged({"calm": 3})})
	_net.event.emit({"t": "welcome", "id": 3, "turrets": [_row(59000, 1, -60, -4)], "turretkinds": {"rules": RULES.merged(more), "kinds": KINDS}, "prices": {"walls": WorksLayout.WALLS, "turrets": COST}})


func test_the_residents_of_held_land_are_targets() -> bool:
	await _open()
	var sectors: Fake = _module(&"sectors", Fake.new())
	_hello_held()
	await _steps(2)
	var turret: Turret = _turrets.all[59000]
	var calm := _dead.put(7, 0, Vector3(-60, 0, -12))
	calm.deep = true
	calm.own = 0
	calm.mode = ZombieKinds.Mode.HIDDEN      # so `_on_activity` leaves it
	calm.act = ZombieKinds.Act.SLEEP
	t.equal(_turrets.eyes.look(turret, _turrets.all), null, "on free land a sleeper is no target")
	for st: String in ["held", "contested"]:
		sectors.st = st
		t.equal(_turrets.eyes.look(turret, _turrets.all), calm, "%s: it is one" % st)
	var hunter := _dead.put(8, 0, Vector3(-62, 0, -20))
	t.equal(_turrets.eyes.look(turret, _turrets.all), hunter, "one that hunts comes first, also from farther away")
	_dead.all.erase(8)
	calm.mode = ZombieKinds.Mode.RISE
	t.equal(_turrets.eyes.look(turret, _turrets.all), null, "not while it comes out of the ground")
	calm.mode = ZombieKinds.Mode.DEAD
	t.equal(_turrets.eyes.look(turret, _turrets.all), calm, "one that lies there as a dead body does, and sleeps")
	t.check(TurretEyes.chest(calm).y < 0.4, "the barrel goes down to it")
	calm.mode = ZombieKinds.Mode.HIDDEN
	calm.act = ZombieKinds.Act.NONE
	t.equal(_turrets.eyes.look(turret, _turrets.all), null, "one that hides and is no resident stays hidden")
	calm.act = ZombieKinds.Act.WANDER
	t.equal(_turrets.eyes.look(turret, _turrets.all), calm, "one that walks about is a target")
	_hello_held(false)
	t.equal(_turrets.eyes.look(_turrets.all[59000], _turrets.all), null, "an older server counts it as a fault: no word")
	await _close()
	return true


func test_a_place_on_held_land() -> bool:
	await _open()
	var sectors: Fake = _module(&"sectors", Fake.new())
	_hello_held()
	_net.event.emit({"t": "turstock", "list": [[1, 150, 0, 400]]})
	await _steps(2)
	var plan := _turrets.plan
	plan.begin(1)
	plan.pose = Transform3D(Basis.IDENTITY, Vector3(-60, 0, 0))
	sectors.st = "held"
	t.equal(plan.check(_world.player.position), &"", "the land of the dead is a good place")
	t.equal(plan.note(), I18n.text("turret.held", {"m": 300}), "with a word about it")
	sectors.breach = [[-60.0, 0.0, 2.9]]
	t.equal(plan.check(_world.player.position), &"hole", "not on a hole")
	sectors.breach = [[-60.0, 0.0, 3.1]]
	t.equal(plan.check(_world.player.position), &"", "3 m beside it")
	for language: String in ["en", "lv", "ru"]:
		t.check(I18n.has("turret.why.hole") and I18n.has("turret.radio.down"), "words in %s" % language)
	_hello_held(false)
	_net.event.emit({"t": "turstock", "list": [[1, 150, 0, 400]]})
	t.equal(plan.check(_world.player.position), &"held", "an older server refuses it")
	await _close()
	return true


## (19, -35) is green on the page and "safe" on the server when a whole row of the yard goes with the places at the strongpoint.
func test_the_spawn_places_behind_the_strongpoint_of_home() -> bool:
	await _open()
	_module(&"sectors", Fake.new())
	_hello_held()
	await _steps(2)
	_turrets.plan._ground = _turrets.ground()
	t.equal(_turrets.plan._distances(Vector3(19, 0, -35)), &"safe", "the places farther along the row still count")
	t.check(WorksGround.spawns().size() > 150 and WorksGround.spawns().has(Vector2(26, -18)), "%d places of the yard" % WorksGround.spawns().size())
	for at: Vector3 in [Vector3(14, 0, -44), Vector3(-36, 0, -33)]:
		var near := Array(WorksGround.spawns()).any(func(s: Vector2) -> bool: return s.distance_to(Vector2(at.x, at.z)) < 25.0 and s.distance_to(Vector2(14, -23)) >= WorksGround.HOME_FREE)
		t.equal(_turrets.plan._distances(at), &"safe" if near else &"", "%s: only a place nearer than 25 m refuses it" % at)
	await _close()
	return true
