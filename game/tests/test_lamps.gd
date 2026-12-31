extends RefCounted
## The night of 1886 lamps against the old game, and the hands of the player at switches, panels, meters, curtains.

const Stage := preload("res://tests/stage.gd")
var t: Object
var _world: World
var _l: Node
var _e: Node


func _start() -> void:
	_world = await Stage.open(t)
	_l = _world.module(&"lamps")
	_e = _world.module(&"environment")


func _fresh(hour: float) -> void:
	_e.set_env({"hour": hour, "rate": 0.0, "weather": "clear"}, true)
	_l._on_welcome({"tables": {}})


func test_each_lamp_is_lit_at_the_same_hours_as_in_the_old_game() -> bool:
	await _start()
	var old := Stage.old()
	t.equal(_l.lamps.size(), int(old.count), "lamps")
	for hour: String in old.lit:
		_fresh(float(hour))
		var wrong: Array = []
		for i: int in _l.lamps.size():
			if _l.lamps[i].lit != bool((old.lit[hour][i / 4] as String).hex_to_int() >> (i % 4) & 1):
				wrong.append(i)
		t.check(wrong.is_empty(), "%s h: %d lamps differ, first %s" % [hour, wrong.size(), wrong.slice(0, 5)])
	return true


## Looks at `at` from 0.6 m before it and uses what is there.
func _use(at: Vector3, normal: Vector3) -> Dictionary:
	await (t as SceneTree).physics_frame
	var eye := at + normal * 0.6
	var found: Dictionary = _l.usable(eye, eye - normal * Player.REACH)
	if not found.is_empty():
		found.use.call()
	return found


func test_a_switch_turns_its_lamps() -> bool:
	await _start()
	_fresh(12.0)
	var s: Object = _l.switches[2]
	Stage.net.sent.clear()
	var found := await _use(s.pos, s.normal)
	t.equal(found.get("kind"), "sw", "the switch is in front of the eye")
	t.equal(_l.lamps[s.lamps[0]].lit, true, "the lamp is lit at noon")
	t.equal(Stage.net.sent, [{"t": "set", "k": "sw", "i": 2, "v": 1}] as Array[Dictionary], "the server knows")
	_l._on_event({"t": "set", "k": "sw", "i": 2, "v": 0, "at": 12.0})
	t.equal(_l.lamps[s.lamps[0]].lit, false, "another player turned it off")
	return true


func test_a_panel_opens_and_its_meter_takes_the_power_of_a_flat() -> bool:
	await _start()
	_fresh(12.0)
	var with_flat: Object = null
	for m: Object in _l.meters:
		if m.lamps.any(func(l: Object) -> bool: return l.h == 0 and not l.dead and not l.stair) and m.panel.h == 0:
			with_flat = m
			break
	var p: Object = with_flat.panel
	var lamp: Object = with_flat.lamps.filter(func(l: Object) -> bool: return not l.dead)[0]
	for s: Object in _l.switches:
		if s.lamps.has(lamp.i):
			_l.use_switch(s.i)
	t.equal(lamp.lit, true, "a lamp of the flat")
	var found := await _use(p.pos, p.normal)
	t.equal(found.get("kind"), "panel", "the panel is closed: no meter")
	for i in 90:
		await (t as SceneTree).process_frame
	found = await _use(with_flat.pos, p.normal)
	t.equal([found.get("kind"), found.get("i")], ["meter", with_flat.i], "the meter in the open panel")
	t.equal(lamp.lit, false, "the flat is dark")
	_l.use_meter(with_flat.i)
	t.equal(lamp.lit, true, "and has power again")
	with_flat.broken = true
	found = await _use(with_flat.pos, p.normal)
	t.equal([found.dead, found.parts[0]], [true, {"icon": "panel", "cls": "bad ban"}], "a broken meter has no key")
	with_flat.broken = false
	return true


class Fx extends Node:
	var arcs: Array = []

	func electric(at: Vector3, _n: Vector3, _power: float, life: float, _size: float) -> void:
		arcs.append([at, life])

	func particles(_spec: Dictionary) -> void:
		pass


func test_a_bullet_breaks_a_lamp_and_the_server_mends_it() -> bool:
	await _start()
	_fresh(12.0)
	var lamp: Object = _l.lamps[4]
	var had: Node = _l._world.modules.get(&"fx")
	var fx := Fx.new()
	_l._world.modules[&"fx"] = fx
	_l.use_switch(2)
	t.equal(lamp.lit, true, "it shines")
	_l.break_lamp(4)
	_l.break_meter(0)
	t.equal(fx.arcs, [[lamp.pos, 0.6], [_l.meters[0].pos, 1.6]], "a short circuit crackles in the lamp and in the meter")
	_l.mend([4], [0])
	_l.use_switch(2)
	_l._world.modules[&"fx"] = had
	if had == null:
		_l._world.modules.erase(&"fx")
	fx.free()
	await (t as SceneTree).physics_frame
	var hit: Dictionary = _l.shot(lamp.pos - Vector3(0, 1.2, 0), lamp.pos + Vector3(0, 0.1, 0))
	t.check(hit.l.has(4), "the bullet hits lamp 4: %s" % [hit])
	_l.break_list(hit)
	_l.use_switch(2)
	t.equal(lamp.lit, false, "a broken lamp gives no light")
	_l._on_welcome({"tables": {}, "lamps": []})
	_l.use_switch(2)
	t.equal(lamp.broken, false, "whole again")
	return true


func test_no_light_goes_through_a_wall() -> bool:
	await _start()
	_fresh(12.0)
	for i in 160:
		var l: Object = _l.lamps[i]
		if l.out or l.stair:
			continue
		t.check(_l.lamp_at(l.pos - Vector3(0, 0.6, 0)).has(i), "lamp %d shines on the place below it" % i)
	t.equal(_l.lamp_at(Vector3(24, 0, -9)).size(), 0, "no lamp of a room shines on the yard")
	return true


func test_only_a_lamp_whose_light_is_in_the_view_has_a_shadow() -> bool:
	await _start()
	_fresh(21.0)
	var camera := _world.player.camera
	var eye := Vector3(0.7, 1.6, 5)
	camera.global_position = eye
	if not _l.units[2].on:
		_l.use_switch(2)
	var near: Object = _l.lamps[8]      # in the next room, 5 m away, behind a wall
	for i in 240:
		_l._look_for_light(camera)
		_l._assign(eye)
	t.check(_l.lamps[4].slot, "the lamp of the room")
	t.check(_l._reach.has(near) and not near.slot, "not the lamp behind the wall")
	camera.global_position = near.pos - Vector3(0, 0.8, 0)
	for i in 240:
		_l._look_for_light(camera)
		_l._assign(eye)
	t.check(near.slot, "a ray found its light")
	return true


func test_a_curtain_goes_to_the_side_and_back() -> bool:
	await _start()
	var c: Node = _l.curtains
	var one: Object = c.curtains[0]
	var was: int = one.target if one.get("target") is int else int(one.a)
	Stage.net.sent.clear()
	c.use(0)
	t.equal(Stage.net.sent.size(), 1, "the server knows")
	t.equal(Stage.net.sent[0].k, "curtain", "of the curtain")
	t.check(int(Stage.net.sent[0].v) != was, "it goes to the other side: %d" % int(Stage.net.sent[0].v))
	return true


func test_in_the_stair_hall_the_lamps_of_the_next_storeys_cast_shadows_too() -> bool:
	await _start()
	_fresh(21.0)
	var bulb: Object = null
	for l: Object in _l.lamps:
		if l.h == 0 and l.stair and l.li == 3:
			bulb = l
	var flat: Object = null
	for l: Object in _l.lamps:
		if l.h == 0 and not l.stair and not l.out and l.li == 4 and l.def.get("real", true) and (flat == null or l.pos.distance_to(bulb.pos) < flat.pos.distance_to(bulb.pos)):
			flat = l
	var was: Array[bool] = []
	for l: Object in _l.lamps:
		was.append(l.lit)
		l.lit = l == flat
	flat.seen = Time.get_ticks_msec()      # a ray went through its open door
	_l._assign(bulb.pos + Vector3(0, -1.0, 0))
	t.check(flat.slot, "from the stairs the open door of the next storey shows its lamp")
	var room: Vector3 = flat.pos + Vector3(0, -3.8, 0)      # in the flat below it
	_l._assign(room)
	t.check(not flat.slot, "a floor hides it from a room")
	for i in was.size():
		_l.lamps[i].lit = was[i]
	return true


func test_a_hole_takes_a_lamp_far_from_the_eye() -> bool:
	await _start()
	_fresh(21.0)
	var Holes: GDScript = load("res://tests/test_plants.gd").Holes
	var holes: Node = Holes.new()
	_world.modules[&"destruction"] = holes
	_l._listen()
	var lamp: Object = _l.lamps.filter(func(l: Object) -> bool: return l.lit and not l.out and l.pos.distance_to(_world.player.camera.global_position) > 60.0)[0]
	holes.at = lamp.at
	holes.hole_made.emit(0, lamp.at, 1.5)
	t.check(lamp.gone and not lamp.lit, "it goes at once, not when the player comes")
	_world.modules.erase(&"destruction")
	holes.free()
	_l.rebuild(lamp.h)
	t.check(not lamp.gone, "the restored house has it again")
	return true


func test_a_street_lamp_stands_at_each_distance() -> bool:
	await _start()
	var far := 0
	for l: Object in _l.lamps.filter(func(o: Object) -> bool: return o.kind == "street"):
		for p: Object in l.parts:
			for node: Node in _l.get_children():
				if node is MultiMeshInstance3D and node.multimesh == p.mesh:
					far += 1
					t.equal(node.visibility_range_end, 0.0, "the %s of the lamp at %s has no end" % [p.name, l.at])
	t.check(far >= 10, "5 lamps with a post and a glass: %d" % far)
	var half: float = _l._halo_part(250.0, _l.STREET_HALO_FAR)
	t.check(_l._halo_part(150.0, _l.STREET_HALO_FAR) == 1.0 and half > 0.0 and half < 1.0 and _l._halo_part(301.0, _l.STREET_HALO_FAR) == 0.0, "its halo comes up on the way")
	return true


## The tests of a shot leave most lamps out with a quick look: each hit must be there that the exact test of all lamps finds. Fixed dice.
func test_a_quick_look_loses_no_hit() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var hits := 0
	var wrong := 0
	for i in 3000:
		var goal: Vector3 = _l.lamps[rng.randi() % _l.lamps.size()].pos if i % 2 else _l.meters[rng.randi() % _l.meters.size()].pos
		goal += Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * [0.0, 0.05, 0.2][i % 3]
		var way := Vector3(rng.randfn(), 0.3 * rng.randfn(), rng.randfn()).normalized()
		var from := goal - way * rng.randf_range(0.1, 40.0)
		var to := goal + way * rng.randf_range(0.0, 10.0)
		var all: Array[int] = []
		for h: int in _l._units_of.size():
			if not _l._boxes[h].grow(1.0).intersects_segment(from, to):      # the shot misses the house
				continue
			for u: Object in _l._units_of[h]:
				for n: int in u.lamps:
					var l: Object = _l.lamps[n]
					var half: float = l.def.half
					var near := Geometry3D.get_closest_points_between_segments(from, to, l.pos - l.axis * half, l.pos + l.axis * half) if half > 0.0 else PackedVector3Array([Geometry3D.get_closest_point_to_segment(l.pos, from, to), l.pos])
					if not (l.broken or l.dead or l.gone) and near[0].distance_to(near[1]) <= l.def.hit:
						all.append(l.i)
		var found: Array = _l.ray_lamps(from, to).map(func(x: Dictionary) -> int: return x.i)
		hits += found.size()
		wrong += int(found.size() != mini(all.size(), 4) or found.any(func(n: int) -> bool: return n not in all))
		var meters: Array = _l.meters.filter(func(m: Object) -> bool: return not m.broken and not m.panel.gone and _l._boxes[m.panel.h].grow(1.0).intersects_segment(from, to) != null and Geometry3D.get_closest_point_to_segment(m.pos, from, to).distance_to(m.pos) <= _l.METER_R)
		wrong += int(_l.ray_meters(from, to).size() != mini(meters.size(), 2))
	t.check(hits > 500, "enough shots hit a lamp: %d" % hits)
	t.equal(wrong, 0, "shots with another result than the test of all lamps")
	return true
