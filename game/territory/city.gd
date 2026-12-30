class_name TownCity
extends Node3D
## The city on the other bank of the Daugava (city.js of the old game): 6000 houses, the churches, the two bridges, 46,000
## trees, the lights. It stands 0.3 to 9 km away and the camera of the game sees 1200 m: what is nearer is a part of the
## world, the rest is a picture of a second camera behind the world. At the river a third one makes the picture for the water:
## the whole city from the place of the eye under the water, at half the size. Farther away the water takes the second one.

const NEAR := 900.0
const FAR := 9000.0
const MIRROR_NEAR := 15.0
const MIRROR_M := 700.0               ## m from the middle of the river
const LAYER := 1 << 25                ## not in the mask of a usual camera: only the second one sees what is farther
const HAZE_CLEAR := 9000.0            ## m to 1/e in the clear weather
const MIN_VISIBLE := 0.02
const CROWN := 40.0                   ## m: a tree or a lamp is not wider

var meta: Dictionary
var enabled := true
var behind := false                  ## walls hide all of it (core/occlusion.gd)
var _view := SubViewport.new()
var _eye := Camera3D.new()
var _mirror := SubViewport.new()
var _eye_under := Camera3D.new()
var _materials: Array[ShaderMaterial] = []
var _quad: MeshInstance3D
var _water: MeshInstance3D
var box: AABB
var _shaders: Dictionary[String, Shader] = {}
var _code := FileAccess.get_file_as_string("res://territory/city.gdshaderinc")
var _lamps: Array[ShaderMaterial] = []
var _beacons: Array[ShaderMaterial] = []
var _parts: Array[Array] = []        ## [node, its squares on the map (city.js) if the camera of the game draws it, 1 = lamps, 2 = beacons]
var _rings: Array[PackedVector2Array] = []
var _looked := Vector3.INF
var _lit := -1                       ## 1 = the lamps burn, 2 = the beacons
var _far := 0.0                      ## m that the camera of the game reached then


func build(pack: Pack, pause: Callable) -> void:
	meta = pack.doc
	name = "city"
	visible = false
	box = AABB(Vector3(meta.box[0], -40, meta.box[1]), Vector3(meta.box[2] - meta.box[0], 260, meta.box[3] - meta.box[1]))
	var ground := Image.new()
	ground.load_webp_from_buffer(pack.bytes(meta.ground))
	ground.generate_mipmaps()
	var map := ImageTexture.create_from_image(ground)
	for far: bool in [false, true]:
		var made: Dictionary[String, ShaderMaterial] = {}
		for layer: String in ["house", "ground", "tree", "lamp", "beacon"]:
			made[layer] = _material("lamp" if layer == "beacon" else layer, "blend_add, depth_draw_never, unshaded, fog_disabled, cull_disabled" if layer in ["lamp", "beacon"] else "unshaded, fog_disabled" + (", cull_disabled" if layer == "tree" else ""))
			made[layer].set_shader_parameter("exposure", 0.5 if far else 1.0)
		made.ground.set_shader_parameter("map", map)
		made.ground.set_shader_parameter("water", meta.water)
		made.beacon.set_shader_parameter("color", Vector3(3.4, 0.16, 0.08))
		_lamps.append(made.lamp)
		_beacons.append(made.beacon)
		var layers := LAYER if far else 1
		for s: Dictionary in meta.surfaces:
			var node := MeshInstance3D.new()
			node.mesh = TownTile.surface(pack, s) if not far else (get_node("near_%d" % meta.surfaces.find(s)) as MeshInstance3D).mesh
			node.name = "%s_%d" % ["far" if far else "near", meta.surfaces.find(s)]
			node.material_override = made[s.layer]
			_put(node, layers)
			if not far and s.layer == "ground":
				_parts.append([node, meta.ground_at, 0])
			await pause.call()
		for kind: String in ["trees", "lamps", "beacons"]:
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = QuadMesh.new()
			multi.instance_count = int(meta[kind].n)
			multi.buffer = pack.floats(meta[kind].rows)
			multi.custom_aabb = box
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			node.material_override = made[{"trees": "tree", "lamps": "lamp", "beacons": "beacon"}[kind]]
			_put(node, layers)
			_parts.append([node, [] if far else meta[kind].at, ["trees", "lamps", "beacons"].find(kind)])
			await pause.call()
	_view.name = "Picture"
	_view.msaa_3d = Viewport.MSAA_4X
	_mirror.name = "Mirror"
	_open(_view, _eye, NEAR)
	_open(_mirror, _eye_under, MIRROR_NEAR)
	_quad = MeshInstance3D.new()
	_quad.mesh = QuadMesh.new()
	_quad.material_override = _material("picture", "blend_premul_alpha, depth_draw_never, unshaded, fog_disabled, cull_disabled")
	_quad.material_override.render_priority = -120
	_quad.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	_put(_quad, 1)
	_water = MeshInstance3D.new()
	_water.mesh = _sheet()
	_water.position.y = meta.water
	_water.material_override = _material("water", "blend_mix, depth_draw_never, unshaded, fog_disabled, cull_disabled")
	_water.material_override.render_priority = 1
	_put(_water, 1)


## Draws the whole city once into each of its two pictures, before anybody plays: the first look at it, and the first look at the river, stopped the
## game for 0.1 s. The world does not show it: `size` = the pixels of the picture.
func prepare(size: Vector2i, frame: Signal) -> void:
	var middle := box.get_center()
	visible = true
	_quad.visible = false
	_water.visible = false
	for i in _parts.size():
		_parts[i][0].visible = true
	for pair: Array in [[_view, _eye, size], [_mirror, _eye_under, (size + Vector2i.ONE) / 2]]:
		pair[0].size = pair[2]
		pair[1].fov = 100.0
		pair[1].global_transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), middle + Vector3.UP * minf(FAR * 0.9, box.size.length() * 0.45))
		pair[0].render_target_update_mode = SubViewport.UPDATE_ONCE
		await frame
		await frame
	_quad.visible = true
	visible = false
	_looked = Vector3.INF


## What the picture of the game itself shows of the city when he is near: its ground, the water of the river.
func of_the_world() -> Array[Material]:
	var near: Array[Material] = [_water.material_override]
	for part in _parts:
		var m: Material = part[0].material_override
		if part[2] == 0 and part[1] and m not in near:
			near.append(m)
	return near


func _open(view: SubViewport, eye: Camera3D, near: float) -> void:
	view.transparent_bg = true
	view.positional_shadow_atlas_size = 0
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.size = Vector2i(16, 16)
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # it copies the camera of the game each frame
	eye.near = near
	eye.far = FAR
	eye.cull_mask = LAYER
	eye.environment = Environment.new()      # no sky, no tone mapping: the world does it
	view.add_child(eye)
	add_child(view)


func _put(node: GeometryInstance3D, layers: int) -> void:
	node.layers = layers
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _material(layer: String, modes: String) -> ShaderMaterial:
	if not _shaders.has(layer):
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode %s;\n#define LAYER_%s\n%s" % [modes, layer.to_upper(), _code]
		_shaders[layer] = shader
	var out := ShaderMaterial.new()
	out.shader = _shaders[layer]
	_materials.append(out)
	return out


## The sheet of the water from its rings.
func _sheet() -> ArrayMesh:
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for ring: Array in meta.rings:
		var flat := PackedVector2Array()
		for k in range(0, ring.size(), 2):
			flat.append(Vector2(ring[k], ring[k + 1]))
		_rings.append(flat)
		var first := points.size()
		for p in flat:
			points.append(Vector3(p.x, 0, p.y))
		for i in Geometry2D.triangulate_polygon(flat):
			index.append(first + i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


## `fog` = the density of the fog of the weather; `size` = the pixels of the picture.
func update(camera: Camera3D, hour: float, day: float, night: float, fog: float, size: Vector2i) -> void:
	var at := camera.global_position
	var haze := HAZE_CLEAR * pow(0.0016 / maxf(fog, 1e-5), 1.2)
	var seen := exp(-maxf(200.0, at.distance_to(at.clamp(box.position, box.end))) / haze)
	visible = enabled and not behind and seen >= MIN_VISIBLE and _in_view(camera)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	var mirrors := visible and _at_river(at)
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if mirrors else SubViewport.UPDATE_DISABLED
	if not visible:
		return
	if _view.size != size:
		_view.size = size
	if mirrors:
		if _mirror.size != (size + Vector2i.ONE) / 2:
			_mirror.size = (size + Vector2i.ONE) / 2
		_eye_under.global_transform = under(camera.global_transform, meta.water)
		_eye_under.fov = camera.fov
	_eye.global_transform = camera.global_transform
	_eye.fov = camera.fov
	for m in _materials:
		m.set_shader_parameter("town_time", Vector3(hour, day, night))
		m.set_shader_parameter("haze", haze)
	var on := night if hour >= 16.6667 or hour < 7.3333 else 0.0
	for m in _lamps:
		m.set_shader_parameter("on", on)
	for m in _beacons:
		m.set_shader_parameter("on", night)
	_choose(camera, on, night)
	var f := 1.0 / tan(deg_to_rad(camera.fov) / 2.0)
	var project := Projection(Vector4(f * size.y / size.x, 0, 0, 0), Vector4(0, f, 0, 0), Vector4(0, 0, -1, -1), Vector4(0, 0, -1, 0))
	for node in [_quad, _water]:
		var under_water: bool = mirrors and node == _water
		node.material_override.set_shader_parameter("picture", (_mirror if under_water else _view).get_texture())
		node.material_override.set_shader_parameter("picture_view", project * Projection((_eye_under if under_water else camera).global_transform.affine_inverse()))
		node.material_override.set_shader_parameter("picture_on", 1.0)


## Hides what draws nothing, for each is a render pipeline (docs/modules.md, "Rules of the shaders"): lights that are off, and near things
## that are all behind the far plane. The engine knows only one box for all of them.
func _choose(camera: Camera3D, lamps: float, beacons: float) -> void:
	var at := camera.global_position
	var lit := int(lamps > 0.0) | 2 * int(beacons > 0.0)      # not how much: at dusk that changes in each frame
	if at.distance_squared_to(_looked) < 100.0 and lit == _lit and camera.far == _far:
		return
	_looked = at
	_lit = lit
	_far = camera.far
	for part in _parts:
		part[0].visible = (part[2] == 0 or lit & part[2]) and (part[1].is_empty() or _reaches(at, part[1], camera.far + CROWN))
	_water.visible = _water_near(at, camera.far * 1.01)      # it is drawn a little nearer than it is


## The place `at` stands over the sheet of the water or nearer to it than `far`.
func _water_near(at: Vector3, far: float) -> bool:
	var p := Vector2(at.x, at.z)
	for ring in _rings:
		if Geometry2D.is_point_in_polygon(p, ring):
			return true
		for i in ring.size():
			if Geometry2D.get_closest_point_to_segment(p, ring[i], ring[(i + 1) % ring.size()]).distance_squared_to(p) < far * far:
				return true
	return false


func _reaches(at: Vector3, squares: Array, far: float) -> bool:
	var side := float(meta.square)
	for i in range(0, squares.size(), 2):
		var x := at.x - clampf(at.x, squares[i], squares[i] + side)
		var z := at.z - clampf(at.z, squares[i + 1], squares[i + 1] + side)
		if x * x + z * z < far * far:
			return true
	return false


## The eye that sees through the water at height `level` what `eye` sees in the water. Its picture is upside down, not left to right.
static func under(eye: Transform3D, level: float) -> Transform3D:
	var flip := Vector3(1, -1, 1)
	return Transform3D(Basis(eye.basis.x * flip, -eye.basis.y * flip, eye.basis.z * flip), Vector3(eye.origin.x, 2.0 * level - eye.origin.y, eye.origin.z))


func _at_river(at: Vector3) -> bool:
	var p := Vector2(at.x, at.z)
	for i in meta.river.size() - 1:
		var a := Vector2(meta.river[i][0], meta.river[i][1])
		var b := Vector2(meta.river[i + 1][0], meta.river[i + 1][1])
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_squared_to(p) < MIRROR_M * MIRROR_M:
			return true
	return false


## The box of the city is in the view (farther than the far plane of the game too).
func _in_view(camera: Camera3D) -> bool:
	if box.grow(300.0).has_point(camera.global_position):
		return true
	var back := camera.global_transform.affine_inverse()
	var size := camera.get_viewport().get_visible_rect().size
	var ty := tan(deg_to_rad(camera.fov) / 2.0)
	var tx := ty * size.x / size.y
	var out := [0, 0, 0, 0, 0]
	for i in 8:
		var p := back * box.get_endpoint(i)
		out[0] += int(p.z > 0.0)
		out[1] += int(p.x < p.z * tx)
		out[2] += int(p.x > -p.z * tx)
		out[3] += int(p.y < p.z * ty)
		out[4] += int(p.y > -p.z * ty)
	return not out.has(8)
