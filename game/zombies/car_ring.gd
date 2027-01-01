class_name CarRing
extends RefCounted
## The dead round a slow car with the own player in it: each one that this page moves gets a place at the hull, on both sides, in
## front and behind, and walks round the car to it. The server lets one of them open a door only when they stand like this (pulls.rs).

const FAR := 12.0                ## m from the car: from here they take their places
const SLOW := 1.0                ## m/s
const OFF := 0.35                ## m from the hull to the feet
const ROUND := 0.65              ## m from the hull: the way round it
const TAKEN := 0.55              ## m: a zombie of another page has the place
const STAY := 3                  ## at a car so many come to the doors before one climbs on it: the server wants them (mounts.rs)
const GOES_ON := 2.5             ## s up on the hood before it asks for the roof
const CLIMBS := [0, 1, 4, 5, ZombieKinds.SCREAMER]      ## a walker, a runner, a maimed one, a lurker, a screamer
const DOORS := [[-1, -0.14], [1, -0.14], [-1, 0.71], [-1, 0.71], [1, 0.71]]      ## of each seat: its side, its middle along the car

var pose := Transform3D.IDENTITY
var half := Vector3.ZERO
var spots: Array[Vector2] = []   ## in the frame of the car, the most important one first
var opens := false               ## one of them opens a door now
var places: Dictionary[int, Vector2] = {}      ## zombie -> its spot
var climbs: Dictionary[int, Dictionary] = {}   ## zombie -> {slot, f, yaw}: from its spot it climbs on the vehicle
var car: Vehicle

static var _starts: Array[Array] = []


## The climbs from the ground on a vehicle: [{slot, f, at (x and z in the frame of the vehicle), yaw}], and those from a lower place: [{slot, from}].
static func starts(kind: int) -> Array:
	if _starts.is_empty():
		_starts = [[], []]
		var seen := {}
		for c: Dictionary in ZombiesOnCars.data().climbs.values():
			var key := Vector2i(int(c.vehicle), int(c.slot))
			var f: int = seen.get(key, 0)
			seen[key] = f + 1
			var row := {"slot": key.y, "f": f}
			if c.start is Array:
				row.merge({"at": Vector2(c.start[0], c.start[1]), "yaw": deg_to_rad(c.start[2])})
			else:
				row.from = [2, 3] if ZombiesOnCars.data().slots[key.x][key.y].has("turret") else [int(c.start)]
			_starts[key.x].append(row)
	return _starts[kind] if kind >= 0 else []


## The ring round the vehicle `v` for one who sits in seat `s`.
static func of(v: Vehicle, s: int) -> CarRing:
	var r := CarRing.new()
	r.car = v
	r.pose = v.transform
	r.half = v.kind.half
	if v.kind.clips != 0:                # no door opens: they only stand round it
		var box := ZombieHulls.box(v.kind)
		r.pose = v.transform.translated_local(Vector3(0, 0, box.get_center().z))
		r.half = box.size / 2.0
		for z: float in [-0.25, 0.25, -0.75, 0.75]:
			for x: int in [-1, 1]:
				r.spots.append(Vector2(x * (r.half.x + OFF), z * r.half.z))
		for x: float in [-0.45, 0.45]:
			for z: int in [-1, 1]:
				r.spots.append(Vector2(x * r.half.x, z * (r.half.z + OFF)))
		return r
	var side: int = DOORS[s][0]
	var x := r.half.x + OFF
	var own: float = DOORS[s][1]
	var other := 0.57                  # the middle between the front door and the rear one is 0.285
	r.spots = [Vector2(side * x, own), Vector2(-side * x, 0.71), Vector2(-side * x, -0.14), Vector2(side * x, other - own),
		Vector2(-0.4, -r.half.z - OFF), Vector2(0.4, r.half.z + OFF), Vector2(0.4, -r.half.z - OFF), Vector2(-0.4, r.half.z + OFF)]
	return r


## Each spot gets the nearest one; who had a place in `before`, the ring of the last frame (or null), keeps it unless another spot needs him.
## `free(slot)` = nobody is on that place of the vehicle.
func share(all: Dictionary[int, Zombie], mine: Callable, before: CarRing, free := func(_slot: int) -> bool: return false) -> void:
	var back := pose.affine_inverse()
	var near: Array[Zombie] = []
	var others: Array[Vector2] = []
	for id in all:
		var z := all[id]
		if z.mode in [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.DEAD] or z.draw.distance_squared_to(pose.origin) > FAR * FAR:
			continue
		if not mine.call(z):
			var at := back * z.draw
			others.append(Vector2(at.x, at.z))
		elif not z.boss() and not z.crawls() and z.target == 0 and not z.seeks():
			near.append(z)
	for i in spots.size():
		if i == (0 if car.kind.clips != 0 else STAY):
			_send_up(near, back, before, free)
		if near.is_empty():
			return
		var spot := spots[i]
		if others.any(func(at: Vector2) -> bool: return at.distance_to(spot) < TAKEN):
			continue
		var best: Zombie
		var least := INF
		for z in near:
			var at := back * z.position
			var d := spot.distance_to(Vector2(at.x, at.z)) - (1.5 if before and before.places.get(z.id) == spot else 0.0)
			if d < least:
				least = d
				best = z
		places[best.id] = spot
		near.erase(best)


## One for each free place on the vehicle, the nearest one to a start of a climb.
func _send_up(near: Array[Zombie], back: Transform3D, before: CarRing, free: Callable) -> void:
	var shift := back * car.transform              # the ring of a BTR has another middle
	var taken: Array[int] = []
	for row: Dictionary in starts(car.kind.clips):
		if not row.has("at") or row.slot in taken or not free.call(row.slot):
			continue
		var start: Vector3 = shift * Vector3(row.at.x, 0, row.at.y)
		var spot := Vector2(start.x, start.z)
		var best: Zombie
		var least := INF
		for z in near:
			if z.k not in CLIMBS or z.lost & (ZombieKinds.ARM_L | ZombieKinds.ARM_R):
				continue
			var at := back * z.position
			var old: Dictionary = before.climbs.get(z.id, {}) if before else {}
			var d := spot.distance_to(Vector2(at.x, at.z)) - (3.0 if old and old.slot == row.slot and old.f == row.f else 0.0)
			if d < least:
				least = d
				best = z
		if best:
			taken.append(row.slot)
			places[best.id] = spot
			climbs[best.id] = row
			near.erase(best)


## The next place of one who stands at `from` and wants to come to `spot`: straight there, or first to a corner of the car.
func step(from: Vector3, spot: Vector2) -> Vector3:
	var l := pose.affine_inverse() * from
	var at := Vector2(l.x, l.z)
	var to := spot
	if _crosses(at, spot):
		var least := INF
		for i in 4:
			var corner := Vector2((half.x + ROUND) * (1 if i & 1 else -1), (half.z + ROUND) * (1 if i & 2 else -1))
			if at.distance_to(corner) < 0.3 or _crosses(at, corner):
				continue
			var way := at.distance_to(corner) + corner.distance_to(spot) + (2.0 * half.x if _crosses(corner, spot) else 0.0)
			if way < least:
				least = way
				to = corner
	return pose * Vector3(to.x, l.y, to.y)


## The line from `a` to `b` goes through the hull.
func _crosses(a: Vector2, b: Vector2) -> bool:
	var box := Vector2(half.x, half.z) + Vector2.ONE * 0.2
	var lo := 0.0
	var hi := 1.0
	for i in 2:
		var d := b[i] - a[i]
		if absf(d) < 1e-6:
			if absf(a[i]) > box[i]:
				return false
			continue
		var p := (-box[i] - a[i]) / d
		var q := (box[i] - a[i]) / d
		lo = maxf(lo, minf(p, q))
		hi = minf(hi, maxf(p, q))
	return lo < hi


## It looks at the hull from its place.
func yaw_at(spot: Vector2) -> float:
	var way := Vector3(-signf(spot.x), 0, 0) if absf(spot.x) > half.x else Vector3(0, 0, -signf(spot.y))
	way = pose.basis * way
	return atan2(-way.x, -way.z)
