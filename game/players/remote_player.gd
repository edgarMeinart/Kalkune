class_name RemotePlayer
extends RefCounted
## Another player: what the server tells of him, his time line and his body.

var id: int
var name: String
var look: int
var mods: Array                 ## the modules of each gun
var alive := false
var crouched := false
var prone := false
var armored := false
var device := false             ## the laser or the light of his gun is on
var swims := false
var mounted := false
var lean := false
var peek := 0.0
var weapon := 255
var seat := {}                  ## {c, s}
var track := Track.new()
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var actor: Actor                ## null while he is far away
var tag: Label3D
var title: Label3D
var gone: Label3D               ## the mark of who left the game (`linger`), null = he plays
var gone_until := 0             ## ms of the clock of the page: his body goes then
var gone_s := -1                ## the seconds that the mark shows
var ride: Ride
var tooling := false            ## he kneels at the work of his profession (`jobs`)
var last_hit := {}              ## {part, point, way, w, t}: the push of the ragdoll
var walker: Object              ## his steps (`audio`)

var _drift := Vector3.ZERO      ## from the end of a ride to his place
var _drift_t := INF
var _air := false
var _level := 0.0               ## s without a move up or down
var _thrown := {}
var _sill_at := Vector3.INF
var _sill := NAN


func mods_of(w: int) -> Array:
	return mods[w] if w >= 0 and w < mods.size() else Guns.default_mods(w) if w >= 0 and w < Guns.list.size() else []


## He stands at this place (a spawn): no walk from the last place.
func put(at: Vector3, turn: float) -> void:
	stop_ride()
	track.reset(at, turn)
	position = at
	velocity = Vector3.ZERO
	yaw = turn
	_thrown = {}


## An entry of the snapshot (20 bytes at `at`), sent by the server at its time `t`.
func read(data: PackedByteArray, at: int, t: float) -> void:
	track.push(t - data[at + 19] / 1000.0, Vector3(data.decode_s32(at + 2), data.decode_s32(at + 6), data.decode_s32(at + 10)) / 100.0, data.decode_s16(at + 14) / 10000.0)
	pitch = data.decode_s8(at + 16) / 80.0
	var flags := data[at + 17]
	crouched = flags & 1 != 0
	alive = flags & 2 != 0
	armored = flags & 4 != 0
	lean = flags & 8 != 0
	prone = flags & 16 != 0
	device = flags & 32 != 0
	swims = flags & 64 != 0
	# on foot bit 3 is the look round a corner, and bit 7 with it its side
	var right := flags & 128 != 0
	peek = (1.0 if right else -1.0) if lean and seat.is_empty() else 0.0
	mounted = right and peek == 0.0
	weapon = data[at + 18]


func sample(time: float, delta: float) -> void:
	if track.poses.is_empty():
		return
	track.sample(time)
	position = track.at
	yaw = track.yaw
	# one pose: the velocity that came with it; else the velocity of the way, smoothed
	velocity = track.velocity if track.poses.size() < 2 else velocity.lerp(track.velocity, 1.0 - exp(-12.0 * delta))


func stop_ride() -> void:
	ride = null
	_drift_t = INF


## The way into the seat (`into`) or out of it; `vehicles` has the car.
static func start_ride(vehicles: Node, old: Ride, c: int, s: int, into: bool, feet: Vector3, turn: float) -> Ride:
	var pose: Transform3D = vehicles.pose(c)
	# from one seat to another of the same car: no way outside
	if into and old and old.car == c and old.fresh():
		return null
	if vehicles.kind(c) != 0 or pose.basis.y.normalized().y < 0.85 or vehicles.flood(c) > 0.3:
		return null
	var door: Vector3 = vehicles.exit_point(c, s)
	var r := Ride.enter(pose, c, s, door, feet, turn) if into else Ride.leave(pose, c, s, door)
	if r:
		vehicles.hold_door(c, s, r.door_time())
	return r


## The fields of `st` for a player in a car.
static func seat_state(vehicles: Node, st: Actor.State, c: int, s: int, leans: bool, turn: float, dead: bool) -> void:
	var at: Transform3D = vehicles.seat_pose(c, s, leans)
	st.seat = "drive" if s == 0 else "sit"
	st.position = at.origin
	st.car = at.basis.get_rotation_quaternion()
	st.ankles.assign(vehicles.foot_points(c, s))
	var port: bool = leans and vehicles.kind(c) == 1
	st.rel_yaw = wrapf(turn - vehicles.pose(c).basis.get_euler().y - vehicles.facing(c, s, port), -PI, PI)
	st.port = vehicles.port_gun(c, s, turn, st.pitch) if port and not dead else {}
	st.window = -PI / 2.0 * Ride.side_of(s) if leans and not port else 0.0
	st.seat_dead = dead


## The state for `Actor.update`.
func state(world: World, delta: float) -> Actor.State:
	var st := Actor.State.new()
	st.position = position
	st.velocity = velocity
	st.yaw = yaw
	st.pitch = pitch
	st.crouched = crouched
	st.prone = prone
	st.mounted = mounted
	st.peek = peek
	st.swims = swims
	var vehicles := world.module(&"vehicles")
	if vehicles and vehicles.has_method("pull_pose"):
		st.pull = vehicles.pull_pose(id)
		if st.pull:
			ride = null
			position = st.pull.at
			st.position = position
			return st
	if vehicles and _ride_state(vehicles, st, delta):
		return st
	if vehicles and seat:
		seat_state(vehicles, st, seat.c, seat.s, lean, yaw, not alive)
		position = st.position
		return st
	var works := world.module(&"works")
	if works and works.get("nests") != null:
		st.grips = works.nests.grips_of(id)
	if not swims:
		st.ladder = ladder_at(world.player, position)
	st.on_floor = not st.ladder.is_empty() or _on_ground(world, delta)
	_step_thrown(st, delta)
	st.sill = _sill_height(world)
	if tooling and not prone and not swims and velocity.length_squared() < 0.25 and actor:
		if CoverClips.ready(actor.body):
			st.task = &"LiftKneel"
		else:
			CoverClips.make(actor.body, world.get_tree())
	return st


## True: he is on his way into the seat or out of it.
func _ride_state(vehicles: Node, st: Actor.State, delta: float) -> bool:
	if ride:
		match ride.step(delta, vehicles.pose(ride.car), position):
			Ride.Phase.WALK:
				st.position = ride.position
				st.velocity = ride.velocity
				st.yaw = ride.yaw
				st.pitch = 0.0
				st.crouched = false
				st.prone = false
				st.mounted = false
				st.swims = false
				return true
			Ride.Phase.SEAT:
				seat_state(vehicles, st, ride.car, ride.seat, false, vehicles.pose(ride.car).basis.get_euler().y, false)
				st.ride = {"k": ride.k, "at": ride.at, "right": ride.right}
				return true
		if not ride.into:
			_drift = (ride.at - position).limit_length(2.0)
			_drift_t = 0.0
		ride = null
	if _drift_t < Ride.DRIFT:
		_drift_t += delta
		st.position += _drift * (1.0 - Puppet.ease_in_out(minf(1.0, _drift_t / Ride.DRIFT)))
	return false


static func ladder_at(player: Player, at: Vector3) -> Dictionary:
	for l in player.ladders:
		if absf(l.cx - at.x) > 2.0 or absf(l.cz - at.z) > 2.0 or at.y < l.z0 + 0.15 or at.y > l.z1 - 0.5:
			continue
		var p: Vector3 = l.inverse * at
		if p.x > l.x0 - 0.1 and p.x < l.x1 + 0.1 and p.z > l.y0 - 0.15 and p.z < l.y1 + 0.1:
			return {"yaw": l.yaw, "h": at.y - l.z0}
	return {}


## Does he stand on something? The speed up or down alone does not tell a stair from a jump.
func _on_ground(world: World, delta: float) -> bool:
	_level = _level + delta if absf(velocity.y) < 0.5 else 0.0
	if not _air and _level > 0.0:
		return true
	if _level > 0.3:
		_air = false            # on something that the ray does not know
	else:
		var from := position + Vector3(0, 0.4, 0)
		_air = world.ray(from, from + Vector3(0, -(0.52 if velocity.y > 1.0 else 0.75), 0)).is_empty()
	return not _air


## How high over his feet the sill is on which his gun lies.
func _sill_height(world: World) -> float:
	if not mounted:
		_sill_at = Vector3.INF
		return NAN
	if not _sill_at.is_finite() or _sill_at.distance_to(position) > 0.1:
		_sill_at = position
		var window := Ledge.at(world, position, Vector3(-sin(yaw), 0, -cos(yaw)))
		_sill = window.sill - position.y if window else NAN
	return _sill


## He flies out of a car from `at` with the velocity `v`: head first, face down; he slides on his belly and gets up when
## he lay still for 0.6 s.
func throw_out(at: Vector3, v: Vector3) -> void:
	seat = {}
	stop_ride()
	track.reset(at, yaw, v)
	position = at
	velocity = v
	var way := Vector3(v.x, 0, v.z)
	way = way.normalized() if way.length_squared() > 0.01 else Vector3(-sin(yaw), 0, -cos(yaw))
	_thrown = {"axis": Vector3(way.z, 0, -way.x), "yaw": atan2(-way.x, -way.z), "k": 1.0, "h": 1.45, "rest": 0.0, "age": 0.0, "down": false, "up": 0.0}


func _step_thrown(st: Actor.State, delta: float) -> void:
	if _thrown.is_empty():
		return
	var f := _thrown
	f.age += delta
	f.rest = f.rest + delta if velocity.length_squared() < 0.49 else 0.0
	if (st.on_floor and f.age > 0.15) or f.age > 7.0:
		f.down = true
	f.h += ((0.2 if f.down else 0.9) - f.h) * (1.0 - exp(-8.0 * delta))
	if f.down:
		f.k = maxf(0.0, f.k - delta / 0.25)
	if f.down and (f.rest > 0.6 or f.age > 7.0):
		f.up += delta
	st.prone = f.down and f.up == 0.0
	st.yaw = lerp_angle(f.yaw, yaw, minf(1.0, f.up))
	if f.up >= 1.0:
		_thrown = {}
	elif f.k > 0.0:
		st.thrown = f
