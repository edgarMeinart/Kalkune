class_name Arsenal
## The guns and their modules: arsenal.json, the same table that the server has. The place of a gun is its number on the
## wire; the value of a module slot is the place in the list of the slot (0 = none, or as built).

const RPG := 3
const C4 := 4
const NONE := 255
const FLAMER := 14
const CHAINSAW := 16
## The first places of a new kit: AK-74M, SVD, no pistol (NONE).
const START: Array[int] = [1, 2, NONE]
const KATANA := 15              ## its place is beside the five others: it takes no place of a gun
enum { SIGHT, MUZZLE, UNDER, SIDE, MAG, AMMO, SKIN }
## A kit that is stored: the page keeps it (localStorage), as in the old game.
const KIT_KEY := "k16.kit"
const KITS_KEY := "k16.kits"
const FACTORS := {"dmg": false, "range": false, "reload": true, "adsTime": true, "hip": true, "heat": true}

## The numbers of a gun with its modules. One object for each combination: do not change it.
class Stats:
	var dmg: int
	var range: float
	var reload: float
	var mag: int
	var cd: float
	var modes: Array
	var auto: bool
	var hip: float
	var ads: float
	var heat: float
	var ads_time: float
	var fov: float
	var move: float
	var keep: float          ## part of the speed that stays behind a panel of a car
	var v0: float
	var sand: float          ## cm: so deep a round goes into sand
	var k: float
	var zero: float
	var quiet: bool
	var pierce: bool
	var tracer: bool
	var bipod: bool
	var flash: float         ## m: the flame at the muzzle
	var angle: float         ## rad: the barrel above the line of sight
	var kick := Vector3.ZERO ## rad: up, ± to the sides, drift to the right
	var scope: Dictionary    ## the row of a magnifying sight, or {}
	var flight := Ballistics.MAX_FLIGHT
	var pellets := 0         ## of a shotgun: `dmg` is that of one of them
	var cone := 0.0          ## rad: the pellets fly in it
	var near := 0.0          ## m: so far a pellet keeps its damage; it falls to the part `far` at the range
	var far := 1.0
	var bolt := false        ## after a shot the hand works the bolt: that is in its clip `fire`, and a reload waits for it
	var lob := 0.0           ## m/s: it throws grenades

static var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://weapons/arsenal.json"))
static var guns: Array = data.guns
static var slots: Array = data.slots
static var mods: Dictionary = data.mods
static var gear: Array = data.gear
static var _stats: Dictionary[String, Stats] = {}
## The server knows so many guns (`welcome.weapons`): an older one does not sell the last ones.
static var known := guns.size()


## The size of the stain of blood that gun `w` leaves.
static func blood(w: int) -> float:
	return guns[w].get("blood", 0.35) if w >= 0 and w < guns.size() else 0.35


static func number(id: String) -> int:
	return guns.find_custom(func(g: Dictionary) -> bool: return g.id == id)


static func is_bullet(w: int) -> bool:
	return w >= 0 and w < guns.size() and guns[w].has("v0")


## The flamethrower: a stream of fuel, no rounds.
static func is_flamer(w: int) -> bool:
	return w == FLAMER


static func is_saw(w: int) -> bool:
	return w == CHAINSAW


static func is_blade(w: int) -> bool:
	return w == KATANA


## A launcher: its grenades fly in an arc and burst where they hit.
static func is_lobber(w: int) -> bool:
	return w >= 0 and w < guns.size() and guns[w].has("lob")


## A gun that the player chooses for a main place.
static func is_main(w: int) -> bool:
	return is_bullet(w) and not is_pistol(w) or is_flamer(w) or is_saw(w) or is_lobber(w)


## The gun whose row of sounds the hands use for gun `w`: those after the chainsaw have their own.
static func sounds(w: int) -> String:
	return guns[w].id if w > CHAINSAW else poses(w)


## A reload that puts `missing` rounds into gun `w`. Of a gun that takes them one by one the clip plays up to the last of them and jumps to its end.
class Load:
	var all := 0.0           ## s of it
	var first := 0.0         ## s until the first round is in, or the magazine is full
	var each := 0.0          ## s between two rounds, 0 = all at once
	var cut := INF           ## s: here the clip jumps …
	var jump := 0.0          ## … so far

	## The time in the clip after `t` s.
	func at(t: float) -> float:
		return t + jump if t > cut else t

	## Only `n` rounds go in: it ends after the last of them.
	func stop_after(n: int, most: int) -> void:
		jump = each * (most - n)
		cut = first + each * (n - 1) + AFTER
		all = whole - jump

	var whole := 0.0
	const AFTER := 0.16      ## the hand is empty, and the next round is not in it yet


static func load_of(w: int, m: Array, missing: int) -> Load:
	var g: Dictionary = guns[w]
	var out := Load.new()
	out.whole = effective(w, m).reload
	out.all = out.whole
	out.first = out.whole
	if g.has("each"):
		out.first = g.first
		out.each = g.each
		if missing < int(g.mag):
			out.stop_after(missing, int(g.mag))
	return out


## The gun whose poses and clips the hands use for gun `w`.
static func poses(w: int) -> String:
	return guns[w].get("as", guns[w].id)


## A gun that the arms hold: not C4, not empty hands.
static func is_held(w: int) -> bool:
	return w >= 0 and w < guns.size() and w != C4


static func is_pistol(w: int) -> bool:
	return is_held(w) and guns[w].cls == "pistol"


## The guns without a price (bit = number): each player has them.
static func free_guns() -> int:
	var out := 0
	for w in guns.size():
		if not guns[w].has("price"):
			out |= 1 << w
	return out


static func owns(own: int, w: int) -> bool:
	return own >> w & 1 == 1


## The module values that gun `w` can have in slot `s`.
static func options(w: int, s: int) -> Array[int]:
	var out: Array[int] = [0]
	if w == C4 or is_blade(w) or w < 0 or w >= guns.size():
		return out
	var all: Array = mods[slots[s]]
	var fit: Array = guns[w].get("fit", {}).get(slots[s], [])
	for i in range(1, all.size()):
		var can: bool
		match s:
			SKIN: can = true
			AMMO: can = is_bullet(w) and not guns[w].has("pellets")
			MAG: can = guns[w].has("ext")
			_: can = all[i].id in fit
		if can:
			out.append(i)
	return out


static func default_mods(w: int) -> Array:
	var out := []
	for s in slots.size():
		var id: String = guns[w].get("def", {}).get(slots[s], "")
		out.append(maxi(0, mods[slots[s]].find_custom(func(m: Dictionary) -> bool: return m.id == id)))
	return out


static func default_kit() -> Dictionary:
	var m := []
	for w in guns.size():
		m.append(default_mods(w))
	return {"k": START.duplicate(), "m": m}


## The row of the module in slot `s`.
static func mod(m: Array, s: int) -> Dictionary:
	return mods[slots[s]][int(m[s])]


static func effective(w: int, m: Array) -> Stats:
	var key := "%d|%s" % [w, m]
	if _stats.has(key):
		return _stats[key]
	var g: Dictionary = guns[w]
	var e := Stats.new()
	var f := {"dmg": float(g.dmg), "range": float(g.range), "reload": float(g.reload), "hip": float(g.get("hip", 0)), "heat": float(g.get("heat", 0)), "adsTime": float(g.get("adsTime", 0))}
	e.mag = int(g.mag)
	e.cd = g.cd
	e.modes = g.get("modes", [])
	e.auto = e.modes.any(func(x: String) -> bool: return x != "semi")
	e.ads = g.get("ads", 0.0)
	e.fov = g.get("fov", 0.0)
	e.move = g.get("move", 1.0)
	e.keep = g.get("keep", 0.0)
	e.v0 = g.get("v0", 0.0)
	e.k = g.get("k", 0.0)
	e.zero = g.get("zero", 0.0)
	e.quiet = g.get("quiet", false)
	e.pellets = int(g.get("pellets", 0))
	e.cone = g.get("spread", 0.0)
	e.near = g.get("near", 0.0)
	e.far = g.get("far", 1.0)
	e.lob = g.get("lob", 0.0)
	e.bolt = g.get("bolt", false)
	e.bipod = g.get("built", {}).get("under", "") == "bipod"
	var pitch := 1.0
	var side := 1.0
	for s in slots.size():
		var row := mod(m, s)
		var fx: Dictionary = row.get("fx", {})
		for x: String in f:
			f[x] *= fx.get(x, 1.0)
		pitch *= fx.get("kickP", 1.0)
		side *= fx.get("kickY", 1.0)
		e.keep += fx.get("keep", 0.0)
		if fx.has("ext"):
			e.mag = int(g.ext)
		if fx.has("v0max"):
			e.v0 = minf(e.v0, fx.v0max)
		e.quiet = e.quiet or fx.has("quiet")
		e.pierce = e.pierce or fx.has("pierce")
		e.tracer = e.tracer or fx.has("tracer")
		e.bipod = e.bipod or fx.has("bipod")
		if row.has("scope"):
			e.scope = row
			e.fov = 55.0
	e.sand = g.get("sand_ap", g.get("sand", 0.0)) if e.pierce else g.get("sand", 0.0)
	e.dmg = roundi(f.dmg)
	e.range = f.range
	e.reload = f.reload
	e.hip = f.hip
	e.heat = f.heat
	e.ads_time = f.adsTime
	e.keep = minf(0.95, e.keep)
	e.flash = 0.0 if e.quiet else g.get("flashSize", 0.0)
	if g.has("kick"):
		e.kick = Vector3(g.kick[0] * pitch, g.kick[1] * side, g.kick[2] * side)
	if is_bullet(w):
		e.angle = Ballistics.zero_angle(e.v0, e.k, e.zero)
	elif e.lob > 0.0:
		e.angle = 0.5 * asin(Ballistics.G * e.zero / (e.lob * e.lob))
	_stats[key] = e
	return e


## A kit with each value checked, as the server does it: a wrong value becomes the one of the start.
static func sanitize(kit: Variant, own := -1) -> Dictionary:
	var out := default_kit()
	if not kit is Dictionary:
		return out
	var k: Variant = kit.get("k")
	if k is Array and k.size() == 3 and k.all(func(w: Variant) -> bool: return w is int or w is float):
		var c := int(k[2])
		if int(k[0]) != int(k[1]) and is_main(int(k[0])) and is_main(int(k[1])) and (c == NONE or is_pistol(c)):
			if owns(own, int(k[0])) and owns(own, int(k[1])):
				out.k = [int(k[0]), int(k[1]), NONE]
			if c != NONE and owns(own, c):
				out.k[2] = c
	var m: Variant = kit.get("m")
	if m is Array:
		for w in mini(m.size(), guns.size()):
			if not m[w] is Array:
				continue
			for s in mini(m[w].size(), slots.size()):
				var v: Variant = m[w][s]
				if (v is int or v is float) and options(w, s).has(int(v)):
					out.m[w][s] = int(v)
	return out


## The gun of each of the keys 1 to 6, NONE = he does not have it: two main guns, the pistol, the RPG-7, C4, the katana.
static func places(kit: Dictionary, own := 0) -> Array[int]:
	var out: Array[int] = []
	out.assign(kit.k + [RPG if owns(own, RPG) else NONE, C4, KATANA if owns(own, KATANA) else NONE])
	return out


## The carried weapons: the sectors of the wheel.
static func carried(kit: Dictionary, own := 0) -> Array[int]:
	return places(kit, own).filter(func(w: int) -> bool: return w != NONE)


static func load_kit() -> Dictionary:
	return sanitize(_read(KIT_KEY))


static func save_kit(kit: Dictionary) -> void:
	_write(KIT_KEY, kit)


## The 3 stored kits: a kit or null.
static func presets() -> Array:
	var a: Variant = _read(KITS_KEY)
	var out := []
	for i in 3:
		out.append(sanitize(a[i]) if a is Array and i < a.size() and a[i] is Dictionary else null)
	return out


static func save_preset(i: int, kit: Dictionary) -> void:
	var a := presets()
	a[i] = sanitize(kit)
	_write(KITS_KEY, a)


## The effects of value `v` of slot `s` on gun `w`: [key of the text, its number or "", good].
static func effects(w: int, s: int, v: int) -> Array[Array]:
	var row: Dictionary = mods[slots[s]][v]
	var fx: Dictionary = row.get("fx", {})
	var out: Array[Array] = []
	if row.has("scope"):
		out.append(["zoom", "", true])
		if row.scope.has("night"):
			out.append_array([["night", "", true], ["glare", "", false]])
	if fx.has("ext"):
		out.append(["ext", str(int(guns[w].ext)), true])
	for x: String in ["quiet", "pierce", "bipod"]:
		if fx.has(x):
			out.append([x, "", true])
	if fx.has("v0max"):
		out.append(["sub", "", true])
	if fx.has("kickP") and fx.get("kickY") == fx.kickP:
		out.append(["kick", _percent(fx.kickP), fx.kickP < 1.0])
	else:
		for x: String in ["kickP", "kickY"]:
			if fx.has(x):
				out.append([x, _percent(fx[x]), fx[x] < 1.0])
	for x: String in FACTORS:
		if fx.has(x):
			out.append([x, _percent(fx[x]), FACTORS[x] == (fx[x] < 1.0)])
	if row.id == "laser":
		out.append(["laserSeen", "", false])
	if row.id == "light":
		out.append_array([["light", "", true], ["lightSeen", "", false]])
	if fx.has("tracer"):
		out.append(["tracer", "", false])
	return out


static func _percent(f: float) -> String:
	return "%s%d %%" % ["+" if f > 1.0 else "−", roundi(absf(f - 1.0) * 100.0)]


static func _read(key: String) -> Variant:
	if Prefs.apart:
		var kept := Prefs.text(key)       # what the test chose, else the kit of the player
		if kept:
			return JSON.parse_string(kept)
	if OS.has_feature("web"):
		var text: Variant = JavaScriptBridge.eval("(() => { try { return localStorage.getItem('%s') } catch { return null } })()" % key)
		return JSON.parse_string(text) if text is String and text != "" else null
	var path := "user://%s.json" % key
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


static func _write(key: String, value: Variant) -> void:
	var text := JSON.stringify(value)
	if Prefs.apart:
		Prefs.put(key, text)
		return
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try { localStorage.setItem('%s', %s) } catch {}" % [key, JSON.stringify(text)])
		return
	var file := FileAccess.open("user://%s.json" % key, FileAccess.WRITE)
	if file:
		file.store_string(text)
