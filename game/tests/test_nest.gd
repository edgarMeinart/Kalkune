extends "res://tests/vehicle_stage.gd"
## The machine gun of a nest: who has it, its turn, its shots, its place (game/works/nest.gd), without models.

class Ears extends Senses:
	func has(_title: String) -> bool:
		return false
	func shot(w: int, at: Variant = null, _quiet := false) -> void:
		calls.append(["shot", w, at])
	func belt_change(id: String, at: Variant = null, _s := 0.0) -> void:
		calls.append(["belt", id, at])
	func dry_gun(id: String, at: Variant = null) -> void:
		calls.append(["dry", id, at])
	func flash_at(_at: Vector3, _way: Vector3, _look: Object) -> void:
		calls.append(["flash"])
	func ambient() -> Color:
		return Color.WHITE

class Hands extends Weapons:
	var models: Object = null
	func _is_active() -> bool:
		return true

class People extends Node:
	var all: Dictionary[int, Survivor] = {}

var _works: Node
var _nests: WorksNests


func _nest() -> void:
	_start()
	if _works == null:
		for title: StringName in [&"audio", &"fx"]:
			_world.modules[title] = Ears.new()
			_world.add_child(_world.modules[title])
		_world.modules[&"weapons"] = Hands.new()
		_world.add_child(_world.modules[&"weapons"])
		_works = load("res://works/works.gd").new()
		_world.modules[&"works"] = _works
		_world.add_child(_works)
		_works.setup(_world)
	_nests = _works.nests
	_net.sent.clear()
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS.merged({"kinds": WorksLayout.WALLS.kinds.slice(0, 4)}, true), "nests": [WorksLayout.NEST_KIND]},
		"works": [[1, WorksLayout.NEST, 300.0, 0.0, 0.0, 0.0, 610, 61, 1, 0]]})
	for i in 60:
		await (t as SceneTree).process_frame
		if _works._queue.is_empty() and _nests.posts.has(1):
			break
	_world.player.place(Vector3(300.0, 0.0, 0.25), 0.0)
	_world.player.active = true


func _gun(by: int, n := 50, left := 0.0, heat := 0, hot := false) -> void:
	_works.take({"t": "bgun", "b": 1, "by": by, "n": n, "left": left, "heat": heat, "hot": hot})


func _run(s: float) -> void:
	for i in roundi(s * 60.0):
		_nests._process(1.0 / 60.0)


func test_the_old_and_the_new_wheel() -> bool:
	await _nest()
	t.equal([_works.walls.kinds.size(), _works.price_of(_works.walls.kinds[4], 1.0), _works.price_of(_works.walls.kinds[0], 1.0)], [5, 1220, 120], "the nest is the fifth piece")
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS.merged({"kinds": WorksLayout.WALLS.kinds.slice(0, 4)}, true)}, "works": []})
	t.equal([_works.walls.kinds.size(), _nests.posts.size()], [4, 0], "an older server has none")
	return true


func test_a_player_takes_turns_fires_and_leaves_the_gun() -> bool:
	await _nest()
	var eye := Vector3(300.0, 1.6, 0.25)
	var found := _nests.usable(eye, eye + Vector3(0, -0.3, -1))
	t.check(found.get("use") is Callable, "the use key takes it: %s" % found)
	t.equal(_nests.usable(eye, eye + Vector3(0, 0, 1)), {}, "not with the back to it")
	found.use.call()
	t.equal(_net.got("bman"), [{"t": "bman", "b": 1, "on": true}] as Array[Dictionary], "it asks the server")
	t.equal(_nests.own, 0, "and waits for it")
	_gun(7)
	t.equal([_nests.own, _world.player.seat == _nests], [1, true], "he has it")
	_run(0.5)
	_world.player.look(3.0, 2.0)
	_run(1.5)
	var gun: NestGun = _nests.posts[1].gun
	t.check(absf(gun.turn - PI / 3.0) < 0.02 and absf(gun.pitch - deg_to_rad(25.0)) < 0.02, "the arc ends at 60 and 25 degrees: %.2f %.2f" % [gun.turn, gun.pitch])
	var seat: Vector3 = _world.player.position - gun.global_position
	t.check(absf(Vector2(seat.x, seat.z).length() - 0.95) < 0.01 and seat.x > 0.7, "his feet go round with the grips: %s" % seat)
	_world.player.look(-1.0472, -0.4363)
	_run(1.0)
	_nests._down = true
	_run(1.0)
	_nests._down = false
	var shots := _net.got("fire")
	t.check(shots.size() >= 9 and shots.size() <= 13, "%d rounds in a second" % shots.size())
	for ev in shots:
		var o := Vector3(ev.o[0], ev.o[1], ev.o[2])
		var d := Vector3(ev.d[0], ev.d[1], ev.d[2])
		if ev.w != 103 or d.z > -0.9 or o.distance_to(Vector3(300.0, 1.28, -0.7) + d * 1.04) > 0.4:
			t.check(false, "the server would refuse %s" % ev)
	t.check(_nests.posts[1].n == 50 - shots.size() and _nests._heat(_nests.posts[1]) > 5.0, "the belt gets shorter, the barrel hot")
	_nests.leave()
	t.equal([_nests.own, _world.player.seat, _net.got("bman")[-1].on], [0, null, false], "he leaves it")
	return true


func test_it_waits_for_the_belt_and_for_a_cool_barrel() -> bool:
	await _nest()
	_gun(7)
	_run(0.5)
	_net.sent.clear()
	_gun(7, 0, 6.0)
	_nests._down = true
	_run(1.0)
	t.equal(_net.got("fire").size(), 0, "no round without a belt")
	_gun(7, 50, 0.0, 100, true)
	_run(0.5)
	t.equal(_net.got("fire").size(), 0, "jammed")
	_gun(7, 50, 0.0, 34, false)
	_run(0.5)
	t.check(_net.got("fire").size() > 3, "cool again")
	_net.alive = false
	_run(0.1)
	t.equal([_nests.own, _world.player.seat], [0, null], "a dead player has no gun")
	_net.alive = true
	_nests._down = false
	return true


func test_another_gunner_keeps_it() -> bool:
	await _nest()
	_gun(9)
	t.equal(_nests.own, 0, "it is not ours")
	var eye := Vector3(300.0, 1.6, 0.25)
	var found := _nests.usable(eye, eye + Vector3(0, -0.3, -1))
	t.check(found.get("dead", false) and not found.has("use"), "the key does nothing: %s" % found)
	_nests.shots.flying.clear()
	_works.take({"t": "shot", "id": 9, "w": 103, "s": 5, "o": [300.0, 1.28, -1.74], "d": [0.0, 0.0, -1.0]})
	t.equal([_nests.posts[1].n, _nests.shots.flying.size()], [49, 1], "his round flies here")
	_works.take({"t": "bhp", "l": [[1, 100, 61, 0]]})
	for i in 30:
		await (t as SceneTree).process_frame
	_run(1.0)
	t.check(_nests.posts[1].gun.fallen == 1.0, "a stump does not hold the gun")
	_works.take({"t": "bhp", "l": [[1, 0, 61, 0]]})
	for i in 30:
		await (t as SceneTree).process_frame
	t.equal(_nests.posts[1].gun, null, "a heap has none")
	return true


## A person of a squad has the gun: it follows his look, his rounds come out of it, and a player can still ask for it.
func test_a_person_of_a_squad_at_the_gun() -> bool:
	await _nest()
	var people := People.new()
	_world.modules[&"folk"] = people
	_world.add_child(people)
	var one := Survivor.new({"id": 60003, "p": [300.0, 0.0, 0.25], "yaw": 0.6})
	one.pose_to(Survivor.Pose.MANS, 1)
	t.equal(one.pose, Survivor.Pose.MANS, "his pose")
	people.all[60003] = one
	_gun(60003)
	t.check(_nests.has_gun(60003) and not _nests.has_gun(60004), "he has it")
	t.equal(_nests.grips_of(60003).size(), 2, "both hands at the grips")
	_run(1.5)
	t.check(absf(_nests.posts[1].gun.turn - 0.6) < 0.02, "the gun looks where he looks: %.2f" % _nests.posts[1].gun.turn)
	var ears: Ears = _world.modules[&"audio"]
	ears.calls.clear()
	_nests.fires(60003, Vector3(300, 1.3, -1.7), Vector3.FORWARD)
	t.equal([_nests.posts[1].n, ears.calls[0].slice(0, 2)], [49, ["shot", 103]], "a round of the belt with its sound")
	t.equal(_net.got("fire").size(), 0, "nothing for the server")
	var eye := Vector3(300.0, 1.6, 0.25)
	t.check(_nests.usable(eye, eye + Vector3(0, -0.3, -1)).get("use") is Callable, "a player can take it from him")
	_gun(9)
	t.check(not _nests.usable(eye, eye + Vector3(0, -0.3, -1)).has("use"), "but not from a player")
	_world.modules.erase(&"folk")
	people.queue_free()
	return true
