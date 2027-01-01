extends Node3D
## The other players and all bodies: their places from the time line of `net`, the hits, the deaths, the own shadow, the own
## death with the flight to the respawn, the arms for the first-person view.

signal killed(by: int, id: int, w: int)
signal died(by: int, w: int, seconds: float)         ## the own player; back after `seconds`
signal revived                                       ## the own player spawns
signal hurt(by: int, damage: float, way: float)      ## the own player; `way` = the yaw toward the shooter, NAN = not known
signal grade(gray: float, flash: float)              ## the picture of the death flight; 0, 0 at its end

const RAGDOLLS := 8                 ## at most so many bodies move at the same time
const FRESH := 0.5                  ## s: a hit or a blast this long before a death pushes the body
const DROWNED := 202                ## kill.w of the server
const NOBODY: Dictionary[int, String] = {200: "car.blast", 201: "car.name"}      ## the name of what killed without a player, beside the zombies
const REST := 1.0                   ## s in the same pose: the clips have faded into each other
const FALL := 0.5                   ## s from the death to the sound of the body on the ground
const OUT_OF_HEAD := 0.5            ## m from the own dead head: nearer, the camera sees the face and the sleeves from inside
const GONE := Color("ff9a7a")       ## the mark of a body whose player left

var _saws: Dictionary[int, Dictionary] = {}      ## player -> {st, voice, title, next}: his chainsaw
var list: Dictionary[int, RemotePlayer] = {}
var bodies := Bodies.new()
var guns := Guns.new()
var looks: Array: get = _looks

var _world: World
var _net: Node
var _view := Actor.View.new()
var _shadow: Actor
var _shadow_look := -1
var _shadow_pose := []              ## what his pose followed in the last frame
var _shadow_rest := 0.0             ## s in this pose
var _own_state := Actor.State.new()
var _own_ride: Ride
var _own_seat := {}
var _arms: Arms
var _corpse: Actor                  ## the own body after the death
var _flight: DeathFlight
var _flight_t := 0.0
var _flight_camera: Camera3D
var _next := {}
var back := ComeBack.new()         ## the yard or the front
var _blast := Vector3.INF
var _blast_t := -INF
var _fallen: Array[Actor] = []
var _fov := 72.0
var _shadows := true


func setup(world: World) -> void:
	_world = world
	_fov = world.player.camera.fov
	set_process(false)
	var began := Time.get_ticks_msec()
	_net = world.module(&"net")
	await bodies.load_all(get_tree(), _net.look if _net else 0)
	await guns.load_clips(bodies.more)
	await Wounds.load_decals()
	print("players: bodies ready in %d ms, %d ms of them on the thread of the game" % [Time.get_ticks_msec() - began, bodies.load_ms])
	await _warm_up()
	set_process(true)
	if _net:
		_net.event.connect(_on_event)
		_net.snapshot.connect(_on_snapshot)
		_net.closed.connect(func(_reason: String) -> void: _clear())
		_net.mode_changed.connect(func(mode: String, _problem: String) -> void: _world.player.flies = mode == "spec")
	world.site.used.connect(func(_index: int, _angle: float) -> void: act("Use"))


## The driver compiles a shader at its first picture: both bodies stand far before the camera for some frames of the
## loading, so that the first player who comes does not stop the game.
func _warm_up() -> void:
	var eye := _world.player.camera.global_transform
	var there: Array[Actor] = []
	for look: int in [0, looks.size() - 1]:
		if not bodies.has(look):
			continue                       # the other body has the same shaders
		var a := Actor.new(_world, bodies, guns, look)
		add_child(a)
		a.position = eye * Vector3(0.5 * there.size(), 0, -40)
		a.set_armor(true)
		a.visible = true
		there.append(a)
	for i in 3:
		await get_tree().process_frame
	for a in there:
		a.queue_free()


func _looks() -> Array:
	return bodies.looks


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ---------------------------------------------------------------- for the other modules

func get_player(id: int) -> RemotePlayer:
	return list.get(id)


func name_of(id: int) -> String:
	if _net and id == _net.my_id:
		return _net.player_name
	if list.has(id):
		return list[id].name
	var turret: Turret = _turret(id)
	return turret.whose() if turret else "#%d" % id


## `kill.by` and `hurt.by` can be the number of a turret.
func _turret(id: int) -> Turret:
	var turrets := _world.module(&"turrets")
	return turrets.all.get(id) if turrets else null


func online() -> int:
	return list.size() + (1 if _net and _net.mode == "play" and _net.my_id else 0)


## The places (x, z) of all living players, for the crowds of the map.
func crowd() -> PackedVector2Array:
	var out := PackedVector2Array()
	if _net and _net.mode == "play" and _net.alive:
		out.append(Vector2(_world.player.position.x, _world.player.position.z))
	for id in list:
		if list[id].alive:
			out.append(Vector2(list[id].position.x, list[id].position.z))
	return out


## The living players on a plan; only a spectator sees them.
func plan_dots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if _net and _net.mode == "spec":
		for id in list:
			if list[id].alive:
				out.append(list[id].position)
	return out


func living() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in list:
		var p := list[id]
		if p.alive:
			out.append({"id": id, "feet": p.position, "velocity": p.velocity, "crouched": p.crouched, "prone": p.prone, "yaw": p.yaw, "pitch": p.pitch, "device": p.device, "seat": p.seat})
	return out


## The first body on the way: {id, part, position, dist} or {}. `skip_vehicle`: not the people in this vehicle.
func hit(from: Vector3, to: Vector3, skip_vehicle := -1) -> Dictionary:
	var best := {}
	var way := from.direction_to(to)
	var far := from.distance_to(to)
	for id in list:
		var p := list[id]
		if not p.alive or p.actor == null or (skip_vehicle >= 0 and p.seat.get("c", -1) == skip_vehicle):
			continue
		var h := p.actor.raycast(from, way, far)
		if h and (best.is_empty() or h.dist < best.dist):
			best = h
			best.id = id
	return best


## A standing body of a look, for a picture of it. Free it after use.
func body(look: int) -> Node3D:
	var out := Actor.new(_world, bodies, guns, look)
	out.visible = true
	return out


## The body of a person whom the server names with the number `who`: 0 .. 11 of its own list.
func folk_body(who: int) -> Node3D:
	return body(int(bodies.folk[who]) if who < bodies.folk.size() else who)


## The arms of the first-person view (Arms), one for each look; put them under the camera.
func first_person(look: int) -> Node3D:
	if _arms == null or not is_instance_valid(_arms) or _arms.look != look:
		_arms = Arms.new(bodies, look)
	return _arms


## The option of the shadows: do the others cast one?
func set_shadows(on: bool) -> void:
	_shadows = on
	for id in list:
		if list[id].actor:
			list[id].actor.set_shadows(on)


## The vest that lies in a flat.
func vest_item() -> Node3D:
	var out := MeshInstance3D.new()
	out.mesh = bodies.vest_item
	return out


func throw_data() -> Dictionary:
	return bodies.more.throw


func mods(id: int, w: int) -> Array:
	return list[id].mods_of(w) if list.has(id) else Guns.default_mods(w)


func muzzle(id: int) -> Vector3:
	var p: RemotePlayer = list.get(id)
	return p.actor.muzzle_world() if p and p.actor and p.alive else p.position + Vector3(0, 1.4, 0) if p else Vector3.INF


## Player `id` fires gun `w`: his recoil and the flame.
func fired(id: int, w: int) -> void:
	var p: RemotePlayer = list.get(id)
	if p == null or not p.alive or p.actor == null or p.actor.gun.is_empty():
		return
	p.actor.fire()
	var vehicles := _world.module(&"vehicles")
	if p.lean and p.seat and vehicles and vehicles.kind(p.seat.c) == 1:
		vehicles.port_shot(p.seat.c, false, Guns.effect(w, p.mods_of(w)).quiet)
	var fx := _world.module(&"fx")
	if fx and p.actor.visible:
		fx.muzzle(p.actor.muzzle_world(), p.actor.muzzle_way(), w, false, p.mods_of(w))


## Player `id` was hit: the wound, the blood, the flinch, the sound, and the push if he dies of it. `part` = "": the nearest.
func struck(id: int, part: String, at: Vector3, way: Vector3, w: int) -> void:
	var p: RemotePlayer = list.get(id)
	if p == null or p.actor == null or not p.actor.alive:
		return
	way = way.normalized()
	if part.is_empty():
		var h := p.actor.raycast(at - way * 1.5, way, 3.0)
		if h.is_empty():
			h = p.actor.nearest_part(at)
		part = h.part
		at = h.position
	var mark := p.actor.wound(part, at, way)
	var fx := _world.module(&"fx")
	var audio := _world.module(&"audio")
	var vest: bool = mark.kind == "vest"
	if fx:
		if vest:
			fx.armor_hit(mark.position, -way, way)
		else:
			fx.blood(mark.position, way, Arsenal.blood(w))
	if audio:
		audio.impact("armor" if vest else "flesh", mark.position)
	p.actor.hit_react(part, way, w)
	p.last_hit = {"part": part, "point": mark.position, "way": way, "w": w, "t": _now()}


## A rocket, a charge or a car exploded at `at`: it throws the bodies of those who die of it.
func blasted(at: Vector3) -> void:
	_blast = at
	_blast_t = _now()


## The own player changes the magazine: his shadow does it too.
func reloading(empty: bool, seconds: float) -> void:
	if _shadow:
		_shadow.reload(empty, seconds)


func planted(id: int) -> void:
	if list.has(id) and list[id].actor:
		list[id].actor.plant()
	elif _shadow:
		_shadow.plant()


## The own player does something with the body (Actor.ACTS): his shadow does it, and the others see it.
func act(title: String) -> void:
	if _net == null or _net.mode != "play" or not _net.alive:
		return
	var a := Actor.ACTS.find(title)
	if a < 0:                        # the server ends the link of a page that sends a number that is none
		push_error("players: no action %s" % title)
		return
	if _shadow:
		_shadow.do_act(title)
	_net.send({"t": "act", "a": a})


# ---------------------------------------------------------------- the server

func _add(d: Dictionary) -> void:
	var p := RemotePlayer.new()
	p.id = int(d.id)
	p.name = d.name
	p.look = int(d.get("look", 0))
	p.mods = d.get("m") if d.get("m") is Array else []
	p.tag = _label(p.name, 36, Color.WHITE)
	p.title = _label(str(d.title) if d.get("title") else "", 26, Color("e8b84a"))
	var audio := _world.module(&"audio")
	if audio and audio.has_method("walker"):
		p.walker = audio.walker(false)
	list[p.id] = p


func _label(text: String, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Glyphs.font(800)
	l.font_size = size
	l.outline_size = 12
	l.modulate = color
	l.pixel_size = 1.2 / 256.0
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.visible = false
	l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(l)
	return l


func _remove(id: int) -> void:
	var p := list[id]
	if p.actor:
		_fallen.erase(p.actor)
		p.actor.queue_free()
	p.tag.queue_free()
	p.title.queue_free()
	_unmark(p)
	list.erase(id)


## He left the game: his body stands for `seconds` more, and all can hurt it. `left` or his death take the mark away.
func _linger(id: int, seconds: float) -> void:
	var p: RemotePlayer = list.get(id)
	if p == null:
		return
	if p.gone == null:
		p.gone = _label("", 26, GONE)
	p.gone_until = Time.get_ticks_msec() + int(seconds * 1000.0)
	p.gone_s = -1


func _unmark(p: RemotePlayer) -> void:
	if p.gone:
		p.gone.queue_free()
		p.gone = null


## The mark above his name, with the seconds of the clock of this page. A new text only when the second changes.
func _count_down(p: RemotePlayer) -> void:
	p.gone.visible = p.tag.visible
	if not p.gone.visible:
		return
	var s := maxi(0, ceili((p.gone_until - Time.get_ticks_msec()) / 1000.0))
	if s != p.gone_s:
		p.gone_s = s
		p.gone.text = I18n.text("hud.gone", {"s": s})
	p.gone.position = p.tag.position + Vector3(0, 0.17, 0)


func _clear() -> void:
	for id: int in list.keys():
		_remove(id)
	back.clear()
	_end_flight()
	_own_seat = {}
	_own_ride = null
	_blast_t = -INF


func _on_snapshot(data: PackedByteArray) -> void:
	var t := data.decode_double(1)
	var count := data[9]
	if data.size() < 10 + 20 * count:
		return
	for i in count:
		var at := 10 + 20 * i
		var p: RemotePlayer = list.get(data.decode_u16(at))
		if p == null:
			continue                    # the own id
		var leaned := p.lean
		p.read(data, at, t)
		if p.lean != leaned and p.seat:
			_window(p, p.lean)
		_dress(p)


## The body shows what the server told: the gun, the vest; a player who died before this page saw it has no body.
func _dress(p: RemotePlayer) -> void:
	if p.actor == null:
		return
	if p.alive and not p.actor.alive:
		_fallen.erase(p.actor)
		p.actor.respawn()
	if not p.alive:
		if p.actor.alive and p.seat.is_empty():
			p.actor.visible = false
		return
	p.actor.set_weapon(p.weapon, p.mods_of(p.weapon))
	if p.actor.armored != p.armored:
		p.actor.set_armor(p.armored)


## The window of the car goes down when he leans out.
func _window(p: RemotePlayer, down: bool) -> void:
	var vehicles := _world.module(&"vehicles")
	if vehicles:
		vehicles.lower_window(p.seat.c, p.seat.s, down)


func _on_event(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_clear()
			for d: Dictionary in ev.players:
				if int(d.id) == int(ev.id):
					_net.player_name = d.name
				else:
					_add(d)
			for car: Dictionary in ev.get("cars", []) + ev.get("bases", []):
				for s: int in car.seats.size():
					if list.has(int(car.seats[s])):
						list[int(car.seats[s])].seat = {"c": int(car.c), "s": s}
			for row: Array in ev.get("saws", []):
				_saw(int(row[0]), int(row[1]))
		"joined":
			if not list.has(int(ev.id)):
				_add(ev)
		"left":
			if list.has(int(ev.id)):
				_remove(int(ev.id))
		"linger":
			_linger(int(ev.id), float(ev.s))
		"title":
			if list.has(int(ev.id)):
				list[int(ev.id)].title.text = str(ev.text)
		"kit":
			if list.has(int(ev.id)):
				list[int(ev.id)].mods = ev.m
				_dress(list[int(ev.id)])
		"reload":
			var p: RemotePlayer = list.get(int(ev.id))
			if p and p.alive and p.actor:
				p.actor.reload(bool(ev.full), float(ev.get("s", 0.0)))
		"saw":
			_saw(int(ev.id), int(ev.st))
		"slash", "block":
			var p: RemotePlayer = list.get(int(ev.id))
			if p and p.alive and p.actor:
				if ev.t == "slash":
					p.actor.slash(float(ev.a), bool(ev.heavy))
					var audio := _world.module(&"audio")
					if audio:
						audio.play("z_swing", p.actor.global_position + Vector3(0, 1.3, 0), 0.9, 0.0, null, 0.8 if ev.heavy else 1.15)
				else:
					p.actor.slash(NAN, false)
		"act":
			# seen as late as his moves
			var id := int(ev.id)
			var a := int(ev.a)
			if list.has(id) and a >= 0 and a < Actor.ACTS.size():
				get_tree().create_timer(Playout.BUFFER).timeout.connect(func() -> void:
					if list.has(id) and list[id].alive and list[id].actor:
						list[id].actor.do_act(Actor.ACTS[a]))
		"spawn":
			_on_spawn(int(ev.id), Vector3(ev.p[0], ev.p[1], ev.p[2]), float(ev.yaw))
		"travel":
			_on_travel(int(ev.id), Vector3(ev.p[0], ev.p[1], ev.p[2]), float(ev.yaw))
		"arrive":
			_on_arrive(int(ev.id), Vector3(ev.p[0], ev.p[1], ev.p[2]), float(ev.yaw))
		"next":
			_next = ev
			var wish := back.take(ev, _is_new())
			if wish:
				_net.send(wish)
			if _flight and back.fits():
				_flight.aim(_grounded(Vector3(ev.p[0], ev.p[1], ev.p[2])), float(ev.yaw))
		"kill":
			_on_kill(int(ev.by), int(ev.id), int(ev.w))
		"hurt":
			_on_hurt(int(ev.by), float(ev.dmg))
		"rebuild":
			var hud := _world.module(&"hud")
			if int(ev.get("h", 0)) == 0 and hud:
				hud.feed([name_of(int(ev.get("by", 0))), &"reload", &"house"])
				hud.note([&"reload", &"house"], I18n.text("hud.restored"))
		"knock":
			_world.player.velocity += Vector3(ev.v[0], ev.v[1], ev.v[2])
		"cboom":
			blasted(Vector3(ev.p[0], ev.p[1], ev.p[2]))
		"seat":
			_on_seat(int(ev.c), int(ev.s), int(ev.id))
		"throw":
			var vehicles := _world.module(&"vehicles")
			var p: RemotePlayer = list.get(int(ev.id))
			if vehicles and p:
				if p.lean:
					_window(p, false)
				var from: Dictionary = vehicles.throw_point(int(ev.c), int(ev.s), int(ev.way), ev.v)
				p.throw_out(from.at, from.velocity)


## Away from its ground grid the server has only the height of a mate: the ground of this page, if it is loaded there.
func _grounded(at: Vector3) -> Vector3:
	for up: float in [1.0, 4.0, 12.0]:
		var hit := _world.ray(at + Vector3(0, up, 0), at + Vector3(0, -14, 0), Site.LAYER_WORLD)
		if hit:
			return at if absf(hit.position.y - at.y) < 0.3 else Vector3(at.x, hit.position.y, at.z)
	return at


func _on_spawn(id: int, at: Vector3, turn: float) -> void:
	if id == _net.my_id:
		back.clear()
		_end_flight()
		_net.alive = true
		_world.player.revive(_grounded(at), turn)
		var weapons := _world.module(&"weapons")
		if weapons:
			weapons.revive()
		revived.emit()
		return
	var p: RemotePlayer = list.get(id)
	if p == null:
		return
	p.alive = true
	p.weapon = 255
	p.armored = false
	p.last_hit = {}
	p.put(at, turn)
	if p.actor:
		_fallen.erase(p.actor)
		p.actor.respawn()


## The fast travel (#283): the own view goes the way of a death, over the roofs to the new place. Nobody falls: the body is gone for the others.
func _on_travel(id: int, at: Vector3, turn: float) -> void:
	var p: RemotePlayer = list.get(id)
	if p:
		p.alive = false
		p.tag.visible = false
		p.title.visible = false
		if p.actor:
			p.actor.visible = false
		return
	if id != _net.my_id:
		return
	_start_flight(0, 0, false)
	_flight.aim(at, turn)
	_net.alive = false
	_world.player.active = false
	var weapons := _world.module(&"weapons")
	if weapons:
		weapons.leave_for()
	var audio := _world.module(&"audio")
	if audio:
		audio.play("cloth")


func _on_arrive(id: int, at: Vector3, turn: float) -> void:
	var p: RemotePlayer = list.get(id)
	if p:
		p.alive = true
		p.put(at, turn)
		return
	if id != _net.my_id:
		return
	_end_flight()
	_net.alive = true
	_world.player.revive(_grounded(at), turn)
	var weapons := _world.module(&"weapons")
	if weapons:
		weapons.arrive()
	_land(at)


## The tile of a far place can come after the player: the map knew its ground only to a metre, so he stands on it now.
func _land(at: Vector3) -> void:
	var territory := _world.module(&"territory")
	while territory and not territory.ready_at(at.x, at.z, _world.player.position.y):
		await get_tree().process_frame
		if not _net.alive or Vector2(_world.player.position.x - at.x, _world.player.position.z - at.z).length() > 1.0:
			return
	var hit := _world.ray(Vector3(at.x, at.y + 12.0, at.z), Vector3(at.x, at.y - 14.0, at.z), Site.LAYER_WORLD)
	if hit and absf(hit.position.y - _world.player.position.y) > 0.3:
		_world.player.place(hit.position + Vector3(0, 0.05, 0), _world.player.yaw)


func _on_seat(c: int, s: int, id: int) -> void:
	var vehicles := _world.module(&"vehicles")
	for other in list:
		var p := list[other]
		if p.seat.get("c", -1) != c or p.seat.s != s or other == id:
			continue
		if p.lean:
			_window(p, false)
		p.seat = {}
		if p.alive and vehicles:
			p.ride = RemotePlayer.start_ride(vehicles, p.ride, c, s, false, p.position, p.yaw)
		elif not p.alive and p.actor:
			p.actor.visible = false             # the body in the seat is gone
	if _own_seat.get("c", -1) == c and _own_seat.s == s and id != _net.my_id:
		_own_seat = {}
		_own_ride = RemotePlayer.start_ride(vehicles, _own_ride, c, s, false, _world.player.position, _world.player.yaw) if vehicles and _net.alive else null
	if id == 0:
		return
	if id == _net.my_id:
		_own_seat = {"c": c, "s": s}
		_own_ride = RemotePlayer.start_ride(vehicles, _own_ride, c, s, true, _world.player.position, _world.player.yaw) if vehicles else null
	elif list.has(id):
		var p := list[id]
		p.seat = {"c": c, "s": s}
		p.ride = RemotePlayer.start_ride(vehicles, p.ride, c, s, true, p.position, p.yaw) if vehicles else null


func _on_kill(by: int, id: int, w: int) -> void:
	var audio := _world.module(&"audio")
	_feed(by, id, w)
	killed.emit(by, id, w)
	if audio and by == _net.my_id and id != by:
		audio.play("ui_kill")
	if id == _net.my_id:
		if audio:
			audio.play("choke" if w == DROWNED else "death")
			if w != DROWNED:
				audio.play("body_fall", null, 1.0, FALL)
		_start_flight(by, w)
		_net.alive = false
		_world.player.active = false
		var weapons := _world.module(&"weapons")
		if weapons:
			weapons.die()
		died.emit(by, w, DeathFlight.TOTAL)
		return
	var p: RemotePlayer = list.get(id)
	if p == null:
		return
	p.alive = false
	p.stop_ride()
	p.tag.visible = false
	p.title.visible = false
	_unmark(p)
	if audio:
		audio.play("bubbles" if w == DROWNED else "death", p.position + Vector3.UP)
		if w != DROWNED and p.seat.is_empty():
			audio.play("body_fall", p.position, 1.0, FALL)
	# in a car: the body stays in the seat until the server frees it
	if p.actor and p.seat.is_empty():
		_fall(p.actor, p.last_hit)


func _feed(by: int, id: int, w: int) -> void:
	var hud := _world.module(&"hud")
	if hud == null:
		return
	var cause: Dictionary = hud.cause(w)
	var parts := []
	if by != id and w != DROWNED:
		parts.append(name_of(by) if by else {"text": I18n.text(NOBODY[w])} if NOBODY.has(w) else cause)
	parts.append(cause if by else {"icon": "skull"})
	parts.append(name_of(id))
	hud.feed(parts)


## The body falls; the last hit or the last blast pushes it.
func _fall(actor: Actor, last: Dictionary) -> void:
	var cause := {}
	if last and _now() - last.t < FRESH:
		cause = last
	elif _now() - _blast_t < FRESH:
		cause = {"blast": _blast}
	actor.die(cause)
	_fallen.append(actor)
	var moving := _fallen.filter(func(a: Actor) -> bool: return a.ragdoll and not a.ragdoll.frozen)
	for i in moving.size() - RAGDOLLS:
		moving[i].ragdoll.freeze()


## The view goes away from the shot, by the damage.
func _on_hurt(by: int, damage: float) -> void:
	var player := _world.player
	var k := 0.04 * damage / 25.0
	var from: RemotePlayer = list.get(by)
	var way := NAN
	var turret := _turret(by)
	if from or turret:
		var d := player.position - (from.position if from else turret.at())
		d.y = 0.0
		d = d.normalized()
		way = atan2(d.x, d.z)
		player.punch += Vector2(-d.dot(player.forward().cross(Vector3.UP)), -d.dot(player.forward())) * k
	else:
		player.punch.y += k
	hurt.emit(by, damage, way)
	var audio := _world.module(&"audio")
	if audio == null:
		return
	if by == _net.my_id and player.under:      # he drowns
		audio.play("choke")
		return
	var weapons := _world.module(&"weapons")      # its armor is still the one before this hit: `inv` comes later
	audio.impact("armor" if weapons and weapons.armor > 0 else "flesh", null)
	if by == 0:
		audio.play("z_claw")
	audio.play("hurt")


# ---------------------------------------------------------------- the own death

## `falls`: he dies. Else his body stands there until the camera is at the new place.
func _start_flight(by: int, w: int, falls := true) -> void:
	_end_flight()
	var player := _world.player
	var eye := player.camera.global_position
	var up := _world.ray(eye, eye + Vector3(0, 6, 0))
	var room: float = up.position.y - eye.y if up else 6.0
	var down := _world.ray(eye + Vector3(0, 90, 0), eye)
	var roof: float = down.position.y if down and down.position.y > eye.y + 0.3 else NAN
	_corpse = Actor.new(_world, bodies, guns, _net.look)
	_corpse.shadow_only = true                 # `_step_flight` shows it when the eye is out of its head
	_corpse.set_shadows(_shadows)
	add_child(_corpse)
	var gun: int = _net.weapon if _own_seat.is_empty() else 255
	_corpse.set_weapon(gun, _own_mods(gun))
	_corpse.set_armor(_own_armor())
	var st := _own(0.0)
	st.ladder = {}
	st.mounted = false
	st.on_floor = true
	_look_from(player.camera)
	if _own_seat:
		st.seat_dead = true
	_corpse.update(0.25, st, _view)            # the pose of the moment, past the fade from Idle
	if falls and _own_seat.is_empty():
		var shooter: RemotePlayer = list.get(by)
		var last := {}
		if shooter and w < Guns.list.size() and Guns.list[w].has("v0"):
			last = {"part": "chest", "point": player.position + Vector3(0, 1.2, 0), "way": player.position - shooter.position, "w": w, "t": _now()}
		_fall(_corpse, last)
	_flight = DeathFlight.new(eye, player.yaw, player.pitch, room, roof)
	_flight_t = 0.0
	_flight_camera = Camera3D.new()
	_flight_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_flight_camera.fov = _fov            # not the one of the sights
	_flight_camera.near = player.camera.near
	_flight_camera.far = player.camera.far
	add_child(_flight_camera)
	_step_flight(0.0)
	_flight_camera.make_current()


## He has no visit before this one: see FirstSteps.
func _is_new() -> bool:
	var people := _world.module(&"people")
	return people == null or not people.first_steps.known.has("old")


## s in which a dead player can still choose his place; 0 = he cannot.
func choice_left() -> float:
	return maxf(0.0, ComeBack.LATEST - _flight_t) if _flight and back.offers else 0.0


## Left = the yard, right = the front, as their cards stand; the use key changes between them.
func _unhandled_input(event: InputEvent) -> void:
	if choice_left() <= 0.0 or not event.is_pressed() or event.is_echo():
		return
	var arrow: int = (event as InputEventKey).physical_keycode if event is InputEventKey else 0
	var yard := back.home
	if event.is_action_pressed("left") or arrow == KEY_LEFT:
		yard = true
	elif event.is_action_pressed("right") or arrow == KEY_RIGHT:
		yard = false
	elif event.is_action_pressed("use"):
		yard = not back.home
	else:
		return
	get_viewport().set_input_as_handled()
	var wish := back.choose(yard)
	if wish:
		_net.send(wish)
		var audio := _world.module(&"audio")
		if audio:
			audio.play("ui_click")


func _step_flight(delta: float) -> void:
	_flight_t += delta
	_flight.at(_flight_t)
	_flight_camera.position = _flight.position
	_flight_camera.rotation = Vector3(_flight.pitch, _flight.yaw, 0)
	if _corpse.shadow_only and _corpse.bone_world("head").origin.distance_to(_flight.position) > OUT_OF_HEAD:
		_corpse.shadow_only = false
		_corpse.set_shadows(_shadows)
	grade.emit(_flight.gray, _flight.flash)


func _end_flight() -> void:
	if _flight == null:
		return
	_flight = null
	_fallen.erase(_corpse)
	_corpse.queue_free()
	_corpse = null
	_world.player.camera.make_current()
	_flight_camera.queue_free()
	_flight_camera = null
	grade.emit(0.0, 0.0)


# ---------------------------------------------------------------- the frame

func _own_mods(w: int) -> Array:
	var m: Variant = _net.kit.get("m") if _net else null
	return m[w] if m is Array and w >= 0 and w < m.size() else Guns.default_mods(w) if w >= 0 and w < Guns.list.size() else []


func _own_armor() -> bool:
	var weapons := _world.module(&"weapons")
	return weapons != null and float(weapons.armor) > 0.0


## The state of the own body.
func _own(delta: float) -> Actor.State:
	var player := _world.player
	var st := _own_state
	st.position = player.get_global_transform_interpolated().origin if player.is_inside_tree() else player.position
	st.velocity = player.velocity
	st.yaw = player.yaw
	st.pitch = player.pitch
	st.crouched = player.crouched
	st.prone = player.prone
	st.on_floor = player.on_floor
	st.mounted = player.mounted
	st.sill = player.sill
	st.peek = player.peek
	st.swims = player.swims
	var works := _world.module(&"works")
	st.grips.clear()
	if works and _net and works.get("nests") != null:
		st.grips = works.nests.grips_of(_net.my_id)
	st.ladder = RemotePlayer.ladder_at(player, st.position) if player.on_ladder else {}
	st.seat = ""
	st.ride = {}
	st.seat_dead = false
	var vehicles := _world.module(&"vehicles")
	if vehicles == null:
		return st
	st.pull = vehicles.pull_pose(_net.my_id) if _net and vehicles.has_method("pull_pose") else {}
	if st.pull:
		_own_ride = null
		return st
	if _own_ride:
		match _own_ride.step(delta, vehicles.pose(_own_ride.car), st.position):
			Ride.Phase.WALK:
				st.position = _own_ride.position
				st.velocity = _own_ride.velocity
				st.yaw = _own_ride.yaw
				return st
			Ride.Phase.SEAT:
				RemotePlayer.seat_state(vehicles, st, _own_ride.car, _own_ride.seat, false, vehicles.pose(_own_ride.car).basis.get_euler().y, false)
				st.ride = {"k": _own_ride.k, "at": _own_ride.at, "right": _own_ride.right}
				return st
		_own_ride = null
	if _own_seat:
		RemotePlayer.seat_state(vehicles, st, _own_seat.c, _own_seat.s, _net.lean, st.yaw, false)
	return st


func _look_from(camera: Camera3D) -> void:
	_view.eye = camera.global_position
	_view.planes = camera.get_frustum()


## What the pose of the own body follows, empty when he moves in any case.
func _pose_of(st: Actor.State) -> Array:
	if st.velocity.length_squared() > 1e-4 or st.pull or st.swims or st.ride or st.thrown:
		return []
	return [st.position, st.yaw, st.pitch, st.crouched, st.prone, st.on_floor, st.mounted, st.peek, st.ladder, st.seat, st.car, st.rel_yaw, st.seat_dead]


## The own player has a body that only casts a shadow.
func _move_shadow(delta: float) -> void:
	var there: bool = _net == null or _net.mode == "menu" or (_net.mode == "play" and _net.alive)
	if not there:
		if _shadow:
			_shadow.visible = false
		return
	var look: int = _net.look if _net else 0
	if _shadow_look != look:
		if _shadow:
			_shadow.queue_free()
		_shadow = Actor.new(_world, bodies, guns, look, true)
		_shadow_look = look
		_shadow_pose = []
		add_child(_shadow)
	var w: int = _net.weapon if _net and _net.mode == "play" else 255
	_shadow.set_weapon(w, _own_mods(w))
	if _shadow.armored != _own_armor():
		_shadow.set_armor(_own_armor())
		_shadow_rest = 0.0
	# The engine draws all 6 sides of the shadow of a lamp again when a body near it moves: one that stands still does not breathe
	var st := _own(delta)
	var pose := _pose_of(st)
	_shadow_rest = _shadow_rest + delta if pose and pose == _shadow_pose and _shadow.rests() else 0.0
	_shadow_pose = pose
	if _shadow_rest < REST:
		_shadow.update(delta, st, _view)


## The chainsaw of player `id` is in the state `st` of `Chainsaw`.
func _saw(id: int, st: int) -> void:
	var was: Dictionary = _saws.get(id, {"st": 0, "voice": null, "title": "", "next": 0.0})
	var audio := _world.module(&"audio")
	if audio and list.has(id):
		var at := list[id].position + Vector3(0, 1.1, 0)
		if st == Chainsaw.PULL:
			audio.play("saw_cord", at, 1.0, 0.26)
		elif was.st == Chainsaw.PULL and st == Chainsaw.IDLE:
			audio.play("saw_catch", at)
		elif st == Chainsaw.STUCK:
			audio.play("saw_clank", at)
		elif was.st >= Chainsaw.REVS and st in [Chainsaw.IDLE, Chainsaw.OFF]:
			audio.play("saw_brake", at, 0.7)
	was.st = st
	_saws[id] = was
	if st < Chainsaw.IDLE and was.voice:
		was.voice.stop(0.15)
		was.voice = null
		was.title = ""


## The engines of the others, and what flies from their bars.
func _move_saws(delta: float) -> void:
	for id: int in _saws.keys():
		var s := _saws[id]
		var p: RemotePlayer = list.get(id)
		if p == null or not p.alive:
			_saw(id, Chainsaw.OFF)
			_saws.erase(id)
			continue
		if p.actor:
			p.actor.saw = s.st
		if s.st < Chainsaw.IDLE:
			if p.actor:
				_saws.erase(id)
			continue
		var at := p.position + Vector3(0, 1.1, 0)
		var title: String = Chainsaw.SOUNDS[s.st]
		var audio := _world.module(&"audio")
		if s.title != title and audio and audio.has_method("loop"):
			if s.voice:
				s.voice.stop(0.12)
			s.voice = audio.loop(title, at)
			s.title = title if s.voice else ""
		if s.voice:
			s.voice.move(at)
		s.next -= delta
		if s.st == Chainsaw.CUTS and s.next <= 0.0 and p.position.distance_to(_view.eye) < 40.0:
			s.next = 0.09
			var fx := _world.module(&"fx")
			if fx and p.actor and p.actor.has_model():
				fx.particles({"n": 4, "p": p.actor.muzzle_world(), "dir": Vector3.DOWN, "cone": 1.0, "speed": [0.8, 3.0], "tile": ZombieEffects.Tile.CHIP, "color": 0xa88a5e, "size": 0.010, "life": 0.9, "gravity": 1.0, "drag": 0.9, "hold": true})


func _process(delta: float) -> void:
	_move_saws(delta)
	_look_from(get_viewport().get_camera_3d())
	if _flight:
		_step_flight(delta)
		if _corpse.alive and _own_seat:
			var st := _own(delta)
			st.seat_dead = true
			_corpse.update(delta, st, _view)
		elif not _corpse.alive:        # a body whose seat became free keeps its pose until he lives again
			_corpse.update(delta, null, _view)
	_move_shadow(delta)
	var time: float = _net.time if _net else INF
	var made := false
	for id in list:
		var p := list[id]
		if p.alive:
			p.sample(time, delta)
		if p.actor == null:
			# a body takes some ms: one in a frame, and only when it is near
			if made or not p.alive or p.position.distance_to(_view.eye) > Actor.FAR:
				continue
			made = true
			_make(p)
		_move(p, delta)


func _make(p: RemotePlayer) -> void:
	p.actor = Actor.new(_world, bodies, guns, p.look)
	add_child(p.actor)
	p.actor.set_shadows(_shadows)
	p.actor.clip_event.connect(func(title: String) -> void:
		var audio := _world.module(&"audio")
		if audio and audio.has_method("foley"):
			audio.foley(Arsenal.sounds(p.weapon) if Guns.held(p.weapon) else p.actor.gun, title, p.position + Vector3(0, 1.3, 0)))
	_dress(p)


func _move(p: RemotePlayer, delta: float) -> void:
	if not p.alive:
		if p.actor.alive and p.seat:
			p.actor.update(delta, p.state(_world, delta), _view)
		elif not p.actor.alive:
			p.actor.update(delta, null, _view)
		return
	if p.actor.gun.is_empty() != not Guns.held(p.weapon) or (Guns.held(p.weapon) and not p.actor.has_model()):
		_dress(p)                       # the model of the gun arrived
	p.actor.update(delta, p.state(_world, delta), _view)
	p.actor.wounds.update()
	if p.walker:
		p.walker.move(p.position, delta, p.crouched or p.prone)
	# in the closed hull of a BTR nobody sees him from afar
	var vehicles := _world.module(&"vehicles")
	var hull: bool = p.seat and vehicles and vehicles.kind(p.seat.c) != 0
	if hull and p.seat.c != _own_seat.get("c", -1) and p.position.distance_to(_view.eye) > 12.0:
		p.actor.visible = false
	p.tag.visible = p.actor.visible and not hull
	p.title.visible = p.tag.visible and not p.title.text.is_empty()
	if p.tag.visible:
		p.tag.position = p.actor.tag_point()
		p.title.position = p.tag.position - Vector3(0, 0.17, 0)
		if p.title.visible:
			p.tag.position.y += 0.05
	if p.gone:
		_count_down(p)
