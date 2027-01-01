class_name LocalRules
extends RefCounted
## The rules of the server for a page without one: it takes the messages that go to the server and answers with the same
## events (game.rs, grenades.rs): magazines, damage, charges, grenades, armor, the vests in the flats, what is whole again after
## 5 minutes, and for a visitor of the live page (`lives_alone`) the weather, the air under water and the places of the yard.
## So the game has one way for both.

const ME := 0
const HP := 100
const ARMOR := 100
const ARMOR_PICK := 50
const FIRE_SLACK := 0.8
const RELOAD_SLACK := 0.8
const RICO_DMG := 0.5
const PANEL_DMG := 0.7
const NADES: Array[int] = [2, 2, 0]      ## of a new life, as on the server (grenades.rs, field.rs)
const BAG := {"charge": 1, "claymore": 2}
const HEAL_WAIT := 12.0           ## s without damage, then s for each point
const HEAL_EACH := 2.0
const TRAVEL := 5.0
const NADE_FUSE: Array[float] = [3.8, 3.8, 2.0]
const NADE_DMG: Array[float] = [170.0, 140.0]
const NADE_RADIUS: Array[float] = [14.0, 9.0]
const W_GRENADE := 210
const LOB_DMG := 130.0
const LAUNCHER := 24
## The wear of the bullets (things.rs, trees.rs): the least damage that fells one, the push, the steps of a circle; a tree
## leans up to LEAN_MAX steps, from LEANS on its direction stays, at FELLED it lies.
const THING_LEAST := 60.0
const TREE_LEAST := 30.0
const SHOT_PUSH := 2
const DIRS := 64
const LEAN_MAX := 17.0
const LEANS := 6
const FELLED := 58

const VESTS := 10                 ## at the start, each in another flat of house 16
const VEST_BACK := 30.0           ## s: a taken one lies in another flat again
const MEND := 300.0               ## s: a broken pane, lamp or meter is whole again
const WEATHER_WEIGHTS: Array[int] = [2, 4, 6, 6, 4, 3, 1]
const WEATHER_S := Vector2(120.0, 300.0)
const WEATHER_KEEP := 240.0       ## s: a weather that the player chose
const DROWN := 20
const START_MONEY := 1000         ## of a new player on the server
const DROWN_GAP := 1.0
const W_DROWNED := 202
## The yard round house 16: bands x0, z0, x1, z1 with a place each 3 m; clear of the house, the porches and the benches.
const YARD: Array[Vector4] = [Vector4(-10, -18, 74, -18), Vector4(-10, -15, 65, -15), Vector4(-10, -12, 44, -12), Vector4(-10, -9, 74, -7), Vector4(-10, 16, 74, 24), Vector4(-14, -6, -7, 15),
	Vector4(71, -6, 78, 15)]
const YARD_STEP := 3.0
const CAR_CLEAR := 3.5            ## m
const HOUSE := Vector2(32.0, 4.9) ## a new player looks there

signal event(ev: Dictionary)

static var all_guns := (1 << Arsenal.guns.size()) - 1        ## the developer has each gun
const PATCH_S := 5.0
const PATCH_R := 0.65

var world: World
var kit: Dictionary
var hp := HP
var armor := 0
var ammo: Array[int] = []
var alive := false
var purse := {"money": 0, "own": 0, "gren": [2, 2, 0], "flares": 0, "bag": {"charge": 1, "claymore": 2, "travel": 0, "strike": 0}}
var now := 0.0
var charges: Dictionary[int, Dictionary] = {}
var items: Dictionary[int, Vector3] = {}
var lives_alone := false          ## a visitor without a server, not the page of a developer
var next := {}                    ## {p, yaw}: where the dead player comes back

var _loading := {}                ## {w, at}
var _saw := {}                         ## the engine of the chainsaw: {at, used, work}
var _stroke := {}                 ## the last `slash`
var _last: Array[float] = []
var _shots: Dictionary[int, Dictionary] = {}
var _rockets: Dictionary[int, Dictionary] = {}
var _nades: Dictionary[int, Dictionary] = {}
var _flare := 0                   ## the hand flare in the hand and its end
var _flare_end := 0.0
var _next := 1
var _taken: Array[float] = []     ## when the next vests come
var _flats: Dictionary[String, PackedVector3Array] = {}      ## the places of a vest in each flat
var _flat_of: Dictionary[int, String] = {}
var _broken := {"g": {}, "l": {}, "m": {}, "tg": {}, "tl": {}}      ## number -> when it is whole again; t = of the detailed houses
var _weather_at := INF
var _drown_at := 0.0
var _jet_from := INF              ## the valve is open since then
var _patches: Dictionary[int, Array] = {}      ## burning fuel: [place, its end]
var _burns_until := 0.0
var _burn_at := 0.0
var _heal_at := INF
var _trip := {}                   ## {p, yaw, at}: a journey
var _beats_at := INF
var _wear: Dictionary[int, float] = {}       ## the damage of a fence or a tree
var _lean: Dictionary[int, Array] = {}       ## of a tree by bullets: angle, direction, height


func _init(game: World) -> void:
	world = game
	purse.own = all_guns if Combat.is_debug() else Arsenal.free_guns()
	for level: Dictionary in world.meta.get("levels", {}).values():
		for r: Dictionary in level.rooms:
			if r.get("apt") and (String(r.name).begins_with("Комната") or r.name == "Кухня"):
				_flats[r.apt] = _flats.get(r.apt, PackedVector3Array()) + PackedVector3Array([Vector3((r.X0 + r.X1) / 2.0, level.z, (r.Y0 + r.Y1) / 2.0)])


## The game begins: the vests lie in the flats, the weather runs.
func begin(alone: bool) -> void:
	lives_alone = alone
	if alone:
		purse.money = START_MONEY
	_weather_at = now + randf_range(WEATHER_S.x, WEATHER_S.y) if alone else INF
	for i in VESTS:
		_lay_vest()


func _lay_vest() -> void:
	var free := _flats.keys().filter(func(flat: String) -> bool: return not _flat_of.values().has(flat))
	if free.is_empty():
		return
	var flat: String = free.pick_random()
	var id := _number()
	var p := _flats[flat][randi() % _flats[flat].size()]
	items[id] = p
	_flat_of[id] = flat
	event.emit({"t": "item", "id": id, "k": 5, "p": [p.x, p.y, p.z]})


## A place of the yard away from the cars, with the look to the house: {p, yaw}.
func yard_place() -> Dictionary:
	var places: Array[Vector2] = []
	for band in YARD:
		for i in floori((band.z - band.x) / YARD_STEP) + 1:
			for k in floori((band.w - band.y) / YARD_STEP) + 1:
				places.append(Vector2(band.x + i * YARD_STEP, band.y + k * YARD_STEP))
	places.shuffle()
	var vehicles := world.module(&"vehicles")
	for at in places:
		var ground := world.ray(Vector3(at.x, 1.5, at.y), Vector3(at.x, -5.0, at.y), Site.LAYER_WORLD)
		# a thing that stands in the yard is no ground
		if ground.is_empty() or ground.position.y > 0.5 or vehicles and vehicles.near(ground.position, CAR_CLEAR) >= 0:
			continue
		return {"p": [at.x, ground.position.y + 0.05, at.y], "yaw": atan2(at.x - HOUSE.x, at.y - HOUSE.y)}
	var spawn: Dictionary = world.meta.spawn
	return {"p": [spawn.x, spawn.y + 0.05, spawn.z], "yaw": PI}


## The damage of a bullet with `dmg` after its ricochets and the panels of cars.
static func bullet_damage(dmg: float, ricochets: int, panels: int) -> int:
	return roundi(dmg * RICO_DMG ** ricochets * PANEL_DMG ** mini(panels, 4))


## The damage of a blast with `centre` at 0 m and nothing at `radius`.
static func blast_damage(centre: float, dist: float, radius: float) -> int:
	return roundi(centre * (1.0 - dist / radius)) if dist < radius else 0


## What the vest takes of `dmg`: 2/3, or 1/3 of armor-piercing rounds, as far as it goes.
static func absorbed(dmg: int, vest: int, pierce: bool) -> int:
	return mini(vest, roundi(dmg * (1.0 if pierce else 2.0) / 3.0))


func spawn(new_kit: Dictionary) -> void:
	kit = new_kit
	hp = HP
	armor = 0
	alive = true
	_loading = {}
	_last.clear()
	ammo.clear()
	for w in Arsenal.guns.size():
		_last.append(-99.0)
		ammo.append(_stats(w).mag)
	for i in 3:
		purse.gren[i] = maxi(NADES[i], purse.gren[i])
	for id: String in BAG:
		purse.bag[id] = maxi(BAG[id], purse.bag[id])
	ammo[Arsenal.C4] = purse.bag.charge
	_heal_at = INF
	_tell_purse()
	_tell()


func _stats(w: int) -> Arsenal.Stats:
	return Arsenal.effective(w, kit.m[w])


func _tell_purse(more := {}) -> void:
	event.emit({"t": "purse", "money": purse.money, "own": purse.own, "gren": purse.gren.duplicate(), "flares": purse.flares, "bag": purse.bag.duplicate()}.merged(more))


func _tell() -> void:
	event.emit({"t": "inv", "hp": hp, "armor": armor, "ammo": ammo.duplicate()})


func _settle() -> void:
	while _loading and _loading.at <= now:
		var most := _stats(_loading.w).mag
		if _loading.each > 0.0 and ammo[_loading.w] + 1 < most:
			ammo[_loading.w] += 1
			_loading.at += _loading.each
			continue
		ammo[_loading.w] = most
		_loading = {}


func _carries(w: int) -> bool:
	return w == Arsenal.C4 or w in kit.k or (w == Arsenal.RPG or Arsenal.is_blade(w)) and Arsenal.owns(purse.own, w)


func _number() -> int:
	_next += 1
	return _next


func _can_use(w: int) -> bool:
	_settle()
	if _loading.get("w", -1) == w and _loading.each > 0.0 and ammo[w] > 0:      # a shot ends it
		_loading = {}
	return alive and _carries(w) and ammo[w] > 0 and _loading.get("w", -1) != w and now - _last[w] >= FIRE_SLACK * _stats(w).cd


func send(ev: Dictionary) -> void:
	match ev.t:
		"fire":
			if not _can_use(ev.w):
				return
			ammo[ev.w] -= 1
			_last[ev.w] = now
			if ev.w == Arsenal.RPG:
				var rid := _number()
				_rockets[rid] = ev
				event.emit({"t": "rocket", "rid": rid, "id": ME, "o": ev.o, "d": ev.d})
			elif Arsenal.is_lobber(ev.w):
				var id := _number()
				_nades[id] = {"k": Grenades.LOB}
				event.emit({"t": "lob", "id": id, "by": ME, "w": ev.w, "o": ev.o, "v": ev.d.map(func(x: float) -> float: return x * _stats(ev.w).lob)})
			else:
				_shots[ev.s] = {"w": ev.w, "e": _stats(ev.w), "rico": 0, "d": ev.d}
		"jet":
			_jet(ev)
		"saw":
			_saws(ev)
		"slash":
			_stroke = ev
		"cut":
			if _stroke.get("n", -1) == ev.n and alive:
				var heavy := int(float(_stroke.held) >= Katana.HEAVY)
				_wear_down(ev, Katana.CUTS[heavy].wood, posmod(roundi(atan2(_stroke.d[2], _stroke.d[0]) / TAU * DIRS), DIRS), _stroke.a)
				_stroke = {}
		"beat":
			_beats_at = now + 1.5 if ev.on else INF
		"rico":
			if _shots.has(ev.s):
				_shots[ev.s].rico += 1
				_shots[ev.s].d = ev.d
		"land":
			_break(ev, "glm")
			_land(ev)
		"pelt":
			_break(ev, "glm")
			_pelt(ev)
		"smash":
			_break(ev, "g")
		"tbreak":
			_break(ev, "gl", "t")
		"env":
			_weather_at = now + WEATHER_KEEP if ev.has("weather") else _weather_at
			var environment := world.module(&"environment")
			if alive and environment:
				var out := {"t": "env", "by": ME}
				if ev.has("weather"):
					out.weather = ev.weather
				if ev.has("hour"):           # the clock goes forward to this hour
					out.hour = environment.goal + fposmod(float(ev.hour) - environment.goal, 24.0)
				event.emit(out)
		"reload":
			_settle()
			if alive and _carries(ev.w) and ev.w != Arsenal.C4 and ammo[ev.w] < _stats(ev.w).mag:
				var load := Arsenal.load_of(ev.w, kit.m[ev.w], _stats(ev.w).mag - ammo[ev.w])
				_loading = {"w": ev.w, "at": now + RELOAD_SLACK * load.first, "each": RELOAD_SLACK * load.each}
		"boom":
			if _rockets.erase(ev.id):
				_break(ev, "glm")
				event.emit({"t": "boom", "rid": ev.id, "p": ev.p, "crater": _crater(ev.p, Ballistics.ROCKET.hole), "g": ev.g, "l": ev.l, "m": ev.m}.merged(_walls(ev.p, Ballistics.ROCKET.hole)))
				_blast(ev.p, ev.v, Arsenal.guns[Arsenal.RPG].dmg, Ballistics.ROCKET.radius, Arsenal.RPG)
		"plant":
			if _can_use(Arsenal.C4):
				ammo[Arsenal.C4] -= 1
				purse.bag.charge -= 1
				_last[Arsenal.C4] = now
				var id := _number()
				charges[id] = {"p": ev.p, "at": now + ev.fuse if ev.fuse > 0.0 else 0.0}
				event.emit({"t": "charge", "id": id, "by": ME, "p": ev.p, "n": ev.n, "fuse": ev.fuse})
				_tell()
		"det":
			for id: int in charges.keys():
				if charges.has(id) and charges[id].at == 0.0:
					_explode(id)
		"defuse":
			if charges.erase(int(ev.id)):
				event.emit({"t": "defused", "id": ev.id, "by": ME})
		"mine":
			if purse.bag.claymore > 0 and alive:
				purse.bag.claymore -= 1
				event.emit({"t": "mine", "id": _number(), "by": ME, "p": ev.p, "yaw": ev.yaw})
				_tell_purse()
		"mineback":
			purse.bag.claymore = mini(Shops.item("claymore").max, purse.bag.claymore + 1)
			event.emit({"t": "minegone", "id": ev.id, "by": ME})
			_tell_purse()
		"travel":
			if purse.bag.travel > 0 and alive:
				purse.bag.travel -= 1
				alive = false
				_trip = {"p": ev.p, "yaw": ev.yaw, "at": now + TRAVEL}
				event.emit({"t": "travel", "id": ME, "p": ev.p, "yaw": ev.yaw})
				_tell_purse()
		"strike":                    # nobody holds land here
			event.emit({"t": "nostrike", "why": "free", "left": 0.0})
		"light":
			if purse.flares > 0 and alive:
				purse.flares -= 1
				_flare = _number()
				_flare_end = now + Grenades.FLARE_S
				event.emit({"t": "hflare", "id": _flare, "by": ME, "left": Grenades.FLARE_S, "held": true, "p": [0, 0, 0], "v": [0, 0, 0]})
				_tell_purse()
		"throw" when ev.k == Grenades.FLARE:
			if _flare_end > now:
				event.emit({"t": "hflare", "id": _flare, "by": ME, "left": _flare_end - now, "p": ev.o, "v": ev.v})
				_flare_end = 0.0
		"throw":
			if purse.gren[ev.k] > 0:
				purse.gren[ev.k] -= 1
				var id := _number()
				_nades[id] = {"k": ev.k}
				event.emit({"t": "gren", "id": id, "by": ME, "k": ev.k, "o": ev.o, "v": ev.v, "fuse": NADE_FUSE[ev.k]})
				_tell_purse()
		"gboom":
			if not _nades.has(int(ev.id)):
				return
			var k: int = _nades[int(ev.id)].k
			_nades.erase(int(ev.id))
			_break(ev, "glm")
			event.emit({"t": "gblast", "id": ev.id, "by": ME, "k": 1 if k == Grenades.LOB else k, "p": ev.p, "g": ev.get("g", []), "l": ev.get("l", []), "m": ev.get("m", [])})
			if k == Grenades.LOB:
				_blast(ev.p, ev.v, LOB_DMG, Grenades.KINDS[k].radius, LAUNCHER)
			elif k < 2:
				_blast(ev.p, ev.v, NADE_DMG[k], NADE_RADIUS[k], W_GRENADE + k)
		"kit":
			var old := kit
			kit = {"k": ev.k, "m": ev.m}
			for w in ammo.size():
				ammo[w] = mini(ammo[w], _stats(w).mag)
			if _loading and (not _carries(_loading.w) or old.m[_loading.w] != kit.m[_loading.w]):
				_loading = {}
			_tell()
		"pick":
			if alive and armor < ARMOR and items.has(int(ev.id)):
				armor = mini(ARMOR, armor + ARMOR_PICK)
				_taken.append(now + VEST_BACK)
				items.erase(int(ev.id))
				_flat_of.erase(int(ev.id))
				event.emit({"t": "gone", "id": ev.id, "by": ME})
				_tell()
		"buy":
			_buy(ev.i)


## The stream of the flamethrower: its fuel, and where it stays and burns.
## The chainsaw of who plays alone: the engine always starts, the fuel and the wood are those of the server.
func _saws(ev: Dictionary) -> void:
	var w := Arsenal.CHAINSAW
	var act := int(ev.act)
	if act == 0 or not alive or not _carries(w) or ammo[w] <= 0 or _loading.get("w", -1) == w:
		if _saw:
			_saw = {}
			event.emit({"t": "sawst", "st": 0, "fuel": ammo[w]})
		return
	if act == 1:
		if _saw.is_empty():
			_saw = {"at": now, "used": 0.0, "work": {}}
			event.emit({"t": "sawst", "st": 1, "fuel": ammo[w], "ok": true, "s": 0.75})
		return
	if _saw.is_empty() or act != 3:
		return
	var s := minf(0.2, now - _saw.at)
	_saw.at = now
	_saw.used += s * (4.0 if ev.has("th") or ev.has("tr") or ev.has("z") or ev.has("door") else 2.0)
	while _saw.used >= 1.0 and ammo[w] > 0:
		_saw.used -= 1.0
		ammo[w] -= 1
	if ev.has("th"):
		_wear_down({"th": [ev.th]}, 25.0, posmod(roundi(atan2(ev.d[2], ev.d[0]) / TAU * DIRS), DIRS), 0.0)
	elif ev.has("tr"):
		var id := int(ev.tr[0])
		var done: float = _saw.work.get(id, 0.0) + s
		_saw.work[id] = done
		var wide: float = ev.tr[1] / 100.0
		if done >= (0.6 if wide < 0.12 else 1.5 + 7.5 * wide):
			_saw.work.erase(id)
			var d := posmod(roundi(atan2(ev.d[2], ev.d[0]) / TAU * DIRS), DIRS)
			event.emit({"t": "trees", "f": [float(id), 58.0, float(d), float(ev.tr[2])], "v": 2.0})
			event.emit({"t": "tcut", "f": [float(id), 0.0]})
	event.emit({"t": "sawst", "st": 3 if ammo[w] > 0 else 0, "fuel": ammo[w]})
	if ammo[w] <= 0:
		_saw = {}


func _jet(ev: Dictionary) -> void:
	var w := FireModule.W
	if not ev.on or not alive or not _carries(w) or ammo[w] <= 0 or _loading.get("w", -1) == w:
		_jet_from = INF
		return
	_jet_from = minf(_jet_from, now)
	if now - _jet_from < FireModule.VALVE:
		return
	ammo[w] -= 1
	if not ev.has("y") or lives_alone and absf(ev.p[0] - HOUSE.x) < 90.0 and absf(ev.p[2] - HOUSE.y) < 90.0:
		return
	var at := Vector3(ev.p[0], ev.y, ev.p[2])
	var id := 0
	for old: int in _patches:
		if _patches[old][0].distance_to(at) < PATCH_R:
			id = old
			at = _patches[old][0]
	if id == 0:
		id = _number()
	_patches[id] = [at, now + PATCH_S]
	event.emit({"t": "burn", "p": [[id, at.x, at.y, at.z, PATCH_S]]})


## The own fire hurts too.
func _burn() -> void:
	for id: int in _patches.keys():
		if now >= _patches[id][1]:
			_patches.erase(id)
	if now >= _beats_at:
		_burns_until = 0.0
		_beats_at = INF
		event.emit({"t": "burn", "b": [[ME, 0.0]]})
	if now < _burn_at or not alive:
		return
	_burn_at = now + 0.5
	var feet := world.player.global_position
	var inside := _patches.values().any(func(p: Array) -> bool: return p[0].distance_to(feet) < PATCH_R)
	if world.player.swims:
		_burns_until = 0.0
	elif inside:
		_burns_until = now + 3.0
		event.emit({"t": "burn", "b": [[ME, 3.0]]})
	if _burns_until > now:
		hurt(10 if inside else 5, FireModule.W)


## A developer has each thing for nothing, a visitor pays.
func _buy(id: String) -> void:
	if lives_alone:
		var price: int = Shops.item(id).get("price", 0)
		if price > purse.money:
			return
		purse.money -= price
	var w := Arsenal.number(id)
	var n := ["f1", "rgd5", "rdg2"].find(id)
	if w >= 0:
		purse.own |= 1 << w
	elif n >= 0:
		purse.gren[n] = mini(4, purse.gren[n] + 1)
	elif id == "flare":
		purse.flares = mini(Shops.item(id).max, purse.flares + 1)
	elif purse.bag.has(id):
		purse.bag[id] = mini(Shops.item(id).max, purse.bag[id] + 1)
		if id == "charge" and alive:
			ammo[Arsenal.C4] = purse.bag.charge
			_tell()
	elif id == "vest":
		armor = ARMOR
		_tell()
	_tell_purse({"gain": 0, "why": "buy"})


func _land(ev: Dictionary) -> void:
	if not _shots.has(ev.s):
		return
	var shot := _shots[ev.s]
	_shots.erase(ev.s)
	_wear_down(ev, shot.e.dmg * RICO_DMG ** int(shot.rico), posmod(roundi(atan2(shot.d[2], shot.d[0]) / TAU * DIRS), DIRS))
	if ev.get("hit") != null:
		var players := world.module(&"players")
		if players and players.has_method("damage"):
			players.damage(int(ev.hit), bullet_damage(shot.e.dmg, shot.rico, ev.get("cp", []).size()), shot.w)
			event.emit({"t": "hitok", "id": ev.hit})


## The pellets of a shot: each body gets the sum of those that hit it.
func _pelt(ev: Dictionary) -> void:
	if not _shots.has(ev.s):
		return
	var shot := _shots[ev.s]
	_shots.erase(ev.s)
	var e: Arsenal.Stats = shot.e
	var way := posmod(roundi(atan2(shot.d[2], shot.d[0]) / TAU * DIRS), DIRS)
	var sums := {}
	for r: Dictionary in ev.r:
		_wear_down(r, e.dmg, way)
		if r.has("hit"):
			sums[r.hit] = sums.get(r.hit, 0.0) + e.dmg
	var players := world.module(&"players")
	for id: int in sums:
		if players and players.has_method("damage"):
			players.damage(id, roundi(sums[id]), shot.w)
			event.emit({"t": "hitok", "id": id})


## The damage of the bullets adds up: a fence falls, a tree leans more and more and then falls.
func _wear_down(ev: Dictionary, dmg: float, way: int, blade := NAN) -> void:
	for row: Array in ev.get("th", []):
		var id := int(row[0])
		_wear[id] = _wear.get(id, 0.0) + dmg
		if _wear[id] >= maxf(row[1], THING_LEAST):
			_wear.erase(id)
			event.emit({"t": "tfell", "f": [id, way], "v": SHOT_PUSH})
	for row: Array in ev.get("tr", []):
		var id := int(row[0])
		var plants := world.module(&"plants")
		var known: Vector3i = plants.falls.state.get(id, Vector3i.ZERO) if plants else Vector3i.ZERO
		var old: Array = [known.x, known.y, known.z] if known.x > 0 else _lean.get(id, [0, 0, 0])
		if old[0] >= FELLED:
			continue
		_wear[id] = _wear.get(id, 0.0) + dmg
		var part := _wear[id] / maxf(row[1], TREE_LEAST)
		var angle := FELLED if part >= 1.0 else ceili(LEAN_MAX * part)
		if angle > old[0]:
			_lean[id] = [angle, old[1] if old[0] >= LEANS else way, old[2] if old[0] > 0 else int(row[2])]
			event.emit({"t": "trees", "f": [id] + _lean[id], "v": SHOT_PUSH})
			if angle >= FELLED and not is_nan(blade):
				event.emit({"t": "tcut", "f": [id, int(fposmod(blade, PI) / PI * 64.0)]})


func _blast(p: Array, seen: Array, centre: float, radius: float, w: int) -> void:
	if ME in seen:
		var at := Vector3(p[0], p[1], p[2])
		hurt(blast_damage(centre, at.distance_to(_chest()), radius), w)


func _chest() -> Vector3:
	return ShotTrace.chest(world.player.global_position, world.player.crouched, world.player.prone)


## The own player takes `dmg` from the cause `w`; the vest takes its part.
func hurt(dmg: int, w: int, pierce := false) -> void:
	if not alive or dmg <= 0:
		return
	var part := 0 if w == W_DROWNED else absorbed(dmg, armor, pierce)
	armor -= part
	hp = maxi(0, hp - dmg + part)
	_heal_at = now + HEAL_WAIT + HEAL_EACH
	if hp > 0:
		event.emit({"t": "hurt", "by": ME, "dmg": dmg})
		_tell()
		return
	alive = false
	armor = 0
	_loading = {}
	event.emit({"t": "kill", "by": ME, "id": ME, "w": w})
	next = yard_place()
	event.emit({"t": "next"}.merged(next))


func _explode(id: int) -> void:
	var p: Array = charges[id].p
	charges.erase(id)
	var at := Vector3(p[0], p[1], p[2])
	event.emit({"t": "blast", "id": id, "p": p, "crater": _crater(p, Ballistics.CHARGE.hole)}.merged(_walls(p, Ballistics.CHARGE.hole)))
	hurt(blast_damage(Arsenal.guns[Arsenal.C4].dmg, at.distance_to(_chest()), Arsenal.guns[Arsenal.C4].range), Arsenal.C4)
	for other: int in charges.keys():
		if charges.has(other):
			var q: Array = charges[other].p
			if at.distance_to(Vector3(q[0], q[1], q[2])) < Ballistics.CHARGE.chain:
				_explode(other)


## The hole of a blast in the walls: {hole, town}. `town` = in a house of the territory, which may be none (`add_hole`).
func _walls(p: Array, r: float) -> Dictionary:
	var hole := _wall_near(p, r)
	var territory := world.module(&"territory")
	var town: bool = hole == 0.0 and territory != null and not territory.in_site(p[0], p[2])
	return {"hole": r if town else hole, "town": town}


## The radius of the hole when a house is within `r`, else 0.
func _wall_near(p: Array, r: float) -> float:
	var ball := SphereShape3D.new()
	ball.radius = r
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = Vector3(p[0], p[1], p[2])
	q.collision_mask = Site.LAYER_WORLD
	for hit in world.get_world_3d().direct_space_state.intersect_shape(q, 32):
		var body: Node = hit.collider
		if body.get_meta("house", -1) >= 0 and not body.get_meta("surface", "") in ["grass", "asphalt"]:
			return r
	return 0.0


## The radius of the crater when the blast is at the ground.
func _crater(p: Array, r: float) -> float:
	var at := Vector3(p[0], p[1], p[2])
	var hit := world.ray(at + Vector3(0, 0.1, 0), at - Vector3(0, 0.32 * r, 0), Site.LAYER_WORLD)
	return r if hit and hit.surface in ["grass", "asphalt"] else 0.0


func tick(dt: float) -> void:
	now += dt
	_settle()
	for id: int in charges.keys():
		if charges.has(id) and charges[id].at > 0.0 and now >= charges[id].at:
			_explode(id)
	while _taken and now >= _taken[0]:
		_taken.pop_front()
		_lay_vest()
	_burn()
	_heal()
	_arrive()
	_mend()
	if now >= _weather_at:
		_change_weather()
	if lives_alone and alive and world.player.air <= 0.0 and now >= _drown_at:      # no vest helps
		_drown_at = now + DROWN_GAP
		hurt(DROWN, W_DROWNED)


func _heal() -> void:
	if alive and hp < HP and now >= _heal_at:
		hp += 1
		_heal_at = now + HEAL_EACH
		event.emit({"t": "heal", "hp": hp})


func _arrive() -> void:
	if _trip and now >= _trip.at:
		alive = true
		event.emit({"t": "arrive", "id": ME, "p": _trip.p, "yaw": _trip.yaw})
		_trip = {}


## The numbers in the lists `kinds` of `ev` are broken from now on.
func _break(ev: Dictionary, kinds: String, of := "") -> void:
	for kind in kinds:
		for i: Variant in ev.get(kind, []):
			_broken[of + kind].get_or_add(int(i), now + MEND)


func _mend() -> void:
	var due := {}
	for kind: String in _broken:
		var list: Dictionary = _broken[kind]
		due[kind] = list.keys().filter(func(i: int) -> bool: return now >= list[i])
		for i: int in due[kind]:
			list.erase(i)
	if due.g:
		event.emit({"t": "mend", "i": due.g})
	if due.l or due.m:
		event.emit({"t": "relamp", "i": due.l, "m": due.m})
	if due.tg or due.tl:
		event.emit({"t": "tmend", "g": due.tg, "l": due.tl})


## Another weather than now, the frequent ones more often.
func _change_weather() -> void:
	_weather_at = now + randf_range(WEATHER_S.x, WEATHER_S.y)
	var environment := world.module(&"environment")
	if environment == null:
		return
	var weights := WEATHER_WEIGHTS.duplicate()
	weights[environment.WEATHERS.find_custom(func(w: Dictionary) -> bool: return w.id == environment.weather)] = 0
	var dice := RandomNumberGenerator.new()
	event.emit({"t": "env", "weather": dice.rand_weighted(PackedFloat32Array(weights))})
