extends RefCounted
## The trees that fall, the trunks that stop, the water of the pond, the furniture.

const Stage := preload("res://tests/stage.gd")
const Falls := preload("res://plants/tree_fall.gd")
class Holes:
	extends Node3D
	signal hole_made(house: int, at: Vector3, radius: float)
	signal crater_made(at: Vector3, radius: float, bowl: float, kind: int)
	signal restored(house: int)
	var at := Vector3.INF
	var crater := Vector3.INF

	func in_hole(p: Vector3) -> bool:
		return p.distance_to(at) < 1.5

	func sdf(p: Vector3) -> float:
		return minf(1.0, p.distance_to(at) - 1.5)

	func dug(x: float, z: float) -> bool:
		return Vector2(x - crater.x, z - crater.z).length() < 2.0

var t: Object
var _world: World
var _p: Node


func _start() -> void:
	_world = await Stage.open(t)
	_p = _world.module(&"plants")
	_p.falls.set_server([])
	Stage.net.sent.clear()


func _frames(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame


## A tree of the yard with a trunk between two diameters and free ground round it.
func _tree(least: float, most: float) -> Object:
	for tree: Object in _p.trees.by_id.values():
		if 2.0 * tree.r > least and 2.0 * tree.r < most and not tree.down and _p.trees.near(tree.at.x, tree.at.z, 7.0).size() == 1 :
			return tree
	return null


func test_the_numbers_of_the_old_game() -> bool:
	var old: Dictionary = Stage.old().trees
	for r: Array in old.rams:
		var got := Falls.ram(int(r[0]), r[1], r[2], r[3], int(r[4]))
		t.check(absf(got[0] - r[5]) < 0.001 and got[1] == int(r[6]), "ram %s: %s" % [r, got])
	for r: Array in old.blasts:
		t.equal(Falls.blown(r[0], r[1], r[2]), int(r[3]), "a blast %s" % [r])
	for r: Array in old.pressed:
		t.equal([Falls.pressed(0, int(r[0])), Falls.pressed(1, int(r[0]))], [int(r[1]), int(r[2])], "a bush at %s" % r[0])
	for r: Array in old.strength:
		t.equal(Falls.strength(r[0]), int(r[1]), "the damage for a trunk of %.2f m" % r[0])
	return true


func test_the_map_of_the_grass_is_drawn_from_its_new_place() -> bool:
	await _start()
	var eye: Camera3D = _p.grass._eye_down
	t.check(not eye.is_physics_interpolated(), "no picture on the way: else grass grows on the pads after a jump")
	return true


func test_the_grass_measures_the_ground_in_small_steps() -> bool:
	await _start()
	var grass: Node = _p.grass
	var eye := grass.get_viewport().get_camera_3d().global_position
	grass._heights.clear()
	grass._ages.clear()
	grass._none.clear()
	grass._eye = Vector3.INF
	var most := 0
	for i in 400:
		var before: int = grass._ages.size()
		await (t as SceneTree).physics_frame
		most = maxi(most, grass._ages.size() - before)
	t.equal(most, grass.RAYS, "heights in one step")
	t.check(grass._asks.is_empty() and grass._ages.size() > 200, "all patches round him are measured: %d" % grass._ages.size())
	var wrong := 0
	for cell: Vector2i in grass._heights:
		var p := Vector3((cell.x + 0.5) * grass.PATCH, eye.y, (cell.y + 0.5) * grass.PATCH)
		wrong += int(absf(_world.ray(p + Vector3.UP * 40.0, p + Vector3.DOWN * 40.0, Site.LAYER_WORLD).position.y - grass._heights[cell]) > 0.01)
	t.equal(wrong, 0, "heights that are not those of the ground")
	var known: int = grass._heights.size()
	grass.ground_changed()
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	t.equal(grass._heights.size(), known, "a crater: the old heights hold until the new ones are there")
	await _frames(4.0)
	var cell := Vector2i(floori(eye.x / grass.PATCH), floori(eye.z / grass.PATCH))
	t.equal([grass._ages[cell], grass._asks.size()], [grass._age, 0], "and all are measured again")
	for act: Callable in [func() -> void: grass.add_ground("of a test", []), func() -> void: grass.remove_ground("of a test")]:
		act.call()
		t.check(grass._heights.has(cell), "a tile comes or goes: the old heights hold")
		await _frames(4.0)
		t.equal([grass._ages[cell], grass._asks.size(), grass._heights.size()], [grass._age, 0, grass._ages.size()], "and all are measured again")
		var open := 0
		for c: Vector2i in grass._cells:
			if c.length() <= 10.0 and not grass._none.has(cell + c):
				open += int(not grass._heights.has(cell + c) or grass._ages[cell + c] != grass._age)
		t.equal(open, 0, "patches in reach without a measured height")
	return true


func test_a_btr_fells_a_tree_and_the_server_hears_of_it() -> bool:
	await _start()
	var tree := _tree(0.15, 0.3)
	_world.player.place(tree.at + Vector3(-15, 1, 0), 0.0)
	var pose := Transform3D(Basis(Vector3.UP, -PI / 2.0), tree.at + Vector3(-6, 0.8, 0))      # its front to +x
	var v := Vector3(12, 0, 0)
	for i in 120:
		v = _p.vehicle(1, 1, true, 13600.0, pose, v, 1.0 / 60.0)
		pose.origin += v / 60.0
		await (t as SceneTree).physics_frame
	await _frames(4.0)
	t.equal(tree.down, true, "the tree lies")
	t.check(v.x > 0.8 and v.x < 12.0, "the BTR lost speed: %.1f m/s" % v.x)
	t.check(tree.fall.x > 0.7 and absf(tree.fall.y) < 0.4, "it fell the way that the BTR went: %s" % tree.fall)
	t.check(Stage.net.sent.size() > 0 and Stage.net.sent[0].t == "trees" and int(Stage.net.sent[0].f[0]) == tree.id, "the message: %s" % [Stage.net.sent])
	_p._on_event({"t": "treset"})
	t.equal([tree.down, tree.fall], [false, Vector4(0, 0, 0, 1)], "after a restore it stands")
	return true


func test_a_thick_tree_stops_a_car() -> bool:
	await _start()
	var tree := _tree(0.45, 2.0)
	var pose := Transform3D(Basis(Vector3.UP, -PI / 2.0), tree.at + Vector3(-2.3, 0.6, 0))
	var v: Vector3 = _p.vehicle(2, 0, true, 1100.0, pose, Vector3(9, 0, 0), 1.0 / 60.0)
	t.equal(v, Vector3(9, 0, 0), "the physics stops the car, not the rule")
	await _frames(0.3)
	var hit := _world.ray(tree.at + Vector3(-2, 1, 0), tree.at + Vector3(2, 1, 0), 512)
	t.check(not hit.is_empty(), "there is a trunk for the vehicles")
	t.check(not tree.down, "the tree stands")
	return true


func test_a_bush_bows_and_comes_up_again() -> bool:
	await _start()
	var bush := _tree(0.026, 0.058)
	_world.player.place(bush.at + Vector3(-8, 1, 0), 0.0)
	var pose := Transform3D(Basis(Vector3.UP, -PI / 2.0), bush.at + Vector3(-4, 0.6, 0))
	var most := 0.0
	for i in 90:
		var v: Vector3 = _p.vehicle(3, 0, true, 1100.0, pose, Vector3(6, 0, 0), 1.0 / 60.0)
		t.check(v.x > 5.9, "a bush does not stop a car") if v.x <= 5.9 else null
		pose.origin.x += 0.1
		await (t as SceneTree).physics_frame
		most = maxf(most, Vector2(bush.fall.x, bush.fall.y).length())
	await _frames(4.0)
	var rest := Vector2(bush.fall.x, bush.fall.y).length()
	t.check(most > 1.0, "under the car it lies: %.2f" % most)
	t.check(rest < 0.7 * most and rest > 0.2, "then it comes up, not all the way: %.2f" % rest)
	return true


func test_a_blast_and_bullets() -> bool:
	await _start()
	var tree := _tree(0.12, 0.3)
	_p.blast(tree.at + Vector3(2, 0.5, 0), 2.5, true)
	t.check(_p.falls.state.get(tree.id, Vector3i.ZERO).x > 0, "the blast leans it")
	var list: Array = _p.shot(tree.at + Vector3(-5, 1.2, 0), tree.at + Vector3(5, 1.2, 0), 60.0).tr
	t.equal(list.size(), 1, "the bullet goes through one trunk")
	t.equal([int(list[0][0]), list[0][1]], [tree.id, Falls.strength(2.0 * tree.r)], "its number and strength")
	t.check(absf(int(list[0][2]) - 12) <= 1, "the height: %s dm" % list[0][2])
	var way: float = _p.wall(tree.at + Vector3(-5, 1.2, 0), tree.at + Vector3(5, 1.2, 0))
	t.check(way > 4.2 and way < 5.0, "a rocket ends at it: %.2f m" % way)
	return true


## A tree that sways keeps its body: a car that pushes it does not drive through it.
func test_a_swaying_tree_keeps_its_body() -> bool:
	await _start()
	var tree := _tree(0.2, 0.6)
	var pose := Transform3D(Basis(Vector3.UP, -PI / 2.0), tree.at + Vector3(-2.6, 0.6, 0))
	_p.vehicle(4, 0, true, 1100.0, pose, Vector3(0.1, 0, 0), 1.0 / 60.0)
	await _frames(0.3)
	var body: StaticBody3D = _p.trees._bodies.get(tree)
	_p.blast(tree.at + Vector3(2.2, 0.5, 0), 2.5, true)
	var most := 0.0
	for i in 60:
		_p.vehicle(4, 0, true, 1100.0, pose, Vector3(0.1, 0, 0), 1.0 / 60.0)
		await (t as SceneTree).physics_frame
		most = maxf(most, Vector2(tree.fall.x, tree.fall.y).length())
	t.check(not tree.down and most > 0.0, "it sways: %.3f" % most)
	t.check(body != null and is_same(_p.trees._bodies.get(tree), body), "with the same body")
	return true


func test_a_trunk_stops_the_player() -> bool:
	await _start()
	var tree := _tree(0.2, 1.0)
	var player := _world.player
	var ground: float = _p.trees.floor_at(tree.at + Vector3(-2, 0, 0))
	player.place(Vector3(tree.at.x - 2.0, ground + 0.05, tree.at.z), -PI / 2.0)      # looks to +x
	await _frames(0.4)
	player.keys[&"forward"] = true
	await _frames(1.5)
	player.keys.clear()
	t.check(player.position.x < tree.at.x and player.position.x > tree.at.x - 1.2, "the trunk at %.2f, the player at %.2f" % [tree.at.x, player.position.x])
	return true


func test_down_a_sight_the_far_trees_of_its_field_are_near_ones() -> bool:
	await _start()
	var tree: Object = null
	for other: Object in _p.trees.by_id.values():
		if other.h > 8.0 and not other.down:
			tree = other
			break
	var middle: Vector3 = tree.point(0.5 * tree.h)
	var camera := _world.player.camera
	_world.player.place(middle + Vector3(0, -1.6, 70), 0.0)
	_world.player.reset_physics_interpolation()
	var look := func(turn: float, field: float) -> bool:
		camera.global_position = middle + Vector3(0, 0, 70)
		camera.global_basis = Basis(Vector3.UP, turn)
		_p.trees.set_sight(field)
		_p.trees._process(0.0)
		return tree.near != null
	t.check(not look.call(0.0, 0.0), "at 70 m it is a picture")
	t.check(look.call(0.0, 0.05), "in the field of the sight it has leaves")
	t.check(look.call(0.04, 0.05), "also after a small turn, before the next list")
	t.check(not look.call(0.6, 0.05), "far beside the field it has none")
	t.check(not look.call(0.0, 0.0), "without the sight it is a picture again")
	return true


func test_water_and_furniture() -> bool:
	await _start()
	t.check(absf(_p.water_depth(Vector3(29.6, -3.1, -31.9)) - 0.57) < 0.02, "the pond is over the feet")
	t.equal(_p.water_depth(Vector3(24, -3, -9)), 0.0, "no water in the yard")
	var hit := _world.ray(Vector3(21.843, 0.3, -97.939), Vector3(21.843, -0.95, -97.939))      # the first chair of furniture.json
	t.equal(hit.get("surface"), "wood", "the chair in house 12")
	var holes := Holes.new()
	_world.modules[&"destruction"] = holes
	_world.add_child(holes)
	_world.built.emit()                   # `destruction` starts after `plants`, so the page has it only now
	var gone := func() -> bool:
		for i in 4:
			await (t as SceneTree).physics_frame
		return _world.ray(Vector3(21.843, 0.3, -97.939), Vector3(21.843, -0.95, -97.939)).get("surface") != "wood"
	holes.at = hit.position
	holes.hole_made.emit(7, hit.position, 1.5)
	t.check(await gone.call(), "a hole takes the chair")
	holes.at = Vector3.INF
	holes.restored.emit(-1)
	t.check(not await gone.call(), "the restored house has it again")
	_world.modules.erase(&"destruction")
	holes.free()
	Stage.close()                         # the next suites have their own site
	return true


## A blade cut it: two smooth faces at the place of the cut, no splinters, and the trunk parts there.
func test_a_blade_leaves_smooth_faces() -> bool:
	await _start()
	var tree := _tree(0.12, 0.3)
	_p._on_event({"t": "trees", "f": [float(tree.id), float(Falls.FELLED), 8.0, 13.0]})
	_p._on_event({"t": "tcut", "f": [float(tree.id), 9.0]})
	await _frames(4.0)
	var falls: Node3D = _p.falls
	t.equal([falls._faces.visible_instance_count, falls._wood.visible_instance_count], [2, 0], "two faces, no splinters")
	var stump: Transform3D = falls.cut_faces(tree)[0]
	t.check(absf(stump.origin.y - tree.at.y - 1.3) < 0.05, "the face is at the height of the cut")
	t.check(stump.basis.x.length() < tree.r * 1.05 and stump.basis.x.length() > 0.5 * tree.r, "as wide as the trunk there")
	t.check(tree.fall.w < 0.15, "it parts there and does not bow: %.2f m" % tree.fall.w)
	falls.set_server([])
	await _frames(0.1)
	t.equal(falls._faces.visible_instance_count, 0, "a new game: it stands")
	return true


## The mesh of a trunk is crooked: a cut lies on the bark that is seen.
func test_a_cut_lies_on_the_bark() -> bool:
	await _start()
	var kinds: Array = _p.trees.kinds
	for k in kinds.size():
		if not kinds[k].name in ["birch", "linden", "maple", "spruce", "pine", "aspen"]:      # the others have some stems
			continue
		var one: Object = _p.trees.by_id.values()[0].get_script().new()
		one.id = 90000 + k
		one.kind = k
		one.scale = 1.0
		one.width = 1.0
		one.height = 1.0
		one.r = kinds[k].trunk
		one.h = 10.0
		var edge: PackedVector2Array = _p.trees.outline(one, 1.4)
		var middle: Vector3 = _p.trees.bark_at(one, 1.4)
		var off := Array(edge).map(func(p: Vector2) -> float: return p.distance_to(Vector2(middle.x, middle.z)) / middle.y)
		t.check(edge.size() >= 5 and off.min() > 0.8 and off.max() < 1.2, "%s: its outline has %d corners at %.2f to %.2f radii" % [kinds[k].name, edge.size(), off.min(), off.max()])
		var last := Vector3(0, INF, 0)
		for y: float in [0.3, 0.8, 1.4, 2.0]:
			var bark: Vector3 = _p.trees.bark_at(one, y)
			t.check(bark.y > 0.7 * one.r and bark.y < 1.25 * one.r and bark.y < last.y, "%s at %.1f m: %.3f of %.3f m" % [kinds[k].name, y, bark.y, one.r])
			t.check(Vector2(bark.x - last.x, bark.z - last.z).length() < 0.4 * one.r, "%s at %.1f m: no jump to a bough" % [kinds[k].name, y])
			last = bark
	return true


## A cut trunk gets a ring at the cut, so it stays thick up to the cut face; all else of the mesh is the same.
func test_a_cut_trunk_is_not_drawn_out() -> bool:
	await _start()
	var tree := _tree(0.12, 0.3)
	var before: Array = (_p.trees._near[tree.kind][0].mesh as ArrayMesh).surface_get_arrays(0)
	_p.trees.ring_at(tree, 1.2, 0.05)
	var mesh: ArrayMesh = _p.trees._near[tree.kind][0].mesh
	var after := mesh.surface_get_arrays(0)
	var area := func(a: Array) -> float:
		var sum := 0.0
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, index.size(), 3):
			sum += (v[index[i + 1]] - v[index[i]]).cross(v[index[i + 2]] - v[index[i]]).length()
		return sum
	t.check(absf(area.call(after) / area.call(before) - 1.0) < 1e-3, "the same bark")
	var at: float = 1.2 / (tree.scale * tree.height)
	var over := 0
	var v: PackedVector3Array = after[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = after[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		var low := minf(v[index[i]].y, minf(v[index[i + 1]].y, v[index[i + 2]].y))
		var high := maxf(v[index[i]].y, maxf(v[index[i + 1]].y, v[index[i + 2]].y))
		over += int(low < at - 0.001 and high > at + 0.001)
	t.equal(over, 0, "no triangle goes through the cut")
	t.check(mesh.get_surface_count() == 2 and mesh.surface_get_material(0) != null and after[Mesh.ARRAY_CUSTOM0].size() == 4 * v.size(), "with its leaves and its material")
	return true


## A chainsaw: the wedge stays until its time is over or the trunk cracks, and the work goes faster from the other side.
func test_a_notch_and_the_cut_from_the_other_side() -> bool:
	await _start()
	var tree := _tree(0.12, 0.3)
	var falls: Node3D = _p.falls
	t.equal(falls.saw_part(tree, tree.at + Vector3(1, 0, 0), 0.6), 1.0, "0.6 s for the notch")
	_p._on_event({"t": "notch", "i": float(tree.id), "d": 0.0, "y": 9.0, "s": 30.0})
	await _frames(0.2)
	t.equal(falls._wedges.visible_instance_count, 1, "the wedge shows")
	t.check(Vector2(_p.trees._saw_tree[0].x, _p.trees._saw_tree[0].y).distance_to(Vector2(tree.at.x, tree.at.z)) < 0.01 and _p.trees._saw_cut[0].w == 0.0, "and the bark is open there")
	var wide: float = 2.0 * tree.r
	t.check(absf(falls.saw_part(tree, tree.at + Vector3(-1, 0, 0), 1.0) - 1.0 / (0.6 + 5.0 * wide)) < 0.01, "from the other side")
	t.check(absf(falls.saw_part(tree, tree.at + Vector3(1, 0, 0), 1.0) - 1.0 / (0.9 + 7.5 * wide)) < 0.01, "from the same side it takes longer")
	_p._on_event({"t": "crack", "i": float(tree.id), "d": 0.0, "y": 9.0, "s": 0.6})
	await _frames(0.2)
	t.equal(falls._wedges.visible_instance_count, 0, "it cracks: no wedge")
	_p._on_event({"t": "trees", "f": [float(tree.id), float(Falls.FELLED), 0.0, 9.0]})
	falls.clean([float(tree.id), 0.0])
	await _frames(4.0)
	t.check(falls._own.has(tree.id), "the faces have the outline of this trunk")
	var way: Vector3 = tree.point(3.0)
	var hit: Dictionary = falls.lying(way + Vector3(0, 1.0, 0), Vector3.DOWN, 1.4)
	t.check(hit and hit.t == tree, "the bar meets the trunk that lies")
	falls.set_server([])
	return true


const Reeds := preload("res://plants/reeds.gd")


func _reed_rows(count: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rows := PackedFloat32Array()
	for i in count:
		rows.append_array([rng.randf_range(-300.0, 300.0), 2.0, rng.randf_range(-300.0, 300.0), rng.randf_range(0.8, 2.6), float(rng.randi_range(0, 2))])
	return rows


## Each clump of the range is in the list once, with the place, the turn, the size and the picture of its row; the near ones come first.
func test_reeds_in_squares() -> bool:
	var reeds := Reeds.new()
	reeds._painted = true
	var rows := _reed_rows(3000)
	reeds.add("a", rows)
	var eye := Vector3(20, 0, -35)
	var list := reeds.near(eye)
	var at: Dictionary[Vector2, int] = {}
	for i in range(0, list.size(), Reeds.WIDE):
		at[Vector2(list[i + 3], list[i + 11])] = i
	t.equal(at.size(), list.size() / Reeds.WIDE, "no clump comes twice")
	var missing := 0
	var wrong := 0
	for k in range(0, rows.size(), Reeds.ROW):
		var place := Vector2(rows[k], rows[k + 2])
		if not at.has(place):
			missing += int(place.distance_to(Vector2(eye.x, eye.z)) < Reeds.FAR)
			continue
		var i := at[place]
		var s := fmod(absf(sin(place.x * 12.9898 + place.y * 78.233) * 43758.5453), 1.0)
		var picture := int(rows[k + 4]) * 2 + (0 if s < 0.5 else 1)
		var w := (1.0 if picture >= 4 else 0.75) + 0.45 * rows[k + 3]
		var b := Basis(Vector3.UP, s * TAU).scaled_local(Vector3(w, rows[k + 3] * 1.06, w))
		var got := Basis(Vector3(list[i], list[i + 4], list[i + 8]), Vector3(list[i + 1], list[i + 5], list[i + 9]), Vector3(list[i + 2], list[i + 6], list[i + 10]))
		wrong += int(not got.is_equal_approx(b) or int(list[i + 16]) != picture or absf(list[i + 7] - 1.97) > 1e-4)
	t.equal(missing, 0, "each clump in the range is there")
	t.equal(wrong, 0, "each clump has the pose and the picture of its row")
	t.check(Vector2(list[3], list[11]).distance_to(Vector2(eye.x, eye.z)) < 50.0, "the near squares come first")
	reeds._node.free()
	reeds.free()
	return true


## A new tile: its reeds come in parts and are drawn when all are there. A tile in place of an old one has them at once.
func test_reeds_of_a_new_tile_come_in_parts() -> bool:
	var reeds := Reeds.new()
	reeds._painted = true
	reeds.add("old", _reed_rows(200))
	var before := reeds.near(Vector3.ZERO).size()
	t.check(before > 0, "at once")
	reeds.add("new", _reed_rows(500), false)
	t.equal(reeds.near(Vector3.ZERO).size(), before, "the new ones wait")
	while not reeds._beds["new"].make(1.0):
		pass
	t.check(reeds.near(Vector3.ZERO).size() > before, "and then they are there")
	reeds.remove("new")
	t.equal(reeds.near(Vector3.ZERO).size(), before, "and gone with the tile")
	reeds._node.free()
	reeds.free()
	return true


## A crater takes the trees in it and no others; the new ground brings them back.
func test_trees_and_craters() -> bool:
	await _start()
	var trees: Node = _p.trees
	var tree := _tree(0.05, 2.0)
	var holes := Holes.new()
	_world.modules[&"destruction"] = holes
	_p._listen()
	var gone := func() -> Array:
		while not trees._look_for_craters():
			pass
		return trees.by_id.values().filter(func(p: Object) -> bool: return not p.shown)
	t.equal(gone.call(), [], "no crater: each tree stands")
	holes.crater = tree.at
	holes.crater_made.emit(tree.at, 2.0, 1.0, 0)
	t.check(trees._look.has(tree) and trees._look.size() < trees.by_id.size() / 2, "a crater asks only the trees round it")
	t.equal(gone.call(), [tree], "the tree in the crater is gone, no other one")
	holes.crater = Vector3.INF
	holes.restored.emit(-1)
	t.equal(gone.call(), [], "the new ground brings it back")
	_world.modules.erase(&"destruction")
	holes.free()
	Stage.close()
	return true


## A tree with a trunk of 20 to 60 cm lies, and nothing moves any more.
func _lying() -> Object:
	await _start()
	var tree := _tree(0.2, 0.6)
	_world.player.place(tree.at + Vector3(-6, 1, 0), 0.0)
	_p._on_event({"t": "trees", "f": [float(tree.id), float(Falls.FELLED), 0.0, 5.0]})
	await _frames(5.0)
	return tree


func test_a_trunk_that_lies_has_a_body_and_the_server_gets_its_measure() -> bool:
	var tree: Object = await _lying()
	var told := Stage.net.sent.filter(func(e: Dictionary) -> bool: return e.t == "logs")
	t.check(told.size() >= 1 and told[0].f == [tree.id, roundi(200.0 * tree.r), roundi(10.0 * tree.h)], "the measure: %s" % [told])
	var at: Vector3 = _p.logs.point(tree, 2.0)
	var hit := _world.ray(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0, Site.LAYER_WORLD)
	t.check(hit and hit.collider.has_meta("log") and absf(hit.position.y - at.y - tree.r) < 0.15, "he stands on it: %s" % [hit.get("position")])
	var side: Vector3 = Vector3(-tree.fall.y, 0, tree.fall.x).normalized()
	for high: float in [0.5, 1.5]:           # the bumper of a car, the bow of a BTR
		var low := Vector3(at.x, _p.trees.floor_at(at + side * 1.5) + high, at.z)
		hit = _world.ray(low + side * 3.0, low - side * 3.0, Chassis.LAYER_STOPS)
		t.check(hit and absf(hit.normal.y) < 0.1, "a vehicle meets an upright side %.1f m over the ground" % high)
	_p._on_event({"t": "treeset", "f": [float(tree.id), 0.0, 0.0, 0.0]})
	await _frames(0.6)
	t.check(_p.logs._bodies.is_empty() and _p.logs.rows.is_empty(), "it stands again: nothing lies there")
	return true


func test_cuts_open_a_trunk_and_a_short_part_rolls_aside() -> bool:
	var tree: Object = await _lying()
	var long: int = roundi(10.0 * tree.h)
	t.equal(Logs.parts(8, 1 << 3 | 1 << 7), [[0, 3, true], [3, 7, false], [7, 8, false]], "4 m do not roll")
	_p._on_event({"t": "logs", "f": [float(tree.id), 40.0, float(long), 4.0]})
	await _frames(1.6)
	var at: Vector3 = _p.logs.point(tree, 1.0)
	var hit := _world.ray(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0, Site.LAYER_WORLD)
	t.check(hit.is_empty() or not hit.collider.has_meta("log"), "the first 2 m are free")
	t.check(_p.logs.point(tree, Logs.metres(long)).y < tree.at.y + 1.2, "its far end is at the ground, so no car goes under it: %.2f m" % (_p.logs.point(tree, Logs.metres(long)).y - tree.at.y))
	at = _p.logs.point(tree, 3.0)
	hit = _world.ray(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0, Site.LAYER_WORLD)
	t.check(hit and hit.collider.has_meta("log"), "the rest lies there")
	t.equal(_p.logs._drawn[tree.kind].visible_instance_count, 1, "one part is drawn")
	t.check(_p.trees._saw_cut[0].w > 2.0, "and the tree leaves out its bark there: %.2f m" % _p.trees._saw_cut[0].w)
	_p.falls.set_server([])
	await _frames(0.6)
	t.equal(_p.logs._drawn[tree.kind].visible_instance_count, 0, "a new map has no parts")
	_p._welcome({"trees": [float(tree.id), float(Falls.FELLED), 0.0, 5.0], "logs": [float(tree.id), 40.0, float(long), 4.0]})
	await _frames(1.0)
	t.check(_p.logs._drawn[tree.kind].visible_instance_count == 1 and _p.logs._bodies.has(tree.id), "a late player sees the same trunk")
	_p.falls.set_server([])
	return true


func test_only_a_btr_presses_a_thin_trunk_flat() -> bool:
	for row: Array in [[0.14, 0.28, 0, false], [0.14, 0.28, 1, true], [0.32, 0.8, 1, false]]:
		await _start()
		var tree := _tree(row[0], row[1])
		_world.player.place(tree.at + Vector3(-9, 1, 0), 0.0)
		_p._on_event({"t": "trees", "f": [float(tree.id), float(Falls.FELLED), 0.0, 5.0]})
		await _frames(5.0)
		var at: Vector3 = _p.logs.point(tree, 3.0)
		for i in 30:                     # it stands across the trunk, with its bow at it
			_p.falls.vehicle(3, row[2], true, 14000.0, Transform3D(Basis.IDENTITY, Vector3(at.x, tree.at.y + 0.5, at.z + 4.0)), Vector3(0, 0, -2), 1.0 / 60.0)
			await _frames(0.02)
		var flat: bool = _p.falls.state[tree.id].x == Falls.FLAT
		t.equal(flat, row[3], "vehicle of the kind %d at %.0f cm" % [row[2], 200.0 * tree.r])
		_p.falls.set_server([])
	return true

