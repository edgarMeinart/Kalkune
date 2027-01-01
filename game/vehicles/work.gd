class_name VehicleWork
extends RefCounted
## The hands of the players at a vehicle: back on its wheels, the gun of the BTR, the engine of a car, the hull (heaves.rs of the server, which has the clock).
## Who holds the use key works; a short press still opens the wheel of the seats.

enum Act { RIGHT, GUN, ENGINE, HULL }

const TAP_S := 0.3
const HOLD_S := 0.55                 ## the wheel of the seats is open before the work at the hull: who only gets in waits for nothing
const MENDS_TO := 0.8               ## of the full health, as the server
const REACH := 2.8                  ## m from the feet to the hull, however it lies (the server: 3.4)
const HELPS := 0.7                  ## the part of each more player, as the server
const TEXTS := ["work.right", "work.gun", "work.engine", "work.hull"]
const ICONS := ["car", "kpvt", "gauge", "car"]

var rows: Dictionary[int, Dictionary] = {}      ## vehicle -> {do, n, done, need, at}: somebody works there

var _vehicles: Node
var _c := -1                        ## the own hands are at this vehicle
var _act := Act.RIGHT
var _t := 0.0
var _sent := false


func _init(module: Node) -> void:
	_vehicles = module


## What hands can do at vehicle `c`, −1 = nothing.
func what(c: int) -> int:
	var v: Vehicle = _vehicles.list[c]
	if v.st != 0 or v.velocity.length() > 0.5:
		return -1
	if v.basis.y.y < 0.5:
		return Act.RIGHT
	if v.gun_broken or v.broken():
		return Act.GUN if v.gun_broken else Act.ENGINE
	return Act.HULL if v.hp < MENDS_TO * v.kind.hp and not _is_beaten(c) else -1


## A zombie is on it, or a Brute has it: no time for the hull.
func _is_beaten(c: int) -> bool:
	var zombies: Node = _vehicles.world.module(&"zombies")
	if zombies == null or not "riders" in zombies or zombies.riders == null:
		return false
	return zombies.riders.list.values().any(func(r: ZombiesOnCars.Rider) -> bool: return r.c == c) or zombies.heaves.list.values().any(func(h: BruteHeaves.Heave) -> bool: return h.c == c)


## The use key goes down at vehicle `c`. False = there is nothing to do.
func begin(c: int) -> bool:
	if what(c) < 0 or _vehicles.offline or _far(c) > REACH:
		return false
	_c = c
	_act = what(c) as Act
	_t = 0.0
	_sent = false
	return true


## The key goes up. The vehicle for the wheel of the seats after a short press, else −1.
func release() -> int:
	var c := _c
	_stop()
	return c if c >= 0 and _t < (HOLD_S if _act == Act.HULL else TAP_S) and _act != Act.RIGHT else -1


## m from the feet to the box of vehicle `c`.
func _far(c: int) -> float:
	var v: Vehicle = _vehicles.list[c]
	var p: Vector3 = v.transform.affine_inverse() * (_vehicles.world.player as Player).position
	var h := v.kind.half
	return p.distance_to(p.clamp(Vector3(-h.x, 0, v.kind.box_z - h.z), Vector3(h.x, v.kind.high, v.kind.box_z + h.z)))


## The key opens the wheel of the seats at once, and the work begins when he holds it.
func waits_for_wheel() -> bool:
	return _c >= 0 and _act == Act.HULL


func working() -> bool:
	return _c >= 0 and _sent


func _stop() -> void:
	if working():
		_tell(false)
	_c = -1


func _tell(on: bool) -> void:
	var net: Node = _vehicles.world.module(&"net")
	if net:
		net.send({"t": "vhold", "c": _c, "do": _act, "on": on})


func take(ev: Dictionary) -> void:
	var c := int(ev.c)
	if int(ev.n) > 0:
		rows[c] = ev
		return
	rows.erase(c)
	if float(ev.done) >= float(ev.need):
		_vehicles.sound("heavy_hit_metal", _vehicles.list[c].position, 0.7)
	if c == _c:
		if _act == Act.HULL and float(ev.done) >= float(ev.need):
			_sent = false               # he holds the key: the next part
		else:
			_c = -1


## 0..1 of the work at vehicle `c`, −1 = nobody works there.
func part(c: int) -> float:
	if not rows.has(c):
		return -1.0
	var r := rows[c]
	var net: Node = _vehicles.world.module(&"net")
	var now: float = net.server_time() if net and net.has_method("server_time") else INF
	var since := maxf(0.0, now - float(r.at)) if is_finite(now) else 0.0
	return clampf((float(r.done) + since * (1.0 + HELPS * (int(r.n) - 1))) / float(r.need), 0.0, 1.0)


func update(dt: float) -> void:
	if _c < 0:
		return
	_t += dt
	var player: Player = _vehicles.world.player
	if not player.active or player.seat or what(_c) != _act or _far(_c) > REACH + 0.3:
		_stop()
	elif _t >= (HOLD_S if _act == Act.HULL else TAP_S) and not _sent:
		if _vehicles.seats.wheel.open:
			_vehicles.seats._close_wheel()
		_sent = true
		_tell(true)


## The hint of vehicle `c`: {parts}, or {}.
func hint(c: int) -> Dictionary:
	var act := what(c)
	if act < 0:
		return {}
	var k := part(c)
	if act == Act.ENGINE and _vehicles.list[c].fuel <= 0.0:
		var poured := part(c)
		return {"parts": [{"icon": "gauge", "cls": "bad"}, {"text": I18n.text("work.fuel")} if poured < 0.0 else "%d %%" % roundi(100.0 * poured)]}
	var icon: String = "btr" if act in [Act.RIGHT, Act.HULL] and _vehicles.list[c].kind.armour else ICONS[act]
	if act == Act.HULL and k < 0.0:      # a short press still gets him in
		return {"parts": [{"icon": icon}, {"text": I18n.text(TEXTS[act])}, "%d %%" % roundi(100.0 * _vehicles.list[c].hp / _vehicles.list[c].kind.hp)]}
	return {"parts": [{"icon": icon, "cls": "bad"}, {"text": I18n.text(TEXTS[act])}] if k < 0.0 else [{"icon": icon, "cls": "bad"}, "%d %%" % roundi(100.0 * k)]}
