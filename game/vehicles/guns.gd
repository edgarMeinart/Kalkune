class_name VehicleGuns
extends Node3D
## The guns of the BTR for its operator (btrGuns.js): the aim, the shots, the belts, their bullets and effects.
##
## The camera gives the line of sight: its first obstacle is the aim point. The turret turns to it at its own speed; a shot goes
## to the point of the line of the barrels at the distance of the aim point, with the drop of the bullet taken out. So the mark
## of the barrels (`mark`) shows where the shots go now, the middle of the picture where they will go.

const FAR := 1500.0                       ## m of the line of sight
const NEAREST := 12.0
const TRACER := 3                         ## each 3rd round is a tracer
const FIRST := 100                        ## the number of the KPVT on the server; 101 = PKT
const G := 9.81
const STEP := 0.002
const LINE: Array[float] = [2.5, 6.0]     ## m of the streak of a round, of a tracer
const LAST_LINE := 0.03                   ## s: the last streak of a round that hit something near
const WATER := 0.1                        ## m over the end of a round: a splash, not the sound of the bottom
## The surfaces that a bullet can glance off: the largest graze (deg), the part of the speed that stays at a graze of 0.
const RICOCHET: Dictionary[String, Vector2] = {"metal": Vector2(30, 0.8), "tile": Vector2(22, 0.7), "asphalt": Vector2(20, 0.65), "plaster": Vector2(18, 0.6), "brick": Vector2(16, 0.55),
	"soft": Vector2(12, 0.5), "grass": Vector2(10, 0.4), "wood": Vector2(8, 0.45)}
const MAX_RICOCHETS := 2
const SLOWEST := 80.0                     ## m/s: a slower bullet stops
const MAX_PANELS := 4
# the tiles of the particles (module `fx`)
const SPARK := 2
const CHIP := 4
const SHARD := 6
const SMOKE_BOOK := 17
const DUST_BOOK := 18

class Gun:
	var id: String
	var dmg: float
	var cd: float
	var mag: int
	var reload: float
	var range: float
	var v0: float
	var k: float
	var keep: float
	var spread: float
	var flight: float
	var kick: float

	func _init(row: Array) -> void:
		id = row[0]
		dmg = row[1]
		cd = row[2]
		mag = row[3]
		reload = row[4]
		range = row[5]
		v0 = row[6]
		k = row[7]
		keep = row[8]
		spread = row[9]
		flight = row[10]
		kick = row[11]

class Bullet:
	var own: bool
	var s: int
	var id: int
	var gun: int
	var skip: int                         ## its vehicle
	var p: Vector3
	var v: Vector3
	var k: float
	var t := 0.0
	var flown := 0.0
	var leg := 0.0
	var start: Vector3
	var ricochets := 0
	var heard := false
	var stopped := false
	var poses: Array[Dictionary] = []     ## the zombies near its line when it left (weapons/shots.gd)
	var broken := {"g": [], "l": [], "m": [], "th": [], "tr": [], "cp": [], "cg": [], "b": []}
	var sand := -1.0                      ## cm: so deep it still goes into sand, −1 = it met none yet
	var town := {"g": [], "l": []}

static var GUNS: Array[Gun] = [
	Gun.new(["kpvt", 200.0, 0.11, 50, 7.0, 2000.0, 1000.0, 0.0004, 0.85, 0.0009, 3.5, 1.0]),
	Gun.new(["pkt", 34.0, 0.08, 250, 6.0, 1000.0, 850.0, 0.0007, 0.8, 0.0013, 2.2, 0.25])]

var vehicles: Node
var gun := 0                              ## 0 = KPVT, 1 = PKT
var distance := 300.0                     ## m to the aim point
var mark := {"x": 0.0, "y": 0.0, "on": false, "blocked": false}      ## −1..1 of the picture
var since_use := INF                      ## s after the last shot, aim or change of the gun
var flying: Array[Bullet] = []

var _down := false
var _dry := false
var _last: Array[float] = [-INF, -INF]
var _shake := 0.0
var _seq := 1 << 24                       ## the numbers of the bullets of the module `weapons` are below it
var _drops: Dictionary[int, float] = {}
var weight: GunWeight                     ## what a round of the heavy gun does to its hull, the view and the ears
var _trace: ShotTrace


func _init(module: Node) -> void:
	vehicles = module
	name = "guns"
	_trace = ShotTrace.new(module.world)
	weight = GunWeight.new(module.world)


## The BTR whose guns the own player works, or null.
func mine() -> Vehicle:
	return vehicles.seats.v if vehicles.seats.works() else null


## The picture jumps with each shot (m).
func shake() -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * 0.035 * _shake * _shake * Options.opts.shake / 100.0


func trigger(on: bool) -> void:
	_down = on and mine() != null
	_dry = false


func next() -> void:
	if mine():
		gun = 1 - gun
		since_use = 0.0
		_dry = false
		vehicles.sound("switch")


func reload() -> void:
	if mine():
		_change(mine(), gun)


## The belts for the HUD: the rounds and the part of a running change (or null) of each gun.
func belts(v: Vehicle) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in 2:
		out.append({"n": maxi(0, v.arms[k]), "max": GUNS[k].mag, "part": clampf(1.0 - (v.arms_end[k] - vehicles.clock()) / GUNS[k].reload, 0.0, 1.0) if v.arms_end[k] > 0.0 else null})
	return out


# m to the first obstacle or player
func _reach(from: Vector3, way: Vector3, far: float, skip: int) -> float:
	var hit := _surface(from, way, far, skip)
	if hit:
		far = hit.dist
	var body := _trace.living(from, from + way * far, skip)
	return body.dist if body else far


## The line of sight of this frame: finds the aim point; returns where the guns must point (yaw, pitch in the world).
func aim(v: Vehicle, from: Vector3, way: Vector3) -> Vector2:
	var to := from + way * maxf(NEAREST, _reach(from, way, FAR, v.c)) - v.turret_point(v.kind.guns_at, false)
	distance = maxf(NEAREST, to.length())
	return Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


## The angle (rad) of the barrel over the line to a point `dist` m away.
func lift(k: int, dist: float) -> float:
	var at := clampi(roundi(dist / 20.0) * 20, 20, mini(1600, int(GUNS[k].range)))
	var key := at * 2 + k
	if not _drops.has(key):
		var lo := 0.0
		var hi := 0.02
		for i in 40:
			var mid := (lo + hi) / 2.0
			if _height_at(GUNS[k], mid, at) < 0.0:
				lo = mid
			else:
				hi = mid
		_drops[key] = (lo + hi) / 2.0
	return _drops[key]


static func _height_at(g: Gun, a: float, x: float) -> float:
	var px := 0.0
	var py := 0.0
	var vx := g.v0 * cos(a)
	var vy := g.v0 * sin(a)
	var h := 0.01                             # a coarse step: 2 cm of height at 1 km
	for i in 400:
		var ox := px
		var oy := py
		var f := 1.0 / (1.0 + g.k * sqrt(vx * vx + vy * vy) * h)
		vx *= f
		vy = vy * f - G * h
		px += vx * h
		py += vy * h
		if px >= x:
			return oy + (py - oy) * (x - ox) / (px - ox)
	return -INF


func _fire(v: Vehicle, now: float) -> void:
	var g := GUNS[gun]
	_last[gun] = Time.get_ticks_usec() / 1e6
	v.arms[gun] -= 1
	var muzzle := v.turret_point(v.kind.muzzles[gun], true)
	var line := v.gun_way()
	var from := v.turret_point(v.kind.guns_at, false)
	var to := from + line * distance
	var start := muzzle
	if vehicles.world.ray(from, muzzle):          # a wall between the turret and the muzzle: the barrel is in it
		start = from
	var way := (to - start).normalized()
	var side := way.cross(Vector3.UP).normalized()
	way = way.rotated(side, lift(gun, distance))
	var r := g.spread * sqrt(randf())
	var a := randf() * TAU
	way = (way + side * r * cos(a) + Vector3.UP * r * sin(a)).normalized()
	_seq += 1
	_add(true, _seq, vehicles.me, gun, start, way, v.c)
	_tell({"t": "fire", "w": FIRST + gun, "o": _point(start), "d": _unit(way), "s": _seq})
	_flame(v, gun, muzzle, line)
	_audio(&"shot", [FIRST + gun, null])
	_shake = minf(1.0, _shake + g.kick * 0.5)
	if v.arms[gun] <= 0:
		_change(v, gun)


func _change(v: Vehicle, k: int) -> void:
	if v.arms_end[k] > 0.0 or v.arms[k] >= GUNS[k].mag:
		return
	if not vehicles.offline:                      # the server answers with `carms`
		_tell({"t": "reload", "w": FIRST + k})
		return
	v.arms_end[k] = vehicles.clock() + GUNS[k].reload
	_audio(&"belt_change", [GUNS[k].id, null, GUNS[k].reload])


## `vguns` of `welcome`: the numbers with which the server checks the rounds, the times and the belts.
func on_rules(list: Array) -> void:
	for k in mini(list.size(), GUNS.size()):
		for key: String in ["dmg", "cd", "mag", "reload", "range"]:
			GUNS[k].set(key, list[k][key])


## `carms` of the server: the rounds, the seconds to the end of each belt change.
func on_belts(ev: Dictionary) -> void:
	var v: Vehicle = vehicles.list[int(ev.c)]
	for k in 2:
		v.arms[k] = int(ev.ammo[k])
		var left := float(ev.left[k])
		v.arms_end[k] = vehicles.clock() + left if left > 0.0 else 0.0
		if left > 0.8 * GUNS[k].reload:
			_audio(&"belt_change", [GUNS[k].id, null if vehicles.me in v.seats else v.position, left])


func _process(dt: float) -> void:
	_move(dt)


## After the vehicles have their pose of this frame.
func update(dt: float) -> void:
	var now: float = vehicles.clock()
	_shake *= exp(-dt / 0.09)
	weight.step(dt, vehicles.seats.player.camera if mine() else null)
	for v: Vehicle in vehicles.list:
		for k in v.arms.size():
			if vehicles.offline and v.arms_end[k] > 0.0 and now >= v.arms_end[k]:
				v.arms[k] = GUNS[k].mag
				v.arms_end[k] = 0.0
	mark.on = false
	since_use += dt
	var v := mine()
	if v == null:
		_down = false
		return
	var seats: VehicleSeats = vehicles.seats
	var ready := seats.player.active and not seats.wheel.open and not seats.boarding() and seats._alive()
	_down = _down and ready
	if seats.view == "drone":                 # nothing there shows where the guns point
		if _down:
			_down = false
			var hud: Node = vehicles.world.module(&"hud")
			if hud:
				hud.note([{"icon": "cam"}, {"icon": "fire", "cls": "ban"}], I18n.text("car.droneFire"))
		return
	if _down and v.gun_broken:
		_down = false
		var hud: Node = vehicles.world.module(&"hud")
		if hud:
			hud.note([{"icon": "kpvt", "cls": "bad ban"}], I18n.text("btr.gunBroken"))
	if _down or seats.aim_held:
		since_use = 0.0
	if _down and v.arms_end[gun] == 0.0 and Time.get_ticks_usec() / 1e6 - _last[gun] >= GUNS[gun].cd:      # the clock of the computer, as weapons.gd
		if v.arms[gun] > 0:
			_fire(v, now)
		elif not _dry:
			_dry = true
			_audio(&"dry_gun", [GUNS[gun].id])
			_change(v, gun)
	# where the shots go now, on the screen
	var from := v.turret_point(v.kind.guns_at, false)
	var way := v.gun_way()
	var free := _reach(from, way, distance, v.c)
	var blocked := free < distance - 2.5 and free < 0.92 * distance
	var at := from + way * (free if blocked else distance)
	var camera := seats.player.camera
	if not camera.is_position_behind(at):
		var p := camera.unproject_position(at) / get_viewport().get_visible_rect().size * 2.0 - Vector2.ONE
		mark = {"x": p.x, "y": -p.y, "on": absf(p.x) < 1.2 and absf(p.y) < 1.2, "blocked": blocked}


# ---------------------------------------------------------------- the bullets

func _add(own: bool, s: int, id: int, k: int, from: Vector3, way: Vector3, skip: int) -> Bullet:
	var b := Bullet.new()
	b.own = own
	b.s = s
	b.id = id
	b.gun = k
	b.skip = skip
	b.p = from
	b.start = from
	b.v = way.normalized() * GUNS[k].v0
	b.k = GUNS[k].k
	if own:
		b.poses = _trace.seen(from, b.v.normalized())
	flying.append(b)
	return b


## A shot of another crew.
func on_shot(ev: Dictionary) -> void:
	var k := int(ev.w) - FIRST
	if k < 0 or k > 1:
		return
	var from := VehicleKind.vec(ev.o)
	var way := VehicleKind.vec(ev.d)
	var players: Node = vehicles.world.module(&"players")
	var who: Object = players.get_player(int(ev.id)) if players else null
	var c: int = who.seat.get("c", -1) if who else -1
	if vehicles.has_vehicle(c) and vehicles.kind(c) == 1:
		var v: Vehicle = vehicles.list[c]
		v.arms[k] = maxi(0, v.arms[k] - 1)
		_flame(v, k, from, way)
	_audio(&"shot", [int(ev.w), from])
	_add(false, int(ev.s), int(ev.id), k, from, way, c)


func _find(id: int, s: int) -> Bullet:
	for b in flying:
		if not b.own and b.id == id and b.s == s:
			return b
	return null


## The end of a bullet of another crew.
func on_land(ev: Dictionary) -> void:
	var k := int(ev.w) - FIRST
	if k < 0 or k >= GUNS.size():
		return
	flying.erase(_find(int(ev.id), int(ev.s)))
	var from := VehicleKind.vec(ev.o)
	var at := VehicleKind.vec(ev.p)
	var way := from.direction_to(at)
	var glass: Node = vehicles.world.module(&"glass")
	if glass and ev.get("g", []):
		var on_way: Array = glass.shot(from, at + way * 0.5)
		for i: float in ev.g:
			var k_pane := on_way.find_custom(func(p: Dictionary) -> bool: return p.index == int(i))
			var place: Variant = on_way[k_pane].position if k_pane >= 0 else null
			glass.break_pane(int(i), place, way, 1.0, from)
			_glass(place if place != null else at)
	var lamps: Node = vehicles.world.module(&"lamps")
	if lamps and lamps.has_method("break_list"):
		lamps.break_list({"l": ev.get("l", []), "m": ev.get("m", [])}, way)
	var id := int(ev.get("hit", 0))
	if id:
		if id != vehicles.me:
			_wound({"id": id, "part": "", "position": at}, way, k)
		return
	var hit := _surface(at - way * minf(1.0, from.distance_to(at)), way, 1.05, -1)
	if hit and hit.position.distance_to(at) > 0.15:
		hit = {}
	_strike(hit, way, k, _splash(from, at, way))


func on_rico(ev: Dictionary) -> void:
	var b := _find(int(ev.id), int(ev.s))
	if b == null:
		return
	var n := VehicleKind.vec(ev.n)
	_turn(b, VehicleKind.vec(ev.p) + n * 0.02, VehicleKind.vec(ev.d).normalized() * float(ev.v))
	var hit := _surface(b.p + n * 0.1, -n, 0.3, -1)
	_spark(b.p, n, hit.get("surface", "plaster"), b.v.normalized())


func _turn(b: Bullet, at: Vector3, v: Vector3) -> void:
	b.ricochets += 1
	b.poses = []
	b.p = at
	b.v = v
	b.k *= 3.0                                # it tumbles
	b.start = at
	b.leg = b.flown
	b.heard = false
	b.stopped = false


# the first wall, door or vehicle: {position, normal, surface, dist, node}. The wire of a fence lets a shot through.
func _surface(from: Vector3, way: Vector3, length: float, skip: int) -> Dictionary:
	var hit := _trace.reach(from, way, length, false)
	var cars: Array = vehicles.ray(from, way, hit.dist if hit else length, skip)
	if cars and cars[-1].kind != "pane":
		hit = cars[-1]
		hit.surface = "metal"
	return hit


func _move(dt: float) -> void:
	for b: Bullet in flying.duplicate():
		if b.stopped:
			b.t += dt
			if b.t >= GUNS[b.gun].flight:
				flying.erase(b)
			continue
		var from := b.p
		var left := dt
		while left > 1e-9:
			var h := minf(STEP, left)
			left -= h
			b.v *= 1.0 / (1.0 + b.k * b.v.length() * h)
			b.v.y -= G * h
			b.p += b.v * h
		b.t += dt
		var way := b.p - from
		var length := way.length()
		way = way / length if length > 0.0 else Vector3.FORWARD
		var over := b.t >= GUNS[b.gun].flight or b.flown + length >= GUNS[b.gun].range
		if (not b.own or b.ricochets) and not b.heard and length > 0.0:
			var ears := get_viewport().get_camera_3d().global_position
			if (ears - from).dot(way) <= length:
				b.heard = true
				_audio(&"flyby", [from, way, length, b.v.length(), b.start, 1.0 if b.ricochets else 8.0])
		if b.own:
			over = _advance(b, from, way, length, over)
			if over:
				_line(b, LAST_LINE)
				flying.erase(b)
				continue
		else:
			var wall := _surface(from, way, length, b.skip)
			b.stopped = over or not wall.is_empty()
			if wall:
				length = wall.dist
				b.p = wall.position
			b.flown += length
		_line(b)
		if b.s % TRACER == 0:
			_glow(b)


## One step of an own bullet; true = it ends here.
func _advance(b: Bullet, from: Vector3, way: Vector3, length: float, over: bool) -> bool:
	var hit := _trace.reach(from, way, length, false)
	var near: float = hit.dist if hit else length
	var target := _trace.living(from, from + way * near, b.skip, -1, b.poses)
	if target:
		near = target.dist
	var cars: Array = vehicles.ray(from, way, near, b.skip)
	var last: Dictionary = cars[-1] if cars and cars[-1].kind != "pane" else {}
	_break_on_way(b, from, from + way * (last.dist if last else near), way)
	for part: Dictionary in cars:
		if part.kind == "pane":
			var key: int = part.car * 8 + part.pane
			if b.broken.cg.size() < 8 and not key in b.broken.cg:
				b.broken.cg.append(key)
			vehicles.break_pane(part.car, part.pane, part.position, way)
			_audio(&"impact", ["glass", part.position])
	if last:
		b.flown += last.dist
		last.surface = "metal"
		if last.armour and last.kind == "body":      # no round goes through the armour: it glances off or stops
			if _glance(b, way, last):
				_audio(&"armor_hit", [last.position])
				return false
			if b.gun == 0:                        # `_strike` rings for the other gun
				_audio(&"armor_hit", [last.position])
			_sparks(last.position, way.bounce(last.normal), 8, [4, 12], 0.022)
		_strike(last, way, b.gun)
		var speed := b.v.length() * GUNS[b.gun].keep
		if not last.armour and last.kind == "body" and last.part == 0 and b.broken.cp.size() < MAX_PANELS and speed >= SLOWEST:
			b.broken.cp.append(last.car)
			# the shell is closed: a panel has an outer and an inner wall, the bullet goes on behind both
			b.p = last.position + way * 0.02
			for other: Dictionary in vehicles.ray(last.position + way * 0.005, way, 0.25, b.skip):
				if other.car == last.car and other.kind == "body":
					b.p = other.position + way * 0.02
			b.v *= GUNS[b.gun].keep
			return false
		b.p = last.position
		_land(b, {}, {"car": last.car, "part": last.part}, way)
		return true
	if hit or target:
		b.p = from + way * near
		b.flown += near
		if target.is_empty():
			if hit.work >= 0 and _through_sand(b, way, hit):
				return false
			if _glance(b, way, hit):
				return false
			_strike(hit, way, b.gun, _splash(from, b.p, way))
			_wear(b, hit.thing)
		_land(b, target, {}, way)
		return true
	b.flown += length
	if over:
		_splash(from, b.p, way)
		_land(b, {}, {}, way)
	return over


## The sacks of a wall: the heavy gun goes through a whole piece.
func _through_sand(b: Bullet, way: Vector3, hit: Dictionary) -> bool:
	var works: Node = vehicles.world.module(&"works")
	if b.sand < 0.0:
		b.sand = works.walls.get("vehicle_sand", WorksLayout.WALLS.vehicle_sand)[b.gun]
	var out: Dictionary = works.shot(hit.work, hit.position, way, b.sand, b.broken.b)
	if out.is_empty():
		return false
	_strike(hit, way, b.gun)
	var fx: Node = vehicles.world.module(&"fx")
	if fx:
		fx.sand_out(out.at, way)
	b.sand = out.sand
	b.p = out.at + way * 0.02
	b.v *= WorksLayout.KEEPS
	return true


## A fence, a post or a sign that stopped the round takes its damage.
func _wear(b: Bullet, thing: int) -> void:
	if thing < 0:
		return
	var strength: float = vehicles.world.module(&"territory").thing_strength(thing)
	if strength > 0.0 and not b.broken.th.any(func(x: Array) -> bool: return int(x[0]) == thing):
		b.broken.th.append([thing, strength])


func _break_on_way(b: Bullet, from: Vector3, to: Vector3, way: Vector3) -> void:
	var world: World = vehicles.world
	var glass := world.module(&"glass")
	if glass:
		for pane: Dictionary in glass.shot(from, to):
			if b.broken.g.size() < 8:
				glass.break_pane(pane.index, pane.position, way, 1.0, from)
				_glass(pane.position)
				b.broken.g.append(pane.index)
	var lamps := world.module(&"lamps")
	if lamps and lamps.has_method("shot"):
		var out: Dictionary = lamps.shot(from, to)
		b.broken.l = (b.broken.l + out.l).slice(0, 4)
		b.broken.m = (b.broken.m + out.m).slice(0, 2)
	var territory := world.module(&"territory")
	if territory and territory.has_method("shot"):
		var out: Dictionary = territory.shot(from, to, GUNS[b.gun].dmg)
		b.broken.th.append_array(out.get("th", []))
		b.town.g.append_array(out.get("g", []))
		b.town.l.append_array(out.get("l", []))
	var plants := world.module(&"plants")
	if plants and plants.has_method("shot"):
		b.broken.tr.append_array(plants.shot(from, to, GUNS[b.gun].dmg).get("tr", []))


## It glances off a flat hit and flies on.
func _glance(b: Bullet, way: Vector3, hit: Dictionary) -> bool:
	var rule: Vector2 = RICOCHET.get(hit.surface, Vector2.ZERO)
	var speed := b.v.length()
	if b.ricochets >= MAX_RICOCHETS or speed < SLOWEST or rule == Vector2.ZERO:
		return false
	var n: Vector3 = hit.normal
	var a := asin(clampf(-way.dot(n), 0.0, 1.0))
	var most := deg_to_rad(rule.x)
	var along := way - n * way.dot(n)
	if a >= most or randf() > 1.0 - (a / most) ** 2 or along.length() < 1e-6:
		return false
	# flatter than the way in, and turned to the side
	var up := maxf(deg_to_rad(0.5), a * (0.2 + 0.5 * randf()))
	var out := along.normalized().rotated(n, randf_range(-1.0, 1.0) * (deg_to_rad(4.0) + 0.5 * a)) * cos(up) + n * sin(up)
	var keep := rule.y * (1.0 - 0.5 * a / most) * (0.9 + 0.1 * randf())
	_turn(b, hit.position + n * 0.01, out * speed * keep)
	_tell({"t": "rico", "s": b.s, "p": _point(b.p), "d": _unit(out), "n": _unit(n), "v": roundi(speed * keep)})
	_spark(b.p, n, hit.surface, out)
	return true


func _land(b: Bullet, target: Dictionary, car: Dictionary, way: Vector3) -> void:
	var ev := {"t": "land", "s": b.s, "p": _point(b.p), "hit": int(target.id) if target and not target.zombie else null, "g": b.broken.g, "l": b.broken.l, "m": b.broken.m}
	ev.merge(car)
	for key: String in ["cp", "cg", "b"]:
		if b.broken[key]:
			ev[key] = b.broken[key]
	if target and target.zombie:
		var zombies: Node = vehicles.world.module(&"zombies")
		ev.z = zombies.shot(target, way, "svd" if b.gun == 0 else "pkp") if zombies.has_method("shot") else [target.id, target.part]
	if b.broken.th:
		ev.th = b.broken.th.slice(-3)
	if b.broken.tr:
		ev.tr = b.broken.tr.slice(0, 3)
	_tell(ev)
	if b.town.g or b.town.l:
		_tell({"t": "tbreak", "g": b.town.g, "l": b.town.l})
	if target and not target.zombie:
		_wound(target, way, b.gun)


func _wound(target: Dictionary, way: Vector3, k: int) -> void:
	var players: Node = vehicles.world.module(&"players")
	if players:
		players.struck(int(target.id), target.part, target.position, way, 2 if k == 0 else 1)


func _tell(ev: Dictionary) -> void:
	vehicles._tell(ev)


static func _point(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func _unit(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


# ---------------------------------------------------------------- the look and the sound

func _audio(method: StringName, args: Array) -> void:
	var audio: Node = vehicles.world.module(&"audio")
	if audio and audio.has_method(method):
		audio.callv(method, args)


func _particles(spec: Dictionary) -> void:
	var fx: Node = vehicles.world.module(&"fx")
	if fx and fx.has_method("particles"):
		fx.particles(spec)


func _sparks(at: Vector3, way: Vector3, count: int, speed: Array, size: float) -> void:
	var fx: Node = vehicles.world.module(&"fx")
	if fx and fx.has_method("sparks"):
		fx.sparks(at, way, count, speed, size)


func _flame(v: Vehicle, k: int, at: Vector3, way: Vector3) -> void:
	var big := k == 0
	var eye := get_viewport().get_camera_3d().global_position
	var thin := 0.3 if eye.distance_squared_to(at) < 9.0 else 1.0      # the smoke does not close the sight
	var fx: Node = vehicles.world.module(&"fx")
	if fx and fx.has_method("flash_at"):
		fx.flash_at(at, way, MuzzleFlash.Shot.new(MuzzleFlash.Form.CONE if big else MuzzleFlash.Form.SLOTS, 1.9 if big else 0.55, fx.ambient().r))
	_particles({"n": 2 if big else 1, "p": at, "dir": way, "cone": 0.5, "speed": [2, 7] if big else [1, 3], "tile": SMOKE_BOOK, "color": 0xb4b0a8, "alpha": (0.3 if big else 0.14) * thin,
		"size": [0.25, 1.5] if big else [0.1, 0.6], "life": [0.5, 1.2], "drag": 3.2, "spin": 0.8})
	if big:
		_sparks(at, way, 3, [8, 22], 0.02)
	vehicles.flash(at + way * 0.4, "kpvt" if big else "pkp", [eye])
	# the empty case and its link
	var from := v.turret_point(v.kind.eject_at, true)
	var under: Dictionary = vehicles.world.ray(from, from + Vector3(0, -5, 0), Site.LAYER_WORLD)
	_particles({"n": 1, "p": from, "v": v.basis * v.kind.eject_way.rotated(Vector3.UP, v.turret_yaw) * 2.6 + v.velocity, "spread": 0.7, "tile": CHIP, "color": 0xc79a4a, "size": 0.075 if big else 0.032, "life": 2.2,
		"gravity": 1.0, "drag": 0.15, "spin": 22.0, "floor": under.position.y + 0.02 if under else -1e9, "hold": true, "size_jitter": 0.05})
	v.recoil[k] = 1.0
	if big:
		weight.shot(v, at, way, v == mine())


## The streak of a round for a frame, as those of the hand guns.
func _line(b: Bullet, seconds := 0.0) -> void:
	var weapons: Node = vehicles.world.module(&"weapons")
	if weapons and weapons.get("shots"):
		var bright := b.s % TRACER == 0
		weapons.shots.streak(b.p - b.v.normalized() * minf(LINE[int(bright)], b.flown - b.leg), b.p, bright, seconds)


func _glass(at: Vector3) -> void:
	_audio(&"impact", ["glass", at])
	_audio(&"play", ["glass_break", at])
	_audio(&"play", ["glass_shards", at, 1.0, 0.25])


## A round that ends under water: the splash where it went in. Returns the depth of its end.
func _splash(from: Vector3, at: Vector3, way: Vector3) -> float:
	var deep: float = vehicles.water_depth(at)
	if deep > WATER:
		var place := at - way * minf(from.distance_to(at), deep / maxf(0.05, -way.y))
		_audio(&"play", ["bullet_water", Vector3(place.x, at.y + deep, place.z)])
	return deep


## The light of a tracer in this frame: it does not get thinner than a pixel far away.
func _glow(b: Bullet) -> void:
	var big := b.gun == 0
	var size := maxf(0.1 if big else 0.05, 0.0028 * b.p.distance_to(get_viewport().get_camera_3d().global_position))
	var length := minf(9.0 if big else 6.0, b.flown - b.leg)
	if length < 0.5:
		return
	var way := b.v.normalized()
	_particles({"n": 1, "p": b.p - way * length / 2.0, "tile": SPARK, "color": 0xff5a30 if big else 0xff8a40, "alpha": 2.4, "size": size, "axis": way, "axis_len": maxf(1.01, length / size), "life": 0.02,
		"additive": true, "hold": true, "size_jitter": 0.0})


func _spark(at: Vector3, n: Vector3, surface: String, out: Vector3) -> void:
	var fx: Node = vehicles.world.module(&"fx")
	if fx and fx.ricochet(at, n, out, surface):
		vehicles.flash(at, "rico")
	_audio(&"ricochet", [surface, at, out])


## The mark of a bullet; the heavy one throws dust and chips. `deep` = the water over it.
func _strike(hit: Dictionary, way: Vector3, k: int, deep := 0.0) -> void:
	if hit.is_empty():
		return
	var p: Vector3 = hit.position
	var n: Vector3 = hit.normal
	var surface: String = hit.surface
	var fx: Node = vehicles.world.module(&"fx")
	if fx:
		fx.callv(&"impact", [p, n, surface, FIRST + k] + ([way, hit.get("node")] if fx.has_method("particles") else []))
	if deep > WATER:
		return
	if k == 1:
		if hit.get("armour", false):
			_audio(&"armor_hit", [p])
		else:
			_audio(&"impact", [surface, p])
		return
	var hard := surface == "metal"
	_audio(&"heavy_impact", [surface, p])
	if not hard:
		_particles({"n": 5, "p": p, "v": n * 2.6, "spread": 1.4, "tile": DUST_BOOK, "color": 0x6d5f4c if surface in ["grass", "soft"] else 0xb8a07a if surface == "sandbag" else 0xa39c90, "alpha": 0.62, "size": [0.25, 1.5], "life": [0.8, 1.9], "drag": 2.4, "spin": 0.6})
	_particles({"n": 9, "p": p, "dir": n, "cone": 0.9, "speed": [2.5, 8], "tiles": [CHIP, SHARD], "color": 0xffc070 if hard else 0xb79a6c if surface == "sandbag" else 0x6e6558, "size": 0.03, "life": 1.1, "gravity": 1.0, "drag": 0.4, "spin": 14.0,
		"hold": not hard, "size_jitter": 0.6})
	if hard or surface != "sandbag" and randf() < 0.3:
		_sparks(p, way.bounce(n), 14 if hard else 4, [6, 16], 0.03)
