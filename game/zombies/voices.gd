class_name ZombieVoices
extends RefCounted
## What is heard of the zombies: calls, steps, blows on doors, the weeping, the horde far away, the music of the siege, the howl.

const Mode := ZombieKinds.Mode
const MOST := 5.0                ## calls in a second; with the loops of `HordeSound` as many voices as the 7 before it
const MUSIC: Array[String] = ["siege_tension_loop", "siege_battle_loop"]
const HUSHED := 0.4              ## 8 dB less
const ROAR_IN := 0.4             ## s of silence before a roar
const ROAR_FAR := 90.0           ## m
const BREATH := 7.0              ## m: nearer than this the breath of a slow one is heard between its calls
const FAR: Array[float] = [45.0, 190.0]      ## m: single groans out of the dark
const FAR_EVERY: Array[float] = [3.5, 9.0]   ## s
const ACCENT := 60.0             ## s: the shortest time between two accents of the music
const NEAR := 40.0               ## m: the awake ones that the music counts

var _effects: ZombieEffects
var _budget := MOST
var _weep: Dictionary[int, Object] = {}
var horde: HordeSound
var _loops: Array[Object] = [null, null]      ## tension, battle
var _level := Vector2.ZERO
var _eating: Object
var _far_in := 4.0
var _accent_in := 0.0
var _hush := 0.0                 ## s: all others are quiet before a roar
var giant: GiantSteps
var calm := 0.0                  ## 0..1: the quiet mode (module `quiet`): their breath and their steps come forward, the music goes back


func _init(effects: ZombieEffects) -> void:
	_effects = effects
	horde = HordeSound.new(effects)
	if effects.world:
		giant = GiantSteps.new(effects.world)
		effects.world.add_child(giant)


static func _stop(voice: Object, fade: float) -> void:
	if voice:
		voice.stop(fade)


func _say(title: String, at: Vector3, rate := 1.0, level := 1.0) -> void:
	if _budget < 1.0:
		return
	_budget -= 1.0
	_effects.sound(title, at, _part() * level, 0.0, rate)


func _part() -> float:
	return HUSHED if _hush > 0.0 else 1.0


## A Brute draws breath: the others get quiet, then he roars.
func roar(at: Vector3) -> void:
	if at.distance_to(_effects.ears()) < ROAR_FAR:
		_hush = ROAR_IN
		horde.quiet(HUSHED, 0.08)
	_effects.sound("boss_brute_roar", at, 1.0, ROAR_IN)


## The sounds of one zombie in this frame; `speed` = m/s over the ground.
func step(z: Zombie, delta: float, speed: float) -> void:
	z.voice_in -= delta
	z.walked += speed * delta
	if z.voice_in > 0.0 and z.walked <= 0.75 and z.k != ZombieKinds.SIREN:      # nothing to hear now
		return
	var low := z.crawls()
	var d := z.draw.distance_to(_effects.ears())
	if z.voice_in <= 0.0:
		var quiet := z.mode == Mode.HIDDEN or z.mode == Mode.DEAD
		z.voice_in = randf_range(6, 13) if quiet else randf_range(1.8, 4) if z.kind.has("run") else randf_range(3, 9)
		if d < 70.0 and (horde.nearest.has(z.id) or z.boss()):
			var at := z.draw + Vector3(0, 0.3 if low else z.height() * 0.9, 0)
			var rate := 0.92 + (z.look % 16) / 100.0
			if quiet:
				_say("z_lurk", at, 1.0, 1.0 + 0.9 * calm)
			elif low:
				_say("z_crawl", at, rate)
			elif d < BREATH and not z.boss() and not z.kind.has("run") and randf() < 0.55:
				_effects.sound("z_breath", at, _part(), 0.0, 0.8 if z.k == ZombieKinds.FAT else rate)
			elif z.kind.voice:
				_say("z_idle_f" if z.k == 0 and z.body and z.body.family == "fem" else z.kind.voice, at, rate)
	# the steps: by the way, not by the time
	var brute := z.k == ZombieKinds.BRUTE
	if z.walked > (1.25 if brute else 1.5 if z.kind.has("run") else 0.75) and z.mode != Mode.AIR:
		z.walked = 0.0
		if brute:
			_effects.sound("boss_brute_step", z.draw)
			if giant and d < GiantSteps.SHAKES:
				_effects.sound("boss_brute_step", z.draw, 0.7, 0.0, 0.55)      # a blow in the ground below it
				giant.step(z.draw, d)
			if d < 25.0:
				_effects.quake(z.draw, 0.2 if z.mode == Mode.CHARGE else 0.08)
		elif d < 18.0 + 8.0 * calm and not low and horde.nearest.has(z.id):
			_effects.sound("z_step", z.draw, _part() * (1.0 + 0.8 * calm))
	if z.k == ZombieKinds.SIREN:
		_weeping(z, d)


func _weeping(z: Zombie, d: float) -> void:
	var w: Object = _weep.get(z.id)
	if w == null and not z.rage and d < 90.0:
		w = _effects.voice("boss_siren_weep_loop", z.draw, {"loop": true, "fade": 0.6 if z.ready else 1.5})
		if w:
			_weep[z.id] = w
	if w and z.rage:
		gone(z.id, 0.4)
	elif w:
		w.move(z.draw, 0.1)


func gone(id: int, fade := 0.5) -> void:
	_stop(_weep.get(id), fade)
	_weep.erase(id)


## The horde far away and the music: `st`, `left` as in `levels`. `feeds`: whether a resident eats now.
func ambience(delta: float, all: Dictionary[int, Zombie], st: String, left: float, fed_at: Vector3, feeds := Callable()) -> void:
	_budget = minf(MOST, _budget + MOST * delta)
	if _hush > 0.0:
		_hush -= delta
		if _hush <= 0.0:
			horde.quiet(1.0, 0.5)
	var near := 0
	var eats := false
	var nearest := 900.0
	var ears := _effects.ears()
	for id in all:
		var z := all[id]
		eats = eats or z.mode == Mode.EAT
		var d := z.draw.distance_squared_to(ears)
		if d < nearest and z.act == ZombieKinds.Act.FEED and feeds.is_valid() and feeds.call(z):      # the nearest group that feeds
			nearest = d
			eats = true
			fed_at = z.draw
		if not z.mode in [Mode.HIDDEN, Mode.DEAD, Mode.RISE] and d < NEAR * NEAR:
			near += 1
	if eats and _eating == null:
		_eating = _effects.voice("z_eat_loop", fed_at, {"loop": true, "fade": 0.4})
	elif eats and _eating:
		_eating.move(fed_at, 0.1)
	elif not eats and _eating:
		_stop(_eating, 0.4)
		_eating = null
	horde.step(delta, all)
	_groan(delta, all, ears)
	var want := levels(st, left, near)
	_accent_in -= delta
	if want.y > 0.4 and _level.y < 0.15 and _accent_in <= 0.0:      # the dead are upon him at once
		_accent_in = ACCENT
		_effects.sound("music_accent")
	music(delta, want * (1.0 - 0.7 * calm))


## Now and then one of the far ones groans: the ear counts them before the eye does.
func _groan(delta: float, all: Dictionary[int, Zombie], ears: Vector3) -> void:
	_far_in -= delta
	if _far_in > 0.0:
		return
	_far_in = randf_range(FAR_EVERY[0], FAR_EVERY[1])
	var far: Array[Zombie] = []
	for id in all:
		var z := all[id]
		if z.mode in [Mode.HIDDEN, Mode.DEAD] or z.boss():
			continue
		var d := z.draw.distance_squared_to(ears)
		if d > FAR[0] * FAR[0] and d < FAR[1] * FAR[1]:
			far.append(z)
	if far:
		_effects.sound("z_far", (far.pick_random() as Zombie).draw + Vector3(0, 1.5, 0), _part(), 0.0, randf_range(0.9, 1.1))


## Each page mixes its music by what its player meets. `st` = the state of the fight that he is in, `left` = s to the first hand of an
## assault (INF = no assault, or its hand is out), `near` = awake dead round him.
static func levels(st: String, left: float, near: int) -> Vector2:
	if is_finite(left) and left > 0.0:
		return Vector2.ZERO if left < AssaultSigns.SILENCE else Vector2(0.6 * clampf((AssaultSigns.WARNING - left) / 60.0, 0.0, 1.0), 0.0)
	match st:
		"prep":
			return Vector2(0.6, 0.0)
		"wave":
			return Vector2(0.0, clampf(near / 12.0, 0.0, 1.0))
		"rest":
			return Vector2(0.3, 0.0)
	return Vector2.ZERO


## The two loops go slowly to their levels: to nothing in 2 s.
func music(delta: float, want: Vector2) -> void:
	for i in 2:
		_level[i] = move_toward(_level[i], want[i], delta * (0.5 if want[i] < _level[i] else 0.25))
		if _level[i] <= 0.0:
			if _loops[i]:
				_stop(_loops[i], 0.2)
				_loops[i] = null
			continue
		if _loops[i] == null:
			_loops[i] = _effects.voice(MUSIC[i], null, {"loop": true, "volume": 0.0, "fade": 0.5})
		if _loops[i]:
			_loops[i].set_mix(_level[i], 0.0, 0.3)


func clear() -> void:
	for id: int in _weep.keys():
		gone(id)
	for v: Object in [_eating] + _loops:
		_stop(v, 0.5)
	horde.clear()
	_hush = 0.0
	_loops = [null, null]
	_level = Vector2.ZERO
	_eating = null
