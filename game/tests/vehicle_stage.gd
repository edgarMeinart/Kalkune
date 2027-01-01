extends RefCounted
## The module `vehicles` on a flat road for the tests, with stand-ins for the other modules: `_join` gives this page two cars and a BTR.

const Ground := preload("res://tests/driving_ground.gd")

## The module `net` without a link.
class Net extends Node:
	signal event(ev: Dictionary)
	signal cars(data: PackedByteArray)
	signal closed(reason: String)
	signal snapshot(data: PackedByteArray)
	signal mode_changed(mode: String, problem: String)
	var my_id := 7
	var mode := "play"
	var alive := true
	var time := INF
	var clock := INF             ## of the server
	var seated := false
	var lean := false
	var look := 0
	var weapon := 255
	var player_name := "me"
	var sent: Array[Dictionary] = []
	var frames: Array[PackedByteArray] = []

	func server_time() -> float:
		return clock

	func send(ev: Dictionary) -> void:
		sent.append(ev)

	func send_car(frame: PackedByteArray) -> void:
		frames.append(frame)

	func got(type: String) -> Array[Dictionary]:
		return sent.filter(func(ev: Dictionary) -> bool: return ev.t == type)

## Somebody who stands before a car.
class Players extends Node:
	var bodies: Object = null
	var who := {"id": 9, "feet": Vector3(0, -50, 0), "velocity": Vector3.ZERO, "crouched": false, "prone": false, "seat": {}}
	var look := Vector2.ZERO

	func living() -> Array[Dictionary]:
		return [who]

	func hit(from: Vector3, to: Vector3, _skip := -1) -> Dictionary:
		var at: Vector3 = Geometry3D.get_closest_point_to_segment(who.feet + Vector3(0, 1.2, 0), from, to)
		return {"id": 9, "part": "chest", "position": at, "dist": from.distance_to(at)} if at.distance_to(who.feet + Vector3(0, 1.2, 0)) < 0.3 else {}

	func get_player(_id: int) -> Object:
		return null

	func name_of(id: int) -> String:
		return "#%d" % id

	func struck(_id: int, _part: String, _at: Vector3, _way: Vector3, _w: int) -> void:
		pass

## What is seen and heard: the calls of the vehicles to `fx` and `audio`.
class Senses extends Node:
	var calls: Array[Array] = []

	func particles(spec: Dictionary) -> void:
		calls.append(["particles", spec.get("tile", 0), spec])

	func sparks(at: Vector3, _way: Vector3, _count: int, _speed: Variant = null, _size := 0.0) -> void:
		calls.append(["sparks", at])

	func impact(a: Variant, b: Variant, _c: Variant = null, _d: Variant = null, _e: Variant = null, _f: Variant = null) -> void:
		calls.append(["impact", a, b])

	func ricochet(_a: Variant, _b: Variant, _c: Variant, _d: Variant = null) -> bool:
		return false

	func play(title: String, at: Variant = null, _level := 1.0, _delay := 0.0, _to: Variant = null, _rate := 1.0) -> void:
		calls.append(["play", title, at])

	func blast(_a: Variant, _b: Variant = null, _c: Variant = null) -> void:
		pass

	func armor_hit(at: Vector3) -> void:
		calls.append(["armor_hit", at])

	func count(what: String, first: Variant = null) -> int:
		return calls.filter(func(c: Array) -> bool: return c[0] == what and (first == null or c[1] == first)).size()

## The module `weapons`: the streaks of the bullets.
class Weapons extends Node:
	class Streaks extends RefCounted:
		var bright := 0
		var all := 0

		func streak(_a: Vector3, _b: Vector3, is_bright: bool, _seconds := 0.0, _heavy := 1.0) -> void:
			all += 1
			bright += int(is_bright)

	var shots := Streaks.new()
	var view_offset := Vector2.ZERO
	var page_open := false
	var armor := 0.0

## Water with its surface at the height `level`, east of x = `shore`.
class Water extends Node:
	var level := -100.0
	var shore := INF

	func water_depth(at: Vector3) -> float:
		return maxf(0.0, level - at.y) if at.x > shore else 0.0

var t: Object
var _place: SubViewport
var _ground: Node3D
var _world: World
var _v: Node
var _net: Net
var _players: Players
var _water: Water
var _fx := Senses.new()
var _audio := Senses.new()
var _weapons := Weapons.new()


func _room() -> SubViewport:
	if _place == null:
		_place = Ground.room(t)
	return _place


func _start() -> void:
	Ground.fast(3)
	if _ground:
		_ground.queue_free()
		_ground = null
	if _world:
		return
	_world = World.new()
	_room().add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	_world.site = Site.new()
	_world.add_child(_world.site)
	player.world = _world
	player.site = _world.site
	player.active = true
	var road := StaticBody3D.new()
	road.collision_layer = 1
	road.set_meta("surface", "asphalt")
	road.add_child(Chassis._box(AABB(Vector3(-300, -2, -300), Vector3(600, 2, 600))))
	_world.add_child(road)
	_net = Net.new()
	_players = Players.new()
	_water = Water.new()
	for m: Array in [[&"net", _net], [&"players", _players], [&"plants", _water], [&"fx", _fx], [&"audio", _audio], [&"weapons", _weapons]]:
		_world.modules[m[0]] = m[1]
		_world.add_child(m[1])
	_v = load("res://vehicles/vehicles.gd").new()
	_world.modules[&"vehicles"] = _v
	_world.add_child(_v)
	await _v.setup(_world)
	camera.make_current()


## The server has a car, a second one 20 m east, and a BTR; this page is player 7.
func _join(auth := [7, 7, 7]) -> void:
	await _start()
	var rows := []
	for c in 3:
		rows.append({"c": c, "kind": 1 if c == 2 else 0, "home": [20.0 * c, 0.0, 0.0, 0.0], "p": [20.0 * c, 0.02, 0.0], "q": [0, 0, 0, 1], "seats": [0, 0, 0, 0, 0, 0, 0, 0].slice(0, 8 if c == 2 else 5),
			"auth": auth[c], "hp": 1500 if c == 2 else 600, "flat": 0, "glass": 0, "st": 0, "left": 0, "lost": 0, "dents": [], "over": -1, "flood": 0, "deep": false, "arms": [50, 250]})
	_net.sent.clear()
	_net.frames.clear()
	_net.alive = true
	_water.shore = INF
	_players.who.feet = Vector3(0, -50, 0)
	_v._on_event({"t": "welcome", "id": 7, "cars": rows})
	_world.player.place(Vector3(-2.2, 0.0, 0.3), 0.0)
	await _pass(0.6)


func _pass(s: float) -> void:
	for i in roundi(s * 60.0):
		await (t as SceneTree).physics_frame
