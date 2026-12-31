class_name SquadOrders
extends RefCounted
## Orders for a squad with one key (#136): what the player looks at decides which one, and a hint names it before. The server decides.

const NEAR := 25.0                 ## m to a person of the squad who stands
const EYE := 70.0                  ## m
const LOOK := 100                  ## ms between two looks
const WATCH_S := 4000              ## ms: a hint goes after this time in calm, and always that of the order for all other places
const WATCHES := 15000             ## ms that they watch a side, as the server
const MARK_S := 1000               ## ms of the mark over a target
const FEED := 60.0                 ## m
const ROW := -2.6                  ## m from the crate: the second row stands behind this line …
const FRONT := Vector2(-10.0, -5.6)        ## … and the front between these two
const WIDE := 9.0
const BACK := 12.0
const ICONS: Dictionary[String, String] = {"shoot": "aim", "repair": "wall", "back": "down", "front": "up", "watch": "eye"}

var now := {}                      ## the order that the key gives here: {s, k, z, b, name}, {} = none
var runs: Dictionary[String, Dictionary] = {}      ## sector -> the last `forder`
var mark := Vector3.INF            ## over the target of an order
var mark_z := 0
var mark_until := 0

var _world: World
var _squads: Squads
var _next := 0
var _wait_until := 0
var _watch_from := 0
var _given: Dictionary[String, int] = {}      ## sector -> ms of the last `forder`


func _init(world: World, squads: Squads) -> void:
	_world = world
	_squads = squads


func clear() -> void:
	now = {}
	runs.clear()
	_given.clear()
	mark_until = 0
	_wait_until = 0


func take(ev: Dictionary) -> void:
	if ev.t != "forder":
		return
	runs[ev.s] = ev
	_given[ev.s] = Time.get_ticks_msec()
	var point: Squads.Point = Squads.points.get(ev.s)
	if point == null or point.crate.distance_to(_world.player.position) > FEED:
		return
	mark_until = Time.get_ticks_msec() + MARK_S
	mark = Vector3.INF
	mark_z = int(ev.z) if ev.get("z") != null else 0
	var name := ""
	if ev.k == "shoot":
		var z := _zombie(mark_z)
		name = I18n.text(z.title_key()) if z else ""
	elif ev.k == "repair":
		var works := _world.module(&"works")
		var p: Object = works.pieces.get(int(ev.b)) if works and ev.get("b") != null else null
		mark = p.place + Vector3(0, float(works.kind_of(p).height) + 0.3, 0) if p else Vector3.INF
	var players := _world.module(&"players")
	var hud := _world.module(&"hud")
	if hud:
		hud.feed([players.name_of(int(ev.by)) if players else "", StringName(ICONS.get(ev.k, "people")), words(ev.k, name)])


## The riflemen of this sector look where a player told them to.
func watches(sec: String) -> bool:
	return runs.has(sec) and runs[sec].k == "watch" and Time.get_ticks_msec() - _given[sec] < WATCHES


static func words(k: String, name := "") -> String:
	return I18n.text("squad.order.%s" % k, {"z": name}) if k in ICONS else k


## The mark over the target for a moment, INF = none.
func marked() -> Vector3:
	if Time.get_ticks_msec() > mark_until:
		return Vector3.INF
	var z := _zombie(mark_z)
	return z.draw + Vector3(0, z.height() + 0.35, 0) if z else mark


func _zombie(id: int) -> Zombie:
	var zombies := _world.module(&"zombies")
	return zombies.all.get(id) if zombies and id else null


## The squad that hears the player: {sector, its people who stand}.
func _hears() -> String:
	var best := ""
	var least := NEAR
	for sec in _squads.stores:
		for n in _squads.of(sec):
			var d := n.position.distance_to(_world.player.position)
			if n.state != "down" and d < least:
				least = d
				best = sec
	return best


## What the player looks at, as an order.
func look() -> Dictionary:
	var player := _world.player
	if not player.can_act() or not player.on_foot() or not player.blind.is_empty():
		return {}
	var works := _world.module(&"works")
	var builder: WorksBuilder = works.get("builder") if works else null
	if builder and (builder.mode != WorksBuilder.OFF or builder.work_id):      # his eyes and hands are at his own wall
		return {}
	var sec := _hears()
	if sec.is_empty():
		return {}
	var from := player.camera.global_position
	var to := from - player.camera.global_basis.z * EYE
	var hit := _world.ray(from, to)
	var zombies := _world.module(&"zombies")
	if zombies:
		var body: Dictionary = zombies.hit(from, hit.position if hit else to)
		if body:
			return {"s": sec, "k": "shoot", "z": body.id, "name": I18n.text(_zombie(body.id).title_key())}
	if hit:
		var point := Squads.points[sec]
		var at: Vector3 = Basis(Vector3.UP, point.yaw).inverse() * (hit.position - point.crate)
		var own: Vector3 = Basis(Vector3.UP, point.yaw).inverse() * (player.position - point.crate)
		var people := _squads.of(sec)
		var back := people.any(func(n: Survivor) -> bool: return n.post >= Survivor.INNER)
		var here := absf(at.x) < WIDE
		var front := here and at.z > FRONT.x and at.z < FRONT.y and own.z > at.z
		if back and front:
			return {"s": sec, "k": "front"}
		var torn := _torn(hit)
		if torn:
			return {"s": sec, "k": "repair", "b": torn}
		if here and at.z > ROW and at.z < BACK and not (back and runs.get(sec, {}).get("k") == "back"):
			return {"s": sec, "k": "back"}
	return {"s": sec, "k": "watch"}


## The piece of the squads on the view that misses sacks, 0 = none.
func _torn(hit: Dictionary) -> int:
	var works := _world.module(&"works")
	if works == null:
		return 0
	var id: int = hit.collider.get_meta("work", 0) if hit.collider else 0
	if id == 0:
		id = works.piece_at(hit.position)      # a heap has no body
	var p: Object = works.pieces.get(id)
	return id if p and p.own == 2 and p.health < float(works.kind_of(p).sacks) * float(works.walls.sack.health) - 1.0 else 0


func press() -> void:
	now = look()
	_next = 0
	if now.is_empty() or Time.get_ticks_msec() < _wait_until:
		return
	var ev := {"t": "forder", "s": now.s, "k": now.k}
	for key: String in ["z", "b"]:
		if now.has(key):
			ev[key] = now[key]
	_squads.say(ev)
	_wait_until = Time.get_ticks_msec() + int(float(Squads.data.order_s) * 1000.0)
	var audio := _world.module(&"audio")
	if audio:
		audio.play("ui_click")


func _is_calm(sec: String) -> bool:
	return _squads.of(sec).all(func(n: Survivor) -> bool: return n.state != "shoot")


## The hint of this frame.
func step() -> void:
	var t := Time.get_ticks_msec()
	if t >= _next:
		_next = t + LOOK
		var was: String = now.get("k", "")
		now = look()
		if now.get("k", "") != was:
			_watch_from = t
	if now.is_empty() or t - _watch_from > WATCH_S and (now.k == "watch" or _is_calm(now.s)):
		return
	var hud := _world.module(&"hud")
	if hud and hud.has_method("offer"):
		hud.offer(&"squad_order", ICONS[now.k], "dim" if t < _wait_until else "", words(now.k, now.get("name", "")))
