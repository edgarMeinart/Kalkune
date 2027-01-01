extends RefCounted
## The module `fx` in the site: marks on what a shot hits, the marks go with their wall, the pieces round a crater.

var t: Object
var _cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/weapons.json"))


## A module `destruction` whose holes are everywhere.
class Fallen extends Node:
	func in_hole(_at: Vector3) -> bool:
		return true

	func sdf(_at: Vector3) -> float:
		return -1.0


func test_rubble_lies_as_in_the_old_game() -> bool:
	for c: Dictionary in _cases.hashes:
		var hash := FxRubble.pcg(int(c.v[0]), int(c.v[1]), int(c.v[2]))
		t.equal(hash, int(c.hash), "hash of %s" % [c.v])
		var rolls := FxRubble.Rolls.new(hash)
		for want: float in c.rolls:
			var got := rolls.next()
			t.check(absf(got - want) < 1e-9, "roll %s, not %s" % [got, want])
	return true


## A mark larger than its wall does not hang in the air.
func test_a_large_mark_ends_at_the_edge() -> bool:
	# a wall of 1 x 1 m in the plane z = 0; the mark of 2 m has its middle on it
	var wall := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
	var frame := Transform3D(Basis.from_scale(Vector3(2, 2, 2)), Vector3(0.5, 0.5, 0))
	var out := FxMarks.cut(wall, frame, Rect2(0, 0, 1, 1))
	t.check(out != null and out.get_surface_count() == 1, "a mark on the wall")
	if out:
		var box := out.get_aabb()
		t.check(box.size.x < 1.05 and box.size.y < 1.05 and box.size.x > 0.95, "as large as the wall: %s" % box)
	return true


static func _area(mesh: ArrayMesh) -> float:
	var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var sum := 0.0
	for i in range(0, uv.size(), 3):
		sum += absf((uv[i + 1] - uv[i]).cross(uv[i + 2] - uv[i])) / 2.0
	return sum


## web/test/soot.test.mjs: a whole wall has the whole mark, a hole takes its part of it.
func test_soot_lies_only_where_a_surface_is() -> bool:
	var wall := func(hole: float) -> Callable:
		return func(u: float, v: float) -> Dictionary: return {} if Vector2(u, v).length() < hole else {"position": Vector3(u, v, 0), "normal": Vector3.BACK}
	var one := Rect2(0, 0, 1, 1)
	t.check(absf(_area(FxSoot.build(wall.call(0.0), Vector3.RIGHT, one)) - 1.0) < 1e-5, "the whole mark")
	var ring := FxSoot.build(wall.call(0.3), Vector3.RIGHT, one)
	t.check(_area(ring) > 0.6 and _area(ring) < 1.0 - PI * 0.09 + 1e-5, "a ring: %.3f" % _area(ring))
	var at: PackedVector3Array = ring.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var least := INF
	for p in at:
		least = minf(least, Vector2(p.x, p.y).length())
	t.check(least > 0.299, "nothing in the hole: %.3f" % least)
	t.check((at[1] - at[0]).cross(at[2] - at[0]).z < 0.0, "its front looks out of the wall")
	t.equal(FxSoot.build(func(_u: float, _v: float) -> Dictionary: return {}, Vector3.RIGHT, one), null, "no surface, no mark")
	return true


func test_soot_goes_with_its_wall() -> bool:
	var tree: SceneTree = t
	var world := World.new()
	tree.root.add_child(world)
	var wall := StaticBody3D.new()
	wall.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.2, 4, 4)
	wall.add_child(shape)
	const LOW := 500.0                        # far over what the other suites left
	wall.position = Vector3(-0.1, LOW + 2, 0)      # its face at x = 0, from LOW up
	world.add_child(wall)
	var soot := FxSoot.new(world, StandardMaterial3D.new(), Rect2(0, 0, 1, 1))
	world.add_child(soot)
	await tree.physics_frame
	await tree.physics_frame
	soot.add(Vector3(0, LOW + 0.5, 0), Vector3.RIGHT, 2.2)
	soot.step()
	var box: AABB = soot.marks[0].node.multimesh.mesh.get_aabb()
	t.check(box.position.y > LOW - 0.001 and box.end.y > LOW + 1.2, "it ends at the lower edge of the wall: %s" % box)
	wall.position.z = 2.5
	await tree.physics_frame
	await tree.physics_frame
	soot.changed()
	soot.step()
	t.check(soot.marks[0].node.multimesh.mesh.get_aabb().position.z > 0.49, "half of the wall went, half of the soot too")
	wall.queue_free()
	await tree.physics_frame
	await tree.physics_frame
	soot.changed()
	soot.step()
	t.equal(soot.marks.size(), 0, "no wall, no soot")
	for i in FxSoot.CAP + 3:
		soot.add(Vector3.ZERO, Vector3.UP, 1.0)
	t.equal(soot.marks.size(), FxSoot.CAP, "the oldest go")
	world.queue_free()
	return true


func test_marks_and_particles() -> bool:
	var tree: SceneTree = t
	var world := World.new()
	world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	world.player.add_child(camera)
	var wall := StaticBody3D.new()
	wall.collision_layer = Site.LAYER_WORLD
	wall.set_meta("surface", "brick")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 4, 0.2)
	wall.add_child(shape)
	world.add_child(wall)
	tree.root.add_child(world)
	tree.root.add_child(world.player)
	var fx: Node3D = load("res://fx/fx.gd").new()
	world.modules[&"fx"] = fx
	world.add_child(fx)
	await fx.setup(world)
	await tree.physics_frame
	var marks: FxMarks = fx.marks
	for i in 200:
		fx.impact(Vector3(-1.9 + 0.019 * i, 0.5, 0.1), Vector3.BACK, "brick", 1, Vector3.FORWARD)
	t.equal(marks.count, 200, "200 holes")
	fx.impact(Vector3(0, 0, 0.1), Vector3.BACK, "water", 1, Vector3.FORWARD)
	for i in FxMarks.HOLES + 10:
		fx.impact(Vector3(0, 0, 0.1), Vector3.BACK, "brick", 1, Vector3.FORWARD)
	t.equal(marks.count, FxMarks.HOLES, "the oldest holes go first")
	marks.clear()
	# a hole on a leaf turns with it
	var leaf := Node3D.new()
	world.add_child(leaf)
	fx.impact(Vector3(0.5, 0, 0), Vector3.BACK, "wood", 1, Vector3.FORWARD, leaf)
	t.check(leaf.get_child_count() == 1, "the hole is on the leaf")
	fx.impact(Vector3(1, 1, 0.1), Vector3.BACK, "brick", 1, Vector3.FORWARD)
	fx.blast(Vector3(-1, 0, 0.12), &"heat", "brick", Vector3.BACK, Vector3.FORWARD)
	await tree.process_frame
	# the wall falls: its marks go
	var hole := Fallen.new()
	world.modules[&"destruction"] = hole
	world.add_child(hole)
	await tree.physics_frame
	await tree.physics_frame
	marks.recheck()
	for i in 40:
		await tree.process_frame
	var left := 0
	for i in marks.count:
		left += int(marks._live[i])
	t.equal(left, 0, "no hole hangs in the air")
	fx.clear()
	world.queue_free()
	world.player.queue_free()
	return true


## A shot of the group `n` times: [the mean light, how many have the second flame].
func _look_of(gun: int, mods: Array, day: float, n := 400) -> Vector2:
	var light := 0.0
	var second := 0
	for i in n:
		var one := MuzzleFlash.shot(gun, mods, day)
		light += one.light()
		second += int(one.second > 0.0)
	return Vector2(light, second) / n


func test_flash_follows_the_muzzle() -> bool:
	seed(5)
	var ak := Arsenal.default_mods(1)
	var night := _look_of(1, ak, 0.1)
	var day := _look_of(1, ak, 0.95)
	t.check(day.x < 0.75 * night.x and day.y < 0.2 and night.y > 0.25, "by day most shots show only the core: %s, at night %s" % [day, night])
	var short_gun := Arsenal.guns.find_custom(func(g: Dictionary) -> bool: return g.id == "aks74u")
	t.check(_look_of(short_gun, [], 0.1).y > 2.0 * night.y, "a short barrel burns its powder in the air")
	var quiet := ak.duplicate()
	quiet[Arsenal.MUZZLE] = Arsenal.options(1, Arsenal.MUZZLE).filter(func(k: int) -> bool: return Arsenal.mods.muzzle[k].id == "supp")[0]
	t.equal([MuzzleFlash.shot(1, quiet, 0.1).length, _look_of(1, quiet, 0.1)], [0.0, Vector2.ZERO], "a suppressor hides the flash")
	return true


func test_flashes_end_and_the_oldest_goes_first() -> bool:
	var flashes := MuzzleFlash.new(false, 3)
	for i in 4:
		flashes.add(Transform3D(Basis.IDENTITY, Vector3(i, 0, 0)), MuzzleFlash.Shot.new(MuzzleFlash.Form.SLOTS, 0.4, 0.0))
	t.equal(flashes._live.map(func(one: MuzzleFlash.Shot) -> float: return one.frame.origin.x), [1.0, 2.0, 3.0], "the newest three")
	flashes._process(1.0)
	t.check(flashes.visible, "a slow frame shows the whole flash once")
	flashes._process(0.03)
	flashes.add(Transform3D(Basis.IDENTITY, Vector3(9, 0, 0)), MuzzleFlash.Shot.new(MuzzleFlash.Form.SLOTS, 0.4, 0.0))
	flashes._process(0.02)
	t.equal([flashes.multimesh.visible_instance_count, flashes._live[0].frame.origin.x], [1, 9.0], "the old ones end, the new one stays")
	flashes._process(0.05)
	t.check(not flashes.visible, "no draw call without a flash")
	flashes.free()
	return true


static func _box(world: World, at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	world.add_child(body)


## Water falls from the edge of a canopy, and not where the roof goes on or a wall stands.
func test_a_canopy_drips_at_its_edge() -> bool:
	const LOW := 700.0
	var tree: SceneTree = t
	var world := World.new()
	tree.root.add_child(world)
	_box(world, Vector3(0, LOW + 3.0, 0), Vector3(4.0, 0.2, 40.0))
	_box(world, Vector3(0, LOW + 1.0, 8.0), Vector3(40.0, 2.0, 0.2))
	var air := FxAir.new(world, null, null, null)
	world.add_child(air)
	await tree.physics_frame
	await tree.physics_frame
	var edge := air.edge_from(Vector3(0.5, LOW + 1.2, 0), Vector3.RIGHT)
	t.check(edge.distance_to(Vector3(2.0, LOW + 2.9, 0)) < 0.06, "at the edge: %s" % edge)
	t.equal(air.edge_from(Vector3(0.5, LOW + 1.2, 0), Vector3.BACK), Vector3.INF, "the roof goes on")
	t.equal(air.edge_from(Vector3(1.0, LOW + 1.2, 6.5), Vector3(0.7, 0, 0.7)), Vector3.INF, "a wall before the edge")
	t.equal(air.edge_from(Vector3(5.0, LOW + 1.2, 0), Vector3.RIGHT), Vector3.INF, "no roof")
	world.queue_free()
	return true


## The tail of a flying piece is made at the blast, each puff for its own time: the last one must still come.
func test_a_late_particle_is_not_lost() -> bool:
	var set_ := FxParticles.new(8, FxParticles.Look.SMOKE, null, null)
	(t as SceneTree).root.add_child(set_)
	set_.add(Vector3.ZERO, Vector3.ZERO, 0.5, 1.0, 1.0, 0.0, 0.0, FxParticles.DISC, Vector3.ZERO, Color.WHITE, 1.0)
	set_.step(1.2, Color.WHITE)
	t.check(set_.visible, "it lives from 1.0 to 1.5 s")
	set_.step(0.4, Color.WHITE)
	t.check(not set_.visible, "and then it is over")
	set_.queue_free()
	return true
