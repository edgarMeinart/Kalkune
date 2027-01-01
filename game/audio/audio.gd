extends Node
## The sounds: what sounds, where and when. The page makes it heard (web/src/audio.js: the sound graph of the old game in Web
## Audio, with its reverb of a room and of the yard); without a page (the app, the tests) `GodotSound` does it in the mixer of
## the engine. Both have the same functions, and this file does not ask which one it holds.
## mix.json has the tables: for each sound [volume, distance with the full volume (m), distance where it is not played (m)], its
## number of takes, the layers of the shots and blasts, the sounds of the hands.
##
## A shot is a blend of 3 recordings by the distance. Loud sounds of others near the ears dull the hearing for some seconds, a
## near blast makes the ears ring. Ears under water hear the world dull and low.

const SPEED := 343.0
const OCC_RANGE := 120.0                ## m: nearer sounds test the line to the ears; farther: indoors or not
const NEAR_END: Array[float] = [15, 50]      ## m: the near recording of a shot fades out
const FAR_START: Array[float] = [90, 250]    ## m: the far one fades in
const DEAF_TAU := 4.0                   ## s: the dulled hearing comes back
const DEAF_CUT := 350.0                 ## Hz: the cut-off at full dulling
const RING_AT := 0.32                   ## a dulling step above this makes the ears ring
const SHOT_DEAF_MAX := 0.55             ## shots alone dull at most this much
const QUIET_EXPOSE := 0.01              ## the dulling by a shot with a suppressor
const CRACK := 12.0                     ## m: the crack and the whiz of a bullet that passes nearer than this
const WHIZ := 4.0
const WHIZ_SWEEP := 3.0
const RICO_SWEEP := 15.0
const UNDER: Array[float] = [550.0, 0.7]     ## ears under water: cut-off, volume of the world above
const AIR := 200.0                      ## m, Hz: the air takes the high tones of a sound that stays (the page does it for the others)
const AIR_MIN := 500.0
const WALL: Array[float] = [0.45, 700.0]     ## a sound behind a wall: volume, cut-off
const HIDDEN := 0.6                     ## the volume of a far battle behind a hill or a house
const INSIDE_RPM := 700.0
const FIRST := "^(step_(concrete|wood|grass|wet|wade|ladder)|door|wind_(loop|trees)|bird|tree_(crack|fall|snap)|traffic|weapon|dry_fire|shell$)"      ## the sounds of the first picture; all others before he meets somebody
const STEEL_DOORS: Array[String] = ["entrance", "basement", "garage", "gate", "lift", "hatch"]
const LATE := "^(z|boss|siege|amb|call|dig)_"      ## the sounds of the siege, the ambushes and the calls: they load when the first one starts
const PLACE_EVERY := 1.0                ## s: how long the answer of the place to a shot stays the same
const TAIL_GAP := 0.11                  ## s: the tails of a burst melt into one
const HARD: Array[String] = ["asphalt", "plaster", "brick", "tile"]      ## a blast on these throws stones
const DEEP_DIRT: Array[int] = [6, 7]    ## kinds of the ground (destruction.gd) where a foot sinks in: sand, a crater
const GRAVEL := 5
const LEAVES := 7.0                     ## m: this near to trees the leaves lie (late October)
const GEAR_FAR := 12.0                  ## m: the load of another man is heard up to here
const OTHERS := 0.8                     ## the near shots of others leave room for the own gun
const CASE_FAR := 7.0                   ## m
const LOW_HP := 25
const IMPACTS: Dictionary[String, String] = {"flesh": "hit_flesh", "armor": "hit_armor", "wood": "hit_wood", "glass": "hit_glass", "metal": "hit_metal"}

var world: World
var volume := 1.0:                      ## of all sounds, 0..1: the option of the player
	set(value):
		volume = value
		if _page:
			_page.volume(value)
var place: String:                      ## the reverb of the place of the ears
	get:
		return "room" if inside else "yard"
var deaf := 0.0
var submerged := false
var inside := false
var played: Dictionary[String, int] = {}
var ambience: Ambience

var _t: Dictionary = (load("res://audio/mix.json") as JSON).data
var _late := RegEx.create_from_string(LATE)
var _page: Object                       ## web/src/audio.js, or `GodotSound` without a page
var _came: Variant                      ## its callback: a sound is there
var _takes: Dictionary[String, int] = {}      ## the takes that are there
var _waiting := 0
var _siege_asked := false
var _pending: Array[Array] = []         ## [s left, Callable]
var _heard := Vector2(20000, 1)         ## cut-off and volume of the hearing, as the page has them
var _rain := 0.0
var _ear := Transform3D()
var _angles := PackedFloat32Array()
var _own_steps: Walker
var _tail := "tail_yard"
var _tail_until := 0
var _tail_at := 0
var _hp := 100
var _hisses: Array[Hiss] = []
var _inside_at := 0.0
var _hiss_at := 0.0

## A smoke grenade that burns: only a near one has a voice.
class Hiss:
	extends RefCounted
	var at: Vector3
	var voice: Voice
	var done := false

	func stop() -> void:
		done = true
		if voice:
			voice.stop(1.5)
		voice = null


func setup(at: World) -> void:
	world = at
	_own_steps = Walker.new(self, true)
	open()
	volume = Options.opts.volume / 100.0
	var first := RegEx.create_from_string(FIRST)
	var more: Array[String] = []
	for title: String in _t.takes:
		if _late.search(title):
			continue
		if Files.waits and not first.search(title):
			more.append(title)
		else:
			_load(title)
	if Files.waits:
		_load_more(more)
	ambience = Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(world, self)
	get_viewport().gui_focus_changed.connect(_moved)


## The keys or the gamepad go to another button of a page.
func _moved(_to: Control) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		play("ui_move")


## The player that makes the sounds heard: the page, or `GodotSound` without a page. `setup` calls it; a test without a world too.
func open() -> void:
	var came := func(args: Array) -> void: _on_sound.call_deferred(args[0], int(args[1]), str(args[2]))
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("kalkune").audio
		_came = JavaScriptBridge.create_callback(came)
	else:
		_page = GodotSound.new()
		_page.name = "Sound"
		add_child(_page)
		_came = came
	_page.open(JSON.stringify(_t.mix))


# ---------------------------------------------------------------- the files

## The game does not wait for the sounds.
func _load(title: String) -> void:
	var takes := int(_t.takes[title])
	_waiting += 1
	_page.load(title, takes, _came)


func _on_sound(title: String, takes: int, fault: String) -> void:
	_waiting -= 1
	if fault:
		push_error("audio: %s" % fault)
	if takes:
		_takes[title] = takes


func _load_more(titles: Array[String]) -> void:
	for part: StringName in [&"sounds", &"voices"]:
		await Files.turn(part)
		if part == &"voices":
			load_siege()
		for title in titles if part == &"sounds" else []:
			_load(title)
		Files.pass_on(part)            # the browser decodes them beside all else
		while _waiting > 0:
			await get_tree().process_frame
		Files.over(part)


## The sounds of LATE.
func load_siege() -> void:
	if _siege_asked:
		return
	_siege_asked = true
	for title: String in _t.takes:
		if _late.search(title):
			_load(title)


## The sound `title` is loaded.
func has(title: String) -> bool:
	return _takes.has(title)


## `loaded`, `waiting` = sounds that are there and that are asked for.
func state() -> Dictionary:
	return {"loaded": _takes.size(), "waiting": _waiting, "played": played, "deaf": deaf, "place": place, "page": JSON.parse_string(_page.state()) if _page else {}}


# ---------------------------------------------------------------- one sound

func ears() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else Vector3.ZERO


## A wall is between `at` and the ears.
func behind_wall(at: Vector3, d: float) -> bool:
	if d < 0.6 or world == null:
		return false
	if d > OCC_RANGE:
		return indoors(at) != inside
	var from := ears()
	var hit := world.ray(from, at, Site.LAYER_WORLD)
	return not hit.is_empty() and from.distance_to(hit.position) < d - 0.3      # the muzzle or the hit is at a surface


func indoors(at: Vector3) -> bool:
	var map := world.module(&"map") if world else null
	return map != null and map.places != null and map.indoors(at)


func _count(title: String) -> void:
	played[title] = played.get(title, 0) + 1


## Plays one take. `at` (Vector3) = the place, null = a sound of the own player. `delay` in s (the way to the ears adds its
## own). `to` = the sound moves there while the take plays. `rate` = the speed. Does nothing before the sound is loaded and
## for a place that is too far.
func play(title: String, at: Variant = null, level := 1.0, delay := 0.0, to: Variant = null, rate := 1.0) -> void:
	if level <= 0.0:
		return
	if not _t.mix.has(title):
		push_error("audio: no sound %s" % title)
		return
	if not _takes.has(title):
		if _late.search(title):
			load_siege()
		return
	var from := Vector3.ZERO
	var wall := false
	if at is Vector3:
		from = at
		var way := from.distance_to(ears())
		if way > _t.mix[title][2]:
			return
		wall = behind_wall(from, way)
	_count(title)
	if _page:
		var end: Vector3 = to if to is Vector3 else Vector3.ZERO
		_page.play(title, at is Vector3, from.x, from.y, from.z, level, delay, to is Vector3, end.x, end.y, end.z, rate, wall)


## A sound of a battle far away: `heard` = its volume at the ears, `hidden` = a hill or a house is between. Of all of them the page plays
## the 8 loudest at one time.
func far(title: String, at: Vector3, heard: float, hidden := false, rate := 1.0) -> void:
	if heard <= 0.0:
		return
	if not _takes.has(title):
		if _late.search(title):
			load_siege()
		return
	_count(title)
	if _page:
		_page.far(title, at.x, at.y, at.z, heard, rate, WALL[0] if inside else HIDDEN if hidden else 1.0)


## An ambient voice, or null before the sound is loaded. `options`: loop, volume, cut (Hz: a door, a window, a wall), fade (s),
## rate, outdoor (dull when the ears are in a house), to.
func voice(title: String, at: Variant = null, options: Dictionary = {}) -> Voice:
	if not _takes.has(title):
		if _late.search(title):
			load_siege()
		return null
	var v := Voice.new(self, _page, title)
	if _page:
		var from: Vector3 = at if at is Vector3 else Vector3.ZERO
		var end: Vector3 = options.to if options.get("to") is Vector3 else Vector3.ZERO
		v.id = _page.voice(title, at is Vector3, from.x, from.y, from.z, options.get("loop", false), float(options.get("volume", 1.0)), float(options.get("cut", 20000.0)),
			float(options.get("fade", 0.0)), float(options.get("rate", 1.0)), options.get("outdoor", false), options.has("to"), end.x, end.y, end.z)
		if v.id == 0:      # the browser waits for the first key
			return null
	_count(title)
	return v


## A loop that moves (a rocket, an engine): with the Doppler shift. {move(at), stop(), rate(r), gain(g)} or null.
func loop(title: String, at: Vector3) -> Voice:
	if not _takes.has(title):
		return null
	var v := Voice.new(self, _page, title)
	v.moves = true
	v.wall = behind_wall(at, at.distance_to(ears()))
	if _page:
		v.id = _page.loop(title, at.x, at.y, at.z, v.wall)
	_count(title)
	return v


# ---------------------------------------------------------------- the hearing

## The hearing dulls by `by` (0..1) and comes back; a step above RING_AT makes the ears ring.
func deafen(by: float, delay := 0.0, most := 1.0) -> void:
	if by <= 0.0:
		return
	if delay > 0.01:
		_pending.append([delay, deafen.bind(by, 0.0, most)])
		return
	if deaf < most:
		deaf = minf(most, deaf + by * (1.0 - deaf))      # each step dulls less of what is left
	if by >= RING_AT and _page:
		_page.ring(minf(1.0, by))


## The ears are under water, or above it again.
func submerge(on: bool) -> void:
	if on == submerged:
		return
	submerged = on
	if _page:
		_page.under(on)


# ---------------------------------------------------------------- shots, bullets, blasts

## A shot of gun `w` (its index in arsenal.json, or 100 KPVT, 101 PKT of a BTR). `at` = the muzzle of another player; null = the
## own shot, which does not dull the ears. `quiet` = the gun has a suppressor (a built-in one is known here).
func shot(w: int, at: Variant = null, quiet := false) -> void:
	var gun: Dictionary = _t.guns[w] if w >= 0 and w < _t.guns.size() else _t.vehicle_guns.get(str(w), {})
	if gun.is_empty():
		return
	var layers: Dictionary = _t.shots.get(gun.id, {})
	var muffled := ""
	if quiet or gun.get("quiet", false):
		muffled = "supp_pistol" if gun.get("cls") == "pistol" or gun.id == "mp5" else "supp_rifle"
	if layers.is_empty() and muffled == "":
		return
	if at == null:
		if layers.get("mech"):
			play(layers.mech, null, 1.0, 0.0, null, layers.get("mechRate", 1.0))
		if muffled:
			play(muffled)
			return
		play(layers.near, null, 1.0, 0.0, null, layers.rate)
		_answer(null, layers.get("tail", 0.7))
		if layers.get("case"):
			_case(layers.case, ears() - Vector3(0, 1.5, 0))
		if layers.get("clank"):
			play("lmg_clank", null, layers.clank)
		return
	var d := (at as Vector3).distance_to(ears())
	if muffled:
		play(muffled, at)
	else:
		var near := 1.0 - smoothstep(NEAR_END[0], NEAR_END[1], d)
		var distant := smoothstep(FAR_START[0], FAR_START[1], d)
		if near > 0.0:
			play(layers.near, at, near * OTHERS, 0.0, null, layers.rate)
			_answer(at, near * layers.get("tail", 0.7))
			if layers.get("case") and d < CASE_FAR:
				_case(layers.case, at - Vector3(0, 1.3, 0))
			if layers.get("clank"):
				play("lmg_clank", at, near * layers.clank)
		if layers.mid != layers.near:
			play(layers.mid, at, maxf(0.0, 1.0 - near - distant), 0.0, null, layers.rate)
		elif near < 1.0:
			play(layers.near, at, 1.0 - near - distant, 0.0, null, layers.rate)
		if d > FAR_START[1]:                  # from here on it falls slowly: a fight is heard from a kilometre
			var row: Array = _t.mix[layers.far]
			far(layers.far, at, row[0] * row[1] / d * (d / FAR_START[1]) ** 0.7 * layers.farGain * (1.0 - smoothstep(0.85 * row[2], row[2], d)), false, layers.farRate)
		elif distant > 0.0:
			play(layers.far, at, distant * layers.farGain, 0.0, null, layers.farRate)
	if d < 5.0:
		deafen((QUIET_EXPOSE if muffled else float(layers.expose)) * 0.6 * (1.0 - d / 5.0), d / SPEED, SHOT_DEAF_MAX)


## The empty case falls on the floor, to the right of the gun. It makes no sound on grass, earth and carpets.
func _case(title: String, feet: Vector3) -> void:
	if _own_steps == null or _own_steps.ground in ["grass", "soft"]:
		return
	play(title, feet + _ear.basis.x * randf_range(0.5, 1.4) - _ear.basis.z * randf_range(-0.4, 0.5), randf_range(0.5, 1.0), randf_range(0.42, 0.7))


## The houses, the room or the open country answer a shot. The tails of a burst are one sound: not more than one in TAIL_GAP.
func _answer(at: Variant, level: float) -> void:
	var now := Time.get_ticks_msec()
	if now - _tail_at < int(TAIL_GAP * 1000.0) or level < 0.05:
		return
	_tail_at = now
	if now >= _tail_until:
		_tail_until = now + int(PLACE_EVERY * 1000.0)
		_tail = answer_of(ears())
	play(_tail, at, level)


## The tail of a shot at `from`: in a room, between houses, or in the open. Eight looks round: walls within 55 m on three sides are a yard.
func answer_of(from: Vector3) -> String:
	if inside:
		return "tail_room"
	if world == null:
		return "tail_yard"
	var walls := 0
	for i in 8:
		var way := Vector3(cos(i * PI / 4.0), 0.07, sin(i * PI / 4.0))
		if world.ray(from, from + way * 55.0, Site.LAYER_WORLD):
			walls += 1
	return "tail_yard" if walls >= 3 else "tail_field"


## A blast (`kind` = rocket, c4, grenade, gl, gas, arty, claymore): the near and the far recording, and the ears dull when the sound arrives: more for
## C4, less behind a wall. `own` = the own rocket: the ears stay clear.
func blast(kind: String, at: Vector3, own := false) -> void:
	var b: Dictionary = _t.blasts[kind]
	var d := at.distance_to(ears())
	var far := smoothstep(60.0, 220.0, d)
	# in the water: a dull thump and the column of water that falls back
	var deep := water_over(at)
	var drowned := deep > 0.3
	if drowned:
		play("blast_water", at + Vector3(0, deep, 0), 1.0 - 0.5 * far)
	play(b.near, at, (1.0 - 0.7 * far) * (0.35 if drowned else 1.0))
	if b.get("over") and not drowned:
		play(b.over, at, 1.0 - 0.5 * far)
	if not drowned and d < 180.0:
		_rain_of(at, b.get("falls", 0.7), b.get("debris", 1.0))
	if far > 0.0:
		play(b.far, at, far * b.farGain)
	if not own:
		deafen(clampf(b.R / maxf(d, 1.0) - 0.25, 0.0, 1.2) * (0.4 if drowned or behind_wall(at, d) else 1.0), d / SPEED)


## What a blast threw up comes down again: earth, stones, or sheet metal, as the ground is.
func _rain_of(at: Vector3, after: float, level: float) -> void:
	var on: String = "plaster"
	if world:
		var hit := world.ray(at + Vector3(0, 0.6, 0), at - Vector3(0, 1.6, 0), Site.LAYER_WORLD)
		on = hit.surface if hit else "grass"
	if indoors(at):
		play("rubble_rain", at, 0.7 * level, 0.5 * after)
	else:
		play("metal_rain" if on == "metal" else "rubble_rain" if on in HARD else "dirt_rain", at, level, after)


## A blast in a hole of the dead: the earth takes the crack of it. A deep blow, and after `falls` s its clods rain down. `k` 1 = C4, 0.4 = a grenade.
func deep_blast(at: Vector3, k: float, falls: float) -> void:
	var d := at.distance_to(ears())
	var far := smoothstep(60.0, 220.0, d)
	play("explosion", at, 0.8 * k * (1.0 - 0.7 * far), 0.0, null, 0.5)
	play("dig_boss", at, minf(1.0, 1.2 * k), 0.03, null, 0.8)
	play("dig_soil_fall", at, 1.0, 0.25, null, 0.8)
	if not indoors(at):
		play("dirt_rain", at, 0.5 + 0.5 * k, falls)
	if far > 0.0:
		play("explosion_far", at, 0.6 * far * k, 0.0, null, 0.75)


func grenade_blast(at: Vector3) -> void:
	blast("grenade", at)


## The magazine or the action of gun `id` at the event of a clip.
func foley(id: String, event: String, at: Variant = null) -> void:
	var sound: Variant = _t.foley.get(id, {}).get(event)
	if sound is Array:
		play(sound[0], at, 1.0, 0.0, null, sound[1])
	elif sound:
		play(sound, at, 1.0, 0.0, null, _t.foley_rate.get(id, 1.0))


## A bullet hits `surface` (a class of the site, `flesh` or `armor`); null = the own body.
func impact(surface: String, at: Variant) -> void:
	if surface == "sandbag":      # a dull blow, and sand that runs
		play("nade_bounce_soft", at, 0.8, 0.0, null, randf_range(1.25, 1.5))
		play("dig_soil_fall", at, 0.25, 0.05, null, randf_range(1.2, 1.4))
		return
	var dull := surface in ["soft", "grass"]
	play(IMPACTS.get(surface, "hit_wall"), at, 0.5 if dull else 1.0)
	if at != null and not dull and not IMPACTS.has(surface) and randf() < 0.3:
		play("wall_debris", at, 1.0, 0.1)


## A pane breaks and its shards fall.
func glass(at: Vector3) -> void:
	impact("glass", at)
	play("glass_break", at)
	play("glass_shards", at, 1.0, 0.25)


## A bullet flies the straight step from `from` along `way` for `len` m at `speed` m/s; `start` = the start of its leg. A step
## that passes the ears: the crack of a supersonic bullet and the whiz, which moves past the ears.
func flyby(from: Vector3, way: Vector3, len: float, speed: float, start: Vector3, skip: float) -> void:
	var ear := ears()
	var t := (ear - from).dot(way)
	if t < 0.0 or t > len or start.distance_squared_to(ear) < skip * skip:
		return
	var near := from + way * t
	var miss := near.distance_to(ear)
	var sonic := speed > SPEED
	if sonic and miss < CRACK:
		play("bullet_crack", near, clampf(1.5 / (miss + 0.5), 0.2, 1.0))
	if miss < WHIZ:
		play("bullet_whiz", near - way * WHIZ_SWEEP, (1.0 - miss / WHIZ) ** 0.7 * (0.6 if sonic else 1.0), 0.0, near + way * WHIZ_SWEEP)


## A bullet glanced off `surface` and flies on along `out`: the hit and the whine that flies away.
func ricochet(surface: String, at: Vector3, out: Vector3) -> void:
	play(IMPACTS.get(surface, "hit_wall"), at, 0.4 if surface in ["soft", "grass"] else 0.7)
	play("ricochet", at, 1.0, 0.0, at + out * RICO_SWEEP)


## A rocket glanced off a surface: a clang and a scrape.
func glance(at: Vector3, out: Vector3) -> void:
	play("rocket_glance", at)
	play("scrape", at, 0.8, 0.03, at + out * 3.0)


## A 14.5 mm bullet hits `surface`.
func heavy_impact(surface: String, at: Vector3) -> void:
	if surface == "metal":
		play("heavy_hit_metal", at)
	else:
		play("heavy_hit_earth", at)
		impact(surface, at)


## A bullet hits the armour of a BTR; `out` = it glances off that way.
func armor_hit(at: Vector3, out: Variant = null) -> void:
	play("armor_hit", at)
	if out is Vector3:
		play("ricochet", at, 1.0, 0.0, at + out * RICO_SWEEP)


# ---------------------------------------------------------------- grenades, the BTR

## The own hands with a grenade: gun_down, grab, pin, lever, throw, gun_up.
func throw_event(title: String) -> void:
	if _t.throw.has(title):
		play(_t.throw[title][0], null, _t.throw[title][1])


## A grenade hits a hard surface or earth; `level` 0..1 = how fast it was.
func grenade_bounce(at: Vector3, hard: bool, level := 1.0) -> void:
	play("nade_bounce_hard" if hard else "nade_bounce_soft", at, clampf(level, 0.08, 1.0), 0.0, null, 1.12 if hard else 1.0)


## The tin of nuts of a track walker: some knocks of iron, each one softer.
func rattle(at: Vector3) -> void:
	for i in 6:
		get_tree().create_timer(0.07 * i + randf_range(0.0, 0.03)).timeout.connect(play.bind("nade_bounce_hard", at, 1.0 - 0.12 * i, 0.0, null, randf_range(1.5, 1.9)))


## A smoke grenade burns: it flares up, then it hisses until `stop()`.
func smoke(at: Vector3) -> Hiss:
	var h := Hiss.new()
	h.at = at
	play("smoke_start", at)
	_hisses.append(h)
	return h


## The crew changes the belt of gun `id` ("kpvt", "pkt") in `s` seconds; null = the own hands.
func belt_change(id: String, at: Variant = null, s := 7.0) -> void:
	for row: Array in _t.belt_change:
		play(row[1], at, 1.0, row[0] * s, null, _t.belt_rate[id])


func dry_gun(id: String, at: Variant = null) -> void:
	play("kpvt_dry", at, 1.0, 0.0, null, _t.belt_rate[id])


## The loops of a BTR besides its engine, each frame: `loops` = a Dictionary of its owner (who stops them), `speed` m/s, `turn` 0..1
## = the turret drive, `rpm`, `in_it` = the own player sits in it.
func btr_loops(loops: Dictionary, at: Vector3, speed := 0.0, turn := 0.0, rpm := 0.0, in_it := false) -> void:
	var d := at.distance_to(ears())
	var roll := smoothstep(0.5, 16.0, speed)
	if roll > 0.0 and d < _t.mix.btr_roll_loop[2]:
		if not loops.get("roll"):
			loops.roll = loop("btr_roll_loop", at)
		if loops.roll:
			loops.roll.move(at)
			loops.roll.rate(0.7 + 0.35 * roll)      # a tall, heavy tyre: deeper than that of the car in the recording
			loops.roll.gain(roll)
	elif loops.get("roll"):
		loops.roll.stop()
		loops.roll = null
	if turn > (0.08 if loops.get("turret") else 0.15) and d < _t.mix.turret_loop[2]:
		if not loops.get("turret"):
			loops.turret = loop("turret_loop", at)
		if loops.turret:
			loops.turret.move(at)
			loops.turret.rate(0.6 + 0.4 * minf(1.0, turn))
			loops.turret.gain(0.4 + 0.6 * minf(1.0, turn))
	elif loops.get("turret"):
		loops.turret.stop()
		loops.turret = null
		play("turret_stop", at)
	if in_it and rpm > 0.0:
		if not loops.get("inside"):
			loops.inside = voice("btr_inside_loop", null, {"loop": true, "fade": 0.6})
		if loops.inside:
			loops.inside.rate(minf(1.8, rpm / INSIDE_RPM))
	elif loops.get("inside"):
		loops.inside.stop(0.4)
		loops.inside = null


# ---------------------------------------------------------------- steps

## The steps of a player: `move(feet, delta, crouched)` each frame.
func walker(own := false) -> Walker:
	return Walker.new(self, own)


## One step on `surface`; null = of the own player.
func step(surface: String, at: Variant = null, level := 1.0) -> void:
	foot(surface, world.player.position if at == null else at, at, level, false)


## `at` = null for the own player; `deep` = the foot is in water.
func foot(surface: String, feet: Vector3, at: Variant, level: float, deep: bool) -> void:
	var env := world.module(&"environment")
	var rain: bool = env != null and env.wet > 0.5 and not indoors(feet) and not _on_loggia(feet)
	var title := "step_wet" if deep else _step_of(surface, feet, rain)
	play(title if has(title) else "step_grass" if surface == "grass" else "step_concrete", at, level)      # not all of them are there at the start


## The sound of a foot on `surface`. The collision knows only 8 classes; the ground has its own kind, and its leaves and the rain count.
func _step_of(surface: String, feet: Vector3, rain: bool) -> String:
	var title: String = Walker.STEPS.get(surface, "step_concrete")
	if surface in ["asphalt", "grass"]:
		var hit := world.ray(feet + Vector3(0, 0.3, 0), feet - Vector3(0, 0.5, 0), Site.LAYER_WORLD)
		var kind := int(hit.collider.get_meta("ground", -1)) if hit else -1
		if kind == GRAVEL:
			return "step_gravel"
		if kind in DEEP_DIRT:
			return "step_mud" if rain else "step_dirt"
		if surface == "grass":
			var plants := world.module(&"plants")
			if plants and plants.has_method("trees_near") and not (plants.trees_near(feet.x, feet.z, LEAVES) as PackedVector3Array).is_empty():
				return "step_leaves"
			return "step_mud" if rain else title
	return "step_wet" if rain and surface != "wood" else title


## The floor of a loggia of house 18 is under the roof: it stays dry.
func _on_loggia(p: Vector3) -> bool:
	var k: Dictionary = world.meta.k18
	return p.y > k.floors.F1 - 0.5 and p.y < k.roof - 0.3 and Places.in_any(k.loggias, p.x, p.z)


## The surface class below the feet: the finish of the floor, else the collision.
func floor_at(feet: Vector3) -> String:
	var finish := world.floors.at(feet) if world.floors else ""
	if finish:
		return finish
	var hit := world.ray(feet + Vector3(0, 0.3, 0), feet - Vector3(0, 0.5, 0), Site.LAYER_WORLD)
	return hit.surface if hit else "plaster"


## Metres of water over a point.
func water_over(at: Vector3) -> float:
	var map := world.module(&"map")
	var deep: float = map.places.pond_depth(at.x, at.z, at.y) if map and map.places else 0.0
	var territory := world.module(&"territory")
	return maxf(deep, territory.water_depth(at)) if territory and territory.has_method("water_depth") else deep


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if world == null:
		return
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i][0] -= delta
		if _pending[i][0] <= 0.0:
			var act: Callable = _pending[i][1]
			_pending.remove_at(i)
			act.call()
	_place(delta)
	_hearing(delta)
	_doors()
	_hiss(delta)
	_danger()
	var player := world.player
	if player.active or player.keys:
		_own_steps.move(player.position, delta, player.crouched, player.on_floor, player.on_ladder)


## The music leans on the moment when the life of the own player becomes short.
func _danger() -> void:
	var weapons := world.module(&"weapons")
	var hp: int = weapons.hp if weapons and weapons.get("hp") != null else 100
	if hp > 0 and hp <= LOW_HP and _hp > LOW_HP:
		play("music_danger")
	_hp = hp


## Where the ears are, and the rain there.
func _place(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and _page and camera.global_transform != _ear:
		_ear = camera.global_transform
		var at := _ear.origin
		var way := -_ear.basis.z
		var up := _ear.basis.y
		_page.ears(at.x, at.y, at.z, way.x, way.y, way.z, up.x, up.y, up.z)
	_inside_at -= delta
	if _inside_at > 0.0 or not Pace.turn():
		return
	_inside_at = 0.1
	var was := inside
	inside = indoors(ears()) or _at_a_port()
	submerge(water_over(ears()) > 0.0 and not _in_dry_cabin())
	var env := world.module(&"environment")
	var rain: float = env.rain if env and env.get("rain") != null else 0.0
	if _page and (was != inside or absf(rain - _rain) > 0.01 or (rain > 0.0) != (_rain > 0.0)):
		_rain = rain
		_page.indoors(inside)
		_page.rain(rain)


## The own gun is in a port of a BTR: it sounds in the hull.
func _at_a_port() -> bool:
	var vehicles := world.module(&"vehicles")
	return vehicles != null and bool(vehicles.seat_state().get("port", false))


## The eye in a car can be under the water outside while the head is still dry.
func _in_dry_cabin() -> bool:
	var vehicles := world.module(&"vehicles")
	var seat: Dictionary = vehicles.seat_state() if vehicles else {}
	return not seat.is_empty() and seat.view == "fp" and not world.player.under


func _hearing(delta: float) -> void:
	deaf *= exp(-delta / DEAF_TAU)
	var now := Vector2(minf(UNDER[0] if submerged else 20000.0, 20000.0 * (DEAF_CUT / 20000.0) ** deaf), (1.0 - 0.7 * deaf) * (UNDER[1] if submerged else 1.0))
	if _page and (absf(now.x / _heard.x - 1.0) > 0.002 or absf(now.y - _heard.y) > 0.001):
		_heard = now
		_page.hearing(now.x, now.y)


## The latch at the start of the opening and at the end of the closing.
func _doors() -> void:
	var doors := world.site.doors
	if _angles.size() != doors.size():
		_angles.resize(doors.size())
		for d in doors:
			_angles[d.index] = d.angle
		return
	for i: int in world.site.moved:
		var d := doors[i]
		if d.angle == _angles[i]:
			continue
		if not world.site.moved[i] and (_angles[i] == 0.0 or d.angle == 0.0):
			var at := d.closed.origin + Vector3(0, 1, 0)
			var made := "steel_" if d.steel or d.kind in STEEL_DOORS else "flat_" if d.kind == "apt_door" else ""
			play("door_%s%s" % [made, "close" if d.angle == 0.0 else "open"], at)
			if d.angle != 0.0 and randf() < 0.25:
				play("door_creak", at, 0.8, 0.25)
		_angles[i] = d.angle
	world.site.moved.clear()


## Only a near one has a voice; the ears move, so the air and the walls change.
func _hiss(delta: float) -> void:
	_hiss_at -= delta
	if _hiss_at > 0.0:
		return
	_hiss_at = 0.2
	for h in _hisses:
		var d := h.at.distance_to(ears())
		var on: bool = d < _t.mix.smoke_loop[2]
		if on and h.voice == null:
			h.voice = voice("smoke_loop", h.at, {"loop": true, "fade": 1.5})
		elif not on and h.voice:
			h.voice.stop(0.3)
			h.voice = null
		if h.voice:
			var wall := behind_wall(h.at, d)
			h.voice.set_mix(WALL[0] if wall else 1.0, WALL[1] if wall else maxf(AIR_MIN, 20000.0 * exp(-d / AIR)), 0.6)
			h.voice.move(h.at, 0.6)
	_hisses = _hisses.filter(func(h: Hiss) -> bool: return not h.done)
