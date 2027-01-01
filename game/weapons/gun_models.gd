class_name GunModels
extends RefCounted
## The guns with their modules (attachments.js): weapons.glb, arsenal.glb, attachments.glb, the charge, the grenades, the mine and the binoculars.
## A gun points along −z. The origin of a module is its mount: the nodes with the meta `role` mount_sight, mount_muzzle,
## mount_under and mount_side of the gun.

const LAYER_WORLD := 1
const LAYER_OWN := 2         ## the own arms and gun: no scope and no shadow sees them
## Paints (linear colour): how much they cover. Paint is not a metal; gold is.
const SKINS := {"black": [Vector4(0.016, 0.016, 0.018, 0.85), false], "sand": [Vector4(0.42, 0.3, 0.17, 0.85), false],
	"olive": [Vector4(0.085, 0.1, 0.042, 0.85), false], "winter": [Vector4(0.6, 0.64, 0.68, 0.88), false], "gold": [Vector4(0.95, 0.6, 0.18, 0.95), true],
	"orange": [Vector4(0.62, 0.115, 0.008, 0.90), false], "steel": [Vector4(0.62, 0.65, 0.70, 0.97), true], "gore": [Vector4(0.16, 0.004, 0.003, 1.0), false],
	"wood": [Vector4(0.30, 0.165, 0.07, 0.94), false], "bottle": [Vector4(0.085, 0.030, 0.006, 0.96), false], "paper": [Vector4(0.50, 0.42, 0.27, 0.95), false]}
const WINDOWS: Array[String] = ["kobra", "okp7", "holo", "rmr"]
var _reds: Dictionary[ShaderMaterial, ShaderMaterial] = {}
const HELD: Dictionary[String, String] = {"f1": "gr_f1", "rgd5": "gr_rgd5", "rdg2": "gr_rdg2", "flare": "gr_rdg2"}

var _files: Dictionary[String, Glb] = {}
var _roots: Dictionary[String, Array] = {}          ## name of a root -> [Glb, number of the node]
var _meshes: Dictionary[String, ArrayMesh] = {}
var _materials: Dictionary[String, ShaderMaterial] = {}
var _shaders: Dictionary[String, Shader] = {}
var _lens_front: Dictionary[String, float] = {}
var _kits: Dictionary = {}                     ## weapons/flamer.json, katana.json, chainsaw.json, quiet.json


func add_file(title: String, data: PackedByteArray) -> bool:
	var glb := Glb.open(data)
	if glb == null:
		return false
	_files[title] = glb
	for i: float in glb.roots():
		_roots[glb.nodes[int(i)].name] = [glb, int(i), title]
	return true


func has(root: String) -> bool:
	return _roots.has(root)


## The first node below `root` with the role `role`.
static func part(root: Node, role: String) -> Node3D:
	for child in root.get_children():
		if child.get_meta("role", "") == role:
			return child
		var below := part(child, role)
		if below:
			return below
	return null


## A model of weapons/flamer.json (tools/flamer.py): new parts with the texture of the gun `like`.
func _kit(root: String, own: bool, skin: String) -> Node3D:
	if _kits.is_empty():
		for file: String in ["flamer", "katana", "chainsaw", "quiet"]:
			_kits.merge(JSON.parse_string(FileAccess.get_file_as_string("res://weapons/%s.json" % file)))
	if not _kits.has(root) or not _roots.has(_kits[root].like):
		return null
	var d: Dictionary = _kits[root]
	var from: Array = _roots[d.like]
	var glb: Glb = from[0]
	var skins: Array = glb.nodes[from[1]].children.filter(func(i: float) -> bool: return glb.nodes[int(i)].has("mesh"))
	var number := int(glb.doc.meshes[int(glb.nodes[int(skins[0])].mesh)].primitives[0].material)
	var out := Node3D.new()
	out.name = root
	for role: String in d.parts:
		var key := "%s|%s" % [root, role]
		if not _meshes.has(key):
			var part_: Dictionary = d.parts[role]
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = PackedFloat32Array(part_.p).to_byte_array().to_vector3_array()
			a[Mesh.ARRAY_NORMAL] = PackedFloat32Array(part_.n).to_byte_array().to_vector3_array()
			a[Mesh.ARRAY_TEX_UV] = PackedFloat32Array(part_.uv).to_byte_array().to_vector2_array()
			a[Mesh.ARRAY_INDEX] = PackedInt32Array(part_.i)
			_meshes[key] = ArrayMesh.new()
			_meshes[key].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
			_meshes[key].set_meta(&"points", [a[Mesh.ARRAY_VERTEX]])
		var shown := MeshInstance3D.new()
		shown.name = "%s_%s" % [root, role]
		shown.mesh = _meshes[key]
		shown.set_surface_override_material(0, _material(glb, from[2], number, own, d.parts[role].get("skin", skin)))
		shown.set_meta("role", role)
		_dress(shown, own)
		shown.visible = role not in ["blood", "run", "chain_b", "rope"]      # `Katana` and `Chainsaw` show them
		out.add_child(shown)
	for place: Dictionary in d.places:
		var at := Node3D.new()
		at.name = place.role
		at.set_meta("role", place.role)
		at.position = Vector3(place.at[0], place.at[1], place.at[2])
		out.add_child(at)
	return out


## A model by the name of its root node, at the origin.
func model(root: String, own := false, skin := "stock") -> Node3D:
	if not _roots.has(root):
		return _kit(root, own, skin)
	var at := _roots[root]
	var node := _node(at[0], at[2], at[1], own, skin)
	node.transform = Transform3D.IDENTITY
	return node


func _node(glb: Glb, title: String, index: int, own: bool, skin: String) -> Node3D:
	var d: Dictionary = glb.nodes[index]
	var node: Node3D
	if d.has("mesh"):
		var shown := MeshInstance3D.new()
		shown.mesh = _mesh(glb, title, int(d.mesh))
		var primitives: Array = glb.doc.meshes[int(d.mesh)].primitives
		for i in primitives.size():
			shown.set_surface_override_material(i, _material(glb, title, int(primitives[i].material), own, skin))
		_dress(shown, own)
		node = shown
	else:
		node = Node3D.new()
	node.name = d.name
	node.transform = glb.transform(d)
	for key: String in d.get("extras", {}):
		node.set_meta(key, d.extras[key])
	for child: float in d.get("children", []):
		node.add_child(_node(glb, title, int(child), own, skin))
	return node


func _dress(shown: GeometryInstance3D, own: bool) -> void:
	shown.layers = LAYER_OWN if own else LAYER_WORLD
	if own:
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the depth of the hands has its own scale: a box that the frustum tests would cut the gun at the near plane
		shown.extra_cull_margin = 4.0


func _mesh(glb: Glb, title: String, index: int) -> ArrayMesh:
	var key := "%s|%d" % [title, index]
	if _meshes.has(key):
		return _meshes[key]
	var mesh := ArrayMesh.new()
	for p: Dictionary in glb.doc.meshes[index].primitives:
		var a := glb.arrays(p)
		a[Mesh.ARRAY_COLOR] = null      # the map has all colours already
		if a[Mesh.ARRAY_TEX_UV] == null:      # one form of the vertices for all: another one is a render pipeline more
			var uv := PackedVector2Array()
			uv.resize(a[Mesh.ARRAY_VERTEX].size())
			a[Mesh.ARRAY_TEX_UV] = uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], _levels(glb, p))
	mesh.set_meta(&"from", [glb, index])
	_meshes[key] = mesh
	return mesh


## The vertices of the surface `s`, from the file in the memory. To ask the mesh is a question to the graphics card: the page waited 60 to 90 ms for
## it when a squad came.
static func points(mesh: Mesh, s: int) -> PackedVector3Array:
	if mesh.has_meta(&"points"):
		return mesh.get_meta(&"points")[s]
	if mesh.has_meta(&"from"):
		var from: Array = mesh.get_meta(&"from")
		return (from[0] as Glb).positions(from[0].doc.meshes[from[1]].primitives[s])
	return mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]


## The levels of detail that web/src/levels.js added.
func _levels(glb: Glb, p: Dictionary) -> Dictionary:
	var out := {}
	for level: Array in glb.doc.get("levels", {}).get(str(int(p.indices)), []):
		out[float(level[0])] = glb.indices({"indices": level[1]})
	return out


func _shader(own: bool, painted: bool) -> Shader:
	return shader("gun", "render_mode cull_disabled;\n", own, "#define PAINT\n" if painted else "")


## `<title>.gdshaderinc` as a shader, for the own hands or for the world.
func shader(title: String, modes: String, own: bool, defines := "") -> Shader:
	var code := "shader_type spatial;\n%s%s%s#include \"res://weapons/%s.gdshaderinc\"\n" % [modes, "#define FIRST_PERSON\n" if own else "", defines, title]
	if not _shaders.has(code):
		var made := Shader.new()
		made.code = code
		_shaders[code] = made
	return _shaders[code]


func _material(glb: Glb, title: String, index: int, own: bool, skin: String) -> ShaderMaterial:
	var key := "%s|%d|%s|%s" % [title, index, own, skin]
	if _materials.has(key):
		return _materials[key]
	var d: Dictionary = glb.doc.materials[index]
	var pbr: Dictionary = d.get("pbrMetallicRoughness", {})
	var m := ShaderMaterial.new()
	m.resource_name = d.get("name", "")
	m.shader = _shader(own, SKINS.has(skin))
	m.set_shader_parameter("texels", title != "gear")
	var c: Array = pbr.get("baseColorFactor", [1, 1, 1, 1])
	m.set_shader_parameter("albedo", Color(c[0], c[1], c[2], c[3]).linear_to_srgb())
	m.set_shader_parameter("rough", pbr.get("roughnessFactor", 1.0))
	m.set_shader_parameter("metal", pbr.get("metallicFactor", 1.0))
	if pbr.has("baseColorTexture"):
		m.set_shader_parameter("albedo_map", glb.texture(int(pbr.baseColorTexture.index)))
	if pbr.has("metallicRoughnessTexture"):
		m.set_shader_parameter("orm_map", glb.texture(int(pbr.metallicRoughnessTexture.index)))
	if d.has("normalTexture"):
		m.set_shader_parameter("normal_map", glb.texture(int(d.normalTexture.index)))
		m.set_shader_parameter("normal_scale", d.normalTexture.get("scale", 1.0))
	if d.has("emissiveFactor"):
		var e: Array = d.emissiveFactor
		m.set_shader_parameter("glow", Vector3(e[0], e[1], e[2]) * float(d.get("extensions", {}).get("KHR_materials_emissive_strength", {}).get("emissiveStrength", 1.0)))
		if d.has("emissiveTexture"):
			m.set_shader_parameter("glow_map", glb.texture(int(d.emissiveTexture.index)))
	if SKINS.has(skin):
		m.set_shader_parameter("finish", SKINS[skin][0])
		m.set_shader_parameter("gold", SKINS[skin][1])
	_materials[key] = m
	return m


## Gun `w` with the modules `mods`: {node, S}. S = the places of the gun in its own axes: x, y (the line of the sights
## along −z), eye (z of the eye), sway (rad), lens ({x, y, z, r} or {}), scope (the row of a magnifying sight or {}),
## muzzle (Node3D), beam (Node3D or null), side ("none", "laser", "light"), legs ({node, hinge, fold} or {}).
func fitted(w: int, mods: Array, own := false) -> Dictionary:
	var g: Dictionary = Arsenal.guns[w]
	var id: String = g.id
	var skin: String = Arsenal.mod(mods, Arsenal.SKIN).id
	var e := Arsenal.effective(w, mods)
	var gun := model("w_" + id, own, skin)
	if gun == null and g.has("as"):          # its file is still on the way
		gun = model("w_" + g.as, own, skin)
	if gun == null:
		return {}
	for role: String in Guns.HIDDEN:          # the clips show them
		var in_hand := part(gun, role)
		if in_hand:
			in_hand.visible = false
	var sight: String = Arsenal.mod(mods, Arsenal.SIGHT).id
	var muzzle_mod: String = Arsenal.mod(mods, Arsenal.MUZZLE).id
	var under: String = Arsenal.mod(mods, Arsenal.UNDER).id
	var side: String = Arsenal.mod(mods, Arsenal.SIDE).id
	var line := part(gun, "sight").position
	var s := {"x": line.x, "y": line.y, "eye": part(gun, "eye").position.z, "sway": float(g.sway), "lens": {}, "scope": e.scope,
		"muzzle": part(gun, "muzzle"), "beam": null, "side": side, "legs": {}}
	if mods[Arsenal.MAG]:
		_lengthen(gun, id)

	# the sight
	var built := part(gun, "scope")
	if built:
		built.visible = sight == g.get("def", {}).get("sight", "")
	if built and built.visible:
		var lens := part(gun, "lens")
		s.lens = {"x": lens.position.x, "y": lens.position.y, "z": _front(id, built, lens), "r": float(lens.get_meta("r"))}
	elif sight == "none":
		var front := part(gun, "sight_iron")
		var rear := part(gun, "eye_iron")
		if front and rear:
			s.x = front.position.x
			s.y = front.position.y
			s.eye = rear.position.z
	else:
		var handle := part(gun, "handle")
		if handle:
			handle.visible = false
		# the sight of a pistol moves with its slide, that of a belt-fed gun with its feed cover
		var seat := part(gun, "bolt" if Arsenal.is_pistol(w) else "cover")
		var base := part(gun, "mount_sight").position
		var m := _put("a_" + sight, base, seat if seat else gun, own, skin)
		if sight != "rmr":
			m.add_child(model("base_dovetail" if g.rail == "dovetail" else "base_rail", own, skin))
		var axis := part(m, "sight").position
		s.x = base.x + axis.x
		s.y = base.y + axis.y
		var lens := part(m, "lens")
		if lens:
			var r := float(lens.get_meta("r"))
			s.lens = {"x": base.x + lens.position.x, "y": base.y + lens.position.y, "z": base.z + lens.position.z, "r": r}
			s.eye = s.lens.z + float(e.scope.scope.relief)
			m.add_child(_glass(lens.position - Vector3(0, 0, 0.0008), r, own))
		else:
			var window := part(m, "window")
			m.add_child(_window(window, WINDOWS.find(sight), own))
			# the eye 17 cm behind the window; a pistol stays at the length of the arms
			if not Arsenal.is_pistol(w):
				s.eye = base.z + window.position.z + 0.17

	if muzzle_mod != "none":
		var m := _put(module_root(w, Arsenal.MUZZLE, mods[Arsenal.MUZZLE]), part(gun, "mount_muzzle").position, gun, own, skin)
		s.muzzle.position = m.position + part(m, "tip").position

	var legs := part(gun, "bipod")
	if under != "none":
		var m := _put("a_" + under, part(gun, "mount_under").position, gun, own, skin)
		if under == "bipod":
			legs = part(m, "legs")
	if legs:
		var h: Array = legs.get_meta("hinge")
		# the extras have the axes of Blender: +y forward, +z up
		s.legs = {"node": legs, "hinge": Vector3(h[0], h[2], -h[1]), "fold": deg_to_rad(legs.get_meta("fold"))}
		set_legs(s.legs, 0.0)

	if side != "none":
		var m := _put("a_" + side, part(gun, "mount_side").position, gun, own, skin)
		if Arsenal.is_pistol(w):
			m.rotation.z = PI / 2.0       # under the frame, not at the left side
		s.beam = part(m, "beam")
	return {"node": gun, "S": s}


## The model of value `v` of slot `s` on gun `w`; "" = it has none of its own.
func module_root(w: int, s: int, v: int) -> String:
	var id: String = Arsenal.mods[Arsenal.slots[s]][v].id
	if id == "none" or s not in [Arsenal.SIGHT, Arsenal.MUZZLE, Arsenal.UNDER, Arsenal.SIDE]:
		return ""
	if s == Arsenal.MUZZLE and id == "supp":
		var g: Dictionary = Arsenal.guns[w]
		id = "supp_pistol" if g.cls == "pistol" or g.id == "mp5" else "supp_heavy" if g.cls == "heavy" else "supp_rifle"
	return "a_" + id


## The legs of a bipod: 0 = folded along the barrel, 1 = open.
static func set_legs(legs: Dictionary, t: float) -> void:
	var turn := Basis(Vector3.RIGHT, legs.fold * (1.0 - t))
	legs.node.transform = Transform3D(turn, legs.hinge - turn * legs.hinge)


func _put(root: String, at: Vector3, parent: Node3D, own: bool, skin: String) -> Node3D:
	var m := model(root, own, skin)
	m.position = at
	parent.add_child(m)
	return m


## The extended magazine: the clips move a new node with the role, the mesh in it is longer.
func _lengthen(gun: Node3D, id: String) -> void:
	var old := part(gun, "mag") as MeshInstance3D
	if old == null:
		return
	var box := old.mesh.get_aabb()
	var belt := id == "pkp" or id == "m249"
	var tall := 1.2 if belt else 1.3
	var wide := 1.2 if belt else 1.0
	var parent := old.get_parent()
	var seat := Node3D.new()
	seat.name = "mag_ext"
	seat.set_meta("role", "mag")
	parent.remove_child(old)
	parent.add_child(seat)
	seat.add_child(old)
	old.remove_meta("role")
	old.scale = Vector3(wide, tall, 1.0)
	old.position = Vector3(box.get_center().x * (1.0 - wide), box.end.y * (1.0 - tall), 0.0)


## z of the picture of a scope: 0.5 mm before its eye glass, which bulges toward the eye.
func _front(id: String, scope: MeshInstance3D, lens: Node3D) -> float:
	if _lens_front.has(id):
		return _lens_front[id]
	var c := lens.position
	var out := c.z
	var r := 0.8 * float(lens.get_meta("r"))
	for v in points(scope.mesh, 0):
		if v.z + 0.0005 > out and v.z - c.z < 0.01 and Vector2(v.x - c.x, v.y - c.y).length() < r:
			out = v.z + 0.0005
	_lens_front[id] = out
	return out


## Dark glass for all who do not look through the scope.
func _glass(at: Vector3, r: float, own: bool) -> MeshInstance3D:
	var out := disc(r)
	out.position = at
	out.set_meta("window", true)
	var key := "glass|%s" % own
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = _shader(own, false)
		m.set_shader_parameter("albedo", Color(0.04, 0.08, 0.125))
		m.set_shader_parameter("rough", 0.12)
		m.set_shader_parameter("metal", 0.1)
		_materials[key] = m
	out.material_override = _materials[key]
	_dress(out, own)
	return out


func _window(window: Node3D, kind: int, own: bool) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(window.get_meta("w"), window.get_meta("h"))
	var out := MeshInstance3D.new()
	out.name = "window_glass"
	out.mesh = quad
	out.position = window.position
	out.set_meta("window", true)
	var key := "window|%d|%s" % [kind, own]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		m.shader = shader("sight_window", "render_mode unshaded, cull_disabled, depth_draw_never;\n", own)
		m.set_shader_parameter("kind", kind)
		m.render_priority = 3
		_materials[key] = m
	out.material_override = _materials[key]
	_dress(out, own)
	return out


## A round disc toward +z with the radius `r`; its uv is 0..1.
static func disc(r: float) -> MeshInstance3D:
	var at := PackedVector3Array([Vector3.ZERO])
	var uv := PackedVector2Array([Vector2(0.5, 0.5)])
	var normals := PackedVector3Array([Vector3.BACK])
	var index := PackedInt32Array()
	for i in 32:
		var way := Vector2.from_angle(TAU * i / 32.0)
		at.append(Vector3(way.x, way.y, 0.0) * r)
		uv.append(Vector2(0.5 + 0.5 * way.x, 0.5 - 0.5 * way.y))
		normals.append(Vector3.BACK)
		index.append_array([0, 1 + (i + 1) % 32, 1 + i])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = at
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var out := MeshInstance3D.new()
	out.mesh = mesh
	return out


## What a hand holds: "charge", "detonator", "f1", "rgd5", "rdg2", "flare" (the tube of the smoke grenade, thinner and red).
## field_kit.glb (blender/build_field_kit.py of kalkune-16): "claymore" (origin on the ground, the front to −z), "claymore_far" for more than 8 m,
## quiet.json: "bottle" (the fist at its neck) and "mpl50", the sapper shovel. "binoculars" (origin between the barrels, the objectives to −z; the part `eye` is between the eyecups).
func held(title: String, own := false) -> Node3D:
	var node := model({"charge": "c4", "detonator": "detonator"}.get(title, HELD.get(title, title)), own)
	if node and title == "flare":
		var tube := Node3D.new()
		node.scale = Vector3(0.6, 1.1, 0.6)
		tube.add_child(node)
		for part: MeshInstance3D in tube.find_children("*", "MeshInstance3D", true, false):
			for i in part.get_surface_override_material_count():
				part.set_surface_override_material(i, _red(part.get_surface_override_material(i)))
		return tube
	return node


func _red(m: ShaderMaterial) -> ShaderMaterial:
	if not _reds.has(m):
		_reds[m] = m.duplicate()
		_reds[m].set_shader_parameter("albedo", Color(0.8, 0.09, 0.07))
	return _reds[m]
