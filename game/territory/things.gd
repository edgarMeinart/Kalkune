class_name TownThings
extends Node3D
## The things of the streets that fall and open (things.js of the old game): panels and posts of the fences, gates and
## wickets, lamp posts, poles, signs, bins, benches. The worker finds them in the rows of a tile
## (web/src/territory/thingKinds.js); here is their state.
##
## The number of a thing is the cell of 12.5 cm of its place: the server has no list of them. The page that simulates a
## car, or that fired the rocket, finds what falls and tells the server. The flight is each page's own; a page that comes
## later sees the thing on the ground.

## The energy that a car loses when it goes through (kJ), the bullet damage that fells it (0 = bullets do not), the part of
## the radius of a blast that fells it, its mass (kg). In the order of CLASSES of thingKinds.js.
const CLASSES: Array[Dictionary] = [
	{"title": "wire", "e": 0.6, "hp": 220, "blast": 0.4, "kg": 8, "surface": "metal", "thru": true},
	{"title": "mesh", "e": 1.5, "hp": 320, "blast": 0.55, "kg": 20, "surface": "metal", "thru": true},
	{"title": "rail", "e": 2.0, "hp": 260, "blast": 0.55, "kg": 25, "surface": "wood", "thru": true},
	{"title": "picket", "e": 2.5, "hp": 240, "blast": 0.8, "kg": 35, "surface": "wood", "thru": false},
	{"title": "sheet", "e": 5.0, "hp": 640, "blast": 0.8, "kg": 40, "surface": "metal", "thru": false},
	{"title": "brick", "e": 1500.0, "hp": 0, "blast": 0.45, "kg": 400, "surface": "brick", "thru": false},
	{"title": "concrete", "e": 1500.0, "hp": 0, "blast": 0.45, "kg": 500, "surface": "concrete", "thru": false},
	{"title": "post_wood", "e": 1.5, "hp": 300, "blast": 0.6, "kg": 12, "surface": "wood", "thru": false},
	{"title": "post_steel", "e": 3.0, "hp": 0, "blast": 0.55, "kg": 12, "surface": "metal", "thru": false},
	{"title": "lamp_steel", "e": 60.0, "hp": 0, "blast": 0.4, "kg": 180, "surface": "metal", "thru": false},
	{"title": "lamp_wood", "e": 80.0, "hp": 0, "blast": 0.4, "kg": 250, "surface": "wood", "thru": false},
	{"title": "lamp_concrete", "e": 150.0, "hp": 0, "blast": 0.35, "kg": 700, "surface": "concrete", "thru": false},
	{"title": "sign", "e": 3.0, "hp": 240, "blast": 0.7, "kg": 15, "surface": "metal", "thru": false},
	{"title": "signal", "e": 60.0, "hp": 0, "blast": 0.45, "kg": 200, "surface": "metal", "thru": false},
	{"title": "barrier", "e": 8.0, "hp": 400, "blast": 0.6, "kg": 60, "surface": "metal", "thru": false},
	{"title": "bin", "e": 1.2, "hp": 200, "blast": 0.8, "kg": 30, "surface": "metal", "thru": false},
	{"title": "bench", "e": 4.0, "hp": 400, "blast": 0.65, "kg": 40, "surface": "wood", "thru": false},
	{"title": "bollard", "e": 25.0, "hp": 0, "blast": 0.35, "kg": 90, "surface": "concrete", "thru": false},
	{"title": "cabinet", "e": 30.0, "hp": 0, "blast": 0.55, "kg": 120, "surface": "metal", "thru": false},
	# what lies loose (loose.gd)
	{"title": "barrel", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 22, "surface": "metal", "thru": false},
	{"title": "crate", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 30, "surface": "wood", "thru": false},
	{"title": "tyres", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 45, "surface": "soft", "thru": false},
	{"title": "frame", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 60, "surface": "metal", "thru": false},
	{"title": "planks", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 65, "surface": "wood", "thru": false},
	{"title": "iron", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 110, "surface": "metal", "thru": false},
	{"title": "trough", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 120, "surface": "metal", "thru": false},
	{"title": "sacks", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 120, "surface": "soft", "thru": false},
	{"title": "cart", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 180, "surface": "wood", "thru": false},
	{"title": "hay", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 240, "surface": "soft", "thru": false},
	{"title": "harrow", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 350, "surface": "metal", "thru": false},
	{"title": "logs", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 400, "surface": "wood", "thru": false},
	{"title": "haystack", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 450, "surface": "soft", "thru": false},
	{"title": "ring", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 600, "surface": "concrete", "thru": false},
	{"title": "seeder", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 650, "surface": "metal", "thru": false},
	{"title": "wreck", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 900, "surface": "metal", "thru": false},
	{"title": "trailer", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 950, "surface": "metal", "thru": false},
	{"title": "tractor", "e": 0.0, "hp": 0, "blast": 1.0, "kg": 1800, "surface": "metal", "thru": false},
]
enum { PANEL, POST, GATE, WICKET, THING, LOOSE }
const SURFACES: Array[String] = ["wood", "metal", "brick", "plaster", "soft"]      # of `squares`; concrete sounds as plaster
const SURFACE_OF: Dictionary[String, int] = {"wood": 0, "metal": 1, "brick": 2, "concrete": 3, "soft": 4}
const TURN := 2.6                 ## rad/s: a leaf
const DIRS := 64                  ## the directions of the wire format
const LIST := 48                  ## things in one message
const THICK := 0.08               ## m: the least half thickness of a box: a slow car stops in front of a thin panel
const FLY_MAX := 32
const FLY_S := 7.0                ## a body leaves the physics at rest or after this time
const V_BLAST := 9.0
const CAR_MIN := 0.4              ## m/s: a slower car fells nothing …
const PRESS_MIN := 0.01           ## … but one whose engine pushes against a thing: less than one step of the slowest start
const WITNESS := [0.4, 1.4]       ## s: a page near a blast of another player tells the server what still stands
const GRAZE := 0.05               ## m: a vehicle that overlaps a thing less than this at its side slides along it
const LAYER_DEBRIS := 32
const PARKED: Array[String] = ["wreck", "tractor"]      ## the classes that can be a parked vehicle (`hide_at`)
const PARKED_R := 1.2
const DUST: Dictionary[String, int] = {"wood": 0x7a5c3f, "metal": 0x8a8f90, "brick": 0x8c4a33, "concrete": 0xa9a69d}

## One loaded tile (or the roads of the site) with its things as runs of things.js.
class Layer:
	var key: String
	var tile: TownTile
	var rect: Rect2
	var ids: PackedFloat64Array
	var rows: PackedFloat32Array
	var pieces: PackedInt32Array
	var solids: PackedFloat32Array
	var leaves: PackedFloat32Array
	var spans: PackedFloat64Array
	var across: int
	var start: PackedInt32Array
	var of: PackedInt32Array
	var order: PackedInt32Array
	var squares: PackedFloat32Array
	var shape_of: Dictionary[int, Array] = {}      ## thing -> [[body, first shape, shapes], …]
	var doors: Dictionary[int, Array] = {}         ## thing -> its leaves
	var at0: Dictionary[int, Array] = {}           ## a thing that lies -> the motion of each piece
	var cable: ShaderMaterial = null

class Leaf:
	var layer: Layer
	var thing: int                ## its place in the layer
	var id: int
	var wicket: bool
	var first: bool               ## the leaf that sounds
	var entry: int
	var row: int
	var hinge: Vector3
	var yaw: float
	var open_angle: float
	var box: AABB
	var rel: Transform3D
	var angle := 0.0
	var target := 0.0
	var body: StaticBody3D

	func pose() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, yaw + angle), hinge)

class Flight:
	var layer: Layer
	var thing: int
	var piece: int
	var body: RigidBody3D
	var start: Transform3D        ## of the body
	var time := 0.0
	var speed := 0.0

## Told to the server: `[id, direction, …]`, the speed of the push.
signal fell_here(list: Array, speed: float)
signal gate_used(id: int, open: bool)
signal changed

var layers: Dictionary[String, Layer] = {}
var fell: Dictionary[int, int] = {}      ## id -> direction; also of tiles that are not loaded
var gates: Dictionary[int, int] = {}     ## id -> 1 open
var flying: Array[Flight] = []
var loose := LooseThings.new(self)
var places: Array[Vector2] = []          ## the places (x, z) of parked vehicles whose thing does not show (`hide_at`)

var _world: World
var _shapes: Dictionary[Vector3, BoxShape3D] = {}
var _moving: Array[Leaf] = []
var _told: Array = []
var _told_speed := 0.0
var _waits: Array[Array] = []
var _clock := 0.0
var _hidden: Dictionary[int, bool] = {}  ## the things at `places` in the loaded tiles


func setup(world: World) -> void:
	_world = world
	loose.setup(world)
	add_child(loose)


static func id_of(x: float, z: float) -> int:
	return floori((x + 4352.0) * 8.0) * 65536 + floori((z + 2304.0) * 8.0)


static func place_of(id: int) -> Vector2:
	return Vector2((id / 65536 + 0.5) / 8.0 - 4352.0, (id % 65536 + 0.5) / 8.0 - 2304.0)


## The direction (rad, from +x to +z) as the number of the wire format.
static func dir_of(x: float, z: float) -> int:
	return posmod(roundi(atan2(z, x) / TAU * DIRS), DIRS)


# ---------------------------------------------------------------- the tiles

## `queue` = null builds the bodies at once.
func add(tile: TownTile, pack: Pack, queue: TownSquares = null) -> void:
	var t: Dictionary = tile.doc.things
	var l := Layer.new()
	l.key = tile.key
	l.tile = tile
	l.rect = tile.rect
	l.ids = pack.bytes(t.ids).to_float64_array()
	l.rows = pack.floats(t.things)
	l.pieces = pack.ints(t.pieces)
	l.solids = pack.floats(t.solids)
	l.leaves = pack.floats(t.leaves)
	l.spans = pack.bytes(t.spans).to_float64_array()
	l.across = int(t.across)
	l.start = pack.ints(t.start)
	l.of = pack.ints(t.of)
	l.order = pack.ints(t.order)
	l.squares = pack.floats(t.squares)
	layers[tile.key] = l
	for q in l.squares.size() / 6:
		if queue:
			queue.add(l.squares[q * 6], l.squares[q * 6 + 1], [l, q])
		else:
			build(l, q)


## The tractor or the car of the map at `p` is a vehicle now, or that vehicle went: the thing does not show and is not solid. It is found by its place, so the
## tiles know nothing of vehicles. Also for tiles that come later.
func hide_at(p: Vector2, hidden: bool) -> void:
	var had := places.find(p)
	if hidden == (had >= 0):
		return
	if hidden:
		places.append(p)
	else:
		places.remove_at(had)
	for l: Layer in layers.values():
		var n := _parked_at(l, p)
		if n >= 0:
			_hide(l, n, hidden)


func show_all() -> void:
	for p in places.duplicate():
		hide_at(p, false)


## The car or the tractor that stands at `p`, or −1. The place of a vehicle is between its axles: up to 0.7 m from the foot of the thing.
func _parked_at(l: Layer, p: Vector2) -> int:
	var best := -1
	var least := PARKED_R
	for t in near(p.x, p.y, 3.0, [l]):
		var n: int = t[1]
		var d := Vector2(l.rows[n * 14 + 2], l.rows[n * 14 + 4]).distance_to(p)
		if d < least and class_of(l, n).title in PARKED:
			least = d
			best = n
	return best


func _hide(l: Layer, n: int, hidden: bool) -> void:
	var id := int(l.ids[n])
	if hidden:
		if loose.props.has(id) or loose.poses.has(id):      # somebody pushed it before it was a vehicle
			loose.reset(id)
		_hidden[id] = true
		_set_solid(l, n, false)
		_wipe(l, n)
		for piece in _pieces(l, n):
			_put(l, piece[0], piece[1], Transform3D(Basis.from_scale(Vector3.ZERO), _at(l, n)))
		return
	_hidden.erase(id)
	_set_solid(l, n, true)
	for piece in _pieces(l, n):
		_put(l, piece[0], piece[1], piece[2])


## What players changed shows before the tile does.
func restore_state(tile: TownTile) -> void:
	var l := layers[tile.key]
	for p in places:
		var n := _parked_at(l, p)
		if n >= 0:
			_hide(l, n, true)
	for id: int in fell:
		var n := _index(l, id)
		if n >= 0:
			_lay(l, n, fell[id])
	for id: int in gates:
		var n := _index(l, id)
		if n >= 0 and not _down(l, n):
			for leaf in _leaves(l, n):
				leaf.angle = leaf.open_angle if gates[id] else 0.0
				leaf.target = leaf.angle
				_stand(leaf)
	loose.restore(l)
	_cut_wires(l)


func remove(key: String) -> void:
	var l: Layer = layers.get(key)
	if l == null:
		return
	for f in flying.duplicate():
		if f.layer == l:
			_end(f)
	loose.remove(l)
	_moving = _moving.filter(func(leaf: Leaf) -> bool: return leaf.layer != l)
	l.doors.clear()      # the leaves know their layer: a ring of references is never freed
	layers.erase(key)
	changed.emit()


func _exit_tree() -> void:
	for key: String in layers.keys():
		remove(key)


func _index(l: Layer, id: int) -> int:
	var n := l.ids.bsearch(id)
	return n if n < l.ids.size() and int(l.ids[n]) == id else -1


## [layer, place in it] of a thing, or [].
func _find(id: int) -> Array:
	for l: Layer in layers.values():
		var n := _index(l, id)
		if n >= 0:
			return [l, n]
	return []


## It is not where the tile has it.
func _down(l: Layer, n: int) -> bool:
	var id := int(l.ids[n])
	return fell.has(id) or loose.poses.has(id) or _hidden.has(id)


func class_of(l: Layer, n: int) -> Dictionary:
	return CLASSES[int(l.rows[n * 14])]


func _at(l: Layer, n: int) -> Vector3:
	return Vector3(l.rows[n * 14 + 2], l.rows[n * 14 + 3], l.rows[n * 14 + 4])


## The boxes of a thing: [transform, half size].
func boxes(l: Layer, n: int) -> Array[Array]:
	var out: Array[Array] = []
	var first := int(l.rows[n * 14 + 10])
	for k in int(l.rows[n * 14 + 11]):
		var o := (first + k) * 10
		out.append([Transform3D(Basis(Quaternion(l.solids[o + 6], l.solids[o + 7], l.solids[o + 8], l.solids[o + 9]).normalized()), Vector3(l.solids[o], l.solids[o + 1], l.solids[o + 2])),
			Vector3(l.solids[o + 3], l.solids[o + 4], l.solids[o + 5])])
	for leaf in _leaves(l, n):
		out.append([leaf.pose().translated_local(leaf.box.get_center()), leaf.box.size / 2.0])
	return out


## The layers that a way comes nearer to than `pad` m, in their order.
func _layers_on(from: Vector3, to: Vector3, pad: float) -> Array[Layer]:
	var out: Array[Layer] = []
	var flat := Rect2(Vector2(from.x, from.z), Vector2.ZERO).expand(Vector2(to.x, to.z)).grow(pad)
	for l: Layer in layers.values():
		if not l.ids.is_empty() and flat.intersects(l.rect):
			out.append(l)
	return out


## The things whose squares the circle touches: [[layer, place], …], each once.
func near(x: float, z: float, r: float, among: Array = layers.values()) -> Array[Array]:
	var out: Array[Array] = []
	for l: Layer in among:
		if l.ids.is_empty() or not l.rect.grow(r + 3.0).has_point(Vector2(x, z)):
			continue
		var seen: Dictionary[int, bool] = {}
		var lo := Vector2i(((Vector2(x, z) - Vector2(r, r) - l.rect.position) / 8.0).floor()).clampi(0, l.across - 1)
		var hi := Vector2i(((Vector2(x, z) + Vector2(r, r) - l.rect.position) / 8.0).floor()).clampi(0, l.across - 1)
		for i in range(lo.x, hi.x + 1):
			for k in range(lo.y, hi.y + 1):
				for q in range(l.start[i * l.across + k], l.start[i * l.across + k + 1]):
					var n := l.of[q]
					if not seen.has(n):
						seen[n] = true
						out.append([l, n])
	return out


## Thing `id` lies on the ground.
func is_down(id: int) -> bool:
	return fell.has(id)


# ---------------------------------------------------------------- the collision

## Builds the body of one square: one box for each thing. Shapes with the same size are one shape.
func build(l: Layer, q: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = TownTile.LAYER_THINGS
	body.collision_mask = 0
	body.set_meta("surface", SURFACES[int(l.squares[q * 6 + 2])])
	body.set_meta("see_through", l.squares[q * 6 + 3] > 0.5)
	var of := PackedInt32Array()
	var ids := PackedInt64Array()
	for k in int(l.squares[q * 6 + 5]):
		var n := l.order[int(l.squares[q * 6 + 4]) + k]
		var first := of.size()
		var o := int(l.rows[n * 14 + 10])
		for b in int(l.rows[n * 14 + 11]):
			var s := (o + b) * 10
			var size := Vector3(l.solids[s + 3], l.solids[s + 4], maxf(THICK, l.solids[s + 5])) * 2.0
			var place := Transform3D(Basis(Quaternion(l.solids[s + 6], l.solids[s + 7], l.solids[s + 8], l.solids[s + 9]).normalized()), Vector3(l.solids[s], l.solids[s + 1], l.solids[s + 2]))
			PhysicsServer3D.body_add_shape(body.get_rid(), _box(size).get_rid(), place, _down(l, n))
			of.append(n)
			ids.append(int(l.ids[n]))
		if of.size() > first:
			l.shape_of.get_or_add(n, []).append([body, first, of.size() - first])
		for leaf in _leaves(l, n):
			_solid_leaf(leaf)
	body.set_meta("things", ids)      # not the places in the layer: a better load of the tile has others while this body still stands
	l.tile.add_child(body)


func _box(size: Vector3) -> BoxShape3D:
	var key := size.snappedf(0.001)
	if not _shapes.has(key):
		var shape := BoxShape3D.new()
		shape.size = key
		_shapes[key] = shape
	return _shapes[key]


func _solid_leaf(leaf: Leaf) -> void:
	if leaf.body:
		return
	var node := CollisionShape3D.new()
	node.shape = _box(leaf.box.size.max(Vector3.ONE * 0.04))
	node.position = leaf.box.get_center()
	leaf.body = StaticBody3D.new()
	leaf.body.collision_layer = 0 if fell.has(leaf.id) else Site.LAYER_DOORS
	leaf.body.collision_mask = 0
	leaf.body.set_meta("surface", class_of(leaf.layer, leaf.thing).surface)
	leaf.body.set_meta("gate", leaf)
	leaf.body.add_child(node)
	leaf.body.transform = leaf.pose()
	leaf.layer.tile.add_child(leaf.body)


func _set_solid(l: Layer, n: int, on: bool) -> void:
	for e: Array in l.shape_of.get(n, []):
		for k in e[2]:
			PhysicsServer3D.body_set_shape_disabled(e[0].get_rid(), e[1] + k, not on)
	for leaf: Leaf in l.doors.get(n, []):
		if leaf.body:
			leaf.body.collision_layer = Site.LAYER_DOORS if on else 0


## The number of the thing that a ray met (`intersect_ray`), or -1.
func thing_of(hit: Dictionary) -> int:
	var body: Object = hit.get("collider")
	if body == null:
		return -1
	if body.has_meta("gate"):
		return (body.get_meta("gate") as Leaf).id
	return body.get_meta("things")[hit.shape] if body.has_meta("things") else -1


func strength(id: int) -> float:
	var at := _find(id)
	return class_of(at[0], at[1]).hp if at else 0.0


# ---------------------------------------------------------------- the gates

func _leaves(l: Layer, n: int) -> Array:
	var count := int(l.rows[n * 14 + 13])
	if count == 0:
		return []
	if l.doors.has(n):
		return l.doors[n]
	var list: Array = []
	for k in count:
		var o := (int(l.rows[n * 14 + 12]) + k) * 25
		var leaf := Leaf.new()
		leaf.layer = l
		leaf.thing = n
		leaf.id = int(l.ids[n])
		leaf.wicket = int(l.rows[n * 14 + 1]) == WICKET
		leaf.first = k == 0
		leaf.entry = int(l.leaves[o])
		leaf.row = int(l.leaves[o + 1])
		leaf.hinge = Vector3(l.leaves[o + 2], l.leaves[o + 3], l.leaves[o + 4])
		leaf.yaw = l.leaves[o + 5]
		leaf.open_angle = l.leaves[o + 6]
		var lo := Vector3(l.leaves[o + 7], l.leaves[o + 8], l.leaves[o + 9])
		leaf.box = AABB(lo, Vector3(l.leaves[o + 10], l.leaves[o + 11], l.leaves[o + 12]) - lo)
		leaf.rel = Transform3D(Vector3(l.leaves[o + 13], l.leaves[o + 14], l.leaves[o + 15]), Vector3(l.leaves[o + 16], l.leaves[o + 17], l.leaves[o + 18]), Vector3(l.leaves[o + 19], l.leaves[o + 20], l.leaves[o + 21]),
			Vector3(l.leaves[o + 22], l.leaves[o + 23], l.leaves[o + 24]))
		leaf.angle = leaf.open_angle if is_open(leaf) else 0.0
		leaf.target = leaf.angle
		list.append(leaf)
	l.doors[n] = list
	return list


## A gate is closed until a player opens it, a wicket stands open.
func is_open(leaf: Leaf) -> bool:
	return gates.get(leaf.id, 1 if leaf.wicket else 0) == 1


func _stand(leaf: Leaf) -> void:
	_put(leaf.layer, leaf.entry, leaf.row, leaf.pose() * leaf.rel)
	if leaf.body:
		leaf.body.transform = leaf.pose()


## The own player opens or closes the gate of a leaf.
func use(leaf: Leaf) -> void:
	var open := not is_open(leaf)
	set_gate(leaf.id, open)
	gate_used.emit(leaf.id, open)


## A door or a gate turns nearer than `reach`.
func turns_near(at: Vector3, reach: float) -> bool:
	return _moving.any(func(leaf: Leaf) -> bool: return leaf.hinge.distance_squared_to(at) < reach * reach)


func set_gate(id: int, open: bool) -> void:
	gates[id] = 1 if open else 0
	var at := _find(id)
	if at.is_empty() or fell.has(id):
		return
	for leaf: Leaf in _leaves(at[0], at[1]):
		leaf.target = leaf.open_angle if open else 0.0
		if leaf.angle != leaf.target and leaf not in _moving:
			_moving.append(leaf)
			if leaf.first:
				_sound("door_creak", leaf.hinge + Vector3.UP * 0.8, 0.8)


# ---------------------------------------------------------------- what falls

func _put(l: Layer, entry: int, row: int, at: Transform3D) -> void:
	var multi := l.tile.parts[entry]
	multi.set_instance_transform(row, at)
	for own: MultiMesh in multi.get_meta("more", []):
		own.set_instance_transform(row, at)


func _pieces(l: Layer, n: int) -> Array[Array]:
	var out: Array[Array] = []      # [entry, row, where it stands, box]
	var solids := boxes(l, n)
	if int(l.rows[n * 14 + 13]) > 0:
		for leaf: Leaf in _leaves(l, n):
			out.append([leaf.entry, leaf.row, leaf.pose() * leaf.rel, solids[out.size()]])
		return out
	var first := int(l.rows[n * 14 + 8])
	for k in int(l.rows[n * 14 + 9]):
		var entry := l.pieces[(first + k) * 2]
		var row := l.pieces[(first + k) * 2 + 1]
		out.append([entry, row, _home(l, entry, row), solids[0]])
	return out


## Where a row stands when nothing fell: from the buffer of the worker.
func _home(l: Layer, entry: int, row: int) -> Transform3D:
	var multi := l.tile.parts[entry]
	if not multi.has_meta("home"):
		multi.set_meta("home", multi.buffer)
	var b: PackedFloat32Array = multi.get_meta("home")
	var o := row * 16
	return Transform3D(Vector3(b[o], b[o + 4], b[o + 8]), Vector3(b[o + 1], b[o + 5], b[o + 9]), Vector3(b[o + 2], b[o + 6], b[o + 10]), Vector3(b[o + 3], b[o + 7], b[o + 11]))


func _light(l: Layer, entry: int, row: int, on: bool) -> void:
	for multi: MultiMesh in [l.tile.parts[entry]] + l.tile.parts[entry].get_meta("more", []):
		var c := multi.get_instance_color(row)
		c.a = 1.0 if on else 0.0
		multi.set_instance_color(row, c)


func _ground(x: float, z: float, y: float) -> float:
	var hit := _world.ray(Vector3(x, y + 1.6, z), Vector3(x, y - 10.4, z), Site.LAYER_WORLD)
	return hit.position.y if hit else y


## The motion that lays a thing flat: it turns about its foot, to the side of its face that is nearer to the push.
func _flat(l: Layer, n: int, box: Array, dir: int) -> Transform3D:
	var a := float(dir) / DIRS * TAU
	var push := Vector3(cos(a), 0, sin(a))
	var kind := int(l.rows[n * 14 + 1])
	var turn: Transform3D = box[0]
	var half: Vector3 = box[1]
	var w := (turn.basis.z * Vector3(1, 0, 1)).normalized()
	if kind == POST or w == Vector3.ZERO:
		w = push
	elif w.dot(push) < 0.0:
		w = -w
	var h := 2.0 * half.y
	var foot := turn.origin
	foot.y = turn.origin.y - half.y if kind == GATE or kind == WICKET else l.rows[n * 14 + 3]
	var y0 := _ground(foot.x, foot.z, foot.y)
	var y1 := _ground(foot.x + w.x * h, foot.z + w.z * h, y0)
	var tilt := PI / 2.0 - atan2(y1 - y0, h)
	return Transform3D(Basis(Vector3.UP.cross(w).normalized(), tilt), Vector3(foot.x, y0 + half.z + 0.02, foot.z)) * Transform3D(Basis.IDENTITY, -foot)


func _rest(l: Layer, n: int, k: int, motion: Transform3D) -> void:
	var piece: Array = _pieces(l, n)[k]
	_put(l, piece[0], piece[1], motion * piece[2])
	l.at0.get_or_add(n, []).append([motion, piece[3]])
	changed.emit()


func _lay(l: Layer, n: int, dir: int) -> void:
	_set_solid(l, n, false)
	var list := _pieces(l, n)
	for k in list.size():
		_light(l, list[k][0], list[k][1], false)
		_rest(l, n, k, _flat(l, n, list[k][3], dir))


## The thing `id` lies now, felled in the direction `dir` with `speed` (m/s). True when it stood before.
func down(id: int, dir: int, speed: float) -> bool:
	if fell.has(id):
		return false
	fell[id] = dir
	var at := _find(id)
	if at:
		var a := float(dir) / DIRS * TAU
		_knock(at[0], at[1], Vector3(cos(a), 0, sin(a)), speed)
	for l: Layer in layers.values():
		_cut_wires(l)
	return true


## The thing `id` stands again.
func up(id: int) -> void:
	if not fell.erase(id):
		return
	var at := _find(id)
	if at:
		var l: Layer = at[0]
		var n: int = at[1]
		for f in flying.duplicate():
			if f.layer == l and f.thing == n:
				_end(f)
		l.at0.erase(n)
		for leaf: Leaf in _leaves(l, n):
			leaf.angle = leaf.open_angle if is_open(leaf) else 0.0
			leaf.target = leaf.angle
			_stand(leaf)
		for piece in _pieces(l, n):
			_put(l, piece[0], piece[1], piece[2])
			_light(l, piece[0], piece[1], true)
		_set_solid(l, n, true)
		changed.emit()
	for l: Layer in layers.values():
		_cut_wires(l)


func _knock(l: Layer, n: int, way: Vector3, speed: float) -> void:
	var c := class_of(l, n)
	_set_solid(l, n, false)
	var list := _pieces(l, n)
	var middle: Vector3 = list[0][3][0].origin if list else _at(l, n)
	_wipe(l, n)
	var seen := middle.distance_to(_world.player.camera.global_position) < 150.0
	for k in list.size():
		_light(l, list[k][0], list[k][1], false)
		if seen and flying.size() < FLY_MAX:
			_fly(l, n, k, list[k], c, way, speed)
		else:
			_rest(l, n, k, _flat(l, n, list[k][3], dir_of(way.x, way.z)))
	if not seen:
		return
	var loud := clampf(0.35 + speed / 25.0, 0.35, 1.0)
	_sound({"wood": "hit_wood", "metal": "hit_metal"}.get(c.surface, "wall_debris"), middle, loud)
	if c.e > 2.0:
		_sound("car_crash", middle, loud * (0.6 if c.e > 50.0 else 0.3))
	var fx := _world.module(&"fx")
	if fx and fx.get("marks"):
		var push := Vector3(way.x, 0.35, way.z) * minf(8.0, 1.5 + speed * 0.5)
		var color: int = DUST[c.surface]
		if not c.thru:
			fx.particles({"n": 6 if c.surface == "metal" else 18, "p": middle, "v": push, "spread": 2.5, "jitter": 0.4, "tile": 4, "color": color, "size": [0.06, 0.05], "life": [0.8, 1.6], "gravity": 1.0, "drag": 0.4, "spin": 10.0, "hold": true})
		if c.surface in ["brick", "concrete"]:
			fx.particles({"n": 10, "p": middle, "v": push, "spread": 1.5, "jitter": 0.6, "tile": 1, "color": color, "size": [0.5, 1.8], "alpha": 0.35, "life": [1.2, 2.4], "drag": 1.6})
	if list.any(func(p: Array) -> bool: return has_lamp(l.tile.doc.entries[p[0]].part)):      # not an old pole or a mast without a lamp
		var top := _at(l, n) + Vector3.UP * l.rows[n * 14 + 6] * 0.95
		if fx and fx.get("marks"):
			fx.electric(top, Vector3.UP, 1.0, 0.8, 1.2)
		_sound("spark", top, 0.9)
		_sound("glass_break", top, 0.6)


## The parts with the glass of a lamp (k16_town_lamp, k16_dt_st_lamp).
static func has_lamp(part: String) -> bool:
	return part == "pole" or part.begins_with("lamp_")


## The bullet holes in a thing that falls would stay in the air.
func _wipe(l: Layer, n: int) -> void:
	for leaf: Leaf in _leaves(l, n):
		var holes := leaf.body.get_node_or_null(^"Holes") if leaf.body else null
		if holes:
			holes.free()
	var fx := _world.module(&"fx")
	if fx == null or fx.get("marks") == null:
		return
	var solids := boxes(l, n)
	fx.marks.wipe(func(p: Vector3) -> bool:
		for box in solids:
			var q: Vector3 = ((box[0] as Transform3D).affine_inverse() * p).abs() - (box[1] as Vector3)
			if maxf(q.x, maxf(q.y, q.z)) < 0.1:
				return true
		return false)


## A piece flies: a body with its box, drawn by one instance of its own.
func _fly(l: Layer, n: int, k: int, piece: Array, c: Dictionary, way: Vector3, speed: float) -> void:
	var turn: Transform3D = piece[3][0]
	var half: Vector3 = piece[3][1]
	var h := 2.0 * half.y
	var tall := h > 3.0
	var push := minf(14.0, speed) * clampf(sqrt(60.0 / c.kg), 0.25, 1.0)
	# a post turns about its foot, a panel also flies
	var spin := 0.7 + 0.12 * push if tall else minf(6.0, 1.0 + push / h)
	var along := spin * half.y if tall else maxf(push * 0.9, 1.0)
	var f := Flight.new()
	f.layer = l
	f.thing = n
	f.piece = k
	f.speed = speed
	f.start = turn.translated(Vector3.UP * 0.06)
	f.body = RigidBody3D.new()
	f.body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	f.body.mass = c.kg
	f.body.collision_layer = LAYER_DEBRIS
	f.body.collision_mask = Site.LAYER_WORLD | Chassis.LAYER_SHELL      # the vehicle pushes it, and does not feel it (Chassis.MEETS)
	f.body.linear_damp = 0.1
	f.body.angular_damp = 0.35
	f.body.continuous_cd = true
	f.body.transform = f.start
	f.body.linear_velocity = Vector3(way.x * along, 0.0 if tall else 0.8 + 0.16 * push, way.z * along)
	f.body.angular_velocity = Vector3(way.z * spin, 0.0 if tall else (randf() - 0.5) * push * 0.3, -way.x * spin)
	var shape := CollisionShape3D.new()
	shape.shape = _box(Vector3(half.x * 0.96, half.y * 0.98, maxf(0.03, half.z * 0.8)) * 2.0)
	f.body.add_child(shape)
	picture(l, piece, turn, f.body)
	_put(l, piece[0], piece[1], Transform3D(Basis.from_scale(Vector3.ZERO), turn.origin))
	add_child(f.body)
	flying.append(f)


## The picture of a piece as nodes of its own under `body`, whose frame was `frame` when the piece stood at its place.
func picture(l: Layer, piece: Array, frame: Transform3D, body: Node3D) -> Array[Node]:
	var out: Array[Node] = []
	var from := l.tile.parts[piece[0]]
	for own: MultiMesh in [from] + from.get_meta("more", []):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = own.mesh
		multi.instance_count = 1
		multi.set_instance_transform(0, frame.affine_inverse() * (piece[2] as Transform3D))
		multi.set_instance_color(0, own.get_instance_color(piece[1]))
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		for shown in l.tile.instances:
			if shown.multimesh == own:
				node.material_override = shown.material_override
				node.layers = Occlusion.layers_of(shown)
		body.add_child(node)
		out.append(node)
	return out


## The bounds of a part of the tile hold a row at `at`: else it is not drawn when its old place is out of the view.
func widen(l: Layer, entry: int, at: Vector3) -> void:
	var multi := l.tile.parts[entry]
	for own: MultiMesh in [multi] + multi.get_meta("more", []):
		if own.mesh:
			own.custom_aabb = own.custom_aabb.merge(AABB(at, Vector3.ZERO).grow(own.mesh.get_aabb().get_longest_axis_size() * 1.5))


func _end(f: Flight) -> void:
	flying.erase(f)
	f.body.queue_free()


## The wires of a span go with the first of its 2 posts that falls.
func _cut_wires(l: Layer) -> void:
	var bits := PackedInt32Array()
	bits.resize(8)
	var any := false
	for s in mini(256, l.spans.size() / 2):
		if fell.has(int(l.spans[s * 2])) or fell.has(int(l.spans[s * 2 + 1])):
			bits[s / 32] |= 1 << (s % 32)
			any = true
	if not any and l.cable == null:
		return
	for node in l.tile.meshes:
		if node.get_meta("layer") == "cable":
			if l.cable == null:
				l.cable = node.material_override.duplicate()
			node.material_override = l.cable
	if l.cable:
		l.cable.set_shader_parameter("felled", bits)


# ---------------------------------------------------------------- what fells them

func _tell(id: int, dir: int, speed: float) -> void:
	_told.append_array([id, dir])
	_told_speed = maxf(_told_speed, speed)


## The speed (m/s) that a vehicle keeps when it goes through a thing of class `c`; -1 = the thing stops it. What needs
## no more than `shove` of the vehicle falls by the push of the engine: the vehicle only gives it its speed. It turns about its foot, so its middle
## gets half of it.
static func through(c: Dictionary, kind: VehicleKind, speed: float) -> float:
	if c.e <= kind.shove:
		return maxf(speed * kind.mass / (kind.mass + 0.5 * c.kg), speed - kind.shove_loss)
	var rest: float = speed * speed - 2000.0 * c.e / kind.mass
	return -1.0 if rest < 0.0 else sqrt(rest)


## How a turned box and the box of a vehicle that moves with `velocity` lie in each other, seen from above: ZERO = apart, else the
## direction from the vehicle to the thing in which it came in. That is not the one of the least overlap: after one quick step a thin
## post is deeper in the nose than its distance to the side. `side` = the side axis of the vehicle, `size` = its half width and length.
static func meet(car: Vector2, side: Vector2, size: Vector2, velocity: Vector2, box: Array) -> Vector2:
	var half: Vector3 = box[1]
	var at: Transform3D = box[0]
	var a := Vector2(at.basis.x.x, at.basis.x.z).normalized()
	var d := Vector2(at.origin.x, at.origin.z) - car
	var least := INF
	var soonest := INF
	var near_side := Vector2.ZERO
	var out := Vector2.ZERO
	for n: Vector2 in [side, Vector2(-side.y, side.x), a, Vector2(-a.y, a.x)]:
		var reach := size.x * absf(n.dot(side)) + size.y * absf(n.y * side.x - n.x * side.y) + half.x * absf(n.dot(a)) + half.z * absf(n.y * a.x - n.x * a.y)
		var off := d.dot(n)
		var over := reach - absf(off)
		if over <= 0.0:
			return Vector2.ZERO
		var way := -n if off < 0.0 else n
		if over < least:
			least = over
			near_side = way
		var closing := velocity.dot(way)
		if closing > 0.0 and over / closing < soonest:
			soonest = over / closing
			out = way
	return near_side if least < GRAZE or out == Vector2.ZERO else out


## Each physics step of a vehicle that this page simulates: it goes through what is weaker than its push, before the physics
## touches the box. `size`: half width, half length, the lowest and the highest y of what it hits; `pushes`: the engine pushes, so a
## vehicle that stands at a fence can also press it down; `turning` (rad/s): the nose of a long hull goes sideways in a turn.
## Returns its new velocity.
func drive(at: Transform3D, velocity: Vector3, kind: VehicleKind, size: Vector4, delta: float, pushes := false, turning := 0.0) -> Vector3:
	loose.spin = 0.0
	var speed := Vector2(velocity.x, velocity.z).length()
	var side := Vector2(at.basis.x.x, at.basis.x.z)
	if speed < (PRESS_MIN if pushes else CAR_MIN) or side.length() < 0.3:      # it lies on its side
		return velocity
	side = side.normalized()
	# a hull that leans (in a ditch, on a slope) reaches further with its upper edge, and its low end is lower
	var nods := absf(at.basis.z.y)
	var tilts := absf(at.basis.x.y)
	size = Vector4(size.x + size.w * tilts, size.y + size.w * nods, size.z - size.y * nods - size.x * tilts, size.w + size.y * nods + size.x * tilts)
	var along := Vector2(-side.y, side.x)
	var car := Vector2(at.origin.x + velocity.x * delta * 1.5, at.origin.z + velocity.z * delta * 1.5)
	var wide := Vector2(size.x, size.y).length() + 0.1
	for t in near(car.x, car.y, size.y + 0.46):
		var l: Layer = t[0]
		var n: int = t[1]
		var o := n * 14
		if Vector2(l.rows[o + 2], l.rows[o + 4]).distance_squared_to(car) > (wide + l.rows[o + 7]) ** 2 or _down(l, n):
			continue
		if int(l.rows[o + 1]) == LOOSE:
			if _meets_loose(l, n, at, car, side, size, velocity):
				loose.wake(l, n)
			continue
		var c := class_of(l, n)
		var least := PRESS_MIN if pushes and c.e <= kind.shove else CAR_MIN
		for box in boxes(l, n):
			var middle: Vector3 = box[0].origin
			if middle.y - box[1].y > at.origin.y + size.w or middle.y + box[1].y < at.origin.y + size.z:
				continue
			var to := Vector2(middle.x, middle.z) - car
			var arm := side * clampf(to.dot(side), -size.x, size.x) + along * clampf(to.dot(along), -size.y, size.y)
			var moves := Vector2(velocity.x, velocity.z)
			if c.e <= kind.shove:
				moves += turning * Vector2(arm.y, -arm.x)
			var way := meet(car, side, Vector2(size.x, size.y), moves, box)
			if way == Vector2.ZERO or moves.dot(way) < least:
				continue
			var into := velocity.x * way.x + velocity.z * way.y
			into = maxf(0.0, into)
			var left := through(c, kind, into)
			if left < 0.0:
				continue
			speed = Vector2(velocity.x, velocity.z).length()
			velocity.x -= way.x * (into - left)
			velocity.z -= way.y * (into - left)
			var push := Vector2(velocity.x, velocity.z)
			if push.dot(way) < CAR_MIN:
				push = way
			var id := int(l.ids[n])
			var dir := dir_of(push.x, push.y)
			if down(id, dir, speed):
				_tell(id, dir, speed)
			break
	return loose.drive(car, at.origin.y, side, velocity, kind, size, turning)


func _meets_loose(l: Layer, n: int, at: Transform3D, car: Vector2, side: Vector2, size: Vector4, velocity: Vector3) -> bool:
	for box in boxes(l, n):
		var y: float = box[0].origin.y
		if y - box[1].y <= at.origin.y + size.w and y + box[1].y >= at.origin.y + LooseThings.LOW and meet(car, side, Vector2(size.x, size.y), Vector2(velocity.x, velocity.z), box) != Vector2.ZERO:
			return true
	return false


## An explosion. `own` = this page tells the server what falls; else it waits for the page that does.
func blast(at: Vector3, radius: float, own: bool) -> void:
	if own:
		_blast_now(at, radius)
	else:
		_waits.append([_clock + randf_range(WITNESS[0], WITNESS[1]), at, radius])


func _blast_now(at: Vector3, radius: float, own := true) -> void:
	if own:
		loose.blast(at, radius)
	for t in near(at.x, at.z, radius):
		var l: Layer = t[0]
		var n: int = t[1]
		if _down(l, n) or int(l.rows[n * 14 + 1]) == LOOSE:
			continue
		var best := INF
		var list := boxes(l, n)
		for box in list:
			var p: Vector3 = (box[0] as Transform3D).affine_inverse() * at
			best = minf(best, (p.abs() - (box[1] as Vector3)).max(Vector3.ZERO).length())
		if best > radius * class_of(l, n).blast:
			continue
		var way: Vector3 = list[0][0].origin - at
		var dir := dir_of(way.x, way.z)
		if down(int(l.ids[n]), dir, V_BLAST):
			_tell(int(l.ids[n]), dir, V_BLAST)


## What a bullet wears on its way (it flies through wire, mesh, rails): [[id, the damage that fells it], …].
func thru(from: Vector3, to: Vector3) -> Array:
	var out: Array = []
	var seen: Dictionary[int, bool] = {}
	var length := from.distance_to(to)
	var way := (to - from) / maxf(length, 1e-6)
	var s := 0.0
	var among := _layers_on(from, to, 4.0)
	while among:
		var p := from + way * minf(s, length)
		for t in near(p.x, p.z, 0.5, among):
			var l: Layer = t[0]
			var n: int = t[1]
			var id := int(l.ids[n])
			if seen.has(id) or fell.has(id):
				continue
			seen[id] = true
			var c := class_of(l, n)
			if not c.thru:
				continue
			for box in boxes(l, n):
				var back := (box[0] as Transform3D).affine_inverse()
				var half: Vector3 = (box[1] as Vector3).max(Vector3.ONE * 0.02)
				if AABB(-half, half * 2.0).intersects_segment(back * from, back * to) != null:
					out.append([id, c.hp])
					break
		if s >= length:
			return out
		s += 4.0
	return out


# ---------------------------------------------------------------- the server

func set_server(town: Dictionary) -> void:
	loose.set_server(town.get("loose", []))
	gates.clear()
	for e: Array in town.get("gate", []):
		gates[int(e[0])] = int(e[1])
	for l: Layer in layers.values():
		for list: Array in l.doors.values():
			for leaf: Leaf in list:
				leaf.angle = leaf.open_angle if is_open(leaf) else 0.0
				leaf.target = leaf.angle
				if not fell.has(leaf.id):
					_stand(leaf)
	_moving.clear()
	var lies: Dictionary[int, int] = {}
	var f: Array = town.get("fell", [])
	for k in range(0, f.size() - 1, 2):
		lies[int(f[k])] = int(f[k + 1])
	for id: int in fell.keys():
		if not lies.has(id):
			up(id)
	for id: int in lies:
		if fell.has(id):
			continue
		fell[id] = lies[id]
		var at := _find(id)
		if at:
			_lay(at[0], at[1], lies[id])
	for l: Layer in layers.values():
		_cut_wires(l)
	_told.clear()


func fall(list: Array, speed: float) -> void:
	for k in range(0, list.size() - 1, 2):
		down(int(list[k]), int(list[k + 1]), speed)


# ---------------------------------------------------------------- each frame

func _physics_process(delta: float) -> void:
	_clock += delta
	for k in range(_waits.size() - 1, -1, -1):
		if _waits[k][0] <= _clock:
			var w: Array = _waits.pop_at(k)
			_blast_now(w[1], w[2], false)
	for leaf: Leaf in _moving.duplicate():
		leaf.angle = move_toward(leaf.angle, leaf.target, TURN * delta)
		_stand(leaf)
		if leaf.angle == leaf.target:
			_moving.erase(leaf)
			if leaf.first:
				_sound("door_close" if leaf.angle == 0.0 else "door_open", leaf.hinge + Vector3.UP * 0.8, 0.5)
	for f: Flight in flying.duplicate():
		var speed := f.body.linear_velocity.length()
		if f.speed - speed > 2.0:
			_sound({"wood": "hit_wood", "metal": "hit_metal"}.get(class_of(f.layer, f.thing).surface, "wall_debris"), f.body.position, minf(1.0, (f.speed - speed) / 6.0))
		f.speed = speed
		f.time += delta
		var lost := f.body.position.y < f.start.origin.y - 12.0
		if not lost and not f.body.sleeping and f.time < FLY_S:
			continue
		var motion := f.body.transform * f.start.affine_inverse()
		_end(f)
		_rest(f.layer, f.thing, f.piece, _flat(f.layer, f.thing, _pieces(f.layer, f.thing)[f.piece][3], fell.get(int(f.layer.ids[f.thing]), 0)) if lost else motion)
	while not _told.is_empty():
		var part := _told.slice(0, LIST * 2)
		_told = _told.slice(LIST * 2)
		fell_here.emit(part, minf(40.0, roundf(_told_speed)))
	_told_speed = 0.0


## The upper faces of what lies in the loaded tiles: no grass grows through it.
func lying() -> PackedVector3Array:
	const TRI: Array[int] = [0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4, 3, 2, 6, 3, 6, 7]
	var out := PackedVector3Array()
	for l: Layer in layers.values():
		for list: Array in l.at0.values():
			for e: Array in list:
				var at: Transform3D = e[0] * e[1][0]
				var h: Vector3 = e[1][1]
				var k: Array[Vector3] = []
				for y: float in [-1.0, 1.0]:
					for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
						k.append(at * Vector3(q.x * h.x, y * h.y, q.y * h.z))
				for i in TRI:
					out.append(k[i])
	return out


func _sound(title: String, at: Vector3, volume: float) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, volume)
