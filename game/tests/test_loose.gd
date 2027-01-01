extends "res://tests/thing_course.gd"
## The loose things of the fields (issue 182): a vehicle pushes them by their mass, and all pages agree where they lie.

const HOME := Vector3(0.6, 0.0, -20.0)      ## before the middle of the vehicle


func _one(part: String, yaw := 0.3) -> Dictionary:
	return {part: [[HOME.x, HOME.y, HOME.z, yaw]]}


func _prop() -> LooseThings.Prop:
	return land.things.loose.props.values()[0] if land.things.loose.props else null


## The vehicles are away; until all lies still.
func _settle(most := 16.0) -> void:
	_away()
	var s := 0.0
	while s < most and not land.things.loose._moving.is_empty():
		await _pass(0.25)
		s += 0.25


func _away() -> void:
	for v: Vehicle in _v.list:
		v.put(Transform3D(Basis.IDENTITY, Vector3(100.0 + 10.0 * v.c, 0.02, 60.0)))
		v.body.put(v.transform)


## The m that the thing went.
func _way() -> float:
	var p := _prop()
	return Vector2(p.pose.origin.x - HOME.x, p.pose.origin.z - HOME.z).length() if p else 0.0


func test_the_classes_are_those_of_the_worker() -> bool:
	var log: Array = []
	var file := ProjectSettings.globalize_path("res://../web/src/territory/thingKinds.js").simplify_path()
	OS.execute("bun", ["-e", "import { CLASSES } from '%s'; console.log(JSON.stringify(Object.entries(CLASSES).map(([k, c]) => [k, c.e, c.hp, c.blast, c.kg, c.surface, !!c.thru])));" % file], log)
	var own := TownThings.CLASSES.map(func(c: Dictionary) -> Array: return [c.title, float(c.e), float(c.hp), float(c.blast), float(c.kg), c.surface, c.thru])
	t.equal(own, JSON.parse_string(log[0]), "the numbers and their order")
	return true


func test_light_things_fly_and_heavy_ones_slide() -> bool:
	var far: Dictionary[String, Dictionary] = {}
	for c: int in [0, 2]:
		far[["car", "", "btr"][c]] = {}
		for part: String in ["barrel", "crate", "hay_roll", "cart", "concrete_ring", "trailer_wreck", "tractor_wreck"]:
			var free := 30.0 / 3.6
			var run := await course(c, _one(part), 30.0, 23.0, -8.0, 4.0)
			await _settle()
			var way := _way()
			far[["car", "", "btr"][c]][part] = way
			t.check(way > 0.15, "%s, vehicle %d: it moves: %.2f m" % [part, c, way])
			t.check(run.top < 0.05 and run.up > 0.99, "%s, vehicle %d: no jump: %.2f m up, upright %.3f" % [part, c, run.top, run.up])
			if part in ["barrel", "crate"]:
				t.check(run.slowest / 3.6 > 0.85 * free, "%s, vehicle %d: hardly slower: %.1f km/h" % [part, c, run.slowest])
	for who: String in far:
		t.check(far[who].barrel > 4.0, "%s: a barrel flies: %.1f m" % [who, far[who].barrel])
		t.check(far[who].barrel > far[who].hay_roll and far[who].hay_roll > far[who].tractor_wreck, "%s: the heavier, the less" % who)
	t.check(far.btr.tractor_wreck > far.car.tractor_wreck, "the BTR moves a tractor farther than the car")
	return true


func test_the_btr_shoves_a_tractor_slowly() -> bool:
	var run := await course(2, _one("tractor_wreck", 0.0), 0.0, 30.0, -20.0 + 2.2 + _v.list[2].kind.half.z + 0.3 if _v else -13.0, 8.0)
	t.check(_way() > 3.0 and run.top < 0.05, "from a stand it pushes it: %.1f m, z %.1f" % [_way(), run.at.z])
	return true


func test_it_rests_solid_at_its_new_place_on_all_pages() -> bool:
	await course(0, _one("barrel"), 40.0, 23.0, -8.0, 4.0)
	await _settle()
	await _pass(1.0)
	var loose := land.things.loose
	var p := _prop()
	t.check(loose._moving.is_empty() and p.pictures.is_empty() and p.body.freeze, "it lies still: no body moves, its picture is in the tile")
	var middle := p.pose * Vector3(0, 0.43, 0)
	var hit := _world.ray(middle + Vector3(0, 2, 0), middle, TownTile.LAYER_THINGS)
	t.equal(land.things.thing_of(hit), p.id, "a ray meets it at the new place")
	t.check(_world.ray(HOME + Vector3(0, 2, 0), HOME + Vector3(0, 0.1, 0), TownTile.LAYER_THINGS).is_empty(), "no invisible wall at the old one")
	# what the server got
	var rows: Array = []
	for ev in _net.got("tmove"):
		t.check(ev.m.size() <= LooseThings.LIST and JSON.stringify(ev).length() < 1000, "a message is short")
		rows.append_array(ev.m)
	t.check(rows.size() > 3 and rows[-1][8] == LooseThings.RESTS and rows.slice(0, -1).all(func(r: Array) -> bool: return r[8] == LooseThings.MOVES), "it moves, then it rests: %d rows" % rows.size())
	var there := p.pose
	# another page follows the same rows
	await land.lay(_one("barrel"))
	for r: Array in rows:
		loose.take([JSON.parse_string(JSON.stringify(r))])
		await _pass(LooseThings.TELL)
	await _pass(0.3)
	t.check(_prop().pose.is_equal_approx(there) and loose._moving.is_empty(), "another page: %s" % _prop().pose.origin)
	# a page that comes later, before the tile and after it
	loose.set_server([])
	t.check(land.things._down(land.things.layers.test, 0) == false and loose.props.is_empty(), "the server forgot it: it stands at home")
	loose.set_server([rows[-1]])
	t.check(_prop().pose.is_equal_approx(there), "a late page has it at once")
	var pack: Dictionary = loose.poses.duplicate()
	await land.lay(_one("barrel"))
	loose.poses.assign(pack)
	land.things.restore_state(land.tile)
	t.check(_prop() != null and _prop().pose.is_equal_approx(there), "also when its tile loads later")
	await _pass(0.1)
	t.check(not _world.ray(middle + Vector3(0, 2, 0), middle, TownTile.LAYER_THINGS).is_empty(), "and solid")
	return true


func test_a_push_that_the_server_refuses_goes_back() -> bool:
	await course(0, _one("crate"), 30.0, 21.0, -8.0, 3.0)
	var p := _prop()
	t.check(p.own, "this page moves it")
	_away()
	var row := [float(p.id), HOME.x, HOME.y, HOME.z, 0.0, sin(0.15), 0.0, cos(0.15), 1.0]
	land.things.loose.take([row])
	await _pass(0.3)
	t.check(not p.own and p.pose.origin.distance_to(HOME) < 0.01, "it is where the server says: %s" % p.pose.origin)
	return true


func test_one_that_lost_its_page_falls_to_the_ground() -> bool:
	await _join()
	await course(0, _one("cart"), 0.0, 5.0, 40.0, 0.1)
	var id := int(land.things.layers.test.ids[0])
	land.things.loose.take([[float(id), 3.0, 2.5, -24.0, 0.0, 0.0, 0.0, 1.0, float(LooseThings.LEFT)]])
	await _pass(0.4)
	t.check(absf(_prop().pose.origin.y) < 0.05, "it lies on the ground: %.2f" % _prop().pose.origin.y)
	return true


func test_no_more_than_the_limit_moves() -> bool:
	var rows := {"crate": []}
	for i in 30:
		rows.crate.append([0.7 * (i % 5) - 1.4, 0.0, -20.0 - 1.0 * (i / 5), 0.0])
	await course(2, rows, 40.0, 24.0, -8.0, 4.0)
	var own := land.things.loose._moving.filter(func(p: LooseThings.Prop) -> bool: return p.own).size()
	t.check(own > 6 and own <= LooseThings.MOST, "%d of 30 move" % own)
	return true


func test_a_blast_throws_the_light_and_moves_the_heavy() -> bool:
	await _join()
	await course(0, {"barrel": [[HOME.x, 0.0, HOME.z, 0.0]], "tractor_wreck": [[HOME.x - 5.0, 0.0, HOME.z, 0.0]]}, 0.0, 5.0, 40.0, 0.1)
	_net.sent.clear()
	land.things.blast(HOME + Vector3(-1.5, 0.2, 0.0), 6.0, true)
	await _pass(0.2)
	var all := land.things.loose.props
	t.equal(all.size(), 2, "both feel it")
	await _settle()
	var way := {}
	for p: LooseThings.Prop in all.values():
		way[p.title] = p.pose.origin.distance_to(p.home.origin)
	t.check(way.barrel > 2.0 and way.barrel > way.tractor, "the barrel flies away, the tractor hardly moves: %s" % way)
	t.check(not _net.got("tmove").is_empty(), "the server hears of it")
	land.things.loose.set_server([])
	_net.sent.clear()
	land.things.blast(HOME + Vector3(-1.5, 0.2, 0.0), 6.0, false)
	await _pass(2.0)
	t.check(all.is_empty() and _net.got("tmove").is_empty(), "a blast of another page: that page moves them")
	return true


func test_nothing_goes_home_into_a_vehicle() -> bool:
	await course(0, _one("barrel"), 0.0, 5.0, 40.0, 0.1)
	var loose := land.things.loose
	var id := int(land.things.layers.test.ids[0])
	loose.take([[float(id), 3.0, 0.0, -30.0, 0.0, 0.0, 0.0, 1.0, float(LooseThings.RESTS)]])
	await _pass(0.4)
	var car: Vehicle = _v.list[0]
	car.put(Transform3D(Basis.IDENTITY, HOME + Vector3(0, 0.02, 0)))
	car.body.put(car.transform)
	await _pass(0.5)
	loose.reset(id)
	var top := 0.0
	for i in 30:
		await _pass(TICK)
		top = maxf(top, car.body.global_position.y)
	var from := HOME + Vector3(0, 3, 0)
	t.check(top < 0.05 and _world.ray(from, HOME, TownTile.LAYER_THINGS).is_empty(), "the car stands there: the barrel is not solid, no jump: %.2f m" % top)
	_away()
	await _pass(0.3)
	t.check(not _world.ray(from, HOME, TownTile.LAYER_THINGS).is_empty(), "the car is gone: it is solid")
	return true


func test_the_small_things_of_a_yard_throw_no_vehicle_up() -> bool:
	for title: String in ["yt_compost", "yt_cold_frame", "yt_clothes_line"]:
		for c: int in [0, 2]:
			var x := HOME.x + (2.4 if title == "yt_clothes_line" else 0.0)      # one of its two posts
			var run := await course(c, {title: [[x, 0.0, HOME.z, 0.0]]}, 30.0, 32.0)
			t.equal(land.things.loose.poses.size() + land.things.fell.size(), 1, "%s, vehicle %d: it met it" % [title, c])
			t.check(run.arrived and run.top < 0.05 and run.up > 0.99, "%s, vehicle %d: z %.1f, %.2f m up, upright %.3f" % [title, c, run.at.z, run.top, run.up])
	return true


func test_a_parked_vehicle_hides_its_thing() -> bool:
	# the place of the vehicle is between its axles, 0.7 m before the foot of the tractor
	var at := Vector2(HOME.x + 0.7 * sin(0.3), HOME.z + 0.7 * cos(0.3))
	await course(0, _one("tractor_wreck"), 0.0, 23.0, 0.0, 0.1)
	var things: TownThings = land.things
	var l: TownThings.Layer = things.layers.values()[0]
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(Vector3(HOME.x, 5, HOME.z), Vector3(HOME.x, 0.2, HOME.z), TownTile.LAYER_THINGS)
	t.check(not space.intersect_ray(ray).is_empty(), "the tractor of the map is solid")
	things.hide_at(at, true)
	await _pass(0.1)
	t.check(space.intersect_ray(ray).is_empty(), "its vehicle is there: it is no more solid")
	t.equal(things.near(HOME.x, HOME.z, 2.0).filter(func(e: Array) -> bool: return not things._down(e[0], e[1])).size(), 0, "nothing pushes it")
	things.hide_at(at, false)
	await _pass(0.1)
	t.check(not space.intersect_ray(ray).is_empty(), "the vehicle went home: the thing stands there again")
	return true
