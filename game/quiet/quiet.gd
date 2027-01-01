extends Node3D
## The quiet mode (#311, part A; docs/modules.md, "The quiet mode"). Who is low and not hunted is in it: the page shows him the senses of the dead
## that it computes anyway. It also has the silent kill with the sapper shovel, the ring of a sound before it is made, and the tag for the team.
## The numbers are `welcome.quiet`. An old server sends none: then there is the eye and the heads, but no shovel, no bottle and no tag.

const HUNTED_M := 60.0              ## m: one that hunts him nearer than this ends the mode
const LOOK_S := 0.1                 ## s between two looks at all zombies
const REAR := 90.0                  ## degrees behind the back for the shovel
const LIES_M := 1.2                 ## m: one that lies has no back
const KEEPS := 0.35                 ## m more while the key is down
const AIM := 0.55                   ## the cosine to the one before him
const LAMP_R := 9.0                 ## m from a street lamp: in its light
const TAG_FAR := 160.0
const TAG_OFF := 2.0                ## m: no tag so near to a player
const ORDINARY: Array[int] = [0, 1, 3, 4, 5]      ## walker, runner, crawler, maimed, lurker: see `can_hush` of the server

signal hushed(id: int)              ## the own shovel killed this one

var on := false                     ## the quiet mode: low, alive, on foot, and nobody hunts him
var level := 0.0                    ## 0..1: how much of it shows
var eye := 0.0                      ## 0..1: how sure the resident is that is nearest to seeing him
var eye_of := 0                     ## its number, 0 = none
var light := Sight.Light.AS_HOUR    ## where he is
var rule := {}                      ## `welcome.quiet`
var tags: Dictionary[int, Dictionary] = {}      ## player -> {at: Vector3, left: s}
var heads := QuietHeads.new()
var view := QuietEye.new()

var _world: World
var _net: Node
var _zombies: Node
var _shovel: ShovelView
var _ring := NoiseRing.new()
var _look_in := 0.0
var _light_in := 0.0
var _at := 0                        ## the resident behind which the shovel is, 0 = none
var _held := 0.0
var _shown: Dictionary[int, float] = {}         ## `reveal`: resident -> s
var _tag_in := 0.0                  ## s until the next own tag
var _ring_want := {}                ## of this frame: {at, r}


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	_zombies = world.module(&"zombies")
	add_child(_ring)
	if _net:
		_net.event.connect(take)
	if _zombies:
		_zombies.brain.light = light_at
		_zombies.brain.dull = func(id: int) -> float:
			var jobs := _world.module(&"jobs")
			return jobs.sight_of(id) if jobs and jobs.has_method("sight_of") else 1.0
	world.built.connect(func() -> void:
		var hud := _world.module(&"hud")
		if hud:
			hud.under(heads)
			hud.under(view))


## The ring is in no picture of the start: its program compiles with the others.
func warm_up() -> void:
	_ring.speck(_world.player.camera.global_transform)


func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			rule = ev.get("quiet", {})
			Sight.take(rule)
			tags.clear()
			_shown.clear()
			_drop()
		"tag":
			var at := Vector3(ev.p[0], ev.p[1], ev.p[2])
			if not ev.has("f"):              # the bandage of a feldsher hangs over the person (module `jobs`)
				tags[int(ev.id)] = {"at": at, "left": float(ev.left)}
			_sound("ui_click", null, 0.8)
		"hush":
			var players := _world.module(&"players")
			var p: Object = players.get_player(int(ev.id)) if players else null
			if p and p.alive and p.actor:
				p.actor.slash(-1.1, true)
				_sound("cloth", p.position + Vector3(0, 1.1, 0), 0.6)
		"zdie":
			if int(ev.z) == _at or int(ev.get("w", 0)) == 215 and int(ev.by) == _net.my_id:
				hushed.emit(int(ev.z))
			_shown.erase(int(ev.z))


# ---------------------------------------------------------------- for the other modules

## A ring on the ground at the true distance of a sound; call it in each frame while it shows.
func ring(at: Vector3, radius: float) -> void:
	_ring_want = {"at": at, "r": radius}


## The state and the look of resident `zid` show for `seconds` s, when no wall is between.
func reveal(zid: int, seconds: float) -> void:
	_shown[zid] = maxf(_shown.get(zid, 0.0), seconds)


## The light at a place for the eyes of the dead (`Sight.Light`): a lamp that burns, a hall without one, or the light of the hour.
func light_at(feet: Vector3) -> int:
	if _light_in <= 0.0 or feet.distance_squared_to(_light_where) > 0.25:
		_light_in = 0.3
		_light_where = feet
		light = _look_light(feet) as Sight.Light
	return light

var _light_where := Vector3.INF


func _look_light(feet: Vector3) -> int:
	var at := feet + Vector3(0, 0.9, 0)
	var jobs := _world.module(&"jobs")
	if jobs and jobs.has_method("lit_at") and jobs.lit_at(at):
		return Sight.Light.LAMP
	var territory := _world.module(&"territory")
	if territory and territory.get("houses") != null:
		var room: Object = territory.houses.room_at(at)
		if room:
			return Sight.Light.LAMP if room.lit else Sight.Light.DARK if room.stair else Sight.Light.AS_HOUR
	var lamps := _world.module(&"lamps")
	if lamps:
		var near: PackedInt32Array = lamps.lamp_at(at)
		if near:
			if Array(near).any(func(i: int) -> bool: return lamps.lamps[i].lit):
				return Sight.Light.LAMP
			if lamps.lamps[near[0]].stair:
				return Sight.Light.DARK
	if territory and territory.has_method("street_lamp_near") and territory.street_lamp_near(at, LAMP_R):
		return Sight.Light.LAMP
	return Sight.Light.AS_HOUR


## The tag of the own player at what he looks at.
func mark(at: Vector3) -> void:
	if rule.is_empty() or _tag_in > 0.0:
		return
	var players := _world.module(&"players")
	if players and players.living().any(func(p: Dictionary) -> bool: return int(p.id) != _net.my_id and Vector2(p.feet.x - at.x, p.feet.z - at.z).length() < TAG_OFF):
		_note([{"icon": "tag", "cls": "ban"}, {"icon": "people"}], I18n.text("quiet.noTag"))
		return
	_tag_in = rule.tag.gap
	_net.send({"t": "tag", "p": ZombieBrain.rounded(at)})


func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in tags:
		out.append({"kind": "tag", "x": tags[id].at.x, "z": tags[id].at.z})
	return out


## For the checks in a browser; `near` = [number, act, sense, m, place, yaw, kind, it crawls] of the residents, the nearest first.
func stats() -> Dictionary:
	var near := []
	for z: Zombie in _zombies.all.values() if _zombies else []:
		if z.act != ZombieKinds.Act.NONE and _flat(z.draw) < HUNTED_M:
			near.append([z.id, z.act, snappedf(z.noticed, 0.01), snappedf(_flat(z.draw), 0.1), [z.draw.x, z.draw.y, z.draw.z], z.yaw, z.k, z.crawls()])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3])
	return {"on": on, "eye": snappedf(eye, 0.01), "of": eye_of, "light": light, "near": near.slice(0, 12), "heads": heads.rows.size(), "shovel": _at}


# ---------------------------------------------------------------- the keys

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"tag") or event.is_echo() or not _alive() or not _world.player.active:
		return
	var from := _world.player.camera.global_position
	var to := from - _world.player.camera.global_basis.z * TAG_FAR
	var jobs := _world.module(&"jobs")
	var hurt: Vector3 = jobs.wounded_at(from, from.direction_to(to)) if jobs else Vector3.INF
	var hit := _world.ray(from, to)
	if hurt.is_finite():
		mark(hurt)
	elif hit:
		mark(hit.position)
	get_viewport().set_input_as_handled()


## The one that the shovel can reach, for the use key (`UseKey`).
func usable(_from: Vector3, _to: Vector3) -> Dictionary:
	if rule.is_empty() or _at or not _can_hold():
		return {}
	var z := _before()
	if z == null:
		return {}
	return {"rank": UseKey.CHARGE, "dist": 0.0, "parts": [{"icon": "shovel_wrapped" if _heard() == 0.0 else "shovel"}, {"icon": "ear"}, WorldMap.metres(_heard())], "text": I18n.text("quiet.hush"), "use": _begin.bind(z.id)}


# ---------------------------------------------------------------- the silent kill

func _can_hold() -> bool:
	var weapons := _world.module(&"weapons")
	var player := _world.player
	return on and player.crouched and not player.prone and weapons != null and weapons.lent == null and not weapons.throw_view.active and not weapons.page_open and not weapons.wheel.open and not weapons.binoculars.busy


## m: so far the kill is heard; the shovel of a poacher is wrapped.
func _heard() -> float:
	return 0.0 if _is_job("poacher") else float(rule.kill.heard)


func _is_job(id: String) -> bool:
	var jobs := _world.module(&"jobs")
	return jobs != null and jobs.has_method("is_job") and jobs.is_job(id)


func _before() -> Zombie:
	var best: Zombie = null
	var least := INF
	for id: int in _zombies.all:
		var z: Zombie = _zombies.all[id]
		var d := _flat(z.draw)
		if d < least and can_hush(z, _world.player.position, rule.kill.near, rule.kill.far) and _looks_at(z):
			best = z
			least = d
	return best


## The rule of the shovel, as `can_hush` of the server.
static func can_hush(z: Zombie, feet: Vector3, near: float, far: float) -> bool:
	if z.act < ZombieKinds.Act.WANDER or z.act == ZombieKinds.Act.HUNT or z.specialist or not z.k in ORDINARY or z.mode in [ZombieKinds.Mode.RISE, ZombieKinds.Mode.AIR]:
		return false
	var d := Vector2(z.draw.x - feet.x, z.draw.z - feet.z).length()
	if absf(z.draw.y - feet.y) > 1.2 or d > far:
		return false
	if z.act == ZombieKinds.Act.SLEEP and z.mode == ZombieKinds.Mode.DEAD:
		return d < maxf(LIES_M, near)
	return d >= near and Sight.behind(z.draw, z.yaw, feet, REAR)


func _looks_at(z: Zombie) -> bool:
	var camera := _world.player.camera
	var to := z.draw + Vector3(0, minf(0.9, z.height() * 0.5), 0)
	return (-camera.global_basis.z).dot(camera.global_position.direction_to(to)) > AIM and _free(to)


func _free(to: Vector3) -> bool:
	return _world.ray(_world.player.camera.global_position, to).is_empty()


func _flat(at: Vector3) -> float:
	var p := _world.player.position
	return Vector2(at.x - p.x, at.z - p.z).length()


func _begin(id: int) -> void:
	var weapons := _world.module(&"weapons")
	_at = id
	_held = 0.0
	if _shovel == null:
		_shovel = ShovelView.new(weapons.hands, weapons._throw_data)
	_shovel.begin(_zombies.all[id].mode == ZombieKinds.Mode.DEAD or _zombies.all[id].crawls())
	weapons.lend(_shovel)
	_net.send({"t": "hush", "z": id})
	_sound("cloth", null, 0.4)


func _hold(delta: float) -> void:
	if _at == 0:
		return
	var z: Zombie = _zombies.all.get(_at)
	var down: bool = Input.is_action_pressed("use") or _world.player.keys.get(&"use", false)
	if z == null or not down or not on or not _world.player.crouched or not can_hush(z, _world.player.position, 0.0, rule.kill.far + KEEPS):
		_drop()
		return
	_held += delta
	if _heard() > 0.0:
		ring(z.draw, _heard())
	var hud := _world.module(&"hud")
	if hud:
		hud.hint(&"use", [{"icon": "shovel"}, "%d %%" % int(100.0 * minf(1.0, _held / rule.kill.hold))], I18n.text("quiet.hush"))
	if _held < rule.kill.hold:
		return
	_net.send({"t": "hush", "z": _at, "done": true})
	_shovel.strike()
	var at := z.draw + Vector3(0, 0.3 if z.crawls() or z.mode == ZombieKinds.Mode.DEAD else z.height() * 0.88, 0)
	_sound("z_swing", null, 0.5, 1.2)
	get_tree().create_timer(ShovelView.CONTACT).timeout.connect(func() -> void:
		_sound("hit_flesh", at, 0.7, 0.9)
		_sound("z_limb", at, 0.4, 1.1)
		var fx := _world.module(&"fx")
		if fx:
			fx.blood(at, -_world.player.camera.global_basis.z, 0.8))
	_at = 0


func _drop() -> void:
	_at = 0
	if _shovel:
		_shovel.cancel()


# ---------------------------------------------------------------- the frame

func _alive() -> bool:
	return _net != null and _net.mode == "play" and _net.alive


func _process(delta: float) -> void:
	if _world == null or _zombies == null:
		return
	_light_in -= delta
	_tag_in -= delta
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_S
		on = _is_on()
	_look_senses(delta)
	level = move_toward(level, 1.0 if on else 0.0, delta * (1.6 if on else 3.0))
	_hold(delta)
	_show_bottle()
	for id: int in tags.keys():
		tags[id].left -= delta
		if tags[id].left <= 0.0:
			tags.erase(id)
	for id: int in _shown.keys():
		_shown[id] -= delta
		if _shown[id] <= 0.0:
			_shown.erase(id)
	_ring.step(_world, _ring_want, delta)
	var loud := _ring_want
	_ring_want = {}
	var environment := _world.module(&"environment")
	if environment and environment.has_method("set_quiet"):
		environment.set_quiet(level)
	_zombies._voices.calm = level
	view.show_eye(level, eye, light, _zombies.brain.night, delta)
	heads.show_heads(_world, _zombies.all, _shown, loud, level, tags)


func _is_on() -> bool:
	var player := _world.player
	if not _alive() or not player.on_foot() or not (player.crouched or player.prone) or player.swims:
		return false
	for id: int in _zombies.all:
		var z: Zombie = _zombies.all[id]
		if z.own == _net.my_id and not z.seeks() and not z.idles() and not z.mode in [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.DEAD] and z.target == 0 and z.draw.distance_squared_to(player.position) < HUNTED_M * HUNTED_M:
			return false
	return true


## The one that is nearest to seeing him.
func _look_senses(delta: float) -> void:
	var most := 0.0
	eye_of = 0
	for id: int in _zombies.all:
		var z: Zombie = _zombies.all[id]
		if z.noticed > most and z.act != ZombieKinds.Act.HUNT:
			most = z.noticed
			eye_of = id
	# it looks 7 to 20 times in a second: the eye goes on between two looks
	eye = move_toward(eye, most, delta * (3.2 if most > eye else 2.0))


## The ring of the bottle that waits in the hand.
func _show_bottle() -> void:
	var weapons := _world.module(&"weapons")
	if rule.is_empty() or weapons == null or not weapons.has_method("bottle_end"):
		return
	var end: Vector3 = weapons.bottle_end()
	if end.is_finite():
		ring(end, rule.bottle.heard)
		var hud := _world.module(&"hud")
		if hud:
			hud.hint(&"grenade", [{"icon": "bottle"}, {"icon": "ear"}, WorldMap.metres(rule.bottle.heard)], "")


func _sound(title: String, at: Variant = null, level_ := 1.0, rate := 1.0) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, level_, 0.0, null, rate)


func _note(parts: Array, text: String) -> void:
	var weapons := _world.module(&"weapons")
	if weapons:
		weapons.note(parts, text)
