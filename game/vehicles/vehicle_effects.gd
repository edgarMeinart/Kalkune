class_name VehicleEffects
extends RefCounted
## The sounds, the smoke, the fire, the lamps and the tyre marks of one vehicle, from its drawn state: the same on each page.

const AIR_UP := 12.0           ## s: the air comes up this long after the cabin is full
const HEARD := 250.0           ## m
# the tiles of the particles (module `fx`)
const CHIP := 4
const GLITTER := 5
const SMOKE := 0
const SMOKE_BOOK := 17
const FIRE_BOOK := 16
const DUST_BOOK := 18

var v: Vehicle
var wheels: Array[TyreMarks.Wheel] = []
var _loops := {}
var _tone := 0.0               ## the pedal, smoothed
var _smoke_t := 0.0
var _fire_light: Object
var _headlight: Object
var _wet_t := 0.0
var _wet := 0.0                ## m of water over the origin
var _wet_v := 0.0
var _heard_flood := 0.0
var _fill_t := 0.0
var _air_t := 0.0
var _slow := 0.0               ## m/s²: how fast it gets slower with the brake on
var _mark_v := 0.0
var _mark_dt := 0.0
var _mark_yaw := 0.0
var _exhaust_t := 0.0
var _exhaust_tone := 0.0
var _dust_t := 0.0


func _init(vehicle: Vehicle) -> void:
	v = vehicle
	for w in v.kind.wheels:
		wheels.append(TyreMarks.Wheel.new())


func _fx() -> Node:
	return v.vehicles.world.module(&"fx") if v.vehicles.world else null


func _particles(spec: Dictionary) -> void:
	var fx := _fx()
	if fx and fx.has_method("particles"):
		fx.particles(spec)


func update(dt: float, far: float) -> void:
	_sounds(dt, far)
	_water_sounds(dt, far)
	_lights()
	if dt <= 0.0:
		return
	if v.smokes():
		_burning(dt)
	_marks(dt, far)
	if v.kind.smoky and far < 160.0 and v.st != 2:
		_diesel(dt)
		_dust(dt)


# ---------------------------------------------------------------- sounds

func _loop(key: String, title: String, on: bool, at: Vector3, level := 1.0, rate := 1.0) -> void:
	if not on:
		if _loops.get(key):
			_loops[key].stop()
		_loops.erase(key)
		return
	if _loops.get(key) == null or _loops[key].stopped:
		var audio: Node = v.vehicles.world.module(&"audio") if v.vehicles.world else null
		_loops[key] = audio.loop(title, at) if audio and audio.has_method("loop") else null
		if _loops[key] == null:
			_loops.erase(key)
			return
	_loops[key].move(at)
	_loops[key].rate(rate)
	_loops[key].gain(level)


func stop_engine() -> void:
	for key: String in _loops.keys():
		if key != "fire":
			_loop(key, "", false, Vector3.ZERO)
	v.rpm = 0.0
	v.engine_on = false


func stop_all() -> void:
	stop_engine()
	_loop("fire", "", false, Vector3.ZERO)
	for light: Object in [_fire_light, _headlight]:
		if light:
			light.end()
	_fire_light = null
	_headlight = null


func _sounds(dt: float, far: float) -> void:
	var k := v.kind
	var rpm := minf(v.rpm, k.engine.cutoff) if far < HEARD else 0.0
	_tone += (v.pedal - _tone) * minf(1.0, 6.0 * dt)
	# two neighbouring loops mix only in a narrow band: two at once beat against each other
	for i in k.loops.size():
		var from := smoothstep(k.bands[i - 1].x, k.bands[i - 1].y, rpm) if i > 0 else 1.0
		var to := 1.0 - smoothstep(k.bands[i].x, k.bands[i].y, rpm) if i < k.bands.size() else 1.0
		var level := sqrt(from * to) if rpm > 0.0 else 0.0
		_loop("engine%d" % i, k.loops[i][0], level > 0.0, v.position, level * (0.45 + 0.55 * _tone if i > 0 else 1.0), rpm / k.loops[i][1])
	var slip := 0.0
	if v.is_mine():
		slip = absf(v.velocity.dot(v.basis.x))
		if v.handbrake:
			slip += 0.4 * v.velocity.length()
		elif v.body.drive.foot > 0.9 and v.velocity.length() > 6.0:
			slip += 0.15 * v.velocity.length()
	var skid := clampf((slip - 2.0) / 4.0, 0.0, 1.0)
	_loop("skid", k.sounds.skid, skid > 0.02 and far < 150.0, v.position, skid)
	var goes := v.velocity.length()
	var earth := wheels[0].earth > 0.3
	_loop("gravel", "gravel_roll_loop", goes > 1.5 and earth and far < 70.0, v.position, clampf(goes / 12.0, 0.1, 1.0), 0.85 + goes / 60.0)
	_loop("rattle", "truck_rattle_loop", k.rattles and goes > 1.0 and far < 90.0, v.position, clampf(goes / 12.0, 0.1, 1.0) * (1.0 if earth else 0.45), 0.85 + goes / 50.0)
	_loop("horn", k.sounds.horn, v.horn and v.st == 0 and far < 400.0, v.position)
	_loop("fire", "car_fire_loop", v.st == 1, v.position)
	if k.armour:
		var audio: Node = v.vehicles.world.module(&"audio") if v.vehicles.world else null
		if audio and audio.has_method("btr_loops"):
			audio.btr_loops(_btr_loops, v.position, v.velocity.length(), v.turret_moves, v.rpm, v.vehicles.me in v.seats)

var _btr_loops := {}


# the splash when it falls or drives in, the spray of the wheels, the water that runs into the cabin, the hull that sinks and
# its air that comes up to the surface
func _water_sounds(dt: float, far: float) -> void:
	_wet_t -= dt
	if _wet_t <= 0.0:
		_wet_t = 0.1
		var before := _wet
		var speed := maxf(_wet_v, v.velocity.length())
		_wet = v.vehicles.water_depth(v.position) if far < HEARD else 0.0
		_wet_v = v.velocity.length()
		if before < 0.3 and _wet >= 0.3 and speed > 2.5:
			v.vehicles.sound("car_splash", v.position, clampf(speed / 12.0, 0.35, 1.0), 0.0, 0.8)
	var rises := v.flood > _heard_flood
	_fill_t = 0.8 if rises else _fill_t - dt
	_air_t = AIR_UP if rises and v.flood > 0.6 else _air_t - dt
	_heard_flood = v.flood
	var speed := v.velocity.length()
	_loop("wade", "car_wade_loop", _wet > 0.04 and _wet < 1.2 and speed > 1.0, v.position, clampf(speed / 10.0, 0.1, 1.0))
	_loop("fill", "car_fill_loop", _fill_t > 0.0 and v.flood < 1.0, v.position, 0.9)
	var airs := _air_t > 0.0 and _wet > 1.0
	var left := clampf(_air_t / AIR_UP, 0.0, 1.0)
	_loop("sink", "car_sink_loop", airs, v.position, left)
	_loop("air", "air_up_loop", airs, v.position + Vector3(0, _wet, 0), left)


# ---------------------------------------------------------------- lights, fire

func _light(had: Object, kind: String, at: Vector3, on: bool) -> Object:
	if on and had == null:
		had = v.vehicles.flash(at, kind)
	if had and on:
		had.position = at
	elif had:
		had.end()
		return null
	return had


func _lights() -> void:
	_headlight = _light(_headlight, "headlight", v.transform * v.kind.lamp_at, v.lights and v.visible)
	_fire_light = _light(_fire_light, "carfire", v.transform * v.kind.engine_at + Vector3(0, 0.4, 0), v.st == 1)


func _burning(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0:
		return
	_smoke_t = 0.08 if v.st == 1 else 0.15
	var at := v.transform * v.kind.engine_at
	var black := v.st != 0 or v.hp < 0.2 * v.kind.hp or v.over > 0.0
	var f := v.kind.flames
	_particles({"n": 1, "p": at, "v": Vector3(0, 1.4, 0), "spread": 0.4, "tile": SMOKE_BOOK, "color": 0x2a2622 if black else 0x9a968e, "alpha": 0.7 if black else 0.45,
		"size": [0.4 * f, 2.2 * f], "life": [1.8, 3.2], "drag": 0.6, "spin": 0.6})
	if v.st == 1:
		_particles({"n": 1, "p": at, "v": Vector3.UP, "spread": 0.3, "jitter": 0.6 * (f - 1.0), "tile": FIRE_BOOK, "color": 0xffffff, "size": [0.5 * f, 1.1 * f], "life": [0.5, 0.8],
			"drag": 1.0, "additive": true})


func shards(at: Vector3, way: Vector3) -> void:
	_particles({"n": 26, "p": at, "v": way * 1.5, "spread": 2.2, "tile": GLITTER, "color": 0xdde8e4, "size": [0.02, 0.03], "life": [1.5, 3.0], "gravity": 1.0,
		"drag": 0.4, "spin": 10.0, "floor": at.y - 1.2, "hold": true})


## The mark of a bullet in the windshield: the first one cracks the pane.
func crack(at: Vector3, normal: Vector3, first: bool) -> void:
	var fx := _fx()
	if fx and fx.get("marks"):
		fx.marks.add(at, normal, 6, 0.35 if first else 0.25, Vector3.ZERO, 1.0, v)


## The bullet holes would hang in the air over the bent body (`Holes`: FxMarks puts them under the vehicle).
func drop_marks() -> void:
	var holes := v.get_node_or_null(^"Holes")
	if holes:
		holes.free()
	v.stains = 0


func sparks(at: Vector3, count: int) -> void:
	var fx := _fx()
	if fx and fx.has_method("sparks"):
		fx.sparks(at, Vector3.UP, count)


# ---------------------------------------------------------------- the ground under the wheels

func _marks(dt: float, far: float) -> void:
	var tracks: TyreMarks = v.vehicles.marks
	if tracks == null:
		return
	if far > HEARD:
		_end_marks()
		return
	var ahead := -v.basis.z
	var vf := v.velocity.dot(ahead)
	var yaw := atan2(-ahead.x, -ahead.z)
	var turn := wrapf(yaw - _mark_yaw, -PI, PI) / dt
	# the velocity of the physics changes 60 times a second, there can be more frames
	_mark_dt += dt
	if vf != _mark_v:
		var slower := (absf(_mark_v) - absf(vf)) / _mark_dt if v.braking else 0.0
		_slow += (clampf(slower, 0.0, 12.0) - _slow) * minf(1.0, 8.0 * _mark_dt)
		_mark_v = vf
		_mark_dt = 0.0
	_mark_yaw = yaw
	if v.asleep or (v.velocity.length_squared() < 0.09 and v.pedal == 0.0) or absf(turn) > 12.0:
		_end_marks()
		return
	var k := v.kind
	# the clutch bites at a start with the full pedal: the driven wheels spin
	var spins := not k.armour and v.st == 0 and v.pedal > 0.85 and v.rpm > 2200.0 and v.gear <= 1 and absf(vf) < 3.5 and absf(vf) > 0.2
	for i in wheels.size():
		var arm := v.basis * Vector3(k.wheels[i].x, k.connect_of(i) - v.susp[i], k.wheels[i].y)
		# the velocity of the wheel: that of the car and its turn about the vertical axis
		var way := Vector3(v.velocity.x + turn * arm.z, 0, v.velocity.z - turn * arm.x)
		var speed := way.length()
		var h := yaw + k.steer_by[i] * v.steer
		var side := way.x * cos(h) - way.z * sin(h)
		way = way / speed if speed > 0.05 else Vector3(ahead.x, 0, ahead.z).normalized()
		var is_flat := (v.flat >> i) & 1 == 1
		tracks.roll(wheels[i], v.position + arm, way, speed, side, _slow, k.hand[i] and v.handbrake, i > 1 and spins, is_flat, v.vehicles.wet(), k.wheel_radius(i, is_flat), 0.95 * k.wheel_w)


func _end_marks() -> void:
	for w in wheels:
		w.ends = false


# the diesel smokes under load, most of all when it gets the pedal
func _diesel(dt: float) -> void:
	_exhaust_t -= dt
	if v.rpm <= 0.0 or _exhaust_t > 0.0:
		return
	var puff := maxf(0.0, v.pedal - _exhaust_tone)
	_exhaust_tone += (v.pedal - _exhaust_tone) * 0.12
	_exhaust_t = 0.06 if v.pedal > 0.1 else 0.22
	for p in v.kind.exhaust:
		_particles({"n": 1, "p": v.transform * p, "v": v.basis * Vector3(signf(p.x) * 1.2, 1.1, 0.8) * (0.6 + v.pedal) + v.velocity * 0.6, "spread": 0.35, "tile": SMOKE_BOOK, "color": 0x34312d,
			"alpha": 0.10 + 0.14 * v.pedal + 0.4 * puff, "size": [0.16, 0.9 + puff], "life": [0.7, 1.5], "drag": 1.6, "spin": 0.6})


# the wheels throw up the ground
func _dust(dt: float) -> void:
	var speed := v.velocity.length()
	if speed <= 3.0 or _wet >= 0.05:
		return
	_dust_t -= dt * speed
	if _dust_t > 0.0:
		return
	_dust_t = 1.6
	var i := randi_range(wheels.size() / 2, wheels.size() - 1)
	var soft := wheels[i].earth > 0.5
	var at := v.transform * Vector3(v.kind.wheels[i].x, 0.15, v.kind.wheels[i].y + 0.5)
	var wet: float = v.vehicles.wet()
	if wet > 0.4:
		_particles({"n": 2, "p": at, "v": Vector3(v.velocity.x * 0.35, 1.2, v.velocity.z * 0.35), "spread": 0.9, "tile": SMOKE, "color": 0xb9c0c2, "alpha": 0.16, "size": [0.25, 1.1], "life": [0.4, 0.8], "drag": 2.2})
	else:
		_particles({"n": 2, "p": at, "v": Vector3(v.velocity.x * 0.25, 0.7, v.velocity.z * 0.25), "spread": 0.8, "tile": DUST_BOOK, "color": 0x7a6a52 if soft else 0x8d877c, "alpha": 0.4 if soft else 0.16,
			"size": [0.3, 2.0], "life": [0.8, 1.9], "drag": 1.6})
	if soft and speed > 5.0:
		_particles({"n": 2, "p": at, "v": Vector3(v.velocity.x * 0.2, 2.6, v.velocity.z * 0.2), "spread": 1.6, "tile": CHIP, "color": 0x3a2e22, "size": 0.035, "life": 0.9, "gravity": 1.0, "drag": 0.5, "spin": 10.0, "hold": true})
