class_name TownHouses
extends Node3D
## The detailed houses of the territory (detail.js of the old game): rooms with a lamp and a switch, doors, panes, holes, and
## interiors that load near the camera.
##
## Numbers of the server: house id × 1024 + part; the part is the place in the rooms (its lamp and its switch), the panes
## or the doors of the house. The maps below also hold what players changed in houses that are not loaded.
##
## Light: each room has one lamp. Two texels for each room hold it, and the surfaces of the inside read the light of their
## own room there: it does not go through walls. The board behind a window glows from the same texels, so the outside and
## the inside agree. The nearest lamps are real lights too; their part of the texel light fades out.

const LOAD_R := 45.0
const UNLOAD_R := 65.0
const INFLIGHT := 2
const PANES_R := 60.0
const NEXT_TO := Vector3(2, 0, 2)      ## m: what stands so near can stop the player in his next steps
const PANES_NOW := 10.0      ## m: so near a house does not wait for its turn
const DOOR_FAR := 60.0
const LAMP_FAR := 40.0
const HOLE_FAR := 150.0
const HOLE_MAX := 32
const HOLE_PAD := 80.0            ## m: a house stands so far over the border of its tile at most
const HIT_R: Array[float] = [0.3, 0.02]      ## m round the middle of a hole: what is beside the place that was hit, and what was hit
const SLAB_CUT := 0.35            ## a floor is cut only so far inside the sphere
const REACH := 14.0               ## m: a real light
const REAL := 1                   ## with a shadow: without one its light goes through the walls. The other lamps shine in the shader
const FADE_S := 0.35
const BOUNCE := 0.35
const SKY_MIN := 0.16             ## a hall without a window is dark by day, but the player still finds its doors
const SWITCH_R := 0.12
const SWITCH_FAR := 1.6
const KEY_TILT := 0.122
const TURN := 2.6
const LAYER_PANES := 4
## The lamps (LAMP_KINDS of lights.js): `at` = the light under the fixture, `hit` = the radius for a bullet.
const LAMPS: Dictionary[String, Dictionary] = {
	"chandelier": {"color": 0xffb469, "power": 6.0, "glow": 2.2, "at": Vector3(0, -0.25, 0), "hit": 0.30},
	"abazhur": {"color": 0xff9a4d, "power": 3.4, "glow": 1.6, "at": Vector3(0, -0.47, 0), "hit": 0.24},
	"plafond": {"color": 0xffc98a, "power": 3.2, "glow": 2.0, "at": Vector3(0, -0.10, 0), "hit": 0.15},
	"bulb_ceiling": {"color": 0xffb469, "power": 2.6, "glow": 5.0, "at": Vector3(0, -0.38, 0), "hit": 0.07, "bulb": true},
	"bulb_wall": {"color": 0xffb469, "power": 2.6, "glow": 5.0, "at": Vector3(0, 0.075, 0.10), "hit": 0.07, "bulb": true},
	"fluor_wood": {"color": 0xffc266, "power": 5.0, "glow": 1.8, "at": Vector3(0, -0.13, 0), "hit": 0.405},
	"fluor_flat": {"color": 0xf2f3d6, "power": 5.5, "glow": 2.0, "at": Vector3(0, -0.09, 0), "hit": 0.405},
	"bulkhead": {"color": 0xffc98a, "power": 2.4, "glow": 2.5, "at": Vector3(0, -0.06, 0), "hit": 0.11},
	"bell": {"color": 0xffd6a0, "power": 24.0, "glow": 5.0, "at": Vector3(0, -0.38, 0), "hit": 0.10, "bulb": true, "model": "bulb_ceiling"},
}

class Room:
	var house: House
	var number: int               ## in the texture
	var key: int                  ## of the server
	var title: String
	var stair: bool
	var chunk: int
	var kind: String              ## of the lamp
	var def: Dictionary
	var at: Vector3               ## the fixture
	var fixture: bool
	var light: Vector3
	var color: Color              ## linear
	var sky: float
	var y: float
	var height: float
	var rect: Rect2
	var has_rect: bool
	var bounce: float
	var switch_at: Vector3
	var switch_turn := 0.0
	var has_switch: bool
	var shown := false
	var on := false
	var lit := false
	var real := 0.0               ## the part of its light that a Light3D gives
	var next := -INF              ## the game hour of the next change
	var seen := 0.0

class Door:
	var house: House
	var key: int
	var chunk: int
	var outside: bool
	var style: String
	var hinge: Vector3
	var yaw: float
	var size: Vector3             ## width, height, thickness
	var open_angle: float
	var tint: Color
	var room: int
	var angle := 0.0
	var target := 0.0
	var broken := false
	var pieces: Array[Transform3D] = []      ## it is drawn in pieces, or as one leaf that left its frame (zombies/door_view.gd)
	var body: StaticBody3D

	func pose() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, yaw + angle), hinge)

	## It breaks to pieces: the styles of `TORN` in web/src/territory/parts.js.
	func tears() -> bool:
		return style in ["inner", "padded", "board", "panel"]

	## The blows of the dead that it stands, as in web/src/doorKinds.js.
	func blows() -> int:
		return 7 if style == "metal" or style == "gate" else 6 if outside else 5 if style == "padded" else 4

class Interior:
	var house: House
	var number: int
	var box: AABB
	var tile: TownTile = null
	var asked := false
	var fails := 0
	var again := 0.0
	var ready := false            ## its collision is there: a player can go in

class House:
	var id: int
	var key: String               ## of its tile
	var kind: String
	var room_base: int
	var pane_base: int
	var y0: float
	var eaves: float
	var box: AABB
	var rect: Array[float]        ## middle x, z, turn, width, length
	var roofs: Array[Array] = []  ## the rectangles under its roofs: [middle x, z, turn, width, length, eaves]; more than one: a house round a court
	var rooms: Array[Room] = []
	var interiors: Array[Interior] = []
	var panes: PackedFloat32Array ## middle (3), axis x, z, width, height, room
	var pane_body: StaticBody3D = null
	var doors: Vector2i           ## the first row of its doors in the tile, their number

	func local(x: float, z: float) -> Vector2:
		var d := Vector2(x - rect[0], z - rect[1])
		return Vector2(d.x * cos(rect[2]) - d.y * sin(rect[2]), d.x * sin(rect[2]) + d.y * cos(rect[2]))

	func holds(x: float, z: float) -> bool:
		return roofs.any(func(r: Array) -> bool: return _off(r, x, z) <= 0.0)

	## m from the point to the rectangle `r`, below 0 inside.
	static func _off(r: Array, x: float, z: float) -> float:
		var p := Vector2(x - r[0], z - r[1]).rotated(r[2]).abs() - Vector2(r[3], r[4]) / 2.0
		return maxf(p.x, p.y) if p.x < 0.0 or p.y < 0.0 else p.length()

signal door_used(key: int, angle: float)
signal switch_used(key: int, on: bool)
signal host_is_back                                    ## an interior came after a fault
signal cut_done                                        ## the walls of a tile have their new holes

var houses: Dictionary[int, House] = {}
var doors: Dictionary[int, Door] = {}
var holes: Array[Vector4] = []       ## the oldest first, as the server has them
var _hole_reaches: Dictionary[Vector4, bool] = {}   ## a blast at a placeholder house or in a field cuts nothing here
var door_state: Dictionary[int, float] = {}
var broken_doors: Dictionary[int, bool] = {}       ## the dead broke them: the frame is empty
var switch_state: Dictionary[int, Array] = {}      ## key -> [on, game hour]
var broken_panes: Dictionary[int, bool] = {}
var broken_lamps: Dictionary[int, bool] = {}
var circuits: Object                ## the module `lamps`: it knows what an electrician switched

var _world: World
var _files: TownFiles
var _materials: TownMaterials
var _meta: Dictionary[int, Dictionary]
var _pause: Callable
var _rect_of: Dictionary[String, Rect2] = {}      ## the ground that the houses of a tile stand on, for `_houses_on`
var _of_tile: Dictionary[String, Array] = {}
var _pools: Dictionary[String, Array] = {}         ## style of a leaf -> its MultiMeshes
var _fixtures: Dictionary[String, Array] = {}      ## kind of a lamp, "switch" -> [[part, MultiMesh, place in the fixture], …]
var _moving: Array[Door] = []
var _lights: Array[OmniLight3D] = []
var _light_of: Array[Room] = []
var _asked := 0
var _rooms_dirty := false
var _panes_dirty := false
var _fixtures_dirty := false
var _glazing: Array[House] = []      # their panes become solid, the nearest first, one house in a frame
var _doors_dirty := false
var _timers: Dictionary[StringName, float] = {}
var _queue: Array[Room] = []
var _uncut: Array[StaticBody3D] = []               ## the bodies that wait for their new holes
var _cutting := false                               ## one of them is with the worker


## `parts`: name -> [[layer, mesh], …]; `meta`: house id -> its row of town_meta.json.
func setup(world: World, files: TownFiles, materials: TownMaterials, parts: Dictionary[String, Array], meta: Dictionary[int, Dictionary], fixtures: Glb, pause: Callable) -> void:
	_world = world
	_files = files
	_materials = materials
	_meta = meta
	_pause = pause
	files.arrived.connect(_arrived)
	var leaf := materials.variant(&"inside")
	leaf.set_shader_parameter("leaf", true)
	for title in parts:
		if not (title.begins_with("leaf_") or title.begins_with("piece_")):
			continue
		var list: Array = []
		for part: Array in parts[title]:
			list.append(_pool(part[1], leaf if part[0] == &"inside" else materials.made[part[0]], true))
		_pools[title.trim_prefix("leaf_")] = list
	if fixtures:
		_make_fixtures(fixtures)
	for i in REAL:
		var light := OmniLight3D.new()
		light.omni_range = 9.0
		light.omni_attenuation = 2.0
		light.shadow_enabled = true
		light.add_to_group(Shaders.SHADOWS)
		light.light_specular = 1.0      # light.gdshaderinc tells by it which light has a shadow
		light.light_cull_mask &= ~Site.SEEN_OUTSIDE
		light.visible = false
		add_child(light)
		_lights.append(light)
		_light_of.append(null)


func _pool(mesh: Mesh, material: Material, cast: bool) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.custom_aabb = AABB(Vector3.ONE * -8000.0, Vector3.ONE * 16000.0)
	if not cast:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multi


## The models of the lamps and the switch (lights.glb): body, glass, key, and the glass that glows, lit and dark.
func _make_fixtures(glb: Glb) -> void:
	for kind: String in LAMPS.keys() + ["switch"]:
		var root := "l_%s" % (LAMPS[kind].get("model", kind) if LAMPS.has(kind) else kind)
		for n: Dictionary in glb.nodes:
			if n.get("name", "") != root:
				continue
			var list: Array = []
			for c: int in n.get("children", []):
				var node: Dictionary = glb.nodes[c]
				if not node.has("mesh"):
					continue
				var part: String = String(node.name).trim_prefix(root + "_")
				for state: String in (["on", "off"] if part == "glow" else [""]):
					var glow: float = LAMPS[kind].glow if state == "on" else 0.0
					list.append([part + state, _pool(glb.mesh(int(node.mesh)), _materials.fixture(glb.mesh(int(node.mesh)).surface_get_material(0), glow), false), glb.transform(node)])
			_fixtures[kind] = list


func hour() -> float:
	return _world.module(&"territory").clock()


# ---------------------------------------------------------------- the houses of the loaded tiles

## The houses of a tile are here.
func holds(key: String) -> bool:
	return not _of_tile.get(key, []).is_empty()


## The houses of a tile as `add` takes them, with pauses: nothing of the game knows them yet.
func prepare(doc: Dictionary, pack: Pack) -> Array[House]:
	var h: Dictionary = doc.houses
	var words: Array = h.words
	var list := pack.floats(h.list)
	var rooms := pack.floats(h.rooms)
	var panes := pack.floats(h.panes)
	var chunks := pack.floats(h.chunks)
	var roofs := pack.floats(h.roofs) if h.has("roofs") else PackedFloat32Array()
	var made: Array[House] = []
	for o in range(0, list.size(), 24):
		var house := House.new()
		house.id = int(list[o])
		house.room_base = int(list[o + 1])
		house.pane_base = int(list[o + 2])
		house.kind = words[int(list[o + 3])]
		house.y0 = list[o + 4]
		house.eaves = list[o + 5]
		house.box = AABB(Vector3(list[o + 7], house.y0 - 1.0, list[o + 8]), Vector3(list[o + 9] - list[o + 7], list[o + 6] + 0.5 - house.y0 + 1.0, list[o + 10] - list[o + 8]))
		house.rect = [list[o + 11], list[o + 12], list[o + 13], list[o + 14], list[o + 15]]
		for k in range(0, roofs.size(), 7):
			if int(roofs[k]) == house.id:
				house.roofs.append(Array(roofs.slice(k + 1, k + 7)))
		if house.roofs.is_empty():
			house.roofs.append(house.rect + [house.eaves])
		for k in int(list[o + 17]):
			house.rooms.append(_room(house, k, rooms, (int(list[o + 16]) + k) * 21, words))
		house.panes = panes.slice(int(list[o + 18]) * 8, (int(list[o + 18]) + int(list[o + 19])) * 8)
		for k in int(list[o + 23]):
			var c := (int(list[o + 22]) + k) * 7
			var part := Interior.new()
			part.house = house
			part.number = int(chunks[c])
			part.box = AABB(Vector3(chunks[c + 1], chunks[c + 2], chunks[c + 3]), Vector3(chunks[c + 4] - chunks[c + 1], chunks[c + 5] - chunks[c + 2], chunks[c + 6] - chunks[c + 3]))
			house.interiors.append(part)
		house.doors = Vector2i(int(list[o + 20]), int(list[o + 21]))
		made.append(house)
		await _pause.call("house")
	return made


## `pause` = the work of more frames; a tile that goes away meanwhile takes with it what is there.
func add(key: String, made: Array[House], doc: Dictionary, pack: Pack, pause := Callable()) -> void:
	var rows := pack.floats(doc.houses.doors)
	var now := hour()
	_of_tile[key] = made
	_rect_of.erase(key)
	for house in made:
		house.key = key
		if pause.is_valid():
			await pause.call("houses")
			if not is_same(_of_tile.get(key), made):
				return
		for k in house.doors.y:
			_door(house, k, rows, (house.doors.x + k) * 15, doc.houses.words)
		for k in house.panes.size() / 8:
			if broken_panes.has(house.id * 1024 + k):
				_set_pane(house, k, true)
		houses[house.id] = house
		for r in house.rooms:
			_relight(r, now)
			_write(r)
	_doors_dirty = true
	_timers.erase(&"dry")


func _room(house: House, k: int, v: PackedFloat32Array, o: int, words: Array) -> Room:
	var r := Room.new()
	r.house = house
	r.number = house.room_base + k
	r.key = house.id * 1024 + k
	r.title = words[int(v[o])]
	r.stair = words[int(v[o + 1])] == "stair"
	r.chunk = int(v[o + 2])
	r.kind = words[int(v[o + 3])]
	r.def = LAMPS.get(r.kind, LAMPS.plafond)
	r.fixture = v[o + 7] > 0.5
	# the windows of a house without rooms glow too: they have a lamp without a model
	r.at = Vector3(v[o + 4], v[o + 5], v[o + 6]) if r.fixture else Vector3(house.box.get_center().x, house.y0 + 2.3, house.box.get_center().z)
	r.light = r.at + r.def.at
	r.color = Color.hex((int(r.def.color) << 8) | 255).srgb_to_linear()
	r.sky = minf(0.75, maxf(SKY_MIN, 1.5 * v[o + 8]))
	r.y = v[o + 9]
	r.height = v[o + 10]
	r.has_rect = v[o + 15] > 0.5
	r.rect = Rect2(v[o + 11], v[o + 12], v[o + 13] - v[o + 11], v[o + 14] - v[o + 12])
	var w := r.rect.size.x if r.has_rect else 4.0
	var l := r.rect.size.y if r.has_rect else 4.0
	r.bounce = BOUNCE * 4.0 * PI / (2.0 * (w * l + r.height * w + r.height * l))
	r.switch_at = Vector3(v[o + 16], v[o + 17], v[o + 18])
	r.has_switch = v[o + 19] != 0.0 or v[o + 20] != 0.0
	r.switch_turn = atan2(v[o + 19], v[o + 20])
	return r


func _door(house: House, k: int, v: PackedFloat32Array, o: int, words: Array) -> void:
	var d := Door.new()
	d.house = house
	d.key = house.id * 1024 + k
	d.hinge = Vector3(v[o], v[o + 1], v[o + 2])
	d.yaw = v[o + 3]
	d.size = Vector3(v[o + 4], v[o + 5], v[o + 6])
	d.open_angle = v[o + 7]
	d.tint = Color(v[o + 8], v[o + 9], v[o + 10])
	d.style = words[int(v[o + 11])]
	d.outside = v[o + 12] > 0.5
	d.chunk = int(v[o + 13])
	d.room = house.room_base + int(v[o + 14])
	d.angle = door_state.get(d.key, 0.0)
	d.target = d.angle
	d.broken = broken_doors.has(d.key)
	doors[d.key] = d
	if d.outside:
		_solid_door(d)


func _solid_door(d: Door) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(d.size.x, d.size.y, maxf(d.size.z, 0.04))
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = Vector3(d.size.x / 2.0, d.size.y / 2.0, 0)
	d.body = StaticBody3D.new()
	d.body.collision_layer = 0 if d.broken else Site.LAYER_DOORS
	d.body.collision_mask = 0
	d.body.set_meta("surface", "metal" if d.style in ["metal", "gate"] else "wood")
	d.body.set_meta("town_door", d)
	d.body.add_child(node)
	d.body.transform = d.pose()
	add_child(d.body)
	_doors_dirty = true


func remove(key: String) -> void:
	if not _of_tile.has(key):
		return
	for house: House in _of_tile.get(key, []):
		for k in house.doors.y:
			var d: Door = doors.get(house.id * 1024 + k)
			if d == null:
				continue
			if d.body:
				d.body.queue_free()
			_moving.erase(d)
			doors.erase(d.key)
		for part in house.interiors:
			_drop(part)
		if house.pane_body:
			house.pane_body.queue_free()
		for i in REAL:
			if _light_of[i] and _light_of[i].house == house:
				_light_of[i] = null
		houses.erase(house.id)
		house.rooms.clear()      # they know their house: a ring of references is never freed
		house.interiors.clear()
	_of_tile.erase(key)
	_rect_of.erase(key)
	_queue.clear()
	_doors_dirty = true
	_fixtures_dirty = true
	_timers.erase(&"dry")


func _exit_tree() -> void:
	for key: String in _of_tile.keys():
		remove(key)


# ---------------------------------------------------------------- the light of the rooms

func _write(r: Room) -> void:
	var x := (r.number & 255) * 2
	var y := r.number / 256
	var power: float = r.def.power if r.lit else 0.0
	_materials.room_image.set_pixel(x, y, Color(r.light.x, r.light.y, r.light.z, power * (1.0 - r.real)))
	var back := power * r.bounce
	_materials.room_image.set_pixel(x + 1, y, Color(r.color.r * back, r.color.g * back, r.color.b * back, -r.sky if r.shown else r.sky))
	_rooms_dirty = true


## The hash of detail.js: the same schedule on each page.
static func _hash(a: int, b: int, c: int) -> float:
	var h := 2166136261
	for v: int in [a, b, c]:
		h = ((h ^ (v & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
		h ^= h >> 13
	h = ((h ^ (h >> 16)) * 2246822507) & 0xFFFFFFFF
	return float(h ^ (h >> 13)) / 4294967296.0


## The hours of the lamp in the night that starts at noon of day `d`: [from, to, …].
static func _night(r: Room, d: int, out: PackedFloat64Array) -> void:
	var noon := 24.0 * d + 12.0
	if r.stair:
		out.append_array([noon + 4.67, noon + 19.33])
		return
	if _hash(r.key, d, 1) < 0.62:
		out.append_array([noon + 4.5 + 1.5 * _hash(r.key, d, 2), noon + 9.0 + 2.0 * _hash(r.key, d, 3)])
	if _hash(r.key, d, 4) < 0.07:
		out.append_array([noon + 11.1, noon + 17.9])
	if _hash(r.key, d, 5) < 0.40:
		out.append_array([noon + 18.0 + 0.5 * _hash(r.key, d, 6), noon + 19.3 + 0.7 * _hash(r.key, d, 7)])


## An electrician switched the circuit round `at`: its rooms look at once.
func relight_near(at: Vector3, radius: float) -> void:
	for house: House in houses.values():
		if _far(house.box, at) <= radius:
			for r in house.rooms:
				if r.at.distance_squared_to(at) <= radius * radius:
					_relight(r, hour())


func _relight(r: Room, now: float) -> void:
	var d := floori((now - 12.0) / 24.0)
	var hours := PackedFloat64Array()
	_night(r, d - 1, hours)
	_night(r, d, hours)
	var on := false
	var edge := -INF
	var next := 24.0 * (d + 1) + 12.0
	for k in range(0, hours.size(), 2):
		var a := hours[k]
		var b := hours[k + 1]
		on = on or (now >= a and now < b)
		for e: float in [a, b]:
			if e <= now:
				edge = maxf(edge, e)
			else:
				next = minf(next, e)
	r.next = next
	r.seen = now
	# the switch of a player wins until the next edge of the schedule
	var own: Array = switch_state.get(r.key, [])
	r.on = own[0] if own and own[1] >= edge else on
	var lit := r.on and not broken_lamps.has(r.key) and not (holes and sdf(r.at) < 0.0)
	var cut: int = circuits.cut_at(r.at) if circuits else 0
	if cut:
		lit = cut > 0 and not broken_lamps.has(r.key)
	if lit != r.lit:
		r.lit = lit
		_write(r)
	if r.shown:
		_fixtures_dirty = true


# ---------------------------------------------------------------- the interiors

func _plan(eye: Vector3) -> void:
	var best: Interior = null
	var near := LOAD_R
	var glazing: Array[Array] = []
	for house: House in houses.values():
		var far := _far(house.box, eye)
		if far < PANES_R and house.pane_body == null and not house.panes.is_empty():
			if far < PANES_NOW:
				_solid_panes(house)
			else:
				glazing.append([far, house])
		elif far > PANES_R + 20.0 and house.pane_body:
			house.pane_body.queue_free()
			house.pane_body = null
		if far > UNLOAD_R and not house.interiors.any(func(c: Interior) -> bool: return c.tile != null or c.asked):
			continue
		for c in house.interiors:
			var d := _far(c.box, eye)
			if d > UNLOAD_R and (c.tile or c.asked):
				_drop(c)
			elif d < near and c.tile == null and not c.asked and Time.get_ticks_msec() >= c.again:
				near = d
				best = c
	glazing.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_glazing.assign(glazing.map(func(g: Array) -> House: return g[1]))
	if best and _asked < INFLIGHT:
		best.asked = true
		_asked += 1
		_files.ask(_name_of(best))


static func _name_of(c: Interior) -> String:
	return "chunk/%d_%d" % [c.house.id, c.number]


static func _far(box: AABB, p: Vector3) -> float:
	return p.distance_to(p.clamp(box.position, box.end))


func _arrived(title: String, pack: Pack, fault: String) -> void:
	if not title.begins_with("chunk/"):
		return
	_asked -= 1
	var at := title.trim_prefix("chunk/").split("_")
	var house: House = houses.get(int(at[0]))
	if house == null:
		return
	for c in house.interiors:
		if c.number == int(at[1]):
			c.asked = false
			if fault:
				if c.fails == 0:
					push_warning("territory: the interior %s: %s" % [title, fault])
				c.again = Time.get_ticks_msec() + TownTile.back_off(c.fails)
				c.fails += 1
			else:
				if c.fails > 0:
					host_is_back.emit()
				c.fails = 0
				_show(c, pack)


## The host answers again: no interior waits longer.
func ask_again() -> void:
	for house: House in houses.values():
		for c in house.interiors:
			c.again = 0.0


func _show(c: Interior, pack: Pack) -> void:
	var tile := TownTile.new()
	c.tile = tile
	tile.working = true
	tile.open(pack, _name_of(c), Rect2(c.box.position.x, c.box.position.z, c.box.size.x, c.box.size.z))
	add_child(tile)
	await tile.draw(_materials.made, func(_t: String) -> Array: return [], _pause)
	while not tile.dead and not tile.solid:
		tile.build_solid()
		await _pause.call("interior")
	if not tile.done():
		return
	_cut_bodies(tile, holes)
	for d: Door in doors.values():
		if d.house == c.house and not d.outside and d.chunk == c.number and d.body == null:
			_solid_door(d)
	for r in c.house.rooms:
		if r.chunk == c.number:
			r.shown = true
			_write(r)
	tile.reveal()
	c.ready = true
	_fixtures_dirty = true


func _drop(c: Interior) -> void:
	if c.asked:
		_files.drop(_name_of(c))
		_asked -= 1
		c.asked = false
	if c.tile == null:
		return
	c.tile.discard()
	c.tile = null
	c.ready = false
	for d: Door in doors.values():
		if d.house == c.house and not d.outside and d.chunk == c.number and d.body:
			d.body.queue_free()
			d.body = null
			_doors_dirty = true
	for r in c.house.rooms:
		if r.chunk == c.number:
			r.shown = false
			_write(r)
	_fixtures_dirty = true


## All interiors that the point needs are there.
func ready_at(at: Vector3) -> bool:
	for house in _houses_on(at - NEXT_TO, at + NEXT_TO):
		if house.box.grow(1.0).has_point(at):
			for c in house.interiors:
				if not c.ready and c.fails == 0 and c.box.grow(1.0).has_point(at):
					return false
	return true


# ---------------------------------------------------------------- what is drawn of doors and lamps

func _fill(multi: MultiMesh, rows: Array[Array]) -> void:
	if multi.instance_count < rows.size():
		multi.instance_count = maxi(16, rows.size() * 2)
	for i in rows.size():
		multi.set_instance_transform(i, rows[i][0])
		multi.set_instance_color(i, rows[i][1])
		# the web build keeps these numbers with 11 bits: a room above 2048 needs two of them
		var room := int(rows[i][2])
		multi.set_instance_custom_data(i, Color(room & 1023, room >> 10, 0))
	multi.visible_instance_count = rows.size()


func _draw_doors(eye: Vector3) -> void:
	var rows: Dictionary[String, Array] = {}
	for d: Door in doors.values():
		if d.body == null or (d.broken and d.pieces.is_empty()) or d.hinge.distance_to(eye) > (3.0 if d.outside else 1.0) * DOOR_FAR or sdf(d.hinge + Vector3.UP) < -0.3:
			continue
		var size := Basis.from_scale(d.size)
		var list: Array[Array] = []
		if d.pieces:
			for k in d.pieces.size():
				var own: Array[Array] = []
				rows.get_or_add("piece_%s_%d" % [d.style, k] if d.pieces.size() > 1 else d.style, own).append([d.pieces[k] * Transform3D(size), d.tint, float(d.room)])
			continue
		rows.get_or_add(d.style if _pools.has(d.style) else "inner", list).append([d.pose() * Transform3D(size), d.tint, float(d.room)])
	for style in _pools:
		var list: Array[Array] = []
		for multi: MultiMesh in _pools[style]:
			_fill(multi, rows.get(style, list))


func _draw_fixtures(eye: Vector3) -> void:
	var rows: Dictionary[String, Array] = {}      # kind -> the rows of each of its parts
	for kind in _fixtures:
		rows[kind] = _fixtures[kind].map(func(_part: Array) -> Array[Array]: return [] as Array[Array])
	for house: House in houses.values():
		if _far(house.box, eye) > LAMP_FAR:
			continue
		for r in house.rooms:
			if not r.shown:
				continue
			if r.fixture and rows.has(r.kind) and r.at.distance_to(eye) <= LAMP_FAR and sdf(r.at) >= 0.05:
				_put_fixture(rows[r.kind], _fixtures[r.kind], Transform3D(Basis.IDENTITY, r.at), r, r.def.has("bulb") and broken_lamps.has(r.key))
			if r.has_switch and rows.has("switch") and r.switch_at.distance_to(eye) <= LAMP_FAR and sdf(r.switch_at) >= 0.05:
				_put_fixture(rows["switch"], _fixtures["switch"], Transform3D(Basis(Vector3.UP, r.switch_turn), r.switch_at), r, false)
	for kind in _fixtures:
		for k: int in _fixtures[kind].size():
			_fill(_fixtures[kind][k][1], rows[kind][k])


func _put_fixture(rows: Array, parts: Array, place: Transform3D, r: Room, bare: bool) -> void:
	for k in parts.size():
		var part: String = parts[k][0]
		if (part == "glowon" and not r.lit) or (part == "glowoff" and (r.lit or bare)) or (part == "glass" and bare):
			continue
		var m: Transform3D = place * parts[k][2]
		if part == "key":
			m = m * Transform3D(Basis(Vector3.RIGHT, -KEY_TILT if r.on else KEY_TILT))
		rows[k].append([m, Color.WHITE, float(r.number)])


# ---------------------------------------------------------------- panes, lamps, holes

func _set_pane(house: House, k: int, broken: bool) -> void:
	var i := house.pane_base + k
	_materials.pane_image.set_pixel(i & 511, i / 512, Color(1.0 if broken else 0.0, 0, 0))
	_panes_dirty = true
	if house.pane_body:
		PhysicsServer3D.body_set_shape_disabled(house.pane_body.get_rid(), k, broken)


static func pane_place(p: PackedFloat32Array, k: int) -> Transform3D:
	var o := k * 8
	var u := Vector3(p[o + 3], 0, p[o + 4])
	return Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), Vector3(p[o], p[o + 1], p[o + 2]))


## The panes round the feet of a player, for the way through a window (module `glass`).
func panes_near(feet: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for house: House in houses.values():
		if _far(house.box, feet) > radius:
			continue
		for k in house.panes.size() / 8:
			var o := k * 8
			var size := Vector2(house.panes[o + 5], house.panes[o + 6])
			if Vector2(house.panes[o] - feet.x, house.panes[o + 2] - feet.z).length() < radius + size.length() / 2.0:
				var at := pane_place(house.panes, k)
				out.append({"town": true, "index": house.id * 1024 + k, "centre": at.origin, "along": at.basis.x, "normal": at.basis.z, "width": size.x, "height": size.y})
	return out


func _solid_panes(house: House) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_PANES
	body.collision_mask = 0
	body.set_meta("surface", "tile")
	body.set_meta("town_panes", house.id)
	var shapes: Dictionary[Vector2, BoxShape3D] = {}
	for k in house.panes.size() / 8:
		var size := Vector2(house.panes[k * 8 + 5], house.panes[k * 8 + 6])
		if not shapes.has(size):
			shapes[size] = BoxShape3D.new()
			shapes[size].size = Vector3(size.x, size.y, 0.04)
		PhysicsServer3D.body_add_shape(body.get_rid(), shapes[size].get_rid(), pane_place(house.panes, k), broken_panes.has(house.id * 1024 + k))
	body.set_meta("shapes", shapes.values())      # the body has only their numbers
	add_child(body)
	house.pane_body = body


func break_pane(key: int, way := Vector3.ZERO, quiet := false) -> bool:
	if broken_panes.has(key):
		return false
	broken_panes[key] = true
	var house: House = houses.get(key / 1024)
	var k := key % 1024
	if house and k < house.panes.size() / 8:
		_set_pane(house, k, true)
		if not quiet:
			var at := pane_place(house.panes, k)
			_effect("glass", at.origin, way if way else at.basis.z)
			_sound("glass_break", at.origin, 1.0)
	return true


func _room_of(key: int) -> Room:
	var house: House = houses.get(key / 1024)
	return house.rooms[key % 1024] if house and key % 1024 < house.rooms.size() else null


func break_lamp(key: int, way := Vector3.DOWN, quiet := false) -> bool:
	if broken_lamps.has(key):
		return false
	broken_lamps[key] = true
	var r := _room_of(key)
	if r:
		var shone := r.lit
		_relight(r, hour())
		if not quiet:
			var fx := _world.module(&"fx")
			if fx:
				fx.particles({"n": 10, "p": r.light, "v": way * 1.5, "spread": 2.0, "tile": 4, "color": 0xf2f2f0, "size": 0.012, "life": 0.9, "gravity": 1.0, "drag": 0.6, "spin": 14.0, "hold": true})
			_sound("glass_break", r.light, 0.5)
			if shone:
				if fx:
					fx.electric(r.light, Vector3.DOWN, 0.7, 0.6, 0.8)
				_sound("spark", r.light, 0.6)
	return true


func break_parts(g: Array, l: Array, way := Vector3.ZERO, quiet := false) -> void:
	for i: Variant in g:
		break_pane(int(i), way, quiet)
	for i: Variant in l:
		break_lamp(int(i), way, quiet)


func mend_parts(g: Array, l: Array) -> void:
	for i: Variant in g:
		broken_panes.erase(int(i))
		var house: House = houses.get(int(i) / 1024)
		if house and int(i) % 1024 < house.panes.size() / 8:
			_set_pane(house, int(i) % 1024, false)
	for i: Variant in l:
		broken_lamps.erase(int(i))
		var r := _room_of(int(i))
		if r:
			_relight(r, hour())


## The whole panes and lamps on a way, the nearest first: [[distance, "g" or "l", key], …].
## The houses of the tiles that the way touches: a bullet asks in each frame, and hundreds of houses are loaded.
func _houses_on(from: Vector3, to: Vector3) -> Array[House]:
	var out: Array[House] = []
	for key: String in _of_tile:
		if not _rect_of.has(key):
			var round_all := Rect2()
			for house: House in _of_tile[key]:
				var one := Rect2(house.box.position.x, house.box.position.z, house.box.size.x, house.box.size.z).abs().grow(0.51)
				round_all = one if round_all.size == Vector2.ZERO else round_all.merge(one)
			_rect_of[key] = round_all
		var r := _rect_of[key]
		if minf(from.x, to.x) <= r.end.x and maxf(from.x, to.x) >= r.position.x and minf(from.z, to.z) <= r.end.y and maxf(from.z, to.z) >= r.position.y:
			for house: House in _of_tile[key]:
				if houses.has(house.id):
					out.append(house)
	return out


func ray_parts(from: Vector3, to: Vector3) -> Array[Array]:
	var out: Array[Array] = []
	var length := from.distance_to(to)
	var way := (to - from) / maxf(length, 1e-6)
	for house: House in _houses_on(from, to):
		if house.box.grow(0.5).intersects_segment(from, to) == null:
			continue
		var p8 := house.panes
		for k in p8.size() / 8:
			var o := k * 8
			if World.off_the_way(Vector3(p8[o], p8[o + 1], p8[o + 2]), from, way, length) > ((p8[o + 5] + p8[o + 6]) / 2.0 + 0.01) ** 2 or broken_panes.has(house.id * 1024 + k):
				continue
			var at := pane_place(house.panes, k)
			var hit: Variant = Plane(at.basis.z, at.origin).intersects_segment(from, to)
			if hit == null:
				continue
			var p := at.affine_inverse() * (hit as Vector3)
			if absf(p.x) < house.panes[k * 8 + 5] / 2.0 and absf(p.y) < house.panes[k * 8 + 6] / 2.0 and sdf(hit) >= 0.0:
				out.append([from.distance_to(hit), "g", house.id * 1024 + k])
		for r in house.rooms:
			if r.shown and World.off_the_way(r.light, from, way, length) < (r.def.hit + 0.01) ** 2 and not broken_lamps.has(r.key):
				var p := Geometry3D.get_closest_point_to_segment(r.light, from, to)
				if p.distance_to(r.light) < r.def.hit and length > 0.0:
					out.append([from.distance_to(p), "l", r.key])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## What a blast breaks: the panes within `radius`, the lamps in the hole or in sight: {g, l}.
func blast_parts(at: Vector3, radius: float, hole: float) -> Dictionary:
	var g: Array[int] = []
	var l: Array[int] = []
	for house: House in houses.values():
		if _far(house.box, at) > radius:
			continue
		for k in house.panes.size() / 8:
			var key := house.id * 1024 + k
			if g.size() < 64 and not broken_panes.has(key) and pane_place(house.panes, k).origin.distance_to(at) < radius:
				g.append(key)
		for r in house.rooms:
			if l.size() >= 16 or not r.shown or broken_lamps.has(r.key):
				continue
			var d := r.light.distance_to(at)
			if d < hole or (d < radius and _world.ray(at, at.move_toward(r.light, d - 0.2)).is_empty()):
				l.append(r.key)
	return {"g": g, "l": l}


## The distance to the holes: negative inside, at most 1.
func sdf(p: Vector3) -> float:
	var d := 1.0
	for h in holes:
		d = minf(d, p.distance_to(Vector3(h.x, h.y, h.z)) - h.w)
	return d


func _cuts(h: Vector4) -> bool:
	if not _hole_reaches.has(h):
		_hole_reaches[h] = _reaches(h)
	return _hole_reaches[h]


func _reaches(h: Vector4) -> bool:
	for id in _meta:
		var m := _meta[id]
		if Vector2(m.c[0] - h.x, m.c[1] - h.z).length() < m.r + h.w and _detailed(id):
			return true
	return false


func _detailed(id: int) -> bool:
	return _world.module(&"territory").detailed.has(id)


## A blast hole of the server; true when it reaches a detailed house (else nothing breaks there).
func add_hole(at: Vector3, r: float) -> bool:
	var h := Vector4(at.x, at.y, at.z, r)
	holes.append(h)
	if not _reaches(h):
		return false
	# what was in the hole is gone; the server does not count it as broken
	var parts := blast_parts(at, r, r)
	break_parts(parts.g, parts.l, Vector3.ZERO, true)
	_cut_first(at)
	_holes_changed([h])
	return true


func heal(count: int) -> void:
	var gone := holes.slice(0, count)
	holes = holes.slice(count)
	_holes_changed(gone)


## `changed`: the holes that came or went. Only what they reach changes: to look at each body of each tile stopped the game for 0.2 s at each shell.
func _holes_changed(changed: Array[Vector4]) -> void:
	_timers.erase(&"holes")
	_fixtures_dirty = true
	_doors_dirty = true
	var now := hour()
	for house: House in houses.values():
		if not _reached(house.box, changed):
			continue
		for r in house.rooms:
			_relight(r, now)
		for c in house.interiors:
			if c.ready:
				_cut_bodies(c.tile, changed)
	for tile: TownTile in _world.module(&"territory").tiles.values():
		_cut_bodies(tile, changed)
	if _uncut and not _cutting:
		_cut_next()


## What was hit opens before the other bodies in the reach of the hole: each one needs a frame, and the player sees the hole at once.
func _cut_first(at: Vector3) -> void:
	var ball := SphereShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = at
	query.collision_mask = Site.LAYER_WORLD
	for r: float in HIT_R:      # the smallest last: the physics tells the bodies of one ball in any order, and the lining of a wall is one too
		ball.radius = r
		for hit in _world.get_world_3d().direct_space_state.intersect_shape(query, 128):      # one for each face
			var body := hit.collider as StaticBody3D
			if body and body.has_meta("house_cut") and _uncut.find(body) != 0:
				_uncut.erase(body)
				_uncut.push_front(body)


static func _reached(box: AABB, by: Array[Vector4]) -> bool:
	for h in by:
		if _far(box, Vector3(h.x, h.y, h.z)) < h.w:
			return true
	return false


## The walls of the houses beside the point are there. A house can stand over the border of its tile, so the tile under the feet does not know it.
## `old` = the tiles that stand until their better load is there.
func walls_at(at: Vector3, tiles: Dictionary[String, TownTile], old: Dictionary[String, TownTile]) -> bool:
	for house in _houses_on(at - NEXT_TO, at + NEXT_TO):
		var plan := Rect2(house.box.position.x, house.box.position.z, house.box.size.x, house.box.size.z)
		if plan.grow(NEXT_TO.x).has_point(Vector2(at.x, at.z)) and tiles.has(house.key) and not old.has(house.key) and not tiles[house.key].solid_in(plan):
			return false
	return true


## The bodies of the detailed houses without what the holes took.
func cut_tile(tile: TownTile) -> void:
	_cut_bodies(tile, holes)


## The bodies of the tile that the holes `by` reach get new faces, one after the other a frame each.
func _cut_bodies(tile: TownTile, by: Array[Vector4]) -> void:
	var near: Array[Vector4] = []
	for h in by:
		if tile.rect.grow(HOLE_PAD + h.w).has_point(Vector2(h.x, h.z)):
			near.append(h)
	if near.is_empty():
		return
	for body in tile.bodies:
		if body.has_meta("house_cut") and _reached(body.get_meta("house_cut"), near) and not body in _uncut:
			_uncut.append(body)
	if not _cutting:
		_cut_next()


## Nothing waits: all holes are in the bodies.
func is_cut() -> bool:
	return not _cutting


func _cut_next() -> void:
	_cutting = true
	while not _uncut.is_empty():
		var body: Variant = _uncut.pop_front()
		if not is_instance_valid(body):
			continue
		if await _cut_body(body):
			cut_done.emit()
			await get_tree().process_frame
	_cutting = false


## False: the body has these holes already.
func _cut_body(body: StaticBody3D) -> bool:
	var shape: ConcavePolygonShape3D = (body.get_child(0) as CollisionShape3D).shape
	if not body.has_meta("whole"):
		body.set_meta("whole", shape.get_faces())
		body.set_meta("cut_by", [].hash())
	var whole: PackedVector3Array = body.get_meta("whole")
	var near: Array[Vector4] = []
	for h in holes:
		if _far(body.get_meta("house_cut"), Vector3(h.x, h.y, h.z)) < h.w:
			near.append(h)
	if near.hash() == body.get_meta("cut_by"):
		return false
	body.set_meta("cut_by", near.hash())
	var destruction := _world.module(&"destruction")
	if near and destruction and destruction.has_method("cut"):
		shape.set_faces(await destruction.cut(whole, PackedVector4Array(near), SLAB_CUT))
	else:
		shape.set_faces(cut_faces(whole, near))
	return true


## The parts of the triangles outside the spheres, in pieces of 0.15 m at the edge.
static func cut_faces(faces: PackedVector3Array, near: Array[Vector4]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for t in range(0, faces.size(), 3):
		var todo: Array[Vector3] = [faces[t], faces[t + 1], faces[t + 2]]
		var slab := SLAB_CUT if absf((faces[t + 1] - faces[t]).cross(faces[t + 2] - faces[t]).normalized().y) > 0.7 else 0.0
		while not todo.is_empty():
			var c: Vector3 = todo.pop_back()
			var b: Vector3 = todo.pop_back()
			var a: Vector3 = todo.pop_back()
			var middle := (a + b + c) / 3.0
			var reach := maxf(middle.distance_to(a), maxf(middle.distance_to(b), middle.distance_to(c)))
			var d := INF
			for h in near:
				d = minf(d, middle.distance_to(Vector3(h.x, h.y, h.z)) - h.w + slab)
			if d > reach or (reach < 0.15 and d > 0.0):
				out.append_array([a, b, c])
			elif d > -reach and reach >= 0.15:
				var ab := (a + b) / 2.0
				var bc := (b + c) / 2.0
				var ca := (c + a) / 2.0
				todo.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
	return out


# ---------------------------------------------------------------- places, doors, switches

func house_at(at: Vector3) -> House:
	for house: House in houses.values():
		if house.interiors and house.box.has_point(at) and house.holds(at.x, at.z):
			return house
	return null


func room_at(at: Vector3) -> Room:
	var house := house_at(at)
	if house == null:
		return null
	var p := house.local(at.x, at.z)
	for r in house.rooms:
		if r.has_rect and at.y > r.y - 0.3 and at.y < r.y + r.height + 0.2 and r.rect.grow(0.1).has_point(p):
			return r
	return null


func touch_doors() -> void:
	_doors_dirty = true


## The interior behind the door is there.
func usable(d: Door) -> bool:
	for c in d.house.interiors:
		if c.number == d.chunk:
			return c.ready
	return false


## The own player with the eye at `eye` uses the door.
func use_door(d: Door, eye: Vector3) -> void:
	var angle := 0.0
	if d.target == 0.0:
		# the leaf opens away from the player, unless he stands in its room and out of its way
		var p := d.pose().affine_inverse() * eye
		var middle := d.size.x / 2.0
		var away := absf(d.open_angle) * (-1.0 if -middle * p.z > 0.0 else 1.0)
		var in_sweep := Vector2(p.x, p.z).length() < 2.0 * middle + 0.4
		angle = d.open_angle if signf(d.open_angle) == signf(away) or not in_sweep else away
	set_door(d.key, angle)
	door_used.emit(d.key, angle)


## The leaf is out of its frame, or hangs there again.
func break_door(key: int, on: bool) -> void:
	if on:
		broken_doors[key] = true
	else:
		broken_doors.erase(key)
	var d: Door = doors.get(key)
	if d == null:
		return
	d.broken = on
	if d.body:
		d.body.collision_layer = 0 if on else Site.LAYER_DOORS
	_doors_dirty = true


func set_door(key: int, angle: float) -> void:
	if angle != 0.0:
		door_state[key] = angle
	else:
		door_state.erase(key)
	var d: Door = doors.get(key)
	if d and d.target != angle:
		if d.angle == 0.0:
			_sound("door_open", d.hinge + Vector3.UP, 0.7)
		d.target = angle
		if d not in _moving:
			_moving.append(d)


## The switch on the ray, or null. Two switches can be 13 cm apart, or back to back in one wall: it is the one nearest to the ray of
## those that look at the eye.
func aim_switch(from: Vector3, to: Vector3) -> Room:
	var best: Room = null
	var near := SWITCH_R
	var way := (to - from).normalized()
	for house: House in houses.values():
		if _far(house.box, from) > SWITCH_FAR:
			continue
		for r in house.rooms:
			if not r.shown or not r.has_switch:
				continue
			var t := (r.switch_at - from).dot(way)
			var off := (from + way * t).distance_to(r.switch_at)
			if t > 0.0 and t < SWITCH_FAR and off < near and (from - r.switch_at).dot(Vector3(sin(r.switch_turn), 0, cos(r.switch_turn))) > 0.0:
				near = off
				best = r
	return best


func toggle(r: Room) -> void:
	set_switch(r.key, not r.on, hour())
	switch_used.emit(r.key, r.on)


func set_switch(key: int, on: bool, at: float) -> void:
	switch_state[key] = [on, at]
	var r := _room_of(key)
	if r == null:
		return
	var was := r.on
	_relight(r, maxf(at, hour()))
	if r.shown and was != r.on:
		_sound("switch", r.switch_at, 1.0)


func set_server(town: Dictionary) -> void:
	for key: int in broken_panes.keys():
		mend_parts([key], [])
	door_state.clear()
	switch_state.clear()
	broken_lamps.clear()
	for e: Array in town.get("door", []):
		door_state[int(e[0])] = float(e[1])
	for e: Array in town.get("sw", []):
		switch_state[int(e[0])] = [bool(e[1]), float(e[2])]
	for i: Variant in town.get("l", []):
		broken_lamps[int(i)] = true
	for i: Variant in town.get("g", []):
		break_pane(int(i), Vector3.ZERO, true)
	for d: Door in doors.values():
		d.target = door_state.get(d.key, 0.0)
		if d.angle != d.target and d not in _moving:
			_moving.append(d)
	var changed := holes.duplicate()
	holes.clear()
	for h: Array in town.get("holes", []):
		holes.append(Vector4(h[0], h[1], h[2], h[3]))
	changed.append_array(holes)
	_holes_changed(changed)
	var now := hour()
	for house: House in houses.values():
		for r in house.rooms:
			_relight(r, now)


# ---------------------------------------------------------------- each frame

## True once in `every` seconds.
func _due(title: StringName, every: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _timers.get(title, 0.0) or not Pace.turn():
		return false
	_timers[title] = now + every
	return true


func _physics_process(delta: float) -> void:
	for d: Door in _moving.duplicate():
		d.angle = move_toward(d.angle, d.target, TURN * delta)
		if d.body:
			d.body.transform = d.pose()
		_doors_dirty = true
		if d.angle == d.target:
			_moving.erase(d)
			if d.angle == 0.0:
				_sound("door_close", d.hinge + Vector3.UP, 0.7)


func update(delta: float, eye: Vector3) -> void:
	var busy := _due(&"plan", 0.2)      # one large work in a frame
	if busy:
		_plan(eye)
	elif _glazing:
		var next: House = _glazing.pop_front()
		if houses.get(next.id) == next and next.pane_body == null:
			_solid_panes(next)
			busy = true
	# the schedule of the lamps, some rooms in each frame
	if _queue.is_empty() and _due(&"rooms", 1.0):
		for house: House in houses.values():
			_queue.append_array(house.rooms)
	if _queue:
		var now := hour()
		for _i in mini(200, _queue.size()):
			var r: Room = _queue.pop_back()
			if now >= r.next or now < r.seen:
				_relight(r, now)
	if _due(&"holes", 0.5):
		var near: Array[Vector4] = []
		for h in holes:
			if Vector3(h.x, h.y, h.z).distance_to(eye) < HOLE_FAR and _cuts(h):
				near.append(h)
		near.sort_custom(func(a: Vector4, b: Vector4) -> bool: return Vector3(a.x, a.y, a.z).distance_squared_to(eye) < Vector3(b.x, b.y, b.z).distance_squared_to(eye))
		_materials.set_holes(near.slice(0, HOLE_MAX))
	_real_lights(delta, eye)
	if _due(&"fixtures", 1.0):
		_fixtures_dirty = true
		_doors_dirty = true
	if _fixtures_dirty and not busy:
		_fixtures_dirty = false
		_draw_fixtures(eye)
	elif _doors_dirty and (not busy or _moving):      # a door that turns moves in each frame
		_doors_dirty = false
		_draw_doors(eye)
	if _due(&"dry", 1.0):
		_dry(eye)
	if _rooms_dirty:
		_rooms_dirty = false
		_materials.rooms.update(_materials.room_image)
	if _panes_dirty:
		_panes_dirty = false
		_materials.panes.update(_materials.pane_image)


## The nearest houses with rooms: no rain in them (module `environment`).
func _dry(eye: Vector3) -> void:
	var environment := _world.module(&"environment")
	if environment == null or not environment.has_method("set_houses"):
		return
	var near: Array[House] = []
	for house: House in houses.values():
		if house.interiors and _far(house.box, eye) < 100.0:
			near.append(house)
	near.sort_custom(func(a: House, b: House) -> bool: return _far(a.box, eye) < _far(b.box, eye))
	environment.set_houses(roofs_of(near.slice(0, 4), eye).map(func(r: Array) -> Dictionary: return {"rect": r, "top": r[5]}))


## The rectangles under the roofs of some houses, the nearest first when a house has more than one: there is room for 4 only.
static func roofs_of(near: Array[House], eye: Vector3) -> Array[Array]:
	var out: Array[Array] = []
	for house in near:
		out.append_array(house.roofs)
	if out.size() > near.size():
		out.sort_custom(func(a: Array, b: Array) -> bool: return House._off(a, eye.x, eye.z) < House._off(b, eye.x, eye.z))
	return out


## The nearest lit lamps on the floor of the camera are lights with shadows: they light the players too.
func _real_lights(delta: float, eye: Vector3) -> void:
	if _due(&"lights", 0.2):
		var here := room_at(eye)
		var best: Array[Array] = []
		for house: House in houses.values():
			if _far(house.box, eye) > REACH:
				continue
			for r in house.rooms:
				var d := r.light.distance_to(eye)
				if r.shown and r.lit and d < REACH and r.light.y > eye.y - 0.6 and r.light.y < eye.y + 3.0:
					best.append([d - (100.0 if r == here else 0.0), r])
		best.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var want: Array[Room] = []
		for e in best.slice(0, REAL):
			want.append(e[1])
		for i in REAL:
			if _light_of[i] in want:
				want.erase(_light_of[i])
			elif _light_of[i] == null and want:
				_light_of[i] = want.pop_front()
			elif _light_of[i]:
				_light_of[i].set_meta("leaves", true)
	for i in REAL:
		var r := _light_of[i]
		_lights[i].visible = r != null
		if r == null:
			continue
		var stays := r.lit and not r.has_meta("leaves")
		var was := r.real
		r.real = move_toward(r.real, 1.0 if stays else 0.0, delta / FADE_S)
		if r.real != was:
			_write(r)
		_lights[i].position = r.light
		_lights[i].light_color = r.color.linear_to_srgb()
		_lights[i].light_energy = r.def.power * r.real / PI
		if not stays and r.real == 0.0:
			r.remove_meta("leaves")
			_light_of[i] = null


func _effect(kind: String, at: Vector3, way: Vector3) -> void:
	var fx := _world.module(&"fx")
	if fx and fx.has_method("impact"):
		fx.impact(at, way.normalized() if way else Vector3.UP, kind, 1.0)


func _sound(title: String, at: Vector3, volume: float) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, volume)
