class_name VehicleModels
extends RefCounted
## The models of the vehicles: the cars (`CarModel`, one for each kind) and btr.glb as meshes with levels of detail, and their materials.

const DOORS: Array[String] = ["door_FL", "door_FR", "door_RL", "door_RR"]
## The hull and the shut doors as one mesh: 5 draws less for a car, 18 for a BTR, in each pass of the shadows too.
const BTR_WHOLE := "btr_whole"
const WHEELS: Array[String] = ["FL", "FR", "RL", "RR"]
const YARD_CARS := 5                  ## the cars from this number on live in the garages: they have the paint of their owner
const PAINTS: Array[String] = ["c9c2ae", "2f5d8a", "5d6f4a", "b9851f", "d8d6cd", "6f1d1b", "7f96a3", "3a4a3c"]
const LAMP_FRONT := Color("fff2dc")
const LAMP_REAR := Color("ff1e10")

## A mesh of a file with its material numbers.
class Part:
	var mesh: ArrayMesh
	var materials: Array[int] = []
	var hinge := Vector3.ZERO
	var axis := Vector3.UP
	var basis := Basis.IDENTITY

var cars: Dictionary[int, CarModel] = {}     ## by kind, all but the BTR
var btr: VehicleKind
var btr_parts: Dictionary[String, Part] = {}
var btr_children: Dictionary[String, String] = {}
var btr_shell: TriangleMesh
var btr_skins: Dictionary[String, TriangleMesh] = {}      ## the plates and what is on them: each part in its own frame
var load_ms := 0

var _btr: Glb
var _shaders: Dictionary[String, Shader] = {}
var _shared: Dictionary[String, ShaderMaterial] = {}
static var _code := FileAccess.get_file_as_string("res://vehicles/vehicle.gdshaderinc")


## From the bytes of the model of kind `id` (`CarModel.FILES`). False after a fault.
func open_car(data: PackedByteArray, id := 0) -> bool:
	var began := Time.get_ticks_msec()
	var model := CarModel.open(self, data, id)
	if model == null:
		return false
	cars[id] = model
	load_ms += Time.get_ticks_msec() - began
	return true


## Its file is not there: kind `id` looks and drives as the Moskvich, with its own number.
func stand_in(id: int) -> void:
	cars[id] = cars[0]


## The numbers of kind `id`, or null while its model is not loaded.
func kind(id: int) -> VehicleKind:
	return btr if id == VehicleKind.BTR else cars[id].kind if cars.has(id) else null


## btr.glb came later than the vehicles; until then a BTR has no picture.
func open_btr(file: Glb) -> void:
	var began := Time.get_ticks_msec()
	_btr = file
	for n: Dictionary in _btr.nodes:
		for child: float in n.get("children", []):
			btr_children[_btr.nodes[int(child)].name] = n.name
		if n.has("mesh"):
			var p := _part([[_btr, n, Vector3.ZERO]])
			var at := _btr.transform(n)
			p.hinge = at.origin
			p.basis = at.basis
			btr_parts[n.name] = p
			if is_btr_shell(n.name) or n.name in ["btr_turret", "btr_guns"]:
				btr_skins[n.name] = _skin(p)
	btr_parts[BTR_WHOLE] = _part(_btr.nodes.filter(func(n: Dictionary) -> bool: return n.has("mesh") and is_btr_shell(n.name)).map(
			func(n: Dictionary) -> Array: return [_btr, n, _btr.transform(n)]))
	load_ms += Time.get_ticks_msec() - began


func _skin(p: Part) -> TriangleMesh:
	var faces := PackedVector3Array()
	for i in p.materials.size():
		var title := btr_material_name(p.materials[i])
		if title.ends_with("_paint") or title.ends_with("_parts"):
			var arrays := p.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for k: int in arrays[Mesh.ARRAY_INDEX]:
				faces.append(points[k])
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


## The hull, the side doors and the hatches of a BTR.
static func is_btr_shell(title: String) -> bool:
	return title == "btr_hull" or title.begins_with("door_") or title.begins_with("hatch_")


static func _primitives(glb: Glb, node: Dictionary) -> Array:
	return glb.doc.meshes[int(node.mesh)].primitives


## `from` = [[file, node, the way of its vertices], …]: one mesh with a surface for each material.
func _part(from: Array) -> Part:
	var out := Part.new()
	var surfaces: Dictionary[int, Array] = {}
	for f: Array in from:
		for p: Dictionary in _primitives(f[0], f[1]):
			var arrays: Array = f[0].arrays(p)
			var place: Transform3D = f[2] if f[2] is Transform3D else Transform3D(Basis.IDENTITY, f[2])
			if place != Transform3D.IDENTITY:
				arrays[Mesh.ARRAY_VERTEX] = place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if place.basis != Basis.IDENTITY:
				arrays[Mesh.ARRAY_NORMAL] = Transform3D(place.basis, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			var m := int(p.get("material", -1))
			if surfaces.has(m):
				_join(surfaces[m], arrays)
			else:
				surfaces[m] = arrays
	var maker := ImporterMesh.new()
	for m in surfaces:
		Lit.whiten(surfaces[m])      # the car has no colours in its vertices, the BTR has: one form for both is one pipeline (docs/modules.md, "Rules of the shaders")
		if from[0][0] == _btr and m >= 0 and String(_btr.doc.materials[m].name).contains("glass"):      # the panes of the car have their numbers there
			var none := PackedVector2Array()
			none.resize(surfaces[m][Mesh.ARRAY_VERTEX].size())
			surfaces[m][Mesh.ARRAY_TEX_UV2] = none
		maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, surfaces[m])
		out.materials.append(m)
	maker.generate_lods(25.0, 60.0, [])
	out.mesh = maker.get_mesh()
	return out


static func _join(to: Array, more: Array) -> void:
	var n: int = to[Mesh.ARRAY_VERTEX].size()
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
		to[kind].append_array(more[kind])
	if to[Mesh.ARRAY_COLOR] != null:
		to[Mesh.ARRAY_COLOR].append_array(more[Mesh.ARRAY_COLOR])
	var index: PackedInt32Array = more[Mesh.ARRAY_INDEX]
	for i in index.size():
		index[i] += n
	to[Mesh.ARRAY_INDEX].append_array(index)


## The hulls of the armour as triangles.
static func shell_of_hulls(hulls: Array[PackedVector3Array]) -> TriangleMesh:
	var faces := PackedVector3Array()
	for points in hulls:
		faces.append_array(_hull_faces(points))
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


static func _hull_faces(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for plane: Plane in _planes(points):
		var ring: Array[Vector3] = []
		for p in points:
			if absf(plane.distance_to(p)) < 2e-3:
				ring.append(p)
		var middle := Vector3.ZERO
		for p in ring:
			middle += p / ring.size()
		var x := (ring[0] - middle).normalized()
		var y := plane.normal.cross(x)
		ring.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2((a - middle).dot(y), (a - middle).dot(x)) < atan2((b - middle).dot(y), (b - middle).dot(x)))
		for i in range(1, ring.size() - 1):
			out.append_array([ring[0], ring[i], ring[i + 1]])
	return out


## The faces of a convex hull of a few points.
static func _planes(points: PackedVector3Array) -> Array[Plane]:
	var out: Array[Plane] = []
	var n := points.size()
	for i in n:
		for j in range(i + 1, n):
			for k in range(j + 1, n):
				var plane := Plane(points[i], points[j], points[k])
				if plane.normal.length_squared() < 0.5:
					continue
				var over := 0
				var under := 0
				for p in points:
					var d := plane.distance_to(p)
					over += int(d > 2e-3)
					under += int(d < -2e-3)
				if over > 0 and under > 0:
					continue
				if over > 0:
					plane = -plane
				if not out.any(func(o: Plane) -> bool: return o.normal.dot(plane.normal) > 0.9998 and absf(o.d - plane.d) < 2e-3):
					out.append(plane)
	return out


# ---------------------------------------------------------------- materials

func _shader(flags: Array[String], both := false) -> Shader:
	var head := "shader_type spatial;\nrender_mode specular_occlusion_disabled%s;\n" % (", cull_disabled" if both else "")
	for f in flags:
		head += "#define %s\n" % f
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = head + _code
		_shaders[head] = shader
	return _shaders[head]


func _material(glb: Glb, index: int, flags: Array[String]) -> ShaderMaterial:
	var from := glb.material(index)
	var m := ShaderMaterial.new()
	m.resource_name = from.resource_name
	m.shader = _shader(flags, from.cull_mode == BaseMaterial3D.CULL_DISABLED)
	var c := from.albedo_color.srgb_to_linear()
	m.set_shader_parameter("albedo", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("rough", from.roughness)
	m.set_shader_parameter("metal", from.metallic)
	m.set_shader_parameter("albedo_map", from.albedo_texture)
	m.set_shader_parameter("orm_map", from.roughness_texture)
	if from.normal_enabled:
		m.set_shader_parameter("normal_map", from.normal_texture)
		m.set_shader_parameter("has_normal", true)
	return m


## The boxes on the roof of a convoy: painted wood, with the shader of the things of the weapons.
func load_material(color: Color) -> ShaderMaterial:
	var key := "load %s" % color.to_html()
	if not _shared.has(key):
		var paint := StandardMaterial3D.new()
		paint.albedo_color = color
		paint.roughness = 0.85
		_shared[key] = Lit.from(paint)
	return _shared[key]


## Material `index` of the BTR: `burnt` = of a wreck, `own` = not shared (the lamps).
func btr_material(index: int, burnt := false, own := false) -> ShaderMaterial:
	var key := "%d %s" % [index, burnt]
	if not own and _shared.has(key):
		return _shared[key]
	var title: String = _btr.doc.materials[index].name
	var glass := title.contains("glass")
	var flags: Array[String] = []
	if glass:
		flags.append("GLASS")
	var m := _material(_btr, index, flags)
	m.set_shader_parameter("vertex_color", true)
	if glass:
		m.set_shader_parameter("alpha", _btr.material(index).albedo_color.a)
	if burnt:
		m.set_shader_parameter("burnt", 1.0)
		m.set_shader_parameter("burnt_look", Vector3(0.16, 1.0, 0.4))
	if not own:
		_shared[key] = m
	return m


## The enamel of the walls of the cabin.
func btr_enamel() -> ShaderMaterial:
	for i in _btr.doc.materials.size():
		if btr_material_name(i).ends_with("_enamel"):
			return btr_material(i)
	return null


## One material for each shader of a BTR.
func btr_looks() -> Array[Material]:
	var out: Array[Material] = []
	out.assign(_shared.values())
	return out


func btr_material_name(index: int) -> String:
	return _btr.doc.materials[index].name


## The burnt look, the dents and the panes are uniforms of the car.
static func show_dents(m: Dictionary[String, ShaderMaterial], dents: Array[Dent]) -> void:
	var at := PackedVector4Array()
	var way := PackedVector4Array()
	for d in dents:
		at.append(Vector4(d.at.x, d.at.y, d.at.z, d.wide))
		way.append(Vector4(d.way.x, d.way.y, d.way.z, d.speed))
	at.resize(8)
	way.resize(8)
	for title in m:
		if title == "wheel":
			continue
		m[title].set_shader_parameter("dent_at", at)
		m[title].set_shader_parameter("dent_way", way)
		m[title].set_shader_parameter("dent_count", dents.size())
