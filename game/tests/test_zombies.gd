extends RefCounted
## The siege: the kinds against the numbers of the server, a zombie that comes from the yard into a flat, an attack that a
## step aside avoids, the hits, the torn parts, the death, the messages of both sides.

const FRAME := 1.0 / 60.0
const Mode := ZombieKinds.Mode

## The module `net` without a link.
class Net extends Node:
	signal event(ev: Dictionary)
	signal zombies(data: PackedByteArray)
	signal closed(reason: String)
	var signed := false
	var my_id := 1
	var mode := "play"
	var alive := true
	var seated := false
	var connected := true
	var welcome := {}
	var time := INF
	var clock := INF             ## of the server
	var ping := 0.0
	var sent: Array[Dictionary] = []
	var frames: Array[PackedByteArray] = []
	var parts: Array = []

	func server_time() -> float:
		return clock

	func send(ev: Dictionary) -> void:
		sent.append(ev)

	func send_bytes(data: PackedByteArray) -> void:
		frames.append(data)

	func send_part(kind: String, index: int, value: Variant) -> void:
		parts.append([kind, index, value])

	func of(kind: String) -> Array[Dictionary]:
		return sent.filter(func(e: Dictionary) -> bool: return e.t == kind)

## The HUD takes the states of the siege.
class Hud extends Node:
	var siege := Siege.new()
	var sector := Siege.new()
	var notes: Array = []
	var titles: Array[String] = []

	func note(parts: Array) -> void:
		notes.append(parts)

	var subs: Array[String] = []

	func title(text: String, _mood := "", sub := "") -> void:
		titles.append(text)
		subs.append(sub)

class Siege extends RefCounted:
	var state := {}
	var bosses := []
	var raid := {}

	func show_state(ev: Dictionary) -> void:
		state = ev

	func show_bosses(list: Array) -> void:
		bosses = list

	func bosses_here() -> Array:
		return state.get("boss", [])

	func show_raid(ev: Dictionary) -> void:
		raid = ev

var t: Object
var _world: World
var _zombies: Node
var _net: Net
var _hud: Hud
var _next := 0
var _host: BreachHost                ## the doors of the server

const BreachHost := preload("res://tests/breach_host.gd")


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(await Files.fetch("models", Files.SITE)))
	_net = Net.new()
	_hud = Hud.new()
	for row: Array in [[&"net", _net], [&"hud", _hud]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_zombies = load("res://zombies/zombies.gd").new()
	_world.modules[&"zombies"] = _zombies
	_world.add_child(_zombies)
	_zombies.setup(_world)
	_zombies.set_process(false)
	_host = BreachHost.new(_net, _zombies)
	await _zombies.horde.load_models()
	await tree.physics_frame
	await tree.physics_frame


func _add(kind: int, at: Vector3, more := {}) -> Zombie:
	_next += 1
	_net.event.emit({"t": "zspawn", "z": [{"id": float(_next), "k": float(kind), "v": 0.0, "p": [at.x, at.y, at.z], "yaw": 0.0, "hp": 100.0, "max": 100.0, "lost": 0.0, "how": 0.0, "own": 1.0}.merged(more, true)]})
	return _zombies.all[_next]


func _run(seconds: float, until := Callable()) -> float:
	var s := 0.0
	while s < seconds:
		_zombies._process(FRAME)
		_host.step()
		s += FRAME
		await (t as SceneTree).process_frame
		if until.is_valid() and until.call():
			break
	return s


func _reset(at := Vector3(24, -0.96, -9)) -> void:
	(_world.player.get_node("Camera") as Camera3D).make_current()      # not that of another suite
	_zombies.clear()
	_host.reset()
	_net.sent.clear()
	_net.frames.clear()
	_net.parts.clear()
	_net.alive = true
	_world.player.position = at


func test_kinds() -> bool:
	await _start()
	var clips: Dictionary = await Files.json("models/zombies_meta.json")
	t.equal(ZombieKinds.KINDS.size(), 10, "ten kinds")
	# hp, speed, reach, cooldown of the server (src/game/siege.rs)
	var rule := [[1.3, 1.5, 1.6], [5.0, 1.5, 1.0], [1.0, 1.7, 2.2], [1.0, 1.3, 1.4], [1.9, 1.5, 1.5], [5.4, 1.6, 1.6], [2.6, 1.5, 1.6], [2.2, 2.6, 2.6], [3.2, 2.0, 1.4], [1.1, 2.4, 2.8]]
	for k in 10:
		var kind := ZombieKinds.KINDS[k]
		t.equal([kind.speed, kind.reach, kind.cd], rule[k], "%s: the numbers of the server" % kind.id)
		var body: ZombieBody = _zombies.horde.create(k, 0)
		t.check(body != null and clips.looks.any(func(l: Dictionary) -> bool: return l.id == body.look.id and kind.id in l.kinds), "%s has a look" % kind.id)
		for clip: String in kind.attacks + kind.walk:
			t.check(body.has(clip), "%s has the clip %s" % [kind.id, clip])
		_zombies.horde.dispose(body)
	for role: String in ZombieSpecialists.ROLES:
		var family: int = ZombieSpecialists.ROLES[role].family
		var body: ZombieBody = _zombies.horde.create(family, 0, role)
		for clip: String in ZombieSpecialists.ROLES[role].get("walk", ZombieKinds.KINDS[family].walk):
			t.check(body.look.id == role and body.has(clip), "%s has the clip %s" % [role, clip])
		_zombies.horde.dispose(body)
	t.equal([ZombieKinds.wire("head"), ZombieKinds.wire("upperarm_l"), ZombieKinds.wire("lowerarm_r"), ZombieKinds.wire("thigh_l"), ZombieKinds.wire("calf_r"), ZombieKinds.wire("chest")], [1, 2, 3, 4, 5, 0], "the parts on the wire")
	t.equal([ZombieKinds.killer(237), ZombieKinds.killer(240), ZombieKinds.killer(5)], ["z.brute", "z.acid", ""], "what killed a player")
	return true


func test_skeleton() -> bool:
	await _start()
	var body: ZombieBody = _zombies.horde.create(0, 0)
	body.loop("Idle1")
	body.advance(0.1)
	var head := body.joint("head")
	var foot := body.joint("foot_l")
	t.check(head.y > 1.2 and head.y < 1.7 and foot.y < 0.2, "a walker stands: head %.2f, foot %.2f" % [head.y, foot.y])
	var front := body.raycast(Vector3(0, 1.1, -5), Vector3(0, 0, 1), 20.0)
	t.check(front.get("part", "") in ["chest", "pelvis", "lowerarm_l", "lowerarm_r", "upperarm_l", "upperarm_r"], "a ray at the chest hits %s" % front)
	var ends := body.capsule(body.parts[2])
	var middle := (ends[0] + ends[1]) / 2.0
	t.equal(body.raycast(middle + Vector3(0, 0, -4), Vector3(0, 0, 1), 9.0).get("part"), "head", "a ray at the head")
	_zombies.horde.set_lost(body, ZombieKinds.HEAD)
	t.check(body.raycast(middle + Vector3(0, 0, -4), Vector3(0, 0, 1), 9.0).get("part") != "head", "a lost head cannot be hit")
	# the clip of an attack comes over the walk and goes again
	body.loop("Walk1")
	body.play("AttackR")
	body.advance(0.3)
	t.check(body.mix()[0] >= body.rig.clips.AttackR[0] and body.mix()[0] < body.rig.clips.AttackR[0] + body.rig.clips.AttackR[1], "the attack shows")
	for i in 90:
		body.advance(FRAME)
	t.check(body.shot == null and body.mix()[3] == 0.0 and body.mix()[0] >= body.rig.clips.Walk1[0], "then the walk again")
	_zombies.horde.dispose(body)
	return true


func test_a_wide_chest_does_not_cover_the_head() -> bool:
	await _start()
	for k: int in [ZombieKinds.FAT, ZombieKinds.BRUTE, ZombieKinds.GLUTTON]:
		var body: ZombieBody = _zombies.horde.create(k, 0)
		body.pose("Idle1", 0.0)
		var head := body.capsule(body.parts[2])
		var chest := body.capsule(body.parts[1])
		var centre := head[0].lerp(head[1], 0.45)
		var name: String = body.look.id
		for d: float in [1.5, 3.5, 9.0, 15.0]:
			var from := Vector3(0, 1.6, -d)
			var hit := body.raycast(from, from.direction_to(centre), d + 2.0)
			t.equal(hit.get("part"), "head", "%s at %.1f m" % [name, d])
		var eye := Vector3(0, 1.6, -3.5)
		var way := eye.direction_to(centre)
		var to_ribs := eye.direction_to(chest[0].lerp(chest[1], 0.43))
		t.equal(body.raycast(eye, to_ribs, 5.0).get("part"), "chest", name + " still takes a chest shot")
		t.check(body.raycast(eye, way, 1.0).is_empty(), name + " out of range")
		var seen := {"to": body.transform(), "mix": body.mix(), "lost": body.lost}
		_zombies.horde.set_lost(body, ZombieKinds.HEAD)
		t.check(body.raycast(eye, way, 5.0).get("part") != "head", name + " lost its head")
		body.position.x += 8.0
		t.equal(body.raycast(eye, way, 5.0, seen).get("part"), "head", name + " in the saved pose")
		t.check(body.capsule(body.parts[1])[1].is_equal_approx(chest[1] + Vector3.RIGHT * 8.0), name + " keeps its neck joint")
		_zombies.horde.dispose(body)
	return true


## From the yard through the street door into the stairs of house 16, to the player on the 1st floor.
func test_way_into_the_house() -> bool:
	await _start()
	_reset(Vector3(22.5, 0.0, 4.2))
	var z := _add(1, Vector3(24, -0.96, -14))
	var beats := [false]
	var s: float = await _run(60.0, func() -> bool:
		beats[0] = beats[0] or z.mode == Mode.BASH
		return z.position.distance_to(_world.player.position) < 1.5)
	t.check(z.position.distance_to(_world.player.position) < 1.6, "the runner reaches the player in the house: at %s after %.1f s, mode %d, way %d" % [z.position, s, z.mode, z.way.size() / 5])
	t.check(beats[0], "it beats on the closed door")
	for door in _world.site.doors:
		if door.target == 0.0 and not door.hatch and door.closed.origin.distance_to(_world.player.position) < 8.0:
			var middle := door.closed * door.box.get_center()
			var across := (door.closed.basis * (Vector3.BACK if door.box.size.z < door.box.size.x else Vector3.RIGHT)).normalized()
			var pushed := _add(0, Vector3(middle.x, _world.player.position.y, middle.z) - across * 0.45, {"v": 7.0})
			pushed.velocity = across * 6.0
			for i in 10:
				_zombies.brain._move(pushed, 0.033)
			t.check((pushed.position - middle).dot(across) < 0.0, "a push does not bring a body through the closed door %d" % door.index)
			break
	t.check(_host.doors.values().any(func(d: Dictionary) -> bool: return d.broken and _world.site.doors[d.d].gone), "the leaf breaks: %s" % [_host.doors])
	t.check(absf(z.position.y - _world.player.position.y) < 0.8, "it stands on the floor of the player: %.2f" % z.position.y)
	return true


func test_attack() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var z := _add(0, at + Vector3(0, 0, -1.2), {"yaw": PI})
	await _run(3.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zatk").size() > 0 and _net.of("zhit").size() > 0, "a walker in reach attacks and hits")
	t.check(_net.of("zhit").all(func(e: Dictionary) -> bool: return e.z == z.id and e.id == 1 and e.a in [0, 1, 2, 3]), "the hit names the zombie, the player and the attack")
	_reset()
	z = _add(0, at + Vector3(0, 0, -1.2), {"yaw": PI})
	await _run(3.0, func() -> bool: return not z.attack.is_empty())
	_world.player.position = at + Vector3(0, 0, 4)
	await _run(1.0)
	t.equal(_net.of("zhit").size(), 0, "a step back in the wind-up avoids the hit")
	# the leap of a lurker, the roar and the charge of a brute
	_reset()
	z = _add(5, at + Vector3(0, 0, -5), {"yaw": PI})
	z.special = 0.0
	await _run(2.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zatk").any(func(e: Dictionary) -> bool: return e.a == ZombieKinds.Attack.LEAP) and _net.of("zhit").size() > 0, "a lurker leaps at the player")
	_reset()
	z = _add(7, at + Vector3(0, 0, -16), {"yaw": PI, "hp": 2600.0, "max": 2600.0})
	z.special = 0.0
	var charged := [false]
	await _run(8.0, func() -> bool:
		charged[0] = charged[0] or z.mode == Mode.CHARGE
		return _net.of("zhit").size() > 0)
	t.check(_net.of("zatk")[0].a == ZombieKinds.Attack.ROAR and charged[0] and _net.of("zhit").size() > 0, "a brute roars, charges and hits: %s" % [_net.sent])
	_reset()
	z = _add(9, at + Vector3(0, 0, -10), {"yaw": PI, "hp": 3800.0, "max": 3800.0})
	z.special = 0.0
	await _run(5.0, func() -> bool: return _net.of("zacid").size() > 0)
	t.check(_net.of("zspit").size() > 0 and _net.of("zacid").size() > 0, "the acid of a glutton reaches who stands still")
	return true


## A ray past the reach of a pose does not test its parts: it must find each hit that the test of all parts finds. Fixed dice.
func test_a_quick_look_at_a_body_loses_no_hit() -> bool:
	await _start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var hits := 0
	var wrong := 0
	for k in 12:
		var body: ZombieBody = _zombies.horde.create([0, 1, 2, 4, 5, ZombieKinds.BRUTE][k % 6], k)
		if body == null:
			continue
		var clips: Array = body.rig.clips.keys()
		body.position = Vector3(rng.randf_range(-9, 9), 0.4, rng.randf_range(-9, 9))
		for i in 250:
			body.yaw = rng.randf_range(-PI, PI)
			body.lean = Basis(Vector3(rng.randfn(), 0, rng.randfn()).normalized(), rng.randf() * 0.5) if i % 3 == 0 else Basis.IDENTITY
			if i % 2:
				body.play(clips[rng.randi() % clips.size()], 1.0, 0.2)
			else:
				body.loop(clips[rng.randi() % clips.size()])
			body.advance(rng.randf() * 0.4)
			var goal := body.position + Vector3(rng.randfn() * 0.5, rng.randf_range(0.0, 1.8), rng.randfn() * 0.5)
			var way := Vector3(rng.randfn(), rng.randfn() * (3.0 if i % 10 == 0 else 0.2), rng.randfn()).normalized()
			var from := goal - way * rng.randf_range(0.5, 40.0)
			var best := INF
			var middle := body.position + Vector3(0, float(body.look.h) / 2.0, 0)
			if (from + way * clampf((middle - from).dot(way), 0.0, 60.0)).distance_squared_to(middle) <= float(body.look.h) ** 2:
				for p in body.parts:
					var ends := body._capsule(p, body.mix(), body.transform())
					if body._chest_trim > 0.0 and p.part == "chest":
						ends[1] = ends[1].move_toward(ends[0], body._chest_trim)
					var s := Actor.ray_capsule(from, way, ends[0], ends[1], p.r)
					if s >= 0.0 and s <= 60.0:
						best = minf(best, s)
			var found: float = body.raycast(from, way, 60.0).get("dist", INF)
			hits += int(best < INF)
			wrong += int(found != best)
		_zombies.horde.dispose(body)
	t.check(hits > 500, "enough rays hit a body: %d" % hits)
	t.equal(wrong, 0, "rays with another result than the test of all parts")
	return true


func test_hits() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var z := _add(0, at + Vector3(0, 0, -8), {"own": 2.0})
	await _run(0.2)
	var h: Dictionary = _zombies.hit(at + Vector3(0, 1.1, 0), at + Vector3(0, 1.1, -30))
	t.equal(h.get("id"), z.id, "the ray of a bullet finds the zombie")
	t.equal(_zombies.shot(h, Vector3(0, 0, -1), "ak74m"), [z.id, ZombieKinds.wire(h.part)], "land.z of an own hit")
	t.equal(z.body.wound_count(), 1, "a wound")
	t.check(z.body.wounds[3] > 0.04, "its radius")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "hp": 40.0, "part": 4.0, "by": 1.0, "lost": 8.0, "cut": 8.0})
	t.check(z.hp == 40.0 and z.body.lost == ZombieKinds.LEG_L and z.crawls(), "a leg is off: it crawls")
	t.check(_zombies.horde.gibs.size() == 1, "the leg flies")
	_zombies.horde.finish()
	var leg: ZombieHorde.Gib = _zombies.horde.gibs[0]
	var drawn := _zombies.horde.get_node(leg.title) as MultiMeshInstance3D
	var row: PackedFloat32Array = _zombies.horde._crowds[leg.title].data      # headless a MultiMesh keeps no rows
	t.check(drawn.visible and Vector3(row[3], row[7], row[11]).is_equal_approx(leg.at.origin) and Vector3(row[0], row[4], row[8]).is_equal_approx(leg.at.basis.x), "it is drawn at its place")
	t.equal((drawn.multimesh.mesh.surface_get_material(0) as ShaderMaterial).get_shader_parameter("form"), ZombieRig.PIECE, "as a torn part, not as a body")
	var body := z.body
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 1.0, "w": 0.0, "part": 1.0, "p": [0, 0, 0], "gib": false})
	t.check(not _zombies.all.has(z.id) and not body.alive and body.lost & ZombieKinds.HEAD, "a deadly shot in the head takes it off")
	t.equal(_zombies.kills, 1, "the kill counts")
	var from := body.ragdoll.middle().y
	for i in 90:
		await (t as SceneTree).physics_frame
		_zombies._process(FRAME)
	t.check(body.ragdoll.frozen or body.ragdoll.middle().y < from - 0.3, "the body falls: %.2f -> %.2f" % [from, -99.0 if body.ragdoll.frozen else body.ragdoll.middle().y])
	t.check(body.frozen.size() == 132, "its parts have places for the shader")
	var fat := _add(2, at + Vector3(0, 0, -8), {"hp": 340.0, "max": 340.0})
	await _run(0.1)
	var gibs: int = _zombies.horde.gibs.size()
	_net.event.emit({"t": "zdie", "z": float(fat.id), "by": 1.0, "w": 0.0, "part": 0.0, "p": [0, 0, 0], "gib": false})
	t.check(_zombies.horde.gibs.size() >= gibs + 16 and not fat.body in _zombies.horde.bodies, "a fat one bursts")
	_reset()
	_add(0, at + Vector3(0, 0, -8), {"own": 2.0})
	await _run(0.3)
	t.check(_zombies.horde.shows(), "a zombie before the camera")
	_zombies.clear()
	_zombies._process(FRAME)
	t.check(not _zombies.horde.shows(), "the picture of the last one goes with it")
	return true


## The squares of the doors save the ray for a door: each short way has the same answer as with the ray, at open, half open and shut doors. Fixed dice.
func test_the_squares_of_the_doors_hide_none() -> bool:
	await _start()
	var brain: ZombieBrain = _zombies.brain
	var ways: WayFinder = _zombies.ways
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var doors: Array = _world.site.doors.filter(func(d: Object) -> bool: return not d.hatch)
	var shut := 0
	var wrong := 0
	var spared := 0
	for i in 60:
		var door: Object = doors[rng.randi() % doors.size()]
		var near: Vector3 = door.closed * door.box.get_center()
		_reset(near)
		ways._by_at = Vector3.INF
		ways._gather(near)
		await (t as SceneTree).physics_frame
		brain.begin()
		for k in 60:
			var a := near + Vector3(rng.randfn() * [0.6, 3.0, 12.0][k % 3], -1.0 + rng.randfn() * 0.2, rng.randfn() * [0.6, 3.0, 12.0][k % 3])
			var b := a + Vector3(rng.randfn(), 0, rng.randfn()).normalized() * rng.randf_range(0.02, 1.95)
			var found := brain._door_between(a, b)
			spared += int(ways.no_door_near(a))
			var kept := ways._by_of
			ways._by_of = -1                # it knows nothing: the ray says it
			var real := brain._door_between(a, b)
			ways._by_of = kept
			shut += int(real)
			wrong += int(found != real)
	t.check(shut > 150 and spared > 300, "ways through a shut door: %d, ways without the ray: %d" % [shut, spared])
	t.equal(wrong, 0, "ways with another answer")
	_reset()
	return true


## A march of 24 zombies from `rows` m, with `more` others far behind: [the mean way (m), the largest jump in the picture (degrees)].
## A jump = how much farther than usual one goes in one frame, as he sees it from his place.
func _march(at: Vector3, rows: Array, more: int, seconds: float) -> Array:
	_reset(at)
	seed(16)
	var list: Array[Zombie] = []
	for i in 24:
		var r: float = rows[i % rows.size()]
		list.append(_add(0, at + Vector3(0, 0, r).rotated(Vector3.UP, 0.09 * (i - 12)), {"own": 1.0}))
		list[-1].pace = 1.0
	for i in more:
		_add(0, at + Vector3(-30.0 + 3.0 * i, 0, -90.0), {"own": 1.0})
	await _run(1.0)
	var from := list.map(func(z: Zombie) -> Vector3: return z.draw)
	var was := from.duplicate()
	var usual := PackedFloat32Array()
	usual.resize(24)
	var jump := 0.0
	var frames := roundi(seconds / FRAME)
	for n in frames:
		await _run(FRAME * 0.5)
		for i in 24:
			var step: float = list[i].draw.distance_to(was[i])
			was[i] = list[i].draw
			if n > 20:
				jump = maxf(jump, rad_to_deg(absf(step - usual[i]) / list[i].draw.distance_to(at)))
			usual[i] = lerpf(usual[i], step, 0.1) if n else step
	var gone := 0.0
	for i in 24:
		gone += list[i].draw.distance_to(from[i]) / 24.0
	return [gone, jump]


## More than MANY: those behind the first ones think less often. They come as fast as before, and their picture does not jump.
func test_a_crowd_comes_as_fast_as_a_few() -> bool:
	await _start()
	var tree := t as SceneTree
	var stage := StaticBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = BoxShape3D.new()
	form.shape.size = Vector3(300, 1, 300)
	form.position.y = -0.5
	stage.add_child(form)
	_world.add_child(stage)
	stage.position = Vector3(1500, 20, 1500)
	await tree.physics_frame
	await tree.physics_frame
	await _march(stage.position, [20.0], 20, 1.0)      # all bodies are made
	for rows: Array in [[11.0, 15.0, 19.0], [30.0, 44.0, 58.0]]:
		var few := await _march(stage.position, rows, 0, 3.0)
		var many := await _march(stage.position, rows, 20, 3.0)
		t.check(absf(many[0] / few[0] - 1.0) < 0.02, "from %s m they come as fast: %.2f m of %.2f" % [rows, many[0], few[0]])
		t.check(many[1] < maxf(few[1] * 1.2, 0.15), "no jump in the picture: %.3f degrees, with a few %.3f" % [many[1], few[1]])
	stage.queue_free()
	_reset()
	return true


## The option "Reduced gore": no wound, no torn part, no burst; the body falls as always, and the game counts the same.
func test_reduced_gore() -> bool:
	await _start()
	_reset()
	Options.opts.lessGore = true
	var at := _world.player.position
	var z := _add(0, at + Vector3(0, 0, -8), {"own": 2.0})
	await _run(0.2)
	_zombies.shot(_zombies.hit(at + Vector3(0, 1.1, 0), at + Vector3(0, 1.1, -30)), Vector3(0, 0, -1), "ak74m")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "hp": 40.0, "part": 4.0, "by": 1.0, "lost": 8.0, "cut": 8.0})
	t.check(z.body.wound_count() == 0 and z.body.lost == 0 and z.crawls(), "it crawls, and its leg is there")
	var body := z.body
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 1.0, "w": 0.0, "part": 1.0, "p": [0, 0, 0], "gib": true})
	t.check(body.lost == 0 and body in _zombies.horde.corpses and body.ragdoll != null, "a blast leaves a whole body that falls")
	var fat := _add(2, at + Vector3(0, 0, -8), {"hp": 340.0, "max": 340.0})
	await _run(0.1)
	var big := fat.body
	_net.event.emit({"t": "zdie", "z": float(fat.id), "by": 1.0, "w": 0.0, "part": 0.0, "p": [0, 0, 0], "gib": false})
	t.check(big in _zombies.horde.corpses, "a fat one falls too")
	t.check(_zombies.horde.gibs.is_empty(), "no part flies")
	Options.opts.lessGore = false
	_reset()
	return true


## A vehicle hits zombies: this page shows the fall at once, and the server has the last word.
func test_the_fire_makes_them_lose_their_heads() -> bool:
	await _start()
	var clock := func() -> float: return Time.get_ticks_msec() / 1000.0
	for row: Array in [[0, true], [1, false]]:
		_reset(Vector3(24, -0.96, -19))
		var z := _add(row[0], Vector3(24, -0.96, -9))
		await _run(0.5)
		z.panic_until = clock.call() + 0.6
		var from := z.position
		var yaw := z.yaw
		_zombies.brain._panics(z, 0.05)
		for i in 10:
			_zombies.brain._panics(z, 0.05)
		if row[1]:
			t.equal(z.mode, Mode.STAGGER, "a walker beats at its coat")
			t.check(absf(wrapf(z.yaw - yaw, -PI, PI)) > 1.0, "and turns away")
		else:
			t.check(z.position.distance_to(from) > 1.0 and absf(z.yaw - yaw) < 0.01, "a runner goes on straight ahead: %.1f m" % z.position.distance_to(from))
		z.panic_until = clock.call() - 0.1
		t.check(not _zombies.brain._panics(z, 0.05) and z.panic_until == 0.0, "then it hunts again")
		z.panic_until = clock.call() + 5.0
		z.mode = Mode.AIR
		t.check(not _zombies.brain._panics(z, 0.05), "a leap goes on")
	_reset()
	return true


func test_a_vehicle_knocks_them_down() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var push := Vector3(0, 2.5, -6)
	var z := _add(0, at + Vector3(0, 0, -6))
	await _run(0.3)
	var near: Array = _zombies.car_bodies(at + Vector3(0, 0, -5), 4.0)
	t.check(near.size() == 1 and near[0].kg == 75.0 and near[0].heavy == 1.0, "a vehicle finds it: %s" % [near])
	t.equal(_zombies.car_bodies(at, 3.0).size(), 0, "none within 3 m")
	# it lives: it falls and gets up
	z.yaw = PI - 1.4
	_zombies.run_over(z.id, push, z.draw + Vector3.UP, 40.0, false)
	t.equal(z.mode, Mode.DEAD, "it lies at once")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "hp": 60.0, "part": 4.0, "by": 1.0, "lost": 0.0, "cut": 0.0, "w": 201.0})
	await _run(ZombieBrain.FELLED_S - 0.3)
	t.check(z.mode == Mode.DEAD and z.hp == 60.0, "it still lies")
	t.check(absf(angle_difference(z.yaw, PI)) < 0.05, "on its back, the feet to the vehicle: %.2f" % z.yaw)
	await _run(0.5)
	t.equal(z.mode, Mode.RISE, "then it gets up")
	await _run(4.0, func() -> bool: return z.mode == Mode.WALK or z.mode == Mode.RUN)
	t.check(z.mode in [Mode.WALK, Mode.RUN], "and walks on")
	# it dies: before the server says so
	var body := z.body
	_zombies.run_over(z.id, push, z.draw + Vector3.UP, 200.0, false)
	t.check(z.body == null and not body.alive and body.ragdoll != null, "its death shows at once")
	t.equal(_zombies.car_bodies(z.draw, 4.0).size(), 0, "no vehicle hits it again")
	var dead: int = _zombies.horde.corpses.size()
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 1.0, "w": 201.0, "part": 4.0, "p": [0, 0, 0], "gib": false})
	t.check(not _zombies.all.has(z.id) and _zombies.horde.corpses.size() == dead, "the server agrees: one body, not two")
	await _run(0.1)
	t.equal(_zombies.lying(body.lies, 1.0).size(), 1, "a vehicle feels the dead one")
	# the server does not agree
	z = _add(0, at + Vector3(0, 0, -6))
	await _run(0.3)
	_zombies.run_over(z.id, push, z.draw + Vector3.UP, 200.0, false)
	await _run(1.3)
	t.check(z.body != null and z.body.alive, "without an answer it stands there again")
	return true


class Folk extends Node:
	var one := ZombieBrain.Prey.new()

	func prey(id: int) -> ZombieBrain.Prey:
		return one if id == one.id and one.alive else null


## Protocol 17: a zombie hunts whom the server says, also a survivor; some sleep, some stand in the fog.
func test_whom_they_hunt() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var folk := Folk.new()
	folk.one.id = 60001
	folk.one.alive = true
	folk.one.folk = true
	folk.one.eye = 1.3
	folk.one.feet = at + Vector3(0, 0, -6)
	_world.modules[&"folk"] = folk
	_world.add_child(folk)
	var z := _add(0, at + Vector3(0, 0, -1.2), {"tgt": 60001.0, "name": "Uncle Jānis"})
	await _run(6.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zhit").size() > 0 and _net.of("zhit")[0].id == 60001, "it goes past the player and hits the survivor: %s" % [_net.sent])
	t.check(z.tag != null and z.tag.text == "Uncle Jānis" and z.tag.visible, "somebody knew him")
	_net.sent.clear()
	_net.event.emit({"t": "ztgt", "z": [[float(z.id), 0.0]]})
	t.equal(z.target, 0, "the server gives it another victim")
	await _run(8.0, func() -> bool: return _net.of("zhit").size() > 0)
	t.check(_net.of("zhit").size() > 0 and _net.of("zhit")[0].id == 1, "now the player")
	_net.event.emit({"t": "ztgt", "z": [[float(z.id), 60001.0]]})
	folk.one.alive = false
	t.equal(_zombies.brain.victim(z), null, "a dead survivor is no victim")
	# asleep: only the server wakes it
	_reset()
	z = _add(0, at + Vector3(0, 0, -1.0), {"how": 3.0, "deep": true, "yaw": PI})
	await _run(1.0)
	t.equal(z.mode, Mode.HIDDEN, "one asleep in a nest does not hear a step")
	_net.event.emit({"t": "zwake", "z": float(z.id)})
	await _run(0.2)
	t.check(z.mode != Mode.HIDDEN, "the server woke it")
	# the figures in the fog
	_reset()
	z = _add(0, at + Vector3(0, 0, -12), {"how": 4.0, "yaw": PI})
	var woman := _add(ZombieKinds.SCREAMER, at + Vector3(0, 0, -10), {"how": 4.0, "yaw": PI})
	t.check(_zombies.lured(), "she weeps")
	await _run(0.2)
	t.equal([z.mode == Mode.HIDDEN, woman.mode], [false, Mode.HIDDEN], "the others see him at 13 m, she waits until 6.8 m")
	_world.player.position = at + Vector3(0, 0, -4)
	await _run(0.2)
	t.check(woman.mode != Mode.HIDDEN and not _zombies.lured(), "now she turns")
	folk.queue_free()
	_world.modules.erase(&"folk")
	return true


## Away from its grid the server knows only the height of a player: they land on the ground of this page.
func test_they_land_on_the_ground() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	for up: float in [6.0, -3.0]:
		var z := _add(0, at + Vector3(0, up, -9), {"yaw": PI})
		await _run(0.7)
		t.check(absf(z.position.y - at.y) < 0.6, "%.0f m wrong: now at %.2f, the yard at %.2f" % [up, z.position.y, at.y])
	return true


func test_a_siege_of_others() -> bool:
	await _start()
	_reset()
	_hud.titles.clear()
	_net.event.emit({"t": "welcome", "id": 1.0})
	var siege := {"t": "siege", "st": "prep", "wave": 0.0, "waves": 10.0, "left": 0.0, "total": 0.0, "lives": 5.0, "next": 40.0, "at": [900.0, 0.0, 0.0], "r": 250.0}
	_net.event.emit(siege)
	t.equal([_zombies.here(), _hud.titles.size()], [false, 0], "900 m away: no title")
	_net.event.emit(siege.merged({"st": "idle"}, true))
	_net.event.emit(siege.merged({"at": [30.0, 0.0, 0.0]}, true))
	t.equal([_zombies.here(), _hud.titles.size()], [true, 1], "here it has one")
	_net.event.emit({"t": "raid", "id": 3.0, "p": [0.0, 0.0, 0.0], "left": 12.0, "n": 5.0})
	t.equal(_hud.siege.raid.get("id"), 3.0, "a raid goes to the HUD")
	_net.event.emit(siege.merged({"st": "idle"}, true))
	# two raids and a horde in a field 1 km away, as a real server sent them
	var scenes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/proto17.json"))
	var came := 0
	for ev: Dictionary in scenes.raid + scenes.horde:
		if ev.t in ["welcome", "raid", "siege", "zspawn", "zdie", "zwake"]:
			_net.event.emit(ev)
			came += (ev.z as Array).size() if ev.t == "zspawn" else 0
			if ev.t == "raid":
				t.equal([_hud.siege.raid.id, _hud.siege.raid.left], [ev.id, ev.left], "raid %d" % ev.id)
	t.check(came > 15 and _zombies.all.size() > 0, "%d zombies came, %d are left" % [came, _zombies.all.size()])
	t.equal([_zombies.state.st, _zombies.here()], ["wave", false], "the horde is in the field, not here")
	_reset()
	return true


func _dig(own: float, up: float) -> Zombie:
	return _add(0, _world.player.position + Vector3(0, 0, -9), {"how": 1.0, "own": own, "b": 7.0, "up": up})


## The climb follows the clock of the server: on the page that moves the zombie, on the others, and on one that comes late.
const Ground := preload("res://tests/driving_ground.gd")

## What a pull needs of the module `vehicles`: one car.
class Cars extends Node:
	var world: World
	var me := 1
	var list: Array[Vehicle] = []
	var pulls: CarPulls
	var seats: VehicleSeats

	func clock() -> float:
		return 0.0

	func yaw_of(_v: Vehicle) -> float:
		return 0.0


## A Brute sees a BTR that stands 90 m away on open ground: he charges again and again and asks for his blow in time. A rocket stops him.
func test_a_brute_comes_to_a_btr_from_far_away() -> bool:
	await _start()
	var tree := t as SceneTree
	var stage := StaticBody3D.new()
	var form := CollisionShape3D.new()
	form.shape = BoxShape3D.new()
	form.shape.size = Vector3(300, 1, 300)
	form.position.y = -0.5
	stage.add_child(form)
	_world.add_child(stage)
	stage.position = Vector3(2500, 20, 2500)
	var cars := Cars.new()
	cars.world = _world
	var btr := Vehicle.new(cars, Ground.models(), 0, Ground.btr_kind())
	cars.list.append(btr)
	cars.pulls = CarPulls.new(cars)
	await tree.physics_frame
	await tree.physics_frame
	_reset(stage.position)
	btr.position = stage.position
	btr.seats[2] = 1
	cars.seats = VehicleSeats.new(cars)
	cars.seats.v = btr
	_world.modules[&"vehicles"] = cars
	var z := _add(ZombieKinds.BRUTE, stage.position + Vector3(90, 0, 0), {"hp": 2600.0, "max": 2600.0, "yaw": PI / 2.0})
	var asks := func() -> bool: return not _net.of("heave").is_empty()
	var way: Array[int] = []
	var took := 0.0
	for i in 12:
		took += await _run(5.0, asks)
		way.append(roundi(z.position.distance_to(stage.position)))
		if asks.call():
			break
	t.check(asks.call() and took < 30.0, "he is there after %.1f s: %s" % [took, way])
	_reset(stage.position)
	z = _add(ZombieKinds.BRUTE, stage.position + Vector3(70, 0, 0), {"hp": 2600.0, "max": 2600.0, "yaw": PI / 2.0})
	z.special = 0.0
	await _run(8.0, func() -> bool: return z.mode == Mode.CHARGE)
	for step: Array in [[2584.0, Mode.CHARGE], [2384.0, Mode.STAGGER]]:
		_net.event.emit({"t": "zhurt", "z": float(z.id), "hp": step[0], "part": 0.0, "by": 9.0, "lost": 0.0, "cut": 0.0})
		t.equal(z.mode, step[1], "%d hp" % step[0])
	_world.modules.erase(&"vehicles")
	_zombies.clear()
	cars.pulls.free()
	cars.seats.free()
	cars.free()
	btr.body.free()
	btr.free()
	stage.free()
	return true


## Another player is pulled out: the zombie of his page plays the scene by the clock of the server, and the others go on.
func test_a_pull_out_of_a_car_moves_its_zombie_on_all_pages() -> bool:
	await _start()
	_reset()
	_net.clock = 900.0
	var cars := Cars.new()
	cars.world = _world
	var car := Vehicle.new(cars, Ground.models(), 0, Ground.car_kind())
	car.position = _world.player.position + Vector3(0, 0, -9)
	cars.list.append(car)
	cars.pulls = CarPulls.new(cars)
	_world.modules[&"vehicles"] = cars
	var at := car.position + Vector3(-1.75, 0, 0)
	var z := _add(0, car.position + Vector3(-1.2, 0, -0.1), {"own": 9.0})
	_zombies._process(FRAME)
	var shown: Array = []
	for step: Array in [[0, 0.5, "CarPress", 0.5], [0, 1.5, "CarOpen", 0.3], [1, 0.8, "CarDrag", 0.8], [2, 2.2, "GroundPin", 0.6], [3, 0.4, "KnockedBack", 0.4]]:
		var ev := {"t": "pull", "i": 1.0, "c": 0.0, "s": 0.0, "id": 9.0, "z": float(z.id), "st": float(step[0]), "at": _net.clock - step[1]}
		if step[0]:
			ev.merge({"p": [at.x, at.y, at.z], "yaw": PI / 2.0})
			cars.pulls.list[1].st = step[0]        # without the doors of a real car
			cars.pulls.list[1].at = ev.at
			cars.pulls.list[1].p = at
			cars.pulls.list[1].yaw = ev.yaw
		else:
			cars.pulls.take(ev)
		_zombies._process(FRAME)
		shown.append(z.body.shot.clip if z.body.shot else "")
		t.check(z.body.shot != null and z.body.shot.clip == step[2] and absf(z.body.shot.time - step[3]) < 0.05, "step %d: %s, not %s at %.1f s" % [step[0], shown[-1], step[2], step[3]])
		if step[0]:
			var pose: Dictionary = cars.pulls.zombie_pose(cars.pulls.list[1])
			t.check(z.draw.distance_to(pose.at) < 0.01 and z.draw.distance_to(at) < 2.2, "step %d: it stands in the scene: %s" % [step[0], z.draw])
	cars.pulls.take({"i": 1.0, "st": 5.0, "why": "free"})
	_zombies._process(FRAME)
	t.check(z.held == "" and z.body.shot == null, "it is free again")
	_world.modules.erase(&"vehicles")
	cars.pulls.free()
	cars.free()
	car.body.free()
	car.free()
	return true


## The dead round the BTR ask for places on it; the server lets one up: it goes with the vehicle, falls, and gets up where it lands (#224).
func test_one_climbs_on_the_btr_and_falls_off() -> bool:
	await _start()
	_reset()
	_net.clock = 900.0
	var cars := Cars.new()
	cars.world = _world
	var kind := Ground.btr_kind()
	var models := Ground.models()
	models.btr = kind
	models.btr_shell = VehicleModels.shell_of_hulls(kind.hulls)
	var car := Vehicle.new(cars, models, 0, kind)
	car.position = Vector3(_world.player.position.x, -0.96, _world.player.position.z - 12.0)
	cars.list.append(car)
	cars.pulls = CarPulls.new(cars)
	cars.seats = VehicleSeats.new(cars)
	cars.seats.v = car
	_world.modules[&"vehicles"] = cars
	_world.player.position = car.seat_pose(0, false).origin
	for i in 7:
		_add(0, car.transform * Vector3(-3.0 + i, 0, -7.0))
	for n in 900:
		_net.clock += FRAME
		_zombies._process(FRAME)
	var asked := _net.of("mount")
	var slots := {}
	for e in asked:
		slots[e.s] = e
	t.check(slots.size() >= 4 and not slots.has(5), "they ask for the places that one reaches from the ground: %s" % [slots.keys()])
	var z: Zombie = _zombies.all[int(slots[0].z)]
	_net.event.emit({"t": "mount", "z": float(z.id), "c": 0.0, "s": 0.0, "f": 0.0, "st": 1.0, "at": _net.clock})
	_net.sent.clear()
	_net.frames.clear()
	for n in 240:
		_net.clock += FRAME
		car.position.x += 0.05
		_zombies._process(FRAME)
	var at: Array = ZombiesOnCars.data().slots[1][0].at
	t.check(z.draw.distance_to(car.transform * Vector3(at[0], at[1], at[2])) < 0.4 and z.body.position.distance_to(z.draw) < 0.01, "it goes with the BTR: %s" % (car.transform.affine_inverse() * z.draw))
	t.check(_net.of("mount").all(func(e: Dictionary) -> bool: return e.s != 0), "its place is taken")
	var land := car.transform * Vector3(-3.0, 0, -2.0)
	_net.event.emit({"t": "mount", "z": float(z.id), "c": 0.0, "s": 0.0, "f": 0.0, "st": 3.0, "at": _net.clock, "how": 5.0, "p": [land.x, land.y, land.z]})
	_zombies._process(FRAME)
	t.check(z.mode == Mode.RISE and Vector2(z.draw.x - land.x, z.draw.z - land.z).length() < 0.5 and z.body.lean == Basis.IDENTITY, "it gets up where it landed: mode %d at %s" % [z.mode, z.draw])
	await _run(4.0, func() -> bool: return z.mode != Mode.RISE)
	t.check(z.mode != Mode.RISE and not _zombies.riders.has(z.id), "and hunts again")
	_net.event.emit({"t": "mount", "z": float(z.id), "c": 0.0, "s": 1.0, "f": 0.0, "st": 1.0, "at": _net.clock})
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 1.0, "part": 0.0, "w": 0.0})
	t.check(_zombies.riders.on(0, 1) == 0, "the place of a dead one is free")
	_world.modules.erase(&"vehicles")
	cars.seats.free()
	cars.pulls.free()
	cars.free()
	car.body.free()
	car.free()
	return true


## The parts of the living that are in a plate, a panel or the cabin of `car`: "part of clip".
func _in_hull(car: Vehicle) -> Array[String]:
	var out: Array[String] = []
	var space := _world.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = Chassis.LAYER
	for id in _zombies.all:
		var z: Zombie = _zombies.all[id]
		if z.body == null or not z.body.visible:
			continue
		for p in z.body.parts:
			var ends := z.body.capsule(p)
			for k in 5:
				q.position = car.body.transform * (car.transform.affine_inverse() * ends[0].lerp(ends[1], k / 4.0))
				if space.intersect_point(q, 1):
					out.append("%s of %s" % [p.part, z.body.shot.clip if z.body.shot else z.body.base.clip if z.body.base else ""])
					break
	return out


## A full ring round a car and round the BTR, the own player in each seat, at rest and on the way; half of the dead come from another
## page, which sends them straight to him. No arm and no head is in the hull (#220).
func test_no_zombie_is_in_the_hull_of_a_vehicle() -> bool:
	await _start()
	var tree: SceneTree = t
	var camera: Camera3D = _world.player.get_node("Camera")
	for armour: bool in [false, true]:
		var kind := Ground.btr_kind() if armour else Ground.car_kind()
		_reset()
		_net.clock = 900.0
		var cars := Cars.new()
		_world.add_child(cars)
		cars.world = _world
		var models := Ground.models()
		if kind.armour:
			models.btr = kind
			models.btr_shell = VehicleModels.shell_of_hulls(kind.hulls)
		var car := Vehicle.new(cars, models, 0, kind)
		car.position = _world.player.position + Vector3(0, 0.05, -12)
		cars.list.append(car)
		cars.pulls = CarPulls.new(cars)
		cars.seats = VehicleSeats.new(cars)
		cars.seats.v = car
		_world.modules[&"vehicles"] = cars
		car.body.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		car.body.process_mode = Node.PROCESS_MODE_DISABLED
		car.body.transform = car.transform
		_world.add_child(car.body)
		await tree.physics_frame
		await tree.physics_frame
		var found: Dictionary[String, int] = {}
		var seen := 0
		for s in kind.seats.size():
			for speed: float in [0.0, 4.0]:
				_zombies.clear()
				cars.seats.s = s
				var kinds := [0, 1, 2, 3, 5, 6, 0, 1, 0, 1, 0, 0]
				for i in kinds.size():
					var turn := TAU * i / kinds.size()
					var at := car.transform * (Vector3(sin(turn), 0, cos(turn)) * (kind.half.z + 1.5))
					_add(kinds[i], at, {"own": 1.0 if i % 2 else 2.0})
				for n in 420:
					car.position += car.basis * Vector3(0, 0, -speed * FRAME)
					car.velocity = car.basis * Vector3(0, 0, -speed)
					_world.player.position = car.seat_pose(s, false).origin
					camera.global_transform = car.transform * Transform3D(Basis(), Vector3(0, 3.0, 9.0)).looking_at(Vector3(0, 0.5, 0))      # the whole ring
					_net.time = 100.0 + n * FRAME
					for id: int in _zombies.all:
						var z: Zombie = _zombies.all[id]
						if z.own == 2:
							var from := z.track.at if n else z.position
							z.track.push(_net.time, from.move_toward(_world.player.position * Vector3(1, 0, 1) + Vector3(0, from.y, 0), 2.0 * FRAME), 0.0)
							z.yaw = 0.0
							z.mode = Mode.BASH if n % 200 > 100 else Mode.WALK
							if n % 70 == 0:
								_net.event.emit({"t": "zatk", "z": float(id), "a": float(n / 70 % 4)})
					_zombies._process(FRAME)
					for what in _in_hull(car) if n % 6 == 0 else [] as Array[String]:
						what = "seat %d, %s m/s: %s" % [s, speed, what]
						found[what] = found.get(what, 0) + 1
					seen += _zombies.all.values().filter(func(z: Zombie) -> bool: return z.body != null and z.body.visible and z.draw.distance_to(car.position) < kind.half.z + 1.0).size()
		t.check(seen > 5000, "a ring of the dead was at the %s: %d" % ["BTR" if armour else "car", seen])
		t.check(found.is_empty(), "%s: in the hull: %s" % ["BTR" if kind.armour else "car", found])
		_zombies.clear()
		_world.modules.erase(&"vehicles")
		cars.seats.free()
		cars.pulls.free()
		car.body.free()
		cars.free()
		car.free()
	return true


func test_a_climb_begins_at_the_time_of_the_server() -> bool:
	await _start()
	for own: float in [1.0, 2.0]:
		_reset()
		_net.clock = 500.0
		var z := _dig(own, 497.5)
		_zombies._process(FRAME)
		var plan := ZombieClimb.new("walker", z.id, 0, ZombieClimb.Start.LATER)
		plan.at(2.5)
		t.check(z.mode == Mode.RISE and z.body.shot.clip == plan.clip and absf(z.body.shot.time - plan.time) < 0.03, "owner %d: %s at %.2f, not %s at %.2f" % [own, plan.clip, plan.time, z.body.shot.clip, z.body.shot.time])
		_net.clock = 501.0
		_zombies._process(FRAME)
		plan.at(3.5)
		t.check(z.body.shot.clip == plan.clip and absf(z.body.shot.time - plan.time) < 0.03, "after a stop of the page: %s at %.2f, not %s at %.2f" % [plan.clip, plan.time, z.body.shot.clip, z.body.shot.time])
	_reset()
	_net.clock = 500.0
	var up := _dig(1.0, 480.0)
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.check(up.mode != Mode.RISE and up.body.shot == null, "it stood before this page came: mode %d" % up.mode)
	# the event came while the page was hidden, or before the first snapshot: the clock was not known
	_reset()
	_net.clock = INF
	var hidden := _dig(1.0, 700.0)
	_net.clock = 712.0
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.check(hidden.mode != Mode.RISE, "it climbed long ago and goes at once")
	_net.clock = INF
	_reset()
	return true


## The pieces of each chain: nothing jumps between them, the palms stay on the rim, and the last pose stands beside the hole.
func test_the_chains_of_all_kinds() -> bool:
	await _start()
	_reset()
	for k in ZombieKinds.KINDS.size():
		var kind := ZombieKinds.KINDS[k]
		var rim: float = ZombieClimb.data.big_rim if kind.has("boss") else ZombieClimb.data.rim
		for look in 6:
			var body: ZombieBody = _zombies.horde.create(k, look)
			for number in 16:
				var plan := ZombieClimb.new(kind.id, number, 0)
				var last := {}
				var clip := ""
				var worst := 0.0
				var off := 0.0
				var s := 0.0
				while plan.at(s):
					body.pose(plan.clip, plan.time)
					body.advance(0.0)
					var ahead := body.transform() * Vector3(0, 0, plan.out)
					for bone: String in ZombieRig.LARGE:
						var at := body.joint(bone) + ahead
						if last.has(bone) and plan.clip != clip:
							worst = maxf(worst, at.distance_to(last[bone]))
						last[bone] = at
					if plan.phase == ZombieClimb.Phase.BREAK and k != ZombieKinds.SIREN:
						for hand: String in ["hand_l", "hand_r"]:       # the wrist: a palm's length inside the rim
							off = maxf(off, absf(Vector2(last[hand].x, last[hand].z).length() - rim + 0.09 * body.size))
					clip = plan.clip
					s += 0.005
				t.check(worst < 0.03, "%s %d: a joint jumps by %.3f m between two pieces" % [body.look.id, number, worst])
				t.check(off < 0.06, "%s %d: a wrist is %.3f m from its place" % [body.look.id, number, off])
				t.check(last.head.y > (0.25 if kind.has("low") else 1.0) and Vector2(last.pelvis.x, last.pelvis.z).length() > 0.8, "%s %d stands beside the hole: head %.2f" % [body.look.id, number, last.head.y])
			_zombies.horde.dispose(body)
	# 8 walkers that start in the same moment: eight chains
	var seen := {}
	for id in range(40, 48):
		seen[ZombieClimb.new("walker", id, 7).steps.map(func(x: ZombieClimb.Step) -> String: return x.clip)] = true
	t.equal(seen.size(), 8, "no two of 8 walkers have the same chain")
	return true


func test_hits_in_the_hole() -> bool:
	await _start()
	_reset()
	_net.clock = 500.0
	var z := _dig(1.0, 498.6)
	_zombies._process(FRAME)
	t.equal(z.climb.phase, ZombieClimb.Phase.BREAK, "the head comes out")
	var length := z.climb.length()
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 40.0, "lost": 0.0, "part": 0.0})
	t.equal([z.mode, snappedf(z.climb.length() - length, 0.01)], [Mode.RISE, 0.25], "a hard hit stops it for 0.25 s and does not push it out")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 30.0, "lost": float(ZombieKinds.LEG_L), "part": 4.0})
	t.equal(z.climb.steps[-1].clip, "CrawlOut", "without a leg it crawls out")
	_net.clock = 512.0
	_zombies._process(FRAME)
	_zombies._process(FRAME)
	t.check(z.climb == null and z.mode == Mode.CRAWL or z.mode == Mode.WALK or z.mode == Mode.IDLE, "and goes on: %d" % z.mode)
	# an arm in the phase of the hand: back, then the other one
	_reset()
	_net.clock = 500.0
	z = _dig(1.0, 499.4)
	_zombies._process(FRAME)
	if z.climb.phase == ZombieClimb.Phase.HAND:
		length = z.climb.length()
		_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 65.0, "lost": float(ZombieKinds.ARM_R), "part": 3.0})
		t.check(z.climb.length() > length + 0.5, "it tries again: %.2f s, before %.2f" % [z.climb.length(), length])
	# death in the hole: it hangs there, no parts that fall
	_reset()
	_net.clock = 500.0
	z = _dig(1.0, 498.6)
	_zombies._process(FRAME)
	var body := z.body
	_net.event.emit({"t": "zdie", "z": float(z.id), "by": 2.0, "part": 0.0})
	t.check(body.ragdoll == null and body.shot.clip == "HangDead" and body in _zombies.horde.corpses, "it hangs on the edge")
	await _run(4.0)
	await _run(4.0)
	t.check(not body in _zombies.horde.bodies, "and is gone after some seconds")
	# the server takes one away that climbs: it sinks back
	_reset()
	_net.clock = 500.0
	z = _dig(1.0, 498.6)
	_zombies._process(FRAME)
	body = z.body
	_net.event.emit({"t": "zgone", "z": [float(z.id)]})
	t.check(body in _zombies.horde.bodies and not _zombies.all.has(z.id), "it is no zombie of the server any more, its body sinks back")
	await _run(3.0)
	t.check(not body in _zombies.horde.bodies, "then it is gone")
	_net.clock = INF
	_reset()
	return true


## The numbers of climb.json and the clips of the models are of one build.
func test_the_climb_file_fits_the_clips() -> bool:
	await _start()
	for k in ZombieKinds.KINDS.size():
		for look in 6:
			var body: ZombieBody = _zombies.horde.create(k, look)
			for place: Array in ZombieClimb.data.chains[ZombieKinds.KINDS[k].id]:
				for clip: String in place:
					t.check(clip.is_empty() or body.has(clip) and absf(body.rig.clips[clip][2] - float(ZombieClimb.data.pieces[clip].s)) < 0.01, "%s: the clip %s" % [body.look.id, clip])
			_zombies.horde.dispose(body)
	return true


## build_clips.py leaves out the clips that a skeleton never plays: no kind may miss one.
func test_no_kind_misses_a_clip() -> bool:
	await _start()
	for k in ZombieKinds.KINDS.size():
		var kind := ZombieKinds.KINDS[k]
		var need: Array = ["Idle1", "Idle2", "Stagger", "LieBack", "GetUpBack", "Crawl", "CrawlIdle", "CrawlAttack", "FallCrawl"] + kind.attacks + kind.walk
		if not kind.has("boss"):
			need += ["Bite", "Leap", "LeapLand"]
		if not kind.has("boss") and k != ZombieKinds.FAT:
			need += ["Hide", "Eat"]
		for add: Array in [["scream", "Scream"], ["spit", "Spit"], ["charge", "Charge"], ["charge", "Roar"]]:
			if kind.has(add[0]):
				need.append(add[1])
		if k in [ZombieKinds.SCREAMER, ZombieKinds.SIREN]:
			need.append("Weep")
		if k == ZombieKinds.SIREN:
			need.append("SirenRun")
		need += ["DoorRam", "DoorEnter"] if k in [ZombieKinds.BRUTE, ZombieKinds.GLUTTON] else ["DoorTest", "DoorHitR", "DoorHitL", "DoorReachR", "DoorReachL", "DoorEnter"]
		if not kind.has("boss"):
			need += ["DoorPressR", "DoorPressL", "DoorLow"]
		for look in 6:
			var body: ZombieBody = _zombies.horde.create(k, look)
			for clip: String in need:
				t.check(body.has(clip), "%s: the clip %s" % [body.look.id, clip])
			_zombies.horde.dispose(body)
	return true


## The worker measured each distant vertex. A second cutoff would undo the saved blends.
func test_the_crowd_keeps_the_weights_from_the_worker() -> bool:
	await _start()
	var body: ZombieBody = _zombies.horde.create(8, 0)
	for skin: Mesh in body.rig.looks[body.look.id]:
		var mat := skin.surface_get_material(0) as ShaderMaterial
		t.equal(mat.get_shader_parameter("distant_weights"), true, "the shader keeps the worker's blend")
	_zombies.horde.dispose(body)
	return true


## The way finder keeps one box and one round thing and makes them larger: the same triangles as those of a mesh of that size.
func test_the_triangles_of_a_shape_are_those_of_its_mesh() -> bool:
	var root := StaticBody3D.new()
	(t as SceneTree).root.add_child(root)
	root.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 1, -2))
	for size: Vector3 in [Vector3(1, 1, 1), Vector3(0.3, 2.4, 7.0)]:
		for round_: bool in [false, true]:
			var s := WayFinder.Solid.new()
			s.node = CollisionShape3D.new()
			root.add_child(s.node)
			var mesh: PrimitiveMesh
			if round_:
				var shape := CylinderShape3D.new()
				shape.radius = size.x
				shape.height = size.y
				s.shape = shape
				mesh = CylinderMesh.new()
				mesh.top_radius = size.x
				mesh.bottom_radius = size.x
				mesh.height = size.y
				mesh.radial_segments = 8
				mesh.rings = 0
			else:
				var shape := BoxShape3D.new()
				shape.size = size
				s.shape = shape
				mesh = BoxMesh.new()
				mesh.size = size
			var want := root.global_transform * mesh.get_faces()
			var got := WayFinder._faces(s)
			var worst := 0.0 if got.size() == want.size() and got.size() > 30 else INF
			for i in mini(got.size(), want.size()):
				worst = maxf(worst, got[i].distance_to(want[i]))
			t.check(worst < 1e-4, "%s of %s: %d corners, the largest difference is %f" % ["a round thing" if round_ else "a box", size, got.size(), worst])
	root.free()
	return true


## Most bodies are written without a transform: the same numbers as with it.
func test_an_upright_body_is_drawn_at_its_place() -> bool:
	await _start()
	var body: ZombieBody = _zombies.horde.create(0, 3)
	body.position = Vector3(12.5, -3.25, 40.0)
	body.sunk = 0.3
	var worst := 0.0
	for yaw: float in [0.0, 0.7, 2.9, -1.6, PI]:
		body.yaw = yaw
		var one := ZombieHorde.Crowd.new()
		var two := ZombieHorde.Crowd.new()
		one.level = 2.0
		two.level = 2.0
		_zombies.horde._put_upright(one, body)
		_zombies.horde._put_in(two, body.transform(), body.row, body.soil, body.shine)
		for i in 16:
			worst = maxf(worst, absf(one.data[i] - two.data[i]))
	t.check(worst < 1e-5, "the largest difference is %f" % worst)
	_zombies.horde._draw()
	for key: String in _zombies.horde._crowds:
		var level := 2.0 if key.ends_with("_2") else 1.0 if key.ends_with("_1") else 0.0
		t.check(_zombies.horde._crowds[key].level == level, "%s tells the shader its level" % key)
	_zombies.horde.dispose(body)
	return true


## Each kind in each mode, and at rest in each act, has a clip: a missing one is a script error in each frame.
func test_each_kind_has_a_clip_for_all_that_it_does() -> bool:
	await _start()
	_reset()
	var missing := {}
	var cases := 0
	var modes := Mode.values().filter(func(m: int) -> bool: return m != Mode.RISE)      # a climb has its own clips
	for k in ZombieKinds.KINDS.size():
		for look in [0, 1, 2, 3, 5, 9]:
			for act: int in [ZombieKinds.Act.NONE] + ZombieKinds.Act.values():
				for how: int in [ZombieKinds.How.FIELD, ZombieKinds.How.DEAD, ZombieKinds.How.HIDE, ZombieKinds.How.STAND]:
					for mode: int in modes if act == ZombieKinds.Act.NONE and how == ZombieKinds.How.FIELD else [Mode.HIDDEN]:
						for legs: int in [0, ZombieKinds.LEGS] if k < ZombieKinds.BRUTE else [0]:
							var z := Zombie.new({"id": 1.0 + look, "k": k, "v": look, "p": [20.0, 0.0, 20.0], "yaw": 0.0, "hp": 10.0, "max": 10.0, "lost": legs, "how": how, "own": 0})
							z.body = _zombies.horde.create(k, look)
							z.mode = mode
							z.shown = mode
							z.act = act
							z.goal = z.draw
							for speed: float in [0.0, 1.0]:
								z.velocity = Vector3(speed, 0, 0)
								var clip: String = _zombies._rest(z) if act >= ZombieKinds.Act.WANDER else "Idle1"
								cases += 1
								if not z.body.has(clip):
									missing["%s: %s" % [z.kind.id, clip]] = true
									continue
								_zombies._animate(z, 0.05)
								if z.body.base == null and z.body.shot == null or z.body.base and not z.body.has(z.body.base.clip):
									missing["%s, mode %d, how %d, act %d, lost %d" % [z.kind.id, mode, how, act, legs]] = true
							_zombies.horde.dispose(z.body)
	t.check(missing.is_empty(), "no clip for: %s" % ", ".join(missing.keys()))
	t.check(cases > 1000, "%d cases" % cases)
	_reset()
	return true


## A group that feeds can have a fat one or a boss in it: they stand there.
func test_each_kind_can_stand_at_the_food() -> bool:
	await _start()
	_reset()
	for k in ZombieKinds.KINDS.size():
		var z := _add(k, Vector3(20 + 3 * k, 0, 20))
		z.body = _zombies.horde.create(k, 0)
		z.act = ZombieKinds.Act.FEED
		z.goal = z.draw
		var id := z.id
		for turn in 2:
			z.id = turn
			t.check(z.body.has(_zombies._rest(z)), "kind %d has the clip %s" % [k, _zombies._rest(z)])
		z.id = id
		_zombies.horde.dispose(z.body)
		z.body = null
	_reset()
	return true


## A server with walls tells the stops, the lost arm and the first hand; the page does not guess.
func test_the_server_tells_the_climb() -> bool:
	await _start()
	_reset()
	_net.event.emit({"t": "welcome", "id": 1.0, "works": []})
	_net.clock = 500.0
	var z := _add(0, _world.player.position + Vector3(0, 0, -9), {"how": 1.0, "up": 498.6, "hold": [0.8, 1.1], "h1": true})
	_zombies._process(FRAME)
	var plan := ZombieClimb.new("walker", z.id, 0)
	t.check(absf(z.climb.length() - plan.length() - 0.5) < 0.01, "two stops of 0.25 s")
	var length := z.climb.length()
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 40.0, "lost": 0.0, "part": 0.0})
	t.equal(z.climb.length(), length, "a hard hit without `hold` stops nothing")
	_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": 39.0, "lost": 0.0, "part": 0.0, "hold": 1.4})
	t.check(absf(z.climb.length() - length - 0.25) < 0.01, "`hold` stops it")
	_net.event.emit({"t": "zgone", "z": [float(z.id)], "sink": true})
	t.equal(_zombies.all.size(), 0, "it goes back")
	_net.event.emit({"t": "welcome", "id": 1.0, "scars": [[7.0, 24.0, -0.96, -9.0, 1.0, 0.7]], "burrows": []})
	t.equal(_zombies.burrows.all.keys(), [7], "the old holes come with the join")
	_net.event.emit({"t": "burrow", "b": [{"id": 8.0, "p": [24.2, -0.96, -9.0], "r": 0.7, "g": 1.0, "st": "sign", "at": 503.0}]})
	t.equal(_zombies.burrows.all.keys(), [8], "a new one takes the place of an old one")
	_net.clock = INF
	_reset()
	return true


## 200 hits on zombies that climb: none hangs in the air, none is under the ground, all go on.
func test_200_hits_in_the_climb() -> bool:
	await _start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 120
	var hits := 0
	for round_ in 25:
		_reset()
		_net.clock = 500.0
		var z := _dig(1.0, 500.0)
		var kind := [0, 1, 2, 3, 4][round_ % 5] as int
		if kind:
			z = _add(kind, z.position + Vector3(3, 0, 0), {"how": 1.0, "up": 500.0, "lost": 24.0 if kind == 3 else 0.0})
		var hp := 1000.0
		for i in 8:
			_net.clock += rng.randf_range(0.1, 1.2)
			_zombies._process(FRAME)
			hp -= 5.0 if rng.randf() < 0.5 else 60.0
			_net.event.emit({"t": "zhurt", "z": float(z.id), "by": 2.0, "hp": hp, "lost": float(z.lost | ([0, 0, 0, 2, 4, 8][rng.randi() % 6] if kind != 2 else 0)), "part": float(rng.randi() % 6)})
			hits += 1
		var ground := z.hole.origin.y
		_net.clock += 14.0
		await _run(1.0)
		t.check(z.climb == null and z.mode != Mode.RISE and absf(z.position.y - ground) < 0.5, "round %d, kind %d: mode %d, %.2f m over its hole" % [round_, kind, z.mode, z.position.y - ground])
		var head := z.body.joint("head").y - z.position.y
		t.check(head > 0.1 and head < 2.2, "its head is at %.2f m" % head)
	t.equal(hits, 200, "hits")
	# while it is in the ground the soil stops a bullet
	_reset()
	_net.clock = 500.0
	var low := _dig(1.0, 499.7)
	_zombies._process(FRAME)
	var chest := low.body.joint("spine_02")
	await (t as SceneTree).physics_frame
	var eye := low.draw + Vector3(0, 1.6, 6)
	var soil := _world.ray(eye, chest, Site.LAYER_WORLD)
	t.check(chest.y < low.draw.y - 0.2 and soil and _zombies.hit(eye, soil.position).is_empty(), "a shot at the chest hits the ground first")
	_net.clock = INF
	_reset()
	return true


func test_the_card_of_an_assault() -> bool:
	var ev := {"t": "assault_end", "sec": "home", "won": true, "why": "", "waves": 3.0, "time": 242.0, "left": 0.0, "boss": 7.0, "players": [{"id": 1.0, "kills": 4.0, "closed": 1.0}, {"id": 2.0, "kills": 19.0, "closed": 0.0}], "pay": 400.0}
	var names := func(id: int) -> String: return ["", "Anna", "Juris"][id]
	var lines := AssaultResult.lines(ev, names)
	t.equal(lines.size(), 5, "waves and time, two players, the boss, the pay: %s" % [lines])
	t.check("4:02" in lines[0] and "Juris" in lines[1] and "19" in lines[1] and "Anna" in lines[2] and "400" in lines[4], "%s" % [lines])
	t.equal(AssaultResult.lines(ev.merged({"why": "feint"}, true), names), [] as Array[String], "a feint has no card")
	var lost := ev.merged({"won": false, "left": 23.0, "pay": 0.0}, true)
	t.check("23" in AssaultResult.lines(lost, names)[0], "how many are left")
	t.equal([AssaultResult.is_witness(lost, 5, true, false, true), AssaultResult.is_witness(lost, 1, true, false, true), AssaultResult.is_witness(ev, 5, true, false, true)], [true, false, false], "who left in time is a witness")
	return true


func test_the_music_follows_the_player() -> bool:
	t.equal(ZombieVoices.levels("prep", 90.0, 0), Vector2.ZERO, "the warning begins silent")
	t.check(absf(ZombieVoices.levels("prep", 30.0, 0).x - 0.6) < 0.001, "60 s later: 60 %")
	t.equal(ZombieVoices.levels("wave", 8.0, 20), Vector2.ZERO, "silence before the first hand")
	t.equal([ZombieVoices.levels("wave", INF, 0).y, ZombieVoices.levels("wave", INF, 6).y, ZombieVoices.levels("wave", INF, 30).y], [0.0, 0.5, 1.0], "the fight by the dead round the player")
	t.check(absf(ZombieVoices.levels("rest", INF, 5).x - 0.3) < 0.001 and ZombieVoices.levels("idle", INF, 5) == Vector2.ZERO, "rest and end")
	return true


func test_two_fights_at_one_time() -> bool:
	await _start()
	_reset()
	_hud.titles.clear()
	var siege := {"t": "siege", "wave": 1.0, "waves": 3.0, "left": 9.0, "total": 9.0, "lives": 5.0, "next": 0.0, "r": 250.0}
	var horde := siege.merged({"st": "wave", "kind": "horde", "at": [900.0, 0.0, 0.0]})
	var assault := siege.merged({"st": "wave", "kind": "assault", "sec": "manor", "at": [20.0, 0.0, 0.0], "lives": 0.0})
	for order: Array in [[horde, assault], [assault, horde]]:
		_net.event.emit({"t": "welcome", "id": 1.0})
		for ev: Dictionary in order:
			_net.event.emit(ev)
		t.equal([_zombies.state.get("kind"), _zombies.fight().get("sec"), _hud.siege.state.get("sec")], ["horde", "manor", null], "each has its own state")
		_net.event.emit(assault.merged({"st": "idle"}, true))
		t.equal([_zombies.state.st, _zombies.fight().st, _zombies.assaults.size()], ["wave", "idle", 0], "the assault goes on as numbers: no fight here, the horde stays")
	t.equal(_hud.titles, ["Wave 1", "Wave 1"], "one title for each wave here")
	var boss := _add(7, _world.player.position + Vector3(9, 0, -20), {"hp": 1300.0, "max": 2600.0, "own": 2.0})
	_net.event.emit({"t": "welcome", "id": 1.0, "zombies": [{"id": 900.0, "k": 7.0, "v": 0.0, "p": [30.0, 0.0, 0.0], "yaw": 0.0, "hp": 1300.0, "max": 2600.0, "how": 0.0, "own": 2.0}], "assaults": [assault.merged({"boss": [900.0]})]})
	await _run(0.05)
	t.check(not _zombies.all.has(boss.id) and _hud.sector.bosses.size() == 1 and _hud.siege.bosses.is_empty(), "a late join: the boss is in the block of the sector")
	_net.event.emit({"t": "nosiege", "why": "fight"})
	t.equal(_hud.notes.back()[1], "A fight for a sector runs", "why the button does nothing")
	for row: Array in [["still", "Nobody fought the dead any more"], ["time", "It lasted too long"], [null, "Wave 1 of 3"]]:
		_net.event.emit(siege.merged({"st": "wave", "at": [20.0, 0.0, 0.0]}))
		_net.event.emit(siege.merged({"st": "lost", "at": [20.0, 0.0, 0.0]}).merged({"why": row[0]} if row[0] else {}))
		t.equal(_hud.subs.back(), row[1], "why the siege is lost")
	_reset()
	return true


## A boss of a counter attack (#192): grey and safe until its chest is free, no way from its hole until it stands, its sounds in time.
func test_a_boss_climbs_out() -> bool:
	await _start()
	_reset()
	var at := _world.player.position + Vector3(0, 0, -14)
	_net.clock = 500.0
	_net.event.emit({"t": "burrow", "b": [{"id": 77.0, "p": [at.x, at.y, at.z], "r": 1.4, "g": 0.0, "st": "open", "at": 500.0}]})
	var z := _add(9, at, {"how": 1.0, "hp": 1020.0, "max": 1020.0, "b": 77.0, "up": 500.0, "ready": 503.4})
	_hud.sector.state = {"boss": [float(z.id)]}
	await _run(0.1)
	t.check(_zombies.burrows.all[77].quiet, "the hole leaves the sounds to the entrance")
	t.equal([_hud.sector.bosses.size(), _hud.sector.bosses[0].shut, _hud.sector.bosses[0].id], [1, true, z.id], "a grey bar")
	t.check(_zombies.car_bodies(at, 6.0).is_empty(), "a car does not hit it")
	var target := {"id": z.id, "part": "chest", "position": at + Vector3(0, 1, 0)}
	_zombies._last_hits.clear()
	t.equal(_zombies.shot(target, Vector3.FORWARD), [z.id, 0], "the server hears of the hit")
	t.check(_zombies._last_hits.is_empty(), "but it makes no wound")
	for x: float in [501.0, 502.1]:
		_net.clock = x
		await _run(0.05)
		t.check(_hud.sector.bosses[0].shut, "grey at %.1f s" % (x - 500.0))
	_net.clock = 502.2
	await _run(0.05)
	t.check(not _hud.sector.bosses[0].shut and z.mode == Mode.RISE, "red, and it still climbs")
	_zombies.shot(target, Vector3.FORWARD)
	t.equal(_zombies._last_hits.size(), 1, "now it can be hurt")
	t.check(Vector2(z.position.x - at.x, z.position.z - at.z).length() <= z.climb.reach(), "it is at its hole")
	t.check(absf(z.climb.length() - 3.4) < 0.001 and z.climb.begins == 0.0, "its climb has the time that the server gives it: %.2f s" % z.climb.length())
	for k: int in [ZombieKinds.BRUTE, ZombieKinds.GLUTTON]:
		var climb := ZombieClimb.new(ZombieKinds.KINDS[k].id, 1, 1, ZombieClimb.Start.FIRST)
		climb.fit(BossEntrance.CLIMB)
		climb.at(BossEntrance.CHEST - 0.05)
		var before := climb.phase
		climb.at(BossEntrance.CHEST + 0.05)
		t.equal([before, climb.phase], [ZombieClimb.Phase.BREAK, ZombieClimb.Phase.HAUL], "it can be hurt when its chest is free")
	t.equal(z.scene, BossEntrance.SHOWS[9].filter(func(s: Dictionary) -> bool: return s.at <= 2.2).size(), "each part of its entrance came once")
	_net.clock = 503.5
	await _run(4.0, func() -> bool: return z.mode != Mode.RISE)
	t.check(z.mode != Mode.RISE and _zombies.car_bodies(z.draw, 6.0).size() == 1, "it hunts")
	# each one has at most 36 particles, 5 of them are the dust of the hole
	for k in BossEntrance.SHOWS:
		var n := BossEntrance.SHOWS[k].reduce(func(sum: int, s: Dictionary) -> int: return sum + s.get("chips", 0) + s.get("dust", 0), 0) as int
		t.check(n <= 31, "kind %d: %d particles" % [k, n])
	_reset()
	return true


## Who joins in the middle of a climb has its pose of this moment, and hears nothing of the past.
func test_a_late_page_sees_the_climb_of_a_boss() -> bool:
	await _start()
	# a body that nobody sees rests for up to 0.5 s, a far one for 0.05 s: this one is so near that it always moves
	var near := Vector3(0, 0, -9)
	for since: float in [0.4, 1.7, 2.9]:
		_reset()
		_net.clock = 800.0 + since
		var z := _add(7, _world.player.position + near, {"how": 1.0, "hp": 850.0, "max": 850.0, "up": 800.0, "ready": 803.4, "own": 2.0})
		await _run(0.034)
		z.climb.at(_net.clock - 800.0)
		t.check(z.body.shot != null and z.body.shot.clip == z.climb.clip and absf(z.body.shot.time - z.climb.time) <= FRAME * 3.0, "%.1f s: %s is at %s" % [since, z.climb.clip, z.body.shot.time if z.body.shot else null])
	# far away it has its own pose in its first frame, not that of the body that had the row before
	_reset()
	_net.clock = 801.7
	var camera := _world.get_viewport().get_camera_3d()
	var z := _add(7, camera.global_transform * Vector3(0, -1, -40), {"how": 1.0, "hp": 850.0, "max": 850.0, "up": 800.0, "ready": 803.4, "own": 2.0})
	_zombies._process(FRAME)
	z.climb.at(1.7)
	t.check(z.body.visible and z.body.posed and z.body.shot.clip == z.climb.clip and absf(z.body.shot.time - z.climb.time) <= FRAME, "40 m away: %s, %s" % [z.body.visible, z.body.shot.time])
	_reset()
	return true


## Who came out of the ground gets up from the ground after a vehicle, and does not climb again.
func test_a_vehicle_after_a_climb() -> bool:
	await _start()
	_reset()
	_net.clock = 500.0
	var z := _add(0, _world.player.position + Vector3(0, 0, -14), {"how": 1.0, "up": 500.0, "hp": 200.0, "max": 200.0})
	await _run(0.1)
	_zombies.run_over(z.id, Vector3(0, 1, -3), z.draw, 20.0, false)
	t.check(z.climb != null and z.mode == Mode.RISE, "a vehicle does not push it out of its hole")
	_net.clock = 510.0
	await _run(0.2)
	t.check(z.climb == null and z.mode != Mode.RISE, "it is out")
	_zombies.run_over(z.id, Vector3(0, 1, -3), z.draw, 20.0, false)
	await _run(ZombieBrain.FELLED_S + 0.3)
	t.check(z.mode == Mode.RISE and z.climb == null and z.body.shot.clip == "GetUpBack", "it gets up")
	_reset()
	return true


## The way of a dead of the land is the one of the server.
func test_the_slow_way_is_that_of_the_server() -> bool:
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/walk.json"))
	var worst := 0.0
	for c: Dictionary in cases:
		var w := ZombieStroll.new(c.walk)
		w.at(c.t)
		worst = maxf(worst, maxf(maxf(absf(w.x - c.at[0]), absf(w.y - c.at[1])), maxf(absf(w.z - c.at[2]), absf(w.yaw - c.at[3]))))
	t.check(cases.size() >= 40 and worst < 1e-5, "%d places of walk.json: the worst is %f m away" % [cases.size(), worst])
	return true


## The dead of a held sector (#185): the page shows them by the clock and sends nothing of them, until one wakes up.
func test_the_dead_of_the_land() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	_net.clock = 1000.0
	var sleeps := {"how": 4.0, "own": 0.0, "deep": true, "act": [0.0, [at.x, at.y, at.z], 0.0]}
	var a := at + Vector3(-3, 0, -14)
	var z := _add(0, a, sleeps.merged({"walk": [a.x, a.y, a.z, a.x + 9.0, a.y, a.z, 7.0, 0.0]}))
	var places: Array[Vector3] = []
	for i in 40:
		_net.clock += 1.0
		await _run(0.02)
		places.append(z.draw)
		_net.sent.clear()
	var far := places.reduce(func(m: float, p: Vector3) -> float: return maxf(m, p.distance_to(places[0])), 0.0) as float
	t.check(far > 2.0 and places.all(func(p: Vector3) -> bool: return absf(p.z - a.z) < 0.6 and p.x > a.x - 0.1 and p.x < a.x + 9.1), "it walks its way: %.1f m" % far)
	t.check(_net.frames.is_empty(), "no pose goes out")
	# it sees the player in front of it, and not one behind it
	_reset()
	var back := _add(0, at + Vector3(0, 0, -9), sleeps)
	await _run(1.0)
	t.equal(_net.of("zwake").size(), 0, "he is behind it")
	back.yaw = PI
	await _run(2.5)      # the sight is gradual
	t.check(_net.of("zwake").size() > 0 and _net.of("zwake")[0].z == back.id, "now it sees him")
	t.equal(back.mode, Mode.HIDDEN, "but the server decides")
	# the server wakes the one on its way: it goes on from where it is
	_reset()
	a = at + Vector3(4, 0, -12)
	z = _add(0, a, sleeps.merged({"walk": [a.x, a.y, a.z, a.x - 9.0, a.y, a.z, 11.0, 0.0]}))
	_net.clock += 9.0
	await _run(0.3)
	var was := z.draw
	_net.event.emit({"t": "zown", "z": [[float(z.id), 1.0]]})
	_net.event.emit({"t": "zactivity", "z": [[float(z.id), 5.0, [at.x, at.y, at.z], 1009.0]]})
	_net.event.emit({"t": "zwake", "z": float(z.id)})
	await _run(0.1)
	t.check(z.draw.distance_to(was) < 0.4, "no jump: %.2f m" % z.draw.distance_to(was))
	await _run(2.5)
	t.check(z.mode == Mode.WALK and z.position.distance_to(at) < was.distance_to(at) - 0.8, "it hunts him: %d, %.1f m, was %.1f" % [z.mode, z.position.distance_to(at), was.distance_to(at)])
	t.check(not _net.frames.is_empty(), "this page moves it")
	return true


## One that slept for a time hunts at once: it does not stand for as long as it slept (#185).
func test_a_sleeper_hunts_at_once() -> bool:
	await _start()
	_reset()
	_net.clock = 1000.0
	var at := _world.player.position
	_net.alive = false
	var a := at + Vector3(0, 0, -12)
	var z := _add(0, a, {"how": 4.0, "own": 0.0, "deep": true, "act": [1.0, [a.x, a.y, a.z], 0.0]})
	await _run(6.0)
	_net.alive = true
	var was := z.position
	_net.event.emit({"t": "zown", "z": [[float(z.id), 1.0]]})
	_net.event.emit({"t": "zactivity", "z": [[float(z.id), 5.0, [at.x, at.y, at.z], 1000.0]]})
	_net.event.emit({"t": "zwake", "z": float(z.id)})
	await _run(3.0)
	t.check(z.position.distance_to(was) > 0.8, "it goes after 6 s of sleep: %.2f m" % z.position.distance_to(was))
	_reset()
	return true


## A noise: a resident turns its head, goes to look, searches, and loses a player that hides (#185).
func test_a_resident_looks_for_him() -> bool:
	await _start()
	_reset()
	_net.clock = 1000.0
	var at := _world.player.position
	_net.alive = false                  # nobody to see
	var a := at + Vector3(0, 0, -9)
	var z := _add(0, a, {"how": 2.0, "own": 0.0, "deep": true, "act": [1.0, [a.x, a.y, a.z], 0.0]})
	await _run(0.3)
	t.equal(z.mode, Mode.DEAD, "it sleeps")
	var noise := a + Vector3(6, 0, 0)
	var say := func(act: float, to: Vector3) -> void: _net.event.emit({"t": "zactivity", "z": [[float(z.id), act, [to.x, to.y, to.z], 1000.0]]})
	say.call(3.0, noise)
	await _run(1.4)
	t.check(absf(angle_difference(z.yaw, -PI / 2)) < 0.1 and z.draw.distance_to(a) < 0.5, "it got up and looks there, and it did not go: %.2f" % z.yaw)
	t.check(_net.frames.is_empty(), "no page moves it")
	say.call(4.0, noise)
	_net.event.emit({"t": "zown", "z": [[float(z.id), 1.0]]})
	await _run(3.0)
	var gone := z.position.distance_to(a)
	t.check(gone > 0.9 and gone < 4.0 and _net.of("zwake").is_empty(), "it walks there slowly: %.1f m" % gone)
	await _run(5.0)
	t.check(z.position.distance_to(noise) < 1.6, "it is there: %.1f m" % z.position.distance_to(noise))
	# it sees him, and the server lets it hunt
	_net.alive = true
	z.yaw = atan2(z.position.x - at.x, z.position.z - at.z)
	z.goal = at
	await _run(1.2)
	t.check(_net.of("zwake").size() > 0, "it sees him")
	t.check(_net.of("zatk").is_empty() and z.seeks(), "it does not hunt without the word of the server")
	say.call(5.0, at)
	_net.event.emit({"t": "zwake", "z": float(z.id)})
	await _run(14.0, func() -> bool: return _net.of("zatk").size() > 0)
	t.check(_net.of("zatk").size() > 0, "now it attacks")
	# he is not there any more
	_net.sent.clear()
	_world.player.position = at + Vector3(0, -30, 0)
	await _run(4.5)
	t.check(_net.of("zlost").size() > 0, "it lost him")
	# it is at home again: the clock moves it, not this page
	var p := z.draw
	_net.event.emit({"t": "zown", "z": [[float(z.id), 0.0]]})
	_net.event.emit({"t": "zactivity", "z": [[float(z.id), 0.0, [p.x, p.y, p.z], 1000.0, [p.x, p.y, p.z, p.x + 8.0, p.y, p.z, 7.0, 0.0]]]})
	await _run(0.2)
	_net.frames.clear()
	await _run(1.2)
	t.check(z.idles() and z.stroll != null and _net.frames.is_empty(), "no page moves it any more")
	_reset()
	return true


## Of a hundred those far away take cheap steps (#223): they come as fast as before, they stay on the ground, and no wall lets them through.
func test_many_from_far_away() -> bool:
	await _start()
	var tree := t as SceneTree
	var stage := StaticBody3D.new()
	for box: AABB in [AABB(Vector3(-100, -1, -100), Vector3(200, 1, 200)), AABB(Vector3(-90, 0, -30), Vector3(180, 4, 0.4))]:
		var form := CollisionShape3D.new()
		form.shape = BoxShape3D.new()
		form.shape.size = box.size
		form.position = box.get_center()
		stage.add_child(form)
	_world.add_child(stage)
	stage.position = Vector3(1500, 20, 1500)
	await tree.physics_frame
	await tree.physics_frame
	var at := stage.position
	_reset(at)
	var list: Array[Zombie] = []
	for i in 100:
		list.append(_add(0 if i < 50 else i % 2, at + Vector3(-37.0 + 1.5 * (i % 50), 0, (40.0 if i < 50 else -44.0) + randf()), {"own": 1.0}))
	await _run(8.0)
	var cheap := list.filter(func(z: Zombie) -> bool: return z.cheap).size()
	t.check(cheap > 50, "most of them are far: %d" % cheap)
	var open := list.slice(0, 50)
	t.check(open.all(func(z: Zombie) -> bool: return z.position.distance_to(at) < 40.0), "over the open ground they come nearer")
	t.check(list.all(func(z: Zombie) -> bool: return absf(z.position.y - at.y) < 0.15), "on the ground")
	t.check(list.all(func(z: Zombie) -> bool: return z.draw.distance_to(z.position) < 1.2), "the picture is where they are")
	t.check(list.slice(50).all(func(z: Zombie) -> bool: return z.position.z < at.z - 29.8), "nobody goes through the wall")
	# a way that leads through it: the finder does not know a new wall yet
	var brain := _zombies.brain as ZombieBrain
	var z := list[51]
	for kind in 2:
		for i in 40:
			z.position = at + Vector3(0, 0, -31.2 + 0.02 * i)
			z.velocity = Vector3(0, 0, 5.0)
			z.yaw = PI
			z.side_time = 0.0
			z.way = PackedFloat32Array([at.x, at.y, at.z - 20.0, -1.0, 0.0] if kind else [])
			z.way_at = 0
			brain._hunt = brain.prey
			if not brain._stride(z, 0.2, at, 30.0):
				brain._move(z, 0.2)
			t.check(z.position.z < at.z - 29.8, "a step of 0.2 s from %.2f m before the wall stops there, %s way: %.2f" % [1.2 - 0.02 * i, "with a" if kind else "without a", z.position.z - at.z])
	stage.queue_free()
	_reset()
	return true


## The server takes 50 poses in a message, and a page can have more zombies.
func test_the_poses_of_a_large_horde() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	for i in 120:
		_add(0, at + Vector3(-6.0 + 1.2 * (i % 10), 0, -9.0 - 1.2 * (i / 10)))
	_zombies._full_in = 0.0
	_net.frames.clear()
	_zombies._send_poses()
	var ids := {}
	for f in _net.frames:
		t.check(f[1] <= 50 and f.size() == 2 + 17 * f[1], "a message of %d" % f[1])
		for i in f[1]:
			ids[f.decode_u16(2 + 17 * i)] = true
	t.equal(ids.size(), 120, "each zombie once")
	_reset()
	return true


func test_poses_follow_the_jump() -> bool:
	await _start()
	_reset()
	# _animate normally runs after begin has read the camera for this frame.
	# The previous siege can have ended kilometres from the test jump.
	_zombies.horde.begin(0.0)
	for kind: int in [0, 5]:
		# A pose test needs no spawn event and must leave the siege's ID counter alone.
		var z := Zombie.new({"id": 901 + kind, "k": kind, "v": 0, "p": [24, -0.96, -12],
			"yaw": 0.0, "hp": 100.0, "max": 100.0, "how": 0, "own": _net.my_id})
		var body: ZombieBody = _zombies._body(z)
		t.check(body.has("Leap") and body.has("LeapLand"), "both jump clips are retained")
		z.mode = Mode.AIR
		for seconds: float in [0.49, 0.58, 0.675, 0.95]:
			for hz: int in [10, 30, 60]:
				var frames := ceili(hz * seconds)
				for i in frames:
					var progress := i / (seconds * hz)
					z.hop = {"t": progress, "dur": seconds}
					_zombies._animate(z, 1.0 / hz)
					t.check(is_equal_approx(body.base.time, body.base.length * progress), "the owner follows the arc at %d Hz" % hz)
				body.play("LeapLand", 1.0, 0.05)
				z.mode = Mode.WALK
				z.velocity = Vector3(3, 0, 0)
				var landing := body.shot
				_zombies._animate(z, 0.12)
				t.check(body.shot == landing, "let the knees take the impact")
				_zombies._animate(z, 0.06)
				_zombies._animate(z, FRAME)
				t.check(body.shot == null, "pass the weight to the next stride")
				z.mode = Mode.AIR
		# The network has no takeoff timestamp. A new owner can still
		# have an old hop dictionary when a different page takes over.
		z.own = 2
		z.hop = {"t": 0.67}
		_zombies._animate(z, FRAME)
		t.equal(body.base.time, 0.0, "a remote jump starts at takeoff")
		_zombies._animate(z, 0.29 if kind == 5 else 0.475)
		t.check(is_equal_approx(body.base.time, body.base.length * 0.5), "the observer sees the apex")
		_zombies._animate(z, 1.0)
		t.check(body.base.time / body.base.length > 0.999, "a late packet does not replay the jump")
		z.mode = Mode.WALK
		z.velocity = Vector3.ZERO
		_zombies._animate(z, 0.23)
		_zombies._animate(z, FRAME)
		t.check(body.shot and body.shot.clip == "LeapLand", "the observer sees a landing at rest")
		_zombies.horde.dispose(body)
	_reset()
	return true


func test_messages() -> bool:
	await _start()
	_reset()
	var at := _world.player.position
	var own := _add(3, at + Vector3(3, 0, -9))
	var other := _add(1, at + Vector3(-3, 0, -9), {"own": 2.0})
	await _run(1.0)
	var frame: PackedByteArray = _net.frames[0]
	t.equal([frame[0], frame[1], frame.size(), frame.decode_u16(2), frame[18]], [9, 1, 19, own.id, Mode.CRAWL], "frame 9: the own zombie with its mode")
	t.check(absf(frame.decode_s32(4) / 100.0 - (at.x + 3)) < 1.0, "its place")
	# frame 8 moves the zombie of the other page
	var data := PackedByteArray()
	data.resize(28)
	data[0] = 8
	data.encode_double(1, 10.0)
	data[9] = 1
	data.encode_u16(10, other.id)
	for i in 3:
		data.encode_s32(12 + 4 * i, roundi((at + Vector3(-3, 0, -8))[i] * 100.0))
	data.encode_s16(24, 15000)
	data[26] = Mode.RUN
	_net.zombies.emit(data)
	await _run(0.05)
	t.check(other.draw.distance_to(at + Vector3(-3, 0, -8)) < 0.02 and absf(other.yaw - 1.5) < 0.001 and other.mode == Mode.RUN, "frame 8 puts it there: %s" % other.draw)
	_net.event.emit({"t": "zown", "z": [[float(other.id), 1.0]]})
	await _run(1.5)
	t.check(other.position.distance_to(at + Vector3(-3, 0, -8)) > 1.0, "with a new owner it goes on from there")
	# the siege for the HUD
	var boss := _add(7, at + Vector3(9, 0, -20), {"hp": 1300.0, "max": 2600.0, "own": 2.0})
	_net.event.emit({"t": "siege", "st": "prep", "wave": 0.0, "waves": 10.0, "left": 0.0, "total": 0.0, "lives": 5.0, "next": 60.0, "boss": [], "from": [[0.0, 0.0, 90.0]]})
	t.equal(_hud.siege.state.st, "prep", "the HUD gets the state")
	_net.event.emit({"t": "siege", "st": "wave", "wave": 3.0, "waves": 10.0, "left": 23.0, "total": 23.0, "lives": 5.0, "next": 0.0, "boss": [float(boss.id)]})
	await _run(0.05)
	t.equal([_hud.siege.bosses.size(), _hud.siege.bosses[0].hp, _hud.siege.bosses[0].max], [1, 1300.0, 2600.0], "… and the health of the boss")
	t.equal(_zombies.siege_can(), "stop", "the siege can be stopped")
	_net.event.emit({"t": "zgone", "z": [float(boss.id)]})
	t.check(not _zombies.all.has(boss.id), "a zombie that is gone")
	# tiles come and go while no zombie is there: the ways keep nothing of them
	var ways: WayFinder = _zombies.ways
	var known := [ways._solids.size(), ways._doors.size(), ways._away.size()]
	for i in 3:
		var tile := Node3D.new()
		for solid in 4:
			var body := StaticBody3D.new()
			body.collision_layer = Site.LAYER_WORLD
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			body.add_child(shape)
			tile.add_child(body)
		_world.add_child(tile)
		t.equal(ways._solids.size(), known[0] + 4, "the bodies of a tile are known")
		tile.free()
	t.equal([ways._solids.size(), ways._doors.size(), ways._away.size()], known, "… and forgotten with it, without a zombie")
	_net.closed.emit("")
	t.check(_zombies.all.is_empty() and _zombies.state.st == "idle", "the end of the game clears all")
	_world.queue_free()
	for i in 3:
		await (t as SceneTree).process_frame
	return true
