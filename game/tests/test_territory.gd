extends RefCounted
## The territory with real tiles (build/tile, tools/tiles.mjs): the player walks, the doors and gates open, fences fall.

## The module `fx`: what a thing throws as it falls.
class Fx extends Node:
	class Marks extends RefCounted:
		var gone: Callable

		func wipe(is_gone: Callable) -> void:
			gone = is_gone

	var marks := Marks.new()
	var thrown: Array[Dictionary] = []
	var arcs: Array[Vector3] = []

	func particles(spec: Dictionary) -> void:
		thrown.append(spec)

	func electric(at: Vector3, _normal: Vector3, _power: float, _life: float, _size: float) -> void:
		arcs.append(at)

var t: Object
var _world: World
var _land: Territory
var _player: Player


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _world:
		_world.free()
		_player.free()


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	_player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_player.add_child(camera)
	tree.root.add_child(_player)
	camera.make_current()      # not the one of another test
	_world.player = _player
	_player.world = _world
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_player.site = _world.site
	_land = Territory.new()
	_land.name = "territory"
	_world.modules[&"territory"] = _land
	_world.add_child(_land)
	await _land.setup(_world)


## Puts the player there and waits until the ground is.
func _go(x: float, z: float, y := NAN) -> void:
	_player.place(Vector3(x, y if not is_nan(y) else 0.0, z), 0.0)
	_player.camera.position.y = 1.63
	await (t as SceneTree).process_frame
	await _until(func() -> bool: return _land.in_site(x, z) or _land.tiles.has(_land.key_at(x, z)) and _land.ready_at(x, z) and _land.tiles[_land.key_at(x, z)].shown)
	if is_nan(y):
		_player.place(Vector3(x, _land.ground(x, z) + 1.0, z), 0.0)


## Waits by the clock: on a busy machine a pack needs many frames or few.
func _until(there: Callable, seconds := 60.0) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while not there.call() and Time.get_ticks_msec() < end:
		await (t as SceneTree).process_frame


func _run(seconds: float, held: Array[StringName] = []) -> void:
	for k in held:
		_player.keys[k] = true
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame
	_player.keys.clear()


func test_a_surface_of_the_worker_is_that_of_the_engine() -> bool:
	# the same triangle, encoded by web/src/territory/surface.js (bun) and by the engine
	var script := "import { surfaces } from '%s'; const m = { pos: Float32Array.of(1,2,3,4,5,6,7,8,10), nor: Float32Array.of(0,1,0,0.6,0,0.8,-0.48,-0.6,-0.64), uv: Float32Array.of(0,1,2,3,4,5), col: Float32Array.of(1,0,0.5,0.2,0.3,0.4,1,1,1), idx: Uint32Array.of(0,1,2) }; const [p] = surfaces([m], (_m, v, out, at) => { out[at] = 2 * v + 1; out[at + 1] = 2 * v + 2; }); console.log(JSON.stringify({ v: Buffer.from(p.v).toString('hex'), a: Buffer.from(p.a).toString('hex'), i: Buffer.from(p.i.buffer).toString('hex'), f: p.format }));" % ProjectSettings.globalize_path("res://../web/src/territory/surface.js").simplify_path()
	var log: Array = []
	OS.execute("bun", ["-e", script], log)
	var own: Dictionary = JSON.parse_string(log[0])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	# the worker numbers the vertices in the order in which it meets them, and turns the triangle
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(1, 2, 3), Vector3(7, 8, 10), Vector3(4, 5, 6)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 1, 0), Vector3(-0.48, -0.6, -0.64), Vector3(0.6, 0, 0.8)])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color(1, 0, 0.5), Color.WHITE, Color(0.2, 0.3, 0.4)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(4, 5), Vector2(2, 3)])
	a[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([1, 2, 5, 6, 3, 4])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var s := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	t.equal(int(own.f), s.format, "format")
	t.equal(own.i, (s.index_data as PackedByteArray).hex_encode(), "indices")
	var ours: PackedByteArray = String(own.v).hex_decode()
	var theirs: PackedByteArray = s.vertex_data
	t.equal(ours.slice(0, 36), theirs.slice(0, 36), "positions")
	for v in 3:
		for k in 2:
			t.check(absi(ours.decode_u16(36 + 8 * v + 2 * k) - theirs.decode_u16(36 + 8 * v + 2 * k)) <= 1, "normal %d" % v)
	var near := true
	var x: PackedByteArray = String(own.a).hex_decode()
	for k in x.size():
		near = near and absi(x[k] - s.attribute_data[k]) <= 1      # a colour rounds in another way
	t.check(near and x.size() == s.attribute_data.size(), "attributes")
	return true


## The city chooses what it draws only when a light goes on or off, the player went on or the camera sees farther: not in each frame of the dusk.
func test_the_city_chooses_again_only_when_it_must() -> bool:
	var city := TownCity.new()
	var camera := Camera3D.new()
	(t as SceneTree).root.add_child(camera)
	var lamps := Node3D.new()
	var trees := Node3D.new()
	city.meta = {"square": 100}
	city._water = MeshInstance3D.new()
	city._parts = [[lamps, [], 1], [trees, [1000, 0], 0]]
	camera.far = 500.0
	city._choose(camera, 0.0, 0.0)
	t.check(not lamps.visible and not trees.visible, "the lamps are off, the trees are too far away")
	city._choose(camera, 0.1, 0.0)
	t.check(lamps.visible, "the lamps go on")
	lamps.visible = false      # what a new choice would change
	city._choose(camera, 0.3, 0.0)
	t.check(not lamps.visible, "brighter lamps are no reason to choose again")
	camera.far = 1200.0
	city._choose(camera, 0.3, 0.0)
	t.check(lamps.visible and trees.visible, "a camera that sees farther is one")
	for node: Node in [city._water, city._view, city._eye, city._mirror, city._eye_under, lamps, trees, camera, city]:
		node.free()
	return true


func test_a_place_made_by_hand_has_lights_without_a_post() -> bool:
	await _start()
	var tile := TownTile.new()
	tile.doc = {"entries": [], "lit": [[1.0, 2.0, 3.0, "led"], [4.0, 5.0, 6.0, "a kind of a later build"]]}
	_land._add_lamps("by hand", tile, null)
	var list: Array = _land._lamps.get("by hand", [])
	t.equal(list.map(func(l: Array) -> Array: return [l[0], l[1]]), [[Vector3(1, 2, 3), Territory.LAMP_COLOR.led], [Vector3(4, 5, 6), Territory.LAMP_COLOR.sodium]], "the places and the colours")
	t.check(not _land.things.is_down(list[0][2]), "no post that falls puts them out")
	_land._lamps.erase("by hand")
	tile.doc = {"entries": []}
	_land._add_lamps("by hand", tile, null)
	t.check(not _land._lamps.has("by hand"), "a tile of an older build has none")
	tile.free()
	return true


func test_player_walks_from_the_site_into_a_tile() -> bool:
	await _start()
	await _go(-60, -236, 1.0)
	t.check(_land.in_site(-60, -236), "starts on the site")
	var under := _world.ray(Vector3(-60, 50, -236), Vector3(-60, -50, -236))
	t.check(absf(_land.ground(-60, -236) - under.position.y) < 0.3, "the site knows the height of its ground: %.2f" % _land.ground(-60, -236))
	await _go(-60, -262)
	await _run(1.0)
	t.check(_player.is_on_floor(), "stands in the tile: %s" % _player.position)
	t.check(absf(_player.position.y - _land.ground(_player.position.x, _player.position.z)) < 0.4, "on the ground: %.2f" % (_player.position.y - _land.ground(_player.position.x, _player.position.z)))
	var from := _player.position
	_player.yaw = PI      # back to the site
	await _run(9.0, [&"forward", &"sprint"])
	t.check(_player.position.z > -238.0 or _player.position.distance_to(from) > 8.0, "walks: %s -> %s" % [from, _player.position])
	return true


func test_house_with_rooms_opens() -> bool:
	await _start()
	# house 4891 (Kalkūni): 7 rooms, one interior
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses.get(4891)
	t.check(house != null and house.rooms.size() == 7, "the house is there with its rooms")
	await _until(func() -> bool: return house.interiors[0].ready)
	t.check(house.interiors[0].ready, "its interior came")
	var door: TownHouses.Door = null
	for d: TownHouses.Door in _land.houses.doors.values():
		if d.house == house and d.outside:
			door = d
	t.check(door != null, "it has a street door")
	var middle := door.pose() * Vector3(door.size.x / 2.0, 0, 0)
	var out := Vector3(middle.x - house.box.get_center().x, 0, middle.z - house.box.get_center().z).normalized()
	var way := door.pose().basis.z * signf(door.pose().basis.z.dot(out))
	_player.place(middle + way * 1.2 + Vector3.UP * 0.4, atan2(way.x, way.z))
	await _run(0.6)
	await _run(1.5, [&"forward"])
	t.check(_land.room_at(_player.position + Vector3.UP).is_empty() or (_player.position - middle).dot(way) > 0.0, "a closed door stops the player")
	var eye := _player.position + Vector3.UP * 1.4
	var used := _land.use(eye, eye - way * 2.4)
	t.equal(used.get("kind", ""), "house_door", "the key meets the door")
	await _run(1.2)
	t.check(absf(door.angle) > 1.0, "it opens: %.2f" % door.angle)
	await _run(2.0, [&"forward"])
	t.check((_player.position - middle).dot(way) < -0.4, "the player is inside: %.2f" % (_player.position - middle).dot(way))
	t.check(not _land.room_at(_player.position + Vector3.UP).is_empty(), "the place has a room: %s" % _land.room_at(_player.position + Vector3.UP))
	return true


func test_court_of_a_house_is_outside() -> bool:
	# the kindergarten 7398: three wings with two floors and three low links round a court
	var house := TownHouses.House.new()
	house.rect = [524.832, -271.557, 1.3333, 36.85, 43.4]
	house.roofs = [[538.234, -258.384, 1.3333, 17.55, 11.15, -3.527], [525.354, -281.257, 1.3333, 17.75, 11.25, -3.527], [506.896, -265.996, 1.3333, 17.6, 11.15, -3.527],
		[536.939, -270.641, 1.3333, 5.635, 16.235, -6.357], [523.011, -271.579, 1.3333, 2.135, 11.25, -6.357], [512.559, -276.568, 1.3333, 5.585, 11.385, -6.357]]
	for r: Array in house.roofs:
		t.check(house.holds(r[0], r[1]), "the middle of a part is in the house: %s" % [r])
	t.check(not house.holds(530.0, -268.0), "the court is not in the house")
	var plain := TownHouses.House.new()
	plain.roofs = [[600.0, -270.0, 0.0, 10.0, 6.0, 1.0]]
	t.check(plain.holds(604.0, -268.0) and not plain.holds(604.0, -266.0), "a house with one roof is its rectangle")
	var near := TownHouses.roofs_of([plain, house], Vector3(523, 0, -271))
	t.check(near.size() == 7 and near[0] == house.roofs[4] and near[6] == plain.roofs[0], "the environment gets the nearest roofs first")
	t.equal(TownHouses.roofs_of([plain], Vector3.ZERO), plain.roofs, "one roof for one house")
	return true


func test_the_works_of_the_houses_do_not_meet_in_one_frame() -> bool:
	await _start()
	var all: TownHouses = _land.houses
	var eye := Vector3(5000, 0, 5000)
	var made: Array[TownHouses.House] = []
	for far: float in [40.0, 5.0, 20.0, 30.0]:
		var house := TownHouses.House.new()
		house.id = 900000 + int(far)
		house.box = AABB(eye + Vector3(far, -1, 0), Vector3(4, 4, 4))
		house.panes = PackedFloat32Array([eye.x + far, 1.5, eye.z, 0, 1, 1.2, 1.4, 0])
		all.houses[house.id] = house
		made.append(house)
	var solid := func() -> Array: return made.map(func(h: TownHouses.House) -> bool: return h.pane_body != null)
	all._plan(eye)
	t.equal(solid.call(), [false, true, false, false], "only the house beside him does not wait")
	for title: StringName in [&"plan", &"fixtures"]:
		all._timers[title] = INF
	for want: Array in [[false, true, true, false], [false, true, true, true], [true, true, true, true]]:
		all._fixtures_dirty = true
		all.update(0.0, eye)
		t.equal([solid.call(), all._fixtures_dirty], [want, true], "one house in a frame, the nearest first, and the lamps wait")
	all.update(0.0, eye)
	t.equal(all._fixtures_dirty, false, "then the lamps")
	for house in made:
		house.pane_body.queue_free()
		all.houses.erase(house.id)
	all._timers.clear()
	return true


func test_switch_pane_and_lamp() -> bool:
	await _start()
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses[4891]
	await _until(func() -> bool: return house.interiors[0].ready)
	var room: TownHouses.Room = null
	for r in house.rooms:
		if r.has_switch and r.fixture:
			room = r
	var was := room.on
	_land.houses.toggle(room)
	t.check(room.on != was, "the switch turns the lamp")
	if not room.lit:
		_land.houses.toggle(room)
	t.check(room.lit, "the lamp is lit")
	var got := _land.shot(room.light + Vector3(0, -1, 0.0), room.light + Vector3(0, 0.05, 0))
	t.check(room.key in got.l and not room.lit, "a bullet breaks the lamp: %s" % got)
	var pane := TownHouses.pane_place(house.panes, 0)
	t.check(_land.glass_between(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1)), "a whole pane")
	got = _land.shot(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1))
	t.check(house.id * 1024 in got.g and not _land.glass_between(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1)), "a bullet breaks the pane: %s" % got)
	_land.houses.mend_parts([house.id * 1024], [room.key])
	t.check(_land.glass_between(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1)), "the server mends it")
	return true


func test_the_switch_that_he_looks_at() -> bool:
	await _start()
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses[4891]
	await _until(func() -> bool: return house.interiors[0].ready)
	var two := house.rooms.filter(func(r: TownHouses.Room) -> bool: return r.shown and r.has_switch)
	var mine: TownHouses.Room = two[0]
	var other: TownHouses.Room = two[1]
	var was := [other.switch_at, other.switch_turn]
	var turn := Basis(Vector3.UP, mine.switch_turn)
	# the switch of a bathroom is 14 cm beside that of the hall: from the side it is the nearer one
	other.switch_turn = mine.switch_turn
	other.switch_at = mine.switch_at + turn * Vector3(0.14, 0, 0)
	var eye := mine.switch_at + turn * Vector3(1.2, 0.4, 0.5)
	for r: TownHouses.Room in [mine, other]:
		t.equal(_land.houses.aim_switch(eye, r.switch_at).title, r.title, "the switch in the middle of the eye, not the one before it")
	# the switch of the next room is at the other side of the same wall
	other.switch_turn = mine.switch_turn + PI
	other.switch_at = mine.switch_at + turn * Vector3(0, 0, -0.12)
	for side: Array in [[mine, 0.8], [other, -0.9]]:
		t.equal(_land.houses.aim_switch(mine.switch_at + turn * Vector3(0.5, 0.4, side[1]), mine.switch_at).title, side[0].title, "the switch at this side of the wall")
	other.switch_at = was[0]
	other.switch_turn = was[1]
	return true


func test_hole_goes_through_the_wall_of_a_house() -> bool:
	await _start()
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses[4891]
	var middle := house.box.get_center()
	var hit := _world.ray(Vector3(middle.x, house.y0 + 0.3, house.box.end.z + 2.0), Vector3(middle.x, house.y0 + 0.3, middle.z))
	t.check(not hit.is_empty() and hit.collider.has_meta("house_cut"), "a wall: %s" % hit)
	# the other bodies in its reach wait: the player shoots and walks through what he hit
	var first: Array[bool] = []
	var look := func() -> void: first.append(hit.collider.has_meta("whole"))
	_land.houses.cut_done.connect(look)
	t.check(_land.add_hole(hit.position, 1.2), "the hole reaches a detailed house")
	await _until(_land.houses.is_cut)
	_land.houses.cut_done.disconnect(look)
	t.check(first.size() > 1 and first[0], "the wall that was hit opens first: %s" % [first])
	await _run(0.1)
	var after := _world.ray(Vector3(middle.x, house.y0 + 0.3, house.box.end.z + 2.0), hit.position - hit.normal * 0.4)
	t.check(after.is_empty(), "nothing is left of the wall in the hole: %s" % after)
	# a look at the triangles of each body of the town at each shell stopped the game
	var h := Vector4(hit.position.x, hit.position.y, hit.position.z, 1.2)
	var read := 0
	for tile: TownTile in _land.tiles.values():
		for body in tile.bodies:
			if body.has_meta("whole"):
				read += 1
				t.check(TownHouses._reached(body.get_meta("house_cut"), [h] as Array[Vector4]), "only bodies that the hole reaches are read")
	t.check(read > 0, "%d bodies" % read)
	_land.houses.heal(1)
	await _until(_land.houses.is_cut)
	await _run(0.1)
	t.check(not _world.ray(Vector3(middle.x, house.y0 + 0.3, house.box.end.z + 2.0), hit.position - hit.normal * 0.4).is_empty(), "the server mends the wall")
	return true


func _first(kind: int, of := "") -> Array:
	for l: TownThings.Layer in _land.things.layers.values():
		for n in l.ids.size():
			if int(l.rows[n * 14 + 1]) == kind and not _land.things.fell.has(int(l.ids[n])) and (of == "" or _land.things.class_of(l, n).title == of):
				return [l, n]
	return []


func test_fence_falls_and_stands_again() -> bool:
	await _start()
	await _go(-60, -300)
	var things := _land.things
	await _until(_land.settled)
	var at := _first(TownThings.PANEL, "picket")
	t.check(not at.is_empty(), "a picket fence")
	var l: TownThings.Layer = at[0]
	var n: int = at[1]
	var id := int(l.ids[n])
	var box := things.boxes(l, n)[0]
	var middle: Vector3 = box[0].origin
	var side: Vector3 = box[0].basis.z
	var hit := _world.ray(middle + side, middle - side, TownTile.LAYER_THINGS)
	t.equal(_land.thing_of(hit), id, "a ray meets the panel")
	t.equal(TownThings.id_of(l.rows[n * 14 + 2], l.rows[n * 14 + 4]), id, "its number is its place")
	# a slow car stops, a quick one goes through and loses its energy
	var car := Transform3D(Basis(Vector3.UP, atan2(side.x, side.z)), middle + side * 2.3)
	var size := Vector4(0.84, 2.14, -1.5, 1.5)
	var kind: VehicleKind = load("res://tests/driving_ground.gd").car_kind()
	var slow := things.drive(car, -side * 0.3, kind, size, 1.0 / 60.0)
	t.check(slow.is_equal_approx(-side * 0.3) and not things.is_down(id), "a car that rolls at 0.3 m/s fells nothing")
	var told: Array = []
	var listen := func(list: Array, _v: float) -> void: told.append_array(list)
	things.fell_here.connect(listen)
	var fast := things.drive(car, -side * 10.0, kind, size, 1.0 / 60.0)
	t.check(things.is_down(id) and fast.length() < 10.0 and fast.length() > 9.0, "10 m/s goes through: %.2f" % fast.length())
	await _run(0.2)
	t.check(id in told, "the page tells the server")
	things.fell_here.disconnect(listen)
	t.check(_land.thing_of(_world.ray(middle + side, middle - side, TownTile.LAYER_THINGS)) != id, "it does not stop a ray any more")
	await _run(8.0)
	t.check(things.flying.is_empty(), "it lies still")
	things.up(id)
	await _run(0.1)
	t.equal(_land.thing_of(_world.ray(middle + side, middle - side, TownTile.LAYER_THINGS)), id, "the server puts it up again")
	return true


func test_what_falls_throws_chips_and_takes_its_bullet_holes_with_it() -> bool:
	await _start()
	await _go(-60, -300)
	await _until(_land.settled)
	var fx := Fx.new()
	_world.modules[&"fx"] = fx
	_world.add_child(fx)
	var things := _land.things
	var at := _first(TownThings.PANEL, "picket")
	var box := things.boxes(at[0], at[1])[0]
	var middle: Vector3 = box[0].origin
	_player.place(middle + Vector3(4, 1, 4), 0.0)
	things.down(int(at[0].ids[at[1]]), 0, 10.0)
	t.check(fx.marks.gone.call(middle + box[0].basis.z * box[1].z), "the hole in the panel goes")
	t.check(not fx.marks.gone.call(middle + Vector3(0, 0, 0) + box[0].basis.z * (box[1].z + 0.3)), "a hole in a wall behind it stays")
	t.check(fx.thrown.size() == 1 and fx.thrown[0].n == 18 and fx.thrown[0].color == 0x7a5c3f, "chips of wood: %s" % [fx.thrown])
	t.check(fx.arcs.is_empty(), "no arc")
	var lamp: Array = []
	var bare: Array = []                   # a pole for wires
	for l: TownThings.Layer in things.layers.values():
		for n in l.ids.size():
			if String(things.class_of(l, n).title).begins_with("lamp"):
				if things._pieces(l, n).any(func(p: Array) -> bool: return TownThings.has_lamp(l.tile.doc.entries[p[0]].part)):
					lamp = [l, n]
				else:
					bare = [l, n]
	t.check(lamp and bare, "a lamp post and a pole without a lamp")
	_player.place(things._at(bare[0], bare[1]) + Vector3(4, 1, 4), 0.0)
	things.down(int(bare[0].ids[bare[1]]), 0, 10.0)
	t.check(fx.arcs.is_empty(), "a pole without a lamp makes no arc")
	things.up(int(bare[0].ids[bare[1]]))
	var foot: Vector3 = things._at(lamp[0], lamp[1])
	_player.place(foot + Vector3(4, 1, 4), 0.0)
	things.down(int(lamp[0].ids[lamp[1]]), 0, 10.0)
	t.check(fx.arcs.size() == 1 and fx.arcs[0].y > foot.y + 0.9 * lamp[0].rows[lamp[1] * 14 + 6], "its lamp makes an arc at the top: %s over %s" % [fx.arcs, foot])
	things.up(int(at[0].ids[at[1]]))
	things.up(int(lamp[0].ids[lamp[1]]))
	_world.modules.erase(&"fx")
	fx.free()
	return true


func test_the_collision_comes_first_round_him_and_then_on_his_way() -> bool:
	var squares := TownSquares.new()
	for at: Vector2 in [Vector2(-90, 10), Vector2(90, 10), Vector2(10, 40), Vector2(10, 10), Vector2(10, 90), Vector2(300, 10)]:
		squares.add(at.x, at.y, [at])
	var eye := Vector3(10, 0, 20)
	t.check(squares.is_near(eye), "the walls round him wait")
	var order: Array = []
	for i in 6:
		order.append(squares.next(eye, Vector3(64, 0, 0))[0])
	t.equal(order.slice(0, 3), [Vector2(10, 10), Vector2(10, 40), Vector2(90, 10)], "his square, the next one, what he walks to")
	t.check(squares.next(eye).is_empty(), "nothing waits: %s" % [order])
	t.equal([Territory.budget_of(0.016, false), Territory.budget_of(0.05, false), Territory.budget_of(0.05, true), Territory.budget_of(1.0, true)], [2000, 6000, 17500, 20000], "a slow computer gives the same share of its frame")
	return true


func test_he_waits_for_the_walls_and_fences_beside_him() -> bool:
	await _start()
	await _go(-60, -300)
	await _until(_land.settled)
	var at := Vector3(-60, _land.ground(-60, -300), -300)
	t.check(_land.ready_at(at.x, at.z, at.y), "all is there")
	var tile: TownTile = _land.tiles[_land.key_at(at.x, at.z)]
	var fence: TownThings.Layer = _land.things.layers[tile.key]
	_land.set_process(false)
	_land._squares.add(at.x, at.z, [fence, 0])
	t.check(not _land.ready_at(at.x, at.z, at.y) and _land.ready_at(at.x, at.z), "a fence beside him waits")
	_land._squares = TownSquares.new()
	# a house of this tile that stands over its border: its wall is in the square at the edge, 40 m from him
	var house: TownHouses.House = _land.houses._of_tile[tile.key][0]
	var was := house.box
	var edge := Vector3(tile.rect.position.x + 10.0, at.y, tile.rect.get_center().y)
	house.box = AABB(Vector3(edge.x - 60.0, at.y, edge.z - 5.0), Vector3(55, 5, 10))
	_land.houses._rect_of.erase(tile.key)
	var out := Vector3(edge.x - 50.0, at.y, edge.z)
	t.check(_land.houses.walls_at(out, _land.tiles, _land._old), "its wall is there")
	tile.solid = false
	tile._left[TownSquares.square(edge.x, edge.z)] = 1
	t.check(not _land.houses.walls_at(out, _land.tiles, _land._old), "its wall waits")
	tile._left.clear()
	tile.solid = true
	house.box = was
	_land.houses._rect_of.erase(tile.key)
	_land.set_process(true)
	return true


func test_a_better_load_of_a_tile_takes_its_place_in_one_frame() -> bool:
	await _start()
	await _go(-60, -300)
	await _until(_land.settled)
	for simple: bool in [false, true]:
		await _swap(simple)
	return true


## `simple`: the tile came without its detail file, so without houses that open; else only without its waters.
func _swap(simple: bool) -> void:
	var key := _land.key_at(-60, -300)
	var first: TownTile = _land.tiles[key]
	var house: TownHouses.House = _land.houses._of_tile[key][0]
	if simple:
		_land.houses.remove(key)
	first.simple = true                    # it asks again
	var without := 0
	var seen := 0
	var gone := 0
	var ends := Time.get_ticks_msec() + 60000
	var over := func() -> bool: return _land.tiles.has(key) and _land.tiles[key] != first and _land.tiles[key].solid and _land.tiles[key].shown
	while not over.call() and Time.get_ticks_msec() < ends:
		await (t as SceneTree).process_frame
		seen += 1
		var there: bool = is_instance_valid(first) and first.visible or _land.tiles.has(key) and _land.tiles[key].visible
		var ground := _world.ray(Vector3(-60, 5, -300), Vector3(-60, -40, -300))
		gone += int(not there or not _land.ready_at(-60, -300) or ground.is_empty())
		without += int(not _land.things.layers.has(key) or not _land._lamps.has(key) or _land.houses.holds(key) == (simple and _land.tiles[key] == first))
	t.check(over.call(), "the new tile is there after %d frames" % seen)
	t.equal(gone, 0, "in no frame the ground or the picture is missing")
	t.equal(without, 0, "in no frame its things, street lamps or houses are missing")
	t.check((_land.houses._of_tile[key][0] == house) != simple, "the houses that were there keep their rooms")
	for i in 3:
		await (t as SceneTree).process_frame
	t.check(_land._old.is_empty(), "the old one goes")


func test_the_eye_under_the_river_sees_what_the_water_mirrors() -> bool:
	var eye := Transform3D(Basis.from_euler(Vector3(-0.1, 0.7, 0.0)), Vector3(40, 3, -20))
	var under := TownCity.under(eye, -8.0)
	t.check(absf(under.basis.determinant() - 1.0) < 1e-5, "a turn, not a mirror: the front faces stay in front")
	for p: Vector3 in [Vector3(300, 20, -500), Vector3(-100, 5, -900)]:
		var in_water := eye.affine_inverse() * Vector3(p.x, -16.0 - p.y, p.z)
		t.check((under.affine_inverse() * p).distance_to(Vector3(in_water.x, -in_water.y, in_water.z)) < 1e-3, "%s is in its picture where the water shows it, upside down" % p)
	return true


func test_gate_opens() -> bool:
	await _start()
	await _go(-60, -300)
	var at := _first(TownThings.GATE)
	t.check(not at.is_empty(), "a gate")
	var leaf: TownThings.Leaf = _land.things._leaves(at[0], at[1])[0]
	t.check(not _land.things.is_open(leaf), "a gate is closed")
	_land.things.use(leaf)
	await _run(1.0)
	t.check(is_equal_approx(leaf.angle, leaf.open_angle), "open: %.2f" % leaf.angle)
	_land.things.set_gate(leaf.id, false)
	await _run(1.0)
	t.check(leaf.angle == 0.0, "closed again")
	return true


func test_waters_have_a_depth() -> bool:
	await _start()
	await _go(790, -760)
	var s := _land.stream(790, -772, 60.0)
	t.check(not s.is_empty(), "the Laucesa runs at the mill: %s" % s)
	var on := Vector3(s.x, s.y - 0.2, s.z)
	await _until(func() -> bool: return _land.tiles.has(_land.key_at(on.x, on.z)))      # the river can be in the next tile
	t.check(_land.water_depth(on) > 0.05, "a point under its surface is wet: %.2f" % _land.water_depth(on))
	t.check(_land.water_depth(Vector3(790, 40, -760)) == 0.0, "the air is dry")
	return true


## The depth by all waters of the map, without the list of the square.
func _depth_of_all(at: Vector3) -> float:
	var tile: TownTile = _land.tiles.get(_land.key_at(at.x, at.z))
	var wet := tile != null and tile.has_water()
	var d := maxf(0.0, tile.water_level(at.x, at.z) - at.y) if wet else 0.0
	var p := Vector2(at.x, at.z)
	for w in _land._waters:
		if w.level - at.y > d and not (wet and _land._replaced.has(w.body)) and w.box.has_point(p) and Geometry2D.is_point_in_polygon(p, w.ring):
			d = w.level - at.y
	return d


## The waters are asked for by squares: at each shore, on dry streets and for all points of a car that rolls into the water the depth is that of all
## waters. The function does not know if somebody sits in the car. Fixed dice.
func test_the_squares_of_the_waters_change_no_depth() -> bool:
	await _start()
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	var wet := 0
	var wrong := 0
	for i in 6000:
		var ring: PackedVector2Array = _land._waters[rng.randi() % _land._waters.size()].ring
		var far: float = [0.0, 1.0, 30.0][i % 3]
		var q := ring[rng.randi() % ring.size()] + Vector2(rng.randfn(), rng.randfn()) * far
		if i % 4 == 0:
			q = Vector2(rng.randf_range(-3000, 3000), rng.randf_range(-3000, 3000))
		var at := Vector3(q.x, rng.randf_range(-12.0, 4.0), q.y)
		var d := _depth_of_all(at)
		wet += int(d > 0.0)
		wrong += int(d != _land.water_depth(at))
	t.check(wet > 500, "wet places: %d" % wet)
	t.equal(wrong, 0, "places with another depth")
	var rolled := 0
	for w in _land._waters:
		var ring: PackedVector2Array = w.ring
		var from: Vector2 = ring[0] + (ring[0] - (w.box as Rect2).get_center()).normalized() * 20.0
		for half: Vector2 in [Vector2(0.6, 1.5), Vector2(1.2, 3.4)]:      # the car, the BTR
			for step in 60:
				var p := from.move_toward((w.box as Rect2).get_center(), step * 1.0)
				var pose := Transform3D(Basis(Vector3(rng.randfn(), 0, rng.randfn()).normalized(), rng.randf() * 0.4) * Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, float(w.level) + 1.0 - step * 0.05, p.y))
				var points: Array[Vector3] = [pose.origin, pose * Vector3(0, 0, -half.y)]
				for f: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					points.append(pose * Vector3(f.x * half.x, 0, f.y * half.y))
				for at in points:
					var d := _depth_of_all(at)
					rolled += int(d > 0.0)
					wrong += int(d != _land.water_depth(at))
	t.check(rolled > 1000, "points of a car in the water: %d" % rolled)
	t.equal(wrong, 0, "points of a car with another depth")
	return true
