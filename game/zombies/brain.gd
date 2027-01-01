class_name ZombieBrain
extends RefCounted
## One step of a zombie that this page moves (`think` of zombies.js): its mode -> where to go (the way of the worker; far away
## straight on) -> a move with collision. An attack has a wind-up that the player can see and step out of: the hit counts only
## if he is still in reach at the moment of the contact.

const Mode := ZombieKinds.Mode
const Attack := ZombieKinds.Attack
const GRAVITY := 9.81
const KNEE := 0.55                ## m over the feet: the ray of a long step, over what a body steps on
const STRIDE_D := 9.0             ## m to its victim: nearer it takes whole steps
const STEP_UP := 0.95            ## m over the feet: a floor up to here is a step of a stair
const STUCK_S := 1.4
const STUCK_M := 0.35
const HOP_H := 2.35
const HOP_LEN := 2.4
const SIGHT := 60.0
const SIGHT_BTR := 95.0          ## m: from here a Brute sees the BTR of the own player, and charges at it
const STAGGER_BRAKE := 4.0      ## decay of speed per second
const CHARGE_FROM := 26.0        ## m
const CHARGE_EACH := 5.0         ## s between two charges over the open ground
const TELL_AGAIN := 1.0          ## s: it sees him and the server said nothing
const LOST := 3.0                ## s without a sight
const SEEK := 1.1                ## m/s
const SPIT_T := 1.05
const CAR_BLOW_S := 4.0          ## s between two blows of one zombie at a person in a car: he has time to see what comes
const HEAVE_FROM := 14.0         ## m to the player in a vehicle: from here a Brute goes to its side
const HEAVE_WALK_S := 9.0
const HEAVE_AGAIN_S := 2.5       ## s until he asks again; the server has the long pauses
const ASK_S := 0.8               ## s between two questions for a place on a vehicle
const FELLED_S := 1.4            ## s on the ground after a vehicle
const FALL_TURN := 8.0          ## rad/s: a zombie that is hit from the side turns in its fall
const THROWN := 4.5              ## m/s: the server takes no quicker way of a walker
const CELL := 1.5                ## m: two bodies that push each other are in cells side by side
const THINGS := 128              ## layer of the fences and posts of the streets
const VEHICLES := 16

## The own player or a survivor as the zombies see him.
class Prey:
	var id := 0
	var alive := false
	var folk := false            ## a survivor: they go straight on to him, without the ways of the worker
	var thing := false           ## a turret: nobody leaps at it, only a brute charges
	var feet := Vector3.ZERO
	var yaw := 0.0
	var eye := 1.4               ## m over the feet: what they must see

var _ray_body: Object              ## the leaf that `_door_between` met last

signal says(event: Dictionary)                       ## for the server
signal shows(zombie: Zombie, attack: int)             ## an attack starts
signal spits(from: Vector3, velocity: Vector3)
signal wakes(zombie: Zombie, was: int)

var prey := Prey.new()
var survivor := func(_id: int) -> Prey: return null      ## the survivor of this number, null = the dead do not hunt him
var all: Dictionary[int, Zombie] = {}
var ways: WayFinder
var doors: ZombieDoors
var fed_at := Vector3.ZERO                           ## where the own player died: they eat there …
var fed_for := 0.0                                   ## … for so many s
var clock := 0.0
var night := false
var light := func(_feet: Vector3) -> int: return Sight.Light.AS_HOUR      ## the lamp or the dark hall where the own player is (module `quiet`)
var dull := func(_id: int) -> float: return 1.0                            ## the part of its sight that a resident has now (module `jobs`)
var pulled := func(_id: int) -> Dictionary: return {}      ## a pull out of a car has this zombie: {at, yaw}, `walk` = it goes there itself (CarPulls)
var armoured := false                                ## the own player sits in a BTR: no blow hurts him there
var wish := -1                                       ## for the checks in a browser: a Brute does only this (BruteHeaves.Do)
var wagon: Vehicle                                   ## the own player sits in it, null = in none
var ring: CarRing                                    ## round the car of the own player, null = he is in no slow car
var spares := false                                  ## the dead keep off the own player: one of them has him, or he just got free
var dodges: ZombieDodges
var fire: Node                       ## the module `fire`: its smoke hides who is behind it
var walls: ZombieWalls

var _world: World
var _space: PhysicsDirectSpaceState3D
var _effects: ZombieEffects
var _ray := PhysicsRayQueryParameters3D.new()
var _touch := PhysicsShapeQueryParameters3D.new()
var _capsules: Dictionary[int, CapsuleShape3D] = {}
var _normal := Vector3.ZERO
var scenes := true                  ## somebody is pulled out of a car now
var _turn_of := false
var _crowd: Dictionary[Vector2i, Array] = {}
var _hunt := prey                                    ## the victim of the zombie that thinks now


func _init(world: World, finder: WayFinder, effects: ZombieEffects) -> void:
	_world = world
	ways = finder
	_effects = effects
	_space = world.get_world_3d().direct_space_state
	walls = ZombieWalls.new(world, effects)
	walls.brain = self
	_touch.collision_mask = Site.LAYER_WORLD | Site.LAYER_PANES | VEHICLES | THINGS


# ---------------------------------------------------------------- the world

## The m to the first wall along `way` (length 1), at most `most`; its normal goes to `_normal`.
func reach(from: Vector3, way: Vector3, most: float) -> float:
	_ray.from = from
	_ray.to = from + way * most
	_ray.collision_mask = Site.LAYER_WORLD
	var hit := _space.intersect_ray(_ray)
	if hit.is_empty():
		return most
	_normal = hit.normal
	return from.distance_to(hit.position)


## The floor under the place, NAN = none.
func floor_at(at: Vector3, up := 1.0, down := 0.75) -> float:
	var d := reach(at + Vector3(0, up, 0), Vector3.DOWN, up + down)
	return at.y + up - d if d < up + down else NAN


## A closed door between two places, 1.1 m over the feet.
func _door_between(a: Vector3, b: Vector3) -> bool:
	if ways.no_doors(a) and ways.no_doors(b) or a.distance_squared_to(b) < WayFinder.STEP_REACH ** 2 and ways.no_door_near(a):
		return false
	_ray.from = a + Vector3(0, 1.1, 0)
	_ray.to = Vector3(b.x, a.y + 1.1, b.z)
	_ray.collision_mask = Site.LAYER_DOORS
	var hit := _space.intersect_ray(_ray)
	if hit.is_empty():
		return false
	_ray_body = hit.collider
	if hit.collider.has_meta("door"):
		var door := _world.site.doors[hit.collider.get_meta("door")]
		return not door.gone and not door.hatch and door.target == 0.0 and absf(door.angle) < 0.5
	if not hit.collider.has_meta("town_door"):
		return false
	var town: Object = hit.collider.get_meta("town_door")
	return town.target == 0.0 and absf(town.angle) < 0.5


func sight(z: Zombie, at: Vector3) -> bool:
	var from := z.position + Vector3(0, 0.4 if z.crawls() else z.height() * 0.85, 0)
	var to := at + Vector3(0, _hunt.eye, 0)
	var length := from.distance_to(to)
	var solid := 0.75 if _hunt.thing else 0.35      # the ray ends at the body of a turret
	return reach(from, from.direction_to(to), length) >= length - solid and not _door_between(z.position, at) and not (fire and fire.smokes(from, to))


## m: how far `z` sees the own player now.
func sight_of(z: Zombie) -> float:
	return Sight.reach(Sight.stance(prey.eye), night, light.call(prey.feet)) * dull.call(z.id)


## The resident `z` sees the own player at `d` m: he is in front of it and nearer than `far`, or he touches it, and nothing is between them.
func notices(z: Zombie, far: float, d: float) -> bool:
	if not prey.alive:
		return false
	var low := Sight.stance(prey.eye) > 0
	if d >= Sight.touch[int(low and Sight.behind(z.position, z.yaw, prey.feet, 180.0))]:
		var way := prey.feet - z.position
		if d > far or way.x * -sin(z.yaw) + way.z * -cos(z.yaw) < cos(deg_to_rad(Sight.FAR)) * d:
			return false
	_hunt = prey
	return sight(z, prey.feet)


## `h` s more: it looks for the own player and tells the server when it is sure. The server decides who hunts.
func watch(z: Zombie, h: float) -> void:
	var d := z.position.distance_to(prey.feet)
	if z.noticed <= 0.0 and d > Sight.SEES[0][0]:
		return
	var far := sight_of(z)
	var seen := notices(z, far, d)
	z.blind = 0.0 if seen else z.blind + h
	z.noticed = Sight.step(z.noticed, seen, z.blind, d, far, h)
	if z.noticed >= 1.0 and seen and clock - z.told_at >= TELL_AGAIN:
		z.told_at = clock
		says.emit({"t": "zwake", "z": z.id})


## s until it looks again: one that begins to see him does so more often, so the eye of the HUD does not jump.
static func look_again(z: Zombie) -> float:
	return 0.05 if z.noticed > 0.0 else 0.15


## A resident that looks, searches or goes home: a slow walk to its goal.
func _seek(z: Zombie, h: float) -> void:
	z.look_in -= h
	if z.look_in <= 0.0:
		var last := look_again(z) - z.look_in
		watch(z, last)
		z.look_in = look_again(z)
	if z.mode in [Mode.HIDDEN, Mode.DEAD]:
		set_mode(z, Mode.WALK)
	z.woke = false
	if z.mode == Mode.STAGGER or z.mode == Mode.RISE:
		z.velocity *= exp(-4.0 * h)
		_move(z, h)
		if z.time <= 0.0:
			set_mode(z, Mode.WALK)
		return
	var to := z.goal
	if z.act == ZombieKinds.Act.SEARCH and _far(z, to) < 6.5:
		# round the place where he was: another point each 4 s
		var k := floori(clock / 4.0) + z.id
		to += Vector3(4.0 * sin(k * 2.4), 0, 4.0 * cos(k * 2.4))
	var d := _far(z, to)
	if d < 1.0:
		z.velocity = Vector3.ZERO
		_turn(z, z.yaw + sin(clock * 0.9 + z.id), h, 0.7)
		set_mode(z, Mode.IDLE)
		_fall(z, h)
		return
	var speed := minf(SEEK, z.kind.speed) * z.pace
	var face := _apart(z, _feel(z, Vector3(to.x - z.position.x, 0, to.z - z.position.z)).normalized())
	if z.side_time > 0.0:
		z.side_time -= h
		face = face.rotated(Vector3.UP, z.side * 1.1)
	_turn(z, atan2(-face.x, -face.z), h, 2.5)
	var ahead := Vector3(-sin(z.yaw), 0, -cos(z.yaw))
	z.velocity = z.velocity.lerp(ahead * speed * maxf(0.15, ahead.dot(face)), 1.0 - exp(-5.0 * h))
	set_mode(z, Mode.CRAWL if z.crawls() else Mode.WALK)
	_move(z, h)
	z.stuck.t += h
	if z.stuck.t > STUCK_S:
		if Vector2(z.position.x - z.stuck.x, z.position.z - z.stuck.z).length() < STUCK_M:
			z.side = 1.0 if randf() < 0.5 else -1.0
			z.side_time = randf_range(0.7, 1.4)
		z.stuck = {"x": z.position.x, "z": z.position.z, "t": 0.0}


static func _far(z: Zombie, to: Vector3) -> float:
	return Vector2(to.x - z.position.x, to.z - z.position.z).length()


# ---------------------------------------------------------------- the step

## Whom it hunts, null = nobody: a survivor, or the player of this page.
func victim(z: Zombie) -> Prey:
	if z.target:
		return survivor.call(z.target)
	return prey if prey.alive and z.own == prey.id else null


func think(z: Zombie, h: float) -> void:
	if not z.landed:
		_fall(z, h)
	if z.seeks():
		z.time -= h
		_seek(z, h)
		return
	if _is_pulled(z, h):
		return
	var hunt := victim(z)
	var hunted := hunt != null
	_hunt = hunt if hunted else prey
	var at := _hunt.feet
	z.cooldown -= h
	z.special -= h
	z.time -= h
	if z.landing > 0.0:
		z.landing = maxf(0.0, z.landing - h) if z.mode == Mode.WALK else 0.0
		if z.landing > 0.0:
			return
	var d := INF
	var dy := 0.0
	if hunted:
		d = Vector2(at.x - z.position.x, at.z - z.position.z).length()
		dy = at.y - z.position.y
		z.look_in -= h
		if z.look_in <= 0.0:
			z.look_in = (0.6 if d > 25.0 else 0.2) + randf() * 0.1
			var last := z.look_in
			z.sees = d < (SIGHT_BTR if _after_btr(z) else SIGHT) and sight(z, at)
			z.unseen = 0.0 if z.sees else z.unseen + last
			if z.act == ZombieKinds.Act.HUNT and z.unseen > LOST:
				z.unseen = 0.0
				says.emit({"t": "zlost", "z": z.id})
	else:
		z.sees = false
	var flat := absf(dy) < (1.8 if _hunt.folk else 1.1)
	if z.dodge and dodges.step(z, h, self):
		return
	if z.over and z.over.t >= 0.0 and z.over.does != ZombieWalls.Do.TEAR:      # on the wall nothing else counts
		walls.keeps(z, h)
		return
	if z.panic_until > 0.0 and _panics(z, h):
		return
	match z.mode:
		Mode.HIDDEN:
			if z.deep:                # asleep in a nest: the server knows what wakes it
				if z.woke:
					wake(z)
			elif z.how == ZombieKinds.How.STAND:      # in the fog: the woman lets him come near, the others see him early
				if z.woke or d < (6.8 if z.k == ZombieKinds.SCREAMER else 13.0):
					wake(z)
			elif z.woke or (d < 6.5 and absf(dy) < 1.6 and z.sees) or (d < 2.2 and flat):
				wake(z)
			return
		Mode.DEAD:
			if z.felled > 0.0:
				z.felled -= h
				z.yaw = rotate_toward(z.yaw, z.fall_yaw, FALL_TURN * h)
				z.velocity *= exp(-4.0 * h)
				_move(z, h)
				if z.felled <= 0.0:
					z.woke = false
					z.time = clip_info(z, "GetUpBack").dur
					set_mode(z, Mode.RISE)
				return
			if z.deep and not z.woke:
				return
			# it waits until the player turned away, or stands over it
			var behind := hunted and cos(prey.yaw - atan2(prey.feet.x - z.position.x, prey.feet.z - z.position.z)) < 0.55
			if z.woke or (flat and (d < 1.9 or (d < 5.5 and behind))):
				wake(z)
			return
		Mode.RISE:
			if z.climb == null and z.time <= 0.0:
				set_mode(z, Mode.WALK)
			return
		Mode.STAGGER:
			z.velocity *= exp(-STAGGER_BRAKE * h)
			_move(z, h)
			if z.time <= 0.0:
				set_mode(z, Mode.WALK)
			return
		Mode.AIR:
			_fly(z, h, hunted, d)
			return
		Mode.CHARGE:
			_charge(z, h, hunted, d)
			return
	if z.attack:
		_strike(z, h, hunted, d, dy)
		return
	if not hunted:
		_idle(z, h)
		return
	if spares and hunt == prey and not z.boss():
		_keep_off(z, h, at, d)
		return
	if ring and hunt == prey and not z.boss():
		if ring.opens:                # one of them opens a door: the others only beat on the car
			z.cooldown = maxf(z.cooldown, 0.3)
		if ring.places.has(z.id):
			_surround(z, h, d, flat)
			return
		if not z.crawls() and d < 5.0:
			_keep_off(z, h, at, d)      # no place at the car is free
			return

	if armoured and hunt == prey and not z.boss():      # no blow and no leap at one behind the plates
		_walk(z, h, at, d, dy, 0.0)
		return

	if z.k == ZombieKinds.BRUTE and hunt == prey and _heave(z, h, d):
		return

	# ---- what now
	var length: float = z.kind.reach * (0.85 if z.crawls() and not z.kind.has("low") else 1.0)
	var start := length * 0.88
	if _keeps_gap(z):
		start = maxf(start, z.kind.gap + 0.04)
	if z.sees and flat and d < start and z.cooldown <= 0.0:
		attack(z)
		return
	if (_boss(z, at, d) if z.boss() else not _hunt.thing and _special(z, at, d, flat)):
		return
	_walk(z, h, at, d, dy, length)


## The fire caught it. A walker turns away and beats at its coat, a runner goes on straight ahead, a screamer goes back. Not in a leap or a fall.
func _panics(z: Zombie, h: float) -> bool:
	if Time.get_ticks_msec() / 1000.0 >= z.panic_until:
		z.panic_until = 0.0
		return false
	if z.over or not z.mode in [Mode.WALK, Mode.RUN, Mode.BASH, Mode.IDLE, Mode.EAT, Mode.STAGGER]:
		return false
	z.attack = {}
	var ahead := Vector3(-sin(z.yaw), 0, -cos(z.yaw))
	match z.k:
		1, 5:          # runner, lurker
			z.velocity = ahead * z.kind.speed
		ZombieKinds.SCREAMER:
			z.velocity = ahead * -2.0
		_:
			if z.mode != Mode.STAGGER:
				z.time = z.panic_until - Time.get_ticks_msec() / 1000.0
				set_mode(z, Mode.STAGGER)
			_turn(z, _yaw_to(_hunt.feet, z.position), h, 5.0)
			z.velocity = ahead * 0.5
	_move(z, h)
	return true


## A pull has it: it goes to the door, or the scene moves it.
func _is_pulled(z: Zombie, h: float) -> bool:
	if not scenes:
		return false
	var to: Dictionary = pulled.call(z.id)
	if to.is_empty() or z.mode in [Mode.HIDDEN, Mode.DEAD, Mode.RISE, Mode.AIR, Mode.STAGGER]:
		return false
	z.attack = {}
	z.over = null
	z.dodge = null
	z.velocity = Vector3.ZERO
	z.cooldown = maxf(z.cooldown, 0.8)
	if to.get("walk", false):
		z.position = z.position.lerp(Vector3(to.at.x, z.position.y, to.at.z), 1.0 - exp(-6.0 * h))
		_turn(z, to.yaw, h, 6.0)
		_fall(z, h)
	else:
		z.position = to.at
		z.yaw = to.yaw
	set_mode(z, Mode.IDLE)
	return true


## They stand round him and see how one of them has him; when he gets up they are out of reach.
func _keep_off(z: Zombie, h: float, at: Vector3, d: float) -> void:
	z.cooldown = maxf(z.cooldown, 0.6)
	if d > 3.5:
		_walk(z, h, at, d, 0.0, z.kind.reach)
		return
	_turn(z, _yaw_to(z.position, at), h, 4.0)
	var back := (z.position - at) * Vector3(1, 0, 1)
	z.velocity = _apart(z, back.normalized()) * 1.0 if d < 2.2 else Vector3.ZERO
	set_mode(z, Mode.WALK if d < 2.2 else Mode.IDLE)
	_move(z, h)


## To its place at the car, then blows: at him if he is in reach, else at the hull.
func _surround(z: Zombie, h: float, d: float, flat: bool) -> void:
	var spot := ring.places[z.id]
	var goal := ring.step(z.position, spot)
	var end := ring.pose * Vector3(spot.x, 0, spot.y)
	if Vector2(end.x - z.position.x, end.z - z.position.z).length() > 0.3:
		var way := Vector3(goal.x - z.position.x, 0, goal.z - z.position.z)
		var speed: float = z.kind.speed * z.pace
		_turn(z, atan2(-way.x, -way.z), h, 7.0)
		z.velocity = z.velocity.lerp(way.normalized() * minf(speed, way.length() * 4.0 if goal.distance_to(end) < 0.5 else speed), 1.0 - exp(-8.0 * h))
		set_mode(z, Mode.RUN if z.kind.has("run") else Mode.WALK)
		_move(z, h)
		return
	z.velocity = Vector3.ZERO
	_fall(z, h)
	if ring.climbs.has(z.id):          # it looks at the vehicle and asks the server for its place
		var up := ring.climbs[z.id]
		_turn(z, ring.car.basis.get_euler().y + up.yaw, h, 6.0)
		set_mode(z, Mode.IDLE)
		if clock - z.asked > ASK_S:
			z.asked = clock
			says.emit({"t": "mount", "z": z.id, "c": ring.car.c, "s": up.slot, "f": up.f})
		return
	_turn(z, ring.yaw_at(spot), h, 6.0)
	if z.sees and flat and d < z.kind.reach * 0.88 and z.cooldown <= 0.0 and not armoured:
		attack(z)
		return
	set_mode(z, Mode.BASH)


func _idle(z: Zombie, h: float) -> void:
	# those near the dead player eat, the others wait
	var eats := fed_for > 0.0 and not z.boss() and not z.crawls() and z.k != ZombieKinds.FAT and Vector2(fed_at.x - z.position.x, fed_at.z - z.position.z).length() < 2.6
	if eats:
		_turn(z, _yaw_to(z.position, fed_at), h, 3.0)
	set_mode(z, Mode.EAT if eats else Mode.IDLE)
	z.velocity = Vector3.ZERO


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


func _keeps_gap(z: Zombie) -> bool:
	return not z.specialist.is_empty() and _hunt == prey and wagon == null and not z.crawls()


func _walk(z: Zombie, h: float, at: Vector3, d: float, dy: float, length: float) -> void:
	if doors.keeps(z, h) or walls.keeps(z, h):
		return
	if z.cheap and _stride(z, h, at, d):
		return
	var speed: float = ZombieSpecialists.speed(z, d) if z.specialist else z.kind.speed * z.pace
	var run: bool = z.kind.has("run")
	if z.rage and z.kind.has("rage"):
		speed = z.kind.rage
		run = true
	if z.crawls():
		speed = minf(1.0, z.kind.speed) * z.pace
		run = false
	# far away in the fields they hurry: the first contact comes in about 30 s
	if d > 32.0 and not z.kind.has("run") and not z.boss():
		speed *= 2.0 if z.crawls() else 2.1
	var to := at
	var free := true               # no way: straight on, round what is in front
	if z.sees and d < 7.0 and absf(dy) < 0.8 and walls.between(z.position, at).is_empty():
		free = false
	elif not _hunt.folk:
		var i := _next_place(z)
		if i >= 0:
			free = false
			var leaf := _leaf_ahead(z, 1.8)      # in time to stop before it
			if leaf and doors.work(z, h, leaf):
				return
			to = Vector3(z.way[i], z.way[i + 1], z.way[i + 2])
			# those who beat at a wall stand on the last places before it: near it, it looks for a free one at once
			var wall := _wall_ahead(z, i)
			if (wall >= 0 or z.crawls()) and walls.meets(z, h, to if wall < 0 else Vector3(z.way[wall], z.way[wall + 1], z.way[wall + 2])):
				return
		elif d < 15.0 and _door_between(z.position, z.position + z.position.direction_to(at) * 1.6):      # its way is not here yet
			var leaf: Object = _ray_body
			if doors.work_at(z, h, not leaf.has_meta("door"), leaf.get_meta("door") if leaf.has_meta("door") else leaf.get_meta("town_door").key):
				return
	if free and walls.meets(z, h, at):      # it hunts a survivor, or its way is not here yet
		return
	if z.k == ZombieKinds.SIREN and not z.rage:
		speed = z.kind.speed * 0.6 if d > 25.0 else 0.5       # she weeps and comes slowly, until somebody disturbs her
	# near the victim: not into him
	var close := _keeps_gap(z) and z.sees and to == at and absf(dy) < 1.1 and length > 0.0
	if to == at and d < (z.kind.gap + 0.01 if close else length * 0.6):
		speed = 0.0
	var face := Vector3(to.x - z.position.x, 0, to.z - z.position.z)
	if free:
		face = _feel(z, face)
	face = face.normalized()
	if z.side_time > 0.0:
		z.side_time -= h
		face = face.rotated(Vector3.UP, z.side * 1.1)
	face = _apart(z, face)
	if _effects.water_over(z.position) > 0.5:
		speed *= 0.55
	if z.slow_for > 0.0:
		z.slow_for -= h
		speed *= 0.85
	_turn(z, atan2(-face.x, -face.z), h, 7.0 if run else 4.0)
	# they walk where they look: a body does not slide sideways
	var ahead := Vector3(-sin(z.yaw), 0, -cos(z.yaw))
	z.velocity = z.velocity.lerp(ahead * speed * maxf(0.15, ahead.dot(face)), 1.0 - exp(-(5.0 if run else 8.0) * h))
	if close and h > 0.0:
		# A sprinter can cover most of a metre between two thoughts.
		z.velocity = z.velocity.limit_length(maxf(0.0, d - z.kind.gap) / h)
	set_mode(z, Mode.IDLE if speed < 0.05 else Mode.CRAWL if z.crawls() else Mode.RUN if run else Mode.WALK)
	_move(z, h)
	_look_stuck(z, h, speed, at)


## Nothing of the world is on the straight line of `step` and `more` m behind it. The ground is nothing.
func _is_clear(z: Zombie, step: Vector3, more: float) -> bool:
	var length := Vector2(step.x, step.z).length()
	if length < 1e-4:
		return true
	return reach(z.position + Vector3(0, KNEE, 0), Vector3(step.x, 0, step.z) / length, length + more) >= length + more or _normal.y > 0.7


## As much of `step` as is free; at a wall it goes on along the wall.
func _sweep(z: Zombie, step: Vector3) -> Vector3:
	var length := step.length()
	if _is_clear(z, step, z.kind.r):
		return step
	var free := maxf(reach(z.position + Vector3(0, KNEE, 0), step / maxf(length, 1e-4), length + z.kind.r) - z.kind.r, 0.0)
	var wall := Vector3(_normal.x, 0, _normal.z).normalized()
	var first := step * (free / maxf(length, 1e-4))
	return first + (step - first).slide(wall) if wall else first


## The step of one of many, far from the eye. On its way it needs only a ray down in each third step: the finder knows the walls.
## Without a way it has one ray in each step, by turns ahead and down. False = something is there, and the whole step looks at it.
func _stride(z: Zombie, h: float, at: Vector3, d: float) -> bool:
	if d < STRIDE_D or z.k == ZombieKinds.SIREN or z.boss() or z.side_time > 0.0 or z.slow_for > 0.0 or z.fall < 0.0 or not z.landed:
		return false
	var i := _next_place(z)
	var on_way := i >= 0
	if on_way:
		if z.way[i + 3] != -1.0 or i + 8 < z.way.size() and z.way[i + 8] != -1.0:      # a door or a wall
			return false
		at = Vector3(z.way[i], z.way[i + 1], z.way[i + 2])
	var low := z.crawls()
	var run: bool = not low and (z.kind.has("run") or z.rage)
	var speed: float = (minf(1.0, z.kind.speed) if low else z.kind.speed) * z.pace
	if z.specialist and not low:
		speed = ZombieSpecialists.speed(z, d)
	if d > 32.0 and not z.kind.has("run"):
		speed *= 2.0 if low else 2.1
	var face := Vector3(at.x - z.position.x, 0, at.z - z.position.z).normalized()
	face = _apart(z, face if on_way else face.rotated(Vector3.UP, 0.22 * sin(clock * 0.31 + z.id * 1.7)))      # a front, not one line
	_turn(z, atan2(-face.x, -face.z), h, 7.0 if run else 4.0)
	var ahead := Vector3(-sin(z.yaw), 0, -cos(z.yaw))
	var far := speed * h * 2.0 + 1.0
	z.stride += 1
	if on_way and z.stride % 3:
		pass
	elif not on_way and z.stride & 1:
		if reach(z.position + Vector3(0, 0.9, 0), ahead, far) < far or _effects.water_over(z.position) > 0.3:
			return false
	else:
		var f := floor_at(z.position, STEP_UP, 1.5)
		if is_nan(f):
			return false
		z.position.y += clampf(f - z.position.y, -10.0 * h, 10.0 * h)
	z.velocity = z.velocity.lerp(ahead * speed * maxf(0.15, ahead.dot(face)), 1.0 - exp(-(5.0 if run else 8.0) * h))
	var step := Vector3(z.velocity.x, 0, z.velocity.z) * h
	if not _is_clear(z, step, z.kind.r):
		return false
	z.position += step
	set_mode(z, Mode.CRAWL if low else Mode.RUN if run else Mode.WALK)
	_look_stuck(z, h, speed, at)
	return true


## The present place of the way: the first number of it in `z.way`, −1 = no way.
func _next_place(z: Zombie) -> int:
	while 5 * z.way_at + 4 < z.way.size():
		var i := 5 * z.way_at
		if Vector2(z.way[i] - z.position.x, z.way[i + 2] - z.position.z).length() > 0.45 or absf(z.way[i + 1] - z.position.y) > 1.0:
			return i
		var leaf: WayFinder.Leaf = ways.leaves.get(int(z.way[i + 3]))
		if leaf and WayFinder.shut(leaf, _world.site):
			return i
		z.way_at += 1
	return -1


## The place of its way on a wall that has to be crossed or torn down, from place `i` on and as far as it sees one; −1 = none.
func _wall_ahead(z: Zombie, i: int) -> int:
	while i + 3 < z.way.size():
		if z.way[i + 3] <= -2.0:
			return i
		if Vector2(z.way[i] - z.position.x, z.way[i + 2] - z.position.z).length() > ZombieWalls.SEES:
			return -1
		i += 5
	return -1


func _turn(z: Zombie, yaw: float, h: float, rate: float) -> void:
	z.yaw = wrapf(z.yaw + clampf(wrapf(yaw - z.yaw, -PI, PI), -rate * h, rate * h), -PI, PI)


## Before the steps of each second frame: who stands where.
func begin() -> void:
	_turn_of = not _turn_of
	if not _turn_of and not _crowd.is_empty():      # in two frames nobody goes 0.2 m
		return
	_crowd.clear()
	for id in all:
		var z := all[id]
		if z.mode == Mode.DEAD:
			continue
		var cell := Vector2i(floori(z.position.x / CELL), floori(z.position.z / CELL))
		if _crowd.has(cell):
			_crowd[cell].append(z)
		else:
			_crowd[cell] = [z]


## The others push: a crowd stays wide.
func _apart(z: Zombie, way: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var wide: float = z.kind.r + 0.35
	var cx := floori(z.position.x / CELL)
	var cz := floori(z.position.z / CELL)
	for i in 9:
		for o: Zombie in _crowd.get(Vector2i(cx - 1 + i % 3, cz - 1 + i / 3), []):
			if o == z:
				continue
			var dx := z.position.x - o.position.x
			var dz := z.position.z - o.position.z
			var r: float = wide + o.kind.r
			var s := dx * dx + dz * dz
			if s >= r * r or absf(z.position.y - o.position.y) > 1.5:
				continue
			var l := maxf(sqrt(s), 0.01)
			push += Vector3(dx, 0, dz) * ((r - l) / (r * l))
	return way if push == Vector3.ZERO else (way + push * 1.6).normalized()


## Without a way (far away): straight on, and round what is in front. A side holds for some time: no zigzag.
func _feel(z: Zombie, way: Vector3) -> Vector3:
	way = way.normalized()
	if z.side_time > 0.0:
		return way
	# a horde comes as a front, not in one line
	way = way.rotated(Vector3.UP, 0.22 * sin(clock * 0.31 + z.id * 1.7))
	var from := z.position + Vector3(0, 0.9, 0)
	if reach(from, way, 1.8) >= 1.8:
		return way
	var best := 0.0
	var far := 0.0
	for s: float in [0.6, -0.6, 1.2, -1.2, 1.7, -1.7]:
		var free := reach(from, way.rotated(Vector3.UP, s), 5.0) - absf(s)
		if free > far:
			far = free
			best = s
	z.side = best / 1.1
	z.side_time = randf_range(0.6, 1.3)
	return way


func _capsule_of(z: Zombie) -> CapsuleShape3D:
	var low := z.crawls()
	var key := z.k + (100 if low else 0)
	if not _capsules.has(key):
		var c := CapsuleShape3D.new()
		c.radius = minf(z.kind.r, 0.34)
		var top := 0.75 if low else minf(z.height(), 1.9)
		c.height = maxf(top - (0.2 if low else 0.4), 2.0 * c.radius + 0.02)
		_capsules[key] = c
	return _capsules[key]


## No wall, pane, vehicle or fence is where the body of `z` would stand.
func free_at(z: Zombie, at: Vector3) -> bool:
	var shape := _capsule_of(z)
	_touch.shape = shape
	_touch.transform.origin = at + Vector3(0, 0.4 + shape.height / 2.0, 0)
	return _space.intersect_shape(_touch, 1).is_empty()


func _move(z: Zombie, h: float) -> void:
	var step := Vector3(z.velocity.x, 0, z.velocity.z) * h
	var long := h > 0.05                   # such a step is longer than a wall is thick: the test of the body alone would push it out behind
	if long:
		step = _sweep(z, step)
	var p := z.position + step
	var shape := _capsule_of(z)
	_touch.shape = shape
	for n in 2:
		_touch.transform.origin = p + Vector3(0, (0.2 if z.crawls() else 0.4) + shape.height / 2.0, 0)
		var points := _space.collide_shape(_touch, 8)
		var push := Vector3.ZERO
		for i in range(0, points.size(), 2):
			var by := points[i + 1] - points[i]
			if by.y > 0.7 * by.length():
				continue               # a floor: `_fall` has it
			by.y = 0.0
			# the pushes of two walls add up, those of one wall do not
			var along := push.dot(by.normalized())
			if along < by.length():
				push += by.normalized() * (by.length() - maxf(along, 0.0))
		if push.length_squared() < 1e-8:
			break
		p += push.limit_length(0.4)
	# the way stops them at a closed door, but the crowd behind can push one through it
	if (not long or _is_clear(z, p - z.position, 0.0)) and not _door_between(z.position, p):
		z.position = p
	_fall(z, h)


func _fall(z: Zombie, h: float) -> void:
	var f := floor_at(z.position, STEP_UP, 6.0)
	# away from its ground grid the server knows only the height of a player: the ground is above or far below
	if is_nan(f) or not z.landed:
		if clock < z.land_at:
			return
		z.land_at = clock + 0.5
		for up: float in [1.0, 5.0, 14.0]:
			f = floor_at(z.position, up, up + 25.0)
			if not is_nan(f):
				break
		if is_nan(f):
			return
		if not z.landed:
			z.position.y = f
		z.landed = true
	if f > z.position.y - 0.45 and z.fall <= 0.0:
		z.position.y += clampf(f - z.position.y, -5.0 * h, 4.0 * h)
		z.fall = 0.0
		return
	z.fall -= GRAVITY * h
	z.position.y = maxf(f, z.position.y + z.fall * h)
	if z.position.y == f:
		if z.fall < -5.0 and not z.boss():
			stagger(z, 0.9)
		z.fall = 0.0


func _look_stuck(z: Zombie, h: float, speed: float, at: Vector3) -> void:
	z.stuck.t += h
	if z.stuck.t < STUCK_S:
		return
	var gone := Vector2(z.position.x - z.stuck.x, z.position.z - z.stuck.z).length()
	z.stuck = {"x": z.position.x, "z": z.position.z, "t": 0.0}
	if gone > STUCK_M or speed < 0.3:
		return
	# over a fence, a sill, the balustrade of a balcony
	var way := Vector3(at.x - z.position.x, 0, at.z - z.position.z).normalized()
	# a brute goes through it first; what he cannot break he climbs over, as the others
	if z.k == ZombieKinds.BRUTE and z.special < 14.0 and not z.rammed:
		z.rammed = true
		_ram(z, way, 1.6)
		return
	z.rammed = false
	if not z.crawls():
		for by: float in [0.0, 0.5, -0.5]:
			var side := way.rotated(Vector3.UP, by)
			var top := z.position + Vector3(0, HOP_H, 0)
			if not walls.between(z.position, z.position + side * HOP_LEN).is_empty():      # `walls` has its own way over them
				continue
			if reach(top, Vector3.UP, 0.4) < 0.4 or reach(top, side, HOP_LEN) < HOP_LEN:
				continue
			var to := z.position + side * HOP_LEN
			var f := floor_at(to, HOP_H, 2.5)
			if is_nan(f) or f > z.position.y + 1.9:
				continue
			z.hop = {"a": z.position, "b": Vector3(to.x, f, to.z), "t": 0.0, "dur": 0.95, "up": maxf(1.5, f - z.position.y + 0.6), "hit": true}
			z.yaw = atan2(-side.x, -side.z)
			set_mode(z, Mode.AIR)
			return
	z.side = 1.0 if randf() < 0.5 else -1.0
	z.side_time = randf_range(0.7, 1.4)


## The leap: over a fence, or at the throat of the player (`hit` = false: it can still hit).
func _fly(z: Zombie, h: float, hunted: bool, d: float) -> void:
	if z.hop.is_empty():
		set_mode(z, Mode.WALK)
		return
	z.hop.t += h / z.hop.dur
	var k := minf(1.0, z.hop.t)
	var from: Vector3 = z.hop.a
	z.position = from.lerp(z.hop.b, k)
	z.position.y += 4.0 * z.hop.up * k * (1.0 - k)
	var contact := d < 1.25
	if not z.hop.hit and hunted and _keeps_gap(z):
		# Test this step's end point. A long jump can cover the whole
		# contact interval in the final step.
		var v := _hunt.feet - z.position
		contact = Vector2(v.x, v.z).length() < z.kind.gap + 0.1 and sight(z, _hunt.feet)
	if not z.hop.hit and hunted and contact and absf(_hunt.feet.y - z.position.y) < 1.4:
		z.hop.hit = true
		_say_hit(z, Attack.LEAP)
	if k < 1.0:
		return
	if z.hop.get("falls", false):          # off a wall
		stagger(z, 0.9)
		return
	z.hop = {}
	z.velocity = Vector3.ZERO
	set_mode(z, Mode.WALK)
	if z.specialist in ["frog", "jumper"]:
		# Keep both feet planted until the knees have taken the impact.
		z.landing = 0.25 if z.specialist == "frog" else 0.32
	if z.body and z.body.has("LeapLand"):
		z.body.play("LeapLand", 1.0, 0.05)
	z.cooldown = maxf(z.cooldown, 0.5)


# what `doors` does with a zombie at a leaf

func face(z: Zombie, at: Vector3, h: float, rate: float) -> void:
	_turn(z, _yaw_to(z.position, at), h, rate)


## It goes on with its velocity in the mode `mode`.
func stay(z: Zombie, h: float, mode: int) -> void:
	set_mode(z, mode)
	_move(z, h)


## The body has room at `at`, between the walls.
func fits(z: Zombie, at: Vector3) -> bool:
	var shape := _capsule_of(z)
	_touch.shape = shape
	_touch.transform.origin = at + Vector3(0, (0.2 if z.crawls() else 0.4) + shape.height / 2.0, 0)
	return _space.intersect_shape(_touch, 1).is_empty() and reach(z.position + Vector3(0, 0.9, 0), z.position.direction_to(at), z.position.distance_to(at)) >= z.position.distance_to(at) - 0.01


## The shut leaf within `most` on its way.
func _leaf_ahead(z: Zombie, most: float) -> WayFinder.Leaf:
	for i in range(5 * z.way_at, z.way.size() - 4, 5):
		if Vector2(z.way[i] - z.position.x, z.way[i + 2] - z.position.z).length() > most:
			return null
		var leaf: WayFinder.Leaf = ways.leaves.get(int(z.way[i + 3]))
		if leaf and WayFinder.shut(leaf, _world.site):
			return leaf
	return null


# ---------------------------------------------------------------- attacks

func _say_hit(z: Zombie, a: int) -> void:
	says.emit({"t": "zhit", "z": z.id, "id": z.target if z.target else z.own, "a": a})


func attack(z: Zombie, clip := "") -> void:
	if clip.is_empty():
		clip = _attack_clip(z)
	var info := clip_info(z, clip)
	var rate: float = z.kind.get("rate", 1.0)
	z.attack = {"clip": clip, "a": ZombieKinds.ATTACKS[clip], "hit": info.hit / rate, "dur": info.dur / rate, "t": 0.0, "done": false}
	z.cooldown = maxf(CAR_BLOW_S if ring and _hunt == prey and not z.boss() else z.kind.cd, z.attack.dur)
	shows.emit(z, z.attack.a)
	says.emit({"t": "zatk", "z": z.id, "a": z.attack.a})


func _attack_clip(z: Zombie) -> String:
	if z.crawls():
		return "CrawlAttack"
	var can: Array = z.kind.attacks.filter(func(c: String) -> bool:
		return not (z.lost & ZombieKinds.ARM_R and c in ["AttackR", "AttackBoth"]) and not (z.lost & ZombieKinds.ARM_L and c in ["AttackL", "AttackBoth"]))
	return can.pick_random() if can else "Bite"


## {dur, hit} of a clip, also while the models are not here.
func clip_info(z: Zombie, clip: String) -> Dictionary:
	var info := z.body.info(clip) if z.body else {}
	return {"dur": info.get("dur", 1.1), "hit": info.get("hit", 0.5)}


func _strike(z: Zombie, h: float, hunted: bool, d: float, dy: float) -> void:
	var a := z.attack
	a.t += h
	if hunted:
		# until the blow it follows the player; then the way of the arm is fixed
		if a.t < a.hit * 0.8:
			_turn(z, _yaw_to(z.position, _hunt.feet), h, 1.8 if z.boss() else 4.0)
		var go: float = z.kind.speed * (0.45 if z.kind.has("run") else 0.6) if a.t < a.hit and d > z.kind.reach * 0.55 else 0.0
		if go > 0.0 and _keeps_gap(z):
			# The body already lunges in the clip. Spread the remaining
			# approach across the wind-up, stopping at the player's chest.
			go = minf(go, maxf(0.0, d - z.kind.gap) / (a.hit - a.t + h))
		z.velocity = Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * go
	else:
		z.velocity = Vector3.ZERO
	_move(z, h)
	if not a.done and a.t >= a.hit:
		a.done = true
		if hunted and not a.a in [Attack.SCREAM, Attack.ROAR, Attack.SPIT]:
			var front := cos(z.yaw - _yaw_to(z.position, _hunt.feet))
			var wide: bool = a.a == Attack.SLAM       # the ground shakes: the slam reaches all round
			if d < z.kind.reach + (1.2 if wide else 0.15) and absf(dy) < (1.2 if wide else 1.6) and (wide or front > 0.45) and sight(z, _hunt.feet):
				_say_hit(z, a.a)
		if a.a == Attack.SPIT and hunted:
			_spit(z)
	if a.t >= a.dur:
		z.attack = {}
		set_mode(z, Mode.WALK)
		if a.has("then"):
			a.then.call()


func _special(z: Zombie, at: Vector3, d: float, flat: bool) -> bool:
	if z.specialist and z.crawls():
		return false
	if z.specialist and z.kind.has("spit") and z.sees and z.special <= 0.0 and d > z.kind.from and d < z.kind.to:
		z.special = z.kind.spit
		attack(z, "Spit")
		return true
	if z.kind.has("leap") and z.sees and flat and d > z.kind.get("from", 2.8) and d < z.kind.get("to", 6.5) and z.special <= 0.0:
		if z.specialist and not _arc_free(z, at, d):
			return false
		z.special = z.kind.jump_gap if z.specialist else randf_range(4.0, 7.0)
		_leap(z, at, d)
		return true
	if z.kind.has("scream") and z.sees and d < 24.0 and z.special <= 0.0:
		z.special = z.kind.scream + randf_range(0.0, 3.0)
		attack(z, "Scream")
		return true
	return false


func _landing(z: Zombie, at: Vector3, d: float) -> Vector3:
	var gap: float = z.kind.gap if _keeps_gap(z) else 0.7
	var end := z.position.lerp(at, maxf(0.0, (d - gap) / d))
	end.y = at.y
	return end


## Sample the same parabola as _fly. A clear view of the target does
## not guarantee enough headroom for the high jumper under a ceiling.
func _arc_free(z: Zombie, at: Vector3, d: float) -> bool:
	var landing := _landing(z, at, d)
	var from: Vector3 = z.position + Vector3.UP * z.kind.h
	for i in range(1, 7):
		var t := i / 6.0
		var to: Vector3 = z.position.lerp(landing, t) + Vector3.UP * (z.kind.h + 4.0 * z.kind.apex * t * (1.0 - t))
		if reach(from, from.direction_to(to), from.distance_to(to)) < from.distance_to(to) - 0.01:
			return false
		from = to
	return true


func _leap(z: Zombie, at: Vector3, d: float) -> void:
	z.hop = {"a": z.position, "b": _landing(z, at, d), "t": 0.0, "dur": 0.35 + d * 0.05, "up": z.kind.get("apex", 0.55), "hit": false}
	if z.specialist:
		z.hop.dur = sqrt(8.0 * z.hop.up / GRAVITY)
	z.yaw = _yaw_to(z.position, at)
	shows.emit(z, Attack.LEAP)
	says.emit({"t": "zatk", "z": z.id, "a": Attack.LEAP})
	set_mode(z, Mode.AIR)


# ---------------------------------------------------------------- the bosses

## For the checks in a browser: [m to the own player, kind of plan] of each Brute.
func brutes() -> Array:
	return all.values().filter(func(z: Zombie) -> bool: return z.k == ZombieKinds.BRUTE).map(func(z: Zombie) -> Array: return [snappedf(z.position.distance_to(prey.feet), 0.1), z.plan, z.mode, z.own])


## A Brute at the vehicle of the own player: he goes to its side and asks the server for his blow.
func _heave(z: Zombie, h: float, d: float) -> bool:
	if wagon == null or wagon.kind.clips < 0 or d > HEAVE_FROM or wagon.st != 0 or wagon.velocity.length() > 3.5 or wagon.basis.y.y < 0.6 or z.lost & ZombieKinds.ARMS or clock < z.asked:
		z.plan = {}
		return false
	if z.plan.is_empty():
		var l := wagon.transform.affine_inverse() * z.position
		z.plan = BruteHeaves.choose(wagon, -1 if l.x < 0.0 else 1)
		if wish >= 0 and z.plan.do != wish:
			z.plan = {}
			return false
		z.plan.until = clock + HEAVE_WALK_S
	var start: Transform3D = BruteHeaves.start_of(wagon, z.plan)
	var ways_round := ring if ring else CarRing.of(wagon, 0)
	var l := ways_round.pose.affine_inverse() * start.origin
	var goal := ways_round.step(z.position, Vector2(l.x, l.z))
	var off := Vector2(start.origin.x - z.position.x, start.origin.z - z.position.z).length()
	if clock > z.plan.until:                 # he does not come there
		z.asked = clock + 4.0
		return false
	if off > 0.35:
		var way := Vector3(goal.x - z.position.x, 0, goal.z - z.position.z)
		_turn(z, atan2(-way.x, -way.z), h, 5.0)
		z.velocity = z.velocity.lerp(way.normalized() * z.kind.speed, 1.0 - exp(-8.0 * h))
		set_mode(z, Mode.WALK)
		_move(z, h)
		return true
	z.velocity = Vector3.ZERO
	var yaw: float = start.basis.get_euler().y
	_turn(z, yaw, h, 6.0)
	_fall(z, h)
	set_mode(z, Mode.IDLE)
	if absf(wrapf(yaw - z.yaw, -PI, PI)) < 0.25:
		says.emit({"t": "heave", "z": z.id, "c": wagon.c, "do": z.plan.do, "side": z.plan.side, "f": z.plan.f})
		z.plan = {}
		z.asked = clock + HEAVE_AGAIN_S
	return true


## A Brute goes for the BTR of the own player.
func _after_btr(z: Zombie) -> bool:
	return z.k == ZombieKinds.BRUTE and armoured and _hunt == prey


func _boss(z: Zombie, at: Vector3, d: float) -> bool:
	if z.special > 0.0:
		return false
	var way := Vector3(at.x - z.position.x, 0, at.z - z.position.z).normalized()
	match z.k:
		ZombieKinds.BRUTE:
			var open := d >= CHARGE_FROM and _after_btr(z)
			if z.sees and d > 6.0 and (d < CHARGE_FROM or open) and absf(at.y - z.position.y) < (2.5 if not open else 8.0):      # the roar, then straight on
				z.special = CHARGE_EACH if open else randf_range(8.0, 12.0)
				if open and z.roared:
					_ram(z, way, 2.6)
					return true
				z.roared = open
				attack(z, "Roar")
				z.attack.then = func() -> void:
					_ram(z, Vector3(_hunt.feet.x - z.position.x, 0, _hunt.feet.z - z.position.z).normalized(), 2.6)
				return true
			if not z.sees and d < 14.0 and _leaf_ahead(z, 5.0) == null:      # a door is the shorter way; else he hears the player behind a wall: he comes through it
				z.special = randf_range(9.0, 14.0)
				_ram(z, way, 1.6)
				return true
		ZombieKinds.SIREN:
			if not z.rage:
				if d < 9.0 and z.sees:
					enrage(z)
				return z.rage
			if z.sees and d < 28.0:
				z.special = z.kind.scream + randf_range(-3.0, 3.0)
				attack(z, "Scream")
				return true
		ZombieKinds.GLUTTON:
			if z.sees and d > 4.0 and d < 24.0:
				z.special = z.kind.spit + randf_range(0.0, 2.5)
				attack(z, "Spit")
				return true
	return false


func _ram(z: Zombie, way: Vector3, s: float) -> void:
	z.course = way
	z.yaw = atan2(-way.x, -way.z)
	z.time = s
	z.hit_one = false
	set_mode(z, Mode.CHARGE)


func enrage(z: Zombie) -> void:
	z.rage = true
	z.special = z.kind.scream
	attack(z, "Scream")


func _charge(z: Zombie, h: float, hunted: bool, d: float) -> void:
	# he turns only a little: a step aside saves
	if hunted:
		_turn(z, _yaw_to(z.position, _hunt.feet), h, 0.45)
	z.course = Vector3(-sin(z.yaw), 0, -cos(z.yaw))
	z.velocity = z.course * z.kind.charge
	if hunted and not z.hit_one and d < 1.9 + z.kind.charge * h and absf(_hunt.feet.y - z.position.y) < 1.8:
		# A direct shoulder hit takes the giant off balance. A player
		# outside the shoulders can let him run past.
		var giant := z.specialist == "pinhead" and _hunt == prey and wagon == null
		var offset := _hunt.feet - z.position
		var direct := not giant or (offset.dot(z.course) >= 0.0 and absf(offset.cross(z.course).y) < 0.9 and sight(z, _hunt.feet))
		if direct and d < 1.9:
			z.hit_one = true
			_say_hit(z, Attack.SLAM)
			if giant:
				stagger(z, 0.82)
				# During the stagger the remaining travel is at most
				# speed / STAGGER_BRAKE. Keep the arms out of the camera.
				z.velocity = z.velocity.limit_length(maxf(0.0, d - z.kind.gap) * STAGGER_BRAKE)
				z.cooldown = maxf(z.cooldown, 0.95)
				return
		elif direct and giant:
			# Save part of the closing distance for the recoil even
			# on a long step. A sidestep leaves the course clear.
			z.velocity = z.velocity.limit_length((d - 1.8) / h)
	if _door_between(z.position, z.position + z.course * 1.5):      # he goes through the door, not through the wall beside it
		set_mode(z, Mode.WALK)
		return
	var sacks := walls.between(z.position, z.position + z.course * 1.1)
	if sacks:                               # he does not stop at sandbags
		if z.smash_in <= 0.0:
			z.smash_in = 1.0
			says.emit({"t": "zsmash", "z": z.id, "p": rounded(sacks[1] + Vector3(0, 0.7, 0))})
		z.time = maxf(z.time, 0.4)
	z.smash_in -= h
	var from := z.position + Vector3(0, 1.2, 0)
	var wall := reach(from, z.course, 1.4)
	if wall < 1.4 and _normal.y < 0.5:
		says.emit({"t": "zsmash", "z": z.id, "p": rounded(from + z.course * wall)})
		stagger(z, 1.7)
		return
	_move(z, h)
	if z.time <= 0.0:
		stagger(z, 0.8)


static func rounded(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _spit(z: Zombie) -> void:
	var from := z.body.joint("head") if z.body else z.position + Vector3(0, 1.9, 0)
	if z.specialist:
		from = ZombieSpecialists.outlet(z, from)
	if z.specialist == "gas":
		says.emit({"t": "zspit", "z": z.id, "o": rounded(from), "d": [0.0, 0.0, 0.0]})
		return
	var v := (_hunt.feet + Vector3(0, 0.2, 0) - from) / SPIT_T
	v.y += GRAVITY * SPIT_T / 2.0
	says.emit({"t": "zspit", "z": z.id, "o": rounded(from), "d": rounded(v)})
	spits.emit(from, v)


# ---------------------------------------------------------------- states

func set_mode(z: Zombie, to: int) -> void:
	if z.mode == to:
		return
	z.mode = to
	if to == Mode.WALK or to == Mode.IDLE:
		z.attack = {}


func stagger(z: Zombie, s: float) -> void:
	z.attack = {}
	z.hop = {}
	z.over = null
	z.dodge = null
	z.time = s
	z.velocity *= 0.3
	set_mode(z, Mode.STAGGER)


## A vehicle knocked it down: it slides with `push`, lies for a moment and gets up.
func fell(z: Zombie, push: Vector3) -> void:
	z.attack = {}
	z.hop = {}
	z.over = null
	z.dodge = null
	z.velocity = Vector3(push.x, 0, push.z).limit_length(THROWN)
	z.felled = FELLED_S
	z.fall_yaw = atan2(push.x, push.z) if Vector2(push.x, push.z).length() > 0.1 else z.yaw
	set_mode(z, Mode.DEAD)


func wake(z: Zombie) -> void:
	var was := z.mode
	z.woke = false
	says.emit({"t": "zwake", "z": z.id})
	z.time = clip_info(z, "GetUpBack").dur if was == Mode.DEAD else 0.35
	z.special = 0.0       # a lurker leaps at once
	set_mode(z, Mode.RISE)
	wakes.emit(z, was)
