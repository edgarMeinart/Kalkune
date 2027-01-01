class_name Sacks
extends RefCounted
## The models of the sandbag walls (`sacks.glb`, made by blender/build_sacks.py of kalkune-16): the single sacks in 2 levels and
## each piece as one mesh for the distance, with their 2 materials. `await Sacks.open()` loads the file, which is not in `EARLY`: no
## player waits for it at the start.

const FILE := "models/sacks.glb"
const SHAPES: Array[StringName] = [&"sack_a", &"sack_b", &"sack_c", &"sack_torn"]      ## flat, a tied ear at +x, the end at +x hangs down, half empty
const KINDS: Array[StringName] = [&"straight", &"corner", &"low", &"embrasure"]        ## as `k` of the server (data/prices.json)
const STAGES := 5                 ## whole, torn, half, stump, heap
const NEAR := 12.0                ## m: level 0 below it
const MIDDLE := 40.0              ## m: level 1 and the shadows below it, then the mesh of the whole piece

var near_material: ShaderMaterial
var far_material: ShaderMaterial
var _meshes: Dictionary[StringName, ArrayMesh] = {}


## null after a fault of the download.
static func open(tree: SceneTree) -> Sacks:
	var glb := Glb.open(await Files.fetch(FILE, Files.FLAT))
	if glb == null:
		return null
	await glb.unpack(tree)
	var out := Sacks.new()
	for i in glb.doc.materials.size():
		var made := _dress(glb.material(i))
		if made.resource_name == "sack_far":
			out.far_material = made
			made.set_shader_parameter("droop", 0.0)
			made.set_shader_parameter("dirt_top", 0.24)
		else:
			out.near_material = made
	for node: Dictionary in glb.nodes:
		if node.has("mesh"):
			var mesh := glb.mesh(int(node.mesh))
			mesh.surface_set_material(0, out.far_material if node.name.begins_with("far_") else out.near_material)
			out._meshes[StringName(node.name)] = mesh
	return out


## A sack of SHAPES in level 0 or 1. The bottom middle is its origin, the long side is x.
func sack(shape: int, level: int) -> ArrayMesh:
	return _meshes[StringName("%s_%d" % [SHAPES[shape], level])]


## A whole piece from far: its origin is the middle of its bottom line, its front is -z.
func piece(kind: int, stage: int) -> ArrayMesh:
	if kind == WorksLayout.NEST:
		var title := StringName("far_nest_%d" % stage)
		if not _meshes.has(title):
			_meshes[title] = _bent(stage)
		return _meshes[title]
	return _meshes[StringName("far_%s_%d" % [KINDS[kind], stage])]


## The half round of a nest: two straight pieces along its arc, as high as its legs.
func _bent(stage: int) -> ArrayMesh:
	var kind := WorksLayout.NEST_KIND
	var quarter := WorksLayout.half_of(kind) / 2.0
	var part: float = WorksLayout.WALLS.stages[stage][1] if stage < WorksLayout.HEAP else 0.0
	var straight: float = WorksLayout.WALLS.kinds[WorksLayout.STRAIGHT].height * part
	var from := piece(WorksLayout.STRAIGHT, stage).surface_get_arrays(0)
	var count: int = from[Mesh.ARRAY_VERTEX].size()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for i in Mesh.ARRAY_MAX:
		if from[i] != null:
			out[i] = from[i].duplicate()
			out[i].append_array(from[i])
	for side in 2:
		for i in range(side * count, (side + 1) * count):
			var at: Vector3 = out[Mesh.ARRAY_VERTEX][i]
			var s := (at.x + (1.0 if side else -1.0)) * quarter
			var line := WorksLayout.on_line(kind, s)
			if part > 0.0:
				at.y *= minf(WorksLayout.top_of(kind, s), float(kind.height) * part) / straight
			out[Mesh.ARRAY_VERTEX][i] = line * Vector3(0, at.y, at.z)
			out[Mesh.ARRAY_NORMAL][i] = line.basis * (out[Mesh.ARRAY_NORMAL][i] as Vector3)
			var t := line.basis * Vector3(out[Mesh.ARRAY_TANGENT][4 * i], out[Mesh.ARRAY_TANGENT][4 * i + 1], out[Mesh.ARRAY_TANGENT][4 * i + 2])
			for k in 3:
				out[Mesh.ARRAY_TANGENT][4 * i + k] = t[k]
	var corners: int = from[Mesh.ARRAY_INDEX].size()
	for i in range(corners, 2 * corners):
		out[Mesh.ARRAY_INDEX][i] += count
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.surface_set_material(0, far_material)
	return mesh


## Triangles in the material and the vertex form of the sacks, for all else at a wall: a Mac keeps few render pipelines, and another
## vertex form is another pipeline in each pass. `points` = 3 corners for each triangle; all have the colour of one thread of the cloth.
func alike(points: PackedVector3Array) -> ArrayMesh:
	var arrays := sack(0, 0).surface_get_arrays(0)
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	for i in range(0, points.size(), 3):
		var side := points[i] - points[i + 1]
		var normal := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		side = side.normalized()
		for k in 3:
			normals.append(normal)
			tangents.append_array([side.x, side.y, side.z, 1.0])
	var uv := PackedVector2Array()
	uv.resize(points.size())
	uv.fill(Vector2(0.5, 0.5))
	var made := {Mesh.ARRAY_VERTEX: points, Mesh.ARRAY_NORMAL: normals, Mesh.ARRAY_TANGENT: tangents, Mesh.ARRAY_TEX_UV: uv, Mesh.ARRAY_INDEX: PackedInt32Array(range(points.size()))}
	for i in arrays.size():
		arrays[i] = made[i] if arrays[i] != null and made.has(i) else null
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, near_material)
	return out


static func _dress(from: StandardMaterial3D) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.resource_name = from.resource_name
	out.shader = preload("res://works/sack.gdshader")
	out.set_shader_parameter("albedo_map", from.albedo_texture)
	out.set_shader_parameter("normal_map", from.normal_texture)
	out.set_shader_parameter("packed_map", from.roughness_texture)
	EnvironmentWeather.dress(out, "burlap")
	return out
