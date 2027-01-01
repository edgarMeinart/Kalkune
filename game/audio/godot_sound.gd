class_name GodotSound
extends Node
## The sound graph of the game in the mixer of Godot, for a run without a page (the app): the functions of web/src/audio.js with the
## same arguments. game/audio/audio.gd holds this node or the page and does not ask which. The numbers of both are in graph.json.
##
## The buses, each one sends to the one before it:
##   Out    the limiter (a compressor as the one of the page, then a hard limit for a peak that is too fast); its volume is the option of the player
##   Hear   the hearing: the echo of the place (K16Echo), a low-pass, the volume of the dulled ears
##   Ring   past the hearing: the ringing of the ears, the hum under water, `bubbles`, `choke`
##   Open   the open air, dull and low in a house; Rain: the rain; Own: the sounds of the own player with their part for the echo
##   ways   one bus for each sound with a place or a cut-off: air (or the cut-off of a voice), wall, the part for the echo (K16Send), panner
##
## What the engine does not have: a filter for one sound (so each one has a bus), a start in the future (so a sound waits here for
## its way of distance / 343 m/s), a delay line that changes (so the Doppler shift of a loop is a change of its pitch), HRTF (so a
## near sound has only left and right), a convolution: the echo is the library native/k16sound.c. Without that library all sounds
## are there, but dry.
##
## The start of a file of Vorbis needs 0.3 ms of the thread of the game (the engine makes a decoder for it), and an assault starts
## hundreds of sounds in a second. So the threads that read the files decode each take shorter than SHORT once: 88 MB of samples for
## 688 of the 736 takes (2026-12-30). The start of such a take needs less than 1 µs.
##
## The panner of the engine gives the sides v (1 - p) and v (1 + p) of a volume v. The page has cos and sin of an angle (equal power).
## So v = (left + right) / 2 goes into the volume of the player, with the falling off, and p = (right - left) / (right + left).
## The volume of a player changes without steps, that of a bus does not.

const WAYS := 48                 ## sounds with a place at one time; the quietest one gives its place to a louder one
const OPEN_WAYS := 16            ## voices of the open air
const ENGINE_RATIO := 2.08136898      ## the compressor of the engine takes this many times the dB that its ratio says
## µs, the shortest attack of the engine. The compressor of a browser sees a peak 6 ms before it comes and is down in time; that of
## the engine sees nothing before. With the 2 ms of the page 16 own shots at one time had 406 samples at the hard limit, with this
## one 2 to 16, and with the second compressor none.
const ATTACK := 20.0
const CEILING := -0.3            ## dB: no sample of the output is above it
const EDGE := -2.0               ## dB: from here the second compressor holds what is too fast for the first one
const SILENT := 1e-5             ## a volume that nobody hears
const TONE := 4000.0             ## Hz of the recorded sine of the ringing
const READERS := 3               ## threads that read the files
const SHORT := 6.0               ## s: a shorter take is kept as samples, a longer one as its file of Vorbis

## A value that goes to its goal as `setTargetAtTime` of Web Audio.
class Slide:
	extends RefCounted
	var v: float
	var to: float
	var tau := 0.0
	var moving := false              ## the next `step` gives a new value

	func _init(value: float) -> void:
		v = value
		to = value

	func aim(goal: float, seconds: float) -> void:
		to = goal
		tau = seconds
		moving = true

	func step(dt: float) -> float:
		if moving:
			if tau > 0.0:
				v += (to - v) * (1.0 - exp(-dt / tau))
			if tau <= 0.0 or absf(to - v) <= 1e-4 * maxf(absf(to), 1e-3):
				v = to
			moving = v != to
		return v

## One player with a bus of its own: the way of one sound to the ears.
class Way:
	extends RefCounted
	var player: AudioStreamPlayer
	var cut: AudioEffectLowPassFilter      ## the air, or the cut-off of a voice
	var wall: AudioEffectLowPassFilter
	var pan: AudioEffectPanner
	var send: AudioEffect            ## K16Send; null without the library
	var open := false                ## its bus goes to the open air
	var busy := false
	var held: Held                   ## a voice or a loop: nothing takes its way
	var heard := 0.0                 ## its volume at the ears at the start
	var gain := 1.0                  ## before the place: the table, the level, the wall
	var placed := false
	var at := Vector3.ZERO
	var ref := 1.0
	var wet := 1.0                   ## the part of its echo
	var sent := 0.0                  ## what goes to the echo, as a part of the volume of the player
	var moves := false               ## from `at` to `to` in the seconds t0 .. t1
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var t0 := 0.0
	var t1 := 0.0
	var fresh := true                ## the place is not set yet
	var turn := 0                    ## the number of the sound that has this way

## A voice of the place or a loop that moves: what `mix`, `move`, `rate`, `wall` and `stop` change.
class Held:
	extends RefCounted
	var id := 0
	var way: Way
	var loop := false                ## with the Doppler shift
	var loud := 1.0
	var level: Slide                 ## a part of the volume of the table
	var cut: Slide
	var rate: Slide
	var wall_gain := Slide.new(1.0)
	var wall_cut: Slide
	var shift := Slide.new(1.0)      ## the Doppler shift of the pitch
	var goal := Vector3.ZERO         ## a voice goes there
	var goal_tau := 0.0
	var delay := 0.0                 ## s: the way of a loop to the ears
	var moved := 0.0
	var starts := 0.0
	var waits := false               ## the first sound of a loop is still on its way
	var ends := INF
	var pitch := 0.0

## A take that waits for its way to the ears.
class Late:
	extends RefCounted
	var wait := 0.0                  ## s after the call
	var at := 0.0
	var run: Callable
	var off := false

## One sound of a battle far away.
class Distant:
	extends RefCounted
	var start := 0.0
	var end := 0.0
	var heard := 0.0
	var late: Late
	var way: Way
	var turn := 0

## One ringing of the ears: two sines and their volume.
class Ringing:
	extends RefCounted
	var players: Array[AudioStreamPlayer] = []
	var parts: Array[float] = []
	var pitch: Array[float] = []
	var level := Slide.new(0.0)
	var loud := 0.0
	var t0 := 0.0
	var seconds := 0.0
	var falls := false

var numbers: Dictionary = (load("res://audio/graph.json") as JSON).data      ## a test changes them before `open`
var echo: AudioEffect                ## K16Echo; null without the library
var limiter: Dictionary = {}         ## of `limiter_of`

var _mix := {}
var _streams: Dictionary[String, Array] = {}
var _loops: Dictionary[AudioStream, AudioStream] = {}
var _last_take: Dictionary[String, int] = {}
var _held: Dictionary[int, Held] = {}
var _last := 0
var _lates: Array[Late] = []
var _distant: Array[Distant] = []
var _rings: Array[Ringing] = []
var _ways: Array[Way] = []
var _free: Array[Way] = []
var _free_open: Array[Way] = []
var _busy: Array[Way] = []
var _spare: Dictionary[StringName, Array] = {}
var _buses: Array[StringName] = []
var _out: StringName
var _hear: StringName
var _ring: StringName
var _open: StringName
var _rain_bus: StringName
var _own: StringName
var _hear_cut: AudioEffectLowPassFilter
var _open_cut: AudioEffectLowPassFilter
var _rain_cut: AudioEffectLowPassFilter
var _own_send: AudioEffect
var _tape: AudioEffectCapture
var _taped := PackedVector2Array()
var _taping := false
var _awake: AudioStreamPlayer      ## plays silence while the tape runs
var _hear_cut_at := Slide.new(0.0)
var _hear_gain := Slide.new(1.0)
var _open_cut_at := Slide.new(0.0)
var _open_gain := Slide.new(1.0)
var _open_wet := Slide.new(1.0)
var _rain_cut_at := Slide.new(0.0)
var _rain_gain := Slide.new(0.0)
var _hum_gain := Slide.new(0.0)
var _volume := Slide.new(1.0)
var _rain: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _tones: Array[AudioStreamWAV] = []
var _place := "yard"
var _inside := false
var _ear := Vector3.ZERO
var _right := Vector3.RIGHT
var _up := Vector3.UP
var _ear_moved := true
var _now := 0.0
var _speed := 343.0
var _open_hz := 20000.0
var _threads: Array[Thread] = []
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _jobs: Array[Callable] = []
var _quit := false


# ---------------------------------------------------------------- the numbers

static func air_cut(g: Dictionary, d: float) -> float:
	return maxf(g.air[1], g.open * exp(-d / g.air[0]))


static func wet_of(g: Dictionary, place: String, ref: float, d: float) -> float:
	return g.reverb[place].wet * ref / (ref + g.wetFall * d) if ref > 0.0 else 0.0


## The volume of a player and the turn of the panner of the engine for the sides `left` and `right`.
static func panned(left: float, right: float) -> Vector2:
	var sum := left + right
	return Vector2(0.5 * sum, (right - left) / sum) if sum > 0.0 else Vector2.ZERO


## The compressor of a browser (DynamicsCompressorKernel of WebKit, Blink and Gecko) for the engine: below `threshold` it does
## nothing, in the `knee` dB above it the curve bends, then `ratio` dB of the input give 1 dB. All that comes out is louder by
## `makeup`: the browser adds (1 / its output at full input) ^ 0.6. The engine has no knee: `threshold` here is the one of a
## straight line that meets the curve of the browser above the knee. `ratio` = the number that the compressor of the engine needs.
static func limiter_of(l: Dictionary) -> Dictionary:
	var line := db_to_linear(l.threshold)
	var knee_db: float = l.threshold + l.knee
	var knee := db_to_linear(knee_db)
	var curve := func(x: float, k: float) -> float: return x if x < line else line + (1.0 - exp(-k * (x - line))) / k
	var low := 0.1
	var high := 10000.0
	var k := 5.0
	for i in 15:      # the slope at the end of the knee is 1 / ratio
		var slope: float = (linear_to_db(curve.call(knee * 1.001, k)) - linear_to_db(curve.call(knee, k))) / (linear_to_db(knee * 1.001) - knee_db)
		if slope < 1.0 / l.ratio:
			high = k
		else:
			low = k
		k = sqrt(low * high)
	var bent: float = linear_to_db(curve.call(knee, k))      # dB of the output at the end of the knee
	var full: float = bent + (0.0 - knee_db) / l.ratio
	var part: float = 1.0 - 1.0 / l.ratio
	return {"threshold": (bent - knee_db / l.ratio) / part, "makeup": -0.6 * full, "ratio": 1.0 / (1.0 - part / ENGINE_RATIO)}


# ---------------------------------------------------------------- the start and the end

## `table` = JSON { title: [volume, distance with the full volume (m), distance where it is not played] }.
func open(table: String) -> void:
	_mix = JSON.parse_string(table)
	_speed = numbers.speed
	_open_hz = numbers.open
	limiter = limiter_of(numbers.limiter)
	var library := Helper.root().path_join("build/native/k16sound.gdextension")
	if not ClassDB.class_exists(&"K16Echo") and FileAccess.file_exists(library):
		GDExtensionManager.load_extension(library)
	var with_echo := ClassDB.class_exists(&"K16Echo")
	print("sound: the mixer of the engine, %d Hz, %s" % [AudioServer.get_mix_rate(), "with the echo of the places" if with_echo else "dry: no library %s (tools/sound_lib.sh)" % library])
	_out = _bus("Out", &"Master")
	var squeeze := AudioEffectCompressor.new()
	squeeze.threshold = limiter.threshold
	squeeze.ratio = limiter.ratio
	squeeze.gain = limiter.makeup
	squeeze.attack_us = ATTACK
	squeeze.release_ms = numbers.limiter.release * 1e3
	var clamp := AudioEffectLimiter.new()      # it has no state: the gain of AudioEffectHardLimiter stays low after a loud sound
	clamp.ceiling_db = CEILING
	clamp.threshold_db = CEILING
	clamp.soft_clip_db = -CEILING
	# the first sample of a near shot gets past `squeeze` with a third of what it has too much; this one takes two thirds of that again. It does
	# nothing below EDGE
	var second := AudioEffectCompressor.new()
	second.threshold = EDGE
	second.ratio = 1.0 / (1.0 - 1.0 / ENGINE_RATIO)
	second.attack_us = ATTACK
	second.release_ms = 20.0
	_effects(_out, [squeeze, second, clamp])
	_hear = _bus("Hear", _out)
	_hear_cut = _lowpass()
	if with_echo:
		echo = ClassDB.instantiate(&"K16Echo")
		var i := 0
		for place: String in numbers.places:
			var shape: Array = numbers.places[place]
			echo.call(&"place", i, shape[0], shape[1], shape[3], shape[4])
			for one: Array in shape[2]:
				echo.call(&"reflection", i, one[0], one[1])
			echo.call(&"feed", i, 1.0 if place == _place else 0.0, 0.0)
			_jobs.append(Callable(echo, &"build").bind(i, AudioServer.get_mix_rate()))
			i += 1
		_effects(_hear, [echo, _hear_cut])
	else:
		_effects(_hear, [_hear_cut])
	_ring = _bus("Ring", _out)
	_open = _bus("Open", _hear)
	_open_cut = _lowpass()
	_effects(_open, [_open_cut])
	_rain_bus = _bus("Rain", _hear)
	_rain_cut = _lowpass()
	_effects(_rain_bus, [_rain_cut])
	_own = _bus("Own", _hear)
	if with_echo:
		_own_send = ClassDB.instantiate(&"K16Send")
		_own_send.call(&"send", numbers.reverb[_place].own, 1.0)
		_effects(_own, [_own_send])
	for i in WAYS + OPEN_WAYS:
		var w := Way.new()
		w.open = i >= WAYS
		var bus := _bus("Way %d" % i, _open if w.open else _hear)
		w.cut = _lowpass()
		w.wall = _lowpass()
		w.pan = AudioEffectPanner.new()
		if with_echo:
			w.send = ClassDB.instantiate(&"K16Send")
			_effects(bus, [w.cut, w.wall, w.send, w.pan])
		else:
			_effects(bus, [w.cut, w.wall, w.pan])
		w.player = _player(bus)
		w.player.finished.connect(_ended.bind(w))
		_ways.append(w)
		(_free_open if w.open else _free).append(w)
	_rain = _player(_rain_bus)
	_hum = _player(_ring)
	for s: Slide in [_hear_cut_at, _open_cut_at, _rain_cut_at]:
		s.aim(_open_hz, 0.0)
	_hear_gain.aim(1.0, 0.0)
	_volume.aim(_volume.to, 0.0)
	_jobs.append(_make_tones)
	_now = _time()
	for i in READERS:
		_threads.append(Thread.new())
		_threads[i].start(_work)
	for job in _jobs:
		_wake.post()


func _exit_tree() -> void:
	_close()
	for i in range(_buses.size() - 1, -1, -1):
		AudioServer.remove_bus(AudioServer.get_bus_index(_buses[i]))
	_buses.clear()


## The end of the program frees this node without `_exit_tree`: the threads end here too, else they still hold their work then.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_close()


func _close() -> void:
	if _threads.is_empty():
		return
	_lock.lock()
	_quit = true
	_lock.unlock()
	for thread in _threads:
		_wake.post()
	for thread in _threads:
		thread.wait_to_finish()
	_threads.clear()
	for l in _lates:      # they hold each other
		l.run = Callable()
	for w in _ways:
		w.held = null


func _bus(title: String, to: StringName) -> StringName:
	var i := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(i, "K16 " + title)
	AudioServer.set_bus_send(i, to)
	var bus := StringName(AudioServer.get_bus_name(i))      # the engine gives a second one another name
	_buses.append(bus)
	return bus


func _effects(bus: StringName, all: Array) -> void:
	for effect: AudioEffect in all:
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), effect)


## A low-pass as the one of the page: 12 dB for an octave, `q` dB at the cut-off.
func _lowpass() -> AudioEffectLowPassFilter:
	var f := AudioEffectLowPassFilter.new()
	f.cutoff_hz = numbers.open
	f.resonance = db_to_linear(numbers.q)
	f.db = AudioEffectFilter.FILTER_6DB      # one stage of the filter of the engine has 2 poles
	return f


func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


# ---------------------------------------------------------------- the files

## Reads all takes of a sound on other threads; `done.call([title, takes that came, fault])`.
func load(title: String, takes: int, done: Callable) -> void:
	_lock.lock()
	_jobs.append(_read.bind(title, takes, done))
	_lock.unlock()
	_wake.post()


## One of the other threads.
func _work() -> void:
	while true:
		_wake.wait()
		_lock.lock()
		var job: Callable = _jobs.pop_front() if not _quit else Callable()
		_lock.unlock()
		if not job.is_valid():
			return
		job.call()


func _read(title: String, takes: int, done: Callable) -> void:
	var got: Array[AudioStream] = []
	var fault := ""
	var dir := Helper.root().path_join("build/raw/sfx")
	for i in takes:
		var file := dir.path_join("%s%s.ogg" % [title, "_%d" % (i + 1) if takes > 1 else ""])
		var stream := AudioStreamOggVorbis.load_from_file(file) if FileAccess.file_exists(file) else null
		if stream:
			got.append(_samples(stream) if stream.get_length() < SHORT else stream)
		else:
			fault = "%s: no file %s" % [title, file.get_file()]
	_came.call_deferred(title, got, fault, done)


func _came(title: String, got: Array[AudioStream], fault: String, done: Callable) -> void:
	if not got.is_empty():
		_streams[title] = got
	done.call([title, got.size(), fault])


## The samples of a take, one side of 16 bits at the rate of the mixer: the decoder of the engine gives frames of two sides of 32
## bits, and the reader of WAV files of the engine makes the samples from them.
func _samples(take: AudioStream) -> AudioStream:
	var rate := int(AudioServer.get_mix_rate())
	var playback := take.instantiate_playback()
	playback.start()
	return AudioStreamWAV.load_from_buffer(wav_of(playback.mix_audio(1.0, ceili(take.get_length() * rate))), {"force/mono": true})


## One second of a sine and one of its octave, which loop: the ringing of the ears.
func _make_tones() -> void:
	var rate := int(AudioServer.get_mix_rate())
	var made: Array[AudioStreamWAV] = []
	for octave in 2:
		var data := PackedByteArray()
		data.resize(2 * rate)
		for i in rate:
			data.encode_s16(2 * i, roundi(32767.0 * sin(TAU * TONE * (octave + 1) * i / rate)))
		var tone := AudioStreamWAV.new()
		tone.format = AudioStreamWAV.FORMAT_16_BITS
		tone.mix_rate = rate
		tone.data = data
		made.append(_round(tone))
	(func() -> void: _tones = made).call_deferred()


## Samples of one side and 16 bits as a loop. At the end of a loop the engine reads the frame after it: the first one stands there
## again, else that frame is not a part of the samples and clicks.
static func _round(samples: AudioStreamWAV) -> AudioStreamWAV:
	var data := samples.data
	samples.loop_end = data.size() / 2
	samples.data = data + data.slice(0, 2)
	samples.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return samples


## The take with a loop: the takes themselves are the single sounds.
func _looped(take: AudioStream) -> AudioStream:
	if not _loops.has(take):
		if take is AudioStreamWAV:
			_loops[take] = _round(take.duplicate())
		else:
			var file := AudioStreamOggVorbis.new()
			file.packet_sequence = (take as AudioStreamOggVorbis).packet_sequence
			file.loop = true
			_loops[take] = file
	return _loops[take]


func _next(title: String, takes: Array) -> AudioStream:
	var i := randi() % takes.size()
	if i == _last_take.get(title, -1):      # not the same take two times in sequence
		i = (i + 1) % takes.size()
	_last_take[title] = i
	return takes[i]


# ---------------------------------------------------------------- the ways

## A free way for a sound with the volume `heard` at the ears, or null: all ways have louder sounds.
func _way(heard: float, open_air := false) -> Way:
	var free := _free_open if open_air else _free
	if not free.is_empty():
		return free.pop_back()
	var least: Way = null
	for w in _busy:
		if w.held == null and w.open == open_air and (least == null or w.heard < least.heard):
			least = w
	if least == null or least.heard >= heard:
		return null
	least.player.stop()
	_busy.erase(least)
	return least


func _time() -> float:
	return Time.get_ticks_usec() / 1e6


func _take(w: Way) -> void:
	w.busy = true
	w.turn += 1
	w.fresh = true
	w.moves = false
	_busy.append(w)


## The player of a way ended by itself.
func _ended(w: Way) -> void:
	if w.busy:
		_release(w)


func _release(w: Way) -> void:
	w.busy = false
	w.player.stop()
	_busy.erase(w)
	if w.held:
		_held.erase(w.held.id)
		w.held = null
	(_free_open if w.open else _free).append(w)


func _later(wait: float, run: Callable) -> Late:
	var l := Late.new()
	l.wait = wait
	l.at = _time() + wait
	l.run = run
	_lates.append(l)
	return l


## A sound without a place and without a filter on one of the common buses.
func _plain(bus: StringName, stream: AudioStream, gain: float, pitch: float) -> AudioStreamPlayer:
	var spare: Array = _spare.get_or_add(bus, [])
	var p: AudioStreamPlayer
	if spare.is_empty():
		p = _player(bus)
		p.finished.connect(_idle.bind(p))
	else:
		p = spare.pop_back()
	p.stream = stream
	p.volume_linear = gain
	p.pitch_scale = pitch
	p.play()
	return p


## The player of a sound without a place is free again.
func _idle(p: AudioStreamPlayer) -> void:
	_spare[p.bus].append(p)


## Starts a take at a place. `wall` = 0, or the volume behind it.
func _start(stream: AudioStream, gain: float, pitch: float, at: Vector3, ref: float, cut: float, wall: float, heard: float) -> Way:
	var w := _way(heard)
	if w == null:
		return null
	_take(w)
	w.heard = heard
	w.gain = gain * (wall if wall > 0.0 else 1.0)
	w.placed = true
	w.at = at
	w.ref = ref
	w.wet = 1.0
	w.cut.cutoff_hz = cut
	w.wall.cutoff_hz = numbers.wall[1] if wall > 0.0 else _open_hz
	_set_place(w)
	w.player.stream = stream
	w.player.pitch_scale = pitch
	w.player.play()
	return w


## The volume, the sides and the part for the echo of a way by its place and the ears.
func _set_place(w: Way) -> void:
	var start := 1.0 if w.fresh else 0.0      # the part for the echo of a new sound is there at once
	w.fresh = false
	if not w.placed:
		w.player.volume_linear = maxf(w.gain, SILENT)
		w.pan.pan = 0.0
		w.sent = 0.0
		if w.send:
			w.send.call(&"send", 0.0, start)
		return
	var v := w.at - _ear
	var d := v.length()
	var fall := w.ref / maxf(w.ref, d) if w.ref > 0.0 else 0.0
	var up := v.dot(_up)
	var flat := sqrt(maxf(0.0, d * d - up * up))
	var turn := 0.25 * PI + 0.5 * asin(clampf(v.dot(_right) / flat, -1.0, 1.0)) if flat > 1e-6 else 0.25 * PI
	var left := cos(turn)
	var right := sin(turn)
	var both := 0.5 * (left + right) * fall
	w.player.volume_linear = maxf(w.gain * both, SILENT)
	w.pan.pan = (right - left) / (right + left)
	w.sent = w.wet * wet_of(numbers, _place, w.ref, d) / both if both > 1e-9 else 0.0
	if w.send:
		w.send.call(&"send", w.sent, start)


# ---------------------------------------------------------------- one take

## One take. `placed` = it sounds at x, y, z; else it is a sound of the own player. `delay` in s (the way to the ears adds its own).
## `moves` = it goes to tx, ty, tz while it plays. `wall` = one is between it and the ears.
func play(title: String, placed: bool, x: float, y: float, z: float, level: float, delay: float, moves: bool, tx: float, ty: float, tz: float, rate: float, wall: bool) -> void:
	var takes: Array = _streams.get(title, [])
	if takes.is_empty():
		return
	var row: Array = _mix[title]
	var stream := _next(title, takes)
	var pitch: float = rate * (numbers.take[0] + randf() * numbers.take[1])
	var gain: float = row[0] * level
	if not placed:
		var bus := _ring if title in numbers.clear else _own if row[1] > 0.0 else _hear      # no echo for the sounds of the HUD
		if delay > 0.0:
			_later(delay, _plain.bind(bus, stream, gain, pitch))
		else:
			_plain(bus, stream, gain, pitch)
		return
	var at := Vector3(x, y, z)
	var d := at.distance_to(_ear)
	var ref: float = row[1]
	var behind: float = numbers.wall[0] if wall else 0.0
	var heard := gain * (behind if wall else 1.0) * (ref / maxf(ref, d) if ref > 0.0 else 0.0)
	var begin := func() -> void:
		var w := _start(stream, gain, pitch, at, ref, air_cut(numbers, d), behind, heard)
		if w and moves:
			w.moves = true
			w.from = at
			w.to = Vector3(tx, ty, tz)
			w.t0 = _now
			w.t1 = _now + stream.get_length() / pitch
	_later(delay + d / _speed, begin)


## One take of a battle far away. `heard` = its volume at the ears, `open_part` = 1, or the part that comes round a hill or a wall.
## The loudest `farVoices` stay.
func far(title: String, x: float, y: float, z: float, heard: float, rate: float, open_part: float) -> bool:
	var takes: Array = _streams.get(title, [])
	if takes.is_empty():
		return false
	var row: Array = _mix[title]
	var ref: float = row[1]
	var stream := _next(title, takes)
	var at := Vector3(x, y, z)
	var d := at.distance_to(_ear)
	var now := _time()
	var one := Distant.new()
	one.start = now + d / _speed
	one.end = one.start + stream.get_length() / rate
	one.heard = heard * open_part
	_distant = _distant.filter(func(o: Distant) -> bool: return o.end >= now)
	var beside := _distant.filter(func(o: Distant) -> bool: return o.end > one.start and o.start < one.end)
	if beside.size() >= int(numbers.farVoices):
		var weak: Distant = beside[0]
		for o: Distant in beside:
			if o.heard < weak.heard:
				weak = o
		if weak.heard >= one.heard:
			return false
		weak.late.off = true
		if weak.way:      # the engine ends a sound without a click
			_later(maxf(0.0, one.start - numbers.farFade[1] - now), _end_distant.bind(weak))
		_distant.erase(weak)
	var gain := heard * maxf(d, ref) / ref
	var begin := func() -> void:
		one.way = _start(stream, gain, rate, at, ref, air_cut(numbers, d), open_part if open_part < 1.0 else 0.0, one.heard)
		if one.way:
			one.turn = one.way.turn
	one.late = _later(one.start - now, begin)
	_distant.append(one)
	return true


func _end_distant(one: Distant) -> void:
	if one.way.busy and one.way.turn == one.turn:
		_release(one.way)


# ---------------------------------------------------------------- voices and loops

func _hold(w: Way, loud: float) -> Held:
	var h := Held.new()
	_last += 1
	h.id = _last
	h.way = w
	h.loud = loud
	h.moved = _time()
	w.held = h
	_held[h.id] = h
	return h


## An ambient voice: a take, its volume, a low-pass of `cut` Hz (a door, a window, a wall), the panner and the send. `outdoor` = dull and
## low when the ears are in a house. `fade` s: the fade in. No delay of the way: such a sound has no moment that the eyes see. The number of it, or 0.
func voice(title: String, placed: bool, x: float, y: float, z: float, looped: bool, level: float, cut: float, fade: float, rate: float, outdoor: bool, moves: bool, tx: float, ty: float, tz: float) -> int:
	var takes: Array = _streams.get(title, [])
	if takes.is_empty():
		return 0
	var row: Array = _mix[title]
	var w := _way(INF, outdoor)
	if w == null:
		return 0
	var stream: AudioStream = takes.pick_random()
	_take(w)
	var h := _hold(w, row[0])
	h.level = Slide.new(0.0)
	h.level.aim(level, fade / 3.0)
	h.level.step(0.0)
	h.cut = Slide.new(cut)
	h.wall_cut = Slide.new(_open_hz)
	h.rate = Slide.new(rate)
	w.placed = placed
	w.at = Vector3(x, y, z)
	h.goal = w.at
	w.ref = row[1]
	w.wet = _open_wet.v if outdoor else 1.0
	if moves and placed:
		w.moves = true
		w.from = w.at
		w.to = Vector3(tx, ty, tz)
		w.t0 = h.moved
		w.t1 = h.moved + stream.get_length() / rate
	_advance(h, 0.0)
	_set_place(w)
	w.player.stream = _looped(stream) if looped else stream
	w.player.play(randf() * stream.get_length() if looped else 0.0)
	return h.id


## A loop at a place that moves (a rocket, an engine). Its sound comes distance / 343 m/s later; a source that comes near is heard
## higher, one that goes away lower (Doppler): the pitch is 1 - the change of that time in a second.
func loop(title: String, x: float, y: float, z: float, wall: bool) -> int:
	var takes: Array = _streams.get(title, [])
	if takes.is_empty():
		return 0
	var row: Array = _mix[title]
	var w := _way(INF)
	if w == null:
		return 0
	_take(w)
	var h := _hold(w, row[0])
	h.loop = true
	w.placed = true
	w.at = Vector3(x, y, z)
	w.ref = row[1]
	w.wet = 1.0
	var d := w.at.distance_to(_ear)
	h.level = Slide.new(1.0)
	h.cut = Slide.new(air_cut(numbers, d))
	h.rate = Slide.new(1.0)
	h.wall_cut = Slide.new(numbers.wall[1] if wall else _open_hz)
	h.wall_gain = Slide.new(numbers.wall[0] if wall else 1.0)
	h.delay = minf(numbers.line - 0.1, d / _speed)
	h.starts = h.moved + h.delay
	h.waits = true
	w.player.stream = _looped(takes[0])
	_advance(h, 0.0)
	_set_place(w)
	return h.id


## What changes of a voice or a loop in this frame.
func _advance(h: Held, dt: float) -> void:
	var w := h.way
	w.gain = h.loud * h.level.step(dt) * h.wall_gain.step(dt)
	w.cut.cutoff_hz = h.cut.step(dt)
	w.wall.cutoff_hz = h.wall_cut.step(dt)
	if h.goal_tau > 0.0 and w.at != h.goal:
		w.at += (h.goal - w.at) * (1.0 - exp(-dt / h.goal_tau))
	var pitch := h.rate.step(dt)
	if h.loop:
		if _now - h.moved > 0.1:      # it stands still
			h.shift.aim(1.0, 0.02)
		pitch *= h.shift.step(dt)
		if h.waits and _now >= h.starts:
			h.waits = false
			w.player.play()
	if pitch != h.pitch:
		h.pitch = pitch
		w.player.pitch_scale = maxf(pitch, 0.01)


## A new volume (a part of that of the table) and cut-off (0 = as it is) of a voice or a loop, reached in about `s` s.
func mix(id: int, v: float, c: float, s: float) -> void:
	var h: Held = _held.get(id)
	if h == null:
		return
	if h.loop:
		h.level.aim(v, 0.05)
		return
	h.level.aim(v, s / 3.0)
	if c > 0.0:
		h.cut.aim(c, s / 3.0)


func move(id: int, x: float, y: float, z: float, s: float) -> void:
	var h: Held = _held.get(id)
	if h == null or not h.way.placed:
		return
	var to := Vector3(x, y, z)
	if not h.loop:
		h.goal = to
		h.goal_tau = s / 3.0
		return
	var now := _time()
	var dt := maxf(1e-3, now - h.moved)
	var d := to.distance_to(_ear)
	var most: float = numbers.doppler * dt
	var delay := maxf(h.delay - most, minf(minf(h.delay + most, numbers.line - 0.1), d / _speed))
	h.shift.aim(1.0 - (delay - h.delay) / dt, 0.02)
	h.delay = delay
	h.moved = now
	h.cut.aim(air_cut(numbers, d), 0.05)
	h.way.at = to


func rate(id: int, r: float) -> void:
	var h: Held = _held.get(id)
	if h:
		h.rate.aim(r, 0.05 if h.loop else 0.1)


func wall(id: int, on: bool) -> void:
	var h: Held = _held.get(id)
	if h and h.loop:
		h.wall_cut.aim(numbers.wall[1] if on else _open_hz, 0.1)
		h.wall_gain.aim(numbers.wall[0] if on else 1.0, 0.1)


## A voice fades out in `s` s. A loop ends when the sound that is on its way has arrived.
func stop(id: int, s: float) -> void:
	var h: Held = _held.get(id)
	if h == null:
		return
	_held.erase(id)      # nothing changes it any more
	if h.loop:
		h.ends = _time() + h.delay
	else:
		h.level.aim(0.0, s / 3.0)
		h.ends = _time() + s + 0.05


# ---------------------------------------------------------------- the ears

## The ears: the place, the way they look, the way up.
func ears(x: float, y: float, z: float, fx: float, fy: float, fz: float, ux: float, uy: float, uz: float) -> void:
	var front := Vector3(fx, fy, fz)
	_ear = Vector3(x, y, z)
	_right = front.cross(Vector3(ux, uy, uz)).normalized()
	_up = _right.cross(front).normalized()
	_ear_moved = true


## The ears are in a house, or in the open air.
func indoors(on: bool) -> void:
	if on == _inside:
		return
	_inside = on
	_place = "room" if on else "yard"
	var s: float = numbers.indoorsGlide
	if echo:
		var i := 0
		for place: String in numbers.places:
			echo.call(&"feed", i, 1.0 if place == _place else 0.0, numbers.placeGlide)
			i += 1
		_own_send.call(&"send", numbers.reverb[_place].own, 1.0)
	_open_cut_at.aim(numbers.outIndoors[1] if on else _open_hz, s)
	_open_gain.aim(numbers.outIndoors[0] if on else 1.0, s)
	_open_wet.aim(numbers.outIndoors[2] if on else 1.0, s)
	_rain_cut_at.aim(numbers.rainIndoors[1] if on else _open_hz, s)
	_ear_moved = true


## 0 = no rain.
func rain(level: float) -> void:
	_rain_gain.aim((numbers.rain + level if level > 0.0 else 0.0) * (numbers.rainIndoors[0] if _inside else 1.0) * _mix.rain_loop[0], numbers.indoorsGlide)


## The hearing: the cut-off and the volume of all but the ringing.
func hearing(cut: float, level: float) -> void:
	_hear_cut_at.aim(cut, numbers.hearingGlide)
	_hear_gain.aim(level, numbers.hearingGlide)


## The hum of the water.
func under(on: bool) -> void:
	_hum_gain.aim(_mix.under_loop[0] if on else 0.0, numbers.underGlide)


## The ears ring after a loud sound of the strength 0..1: a high whistle that drifts a little, with a recording over it.
func ring(strength: float) -> void:
	var shape: Dictionary = numbers.ring
	var loud: float = _mix.ear_ring[0] * strength
	if not _tones.is_empty():
		var r := Ringing.new()
		r.t0 = _time()
		r.seconds = shape.seconds[0] + shape.seconds[1] * strength
		r.loud = loud
		r.level.aim(loud * shape.level, shape.rise)
		for i in shape.tones.size():
			var tone: Array = shape.tones[i]
			var hz: float = tone[0] + randf() * tone[1]
			var octave := 1 if hz > 1.5 * TONE else 0
			r.pitch.append(hz / (TONE * (octave + 1)))
			r.parts.append(tone[2])
			r.players.append(_plain(_ring, _tones[octave], SILENT, r.pitch[i]))
		_rings.append(r)
	var takes: Array = _streams.get("ear_ring", [])
	if not takes.is_empty():
		_plain(_ring, takes[0], loud, 1.0)


## The option of the player, 0..1.
func volume(v: float) -> void:
	_volume.aim(v, numbers.volumeGlide)


## For tests: all voices and loops end.
func hush() -> void:
	for id: int in _held.keys():
		stop(id, 0.3)


## The output before the option of the player, from `tape(true)` to `tape(false)`, which gives its frames (x = left, y = right).
## AudioEffectCapture gives the samples of the bus as they are. AudioEffectRecord keeps 16 bits of them: the end of an echo is
## below that. A silent player keeps the bus at work meanwhile, else the mixer leaves out the time without sound.
func tape(on: bool) -> PackedVector2Array:
	if _tape == null:
		_tape = AudioEffectCapture.new()
		_tape.buffer_length = 2.0
		AudioServer.add_bus_effect(AudioServer.get_bus_index(_out), _tape)
		var silence := AudioStreamWAV.new()
		silence.format = AudioStreamWAV.FORMAT_16_BITS
		silence.data = PackedByteArray([0, 0, 0, 0])
		_awake = _player(_out)
		_awake.stream = _round(silence)
	var got := PackedVector2Array()
	if _taping:
		_taped.append_array(_tape.get_buffer(_tape.get_frames_available()))
		got = _taped
		_taped = PackedVector2Array()
	_tape.clear_buffer()
	_taping = on
	if on != _awake.playing:
		_awake.playing = on
	return got


## The frames of `tape` as the bytes of a WAV file with samples of 32 bits.
static func wav_of(frames: PackedVector2Array) -> PackedByteArray:
	var rate := int(AudioServer.get_mix_rate())
	var data := frames.to_byte_array()
	var head := PackedByteArray()
	head.resize(44)
	for row: Array in [[0, "RIFF"], [8, "WAVE"], [12, "fmt "], [36, "data"]]:
		for i in 4:
			head[row[0] + i] = (row[1] as String).unicode_at(i)
	head.encode_u32(4, 36 + data.size())
	head.encode_u32(16, 16)
	head.encode_u16(20, 3)      # samples with a point
	head.encode_u16(22, 2)
	head.encode_u32(24, rate)
	head.encode_u32(28, 8 * rate)
	head.encode_u16(32, 8)
	head.encode_u16(34, 32)
	head.encode_u32(40, data.size())
	return head + data


## For tests: the sounds that are loaded, the voices, the place.
func state() -> String:
	return JSON.stringify({"context": "running", "rate": AudioServer.get_mix_rate(), "sounds": _streams.size(), "loops": _held.size(), "place": _place,
		"ways": _busy.size(), "waiting": _lates.size(), "echo": echo != null})


# ---------------------------------------------------------------- each frame

func _process(_delta: float) -> void:
	if _threads.is_empty():
		return
	var now := _time()
	var dt := now - _now
	_now = now
	for i in range(_lates.size() - 1, -1, -1):
		var l := _lates[i]
		if l.off or l.at <= now:
			_lates.remove_at(i)
			if not l.off:
				l.run.call()
			l.run = Callable()      # it can hold the object that holds it
	_common(dt)
	if _taping:
		_taped.append_array(_tape.get_buffer(_tape.get_frames_available()))
	var moved := _ear_moved
	_ear_moved = false
	for i in range(_busy.size() - 1, -1, -1):
		var w := _busy[i]
		var h := w.held
		if h:
			if now >= h.ends:
				_release(w)
				continue
			_advance(h, dt)
		if w.moves:
			w.at = w.from.lerp(w.to, clampf((now - w.t0) / (w.t1 - w.t0), 0.0, 1.0))
		if moved or h or w.moves or w.fresh:
			_set_place(w)
	for i in range(_rings.size() - 1, -1, -1):
		_ringing(_rings[i], dt, now)


## The buses and the loops that all sounds share.
func _common(dt: float) -> void:
	if _hear_cut_at.moving:
		_hear_cut.cutoff_hz = _hear_cut_at.step(dt)
	if _hear_gain.moving:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(_hear), numbers.master * _hear_gain.step(dt))
	if _volume.moving:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(_out), _volume.step(dt))
	if _open_cut_at.moving:
		_open_cut.cutoff_hz = _open_cut_at.step(dt)
	if _rain_cut_at.moving:
		_rain_cut.cutoff_hz = _rain_cut_at.step(dt)
	if _open_gain.moving:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(_open), _open_gain.step(dt))
	if _open_wet.moving:
		var wet := _open_wet.step(dt)
		for w in _busy:
			if w.open and w.placed:
				w.wet = wet
	_loop_of(_rain, "rain_loop", _rain_gain, dt)
	_loop_of(_hum, "under_loop", _hum_gain, dt)


## A loop that is always there while its volume is not 0: the rain, the hum under water.
func _loop_of(p: AudioStreamPlayer, title: String, level: Slide, dt: float) -> void:
	if not level.moving and (level.v > 0.0) == p.playing:
		return
	var v := level.step(dt)
	if v <= SILENT and level.to <= 0.0:
		p.stop()
		return
	p.volume_linear = maxf(v, SILENT)
	if not p.playing and _streams.has(title):
		p.stream = _looped(_streams[title][0])
		p.play()


func _ringing(r: Ringing, dt: float, now: float) -> void:
	var shape: Dictionary = numbers.ring
	var t := now - r.t0
	if t > r.seconds + 1.0:
		for p in r.players:
			p.stop()
			_idle(p)
		_rings.erase(r)
		return
	if not r.falls and t >= shape.hold:
		r.falls = true
		r.level.aim(0.0, r.seconds / shape.fall)
	var v := r.level.step(dt)
	var drift: float = lerpf(1.0, shape.drift, minf(1.0, t / r.seconds))
	for i in r.players.size():
		r.players[i].volume_linear = maxf(v * r.parts[i], SILENT)
		r.players[i].pitch_scale = r.pitch[i] * drift
