extends Node3D
## A flat ground (or a height function) for the tests of the vehicles, with water and walls: what the chassis asks of the
## module `vehicles`.

var water: Callable = func(_x: float, _z: float) -> float: return -INF
var height: Callable = func(_x: float, _z: float) -> float: return 0.0
var is_wet := 0.0
var all: Array[Chassis] = []


func ground_ready(_at: Vector3) -> bool:
	return true


func land_ready(_at: Vector3) -> bool:
	return true


func wet() -> float:
	return is_wet


func water_depth(at: Vector3) -> float:
	return maxf(0.0, water.call(at.x, at.z) - at.y)


func ground_at(x: float, z: float, _from: float) -> float:
	return height.call(x, z)


## A ground of `surface` in quads of `cell` m along the way of the test, or one large box where it is flat.
func lay(surface: String, area := Rect2(), cell := 2.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("surface", surface)
	var node := CollisionShape3D.new()
	if area.has_area():
		var faces := PackedVector3Array()
		for i in int(area.size.x / cell):
			for j in int(area.size.y / cell):
				var x := area.position.x + cell * i
				var z := area.position.y + cell * j
				var a := Vector3(x, height.call(x, z), z)
				var b := Vector3(x, height.call(x, z + cell), z + cell)
				var c := Vector3(x + cell, height.call(x + cell, z + cell), z + cell)
				var d := Vector3(x + cell, height.call(x + cell, z), z)
				faces.append_array([a, c, b, a, d, c])
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		node.shape = shape
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(8000, 2, 8000)
		node.shape = box
		node.position.y = -1.0
	body.add_child(node)
	add_child(body)


## An asphalt road of 8 m from z = 20 to `far` with potholes: each is (x, z, radius, depth) in its own row of 2 m. The generator
## (blender/detail_street.py of kalkune-16) makes a hole of asphalt so: an oval rim, a steep wall, and a flat bottom of 0.74 of it.
func lay_holes(holes: Array[Vector4], far: float) -> void:
	const CORNERS := 16
	var faces := PackedVector3Array()
	var flat := func(x0: float, x1: float, z0: float, z1: float) -> void:
		faces.append_array([Vector3(x0, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1)])
	var z := 20.0
	for h in holes:
		flat.call(-4.0, 4.0, h.y + 1.0, z)
		z = h.y - 1.0
		flat.call(-4.0, h.x - 1.0, z, h.y + 1.0)
		flat.call(h.x + 1.0, 4.0, z, h.y + 1.0)
		var middle := Vector3(h.x, 0, h.y)
		for i in CORNERS:
			var ring: Array[Vector3] = []             # the edge of the cell, the rim, the foot of the wall, for both corners
			for a: float in [TAU * i / CORNERS, TAU * (i + 1) / CORNERS]:
				var way := Vector3(cos(a), 0, sin(a))
				var rim := Vector3(0.85 * h.z * way.x, 0, h.z * way.z)
				ring.append_array([middle + way / maxf(absf(way.x), absf(way.z)), middle + rim, middle + 0.74 * rim + Vector3(0, -h.w, 0)])
			for k in 2:
				faces.append_array([ring[k], ring[k + 3], ring[k + 4], ring[k], ring[k + 4], ring[k + 1]])
			faces.append_array([ring[2], ring[5], middle + Vector3(0, -h.w, 0)])
	flat.call(-4.0, 4.0, far, z)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var node := CollisionShape3D.new()
	node.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta("surface", "asphalt")
	body.add_child(node)
	add_child(body)


func wall(box: AABB) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.add_child(Chassis._box(box))
	add_child(body)


func add(kind: VehicleKind, at: Vector3, yaw := 0.0) -> Chassis:
	var c := Chassis.new(kind, all.size(), self)
	add_child(c)
	c.set_mine(true)
	c.put(Transform3D(Basis(Vector3.UP, yaw), at))
	all.append(c)
	return c


func _physics_process(dt: float) -> void:
	for c in all:
		c.look(dt, Vector3.ZERO)
	for c in all:
		c.step(dt)


## The physics runs `times` faster than the clock, with the same steps.
static func fast(times: int) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = 60 * times
	Engine.max_physics_steps_per_frame = 8 * times


## `s` seconds of the physics; `each` after each step can end it with false.
func run(s: float, each := Callable()) -> float:
	var n := roundi(s * 60.0)
	for i in n:
		await get_tree().physics_frame
		if each.is_valid() and each.call(i / 60.0) == false:
			return i / 60.0
	return s


## A place with its own physics: the tests of the other files leave their houses in the tree.
static func room(tree: SceneTree) -> SubViewport:
	var out := SubViewport.new()
	out.own_world_3d = true
	out.size = Vector2i(16, 16)
	tree.root.add_child(out)
	return out


static func kmh(c: Chassis) -> float:
	return absf(c.linear_velocity.dot(c.forward())) * 3.6


static func car_kind() -> VehicleKind:
	return models().kind(0)


static var _models: VehicleModels

static func models() -> VehicleModels:
	if _models == null:
		_models = VehicleModels.new()
		_models.open_car(FileAccess.get_file_as_bytes(ProjectSettings.globalize_path("res://../build/flat/car.glb")))
	return _models


static func btr_kind() -> VehicleKind:
	return VehicleKind.btr(JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../build/raw/btr_meta.json"))))
