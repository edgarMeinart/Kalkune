extends Node3D
## The sandbag walls of the players and of the squads (#94). The server owns each piece: `welcome.works`, `bnew`, `bhp`, `bgone`. This module keeps
## the list, draws it and gives each piece a body. The sacks of a piece are computed here (layout.gd), so no sack goes over the wire.

signal changed(id: int)           ## new, another stage, more sacks
signal gone(id: int)

const CELL := 32.0
const FAR := 250.0                ## m: farther away a piece is not drawn
const MARGIN := 1.5               ## m: a level stays so far behind its border
const LOOK := 0.25                ## s between two looks at the levels
const STEP := 0.002               ## s of a frame for new pieces, at most
const SHADOWS := 0.5              ## s between two new shadows of the lamps
const JOINT := 0.25               ## m between two ends that join
const REST_REACH := 1.0           ## m from the axis of a player to the middle line of a wall
const LOWEST_CLIMB := 0.33        ## m: he steps over less
const CARS := 16
const OLD := 1                    ## why a piece goes: its heap lay long enough
const TURN := 0.87                ## rad between two pieces that join, at most: 45 degrees, and the rounding of the server

class Piece:
	var id: int
	var kind: int
	var place: Vector3
	var yaw: float
	var health: float
	var sacks: int                ## that were ever put there
	var own: int                  ## 1 this player, 2 a squad, 0 another one
	var paid := -1.0              ## the part of the price that its owner paid, −1 = not looked at yet
	var dir: int                  ## of the last blow, 0..63 from +x to +z
	var stage := 0
	var torn := 0                 ## sacks that it lost since it was whole
	var rows := 0                 ## that stand
	var level := -1               ## 0, 1, 2 = the far mesh, -1 = not drawn
	var cell: Vector2i
	var made := false             ## it has its sacks and its body
	var ends: Array[WorksLayout.End] = []
	var near: Dictionary[int, PackedFloat32Array] = {}      ## shape -> instances in the axes of the cell
	var far: PackedFloat32Array
	var mark: PackedFloat32Array        ## the rope and the pegs of a site
	var shade: PackedVector3Array       ## the triangles that cast its shadow, in the axes of the cell
	var ground: PackedFloat32Array      ## its heights, [] = not measured yet
	var body: StaticBody3D
	var side := 0                 ## the side of its heap in its own frame: that of the blow that broke it first, 0 = it has none
	var shown := []               ## [stage, rows, torn sacks] of its picture, [] = it has none yet
	var lies := true              ## its fallen sacks are on the ground, not in the air
	var burst := false            ## the last blow took most of it

	func pose() -> Transform3D:
		return Transform3D(Basis(Vector3.UP, yaw), place)

var pieces: Dictionary[int, Piece] = {}
var walls: Dictionary = WorksLayout.WALLS       ## of data/prices.json
var on := false                   ## the server has walls
var cells: Dictionary[Vector2i, WorksHeap] = {}
var _of_cell: Dictionary[Vector2i, Array] = {}
var collapse: WorksCollapse        ## the sacks that fall
var builder: WorksBuilder         ## the wheel, the outline and the hands of the own player
var nests: WorksNests              ## the machine guns in the round walls
var _world: World
var _sacks: Sacks
var _loading := false
var _queue: Dictionary[int, bool] = {}          ## pieces that need their sacks new
var _wait := 0.0
var _shadow_wait := 0.0
var _shadows := false
var _rest := {}                   ## the last answer of `rest_at`
var _longest := 0                 ## us: the longest step of the last pieces, for the tests


func setup(world: World) -> void:
	_world = world
	var net := world.module(&"net")
	if net:
		net.event.connect(take)
		if net.has_signal("closed"):
			net.closed.connect(func(_reason: String) -> void: clear())
	var territory := world.module(&"territory")
	if territory and territory.has_signal("tile_loaded"):
		territory.tile_loaded.connect(_on_tile)
	builder = WorksBuilder.new(world, self)
	add_child(builder)
	nests = WorksNests.new(world, self)
	add_child(nests)
	collapse = WorksCollapse.new()
	collapse.setup(world)
	collapse.done = _lies
	add_child(collapse)


func warm_up() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://works/sack.gdshader")
	EnvironmentWeather.dress(material, "burlap")
	await Shaders.grains(self, _world.player.camera, [], [material, WorksOutline.new_paint()])


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			clear()
			on = ev.get("prices") is Dictionary and ev.prices.get("walls") is Dictionary
			walls = ev.prices.walls.duplicate() if on else WorksLayout.WALLS
			if on:                       # an older server has no nests, an older page does not know them
				walls.kinds = walls.kinds + ev.prices.get("nests", [])
			for row: Array in ev.get("works", []) if on else []:
				_put(row)
		"bnew":
			for row: Array in ev.b:
				_put(row)
		"bhp":
			for row: Array in ev.l:
				var p: Piece = pieces.get(int(row[0]))
				if p:
					_wear(p, row[1], int(row[2]), int(row[3]))
		"bgone":
			for row: Array in ev.l:
				_remove(int(row[0]), int(row[1]) if row.size() > 1 else 0)
	if builder:
		builder.take(ev)
		nests.take(ev)


## The part of its price that a wall costs at this place: less with a supply route to the brick works.
func part_at(at: Vector3) -> float:
	var sectors := _world.module(&"sectors")
	return sectors.wall_part(at) if sectors and sectors.has_method("wall_part") else 1.0


## Ls for a whole piece, as the server counts.
func price_of(kind: Dictionary, part: float) -> int:
	return int(int(kind.sacks) * int(kind.get("price", walls.sack.price)) * part + 1e-6)


## A round of the own player meets the piece `id` at `at`; `sand` = cm that it still goes into sand, `list` = the pieces that it met (of `land`).
## {at (where it comes out), sand (what is left)}, {} = it stays in the sacks.
func shot(id: int, at: Vector3, way: Vector3, sand: float, list: Array) -> Dictionary:
	var p: Piece = pieces.get(id)
	if p == null:
		return {}
	if list.size() < 3 and (list.is_empty() or list[-1] != id):
		list.append(id)
	var deep := float(walls.thick) * 100.0 * (0.5 + 0.5 * p.health / maxf(1.0, p.sacks * float(walls.sack.health)))
	if deep > sand or p.body == null:
		return {}
	# from the far side back to the sacks
	var others: Array[RID] = []
	var far := at + way * 2.5
	for i in 6:
		var hit := _world.ray(far, at, Site.LAYER_WORLD, others)
		if hit.is_empty():
			break
		if hit.collider == p.body:
			return {"at": hit.position, "sand": sand - deep}
		others.append(hit.rid)
	return {"at": at + way * float(walls.thick), "sand": sand - deep}


## A vehicle of this page in a physics step, as `drive` of the fences (territory/things.gd): with enough energy it goes through a wall, which is a
## heap at once. `size`: half width, half length, the lowest and the highest y. Returns its new velocity, and `broken` gets [piece, m/s] of each.
func drive(at: Transform3D, velocity: Vector3, mass: float, size: Vector4, delta: float, broken: Array) -> Vector3:
	var side := Vector2(at.basis.x.x, at.basis.x.z)
	if pieces.is_empty() or Vector2(velocity.x, velocity.z).length() < 0.8 or side.length() < 0.3:
		return velocity
	side = side.normalized()
	var car := Vector2(at.origin.x + velocity.x * delta * 1.5, at.origin.z + velocity.z * delta * 1.5)
	for p: Piece in near(at.origin, size.y + 0.8):
		if p.rows == 0 or p.body == null:
			continue
		for node: CollisionShape3D in p.body.get_children():
			var box := AABB(-node.shape.size / 2.0, node.shape.size) if node.shape is BoxShape3D else _box_of(node.shape.points)
			var pose := p.body.transform * node.transform * Transform3D(Basis.IDENTITY, box.get_center())
			if pose.origin.y - box.size.y / 2.0 > at.origin.y + size.w or pose.origin.y + box.size.y / 2.0 < at.origin.y + size.z:
				continue
			var way := TownThings.meet(car, side, Vector2(size.x, size.y), Vector2(velocity.x, velocity.z), [pose, box.size / 2.0])
			var into := velocity.x * way.x + velocity.z * way.y
			var rest := into * into - 2000.0 * float(kind_of(p).get("energy", 40.0)) * p.health / maxf(1.0, p.sacks * float(walls.sack.health)) / mass
			if way == Vector2.ZERO or into <= 0.0 or rest < 0.0:
				continue
			velocity.x -= way.x * (into - sqrt(rest))
			velocity.z -= way.y * (into - sqrt(rest))
			broken.append([p.id, into])
			p.body.collision_layer = 0       # the physics of this step does not see it any more
			_wear(p, 0.0, p.sacks, int(roundf(atan2(way.y, way.x) / TAU * 64.0)) & 63)
			break
	return velocity


static func _box_of(points: PackedVector3Array) -> AABB:
	var out := AABB(points[0], Vector3.ZERO)
	for at in points:
		out = out.expand(at)
	return out


## Walls without a server, for the tests: rows as in `welcome.works`.
func demo(rows: Array) -> void:
	clear()
	for row: Array in rows:
		_put(row)


func clear() -> void:
	for id: int in pieces.keys():
		_remove(id)
	if collapse:
		collapse.clear()


func _put(row: Array) -> void:
	var kind := int(row[1])
	if kind < 0 or kind >= walls.kinds.size() or kind >= WorksLayout.WALLS.kinds.size():      # a newer server
		return
	if pieces.has(int(row[0])):
		_remove(int(row[0]))
	var p := Piece.new()
	p.id = int(row[0])
	p.kind = kind
	p.place = Vector3(row[2], row[3], row[4])
	p.yaw = row[5]
	p.own = int(row[8])
	p.cell = Vector2i((Vector2(p.place.x, p.place.z) / CELL).floor())
	p.ends = [WorksLayout.End.new(), WorksLayout.End.new()]
	pieces[p.id] = p
	_of_cell.get_or_add(p.cell, []).append(p)
	_wear(p, row[6], int(row[7]), int(row[9]), true)
	load_models()


func _load() -> void:
	_loading = true
	_sacks = await Sacks.open(get_tree())      # null after a fault: the walls have their bodies all the same
	for p: Piece in pieces.values():
		_draw_later(p)


func kind_of(p: Piece) -> Dictionary:
	return walls.kinds[p.kind]


## Another health: only another stage or another number of sacks changes the picture.
func _wear(p: Piece, health: float, sacks: int, dir: int, new := false) -> void:
	var full := maxf(1.0, sacks * float(walls.sack.health))
	var stage := WorksLayout.stage_of(health / full, walls) if sacks else 0
	if sacks > p.sacks and not new and builder and builder.work_id != p.id:      # somebody else builds
		_sound("land", p.place)
	var torn := WorksLayout.torn_of(health, sacks, walls)
	var same := not new and stage == p.stage and sacks == p.sacks
	if not new and p.health - health > WorksCollapse.BURST * full:
		p.burst = true
	var more := torn > p.torn
	p.health = health
	p.sacks = sacks
	p.dir = dir
	p.torn = torn
	if same:
		if p.made and p.shown and p.shown[2] != torn:
			_fill(p)
			_draw_later(p)
			if more:
				_runs(p)
		return
	p.stage = stage
	p.rows = WorksLayout.standing(kind_of(p), stage, walls)
	if sacks < int(kind_of(p).sacks):      # a site: only the rows that are complete
		p.rows = mini(p.rows, int(sacks * WorksLayout.rows_of(kind_of(p)) / float(kind_of(p).sacks)))
	_queue[p.id] = true
	for other in _beside(p):
		_queue[other.id] = true


func _remove(id: int, why := 0) -> void:
	var p: Piece = pieces.get(id)
	if p == null:
		return
	collapse.forget(id)
	if why == OLD and p.made and p.level in [0, 1]:
		collapse.sink(_sacks_of(p))
	pieces.erase(id)
	_queue.erase(id)
	_of_cell[p.cell].erase(p)
	for other in _beside(p):
		_queue[other.id] = true
	if p.body:
		p.body.queue_free()
		remove_child(p.body)
	_draw_later(p)
	_shadows = _shadows or p.made
	gone.emit(id)


# ---------------------------------------------------------------- the sacks and the body

func _near_cells(at: Vector3, reach: float) -> Array:
	var out := []
	var from := Vector2i((Vector2(at.x - reach, at.z - reach) / CELL).floor())
	var to := Vector2i((Vector2(at.x + reach, at.z + reach) / CELL).floor())
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			out.append_array(_of_cell.get(Vector2i(x, z), []))
	return out


func _beside(p: Piece) -> Array[Piece]:
	var out: Array[Piece] = []
	for other: Piece in _near_cells(p.place, 2.5):
		if other != p and other.place.distance_squared_to(p.place) < 6.25:
			out.append(other)
	return out


## An end of a piece in the world, x looks along the line.
func end_of(p: Piece, i: int) -> Transform3D:
	var half := WorksLayout.half_of(kind_of(p))
	return p.pose() * WorksLayout.on_line(kind_of(p), half if i else -half)


func _join(p: Piece) -> void:
	var others := _beside(p).filter(func(other: Piece) -> bool: return other.kind != WorksLayout.NEST)      # a round wall stands alone
	for i in 2:
		var end := WorksLayout.End.new()
		p.ends[i] = end
		if p.kind == WorksLayout.NEST:
			continue
		var here := end_of(p, i)
		for other in others:
			if other.rows == 0:
				continue
			for k in 2:
				var there := end_of(other, k)
				if Vector2(there.origin.x - here.origin.x, there.origin.z - here.origin.z).length() > JOINT or absf(there.origin.y - here.origin.y) > 0.6:
					continue
				var bend := here.basis.x.signed_angle_to(there.basis.x, Vector3.UP)
				if absf(bend) > PI / 2.0:              # the other one runs the other way
					bend = wrapf(bend + PI, -PI, PI)
				if absf(bend) > TURN or mini(p.rows, other.rows) <= end.rows:
					continue
				end.rows = mini(p.rows, other.rows)
				end.own = p.id < other.id
				end.bend = bend


## The heights of the ground along a piece, against its place; 0 where nothing is loaded.
func heights(kind: Dictionary, pose: Transform3D) -> PackedFloat32Array:
	var out := WorksLayout.ground_places(kind)
	for i in out.size():
		var y: float = WorksGround.land(_world, pose * WorksLayout.on_line(kind, out[i]).origin)[0]
		out[i] = 0.0 if is_nan(y) else y - pose.origin.y
	return out


func _make(p: Piece) -> void:
	var old := _sacks_of(p, p.shown[0], p.shown[1], p.shown[2]) if p.shown and p.shown[0] < p.stage and p.level in [0, 1] else ([] as Array[WorksLayout.Sack])
	_join(p)
	var kind := kind_of(p)
	var pose := p.pose()
	if p.ground.is_empty():
		p.ground = heights(kind, pose)
	var ground := p.ground
	var home := pose
	home.origin -= _origin(p.cell)
	var way := p.dir * TAU / 64.0
	var blow := pose.basis.inverse() * Vector3(cos(way), 0, sin(way))
	if p.stage < WorksLayout.HALF:
		p.side = 0
	elif p.side == 0:
		p.side = 1 if blow.z >= 0.0 else -1
	var falls: bool = p.shown and p.shown[0] < p.stage and p.level in [0, 1] and p.sacks == int(kind.sacks)
	if falls:
		_falls(p, old, pose.basis * Vector3(0, 0, p.side if p.side else 1))
	else:
		collapse.forget(p.id)
		p.lies = true
	p.burst = false
	_fill(p)
	var middle := WorksLayout.ground_at(ground, WorksLayout.half_of(kind), 0.0)
	p.mark = WorksHeap.instance(home * Transform3D(_lean(p, ground), Vector3(0, middle, 0)), Color(0, 0, 0, 0)) if p.sacks < int(kind.sacks) else PackedFloat32Array()
	p.far = PackedFloat32Array() if p.sacks < int(kind.sacks) or p.kind == WorksLayout.NEST else WorksHeap.instance(home * Transform3D(_lean(p, ground), Vector3(0, middle, 0)), Color(0, 0.5, 0, 0.2 * p.stage))
	_solidify(p, kind, ground, home)
	p.made = true
	_draw_later(p)
	_shadows = true
	changed.emit(p.id)


## The sacks of a piece in the world, as they lie in this or in another state.
func _sacks_of(p: Piece, stage := p.stage, stand := -1, torn := -1) -> Array[WorksLayout.Sack]:
	var kind := kind_of(p)
	if stand < 0:      # the picture of a site has its last row too
		stand = WorksLayout.standing(kind, stage, walls) if p.sacks < int(kind.sacks) else p.rows
	var out := WorksLayout.sacks(p.id, p.kind, kind, stage, stand, p.ends, p.ground, float(p.sacks) / float(kind.sacks), p.side, p.torn if torn < 0 else torn)
	var pose := p.pose()
	var itself: Array[RID] = []
	if p.body:
		itself.append(p.body.get_rid())
	for sack in out:
		sack.pose = pose * sack.pose
		if sack.row < 0:      # the ground beside the wall is not as high as under it
			var hit := _world.ray(sack.pose.origin + Vector3.UP * 0.7, sack.pose.origin + Vector3.DOWN * 1.5, Site.LAYER_WORLD, itself)
			if hit and not hit.collider.has_meta("work"):
				sack.pose.origin.y = hit.position.y + (sack.pose.origin.y - WorksLayout.ground_at(p.ground, WorksLayout.half_of(kind), sack.s) - p.place.y)
	return out


## The instances of the sacks for the picture. What is in the air is not among them.
func _fill(p: Piece) -> void:
	p.near.clear()
	var origin := _origin(p.cell)
	for sack in _sacks_of(p):
		if sack.row < 0 and not p.lies and sack.born > p.shown[0]:
			continue
		if not p.near.has(sack.shape):
			p.near[sack.shape] = PackedFloat32Array()
		sack.pose.origin -= origin
		p.near[sack.shape].append_array(WorksHeap.instance(sack.pose, sack.four))
	if p.lies or p.shown.is_empty():
		p.shown = [p.stage, p.rows, p.torn]
	else:
		p.shown[2] = p.torn


## Another stage: what the picture `old` has more than the new one flies to the ground.
func _falls(p: Piece, old: Array[WorksLayout.Sack], out: Vector3) -> void:
	var stay := {}
	var lies := []
	for sack in _sacks_of(p):
		if sack.row >= 0:
			stay[[sack.row, roundi(sack.s * 100.0)]] = true
		elif sack.born > p.shown[0]:
			lies.append(sack)
	var gone := old.filter(func(sack: WorksLayout.Sack) -> bool: return sack.row >= 0 and not stay.has([sack.row, roundi(sack.s * 100.0)]))
	collapse.forget(p.id)
	p.lies = not collapse.fall(p.id, gone, lies, out, p.burst)
	var fx := _world.module(&"fx")
	if fx and fx.get("marks"):
		fx.marks.wipe(func(at: Vector3) -> bool: return absf(at.y - p.place.y) < 2.0 and apart_from(p, at) < 0.35)
	_runs(p)


func _lies(id: int) -> void:
	var p: Piece = pieces.get(id)
	if p:
		p.lies = true
		_fill(p)
		_draw_later(p)


## Sand runs out of a sack of the top row, on the side of the last blow.
func _runs(p: Piece) -> void:
	if p.level != 0 and p.level != 1 or p.rows == 0:
		return
	var way := p.dir * TAU / 64.0
	var out := p.pose().basis.z * (1.0 if (p.pose().basis.inverse() * Vector3(cos(way), 0, sin(way))).z >= 0.0 else -1.0)
	var half := WorksLayout.half_of(kind_of(p))
	var s := lerpf(-half, half, fposmod(sin(p.id * 12.9 + p.torn * 78.2) * 437.5, 1.0)) * 0.8
	collapse.tear(p.pose() * (WorksLayout.on_line(kind_of(p), s).origin + Vector3(0, p.rows * WorksLayout.ROW - 0.06, 0)) + out * 0.17, out)


## The far mesh of a straight piece follows the slope.
func _lean(p: Piece, ground: PackedFloat32Array) -> Basis:
	if kind_of(p).legs.size() > 1:
		return Basis.IDENTITY
	return Basis(Vector3(1, clampf((ground[-2] - ground[1]) / 2.0, -WorksLayout.STEEP, WorksLayout.STEEP), 0), Vector3.UP, Vector3.BACK)


## New shapes and no changed ones: the way finder compares the resource.
func _solidify(p: Piece, kind: Dictionary, ground: PackedFloat32Array, home: Transform3D) -> void:
	if p.body == null:
		p.body = StaticBody3D.new()
		p.body.collision_layer = Site.LAYER_WORLD
		p.body.collision_mask = 0
		p.body.set_meta("surface", "sandbag")
		p.body.set_meta("work", p.id)
		p.body.transform = p.pose()
		add_child(p.body)
	p.body.collision_layer = Site.LAYER_WORLD
	for child in p.body.get_children():
		p.body.remove_child(child)
		child.queue_free()
	p.shade = PackedVector3Array()
	for box in WorksLayout.boxes(p.kind, kind, p.rows, p.ends):
		p.shade.append_array(home * WorksLayout.shade_of(kind, box, ground) * WorksHeap.CUBE)
		var made := WorksLayout.shape_of(kind, box, ground)
		var node := CollisionShape3D.new()
		node.shape = made[0]
		node.transform = made[1]
		p.body.add_child(node)


# ---------------------------------------------------------------- the picture

static func _origin(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL, 0, (cell.y + 0.5) * CELL)


func _draw_later(p: Piece) -> void:
	if not cells.has(p.cell):
		var cell := WorksHeap.new()
		cell.position = _origin(p.cell)
		cells[p.cell] = cell
		add_child(cell)
	cells[p.cell].dirty = true


func _process(delta: float) -> void:
	if pieces.is_empty() and cells.is_empty():
		return
	var eye := _world.player.camera.global_position
	if not _queue.is_empty():
		_work(eye)
	_wait -= delta
	if _wait <= 0.0:
		_wait = LOOK
		_levels(eye)
	if _sacks:
		_draw()
	_shadow_wait -= delta
	if _shadows and _shadow_wait <= 0.0:
		_shadows = false
		_shadow_wait = SHADOWS
		Shaders.renew_shadows(get_tree())


## The pieces that wait, the nearest first.
func _work(eye: Vector3) -> void:
	var until := Time.get_ticks_usec() + int(STEP * 1e6)
	var list := _queue.keys()
	if list.size() > 1:
		list.sort_custom(func(a: int, b: int) -> bool: return pieces[a].place.distance_squared_to(eye) < pieces[b].place.distance_squared_to(eye))
	for id: int in list:
		var from := Time.get_ticks_usec()
		_queue.erase(id)
		var p := pieces[id]
		_make(p)
		if p.level < 0:
			p.level = _level(p, eye)
		var now := Time.get_ticks_usec()
		_longest = maxi(_longest, now - from)
		if now > until:
			return


## A camera that sees less sees it larger.
func _level(p: Piece, eye: Vector3) -> int:
	var d := p.place.distance_to(eye) * tan(deg_to_rad(_world.player.camera.fov) / 2.0) / tan(deg_to_rad(36.0))
	var borders := [Sacks.NEAR, Sacks.MIDDLE, FAR]
	for i in 3:
		if d < borders[i] + (MARGIN if p.level == i else -MARGIN if p.level > i or p.level < 0 else 0.0):
			return i
	return -1


func _levels(eye: Vector3) -> void:
	for id in pieces:
		var p := pieces[id]
		if not p.made:
			continue
		var level := _level(p, eye)
		if level != p.level:
			p.level = level
			_draw_later(p)


func _draw() -> void:
	for at: Vector2i in cells.keys():
		var cell := cells[at]
		if not cell.dirty:
			continue
		var list: Array = _of_cell.get(at, [])
		if list.is_empty():
			cells.erase(at)
			_of_cell.erase(at)
			cell.queue_free()
		else:
			cell.draw(_sacks, list.filter(func(p: Piece) -> bool: return p.made))


func _sound(title: String, at: Vector3) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, 0.6, 0.0, null, 0.85)


# ---------------------------------------------------------------- for the other modules

## What the use key does at the thing on the view (main.gd).
func usable(from: Vector3, to: Vector3) -> Dictionary:
	if not on:
		return {}
	var gun := nests.usable(from, to)
	return gun if gun else builder.usable(from, to)


## The model of a sack for the hands, null while it loads.
func sack_mesh() -> Mesh:
	return _sacks.sack(WorksLayout.TIED, 0) if _sacks else null


## The models, null while they load.
func sacks() -> Sacks:
	return _sacks


## The models come before the first piece: the player opened the wheel.
func load_models() -> void:
	if _sacks == null and not _loading:
		_load()


## The piece whose sacks are at `at`, 0 = none. The numbers of the server begin with 1.
func piece_at(at: Vector3) -> int:
	var best := 0
	var least := 0.35
	for p: Piece in _near_cells(at, 1.5):
		var d := apart_from(p, at)
		if d < least and at.y > p.place.y - 0.5 and at.y < p.place.y + float(kind_of(p).height) + 0.3:
			least = d
			best = p.id
	return best


## The pieces that are at most `radius` from `at`, the nearest first.
func near(at: Vector3, radius: float) -> Array[Piece]:
	var out: Array[Piece] = []
	for p: Piece in _near_cells(at, radius + 1.5):
		if apart_from(p, at) <= radius:
			out.append(p)
	out.sort_custom(func(a: Piece, b: Piece) -> bool: return apart_from(a, at) < apart_from(b, at))
	return out


## The height of the wall at `at`, NAN = no wall there.
func top_at(at: Vector3) -> float:
	var hit := _world.ray(at + Vector3.UP * 2.0, at + Vector3.DOWN * 2.0, Site.LAYER_WORLD)
	return hit.position.y if hit and hit.collider.has_meta("work") else NAN


## The wall in front of a player on foot, with the keys of `glass.window_at` and `work` = the piece, {} = none. A gun can lie at each place along it.
func rest_at(feet: Vector3, forward: Vector3) -> Dictionary:
	if pieces.is_empty():
		return {}
	var best := {}
	for p in near(feet, REST_REACH):
		if p.rows == 0 or p.sacks < int(kind_of(p).sacks) or p.body == null:
			continue
		for l: Array in kind_of(p).legs:
			var a := p.pose() * Vector3(l[0], 0, l[1])
			var b := p.pose() * Vector3(l[2], 0, l[3])
			var along := (b - a).normalized()
			var s := snappedf(clampf((feet - a).dot(along), 0.02, a.distance_to(b) - 0.02), 0.05)
			var middle := a + along * s
			var to := Vector3(middle.x - feet.x, 0, middle.z - feet.z)
			var out := Vector3(-along.z, 0, along.x)
			if out.dot(to) < 0.0:
				out = -out
			if to.length() > REST_REACH or Vector3(forward.x, 0, forward.z).normalized().dot(out) < 0.6 or best and best.dist < to.length():
				continue
			best = {"work": p.id, "rows": p.rows, "centre": middle, "along": along, "out": out, "width": WorksLayout.THICK, "height": 1.0, "dist": to.length(), "lat": 0.0, "rest": false, "jump": false, "land": Vector3.ZERO,
				"near": WorksLayout.THICK / 2.0 + Player.RADIUS + 0.02, "lean": 0.29, "sill": NAN}
	if best.is_empty():
		_rest.key = ""
		return best
	# the rays only after a step or a turn to another place
	var key := "%s|%s|%s|%s" % [best.work, best.rows, best.centre, feet.snapped(Vector3.ONE * 0.01)]
	if _rest.get("key", "") == key and Time.get_ticks_msec() < _rest.until:
		return _rest.win
	_rest = {"key": key, "until": Time.get_ticks_msec() + 300, "win": _measured(best, feet)}
	return _rest.win


## The height of the wall there, whether a gun can lie on it and whether the way over it is free.
func _measured(win: Dictionary, feet: Vector3) -> Dictionary:
	var p := pieces[int(win.work)]
	var top := top_at(Vector3(win.centre.x, p.place.y + 0.6, win.centre.z))
	if is_nan(top):
		return {}
	var kind := kind_of(p)
	win.sill = top
	if kind.has("slot") and p.rows == WorksLayout.rows_of(kind):      # the gun lies in the slot; nobody goes over the lintel
		if absf((win.centre - p.place).dot(win.along)) < 0.5:
			win.centre = p.place
			win.sill = p.place.y + WorksLayout.ground_at(p.ground, WorksLayout.half_of(kind), 0.0) + float(kind.slot[1])
			win.turn = 0.61
	var up: float = win.sill - feet.y
	win.up = up
	var over: Vector3 = win.centre - win.out * (win.near as float)
	var clear := func(high: float, far: float) -> bool:
		var from := Vector3(over.x, win.sill + high, over.z)
		return _world.ray(from, from + win.out * far, Site.LAYER_WORLD).is_empty()
	win.rest = up >= 0.5 and up <= 1.25 and clear.call(0.25, 1.0)
	if top - feet.y >= LOWEST_CLIMB and top - feet.y <= 1.25 and not win.has("turn"):
		for far: float in [0.86, 0.7, 0.55]:
			var at: Vector3 = win.centre + win.out * far
			at.y = top + 0.04
			if _fits(at) and clear.call(0.3, far + float(win.near)) and _world.ray(at, at + Vector3.DOWN * (up + 2.0), Site.LAYER_WORLD):
				win.jump = true
				win.land = at
				break
		var low := up <= 0.8
		win.up_s = 0.25 if low else 0.45
		win.through_s = 0.2 if low else 0.3
	return win if win.rest or win.jump else {}


## The wall under a gun lost a row or is gone.
func rest_gone(win: Dictionary) -> bool:
	var p: Piece = pieces.get(int(win.work))
	return p == null or p.rows != int(win.rows)


## A crouched player fits with the feet at `at`.
func _fits(at: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = Player.RADIUS - 0.005
	shape.height = Player.CROUCH_H
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform.origin = at + Vector3(0, Player.CROUCH_H / 2.0, 0)
	q.collision_mask = Site.LAYER_WORLD | CARS
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## From `at` to the middle line of the piece, in the plane.
func apart_from(p: Piece, at: Vector3) -> float:
	var q := p.pose().affine_inverse() * at
	var least := INF
	for l: Array in kind_of(p).legs:
		var near_line := Geometry2D.get_closest_point_to_segment(Vector2(q.x, q.z), Vector2(l[0], l[1]), Vector2(l[2], l[3]))
		least = minf(least, near_line.distance_to(Vector2(q.x, q.z)))
	return least


func _on_tile(_key: String, rect: Rect2) -> void:
	for p: Piece in pieces.values():
		if rect.grow(2.0).has_point(Vector2(p.place.x, p.place.z)):
			p.ground.clear()
			_queue[p.id] = true


func stats() -> Dictionary:
	var levels := [0, 0, 0, 0]
	for id in pieces:
		levels[pieces[id].level] += 1
	var draws := 0
	for cell: WorksHeap in cells.values():
		draws += cell.drawn
	return {"meshes": draws, "pieces": pieces.size(), "waiting": _queue.size(), "cells": cells.size(), "levels": levels, "longest": _longest, "loaded": _sacks != null}
