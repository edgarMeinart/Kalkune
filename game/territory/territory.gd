class_name Territory
extends Node3D
## The map outside the site (docs/original-agents.md, sections 2j, 2s, 2u, 2v, 2w): tiles of 256 m that stream round the
## player, a far layer whose part of a tile hides while the tile is there, the detailed houses with their interiors, the
## waters, the things of the streets, the measured roads of the site, the city on the other bank.
##
## A tile comes from the worker of the page (web/src/territory) as buffers for the GPU and for Jolt. The page makes it
## over several frames, at most BUDGET of a frame.

const WATERS_M := 64.0
const LOAD_R := 480.0
const UNLOAD_R := 620.0
const MAX_TILES := 40
const INFLIGHT := 2
const BUDGET := 2000              ## µs of a frame for new tiles
const BUDGET_FAR := 900           ## for the collision that is farther than SOLID_NEAR (m)
const SOLID_NEAR := 150.0
const BUDGET_FIRST := 14000       ## before the game begins
const BUDGET_NEAR := 6000         ## while the ground near the player is missing
const BUDGET_MOST := 20000
const SHARE := 0.12               ## of the last frame: a computer that draws slowly has the same share of its time for new tiles, not the same µs
const SHARE_NEAR := 0.35          ## … while the ground near the player is missing, and until all is there for the first time
const WALK := 32.0                ## m: so far before a player who walks the collision comes first
const BESIDE := 4.0               ## m: the fences so near to the player count
const PLAN_TICK := 0.25
const AHEAD := 1.5                ## s of the way of the player
const URGENT := 60.0              ## m
const GRASS_NEAR := 130.0
const GRASS_FAR := 190.0
const ROAD_LAMPS := 8
const LAMP_REACH := 90.0
const LAMP_FADE := 25.0
const LAMP_HEIGHT: Dictionary[String, float] = {"concrete": 9.0, "steel": 8.5, "wood": 8.0}
const LAMP_TIP: Dictionary[String, float] = {"concrete": 1.75, "steel": 1.75, "wood": 1.6}
const LAMP_COLOR: Dictionary[String, Color] = {"sodium": Color("ffb057"), "led": Color("fff0dc")}

## `key` = "i,j". `tile_loaded` comes when all bodies of the tile exist.
signal tile_loaded(key: String, rect: Rect2)
signal tile_unloaded(key: String)

var meta: Dictionary                       ## town_meta.json
var tiles: Dictionary[String, TownTile] = {}
var things := TownThings.new()
var houses := TownHouses.new()
var materials := TownMaterials.new()
var city: TownCity = null
var detailed: Dictionary[int, bool] = {}   ## the houses of detail.json
var velocity := Vector3.ZERO               ## of the player or his car, for the look-ahead: `vehicles` sets it
var test_hour := -1.0                      ## without the module `environment`
var slowest := ["", 0]                     ## the longest step of the work on tiles: its name, µs
var longest := 0                           ## µs: the longest work of one frame since the last `state`

var _world: World
var _files := TownFiles.new()
var _falls := TownFalls.new()
var _built: Dictionary[String, bool] = {}
var _old: Dictionary[String, TownTile] = {}      ## the simple tile while its better load is made
var _far: Dictionary[String, Array] = {}
var _parts: Dictionary[String, Array] = {}
var _wanted: Dictionary[String, float] = {}
var _asked: Dictionary[String, bool] = {}
var _back: Dictionary[String, Array] = {}  ## key -> [faults, time of the next try]
var _ready_packs: Array[Array] = []
var _making := ""
var _until := 0
var _budget := BUDGET
var _full := false                 ## all that the camera wants was there once
var _squares := TownSquares.new()
var _step := 0
var _began := 0
var loads: Dictionary[String, int] = {}     ## ms of the steps of `setup`
var _plan_time := 0.0
var _site_roads: TownTile = null
var _waters: Array[Dictionary] = []
var _waters_of: Dictionary[Vector2i, Array] = {}      ## square of WATERS_M m -> those of `_waters` that can be there
var _replaced: Dictionary[int, bool] = {}  ## the waters of the map that have a real bed
var _house_of: Dictionary[int, Dictionary] = {}
var _by_square: Dictionary[Vector2i, Array] = {}      ## squares of 64 m -> the placeholder houses that touch them
var _blocks: Array[PackedFloat32Array] = []
var _grass_of: Dictionary[String, bool] = {}
var _live := false                 ## the parts and the materials are there: the tiles come
var _lamps: Dictionary[String, Array] = {}
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_time := 0.0
var _things_lie := false
var _planted := false
var _planted_of: Dictionary[String, bool] = {}
var _told_time := Vector3(-1, 0, 0)

signal _turn


func setup(world: World) -> void:
	_world = world
	_time("")
	meta = await Files.json("models/town_meta.json")
	var catalog: Dictionary = await Files.json("models/detail.json")
	for body: float in (await Files.json("models/water.json")).bodies:
		_replaced[int(body)] = true
	for t: Array in meta.tiles.built:
		_built["%d,%d" % [t[0], t[1]]] = true
	_read_meta()
	for id: String in catalog.houses:
		if _house_of.has(int(id)):
			detailed[int(id)] = true
	_time("meta")
	_files.arrived.connect(_arrived)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # nothing here moves with the physics but what falls
	add_child(things)
	add_child(houses)
	add_child(_falls)
	things.setup(world)
	# the player meets the fences, the panes and the invisible wall on the shore
	world.player.collision_mask |= TownTile.LAYER_THINGS | TownTile.LAYER_SHORE | TownHouses.LAYER_PANES

	for title: String in ["parts", "far", "site"]:      # the page has two workers for them
		_files.begin(title)
	var pack := await _files.fetch("parts")
	if pack == null:
		push_error("territory: the parts did not load")
		return
	_time("parts file")
	await materials.build(pack, world.site.shared_images, breathe)
	_time("materials")
	world.site.shared_images.clear()
	for title: String in pack.doc.parts:
		var list: Array = []
		for s: Dictionary in pack.doc.parts[title]:
			list.append([StringName(s.layer), TownTile.surface(pack, s)])
		_parts[title] = list
		await breathe()
	_time("parts")
	var fixtures := Glb.open(await Files.fetch("models/lights.glb", Files.FLAT))
	houses.setup(world, _files, materials, _parts, _house_of, fixtures, breathe)
	houses.circuits = world.module(&"lamps")
	_time("lights")
	await _make_far(await _files.fetch("far"))
	_time("far")
	await _make_site_roads(await _files.fetch("site"))
	_time("site roads")
	for i in ROAD_LAMPS:
		var light := OmniLight3D.new()
		light.omni_range = 26.0
		light.omni_attenuation = 2.0
		light.visible = false
		add_child(light)
		_lamp_lights.append(light)
	_live = true
	if Probe.wanted() or OS.has_feature("web") and String(JavaScriptBridge.eval("location.search")).contains("debug"):
		var tour := TownTour.new(self, world)
		var net := world.module(&"net")
		tour.may_change = net == null or net.is_local(net._url)
		add_child(tour)
		tour.serve()
	_connect_net()
	_start_city()


## The browser compiles the shaders now, not in the street when the first lamp with a shadow is near: a grain with each material
## before the eye, as a mesh and as an instance (these are two programs).
func warm_up() -> void:
	var list: Array[ShaderMaterial] = []
	# the waters too: the first lake on the way stopped the picture for 0.4 s
	var waters: Array = [&"river", &"lake", &"flow"].map(func(kind: StringName) -> ShaderMaterial: return materials.made[kind])
	list.assign(materials.samples.values() + waters + [_falls.material] + materials.cut_samples())
	await _compile(list)
	materials.cut_ready = true


func _compile(list: Array[ShaderMaterial]) -> void:
	var camera := _world.player.camera
	var at := camera.global_position - camera.global_basis.z
	var lamp := OmniLight3D.new()
	lamp.shadow_enabled = true
	lamp.light_specular = 1.0
	lamp.light_energy = 0.001
	add_child(lamp)
	lamp.global_position = camera.global_position
	var grain := QuadMesh.new()
	grain.size = Vector2.ONE * 0.001
	var nodes: Array[Node3D] = [lamp]
	var instanced := {}                       # the layers of the parts: only these are drawn as instances
	for parts: Array in _parts.values():
		for part: Array in parts:
			instanced[part[0]] = true
	for material in list:
		var layer := StringName(material.resource_name.trim_prefix("town_"))
		var in_room := material.shader.code.contains("#define ROOM_OF_INSTANCE\n")
		var mesh := MeshInstance3D.new()
		mesh.mesh = grain
		var multi := MultiMeshInstance3D.new()
		multi.multimesh = MultiMesh.new()
		multi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multi.multimesh.use_colors = true
		multi.multimesh.mesh = grain
		multi.multimesh.instance_count = 1
		multi.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		multi.multimesh.set_instance_color(0, Color.WHITE)
		var kinds: Array[GeometryInstance3D] = [mesh]
		if in_room:
			kinds = [multi]
			mesh.free()
		elif layer in instanced or material == _falls.material:
			kinds.append(multi)
		else:
			multi.free()
		for node in kinds:
			node.layers = TownMaterials.seen(layer)
			node.material_override = material
			node.extra_cull_margin = 100.0
			add_child(node)
			node.global_position = at
			nodes.append(node)
	await Shaders.settle(get_tree())
	for node in nodes:
		node.queue_free()


func _time(what: String) -> void:
	if what:
		loads[what] = Time.get_ticks_msec() - _began
	_began = Time.get_ticks_msec()


func _read_meta() -> void:
	for h: Dictionary in meta.houses:
		if _house_of.has(int(h.i)):
			continue
		_house_of[int(h.i)] = h
		if h.get("gone", false):
			continue
		var ring := PackedFloat32Array()
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for k in range(0, h.p.size(), 2):
			var p := Vector2(h.p[k], h.p[k + 1]) / 10.0
			ring.append_array([p.x, p.y])
			lo = lo.min(p)
			hi = hi.max(p)
		if not in_site(h.c[0], h.c[1]):
			_blocks.append(ring)
		for i in range(floori(lo.x / 64.0), floori(hi.x / 64.0) + 1):
			for k in range(floori(lo.y / 64.0), floori(hi.y / 64.0) + 1):
				_by_square.get_or_add(Vector2i(i, k), []).append([int(h.i), ring, Rect2(lo, hi - lo)])
	for at in meta.water.size():
		for ring: Array in meta.water[at].rings:
			var flat := PackedVector2Array()
			var box := Rect2(ring[0] / 10.0, ring[1] / 10.0, 0, 0)
			for k in range(0, ring.size(), 2):
				flat.append(Vector2(ring[k], ring[k + 1]) / 10.0)
				box = box.expand(flat[-1])
			_waters.append({"ring": flat, "box": box, "level": float(meta.water[at].level), "body": at, "name": meta.water[at].get("name")})


## The time of this frame for new things is used up: wait for the next one. `what` = the step before: `state` tells the longest.
func breathe(what := "") -> void:
	_mark(what)
	if Time.get_ticks_usec() > _until:
		await _turn
	_step = Time.get_ticks_usec()


## A step of the work of a frame is over.
func _mark(what: String) -> void:
	var now := Time.get_ticks_usec()
	if what and now - _step > slowest[1]:
		slowest = [what, now - _step]
	_step = now


func _make_far(pack: Pack) -> void:
	if pack == null:
		return
	for t: Dictionary in pack.doc.tiles:
		var list: Array = []
		for s: Dictionary in t.surfaces:
			var node := MeshInstance3D.new()
			node.mesh = TownTile.surface(pack, s)
			node.material_override = materials.made[StringName(s.layer)]
			node.layers = TownMaterials.seen(StringName(s.layer))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = not tiles.has(t.key)
			add_child(node)
			list.append(node)
		_far[t.key] = list
		await breathe()


## The measured roads of the site: they stay, the site is no tile that goes away. Their collision is a part of the site.
func _make_site_roads(pack: Pack) -> void:
	if pack == null:
		return
	var s: Array = meta.site
	var tile := TownTile.new()
	tile.open(pack, "site", Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]), ResourceLoader.exists("res://plants/plants.gd"))
	add_child(tile)
	things.add(tile, pack)
	await tile.draw(materials.made, _part, breathe)
	while not tile.solid:
		tile.build_solid()
		await breathe()
	tile.reveal()
	things.restore_state(tile)
	_site_roads = tile
	_add_lamps("site", tile, pack)


func _start_city() -> void:
	await Files.turn(&"city")
	var pack := await _files.fetch("city")
	if pack == null:
		Files.over(&"city")
		return      # the game goes on without it
	var made := TownCity.new()
	add_child(made)
	await made.build(pack, breathe)
	var environment := _world.module(&"environment")
	if environment:
		environment.feed(made.get_node("Picture"))
	await made.prepare(_picture_size(), get_tree().process_frame)
	# the engine writes the texts of a shader at its first draw call, 60 ms for these two: not in a drive to the river
	await Shaders.grains(self, _world.player.camera, made.of_the_world(), [])
	city = made
	Files.over(&"city")


func _picture_size() -> Vector2i:
	var size := get_viewport().get_visible_rect().size
	return Vector2i(size) if size.x > 16.0 else Vector2i(1280, 720)


func _part(title: String) -> Array:
	return _parts.get(title, [])


# ---------------------------------------------------------------- the tiles

## "" while the map loads: the player and the other modules ask before `setup` ends.
func key_at(x: float, z: float) -> String:
	if meta.is_empty():
		return ""
	return "%d,%d" % [floori((x - meta.tiles.x0) / meta.tiles.size), floori((z - meta.tiles.z0) / meta.tiles.size)]


func in_site(x: float, z: float, pad := 0.0) -> bool:
	var s: Array = meta.site
	return x >= s[0] - pad and x <= s[2] + pad and z >= s[1] - pad and z <= s[3] + pad


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else _world.player.camera.global_position


func _plan(eye: Vector3) -> void:
	_wanted.clear()
	var way := Vector3(velocity.x, 0, velocity.z) * AHEAD
	way = way.limit_length(maxf(15.0, 0.4 * way.length()))
	var at := eye + way
	var T: Dictionary = meta.tiles
	var look := -(get_viewport().get_camera_3d() if get_viewport().get_camera_3d() else _world.player.camera).global_basis.z
	var here := Vector2i(floori((eye.x - T.x0) / T.size), floori((eye.z - T.z0) / T.size))
	for i in range(maxi(0, floori((at.x - LOAD_R - T.x0) / T.size)), mini(int(T.cols) - 1, floori((at.x + LOAD_R - T.x0) / T.size)) + 1):
		for j in range(maxi(0, floori((at.z - LOAD_R - T.z0) / T.size)), mini(int(T.rows) - 1, floori((at.z + LOAD_R - T.z0) / T.size)) + 1):
			var key := "%d,%d" % [i, j]
			if not _built.has(key):
				continue
			var r := TownTile.rect_of(T, i, j)
			var d := Vector2(maxf(r.position.x - at.x, maxf(0.0, at.x - r.end.x)), maxf(r.position.y - at.z, maxf(0.0, at.z - r.end.y))).length()
			if d > LOAD_R:
				continue
			var to := Vector2(r.get_center().x - eye.x, r.get_center().y - eye.z).normalized()
			if to.x * look.x + to.y * look.z > 0.5:
				d -= 128.0
			if absi(i - here.x) <= 1 and absi(j - here.y) <= 1:
				d = -10000.0 + r.get_center().distance_to(Vector2(eye.x, eye.z))
			_wanted[key] = d
	for key: String in _asked.keys():
		if not _wanted.has(key):
			_files.drop("tile/" + key.replace(",", "_"))
			_asked.erase(key)
	var now := Time.get_ticks_msec()
	var order: Array[String] = []
	for key: String in _wanted:
		if not tiles.has(key) and not _asked.has(key) and not _is_waiting(key) and now >= _back.get(key, [0, 0])[1]:
			order.append(key)
	if order.is_empty() and _asked.is_empty():
		# nothing else to do: a tile that stands with the simple houses tries again
		for key: String in tiles:
			if tiles[key].simple and _wanted.has(key) and now >= _back.get(key, [0, 0])[1]:
				order.append(key)
				break
	order.sort_custom(func(a: String, b: String) -> bool: return _wanted[a] < _wanted[b])
	for key in order:
		if _asked.size() + _ready_packs.size() >= INFLIGHT:
			break
		_asked[key] = true
		_files.ask("tile/" + key.replace(",", "_"))


func _is_waiting(key: String) -> bool:
	return key == _making or _ready_packs.any(func(e: Array) -> bool: return e[0] == key)


func _arrived(title: String, pack: Pack, fault: String) -> void:
	if not title.begins_with("tile/"):
		return
	var key := title.trim_prefix("tile/").replace("_", ",")
	_asked.erase(key)
	if fault:
		_fault(key, fault)
		return
	_ready_packs.append([key, pack])
	if _making == "":
		_make_tiles()


func _fault(key: String, what: String) -> void:
	var b: Array = _back.get(key, [0, 0])
	if b[0] == 0:
		push_warning("territory: tile %s: %s. The next tries come after longer and longer waits." % [key, what])
	_back[key] = [b[0] + 1, Time.get_ticks_msec() + TownTile.back_off(b[0])]


## One tile after the other. A second load of a tile replaces it in one frame: the simple houses go, the detailed come, and its trees,
## lawn, doors and street lamps do not go away in between.
func _make_tiles() -> void:
	while not _ready_packs.is_empty():
		var first := 0
		for i in _ready_packs.size():
			if _wanted.get(String(_ready_packs[i][0]), INF) < _wanted.get(String(_ready_packs[first][0]), INF):
				first = i
		var next: Array = _ready_packs.pop_at(first)
		_making = next[0]
		if _wanted.has(_making):
			await _make(_making, next[1])
		_making = ""
	_making = ""


func _make(key: String, pack: Pack) -> void:
	await breathe()
	if pack.doc.missing != null:
		_fault(key, pack.doc.missing)
		if tiles.has(key):
			return
	elif _back.erase(key):
		_ask_again()
	var tile := TownTile.new()
	tile.working = true
	await _fill(tile, key, pack)
	if tile.done():
		tile.reveal()
		for node: Node3D in _far.get(key, []):
			node.visible = false
		if _old.has(key):
			_old[key].visible = false
			if tile.solid:
				_drop_old(key)


func _drop_old(key: String) -> void:
	if _old.has(key):
		_old[key].discard()
		_old.erase(key)


## The host is there again: no file waits longer.
func _ask_again() -> void:
	for key: String in _back:
		_back[key][1] = 0
	houses.ask_again()


func _fill(tile: TownTile, key: String, pack: Pack) -> void:
	var ij := key.split(",")
	tile.open(pack, key, TownTile.rect_of(meta.tiles, int(ij[0]), int(ij[1])), ResourceLoader.exists("res://plants/plants.gd"))
	await breathe("open")
	add_child(tile)
	await tile.draw(materials.made, _part, breathe)
	var old: TownTile = tiles.get(key)
	var same := old != null and houses.holds(key)      # only its waters were missing: the houses, their rooms and doors stay
	var made: Array[TownHouses.House] = []
	if not same:
		made = await houses.prepare(tile.doc, pack)
	if tiles.get(key) != old or not _wanted.has(key) and old == null:
		tile.discard()
		return
	var lawn := _grass_of.has(key)
	if old:                                   # it stays in the picture and under the feet until the new one is there
		_unload(old, true)
		_old[key] = old
	tiles[key] = tile
	if not same:
		await houses.add(key, made, tile.doc, pack, breathe if old == null else Callable())
	if old == null:
		await breathe("houses")
		if tile.dead:
			return
	things.add(tile, pack, _squares)
	things.restore_state(tile)
	tile.jobs(_squares)
	_add_lamps(key, tile, pack)
	_falls.add(tile, tile.doc.falls)
	if old:
		_plant(tile, false)
		if lawn:
			_grass_of[key] = true
			_world.module(&"plants").add_ground(key, tile.grass)
		return
	await breathe("things")
	if not tile.dead:
		await _plant(tile)


## The module `plants` is there (it starts after this one): it gets the tiles that are loaded.
func plants_ready() -> void:
	_planted = true
	_world.module(&"plants").add_ground("houses", [{"faces": _floors(), "block": true}])
	if _site_roads:
		_world.module(&"plants").add_ground("site_roads", _site_roads.grass)
	for key: String in tiles.keys():
		if tiles.has(key):
			await _plant(tiles[key])


## The ground plans of the houses as triangles: no grass grows in them.
func _floors() -> PackedVector3Array:
	var out := PackedVector3Array()
	for ring in _blocks:
		var flat := PackedVector2Array()
		for k in range(0, ring.size(), 2):
			flat.append(Vector2(ring[k], ring[k + 1]))
		for k in Geometry2D.triangulate_polygon(flat):
			out.append(Vector3(flat[k].x, 0.0, flat[k].y))
	return out


func _plant(tile: TownTile, pauses := true) -> void:
	if not _planted or tile.dead or _planted_of.has(tile.key):
		return
	_planted_of[tile.key] = true
	var plants := _world.module(&"plants")
	await plants.add_trees(tile.key, tile.trees, breathe if pauses else Callable())
	if pauses:
		await breathe("trees")
	if _planted_of.has(tile.key):
		plants.add_reeds(tile.key, tile.reeds, not pauses)
		if pauses:
			await breathe("reeds")


## `follows` = another load of this tile comes at once: this one stays until then.
func _unload(tile: TownTile, follows := false) -> void:
	_mark("unload")
	things.remove(tile.key)
	_mark("unload things")
	if not (follows and houses.holds(tile.key)):
		houses.remove(tile.key)
	_mark("unload houses")
	_lamps.erase(tile.key)
	if _planted_of.erase(tile.key):
		var plants := _world.module(&"plants")
		plants.remove_trees(tile.key)
		plants.remove_reeds(tile.key)
		plants.remove_ground(tile.key)
		_mark("unload plants")
	_grass_of.erase(tile.key)
	tiles.erase(tile.key)
	if not follows:
		for node: Node3D in _far.get(tile.key, []):
			node.visible = true
		tile.discard()
		_drop_old(tile.key)
	tile_unloaded.emit(tile.key)


## µs of a frame for new tiles. `delta` = the last frame (s).
static func budget_of(delta: float, near: bool) -> int:
	return clampi(int(delta * 1e6 * (SHARE_NEAR if near else SHARE)), BUDGET_NEAR if near else BUDGET, BUDGET_MOST)


## The nearest squares of the collision first: the bodies of the tiles and the boxes of the things.
func _build_solids(eye: Vector3) -> void:
	var began := Time.get_ticks_usec()
	var way := Vector3(velocity.x, 0, velocity.z)
	if way.length() > 0.5:
		way = way.normalized() * maxf(WALK, way.length() * AHEAD)
	while not _squares.is_empty():
		var now := Time.get_ticks_usec()
		# the other work of the frame does not take the time of the walls round the player
		if now >= _until and not (now < began + BUDGET_NEAR and _squares.is_near(eye)):
			return
		if _full and _squares.reach() > SOLID_NEAR and now > _until - _budget + _budget * BUDGET_FAR / BUDGET:
			return
		var job := _squares.next(eye, way)
		if job.is_empty():
			return
		if not is_instance_valid(job[0]):      # its tile went away
			continue
		if job[0] is TownThings.Layer:
			if is_instance_valid(job[0].tile) and not job[0].tile.dead:
				things.build(job[0], job[1])
			continue
		var tile: TownTile = job[0]
		if tile.dead:
			continue
		tile.build(job[1])
		if tile.solid:
			if tile.shown:
				_drop_old(tile.key)
			if houses.holes:
				houses.cut_tile(tile)
			tile_loaded.emit(tile.key, tile.rect)


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if meta.is_empty():
		return
	var began := Time.get_ticks_usec()
	var eye := _eye()
	var player := _world.player
	if not _world.module(&"vehicles"):
		velocity = player.velocity
	var urgent := not ready_at(eye.x, eye.z, eye.y)
	_step = began
	_budget = budget_of(delta, urgent or not _full) if _live else BUDGET_FIRST
	_until = began + _budget
	_full = _full or _live and settled()
	_plan_time -= delta
	if _plan_time <= 0.0 and _live:
		_plan_time = PLAN_TICK
		_plan(eye)
		_mark("plan")
		for tile: TownTile in tiles.values():
			tile.levels(eye)
		_mark("aim")
		_unload_far(eye)
		_mark("unload")
		_grass(eye)
		_mark("grass")
	if _live:      # before the new things: all of it has one budget
		houses.update(delta, eye)
		_mark("rooms")
	_turn.emit()
	_step = Time.get_ticks_usec()
	_build_solids(eye)
	_mark("solids")
	if _live:
		_light_lamps(delta, eye)
		_clock_out()
		_mark("lamps")
	if city:
		var fog := _fog()
		city.update(player.camera, fposmod(clock(), 24.0), floorf(clock() / 24.0), night(), fog, _picture_size())
		_mark("city")
	longest = maxi(longest, Time.get_ticks_usec() - began)


func _unload_far(eye: Vector3) -> void:
	var farthest: TownTile = null
	var far := -1.0
	for tile: TownTile in tiles.values():
		var d := tile.distance(eye.x, eye.z)
		if d > far:
			far = d
			farthest = tile
	if farthest and ((far > UNLOAD_R and not _wanted.has(farthest.key)) or tiles.size() > MAX_TILES):
		_unload(farthest)


## The grass grows near the camera only: the module `plants` gets the ground of the near tiles.
func _grass(eye: Vector3) -> void:
	if not _planted:
		return
	var plants := _world.module(&"plants")
	if _things_lie:
		_things_lie = false
		plants.add_ground("fell", [{"faces": things.lying(), "block": true}])
	for tile: TownTile in tiles.values():
		var d := tile.distance(eye.x, eye.z)
		if d < GRASS_NEAR and not _grass_of.has(tile.key):
			_grass_of[tile.key] = true
			plants.add_ground(tile.key, tile.grass)
			return
		if d > GRASS_FAR and _grass_of.erase(tile.key):
			plants.remove_ground(tile.key)


# ---------------------------------------------------------------- the clock and the lamps of the roads

## The game hour since the first day (module `environment`), without it the afternoon.
func clock() -> float:
	var environment := _world.module(&"environment")
	if environment == null:
		return test_hour if test_hour >= 0.0 else 14.5
	return environment.abs if environment.get("abs") != null else environment.hour


func night() -> float:
	var environment := _world.module(&"environment")
	return environment.night if environment else float(test_hour > 17.0)


func _fog() -> float:
	var environment := _world.module(&"environment")
	return environment.get("fog") if environment and environment.get("fog") != null else 0.0016


func _clock_out() -> void:
	var now := Vector3(fposmod(clock(), 24.0), floorf(clock() / 24.0), night())
	if (now - _told_time).abs().length() > 0.004:
		_told_time = now
		materials.set_time(now.x, now.y, now.z)


## The lamps at the measured roads: parts `lamp_<post>_<arms>_<head>`, and `lit` of the detail file: [[x, y, z, kind], ...].
func _add_lamps(key: String, tile: TownTile, pack: Pack) -> void:
	var list: Array = []
	for e: Dictionary in tile.doc.entries:
		var words: PackedStringArray = String(e.part).split("_")
		if words.size() != 4 or words[0] != "lamp" or not LAMP_COLOR.has(words[3]):
			continue
		var rows := pack.floats(e.rows)
		for i in int(e.n):
			var o := i * 16
			var at := Vector3(rows[o + 3], rows[o + 7], rows[o + 11])
			var side := Vector3(rows[o + 2], 0, rows[o + 10]).normalized()
			for k: float in ([1.0, -1.0] if words[2] == "2" else [1.0]):
				list.append([at + side * LAMP_TIP[words[1]] * k + Vector3.UP * (LAMP_HEIGHT[words[1]] - 0.25) * rows[o + 5], LAMP_COLOR[words[3]], TownThings.id_of(at.x, at.z)])
	for r: Array in tile.doc.get("lit", []):      # the lights of a place made by hand: in a wagon, on a mast
		list.append([Vector3(r[0], r[1], r[2]), LAMP_COLOR.get(r[3], LAMP_COLOR.sodium), 0])
	if list:
		_lamps[key] = list


## The head of the lamp whose post stands within `reach` of `p` in the plan, INF = none.
func lamp_post(p: Vector3, reach: float) -> Vector3:
	for key in _lamps:
		for l: Array in _lamps[key]:
			if Vector2(l[0].x - p.x, l[0].z - p.z).length() <= reach and absf(l[0].y - p.y) < 12.0 and not things.is_down(l[2]):
				return l[0]
	return Vector3.INF


## The lamps of the roads burn at this hour, and nobody took the light from `p`.
func road_lit(p: Vector3) -> bool:
	var lamps := _world.module(&"lamps")
	var hour := fposmod(clock(), 24.0)
	return (hour >= 16.6667 or hour < 7.3333) and night() > 0.02 and (lamps == null or lamps.cut_at(p) >= 0)


## The nearest street lamps give light; a lamp comes in over the last metres, not at once.
func _light_lamps(delta: float, eye: Vector3) -> void:
	_lamp_time -= delta      # a dip of the lamps (`lamps.dipped`) sets it to 0
	if _lamp_time > 0.0:
		return
	_lamp_time = 0.11      # a worn lamp drops out for a tenth of a second
	var lamps := _world.module(&"lamps")
	var net := _world.module(&"net")
	var time: float = net.server_time() if net else 0.0
	var hour := fposmod(clock(), 24.0)
	var on := night() if hour >= 16.6667 or hour < 7.3333 else 0.0
	var near: Array[Array] = []
	if on > 0.02:
		for key in _lamps:
			if key != "site" and tiles.has(key) and tiles[key].distance(eye.x, eye.z) > LAMP_REACH:
				continue
			for l: Array in _lamps[key]:
				var d := Vector2(l[0].x - eye.x, l[0].z - eye.z).length()
				if d < LAMP_REACH and not things.is_down(l[2]):
					near.append([d, l])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var end := minf(LAMP_REACH, near[ROAD_LAMPS - 1][0] + 1.0) if near.size() >= ROAD_LAMPS else LAMP_REACH
	for i in ROAD_LAMPS:
		var light := _lamp_lights[i]
		light.visible = i < near.size()
		if light.visible:
			light.position = near[i][1][0]
			light.light_color = near[i][1][1]
			light.light_energy = 30.0 / PI * on * clampf((end - near[i][0]) / LAMP_FADE, 0.0, 1.0) * (lamps.dim(light.position) * lamps.worn(light.position, time) * (0.0 if lamps.cut_at(light.position) < 0 else 1.0) if lamps else 1.0)


# ---------------------------------------------------------------- what the other modules ask

## A lamp of a road that burns is at most `r` m from `at`, on the plan.
func street_lamp_near(at: Vector3, r: float) -> bool:
	if _lamp_lights.is_empty() or not _lamp_lights[0].visible:      # the nearest ones are the lights that shine now
		return false
	return _lamp_lights.any(func(l: OmniLight3D) -> bool: return l.visible and l.light_energy > 0.5 and Vector2(l.position.x - at.x, l.position.z - at.z).length() < r)


## A tile exists there (loaded or not).
func built(x: float, z: float) -> bool:
	return _built.has(key_at(x, z))


## The collision under the point is there: the site, a loaded tile, or a place without a tile. With the height `y` a body stands there:
## then the rooms, walls and fences beside it count too, also those of the next tile.
func ready_at(x: float, z: float, y := NAN) -> bool:
	if meta.is_empty():
		return true
	if not is_nan(y) and not (houses.ready_at(Vector3(x, y + 0.5, z)) and _stands_at(x, z)):
		return false
	if in_site(x, z, -8.0):
		return true
	var key := key_at(x, z)
	if not _built.has(key):
		return true
	return tiles.has(key) and tiles[key].solid_at(x, z) or _old.has(key) and _old[key].solid_at(x, z)


# What can stop a body at the point is there. A tile whose better load comes stays until then.
func _stands_at(x: float, z: float) -> bool:
	for job in _squares.round_at(x, z, BESIDE):
		if job[0] is TownThings.Layer and is_instance_valid(job[0].tile) and not job[0].tile.dead and not _old.has(job[0].key):
			return false
	for dx: float in [-BESIDE, BESIDE]:
		for dz: float in [-BESIDE, BESIDE]:
			var key := key_at(x + dx, z + dz)
			if key == key_at(x, z) or not _built.has(key) or _old.has(key) or in_site(x + dx, z + dz):
				continue
			if not (tiles[key].solid_at(x + dx, z + dz) if tiles.has(key) else _back.has(key)):      # without the host he does not wait for it
				return false
	return houses.walls_at(Vector3(x, 0, z), tiles, _old)


## The height of the ground; NAN where no tile is loaded.
func ground(x: float, z: float) -> float:
	var tile: TownTile = tiles.get(key_at(x, z))
	if tile:
		var y := tile.height(x, z)
		if not is_nan(y):
			return y
	var g := _world.site.ground
	if g.is_empty() or not in_site(x, z):
		return NAN
	var h := _world.site.ground_heights
	var fx := clampf((x - g.x0) / g.cell, 0.0, g.nx - 1.000001)
	var fz := clampf((z - g.z0) / g.cell, 0.0, g.nz - 1.000001)
	var a := int(fz) * int(g.nx) + int(fx)
	var n := int(g.nx)
	return lerpf(lerpf(h[a], h[a + 1], fx - int(fx)), lerpf(h[a + n], h[a + n + 1], fx - int(fx)), fz - int(fz))


## The height field of the loaded tile: {x0, z0, cell, nx, nz, h}, {} = not loaded.
func ground_grid(x: float, z: float) -> Dictionary:
	var tile: TownTile = tiles.get(key_at(x, z))
	if tile == null:
		return {}
	return {"x0": tile.rect.position.x, "z0": tile.rect.position.y, "cell": 2.0, "nx": TownTile.HF_N, "nz": TownTile.HF_N, "h": tile.heights}


## The outlines [x, z, …] of the houses outside the site: no crater under them.
func blocks() -> Array[PackedFloat32Array]:
	return _blocks


## How deep the point is in a water of the territory (m), 0 outside and above it. A tile with real waters knows them from
## its triangles, the others from the rings of the map.
func water_depth(at: Vector3) -> float:
	var tile: TownTile = tiles.get(key_at(at.x, at.z))
	var wet := tile != null and tile.has_water()
	var d := maxf(0.0, tile.water_level(at.x, at.z) - at.y) if wet else 0.0
	var p := Vector2(at.x, at.z)
	for w: Dictionary in _waters_at(p):
		if w.level - at.y > d and not (wet and _replaced.has(w.body)) and w.box.has_point(p) and Geometry2D.is_point_in_polygon(p, w.ring):
			d = w.level - at.y
	return d


## The waters of the map whose box touches the square of `p`: each wheel asks for its water, and most of the town is dry.
func _waters_at(p: Vector2) -> Array:
	var at := Vector2i((p / WATERS_M).floor())
	if not _waters_of.has(at):
		var square := Rect2(Vector2(at) * WATERS_M, Vector2.ONE * WATERS_M).grow(0.1)
		_waters_of[at] = _waters.filter(func(w: Dictionary) -> bool: return square.intersects(w.box))
	return _waters_of[at]


## The nearest running water within `r` m: {d, kind, name, v (m/s), x, y, z}, or {}.
func stream(x: float, z: float, r: float) -> Dictionary:
	var out := {}
	var best := r
	var at := Vector2(x, z)
	for tile: TownTile in tiles.values():
		if not tile.has_water() or tile.distance(x, z) > best:
			continue
		for s: Dictionary in tile.doc.water.flow:
			var p: Array = s.p
			for k in range(0, p.size() - 7, 4):
				var q := Geometry2D.get_closest_point_to_segment(at, Vector2(p[k], p[k + 1]), Vector2(p[k + 4], p[k + 5]))
				var d := q.distance_to(at)
				if d < best:
					best = d
					out = {"d": d, "kind": s.kind, "name": s.name if s.name else "", "v": p[k + 3], "x": q.x, "y": p[k + 2], "z": q.y}
	return out


## The placeholder or detailed house in the ray, -1 = none.
func aim_house(from: Vector3, to: Vector3) -> int:
	var hit := _world.ray(from, to, Site.LAYER_WORLD | TownTile.LAYER_THINGS)
	if hit.is_empty() or hit.collider.has_meta("ground") or not hit.collider.has_meta("tile"):
		return -1
	var p := Vector2(hit.position.x, hit.position.z) - Vector2(hit.normal.x, hit.normal.z) * 0.2
	for h: Array in _by_square.get(Vector2i((p / 64.0).floor()), []):
		if not (h[2] as Rect2).grow(0.7).has_point(p):
			continue
		var ring := PackedVector2Array()
		for k in range(0, h[1].size(), 2):
			ring.append(Vector2(h[1][k], h[1][k + 1]))
		if Geometry2D.is_point_in_polygon(p, ring):
			return h[0]
		for k in ring.size():
			if Geometry2D.get_closest_point_to_segment(p, ring[k], ring[(k + 1) % ring.size()]).distance_to(p) < 0.7:
				return h[0]
	return -1


## The address of the house in the ray (within its length), "" = none.
func address(from: Vector3, to: Vector3) -> String:
	var id := aim_house(from, to)
	return meta.addr[int(_house_of[id].a)] if id >= 0 and _house_of[id].a >= 0 else ""


## The room of a detailed house at the point: {house, name}, {} = none.
func room_at(at: Vector3) -> Dictionary:
	var house := houses.house_at(at)
	if house == null:
		return {}
	var room := houses.room_at(at)
	return {"house": house.id, "name": room.title if room else ""}


## What the use key does on the way: {} or {kind, open, wait (the rooms still load), dist, use: Callable}.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	var hit := _world.ray(from, to, Site.LAYER_WORLD | Site.LAYER_DOORS | TownTile.LAYER_THINGS)
	var wall := from.distance_to(hit.position) if hit else INF
	var room := houses.aim_switch(from, to)
	if room and room.switch_at.distance_to(from) < wall + 0.1:
		return {"kind": "switch", "open": room.on, "wait": false, "dist": room.switch_at.distance_to(from), "use": houses.toggle.bind(room)}
	if hit.is_empty():
		return {}
	if hit.collider.has_meta("town_door"):
		var door: TownHouses.Door = hit.collider.get_meta("town_door")
		return {"kind": "house_gate" if door.style == "gate" else "house_door" if door.outside else "door", "open": door.target != 0.0, "wait": not houses.usable(door), "dist": wall, "use": houses.use_door.bind(door, from)}
	if hit.collider.has_meta("gate"):
		var leaf: TownThings.Leaf = hit.collider.get_meta("gate")
		return {"kind": "wicket" if leaf.wicket else "gate", "open": things.is_open(leaf), "wait": false, "dist": wall, "use": things.use.bind(leaf)}
	return {}


## Does it. Returns the same as `usable`.
func use(from: Vector3, to: Vector3) -> Dictionary:
	var u := usable(from, to)
	if not u.is_empty() and not u.wait:
		u.use.call()
	return u


## The panes of the open houses near a player (module `glass`).
func panes_near(feet: Vector3, radius: float) -> Array[Dictionary]:
	return houses.panes_near(feet, radius)


## The own body or barrel goes through a pane.
func smash(index: int, way: Vector3) -> void:
	if houses.break_pane(index, way):
		_send({"t": "tbreak", "g": [index], "l": []})


## A bullet on this step of its way: breaks panes and lamps, wears fences. {th: [[thing, damage that fells it]], g, l}.
func shot(from: Vector3, to: Vector3, _damage := 0.0) -> Dictionary:
	var g: Array[int] = []
	var l: Array[int] = []
	for e in houses.ray_parts(from, to):
		if e[1] == "g":
			g.append(e[2])
		else:
			l.append(e[2])
	houses.break_parts(g, l, (to - from).normalized())
	return {"th": things.thru(from, to), "g": g, "l": l}


## A whole pane of a detailed house is between the points.
func glass_between(from: Vector3, to: Vector3) -> bool:
	return glass_at(from, to) < INF


## m from `from` to the first pane of a detailed house on the way, INF = none.
func glass_at(from: Vector3, to: Vector3) -> float:
	for e in houses.ray_parts(from, to):
		if e[1] == "g":
			return e[0]
	return INF


## A blast: the panes and lamps that it breaks ({g, l}), and the things of the streets. `own` = this page tells the server.
func blast(at: Vector3, radius: float, own: bool, hole := 0.0) -> Dictionary:
	things.blast(at, radius, own)
	if not own:
		return {"g": [], "l": []}
	var parts := houses.blast_parts(at, radius, hole)
	houses.break_parts(parts.g, parts.l)
	return parts


func add_hole(at: Vector3, radius: float) -> bool:
	return houses.add_hole(at, radius)


## The number of the thing that a ray met (the dictionary of `World.ray`), -1 = none.
func thing_of(hit: Dictionary) -> int:
	return things.thing_of(hit)


func thing_strength(id: int) -> float:
	return things.strength(id)


# ---------------------------------------------------------------- the server

func _connect_net() -> void:
	things.changed.connect(func() -> void: _things_lie = true)
	houses.host_is_back.connect(_ask_again)
	var net := _world.module(&"net")
	if net == null:
		return
	net.event.connect(_on_event)
	things.fell_here.connect(func(list: Array, speed: float) -> void: _send({"t": "tfell", "f": list, "v": clampi(roundi(speed), 0, 255)}))      # the server reads whole numbers only
	things.loose.moved_here.connect(func(rows: Array) -> void: _send({"t": "tmove", "m": rows}))
	things.gate_used.connect(func(id: int, open: bool) -> void: _send({"t": "tset", "k": "gate", "i": id, "v": 1 if open else 0}))
	houses.door_used.connect(func(key: int, angle: float) -> void: _send({"t": "tset", "k": "door", "i": key, "v": angle}))
	houses.switch_used.connect(func(key: int, on: bool) -> void: _send({"t": "tset", "k": "sw", "i": key, "v": 1 if on else 0}))
	if net.welcome:
		_on_event(net.welcome)


func _send(ev: Dictionary) -> void:
	var net := _world.module(&"net")
	if net and net.mode == "play":
		net.send(ev)


func _on_event(ev: Dictionary) -> void:
	match ev.get("t", ""):
		"welcome":
			if ev.has("town"):
				houses.set_server(ev.town)
				things.set_server(ev.town)
		"tset":
			match ev.k:
				"door":
					houses.set_door(int(ev.i), float(ev.v))
				"sw":
					houses.set_switch(int(ev.i), bool(ev.v), float(ev.get("at", clock())))
				"gate":
					things.set_gate(int(ev.i), bool(ev.v))
		"tbreak":
			houses.break_parts(ev.get("g", []), ev.get("l", []))
		"tmend":
			houses.mend_parts(ev.get("g", []), ev.get("l", []))
		"tfell":
			things.fall(ev.f, float(ev.get("v", 5.0)))
		"tmove":
			things.loose.take(ev.m)
		"thome":
			for id: Variant in ev.i:
				things.loose.reset(int(id))
		"tstand":
			for id: Variant in ev.i:
				things.up(int(id))
		"theal":
			houses.heal(int(ev.n))
		"treset":
			houses.set_server({})
			things.set_server({})


## All tiles that the camera wants are there with their collision.
func settled() -> bool:
	for key: String in _wanted:
		if not tiles.has(key) or not tiles[key].shown or not tiles[key].solid:
			return false
	return not _wanted.is_empty() and _squares.is_empty()


## Numbers for the tests and for a look at a fault.
func state() -> Dictionary:
	var out := {"loaded": tiles.size(), "asked": _asked.size(), "wanted": _wanted.size(), "waiting": _ready_packs.size() + int(_making != ""), "simple": 0, "faults": _back.size(), "triangles": 0, "bodies": 0, "solid": 0, "longest": longest, "slowest": slowest, "loads": loads}
	for tile: TownTile in tiles.values():
		out.simple += int(tile.simple)
		out.triangles += tile.triangles
		out.bodies += tile.bodies.size()
		out.solid += int(tile.solid)
	longest = 0
	slowest = ["", 0]
	return out
