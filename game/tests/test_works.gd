extends RefCounted
## The models of the sandbag walls: what #124 builds on, and the sizes that the server counts with (data/prices.json of the server).

const HEIGHTS: Array[float] = [1.10, 1.10, 0.55, 1.45]
const PARTS: Array[float] = [1.0, 1.0, 0.67, 0.35]

var t: Object


func _triangles(mesh: Mesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3


func test_the_sacks_have_their_size_and_level() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for shape in Sacks.SHAPES.size():
		for level in 2:
			var mesh := sacks.sack(shape, level)
			var box := mesh.get_aabb()
			t.check(_triangles(mesh) <= [420, 120][level], "%s %d: %d triangles" % [Sacks.SHAPES[shape], level, _triangles(mesh)])
			t.check(absf(box.position.y) < 0.02 or shape == 2, "%s %d stands on its origin: %s" % [Sacks.SHAPES[shape], level, box])
	var flat := sacks.sack(0, 0).get_aabb().size
	t.check(flat.distance_to(Vector3(0.54, 0.20, 0.32)) < 0.015, "a sack is 0.54 x 0.20 x 0.32 m: %s" % flat)
	t.check(sacks.sack(1, 0).get_aabb().end.x > sacks.sack(0, 0).get_aabb().end.x + 0.05, "the ear is at +x")
	t.check(sacks.sack(2, 0).get_aabb().position.y < -0.01, "the end of sack_c hangs down")
	return true


func test_a_far_piece_is_as_high_as_the_server_says() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for kind in Sacks.KINDS.size():
		for stage in Sacks.STAGES:
			var mesh := sacks.piece(kind, stage)
			var high := HEIGHTS[kind] * PARTS[stage] if stage < 4 else 0.20
			t.check(absf(mesh.get_aabb().end.y - high) < 0.04, "%s %d: %.2f m high, not %.2f" % [Sacks.KINDS[kind], stage, mesh.get_aabb().end.y, high])
			t.check(_triangles(mesh) <= 90, "%s %d: %d triangles" % [Sacks.KINDS[kind], stage, _triangles(mesh)])
			t.check(mesh.surface_get_material(0) == sacks.far_material, "%s %d has the far material" % [Sacks.KINDS[kind], stage])
	return true


## The nest from far is the straight piece along the arc: the shoulders are higher than the front.
func test_the_nest_from_far() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for stage in Sacks.STAGES:
		var mesh := sacks.piece(WorksLayout.NEST, stage)
		var box := mesh.get_aabb()
		var high := 1.46 * PARTS[stage] if stage < 4 else 0.20
		t.check(absf(box.end.y - high) < 0.05, "%d: %.2f m high, not %.2f" % [stage, box.end.y, high])
		t.check(box.position.z < -1.45 and box.position.z > -1.95 and box.end.z < 0.2 and absf(box.position.x + box.end.x) < 0.1, "%d: a half round before its middle, %s" % [stage, box])
		t.check(_triangles(mesh) == 2 * _triangles(sacks.piece(WorksLayout.STRAIGHT, stage)), "%d: %d triangles" % [stage, _triangles(mesh)])
		t.check(mesh.surface_get_material(0) == sacks.far_material, "%d has the far material" % stage)
		t.equal(mesh.surface_get_format(0), sacks.sack(0, 0).surface_get_format(0), "%d has the vertex form of the sacks" % stage)
	var points: PackedVector3Array = sacks.piece(WorksLayout.NEST, 0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var front := 0.0
	for p in points:
		var far := Vector2(p.x, p.z).length()
		t.check(far > 1.1 and far < 1.6, "a corner %.2f m from the middle" % far)
		if absf(p.x) < 0.5:
			front = maxf(front, p.y)
	t.check(absf(front - 1.1) < 0.05, "the front is %.2f m high" % front)
	return true


## A Mac keeps 96 render pipelines: all of a wall has one shader and one vertex form.
func test_all_of_a_wall_has_one_vertex_form() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	var form := sacks.sack(0, 0).surface_get_format(0)
	var others := {"rope": WorksHeap._rope(sacks, 0), "block": sacks.alike(PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP]))}
	for shape in Sacks.SHAPES.size():
		for level in 2:
			others["%d %d" % [shape, level]] = sacks.sack(shape, level)
	for kind in Sacks.KINDS.size():
		for stage in Sacks.STAGES:
			others["far %d %d" % [kind, stage]] = sacks.piece(kind, stage)
	for title: String in others:
		t.equal(others[title].surface_get_format(0), form, title)
	t.check(sacks.near_material.shader == sacks.far_material.shader, "one shader")
	var bar := PackedVector3Array()
	WorksHeap._stick(bar, Vector3.DOWN, Vector3.UP, 0.5)
	for i in range(0, bar.size(), 3):
		var out := (bar[i + 2] - bar[i]).cross(bar[i + 1] - bar[i])
		t.check(out.dot(bar[i] + bar[i + 1] + bar[i + 2]) > 0.0, "side %d of a bar looks out" % (i / 3))
	return true


func test_the_textures_are_small() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	var bytes := 0
	for material: ShaderMaterial in [sacks.near_material, sacks.far_material]:
		for map: String in ["albedo_map", "normal_map", "packed_map"]:
			var image: Image = (material.get_shader_parameter(map) as Texture2D).get_image()
			t.check(image.get_width() == (512 if material == sacks.near_material else 256), "%s of %s: %d px" % [map, material.resource_name, image.get_width()])
			bytes += image.get_data_size()
	t.check(bytes < 3_000_000, "the textures take %d bytes" % bytes)
	return true


# ---------------------------------------------------------------- the layout and the module

const Works := preload("res://works/works.gd")

var _room: SubViewport
var _world: World
var _works: Node3D


static func _free_ends() -> Array[WorksLayout.End]:
	return [WorksLayout.End.new(), WorksLayout.End.new()]


static func _flat(kind: Dictionary) -> PackedFloat32Array:
	var out := WorksLayout.ground_places(kind)
	out.fill(0.0)
	return out


static func _alone(id: int, k: int, stage := 0) -> Array[WorksLayout.Sack]:
	var kind: Dictionary = WorksLayout.WALLS.kinds[k]
	return WorksLayout.sacks(id, k, kind, stage, WorksLayout.standing(kind, stage, WorksLayout.WALLS), _free_ends(), _flat(kind))


## A world with a ground, `slope` = its rise along x.
func _open(slope := 0.0) -> void:
	_room = SubViewport.new()            # a space of its own: the bodies of the other suites are not in it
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
	player.position = Vector3(0, 0, -5)
	var ground := StaticBody3D.new()
	ground.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200, 1, 200)
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	ground.rotation.z = atan(slope)
	_world.add_child(ground)
	_works = Works.new()
	_world.modules[&"works"] = _works
	_world.add_child(_works)
	_works.setup(_world)
	await _steps(2)


func _steps(n: int) -> void:
	for i in n:
		await (t as SceneTree).physics_frame
	await (t as SceneTree).process_frame


func _settle() -> void:
	for i in 200:
		await _steps(1)
		if _works._queue.is_empty() and _works._sacks and not _works.cells.values().any(func(c: WorksHeap) -> bool: return c.dirty):
			break
	await _steps(2)


func _close() -> void:
	_room.free()
	await (t as SceneTree).process_frame


static func _row(id: int, k: int, x: float, z: float, yaw := 0.0, y := 0.0) -> Array:
	var full: int = WorksLayout.WALLS.kinds[k].sacks
	return [id, k, x, y, z, yaw, full * 10, full, 1, 0]


## A curve of 6 straight pieces, each turned by `turn` against the one before it.
static func _curve(turn: float) -> Array:
	var out := []
	var at := Vector3.ZERO
	for i in 6:
		var yaw := i * turn
		var way := Basis(Vector3.UP, yaw).x
		at += way
		out.append(_row(i + 1, 0, at.x, at.z, yaw))
		at += way
	return out


func test_a_piece_has_its_sacks_the_same_on_each_page() -> bool:
	for k in 5:
		var a := _alone(7, k)
		var b := _alone(7, k)
		t.equal(a.size(), int(WorksLayout.WALLS.kinds[k].sacks), "%s has the sacks of its price" % WorksLayout.WALLS.kinds[k].id)
		t.check(range(a.size()).all(func(i: int) -> bool: return a[i].pose == b[i].pose and a[i].shape == b[i].shape and a[i].four == b[i].four), "%s is the same twice" % WorksLayout.WALLS.kinds[k].id)
		var other := _alone(8, k)
		t.check(range(a.size()).any(func(i: int) -> bool: return a[i].pose != other[i].pose), "another number looks different")
	return true


## At least 60 % of each sack lies on the row below it, and no joint lies over a joint.
func test_no_sack_hangs_over_the_air() -> bool:
	for k in 4:
		var kind: Dictionary = WorksLayout.WALLS.kinds[k]
		for case in 9:
			var ends := _free_ends()
			for i in 2:
				ends[i].rows = [0, WorksLayout.rows_of(kind), 3][[case % 3, case / 3][i]]
				ends[i].own = true
			for stage in 4:
				var rows: Dictionary[int, Array] = {}
				for p in WorksLayout.places(k, kind, WorksLayout.standing(kind, stage, WorksLayout.WALLS), ends):
					var wide := 0.16 if p[2] else 0.27
					rows.get_or_add(p[0], []).append(Vector2(p[1] - wide, p[1] + wide))
				for i in 2:      # the other piece goes on behind a joint
					for row in ends[i].rows:
						if rows.has(row):
							var from := WorksLayout.half_of(kind) * (1 if i else -1)
							rows[row].append(Vector2(minf(from, from * 2.0), maxf(from, from * 2.0)))
				var worst := 1.0
				for row: int in rows:
					if row == 0:
						continue
					for sack: Vector2 in rows[row]:
						if sack.y - sack.x > 0.6:
							continue
						var held := 0
						for step in 54:
							var x := lerpf(sack.x, sack.y, (step + 0.5) / 54.0)
							held += int(rows[row - 1].any(func(b: Vector2) -> bool: return x >= b.x and x <= b.y))
						var least := 0.5 if k == 3 and row == 7 else 0.6      # over the slot a sack rests on one end
						worst = minf(worst, held / 54.0 / least * 0.6)
				t.check(worst >= 0.6, "%s, ends %d, stage %d: a sack lies on %.0f %% of its length" % [Sacks.KINDS[k], case, stage, worst * 100.0])
	return true


func test_two_pieces_become_one_wall() -> bool:
	await _open()
	var plans := {"straight": [_row(1, 0, 0, 0), _row(2, 0, 2, 0)], "curve": _curve(0.35), "turned": [_row(1, 0, 0, 0), _row(2, 0, 2, 0, PI)],
		"corner": [_row(1, 1, 0, 0), _row(2, 0, 1.237, 1.237, -PI / 4.0)], "low": [_row(1, 0, 0, 0), _row(2, 2, 2, 0)], "embrasure": [_row(3, 0, 0, 0), _row(2, 3, 2, 0), _row(1, 0, 4, 0)]}
	for title: String in plans:
		_works.demo(plans[title])
		await _settle()
		var middles: Array[Vector3] = []
		for p: Works.Piece in _works.pieces.values():
			var home: Vector3 = Works._origin(p.cell)
			for shape in p.near:
				for i in p.near[shape].size() / 16:
					var b: PackedFloat32Array = p.near[shape]
					middles.append(home + Vector3(b[i * 16 + 3], b[i * 16 + 7], b[i * 16 + 11]))
			t.check(p.ends[0].rows + p.ends[1].rows > 0, "%s: piece %d has a joint" % [title, p.id])
		var least := INF
		for i in middles.size():
			for k in i:
				least = minf(least, middles[i].distance_to(middles[k]))
		t.check(least > 0.10, "%s: two sacks are %.2f m apart" % [title, least])
		# the joint of an odd row is closed: a sack lies on it
		if title in ["straight", "turned"]:
			for row in 3:
				var at := Vector3(1, 0.18 * (2 * row + 1), 0)
				t.equal(middles.filter(func(m: Vector3) -> bool: return m.distance_to(at) < 0.09).size(), 1, "%s: one sack on the joint of row %d" % [title, 2 * row + 1])
	await _close()
	return true


func test_a_wall_stops_a_ray_and_its_slot_does_not() -> bool:
	await _open()
	_works.demo([_row(1, 0, 0, 0), _row(2, 3, 10, 0), _row(3, 2, 20, 0), _row(4, 1, 30, 0)])
	await _settle()
	var through := func(x: float, y: float) -> Dictionary: return _world.ray(Vector3(x, y, -3), Vector3(x, y, 3))
	var hit: Dictionary = through.call(0.0, 0.9)
	t.check(hit and hit.surface == "sandbag" and hit.collider.get_meta("work") == 1, "a ray at 0.9 m stops: %s" % hit)
	t.check(through.call(0.0, 1.2).is_empty(), "one at 1.2 m passes")
	t.check(through.call(0.8, 0.9).is_empty() and not through.call(0.8, 0.6).is_empty(), "the free end is lower")
	t.check(through.call(10.0, 1.0).is_empty(), "one through the slot passes")
	t.check([[10.0, 0.6], [10.0, 1.35], [9.6, 1.0], [10.4, 1.0]].all(func(p: Array) -> bool: return not through.call(p[0], p[1]).is_empty()), "round the slot it stops")
	t.check(not through.call(20.0, 0.5).is_empty() and through.call(20.0, 0.6).is_empty(), "the low wall")
	t.check(not through.call(30.4, 0.6).is_empty() and not through.call(29.9, 1.0).is_empty(), "the corner")
	t.equal([_works.piece_at(Vector3(0.5, 0.5, 0.1)), _works.piece_at(Vector3(0.5, 0.5, 2.0)), _works.near(Vector3(9, 0, 0), 1.0).size()], [1, 0, 1], "the pieces at a place")
	t.check(absf(_works.top_at(Vector3.ZERO) - 1.1) < 0.02 and is_nan(_works.top_at(Vector3(0, 0, 3))), "the top of the wall")
	await _close()
	return true


func test_the_server_changes_a_wall() -> bool:
	await _open()
	var ways := WayFinder.new()
	_world.add_child(ways)
	ways.setup(_world)
	var told: Array[Array] = []
	_works.changed.connect(func(id: int) -> void: told.append(["changed", id]))
	_works.gone.connect(func(id: int) -> void: told.append(["gone", id]))
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS}, "works": [_row(1, 0, 0, 0)]})
	await _settle()
	var knows := func(high: float) -> bool:
		for i in 300:
			ways.step(0.016, _world.player.position, [])
			await _steps(1)
			if ways.complete() and (ways._walls[1][3] if ways._walls.has(1) else 0.0) == high:
				break
		return (ways._walls[1][3] if ways._walls.has(1) else 0.0) == high and not ways._solids.any(func(s: WayFinder.Solid) -> bool: return s.node.get_parent().has_meta("work"))
	t.check(await knows.call(1.1), "the way finder knows the wall")
	var heights := []
	for hp: float in [180.0, 170.0, 100.0, 40.0]:
		_works.take({"t": "bhp", "l": [[1, hp, 24, 16]]})
		await _settle()
		heights.append(snappedf(maxf(0.0, _works.top_at(Vector3.ZERO)), 0.01))
	t.equal(heights, [1.1, 1.1, 0.74, 0.38], "the height goes with the stage")
	t.equal(told.filter(func(e: Array) -> bool: return e[0] == "changed").size(), 4, "news only for another stage: %s" % [told])
	t.check(await knows.call(0.0), "a stump is in nobody's way")
	_works.take({"t": "bhp", "l": [[1, 0, 24, 16]]})
	await _settle()
	t.check(is_nan(_works.top_at(Vector3.ZERO)) and _works.pieces[1].stage == WorksLayout.HEAP, "a heap stops nobody")
	_works.take({"t": "bnew", "b": [[2, 0, 6, 0, 0, 0, 0, 0, 1, 0]]})
	await _settle()
	t.check(is_nan(_works.top_at(Vector3(6, 0, 0))), "a site without sacks")
	_works.take({"t": "bhp", "l": [[2, 120, 12, 0]]})
	await _settle()
	var sacks := 0
	for shape in _works.pieces[2].near:
		sacks += _works.pieces[2].near[shape].size() / 16
	t.equal([sacks, _works.pieces[2].rows], [12, 3], "half of a site")
	_works.take({"t": "bgone", "l": [[1, 0], [2, 0]]})
	await _settle()
	t.equal([_works.pieces.size(), _works.cells.size(), _works.get_child_count()], [0, 0, 3], "nothing but the builder, the guns and the falling sacks stays")
	await _close()
	return true


## Sand stops each gun of a person at a whole wall. The machine gun and the rifle go through a worn one, the gun of the BTR through all.
func test_a_wall_stops_a_round() -> bool:
	await _open()
	var trace := ShotTrace.new(_world)
	var from := Vector3(0.1, 0.6, -4)
	var comes := func(sand: float) -> Dictionary:
		var hit := trace.reach(from, Vector3.BACK, 20.0)
		var list := []
		var out: Dictionary = _works.shot(hit.work, hit.position, Vector3.BACK, sand, list)
		t.equal([hit.surface, list], ["sandbag", [1]], "it meets the piece")
		return out
	for hp: float in [240.0, 180.0, 170.0, 122.0, 118.0]:
		_works.demo([[1, 0, 0, 0, 0, 0.0, hp, 24, 1, 0]])
		await _settle()
		var through: Array[String] = []
		for w in Arsenal.guns.size():
			var sand := Arsenal.effective(w, Arsenal.default_mods(w)).sand
			if sand > 0.0 and comes.call(sand):
				through.append(Arsenal.guns[w].id)
		var ap: bool = not comes.call(28.0).is_empty()
		t.equal([through, ap], [[] as Array[String] if hp > 120.0 else ["svd", "pkp", "mosin", "dp27"] as Array[String], hp <= 180.0], "with %d of 240 health" % hp)
		var big: Dictionary = comes.call(60.0)
		t.check(big and absf(big.at.z - WorksLayout.THICK / 2.0) < 0.02 and big.sand > 27.0, "the heavy gun comes out on the other side: %s" % big)
	_close()
	return true


## A car goes through a wall with 40 kJ, else the wall stops it. The page tells the server of it once.
func test_a_car_breaks_through() -> bool:
	await _open()
	for row: Array in [[0, 25.0, 1100.0, 240, false], [0, 40.0, 1100.0, 240, true], [0, 25.0, 1100.0, 120, true], [3, 33.0, 1100.0, 300, false], [2, 20.0, 1100.0, 120, true], [0, 10.0, 13600.0, 240, true]]:
		_works.demo([[1, row[0], 0, 0, 0, 0.0, row[3], WorksLayout.WALLS.kinds[row[0]].sacks, 1, 0]])
		await _settle()
		var at := Transform3D(Basis.IDENTITY, Vector3(0, 0, 4))
		var v := Vector3(0, 0, -row[1] / 3.6)
		var broken := []
		var all := []
		for i in 60:
			broken.clear()
			v = _works.drive(at, v, row[2], Vector4(0.84, 2.14, 0.1, 1.45), 1.0 / 60.0, broken)
			all.append_array(broken.duplicate(true))
			at.origin += v / 60.0
		var left: float = row[1] / 3.6 if not row[4] else sqrt((row[1] / 3.6) ** 2 - 2000.0 * float(WorksLayout.WALLS.kinds[row[0]].energy) * row[3] / (WorksLayout.WALLS.kinds[row[0]].sacks * 10.0) / row[2])
		t.equal([all.size(), _works.pieces[1].rows == 0], [int(row[4]), row[4]], "%s" % [row])
		t.check(absf(-v.z - left) < 0.01, "it goes on with %.1f km/h, not %.1f" % [-v.z * 3.6, left * 3.6])
	_close()
	return true


## A wall that loses health loses sacks and never gets one, and what lies on the ground stays where it fell.
func test_a_wall_only_gets_lower() -> bool:
	for k in 5:
		var kind: Dictionary = WorksLayout.WALLS.kinds[k]
		var before := []
		var lay := []
		for hp in range(int(kind.sacks) * 10, -1, -5):
			var stage := WorksLayout.stage_of(hp / (kind.sacks * 10.0), WorksLayout.WALLS)
			var list := WorksLayout.sacks(7, k, kind, stage, WorksLayout.standing(kind, stage, WorksLayout.WALLS), _free_ends(), _flat(kind), 1.0, -1, WorksLayout.torn_of(hp, kind.sacks, WorksLayout.WALLS))
			var stand := list.filter(func(x: WorksLayout.Sack) -> bool: return x.row >= 0)
			var fell := list.filter(func(x: WorksLayout.Sack) -> bool: return x.row < 0).map(func(x: WorksLayout.Sack) -> Transform3D: return x.pose)
			if before and (stand.size() > before.size() or fell.slice(0, lay.size()) != lay):
				t.check(false, "kind %d at %d health: %d sacks after %d, on the ground %d after %d" % [k, hp, stand.size(), before.size(), fell.size(), lay.size()])
			before = stand
			lay = fell
		t.equal([before.size(), lay.size() >= 8], [0, true], "kind %d ends as a heap of %d" % [k, lay.size()])
	return true


## The sacks in the air come down exactly where the wall draws them then. Until this moment nobody sees them twice, and a late page sees them lie.
func test_sacks_fall_to_their_places() -> bool:
	await _open(0.2)
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS}, "works": [_row(1, 0, 0, 0)]})
	await _settle()
	var count := func(p: Object) -> int: return p.near.values().reduce(func(n: int, b: PackedFloat32Array) -> int: return n + b.size() / 16, 0)
	var p: Object = _works.pieces[1]
	var falls: WorksCollapse = _works.collapse
	for row: Array in [[110.0, 5], [50.0, 7], [0.0, 11]]:
		_works.take({"t": "bhp", "l": [[1, row[0], 24, 16]]})
		await _settle()
		var standing := WorksLayout.places(0, WorksLayout.WALLS.kinds[0], p.rows, p.ends).size()
		var lay: int = {110.0: 0, 50.0: 5, 0.0: 7}[row[0]]
		t.equal([count.call(p), falls.flights.is_empty()], [standing + lay, false], "at %d health the new ones are in the air" % row[0])
		var ends: Array[Vector3] = []
		for f: WorksCollapse.Flight in falls.flights:
			if f.piece == 1:
				t.check(WorksCollapse.pose_of(f).origin.distance_to(f.from.origin) < 0.4, "it starts at its place in the wall")
				ends.append(f.to.origin)
		for i in 240:
			falls._process(1.0 / 60.0)
			if p.lies:
				break
		_works._draw()
		t.equal([p.lies, count.call(p)], [true, standing + row[1]], "then they lie: %d" % row[1])
		var there: Array = _works._sacks_of(p).filter(func(x: WorksLayout.Sack) -> bool: return x.row < 0).map(func(x: WorksLayout.Sack) -> Vector3: return x.pose.origin)
		t.check(ends.all(func(at: Vector3) -> bool: return there.any(func(b: Vector3) -> bool: return b.distance_to(at) < 0.001)), "at the place where they fell")
		for at: Vector3 in there:
			var ground := _world.ray(at + Vector3.UP, at + Vector3.DOWN * 2.0, Site.LAYER_WORLD, [p.body.get_rid()] as Array[RID])
			t.check(absf(at.y - ground.position.y) < 0.09, "on the slope: %.2f m from the ground" % (at.y - ground.position.y))
	for i in 600:
		falls._process(1.0 / 60.0)
	t.equal([falls.flights.size(), falls.tears.size()], [0, 0], "nothing is left in the air")
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS}, "works": [[1, 0, 0, 0, 0, 0.0, 50.0, 24, 1, 16]]})
	await _settle()
	t.equal([falls.flights.size(), _works.pieces[1].lies], [0, true], "who comes late sees them lie")
	# 6 pieces that burst at once: not more in the air than there is room for
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS}, "works": range(6).map(func(i: int) -> Array: return _row(i + 1, 0, i * 2.0, 0))})
	await _settle()
	_works.take({"t": "bhp", "l": range(6).map(func(i: int) -> Array: return [i + 1, 0, 24, 16])})
	var most := 0
	var longest := 0
	for i in 60:
		var from := Time.get_ticks_usec()
		_works._process(1.0 / 60.0)
		falls._process(1.0 / 60.0)
		longest = maxi(longest, Time.get_ticks_usec() - from)
		most = maxi(most, falls.flights.size())
		await _steps(1)
	print("works: 6 pieces burst, %d sacks in the air, the longest step %d us" % [most, longest])
	t.check(most > 20 and most <= WorksCollapse.MOST and longest < 12000, "%d in the air, %d us" % [most, longest])
	_works.take({"t": "bgone", "l": [[1, 1]]})
	t.check(falls.flights.size() > 0, "an old heap sinks")
	_close()
	return true


## A gun rests at each place of a wall, and a player gets over what is not too high (#129).
func test_a_player_rests_and_climbs_at_a_wall() -> bool:
	await _open()
	var high := {}
	for row: Array in [[0, 240.0, 1.1, true], [0, 110.0, 0.74, true], [2, 120.0, 0.55, true], [3, 300.0, 0.72, false], [0, 0.0, NAN, false]]:
		_works.demo([[1, row[0], 0, 0, 0, 0.0, row[1], WorksLayout.WALLS.kinds[row[0]].sacks, 1, 0]])
		await _settle()
		for side: float in [-1.0, 1.0]:
			var win: Dictionary = _works.rest_at(Vector3(0.1, 0, side * 0.5), Vector3(0, 0, -side))
			if is_nan(row[2]):
				t.equal(win, {}, "nothing at a heap")
				continue
			t.check(win.get("rest", false) and absf(win.sill - row[2]) < 0.03 and win.out.z * side < -0.99, "%s from %d: %s" % [row, side, win])
			t.equal(win.get("jump", false), row[3], "over it: %s" % [row])
			high[row[2]] = win.get("up_s", 0.0) + win.get("through_s", 0.0) if row[3] else 0.0
		t.equal(_works.rest_at(Vector3(0.1, 0, 0.5), Vector3.BACK), {}, "not with the back to it")
		t.equal(_works.rest_at(Vector3(0.1, 0, 1.6), Vector3.FORWARD), {}, "not from far away")
	t.check(absf(high[1.1] - 0.75) < 0.01 and absf(high[0.55] - 0.45) < 0.01, "the times: %s" % high)
	# a car or a tree stands behind it
	_works.demo([_row(1, 0, 0, 0)])
	await _settle()
	_block(Vector3(0, 0.75, -0.8), Vector3(1.6, 1.5, 0.6))
	await _steps(2)
	var shut: Dictionary = _works.rest_at(Vector3(0.1, 0, 0.5), Vector3.FORWARD)
	t.check(not shut.get("jump", false), "nobody jumps into a thing behind it: %s" % shut)
	_close()
	# along a curve the place of the gun does not jump
	await _open()
	_works.demo(_curve(0.3))
	await _settle()
	var last := Vector3.INF
	var places := 0
	for row in _curve(0.3):
		var pose := Transform3D(Basis(Vector3.UP, row[5]), Vector3(row[2], row[3], row[4]))
		for x: float in [-0.75, -0.25, 0.25, 0.75]:
			var win: Dictionary = _works.rest_at(pose * Vector3(x, 0, 0.5), pose.basis * Vector3.FORWARD)
			places += int(win.get("rest", false))
			if win and last.is_finite():
				t.check(last.distance_to(Vector3(win.centre.x, win.sill, win.centre.z)) < 0.75, "from %s to %s" % [last, win.centre])
			last = Vector3(win.centre.x, win.sill, win.centre.z) if win else Vector3.INF
	t.check(places >= 22, "the gun lies at %d of 24 places" % places)
	_close()
	return true


## The own player: Space brings him over, the gun lies on the wall, and it goes up when the wall loses a row.
func test_the_player_at_a_wall() -> bool:
	await _open()
	var player := _world.player
	player.world = _world
	player.site = Site.new()
	_world.add_child(player.site)
	player.set_physics_process(true)
	player.on_floor = true
	_works.demo([_row(1, 0, 0, 0)])
	await _settle()
	player.place(Vector3(0.1, 0.02, 0.6), 0.0)
	await _steps(20)
	t.check(player.start_vault(), "Space at a whole wall: %s" % player.window)
	var ticks := 0
	while player._vault and ticks < 120:
		await _steps(1)
		ticks += 1
	t.check(absf(ticks / 60.0 - 0.75) < 0.12, "over it in %.2f s" % (ticks / 60.0))
	await _steps(50)
	t.check(player.position.z < -0.5 and absf(player.position.y) < 0.1, "he stands behind it: %s" % player.position)
	_module(&"weapons", Rifle.new())
	player.place(Vector3(0.1, 0.02, 0.6), 0.0)
	await _steps(20)
	t.check(player.start_mount(), "the key V: %s" % player.window)
	await _steps(40)
	t.check(player.mounted and absf(player.sill - 1.1) < 0.03, "the gun lies %.2f m over the feet" % player.sill)
	_works.take({"t": "bhp", "l": [[1, 110.0, 24, 16]]})
	await _steps(14)
	t.check(not player.mounted and is_nan(player.sill), "the wall fell: the gun is up")
	_close()
	return true


class Rifle extends Node:
	func sill_gun() -> String:
		return "bipod"


func test_a_late_page_gets_all_pieces_in_steps() -> bool:
	await _open()
	var rows := []
	for i in 400:
		rows.append(_row(i + 1, i % 4, (i % 20) * 4.0 - 40.0, (i / 20) * 4.0 - 40.0))
	_works.demo(rows)
	var frames := 0
	while _works._queue.size() > 0 and frames < 2000:
		await (t as SceneTree).process_frame
		frames += 1
	print("works: 400 pieces in %d frames, the longest piece %d us" % [frames, _works._longest])
	t.check(frames > 5 and _works.pieces.values().all(func(p: Works.Piece) -> bool: return p.made), "in steps: %d frames" % frames)
	await _close()
	return true


func test_a_wall_follows_a_slope() -> bool:
	await _open(tan(deg_to_rad(10.0)))
	_works.demo([_row(1, 0, 0, 0)])
	await _settle()
	for x: float in [-0.9, 0.0, 0.4]:
		var top: float = _works.top_at(Vector3(x, x * tan(deg_to_rad(10.0)), 0))
		t.check(absf(top - (1.1 if x > -0.5 else 0.74) - x * tan(deg_to_rad(10.0))) < 0.03, "the top at %.1f m is %.2f" % [x, top])
	var p: Works.Piece = _works.pieces[1]
	var worst := 0.0
	for shape in p.near:
		var b: PackedFloat32Array = p.near[shape]
		for i in b.size() / 16:
			var x := b[i * 16 + 3] + Works._origin(p.cell).x
			var over := b[i * 16 + 7] - x * tan(deg_to_rad(10.0))
			worst = maxf(worst, absf(over - snappedf(over, WorksLayout.ROW)))
	t.check(worst < 0.03, "each sack lies in its row: %.3f m" % worst)
	await _close()
	return true


## A player walks along the joints of a straight wall and of a curve, pressed against it, in both directions.
func test_nobody_sticks_at_a_joint() -> bool:
	await _open()
	for turn: float in [0.0, 0.25, -0.25]:
		_works.demo(_curve(turn))
		await _settle()
		for back in 2:
			var body := CharacterBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = CapsuleShape3D.new()
			shape.shape.radius = 0.3
			shape.shape.height = 1.75
			shape.position.y = 0.92
			body.add_child(shape)
			body.collision_mask = Site.LAYER_WORLD
			_world.add_child(body)
			var way := []
			for p: Works.Piece in _works.pieces.values():
				way.append(p.pose() * Vector3(0, 0.02, -0.5))
			if back:
				way.reverse()
			body.global_position = way[0]
			var frames := 0
			var at := 1
			while at < way.size() and frames < 400:
				var to: Vector3 = way[at] - body.global_position
				to.y = 0.0
				if to.length() < 0.4:
					at += 1
					continue
				var press := Basis(Vector3.UP, _works.pieces.values()[at if not back else 5 - at].yaw).z * 0.6
				body.velocity = (to.normalized() + press).normalized() * 4.5
				body.move_and_slide()
				frames += 1
				await (t as SceneTree).physics_frame
			t.check(at == way.size() and frames < 220, "turn %.2f, back %d: he came to piece %d in %d steps" % [turn, back, at, frames])
			body.free()
	await _close()
	return true


# ---------------------------------------------------------------- building (#125)

class Server:
	extends Node
	signal event(ev: Dictionary)
	var mode := "play"
	var alive := true
	var my_id := 7
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

class Land:
	extends Node
	var houses := {"doors": {}}
	var things := {"layers": {}}
	var pond := Rect2()

	func ground(_x: float, _z: float) -> float:
		return NAN

	func water_depth(at: Vector3) -> float:
		return 0.4 if pond.has_point(Vector2(at.x, at.z)) else 0.0

class Boxes:
	extends Node
	var boxes: Array = []

	func holds(_box: Dictionary, at: Vector3) -> bool:
		return at.x > 40.0 and at.x < 43.0 and at.z > 0.0 and at.z < 6.0

class Some:
	extends Node
	var all := {}
	var list := {}
	var shops := {"list": []}

const RICH := 100000


func _module(title: StringName, node: Node) -> Node:
	_world.modules[title] = node
	_world.add_child(node)
	return node


## A solid box in the world.
func _block(at: Vector3, size: Vector3, layer := Site.LAYER_WORLD) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var node := CollisionShape3D.new()
	node.shape = BoxShape3D.new()
	node.shape.size = size
	body.add_child(node)
	body.position = at
	_world.add_child(body)


## The answer for a straight piece at (x, z), for a player who stands 2 m in front of it.
func _asks(x: float, z: float, yaw := 0.0, money := RICH, feet := Vector3.INF) -> StringName:
	if feet == Vector3.INF:
		feet = Vector3(x, 0, z) + Basis(Vector3.UP, yaw).z * 2.0
	_world.player.position = feet
	return _works.builder.ground.check(0, Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z)), feet, money)


func test_the_ground_says_no_with_its_reason() -> bool:
	await _open()
	var land: Land = _module(&"territory", Land.new())
	var sectors: Sectors = Sectors.new()
	_world.modules[&"sectors"] = sectors
	for row: Array in [["home", Vector2(0, 0)], ["north", Vector2(0, -90)]]:
		var s := Sectors.Sector.new()
		s.id = row[0]
		s.seed = row[1]
		s.sp = Vector3(0, 0, 300) if row[0] == "home" else Vector3(0, 0, -90)
		sectors.rows[s.id] = s
	t.equal(_asks(-60, 0), &"", "free ground")
	t.equal(_asks(-60, 0, 0.0, RICH, Vector3(-60, 0, 6.2)), &"far", "6.2 m away")
	t.equal(_asks(-60, 0, 0.0, 119), &"money", "119 Ls for a piece of 120 Ls")
	t.equal(_asks(-60, 0, 0.0, 120), &"", "120 Ls")
	# slope and steps
	_block(Vector3(-60, 0.05, 20.75), Vector3(4, 0.9, 1.5))
	t.equal(_asks(-60, 20, PI / 2.0), &"steep", "a step of 0.5 m")
	# water
	land.pond = Rect2(-80, -5, 6, 10)
	t.equal(_asks(-77, 0), &"water", "in the pond")
	t.equal(_asks(-72, 0), &"", "beside the pond")
	# things and people
	_block(Vector3(-60, 0.5, 40), Vector3(0.4, 1.0, 0.4))
	t.equal(_asks(-60, 40), &"room", "a box in the way")
	_block(Vector3(-60, 1, 45), Vector3(0.3, 2.0, 0.3), 256)
	t.equal(_asks(-60, 45), &"room", "a trunk")
	_block(Vector3(-60, 0.8, 50), Vector3(1.6, 1.0, 4.0), 16)
	t.equal(_asks(-59, 50), &"room", "a car")
	t.equal(_asks(-60, 40.6), &"", "0.6 m beside the box")
	t.equal(_asks(-50, 0, 0.0, RICH, Vector3(-50, 0, 0.3)), &"room", "the player himself")
	var dead: Some = _module(&"zombies", Some.new())
	dead.all[1] = {"position": Vector3(-49.5, 0, 0.2)}
	t.equal(_asks(-50, 0), &"room", "a zombie")
	dead.all.clear()
	# roofs, rooms, boxes
	_block(Vector3(-60, 2.3, 60), Vector3(5, 0.1, 5))
	t.equal(_asks(-60, 60), &"roof", "a roof at 2.25 m")
	_block(Vector3(-60, 3.0, 70), Vector3(5, 0.1, 5))
	t.equal(_asks(-60, 70), &"", "a roof at 2.95 m")
	var garages: Boxes = _module(&"garages", Boxes.new())
	garages.boxes.append({"corner": Vector2(40, 0), "along": Vector2(3, 0), "heights": Vector3.ZERO})
	t.equal(_asks(41.5, 3), &"roof", "in a garage")
	# doors
	t.equal(_asks(41.5, -3.0), &"door", "3 m in front of a garage")
	t.equal(_asks(41.5, -3.3), &"", "3.3 m in front of a garage")
	land.houses.doors[1] = {"outside": true, "hinge": Vector3(-30.5, 0, 0), "yaw": 0.0, "size": Vector3(1, 2, 0.05)}
	for turn: float in [0.0, 0.7, PI / 2.0]:
		t.equal(_asks(-30, 1.0, turn), &"door", "1 m in front of a door, turn %.1f" % turn)
	_works.builder.ground._doors_until = 0
	t.equal(_asks(-30, 1.45), &"", "1.45 m in front of a door")
	# what the server refuses too
	t.equal(_asks(2, 22), &"spawn", "where players come")
	t.equal(_asks(-10, 34), &"", "10 m from there")
	var people: Some = _module(&"people", Some.new())
	people.shops.list.append({"at": Transform3D(Basis.IDENTITY, Vector3(-40, 0, 30))})
	t.equal(_asks(-40, 32.9), &"keep", "a dealer")
	t.equal(_asks(-40, 33.1), &"", "3.1 m from a dealer")
	sectors.rows.home.breach = [[-40.0, 0.0, -30.0]]
	t.equal(_asks(-40, -24.1), &"soft", "5.9 m from a breach place")
	t.equal(_asks(-40, -23.9), &"", "6.1 m from a breach place")
	sectors.rows.north.st = "held"
	t.equal(_asks(-20, -90), &"sector", "the horde has the sector")
	sectors.rows.north.st = "contested"
	sectors.rows.north.stage = {"n": 2}
	t.equal(_asks(-20, -90), &"sector", "stage 2: the holes are open")
	sectors.rows.north.stage = {"n": 3}
	t.equal(_asks(-20, -90), &"", "stage 3")
	# other pieces, the limits
	var rows := [_row(1, 0, -60, 0)]
	_works.demo(rows)
	await _settle()
	t.equal(_asks(-60, 0.2), &"room", "in another piece")
	t.equal(_asks(-60, 0, PI / 2.0), &"room", "through another piece")
	t.equal(_asks(-58, 0), &"", "at the end of another piece")
	for i in 11:
		rows.append(_row(2 + i, 0, 100 + 4 * i, 100))
	_works.demo(rows)
	t.equal(_asks(-40, 0), &"limit", "12 pieces of his own")
	rows.clear()
	for i in 40:
		var row := _row(1 + i, 2, 100 + 4 * (i % 8), 100 + 4 * (i / 8))
		row[8] = 0
		rows.append(row)
	_works.demo(rows)
	t.equal(_asks(-40, 0), &"crowd", "40 pieces of the others in the sector")
	rows[0][6] = 0
	_works.demo(rows)
	t.equal(_asks(-40, 0), &"", "a heap does not count")
	sectors.free()
	await _close()
	for lang: Array in I18n.LANGS:
		for why: String in ["far", "steep", "water", "room", "roof", "door", "spawn", "keep", "soft", "sector", "limit", "crowd", "money", "wait"]:
			t.check(I18n._texts[lang[0]].has("works.why." + why), "%s: no text for %s" % [lang[0], why])
	return true


func test_a_steep_slope_is_refused_and_a_10_degree_one_is_not() -> bool:
	for row: Array in [[10.0, &""], [14.0, &""], [17.0, &"steep"]]:
		await _open(tan(deg_to_rad(row[0])))
		var y := 0.0
		for turn: float in [0.0, PI / 2.0]:
			_world.player.position = Vector3(0, y, 2)
			var why: StringName = _works.builder.ground.check(0, Transform3D(Basis(Vector3.UP, turn), Vector3(0, y, 0)), Vector3(0, y, 2), RICH)
			t.equal(why, row[1], "%d degrees, turn %.1f" % [row[0], turn])
		await _close()
	return true


## The rows as the server makes them: 1 cm and 1 degree.
func _planned(id: int, k: int, pose: Transform3D) -> Array:
	var row := _row(id, k, snappedf(pose.origin.x, 0.01), snappedf(pose.origin.z, 0.01), deg_to_rad(roundf(rad_to_deg(pose.basis.get_euler().y))), snappedf(pose.origin.y, 0.01))
	return row


func test_seven_pieces_snap_to_a_curve_without_a_gap() -> bool:
	for way: float in [1.0, -1.0]:
		await _open()
		var builder: WorksBuilder = _works.builder
		var rows := [_row(1, 0, -60, -60)]
		_works.demo(rows)
		for i in 6:
			await _settle()
			var last: Object = _works.pieces[i + 1]
			var end: Transform3D = _works.end_of(last, 1 if way > 0.0 else 0)
			var outward := end.basis.x * way
			# he looks 1 m behind the end, and turned the outline by 15 degrees more
			var at := end.origin + outward.rotated(Vector3.UP, 0.26) * 1.0 + Vector3(0.1, 0, -0.08)
			var feet := at + Vector3(0, 0, 2.5)
			builder.turn = i + 1
			var pose := builder.aim(at + Vector3(0, 1.6, 0), Vector3.DOWN, feet, 0.0)
			t.check(builder.joined, "piece %d snaps" % (i + 2))
			t.equal(builder.ground.check(0, pose, feet, RICH), &"", "piece %d can stand there" % (i + 2))
			rows.append(_planned(i + 2, 0, pose))
			_works.demo(rows)
		await _settle()
		for i in 6:
			var a: Transform3D = _works.end_of(_works.pieces[i + 1], 1 if way > 0.0 else 0)
			var b: Transform3D = _works.end_of(_works.pieces[i + 2], 0 if way > 0.0 else 1)
			t.check(a.origin.distance_to(b.origin) < 0.03, "joint %d: a gap of %.3f m" % [i, a.origin.distance_to(b.origin)])
			t.check(absf(absf(a.basis.x.signed_angle_to(b.basis.x, Vector3.UP)) - PI / 12.0) < 0.02, "joint %d turns by %.1f degrees" % [i, rad_to_deg(a.basis.x.signed_angle_to(b.basis.x, Vector3.UP))])
			t.check(_works.pieces[i + 1].ends[1 if way > 0.0 else 0].rows > 0, "joint %d is one wall" % i)
		var free := builder.aim(Vector3(3, 1.6, 0.4), Vector3.DOWN, Vector3(3, 0, 3), 0.0, false)
		t.check(not builder.joined and free.origin.is_equal_approx(Vector3(3, 0, 0.5)), "without the snap it is on the grid: %s" % free.origin)
		await _close()
	return true


func _press(action: StringName, down := true) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	return event


func test_a_player_plans_builds_and_takes_apart() -> bool:
	await _open()
	var net: Server = _module(&"net", Server.new())
	var player := _world.player
	var builder: WorksBuilder = _works.builder
	builder.set_process(false)
	player.active = true
	player.position = Vector3(-60, 0, 2.6)
	player.camera.position = Vector3(0, 1.62, 0)
	player.camera.rotation.x = -0.55
	builder._unhandled_input(_press(&"build"))
	t.equal(builder.mode, WorksBuilder.OFF, "no walls on this server: no wheel")
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS.merged({"sack": {"health": 10, "price": 5}}, true)}, "works": []})
	builder._unhandled_input(_press(&"build"))
	t.equal(builder.mode, WorksBuilder.WHEEL, "the wheel")
	builder._unhandled_input(_press(&"weapon_1"))
	t.equal([builder.mode, builder.kind], [WorksBuilder.PLACE, 0], "the first piece")
	await _steps(2)
	builder._move_outline(0.1)
	t.equal(builder.why, &"money", "no purse here")
	builder._unhandled_input(_press(&"fire"))
	t.equal(net.sent.size(), 0, "a red outline sends nothing")
	# with money: a module `weapons` that has only this
	var yaw := builder.pose.basis.get_euler().y
	builder._unhandled_input(_press(&"previous_weapon"))
	builder._move_outline(0.1)
	t.check(absf(wrapf(builder.pose.basis.get_euler().y - yaw, -PI, PI) - PI / 12.0) < 0.001, "the wheel of the mouse turns it by 15 degrees")
	_works.walls = WorksLayout.WALLS.merged({"sack": {"health": 10, "price": 0, "repair": 2.5}}, true)
	builder._unhandled_input(_press(&"fire"))
	builder._unhandled_input(_press(&"fire"))
	t.equal(net.sent.size(), 1, "one plan for two clicks")
	var plan := net.sent[0]
	t.equal([plan.t, plan.k], ["bplan", 0], "the plan")
	# refused
	_works.take({"t": "bno", "why": "room"})
	builder.look()
	t.equal(builder.why, &"room", "the reason of the server")
	builder._process(0.0)
	builder._refused = &""
	builder._again = 0.0
	builder.look()
	builder.plan()
	t.equal(net.sent.size(), 2, "he can try again")
	var p: Array = net.sent[1].p
	_works.take({"t": "bnew", "b": [[5, 0, p[0], p[1], p[2], net.sent[1].yaw, 0, 0, 1, 0]]})
	t.equal(builder._asked, 0.0, "the answer came")
	t.equal(builder.mode, WorksBuilder.PLACE, "the build mode stays on")
	await _settle()
	# the work
	var from := player.camera.global_position
	var found: Dictionary = _works.usable(from, from - player.camera.global_basis.z * Player.REACH)
	t.check(found.has("use"), "the site on the view")
	net.sent.clear()
	player.keys[&"use"] = true
	found.use.call()
	builder._work(0.1)
	builder._work(0.1)
	t.equal(net.sent, [{"t": "bwork", "b": 5, "on": true}] as Array[Dictionary], "he says it once in 0.4 s")
	_works.take({"t": "bwork", "id": 7, "b": 5, "on": false})
	builder._work(0.01)
	t.equal(net.sent.size(), 2, "the server lost him after a long frame: he goes on with the key down")
	_works.take({"t": "bhp", "l": [[5, 120, 12, 0]]})
	t.equal(_works.pieces[5].sacks, 12, "12 sacks")
	player.keys[&"use"] = false
	builder._work(0.1)
	t.equal([net.sent[-1], builder.work_id], [{"t": "bwork", "b": 5, "on": false}, 0], "the key is up")
	_works.take({"t": "bhp", "l": [[5, 240, 24, 0]]})
	await _settle()
	builder.mode = WorksBuilder.OFF
	t.equal(_works.usable(from, from - player.camera.global_basis.z * Player.REACH), {}, "a whole wall has no work")
	# the dead broke it: each player can repair it, until it is a heap
	_works.pieces[5].own = 0
	_works.take({"t": "bhp", "l": [[5, 181, 24, 0]]})
	found = _works.usable(from, from - player.camera.global_basis.z * Player.REACH)
	t.equal(found.parts, [&"wall", "75 %", Shops.price(15)], "how much of it stands, and the price of the rest")
	player.keys[&"use"] = true
	found.use.call()
	builder._work(0.1)
	t.equal(net.sent[-1], {"t": "bwork", "b": 5, "on": true}, "he repairs it")
	_works.take({"t": "bhp", "l": [[5, 240, 24, 0]]})
	builder._work(0.1)
	t.equal(builder.work_id, 0, "it is whole")
	player.keys[&"use"] = false
	_works.take({"t": "bhp", "l": [[5, 0, 24, 0]]})
	t.equal(_works.usable(from, from - player.camera.global_basis.z * Player.REACH), {}, "a heap has no work")
	_works.pieces[5].own = 1
	_works.take({"t": "bhp", "l": [[5, 240, 24, 0]]})
	await _settle()
	builder.mode = WorksBuilder.PLACE
	found = _works.usable(from, from - player.camera.global_basis.z * Player.REACH)
	player.keys[&"use"] = true
	found.use.call()
	builder._work(0.1)
	t.equal(net.sent[-1], {"t": "bfree", "b": 5}, "in the build mode he takes it apart")
	_works.take({"t": "bgone", "l": [[5, 0]]})
	t.equal(builder.work_id, 0, "the piece is gone")
	player.keys[&"use"] = false
	# the end
	builder._unhandled_input(_press(&"aim"))
	t.equal([builder.mode, builder.outline.visible], [WorksBuilder.OFF, false], "the right button ends it")
	# another key of the player: only that one opens the wheel, and the prompt shows it
	var stored := Prefs.text(Binds.STORE)
	Binds.bind("KeyY", "KeyJ")
	for key: Array in [[KEY_Y, WorksBuilder.OFF], [KEY_J, WorksBuilder.WHEEL]]:
		var event := InputEventKey.new()
		event.physical_keycode = key[0]
		event.pressed = true
		builder._unhandled_input(event)
		t.equal(builder.mode, key[1], "the key %s" % OS.get_keycode_string(key[0]))
	builder.choose(0)
	builder._over = 0
	builder._show_row()
	t.check(builder._row.find_children("*", "Label", true, false).any(func(n: Label) -> bool: return n.text == "J"), "the prompt shows J")
	builder.end()
	Prefs.put(Binds.STORE, stored)
	Binds._read()
	Binds.apply()
	builder.open()
	net.alive = false
	builder._process(0.01)
	t.equal(builder.mode, WorksBuilder.OFF, "a dead player builds nothing")
	# without the build mode nobody hears that a torn wall is too far
	net.alive = true
	_works.demo([[8, 0, -60, 0, -1.4, 0.0, 181, 24, 0, 0]])
	await _settle()
	from = player.camera.global_position
	var far := Vector3(-60, 0.4, -1.4)
	builder.mode = WorksBuilder.OFF
	t.equal(_works.usable(from, far), {}, "too far: no hint for who does not build")
	await _close()
	return true
