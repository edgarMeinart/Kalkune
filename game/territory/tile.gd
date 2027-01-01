class_name TownTile
extends Node3D
## One loaded tile of the territory (256 m), or an interior: its meshes, parts, collision, height field. The work goes over
## several frames: `pause` waits when the time of a frame is used up.

const HF_N := 129
const LAYER_THINGS := 128
const LAYER_SHORE := 1024
## A part smaller than this (m) is not drawn beyond SMALL_FAR: it is less than 3 pixels there.
const SMALL := 1.3
const SMALL_FAR := 230.0

var key: String
var rect: Rect2                    ## x, z
var bounds: AABB
var doc: Dictionary
var trees: PackedFloat32Array
var reeds: PackedFloat32Array
var heights: PackedFloat32Array    ## the height field: HF_N × HF_N, rows along x
var parts: Array[MultiMesh] = []   ## by entry
var instances: Array[MultiMeshInstance3D] = []
var meshes: Array[MeshInstance3D] = []
var solid := false                 ## all bodies are there
var shown := false                 ## all that is drawn is there
var dead := false                  ## it goes away as soon as nobody works on it
var working := false
var simple := false                ## its detail or water file did not come: it asks again
var triangles := 0
var bodies: Array[StaticBody3D] = []
var grass: Array[Dictionary] = []  ## for the module `plants`: {material, faces, colors}, the waters {water, faces}

var _pack: Pack
var _cells: Array                  ## the bodies that are not built yet
var _left: Dictionary[Vector2i, int] = {}      ## square of 32 m -> its bodies that are missing
var _waits := 0
var _water: Dictionary = {}


static func rect_of(tiles: Dictionary, i: int, j: int) -> Rect2:
	return Rect2(tiles.x0 + tiles.size * i, tiles.z0 + tiles.size * j, tiles.size, tiles.size)


## The wait (ms) before the next try after `fails` faults: 5 s, 10 s, 20 s … 2 min, not the same for all players.
static func back_off(fails: int) -> float:
	return minf(5000.0 * pow(2.0, fails), 120000.0) * randf_range(0.8, 1.2)


func open(pack: Pack, title: String, area: Rect2, keep_grass := false) -> void:
	_pack = pack
	doc = pack.doc
	key = title
	name = "tile_%s" % title.replace(",", "_").replace("/", "_")
	rect = area
	simple = doc.get("missing") != null
	if doc.has("hf"):
		heights = pack.floats(doc.hf)
		trees = pack.floats(doc.trees)
		reeds = pack.floats(doc.reeds)
	_cells = doc.solids
	for c: Dictionary in _cells:
		var at := Vector2i(floori(c.x / 32.0), floori(c.z / 32.0))
		_left[at] = _left.get(at, 0) + 1
	if keep_grass:
		grass = _grass()
	if doc.get("water") != null:
		_water = {"start": pack.ints(doc.water.start), "of": pack.ints(doc.water.of), "tris": pack.floats(doc.water.tris)}


## It is not needed any more. A function that waits for the next frame goes on with it: that one frees it (`done`).
func discard() -> void:
	dead = true
	visible = false
	if not working:
		set_process(true)


func _ready() -> void:
	set_process(false)


## The nodes of a dead tile go a few in each frame: hundreds of bodies at once stop the picture.
func _process(_delta: float) -> void:
	var until := Time.get_ticks_usec() + 700
	while get_child_count() > 0:
		get_child(-1).free()
		if Time.get_ticks_usec() > until:
			return
	queue_free()


## The work of several frames is over; false = nobody needs the tile now.
func done() -> bool:
	working = false
	set_process(dead)
	return not dead


## Makes what is drawn, hidden until `reveal`. `part_mesh(name) -> Array[[layer, ArrayMesh]]`.
func draw(materials: Dictionary[StringName, ShaderMaterial], part_mesh: Callable, pause: Callable) -> void:
	visible = false
	for s: Dictionary in doc.surfaces:
		var node := MeshInstance3D.new()
		node.mesh = surface(_pack, s)
		node.set_meta("layer", s.layer)
		node.material_override = materials[StringName(s.layer)]
		node.layers = TownMaterials.seen(StringName(s.layer))
		if StringName(s.layer) in TownMaterials.NO_SHADOW:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		meshes.append(node)
		bounds = node.mesh.get_aabb() if meshes.size() == 1 else bounds.merge(node.mesh.get_aabb())
		triangles += int(s.k) / 3
		await pause.call("mesh")
		if dead:
			return
	for e: Dictionary in doc.get("entries", []):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		var list: Array = part_mesh.call(e.part)
		if list.is_empty():
			push_warning("territory: no part %s" % e.part)
			parts.append(multi)
			continue
		var rows := _pack.floats(e.rows)
		var lo := Vector3(e.box[0], e.box[1], e.box[2])
		var more: Array[MultiMesh] = []
		for k in list.size():
			var own := multi if k == 0 else MultiMesh.new()
			if k > 0:
				own.transform_format = MultiMesh.TRANSFORM_3D
				own.use_colors = true
				more.append(own)
			own.mesh = list[k][1]
			own.instance_count = int(e.n)
			own.buffer = rows
			var reach: float = own.mesh.get_aabb().get_longest_axis_size() * 1.5
			own.custom_aabb = AABB(lo, Vector3(e.box[3], e.box[4], e.box[5]) - lo).grow(reach + 0.5)
			var node := MultiMeshInstance3D.new()
			node.multimesh = own
			node.material_override = materials[list[k][0]]
			node.layers = TownMaterials.seen(list[k][0])
			if list[k][0] in TownMaterials.NO_SHADOW:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if own.mesh.get_aabb().get_longest_axis_size() < SMALL:
				node.set_meta("small", true)
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			instances.append(node)
			triangles += int(e.n) * own.mesh.get_meta("triangles")
		multi.set_meta("more", more)
		parts.append(multi)
		await pause.call("parts")
		if dead:
			return


func reveal() -> void:
	visible = true
	shown = true


## Shows the small parts only while the camera is near.
func levels(eye: Vector3) -> void:
	var near := distance(eye.x, eye.z) < SMALL_FAR
	for node in instances:
		if node.has_meta("small"):
			node.visible = near


func distance(x: float, z: float) -> float:
	return Vector2(maxf(rect.position.x - x, maxf(0.0, x - rect.end.x)), maxf(rect.position.y - z, maxf(0.0, z - rect.end.y))).length()


## A surface that the worker encoded, without a copy of its vertices in GDScript.
static func surface(pack: Pack, s: Dictionary) -> ArrayMesh:
	var lo := Vector3(s.box[0], s.box[1], s.box[2])
	var mesh := ArrayMesh.new()
	mesh.set("_surfaces", [{"primitive": Mesh.PRIMITIVE_TRIANGLES, "format": int(s.f), "vertex_data": pack.bytes(s.v), "vertex_count": int(s.n), "attribute_data": pack.bytes(s.a),
		"index_data": pack.bytes(s.i), "index_count": int(s.k), "aabb": AABB(lo, (Vector3(s.box[3], s.box[4], s.box[5]) - lo).max(Vector3.ONE * 0.001)), "uv_scale": Vector4()}])
	mesh.set_meta("triangles", int(s.k) / 3)
	return mesh


## The bodies of a tile wait in the queue of the territory, those of an interior come one after the other (`build_solid`).
func jobs(queue: TownSquares) -> void:
	for c: Dictionary in _cells:
		queue.add(c.x, c.z, [self, c])
	_waits = _cells.size()
	solid = _waits == 0
	_cells = []


func build_solid() -> void:
	if _cells.is_empty():
		solid = true
		return
	_waits = _cells.size()
	build(_cells.pop_back())


func build(c: Dictionary) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(_pack.vec3(c.faces))
	var node := CollisionShape3D.new()
	node.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_SHORE if c.shore else Site.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", _classes()[int(c.surface)])
	body.set_meta("tile", key)
	if int(c.ground) >= 0:
		body.set_meta("ground", int(c.ground))
	if c.cut:
		var lo := Vector3(c.box[0], c.box[1], c.box[2])
		body.set_meta("house_cut", AABB(lo, Vector3(c.box[3], c.box[4], c.box[5]) - lo))
	body.add_child(node)
	add_child(body)
	bodies.append(body)
	var at := Vector2i(floori(c.x / 32.0), floori(c.z / 32.0))
	_left[at] -= 1
	if _left[at] == 0:
		_left.erase(at)
	_waits -= 1
	if _waits == 0:
		solid = true
		_pack = null


## The collision round the point is there.
func solid_at(x: float, z: float) -> bool:
	if solid:
		return true
	var at := Vector2i(floori(x / 32.0), floori(z / 32.0))
	for i in range(-1, 2):
		for k in range(-1, 2):
			if _left.has(at + Vector2i(i, k)):
				return false
	return true


## The collision of what stands in `area` is there. What stands over the border of the tile is in the squares at its edge (solid.js).
func solid_in(area: Rect2) -> bool:
	if solid:
		return true
	var lo := TownSquares.square(clampf(area.position.x, rect.position.x, rect.end.x - 0.1), clampf(area.position.y, rect.position.y, rect.end.y - 0.1))
	var hi := TownSquares.square(clampf(area.end.x, rect.position.x, rect.end.x - 0.1), clampf(area.end.y, rect.position.y, rect.end.y - 0.1))
	for i in range(lo.x, hi.x + 1):
		for k in range(lo.y, hi.y + 1):
			if _left.has(Vector2i(i, k)):
				return false
	return true


static func _classes() -> Array[String]:
	return ["plaster", "brick", "wood", "metal", "tile", "soft", "asphalt", "grass"]


## The height of the ground, NAN where the tile has none (the site).
func height(x: float, z: float) -> float:
	var fx := clampf((x - rect.position.x) / 2.0, 0.0, HF_N - 1.000001)
	var fz := clampf((z - rect.position.y) / 2.0, 0.0, HF_N - 1.000001)
	var i := int(fx)
	var k := int(fz)
	var a := k * HF_N + i
	var near := lerpf(heights[a], heights[a + 1], fx - i)
	return lerpf(near, lerpf(heights[a + HF_N], heights[a + HF_N + 1], fx - i), fz - k)


## The height of the surface of a water with a real bed over the point, else -INF.
func water_level(x: float, z: float) -> float:
	if _water.is_empty():
		return -INF
	var cell := clampi(floori((x - rect.position.x) / 4.0), 0, 63) * 64 + clampi(floori((z - rect.position.y) / 4.0), 0, 63)
	var tris: PackedFloat32Array = _water.tris
	for q in range(_water.start[cell], _water.start[cell + 1]):
		var t: int = _water.of[q] * 9
		var d := (tris[t + 5] - tris[t + 8]) * (tris[t] - tris[t + 6]) + (tris[t + 6] - tris[t + 3]) * (tris[t + 2] - tris[t + 8])
		if absf(d) < 1e-9:
			continue
		var u := ((tris[t + 5] - tris[t + 8]) * (x - tris[t + 6]) + (tris[t + 6] - tris[t + 3]) * (z - tris[t + 8])) / d
		var v := ((tris[t + 8] - tris[t + 2]) * (x - tris[t + 6]) + (tris[t] - tris[t + 6]) * (z - tris[t + 8])) / d
		if u > -1e-6 and v > -1e-6 and u + v < 1.000001:
			return u * tris[t + 1] + v * tris[t + 4] + (1.0 - u - v) * tris[t + 7]
	return -INF


func has_water() -> bool:
	return not _water.is_empty()


func _grass() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in doc.get("grass", []):
		if g.material:
			var entry := {"material": g.material, "faces": _pack.vec3(g.faces)}
			if g.has("colors"):
				entry.colors = _pack.colors(g.colors)
			out.append(entry)
		else:
			out.append({"water": true, "faces": _pack.vec3(g.faces)})
	return out
