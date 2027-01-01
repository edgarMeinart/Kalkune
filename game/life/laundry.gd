class_name LifeLaundry
extends LifeThing
## A clothes line between two posts. Each piece of cloth is a small net of points that hang, stretch and take the wind; they are the bones of
## its mesh, so the graphics card bends the cloth.

const POSTS := 2.6                 ## m from the middle
const LINE := 2.02                 ## m over the ground
const COLS := 4
const ROWS := 5
const ALIVE := 42.0                ## m: from here on it stands still
const STEP := 1.0 / 60.0
const PIECES: Array[String] = ["cloth_sheet", "cloth_shirt", "cloth_towel", "cloth_trousers", "cloth_dress", "cloth_vest"]

class Cloth:
	var skeleton: Skeleton3D
	var rest: PackedVector3Array
	var at: PackedVector3Array
	var was: PackedVector3Array
	var size: Vector2
	var turn: float

var cloths: Array[Cloth] = []
var _clock := randf() * 30.0
var _late := 0.0
var _flap_in := 3.0


func make() -> void:
	var shapes := []
	for side: float in [-1.0, 1.0]:
		var p := mesh("line_post")
		p.position = _ground(Vector3(side * POSTS, 0, 0))
		p.rotation.y = PI / 2.0
		shapes.append(post(0.035, 2.1, p.position))
	solid("metal", shapes)
	var rope := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.004
	tube.bottom_radius = 0.004
	tube.height = POSTS * 2.0
	tube.radial_segments = 5
	tube.rings = 1
	rope.mesh = Lit.painted(tube)
	rope.material_override = life.models.mesh("line_post").surface_get_material(0)
	rope.rotation.z = PI / 2.0
	rope.position.y = LINE
	add_child(rope)
	var order: Array[String] = PIECES.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = id
	var x := -POSTS + 0.25
	for i in order.size():
		var j := rng.randi_range(i, order.size() - 1)
		var title: String = order[j]
		order[j] = order[i]
		var of: ArrayMesh = life.models.mesh(title)
		var wide := of.get_aabb().size.x
		if x + wide > POSTS - 0.15:
			continue
		_hang(title, Vector3(x + wide / 2.0, LINE, 0), 0.0 if rng.randf() < 0.5 else PI)
		for k: float in [-0.42, 0.42]:
			var peg := mesh("peg")
			peg.position = Vector3(x + wide * (0.5 + k), LINE - 0.045, 0.002)
		x += wide + rng.randf_range(0.06, 0.22)
	for i in 50:
		_step()
	_bend()


func _ground(p: Vector3) -> Vector3:
	var at := global_transform_of(p)
	var hit := world.ray(at + Vector3(0, 0.8, 0), at - Vector3(0, 0.8, 0), Site.LAYER_WORLD)
	return Vector3(p.x, (hit.position.y - position.y) if hit else 0.0, p.z)


func global_transform_of(p: Vector3) -> Vector3:
	return Transform3D(Basis(Vector3.UP, rotation.y), position) * p


func _hang(title: String, at: Vector3, turn: float) -> void:
	var of: ArrayMesh = life.models.mesh(title)
	var bounds := of.get_aabb()
	var c := Cloth.new()
	c.size = Vector2(bounds.size.x, bounds.size.y)
	c.turn = turn
	c.skeleton = Skeleton3D.new()
	c.skeleton.position = at
	c.skeleton.rotation.y = turn
	var skin := Skin.new()
	for r in ROWS:
		for k in COLS:
			var p := Vector3(bounds.position.x + c.size.x * k / (COLS - 1), bounds.end.y - c.size.y * r / (ROWS - 1), 0)
			var b := c.skeleton.add_bone("b%d" % c.rest.size())
			c.skeleton.set_bone_rest(b, Transform3D(Basis.IDENTITY, p))
			skin.add_bind(b, Transform3D(Basis.IDENTITY, -p))
			c.rest.append(p)
	c.at = c.rest.duplicate()
	c.was = c.rest.duplicate()
	var node := MeshInstance3D.new()
	node.mesh = _skin_of(title, of, bounds)
	node.skin = skin
	c.skeleton.add_child(node)
	node.skeleton = ^".."
	add_child(c.skeleton)
	node.custom_aabb = bounds.grow(0.8)
	cloths.append(c)


## The mesh with the four nearest points of the net for each vertex. `LifeModels` keeps it: a static table here held all scripts at the end of the game.
func _skin_of(title: String, of: ArrayMesh, bounds: AABB) -> ArrayMesh:
	if life.models.has(title + "_net"):
		return life.models.mesh(title + "_net")
	var out := ArrayMesh.new()
	for s in of.get_surface_count():
		var a := of.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		for p in v:
			var x := clampf((p.x - bounds.position.x) / bounds.size.x, 0.0, 1.0) * (COLS - 1)
			var y := clampf((bounds.end.y - p.y) / bounds.size.y, 0.0, 1.0) * (ROWS - 1)
			var i := mini(int(x), COLS - 2)
			var j := mini(int(y), ROWS - 2)
			var fx := smoothstep(0.0, 1.0, x - i)
			var fy := smoothstep(0.0, 1.0, y - j)
			bones.append_array([j * COLS + i, j * COLS + i + 1, (j + 1) * COLS + i, (j + 1) * COLS + i + 1])
			weights.append_array([(1 - fx) * (1 - fy), fx * (1 - fy), (1 - fx) * fy, fx * fy])
		a[Mesh.ARRAY_BONES] = bones
		a[Mesh.ARRAY_WEIGHTS] = weights
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, of.surface_get_material(s))
	life.models.add(title + "_net", out)
	return out


func _process(delta: float) -> void:
	if eye().distance_squared_to(global_position) > ALIVE * ALIVE:
		return
	_late = minf(_late + delta, 3.0 * STEP)
	if _late < STEP:
		return
	while _late >= STEP:
		_late -= STEP
		_step()
	_bend()
	_flap_in -= delta
	if _flap_in <= 0.0:
		_flap_in = randf_range(2.0, 7.0)
		if wind().y > 0.3:
			play("life_cloth_flap", global_position + Vector3(0, 1.5, 0), clampf(wind().y, 0.2, 1.0))


func _step() -> void:
	_clock += STEP
	var w := wind()
	var blow := Vector3(w.x, 0, w.z).normalized()
	var gust := w.y * (1.0 + 0.9 * sin(_clock * 0.9 + id) * sin(_clock * 0.47) + 0.3 * sin(_clock * 3.1))
	for c in cloths:
		var push := (Basis(Vector3.UP, rotation.y + c.turn).inverse() * blow) * gust * 11.0
		var dx := c.size.x / (COLS - 1)
		var dy := c.size.y / (ROWS - 1)
		for i in range(COLS, c.at.size()):
			var p := c.at[i]
			var wave := 0.55 + 0.45 * sin(_clock * 5.3 + p.x * 3.1 + p.y * 4.3 + c.size.x * 7.0)
			var force := Vector3(push.x * 0.12, -9.81, push.z * wave)
			c.at[i] = p + (p - c.was[i]) * 0.965 + force * STEP * STEP
			c.was[i] = p
		for round_ in 3:
			for i in c.at.size():
				if i % COLS < COLS - 1:
					_hold(c, i, i + 1, dx)
				if i + COLS < c.at.size():
					_hold(c, i, i + COLS, dy)


static func _hold(c: Cloth, i: int, j: int, far: float) -> void:
	var d := c.at[j] - c.at[i]
	var l := d.length()
	if l < 1e-5:
		return
	var part := d * ((l - far) / l)
	if i < COLS:
		if j >= COLS:
			c.at[j] -= part
	else:
		c.at[i] += part * 0.5
		c.at[j] -= part * 0.5


func _bend() -> void:
	for c in cloths:
		for i in c.at.size():
			var k := i % COLS
			var r := i / COLS
			var x := c.at[i + 1 if k < COLS - 1 else i] - c.at[i if k < COLS - 1 else i - 1]
			var y := c.at[i - COLS if r > 0 else i] - c.at[i if r > 0 else i + COLS]
			if r > 0 and r < ROWS - 1:
				y = c.at[i - COLS] - c.at[i + COLS]
			var z := x.cross(y).normalized()
			y = y.normalized()
			c.skeleton.set_bone_pose(i, Transform3D(Basis(y.cross(z), y, z).orthonormalized(), c.at[i]))
