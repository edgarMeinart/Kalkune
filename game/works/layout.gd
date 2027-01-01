class_name WorksLayout
extends RefCounted
## From a piece of a sandbag wall to its sacks and its boxes: pure functions, the same input gives the same answer on each page.
##
## A place on a piece is `s`: m along its middle line, 0 = its middle. In the frame of a piece x goes to the right, z to the back,
## and its front is -z. Row 0 lies on the ground. Joints of a row do not lie over joints of the row below. At a free end an odd
## row ends with a short sack ACROSS the wall, and the top rows end earlier: no sack hangs over the air. At a joint with
## another piece an odd row ends with a sack that lies on both; it belongs to the piece with the lower number.

const ROW := 0.18                 ## m from row to row; a sack is 2 cm higher
const THICK := 0.32
const SHORT := 0.75               ## the length of a sack across the wall
const STEEP := 0.27               ## tan 15 degrees: more slope than this the rows do not follow
const REACH := 0.25               ## m between two places of the ground (`ground`)
const LEVEL := 0.02               ## less slope than this is flat: a box stands upright
const INSIDE := 0.03              ## m from a box to the body of its shadow
const DEEP := 0.15                ## m of a box in the ground
enum { STRAIGHT, CORNER, LOW, EMBRASURE, NEST }
enum { WHOLE, TORN, HALF, STUMP, HEAP }
enum { FLAT, TIED, BENT, EMPTY }  ## Sacks.SHAPES

## data/prices.json of the server (`walls`), for a page without `welcome.prices`: the walls of the tests.
const KEEPS := 0.6                ## of the speed of a round behind a wall
const WALLS := {
	"vehicle_sand": [60.0, 24.0],
	"thick": THICK, "stages": [[0.75, 1.0], [0.5, 1.0], [0.25, 0.67], [0.0, 0.35]], "sack": {"health": 10.0, "price": 5, "repair": 2.5},
	"kinds": [
		{"id": "straight", "energy": 40.0, "sacks": 24, "height": 1.1, "legs": [[-1.0, 0.0, 1.0, 0.0]]},
		{"id": "corner", "energy": 40.0, "sacks": 18, "height": 1.1, "legs": [[0.0, 0.0, -0.53, 0.53], [0.0, 0.0, 0.53, 0.53]]},
		{"id": "low", "energy": 15.0, "sacks": 12, "height": 0.55, "legs": [[-1.0, 0.0, 1.0, 0.0]]},
		{"id": "embrasure", "energy": 50.0, "sacks": 30, "height": 1.45, "legs": [[-1.0, 0.0, 1.0, 0.0]], "slot": [0.5, 0.72, 1.26]},
		NEST_KIND],
}
## The half round of sacks with a machine gun (`nests` of data/prices.json): 8 legs of one sack, the 4 in front lower than the shoulders.
const NEST_KIND := {"id": "nest", "energy": 60.0, "sacks": 61, "price": 20, "height": 1.46, "tops": [1.46, 1.46, 1.1, 1.1, 1.1, 1.1, 1.46, 1.46],
	"legs": [[-1.35, 0.0, -1.247, -0.517], [-1.247, -0.517, -0.955, -0.955], [-0.955, -0.955, -0.517, -1.247], [-0.517, -1.247, 0.0, -1.35], [0.0, -1.35, 0.517, -1.247], [0.517, -1.247, 0.955, -0.955], [0.955, -0.955, 1.247, -0.517], [1.247, -0.517, 1.35, 0.0]],
	"gun": {"id": "nsv", "w": 103, "pivot": [0.0, 1.28, -0.7], "seat": 0.95, "muzzle": 1.04, "arc": 60.0, "down": 10.0, "up": 25.0, "dmg": 95.0, "cd": 0.08, "mag": 50, "reload": 6.0, "range": 1800.0, "sand": 45.0, "heat": 2.2, "cool": 12.0, "ready": 35.0}}

## What is at one end of a piece.
class End:
	var rows := 0                 ## that go through the joint; 0 = a free end
	var own := false              ## the sacks on the joint are of this piece
	var bend := 0.0               ## rad: the turn of the other piece against this one

class Sack:
	var row: int
	var s: float
	var shape: int
	var pose: Transform3D         ## in the frame of the piece
	var four: Color               ## tone, dirt, sag, wear
	var born := 0                 ## on the ground: the stage that put it there


static func rows_of(kind: Dictionary) -> int:
	return roundi((float(kind.height) - LEVEL) / ROW)


## It is a half circle round its place: `s` is a way along the arc.
static func is_round(kind: Dictionary) -> bool:
	return kind.has("tops")


## The height of a whole piece at `s`.
static func top_of(kind: Dictionary, s: float) -> float:
	if not is_round(kind):
		return kind.height
	var n: int = kind.tops.size()
	return kind.tops[clampi(int((s / half_of(kind) + 1.0) / 2.0 * n), 0, n - 1)]


## The stage of a piece with this part of its health.
static func stage_of(share: float, walls: Dictionary) -> int:
	for i in walls.stages.size():
		if share > float(walls.stages[i][0]):
			return i
	return HEAP


## The rows that stand in a stage.
static func standing(kind: Dictionary, stage: int, walls: Dictionary) -> int:
	return roundi(float(kind.height) * float(walls.stages[stage][1]) / ROW) if stage < HEAP else 0


## Half of the length of the middle line.
static func half_of(kind: Dictionary) -> float:
	var l: Array = kind.legs[-1]
	if is_round(kind):
		return Vector2(l[2] - l[0], l[3] - l[1]).length() * kind.legs.size() / 2.0
	return Vector2(l[2] - l[0], l[3] - l[1]).length() / (2.0 if kind.legs.size() == 1 else 1.0)


## The place `s` on the middle line, x along it. Beyond an end the line goes on.
static func on_line(kind: Dictionary, s: float) -> Transform3D:
	if kind.legs.size() == 1:
		return Transform3D(Basis.IDENTITY, Vector3(s, 0, 0))
	if is_round(kind):
		var r := -float(kind.legs[0][0])
		var half := half_of(kind)
		var a := clampf(s / half, -1.0, 1.0) * PI / 2.0
		var out := Transform3D(Basis(Vector3.UP, -a), Vector3(sin(a), 0, -cos(a)) * r)
		out.origin += out.basis.x * (s - clampf(s, -half, half))
		return out
	if s == 0.0:
		return Transform3D.IDENTITY
	var l: Array = kind.legs[1 if s > 0.0 else 0]
	var way := Vector2(l[2] - l[0], l[3] - l[1]).normalized()
	var at := way * absf(s)
	way *= signf(s)
	return Transform3D(Basis(Vector3.UP, atan2(-way.y, way.x)), Vector3(at.x, 0, at.y))


## The sacks of one side of a row as [m from the middle, 1 = across]; the sack in the middle and the one on a joint are not among them.
static func _side(kind: int, row: int, rows: int, free: bool, alone: bool, right: bool) -> Array:
	var odd := row % 2 == 1
	var top := rows - 1 - row     # 0 = the top row of a whole piece
	match kind:
		NEST:
			match row:
				6: return [[1.32, 0], [1.84, 0]]
				7: return [[1.21, 1], [1.6, 0], [1.97, 1]]
			return [[0.527, 0], [1.054, 0], [1.581, 0], [1.97, 1]] if odd else [[0.264, 0], [0.791, 0], [1.318, 0], [1.845, 0]]
		CORNER:
			if free and top == 1:
				return [[0.41, 1]]
			if free and top == 0:
				return [] if alone else [[0.25, 0]]
			return ([[0.25, 0], [0.63, 1]] if free else [[0.25, 0]]) if odd else [[0.5, 0]]
		EMBRASURE when row >= 4:
			match row:
				4: return [[0.52, 0], [0.88, 1]]
				5: return [[0.41, 1], [0.75, 0]] if free else [[0.52, 0]]
				6: return [[0.52, 0]] if free else [[0.52, 0], [0.88, 1]]
			return [[0.27, 0]] if free else [[0.27, 0], [0.79, 0]]
		LOW when free and top == 0:
			return [[0.25, 0], [0.64, 1]] if right else [[0.25, 0]]
		STRAIGHT when free and top == 1:
			return [[0.25, 0], [0.64, 1]]
		STRAIGHT when free and top == 0:
			return [[0.19 if right else 0.33, 0]] if alone else [[0.41, 1]]
	return ([[0.5, 0], [0.88, 1]] if free else [[0.5, 0]]) if odd else [[0.25, 0], [0.75, 0]]


static func _middle(kind: int, row: int, rows: int, alone: bool) -> bool:
	var odd := row % 2 == 1
	match kind:
		CORNER:
			return not odd or (alone and row == rows - 1)
		EMBRASURE:
			return odd and row < 4
		NEST:
			return odd and row < 6
		STRAIGHT when alone and row == rows - 1:
			return false
	return odd


## All places of a piece from below: [row, s, 1 = across, 1 = on a joint].
static func places(k: int, kind: Dictionary, stand: int, ends: Array[End]) -> Array[Array]:
	var rows := rows_of(kind)
	var half := half_of(kind)
	var out: Array[Array] = []
	for row in stand:
		var free := [ends[0].rows <= row, ends[1].rows <= row]
		var alone: bool = free[0] and free[1]
		var line: Array[Array] = []
		if _middle(k, row, rows, alone):
			line.append([row, 0.0, 0, 0])
		for i in 2:
			for p: Array in _side(k, row, rows, free[i], alone, i == 1):
				line.append([row, p[0] * (1.0 if i else -1.0), p[1], 0])
			if row % 2 == 1 and not free[i] and ends[i].own and not (k == EMBRASURE and row == 7):
				line.append([row, half * (1.0 if i else -1.0), 0, 1])
		line.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
		out.append_array(line)
	return out


## The height of the ground at `s`; `ground` has it each REACH from one step before the piece to one step behind it.
static func ground_at(ground: PackedFloat32Array, half: float, s: float) -> float:
	var at := clampf((s + half) / REACH + 1.0, 0.0, ground.size() - 1.001)
	return lerpf(ground[int(at)], ground[int(at) + 1], at - int(at))


static func ground_places(kind: Dictionary) -> PackedFloat32Array:
	var half := half_of(kind)
	var out := PackedFloat32Array()
	for i in roundi(2.0 * half / REACH) + 3:
		out.append(-half + (i - 1) * REACH)
	return out


## The sacks of a piece. `part` = how much of it is built (0..1), from below. `side` = the side of the heap (−1, 1), `torn` = the sacks
## that it lost since it was whole: so many of its top row are half empty.
static func sacks(id: int, k: int, kind: Dictionary, stage: int, stand: int, ends: Array[End], ground: PackedFloat32Array, part := 1.0, side := 1, torn := 0) -> Array[Sack]:
	var list := places(k, kind, stand, ends)
	list.resize(mini(list.size(), ceili(list.size() * part - 0.001)))
	var half := half_of(kind)
	var rng := RandomNumberGenerator.new()
	var out: Array[Sack] = []
	var tops := list.filter(func(p: Array) -> bool: return p[0] == stand - 1).size()
	var empty := _empty(id, list, stand, tops, torn - (_count(k, kind, ends) - list.size()) if part >= 1.0 else 0)
	var before := -1                                         # the look of the last sack: equal ones never lie side by side
	for i in list.size():
		var p := list[i]
		var row: int = p[0]
		var s: float = p[1]
		rng.seed = hash([id, row, roundi(s * 100.0)])
		var across: bool = p[2] == 1
		var first: bool = i == 0 or list[i - 1][0] != row
		var last: bool = i == list.size() - 1 or list[i + 1][0] != row
		if first:
			before = -1
		var free: bool = (first and ends[0].rows <= row) or (last and ends[1].rows <= row)
		var highest := row == stand - 1
		var one := Sack.new()
		one.row = row
		one.s = s
		var turned := rng.randf() < 0.5
		one.shape = TIED if rng.randf() < 0.28 else FLAT
		if across:
			one.shape = TIED if row % 2 == 1 and rng.randf() < 0.5 else FLAT
			turned = true                                # the ear looks to the back, where the player stands
		elif free and highest and row > 0:
			one.shape = BENT
			turned = first
		if not across and empty.has(i):
			one.shape = EMPTY
		if not across and one.shape != BENT and one.shape * 2 + int(turned) == before:
			turned = not turned
		before = one.shape * 2 + int(turned)
		var at := on_line(kind, s)
		if p[3]:
			at.basis = Basis(Vector3.UP, ends[int(s > 0.0)].bend / 2.0) * at.basis
		elif row % 2 == 0 and not across:                # a curve: the last sacks of both pieces close the gap at its outer side
			var end := ends[int(s > 0.0)]
			if end.rows > row and half - absf(s) < 0.3:
				at.origin += at.basis.x * signf(s) * tan(absf(end.bend) / 2.0) * THICK / 2.0
		var low := ground_at(ground, half, s - REACH)
		var high := ground_at(ground, half, s + REACH)
		var tilt := atan(clampf((high - low) / (2.0 * REACH), -STEEP, STEEP))
		at.origin.y = (low + high) / 2.0 + ROW * row if row else ground_at(ground, half, s)
		if stage == TORN and highest:
			at.origin.y -= rng.randf_range(0.01, 0.05)
		at.basis = at.basis * Basis(Vector3.BACK, tilt + deg_to_rad(rng.randf_range(-2.0, 2.0))) * Basis(Vector3.UP, deg_to_rad(rng.randf_range(-4.0, 4.0)))
		at.origin += at.basis.z * rng.randf_range(-0.02, 0.02) + at.basis.x * (0.0 if across else rng.randf_range(-0.015, 0.015))
		if across:
			at.basis = at.basis * Basis(Vector3.UP, -PI / 2.0) * Basis.from_scale(Vector3(SHORT, 1, 1))
		elif turned:
			at.basis = at.basis * Basis(Vector3.UP, PI)
		one.pose = at
		one.four = Color(rng.randf_range(-1.0, 1.0), rng.randf_range(0.6, 1.0) if row == 0 else rng.randf_range(0.0, 0.15), rng.randf_range(0.3, 0.9) if highest and row > 0 else 0.0,
			clampf(rng.randf() * 0.5 + 0.25 * stage, 0.0, 1.0))
		out.append(one)
	if stage >= HALF:
		_fallen(id, k, kind, stage, ground, side, out)
	return out


## The sacks of a whole piece with these ends.
static func _count(k: int, kind: Dictionary, ends: Array[End]) -> int:
	return places(k, kind, rows_of(kind), ends).size()


## How many sacks a piece lost.
static func torn_of(health: float, sacks: int, walls: Dictionary) -> int:
	return maxi(0, sacks - ceili(health / float(walls.sack.health)))


## Which places of `list` have a half empty sack: some of the top row, one after the other.
static func _empty(id: int, list: Array[Array], stand: int, tops: int, many: int) -> Dictionary:
	var out := {}
	many = mini(many, ceili(tops * 0.6))
	if many <= 0:
		return out
	var row := range(list.size() - tops, list.size())
	row.sort_custom(func(a: int, b: int) -> bool: return hash([id, stand, a]) < hash([id, stand, b]))
	for i: int in row.slice(0, many):
		out[i] = true
	return out


const SPOTS := [0.55, 0.12, 0.88, 0.32, 0.72, 0.22, 0.64]      ## of the length: what fell first stays where it is

## What fell lies on the ground beside the wall, most of it where the first strong blow went. A later stage only adds to it.
static func _fallen(id: int, k: int, kind: Dictionary, stage: int, ground: PackedFloat32Array, out_side: int, out: Array[Sack]) -> void:
	var half := half_of(kind)
	var less := (1 if k == CORNER else 0) + (2 if k == LOW else 0)
	var many: int = {HALF: 5, STUMP: 7, HEAP: 11}[stage] - less
	var rng := RandomNumberGenerator.new()
	for i in many:
		rng.seed = hash([id, 100 + i])
		var on_it := i >= 7 - less             # the heap lies where the wall was
		var s := lerpf(-half + 0.25, half - 0.25, (i - 7 + less + 0.5) / 4.0 if on_it else float(SPOTS[i])) + rng.randf_range(-0.05, 0.05)
		var off := rng.randf_range(-0.12, 0.12) if on_it else (out_side if out_side else 1) * (-1.0 if i % 4 == 3 else 1.0) * rng.randf_range(0.36, 0.52)
		var one := Sack.new()
		one.row = -1
		one.born = HEAP if on_it else HALF if i < 5 - less else STUMP
		one.s = s
		one.shape = EMPTY if i % 3 else FLAT
		var at := on_line(kind, s)
		at.origin += at.basis.z * off
		at.origin.y = ground_at(ground, half, s) + (0.05 * (i % 2) if on_it else 0.0)
		at.basis = at.basis * Basis(Vector3.UP, rng.randf_range(-0.8, 0.8)) * Basis(Vector3.BACK, rng.randf_range(-0.08, 0.08))
		one.pose = at
		one.four = Color(rng.randf_range(-1.0, 1.0), rng.randf_range(0.6, 1.0), 0.3, rng.randf_range(0.35, 0.65))
		out.append(one)


## The boxes of the body as [from s, to s, from m, to m] over the ground; `stand` rows stand, `ends` as above.
static func boxes(k: int, kind: Dictionary, stand: int, ends: Array[End]) -> Array[Array]:
	if stand == 0:
		return []
	var rows := rows_of(kind)
	var half := half_of(kind)
	var top := float(kind.height) if stand == rows else stand * ROW + LEVEL
	if k == NEST:
		var round_: Array[Array] = []
		var n: int = kind.legs.size()
		for i in n:
			round_.append([lerpf(-half, half, float(i) / n), lerpf(-half, half, float(i + 1) / n), 0.0, minf(top, kind.tops[i])])
		return round_
	var side_rows := {LOW: rows - 1}.get(k, rows - 2) as int      # of a free end of a whole piece
	var low := minf(top, side_rows * ROW + LEVEL)
	var out: Array[Array] = []
	var from := -half
	var to := half
	for i in 2:
		if ends[i].rows < stand and low < top:
			var s0 := -half if i == 0 else half - 0.5
			if k == EMBRASURE:
				out.append([s0, s0 + 0.5, float(kind.slot[1]), low])
			elif k != CORNER:
				out.append([s0, s0 + 0.5, 0.0, low])
			else:                                        # a leg of 0.75 m
				out.append([-half if i == 0 else 0.25, -0.25 if i == 0 else half, 0.0, low])
			if i == 0:
				from = out[-1][1]
			else:
				to = out[-1][0]
	if k == EMBRASURE and top > float(kind.slot[1]) + 0.01:
		var wide := float(kind.slot[0]) / 2.0
		out.append([-half, half, 0.0, float(kind.slot[1])])
		var sill := minf(top, float(kind.slot[2]))
		out.append([minf(from, -0.79), -wide, float(kind.slot[1]), sill])
		out.append([wide, maxf(to, 0.79), float(kind.slot[1]), sill])
		if top > sill:
			out.append([minf(from, -0.54), maxf(to, 0.54), sill, top])
	elif k == CORNER:
		out.append([from, 0.0, 0.0, top])
		out.append([0.0, to, 0.0, top])
	else:
		out.append([from, to, 0.0, top])
	return out


## The body of a shadow in a box of `boxes`: a cube of 1 m in this pose. It lies `INSIDE` the cloth on all sides, so it throws no shadow on its own sacks.
static func shade_of(kind: Dictionary, box: Array, ground: PackedFloat32Array) -> Transform3D:
	var half := half_of(kind)
	var line := on_line(kind, (box[0] + box[1]) / 2.0)
	var y0 := ground_at(ground, half, box[0])
	var y1 := ground_at(ground, half, box[1])
	var bottom: float = box[2] - (DEEP if box[2] == 0.0 else 0.0)
	var long: float = box[1] - box[0]
	line.origin.y = (y0 + y1) / 2.0 + (bottom + box[3] - INSIDE) / 2.0
	line.basis = line.basis * Basis(Vector3(long, y1 - y0, 0), Vector3(0, box[3] - INSIDE - bottom, 0), Vector3(0, 0, THICK - 2.0 * INSIDE))
	return line


## The shape of a box and its place in the frame of the piece. On a slope the box leans as the rows do.
static func shape_of(kind: Dictionary, box: Array, ground: PackedFloat32Array) -> Array:
	var half := half_of(kind)
	var mid: float = (box[0] + box[1]) / 2.0
	var line := on_line(kind, mid)
	var y0 := ground_at(ground, half, box[0])
	var y1 := ground_at(ground, half, box[1])
	var bottom: float = box[2] - (DEEP if box[2] == 0.0 else 0.0)
	var long: float = box[1] - box[0]
	if absf(y1 - y0) < LEVEL:
		var shape := BoxShape3D.new()
		shape.size = Vector3(long, box[3] - bottom, THICK)
		line.origin.y = (y0 + y1) / 2.0 + (bottom + box[3]) / 2.0
		return [shape, line]
	var points := PackedVector3Array()
	for z: float in [-THICK / 2.0, THICK / 2.0]:
		points.append_array([Vector3(-long / 2.0, y0 + bottom, z), Vector3(long / 2.0, y1 + bottom, z), Vector3(-long / 2.0, y0 + box[3], z), Vector3(long / 2.0, y1 + box[3], z)])
	var lean := ConvexPolygonShape3D.new()
	lean.points = points
	return [lean, line]
