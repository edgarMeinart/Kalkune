class_name ZombiesOnCars
extends RefCounted
## The dead on the vehicles (#224): the server decides who climbs, holds on, beats and falls; this gives each body its place and its clip
## in this frame, from the clock of the server and the drawn vehicle. Clips, places and ways of the root come from car_clips.json
## (blender/build_cars.py of kalkune-16). A way is [left, ahead, up, yaw, slope] of the root in the space of its start.

enum Step { CLIMBS, UP, FALLS, OVER }
enum How { LEFT, RIGHT, BACK, FRONT, THROWN, SHOT }

const FILE := "res://zombies/car_clips.json"
const ROUND: Array[String] = ["TopBeat", "TopFists", "TopFists"]      ## the blows of one that is up, again and again
const HOLDS := 2.0               ## m/s: a faster vehicle leaves it no hand free for a blow
const COMES := 0.3               ## s: from where it stood to the start of the climb
const FLIES := 1.0               ## s of a fall: it lies on the ground
const OVER_EDGE := 0.12          ## m past the edge of the plate it lets go
const HOP := 0.18                ## m that the flight goes up
const LATE := 0.25               ## s: an older blow makes no sound
const EDGES := {"left": Vector3.LEFT, "right": Vector3.RIGHT, "back": Vector3.BACK, "front": Vector3.FORWARD}      ## as `How`

## One zombie on one vehicle.
class Rider:
	extends RefCounted
	var z: int
	var c: int                    ## the vehicle …
	var slot: int                 ## … and the place on it
	var climb: String
	var step: Step
	var at: float                 ## s of the server: the start of the step
	var how := How.LEFT
	var land := Vector3.INF       ## where a fall ends, on the ground of this page
	var from := Transform3D.IDENTITY      ## against the vehicle: where the step began on this page …
	var begun := false            ## … once a frame has shown it
	var last := Transform3D.IDENTITY      ## against the vehicle, in the last frame
	var shown := false
	var free := Transform3D.IDENTITY      ## in the world: here it left the vehicle
	var flies := false
	var heard := -1.0             ## s of the step up to which it was heard

static var _data: Dictionary

var list: Dictionary[int, Rider] = {}
var _world: World
var _now: Callable


static func data() -> Dictionary:
	if _data.is_empty():
		_data = (load(FILE) as JSON).data
	return _data


func _init(world: World, now: Callable) -> void:
	_world = world
	_now = now


# ---------------------------------------------------------------- the messages

func take_all(rows: Array) -> void:
	list.clear()
	for r: Dictionary in rows:
		take(r)


func take(ev: Dictionary) -> void:
	var id := int(ev.z)
	if int(ev.st) == Step.OVER:
		list.erase(id)
		return
	var was: Rider = list.get(id)
	var r := Rider.new()
	r.z = id
	r.c = int(ev.c)
	r.slot = int(ev.s)
	r.step = int(ev.st) as Step
	r.at = float(ev.at)
	r.how = int(ev.get("how", 0)) as How
	if was and was.c == r.c and was.shown:
		r.last = was.last
		r.shown = true
	var v := _vehicle(r.c)
	if v:
		r.climb = climb_of(v.kind.clips, r.slot, int(ev.get("f", 0)))
	if ev.get("p") is Array:
		r.land = _ground(VehicleKind.vec(ev.p))
	list[id] = r


func has(id: int) -> bool:
	return list.has(id)


## Who is on that place of a vehicle, also one that climbs to it or falls from it; 0 = nobody.
func on(c: int, slot: int) -> int:
	for r: Rider in list.values():
		if r.c == c and r.slot == slot:
			return r.z
	return 0


func slot_of(id: int) -> int:
	return list[id].slot if list.has(id) else -1


## The clip of the climb number `f` to a place, in the order of the file.
static func climb_of(kind: int, slot: int, f: int) -> String:
	var climbs: Dictionary = data().climbs
	for title: String in climbs:
		if int(climbs[title].vehicle) == kind and int(climbs[title].slot) == slot:
			if f == 0:
				return title
			f -= 1
	return ""


# ---------------------------------------------------------------- the places

func _vehicle(c: int) -> Vehicle:
	var vehicles := _world.module(&"vehicles")
	var all: Variant = vehicles.get("list") if vehicles else null
	return all[c] if all is Array and c >= 0 and c < all.size() else null


func _ground(p: Vector3) -> Vector3:
	var territory := _world.module(&"territory")
	var y: float = territory.ground(p.x, p.z) if territory and territory.has_method("ground") else NAN
	if is_nan(y):
		var hit := _world.ray(p + Vector3(0, 1.5, 0), p - Vector3(0, 3, 0))
		y = hit.position.y if hit else p.y
	return Vector3(p.x, y, p.z)


static func _upright(yaw: float, slope := 0.0) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(slope))


## A place against the vehicle; that on the turret goes round with it.
static func place(v: Vehicle, slot: int) -> Transform3D:
	var s: Dictionary = data().slots[v.kind.clips][slot]
	var turned := _upright(s.yaw, s.up)
	if s.has("turret"):
		var gun := Transform3D(Basis(Vector3.UP, v.turret_yaw), v.kind.turret_at)
		return gun * Transform3D(turned, VehicleKind.vec(s.turret))
	return Transform3D(turned, VehicleKind.vec(s.at))


## The root at the second `t` of a climb in the space of its start; `other` = from the other side.
static func way(climb: Dictionary, t: float, other := false) -> Transform3D:
	var rows: Array = climb.way
	var k := clampf(t / float(climb.s), 0.0, 1.0) * (rows.size() - 1)
	var i := mini(int(k), rows.size() - 2)
	var a: Array = rows[i]
	var b: Array = rows[i + 1]
	var side := -1.0 if other else 1.0
	return Transform3D(_upright(side * lerpf(a[3], b[3], k - i), lerpf(a[4], b[4], k - i)),
		Vector3(-side * lerpf(a[0], b[0], k - i), lerpf(a[2], b[2], k - i), -lerpf(a[1], b[1], k - i)))


## The root against the vehicle while it climbs.
func _climbing(r: Rider, v: Vehicle, t: float) -> Transform3D:
	var climb: Dictionary = data().climbs[r.climb]
	var end := place(v, r.slot)
	var other := false
	var start: Transform3D
	if climb.start is Array:
		start = Transform3D(_upright(climb.start[2]), Vector3(climb.start[0], 0, climb.start[1]))
	else:
		var low := int(climb.start)
		if data().slots[v.kind.clips][r.slot].has("turret"):        # up from the side where it is
			other = r.from.origin.x > 0.0
			low += 1 if other else 0
		start = place(v, low)
		start.basis = _upright(data().slots[v.kind.clips][low].yaw)
	var own := start * way(climb, t, other)
	# the turret has turned: the end of the way goes with it
	var back := end * way(climb, climb.s, other).affine_inverse() * way(climb, t, other)
	own = own.interpolate_with(back, smoothstep(0.0, float(climb.s), t))
	# it stood beside the start
	return own * Transform3D.IDENTITY.interpolate_with((start * way(climb, 0.0, other)).affine_inverse() * r.from, 1.0 - smoothstep(0.0, COMES, t))


## The edge of the plate in the way of a fall: [to there in the space of the vehicle, m].
func _edge(r: Rider, v: Vehicle) -> Array:
	var side: Dictionary = data().slots[v.kind.clips][r.slot]
	var to := Vector3.ZERO
	if r.how < How.THROWN:
		to = EDGES.values()[r.how]
	elif r.land != Vector3.INF:
		to = v.transform.affine_inverse() * r.land - r.from.origin
		to.y = 0.0
	if not side.has("edge") or to.length() < 0.01:
		return [to.normalized(), 0.8]
	var best := ""
	for title: String in EDGES:
		if best.is_empty() or (EDGES[title] as Vector3).dot(to) > (EDGES[best] as Vector3).dot(to):
			best = title
	return [EDGES[best], float(side.edge[best])]


## Its clip when it falls to `to` (space of the vehicle).
static func fall_clip(from: Basis, to: Vector3, how: How) -> String:
	if how >= How.THROWN:
		return "TopThrown"
	var own := from.inverse() * to
	if absf(own.x) > absf(own.z):
		return "TopSlideL" if own.x < 0.0 else "TopSlideR"
	return "TopSlideB" if own.z > 0.0 else "TopThrown"


## Where the zombie is in this frame: {at, basis (it looks along −z), clip, t}, or {} when it is on no vehicle.
func pose(z: Zombie) -> Dictionary:
	var r: Rider = list.get(z.id)
	var v := _vehicle(r.c) if r else null
	if v == null or r.climb.is_empty():
		return {}
	var hull := Transform3D(v.basis.orthonormalized(), v.position)
	var t := maxf(0.0, float(_now.call()) - r.at)
	if not r.begun:
		r.begun = true
		if r.step == Step.CLIMBS:
			r.from = r.last if r.shown else hull.affine_inverse() * Transform3D(Basis(Vector3.UP, z.yaw), z.draw)
		else:
			r.from = r.last if r.shown else place(v, r.slot)
		r.heard = t if t > LATE else -1.0
	var out := {}
	match r.step:
		Step.CLIMBS:
			out = {"to": _climbing(r, v, t), "clip": r.climb, "t": t}
		Step.UP:
			out = _up(r, v, t)
		Step.FALLS:
			out = _falls(r, v, hull, t)
	r.heard = maxf(r.heard, t)
	var to: Transform3D = out.to
	if not r.flies:
		r.last = to.orthonormalized()
		r.shown = true
		to = hull * to
	return {"at": to.origin, "basis": to.basis.orthonormalized(), "clip": out.clip, "t": out.t}


func _up(r: Rider, v: Vehicle, t: float) -> Dictionary:
	var tops: Dictionary = data().tops
	var to := place(v, r.slot)
	if data().slots[v.kind.clips][r.slot].has("turret"):
		return {"to": to, "clip": "TopSight", "t": fposmod(t, tops.TopSight.s)}
	if v.velocity.length() > HOLDS:
		return {"to": to, "clip": "TopHold", "t": fposmod(t, tops.TopHold.s)}
	var whole := 0.0
	for title in ROUND:
		whole += tops[title].s
	var own := fposmod(t, whole)
	var from := t - own
	var out := {}
	for title in ROUND:
		var s: float = tops[title].s
		for hit: float in tops[title].hits:
			if from + hit > r.heard and from + hit <= t and t - from - hit < LATE:
				_blow(v, to)
		if out.is_empty() and own < s:
			out = {"to": to, "clip": title, "t": own}
		own -= s
		from += s
	return out if out else {"to": to, "clip": ROUND[-1], "t": tops[ROUND[-1]].s}


func _blow(v: Vehicle, to: Transform3D) -> void:
	_sound("z_door", v.transform * (to * Vector3(0, 0, -0.4)), 0.7, randf_range(0.85, 1.1))
	if not v.kind.armour:
		v.knock(0.5 * signf(to.origin.x) if absf(to.origin.x) > 0.05 else [-0.5, 0.5].pick_random())


## First it goes with the vehicle to the edge, then it flies through the world to the place where it lands.
func _falls(r: Rider, v: Vehicle, hull: Transform3D, t: float) -> Dictionary:
	var leaves: float = data().leaves
	var edge := _edge(r, v)
	var clip := fall_clip(r.from.basis, edge[0], r.how)
	var most: float = data().tops[clip].s
	if t < leaves and not r.flies:
		var out := r.from
		out.origin += edge[0] * (float(edge[1]) + OVER_EDGE) * pow(t / leaves, 1.6)
		return {"to": out, "clip": clip, "t": t}
	if not r.flies:
		r.flies = true
		r.free = hull * r.from.translated(edge[0] * (float(edge[1]) + OVER_EDGE))
		if r.land == Vector3.INF:
			r.land = _ground(r.free.origin + hull.basis * (edge[0] as Vector3) * 0.5)
	var k := clampf((t - leaves) / (FLIES - leaves), 0.0, 1.0)
	var ahead := -r.free.basis.z
	var flat := Basis(Vector3.UP, atan2(-ahead.x, -ahead.z))
	var at := r.free.origin.lerp(r.land, k)
	at.y = lerpf(r.free.origin.y, r.land.y, k * k) + 4.0 * HOP * k * (1.0 - k)
	if r.heard < FLIES and t >= FLIES and t - FLIES < LATE:
		_sound("body_fall", r.land, 0.9, randf_range(0.94, 1.06))
	return {"to": Transform3D(Basis(r.free.basis.orthonormalized().get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), k)), at), "clip": clip, "t": minf(t, most)}


func _sound(title: String, at: Vector3, volume: float, rate: float) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, volume, 0.0, null, rate)
