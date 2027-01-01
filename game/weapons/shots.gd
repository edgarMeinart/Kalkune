class_name Shots
extends MeshInstance3D
## The bullets in flight (game.js `advance`). A bullet starts at the eye and flies with gravity and drag. The page of the
## shooter looks at each step for walls, doors, glass and players, and tells the end (`land`). The bullets of the others
## fly here for the look and the crack at the ears; their `rico` and `land` events show the rest.

const STREAK := 2.5
const TRACER_STREAK := 6.0
const LAST_LOOK := 0.03       ## s: the last streak of a bullet that hit something near
const MAX_PANELS := 4
const MAX_PANES := 8
const NO_POINT := Vector3.INF

class Bullet:
	extends Ballistics.Body
	var own := false
	var s := 0                 ## its number
	var id := 0                ## of the shooter
	var w := 0
	var skip := -1             ## the vehicle whose gun fired
	var e: Arsenal.Stats
	var k := 0.0
	var start: Vector3         ## of the leg: the muzzle or the last ricochet
	var from := NO_POINT       ## the first streak begins here
	var t := 0.0
	var flown := 0.0
	var leg := 0.0             ## `flown` at the start of the leg
	var ricochets := 0
	var heard := false
	var stopped := false
	var poses: Array[Dictionary] = []      ## the zombies near its line when it left: a dodge takes no hit back
	var broken := {"g": [], "l": [], "m": [], "th": [], "tr": [], "cp": [], "cg": [], "b": []}
	var sand := 0.0            ## cm: so deep it still goes into sand
	var town := {"g": [], "l": []}
	var pellet := -1           ## of a shotgun: its number in the shot
	var volley: Volley         ## … and the shot, of an own one

## An own shot of a shotgun: one message when the last pellet stopped.
class Volley:
	var left := 0
	var rows: Array[Dictionary] = []
	var broken := {"g": [], "l": [], "m": [], "cg": []}
	var town := {"g": [], "l": []}
	var struck := {}           ## the bodies that it hit
	var sounds := 0

var combat: Combat
var trace: ShotTrace
var flying: Array[Bullet] = []
var _ends: Array[Dictionary] = []      ## last streaks: {a, b, bright, until}
var _mesh := ImmediateMesh.new()
var _now := 0.0


func _init(weapons: Combat) -> void:
	combat = weapons
	trace = weapons.trace
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	var m := ShaderMaterial.new()
	m.shader = preload("res://weapons/streak.gdshader")
	material_override = m


func add(own: bool, s: int, id: int, w: int, from: Vector3, way: Vector3, muzzle: Vector3, e: Arsenal.Stats, skip := -1) -> Bullet:
	var b := Bullet.new()
	b.own = own
	b.s = s
	b.id = id
	b.w = w
	b.skip = skip
	b.e = e
	b.k = e.k
	b.sand = e.sand
	b.start = from
	b.p = from
	b.from = muzzle
	b.v = way.normalized() * e.v0
	if own:
		b.poses = trace.seen(from, b.v.normalized())
	flying.append(b)
	return b


## The pellets of shot `s` of a shotgun, each as a bullet.
func add_fan(own: bool, s: int, id: int, w: int, from: Vector3, way: Vector3, muzzle: Vector3, e: Arsenal.Stats) -> void:
	var volley := Volley.new() if own else null
	for i in e.pellets:
		var b := add(own, s, id, w, from, Ballistics.pellet_way(way, s, i, e.pellets, e.cone), muzzle, e)
		b.pellet = i
		b.volley = volley
		b.heard = i > 1           # two of them whiz at the ears
	if volley:
		volley.left = e.pellets


func find(id: int, s: int, pellet := -1) -> Bullet:
	for b in flying:
		if not b.own and b.id == id and b.s == s and b.pellet == pellet:
			return b
	return null


func step(dt: float) -> void:
	_now += dt
	if flying.is_empty() and _ends.is_empty():
		if visible:
			visible = false
			_mesh.clear_surfaces()
		return
	if dt > 0.0:
		for b in flying.duplicate():
			if b.own:
				var end := advance(b, dt)
				if end:
					combat.landed(b, end)
					drop(b, true)
			elif b.t >= b.e.flight:
				drop(b)
			elif b.stopped:
				b.t += dt
			else:
				advance(b, dt)
	_draw()


## `show`: it ends in sight; its last streak stays for two frames.
func drop(b: Bullet, show := false) -> void:
	flying.erase(b)
	if show and not b.stopped:
		_ends.append({"a": _tail(b), "b": b.p, "bright": b.e.tracer, "until": _now + LAST_LOOK})


## A line of a round that this file does not move (guns of a BTR): for one picture, or for `seconds`. `heavy` = how wide the light of a tracer is.
func streak(a: Vector3, b: Vector3, bright: bool, seconds := 0.0, heavy := 1.0) -> void:
	_ends.append({"a": a, "b": b, "bright": bright, "heavy": heavy, "until": _now + seconds, "new": true})


func clear() -> void:
	flying.clear()
	_ends.clear()


func _tail(b: Bullet) -> Vector3:
	if b.from != NO_POINT:
		var a := b.from
		b.from = NO_POINT
		return a
	return b.p - b.v.normalized() * minf(TRACER_STREAK if b.e.tracer else STREAK, b.flown - b.leg)


func _draw() -> void:
	_mesh.clear_surfaces()
	visible = true
	_ends = _ends.filter(func(e: Dictionary) -> bool: return e.until > _now or e.get("new", false))
	var lines := _ends.duplicate()
	for e in _ends:
		e.erase("new")
	for b in flying:
		if not b.stopped:
			lines.append({"a": _tail(b), "b": b.p, "bright": b.e.tracer})
	if lines.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for line: Dictionary in lines:
		if line.bright:
			combat.fx_call(&"tracer", [line.a, line.b, 0xff6a30, line.get("heavy", 1.0)])
		_mesh.surface_set_color(Color.TRANSPARENT if line.bright else Color.WHITE)
		_mesh.surface_add_vertex(line.a)
		_mesh.surface_add_vertex(line.b)
	_mesh.surface_end()


## Moves a bullet for `dt`. An own one breaks the glass on the step at once; the answer is not empty when it ends here:
## {hit (of ShotTrace.reach or {}), target (of ShotTrace.living or {}), car ({c, part} or {}), from, way}.
func advance(b: Bullet, dt: float) -> Dictionary:
	var from := b.p
	Ballistics.step_bullet(b, b.k, dt)
	b.t += dt
	var way := b.p - from
	var length := way.length()
	way = way / length if length > 0.0 else Vector3.FORWARD
	var over := b.t >= b.e.flight
	if b.flown + length >= b.e.range:
		length = maxf(0.0, b.e.range - b.flown)
		b.p = from + way * length
		over = true
	if not b.own:
		var wall := trace.reach(from, way, length)
		if wall:
			b.p = wall.position
			length = wall.dist
			over = true
		b.stopped = over
		_pass_ear(b, from, way, length)
		b.flown += length
		return {}

	var hit := trace.reach(from, way, length, false)
	var near: float = hit.dist if hit else length
	var target := trace.living(from, from + way * near, b.skip, -1, b.poses)
	if target:
		near = target.dist
	var parts := trace.car_parts(from, way, near, b.skip)
	var last: Dictionary = parts[-1] if parts and parts[-1].kind != "pane" else {}
	var stops := not target.is_empty() or not hit.is_empty()
	if b.ricochets:          # the own bullet is heard after a ricochet only
		_pass_ear(b, from, way, near)
	combat.break_on_way(b, from, from + way * (last.dist if last else near), way)
	for part: Dictionary in parts:
		if part.kind == "pane":
			var key: int = part.car * 8 + part.pane
			if b.broken.cg.size() < MAX_PANES and not key in b.broken.cg:
				b.broken.cg.append(key)
			world_module(&"vehicles").break_pane(part.car, part.pane, part.position, way)
	if last:
		return _through_car(b, last, from, way)
	if stops:
		b.p = from + way * near
		b.flown += near
		if target.is_empty() and hit.work >= 0 and _through_sand(b, way, hit):
			b.from = from
			return {}
		# a player never deflects a bullet
		if target.is_empty() and b.pellet < 0 and glance(b, way, hit):
			b.from = from
			return {}
		return {"hit": hit, "target": target, "car": {}, "from": from, "way": way}
	b.flown += length
	return {"hit": {}, "target": {}, "car": {}, "from": from, "way": way} if over else {}


func world_module(title: StringName) -> Node:
	return combat.world.module(title)


## A panel lets the bullet through, slower; a wheel, the engine, the tank and armour stop it.
func _through_car(b: Bullet, part: Dictionary, from: Vector3, way: Vector3) -> Dictionary:
	b.flown += part.dist
	if part.get("armour", false) and part.kind == "body":
		combat.sound(&"armor_hit", [part.position])
		if b.pellet < 0 and glance(b, way, {"position": part.position, "normal": part.normal, "surface": "metal", "node": part.get("node")}):
			b.from = from
			return {}
		combat.fx_call(&"sparks", [part.position, way.bounce(part.normal), 8, [4.0, 12.0], 0.022])
	combat.fx_call(&"impact", [part.position, part.normal, "metal", b.w, way, part.get("node")])
	if not part.get("armour", false) and combat.heard(b):
		combat.sound(&"impact", ["metal", part.position])
	var speed := b.v.length() * b.e.keep
	if b.pellet < 0 and not part.get("armour", false) and part.kind == "body" and part.part == 0 and b.broken.cp.size() < MAX_PANELS and speed >= Ballistics.MIN_RICOCHET_SPEED:
		b.broken.cp.append(part.car)
		# the body is closed: a panel has an outer and an inner wall, the bullet goes on behind both
		b.p = part.position + way * 0.02
		for other: Dictionary in trace.car_parts(part.position + way * 0.005, way, 0.25, b.skip):
			if other.car == part.car and other.kind == "body":
				b.p = other.position + way * 0.02
				break
		b.v *= b.e.keep
		b.from = from
		return {}
	b.p = part.position
	return {"hit": {}, "target": {}, "car": {"c": part.car, "part": part.part}, "from": from, "way": way}


## The sacks of a wall: a round that goes deep enough into sand flies on behind them, slower.
func _through_sand(b: Bullet, way: Vector3, hit: Dictionary) -> bool:
	var works := world_module(&"works")
	var out: Dictionary = works.shot(hit.work, hit.position, way, b.sand, b.broken.b)
	if out.is_empty():
		return false
	combat.fx_call(&"impact", [hit.position, hit.normal, "sandbag", b.w, way])
	combat.fx_call(&"sand_out", [out.at, way])
	combat.sound(&"impact", ["sandbag", hit.position])
	b.sand = out.sand
	b.p = out.at + way * 0.02
	b.v *= WorksLayout.KEEPS
	return true


## It glances off the surface `hit` and flies on, and the server gets `rico`; false = it stops there.
func glance(b: Bullet, way: Vector3, hit: Dictionary) -> bool:
	var speed := b.v.length()
	if b.ricochets >= Ballistics.MAX_RICOCHETS or speed < Ballistics.MIN_RICOCHET_SPEED:
		return false
	var out := Ballistics.ricochet(way, hit.normal, hit.surface, randf)
	if out.is_empty():
		return false
	turn(b, hit.position + hit.normal * 0.01, out.way * speed * out.keep)
	combat.tell({"t": "rico", "s": b.s, "p": Combat.point(b.p), "d": Combat.unit(out.way), "n": Combat.unit(hit.normal), "v": roundi(speed * out.keep)})
	combat.ricochet_seen(b.p, hit.normal, hit.surface, out.way, hit.get("node"))
	return true


## A new leg from `at` with the velocity `v`; the bullet tumbles.
func turn(b: Bullet, at: Vector3, v: Vector3) -> void:
	b.ricochets += 1
	b.poses = []
	b.p = at
	b.v = v
	b.k *= Ballistics.RICOCHET_DRAG
	b.start = at
	b.leg = b.flown
	b.heard = false
	b.stopped = false


## The step passes the ears: the crack and the whiz, once for each leg.
func _pass_ear(b: Bullet, from: Vector3, way: Vector3, length: float) -> void:
	if b.heard or (combat.view.origin - from).dot(way) > length:
		return
	b.heard = true
	combat.sound(&"flyby", [from, way, length, b.v.length(), b.start, 1.0 if b.ricochets else 8.0])
