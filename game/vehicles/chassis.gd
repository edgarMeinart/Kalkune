class_name Chassis
extends RigidBody3D
## The body of a vehicle in the physics: the wheels, the drive, the water and the crashes of a vehicle that this page
## simulates (`step`), or a body that follows the poses of another page (`follow`).
##
## The wheels are rays with a spring (the vehicle controller of Bullet and Rapier, which the numbers of the kinds belong to).
## The engine of Godot has the same idea in VehicleBody3D, but no grip for each wheel and no brake in newtons.

const LAYER := 16
const LAYER_BUMPER := 4096                ## only for cars
const LAYER_SHELL := 2048                 ## for players and what flies: they do not hold a vehicle up or stop it
const LAYER_STOPS := 512                  ## trunks that stop a vehicle (module `plants`)
const GROUND := Site.LAYER_WORLD | LAYER
## Not what flies or lies loose (layer 32: panels of a fence, shards, doors). It does not see the body of a vehicle, so here it would
## push back like a wedge that nothing moves: a panel of 8 kg threw the BTR over. It meets the shell (LAYER_SHELL). Never this body:
## its sweep (`continuous_cd`) stops at each thing that sees it, also when that thing has no push.
const MEETS := Site.LAYER_WORLD | Site.LAYER_DOORS | LAYER | 128 | LAYER_BUMPER | LAYER_STOPS
const G := 9.81
const FORWARD_PART := 0.5                 ## of the friction circle of a wheel
const SIDE_DAMPING := 0.2
const ROLL_INFLUENCE := 0.1
# the round shape of a wheel that rolls faster than ROUND_FROM: the places of its rays along the wheel and the height of the
# circle there, sqrt(1 - k²), for a radius of 1; a slower wheel has only the ray in the middle
const ROUND_AT: Array[float] = [-0.75, -0.5, -0.25, 0.0, 0.25, 0.5, 0.75]
const ROUND_PART: Array[float] = [0.661438, 0.866025, 0.968246, 1.0, 0.968246, 0.866025, 0.661438]
const ROUND_MIDDLE := 3
const ROUND_FROM := 3.0                   ## m/s
# a slow wheel of a kind that `stops_at_steps` stops at a face that is higher than this part of its radius and steeper than 60°
const STEP := 0.7
const STEP_CHORD := 0.953939              ## sqrt(1 - (1 - STEP)²)
const STEP_STEEP := 0.5                   ## the upright part of the normal of a face of 60°
# a crash: a change of the velocity in one step opens it (`hit_dv` of the kind); the steps that it adds up (a contact can need
# more than one), the time between two crashes; the server has the other rules
const HIT_STEPS := 3
const CRASH_GAP := 0.5
const CRASH_MIN := 6.0
const CRASH_MAX := 90.0
const THROWN_M := 5.0                     ## m: farther a thrown vehicle does not roll freely
const TOUCH := 0.12                       ## m: a contact this near counts
# the water at the engine that stalls it; it starts again after DRY_S s with less than DRY water
const STALL_WATER := 0.30
const DRY := 0.05
const DRY_S := 3.0
const FLOOD_S := 18.0
const DRAIN_S := 10.0
const DEEP := 1.7                         ## m of water over the ground that cover the roof
# a body that lies: half its width along the way of a wheel, half its length across it, the time for which the wheels find it
const LIES_WIDE := 0.45
const LIES_LONG := 0.85
const LIES_S := 3.0
const REST_S := 1.0                       ## s: a vehicle without a driver sleeps after this time at rest

class Hit:
	var wall := false             ## the other vehicle belonged to no page: it did not move
	var n := 0
	var before: Vector3                   ## the velocity before it
	var water := Vector3.ZERO
	var points: Array[Vector3] = []       ## in the frame of the vehicle
	var other: Chassis
	var other_before: Vector3

## Somebody whom it knocked down.
class Lying:
	var at: Vector3
	var way: Vector2                      ## of the vehicle: he lies across it
	var until: float

## It hit something: the message `crash` of the server without its type.
signal crashed(report: Dictionary)
signal started                            ## the engine runs again after the water

var kind: VehicleKind
var number := 0
var vehicles: Node
var drive: Drive
var mine := false                         ## this page simulates it
# the keys of the driver
var driven := false
var throttle := 0.0
var back := 0.0
var only_brake := 0.0
var steer_key := 0.0
var hand_key := false
# its damage
var flat := 0
var wreck := false
var broken := false                       ## its engine does not run any more
var open := false                         ## a pane or a door is gone or down: the water comes in faster

var engine_on := false
var braking := false
var handbrake := false
var stalled := false
var susp: Array[float]
var contact: Array[bool]
var surface: Array[String]
var now := Vector3.ZERO                   ## the velocity after the last step
var was := Vector3.ZERO                   ## and before it
var turning := Vector3.ZERO               ## the angular velocity after the last step
var wade := 0.0                           ## m of water over the origin
var water_level := -INF
var flood := 0.0                          ## the part of the cabin that is full
var deep := false
var filling := false
var settling := true                      ## it was put at its place: it waits for the ground
var shove := {}                           ## the push of a car that rammed it, for the page that gets it
var crash_at := -INF
var off_until := -INF                    ## a blow threw it: until then the wheels have no hold
var flies_until := -INF                  ## … and until then who is in its way does not stop it
var thrown_from := Vector3.INF            ## the place of its middle at the blow
var calm_until := -INF                    ## a Brute threw it, or hands put it up: until then a hit is no crash
var time := 0.0
var has_prev := false
var rest_t := 0.0
var bodies: Array[Lying] = []             ## that it knocked down: the wheels climb over them
var corpses := PackedVector3Array()       ## others that lie near it
var choke := 0.0                          ## s for which a crowd holds it: the gas does nothing, the way back is free
var hull_nodes: Array[CollisionShape3D] = []
var hull_points: Array[PackedVector3Array]

var _hit: Hit
var _mine_from := 0                      ## the step of the physics since which this page moves it
var _roll := 0.0
var _water_t := 0.0
var _dry_t := 0.0
var _water_dv := Vector3.ZERO
var _held := false
var _rays: Array[PhysicsRayQueryParameters3D] = []
var _feeler := PhysicsRayQueryParameters3D.new()      ## of a slow wheel for a step
var _shells: Array[AnimatableBody3D] = []
var _reaction: Array[Array] = []          ## what cars did to the bumper: [impulse, place]
# of the step that runs
var _v: Vector3
var _w: Vector3
var _c: Vector3                           ## the centre of mass
var _turn: Basis
var _inverse: Vector3


func _init(k: VehicleKind, n: int, owner_node: Node) -> void:
	kind = k
	number = n
	vehicles = owner_node
	name = "body_%d" % n
	drive = Drive.new(k.engine)
	_roll = k.roll_n
	collision_layer = LAYER
	collision_mask = MEETS
	mass = k.mass
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = k.com
	inertia = k.inertia
	_inverse = Vector3.ONE / k.inertia
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.3
	gravity_scale = G / float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 16
	freeze_mode = FREEZE_MODE_KINEMATIC
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_ON
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.4
	physics_material_override.bounce = 0.1
	set_meta("vehicle", n)
	set_meta("surface", "metal")
	for i in k.wheels.size():
		susp.append(k.connect_y - k.radius)
		contact.append(false)
		surface.append("asphalt")
		var ray := PhysicsRayQueryParameters3D.new()
		ray.collision_mask = GROUND
		_rays.append(ray)
	_feeler.collision_mask = Site.LAYER_WORLD
	set_hulls(k.hulls)


func _ready() -> void:
	for ray in _rays:
		ray.exclude = [get_rid()]
	var shapes: Array = kind.plates.map(func(points: PackedVector3Array) -> Node: return _convex(points))
	for node in hull_nodes:
		var twin := CollisionShape3D.new()
		twin.shape = node.shape
		shapes.append(twin)
	_shells.append(_shell(LAYER_SHELL, shapes))
	if kind.bumper.size != Vector3.ZERO:
		_shells.append(_shell(LAYER_BUMPER, [_box(kind.bumper)]))


# a body that goes with this one and moves the others, but is never moved by them
func _shell(layer: int, shapes: Array) -> AnimatableBody3D:
	var out := AnimatableBody3D.new()
	out.sync_to_physics = false
	out.collision_layer = layer
	out.collision_mask = 0
	out.set_meta("vehicle", number)
	out.set_meta("surface", "metal")
	out.top_level = true
	for s: Node in shapes:
		out.add_child(s)
	add_child(out)
	add_collision_exception_with(out)
	out.physics_material_override = PhysicsMaterial.new()
	out.physics_material_override.friction = 0.15
	return out


static func _box(b: AABB) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = b.size
	node.shape = shape
	node.position = b.get_center()
	return node


static func _convex(points: PackedVector3Array) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	node.shape = shape
	return node


## The hulls of the body: a crushed nose leaves no invisible front.
func set_hulls(list: Array[PackedVector3Array]) -> void:
	hull_points = list
	for i in list.size():
		if i == hull_nodes.size():
			hull_nodes.append(_convex(list[i]))
			add_child(hull_nodes[i])
		else:
			(hull_nodes[i].shape as ConvexPolygonShape3D).points = list[i]


func set_mine(on: bool) -> void:
	if on and not mine:
		_mine_from = Engine.get_physics_frames()
	mine = on
	freeze = not on
	_hit = null
	has_prev = false
	rest_t = 0.0


## At a new place, at rest.
func put(at: Transform3D, speed := Vector3.ZERO) -> void:
	global_transform = at
	linear_velocity = speed
	angular_velocity = Vector3.ZERO
	now = speed
	was = speed
	reset_physics_interpolation()
	# a kinematic body would sweep from the old place to the new one in one step and throw what stands there
	_move_shells()
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at)
	for body: PhysicsBody3D in ([self] if freeze else []) + _shells:
		var rid := body.get_rid()
		PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, at)
		PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)


func _move_shells() -> void:
	for shell in _shells:
		shell.global_transform = global_transform


func shell_rid() -> RID:
	return _shells[0].get_rid()


func wake() -> void:
	rest_t = 0.0
	if mine:
		sleeping = false


func at_rest() -> bool:
	return mine and sleeping


## The driver uses the engine.
func pushes() -> bool:
	return driven and engine_on and throttle + back > 0.0


## The new velocity that the last step gave; for all vehicles before one of them steps.
func look(dt: float, seen: Vector3) -> void:
	time += dt
	was = now
	now = linear_velocity if mine else seen
	turning = angular_velocity


## A vehicle of another page is at `at` now.
func follow(at: Transform3D) -> void:
	global_transform = at
	_move_shells()


## Before each step of the physics, for a vehicle of this page.
func step(dt: float) -> void:
	_move_shells()
	if settling and vehicles.ground_ready(global_position):
		settling = false
	if settling or not vehicles.land_ready(global_position):
		# the ground under it is still loading: it waits without gravity; the stop is no crash
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		freeze = true
		_held = true
		has_prev = false
		return
	if _held:
		_held = false
		freeze = false
		sleeping = false
	if filling:
		sleeping = false
	if sleeping and not driven:
		has_prev = false
		return
	_turn = global_basis.orthonormalized()
	_c = global_position + _turn * kind.com
	_v = linear_velocity
	_w = angular_velocity
	if bodies and bodies[0].until < time:
		bodies.pop_front()
	for r: Array in _reaction:
		_impulse(r[0], r[1])
	_reaction.clear()
	_look_for_crash(dt)
	_water(dt)
	_drive(dt)
	if time < calm_until and thrown_from.is_finite() and Vector2(_c.x - thrown_from.x, _c.z - thrown_from.z).length() > THROWN_M:
		# it rolls on over its roof or over the dead: here it comes to rest
		var brake := exp(-6.0 * dt)
		_v = Vector3(_v.x * brake, _v.y, _v.z * brake)
		_w *= exp(-3.0 * dt)
	linear_velocity = _v
	angular_velocity = _w
	# on its springs it never sleeps by itself
	rest_t = rest_t + dt if not driven and still() else 0.0
	if rest_t > REST_S and not filling:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		sleeping = true


## It stands (on its springs it keeps a small vertical velocity of the step).
func still() -> bool:
	return Vector2(now.x, now.z).length() < 0.05 and absf(now.y) < 0.12 and turning.length() < 0.05


# ---------------------------------------------------------------- impulses

func _spin(torque: Vector3) -> Vector3:
	return _turn * ((torque * _turn) * _inverse)


func _impulse(j: Vector3, at: Vector3) -> void:
	_v += j / kind.mass
	_w += _spin((at - _c).cross(j))


func _velocity_at(p: Vector3) -> Vector3:
	return _v + _w.cross(p - _c)


## An impulse from outside (a blast, a ram) at a place of the world.
## `spin` is a torque impulse. Not apply_impulse(): its result is not in `linear_velocity` until the end of the step.
func kick(j: Vector3, at: Vector3, spin := Vector3.ZERO) -> void:
	wake()
	_turn = global_basis.orthonormalized()
	linear_velocity += j / kind.mass
	angular_velocity += _spin((at - global_position - _turn * kind.com).cross(j) + spin)


## As `kick`, by a body that the vehicle goes over: this change of its speed is no crash, so a crowd throws nobody out of it.
func yields(j: Vector3, at: Vector3) -> void:
	kick(j, at)
	_water_dv += j / kind.mass


# ---------------------------------------------------------------- the drive

func forward() -> Vector3:
	return -global_basis.z


func _drive(dt: float) -> void:
	var k := kind
	var n := k.wheels.size()
	if time < off_until:                      # thrown: the tyres do not hold it on the ground
		for i in n:
			contact[i] = false
		has_prev = false
		return
	if wreck:                                 # it rolls and stops
		engine_on = false
		for i in n:
			_cast(i, k.wheel_radius(i), 0.0, _v.length() > ROUND_FROM)
		var parked: Array[float] = []
		parked.resize(n)
		parked.fill(k.parked * dt)
		var none: Array[float] = []
		none.resize(n)
		var slip: Array[float] = []
		slip.resize(n)
		slip.fill(k.slip)
		var side: Array[float] = []
		side.resize(n)
		side.fill(1.0)
		_wheels(dt, none, parked, none, slip, side)
		has_prev = false
		return
	var ahead := -_turn.z
	var speed := _v.length()
	var vf := _v.dot(ahead)
	engine_on = driven and not stalled and not broken
	var gas := throttle if driven else 0.0
	var pedal_back := back if driven else 0.0
	choke = 0.0 if pedal_back > 0.0 else maxf(0.0, choke - dt)
	if choke > 0.0:
		gas = 0.0
	var pedal_foot := only_brake if driven else 0.0
	var held := driven and hand_key
	# (the soft hull of the BTR lifts its nose under load: its way tells the slope)
	var rise := _v.y / vf if k.armour and absf(vf) > 2.0 else ahead.y
	var load := k.cd_a * vf * vf + _roll + k.mass * G * rise
	var grips := 0
	for i in k.driven:
		grips += int(contact[i])
	drive.step(k.engine, gas, pedal_back, pedal_foot, vf, load, engine_on, grips > 0, dt)
	# a car without a driver stands; with a driver it does not roll away while he presses nothing
	var parked := speed < 0.4 and gas == 0.0 and pedal_back == 0.0 if driven else speed < 2.0
	braking = drive.brake > 0.0
	handbrake = held
	# the flat front left tyre pulls left, the flat front right one right
	var pull := (float(flat & 1) - float((flat >> 1) & 1)) * k.flat_pull * clampf(vf / 10.0, 0.0, 1.0)
	var wet: float = k.wet if vehicles.wet() > 0.5 else 1.0
	var grip: Array[float] = []
	var roll := 0.0
	var touches := false
	for i in n:
		grip.append(k.grip.get(surface[i], k.grip_else))
		touches = touches or contact[i]
		if k.roll:
			roll += k.roll.get(surface[i], k.roll_else)
	if k.roll:
		_roll = roll / n * k.mass * G
	var left := -_v.dot(_turn.x)
	drive.turn(k.engine, steer_key if driven else 0.0, vf, atan2(left, vf) if vf > 4.0 else 0.0, k.slip * wet * (grip[0] + grip[1]) / 2.0, dt)
	var forces: Array[float] = []
	var brakes: Array[float] = []
	var angles: Array[float] = []
	var slips: Array[float] = []
	var sides: Array[float] = []
	for i in n:
		var is_flat := (flat >> i) & 1 == 1
		slips.append(k.slip * grip[i] * wet * (k.flat_slip if is_flat else 1.0))
		sides.append((k.flat_side if is_flat else 1.0) * (k.hand_side if k.hand[i] and held else 1.0))
		var brake := drive.brake * k.brakes[i]
		if k.hand[i] and held:
			brake = maxf(brake, k.handbrake)
		brake *= minf(1.0, grip[i] * wet)
		if k.parks[i] and parked:
			brake = maxf(brake, k.parked)
		if is_flat:
			brake = maxf(brake, k.flat_drag)
		# a wheel has a force or a brake, never both: the larger of the two; the engine brake is a brake
		var force := k.drives[i] * drive.force if k.drives else drive.force / grips if contact[i] and grips > 0 else 0.0
		if force * vf < 0.0 and drive.pedal == 0.0:
			brake += absf(force)
			force = 0.0
		if absf(force) > brake:
			force -= signf(force) * brake
			brake = 0.0
		else:
			force = 0.0
		forces.append(force)
		brakes.append(brake * dt)
		angles.append(k.steer_by[i] * drive.steer + pull if k.steer_by[i] > 0.0 else 0.0)
	# the air and the rolling resistance
	if speed > 0.05:
		_v -= _v * ((k.cd_a * speed * speed + (_roll if touches else 0.0)) * dt / speed / k.mass)
	for i in n:
		_cast(i, _radius(i), angles[i], speed > ROUND_FROM)
	_wheels(dt, forces, brakes, angles, slips, sides)
	_anti_roll(dt)
	if k.stops_at_steps and speed <= ROUND_FROM:
		var goes := _v.dot(ahead)
		for i in n:
			if k.wheels[i].y * goes < 0.0:    # the axle that goes first: behind it the car can stand across a narrow island
				_stop_at_steps(i, _radius(i), angles[i])
	if k.lean_h > 0.0 and touches:            # a high hull leans out of the turn
		_w += _spin(ahead * (k.lean_h * k.mass * _w.y * vf * dt))
	has_prev = true


# of the wheels in this step
var _hard: PackedVector3Array
var _touch: PackedVector3Array
var _normal: PackedVector3Array


func _radius(i: int) -> float:
	return kind.wheel_radius(i, (flat >> i) & 1 == 1)


## The ground under wheel `i`, for a round tyre: a ray falls into a pothole and hits its steep wall, a tyre rolls over the edge.
## The rays lie in the plane of the wheel, which `angle` turns. The one that lifts the wheel the most gives the contact; the
## normal is the mean of all that find ground, also where the tyre does not reach it: else one steep wall alone turns the car.
func _cast(i: int, radius: float, angle: float, is_round: bool) -> void:
	var k := kind
	if _hard.size() != k.wheels.size():
		_hard.resize(k.wheels.size())
		_touch.resize(k.wheels.size())
		_normal.resize(k.wheels.size())
	var hard := global_position + _turn * Vector3(k.wheels[i].x, k.connect_of(i), k.wheels[i].y)
	var up := _turn.y
	var ahead := -_turn.z if angle == 0.0 else -_turn.z.rotated(up, angle)
	var space := get_world_3d().direct_space_state
	var ray := _rays[i]
	var least := INF
	var first := {}
	var normals := Vector3.ZERO
	for r in range(0 if is_round else ROUND_MIDDLE, ROUND_AT.size() if is_round else ROUND_MIDDLE + 1):
		var from := hard + ahead * (radius * ROUND_AT[r])
		ray.from = from
		ray.to = from - up * (k.rest + radius)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		normals += hit.normal
		var length := from.distance_to(hit.position) - radius * ROUND_PART[r]
		if length < least:
			least = length
			first = hit
	_hard[i] = hard
	if least < INF and (bodies or corpses):
		least -= _body_under(hard) * k.body_h
	contact[i] = least <= k.rest
	if contact[i]:
		_touch[i] = first.position
		_normal[i] = normals.normalized()
		susp[i] = clampf(least, k.rest - k.travel, k.rest + k.travel)
		surface[i] = first.collider.get_meta("surface", "plaster")
	else:
		_touch[i] = hard - up * (k.rest + radius)
		_normal[i] = up
		susp[i] = k.rest


## 0..1: how high the wheel at `p` stands on somebody who lies there. He is no part of the physics: he cannot stop or turn a wheel.
func _body_under(p: Vector3) -> float:
	var out := 0.0
	for b in bodies:
		var d := Vector2(p.x - b.at.x, p.z - b.at.z)
		if absf(d.cross(b.way)) < LIES_LONG and absf(p.y - b.at.y) < 2.0:
			out = maxf(out, 1.0 - (d.dot(b.way) / LIES_WIDE) ** 2)
	for c in corpses:
		if absf(p.y - c.y) < 2.0:
			out = maxf(out, 1.0 - Vector2(p.x - c.x, p.z - c.z).length_squared() / (LIES_WIDE * LIES_WIDE))
	return out


## It knocked somebody down at `at`, on its way `way`.
func goes_over(at: Vector3, way: Vector3) -> void:
	var b := Lying.new()
	b.at = at
	b.way = Vector2(way.x, way.z).normalized()
	b.until = time + LIES_S
	bodies.append(b)
	if bodies.size() > 12:
		bodies.pop_front()


## One ray under the hub sees a step only when the hub is over it, and the spring lifts the car onto it. So a slow wheel looks
## ahead, along the chord of its circle at the height STEP.
func _stop_at_steps(i: int, radius: float, angle: float) -> void:
	var up := _turn.y
	var ahead := -_turn.z if angle == 0.0 else -_turn.z.rotated(up, angle)
	if _v.dot(ahead) < 0.0:
		ahead = -ahead
	_feeler.from = _hard[i] - up * (susp[i] + radius * (1.0 - STEP))
	_feeler.to = _feeler.from + ahead * (radius * STEP_CHORD)
	var hit := get_world_3d().direct_space_state.intersect_ray(_feeler)
	if hit.is_empty():
		return
	var normal: Vector3 = hit.normal
	var closing := normal.dot(_velocity_at(hit.position))
	if absf(normal.dot(up)) > STEP_STEEP or closing >= 0.0:
		return
	var arm: Vector3 = hit.position - _c
	_impulse(normal * (-closing / (1.0 / kind.mass + normal.dot(_spin(arm.cross(normal)).cross(arm)))), hit.position)


func _wheels(dt: float, forces: Array[float], brakes: Array[float], angles: Array[float], slips: Array[float], sides: Array[float]) -> void:
	var k := kind
	var n := k.wheels.size()
	var press: Array[float] = []              # the force of each spring
	var grounded := 0
	for i in n:
		press.append(0.0)
		if not contact[i]:
			continue
		grounded += 1
		var facing := -_normal[i].dot(_turn.y)
		var inv := 10.0 if facing >= -0.1 else -1.0 / facing
		var closing := 0.0 if facing >= -0.1 else _normal[i].dot(_velocity_at(_touch[i])) * inv
		press[i] = maxf(0.0, (k.stiffness * (k.rest - susp[i]) * inv - (k.compression if closing < 0.0 else k.relaxation) * closing) * k.mass)
	var v := _v
	var w := _w
	for i in n:
		if contact[i]:
			var j := _normal[i] * minf(press[i], k.most_force) * dt
			v += j / k.mass
			w += _spin((_touch[i] - _c).cross(j))
	_v = v
	_w = w
	# the friction of all wheels from the same velocity
	var pushes: Array[Array] = []
	for i in n:
		if not contact[i]:
			continue
		var normal := _normal[i]
		var axle := _turn.x if angles[i] == 0.0 else _turn.x.rotated(_turn.y, angles[i])
		axle = (axle - normal * axle.dot(normal)).normalized()
		var ahead := normal.cross(axle).normalized()
		var arm := _touch[i] - _c
		var speed := _velocity_at(_touch[i])
		var turned := _spin(arm.cross(axle))
		var aside := -SIDE_DAMPING * axle.dot(speed) / (1.0 / k.mass + turned.dot(turned)) * sides[i]
		var along: float
		if forces[i] != 0.0:
			along = forces[i] * dt
		else:
			var spun := _spin(arm.cross(ahead)).cross(arm)
			along = clampf(-ahead.dot(speed) / (1.0 / k.mass + ahead.dot(spun)) / grounded, -brakes[i], brakes[i])
		var most := press[i] * dt * slips[i]
		var size := Vector2(along * FORWARD_PART, aside).length()
		if size > most:
			along *= most / size
			aside *= most / size
		pushes.append([ahead * along, _touch[i], axle * aside, _touch[i] - _turn.y * (_turn.y.dot(arm) * (1.0 - ROLL_INFLUENCE))])
	for p: Array in pushes:
		_impulse(p[0], p[1])
		_impulse(p[2], p[3])


## The body over the more compressed wheel of an axle is pushed up, over the other wheel down.
func _anti_roll(dt: float) -> void:
	for l in range(0, contact.size(), 2):
		var r := l + 1
		if not contact[l] or not contact[r]:
			continue
		var j := kind.anti_roll * (susp[r] - susp[l]) * dt
		if absf(j) >= 1e-3:
			_impulse(_turn.y * j, _hard[l])
			_impulse(-_turn.y * j, _hard[r])


# ---------------------------------------------------------------- the water

## The engine that stalls, the water in the cabin, the lift and the drag.
func _water(dt: float) -> void:
	var k := kind
	var at := global_position
	var up := _turn.y.y
	_water_t -= dt
	if _water_t <= 0.0:
		_water_t = 0.1
		# (the roof of an overturned car is below its origin)
		var low := at.y + minf(0.0, 1.5 * up)
		var d: float = vehicles.water_depth(Vector3(at.x, low, at.z))
		if k.swims:                           # a long hull: its nose is in the water before its middle
			for f in k.floats:
				var p := at + _turn * Vector3(f.x, 0, f.y)
				var there: float = vehicles.water_depth(p)
				if there > 0.0:
					d = maxf(d, p.y + there - low)
		water_level = low + d if d > 0.0 else -INF
		wade = maxf(0.0, water_level - at.y)
		angular_damp = 2.5 if wade > 0.5 else 0.3
		if not k.swims:
			deep = d > STALL_WATER and water_level - vehicles.ground_at(at.x, at.z, at.y + 0.5) > DEEP
			# water over the bottom of the engine: it stalls, and starts again when it stood dry for some time
			var engine := at + _turn * Vector3(k.engine_at.x, 0, k.engine_at.z)
			var there: float = vehicles.water_depth(Vector3(engine.x, engine.y, engine.z))
			stalled = stalled or there > STALL_WATER
			_dry_t = _dry_t + 0.1 if there < DRY else 0.0
			if stalled and _dry_t >= DRY_S:
				stalled = false
				if driven and not wreck:
					started.emit()
	# the cabin fills to the level outside, faster through an open side
	var most := 0.0 if k.swims else clampf((water_level - (at.y + k.cabin_y * up - k.cabin_h / 2.0)) / k.cabin_h, 0.0, 1.0)
	if flood < most:
		flood = minf(most, flood + dt / FLOOD_S * (2.0 if open or wreck else 1.0) * (1.5 if most == 1.0 else 1.0))
	else:
		flood = maxf(most, flood - dt / DRAIN_S)
	filling = flood < most
	_water_dv = Vector3.ZERO
	if water_level == -INF:
		return
	# the drag is no crash: `_look_for_crash` takes the water out
	if wade > 0.0:
		var drag := (k.drag.x * minf(wade, 1.0) * _v.length() + k.drag.y * minf(wade, 1.5)) * dt
		_water_dv = _v * (-drag / (1.0 + drag))
		if k.swims:
			_water_dv.y -= _v.y * minf(wade, 1.5) * 1.6 * dt      # the hull does not bob for long
		_v += _water_dv
	var lift := (k.lift + (k.lift_full - k.lift) * (float(wreck) if k.swims else flood)) * G * dt / k.floats.size()
	for f in k.floats:
		var p := at + _turn * Vector3(f.x, k.cabin_y, f.y)
		var part := clampf((water_level - p.y + k.cabin_h / 2.0) / k.cabin_h, 0.0, 1.0)
		if part == 0.0:
			continue
		var dv := lift * part * (k.nose if f.y < 0.0 else 1.0)
		_water_dv.y += dv
		_impulse(Vector3(0, dv * k.mass, 0), p)
	# the water jet at the stern, with its flaps for the steering
	if k.jet_force > 0.0 and wade > 1.0 and driven and not wreck:
		var push := 1.0 if throttle > 0.0 else -k.jet_back * back
		var ahead := -_turn.z
		ahead.y = 0.0
		var j := ahead.normalized() * push * k.jet_force * dt
		_water_dv += j / k.mass
		_v += j / k.mass
		_w += _spin(Vector3(0, steer_key * (-1.0 if push < 0.0 else 1.0) * k.jet_turn * k.inertia.y * dt, 0))


# ---------------------------------------------------------------- the crashes

# a sudden change of the velocity opens a crash; after HIT_STEPS steps it is complete and goes to the server
func _look_for_crash(dt: float) -> void:
	_push_bumpers()
	if not has_prev or time < calm_until:
		_hit = null
		return
	if _hit == null:
		var dv := now - was - _water_dv
		dv.y = 0.0 if kind.armour else dv.y + G * dt
		if dv.length() <= kind.hit_dv or time - crash_at <= CRASH_GAP:
			return
		_hit = Hit.new()
		_hit.before = was
	_hit.n += 1
	_hit.water += _water_dv
	if _hit.points.is_empty():
		_find_contacts(_hit)
	if _hit.n < HIT_STEPS:
		return
	var h := _hit
	_hit = null
	_report(h, dt)


# a bumper is a body that nothing moves: what a car does to it goes to its vehicle
func _push_bumpers() -> void:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		if other is AnimatableBody3D and other.collision_layer == LAYER_BUMPER:
			var to: Chassis = other.get_parent()
			if to.mine:
				to._reaction.append([-state.get_contact_impulse(i), state.get_contact_local_position(i)])


func _find_contacts(h: Hit) -> void:
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	var met := false
	for i in state.get_contact_count():
		var other: Object = state.get_contact_collider_object(i)
		if other is AnimatableBody3D and other.get_parent() is Chassis:
			other = other.get_parent()
		if other == null or (other is RigidBody3D and not other is Chassis):
			continue                              # a shard, a ragdoll, a piece
		if absf(state.get_contact_local_normal(i).y) > 0.7:
			continue                              # the ground
		met = true
		if other is Chassis and h.other == null:
			h.other = other
			h.wall = not h.other.mine or Engine.get_physics_frames() - h.other._mine_from <= 1
			h.other_before = other._hit.before if other._hit else other.was
	if not met:
		return
	# the physics has some points of the contact, not its whole width: all that is near counts
	var inverse := global_transform.affine_inverse()
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = MEETS
	q.exclude = _rays[0].exclude
	q.margin = TOUCH
	q.transform = global_transform
	for node in hull_nodes:
		q.shape = node.shape
		var pairs := get_world_3d().direct_space_state.collide_shape(q, 32)
		for i in range(0, pairs.size(), 2):
			if absf((pairs[i] - pairs[i + 1]).normalized().y) < 0.7:
				h.points.append(inverse * pairs[i])


func _in_box(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, -kind.half.x, kind.half.x), clampf(p.y, 0.0, 2.0 * kind.box_y), clampf(p.z, kind.box_z - kind.half.z, kind.box_z + kind.half.z))


static func _list(v: Vector3, step_: float) -> Array:
	return [snappedf(v.x, step_), snappedf(v.y, step_), snappedf(v.z, step_)]


func _report(h: Hit, dt: float) -> void:
	var dv := now - h.before - h.water
	dv.y += G * HIT_STEPS * dt
	if kind.armour:
		dv.y = 0.0      # the push of its springs is larger than that of a car it rams: only the way ahead counts
	var size := dv.length()
	if size < 1e-3:
		return
	var way := dv / size
	var other := h.other
	var v := minf(CRASH_MAX, absf((h.before - h.other_before).dot(way)) if other else minf(size, h.before.length()))
	if v <= CRASH_MIN:
		return
	var d := way * _turn                          # in the frame of the vehicle
	var p := Vector3.ZERO
	var wide := 0.5
	if h.points:
		for x in h.points:
			p += x
		p /= h.points.size()
		var flat_len := Vector2(d.x, d.z).length()
		wide = 0.0
		for x in h.points:
			wide = maxf(wide, absf((x.x - p.x) * d.z - (x.z - p.z) * d.x) / (flat_len if flat_len > 0.0 else 1.0))
		wide = clampf(wide + 0.25, 0.3, 1.1)
	else:
		p = Vector3(-kind.half.x * d.x, 0.6, kind.box_z - kind.half.z * d.z)
	p = _in_box(p)
	crash_at = time
	var report := {"c": number, "v": snappedf(v, 0.01), "p": _list(p, 0.001), "d": _list(d, 0.0001), "w": snappedf(wide, 0.01), "u": _list(h.before, 0.01)}
	if other:
		var at := global_transform * p
		var frame := other.global_transform.affine_inverse()
		report.o = {"c": other.number, "p": _list(other._in_box(frame * at), 0.001), "d": _list(frame.basis * -way, 0.0001), "u": _list(h.other_before, 0.01)}
		other.crash_at = other.time               # one report for one collision
		other._hit = null
		other.shove = {"j": way * (-v * kind.mass * other.kind.mass / (kind.mass + other.kind.mass)), "at": at, "wall": h.wall}
	crashed.emit(report)


## New at home: dry, whole.
func renew() -> void:
	drive = Drive.new(kind.engine)
	wade = 0.0
	_dry_t = 0.0
	_water_t = 0.0
	flood = 0.0
	water_level = -INF
	deep = false
	filling = false
	stalled = false
	wreck = false
	flat = 0
	_hit = null
	shove = {}
	has_prev = false
	settling = true
	rest_t = 0.0
