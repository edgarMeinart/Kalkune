class_name ZombieBody
extends RefCounted
## One zombie on the screen: which clips it shows, what is torn off, its wounds, where a bullet hits it. The horde draws it.

const FADE := 0.22
const CUT_ROWS := 16                  ## pieces at one time
const PARTS: Array[String] = ["pelvis", "chest", "head", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r"]
const INNER := {"chest": 1, "pelvis": 2, "head": 3}      ## what a cut shows there (body.gdshader)
const WOUNDS := 8
const FOLLOW := {"pelvis": 0, "chest": 1, "head": 2, "upperarm_l": 3, "upperarm_r": 4, "lowerarm_l": 5, "lowerarm_r": 6, "thigh_l": 7, "thigh_r": 8, "calf_l": 9, "calf_r": 10}

## What a piece has more than a body.
class Cut:
	var row := 0                       ## of the state texture, after the rows of the bodies
	var planes: Array[Plane] = []      ## in the space of the body, in the pose of its death: the piece is where they point to
	var anchors: Array[int] = []       ## the part that each plane goes with
	var ends: Dictionary[String, PackedVector3Array] = {}      ## in the same space
	var radius: Dictionary[String, float] = {}
	var whole: Dictionary[String, PackedVector3Array] = {}      ## the capsules before the first cut
	var joints: Array[Array] = []
	var moves: Array[Transform3D] = []     ## of the 11 parts since the death

## One clip on its way.
class Act:
	var clip: String
	var row: int
	var rows: int
	var length: float
	var fps: float               ## rows a second
	var time := 0.0
	var rate := 1.0
	var once := false
	var weight := 0.0
	var goal := 1.0
	var pace := INF            ## of the weight, 1/s

var kind: int
var look: Dictionary
var rig: ZombieRig
var row: int                    ## of the state texture
var size: float                 ## against a player of 1.75 m
var _chest_trim := 0.0
var _fitted := false
var parts: Array[Dictionary] = []      ## the hit capsules: `Actor.BODY` in the size of this body
var _spans: Dictionary                 ## row of the clips -> m that its parts reach from the axis of the body; one for all of this size
var position := Vector3.ZERO
var yaw := 0.0
var lean := Basis.IDENTITY            ## with the ground, while it climbs
var velocity := Vector3.ZERO
var soil := 0.0                        ## how much earth lies on it, 0..1
var shine := 0.0                       ## how much more its eyes shine than usual
var lost := 0
var alive := true
var visible := false
var level := 0
var wounds := PackedFloat32Array()     ## 4 numbers each: place in the rest pose, radius
var ragdoll: ZombieRagdoll
var moves: Array[Transform3D] = []     ## of the 11 parts of a dead body since its death
var frozen := PackedFloat32Array()     ## the move of the 11 parts of a dead body
var dead := 0.0                        ## s since the death
var sunk := 0.0
var sinks := 0.12                      ## m/s, after its time
var lies := Vector3.INF                ## where the dead one lies: a vehicle feels it there
var skip := 0.0                        ## s that wait: a far body moves in steps
var _plain := false                    ## what `write` wrote the last time: one clip and nothing else
var _told := -1                        ## … and with these parts lost
var crowd: RefCounted                  ## where ZombieHorde draws it at `crowd_level`
var crowd_level := -1
var tall := 0.0                        ## m, `look.h`
var posed := false                     ## its row of the texture has a pose of its own, not that of the body before it
var family := ""                      ## the skeleton whose clips it has: a specialist has a model of his own (`source`)
var cut: Cut                           ## it is a piece of a body (slice.gd), null = whole
var swing := Vector3.ZERO              ## the chest after a hit: axis × angle in the world
var base: Act
var shot: Act

var _acts: Array[Act] = []
var _hold := false
var _hit_row := 0
var _hit_rows := 0
var _hit_t := INF
var _hit_weight := 0.0
var _speed := Vector3.ZERO
var _wound_at := 0


func _init(k: int, l: Dictionary, r: ZombieRig) -> void:
	kind = k
	look = l
	rig = r
	size = l.h / 1.75
	var wide: float = maxf(size, l.get("r", 0.3) / 0.3)
	for p: Dictionary in Actor.BODY:
		var own := p.duplicate()
		own.r = p.r * (wide if p.part == "pelvis" or p.part == "chest" else size)
		own.mass = p.mass * size ** 3
		for key: String in ["len", "ext"]:
			if p.has(key):
				own[key] = p[key] * size
		parts.append(own)
	_spans = r.spans.get_or_add(Vector2(size, wide), {})
	family = look.get("source", look.get("rig", ""))
	_fitted = look.has("source") and ZombieSpecialists.SKULLS.has(look.id)
	if _fitted:
		# Two heads on the same bones can reach different distances.
		_spans = _spans.get_or_add(look.id, {})
	# Actor.BODY starts with pelvis, chest and head. A hemisphere wider
	# than the length of the head can hide the entire skull at the neck.
	var radius: float = parts[1].r
	if radius > parts[2].len:
		_chest_trim = radius - ZombieRig.STUMPS[0] * size


# ---------------------------------------------------------------- the clips

func has(clip: String) -> bool:
	return rig.has(clip)


## {dur, hit (s of the contact), speed (m/s of the feet)}
func info(clip: String) -> Dictionary:
	return rig.meta.get(clip, {})


func _start(clip: String, fade: float) -> Act:
	var a := Act.new()
	var run: Array = rig.clips[clip]
	a.clip = clip
	a.row = int(run[0])
	a.rows = int(run[1])
	a.length = run[2]
	a.fps = run[3]
	_set_goal(a, 1.0, fade)
	_acts.append(a)
	return a


static func _set_goal(a: Act, goal: float, fade: float) -> void:
	a.goal = goal
	a.pace = 1.0 / fade if fade > 0.0 else INF
	if fade <= 0.0:
		a.weight = goal


## The clip under the others; `rate` = its speed.
func loop(clip: String, rate := 1.0, fade := FADE) -> void:
	if base == null or base.clip != clip:
		if base:
			_set_goal(base, 0.0, fade)
		base = _start(clip, fade if base else 0.0)
		base.time = randf() * base.length
		if shot:
			base.weight = 0.0
			base.goal = 0.0
	base.rate = rate


## The feet must leave the ground at the start of Leap. The page that
## simulates the hop knows its phase. Others see only the AIR snapshots.
## Hold the last row if the landing packet is late.
func flight(phase: float, delta: float, duration: float) -> void:
	var start := base == null or base.clip != "Leap"
	loop("Leap", 0.0, 0.08)
	if phase < 0.0:
		phase = 0.0 if start else base.time / base.length + delta / duration
	base.time = minf(phase, 0.9999) * base.length


## Keep the knee bend at impact. A full second of recovery with the
## feet planted would make a moving zombie slide several metres.
func leave_landing(rate: float) -> void:
	if shot and shot.clip == "LeapLand" and shot.time >= 0.16 and rate > 0.35:
		stop(0.11)


## A clip once over the loop. `hold`: it stays at its last pose. Returns its length in s.
func play(clip: String, rate := 1.0, fade := 0.12, hold := false) -> float:
	stop(fade)
	if not has(clip):
		return 0.0
	shot = _start(clip, fade)
	shot.once = true
	shot.rate = rate
	_hold = hold
	if base:
		_set_goal(base, 0.0, maxf(fade, 0.01))
	return shot.length / maxf(rate, 0.001)


## The clip `clip` stands at its second `t` in this frame: somebody else counts the time (a climb).
func pose(clip: String, t: float, fade := 0.0) -> void:
	if shot == null or shot.clip != clip:
		play(clip, 0.0, fade, true)
	if shot:
		shot.time = clampf(t, 0.0, shot.length)


func stop(fade := 0.18) -> void:
	if shot == null:
		return
	_set_goal(shot, 0.0, fade)
	shot = null
	if base:
		base.time = 0.0
		_set_goal(base, 1.0, fade)


func advance(delta: float) -> void:
	if shot and not _hold and shot.time / shot.rate >= shot.length / shot.rate - 0.15:
		stop(0.2)
	var over := false
	for a in _acts:
		a.time += delta * a.rate
		a.time = minf(a.time, a.length) if a.once else fposmod(a.time, a.length)
		a.weight = move_toward(a.weight, a.goal, a.pace * delta) if a.pace != INF else a.goal
		over = over or (a.weight <= 0.0 and a != base)
	if over:
		_acts = _acts.filter(func(a: Act) -> bool: return a.weight > 0.0 or a == base or a == shot)
	if _hit_t < INF:
		_hit_t += delta
		if _hit_t * ZombieRig.FPS >= _hit_rows - 1:
			_hit_t = INF
	if swing.length_squared() + _speed.length_squared() > 1e-5:
		var h := minf(delta, 0.04)
		_speed = (_speed - swing * 190.0 * h) * exp(-13.0 * h)
		swing += _speed * h
	else:
		swing = Vector3.ZERO


## The two clips with the most weight as (row, next row, part) and the part of the second one: 8 numbers.
func mix() -> PackedFloat32Array:
	var a: Act = null
	var b: Act = null
	for x in _acts:
		if a == null or x.weight > a.weight:
			b = a
			a = x
		elif b == null or x.weight > b.weight:
			b = x
	if a == null:
		a = _start("Idle1", 0.0)
	var f := a.time * a.fps
	var i := mini(int(f), a.rows - 1)
	var out := PackedFloat32Array([a.row + i, a.row + mini(i + 1, a.rows - 1), f - i, 0.0, 0.0, 0.0, 0.0, 0.0])
	if b and b.weight > 0.001:
		f = b.time * b.fps
		i = mini(int(f), b.rows - 1)
		out[3] = b.weight / (a.weight + b.weight)
		out[4] = b.row + i
		out[5] = b.row + mini(i + 1, b.rows - 1)
		out[6] = f - i
	return out


func _hit_state() -> PackedFloat32Array:
	if _hit_t == INF:
		return PackedFloat32Array([0, 0, 0, 0])
	var f := _hit_t * ZombieRig.FPS
	var i := mini(int(f), _hit_rows - 1)
	return PackedFloat32Array([_hit_row + i, _hit_row + mini(i + 1, _hit_rows - 1), f - i, _hit_weight])


# ---------------------------------------------------------------- the places

func transform() -> Transform3D:
	return Transform3D(lean * Basis(Vector3.UP, yaw + PI), position - Vector3(0, sunk, 0))


## The place of a joint of the skeleton in the world.
func joint(bone: String) -> Vector3:
	if cut:
		for j in cut.joints:
			if j[3] == bone:
				return transform() * cut.moves[PARTS.find(j[1])] * j[2]
	return transform() * _local(bone, mix())


func _local(bone: String, m: PackedFloat32Array, offset := Vector3.ZERO) -> Vector3:
	var i: int = ZombieRig.LARGE[bone]
	var v := rig.rest[i] + offset
	var a := rig.at(i, v, int(m[0]), int(m[1]), m[2])
	return a if m[3] <= 0.0 else a.lerp(rig.at(i, v, int(m[4]), int(m[5]), m[6]), m[3])


## The two ends of the capsule `p` of `parts`.
func capsule(p: Dictionary) -> PackedVector3Array:
	if cut:
		var to := transform() * cut.moves[PARTS.find(p.part)]
		return PackedVector3Array([to * cut.ends[p.part][0], to * cut.ends[p.part][1]])
	if moves and not alive:                # the ragdoll carried it away
		return _capsule(p, mix(), transform() * moves[PARTS.find(p.part)])
	return _capsule(p, mix(), transform())


func _capsule(p: Dictionary, m: PackedFloat32Array, to: Transform3D) -> PackedVector3Array:
	var a := _local(p.a, m)
	var b: Vector3
	if p.has("from"):
		b = a + (a - _local(p.from, m)).normalized() * float(p.len)
	else:
		b = _local(p.b, m)
		b += (b - a).normalized() * float(p.get("ext", 0.0))
	return PackedVector3Array([to * a, to * b])


## m from the axis of the body to the end of the farthest part in row `n` of the clips. A pose between two rows does not reach farther.
func _span(n: int) -> float:
	if not _spans.has(n):
		var most := 0.0
		for p in parts:
			for bone: String in [p.a, p.from if p.has("from") else p.b]:
				var at := rig.at(ZombieRig.LARGE[bone], rig.rest[ZombieRig.LARGE[bone]], n, n, 0.0)
				most = maxf(most, Vector2(at.x, at.z).length() + float(p.r) + float(p.get("len", 0.0)) + float(p.get("ext", 0.0)))
		if _fitted:
			var face: Array = ZombieSpecialists.SKULLS[look.id]
			var head: int = ZombieRig.LARGE.head
			for i in 2:
				var tip := rig.at(head, rig.rest[head] + face[i], n, n, 0.0)
				most = maxf(most, Vector2(tip.x, tip.z).length() + float(face[2]))
		_spans[n] = most + 0.01
	return _spans[n]


func gone(part: String, bits := lost) -> bool:
	return bits != 0 and bits >> maxi(ZombieRig.CUTS.find(part), 0) & 1 == 1 and part in ZombieRig.CUTS


## The nearest part on the ray: {part, position, dist} or {}. `was` = {to, mix, lost}: another pose than that of now.
func raycast(from: Vector3, way: Vector3, far: float, was := {}) -> Dictionary:
	var middle: Vector3 = (was.to.origin if was else position) + Vector3(0, float(look.h) / 2.0, 0)
	var near := from + way * clampf((middle - from).dot(way), 0.0, far)
	if not alive or near.distance_squared_to(middle) > float(look.h) ** 2:
		return {}
	var best := {}
	var m: PackedFloat32Array = was.mix if was else mix()
	var to: Transform3D = was.to if was else transform()
	# most rays go past it: outside of all that this pose reaches there is no part
	var back := to.affine_inverse()
	var o := back * from
	var d := back.basis * way
	var flat := Vector2(d.x, d.z)
	var span := maxf(_span(int(m[0])), _span(int(m[1])))
	if m[3] > 0.0:
		span = maxf(span, maxf(_span(int(m[4])), _span(int(m[5]))))
	if absf(flat.cross(Vector2(o.x, o.z))) > span * flat.length() and flat.length_squared() > 1e-6:
		return {}
	if _fitted:
		best = ZombieSpecialists.upper_body(self, from, way, far, to, m, was.get("lost", lost))
	for p in parts:
		if _fitted and p.part in ["chest", "head"]:
			continue
		if gone(p.part, was.get("lost", lost)):
			continue
		var ends := _capsule(p, m, to)
		# Retain the width at the ribs. Stop the upper cap one neck
		# radius above the collar, along the spine of the pose in view.
		if _chest_trim > 0.0 and p.part == "chest":
			ends[1] = ends[1].move_toward(ends[0], _chest_trim)
		var t := Actor.ray_capsule(from, way, ends[0], ends[1], p.r)
		if t >= 0.0 and t <= far and (best.is_empty() or t < best.dist):
			best = {"part": p.part, "position": from + way * t, "dist": t}
	return best


# ---------------------------------------------------------------- the damage

## A wound at the point `at` (world) of the body part `part`, `r` m wide.
func wound(at: Vector3, part: String, r := 0.05) -> void:
	var bone := "spine_02"
	for p in parts:
		if p.part == part:
			bone = p.a
	var m := mix()
	var back := transform() * rig.matrix(ZombieRig.LARGE[bone], int(m[0] if m[3] < 0.5 else m[4]))
	var p := back.affine_inverse() * at
	if wounds.is_empty():
		wounds.resize(4 * WOUNDS)
	var i := 4 * (_wound_at % WOUNDS)
	wounds[i] = p.x
	wounds[i + 1] = p.y
	wounds[i + 2] = p.z
	wounds[i + 3] = r * size
	_wound_at += 1


func wound_count() -> int:
	return mini(_wound_at, WOUNDS)


## The push of a hit from the direction `way`.
func flinch(part: String, way: Vector3, k := 1.0) -> void:
	var axis := Vector3.UP.cross(way)
	if axis.length_squared() > 1e-6:
		_speed += axis.normalized() * 7.0 * k / size
	if ZombieKinds.KINDS[kind].has("boss"):
		return
	var run: Array = rig.hits["HitHead" if part == "head" else "HitChest"]
	_hit_row = int(run[0])
	_hit_rows = int(run[1])
	_hit_t = 0.0
	_hit_weight = minf(1.0, 0.7 * k)


## Writes the first 4 texels of the state of this body.
func write(to: PackedFloat32Array) -> void:
	var i := 4 * ZombieRig.STATE * row
	var plain := _acts.size() == 1 and _hit_t == INF and swing == Vector3.ZERO and frozen.is_empty()
	if plain and _plain and _told == lost:      # most of a crowd: one clip that goes on, all else is as it was
		var a := _acts[0]
		var f := a.time * a.fps
		var r := mini(int(f), a.rows - 1)
		to[i] = a.row + r
		to[i + 1] = a.row + mini(r + 1, a.rows - 1)
		to[i + 2] = f - r
		return
	_plain = plain
	_told = lost
	var m := mix()
	var turned := Vector3.ZERO if swing == Vector3.ZERO else (lean.inverse() * swing).rotated(Vector3.UP, -(yaw + PI))
	for k in 7:
		to[i + k] = m[k]
	to[i + 7] = lost
	to[i + 8] = turned.x
	to[i + 9] = turned.y
	to[i + 10] = turned.z
	to[i + 11] = 0.0
	if _hit_t < INF:
		var hit := _hit_state()
		to[i + 11] = hit[3]
		to[i + 12] = hit[0]
		to[i + 13] = hit[1]
		to[i + 14] = hit[2]
	to[i + 15] = 0.0 if frozen.is_empty() else 1.0 if cut == null else 2.0 + cut.row


## Writes the wounds (a change is rare).
func write_wounds(to: PackedFloat32Array) -> void:
	var i := 4 * (ZombieRig.STATE * row + 4)
	for k in 4 * WOUNDS:
		to[i + k] = wounds[k] if k < wounds.size() else 0.0


func write_parts(to: PackedFloat32Array) -> void:
	var i := 4 * (ZombieRig.STATE * row + 12)
	for k in frozen.size():
		to[i + k] = frozen[k]


## The places of the 11 parts of the ragdoll: `moves` = the move of each part since the death, in the space of the body.
func pose_parts(now: Array[Transform3D]) -> void:
	moves = now
	frozen.resize(12 * now.size())
	for n in now.size():
		var m := now[n]
		for r in 3:
			var i := 12 * n + 4 * r
			frozen[i] = m.basis.x[r]
			frozen[i + 1] = m.basis.y[r]
			frozen[i + 2] = m.basis.z[r]
			frozen[i + 3] = m.origin[r]


# ---------------------------------------------------------------- the pieces

## The same body once more: the place, the pose and the wounds of `other`.
func twin(other: ZombieBody) -> void:
	position = other.position
	yaw = other.yaw
	lean = other.lean
	velocity = other.velocity
	soil = other.soil
	lost = other.lost
	alive = false
	visible = other.visible
	level = other.level
	posed = true
	wounds = other.wounds.duplicate()
	_wound_at = other._wound_at
	base = other.base
	shot = other.shot
	_acts = other._acts.duplicate()
	_hit_row = other._hit_row
	_hit_rows = other._hit_rows
	_hit_t = other._hit_t
	_hit_weight = other._hit_weight

## The first cut of a dead body: its capsules and joints as they are now.
func open_cut() -> Cut:
	var out := Cut.new()
	var m := mix()
	for p in parts:
		if gone(p.part):
			continue
		out.ends[p.part] = _capsule(p, m, Transform3D.IDENTITY)
		out.radius[p.part] = p.r
	for j: Array in Ragdoll.JOINTS:
		out.joints.append([j[0], j[1], _local(j[2], m), j[2]])
	for i in PARTS.size():
		out.moves.append(moves[i] if moves else Transform3D.IDENTITY)
	out.whole = out.ends
	return out


## This body is now the piece `piece` of what `from` was; `at` = the plane in the space of the body, `anchor` = the part that it went through.
func become(piece: Slice.Piece, from: Cut, at: Plane, anchor: String, r: int) -> void:
	cut = Cut.new()
	cut.row = r
	cut.whole = from.whole
	cut.joints = from.joints
	cut.planes = from.planes.duplicate()
	cut.anchors = from.anchors.duplicate()
	cut.planes.append(at if piece.side > 0.0 else -at)
	cut.ends = piece.ends
	cut.radius = piece.radius
	var carry := Slice.carriers(PARTS, cut.joints, piece.ends.keys())
	cut.anchors.append(PARTS.find(carry.get(anchor, piece.ends.keys()[0])))
	for i in cut.anchors.size():
		cut.anchors[i] = PARTS.find(carry.get(PARTS[cut.anchors[i]], piece.ends.keys()[0]))
	for part in PARTS:
		cut.moves.append(from.moves[PARTS.find(carry.get(part, piece.ends.keys()[0]))])
	parts = parts.filter(func(p: Dictionary) -> bool: return cut.ends.has(p.part))
	for i in parts.size():
		parts[i] = parts[i].duplicate()
		parts[i].mass *= clampf((cut.radius[parts[i].part] / parts[i].r) ** 2, 0.15, 1.0)
		parts[i].r = cut.radius[parts[i].part]
	pose_parts(cut.moves)


## The ragdoll moved the parts of this piece: `now` = their moves, in the order of `parts`.
func carry_parts(now: Array[Transform3D]) -> void:
	var carry := Slice.carriers(PARTS, cut.joints, cut.ends.keys())
	var by := {}
	for i in parts.size():
		by[parts[i].part] = now[i]
	for i in PARTS.size():
		if by.has(carry.get(PARTS[i])):
			cut.moves[i] = by[carry[PARTS[i]]]
	pose_parts(cut.moves)


## The middle of a piece in the world.
func middle() -> Vector3:
	var out := Vector3.ZERO
	for p in parts:
		var ends := capsule(p)
		out += (ends[0] + ends[1]) / (2.0 * parts.size())
	return out


## Writes the row of its cuts, `first` = the first row of the cuts.
func write_cut(to: PackedFloat32Array, first: int) -> void:
	var i := 4 * ZombieRig.STATE * (first + cut.row)
	var bits := 0
	for part in cut.ends:
		bits |= 1 << PARTS.find(part)
	var home := transform()
	var shown := 0
	for k in cut.planes.size():
		var p := cut.planes[k]
		var way := home * cut.moves[cut.anchors[k]]
		var now := way * p
		var back := way.affine_inverse()
		for row: Array in [[1 + k, p.normal, p.d], [5 + k, now.normal, now.d]]:
			for c in 3:
				to[i + 4 * row[0] + c] = row[1][c]
			to[i + 4 * row[0] + 3] = row[2]
		for r in 3:
			var x := i + 4 * (9 + 3 * k + r)
			to[x] = back.basis.x[r]
			to[x + 1] = back.basis.y[r]
			to[x + 2] = back.basis.z[r]
			to[x + 3] = back.origin[r]
	for p: Dictionary in Actor.BODY:
		if not cut.whole.has(p.part) or not cut.planes.any(func(q: Plane) -> bool: return absf(q.distance_to(cut.whole[p.part][0])) < 2.0 * p.r * size or q.is_point_over(cut.whole[p.part][0]) != q.is_point_over(cut.whole[p.part][1])):
			continue
		var x := i + 4 * (21 + 2 * shown)
		var ends := cut.whole[p.part]
		var kind: int = INNER.get(p.part, 0)
		for c in 3:
			to[x + c] = ends[0][c]
			to[x + 4 + c] = ends[1][c]
		to[x + 3] = p.r * size
		to[x + 7] = kind + (0.0 if kind == 3 else 0.022 * size if kind else 0.27 * p.r * size)
		shown += 1
	to[i] = bits
	to[i + 1] = cut.planes.size()
	to[i + 2] = shown
	to[i + 3] = 0.0
