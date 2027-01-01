class_name JobThings
extends Node3D
## What the tools leave on the map: detonators, snares, bait, searchlights, and the circuits that an electrician switched. The models are in job_kit.glb (blender/build_job_kit.py of
## kalkune-16); the lamps of a circuit go off and on in `lamps`, `territory` shows its own.

const MODELS := {"detonator": "job_detonator", "snare": "job_snare", "bait": "job_bait", "lamp": "job_lamp"}
const HELD := {"detonator": "job_detonator", "snare": "job_snare", "bait": "job_bait", "lamp": "job_lamp", "fuse": "job_fuse", "bag": "job_bag", "lift": "job_bag"}
const SHUT := "job_snare_shut"
const SEEN := 60.0                 ## m
const REACH := 2.2
const SPARK := 2                   ## pictures of fx.gd
const SMOKE := 17

class Thing:
	var id := 0
	var k := ""
	var by := 0
	var at := Vector3.ZERO
	var yaw := 0.0
	var until := 0                 ## ms, 0 = it waits
	var node: Node3D
	var light: SpotLight3D

var all: Dictionary[int, Thing] = {}

var _world: World
var _combat: Combat
var _range := 20.0
var _cone := 0.866
var _sight := 0.5
var _bait := 20.0
var _shut: Array[Array] = []       ## [node, ms]: snares that closed


func _init(world: World, combat: Combat) -> void:
	_world = world
	_combat = combat
	name = "JobThings"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func clear() -> void:
	for id: int in all.keys():
		_drop(id)
	for s in _shut:
		s[0].queue_free()
	_shut.clear()


func add(ev: Dictionary, rules: Dictionary, first := false) -> void:
	_drop(int(ev.id))
	_range = float(rules.lamp.range)
	_cone = cos(deg_to_rad(float(rules.lamp.angle)))
	_sight = float(rules.bait.sight)
	var n := Thing.new()
	n.id = int(ev.id)
	n.k = ev.k
	n.by = int(ev.by)
	n.at = Combat.vec(ev.p)
	n.yaw = float(ev.yaw)
	n.until = Time.get_ticks_msec() + int(float(ev.left) * 1000.0) if ev.has("left") else 0
	all[n.id] = n
	if n.k == "fuse":
		var lamps := _world.module(&"lamps")
		if lamps:
			lamps.cut(n.id, n.at, float(rules.fuse.stair if ev.has("i") else rules.fuse.street), ev.on, ev.has("i"))
		if not first:
			_combat.sound(&"play", ["spark", n.at])
		return
	_dress(n)
	if first:
		return
	match n.k:
		"detonator": _combat.sound(&"play", ["claymore_set", n.at, 0.7])
		"snare": _combat.sound(&"play", ["nade_lever", n.at, 0.6])
		"bait": _combat.sound(&"play", ["nade_bounce_soft", n.at])
		"lamp": _combat.sound(&"play", ["light_click", n.at])


## The models can come after the first things.
func dress() -> void:
	for n: Thing in all.values():
		_dress(n)


func _dress(n: Thing) -> void:
	if n.node or not MODELS.has(n.k):
		return
	if _combat.models.has(MODELS[n.k]):
		n.node = _put(MODELS[n.k], n.at, n.yaw)
	if n.k == "lamp" and n.light == null:
		n.light = SpotLight3D.new()
		n.light.spot_range = _range * 1.25
		n.light.spot_angle = rad_to_deg(acos(_cone))
		n.light.light_energy = 14.0
		n.light.light_color = Color("fff0cf")
		n.light.shadow_enabled = false
		add_child(n.light)
		n.light.transform = Transform3D(Basis(Vector3.UP, n.yaw) * Basis(Vector3.RIGHT, -0.08), n.at + Vector3(0, 0.85, 0) + Basis(Vector3.UP, n.yaw) * Vector3(0, 0, -0.15))


func _put(title: String, at: Vector3, yaw: float) -> Node3D:
	var node := _combat.models.held(title)
	var hit := _world.ray(at + Vector3(0, 0.4, 0), at - Vector3(0, 0.4, 0), Site.LAYER_WORLD)
	var up: Vector3 = hit.normal if hit and hit.normal.y > 0.6 else Vector3.UP
	node.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw), at)
	add_child(node)
	return node


func remove(ev: Dictionary) -> void:
	var n: Thing = all.get(int(ev.id))
	if n == null:
		return
	if ev.why == "sprung":
		_combat.sound(&"play", ["nade_pin", n.at, 0.8])
		if _combat.models.has(SHUT):
			_shut.append([_put(SHUT, n.at, n.yaw), Time.get_ticks_msec() + 12000])
	elif ev.why == "taken":
		_combat.sound(&"play", ["weapon_pickup", n.at, 0.6])
	_drop(n.id)


func _drop(id: int) -> void:
	var n: Thing = all.get(id)
	if n == null:
		return
	all.erase(id)
	if n.node:
		n.node.queue_free()
	if n.light:
		n.light.queue_free()
	if n.k == "fuse":
		var lamps := _world.module(&"lamps")
		if lamps:
			lamps.uncut(id)


## It goes off: a crack, a flash and smoke, and no harm. The one of the night shift knocks at its place.
func bang(ev: Dictionary, _rules: Dictionary) -> void:
	var at := Combat.vec(ev.p)
	if ev.quiet:
		_combat.sound(&"play", ["door_try", at, 0.8])
		return
	_combat.sound(&"play", ["claymore_blast", at, 0.9, 0.0, null, 1.5])
	_combat.flash("c4", at + Vector3(0, 0.15, 0), 0.25)
	_combat.fx_call(&"particles", [{"n": 26, "p": at + Vector3(0, 0.05, 0), "v": Vector3(0, 2.4, 0), "spread": 2.2, "tile": SPARK, "color": 0xffb050, "alpha": 2.4, "size": 0.02, "size_jitter": 0.6, "life": [0.2, 0.5], "gravity": 1.0, "drag": 0.6, "stretch": 0.05, "additive": true}])
	_combat.fx_call(&"particles", [{"n": 9, "p": at + Vector3(0, 0.1, 0), "dir": Vector3.UP, "cone": 0.9, "speed": [0.6, 2.4], "tile": SMOKE, "color": 0xb8b4ac, "alpha": 0.5, "size": [0.15, 1.1], "life": [1.0, 2.2], "drag": 2.4, "gravity": -0.02, "spin": 0.8}])


func step(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var eye := _combat.view.origin
	for n: Thing in all.values():
		if n.node:
			n.node.visible = n.at.distance_squared_to(eye) < SEEN * SEEN
		if n.light:
			n.light.visible = n.at.distance_squared_to(eye) < 150.0 * 150.0
	for i in range(_shut.size() - 1, -1, -1):
		if now > _shut[i][1]:
			_shut[i][0].queue_free()
			_shut.remove_at(i)


func lit_at(p: Vector3) -> bool:
	for n: Thing in all.values():
		if n.k == "lamp" and n.at.distance_to(p) <= _range:
			var way := p - n.at
			if -way.x * sin(n.yaw) - way.z * cos(n.yaw) >= _cone * Vector2(way.x, way.z).length():
				return true
	return false


## One that the bait called: it goes there, or it feeds there.
func sight_of(zid: int) -> float:
	var zombies := _world.module(&"zombies")
	var z: Zombie = zombies.all.get(zid) if zombies else null
	if z and z.act in [ZombieKinds.Act.LOOK, ZombieKinds.Act.FEED]:
		for n: Thing in all.values():
			if n.k == "bait" and Vector2(n.at.x - z.goal.x, n.at.z - z.goal.z).length() < 1.0:
				return _sight
	return 1.0


## He has a detonator that waits for his hand.
func waits(id: int) -> bool:
	return all.values().any(func(n: Thing) -> bool: return n.k == "detonator" and n.by == id and n.until == 0)


func aimed(from: Vector3, to: Vector3, id: int) -> Thing:
	var best: Thing = null
	var least := REACH
	for n: Thing in all.values():
		if n.k != "detonator" or n.by != id:
			continue
		var pair := Geometry3D.get_closest_points_between_segments(from, from + from.direction_to(to) * REACH, n.at, n.at + Vector3(0, 0.15, 0))
		var d := from.distance_to(pair[0])
		if pair[0].distance_to(pair[1]) < 0.25 and d < least:
			least = d
			best = n
	return best

