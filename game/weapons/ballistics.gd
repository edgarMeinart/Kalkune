class_name Ballistics
## The flight of bullets, rockets and hand grenades, and what glances off. Pure functions (ballistics.js,
## grenadeFlight.js of the old game); `rnd` gives numbers 0..1, so that a test can repeat a case.

const MAX_FLIGHT := 1.5      ## s: a bullet ends here
const G := 9.81
const STEP := 0.002
## The surfaces that a bullet can glance off: the largest graze (deg), the part of the speed that stays at a graze of 0.
const RICOCHET: Dictionary[String, Vector2] = {
	"metal": Vector2(30, 0.8), "tile": Vector2(22, 0.7), "asphalt": Vector2(20, 0.65), "plaster": Vector2(18, 0.6),
	"brick": Vector2(16, 0.55), "soft": Vector2(12, 0.5), "grass": Vector2(10, 0.4), "wood": Vector2(8, 0.45)}
const MAX_RICOCHETS := 2
const RICOCHET_DRAG := 3.0           ## a bullet tumbles after it
const MIN_RICOCHET_SPEED := 80.0
## A PG-7V below SURE deg of graze always glances off, up to MAX deg with a falling chance.
const GLANCE_SURE := 8.0
const GLANCE_MAX := 18.0
const GLANCE_KEEP := 0.7
const GLANCE_COUNT := 2
## The rules of the rocket and of the charge without a server (`welcome.rocket`, `welcome.c4`).
const ROCKET := {"speed": 294.0, "life": 4.5, "radius": 5.0, "hole": 1.5, "v0": 115.0, "ignite": 11.0 / 115.0, "burn": 0.4, "drag": 0.00088}
const CHARGE := {"hole": 4.5, "reach": 2.5, "fuse_min": 3.0, "fuse_max": 60.0, "chain": 3.0}

const THROW_OVER := 18.0
const THROW_UNDER := 8.5
## The bottle (#311): at most 12 m far over level ground, as `quiet.bottle.far` of the server.
const BOTTLE_OVER := 9.8
const BOTTLE_UNDER := 6.0
const LIFT_OVER := 0.13
const LIFT_UNDER := 0.3
const NADE_DRAG := 0.012
const NADE_REST := 0.45
const NADE_SOFT: Array[String] = ["grass", "soft", "sand", "sandbag"]


## A thing in flight. `hard`: how much it bounces.
class Body:
	var p: Vector3
	var v: Vector3
	var r := 0.0
	var hard := 0.0
	var rest := false


static func step_bullet(b: Body, k: float, dt: float) -> void:
	var left := dt
	var p := b.p
	var v := b.v
	while left > 1e-9:
		var h := minf(STEP, left)
		left -= h
		v *= 1.0 / (1.0 + k * v.length() * h)
		v.y -= G * h
		p += v * h
	b.p = p
	b.v = v


## 0..1 from the number of a shot: the same on each page and on the server (`dice` of src/arsenal.rs).
static func dice(s: int, i: int, k: int) -> float:
	const M := 0xFFFFFFFF
	var x := (s * 0x9E3779B1 + i * 0x85EBCA77 + k * 0xC2B2AE3D) & M
	x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & M
	x = ((x ^ (x >> 12)) * 0x297A2D39) & M
	return float(x ^ (x >> 15)) / 4294967296.0


## The way of pellet `i` of `n` of shot `s` along `d`, in a cone of `cone` rad: the number of the shot is the seed of the pattern.
static func pellet_way(d: Vector3, s: int, i: int, n: int, cone: float) -> Vector3:
	var r := cone * sqrt((i + dice(s, i, 0)) / n)
	var a := i * 2.399963 + dice(s, i, 1) * 1.2
	var right := Vector3(-d.z, 0, d.x)
	right = right.normalized() if right.length() > 1e-3 else Vector3.RIGHT
	return (d + right * r * cos(a) + right.cross(d) * r * sin(a)).normalized()


## The angle (rad) of the barrel above the line of sight, so that the path meets the line again at `zero` m.
static func zero_angle(v0: float, k: float, zero: float) -> float:
	var lo := 0.0
	var hi := 0.02
	for i in 40:
		var mid := (lo + hi) / 2.0
		if _height_at(v0, k, mid, zero) < 0.0:
			lo = mid
		else:
			hi = mid
	return (lo + hi) / 2.0


static func _height_at(v0: float, k: float, a: float, x: float) -> float:
	# numbers and not a Vector3: a Vector3 has 32 bits, the angle is 1e-4 rad
	var px := 0.0
	var py := 0.0
	var vx := v0 * cos(a)
	var vy := v0 * sin(a)
	for i in int(MAX_FLIGHT * 2.0 / STEP):
		var ox := px
		var oy := py
		var f := 1.0 / (1.0 + k * sqrt(vx * vx + vy * vy) * STEP)
		vx *= f
		vy = vy * f - G * STEP
		px += vx * STEP
		py += vy * STEP
		if px >= x:
			return oy + (py - oy) * (x - ox) / (px - ox)
	return -INF


## The graze (rad) between the way `d` and the surface with the normal `n` against it.
static func graze(d: Vector3, n: Vector3) -> float:
	return asin(clampf(-d.dot(n), 0.0, 1.0))


## The way out of a glance at graze `a`: flatter than the way in, turned a little to the side. ZERO: `d` is along `n`.
static func glance_dir(d: Vector3, n: Vector3, a: float, rnd: Callable) -> Vector3:
	var t := d - n * d.dot(n)
	if t.length() < 1e-6:
		return Vector3.ZERO
	t = t.normalized()
	var phi: float = (2.0 * rnd.call() - 1.0) * (deg_to_rad(4.0) + 0.5 * a)
	t = t * cos(phi) + n.cross(t) * sin(phi)
	var b: float = maxf(deg_to_rad(0.5), a * (0.2 + 0.5 * rnd.call()))
	return t * cos(b) + n * sin(b)


## A bullet along `d` meets `surface`: {keep (part of the speed), way}, or {} = it stops there.
static func ricochet(d: Vector3, n: Vector3, surface: String, rnd: Callable) -> Dictionary:
	if not RICOCHET.has(surface):
		return {}
	var a := graze(d, n)
	var crit := deg_to_rad(RICOCHET[surface].x)
	if a >= crit or rnd.call() > 1.0 - (a / crit) ** 2:
		return {}
	var out := glance_dir(d, n, a, rnd)
	if out == Vector3.ZERO:
		return {}
	return {"way": out, "keep": RICOCHET[surface].y * (1.0 - 0.5 * a / crit) * (0.9 + 0.1 * rnd.call())}


## A rocket along `d` meets a surface: the way out when it glances off, else ZERO (the fuze fires).
static func rocket_glance(d: Vector3, n: Vector3, rnd: Callable) -> Vector3:
	var g := rad_to_deg(graze(d, n))
	if g >= GLANCE_MAX or (g > GLANCE_SURE and rnd.call() > (GLANCE_MAX - g) / (GLANCE_MAX - GLANCE_SURE)):
		return Vector3.ZERO
	return glance_dir(d, n, deg_to_rad(g), rnd)


## 0 = it coasts out of the tube, 1 = the motor burns, 2 = only the tracer glows.
static func rocket_stage(r: Dictionary, t: float) -> int:
	return 0 if t < r.ignite else 1 if t < r.ignite + r.burn else 2


static func rocket_dist(r: Dictionary, t: float) -> float:
	if t <= 0.0:
		return 0.0
	if t <= r.ignite:
		return r.v0 * t
	var s1: float = r.v0 * r.ignite
	var u: float = t - r.ignite
	if u <= r.burn:
		return s1 + r.v0 * u + 0.5 * (r.speed - r.v0) / r.burn * u * u
	return s1 + 0.5 * (r.v0 + r.speed) * r.burn + log(1.0 + r.drag * r.speed * (u - r.burn)) / r.drag


static func rocket_speed(r: Dictionary, t: float) -> float:
	if t <= r.ignite:
		return r.v0
	var u: float = t - r.ignite
	if u <= r.burn:
		return r.v0 + (r.speed - r.v0) * u / r.burn
	return r.speed / (1.0 + r.drag * r.speed * (u - r.burn))


## The time (s) after the launch at which the rocket has flown `s` m.
static func rocket_time(r: Dictionary, s: float) -> float:
	if s <= 0.0:
		return 0.0
	var s1: float = r.v0 * r.ignite
	if s <= s1:
		return s / r.v0
	var a: float = (r.speed - r.v0) / r.burn
	var s2: float = s1 + 0.5 * (r.v0 + r.speed) * r.burn
	if s <= s2:
		return r.ignite + (sqrt(r.v0 * r.v0 + 2.0 * a * (s - s1)) - r.v0) / a
	return r.ignite + r.burn + (exp(r.drag * (s - s2)) - 1.0) / (r.drag * r.speed)


## One step of a hand grenade. `reach.call(from, way, length)` = the first surface: {position, normal, surface} or {}.
## Returns the bounce {speed, soft, normal} or {}.
static func step_grenade(b: Body, dt: float, reach: Callable) -> Dictionary:
	if b.rest:
		return {}
	b.v.y -= G * dt
	var speed := b.v.length()
	b.v *= 1.0 - minf(0.5, NADE_DRAG * speed * dt)
	var length := speed * dt
	if length < 1e-6:
		return {}
	var d := b.v.normalized()
	var hit: Dictionary = reach.call(b.p, d, length + b.r)
	if hit.is_empty():
		b.p += d * length
		return {}
	var n: Vector3 = hit.normal
	b.p = hit.position + n * b.r
	var into := b.v.dot(n)
	if into >= 0.0:
		return {}
	var soft: bool = hit.surface in NADE_SOFT
	b.v = (b.v - n * into) * (0.55 if soft else 0.8) + n * (-into * b.hard * (0.35 if soft else 1.0))
	if n.y > 0.7 and b.v.length() < NADE_REST:
		b.v = Vector3.ZERO
		b.rest = true
	return {"speed": -into, "soft": soft, "normal": n}


## The points of a throw each 1/30 s until the first surface.
static func arc(from: Vector3, v: Vector3, r: float, reach: Callable, time := 2.2) -> PackedVector3Array:
	var b := Body.new()
	b.p = from
	b.v = v
	b.r = r
	var out := PackedVector3Array([from])
	for i in int(ceilf(time * 30.0)):
		var hit := step_grenade(b, 1.0 / 30.0, reach)
		out.append(b.p)
		if not hit.is_empty():
			break
	return out
