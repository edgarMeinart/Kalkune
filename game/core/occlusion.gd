class_name Occlusion
extends Node
## What walls hide is not drawn: the page asks the graphics card for boxes (web/src/occlusion.js), and here each box has its things.
## A hidden thing leaves only the pictures of the cameras: its shadow stays. Without the page the engine does it (core/occluders.gd).

const HIDDEN := 1 << 20              ## visual layer: in no mask of a camera, in each mask of a light
const LOOK := 1.0                    ## s: tiles and vehicles that came or went
const LOOSE := 0.4                   ## m: a vehicle moves so far in its box
const RING := 0.004                  ## heights of the view: so far behind the edge of the black ring of a sight begins what is not drawn
const DOOR_NEAR := 30.0              ## m: while a leaf turns nearer than this nothing is hidden

class Part:
	var nodes: Array[GeometryInstance3D] = []
	var box := AABB()
	var parent := -1
	var hidden := false
	var at := Vector3.INF            ## of a thing that moves, when its box was made

var enabled := true
var _world: World
var _page: JavaScriptObject
var _parts: Dictionary[int, Part] = {}
var _holders: Dictionary[int, AABB] = {}         ## the houses, then their sections: others are in them
var _tiles: Dictionary[int, Array] = {}          ## the instance of a tile -> [its part, how many nodes]
var _walls: Dictionary[int, Array] = {}          ## the instance of a cell of walls -> [its part, its version]
var _movers: Dictionary[int, Array] = {}         ## the instance of a body -> [its part, the body]
var _city := -1
var _last := -1
var _wait := 0.0
var _hold := 0
var _ring := Vector2.ZERO                        ## the round fields that the page knows (`mask` of web/src/occlusion.js)


static func open(world: World) -> void:
	if not OS.has_feature("web"):
		Occluders.open(world)
		return
	var page := JavaScriptBridge.get_interface("kalkune")
	if page.occlusion == null:
		return
	var node := Occlusion.new()
	node.name = "Occlusion"
	node._world = world
	node._page = page.occlusion
	world.add_child(node)


func _ready() -> void:
	_read_site()
	var destruction := _world.module(&"destruction")
	if destruction:
		destruction.hole_made.connect(func(_house: int, _at: Vector3, _radius: float) -> void: _hold = 20)
	RenderingServer.frame_pre_draw.connect(_before_draw)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_before_draw)
	_show_all()


## The box of `node` in the world, also where its shader moves it.
static func box_of(node: GeometryInstance3D) -> AABB:
	var box := node.custom_aabb
	if not box.has_volume():
		var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else null
		var multi: MultiMesh = (node as MultiMeshInstance3D).multimesh if node is MultiMeshInstance3D else null
		if mesh is ArrayMesh and (mesh as ArrayMesh).custom_aabb.has_volume():
			box = (mesh as ArrayMesh).custom_aabb
		elif multi and multi.custom_aabb.has_volume():
			box = multi.custom_aabb
		else:
			box = node.get_aabb()
	return node.global_transform * box.grow(node.extra_cull_margin)


## `inside`: it belongs to the last holder round its middle, whose box grows to hold it.
func _add(nodes: Array[GeometryInstance3D], inside := false, box := AABB()) -> int:
	var part := Part.new()
	part.nodes = nodes
	part.box = box
	for i in nodes.size():
		var own := box_of(nodes[i])
		part.box = own if i == 0 and box == AABB() else part.box.merge(own)
	for id in _holders if inside else []:
		if _holders[id].has_point(part.box.get_center()):
			part.parent = id
	var up := part.parent
	while up >= 0:
		_parts[up].box = _parts[up].box.merge(part.box)
		up = _parts[up].parent
	_last += 1
	_parts[_last] = part
	_tell(_last)
	return _last


func _tell(id: int) -> void:
	var part := _parts[id]
	var end := part.box.end
	_page.cells.set(id, part.parent, part.box.position.x, part.box.position.y, part.box.position.z, end.x, end.y, end.z)


func _drop(id: int) -> void:
	_show(_parts[id], true)
	_parts.erase(id)
	_page.cells.drop(id)


static func _drawn(from: Node, to: Array[GeometryInstance3D]) -> void:
	for node in from.get_children():
		if node is GeometryInstance3D and node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			to.append(node)
		_drawn(node, to)


## The house in "house|section" (world/site.gd, lamps). Not int(key): it reads the digits of the section too, "3|K20" was house 320.
static func house_of(key: String) -> int:
	return key.get_slice("|", 0).to_int()


## The houses, in them their sections, and in these the doors, the panes, the fixtures, the curtains and the furniture.
func _read_site() -> void:
	var of: Array[Dictionary] = [{}, {}]             # the walls of the sections, the rest: key -> nodes
	var whole: Dictionary[int, AABB] = {}
	var joined: Dictionary[int, Array] = {}          # what site.js joined over the sections of a house
	for from: Node in [_world.site, _world.module(&"lamps")]:
		for node in from.get_children() if from else []:
			if not node.has_meta(&"part"):
				continue
			var key: String = node.get_meta(&"part")
			var house := house_of(key)
			var walls: bool = from == _world.site and node.name.contains("_static_")
			if walls and house >= 0:
				whole[house] = whole[house].merge(box_of(node)) if whole.has(house) else box_of(node)
			if key.ends_with("|"):
				joined.get_or_add(house, []).append(node)
			else:
				of[0 if walls else 1].get_or_add(key, []).append(node)
	for house in whole:
		var nodes: Array[GeometryInstance3D] = []
		nodes.assign(joined.get(house, []))
		_holders[_add(nodes, false, whole[house])] = whole[house]
	for list in of:
		var made: Dictionary[int, AABB] = {}
		for key: String in list:
			var nodes: Array[GeometryInstance3D] = []
			nodes.assign(list[key])
			var id := _add(nodes, true)
			if list == of[0] and house_of(key) >= 0:
				made[id] = _parts[id].box
		_holders.merge(made)
	var loose: Array[GeometryInstance3D] = []
	for title: StringName in [&"lamps", &"plants"]:
		var from := _world.module(title)
		var inside: Node = from.curtains if title == &"lamps" and from else from
		for node in inside.get_children() if inside else []:
			if node is MeshInstance3D and title == &"lamps":
				loose.append(node)
			elif node is StaticBody3D:
				_drawn(node, loose)
	var near: Dictionary[Vector3i, Array] = {}
	for node in loose:
		near.get_or_add(Vector3i((box_of(node).get_center() / Vector3(12, 3, 12)).floor()), []).append(node)
	for key in near:
		var nodes: Array[GeometryInstance3D] = []
		nodes.assign(near[key])
		_add(nodes, true)
	for id in _holders:
		_tell(id)
	var territory := _world.module(&"territory")
	if territory and territory.city:
		_city = _add([], false, territory.city.box)


## The tiles and the vehicles that are there now.
func _look() -> void:
	var territory := _world.module(&"territory")
	var found: Dictionary[int, bool] = {}
	for tile: TownTile in territory.tiles.values() if territory else []:
		var n := tile.meshes.size() + tile.instances.size()
		if not tile.visible or n == 0:
			continue
		var key := tile.get_instance_id()
		found[key] = true
		if _tiles.has(key):
			if _tiles[key][1] == n:
				continue
			_drop(_tiles[key][0])
		var nodes: Array[GeometryInstance3D] = []
		nodes.append_array(tile.meshes)
		nodes.append_array(tile.instances)
		_tiles[key] = [_add(nodes), n]
	_forget(_tiles, found)
	var works := _world.module(&"works")
	found = {}
	for cell: WorksHeap in works.cells.values() if works else []:
		if cell.drawn == 0:
			continue
		var key := cell.get_instance_id()
		found[key] = true
		if _walls.has(key):
			if _walls[key][1] == cell.version:
				continue
			_drop(_walls[key][0])
		_walls[key] = [_add(cell.nodes(), false, cell.box), cell.version]
	_forget(_walls, found)
	var vehicles := _world.module(&"vehicles")
	found = {}
	for body: Node3D in vehicles.list if vehicles else []:
		found[body.get_instance_id()] = true
		_track(body)
	var turrets := _world.module(&"turrets")
	for body: Node3D in turrets.bodies() if turrets else []:
		found[body.get_instance_id()] = true
		_track(body)
	_forget(_movers, found)


func _track(body: Node3D) -> void:
	if not _movers.has(body.get_instance_id()):
		var nodes: Array[GeometryInstance3D] = []
		_drawn(body, nodes)
		_movers[body.get_instance_id()] = [_add(nodes, false, AABB(body.global_position, Vector3.ZERO)), body]


func _forget(list: Dictionary[int, Array], found: Dictionary[int, bool]) -> void:
	for key: int in list.keys():
		if not found.has(key):
			_drop(list[key][0])
			list.erase(key)


## The boxes of what moves go with it.
func _follow() -> void:
	for entry: Array in _movers.values():
		if not is_instance_valid(entry[1]):
			continue
		var part := _parts[int(entry[0])]
		var at: Vector3 = entry[1].global_position
		if at.distance_squared_to(part.at) < LOOSE * LOOSE:
			continue
		part.at = at
		part.box = AABB(at, Vector3.ZERO)
		for node in part.nodes:
			if is_instance_valid(node) and node.is_inside_tree():
				part.box = part.box.merge(box_of(node))
		part.box = part.box.grow(LOOSE)
		_tell(entry[0])


func _show(part: Part, on: bool) -> void:
	if part.hidden != on:
		return
	part.hidden = not on
	for node: Variant in part.nodes:
		if not is_instance_valid(node):
			continue
		if not on:
			node.set_meta(&"layers", node.layers)
			node.layers = HIDDEN
		elif node.layers == HIDDEN:      # else its module gave it others
			node.layers = node.get_meta(&"layers")


## The visual layers of `node` when it is not hidden, for a copy of it.
static func layers_of(node: GeometryInstance3D) -> int:
	return node.get_meta(&"layers") if node.layers == HIDDEN else node.layers


func _show_all() -> void:
	for part: Part in _parts.values():
		_show(part, true)


## A leaf turns near the eye or somebody draws a curtain: what is behind it comes in the next frame.
func _opens(eye: Vector3) -> bool:
	var lamps := _world.module(&"lamps")
	if lamps and lamps.curtains.move():
		return true
	var territory := _world.module(&"territory")
	if territory and territory.things.turns_near(eye, DOOR_NEAR):
		return true
	for door: Site.Door in _world.site.turning():
		if door.closed.origin.distance_squared_to(eye) < DOOR_NEAR * DOOR_NEAR:
			return true
	return false


## The round fields that a sight leaves of the picture: their radius and their distance from the middle, in heights of the view. ZERO = it shows all.
func _fields(weapons: Node) -> Vector2:
	var hud := _world.module(&"hud")
	var r: float = hud.sight_field() if hud else 0.0
	if r > 0.0:
		return Vector2(r + RING, 0.0)
	var f: Vector2 = weapons.binoculars.open_fields() if weapons else Vector2.ZERO
	return f + Vector2(RING, 0.0) if f.x > 0.0 else f


func _before_draw() -> void:
	var environment := _world.module(&"environment")
	var camera := get_tree().root.get_camera_3d()
	if environment == null or camera == null:
		return
	_wait -= get_process_delta_time()
	if _wait <= 0.0:
		_wait = LOOK
		_look()
	_follow()
	var weapons := _world.module(&"weapons")
	var scope: Scope = weapons.scope if weapons else null
	if environment.rests():      # under the map no question runs: with old answers all that houses hide was drawn again when the map closed
		return
	_hold = maxi(0, _hold - 1)
	var held := not enabled or _hold > 0 or (scope and scope.active) or _opens(camera.global_position)
	var size: Vector2i = environment.view.size
	var f := _fields(weapons)
	if f != _ring:
		_ring = f
		_page.mask(f.x, f.y)
	var at := camera.get_camera_transform()
	var ty := tan(deg_to_rad(camera.fov) / 2.0)
	var x := at.basis.x.normalized()
	var y := at.basis.y.normalized()
	var z := at.basis.z.normalized()
	var changes: String = _page.frame(at.origin.x, at.origin.y, at.origin.z, x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y, z.z, ty * size.x / size.y, ty, camera.near, camera.far, size.x, size.y, held)
	if changes.is_empty():
		return
	for word in changes.split(" "):
		var id := int(word)
		var on := id < 0
		if on:
			id = -id - 1
		if id == _city:
			_world.module(&"territory").city.behind = not on
		elif _parts.has(id):
			_show(_parts[id], on)


func stats() -> Dictionary:
	var hidden := 0
	for part: Part in _parts.values():
		hidden += int(part.hidden)
	return {"parts": _parts.size(), "hidden": hidden, "asked": int(_page.counts.asked)}
