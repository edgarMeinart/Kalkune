extends Node3D
## The trees that vehicles press down and that bullets and blasts lean (treeFall.js of the old game). trees.gd draws them;
## this file knows when a tree leans, how far, and how it moves there.
##
## The state of a tree is an angle `a` (steps of 1.5 degrees), a direction `d` (0..63) and the height `y` (dm) where the trunk
## bends. 1..17 = it leans (30 after more rams), FELLED = it lies on its crown, FLAT = a vehicle went over the crown. The angle only
## grows. The server keeps it; the motion is each page's own. The page that simulates the vehicle, or that fired, tells the server.

const Trees := preload("res://plants/trees.gd")
const STEP := PI / 120.0
const FELLED := 58
const FLAT := 63
const LEAN_MAX := 17
const RAM_MAX := 30
const DIRS := 64
const LIST := 24                          ## trees in one message
const BUSH := 0.06                        ## m: the diameter below which a stem only bows
const BREAKS := 0.1                       ## m: a thicker trunk breaks, a thinner one bows
const STOPS := 0.12                       ## m: a thicker trunk is a wall for a vehicle
const SLOWEST := 0.4                      ## m/s
const CRAWL := 0.8
const AGAIN := 0.6                        ## s between two rams of one tree
const FAR := 200.0                        ## m: the motion shows up to here
const WITNESS := Vector2(0.4, 1.4)        ## s: a page near a blast of another player tells the server what still stands
const V_BLAST := 9.0
const CHIP := 4                           ## the pictures of the particles (module `fx`)
const SHARD := 6
const DUST_BOOK := 18
## Moskvich, BTR: arm = the height at which it pushes (m); soft = how much its own body takes of the hit; pull = its push without
## speed (N); keep = the part of the way to the ground that a bush stays down; half = the half size.
const PUSH: Array[Dictionary] = [{"arm": 0.5, "soft": 5.0, "pull": 5000.0, "keep": 0.35, "half": Vector2(0.84, 2.14)},
	{"arm": 1.0, "soft": 1.0, "pull": 80000.0, "keep": 0.7, "half": Vector2(1.5, 3.9)}]

class Motion:
	var at: Vector4                       ## as Plant.fall
	var to: Vector4
	var v := Vector2.ZERO
	var w := 0.0
	var falls := false

const NOTCH_AT := 0.3                ## bark.gdshader has the same two: where the depth of a notch ends, in radii from the middle
const NOTCH_SLOPE := 0.8
const OWN := 24                      ## so many trees have cut faces of their own outline
## The rings of the wood on a cut face: from, to (parts of the radius), the colour.
const RINGS: Array[Array] = [[0.0, 0.10, Color(0.62, 0.50, 0.38)], [0.10, 0.26, Color(1.12, 1.08, 1.0)], [0.26, 0.31, Color(0.80, 0.70, 0.56)], [0.31, 0.50, Color(1.16, 1.12, 1.04)],
	[0.50, 0.54, Color(0.82, 0.72, 0.58)], [0.54, 0.70, Color(1.18, 1.14, 1.06)], [0.70, 0.735, Color(0.84, 0.74, 0.60)], [0.735, 1.0, Color(1.22, 1.18, 1.10)]]
var state: Dictionary[int, Vector3i] = {} ## the number of a tree -> a, d, y; also of trees that are not loaded

var _world: World
var _trees: Trees
var _moving: Dictionary[Trees.Plant, Motion] = {}
var _bowed: Dictionary[Trees.Plant, bool] = {}
var _late: Array[Trees.Plant] = []
var _clock := 0.0
var _rams: Dictionary[Trees.Plant, float] = {}
var _since: Dictionary[int, float] = {}
var _waits: Array = []
var _told := PackedInt64Array()      # the numbers need 33 bits
var _told_v := 0.0
var _under: Dictionary[String, bool] = {}
var _under_now: Dictionary[String, bool] = {}
var _vehicles: Dictionary[int, Array] = {}      # of the last step: id -> [place, speed, time]
var _bodies_wait := 0.0
var _broken: Dictionary[Trees.Plant, bool] = {}
var cuts: Dictionary[int, int] = {}      ## the number of a tree that a blade felled -> the tilt of the cut, 64 parts of a half turn
var notches: Dictionary[int, Array] = {} ## the number of a tree -> [the direction of its fall, m, until when]
var _wedges := MultiMesh.new()       ## the open wood of the notches
var _faces := MultiMesh.new()        ## the smooth faces of the cuts, at the stump and at the trunk
var _heaps := MultiMesh.new()        ## the sawdust
var _wood := MultiMesh.new()
var _wood_due := false
var logs: Logs                      ## plants.gd sets it
var _own: Dictionary[int, MultiMeshInstance3D] = {}      ## tree -> its 2 faces of `_own_face`
var _paint: Material


## The damage by bullets that fells a trunk of the diameter `wide` (m).
static func strength(wide: float) -> int:
	return maxi(40, roundi(6000.0 * wide * wide))


## A vehicle hits a trunk of the diameter `wide` at the angle `a` with `v` m/s: [the speed that it keeps, or -1 when the tree
## stops it, the new angle of the tree].
static func ram(kind: int, mass: float, v: float, wide: float, a := 0) -> Array:
	var k := push_of(kind)
	var moment := 1.6e6 * wide ** 3 * (1.0 - minf(a, FELLED) / 70.0)      # N m; a tree that leans is weaker
	var need: float = 0.5 * moment * k.soft
	var have := 0.5 * mass * v * v
	if have > need or k.pull * k.arm >= moment:
		return [maxf(sqrt(maxf(0.0, v * v - 2.0 * need / mass)), minf(v, CRAWL)), FELLED]
	return [-1.0, mini(RAM_MAX, maxi(a, roundi(a + LEAN_MAX * have / need)))]


## The angle of a trunk of the diameter `wide` at `dist` m from a blast of the radius `radius`.
static func blown(radius: float, dist: float, wide: float) -> int:
	var k := 0.07 * radius * maxf(0.0, 1.0 - dist / (1.5 * radius)) / wide
	return FELLED if k >= 1.0 else roundi(LEAN_MAX * k ** 1.5)


## The new angle of a bush after a vehicle went over it.
static func pressed(kind: int, a: int) -> int:
	return maxi(a, roundi(a + (FELLED - a) * push_of(kind).keep))


## How vehicle kind `kind` pushes a tree: that of the two of PUSH, or of its row in `VehicleKind.ROWS`.
static func push_of(kind: int) -> Dictionary:
	if kind < PUSH.size():
		return PUSH[kind]
	var own := VehicleKind.trees_of(kind)
	return own if own else PUSH[0]


static func dir_of(x: float, z: float) -> int:
	return posmod(roundi(atan2(z, x) / TAU * DIRS), DIRS)


func setup(world: World, trees: Trees) -> void:
	_world = world
	_trees = trees
	_trees.on_set = _take
	_wood.transform_format = MultiMesh.TRANSFORM_3D
	_wood.mesh = _splinters()
	_wood.instance_count = 256
	_wood.visible_instance_count = 0
	_wood.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("b08d5e")
	paint.roughness = 0.95
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MultiMeshInstance3D.new()
	node.multimesh = _wood
	_paint = Lit.from(paint)
	node.material_override = _paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_faces.transform_format = MultiMesh.TRANSFORM_3D
	_faces.mesh = _face()
	_faces.instance_count = 128
	_faces.visible_instance_count = 0
	_faces.custom_aabb = _wood.custom_aabb
	var clean := MultiMeshInstance3D.new()
	clean.multimesh = _faces
	clean.material_override = node.material_override
	clean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(clean)
	_wedges.transform_format = MultiMesh.TRANSFORM_3D
	_wedges.mesh = _wedge()
	_wedges.instance_count = 32
	_wedges.visible_instance_count = 0
	_wedges.custom_aabb = _wood.custom_aabb
	var cut := MultiMeshInstance3D.new()
	cut.multimesh = _wedges
	cut.material_override = node.material_override
	cut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cut)
	_heaps.transform_format = MultiMesh.TRANSFORM_3D
	_heaps.mesh = _dust()
	_heaps.instance_count = 64
	_heaps.visible_instance_count = 0
	_heaps.custom_aabb = _wood.custom_aabb
	var dust := MultiMeshInstance3D.new()
	dust.multimesh = _heaps
	dust.material_override = node.material_override
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)


## A cut face of the radius 1: the rings of the wood, the dark bark at the edge, and a low rim that closes the trunk.
func _face() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		var p := Vector3.RIGHT.rotated(Vector3.UP, i / 20.0 * TAU)
		var q := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) / 20.0 * TAU)
		for ring in RINGS:
			st.set_color(ring[2])
			st.set_normal(Vector3.UP)
			for v: Vector3 in [p * ring[0], p * ring[1], q * ring[1], p * ring[0], q * ring[1], q * ring[0]]:
				st.add_vertex(v)
		st.set_color(RINGS[-1][2])
		var low := Vector3.DOWN * 0.12
		for v: Vector3 in [p, 0.9 * p + low, q, q, 0.9 * p + low, 0.9 * q + low]:
			st.set_normal(Vector3(v.x, 0, v.z).normalized())
			st.add_vertex(v)
	return st.commit()


## The cut face of one trunk: its own outline, so nothing of it is outside the bark and nothing is missing.
func _own_face(edge: PackedVector2Array) -> ArrayMesh:
	var middle := Vector2.ZERO
	for p in edge:
		middle += p / edge.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in edge.size():
		var p := edge[i] - middle
		var q := edge[(i + 1) % edge.size()] - middle
		for ring in RINGS:
			st.set_color(ring[2])
			for v: Vector2 in [p * ring[0], p * ring[1], q * ring[1], p * ring[0], q * ring[1], q * ring[0]]:
				st.add_vertex(Vector3(middle.x + v.x, 0.0, middle.y + v.y))
	return st.commit()


## The faces of `n` round parts of trunks (logs.gd), drawn as the other cut faces.
func end_faces(n: int) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = _faces.mesh
	multi.instance_count = n
	multi.visible_instance_count = 0
	multi.custom_aabb = _wood.custom_aabb
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = _paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multi


## The two faces of a level cut at `t`, that of the trunk `off` m farther up; false: too many, or no outline.
func _show_own(t: Trees.Plant, off := 0.0) -> bool:
	if not _own.has(t.id):
		var edge := _trees.outline(t, t.fall.z)
		if edge.size() < 3 or _own.size() >= OWN:
			return false
		var both := MultiMesh.new()            # drawn as `_faces`, so it needs no pipeline of its own
		both.transform_format = MultiMesh.TRANSFORM_3D
		both.mesh = _own_face(edge)
		both.instance_count = 2
		both.custom_aabb = _wood.custom_aabb
		var node := MultiMeshInstance3D.new()
		node.multimesh = both
		node.material_override = _paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_own[t.id] = node
	var to := Vector2(t.fall.x, t.fall.y)
	var over := Basis(Vector3.UP.cross(Vector3(to.x, 0, to.y)).normalized(), to.length()) if to.length() > 1e-3 else Basis.IDENTITY
	_own[t.id].multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY if cuts.has(t.id) else Basis.from_scale(Vector3.ZERO), t.over(t.fall.z)))      # (a trunk that broke has splinters)
	var low := _trees.bark_at(t, t.fall.z)
	var high := _trees.bark_at(t, t.fall.z + t.fall.w + off) if off > 0.0 else low
	var k := high.y / low.y                  # a trunk is thinner farther up
	var end := t.point(t.fall.z + t.fall.w + off if off > 0.0 else t.fall.z + 0.7 * t.fall.w)
	_own[t.id].multimesh.set_instance_transform(1, Transform3D(over * Basis.from_scale(Vector3(k, -1, k)), end + over * Vector3(high.x - k * low.x, 0.0, high.z - k * low.z)))
	return true


## A chainsaw made a notch in a tree: it will fall in the direction `d` for `left` s; 0 = the notch is over.
func notch(id: int, d: int, y: int, left: float) -> void:
	if left <= 0.0:
		notches.erase(id)
	else:
		notches[id] = [d, y / 10.0, _clock + left]
	_wood_due = true


## The trunk cracks before it falls.
func crack(id: int, d: int, y: int) -> void:
	notches.erase(id)
	_wood_due = true
	var t: Trees.Plant = _trees.by_id.get(id)
	if t == null:
		return
	var at := t.over(y / 10.0)
	_play("tree_crack", at, 1.0, 0.9)
	_particles({"n": 26, "p": at, "jitter": t.r, "dir": Vector3.UP, "cone": 1.4, "speed": [0.6, 2.6], "tile": SHARD, "color": 0xd2ab72, "size": 0.014, "life": 1.0, "gravity": 1.0, "drag": 0.8, "stretch": 0.2, "hold": true})
	if _seen(t) and not t.down:
		var a := d / float(DIRS) * TAU
		_motion(t).v += Vector2(cos(a), sin(a)) * 0.05
		_leaves(t, 14, 0.8)


## The part 0..1 of the work of a saw that is `since` s at tree `t`, for who stands at `from` (the times of the server: src/game/saw.rs).
func saw_part(t: Trees.Plant, from: Vector3, since: float) -> float:
	if t.down:
		return minf(1.0, since / 2.0)
	var wide := 2.0 * t.r
	if wide < 0.12 or not notches.has(t.id):
		return minf(1.0, since / 0.6)
	var side := dir_of(from.x - t.at.x, from.z - t.at.z)
	var off := absi(posmod(side + DIRS / 2 - int(notches[t.id][0]) + DIRS / 2, DIRS) - DIRS / 2)
	return minf(1.0, since / ((0.6 + 5.0 * wide) * (1.0 if off <= 5 else 1.5)))


## The first trunk that lies in the way of a short tool: {t, s (m)} or {}.
func lying(from: Vector3, way: Vector3, far: float) -> Dictionary:
	var out := {}
	for t: Trees.Plant in _trees.near(from.x, from.z, 24.0):
		if not t.down or state.get(t.id, Vector3i.ZERO).x >= FLAT:
			continue
		for i in 40:
			var y := t.fall.z + 0.3 + i * 0.4
			if y > 0.75 * t.h:
				break
			var p := t.point(y)
			var s := clampf((p - from).dot(way), 0.0, far)
			if (from + way * s).distance_to(p) < 0.22 + t.r:
				if out.is_empty() or s < out.s:
					out = {"t": t, "s": s}
	return out


## The cut of a chainsaw that does not go through: a wedge of pale wood at the bark. Its origin is the middle of the trunk, +x the way of the fall.
func _wedge() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fresh := Color(1.35, 1.27, 1.12)
	var deep := Color(0.34, 0.26, 0.19)
	var turn := acos(NOTCH_AT)
	for roof in 2:                 # the flat floor, and the roof that comes down to it: they meet deep in the trunk
		var up := func(v: Vector2) -> Vector3: return Vector3(v.x, roof * NOTCH_SLOPE * (v.x - NOTCH_AT), v.y)
		st.set_normal(Vector3.UP if roof == 0 else Vector3(0.75, 0.65, 0.0))      # (the roof looks out, it does not go black)
		for i in 12:
			var p := Vector2.from_angle(lerpf(-turn, turn, i / 12.0)) * 0.99
			var q := Vector2.from_angle(lerpf(-turn, turn, (i + 1) / 12.0)) * 0.99
			var rows: Array[Array] = [[NOTCH_AT, deep], [NOTCH_AT + 0.05, deep], [NOTCH_AT + 0.16, fresh * 0.8], [1.0, fresh]]
			for k in 3:
				var from: float = rows[k][0]
				var to: float = rows[k + 1][0]
				var a := Vector2(minf(from, p.x), p.y)
				var b := Vector2(minf(from, q.x), q.y)
				var c := Vector2(minf(to, q.x), q.y)
				var d := Vector2(minf(to, p.x), p.y)
				for v: Array in [[a, k], [b, k], [c, k + 1], [a, k], [c, k + 1], [d, k + 1]]:
					st.set_color(rows[v[1]][1])
					st.add_vertex(up.call(v[0]))
	return st.commit()


## The sawdust under a cut, 1 m round it: a low heap and the crumbs beside it.
func _dust() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var rim: Array[Vector3] = []
	for i in 14:
		var p := Vector2.from_angle(TAU * i / 14.0) * random.randf_range(0.12, 0.26)
		rim.append(Vector3(p.x, -0.02, p.y))
	for i in 14:
		for v: Vector3 in [Vector3(0, 0.04, 0), rim[i], rim[(i + 1) % 14]]:
			st.set_color(Color(1.3, 1.22, 1.05) if v.y > 0.0 else Color(1.05, 0.95, 0.80))
			st.add_vertex(v)
	for i in 220:
		var at := Vector2.from_angle(random.randf() * TAU) * (0.25 + 0.75 * random.randf() ** 1.6)
		var turn := random.randf() * TAU
		st.set_color(Color.WHITE * random.randf_range(0.95, 1.3))
		for k in 3:
			var p := at + Vector2.from_angle(turn + TAU * k / 3.0) * random.randf_range(0.012, 0.03)
			st.add_vertex(Vector3(p.x, 0.03 + 0.01 * k, p.y))
	return st.commit()


## A blade felled these trees: [number, tilt, ...].
func clean(list: Array) -> void:
	for k in range(0, list.size(), 2):
		cuts[int(list[k])] = int(list[k + 1])
		var t: Trees.Plant = _trees.by_id.get(int(list[k]))
		if t:
			if _moving.has(t):               # it parts there, it does not bow
				_moving[t].to.w = 0.03 + 0.24 * t.r
				_moving[t].at.w = _moving[t].to.w
			_play("tree_crack", t.over(1.0), 0.8, 1.3)
			_particles({"n": 40, "p": t.over(state.get(t.id, Vector3i(0, 0, 10)).z / 10.0), "jitter": t.r, "dir": Vector3.UP, "cone": 1.3, "speed": [0.8, 3.5], "tile": SHARD, "color": 0xc9a878, "size": 0.012, "life": 1.1, "gravity": 1.0, "drag": 0.8,
				"stretch": 0.2, "hold": true})
	_wood_due = true


## The pale wood where a trunk broke: a ring of splinters of the radius 1.
func _splinters() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color.WHITE)
	var random := func(k: float) -> float: return fposmod(sin(k * 91.7 + 3.1) * 43758.5, 1.0)
	var spike := func(a: float, r: float, w: float, h: float, lean: float) -> void:
		var at := func(u: float, v: float, y: float) -> Vector3: return Vector3(cos(a) * v - sin(a) * u, y, sin(a) * v + cos(a) * u)
		var b: Array[Vector3] = [at.call(-w, r, -0.6), at.call(w, r, -0.6), at.call(0.0, r - w, -0.6)]
		var top: Vector3 = at.call(0.0, r * lean, h)
		for i in 3:
			for p: Vector3 in [b[i], b[(i + 1) % 3], top]:
				st.add_vertex(p)
	for i in 15:
		spike.call(i / 15.0 * TAU, 0.86, 0.2, 0.7 + 2.6 * random.call(i) ** 2, 0.95)
	for i in 7:
		spike.call(i / 7.0 * TAU + 0.3, 0.45, 0.24, 0.5 + 1.6 * random.call(i + 40), 0.8)
	st.generate_normals()
	return st.commit()


## The faces of a tree that a blade cut: of the stump and of the trunk. Both lie in the plane of the stroke, across the fall.
func cut_faces(t: Trees.Plant) -> Array[Transform3D]:
	var bark := _trees.bark_at(t, t.fall.z)
	var aside := Vector3(bark.x, 0.0, bark.z)
	var r := 0.95 * bark.y
	var tilt := cuts[t.id] / 64.0 * PI
	tilt = clampf(tilt if tilt < PI / 2.0 else tilt - PI, -0.8, 0.8)
	var to := Vector2(t.fall.x, t.fall.y)
	var way := Vector3(to.x, 0, to.y).normalized() if to.length() > 0.01 else Vector3.RIGHT
	var over := Basis(Vector3.UP.cross(way).normalized(), to.length())
	return [Transform3D(Basis(way, tilt).scaled_local(Vector3(r, r, r / cos(tilt))) * Basis(Vector3.UP, atan2(-way.z, way.x)), t.over(t.fall.z) + aside),
		Transform3D(over * Basis(Vector3.RIGHT, PI).scaled_local(Vector3(r, r, r)), t.point(t.fall.z + 0.7 * t.fall.w) + over * aside)]


func _show_wood() -> void:
	var n := 0
	var faces := 0
	var heaps := 0
	for id: int in _own.keys():
		if not (cuts.has(id) or logs.off(id)) or not _trees.by_id.has(id) or not _trees.by_id[id].shown:
			_own[id].queue_free()
			_own.erase(id)
	var cut: Array[Dictionary] = []      # what the bark must leave out
	for t: Trees.Plant in _broken.keys().slice(-256):
		if not t.shown:
			continue
		var off: int = logs.off(t.id)            # the parts of the trunk that lie by themselves
		if off:
			_trees.ring_at(t, t.fall.z, t.fall.w + off)
			cut.append({"t": t, "y": t.fall.z, "bark": _trees.bark_at(t, t.fall.z), "d": 0.0, "gap": t.fall.w + off})
			if _show_own(t, off) and cuts.has(t.id):
				continue
		elif cuts.has(t.id) and faces < _faces.instance_count - 1:
			_trees.ring_at(t, t.fall.z, t.fall.w)
			var level := absf(cuts[t.id]) < 3.0      # the cut of a saw, or a flat stroke
			var own := level and _show_own(t)
			if not own:
				var both := cut_faces(t)
				_faces.set_instance_transform(faces, both[0])
				_faces.set_instance_transform(faces + 1, both[1])
				faces += 2
			if level:
				var bark := _trees.bark_at(t, t.fall.z)
				cut.append({"t": t, "y": t.fall.z, "bark": bark, "d": 0.0, "gap": maxf(0.7 * t.fall.w, 0.005)})
				if heaps < _heaps.instance_count:
					_heaps.set_instance_transform(heaps, Transform3D(Basis(Vector3.UP, TAU * t.hash), Vector3(t.at.x, _trees.floor_at(t.at), t.at.z)))
					heaps += 1
			continue
		var r := t.r * 0.97
		_wood.set_instance_transform(n, Transform3D(Basis(Vector3.UP, TAU * t.hash).scaled_local(Vector3(r, minf(0.28, 1.4 * r), r)), t.over(t.fall.z)))
		n += 1
	_wood.visible_instance_count = n
	var wedges := 0
	for id: int in notches:
		var t: Trees.Plant = _trees.by_id.get(id)
		if t and t.shown and not t.down and wedges < _wedges.instance_count:
			var bark := _trees.bark_at(t, notches[id][1])
			var d := int(notches[id][0]) / float(DIRS) * TAU
			_wedges.set_instance_transform(wedges, Transform3D(Basis(Vector3.UP, -d).scaled_local(Vector3.ONE * bark.y), t.over(notches[id][1]) + Vector3(bark.x, 0.0, bark.z)))
			cut.append({"t": t, "y": notches[id][1], "bark": bark, "d": d, "gap": 0.0})
			if heaps < _heaps.instance_count:
				var under := t.at + Vector3(cos(d), 0.0, sin(d)) * 1.2 * t.r
				_heaps.set_instance_transform(heaps, Transform3D(Basis(Vector3.UP, TAU * t.hash), Vector3(under.x, _trees.floor_at(under), under.z)))
				heaps += 1
			wedges += 1
	_wedges.visible_instance_count = wedges
	_faces.visible_instance_count = faces
	_heaps.visible_instance_count = heaps
	_trees.saw_cuts(cut)


# ---------------------------------------------------------------- where a tree comes to rest
## The angle (rad) of a tree that lies in the direction `d`: on the ground, on its crown, or against a wall.
func _rest(t: Trees.Plant, a: int, d: Vector3, y0: float) -> float:
	var reach := 0.7 * t.h
	var crown := _trees.crown(t)
	var slope := atan2(_trees.floor_at(t.at + d * reach) - t.at.y, reach)
	var prop := atan2(minf(1.2, 0.3 * crown.x) * (0.3 if a >= FLAT else 1.0), crown.y)
	if 2.0 * t.r >= Logs.LEAST:              # its weight breaks the boughs under it: the trunk comes down to the ground at its far end
		prop = atan2(maxf(t.r, 0.2 if a >= FLAT else 0.4) - y0, 0.55 * t.h)
	var lies := clampf(PI / 2.0 - slope - prop, 0.7, 2.0)
	var from := t.at + Vector3(0, y0 + 0.6, 0)
	var k := 0.2
	while k < lies - 0.2:
		if not _world.ray(from, from + (d * sin(k) + Vector3.UP * cos(k)) * reach, Site.LAYER_WORLD).is_empty():
			return maxf(0.1, k - 0.06)
		k += 0.1
	return lies


## Where the state `s` brings the tree.
func _goal(t: Trees.Plant, s: Vector3i, exact := true) -> Vector4:
	var wide := 2.0 * t.r
	var way := Vector2.from_angle(s.y / float(DIRS) * TAU)
	var breaks := wide >= BREAKS
	if s.x < FELLED:
		var length := (0.09 if breaks else 0.5) * t.h
		return Vector4(way.x * s.x * STEP, way.y * s.x * STEP, maxf(0.0, s.z / 10.0 - 0.5 * length), length)
	var y0 := maxf(0.15 + 0.3 * t.hash, s.z / 10.0) if breaks else 0.0
	var k := _rest(t, s.x, Vector3(way.x, 0, way.y), y0) if exact else 1.45
	return Vector4(way.x * k, way.y * k, y0, 0.03 + 0.12 * wide if cuts.has(t.id) else 0.1 + 0.5 * wide if breaks else (0.5 if wide < BUSH else 0.25) * t.h)


# ---------------------------------------------------------------- what is seen and heard
func _play(sound: String, at: Vector3, volume: float, rate := 1.0) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(sound, at, volume, 0.0, null, rate)


func _particles(spec: Dictionary) -> void:
	var fx := _world.module(&"fx")
	if fx and fx.has_method("particles"):
		fx.particles(spec)


func _leaves(t: Trees.Plant, n: int, speed: float) -> void:
	var c := _trees.crown(t)
	var l := Vector2(t.fall.x, t.fall.y).length()
	var k := sin(l) / l if l > 1e-3 else 0.0
	var p := t.over(0.0) + Vector3(t.fall.x * k * c.y, maxf(0.5, cos(l) * c.y), t.fall.y * k * c.y)
	var color: int = 0x39482a if _trees.conifer(t) else [0xa9792c, 0x8f5a24, 0x7d6b2c][int(t.hash * 3.0)]
	_particles({"n": roundi(n * minf(1.0, c.x / 3.0)), "p": p, "jitter": 0.6 * c.x, "v": Vector3(0, 0.2 * speed, 0), "spread": speed, "tile": CHIP, "color": color,
		"size": 0.045, "life": [1.5, 4.0], "gravity": 0.16, "drag": 1.8, "spin": 6.0, "hold": true, "size_jitter": 0.5})


func _chips(t: Trees.Plant, y: float, way: Vector2) -> void:
	_particles({"n": 26, "p": t.over(y), "jitter": t.r, "dir": Vector3(way.x, 0.7, way.y).normalized(), "cone": 0.9, "speed": [1.0, 4.5], "tile": SHARD, "color": 0xb08d5e,
		"size": [0.03, 0.025], "life": [0.7, 1.5], "gravity": 1.0, "drag": 0.4, "spin": 10.0, "stretch": 0.12, "hold": true})


# ---------------------------------------------------------------- the motion
func _motion(t: Trees.Plant) -> Motion:
	if not _moving.has(t):
		var m := Motion.new()
		m.at = t.fall
		m.to = t.fall
		_moving[t] = m
	return _moving[t]


func _put(t: Trees.Plant, at: Vector4) -> void:
	_trees.bend(t, at.x, at.y, at.z, at.w)


func _seen(t: Trees.Plant) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and Vector2(t.at.x - camera.global_position.x, t.at.z - camera.global_position.z).length() < FAR


## The tree is at its place without a motion.
func _snap(t: Trees.Plant, a: int, exact: bool) -> void:
	_moving.erase(t)
	_put(t, _goal(t, state[t.id], exact) if a > 0 else Vector4(0, 0, 0, 1))
	_settle(t, a)


func _settle(t: Trees.Plant, a: int) -> void:
	var down := a >= FELLED
	if down != t.down:
		t.down = down
		_trees.look_at_ground(t)
	if down and 2.0 * t.r >= BREAKS:
		_broken[t] = true
	else:
		_broken.erase(t)
	_wood_due = true


## The tree goes to its new state, pushed with `v` m/s at the height `arm`.
func _go(t: Trees.Plant, s: Vector3i, was: int, v: float, arm: float) -> void:
	if not _seen(t):
		_snap(t, s.x, true)
		return
	var m := _motion(t)
	var wide := 2.0 * t.r
	m.to = _goal(t, s)
	var way := Vector2(m.to.x - m.at.x, m.to.y - m.at.y).normalized()
	if s.x >= FELLED and was < FELLED:
		m.falls = true
		m.w = maxf(m.w, clampf(v / maxf(2.0, 2.0 * arm + 0.1 * t.h), 0.25, 2.5))
		if wide >= BREAKS:                # a trunk breaks at once; only the way down takes time
			m.at.z = m.to.z
			m.at.w = m.to.w
		_play("tree_crack" if wide >= BREAKS else "tree_snap", t.over(m.to.z), clampf(0.3 + 2.2 * wide, 0.3, 1.0), clampf(1.25 - 0.9 * wide, 0.75, 1.2))
		if wide >= BREAKS:
			_chips(t, m.to.z, way)
		_leaves(t, 40, 1.2)
	else:
		m.v += way * clampf(0.05 * v, 0.05, 0.8)
		if s.x >= FELLED:
			_leaves(t, 24, 1.0)
			_play("tree_snap", t.at + Vector3(0, 0.5, 0), 0.7)
		elif wide >= BREAKS and s.x - was >= 2:
			_play("tree_snap", t.at + Vector3(0, 1.5, 0), clampf(0.3 + wide, 0.3, 0.8), 0.85)
			_leaves(t, 12, 0.6)
	_settle(t, s.x)
	_bodies_wait = 0.0


func _land(t: Trees.Plant, m: Motion) -> void:
	var wide := 2.0 * t.r
	var turn := Vector2(m.to.x, m.to.y)
	var d := turn.normalized()
	if turn.length() > 1.1:
		for k: float in [0.35, 0.6, 0.85]:
			var p := t.at + Vector3(d.x, 0, d.y) * k * t.h
			p.y = _trees.floor_at(p) + 0.2
			_particles({"n": 5 if wide >= BREAKS else 2, "p": p, "jitter": 0.5, "spread": 1.6, "v": Vector3(0, 0.7, 0), "tile": DUST_BOOK, "color": 0x7a6a55, "alpha": 0.4,
				"size": [0.5, 1.9], "life": [1.0, 2.0], "drag": 1.8})
	_leaves(t, 60, 2.4)
	if wide >= BUSH:
		_play("tree_fall" if wide >= BREAKS else "tree_snap", t.at + Vector3(d.x * 0.5 * t.h, 0.5, d.y * 0.5 * t.h), clampf(0.35 + 1.8 * wide, 0.35, 1.0), clampf(1.2 - 0.8 * wide, 0.8, 1.15))


func _move(t: Trees.Plant, m: Motion, delta: float) -> void:
	var soft := 1.0 - exp(-6.0 * delta)
	m.at.z += (m.to.z - m.at.z) * soft
	m.at.w += (m.to.w - m.at.w) * soft
	var now := Vector2(m.at.x, m.at.y)
	var to := Vector2(m.to.x, m.to.y)
	if _bowed.has(t):
		m.v = Vector2.ZERO
		m.w = maxf(m.w, 0.6)
	elif m.falls:
		m.w = (m.w + 14.7 / t.h * maxf(0.12, sin(minf(now.length(), PI / 2.0))) * delta) * exp(-0.25 * delta)
		if m.w * delta < now.distance_to(to):
			now = now.move_toward(to, m.w * delta)
		else:
			now = to
			m.falls = false
			m.v = -to.normalized() * 0.12 * minf(m.w, 2.5)
			m.w = 0.0
			_land(t, m)
			_bodies_wait = 0.0
	else:
		var w := 9.0 if t.down else clampf(9.0 / sqrt(t.h), 1.8, 6.0)
		m.v += ((to - now) * w * w - m.v * 2.0 * w * (0.4 if t.down else 0.14)) * delta
		now += m.v * delta
		if now.distance_to(to) < 0.002 and m.v.length() < 0.01:
			m.at = m.to
			now = to
			_moving.erase(t)
	m.at.x = now.x
	m.at.y = now.y
	_put(t, m.at)


# ---------------------------------------------------------------- the state
## This page saw it first: the server and the others get it.
func _tell(t: Trees.Plant, a: int, d: int, y: int, v: float, arm: float) -> void:
	if _apply(t.id, Vector3i(a, d, y), v, arm):
		_told.append_array([t.id, a, d, y])
		_told_v = maxf(_told_v, v)


func _apply(id: int, s: Vector3i, v: float, arm := 1.0) -> bool:
	var was: int = state.get(id, Vector3i.ZERO).x
	if was >= s.x:
		return false
	state[id] = s
	var t: Trees.Plant = _trees.by_id.get(id)
	if t:
		_go(t, s, was, v, arm)
	return true


## The trees of a tile came, or all: they take their state.
func _take(list: Array[Trees.Plant]) -> void:
	for t in list:
		if state.has(t.id):
			_snap(t, state[t.id].x, false)
			if state[t.id].x >= FELLED:
				_late.append(t)


# ---------------------------------------------------------------- the vehicles
## The trunk as a box against the box of a vehicle (`meet` of things.js): the way out, or zero.
func _meet(middle: Vector2, side: Vector2, half: Vector2, trunk: Vector2, r: float) -> Vector2:
	var d := trunk - middle
	var best := INF
	var out := Vector2.ZERO
	for axis: Vector2 in [side, Vector2(-side.y, side.x), Vector2.RIGHT, Vector2.DOWN]:
		var reach := half.x * absf(axis.dot(side)) + half.y * absf(axis.y * side.x - axis.x * side.y) + r * (absf(axis.x) + absf(axis.y))
		var over := reach - absf(d.dot(axis))
		if over <= 0.0:
			return Vector2.ZERO
		if over < best:
			best = over
			out = -axis if d.dot(axis) < 0.0 else axis
	return out


## The module `vehicles` calls this for each vehicle in each step of the physics. `id` = its number, `kind` 0 = Moskvich, 1 = BTR,
## `own` = this page simulates it, `pose` = its body (front = -z). Returns the speed that it keeps.
func vehicle(id: int, kind: int, own: bool, mass: float, pose: Transform3D, velocity: Vector3, delta: float) -> Vector3:
	_vehicles[id] = [pose.origin, velocity.length(), _clock, own]
	var side := Vector2(pose.basis.x.x, pose.basis.x.z)
	if side.length() < 0.3:               # it lies on its side
		return velocity
	side = side.normalized()
	if own and Vector2(velocity.x, velocity.z).length() >= SLOWEST:
		velocity = _drive_into(kind, mass, pose.origin, side, velocity, delta)
	_press(id, kind, own, pose.origin, side, velocity)
	return velocity


func _drive_into(kind: int, mass: float, at: Vector3, side: Vector2, velocity: Vector3, delta: float) -> Vector3:
	var push := push_of(kind)
	var middle := Vector2(at.x + velocity.x * delta * 2.0, at.z + velocity.z * delta * 2.0)
	for t in _trees.near(middle.x, middle.y, push.half.y + 2.5):
		var wide := 2.0 * t.r
		if wide < BUSH or t.down or absf(at.y - t.at.y) > 2.5:
			continue
		var post := t.over(push.arm)
		var n := _meet(middle, side, push.half, Vector2(post.x, post.z), t.r + 0.05)
		var vn := velocity.x * n.x + velocity.z * n.y
		if n == Vector2.ZERO or vn < SLOWEST:
			continue
		var s: Vector3i = state.get(t.id, Vector3i.ZERO)
		var hit := ram(kind, mass, vn, wide, s.x)
		var speed := Vector2(velocity.x, velocity.z).length()
		var d := dir_of(velocity.x, velocity.z)
		if hit[0] < 0.0:                  # the trunk is a wall: it stops the vehicle in the physics
			if _clock - float(_rams.get(t, -9.0)) < AGAIN:
				continue
			_rams[t] = _clock
			if hit[1] > s.x:
				_tell(t, hit[1], s.y if s.x >= 6 else d, s.z, speed, push.arm)
			continue
		velocity.x -= n.x * (vn - hit[0])
		velocity.z -= n.y * (vn - hit[0])
		# it breaks where the vehicle pushes; a trunk that bullets broke low down breaks there
		_tell(t, FELLED, d, s.z if s.x > 0 and s.z <= 10.0 * push.arm else 0, speed, push.arm)
	return velocity


## The bushes under a vehicle bow; the crown of a tree that lies goes flat.
func _press(id: int, kind: int, own: bool, at: Vector3, side: Vector2, velocity: Vector3) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.3:
		return
	var push := push_of(kind)
	var half: Vector2 = push.half
	var ahead := 1.0 if velocity.x * side.y - velocity.z * side.x >= 0.0 else -1.0      # the front or the rear leads
	var way := Vector2(side.y, -side.x) * ahead
	for t in _trees.near(at.x, at.z, half.y + 18.0):
		if absf(at.y - t.at.y) > 3.0:
			continue
		var r := Vector2(t.at.x - at.x, t.at.z - at.z)
		var along := r.dot(way)
		var wide := 2.0 * t.r
		var s: Vector3i = state.get(t.id, Vector3i.ZERO)
		var falls := _moving.has(t) and _moving[t].falls
		if absf(r.dot(side)) < half.x + t.r and absf(along) < half.y + 0.1 and (wide < BUSH or falls):
			# the leading end is some way past the foot: the trunk has to lean at least so much
			var k := minf(1.4, atan2(half.y - along + 0.1, push.arm))
			var m := _motion(t)
			var have := m.at.x * way.x + m.at.y * way.y
			if wide < BUSH:
				_bowed[t] = true
				m.at.x += (way.x * k - m.at.x) * 0.35
				m.at.y += (way.y * k - m.at.y) * 0.35
				m.at.w += (0.4 * t.h - m.at.w) * 0.35
			elif k > have:
				_bowed[t] = true
				m.at.x += way.x * (k - have)
				m.at.y += way.y * (k - have)
			var key := "%d %d" % [id, t.id]
			_under_now[key] = true
			if wide < BUSH and wide > 0.025 and not _under.has(key):
				_under[key] = true
				_leaves(t, 14, 1.0)
				_play("tree_snap", t.at + Vector3(0, 0.4, 0), 0.35, 1.25)
				if own:
					var a := mini(FELLED - 1, pressed(kind, s.x))
					if a > s.x:
						_tell(t, a, dir_of(way.x, way.y), 0, speed, push.arm)
		elif own and t.down and s.x == FELLED and not falls and (wide < Logs.LEAST or kind == 1 and wide < Logs.THIN and logs.off(t.id) == 0):
			var d := Vector2(t.fall.x, t.fall.y).normalized()
			var more := 0.0 if wide < Logs.LEAST else 0.4      # its bow is at the trunk, not over it
			for i in 18:
				var p := r + d * (0.04 + 0.045 * i) * t.h
				if absf(p.dot(side)) <= half.x + more and absf(p.x * side.y - p.y * side.x) <= half.y + more:
					_tell(t, FLAT, s.y, s.z, speed, push.arm)
					break


## The trunks as bodies: those round the player, and those that a vehicle of this page can meet.
func _give_bodies() -> void:
	var wanted := {}
	var feet := _world.player.global_position if _world.player else Vector3.ZERO
	for t in _trees.near(feet.x, feet.z, 6.0):
		if not t.down:
			wanted[t] = Trees.LAYER_TRUNKS
	for id: int in _vehicles.keys():
		var v: Array = _vehicles[id]
		if _clock - v[2] > 1.0:
			_vehicles.erase(id)
			continue
		if not v[3] or v[1] < 0.05:
			continue
		var reach: float = 8.0 + 0.5 * v[1]
		for t in _trees.near(v[0].x, v[0].z, reach + 16.0):
			if 2.0 * t.r < STOPS or (_moving.has(t) and _moving[t].falls):
				continue
			if t.down and state.get(t.id, Vector3i.ZERO).x < FLAT:      # logs.gd
				continue
			if t.down or Vector2(t.at.x - v[0].x, t.at.z - v[0].z).length() < reach:
				wanted[t] = wanted.get(t, 0) | Trees.LAYER_STOPS
	_trees.set_bodies(wanted)


# ---------------------------------------------------------------- the blasts and the bullets
## A blast; `own` = this page fired it: it tells the server at once. The others wait and tell what still stands.
func blast(at: Vector3, radius: float, own: bool) -> void:
	if own:
		_blast_now(at, radius, true)
	else:
		_waits.append([_clock + randf_range(WITNESS.x, WITNESS.y), at, radius])


func _blast_now(p: Vector3, radius: float, first: bool) -> void:
	for t in _trees.near(p.x, p.z, minf(1.5 * radius, radius + 1.8)):
		if t.down or p.y < t.at.y - 3.0 or p.y > t.at.y + 0.8 * t.h:
			continue
		if not first and _clock - float(_since.get(t.id, -9.0)) < 3.0:
			continue
		# the pressure goes through no wall
		var to := Vector3(t.at.x, clampf(p.y, t.at.y + 0.5, t.at.y + 4.0), t.at.z)
		var way := p.distance_to(to)
		if way > 0.6 and p.y > t.at.y + 0.4:
			var hit := _world.ray(p + p.direction_to(to) * 0.15, to, Site.LAYER_WORLD)
			if not hit.is_empty() and p.distance_to(hit.position) < way - t.r - 0.3:
				continue
		var s: Vector3i = state.get(t.id, Vector3i.ZERO)
		var wide := 2.0 * t.r
		var dist := Vector2(t.at.x - p.x, t.at.z - p.z).length()
		var add := blown(radius, dist, wide)
		var a := mini(FELLED, FELLED if add >= FELLED else s.x + add)
		if a <= s.x:
			continue
		var high := p.y - t.at.y
		var y := high if dist < 1.2 and high > 0.3 and high < 0.6 * t.h else 0.3 + 1.1 * t.hash
		_since[t.id] = _clock
		_tell(t, a, dir_of(t.at.x - p.x, t.at.z - p.z) if dist > 0.05 else int(t.hash * DIRS), clampi(roundi(10.0 * y), 0, 255) if a >= FELLED and wide >= BREAKS else s.z, V_BLAST, 1.0)


## A bullet with `damage` flies from `from` to `to`: the trunks on its way as [number, the damage that fells it, dm].
func shot(from: Vector3, to: Vector3, damage: float, most := 8) -> Array:
	var out: Array = []
	var d := from.direction_to(to)
	for h in _trees.through(from, to):
		if out.size() >= most:
			break
		var t: Trees.Plant = h.t
		out.append([t.id, strength(2.0 * t.r), clampi(roundi(10.0 * h.y), 0, 255)])
		var p: Vector3 = t.over(h.y) - d * h.r
		_particles({"n": 7, "p": p, "dir": (Vector3.UP * 0.3 - d).normalized(), "cone": 0.6, "speed": [1.5, 4.0], "tile": SHARD, "color": 0xb08d5e, "size": 0.016, "life": 0.9,
			"gravity": 1.0, "drag": 0.6, "stretch": 0.3, "hold": true})
		_play("hit_wood", p, 0.8)
		if _seen(t) and not t.down:
			var k := clampf(0.0006 * damage / t.r, 0.004, 0.35) * minf(1.0, 0.3 + h.y / 4.0)
			_motion(t).v += Vector2(d.x, d.z) * k
			if k > 0.05:
				_leaves(t, 5, 0.4)
	return out


## How far a rocket flies to the first trunk that stops it, or INF.
func wall(from: Vector3, to: Vector3) -> float:
	for h in _trees.through(from, to):
		if 2.0 * h.r >= 0.07:
			return maxf(0.0, h.s - h.r)
	return INF


# ---------------------------------------------------------------- the server
## The list of the server: [number, angle, direction, height, ...]. All other trees stand.
func set_server(list: Array, clean_ones: Array = [], trunks: Array = []) -> void:
	cuts.clear()
	logs.set_server(trunks)
	for k in range(0, clean_ones.size(), 2):
		cuts[int(clean_ones[k])] = int(clean_ones[k + 1])
	var next: Dictionary[int, Vector3i] = {}
	for k in range(0, list.size(), 4):
		next[int(list[k])] = Vector3i(list[k + 1], list[k + 2], list[k + 3])
	for id: int in state.keys():
		if not next.has(id):
			state.erase(id)
			cuts.erase(id)
			if _trees.by_id.has(id):
				_snap(_trees.by_id[id], 0, true)
	state.assign(next)
	var here: Array[Trees.Plant] = []
	for id: int in next:
		if _trees.by_id.has(id):
			here.append(_trees.by_id[id])
	_take(here)
	_told.clear()


## Trees that another player leaned or felled.
func lean(list: Array, v: float) -> void:
	for k in range(0, list.size(), 4):
		_since[int(list[k])] = _clock
		_apply(int(list[k]), Vector3i(list[k + 1], list[k + 2], list[k + 3]), v)


## These trees are exactly so.
func put(list: Array) -> void:
	for k in range(0, list.size(), 4):
		var id := int(list[k])
		if int(list[k + 1]) > 0:
			state[id] = Vector3i(list[k + 1], list[k + 2], list[k + 3])
		else:
			state.erase(id)
			cuts.erase(id)
			logs.forget(id)
		if _trees.by_id.has(id):
			_snap(_trees.by_id[id], int(list[k + 1]), true)


func _send() -> void:
	if _told.is_empty():
		return
	var net := _world.module(&"net")
	if net and net.mode == "play":
		for k in range(0, _told.size(), LIST * 4):
			net.send({"t": "trees", "f": Array(_told.slice(k, k + LIST * 4)), "v": mini(40, roundi(_told_v))})
	_told.clear()
	_told_v = 0.0


func _physics_process(delta: float) -> void:
	if _trees == null:
		return
	_clock += delta
	_bowed.clear()
	_under = _under_now
	_under_now = {}
	for i in range(_waits.size() - 1, -1, -1):
		if _waits[i][0] <= _clock:
			var w: Array = _waits.pop_at(i)
			_blast_now(w[1], w[2], false)
	_bodies_wait -= delta
	if _bodies_wait <= 0.0:
		_bodies_wait = 0.1
		_give_bodies()
	for n in mini(6, _late.size()):
		var t: Trees.Plant = _late.pop_back()
		if state.has(t.id) and _trees.by_id.get(t.id) == t and not _moving.has(t):
			_snap(t, state[t.id].x, true)


func _process(delta: float) -> void:
	for t: Trees.Plant in _moving.keys():
		if _trees.by_id.get(t.id) == t:
			_move(t, _moving[t], minf(delta, 0.05))
		else:
			_moving.erase(t)
	_send()
	for t: Trees.Plant in _broken.keys():
		if _trees.by_id.get(t.id) != t:
			_broken.erase(t)
			_wood_due = true
	if _wood_due:
		_wood_due = false
		_show_wood()
