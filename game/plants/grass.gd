extends Node3D
## The lawns round the camera (grass.js of the old game): patches of 4 x 4 m with blades as geometry. Where grass grows comes from
## one small map, the ground seen from above (`_bake`), made again when the camera moved 12 m from its middle.
## The grass has no effect on the game: no collision, no shadow of its own.

const Falls := preload("res://plants/tree_fall.gd")
const BARE := 8                   ## circles without blades
const SPAN := 160.0                       ## m, the map; `TEXELS` of a side
const TEXELS := 512
const MOVE := 12.0
const RISE := 6.0                    ## m up or down until the map is drawn again: else the blades float after a flight or a fall
const PATCH := 4.0
const REACH: Array[float] = [6.0, 20.0, 48.0]
const RING := 13                          ## patches round the camera
const MOVED := 1.0                        ## m: a new list of patches
const TURNED := 0.985
const RAYS := 3                           ## heights that one physics step measures: a row of new patches in one step was a long frame
const AGAIN := 1000                       ## ms until it looks once more for the ground of a patch that has none
const DENSITY := {"k16_grass": 1.0, "k16_town_grass": 1.0, "k16_park_floor": 0.22, "k16_sands_turf": 0.45}
const LIFT_AO := Vector2(1.6, 1.15)
const BOX16 := [0.0, 0.0, 62.4, 11.8]
const YARDS: Array[String] = ["H7", "H9", "H11", "J2", "SHOP", "H10", "H12", "H17"]      ## mown, of the quarter

var enabled := true

var _world: World
var _map: SubViewport
var _eye_down: Camera3D
var _ground: ShaderMaterial
var _materials: Dictionary[String, Material] = {}
var _blades := ShaderMaterial.new()
var _levels: Array[MultiMesh] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _grounds: Dictionary[String, Node3D] = {}
var _cells: Array[Vector2i] = []
var _heights: Dictionary[Vector2i, float] = {}
var _ages: Dictionary[Vector2i, int] = {}      # the state of the ground when a height was measured
var _age := 0
var _none: Dictionary[Vector2i, int] = {}      # no ground there: when to look again (ms)
var _asks: Array[Vector2i] = []                # patches to measure, the farthest first
var _again := false                            # a height came that the list of the patches did not know
var _middle := Vector2.INF
var _base := 0.0                      # the height (m) round which the map was drawn: it holds only what is near it
var _dirty := true
var _bake_frames := 0
var _picture: Node                    # the module `environment`
var _drawn := false                   # one map was drawn with all its programs: from now on a new one needs one frame
var _eye := Vector3.INF
var _way := Vector3.ZERO
var _cars: Array = []
var _bare: Array[Vector3] = []


func setup(world: World, pack: Pack) -> void:
	_world = world
	_map = SubViewport.new()
	_map.own_world_3d = true
	_map.size = Vector2i(TEXELS, TEXELS)
	_map.use_hdr_2d = true
	_map.transparent_bg = true
	_map.gui_disable_input = true
	_map.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_eye_down = Camera3D.new()
	_eye_down.projection = Camera3D.PROJECTION_ORTHOGONAL
	_eye_down.size = SPAN
	_eye_down.near = 0.5
	_eye_down.far = 1000.0
	_eye_down.rotation.x = -PI / 2.0      # up in the picture is -z
	# the map is drawn in the next frames only: at its new place, not on the way to it. A SubViewport turns the
	# interpolation of its nodes on again
	_eye_down.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_map.add_child(_eye_down)
	add_child(_map)
	var environment := world.module(&"environment")
	_picture = environment
	if environment:
		environment.feed(_map)      # `baked` and the map of the same frame belong together
	_ground = ShaderMaterial.new()
	_ground.shader = load("res://plants/field.gdshader")
	_mown_yards()
	var block := ShaderMaterial.new()
	block.shader = load("res://plants/block.gdshader")
	_materials.block = block
	_blades.shader = load("res://plants/grass.gdshader")
	_blades.set_shader_parameter("field", _map.get_texture())
	_blades.set_shader_parameter("lift", LIFT_AO)
	var wide := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
	for level: Dictionary in pack.doc.grass:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pack.vec3(level.pos)
		a[Mesh.ARRAY_CUSTOM0] = pack.floats(level.a)
		a[Mesh.ARRAY_CUSTOM1] = pack.floats(level.b)
		a[Mesh.ARRAY_INDEX] = pack.ints(level.idx)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, wide << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | wide << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		mesh.surface_set_material(0, _blades)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = (2 * RING + 1) ** 2
		multi.visible_instance_count = 0
		multi.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.layers = 1 << 17
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_levels.append(multi)
		_nodes.append(node)
	for i in range(-RING, RING + 1):
		for k in range(-RING, RING + 1):
			if Vector2(maxi(absi(i) - 1, 0), maxi(absi(k) - 1, 0)).length() * PATCH < REACH[2]:
				_cells.append(Vector2i(i, k))
	_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	add_ground("site", world.site.lawn)
	for node in world.site.get_children():
		if node is MeshInstance3D and node.material_override and node.material_override.resource_name == "k16_grass":
			_blades.set_shader_parameter("soil", _mean(node.material_override))
			break


## A crater is there, the ground is whole again, or a tile came or went: the old heights hold until the new ones are measured.
func ground_changed() -> void:
	_age += 1
	_none.clear()
	_again = true


## The mean colour of a material of the site (linear).
func _mean(m: ShaderMaterial) -> Vector3:
	var tint: Color = Color(m.get_shader_parameter("albedo")).srgb_to_linear()
	var image: Image = (m.get_shader_parameter("albedo_map") as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	image.srgb_to_linear()
	image.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	var c := image.get_pixel(0, 0) * tint
	return Vector3(c.r, c.g, c.b)


## The mown yards: houses 16, 20, 18, 14, the water tower, and 8 places of the quarter. All other grass is tall.
func _mown_yards() -> void:
	var meta := _world.meta
	var bounds := func(rects: Array) -> Vector4:
		var out := Vector4(INF, INF, -INF, -INF)
		for r: Array in rects:
			out = Vector4(minf(out.x, r[0]), minf(out.y, r[1]), maxf(out.z, r[2]), maxf(out.w, r[3]))
		return out
	var own := Vector4(0, 0, 1, 0)
	var k20: Dictionary = meta.k20
	var at := PackedVector4Array([own, Vector4(k20.x, k20.z, cos(k20.yaw), sin(k20.yaw)), own, own, own])
	var box := PackedVector4Array([bounds.call([BOX16]), bounds.call([BOX16]), bounds.call(meta.k18.boxes), bounds.call(meta.k14.boxes), bounds.call([meta.wt.fence])])
	for p: Dictionary in _world.kv.parts:
		if YARDS.has(p.id) and at.size() < 14:
			at.append(Vector4(p.x, p.z, cos(p.yaw), sin(p.yaw)))
			box.append(bounds.call(p.rects))
	while at.size() < 14:
		at.append(own)
		box.append(Vector4(1e6, 1e6, 1e6, 1e6))
	_ground.set_shader_parameter("mown_at", at)
	_ground.set_shader_parameter("mown", box)


func _field(density: float, water: bool) -> Material:
	var key := "water" if water else str(density)
	if not _materials.has(key):
		var m: ShaderMaterial = _ground.duplicate()
		m.set_shader_parameter("density", density)
		m.set_shader_parameter("kind", 1 if water else 0)
		_materials[key] = m
	return _materials[key]


## `meshes`: [{faces, colors, material}, {faces, water: true}, {faces, block: true}], all in the game axes.
func add_ground(key: String, meshes: Array) -> void:
	remove_ground(key)
	var root := Node3D.new()
	for m: Dictionary in meshes:
		if m.faces.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = m.faces
		if m.has("colors") and m.colors.size() == m.faces.size():
			a[Mesh.ARRAY_COLOR] = m.colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = _materials.block if m.has("block") else _field(DENSITY.get(m.get("material", ""), 0.0), m.has("water"))
		root.add_child(node)
	_map.add_child(root)
	_grounds[key] = root
	_dirty = true
	ground_changed()


func remove_ground(key: String) -> void:
	if _grounds.has(key):
		_grounds[key].queue_free()
		_grounds.erase(key)
		_dirty = true
		ground_changed()


## The vehicles near the camera press the blades down (else they stand in the cabin): [[place, nose, kind], ...].
func set_vehicles(list: Array) -> void:
	_cars = list


## No blades in these circles: [Vector3(x, z, radius), ...]. The nearest 8 count.
func set_bare(list: Array[Vector3]) -> void:
	_bare = list
	_send_bare()


func _send_bare() -> void:
	var eye := Vector2(_eye.x, _eye.z)
	if _bare.size() > BARE and _eye.is_finite():
		_bare.sort_custom(func(a: Vector3, b: Vector3) -> bool: return eye.distance_squared_to(Vector2(a.x, a.y)) < eye.distance_squared_to(Vector2(b.x, b.y)))
	var rows := PackedVector3Array(_bare.slice(0, BARE))
	_blades.set_shader_parameter("bare_count", rows.size())
	rows.resize(BARE)
	_blades.set_shader_parameter("bare", rows)


func set_enabled(on: bool) -> void:
	enabled = on
	_eye = Vector3.INF
	for node in _nodes:
		node.visible = on


func set_ao(on: bool) -> void:
	_blades.set_shader_parameter("lift", LIFT_AO if on else Vector2.ONE)


func _bake(eye: Vector3) -> void:
	var texel := SPAN / TEXELS
	_middle = (Vector2(eye.x, eye.z) / texel).round() * texel
	var base := roundf(eye.y)
	_base = base
	for key in _materials:
		if key != "block":
			(_materials[key] as ShaderMaterial).set_shader_parameter("base_y", base)
	_eye_down.position = Vector3(_middle.x, base + 500.0, _middle.y)
	# UPDATE_ONCE works only the first time here
	_map.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_bake_frames = 2 if _drawn else 3      # the next `_process` is before its first frame
	_blades.set_shader_parameter("baked", Vector3(_middle.x, base, _middle.y))
	_dirty = false


## The height of the ground in the middle of a patch: only for the distance to it. `guess` = that of its neighbour, until its own is measured.
func _height(cell: Vector2i, guess: float) -> float:
	if _ages.get(cell, -1) != _age and Time.get_ticks_msec() >= _none.get(cell, 0):
		_asks.append(cell)
	return _heights.get(cell, guess)


func _measure(cell: Vector2i, eye: Vector3) -> void:
	var p := Vector3((cell.x + 0.5) * PATCH, 0, (cell.y + 0.5) * PATCH)
	var hit := _world.ray(Vector3(p.x, eye.y + 40.0, p.z), Vector3(p.x, eye.y - 40.0, p.z), Site.LAYER_WORLD)
	if hit.is_empty():
		_none[cell] = Time.get_ticks_msec() + AGAIN
		return
	if _heights.size() > 4000:
		_heights.clear()
		_ages.clear()
		_none.clear()
	if absf(_heights.get(cell, INF) - hit.position.y) > 0.5:
		_again = true
	_heights[cell] = hit.position.y
	_ages[cell] = _age


func _process(_delta: float) -> void:
	if _bake_frames > 0 and _picture and _picture.rests():
		_bake_frames = 2 if _drawn else 3      # nothing is drawn under the world map: from its end on
	elif _bake_frames > 0 and (_drawn or Shaders.waiting() == 0):      # a draw call without its program is left out: the map would stay empty
		_bake_frames -= 1
		if _bake_frames == 0:
			_map.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_drawn = true


func _physics_process(_delta: float) -> void:
	if not enabled or _levels.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var way := -camera.global_basis.z
	if _dirty or Vector2(eye.x, eye.z).distance_to(_middle) > MOVE or absf(eye.y - _base) > RISE:
		_bake(eye)
	var near: PackedVector4Array = []
	if _cars.size() > 4:                      # the nearest ones
		_cars.sort_custom(func(a: Array, b: Array) -> bool: return eye.distance_squared_to(a[0]) < eye.distance_squared_to(b[0]))
	for car: Array in _cars:
		if near.size() < 4 and eye.distance_to(car[0]) < REACH[2]:
			var nose := Vector2(car[1].x, car[1].z).normalized() * (0.6 if Falls.push_of(int(car[2])).half.y > 3.0 else 1.0)      # a shorter axis: a larger vehicle
			near.append(Vector4(car[0].x, car[0].z, nose.x, nose.y))
	while near.size() < 4:
		near.append(Vector4(1e6, 1e6, 1, 0))
	_blades.set_shader_parameter("pressed", near)
	for _n in mini(RAYS, _asks.size()):
		_measure(_asks.pop_back(), eye)
	if eye.distance_squared_to(_eye) > MOVED * MOVED or way.dot(_way) < TURNED or (_again and _asks.is_empty()):
		_again = false
		_eye = eye
		_way = way
		_place(eye, way, camera)
		if _bare.size() > BARE:
			_send_bare()


func _place(eye: Vector3, way: Vector3, camera: Camera3D) -> void:
	var size := get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(camera.fov) / 2.0) * Vector2(size.x / size.y, 1.0).length()) + 0.18
	var cell := Vector2i(floori(eye.x / PATCH), floori(eye.z / PATCH))
	var counts: Array[int] = [0, 0, 0]
	var guess := eye.y - 1.6
	_asks.clear()
	for c in _cells:
		var at := cell + c
		var x := at.x * PATCH
		var z := at.y * PATCH
		var plain := Vector2(maxf(maxf(x - eye.x, 0.0), eye.x - x - PATCH), maxf(maxf(z - eye.z, 0.0), eye.z - z - PATCH)).length()
		if plain >= REACH[2]:
			continue
		var y := _height(at, guess)
		guess = y
		var d := Vector2(plain, maxf(0.0, absf(eye.y - y) - 2.0)).length() - MOVED
		if d >= REACH[2]:
			continue
		var to := Vector3(x + 2.0 - eye.x, y - eye.y, z + 2.0 - eye.z)
		var far := to.length()
		if far > 5.0 and acos(clampf(to.dot(way) / far, -1.0, 1.0)) > half + asin(minf(1.0, 5.0 / far)):
			continue
		var level := 0 if d < REACH[0] else 1 if d < REACH[1] else 2
		_levels[level].set_instance_transform(counts[level], Transform3D(Basis(), Vector3(x, 0, z)))
		counts[level] += 1
	_asks.reverse()
	for i in 3:
		_levels[i].visible_instance_count = counts[i]
		_nodes[i].visible = counts[i] > 0
