class_name CarModel
extends RefCounted
## The model of one kind of car, tractor or lorry (`FILES`): its meshes with levels of detail, its shell for the bullets, its panes and materials. All files have the
## nodes of car.glb (blender/build_car.py): a door, a pane, a seat or a needle that a kind does not have is not in its file. A part has its vertices in the
## frame of the vehicle, because its dents are there; its node turns about the hinge.

const FILES: Dictionary[int, String] = {0: "car.glb", 2: "veh_mtz80.glb", 3: "veh_vaz2106.glb", 4: "veh_uaz452.glb", 5: "veh_gaz53.glb",
	6: "veh_vaz2107.glb", 7: "veh_vaz2121.glb", 8: "veh_gaz24.glb", 9: "veh_raf2203.glb", 10: "veh_audi80.glb", 11: "veh_golf2.glb"}
const PANES := 6                            ## 0 windshield, 1 rear window, 2..5 the doors FL FR RL RR, or the fixed panes behind the doors

var kind: VehicleKind
var parts: Dictionary[String, VehicleModels.Part] = {}
var doors: Array[String] = []               ## those of VehicleModels.DOORS that it has
var door_boxes: Dictionary[String, AABB] = {}
var shell: PackedVector3Array               ## the car as the bullets see it: triangles, closed, the windows open
var shell_points: PackedVector3Array        ## the same without doubles, and the number of each corner
var shell_index: PackedInt32Array
var panes: Array[TriangleMesh] = []         ## null = it has no such pane
var pane_middle: Array[Vector3] = []
var dash_extras := {}

var _shared: WeakRef                        ## VehicleModels: it holds this model
var _glb: Glb
var _dash: Array[ShaderMaterial] = []       ## its own instruments by day and with the light on


## From the bytes of its file; null after a fault.
static func open(models: VehicleModels, data: PackedByteArray, id: int) -> CarModel:
	var out := CarModel.new()
	out._shared = weakref(models)
	out._glb = Glb.open(data)
	if out._glb == null:
		return null
	out._read(models, id)
	return out


func _read(models: VehicleModels, id: int) -> void:
	var places: Dictionary[String, Vector3] = {}
	var by_name: Dictionary[String, Dictionary] = {}
	for n: Dictionary in _glb.nodes:
		by_name[n.name] = n
		if n.has("translation") and not n.has("mesh"):
			places[n.name] = VehicleKind.vec(n.translation)
	var ray: Dictionary = VehicleModels._primitives(_glb, by_name.ray_shell)[0]
	var corners := _glb.positions(ray)
	for i in _glb.indices(ray):
		shell.append(corners[i])
	_index_shell()
	for title in VehicleModels.DOORS:
		if by_name.has(title):
			doors.append(title)
	kind = VehicleKind.car(id, places, shell, doors)
	for title: String in ["body", "lamp_front", "lamp_rear", "dash_face", "steering", "dash_live", "needle_speed", "needle_tach"] + doors:
		if not by_name.has(title):
			continue
		var n := by_name[title]
		# the needles and the lamps of the dash turn about their own origin
		var own: bool = title.begins_with("needle_") or title == "dash_live"
		var p := models._part([[_glb, n, Vector3.ZERO if own else _at(n)]])
		p.hinge = _at(n)
		if n.has("extras"):
			p.axis = VehicleKind.vec(n.extras.get("axis", [0, 1, 0])).normalized()
		parts[title] = p
	for title in doors:
		door_boxes[title] = parts[title].mesh.get_aabb()
	parts.whole = models._part((["body"] + doors).map(func(t: String) -> Array: return [_glb, by_name[t], _at(by_name[t])]))
	if by_name.has("dash_face"):
		dash_extras = by_name.dash_face.get("extras", {})
	# the tyre and the rim of a wheel are one mesh; a burnt wheel is its rim alone
	for w in VehicleModels.WHEELS:
		var hub := _at(by_name["wheel_" + w])
		for list: Array in [["wheel_", "rim_", "tyre_"], ["bare_", "rim_"]]:
			var from: Array = list.slice(1).map(func(t: String) -> Array: return [_glb, by_name[t + w], _at(by_name[t + w])])
			parts[list[0] + w] = models._part(from)
			parts[list[0] + w].hinge = hub
	_build_glass(by_name)


static func _at(node: Dictionary) -> Vector3:
	return VehicleKind.vec(node.get("translation", [0, 0, 0]))


# all panes are one mesh: one draw call
func _build_glass(by_name: Dictionary[String, Dictionary]) -> void:
	var all := []
	for i in PANES:
		if not by_name.has("glass_%d" % i):
			panes.append(null)
			pane_middle.append(Vector3.ZERO)
			continue
		var p: Dictionary = VehicleModels._primitives(_glb, by_name["glass_%d" % i])[0]
		var arrays := _glb.arrays(p)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var faces := PackedVector3Array()
		for k: int in arrays[Mesh.ARRAY_INDEX]:
			faces.append(points[k])
		var tri := TriangleMesh.new()
		tri.create_from_faces(faces)
		panes.append(tri)
		var box := AABB(points[0], Vector3.ZERO)
		for q in points:
			box = box.expand(q)
		pane_middle.append(box.get_center())
		var number := PackedVector2Array()
		number.resize(points.size())
		number.fill(Vector2(i, 0))
		arrays[Mesh.ARRAY_TEX_UV2] = number
		if all.is_empty():
			all = arrays
		else:
			var had: PackedVector2Array = all[Mesh.ARRAY_TEX_UV2]
			had.append_array(number)
			VehicleModels._join(all, arrays)
			all[Mesh.ARRAY_TEX_UV2] = had
	var part := VehicleModels.Part.new()
	part.mesh = ArrayMesh.new()
	Lit.whiten(all)
	part.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	part.mesh.custom_aabb = part.mesh.get_aabb().grow(1.2)      # an open door
	parts.glass = part


func _index_shell() -> void:
	var seen: Dictionary[Vector3i, int] = {}
	for p in shell:
		var key := Vector3i((p * 5000.0).round())
		if not seen.has(key):
			seen[key] = shell_points.size()
			shell_points.append(p)
		shell_index.append(seen[key])


## The shell for the bullets with these dents, without the doors of the bits `lost`.
func shell_of(dents: Array[Dent], lost: int) -> TriangleMesh:
	var points := Dent.bend_all(dents, shell_points)
	var faces := PackedVector3Array()
	var gone: Array[AABB] = []
	for title in doors:
		if (lost >> VehicleModels.DOORS.find(title)) & 1:
			gone.append(door_boxes[title].grow(0.03))
	for t in range(0, shell_index.size(), 3):
		var a := shell_index[t]
		var b := shell_index[t + 1]
		var c := shell_index[t + 2]
		if gone:
			var middle := (shell_points[a] + shell_points[b] + shell_points[c]) / 3.0
			if absf(middle.x) > 0.5 * kind.half.x and gone.any(func(box: AABB) -> bool: return box.has_point(middle)):
				continue
		faces.append(points[a])
		faces.append(points[b])
		faces.append(points[c])
	var out := TriangleMesh.new()
	out.create_from_faces(faces)
	return out


# ---------------------------------------------------------------- materials

## The material of the file whose name ends with `end`.
func _named(end: String, flags: Array[String] = []) -> ShaderMaterial:
	for i in _glb.doc.materials.size():
		if String(_glb.doc.materials[i].name).ends_with(end):
			return (_shared.get_ref() as VehicleModels)._material(_glb, i, flags)
	push_error("vehicles: %s has no material %s" % [FILES.get(kind.id, ""), end])
	return ShaderMaterial.new()


## The materials of vehicle `number`: its dents, lamps and panes are its own. body, wheel (without dents), glass, lamp_front, lamp_rear.
func materials(number: int) -> Dictionary[String, ShaderMaterial]:
	var out: Dictionary[String, ShaderMaterial] = {}
	out.body = _named("_body")
	if number >= VehicleModels.YARD_CARS:
		var c := Color(VehicleModels.PAINTS[(number - VehicleModels.YARD_CARS) % VehicleModels.PAINTS.size()]).srgb_to_linear()
		out.body.set_shader_parameter("painted", true)
		out.body.set_shader_parameter("coat", Vector3(c.r, c.g, c.b))
	out.wheel = _named("_body")
	out.glass = _named("_glass", ["GLASS"])
	out.glass.set_shader_parameter("alpha", 0.35)
	var hinges := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
	for title in VehicleModels.DOORS:
		hinges.append(parts[title].hinge if parts.has(title) else Vector3.ZERO)
	out.glass.set_shader_parameter("hinges", hinges)
	out.lamp_front = _named("_lamp_front")
	out.lamp_rear = _named("_lamp_rear")
	return out


## The instruments of a kind with a picture of its own in the file (all but the Moskvich): by day, with the light on.
func dash_materials() -> Array[ShaderMaterial]:
	if _dash.is_empty() and parts.has("dash_face") and not dash_extras.has("rects"):
		var day := _named("_dash")
		var night: ShaderMaterial = day.duplicate()
		night.set_shader_parameter("glow_map", day.get_shader_parameter("albedo_map"))
		night.set_shader_parameter("glow", Vector3.ONE * 0.35)
		_dash = [day, night]
	return _dash
