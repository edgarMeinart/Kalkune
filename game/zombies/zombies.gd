extends Node3D
## The zombies of the siege (zombies.js). The server has their health, the waves and the damage; it has no walls. So the page of
## the player that a zombie hunts moves it, as the page of a driver moves a car, and sends its pose 30 times a second (binary
## type 9); the other pages show it on the time line of the players (type 8).

const BIG_HIT := 180.0            ## hp: one such hit stops a Brute on his way, as the server does at a vehicle
const Mode := ZombieKinds.Mode
const Attack := ZombieKinds.Attack
const Act := ZombieKinds.Act
const STEP := 1.0 / 30.0
const CLOSE := 25.0               ## m / zoom: nearer than this all of a zombie goes in each frame
const REST := 0.045               ## s between two looks at the clip and the sounds of a zombie that is farther away
const MANY := 30                 ## more zombies than this: those far away cost less. A usual fight has 40 to 60
const FULL_ONES := 28            ## … and so many of the nearest go in full, never less than those within TIGHT m
const TIGHT := 10.0
const INNER_ONES := 12           ## … and so many of the nearest have a pose in each frame, never less than those within INNER m; the others
const INNER := 6.0               ## of FULL_ONES have 30 poses and 15 thoughts in a second
const FAR_OFF := 40.0            ## m / zoom: farther away its pose changes 11 times in a second
const HEAR := 0.1                 ## s between two looks at the horde far away and the music
const SEND := 1.0 / 30.0
const FULL := 0.8                 ## s: all of them, also those that stand: the server gives the zombies of a silent page away
const MOST_SENT := 50             ## poses of one message: the server takes no more
const NO_BODY := 240.0            ## m / zoom: farther away a zombie needs no body (ZombieHorde.FAR)
const KATANA := Arsenal.KATANA
const FRESH := 0.6                ## s: a hit or a blast this long before a death pushes the body
const NAMED := 200.0              ## m²: nearer than this the name of a zombie shows
const NEAR_FIGHT := 40.0          ## m: with a zombie so near no file comes that can wait (Files.turn)
const HERE := 250.0               ## m from the middle of a siege, as the server counts who takes part
const EYES := 14.0                ## at night the eyes of one that climbs shine so much more: they show at 15 m without a lamp
const SOIL := Vector2(0.9, 0.35)  ## on a body that climbs, and for the rest of its life
const GHOST_S := 1.0              ## s: so long the page waits for the death that it showed before the server said it
const RUN_DOWN := 201             ## `w` of the server: a vehicle hit it
const IDLE := {"st": "idle", "wave": 0, "waves": 10, "left": 0, "total": 0, "lives": 0, "next": 0, "boss": []}

signal siege_changed(state: Dictionary)

var state := IDLE.duplicate()     ## the great siege or a horde: st (idle, prep, wave, rest, won, lost), at, r, wave, waves, left, total, lives, next, boss, from
var assaults: Dictionary[String, Dictionary] = {}      ## the same of the live assaults by their sector, with sec, kind
var all: Dictionary[int, Zombie] = {}
var kills := 0
var heads := 0
var horde: ZombieHorde
var ways := WayFinder.new()
var brain: ZombieBrain
var doors: ZombieDoors
var _specialists := ZombieSpecialists.new()
var _role_label: Label3D
var acid: ZombieAcid
var hulls := ZombieHulls.new()
var riders: ZombiesOnCars
var heaves: BruteHeaves
var burrows: ZombieBurrows
var signs: AssaultSigns
var dodges: ZombieDodges

var _world: World
var _net: Node
var _effects: ZombieEffects
var _voices: ZombieVoices
var _hear_in := 0.0
var _close := CLOSE              ## m / zoom: CLOSE, or less in a crowd
var _close_in := 0.0
var _inner := CLOSE              ## m / zoom: nearer than this a pose in each frame; `_close`, or less in a crowd
var _hunters: Array[Zombie] = []   ## those that this page moves, some frames old
var _send_in := 0.0
var _full_in := 0.0
var _sent: Dictionary[int, Vector4i] = {}      ## the last pose of each one that went out
var _last_hits: Dictionary[int, Dictionary] = {}
var _blast := Vector3.INF
var _blast_t := -INF
var _clock := 0.0
var _seen_bosses: Dictionary[int, String] = {}
var _daze := 0.0
var _torch := false                ## as the server knows it
var _packet := PackedByteArray()
var _leads := false               ## the next zombie out of a hole is the first hand of the wave
var _told := false                ## the server (one that has walls too) tells the stops of a climb, the first hand, the scars
var _saw := ""                    ## the sector whose assault this player saw from near
var _sinking: Array[Zombie] = []  ## they go back into the ground


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	_effects = ZombieEffects.new(world)
	_voices = ZombieVoices.new(_effects)
	horde = ZombieHorde.new(_effects)
	horde.came.connect(_change_bodies)
	add_child(horde)
	burrows = ZombieBurrows.new(world, _effects)
	add_child(burrows)
	burrows.refuses.connect(func(id: int) -> void: _say({"t": "bblock", "b": id}))
	signs = AssaultSigns.new(world, _effects, burrows)
	add_child(signs)
	add_child(ways)
	ways.setup(world)
	brain = ZombieBrain.new(world, ways, _effects)
	brain.all = all
	doors = ZombieDoors.new(world, _effects)
	doors.brain = brain
	brain.doors = doors
	ways.doors = doors
	add_child(doors)
	dodges = ZombieDodges.new(world, _effects, all)
	brain.dodges = dodges
	brain.survivor = func(id: int) -> ZombieBrain.Prey:
		var folk := world.module(&"turrets" if id >= 59000 and id <= 59255 else &"folk")
		return folk.prey(id) if folk else null
	brain.pulled = _door_or_scene
	riders = ZombiesOnCars.new(world, _now)
	heaves = BruteHeaves.new(world, _now)
	brain.says.connect(_say)
	brain.shows.connect(_show)
	brain.wakes.connect(func(z: Zombie, was: int) -> void: _effects.sound("z_alert" if was == Mode.DEAD or z.how == ZombieKinds.How.STAND else "z_leap", z.position))
	acid = ZombieAcid.new(world, _effects)
	brain.spits.connect(acid.spit)
	acid.burns.connect(func(at: Vector3) -> void: _say({"t": "zacid", "p": ZombieBrain.rounded(at)}))
	if _net:
		_net.event.connect(_on_event)
		_net.zombies.connect(_on_poses)
		_net.closed.connect(func(_reason: String) -> void: clear())
	var players := world.module(&"players")
	if players:
		players.died.connect(func(_by: int, _w: int, _s: float) -> void:
			brain.fed_at = _world.player.position
			brain.fed_for = 12.0)
		players.hurt.connect(func(by: int, _damage: float, _way: float) -> void:
			if by == 0 and _near_own():
				_effects.sound("z_claw"))
	var lamps := world.module(&"lamps")
	var territory := world.module(&"territory")
	if lamps and territory and lamps.has_signal(&"dipped"):      # the street lamps too, in the same frame
		lamps.dipped.connect(territory.set.bind(&"_lamp_time", 0.0))
	# the models come once the game runs
	if world.has_signal(&"built"):
		if Files.waits:
			horde.load_models()      # it waits for its turn
		else:
			world.built.connect(func() -> void: horde.load_models())
		Files.fights = func() -> bool: return fight() != IDLE or all.values().any(func(z: Zombie) -> bool: return z.body and z.body.position.distance_to(_effects.ears()) < NEAR_FIGHT)


## Their models come later, but their programs compile behind the loading page.
func warm_up() -> void:
	var made := func(shader: Shader) -> Material:
		var m := ShaderMaterial.new()
		m.shader = shader
		return m
	await Shaders.grains(self, _world.player.camera, [made.call(preload("res://people/plain.gdshader"))],
		[made.call(preload("res://zombies/body.gdshader")), burrows.material])
	await burrows.warm_up()


func _near_own() -> bool:
	return all.values().any(func(z: Zombie) -> bool: return z.position.distance_to(_world.player.position) < 4.0)


# ---------------------------------------------------------------- for the other modules

## "start" = the own player can call the siege, "stop" = one runs, "" = neither.
func siege_can() -> String:
	if _net == null or _net.mode != "play" or not _net.alive or _net.my_id == 0:
		return ""
	return "stop" if state.st in ["prep", "wave", "rest"] else "start" if state.st == "idle" else ""


func siege(on: bool) -> void:
	_say({"t": "siege", "on": on})


## The horde of the siege is here, not at others far away.
func here() -> bool:
	return _far(state) < float(state.get("r", HERE))


## m to the middle of a siege, 0 = it has no place.
func _far(siege_: Dictionary) -> float:
	if not siege_.get("at"):
		return 0.0
	var eye := _effects.ears()
	return Vector2(siege_.at[0] - eye.x, siege_.at[2] - eye.z).length()


## The fight that this player is in, in the form of `state`: the siege, else the nearest assault on a sector.
func fight() -> Dictionary:
	if state.st != "idle" and here():
		return state
	var best := IDLE
	for sec in assaults:
		var a := assaults[sec]
		if _far(a) < (_far(best) if best != IDLE else float(a.get("r", HERE))):
			best = a
	return best


## The woman in the fog still weeps.
func lured() -> bool:
	return all.values().any(func(z: Zombie) -> bool: return z.k == ZombieKinds.SCREAMER and z.mode == Mode.HIDDEN)


## The nearest zombie on the way of a bullet: {id, part, position, dist} or {}. `seen` = the poses that the shooter saw
## (ZombieDodges.seen).
func hit(from: Vector3, to: Vector3, seen: Array[Dictionary] = []) -> Dictionary:
	var best := dodges.kept(seen, from, to) if seen else {}
	var way := from.direction_to(to)
	var far := from.distance_to(to)
	for id in all:
		var body := all[id].body
		var h := body.raycast(from, way, best.get("dist", far)) if body else {}
		if h:
			best = h
			best.id = id
	return best


## The own bullet of the gun `gun` hit `target` (of `hit`): the wound at once; the server answers with `zhurt`. Returns `land.z`.
func shot(target: Dictionary, way: Vector3, gun := "", flinches := true) -> Array:
	var z := all[target.id]
	if BossEntrance.shut(z, _now()):       # the ground takes the bullet
		_effects.particles({"n": 6, "p": target.position, "jitter": 0.05, "dir": -way, "cone": 0.7, "speed": [1.0, 3.0], "tile": ZombieEffects.Tile.CHIP, "color": BossEntrance.EARTH, "size": 0.03, "life": 0.8, "gravity": 1.0, "drag": 0.4})
		return [z.id, ZombieKinds.wire(target.part)]
	var w := Guns.number(gun)
	var k := minf(1.8, float(Guns.list[w].get("flinch", 1.0)) if w >= 0 else 1.0)
	if not Options.opts.lessGore:
		horde.wound(z.body, target.get("mark", target.position), target.part, 0.045 if target.part == "head" else 0.055)
	if flinches:            # not for each pellet of a shot
		z.body.flinch(target.part, way, k)
		if target.part == "head":
			_effects.sound("z_gore", target.position, 0.7)
	_last_hits[z.id] = {"part": target.part, "way": way, "point": target.position, "w": w, "t": _clock}
	return [z.id, ZombieKinds.wire(target.part)]


## The own blade goes through zombie `id` at `at` (a place on its skin): the slit opens at once, the server says what it cost. `plane`, `way` =
## the stroke in the world.
func blade(id: int, part: String, at: Vector3, plane: Plane, way: Vector3) -> void:
	var z: Zombie = all.get(id)
	if z == null or z.body == null or BossEntrance.shut(z, _now()):
		return
	_gash(z.body, part, at, plane, way)
	var back := z.body.transform().affine_inverse()
	_last_hits[id] = {"part": part, "way": way, "point": at, "w": KATANA, "t": _clock, "cut": back * plane, "at": back * at}


## The own chainsaw is in zombie `id` since `since` s: the groove grows along the bar, and the body shakes. `fresh` = the first report of this bite.
func saw(id: int, part: String, at: Vector3, plane: Plane, way: Vector3, since: float, fresh: bool) -> void:
	var z: Zombie = all.get(id)
	if z == null or z.body == null or BossEntrance.shut(z, _now()):
		return
	var back := z.body.transform().affine_inverse()
	var last: Dictionary = _last_hits.get(id, {})
	if fresh or not last.has("cut"):
		_last_hits[id] = {"part": part, "way": -_world.player.forward(), "point": at, "w": Arsenal.CHAINSAW, "t": _clock, "cut": back * plane, "at": back * at}
	else:      # the groove stays where it began
		last.t = _clock
	_rip(z.body, part, at, _world.player.forward(), way, since)


## One tenth of a second of the chain in a body: `d` = the look of who saws, `along` = the line of the bar.
func _rip(body: ZombieBody, part: String, at: Vector3, d: Vector3, along: Vector3, since: float) -> void:
	var side := Vector3.UP.cross(d).normalized()
	body.flinch(part, side * (1.0 if randf() < 0.5 else -1.0) + d * 0.3, 0.55)
	if Options.opts.lessGore:
		_effects.blood(at, -d, Arsenal.blood(Arsenal.CHAINSAW))
		return
	# from the middle of the bar to both sides
	var far := minf(0.15, 0.03 + 0.4 * since)
	horde.wound(body, at + along * (far if fposmod(since * 10.0, 2.0) < 1.0 else -far) * body.size, part, 0.036)
	var out := (Vector3.DOWN * 0.45 - d).normalized()
	var floor_y := _effects.floor_under(at)
	_effects.particles({"n": 16, "p": at, "jitter": 0.04, "dir": out, "cone": 0.31, "speed": [2.0, 6.5], "tile": ZombieEffects.Tile.DROP, "color": 0x5a0808, "size": 0.016, "life": 1.5, "gravity": 1.0, "drag": 0.35, "stretch": 0.035,
		"floor": floor_y, "stain": true, "hold": true})
	_effects.particles({"n": 5, "p": at, "jitter": 0.04, "dir": (out + Vector3.UP * 0.7).normalized(), "cone": 0.6, "speed": [1.5, 4.5], "tile": ZombieEffects.Tile.CHIP, "color": 0x7a1512, "size": [0.024, 0.018], "life": 1.3, "gravity": 1.0, "drag": 0.4,
		"spin": 12.0, "hold": true})
	_effects.particles({"n": 2, "p": at, "v": out * 0.9, "spread": 0.5, "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a0808, "alpha": 0.45, "size": [0.06, 0.34], "life": 0.4, "drag": 4.0})
	if randf() < 0.35:
		horde.throw("gib_chunk_%d" % (randi() % 4), at + ZombieHorde._any() * 0.05, out * randf_range(1.5, 3.5) + Vector3(0, randf_range(0.8, 2.2), 0), randf_range(0.22, 0.42))


## A line of small wounds along the edge, and the blood that it throws out.
func _gash(body: ZombieBody, part: String, at: Vector3, plane: Plane, way: Vector3) -> void:
	var along := (way - plane.normal * way.dot(plane.normal)).normalized()
	body.flinch(part, way, 1.3)
	if Options.opts.lessGore:
		_effects.blood(at, along, Arsenal.blood(KATANA))
		return
	for i in 4:
		horde.wound(body, at + along * (0.055 * i - 0.05) * body.size, part, 0.034)
	_spray(at, along)


func _spray(at: Vector3, way: Vector3) -> void:
	var floor_y := _effects.floor_under(at)
	_effects.particles({"n": 34, "p": at, "jitter": 0.07, "dir": (way + Vector3.UP * 0.25).normalized(), "cone": 0.42, "speed": [1.5, 6.5], "tile": ZombieEffects.Tile.DROP, "color": 0x5a0808, "size": 0.018, "life": 1.7,
		"gravity": 1.0, "drag": 0.35, "stretch": 0.03, "floor": floor_y, "stain": true, "hold": true})
	_effects.particles({"n": 5, "p": at, "jitter": 0.05, "v": way * 1.2, "spread": 0.8, "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a0808, "alpha": 0.5, "size": [0.08, 0.45], "life": 0.45, "drag": 4.0})


## The plane of a blade divides the body of a dead zombie. False: it did not go through it.
func _divide(z: Zombie, body: ZombieBody, b: Dictionary) -> bool:
	var o := Vector3(b.o[0], b.o[1], b.o[2])
	var d := Vector3(b.d[0], b.d[1], b.d[2])
	var plane := Katana.plane_of(o, d, b.a)
	var way := Katana.way_of(d, b.a)
	var last: Dictionary = _last_hits.get(z.id, {})
	var at := Vector3.INF
	if last.has("cut") and _clock - last.t < FRESH:      # where the own blade went in, also when the body moved on meanwhile
		plane = body.transform() * (last.cut as Plane)
		at = body.transform() * (last.at as Vector3)
	else:
		var least := INF
		for p in body.parts:
			if body.gone(p.part):
				continue
			var ends := body.capsule(p)
			var middle := (ends[0] + ends[1]) / 2.0
			var off := absf(plane.distance_to(middle)) + (0.0 if p.part in ["chest", "pelvis", "head"] else 0.15)
			if off < least:
				least = off
				at = plane.project(middle)
				if off > p.r:                     # the others see it some ms later: the same angle, through the body
					at = middle
		if not at.is_finite():
			return false
		plane = Plane(plane.normal, at)
		_spray(at, way)
	var pieces := horde.slice(body, plane, at, way)
	if pieces.is_empty():
		return false
	_open_wound(pieces, at, plane, way)
	return true


## What flies out of a body that a blade divided.
func _open_wound(pieces: Array[ZombieBody], at: Vector3, plane: Plane, way: Vector3) -> void:
	for i in 3:
		horde.throw("gib_chunk_%d" % (randi() % 4), at + ZombieHorde._any() * 0.08, way * randf_range(1.5, 4.0) + plane.normal * randf_range(-1.0, 1.0) + Vector3(0, randf_range(0.6, 2.2), 0), randf_range(0.35, 0.65))
	var floor_y := _effects.floor_under(at)
	_effects.particles({"n": 40, "p": at, "jitter": 0.14, "dir": Vector3.UP, "cone": 1.2, "speed": [0.8, 3.4], "tile": ZombieEffects.Tile.DROP, "color": 0x4a0707, "size": 0.02, "life": 1.8, "gravity": 1.0, "drag": 0.3,
		"stretch": 0.02, "floor": floor_y, "stain": true, "hold": true})
	# it runs out of them where they lie
	for b in pieces.slice(0, 3):
		get_tree().create_timer(randf_range(0.7, 1.1)).timeout.connect(func() -> void:
			if b in horde.corpses and b.cut:
				var under := _effects.floor_under(b.middle() + Vector3(0, 0.3, 0))
				if under > -INF:
					_effects.stain(Vector3(b.middle().x, under, b.middle().z), ZombieEffects.Mark.BLOOD_A if randf() < 0.5 else ZombieEffects.Mark.BLOOD_B, randf_range(0.6, 1.1)))


## The own blade goes through the dead that lie or still fall: they are cut once more. True = it met one.
func slice_dead(o: Vector3, d: Vector3, plane: Plane, way: Vector3, rule: Dictionary) -> bool:
	var met := false
	for body in horde.lying(o, float(rule.reach) + 1.0):
		var at := Vector3.INF
		for i in 9:
			var turn := lerpf(-rule.half, rule.half, i / 8.0)
			var ray := (d * cos(turn) + way * sin(turn)).normalized()
			for p in body.parts:
				var ends := body.capsule(p)
				var far := Actor.ray_capsule(o, ray, ends[0], ends[1], p.r)
				if far >= 0.0 and far <= rule.reach:
					at = o + ray * far
			if at.is_finite():
				break
		if not at.is_finite():
			continue
		met = true
		if Options.opts.lessGore:
			_effects.blood(at, way, Arsenal.blood(KATANA))
			continue
		_spray(at, way)
		_effects.sound("z_limb", at, 0.7)
		var pieces := horde.slice(body, plane, at, way)
		if pieces:
			_open_wound(pieces, at, plane, way)
	return met


## A place at the hand of zombie `id`, for the sparks of a blade.
func near_hand(id: int) -> Vector3:
	var z: Zombie = all.get(id)
	return z.body.joint("hand_r") if z and z.body else Vector3.INF


## A good block threw it back.
func thrown_back(id: int) -> void:
	var z: Zombie = all.get(id)
	if z == null:
		return
	if z.body:
		z.body.flinch("chest", Vector3(sin(z.yaw), 0, cos(z.yaw)), 1.8)
	if _mine(z) and not z.boss():
		brain.stagger(z, 0.55)


## A blast at `at`: it throws the bodies of those who die of it.
func blast(at: Vector3, _radius := 0.0, _own := false) -> void:
	burrows.blast(at)
	_blast = at
	_blast_t = _clock


## The zombies within `reach` of `at` that a vehicle can hit: {id, feet, velocity, crouched, kg, r, heavy}.
func car_bodies(at: Vector3, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in all:
		var z := all[id]
		if z.body and BossEntrance.over(z, _now()) and z.draw.distance_squared_to(at) <= reach * reach:
			out.append({"id": id, "feet": z.draw, "velocity": z.velocity, "crouched": z.crawls() or z.mode == Mode.DEAD or z.climb != null and not z.climb.is_out(), "kg": float(z.kind.kg), "r": float(z.kind.r),
				"heavy": ZombieKinds.HEAVY_BOSS if z.boss() else ZombieKinds.HEAVY_FAT if z.k == ZombieKinds.FAT else 1.0})
	return out


## Where the dead lie within `reach` of `at`.
func lying(at: Vector3, reach: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for body in horde.corpses:
		if body.lies.distance_squared_to(at) <= reach * reach:
			out.append(body.lies)
	return out


## A vehicle hit zombie `id`, which goes with the velocity `push`: what is seen at once. When `damage` kills it, it falls now and not when
## the server says so; if the server says nothing, it stands there again.
func run_over(id: int, push: Vector3, at: Vector3, damage: float, armour: bool) -> void:
	var z: Zombie = all.get(id)
	if z == null or z.body == null:
		return
	var way := push.normalized()
	_effects.blood(at, way, 0.6)
	_last_hits[id] = {"push": push, "t": _clock}
	if damage >= z.hp and not z.boss():
		_collapse(z, z.body, false, armour)
		z.body = null
		z.ghost = GHOST_S
		if _mine(z):
			brain.fell(z, Vector3.ZERO)
		return
	z.body.flinch("chest", way, 1.8)
	_fell(z, push)


## The page that moves a zombie lets it fall after the hit of a vehicle.
func _fell(z: Zombie, push: Vector3) -> void:
	if not _mine(z) or z.mode == Mode.AIR or z.felled > 0.0 or z.climb:
		return
	if z.boss():
		brain.stagger(z, 0.35)
	elif not z.crawls():
		brain.fell(z, push)


## The living bosses of the wave of `siege_` for the HUD: [{name, hp, max}].
func bosses(siege_: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if siege_.st == "wave":
		for id: float in siege_.get("boss", []):
			var z: Zombie = all.get(int(id))
			if z:
				var key := z.title_key()
				_seen_bosses[z.id] = key
				out.append({"id": z.id, "name": I18n.text(key), "hp": z.hp, "max": z.most, "shut": BossEntrance.shut(z, _now())})
			elif _seen_bosses.has(int(id)):          # dead: an empty bar until the server says who is left
				out.append({"id": int(id), "name": I18n.text(_seen_bosses[int(id)]), "hp": 0.0, "max": 1.0})
	return out


func stats() -> Dictionary:
	var eye := _world.player.position
	var near := all.values().filter(func(z: Zombie) -> bool: return z.draw.distance_to(eye) < 60.0)
	near.sort_custom(func(a: Zombie, b: Zombie) -> bool: return a.draw.distance_squared_to(eye) < b.draw.distance_squared_to(eye))
	return {"siege": state, "assaults": assaults, "burrows": burrows.stats(), "near": near.slice(0, 12).map(func(z: Zombie) -> Array: return [z.id, z.k, z.mode, ZombieBrain.rounded(z.draw), z.hp, z.lost, z.own, z.act]), "residents": all.values().filter(func(z: Zombie) -> bool: return z.act >= 0).map(func(z: Zombie) -> Array: return [z.id, z.act, ZombieBrain.rounded(z.draw), snappedf(z.yaw, 0.01)]), "zombies": all.size(), "own": _own().size(), "corpses": horde.corpses.size(), "ragdolls": horde.falling().size(), "gibs": horde.gibs.size(), "acid": acid.drops.size() + acid.pools.size(),
		"ready": horde.ready_to_draw, "ways": ways.places, "doors": doors.stats()}


## What the use key does at a door that the dead strike.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	return doors.usable(from, to) if doors else {}


func set_shadows(on: bool) -> void:
	horde.shadows = on


func clear() -> void:
	for id: int in all.keys():
		_drop(all[id])
	horde.clear()
	riders.take_all([])
	heaves.take_all([])
	acid.clear()
	_specialists.clear()
	dodges.clear()
	burrows.clear()
	doors.clear()
	signs.clear()
	assaults.clear()
	_sinking.clear()
	_leads = false
	_voices.clear()
	_last_hits.clear()
	_sent.clear()
	_daze = 0.0
	_torch = false
	state = IDLE.duplicate()
	ways.clear()
	siege_changed.emit(state)
	_hud_state()


# ---------------------------------------------------------------- the zombies

func add(e: Dictionary) -> void:
	if all.has(int(e.id)):
		return
	var z := Zombie.new(e)
	if z.specialist:
		z.name = ""    # one role label, even if a field arrival has a name
		_specialists.members.append(z)
	all[z.id] = z
	if e.get("dg"):
		dodges.start(z, e.dg)
	if z.mode == Mode.RISE:
		z.time = INF              # its climb ends it
		if z.burrow and _leads and not _told:
			z.leads = true
			_leads = false


## The clock of the server, INF = not known yet.
func _now() -> float:
	return _net.server_time() if _net else INF


## s since the start of its climb by the clock of the server.
func _climbed(z: Zombie) -> float:
	if z.up == 0.0 or _net == null:
		return z.rose
	var now := _now()
	return maxf(0.0, now - z.up) if is_finite(now) else 0.0


## Those that come out of the ground now.
func climbing() -> Array[Zombie]:
	var out: Array[Zombie] = []
	for id in all:
		if all[id].climb:
			out.append(all[id])
	return out


## The body of a zombie, as soon as the models are here.
func _body(z: Zombie) -> ZombieBody:
	if z.ghost > 0.0:
		return null
	if z.body or not horde.ready_to_draw:
		return z.body
	z.body = horde.create(z.k, z.look, z.specialist)
	if z.body == null:
		return null
	z.body.position = z.draw
	z.body.yaw = z.yaw
	if z.lost and not Options.opts.lessGore:
		horde.set_lost(z.body, z.lost)
	z.fresh = false
	return z.body


## More models came: who has the body of another kind or of his family until then gets his own.
func _change_bodies(_rig: String) -> void:
	for id in all:
		var z := all[id]
		if z.body and z.mode != Mode.DEAD and horde.stands_in(z.body, z.k, z.specialist):
			horde.dispose(z.body)
			z.body = null


## It comes out of the ground in this frame.
func _climb(z: Zombie, delta: float) -> void:
	z.rose += delta
	if z.climb == null:
		_start_climb(z)
	var c := z.climb
	var since := _climbed(z)
	var climbs := c.at(since)
	_stand_in_hole(z)
	z.velocity = Vector3.ZERO
	if z.body:
		z.body.pose(c.clip, c.time)
		_soil_falls(z, delta)
	if not climbs and _mine(z):
		_stand_up(z)
		z.cooldown = maxf(z.cooldown, 0.5 if z.kind.has("run") else 0.3)
		brain.set_mode(z, Mode.WALK)


## Soil lies on it and runs off, most of it when it shakes.
func _soil_falls(z: Zombie, delta: float) -> void:
	var c := z.climb
	var environment := _world.module(&"environment")
	z.body.shine = EYES * environment.night if environment and environment.get("night") != null and c.phase > ZombieClimb.Phase.HAND else 0.0
	z.body.soil = lerpf(SOIL.x, SOIL.y, c.time / c.steps[-1].length) if c.clip == "Shake" else SOIL.x if c.phase < ZombieClimb.Phase.STANDS else SOIL.y
	z.soil_in -= delta
	if z.soil_in > 0.0 or z.draw.distance_to(_effects.ears()) > ZombieBurrows.FINE:
		return
	z.soil_in = 0.125
	for bone: String in ["lowerarm_l", "lowerarm_r", "head"]:
		var at := z.body.joint(bone)
		if at.y > z.hole.origin.y:
			_effects.particles({"n": 1, "p": at, "jitter": 0.12, "dir": Vector3.DOWN, "cone": 0.7, "speed": [0.1, 0.7], "tile": ZombieEffects.Tile.CHIP, "color": 0x3b2c1d, "size": 0.03, "life": 0.8, "gravity": 1.0, "drag": 0.3, "hold": true, "floor": z.hole.origin.y})


## The climb is over.
func _stand_up(z: Zombie) -> void:
	z.climb = null
	if z.body:
		z.body.soil = SOIL.y
		z.body.shine = 0.0
		z.body.lean = Basis.IDENTITY
		z.body.stop()


func _start_climb(z: Zombie) -> void:
	z.climb = ZombieClimb.new(z.kind.id, z.id, z.look, burrows.start_of(z))
	if z.ready:
		z.climb.fit(z.ready - z.up)
	for s: float in z.stops:
		z.climb.hold(s)
	if z.turned < INF:
		z.climb.lose(0, z.lost, z.turned, true)
	if z.burrow and burrows.start_of(z) <= ZombieClimb.Start.FIRST:
		burrows.break_crust(z.burrow, z.climb.crust())
	z.shown = Mode.RISE
	z.hole = Transform3D(Basis.IDENTITY, z.position)
	if z.burrow == 0 and not z.ready and _climbed(z) < 1.0:
		_break_ground(z.position)


## Its place on the ground: the root goes ahead from the middle of the hole and leans with the ground until it stands.
func _stand_in_hole(z: Zombie) -> void:
	var b: ZombieBurrows.Burrow = burrows.all.get(z.burrow)
	if b and b.stands:
		z.hole = b.place
	elif _mine(z) and z.landed:
		z.hole.origin.y = z.position.y
	var up := z.hole.basis.y
	var angle := Vector3.UP.angle_to(up)
	var lean := Basis(Vector3.UP.cross(up).normalized(), minf(angle, ZombieClimb.STEEP)) if angle > 0.01 else Basis.IDENTITY
	var out := z.climb.out
	z.draw = z.hole.origin + lean * (Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * out)
	z.position = z.draw
	if z.body:
		z.body.lean = lean.slerp(Basis.IDENTITY, smoothstep(0.0, 1.0, out / maxf(z.climb.reach(), 0.1)))


func _break_ground(at: Vector3) -> void:
	_effects.sound("z_dig", at)
	_effects.particles({"n": 26, "p": at, "jitter": 0.4, "dir": Vector3.UP, "cone": 0.8, "speed": [1.5, 4.0], "tile": ZombieEffects.Tile.CHIP, "color": 0x3b2c1d, "size": 0.05, "life": 1.6, "gravity": 1.0, "drag": 0.4,
		"hold": true, "floor": at.y})
	_effects.particles({"n": 10, "p": at, "jitter": 0.5, "spread": 0.8, "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a4a38, "alpha": 0.5, "size": [0.3, 1.4], "life": 1.6, "drag": 2.0})


## Who is still in the hole when the server takes it away sinks back.
func _sink(z: Zombie) -> void:
	if z.climb == null:               # it stood: it goes the way back, down into the ground
		z.climb = ZombieClimb.new(z.kind.id, z.id, z.look)
		z.hole = Transform3D(Basis.IDENTITY, z.draw - Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * z.climb.reach())
		z.burrow = 0
		z.time = z.climb.length()
		_break_ground(z.hole.origin)
	else:
		z.time = _climbed(z)
	z.rose = 0.0
	_sinking.append(z)


func _move_sinking(delta: float) -> void:
	for i in range(_sinking.size() - 1, -1, -1):
		var z := _sinking[i]
		z.rose += delta
		if z.climb.sink(z.time, z.rose):
			_stand_in_hole(z)
			z.body.pose(z.climb.clip, z.climb.time)
			horde.move(z.body, delta, z.draw, z.yaw)
		else:
			horde.dispose(z.body)
			_sinking.remove_at(i)


## The zombie is no more; its body is the matter of the caller.
func _drop(z: Zombie) -> void:
	if z.specialist:
		_specialists.members.erase(z)
		if _role_label and _specialists.members.is_empty():
			_role_label.hide()
	if z.tag:
		z.tag.queue_free()
		z.tag = null
	all.erase(z.id)
	riders.list.erase(z.id)              # the server says nothing of the place of a dead one
	heaves.list.erase(z.id)
	_sent.erase(z.id)
	_last_hits.erase(z.id)
	_voices.gone(z.id)
	doors.gone(z.id)


func _mine(z: Zombie) -> bool:
	return _net == null or (z.own == _net.my_id and not z.idles())


func _own() -> Array[Zombie]:
	var out: Array[Zombie] = []
	for id in all:
		if _mine(all[id]):
			out.append(all[id])
	return out


func _say(event: Dictionary) -> void:
	if _net:
		_net.send(event)


# ---------------------------------------------------------------- attacks on all pages

## The pictures and the sounds of an attack.
func _show(z: Zombie, a: int) -> void:
	var body := _body(z)
	var title: String = "CrawlAttack" if z.crawls() and a == Attack.BITE else ZombieKinds.CLIPS[a]
	var rate: float = z.kind.get("rate", 1.0)
	if body and a != Attack.LEAP and not (z.mode == Mode.BASH and body.has("CarPress")):      # at a vehicle it goes on with its fists
		body.play(title if body.has(title) else "AttackR", rate, 0.1)
	var at := z.draw + Vector3(0, z.height() * 0.85, 0)
	var d := at.distance_to(_effects.ears())
	if z.specialist and d < 28.0:
		ZombieSpecialists.wind_up(z, a, at, _effects)
	match a:
		Attack.SCREAM:
			var siren := z.k == ZombieKinds.SIREN
			var cry := "boss_siren_scream" if siren else "z_scream"
			if z.specialist in ["incubus", "witch"]:
				cry = "z_sp_" + z.specialist
			_effects.sound(cry, at)
			var near := maxf(0.0, 1.0 - d / 22.0)
			if near > 0.0:
				_effects.deafen(near * (0.7 if siren else 0.35))
				daze(near * (1.0 if siren else 0.45))
		Attack.ROAR:
			_voices.roar(at)
			daze(maxf(0.0, 0.4 - d / 60.0))
		Attack.SPIT:
			_effects.sound("z_sp_gas" if z.specialist == "gas" else "boss_glutton_spit", at)
		Attack.LEAP:
			_effects.sound("z_sp_" + z.specialist if z.specialist in ["frog", "jumper"] else "z_leap", at)
		_:
			var cry: String = "z_bite" if a == Attack.BITE else z.kind.cry
			if a == Attack.BITE and z.specialist == "chainsawhead":
				cry = "z_sp_saw"
			elif a == Attack.BITE and z.specialist == "succubus":
				cry = "z_sp_succubus"
			elif a == Attack.SLAM and z.specialist == "pinhead":
				cry = "z_sp_pinhead"
			_effects.sound(cry, at)
			var contact: float = brain.clip_info(z, title).hit / rate
			_effects.sound("z_swing", at, 1.0, maxf(0.0, contact - 0.1))
			if a == Attack.SLAM:
				get_tree().create_timer(contact).timeout.connect(_slam.bind(z.id))


func _slam(id: int) -> void:
	var z: Zombie = all.get(id)
	if z == null:
		return
	var p := z.draw + Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * 1.4
	_effects.sound("boss_brute_slam", p)
	_effects.quake(p, 0.55)
	_effects.particles({"n": 26, "p": p, "jitter": 0.6, "dir": Vector3.UP, "cone": 1.3, "speed": [1.0, 4.0], "tile": ZombieEffects.Tile.DUST, "color": 0x7a6a55, "alpha": 0.6, "size": [0.3, 1.5], "life": 1.2, "drag": 3.0})


## A scream blurs the view of the own player, 0..1.
func daze(k: float) -> void:
	_daze = minf(1.0, maxf(_daze, k))


func _move_daze(delta: float) -> void:
	if _daze <= 0.0:
		return
	_daze = maxf(0.0, _daze - delta / 2.5)
	_world.player.punch += Vector2(sin(_clock * 17.0), sin(_clock * 23.0)) * 0.004 * _daze
	var hud := _world.module(&"hud")
	if hud and hud.has_method("grade") and (_net == null or _net.alive):
		hud.grade(0.6 * _daze, 0.12 * _daze)


# ---------------------------------------------------------------- the clips of the moment

func _animate(z: Zombie, delta: float) -> void:
	var body := z.body
	if z.how == ZombieKinds.How.DIG and z.mode == Mode.RISE:
		_climb(z, delta)
	elif z.how == ZombieKinds.How.DIG:      # it is out: who gets up later does not climb again
		z.how = ZombieKinds.How.FIELD
		if z.climb:
			_stand_up(z)
	if body == null:
		return
	body.velocity = z.velocity
	if (brain.scenes or z.held) and _show_pull(z, delta):
		return
	var speed := Vector2(z.velocity.x, z.velocity.z).length()
	var low := z.crawls()
	if z.shown != z.mode:
		_enter(z)
	if z.ready > 0.0:
		BossEntrance.step(z, _now(), _effects)
	match z.mode:
		Mode.HIDDEN:
			var stands := z.how == ZombieKinds.How.STAND
			if z.stroll and speed > 0.05:
				_go(z, z.walk, speed)
				return _drawn(z, delta, speed)
			if z.act >= Act.WANDER:
				body.loop(_rest(z), 0.92 + (z.look % 16) / 100.0)
				return _drawn(z, delta, speed)
			body.loop("Weep" if stands and z.k == ZombieKinds.SCREAMER and body.has("Weep") else "Hide" if not stands and body.has("Hide") else "Idle1")
		Mode.DEAD:
			body.loop("LieBack", 1.0, 0.0 if z.how == ZombieKinds.How.DEAD else 0.2)
		Mode.BASH:
			if not doors.pose(z) and not brain.walls.pose(z, delta, _mine(z)):
				body.stop(0.15)
				_beat_car(z, delta)
		Mode.AIR:
			if not brain.walls.pose(z, delta, _mine(z)):
				if z.specialist in ["frog", "jumper"] and not z.hop.get("falls", false):
					ZombieSpecialists.fly(z, delta, _mine(z))
				else:
					# Lurkers can jump at a target in 0.49 to 0.675 s. A hop
					# over an obstacle takes 0.95 s. Only observers need an estimate.
					var duration := 0.58 if z.kind.has("leap") else 0.95
					body.flight(z.hop.get("t", -1.0) if _mine(z) else -1.0, delta, duration)
		Mode.CHARGE:
			_go(z, "Charge", speed)
		Mode.EAT:
			body.loop("Eat" if body.has("Eat") else "Idle1")
		Mode.RISE, Mode.STAGGER:
			if body.base == null:
				body.loop("CrawlIdle" if low else "Idle1")
		Mode.IDLE:
			body.loop("CrawlIdle" if low else "Weep" if z.k == ZombieKinds.SIREN and not z.rage and body.has("Weep") else "Idle1" if z.look & 1 else "Idle2")
		_:
			if low:
				_go(z, "Crawl", speed)
			elif z.k == ZombieKinds.SIREN:
				_go(z, "SirenRun" if z.mode == Mode.RUN else "Walk1" if speed < 0.8 else "Walk3", speed)
			else:
				_go(z, ZombieSpecialists.stride(z, speed) if z.specialist else z.walk, speed)
	_drawn(z, delta, speed)


## A body that is not near can keep its clip for some frames: it only goes on.
func _waits(z: Zombie, eye: Vector3) -> bool:
	return z.body != null and z.shown == z.mode and z.dodge == null and z.climb == null and z.held == "" and z.ready == 0.0 \
		and z.how != ZombieKinds.How.DIG and z.draw.distance_squared_to(eye) > _inner * _inner * horde.zoom * horde.zoom


## How near a zombie must be to go in full.
func _crowd_radius(eye: Vector3) -> float:
	if all.size() <= MANY:
		_inner = CLOSE
		return CLOSE
	var far := PackedFloat32Array()
	for id in all:
		far.append(all[id].draw.distance_squared_to(eye))
	far.sort()
	_inner = clampf(sqrt(far[INNER_ONES]) / horde.zoom, INNER, CLOSE)
	return clampf(sqrt(far[FULL_ONES]) / horde.zoom, TIGHT, CLOSE)


## No door: it stands at a vehicle and beats on it.
func _beat_car(z: Zombie, delta: float) -> void:
	z.body.loop("CarPress" if z.body.has("CarPress") else "CrawlIdle" if z.crawls() else "Idle1")
	z.beat_in -= delta
	if z.beat_in <= 0.0:
		z.beat_in = randf_range(1.0, 1.7)
		_effects.sound("z_door", z.draw + Vector3(0, 1.1, 0), 0.5, 0.0, randf_range(1.0, 1.2))


## What plays when the file of the clips does not have those of a pull.
const PULL_CLIPS := {"CarPress": "Bash", "CarOpen": "AttackBoth", "CarDrag": "AttackBoth", "GroundPin": "Eat", "KnockedBack": "Stagger"}


## The module of the pulls out of cars, or null.
func _pulls() -> CarPulls:
	var vehicles := _world.module(&"vehicles")
	return vehicles.get("pulls") if vehicles else null


## Where a pull wants zombie `id` (ZombieBrain.pulled).
func _door_or_scene(id: int) -> Dictionary:
	var pulls := _pulls()
	var p := pulls.of_zombie(id) if pulls else null
	if p == null:
		return {}
	if p.st == CarPulls.St.WARN:
		var spot := pulls.door_spot(p)
		spot.walk = true
		return spot
	var pose := pulls.zombie_pose(p)
	return pose if pose.has("at") else {}


## The scene is the same on all pages: the clock of the server moves it, not the poses of the page that owns this zombie.
func _pull(z: Zombie) -> void:
	var to := _door_or_scene(z.id)
	if to.is_empty() or to.get("walk", false):
		return
	z.draw = to.at
	z.position = to.at
	z.yaw = to.yaw
	z.velocity = Vector3.ZERO


## The clip of a pull at its time. False = no pull has this zombie.
func _show_pull(z: Zombie, delta: float) -> bool:
	var pulls := _pulls()
	var p := pulls.of_zombie(z.id) if pulls else null
	var pose := pulls.zombie_pose(p) if p and z.mode != Mode.DEAD and z.mode != Mode.STAGGER else {}
	if pose.is_empty():
		if z.held:
			z.held = ""
			z.body.stop(0.2)
		return false
	var clip: String = pose.clip if z.body.has(pose.clip) else PULL_CLIPS[pose.clip]
	z.held = pose.clip
	if z.body.has(clip):
		z.body.pose(clip, pose.t, 0.12)
	z.shown = z.mode
	_drawn(z, delta, 0.0)
	return true


## The own player sits in a slow car: the dead stand round it. One of them has him, or he just got free: they keep off.
func _see_car() -> void:
	var vehicles := _world.module(&"vehicles")
	var seats: VehicleSeats = vehicles.get("seats") if vehicles else null
	var pulls := _pulls()
	brain.spares = pulls != null and pulls.keeps_off()
	var v: Vehicle = seats.v if seats else null
	brain.armoured = v != null and v.kind.armour
	brain.wagon = v
	if v == null or v.st != 0 or v.velocity.length() > CarRing.SLOW:
		brain.ring = null
		return
	var ring := CarRing.of(v, seats.s)
	ring.opens = pulls != null and not pulls.warning(v.c).is_empty()
	ring.share(all, func(z: Zombie) -> bool: return _mine(z) and not riders.has(z.id), brain.ring, func(slot: int) -> bool: return riders.on(v.c, slot) == 0)
	brain.ring = ring


## It climbs on a vehicle, is up, falls: `riders` has the scene. Over: it lies where it landed and gets up.
func _on_mount(z: Zombie, ev: Dictionary) -> void:
	riders.take(ev)
	z.up_for = 0.0
	if int(ev.st) < 3:
		z.attack = {}
		z.dodge = null
		z.velocity = Vector3.ZERO
		return
	var at := VehicleKind.vec(ev.p) if ev.get("p") is Array else z.draw
	z.position = Vector3(at.x, z.draw.y, at.z)
	z.draw = z.position
	z.aside = Vector3.ZERO
	z.landed = false
	z.held = ""
	if z.body:
		z.body.lean = Basis.IDENTITY
	z.time = brain.clip_info(z, "GetUpBack").dur
	brain.set_mode(z, Mode.RISE)
	z.shown = Mode.DEAD                 # it gets up from its back


## A Brute at a vehicle: `heaves` has the scene. Broken off by fire or gas: he staggers.
func _on_heave(z: Zombie, ev: Dictionary) -> void:
	var before := z != null and heaves.has(z.id)
	heaves.take(ev)
	if z == null:
		return
	if int(ev.st) == 0:
		z.attack = {}
		z.velocity = Vector3.ZERO
		var vehicles := _world.module(&"vehicles")
		var v: Vehicle = vehicles.seats.v if vehicles and vehicles.get("seats") else null
		if v and v.c == int(ev.c) and int(ev.do) == 0:
			vehicles.pulls.land_beside(v.c, v.basis.x * -float(ev.side) * Vector3(1, 0, 1))
	elif int(ev.st) == 1 and before:
		_put_down(z)
		if _mine(z):
			brain.stagger(z, 1.6)


## He stands on his own feet again where the scene left him.
func _put_down(z: Zombie) -> void:
	z.position = z.draw
	z.held = ""
	z.landed = false
	z.asked = brain.clock + 3.0
	if z.body:
		z.body.lean = Basis.IDENTITY
		z.body.stop(0.2)


## The body of one that is on a vehicle or that heaves one, on all pages by the clock of the server.
func _ride(z: Zombie, delta: float, pose: Dictionary) -> void:
	if pose.is_empty():
		return
	var way: Vector3 = -pose.basis.z
	z.yaw = atan2(-way.x, -way.z)
	z.draw = pose.at
	z.position = z.draw
	z.velocity = Vector3.ZERO
	z.aside = Vector3.ZERO
	z.up_for += delta
	if riders.has(z.id) and _mine(z) and brain.ring and z.up_for > CarRing.GOES_ON and brain.clock - z.asked > ZombieBrain.ASK_S:
		_climb_on(z)
	if z.body == null:
		return
	z.body.lean = pose.basis * Basis(Vector3.UP, z.yaw).inverse()
	z.body.velocity = Vector3.ZERO
	z.held = pose.clip
	z.shown = z.mode
	if z.body.has(pose.clip):
		z.body.pose(pose.clip, pose.t, 0.15)
	horde.move(z.body, delta, z.draw, z.yaw)
	_voices.step(z, delta, 0.0)
	if z.name:
		_show_name(z, _effects.ears())


## From the hood to the roof, from the deck to the sight of the gun.
func _climb_on(z: Zombie) -> void:
	var v := brain.ring.car
	var slot := riders.slot_of(z.id)
	for row: Dictionary in CarRing.starts(v.kind.clips):
		if row.has("from") and slot in row.from and riders.on(v.c, row.slot) == 0:
			z.asked = brain.clock
			_say({"t": "mount", "z": z.id, "c": v.c, "s": row.slot, "f": row.f})
			return


## Its feet stay before the hulls, also when a vehicle comes to it.
func _keep_out(z: Zombie) -> void:
	var at := hulls.out(z.draw, z.height(), maxf(ZombieHulls.ROOM, z.kind.r))
	if at == z.draw:
		return
	z.draw = at
	if _mine(z):
		z.position = hulls.out(z.position, z.height(), maxf(ZombieHulls.ROOM, z.kind.r))


func _drawn(z: Zombie, delta: float, speed: float) -> void:
	var dodged := dodges.show(z)
	z.aside *= exp(-ZombieHulls.BACK * delta) if z.aside.length_squared() > 1e-5 else 0.0
	var previous := z.body.shot.time if z.specialist and z.body.shot else -1.0
	horde.move(z.body, delta, z.draw + z.aside, z.yaw)
	if previous >= 0.0 and z.body.visible:
		ZombieSpecialists.strike(z, previous, _effects)
	if not hulls.is_empty() and z.body.visible and z.mode != Mode.DEAD and z.held == "":      # who pulls somebody out reaches through the open door
		hulls.clear(z)
	if z.climb == null or z.climb.phase > ZombieClimb.Phase.HAND:      # the mouth is full of earth
		_voices.step(z, delta, 0.0 if dodged else speed)


func _go(z: Zombie, title: String, speed: float) -> void:
	if title != z.gait or z.body != z.gait_body or z.crawls() != z.gait_low:
		if z.specialist == "sprinter" and title == "Run2" and z.gait != title:
			_effects.sound("z_sp_sprinter", z.draw + Vector3.UP * 1.4)
		z.gait = title
		z.gait_body = z.body
		z.gait_low = z.crawls()
		z.gait_clip = z.body.rig.gait(title, ["Crawl"] if z.gait_low else z.kind.walk)
		z.gait_speed = z.body.info(z.gait_clip).get("speed", 0.0)
	var rate := clampf(speed / z.gait_speed, 0.35, 2.4) if z.gait_speed > 0.0 else 1.0
	if z.specialist:
		ZombieSpecialists.gait(z.body, z.gait_clip, rate)
	else:
		z.body.leave_landing(rate)
		z.body.loop(z.gait_clip, rate)


func _enter(z: Zombie) -> void:
	var was := z.shown
	z.shown = z.mode
	z.wall_t = -1.0
	z.blow = 0
	z.seen = null
	if was == Mode.AIR and z.mode in [Mode.RUN, Mode.WALK] and z.body.base and z.body.base.clip == "Leap":
		# The owner already starts the landing in ZombieBrain._fly().
		if not _mine(z) and z.body.shot == null and z.body.has("LeapLand"):
			z.body.play("LeapLand", 1.0, 0.05)
		if z.specialist in ["frog", "jumper"]:
			ZombieSpecialists.land(z, _effects)
	if was == Mode.BASH or was == Mode.AIR and z.body.shot and z.body.shot.clip in ZombieWalls.CLIPS:
		z.body.stop(0.15)
	match z.mode:
		Mode.CHARGE:
			_effects.sound("boss_brute_charge", z.draw)
		Mode.STAGGER:
			if was == Mode.CHARGE and z.specialist == "pinhead":
				ZombieSpecialists.land(z, _effects)
			z.body.play("Stagger", 1.0, 0.06)
		Mode.DEAD:
			if was >= 0 and z.body.has("CarFold"):      # a vehicle knocked it down
				z.body.play("CarFold", 1.0, 0.07)
		Mode.RISE:
			if was == Mode.DEAD:
				z.body.play("GetUpBack", 1.0, 0.0)


# ---------------------------------------------------------------- hits

func _on_hurt(z: Zombie, ev: Dictionary) -> void:
	var body := _body(z)
	var own: bool = _net != null and int(ev.by) == _net.my_id
	var loss: float = z.hp - ev.hp
	z.hp = ev.hp
	var lost := int(ev.lost)
	var cut := lost & ~z.lost
	var part := int(ev.part)
	if z.k == ZombieKinds.SIREN and not z.rage:
		if _mine(z) and z.mode != Mode.AIR:
			brain.enrage(z)
		else:
			z.rage = true
	if own:
		_hit_mark(part == 1)
		if part == 1:
			heads += 1
	if z.mode == Mode.HIDDEN or z.mode == Mode.DEAD:
		z.woke = true
	if body:
		_wound(z, ev, own, cut, lost)
	z.lost = lost
	var climbs := z.climb != null and _hurt_in_hole(z, cut, loss, ev)
	if cut & ZombieKinds.LEGS and body and not z.kind.has("low") and not climbs:
		body.play("FallCrawl", 1.0, 0.08)
	if z.voice_in > 0.3 and randf() < (0.25 if z.boss() else 0.6):
		z.voice_in = randf_range(1.5, 4.0)
		_effects.sound(z.kind.get("hurt", "z_hurt"), z.draw + Vector3(0, z.height() * 0.8, 0))
	if int(ev.get("w", 0)) == RUN_DOWN and not cut:
		_fell(z, _last_hits.get(z.id, {}).get("push", Vector3.ZERO))
	elif _mine(z) and brain.walls.hurt(z, cut, loss):
		pass
	elif _mine(z) and not climbs and not z.boss() and z.mode != Mode.AIR and (cut or loss > 0.42 * z.most):
		brain.stagger(z, brain.clip_info(z, "FallCrawl").dur if cut & ZombieKinds.LEGS else 0.75)
	elif _mine(z) and z.k == ZombieKinds.BRUTE and loss >= BIG_HIT and not heaves.has(z.id) and z.mode in [Mode.WALK, Mode.CHARGE]:
		brain.stagger(z, 1.2)              # a rocket or C4 near him


## A hit in the climb does not push it out of the hole: it stops for a moment, or goes on without the lost part. False = it falls.
func _hurt_in_hole(z: Zombie, cut: int, loss: float, ev: Dictionary) -> bool:
	var since := _climbed(z)
	if ev.has("back"):
		z.climb.lose(cut, z.lost, ev.back, true)
		return true
	if ev.has("hold"):
		z.climb.hold(ev.hold)
		return true
	if cut and z.climb.lose(cut, z.lost, since) and z.body:
		z.climb.at(since)
		z.body.pose(z.climb.clip, z.climb.time, 0.12)
	elif cut & ZombieKinds.LEGS:
		return false
	elif loss > 0.42 * z.most and not _told and not z.boss():
		z.climb.hold(since)
	return true


func _wound(z: Zombie, ev: Dictionary, own: bool, cut: int, lost: int) -> void:
	var part: String = ZombieKinds.PARTS[clampi(int(ev.part), 0, 5)]
	var capsule: Dictionary = z.body.parts.filter(func(p: Dictionary) -> bool: return p.part == part)[0]
	var ends := z.body.capsule(capsule)
	var at := (ends[0] + ends[1]) / 2.0
	var way := Vector3.UP
	if own:
		way = _world.player.forward()
	else:
		var players := _world.module(&"players")
		var by: RemotePlayer = players.get_player(int(ev.by)) if players else null
		if by:
			way = Vector3(at.x - by.position.x, 0, at.z - by.position.z).normalized()
			z.body.flinch(part, way)
			if ev.get("b") is Dictionary:
				var d := Vector3(ev.b.d[0], ev.b.d[1], ev.b.d[2])
				if int(ev.get("w", 0)) == Arsenal.CHAINSAW:
					_rip(z.body, part, at - way * float(capsule.r), d, Katana.way_of(d, ev.b.a), fposmod(_clock, 0.4))
				else:
					_gash(z.body, part, at - way * float(capsule.r), Katana.plane_of(Vector3(ev.b.o[0], ev.b.o[1], ev.b.o[2]), d, ev.b.a), Katana.way_of(d, ev.b.a))
			else:
				if not Options.opts.lessGore:
					horde.wound(z.body, at, part)
				_effects.blood(at, way, Arsenal.blood(by.weapon))
	if cut and not Options.opts.lessGore:
		horde.set_lost(z.body, lost, true, way)
		_effects.sound("z_limb", at)


func _hit_mark(head: bool) -> void:
	var hud := _world.module(&"hud")
	if hud and hud.has_method("hit"):
		hud.hit()
	_effects.sound("ui_hit", null, 1.0 if head else 0.6)


func _on_die(z: Zombie, ev: Dictionary) -> void:
	var body := _body(z)
	var at := body.joint("spine_03") if body and z.climb else z.draw + Vector3(0, z.height() * 0.5, 0)
	var head := int(ev.part) == 1
	if _net and int(ev.by) == _net.my_id:
		kills += 1
	if body:
		_collapse(z, body, head, ev.get("gib", false), ev.b if ev.get("b") is Dictionary else {})
	if z.k != ZombieKinds.FAT:
		_effects.sound(z.kind.get("die", "z_death_f" if body and body.family == "fem" else "z_death"), at, 0.35 if head else 1.0)
	if z.boss():
		_effects.quake(at, 0.5)
		_title(I18n.text("siege.down", {"name": I18n.text(z.title_key())}), "win")
	_drop(z)


## The body of a dead zombie falls, or it bursts.
func _collapse(z: Zombie, body: ZombieBody, head: bool, gib: bool, cut := {}) -> void:
	var at := body.joint("spine_03") if z.climb else z.draw + Vector3(0, z.height() * 0.5, 0)
	body.position = z.draw + z.aside
	body.yaw = z.yaw
	var mild: bool = Options.opts.lessGore      # each body stays whole and falls
	if cut and not mild and not gib and z.k != ZombieKinds.FAT and not (z.climb and not z.climb.is_out()):
		body.velocity = z.velocity
		horde.set_lost(body, z.lost)
		if _divide(z, body, cut):
			_effects.sound("z_gore", at)
			_effects.sound("z_limb", at, 0.8)
			return
	if not mild:
		horde.set_lost(body, z.lost | (ZombieKinds.HEAD if head and not z.boss() else 0), true)
	if not mild and (gib or z.k == ZombieKinds.FAT):
		var fat := z.k == ZombieKinds.FAT
		horde.burst(at, 1.5 if fat else 1.0, fat)
		_effects.sound("z_fat_burst" if fat else "z_gore", at)
		if fat:
			_effects.quake(at, 0.3)
		horde.dispose(body)
	else:
		var last: Dictionary = _last_hits.get(z.id, {})
		if z.climb and not z.climb.is_out():
			horde.hang(body, z.climb.phase == ZombieClimb.Phase.BREAK)
		else:
			horde.die(body, last if last and _clock - last.t < FRESH else {"blast": _blast} if _clock - _blast_t < FRESH else {})
		if not mild:
			_effects.sound("z_gore" if head else "z_limb", at, 0.6)


# ---------------------------------------------------------------- the siege

func _title(text: String, mood := "", sub := "") -> void:
	var hud := _world.module(&"hud")
	if hud and hud.has_method("title"):
		hud.title(text, mood, sub)


func _hud_state() -> void:
	var hud := _world.module(&"hud") if _world else null
	if hud and hud.get("siege"):
		hud.siege.show_state(state)


func _on_siege(ev: Dictionary, first := false) -> void:
	if ev.has("sec"):
		_on_assault(ev, first)
		return
	if ev.st != "wave":
		_specialists.clear()
	var was := state
	state = ev
	siege_changed.emit(state)
	_hud_state()
	var fresh: bool = was.st != ev.st or was.wave != ev.wave
	if ev.st != "idle" and (first or (fresh and here())):
		horde.load_models()
		_effects.load_sounds()
	if first or not fresh or not here():
		return
	var score := I18n.text("siege.score", {"k": kills, "h": heads})
	match ev.st:
		"prep":
			kills = 0
			heads = 0
			light_lamp()
			_title(I18n.text("siege.warn"), "bad", I18n.text("siege.warnSub"))
			_effects.alarm("siege_warn")
			_effects.alarm("siege_start", 3.0)
		"wave":
			_begin_wave(ev, was)
		"rest":
			_title(I18n.text("siege.rest"), "", score)
			_effects.sound("siege_wave")
		"won":
			_title(I18n.text("siege.won"), "win", score)
			_effects.sound("siege_win")
		"lost":
			# `why`: somebody still lives, but nobody fought (`still`), or it took too long (`time`)
			_title(I18n.text("siege.lost"), "bad", I18n.text("siege.lost.%s" % ev.why) if ev.get("why") in ["still", "time"] else I18n.text("siege.lostSub", {"n": int(ev.wave), "all": int(ev.waves)}))
			_effects.sound("siege_lose")


func _begin_wave(ev: Dictionary, was: Dictionary) -> void:
	var names: Array[String] = []
	for b in bosses(ev):
		if not b.name in names:
			names.append(b.name)
	_title(I18n.text("siege.wave", {"n": int(ev.wave)}), "bad", (" %s " % I18n.text("siege.and")).join(names))
	_howl(was.get("from", []))
	if names:
		_effects.sound("siege_boss", null, 1.0, 2.5)


## An assault on a sector: the module `sectors` has its block, the bell and the titles of its end. `idle` = it goes on as numbers, or
## its end is over: nothing of it stays.
func _on_assault(ev: Dictionary, first: bool) -> void:
	var was: Dictionary = assaults.get(ev.sec, IDLE)
	signs.take(ev, _net.server_time() if _net else INF)
	if ev.st == "idle":
		assaults.erase(ev.sec)
		return
	assaults[ev.sec] = ev
	if not first and ev.st == "wave" and was.st != "wave":
		_leads = true
	var near := _far(ev) < float(ev.get("r", HERE))
	if near:
		_saw = ev.sec
		horde.load_models()
		_effects.load_sounds()
	if first or not near or (was.st == ev.st and was.wave == ev.wave):
		return
	match ev.st:
		"prep":
			kills = 0
			heads = 0
			light_lamp()
		"wave":
			_begin_wave(ev, was)
		"rest":
			_title(I18n.text("siege.rest"), "", I18n.text("siege.score", {"k": kills, "h": heads}))
			_effects.sound("siege_wave")
		"won":
			_effects.sound("siege_win")
		"lost":
			_effects.sound("siege_lose")


## The result of an assault for this player: the card, or the word for a witness.
func _on_assault_end(ev: Dictionary) -> void:
	var hud := _world.module(&"hud")
	if hud == null or not hud.has_method("card"):
		return
	var near := assaults.has(ev.sec) and _far(assaults[ev.sec]) < HERE
	if AssaultResult.is_witness(ev, _net.my_id, _saw == ev.sec, near, _net.alive):
		hud.card([I18n.text("war.witness")] as Array[String])
	elif near:
		var players := _world.module(&"players")
		var lines := AssaultResult.lines(ev, func(id: int) -> String:
			var p: RemotePlayer = players.get_player(id) if players else null
			return _net.player_name if id == _net.my_id else p.name if p else "?")
		if lines:
			hud.card(lines)
	_saw = ""


func _after(s: float, what: Callable) -> void:
	get_tree().create_timer(s).timeout.connect(what)


## The dead come in the dark: the lamp on the chest goes on by itself.
func light_lamp() -> void:
	var weapons := _world.module(&"weapons")
	var environment := _world.module(&"environment")
	if weapons and weapons.has_method("light_torch") and environment and environment.night > 0.65:
		weapons.light_torch()


## The countdown is over: the horde howls from where it stands, and the view trembles.
func _howl(from: Array, near := false) -> void:
	var ear := _effects.ears()
	var places := from.slice(0, 2) if from else [[ear.x, ear.y, ear.z - 60.0]]
	for i in places.size():
		# the far voice of the horde is heard from its side, but not weaker than from 55 m
		var at := ear + (Vector3(places[i][0], places[i][1], places[i][2]) - ear).limit_length(20.0 if near else 55.0)
		_effects.sound("siege_howl_near" if near else "siege_howl", at, 0.6 if i else 1.0, i * 0.7)
	daze(0.15 if near else 0.3)
	if not near:
		for k in 8:
			_after(0.9 + k * 0.35, func() -> void: _effects.quake(_effects.ears(), 0.06))


func _on_raid(ev: Dictionary) -> void:
	_effects.load_sounds()
	horde.load_models()
	_show_raid(ev)
	if float(ev.left) > 0.0:
		_title(I18n.text("siege.raid"), "bad", I18n.text("siege.raidSub"))
		_effects.alarm("siege_warn")
		light_lamp()
	else:
		_howl([ev.p], true)


func _show_raid(ev: Dictionary) -> void:
	var hud := _world.module(&"hud")
	if hud and hud.get("siege"):
		hud.siege.show_raid(ev)


# ---------------------------------------------------------------- the server

func _on_event(ev: Dictionary) -> void:
	var z: Zombie = all.get(int(ev.z)) if ev.get("z") is float else null
	match ev.t:
		"welcome":
			clear()
			_told = ev.get("works") is Array
			for e: Dictionary in ev.get("zombies", []):
				add(e)
			if ev.get("siege"):
				_on_siege(ev.siege, true)
			for a: Dictionary in ev.get("assaults", []):
				_on_siege(a, true)
			riders.take_all(ev.get("mounts", []))
			heaves.take_all(ev.get("heaves", []))
			burrows.take_scars(ev.get("scars", []))
			burrows.take(ev.get("burrows", []), true)
			for b: Dictionary in ev.get("breaches", []):
				doors.take(b, true)
			for r: Dictionary in ev.get("raids", []):
				_show_raid(r)
		"siege":
			_on_siege(ev)
		"burrow":
			burrows.take(ev.b)
		"breach":
			doors.take(ev)
		"rebuild":
			doors.restore(int(ev.h))
		"treset":
			doors.restore(-1)
			if signs.first < INF and ev.b and ev.b[0].st == "sign":
				signs.hand_at(ev.b[0].at)
		"assault_end":
			_on_assault_end(ev)
		"nosiege":
			var hud := _world.module(&"hud")
			if hud:
				hud.note([{"icon": "skull", "cls": "ban"}, I18n.text("siege.no.%s" % ev.why)])
		"raid":
			_on_raid(ev)
		"mount":
			if z:
				_on_mount(z, ev)
		"heave":
			_on_heave(z, ev)
		"zoffer":
			if z and not riders.has(z.id) and not heaves.has(z.id) and _door_or_scene(z.id).is_empty():
				dodges.offered(z, ev, brain)
		"zdodge":
			if z:
				dodges.start(z, ev)
		"zstop":
			if z:
				dodges.stop(z, ev)
		"zspawn":
			for e: Dictionary in ev.z:
				add(e)
		"zown":
			for row: Array in ev.z:
				_give(int(row[0]), int(row[1]))
		"ztgt":
			for row: Array in ev.z:
				var x: Zombie = all.get(int(row[0]))
				if x:
					x.target = int(row[1])
					x.look_in = 0.0
					x.side_time = 0.0
					x.way.clear()
		"zgone":
			for id: float in ev.z:
				var x: Zombie = all.get(int(id))
				if x:
					if x.body and (ev.get("sink", false) or x.climb and not x.climb.is_out()):
						_sink(x)
					elif x.body:
						horde.dispose(x.body)
					_drop(x)
		"zatk":
			if z and not _mine(z):
				_show(z, int(ev.a))
		"zwake":
			if z:
				z.woke = true
		"zactivity":
			_on_activity(ev)
		"zhurt":
			if z:
				_on_hurt(z, ev)
		"zdie":
			if z:
				_on_die(z, ev)
		"zblast":
			_smash(ev)
		"zfumes":
			_specialists.fumes(Vector3(ev.p[0], ev.p[1], ev.p[2]), ev.r, ev.seconds, ev.get("until", INF))
		"zmend":
			if z:
				ZombieSpecialists.mend(z, int(ev.hp), _effects, all.get(int(ev.source)))
		"zspit":
			acid.spit(Vector3(ev.o[0], ev.o[1], ev.o[2]), Vector3(ev.d[0], ev.d[1], ev.d[2]))


## A brute went through a wall: the hole of `destruction` or of a house of the territory, the panes round it, the things of the street.
func _smash(ev: Dictionary) -> void:
	var at := Vector3(ev.p[0], ev.p[1], ev.p[2])
	var hole: float = ev.hole
	var territory := _world.module(&"territory")
	if ev.get("town", false) and not (territory and territory.has_method("add_hole") and territory.add_hole(at, hole)):
		hole = 0.0
	var destruction := _world.module(&"destruction")
	if destruction:
		destruction.blast(at, hole, float(ev.get("crater", 0.0)), &"brute")
	if territory and territory.get("things"):
		var z: Zombie = all.get(int(ev.z))
		territory.things.blast(at, 2.0, z != null and _mine(z))
	if hole > 0.0:
		_effects.sound("wall_debris", at, 1.0, 0.1)
		var glass := _world.module(&"glass")
		if glass:
			for i: int in glass.panes_near(at, hole):
				glass.break_pane(i, null, null, 2.0, at)
	_effects.sound("boss_brute_slam", at)


## The zombie `id` has a new page.
func _give(id: int, own: int) -> void:
	var z: Zombie = all.get(id)
	if z == null or z.own == own:
		return
	if z.idles():                 # it is awake now: it goes on from the place that this page shows
		z.deep = false
		z.stroll = null
		z.track.reset(z.draw, z.yaw)
		z.mode = Mode.HIDDEN if z.mode != Mode.DEAD else Mode.DEAD
		z.woke = true
	z.own = own
	z.dodge = null
	# the new page goes on from the place that it shows
	if _mine(z):
		z.position = z.draw
		z.attack = {}
		z.hop = {}
		z.over = null
		z.stuck.t = 0.0
		z.way.clear()
		if z.mode == Mode.AIR or z.mode == Mode.CHARGE:
			z.mode = Mode.WALK
	else:
		z.track.reset(z.draw, z.yaw)


## Binary type 8: the poses of the zombies of the other pages.
func _on_poses(data: PackedByteArray) -> void:
	var t := data.decode_double(1)
	var count := data[9]
	if data.size() < 10 + 18 * count:
		return
	for i in count:
		var b := 10 + 18 * i
		var z: Zombie = all.get(data.decode_u16(b))
		if z == null or _mine(z):
			continue
		z.track.push(t - data[b + 17] / 1000.0, Vector3(data.decode_s32(b + 2), data.decode_s32(b + 6), data.decode_s32(b + 10)) / 100.0, data.decode_s16(b + 14) / 10000.0)
		z.mode = data[b + 16]
		if z.mode == Mode.RUN and z.k == ZombieKinds.SIREN:
			z.rage = true


## Binary type 9: the poses of the own zombies.
func _send_poses() -> void:
	var full := _full_in <= 0.0
	if full:
		_full_in = FULL
	_packet.resize(2 + 17 * MOST_SENT)
	var n := 0
	for id in all:
		var z := all[id]
		if not _mine(z) or riders.has(id) or heaves.has(id):
			continue
		# who walks slowly needs no more, and who did not think is where it was
		if not full and (not z.thought or z.seeks() and _clock - z.sent_at < 0.09):
			continue
		z.thought = false
		var at := Vector3i((z.position * 100.0).round())
		var yaw := roundi(wrapf(z.yaw, -PI, PI) * 10000.0)
		var now := Vector4i(at.x, at.y, at.z, (yaw >> 5) * 32 + z.mode)
		if not full and _sent.has(id) and _sent[id] == now:
			continue
		_sent[id] = now
		z.sent_at = _clock
		var b := 2 + 17 * n
		_packet.encode_u16(b, id)
		_packet.encode_s32(b + 2, at.x)
		_packet.encode_s32(b + 6, at.y)
		_packet.encode_s32(b + 10, at.z)
		_packet.encode_s16(b + 14, yaw)
		_packet[b + 16] = z.mode
		n += 1
		if n == MOST_SENT:
			_send_packet(n)
			n = 0
	if n > 0:
		_send_packet(n)


func _send_packet(n: int) -> void:
	_packet[0] = 9
	_packet[1] = n
	_net.send_bytes(_packet.slice(0, 2 + 17 * n))


# ---------------------------------------------------------------- the frame

func _see_player() -> void:
	var p := brain.prey
	var player := _world.player
	p.id = _net.my_id if _net else 0
	p.alive = _net == null or (_net.mode == "play" and _net.alive)
	p.feet = player.position
	p.yaw = player.yaw
	p.eye = 0.3 if player.prone else 0.8 if player.crouched else 1.4


## The night of the senses of the dead: the hours of the lamps in the halls, as `is_dark` of the server.
static func is_dark(hour: float) -> bool:
	var h := fposmod(hour, 24.0)
	return h < 7.33 or h >= 16.67


## The dead see a torch from far away; the server knows the other lights.
func _tell_torch() -> void:
	var weapons := _world.module(&"weapons")
	var environment := _world.module(&"environment")
	brain.night = environment != null and is_dark(environment.hour)
	var on: bool = weapons != null and weapons.has_method("torch_on") and weapons.torch_on()
	if on != _torch and _net and _net.mode == "play":
		_torch = on
		_say({"t": "torch", "on": on})


func _process(delta: float) -> void:
	_clock += delta
	brain.clock = _clock
	brain.fed_for = maxf(0.0, brain.fed_for - delta)
	var now := fight()
	_hear_in -= delta
	if _hear_in <= 0.0:
		_voices.ambience(HEAR - _hear_in, all, now.st, signs.left() if now.has("sec") else INF, brain.fed_at, _feeds)
		_specialists.hear(_effects)
		_hear_in = HEAR
	burrows.step(delta, _net.server_time() if _net else INF)
	signs.step(delta, _net.server_time() if _net else INF)
	_move_daze(delta)
	doors.step(delta)
	horde.begin(delta)
	_specialists.step(delta, _effects, _now())
	if all.is_empty() and horde.bodies.is_empty() and acid.drops.is_empty() and acid.pools.is_empty():
		if horde.shows() or horde.gibs:          # the picture of the last body goes with it, the torn parts still lie there
			horde.finish()
		ways.rest()
		return
	dodges.look(delta)
	_see_player()
	_tell_torch()
	var prey := brain.prey
	if ways.due(delta):
		_hunters = _own()
	if prey.alive and _hunters:
		ways.step(delta, prey.feet, _hunters.filter(func(z: Zombie) -> bool: return z.target == 0 and not z.seeks()) if ways.due(delta) else _hunters)
	brain.begin()
	var eye := _effects.ears()
	var vehicles := _world.module(&"vehicles")
	hulls.begin(vehicles, eye)
	_see_car()
	var time: float = _net.time if _net else INF
	var built := false
	var pulls := _pulls()
	var scenes := pulls != null and not pulls.list.is_empty()
	brain.scenes = scenes
	_close_in -= delta
	if _close_in <= 0.0:
		_close_in = 0.25
		_close = _crowd_radius(eye)
	var parked := not hulls.is_empty()
	var mounted := not riders.list.is_empty()
	for id: int in all.keys():
		var z := all[id]
		if mounted and riders.has(id):
			if z.body == null and not built and z.draw.distance_to(eye) < NO_BODY * horde.zoom:
				built = _body(z) != null
			_ride(z, delta, riders.pose(z))
			continue
		if heaves.has(id):
			var scene := heaves.pose(z)
			if scene:
				_ride(z, delta, scene)
				continue
			heaves.list.erase(id)          # the clip is over
			_put_down(z)
		# one of many between two thoughts: it only glides
		if z.glides and z.wait + delta < z.step and z.rest + delta < z.pose_each and z.shown == z.mode and z.dodge == null and z.body and not scenes:
			z.wait += delta
			z.rest += delta
			z.draw = z.draw.lerp(z.position, delta / maxf(z.step - z.wait, delta))      # steadily: it is there when it thinks again
			z.body.position = z.draw + z.aside
			z.body.yaw = z.yaw
			continue
		if z.idles():
			_wander(z, delta, eye)
		elif _mine(z):
			_simulate(z, delta, eye)
		else:
			z.track.sample(time)
			z.draw = z.track.at
			z.yaw = z.track.yaw
			z.velocity = z.velocity.lerp(z.track.velocity, 1.0 - exp(-10.0 * delta))
		if scenes:
			_pull(z)
		if parked and z.mode != Mode.DEAD and z.held == "":
			_keep_out(z)
		# at most one new body in a frame: a wave does not stop the game
		z.ghost = maxf(0.0, z.ghost - delta)
		if z.body == null and not built and z.draw.distance_to(eye) < NO_BODY * horde.zoom:
			built = _body(z) != null
		z.rest += delta
		var waits := _waits(z, eye)
		z.glides = waits and (z.cheap or z.ringed) and z.name == "" and _mine(z) and not z.idles()
		if z.rest < z.pose_each and waits:
			horde.glide(z.body, z.draw + z.aside, z.yaw)
		else:
			_animate(z, z.rest)
			z.rest = 0.0
		if z.name:
			_show_name(z, eye)
	if not _specialists.members.is_empty():
		_show_role(eye)
	_move_sinking(delta)
	burrows.hear_climbs(climbing().filter(func(z: Zombie) -> bool: return z.ready == 0.0))      # BossEntrance has the sounds of the others
	horde.finish()
	acid.step(delta, prey.feet if prey.alive and not (_net and _net.seated) else Vector3.INF)
	var hud := _world.module(&"hud")
	if hud and hud.get("siege") and now.st == "wave":
		(hud.sector if now.has("sec") else hud.siege).show_bosses(bosses(now))
	elif hud and hud.get("sector") and hud.sector.bosses_here():
		hud.sector.show_bosses(bosses({"st": "wave", "boss": hud.sector.bosses_here()}))
	_full_in -= delta
	_send_in -= delta
	if _net and _net.connected and _send_in <= 0.0:
		_send_in = maxf(_send_in + SEND, 0.0)
		_send_poses()


## A resident: it stands, lies, feeds or walks slowly by the clock of the server. This page only looks whether it sees the own player.
func _wander(z: Zombie, delta: float, eye: Vector3) -> void:
	var near := z.draw.distance_squared_to(eye) < 3600.0
	z.wait = maxf(z.wait - delta, 0.0)          # not below: `_simulate` counts from here when it wakes
	z.look_in -= delta
	if z.act == Act.LISTEN:
		z.velocity = Vector3.ZERO
		if z.mode == Mode.DEAD:         # it gets up first
			z.mode = Mode.HIDDEN
			z.how = ZombieKinds.How.STAND
			if z.body:
				z.body.play("GetUpBack", 1.0, 0.08)
			_effects.sound("z_alert", z.draw)
		z.yaw = rotate_toward(z.yaw, atan2(z.draw.x - z.goal.x, z.draw.z - z.goal.z), 3.0 * delta)
	elif z.stroll:
		if near or z.wait <= 0.0:
			z.stroll.at(_net.server_time() if _net else _clock)
			z.wait = randf_range(0.15, 0.25)
			z.yaw = wrapf(z.stroll.yaw, -PI, PI)
			z.velocity = Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * z.stroll.speed if z.stroll.walks else Vector3.ZERO
			z.draw = Vector3(z.stroll.x, z.stroll.y + z.lift, z.stroll.z)
		else:
			z.draw += z.velocity * delta
	z.position = z.draw
	if z.look_in > 0.0:
		return
	var last := ZombieBrain.look_again(z) - z.look_in
	z.look_in = ZombieBrain.look_again(z) if near else randf_range(0.8, 1.2)
	_stand(z)
	if near and _feeds(z):
		_lay_food(z)
	if near and z.act != Act.NONE and (z.act != Act.SLEEP or z.draw.distance_squared_to(brain.prey.feet) < 4.0 or z.noticed > 0.0):
		brain.watch(z, last)


## The clip of a resident that stays at its place.
func _rest(z: Zombie) -> String:
	if z.crawls():
		return "CrawlIdle"
	if _at_food(z) and z.body.has("Hide"):              # the fat one and the bosses have no clip for it
		return "Eat" if _feeds(z) else "Hide"          # the other one squats and watches
	return "Idle2" if z.act == Act.SLEEP else "Idle1" if z.look & 1 or z.act == Act.LISTEN else "Idle2"


func _at_food(z: Zombie) -> bool:
	return z.act == Act.FEED and z.draw.distance_squared_to(z.goal) < 1.5


## The two at the food feed in turns: the one and the other have numbers side by side.
func _feeds(z: Zombie) -> bool:
	return _at_food(z) and (floori(((_net.server_time() if _net else _clock) + z.goal.x) / 18.0) + z.id) % 2 == 0


## What they feed on: blood on the ground, and with each turn a piece that lies there.
func _lay_food(z: Zombie) -> void:
	var turn := floori(((_net.server_time() if _net else _clock) + z.goal.x) / 18.0)
	if z.food == turn or not horde.ready_to_draw or Options.opts.lessGore:
		return
	var at := Vector3(z.goal.x, z.draw.y, z.goal.z)
	if z.food < 0:
		_effects.stain(at, ZombieEffects.Mark.BLOOD_A if z.id & 2 else ZombieEffects.Mark.BLOOD_B, 1.1)
	z.food = turn
	horde.throw(["gib_arm", "gib_rib", "gib_leg"][turn % 3], at + Vector3(0, 0.25, 0), Vector3(0, 0.3, 0))


## The server says what residents do.
func _on_activity(ev: Dictionary) -> void:
	for row: Array in ev.z:
		var z: Zombie = all.get(int(row[0]))
		if z == null:
			continue
		z.does(row.slice(1))
		if z.act == Act.HUNT or z.act < Act.LISTEN:
			z.noticed = 0.0
		z.unseen = 0.0
		z.attack = {}
		if z.act < Act.LISTEN:              # at home again: no page moves it
			z.deep = true
			z.own = 0
			z.how = ZombieKinds.How.STAND
			z.mode = Mode.HIDDEN
			z.velocity = Vector3.ZERO
			z.lift = 0.0
			z.stroll = ZombieStroll.new(row[4]) if row.size() > 4 and row[4] else null
		elif z.act == Act.LISTEN:
			z.position = z.draw
			z.stroll = null
		elif z.act == Act.HUNT:
			_effects.sound("z_alert", z.draw)


## The server has the height of the two ends of a way only: the ground of this page is a little higher or lower.
func _stand(z: Zombie) -> void:
	var territory := _world.module(&"territory")
	var y: float = territory.ground(z.draw.x, z.draw.z) if territory and territory.has_method("ground") else NAN
	if is_nan(y):
		y = brain.floor_at(z.draw, 1.5, 3.0)
	if is_nan(y):
		return
	var flat: float = z.stroll.y if z.stroll else z.draw.y
	z.lift = y - flat if z.stroll else 0.0
	z.draw.y = y


func _nameplate() -> Label3D:
	var tag := Label3D.new()
	tag.font_size = 36
	tag.outline_size = 8
	tag.pixel_size = 1.2 / 256.0
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(tag)
	return tag


## One with a name: somebody knew him.
func _show_name(z: Zombie, eye: Vector3) -> void:
	if z.tag == null:
		z.tag = _nameplate()
		z.tag.text = z.name
	z.tag.visible = z.mode != Mode.HIDDEN and not (z.climb and z.climb.phase == ZombieClimb.Phase.HAND) and z.draw.distance_squared_to(eye) < NAMED
	z.tag.position = z.draw + Vector3(0, z.height() + 0.3, 0)


func _show_role(eye: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	var z := _specialists.aimed(eye, -camera.global_basis.z, NAMED) if camera else null
	if z == null:
		if _role_label:
			_role_label.hide()
		return
	if _role_label == null:
		_role_label = _nameplate()
	_role_label.text = I18n.text(z.title_key())
	_role_label.position = z.draw + Vector3.UP * (0.9 if z.crawls() else z.height() + 0.3)
	_role_label.pixel_size = minf(1.2 / 256.0, eye.distance_to(_role_label.position) * 0.0011)
	_role_label.show()


## In the snare of a poacher (#311): it stays, turns its body to and fro and hits nobody.
func _pulls_at_wire(z: Zombie, step: float) -> void:
	z.velocity = Vector3.ZERO
	z.attack = {}
	if z.mode != Mode.IDLE:
		brain.set_mode(z, Mode.IDLE)
	z.yaw += 1.1 * step * sin(Time.get_ticks_msec() / 1000.0 * 3.1 + z.id)


func _simulate(z: Zombie, delta: float, eye: Vector3) -> void:
	# near ones think 30 times in a second, those from 25 m 7 to 15 times, from 40 m 5 to 7 times, from 70 m 4 to 5 times. The sight of a gun counts.
	var far := z.position.distance_squared_to(eye) / (horde.zoom * horde.zoom)
	var slow := z.mode != Mode.AIR and z.mode != Mode.CHARGE and z.dodge == null and far > _close * _close
	z.cheap = far > _close * _close
	var many := all.size() > MANY
	var step := STEP
	if slow:
		step *= (8.0 if far > 4900.0 else 6.0 if far > 1600.0 else 4.0) if many else 6.0 if far > 4900.0 else 4.0 if far > 1600.0 else 2.0
	var ring := not slow and all.size() > MANY and far > maxf(_inner * _inner, 64.0) and z.mode in [Mode.WALK, Mode.RUN, Mode.CRAWL] and not z.attack and z.dodge == null
	if ring:
		step = 2.0 * STEP
	z.ringed = ring
	z.step = step
	z.pose_each = 2.0 * REST if z.cheap and far > FAR_OFF * FAR_OFF and all.size() > MANY else REST if z.cheap else 0.03
	z.wait = minf(z.wait + delta, maxf(step, 3.0 * STEP))
	while z.wait >= step - 1e-6:
		z.wait -= step
		if z.snared > Time.get_ticks_msec():
			_pulls_at_wire(z, step)
		else:
			brain.think(z, step)
		z.thought = true
	z.draw = z.draw.lerp(z.position, minf(delta / maxf(step - z.wait, delta), 1.0) if slow or ring else 1.0 - exp(-20.0 * delta))
