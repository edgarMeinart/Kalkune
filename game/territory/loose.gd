class_name LooseThings
extends Node3D
## The loose things of the fields and yards: barrels, crates, hay rolls, carts, wrecks. A vehicle pushes them by their mass, a blast throws
## them. They are rows of the tiles as the fences (things.gd): one that nobody touched is a box in the body of its square, and costs
## nothing. One that moves is a body of its own on the page that pushed it; it sends its place, and the others follow. When it lies still, its
## picture goes back into the tile, and its body stands still at the new place.
##
## The place of a thing is the frame of its row: the foot, turned about y. The server keeps the last places; it does not know the things.

## Of the classes from FIRST on (`CLASSES` of things.gd): the friction, the bounce.
const FEEL: Dictionary[String, Vector2] = {"barrel": Vector2(0.25, 0.35), "harrow": Vector2(0.65, 0.05), "seeder": Vector2(0.65, 0.05), "wreck": Vector2(0.65, 0.05), "trailer": Vector2(0.65, 0.05),
	"tractor": Vector2(0.65, 0.05), "ring": Vector2(0.6, 0.05)}
const FEEL_ELSE := Vector2(0.45, 0.15)
## What rolls: the axis of the cylinder in the frame of its box (0 x, 1 y), and how fast its turn ends.
const ROUND: Dictionary[String, int] = {"barrel": 1, "hay": 0}
const ROLL_DAMP := 1.0
const PUSH := 1.15                 ## of the speed that both would have together: a thing goes ahead of the vehicle
const MOST_LOSS := 0.65            ## the part of its speed that a vehicle loses at once
const HOP := 60.0                  ## N s: a light thing also goes up
const MOST := 16                   ## bodies that move at one time on this page
const STILL_V := 0.15              ## m/s, rad/s, s: then it lies still
const STILL_W := 0.2
const STILL_S := 0.6
const LONGEST := 15.0              ## s that one can move after its last push
const TELL := 0.1                  ## s between two messages, and the delay with which the others follow
const LIST := 10                   ## things in one message
const CELL := 8.0
const BLAST_V := 9.0               ## m/s of 60 kg in the middle of a blast
const DROP := 30.0                 ## m below its place: it fell out of the world
enum { MOVES, RESTS, LEFT }        ## of the wire format; LEFT = its page is gone: it falls to the ground where it was

class Prop:
	var id: int
	var layer: TownThings.Layer
	var n: int
	var title: String
	var kg: float
	var home: Transform3D          ## of its row
	var pose: Transform3D
	var body: RigidBody3D
	var pictures: Array[Node] = [] ## while it moves
	var boxes: Array[Array] = []   ## [transform in the frame of the row, half size]
	var own := false               ## this page moves it
	var moves := false
	var from: Transform3D          ## it follows another page: from here …
	var to: Transform3D            ## … to here
	var part := 1.0
	var time := 0.0
	var still := 0.0
	var speed := 0.0
	var cell: Vector2i
	var struck := -1               ## the step of the physics of its last push

## Told to the server: rows [id, x, y, z, qx, qy, qz, qw, state].
signal moved_here(rows: Array)

var poses: Dictionary[int, Transform3D] = {}      ## of all that left their home, also in tiles that are not loaded
var props: Dictionary[int, Prop] = {}             ## those of the loaded tiles
var spin := 0.0                                   ## rad/s that the last `drive` turned the vehicle

var _left: Dictionary[int, bool] = {}
var _things: TownThings
var _world: World
var _cells: Dictionary[Vector2i, Array] = {}
var _moving: Array[Prop] = []
var _waiting: Array[Prop] = []                    ## at rest, but somebody stands in them
var _homing: Array[Prop] = []                     ## back at home, not solid yet
var _tell_in := 0.0
var _room := PhysicsShapeQueryParameters3D.new()


func _init(things: TownThings) -> void:
	_things = things
	name = "loose"


func setup(world: World) -> void:
	_world = world
	_room.collision_mask = Chassis.LAYER_SHELL | world.player.collision_layer


# ---------------------------------------------------------------- the things

static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Takes thing `n` of a tile out of the body of its square.
func _take(l: TownThings.Layer, n: int) -> Prop:
	var p := Prop.new()
	var c := _things.class_of(l, n)
	var o := n * 14
	p.id = int(l.ids[n])
	p.layer = l
	p.n = n
	p.title = c.title
	p.kg = c.kg
	p.home = Transform3D(Basis(Vector3.UP, l.rows[o + 5]), Vector3(l.rows[o + 2], l.rows[o + 3], l.rows[o + 4]))
	p.pose = poses.get(p.id, p.home)
	var back := p.home.affine_inverse()
	for box in _things.boxes(l, n):
		p.boxes.append([back * (box[0] as Transform3D), box[1]])
	p.body = RigidBody3D.new()
	p.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	p.body.freeze = true
	p.body.mass = c.kg
	p.body.collision_layer = 0
	p.body.collision_mask = 0
	p.body.linear_damp = 0.05
	p.body.angular_damp = ROLL_DAMP if ROUND.has(c.title) else 0.3
	p.body.contact_monitor = true
	p.body.max_contacts_reported = 4
	p.body.continuous_cd = c.kg < 100.0
	p.body.physics_material_override = PhysicsMaterial.new()
	var feel: Vector2 = FEEL.get(c.title, FEEL_ELSE)
	p.body.physics_material_override.friction = feel.x
	p.body.physics_material_override.bounce = feel.y
	p.body.set_meta("surface", TownThings.SURFACES[TownThings.SURFACE_OF[c.surface]])
	var ids := PackedInt64Array()
	for box in p.boxes:
		var node := CollisionShape3D.new()
		node.shape = _things._box((box[1] as Vector3) * 2.0)
		node.transform = box[0]
		if ROUND.has(c.title):
			var axis := ROUND[c.title]
			var round := CylinderShape3D.new()
			round.height = 2.0 * box[1][axis]
			round.radius = box[1].z
			node.shape = round
			if axis == 0:
				node.transform *= Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3.ZERO)
		p.body.add_child(node)
		ids.append(p.id)
	p.body.set_meta("things", ids)
	p.body.transform = p.pose
	add_child(p.body)
	p.body.body_shape_entered.connect(_on_touch.bind(p))
	_things._set_solid(l, n, false)
	_things._wipe(l, n)
	poses[p.id] = p.pose
	props[p.id] = p
	p.cell = _cell(p.pose.origin)
	_cells.get_or_add(p.cell, []).append(p)
	return p


func _place(p: Prop, at: Transform3D) -> void:
	p.pose = at
	poses[p.id] = at
	var cell := _cell(at.origin)
	if cell != p.cell:
		_cells[p.cell].erase(p)
		p.cell = cell
		_cells.get_or_add(cell, []).append(p)


## Its picture leaves the tile and goes with the body.
func _begin(p: Prop) -> void:
	if p.moves:
		return
	p.moves = true
	p.still = 0.0
	p.time = 0.0
	_moving.append(p)
	_waiting.erase(p)
	p.body.collision_layer = TownThings.LAYER_DEBRIS
	p.body.collision_mask = Site.LAYER_WORLD | TownTile.LAYER_THINGS | TownThings.LAYER_DEBRIS | Chassis.LAYER_SHELL
	p.body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	p.body.transform = p.pose
	p.body.reset_physics_interpolation()
	for piece in _things._pieces(p.layer, p.n):
		p.pictures.append_array(_things.picture(p.layer, piece, p.home, p.body))
		_things._put(p.layer, piece[0], piece[1], Transform3D(Basis.from_scale(Vector3.ZERO), p.home.origin))


## It lies still at `at`: the picture goes back into the tile.
func _end(p: Prop, at: Transform3D) -> void:
	_place(p, at)
	_moving.erase(p)
	p.moves = false
	p.own = false
	for node in p.pictures:
		node.queue_free()
	p.pictures.clear()
	p.body.freeze = true
	p.body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.body.transform = at
	p.body.collision_layer = 0
	p.body.collision_mask = 0
	_show(p)
	_waiting.append(p)


func _show(p: Prop) -> void:
	var by := p.pose * p.home.affine_inverse()
	for piece in _things._pieces(p.layer, p.n):
		var to: Transform3D = by * (piece[2] as Transform3D)
		_things._put(p.layer, piece[0], piece[1], to)
		_things.widen(p.layer, piece[0], to.origin)


## Solid again, but not in a vehicle or in the own player.
func _is_free(p: Prop) -> bool:
	for box in p.boxes:
		_room.shape = _things._box((box[1] as Vector3) * 2.0)
		_room.transform = p.pose * (box[0] as Transform3D)
		if not get_world_3d().direct_space_state.intersect_shape(_room, 1).is_empty():
			return false
	return true


## Those that went home are solid again as soon as nobody stands in them.
func _make_solid() -> void:
	for p: Prop in _homing.duplicate():
		if poses.has(p.id) or _things.layers.get(p.layer.key) != p.layer:
			_homing.erase(p)
		elif _is_free(p):
			_homing.erase(p)
			_things._set_solid(p.layer, p.n, true)


## What left its home shows at its place before the tile does.
func restore(l: TownThings.Layer) -> void:
	for id: int in poses:
		var n := _things._index(l, id)
		if n < 0 or props.has(id) or _things._hidden.has(id):
			continue
		var p := _take(l, n)
		if _left.has(id):
			_place(p, _fallen(p, p.pose))
			p.body.transform = p.pose
		_show(p)
		_waiting.append(p)


func remove(l: TownThings.Layer) -> void:
	for p: Prop in props.values():
		if p.layer != l:
			continue
		if p.own:
			moved_here.emit([_row(p, RESTS)])
		_forget(p)


func _forget(p: Prop) -> void:
	_moving.erase(p)
	_waiting.erase(p)
	_cells[p.cell].erase(p)
	props.erase(p.id)
	p.body.queue_free()


## Thing `id` goes back to its home.
func reset(id: int) -> void:
	poses.erase(id)
	_left.erase(id)
	var p: Prop = props.get(id)
	if p == null:
		return
	p.pose = p.home
	for piece in _things._pieces(p.layer, p.n):
		_things._put(p.layer, piece[0], piece[1], piece[2])
	_forget(p)
	_homing.append(p)
	_make_solid()


# ---------------------------------------------------------------- the pushes

## The things that lie or move near `at`, not those at home.
func near(x: float, z: float, r: float) -> Array[Prop]:
	var out: Array[Prop] = []
	if props.is_empty():
		return out
	for i in range(floori((x - r) / CELL), floori((x + r) / CELL) + 1):
		for k in range(floori((z - r) / CELL), floori((z + r) / CELL) + 1):
			out.append_array(_cells.get(Vector2i(i, k), []))
	return out


## This page moves `p` from now on. False: too many move already.
func _own(p: Prop) -> bool:
	if p.own:
		p.time = 0.0
		return true
	if _moving.filter(func(q: Prop) -> bool: return q.own).size() >= MOST:
		return false
	_begin(p)
	p.own = true
	p.time = 0.0
	p.part = 1.0
	_left.erase(p.id)
	p.body.freeze = false
	# what lies on it falls
	var top := p.pose.origin.y + _high(p, p.pose).y
	for q in near(p.pose.origin.x, p.pose.origin.z, 1.6):
		if not q.own and q != p and absf(q.pose.origin.y - top) < 0.35:
			_own(q)
	for t in _things.near(p.pose.origin.x, p.pose.origin.z, 1.0):
		var l: TownThings.Layer = t[0]
		if int(l.rows[t[1] * 14 + 1]) == TownThings.LOOSE and not _things._down(l, t[1]) and absf(l.rows[t[1] * 14 + 3] - top) < 0.35:
			_own(_take(l, t[1]))
	return true


## The lowest and the highest y of its boxes over the origin of `at`.
static func _high(p: Prop, at: Transform3D) -> Vector2:
	var out := Vector2(INF, -INF)
	for box in p.boxes:
		var b := at * (box[0] as Transform3D)
		var h: Vector3 = box[1]
		var reach := absf(b.basis.x.y) * h.x + absf(b.basis.y.y) * h.y + absf(b.basis.z.y) * h.z
		out = Vector2(minf(out.x, b.origin.y - reach - at.origin.y), maxf(out.y, b.origin.y + reach - at.origin.y))
	return out


## Thing `n` of a tile stands at its home before a vehicle: it is loose from now on.
func wake(l: TownThings.Layer, n: int) -> Prop:
	return _take(l, n)


## A vehicle of `kind` with `velocity` at `car` (its middle, seen from above) meets what lies near it. Returns its new velocity; `spin` is
## what the pushes turned it.
func drive(car: Vector2, y: float, side: Vector2, velocity: Vector3, kind: VehicleKind, size: Vector4, turning: float) -> Vector3:
	spin = 0.0
	var step := Engine.get_physics_frames()
	for p in near(car.x, car.y, size.y + 3.0):
		if p.struck == step:
			continue
		var at := p.body.transform if p.moves else p.pose
		var deep := INF
		var way := Vector2.ZERO
		var hit: Transform3D
		for box in p.boxes:
			var b := at * (box[0] as Transform3D)
			var h: Vector3 = box[1]
			var tall := absf(b.basis.x.y) * h.x + absf(b.basis.y.y) * h.y + absf(b.basis.z.y) * h.z
			if b.origin.y - tall > y + size.w or b.origin.y + tall < y + LOW:
				continue
			var goes := Vector2(velocity.x, velocity.z)
			var w := TownThings.meet(car, side, Vector2(size.x, size.y), goes, [b, h])
			if w != Vector2.ZERO:
				var d := Vector2(b.origin.x, b.origin.z).distance_squared_to(car)
				if d < deep:
					deep = d
					way = w
					hit = b
		if way == Vector2.ZERO:
			continue
		# where they touch, against the middle of the vehicle
		var along := Vector2(-side.y, side.x)
		var to := Vector2(hit.origin.x, hit.origin.z) - car
		var arm := side * clampf(to.dot(side), -size.x, size.x) + along * clampf(to.dot(along), -size.y, size.y)
		var moves := Vector2(velocity.x, velocity.z) + turning * Vector2(arm.y, -arm.x)
		var its := p.body.linear_velocity if p.own else Vector3.ZERO
		var into := moves.dot(way) - Vector2(its.x, its.z).dot(way)
		if into < LEAST or not _own(p):
			continue
		p.struck = step
		var m := kind.mass * p.kg / (kind.mass + p.kg)
		var j := PUSH * into * m
		var loss := minf(j / kind.mass, MOST_LOSS * into)
		velocity.x -= way.x * loss
		velocity.z -= way.y * loss
		spin += (arm.y * -way.x + arm.x * way.y) * loss * kind.mass / kind.inertia.y
		var middle := p.body.transform * p.body.center_of_mass
		var place := Vector3(car.x + arm.x, clampf(y + kind.bumper_y, middle.y - 0.4, middle.y + 0.1), car.y + arm.y)
		p.body.apply_impulse(Vector3(way.x * j, minf(HOP, 0.35 * j), way.y * j), place - p.body.transform.origin)
		if into > 1.0:
			_noise(p, into, place)
	return velocity


const LOW := 0.15                  ## m over the ground: what is lower goes under a vehicle
const LEAST := 0.02                ## m/s


## An explosion of this page.
func blast(at: Vector3, radius: float) -> void:
	for t in _things.near(at.x, at.z, radius):
		var l: TownThings.Layer = t[0]
		if int(l.rows[t[1] * 14 + 1]) == TownThings.LOOSE and not _things._down(l, t[1]):
			var foot := Vector3(l.rows[t[1] * 14 + 2], l.rows[t[1] * 14 + 3], l.rows[t[1] * 14 + 4])
			if foot.distance_to(at) < radius:
				_take(l, t[1])
	for p in near(at.x, at.z, radius):
		var way := p.pose * p.body.center_of_mass + Vector3(0, 0.4, 0) - at
		var d := way.length()
		if d < radius and _own(p):
			var v := BLAST_V * (1.0 - d / radius) * minf(1.6, sqrt(60.0 / p.kg))
			p.body.apply_impulse(way / maxf(d, 0.1) * v * p.kg, Vector3(0, 0.3, 0))


## One that moves hits another one that lies.
func _on_touch(_rid: RID, other: Node, shape: int, _own_shape: int, p: Prop) -> void:
	if not p.own or not other is CollisionObject3D or not other.has_meta("things") or p.speed < 0.5:
		return
	var id: int = other.get_meta("things")[shape]
	if props.has(id):
		_own.call_deferred(props[id])
		return
	var at := _things._find(id)
	if at and int((at[0] as TownThings.Layer).rows[at[1] * 14 + 1]) == TownThings.LOOSE and not poses.has(id):
		(func() -> void:
			if not poses.has(id):
				_own(_take(at[0], at[1]))).call_deferred()


func _noise(p: Prop, speed: float, at: Vector3) -> void:
	var loud := clampf(0.2 + speed / 14.0, 0.2, 1.0)
	var rate := clampf(1.35 - 0.12 * log(p.kg), 0.45, 1.0) * randf_range(0.94, 1.06)
	match String(_things.class_of(p.layer, p.n).surface):
		"metal":
			_sound("hit_metal" if p.kg < 200.0 else "heavy_hit_metal", at, loud, rate + 0.2)
		"wood":
			_sound("hit_wood", at, loud, rate)
		"concrete":
			_sound("wall_debris", at, loud, rate)
		_:
			_sound("body_fall", at, loud, rate)
	if p.kg > 300.0 and speed > 2.0:
		_sound("scrape", at, 0.7 * loud, rate)


func _sound(title: String, at: Vector3, volume: float, rate: float) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, volume, 0.0, null, rate)


# ---------------------------------------------------------------- the server

func _row(p: Prop, state: int) -> Array:
	var q := p.pose.basis.get_rotation_quaternion()
	var o := p.pose.origin
	return [p.id, snappedf(o.x, 0.001), snappedf(o.y, 0.001), snappedf(o.z, 0.001), snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001), state]


static func pose_of(row: Array) -> Transform3D:
	return Transform3D(Basis(Quaternion(row[4], row[5], row[6], row[7]).normalized()), Vector3(row[1], row[2], row[3]))


## Its place on the ground under `at`: the page that moved it is gone.
func _fallen(p: Prop, at: Transform3D) -> Transform3D:
	var low := _high(p, at).x
	var from := at.origin + Vector3(0, low + 0.3, 0)
	var hit := _world.ray(from, from + Vector3.DOWN * 40.0, Site.LAYER_WORLD)
	return at.translated(Vector3(0, hit.position.y - from.y + 0.3, 0)) if hit else at


## Rows of the server: another page moves these, or they came to rest; or the server did not take the push of this page.
func take(rows: Array, at_once := false) -> void:
	for row: Array in rows:
		var id := int(row[0])
		var state := int(row[8])
		var to := pose_of(row)
		if state == LEFT:
			_left[id] = true
		else:
			_left.erase(id)
		var p: Prop = props.get(id)
		if p == null:
			var at := _things._find(id)
			if at.is_empty() or _things._hidden.has(id) or int((at[0] as TownThings.Layer).rows[at[1] * 14 + 1]) != TownThings.LOOSE:
				poses[id] = to
				continue
			p = _take(at[0], at[1])
		if state == LEFT:
			to = _fallen(p, to)
		if at_once:
			_end(p, to)
			continue
		_begin(p)
		p.own = false
		p.body.freeze = true
		p.from = p.body.transform
		p.to = to
		p.part = 0.0
		p.time = 0.0
		p.still = 1.0 if state != MOVES else 0.0


## All that the server knows, for a page that comes or comes back.
func set_server(rows: Array) -> void:
	var there: Dictionary[int, bool] = {}
	for row: Array in rows:
		there[int(row[0])] = true
	for id: int in poses.keys():
		if not there.has(id):
			reset(id)
	take(rows, true)


# ---------------------------------------------------------------- each step

func _physics_process(delta: float) -> void:
	if _homing:
		_make_solid()
	for p: Prop in _waiting.duplicate():
		if _is_free(p):
			_waiting.erase(p)
			p.body.collision_layer = TownTile.LAYER_THINGS
	if _moving.is_empty():
		return
	_tell_in -= delta
	var tells := _tell_in <= 0.0
	if tells:
		_tell_in = TELL
	var rows: Array = []
	for p: Prop in _moving.duplicate():
		if p.own:
			_follow_physics(p, delta, tells, rows)
		else:
			_follow_page(p, delta)
	for i in range(0, rows.size(), LIST):
		moved_here.emit(rows.slice(i, i + LIST))


func _follow_physics(p: Prop, delta: float, tells: bool, rows: Array) -> void:
	var speed := p.body.linear_velocity.length()
	if p.speed - speed > 2.0:
		_noise(p, p.speed - speed, p.body.position)
	p.speed = speed
	p.time += delta
	p.still = p.still + delta if speed < STILL_V and p.body.angular_velocity.length() < STILL_W or p.body.sleeping else 0.0
	_place(p, p.body.transform)
	if p.pose.origin.y < p.home.origin.y - DROP:
		_place(p, _fallen(p, p.pose.translated(Vector3(0, DROP + 5.0, 0))))
		p.still = STILL_S
	if p.still >= STILL_S or p.time > LONGEST:
		var row := _row(p, RESTS)
		rows.append(row)
		_end(p, pose_of(row))      # the rounded place: the same on all pages
	elif tells:
		rows.append(_row(p, MOVES))


func _follow_page(p: Prop, delta: float) -> void:
	p.part = minf(1.0, p.part + delta / TELL)
	p.time += delta
	var at := p.from.interpolate_with(p.to, p.part)
	p.body.transform = at
	_place(p, at)
	if p.part >= 1.0 and p.still > 0.0:
		_end(p, p.to)
