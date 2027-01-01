extends RefCounted
## The player of the app (game/audio/godot_sound.gd) in the mixer of the engine. Without a window the engine mixes all sounds in
## real time on its thread and throws the result away (the driver Dummy), so the samples of the output bus (`GodotSound.tape`) are
## what a player hears. The numbers of the page are in data/sound.json (tools/sound_ways.mjs: the real graph of web/src/audio.js).

const TONES: Array[float] = [250.0, 1000.0]      ## Hz of the test sound; each has the amplitude TONE
const TONE := 0.3
const CLICK := 0.5

## An `Audio` without a page and without a player: what the game did before the app had sound.
class Silent:
	extends Node
	func play(_title: String, _placed: bool, _x: float, _y: float, _z: float, _level: float, _delay: float, _moves: bool, _tx: float, _ty: float, _tz: float, _rate: float, _wall: bool) -> void: pass
	func far(_title: String, _x: float, _y: float, _z: float, _heard: float, _rate: float, _open: float) -> bool: return true
	func voice(_title: String, _placed: bool, _x: float, _y: float, _z: float, _looped: bool, _level: float, _cut: float, _fade: float, _rate: float, _outdoor: bool, _moves: bool, _tx: float, _ty: float, _tz: float) -> int: return 1
	func mix(_id: int, _v: float, _c: float, _s: float) -> void: pass
	func move(_id: int, _x: float, _y: float, _z: float, _s: float) -> void: pass
	func ring(_strength: float) -> void: pass
	func ears(_x: float, _y: float, _z: float, _fx: float, _fy: float, _fz: float, _ux: float, _uy: float, _uz: float) -> void: pass

var t: Object
var _world: Node                 ## holds the player; run.gd frees it after the suite
var _sound: GodotSound
var _table: Dictionary = (load("res://audio/mix.json") as JSON).data
var _page: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/sound.json"))
var _faults: Array[String] = []
var _slowest := 0.0              ## ms: the longest frame while the files came
var _rate := 44100


func _frames(n: int) -> void:
	for i in n:
		await (t as SceneTree).process_frame


func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await (t as SceneTree).process_frame


## A sound of 16 bits from a function of the frame number.
func _wav(seconds: float, sample: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var n := int(seconds * _rate)
	data.resize(2 * n)
	for i in n:
		data.encode_s16(2 * i, roundi(32767.0 * sample.call(i)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = _rate
	w.data = data
	return w


## The player with all sounds of the table, and the test sounds `tone` and `click`. A take has its exact speed, and the place of
## the ears changes at once.
func _open() -> GodotSound:
	if _sound:
		return _sound
	_rate = int(AudioServer.get_mix_rate())
	_world = Node.new()
	(t as SceneTree).root.add_child(_world)
	_sound = GodotSound.new()
	_sound.numbers = _sound.numbers.duplicate(true)
	_sound.numbers.take = [1.0, 0.0]
	_sound.numbers.indoorsGlide = 0.0
	_sound.numbers.placeGlide = 0.0
	_world.add_child(_sound)
	var table: Dictionary = _table.mix.duplicate()
	table.tone = [1.0, 40.0, 3000.0]
	table.click = [1.0, 1.0, 100.0]
	_sound.open(JSON.stringify(table))
	_slowest = await _read(_sound)
	for again in 2:      # a long frame can come from another program: without one in one of three loads, the files are not its cause
		if _slowest >= 20.0:
			var second := GodotSound.new()
			_world.add_child(second)
			second.open(JSON.stringify(table))
			_slowest = minf(_slowest, await _read(second))
			second.queue_free()
	_sound._streams["tone"] = [_wav(0.9, func(i: int) -> float: return TONE * (sin(TAU * TONES[0] * i / _rate) + sin(TAU * TONES[1] * i / _rate)))]
	_sound._streams["click"] = [_wav(0.1, func(i: int) -> float: return CLICK if i == 20 else 0.0)]
	await _wait(0.3)      # the responses of the echo and the sines of the ringing are made on the other thread
	return _sound


## All files of the table come into `sound`; the ms of the longest frame meanwhile.
func _read(sound: GodotSound) -> float:
	var came := [0]
	var done := func(args: Array) -> void:
		came[0] += 1
		if args[2]:
			_faults.append(args[2])
	for title: String in _table.takes:
		sound.load(title, int(_table.takes[title]), done)
	var longest := 0.0
	var last := Time.get_ticks_usec()
	while came[0] < _table.takes.size():
		await (t as SceneTree).process_frame
		var now := Time.get_ticks_usec()
		longest = maxf(longest, (now - last) / 1000.0)
		last = now
	return longest


## The part of the sounds that goes into the echo of the place of the ears.
func _feed(part: float) -> void:
	if _sound.echo:
		var i := 0
		for place: String in _sound.numbers.places:
			_sound.echo.call(&"feed", i, part if place == _sound._place else 0.0, 0.0)
			i += 1


## The seconds of processor time of a thread of this program (Linux); -1 = the system does not tell.
func _cpu(thread: String) -> float:
	var file := FileAccess.open("/proc/%s/stat" % thread, FileAccess.READ)
	if file == null:
		return -1.0
	var text := file.get_buffer(1024).get_string_from_ascii()
	var fields := text.substr(text.rfind(")") + 2).split(" ")
	return (float(fields[11]) + float(fields[12])) / 100.0


## All sounds end.
func _quiet() -> void:
	_sound.hush()
	for w: GodotSound.Way in _sound._busy.duplicate():
		_sound._release(w)
	for l in _sound._lates:
		l.off = true
	for p in _plain():
		p.stop()
		_sound._idle(p)
	_sound._distant.clear()


## The players of the sounds without a place that play now.
func _plain() -> Array[AudioStreamPlayer]:
	var out: Array[AudioStreamPlayer] = []
	for p in _sound.get_children():
		if p is AudioStreamPlayer and p.playing and p.bus in [_sound._own, _sound._hear, _sound._ring] and p != _sound._hum:
			out.append(p)
	return out


## Both sides of a record.
func _sides(frames: PackedVector2Array) -> Array[PackedFloat32Array]:
	var left := PackedFloat32Array()
	var right := PackedFloat32Array()
	left.resize(frames.size())
	right.resize(frames.size())
	for i in frames.size():
		left[i] = frames[i].x
		right[i] = frames[i].y
	return [left, right]


## The samples of both sides that the hard limit cut: at the limit itself.
func _cut(sides: Array[PackedFloat32Array]) -> int:
	var limit := db_to_linear(GodotSound.CEILING) - 1e-5
	var n := 0
	for x in sides:
		for v in x:
			if absf(v) >= limit:
				n += 1
	return n


func _peak(x: PackedFloat32Array) -> float:
	var most := 0.0
	for v in x:
		most = maxf(most, absf(v))
	return most


## The amplitude of the sine of `hz` in the frames from..to of `x`.
func _amplitude(x: PackedFloat32Array, hz: float, from: int, to: int) -> float:
	var re := 0.0
	var im := 0.0
	var step := TAU * hz / _rate
	for i in range(from, to):
		re += x[i] * cos(step * i)
		im += x[i] * sin(step * i)
	return 2.0 * sqrt(re * re + im * im) / (to - from)


## What a low-pass of the page (2 poles, `q` dB) leaves of a sine of `hz`.
func _lowpass(cut: float, hz: float) -> float:
	var w0 := TAU * minf(cut, _rate / 2.0 + 512.0) / _rate
	var alpha := sin(w0) / (2.0 * db_to_linear(_sound.numbers.q))
	var b := [(1.0 - cos(w0)) / 2.0, 1.0 - cos(w0), (1.0 - cos(w0)) / 2.0]
	var a := [1.0 + alpha, -2.0 * cos(w0), 1.0 - alpha]
	var w := TAU * hz / _rate
	var top := Vector2(b[0] + b[1] * cos(w) + b[2] * cos(2.0 * w), -b[1] * sin(w) - b[2] * sin(2.0 * w))
	var bottom := Vector2(a[0] + a[1] * cos(w) + a[2] * cos(2.0 * w), -a[1] * sin(w) - a[2] * sin(2.0 * w))
	return top.length() / bottom.length()


func _db(a: float, b: float) -> float:
	return absf(linear_to_db(maxf(a, 1e-9) / maxf(b, 1e-9)))


func test_each_sound_of_the_table_loads_and_plays() -> bool:
	var s := await _open()
	var takes := 0
	var short: Array[String] = []
	var samples := 0
	var bytes := 0
	for title: String in _table.takes:
		for take: AudioStream in s._streams.get(title, []):
			takes += 1
			if take.get_length() <= 0.0:
				short.append(title)
			if take is AudioStreamWAV:
				samples += 1
				bytes += take.data.size()
	t.equal(_faults, [] as Array[String], "each file is read")
	var all: int = _table.takes.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	t.equal([s._streams.size() - 2, takes, short], [_table.mix.size(), all, [] as Array[String]], "each name of the table has its takes, and each take has a length")
	t.check(_slowest < 20.0, "no frame is longer than 20 ms while %d files come on the other thread: %.1f ms" % [takes, _slowest])
	print("sound: %d names, %d takes, %d of them as samples (%.0f MB); the longest frame while they were read: %.1f ms" % [_table.mix.size(), takes, samples, bytes / 1e6, _slowest])
	s.ears(0, 0, 0, 0, 0, -1, 0, 1, 0)
	s.tape(true)
	var names: Array = _table.mix.keys()
	var own := 0
	var placed := 0
	for from in range(0, names.size(), 16):
		var batch: Array = names.slice(from, from + 16)
		for title: String in batch:
			s.play(title, false, 0, 0, 0, 0.2, 0.0, false, 0, 0, 0, 1.0, false)
			s.play(title, true, 1, 0, -3, 0.2, 0.0, false, 0, 0, 0, 1.0, false)
		for title: String in batch:      # a short one can be over: its player still has its take
			if s.get_children().any(func(p: Node) -> bool: return p is AudioStreamPlayer and p.bus in [s._own, s._hear, s._ring] and p.stream in s._streams[title]):
				own += 1
			else:
				push_error("FAIL %s does not play as a sound of the own player" % title)
		await _wait(0.05)
		for title: String in batch:
			if s._ways.any(func(w: GodotSound.Way) -> bool: return w.turn > 0 and w.player.stream in s._streams[title]):      # a short one is over
				placed += 1
			else:
				push_error("FAIL %s does not play at a place" % title)
		await _wait(0.08)
		_quiet()
	var sides := _sides(s.tape(false))
	t.equal([own, placed], [names.size(), names.size()], "each name plays as a sound of the own player and as a sound at a place")
	var peak := maxf(_peak(sides[0]), _peak(sides[1]))
	t.check(peak > 0.02 and peak <= db_to_linear(GodotSound.CEILING) + 1e-3, "the output has sound and no sample above the limit: %.3f" % peak)
	return true


func test_the_volumes_and_the_cut_offs_are_those_of_the_page() -> bool:
	var s := await _open()
	var open: float = s.numbers.open
	var worst := 0.0
	for row: Dictionary in _page.ways:
		_quiet()
		s.callv("ears", row.ears)
		s.indoors(row.inside)
		s._process(0.0)
		var place := "room" if row.inside else "yard"
		var got: Variant = s.callv(row.call, row.args)
		var left := 0.0
		var right := 0.0
		var echo := 0.0
		var pitch := 1.0
		var delay := 0.0
		var cuts: Array[float] = []
		var way: GodotSound.Way = null
		if row.call == "play" and not row.args[1]:
			var p: AudioStreamPlayer = _plain()[0]
			var master: float = 1.0 if p.bus == s._ring else s.numbers.master
			left = p.volume_linear * master
			right = left
			echo = left * s.numbers.reverb[place].own if p.bus == s._own else 0.0
			pitch = p.pitch_scale
			if p.bus != s._ring:
				cuts.append(s._hear_cut.cutoff_hz)
		elif row.call in ["play", "far"]:
			var late: GodotSound.Late = s._lates[-1]
			delay = late.wait
			late.run.call()
			late.off = true
			way = s._busy[-1]
		else:
			var held: GodotSound.Held = s._held[got]
			way = held.way
			delay = held.delay
		if way:
			var gain: float = s.numbers.master * (s._open_gain.v if way.open else 1.0)
			left = way.player.volume_linear * (1.0 - way.pan.pan) * gain
			right = way.player.volume_linear * (1.0 + way.pan.pan) * gain
			echo = way.sent * way.player.volume_linear * s.numbers.master
			pitch = way.player.pitch_scale
			cuts = [way.cut.cutoff_hz, way.wall.cutoff_hz, s._hear_cut.cutoff_hz]
			if way.open:
				cuts.append(s._open_cut.cutoff_hz)
		var is_cut := func(hz: float) -> bool: return hz < open
		var mine: Array = cuts.filter(is_cut)
		var theirs: Array = row.cuts.filter(is_cut)
		mine.sort()
		theirs.sort()
		var apart := maxf(_db(left, row.left), maxf(_db(right, row.right), _db(echo, row.echo)))
		worst = maxf(worst, apart)
		t.check(apart < 0.05, "%s: the two sides and the echo are %.2f / %.2f, %.2f / %.2f, %.2f / %.2f of the page" % [row.name, left, row.left, right, row.right, echo, row.echo])
		t.check(mine.size() == theirs.size() and range(mine.size()).all(func(i: int) -> bool: return absf(mine[i] / theirs[i] - 1.0) < 1e-3), "%s: the cut-offs %s, the page %s" % [row.name, mine, theirs])
		t.check(absf(delay - row.delay) < 1e-5 and absf(pitch / row.rate - 1.0) < 1e-4, "%s: it comes %.3f s later at the speed %.3f, the page %.3f s and %.3f" % [row.name, delay, pitch, row.delay, row.rate])
	print("sound: %d ways, the volume differs from the page by at most %.3f dB" % [_page.ways.size(), worst])
	_quiet()
	return true


## The same from a record: two sines at the place of each row `rifle …` of the page, and what is left of each one in the output.
func test_a_record_has_the_volume_and_the_cut_off_of_the_page() -> bool:
	var s := await _open()
	var rifle: Array = s._streams.rifle
	s._streams.rifle = s._streams.tone
	s.indoors(false)
	_feed(0.0)      # a sine and its echo are one sine: only the direct sound is compared
	await _wait(3.0)
	var makeup: float = db_to_linear(s.limiter.makeup)
	var worst := 0.0
	var lines: Array[String] = []
	for row: Dictionary in _page.ways:
		if row.inside or not row.name.begins_with("rifle"):
			continue
		s.callv("ears", row.ears)
		s._process(0.0)
		s.tape(true)
		await _frames(1)
		s.callv("play", row.args)
		await _wait(row.delay + 1.0)
		var sides := _sides(s.tape(false))
		_quiet()
		# the sines begin where the record gets loud: a slow mixer is behind the clock of the game
		var loud := 0.25 * _peak(sides[1])
		var begins := 0
		while begins < sides[1].size() and absf(sides[1][begins]) < loud:
			begins += 1
		var from := begins + int(0.3 * _rate)
		var to := from + int(0.25 * _rate)
		if sides[0].size() < to or loud <= 0.0:
			t.check(false, "%s: the record has no sound or is too short" % row.name)
			continue
		var apart := 0.0
		for hz in TONES:
			var left: float = row.left * TONE * makeup
			var right: float = row.right * TONE * makeup
			for cut: float in row.cuts:
				left *= _lowpass(cut, hz)
				right *= _lowpass(cut, hz)
			apart = maxf(apart, maxf(_db(_amplitude(sides[0], hz, from, to), left), _db(_amplitude(sides[1], hz, from, to), right)))
		worst = maxf(worst, apart)
		lines.append("%s %.2f dB" % [row.name, apart])
		t.check(apart < 2.0, "%s: the sines of %s Hz in the record are %.2f dB from those of the page" % [row.name, TONES, apart])
	print("sound: record against the page, the worst of 2 sines and 2 sides: %s" % ", ".join(lines))
	s._streams.rifle = rifle
	_feed(1.0)
	return true


func test_the_echo_is_the_one_of_the_page() -> bool:
	var s := await _open()
	t.check(s.echo != null, "the library of the echo is there (tools/sound_lib.sh)")
	if s.echo == null:
		return true
	var hear := AudioServer.get_bus_index(s._hear)
	AudioServer.set_bus_effect_enabled(hear, 1, false)      # the low-pass of the hearing turns the phases of the highest tones
	for place: String in ["yard", "room"]:
		_quiet()
		s.indoors(place == "room")
		await _wait(3.0)      # the echo of the sounds before is over
		s.tape(true)
		await _frames(2)
		s.play("click", false, 0, 0, 0, 1.0, 0.0, false, 0, 0, 0, 1.0, false)
		await _wait(0.75)
		var sides := _sides(s.tape(false))
		var want: Dictionary = _page.echo[place]
		var own: float = s.numbers.reverb[place].own
		for side in 2:
			var x := sides[side]
			var peak := _peak(x)
			var at := 0
			while absf(x[at]) < 0.5 * peak:
				at += 1
			var theirs: Array = want.left if side == 0 else want.right
			var dot := 0.0
			var aa := 0.0
			var bb := 0.0
			for i in theirs.size():
				var a: float = theirs[i] * own
				var b: float = x[at + int(want.at[i])] / x[at]
				dot += a * b
				aa += a * a
				bb += b * b
			var alike := dot / sqrt(aa * bb)
			var gain := linear_to_db(dot / aa)
			t.check(alike > 0.995 and absf(gain) < 0.3, "the echo of the %s, side %d: %d samples are those of the page (correlation %.4f), %.2f dB apart" % [place, side, theirs.size(), alike, gain])
			print("sound: echo of the %s, side %d: correlation %.5f with the page, %.2f dB" % [place, side, alike, gain])
	AudioServer.set_bus_effect_enabled(hear, 1, true)
	_quiet()
	s.indoors(false)
	return true


func test_many_shots_at_one_time_do_not_clip() -> bool:
	var s := await _open()
	_quiet()
	s.indoors(false)
	# a sine above the threshold: the compressor of the engine gives the level that the one of the page gives
	var l: Dictionary = s.numbers.limiter
	var over := 6.0
	var level: float = db_to_linear(s.limiter.threshold + over) / (TONE * s.numbers.master)
	var tone := _wav(0.9, func(i: int) -> float: return TONE * sin(TAU * TONES[1] * i / _rate))
	s.tape(true)
	s._plain(s._hear, tone, level, 1.0)
	await _wait(0.8)
	var sides := _sides(s.tape(false))
	var got := linear_to_db(_amplitude(sides[0], TONES[1], int(0.4 * _rate), int(0.6 * _rate)))
	var want: float = s.limiter.threshold + over / l.ratio + s.limiter.makeup
	t.check(absf(got - want) < 1.0, "%.0f dB above the threshold of %.2f dB: %.2f dB come out, the curve of the page gives %.2f dB" % [over, s.limiter.threshold, got, want])
	print("sound: limiter: threshold %.2f dB, makeup %.2f dB, the ratio %.3f of the engine; a sine %.0f dB above: %.2f dB out, %.2f dB by the page" % [s.limiter.threshold, s.limiter.makeup, s.limiter.ratio, over, got, want])
	_quiet()
	s.tape(true)
	for i in 16:
		s.play("rifle", false, 0, 0, 0, 1.0, 0.0, false, 0, 0, 0, 1.0, false)
	await _wait(0.6)
	sides = _sides(s.tape(false))
	var peak := maxf(_peak(sides[0]), _peak(sides[1]))
	var cut := _cut(sides)
	t.check(peak > 0.5 and peak <= db_to_linear(GodotSound.CEILING) + 1e-3 and cut <= 64, "16 own rifles at one time: the highest sample is %.3f, the limit is %.3f; it cut %d samples of %d" % [peak, db_to_linear(GodotSound.CEILING), cut, 2 * sides[0].size()])
	print("sound: 16 own rifles at one time: the highest sample %.3f, %d of %d samples at the hard limit" % [peak, cut, 2 * sides[0].size()])
	_quiet()
	return true


func test_a_full_pool_gives_the_way_of_the_quietest_sound_and_never_that_of_the_own_gun() -> bool:
	var s := await _open()
	_quiet()
	s.ears(0, 0, 0, 0, 0, -1, 0, 1, 0)
	var tone: Array = s._streams.tone
	s._streams.tone = [_wav(4.0, func(i: int) -> float: return 0.01 * sin(TAU * TONES[0] * i / _rate))]
	for i in GodotSound.WAYS:
		s.play("tone", true, 0, 0, -50.0 - i, 1.0, 0.0, false, 0, 0, 0, 1.0, false)      # the last one is the quietest
	await _wait(0.5)
	t.equal([s._busy.size(), s._free.size()], [GodotSound.WAYS, 0], "all ways play")
	var quietest: GodotSound.Way = s._busy[0]
	for w in s._busy:
		if w.heard < quietest.heard:
			quietest = w
	var was := quietest.turn
	s.play("tone", true, 0, 0, -400, 1.0, 0.0, false, 0, 0, 0, 1.0, false)
	s.play("tone", true, 0, 0, -45, 1.0, 0.0, false, 0, 0, 0, 1.0, false)
	s.play("rifle", false, 0, 0, 0, 1.0, 0.0, false, 0, 0, 0, 1.0, false)
	t.equal(_plain().size(), 1, "the own gun plays at once, it needs no way")
	await _wait(1.4)
	t.equal([s._busy.size(), quietest.turn, is_equal_approx(quietest.at.z, -45.0)], [GodotSound.WAYS, was + 1, true], "the louder sound has the way of the quietest one, the far one has none")
	_quiet()
	s._streams.tone = tone
	s._process(0.0)
	# battles far away: the loudest 8
	var heard: Array[bool] = []
	for i in 8:
		heard.append(s.far("shot_far", 0, 0, -1029, 0.01 if i == 0 else 0.02, 1.0, 1.0))
	heard.append(s.far("shot_far", 0, 0, -1029, 0.009, 1.0, 1.0))
	t.equal(heard, [true, true, true, true, true, true, true, true, false], "8 sounds of a battle far away, a weaker one is not played")
	t.check(absf(s._lates[-1].wait - 3.0) < 1e-3, "it comes 3 s after its light")
	t.check(s.far("shot_far", 0, 0, -1029, 0.03, 1.0, 0.6) and s._distant.size() == 8 and s._lates.filter(func(l: GodotSound.Late) -> bool: return l.off).size() == 1, "a louder one takes the place of the weakest")
	_quiet()
	return true


func test_a_voice_and_a_loop_change_softly() -> bool:
	var s := await _open()
	_quiet()
	s.ears(0, 0, 0, 0, 0, -1, 0, 1, 0)
	var loud: float = _table.mix.flat_tv_loop[0]
	var id := s.voice("flat_tv_loop", true, 3, 0, -4, true, 0.8, 520.0, 0.3, 1.0, false, false, 0, 0, 0)
	var way: GodotSound.Way = s._held[id].way
	t.check(id > 0 and way.player.playing and way.player.volume_linear < 0.001, "a voice with a fade starts silent")
	await _wait(0.6)
	t.check(absf(way.gain / (loud * 0.8) - 1.0) < 0.02 and is_equal_approx(way.cut.cutoff_hz, 520.0), "it fades in: %.3f of %.3f" % [way.gain, loud * 0.8])
	s.mix(id, 0.4, 900.0, 0.3)
	s.move(id, -3, 0, -4, 0.3)
	s.rate(id, 1.2)
	await _wait(0.8)
	t.check(absf(way.gain / (loud * 0.4) - 1.0) < 0.02 and absf(way.cut.cutoff_hz - 900.0) < 2.0 and absf(way.at.x + 3.0) < 0.05 and way.pan.pan < -0.2 and absf(way.player.pitch_scale - 1.2) < 0.01,
		"volume %.3f, cut-off %.0f Hz, place %.2f, turn %.2f, speed %.2f" % [way.gain, way.cut.cutoff_hz, way.at.x, way.pan.pan, way.player.pitch_scale])
	s.stop(id, 0.3)
	t.check(way.busy and not s._held.has(id), "after stop it fades out")
	await _wait(0.5)
	t.check(not way.busy and not way.player.playing, "then its way is free")
	# a loop of samples has no click at its end: the engine reads one frame more than the loop has
	var tone: Array = s._streams.tone
	s._streams.tone = [_wav(0.5, func(_i: int) -> float: return 0.0)]
	await _wait(3.0)      # the echo of the sounds before is over
	s.tape(true)
	id = s.voice("tone", true, 3, 0, -4, true, 1.0, 20000.0, 0.0, 1.0, false, false, 0, 0, 0)
	await _wait(1.3)
	var sides := _sides(s.tape(false))
	var heard := maxf(_peak(sides[0]), _peak(sides[1]))
	t.check(sides[0].size() > _rate and heard < 1e-4, "a loop of silence is silent over two of its ends: the highest sample is %.6f" % heard)
	s.stop(id, 0.0)
	s._streams.tone = tone
	# a loop that moves: its sound needs 0.2 s to the ears
	var far := 0.2 * float(s.numbers.speed)
	id = s.loop("car_idle", 0, 0, -far, false)
	var held: GodotSound.Held = s._held[id]
	way = held.way
	await _frames(2)
	t.check(not way.player.playing and absf(held.delay - 0.2) < 1e-6, "the first sound of a loop is on its way")
	await _wait(0.3)
	t.check(way.player.playing, "then it is heard")
	var pitches: Array[float] = []
	var before := Time.get_ticks_usec()
	var z := -far
	for i in 30:      # it comes near with a tenth of the speed of sound
		await _wait(0.016)
		var now := Time.get_ticks_usec()
		z += 0.1 * float(s.numbers.speed) * (now - before) / 1e6
		before = now
		s.move(id, 0, 0, z, 0.0)
		pitches.append(way.player.pitch_scale)
	await _frames(1)
	t.check(absf(way.player.pitch_scale - 1.1) < 0.02, "a loop that comes near is higher by its speed / the speed of sound: %.3f" % way.player.pitch_scale)
	s.wall(id, true)
	await _wait(1.2)
	t.check(absf(way.wall.cutoff_hz - s.numbers.wall[1]) < 2.0 and absf(held.wall_gain.v - s.numbers.wall[0]) < 0.01 and absf(way.player.pitch_scale - 1.0) < 0.01,
		"a wall comes between: %.0f Hz, %.2f of the volume; the loop stands still: speed %.3f" % [way.wall.cutoff_hz, held.wall_gain.v, way.player.pitch_scale])
	s.move(id, 0, 0, -far, 0.0)
	s.move(id, 0, 0, -far, 0.0)
	var delay := held.delay
	s.stop(id, 0.0)
	await _frames(2)
	t.check(way.player.playing and delay > 0.05, "after stop the sound on its way still arrives: %.2f s" % delay)
	await _wait(delay + 0.1)
	t.check(not way.busy, "then the loop ends")
	_quiet()
	return true


func test_the_ears_ring_dive_and_hear_rain_in_a_house() -> bool:
	var s := await _open()
	_quiet()
	s.indoors(false)
	s.hearing(350.0, 0.3)
	s.ring(1.0)
	await _wait(0.3)
	var hear := AudioServer.get_bus_index(s._hear)
	t.check(absf(s._hear_cut.cutoff_hz - 350.0) < 1.0 and absf(AudioServer.get_bus_volume_linear(hear) - 0.3 * s.numbers.master) < 0.005, "dulled ears: %.0f Hz, volume %.3f" % [s._hear_cut.cutoff_hz, AudioServer.get_bus_volume_linear(hear)])
	var ringing: GodotSound.Ringing = s._rings[0]
	t.check(s._rings.size() == 1 and ringing.players.size() == 2 and ringing.players.all(func(p: AudioStreamPlayer) -> bool: return p.playing and p.bus == s._ring) and ringing.seconds == 11.0,
		"the ringing: two sines past the hearing for %.0f s" % ringing.seconds)
	var hz := [ringing.players[0].pitch_scale * GodotSound.TONE, ringing.players[1].pitch_scale * 2.0 * GodotSound.TONE]
	t.check(hz[0] > 3850.0 and hz[0] < 4500.0 and hz[1] > 7800.0 and hz[1] < 8700.0, "of %.0f and %.0f Hz" % hz)
	t.check(_plain().any(func(p: AudioStreamPlayer) -> bool: return p.stream == s._streams.ear_ring[0]), "and the recording over them")
	s.tape(true)
	await _wait(0.4)
	var heard := _peak(_sides(s.tape(false))[0])
	t.check(heard > 0.03, "the dull hearing does not take the ringing: the highest sample is %.3f" % heard)
	ringing.seconds = 0.0
	s.hearing(20000.0, 1.0)
	s.under(true)
	await _wait(0.5)
	t.check(s._rings.is_empty() and s._hum.playing and s._hum.bus == s._ring and absf(s._hum.volume_linear - _table.mix.under_loop[0]) < 0.01, "under water: the hum, past the hearing")
	s.under(false)
	s.rain(0.8)
	await _wait(0.9)
	var open_air: float = (s.numbers.rain + 0.8) * _table.mix.rain_loop[0]
	t.check(not s._hum.playing and s._rain.playing and absf(s._rain.volume_linear / open_air - 1.0) < 0.02 and s._rain_cut.cutoff_hz >= s.numbers.open, "rain in the open air: %.3f" % s._rain.volume_linear)
	s.indoors(true)
	s.rain(0.8)
	await _wait(0.2)
	var open := AudioServer.get_bus_index(s._open)
	t.check(absf(s._rain.volume_linear / (open_air * s.numbers.rainIndoors[0]) - 1.0) < 0.02 and is_equal_approx(s._rain_cut.cutoff_hz, s.numbers.rainIndoors[1]), "rain in a house: %.3f, %.0f Hz" % [s._rain.volume_linear, s._rain_cut.cutoff_hz])
	t.check(absf(AudioServer.get_bus_volume_linear(open) - s.numbers.outIndoors[0]) < 0.003 and is_equal_approx(s._open_cut.cutoff_hz, s.numbers.outIndoors[1]), "the open air in a house: %.2f, %.0f Hz" % [AudioServer.get_bus_volume_linear(open), s._open_cut.cutoff_hz])
	s.rain(0.0)
	s.indoors(false)
	s.volume(0.5)
	await _wait(0.4)
	t.check(not s._rain.playing and absf(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(s._out)) - 0.5) < 0.003, "no rain, no player of it; the option of the player is the volume of the output")
	s.volume(1.0)
	await _wait(0.2)
	return true


## Each gun of the arsenal has its shot with all layers, and no name in the tables is unknown.
func test_each_gun_has_its_layers() -> bool:
	var audio: Node = load("res://audio/audio.gd").new()
	var silent := Silent.new()
	for title: String in _table.takes:
		audio._takes[title] = int(_table.takes[title])
	audio._page = silent
	audio._own_steps = Walker.new(audio, true)
	(t as SceneTree).root.add_child(audio)
	var unknown: Array[String] = []
	for part: String in ["shots", "blasts", "foley"]:
		for id: String in _table[part]:
			for value: Variant in _table[part][id].values():
				var title: Variant = value[0] if value is Array else value
				if title is String and not _table.mix.has(title):
					unknown.append("%s %s: %s" % [part, id, title])
	t.equal(unknown, [] as Array[String], "all names of the tables are sounds")
	var ids: Array = Arsenal.guns.map(func(g: Dictionary) -> String: return g.id)
	t.equal(_table.guns.slice(0, ids.size()).map(func(g: Dictionary) -> String: return g.id), ids, "the guns have the order of the arsenal")
	for w: int in [1, 17, 21, 103]:
		audio.played.clear()
		audio._tail_at = -1000
		audio.shot(w)
		var layers: Dictionary = _table.shots[_table.guns[w].id if w < 100 else "nsv"]
		t.equal([audio.played.get(layers.near), audio.played.get(layers.mech), audio.played.get("tail_yard"), audio.played.get(layers.get("case", ""), 1)], [1, 1, 1, 1], "gun %d: the blow, the bolt, the answer of the place, the case" % w)
	audio.played.clear()
	for i in 5:
		audio.shot(1)
	t.check(audio.played["ak"] == 5 and audio.played.get("tail_yard", 0) == 0, "the tails of a burst are one: %s" % audio.played)
	audio.queue_free()
	silent.queue_free()
	return true


## An assault as the game makes it: 15 guns of others and the own one fire 10 shots in a second each, each shot hits a body or a
## wall, 100 zombies call (5 calls in a second at most) and step, and their four loops stand round the ears, which turn. `Audio`
## blends the shots by the distance as in the game. The same seconds run with the player of the app and with a player that does
## nothing. The time of the thread of the game: the calls of `Audio` and the frame of the player, by the clock; on Linux also the
## processor time of the thread itself, with all that the engine does for the players. The busiest other thread is the mixer.
func test_an_assault_costs_the_frame_less_than_a_millisecond() -> bool:
	var s := await _open()
	_quiet()
	var tree: SceneTree = t
	var audio: Node = load("res://audio/audio.gd").new()
	_world.add_child(audio)
	for title: String in s._streams:
		audio._takes[title] = s._streams[title].size()
	var silent := Silent.new()
	_world.add_child(silent)
	var guns: Array[Vector3] = []
	for i in 15:
		guns.append(Vector3(cos(i * 0.9), 0.1, sin(i * 0.9)) * (6.0 + 9.0 * i))
	var dead: Array[Vector3] = []
	for i in 100:
		dead.append(Vector3(cos(i * 2.4), 0.0, sin(i * 2.4)) * (4.0 + 0.6 * i))
	var seconds := 6.0
	var calls := {true: 0.0, false: 0.0}      # ms in the calls of `Audio`
	var own := 0.0                           # ms in the frame of the player
	var longest := 0.0
	var frames := {true: 0, false: 0}
	var cpu := {true: 0.0, false: 0.0}
	var others := {}
	var real := 0.0
	var record := PackedVector2Array()
	var was_fps := Engine.max_fps
	Engine.max_fps = 60
	s.set_process(false)
	for with_sound: bool in [false, true, false, true]:
		audio._page = s if with_sound else silent
		audio.played.clear()
		var loops: Array[int] = []
		for i in 4:
			loops.append(audio._page.voice("z_horde_loop", true, 60.0 * cos(i * PI / 2.0), 0, 60.0 * sin(i * PI / 2.0), true, 0.0, 900.0, 1.0, 1.0, false, false, 0, 0, 0))
		var taped := with_sound and record.is_empty()
		if taped:
			s.tape(true)
			for thread in DirAccess.get_directories_at("/proc/self/task"):
				others[thread] = _cpu("self/task/" + thread)
		var begin := Time.get_ticks_usec()
		var before := _cpu("thread-self")
		var last := begin
		var shots := 0.0
		var said := 0.0
		var steps := 0.0
		var n := 0
		var turn := 0.0
		while Time.get_ticks_usec() - begin < seconds * 1e6:
			await tree.process_frame
			var now := Time.get_ticks_usec()
			var dt := (now - last) / 1e6
			last = now
			turn += dt
			audio._page.ears(0, 1.6, 0, sin(turn), 0, -cos(turn), 0, 1, 0)      # the player looks round
			shots += 10.0 * dt
			while shots >= 1.0:
				shots -= 1.0
				audio.shot(1, null)
				for g in guns.size():
					audio.shot([1, 8, 11, 12][g % 4], guns[g])
					audio.impact("flesh" if g % 2 == 0 else "concrete", dead[(g * 7 + n) % 100])
			said += 5.0 * dt
			while said >= 1.0:
				said -= 1.0
				audio.play(["z_idle", "z_attack", "z_hurt", "z_death", "z_alert"][n % 5], dead[n % 10])
			steps += 20.0 * dt
			while steps >= 1.0:
				steps -= 1.0
				audio.play("z_step", dead[(n * 3) % 30], 0.6)
			for i in 4:
				audio._page.mix(loops[i], 0.5, 900.0, 0.3)
				audio._page.move(loops[i], 60.0 * cos(i * PI / 2.0 + 0.1 * turn), 0, 60.0 * sin(i * PI / 2.0 + 0.1 * turn), 0.3)
			var called := Time.get_ticks_usec()
			calls[with_sound] += (called - now) / 1000.0
			if with_sound:
				s._process(dt)
				var frame := (Time.get_ticks_usec() - called) / 1000.0
				own += frame
				longest = maxf(longest, frame + (called - now) / 1000.0)
			n += 1
		cpu[with_sound] += _cpu("thread-self") - before
		frames[with_sound] += n
		if taped:
			real = (Time.get_ticks_usec() - begin) / 1e6
			t.check(s._busy.size() > GodotSound.WAYS - 8, "the ways are full in the assault: %d of %d" % [s._busy.size(), GodotSound.WAYS])
			record = s.tape(false)
			for thread: String in others:
				others[thread] = _cpu("self/task/" + thread) - others[thread]
			others.erase(str(OS.get_process_id()))
		_quiet()
		if with_sound:
			s._process(0.0)
		await _wait(0.3)
	Engine.max_fps = was_fps
	s.set_process(true)
	var asked: int = audio.played.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	var more: float = calls[true] / frames[true] - calls[false] / frames[false] + own / frames[true]
	t.check(more < 1.0, "a frame of the assault needs %.3f ms more with the sound" % more)
	var sides := _sides(record)
	var peak := maxf(_peak(sides[0]), _peak(sides[1]))
	var cut := _cut(sides)
	t.check(peak > 0.3 and peak <= db_to_linear(GodotSound.CEILING) + 1e-3 and cut <= 16, "the assault is not cut (16 samples of 6 s are not heard): the highest is %.3f, %d are cut" % [peak, cut])
	var text := "sound: assault, %d sounds in %.0f s, %d frames: the calls of the game need %.3f ms in a frame with the player and %.3f ms without it, the frame of the player %.3f ms: %.3f ms more, the longest frame %.2f ms; the highest sample %.3f, %d of %d samples at the hard limit" % [
		asked, seconds, frames[true], calls[true] / frames[true], calls[false] / frames[false], own / frames[true], more, longest, peak, cut, 2 * sides[0].size()]
	if cpu[true] >= 0.0 and not others.is_empty():
		var thread: float = (cpu[true] / frames[true] - cpu[false] / frames[false]) * 1000.0
		var mixer: float = others.values().max() / real
		t.check(thread < 1.0, "the thread of the game needs %.3f ms more of the processor in a frame" % thread)
		t.check(mixer < 0.5, "the mixer has time: it needs %.0f %% of one processor" % (100.0 * mixer))
		text += "; processor time of the thread of the game: %.3f ms more in a frame; the mixer needs %.1f %% of one processor" % [thread, 100.0 * mixer]
	print(text)
	audio.queue_free()
	silent.queue_free()
	return true


## The sound behind the first page of the app: web/test/menuSound.test.mjs tells the same of the page.
func test_the_first_page_has_wind_and_shots_far_away() -> bool:
	var menu := MenuSound.new()
	(t as SceneTree).root.add_child(menu)
	var n: Dictionary = menu._n
	var buses := AudioServer.bus_count
	menu.front(0.0)
	t.check(not menu.is_on() and AudioServer.bus_count == buses, "a player with the volume 0 loads nothing")
	menu.front(0.8)
	await _wait(0.5)
	t.check(menu.is_on() and menu._wind.playing and is_equal_approx(menu._wind.volume_linear, n.wind) and menu._level > 0.1 and menu._level < 0.4, "the wind fades in: %.2f after 0.5 s" % menu._level)
	t.check(menu._pause > n.pause[0] - 0.6 and menu._pause <= n.pause[1] and not menu._shot.playing, "the first shot comes after %.0f to %.0f s: %.1f s are left" % [n.pause[0], n.pause[1], menu._pause])
	menu._pause = 0.0
	await _frames(2)
	var side: float = 0.25 * PI * (1.0 + n.pan[1])      # the angle of the farthest place at a side
	t.check(menu._shot.playing and menu._shot.stream in menu._shots and menu._shots.size() == n.shots.size() and absf(menu._pan.pan) <= (sin(side) - cos(side)) / (sin(side) + cos(side)) + 1e-4
		and menu._shot.volume_linear <= n.shot[1] * sqrt(0.5) + 1e-4 and menu._pause >= n.pause[0],
		"a shot far away at a side: volume %.3f, the panner turns %.2f" % [menu._shot.volume_linear, menu._pan.pan])
	menu.front(0.0)
	t.check(menu.is_on(), "the game begins: the sound fades out")
	menu.front(0.8)
	await _wait(n.fade + 0.2)
	t.check(menu.is_on() and menu._wind.playing, "it can come back before its end")
	menu.front(0.0)
	await _wait(n.fade + 0.2)
	t.check(not menu.is_on() and AudioServer.bus_count == buses, "then its buses and players are gone")
	menu.front(0.5)
	menu.front(0.0)
	await _wait(n.fade + 0.4)
	t.check(not menu.is_on() and AudioServer.bus_count == buses, "the game ends it also while the wind still loads")
	menu.queue_free()
	return true
