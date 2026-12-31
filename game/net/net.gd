extends Node
## The link to the game server (kalkune-16-server, protocol 19). Text frames carry JSON events; binary frames (little
## endian, byte 0 = type): 1 = the own state (out), 2 = the snapshot of the players that moved (in), 3 / 4 / 5 = `shot`,
## `land`, `rico` of the bullets of the others (in, they come as `event`), 6 = the state of a car that this page drives
## (out), 7 = the cars that changed (in), 8 = the zombies (in), 9 = the zombies that this page moves (out).

signal opened
signal closed(reason: String)                          ## the text key of the old game, or ""
signal mode_changed(mode: String, problem: String)
signal welcomed                                        ## after `welcome` of the server
signal joining_again                                   ## the link broke early: one more try by itself
signal event(ev: Dictionary)
signal unsent(ev: Dictionary)                          ## an event for the server while the player is alone: the rules of this page take it
signal snapshot(data: PackedByteArray)
signal cars(data: PackedByteArray)
signal zombies(data: PackedByteArray)

const PROTO := 19                ## another number of the server: it answers `stale`, and the player reloads the page or downloads the new app
const PRODUCTION := "wss://k16.70-34-221-126.sslip.io/ws"
const PARTS := ["doors", "panes", "lamps", "switches", "panels", "meters", "curtains"]      ## the order of the server
const SEND := 1.0 / 30.0         ## s: the tick of the server
const SEND_SPECTATOR := 0.25
const RETRY := 3.0               ## s: a spectator joins again
const EARLY := 20.0             ## s in the game: a link that breaks before gets one more try by itself
const AGAIN := 1.0               ## s before that try
const REACH := 10.0              ## s: a server that does not answer the call of the page in this time is not there
const EVEN := 0.25               ## s: a frame in time
const EVEN_FRAMES := 30          ## so many in a row: the page is ready for the server
const EVEN_WAIT := 30.0          ## s: a slow computer joins all the same
const CAR_FRAME := 36
const NONE := 255                ## no weapon

var my_id := 0
var welcome := {}
var mode := "menu"               ## menu, play, spec
var alive := false               ## the own player; module `players` sets it
var alone := false               ## he plays or watches without a server (`is_alone`, or nobody answers): no `welcome`, no other players
var unreached := false           ## … because no server answers, not because this page may not join
var player_name := ""
var look := 0
var signed := false              ## this connection has the profile
var profile := Profile.new()
var language := "en": set = _set_language
var ping: float: get = _get_ping             ## ms, the smoothed round trip; −1 = no answer yet
var weapon := NONE               ## the gun in the hand; `weapons` sets it
var device := false              ## its laser or light is on
var kit := {}                    ## {k, m}, sent with `join`
var seated := false              ## `vehicles`: the own player sits in a car
var lean := false                ## … and leans out of the window
var room := ""                   ## `?room=`: a test room of the server, its own world
var tests := false               ## the address names a room: this page never plays with the players, and its profile and choices stay as they are
var report := Report.new()
var playout := Playout.new()
var time := INF                  ## the server time to show in this frame (100 ms behind the newest snapshot)

var connected: bool: get = _is_connected

## The modules that a page needs before it may join the players (`complete`).
var modules: Array[StringName] = load("res://main.gd").MODULES

var _world: World
var _page := {}                  ## the parameters of the address
var _url := PRODUCTION
var _link: NetLink = NetLink.new()
var _access := {}
var _was_open := false
var _met := false                ## the server answered since the player chose to play
var _calls := 0.0                ## s that the link waits for the server
var _send_in := 0.0
var _retry := 0.0
var _tries := 0                  ## new tries by itself that are left
var _played := 0.0               ## s in the game since `welcome`; a stop of the page counts as one frame
var _wants_link := false         ## … when the page draws in time
var _even := 0
var _even_from := 0              ## ms
var _frame_at := 0               ## ms: the last frame
var _seen := 0                   ## ms: the last poll
var _state := PackedByteArray()
var _sent := PackedByteArray()
var _car_sent: Dictionary[int, PackedByteArray] = {}
var _keep: JavaScriptObject


func _init() -> void:
	if OS.has_feature("web"):
		_page = JSON.parse_string(JavaScriptBridge.eval("JSON.stringify(Object.fromEntries(new URLSearchParams(location.search)))", true))
		published = JavaScriptBridge.eval("location.hostname", true) == PUBLISHED
	else:
		_page = page_of(OS.get_cmdline_user_args())
		if OS.has_feature("template"):
			official = AppUpdate.is_official(AppUpdate.build()) and not in_check()
			newer = AppUpdate.get_newest.bind(self)
			_link.origin = NetLink.APP
	_enter_room(_page)
	add_child(report)
	if report.faults:
		report.faults.send = _send_report
	_url = _page.get("server", OS.get_environment("KALKUNE_SERVER") if OS.has_environment("KALKUNE_SERVER") else PRODUCTION)
	if OS.has_feature("web") and not tests and _page.get("specialists") == "1" and is_local(_url):
		specialists = JavaScriptBridge.eval("""
			['127.0.0.1', 'localhost'].includes(location.hostname) &&
			document.querySelector('meta[name="k16-specialists"]')?.content === '1'
		""", true)
	if not OS.has_feature("web"):
		print("net: alone" if is_alone() else "net: the server %s" % _url.get_slice("://", 1).get_slice("/", 0))


## The app and the editor have no address: `Kalkune -- join=<name> room=<name>` gives the same parameters. The name of a suite of
## the tests (`-- net`) is none.
static func page_of(args: PackedStringArray) -> Dictionary:
	var out := {}
	for arg in args:
		if arg.contains("="):
			out[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	return out


## A check runs this build (GitHub sets both names in each step of a workflow): it never joins the players.
static func in_check() -> bool:
	return OS.has_environment("CI") or OS.has_environment("GITHUB_ACTIONS")


## He enters without the menu.
func joins() -> bool:
	return _page.has("join")


func _enter_room(page: Dictionary) -> void:
	tests = page.has("room")
	room = str(page.get("room", "")).left(64)
	Prefs.apart = tests
	if not tests:
		return
	profile = Profile.new()          # no profile: he is a guest
	var layer := CanvasLayer.new()
	layer.name = "TestSign"
	layer.layer = 100                # over the menu too
	var words := Glyphs.label("TEST  %s" % room.left(12), 34, 600, Glyphs.RED, true)
	layer.add_child(words)
	words.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	words.position.x = 50.0
	add_child(layer)


func setup(world: World) -> void:
	_world = world
	_state.resize(18)
	_state[0] = 1
	world.site.used.connect(func(index: int, angle: float) -> void: send_part("door", index, angle))
	event.connect(_table)
	if OS.has_feature("web"):
		# a hidden tab draws no frame: a timer of the page takes what came
		_keep = JavaScriptBridge.create_callback(func(_args: Array) -> void:
			if Time.get_ticks_msec() - _seen > 900:
				_poll(1.0))
		JavaScriptBridge.get_interface("window").setInterval(_keep, 1000)
	if _page.has("debug") or Probe.wanted():
		var debug: Node = load("res://net/debug.gd").new()
		debug.world = world
		debug.may_change = is_local(_url)
		add_child(debug)
	# for tests: `?join=<name>&look=<n>` enters without the menu
	if _page.has("join"):
		look = int(_page.get("look", 0))      # `players` loads his body first
		world.built.connect(func() -> void: play(_page.join, int(_page.get("look", 0)), {}))


## All modules of the game are in this build.
func complete() -> bool:
	return modules.all(func(title: StringName) -> bool: return ResourceLoader.exists("res://%s/%s.gd" % [title, title]))


## The owner's acceptance of the whole port (docs/parity.md). All modules can be there before it, and the server of the players can
## have a newer protocol: then it would refuse the page. Only the pull request of the acceptance sets this to true.
const ACCEPTED := true
var accepted := ACCEPTED            ## a test changes it
## Only the published page and the app of the owner join the players: a build on the computer of a developer, a test and the CI never do.
const PUBLISHED := "edgarmeinart.github.io"
var specialists := false            ## Only an explicit local preview can negotiate this roster.
var published := false              ## this page is it; a test changes it
## The app is a build of mac-app.yml from `main` (`AppUpdate.is_official`), and no check runs it; a test changes it.
var official := false
## The gate of the app (issue #277, part 2). The owner decided on 2026-12-30 that the app may join the players, but first the app and a
## browser play 30 minutes together in a test room. Until then the app joins only a test room (`-- room=<name>`) or a server on this
## computer. Only the pull request with the proof of that test sets this to true.
const APP_PLAYS := false
var app_plays := APP_PLAYS          ## a test changes it
var newer := Callable()             ## the app: opens the page of the newest build; a test changes it


## The server of the players gives a page the zombies and the cars near it to move. A page without all modules cannot move
## them: they would stand still for everybody. So it stays alone; only a server for tests takes it.
func is_alone() -> bool:
	return not is_local(_url) and not (accepted and complete() and (published or (official and (app_plays or tests))))


## Where the server tells its numbers without a login, "" = this page does not ask.
func health_url() -> String:
	return "" if is_alone() else health_of(_url)


static func health_of(url: String) -> String:
	return url.replace("wss://", "https://").replace("ws://", "http://").trim_suffix("/ws") + "/healthz"


## Joins the game. `access`: {"pass"} or {"token"} of the profile, or {} = a guest.
func play(title: String, body: int, access: Dictionary) -> void:
	_start("play", title, body, access)


func spectate() -> void:
	_start("spec", "", 0, {})


## Back to the menu.
func leave() -> void:
	_end("")


func forget() -> void:
	send({"t": "forget"})


func _start(to: String, title: String, body: int, access: Dictionary) -> void:
	_drop()
	if tests and room.is_empty():
		_end("net.noRoom")
		return
	_tries = 1
	_access = {} if tests else access
	player_name = title
	look = body
	mode = to
	_met = false
	if is_alone():
		_stay_alone()
	mode_changed.emit(mode, "")
	_connect()


## He goes on without a server.
func _stay_alone() -> void:
	alone = true
	_access = {}
	alive = mode == "play"
	if alive and _world:
		var spawn: Dictionary = _world.meta.spawn
		_world.player.place(Vector3(spawn.x, spawn.y + 0.05, spawn.z), PI)


## The page draws in time: so many frames in a row. A server closes the link of a page that joins and then stands still.
func settled() -> void:
	_start_count()
	while not _is_even():
		await get_tree().process_frame


func _start_count() -> void:
	_even = 0
	_even_from = Time.get_ticks_msec()


func _is_even() -> bool:
	return _even >= EVEN_FRAMES or Time.get_ticks_msec() - _even_from > EVEN_WAIT * 1000.0


## The link opens when the page draws in time (`_process`).
func _connect() -> void:
	if is_alone():
		return
	_drop()
	_wants_link = true
	_start_count()


## Forgets the link without a report.
func _drop() -> void:
	report.open(false)
	_link.close()
	_wants_link = false
	_was_open = false
	_retry = 0.0
	_played = 0.0
	_calls = 0.0
	signed = false
	alive = false
	alone = false
	unreached = false
	my_id = 0
	welcome = {}
	time = INF
	playout.reset()
	_sent.clear()
	_car_sent.clear()


func _is_connected() -> bool:
	return _link.state == NetLink.OPEN


## The clock of the server at this moment (s), the same on all pages within some ms; INF = no snapshot came yet. `time` is the past
## that the picture shows.
func server_time() -> float:
	return playout.server(Time.get_ticks_usec() / 1e6) + maxf(ping, 0.0) / 2000.0


func _get_ping() -> float:
	return _link.ping


## The link is gone: a spectator tries again and again, a player once when he had just come, else he goes back to the menu. A player
## whom no server answered at all plays alone.
func _lost() -> void:
	push_warning("net: the link ended: %s, %s" % [_link.why if _link.why else "no answer", "after %d s in the game" % _played if my_id else "before the game"])
	if mode == "spec":
		_drop()
		closed.emit("net.offline")
		_retry = RETRY
	elif _tries > 0 and _played < EARLY:
		_tries -= 1
		_drop()
		if profile.on:
			_access = profile.access("")
		closed.emit("net.again")
		_retry = AGAIN
		if _met:
			joining_again.emit()
	elif not _met and not tests:
		push_warning("net: no server at %s: he plays alone" % _url)
		_drop()
		_stay_alone()
		unreached = true
		mode_changed.emit(mode, "")
	else:
		_end("net.offline")


func _end(reason: String) -> void:
	_drop()
	_access = {}
	mode = "menu"
	closed.emit(reason)
	mode_changed.emit(mode, reason)


func send(ev: Dictionary) -> void:
	if connected:
		_link.send_text(JSON.stringify(ev, "", false))      # 14 digits: the full precision makes 2.8000000000000003 of 2.8
	elif alone:
		unsent.emit(ev)


## A report of `Faults` goes out only through an open link. False = there is none.
func _send_report(text: String) -> bool:
	if not connected:
		return false
	_link.send_text(text)
	return true


## A binary frame that the caller packed.
func send_bytes(data: PackedByteArray) -> void:
	if connected:
		_link.send(data)


## A part of a house that all players see in the same state: door, sw, panel, meter, curtain.
func send_part(kind: String, index: int, value: Variant) -> void:
	if mode == "play" and alive:
		send({"t": "set", "k": kind, "i": index, "v": value})


## A car frame (type 6, byte 1 = the car): goes out when bytes 2..35 differ from the last one of that car.
func send_car(frame: PackedByteArray) -> void:
	if not connected or frame.size() != CAR_FRAME or _car_sent.get(frame[1]) == frame:
		return
	_car_sent[frame[1]] = frame.duplicate()
	_link.send(frame)


func _set_language(to: String) -> void:
	if to == language:
		return
	language = to
	send({"t": "lang", "l": to})
	if signed:
		send({"t": "save", "lang": to})


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	_even = _even + 1 if now - _frame_at < EVEN * 1000.0 else 0
	_frame_at = now
	if my_id:
		_played += minf(delta, EVEN)
		if _played > EARLY:
			_access = {}             # for the new try only: the code word does not stay in the memory
	report.step(delta, _world if my_id else null)
	if _wants_link and Files.is_whole() and _is_even():
		_wants_link = false
		_link.open(_url)
		if _link.state == NetLink.CLOSED:
			_lost()
	_poll(delta)
	time = playout.time(Time.get_ticks_usec() / 1e6, delta)
	if not connected or my_id == 0:
		return
	_send_in -= delta
	if _send_in > 0.0 or not (mode == "spec" or (mode == "play" and alive)):
		return
	# a steady 30 Hz also when the frames do not divide it
	var step := SEND if mode == "play" else SEND_SPECTATOR
	_send_in = maxf(_send_in + step, 0.0)
	_send_state()


func _poll(delta: float) -> void:
	_seen = Time.get_ticks_msec()
	if _retry > 0.0:
		_retry -= delta
		if _retry <= 0.0 and mode != "menu":
			_connect()
	if _link.state == NetLink.CLOSED:
		return
	var serial := _link.serial
	var came := _link.frames()
	if _link.state == NetLink.CONNECTING:
		_calls += minf(delta, 1.0)
		if _calls > REACH:
			_lost()
			return
	if _link.state == NetLink.OPEN and not _was_open:
		_was_open = true
		_met = true
		opened.emit()
		_join()
	for f in came:
		if f.text:
			_text(JSON.parse_string(f.data.get_string_from_utf8()))
		elif f.data.size() > 0:
			_binary(f.data)
		if serial != _link.serial:        # an event closed this link
			return
	if _link.state == NetLink.CLOSED:
		_lost()


## The server at `url` runs on this computer: a server for tests. All others are servers of players.
static func is_local(url: String) -> bool:
	var host := url.get_slice("://", 1).get_slice("/", 0)
	return not host.contains("@") and host.get_slice(":", 0) in ["127.0.0.1", "localhost"]


func _join() -> void:
	var ev := {"t": "join", "name": player_name, "spec": mode == "spec", "look": look, "lang": language, "v": PROTO, "n": part_counts(_world.meta, _world.kv)}
	if specialists:
		ev.specialists = 1
	if kit.has("k"):
		ev.k = kit.k
		ev.m = kit.m
	if tests:
		ev.room = room
	ev.merge(_access)
	send(ev)


## How many parts of each kind each house has: the server refuses a page with other numbers.
static func part_counts(meta: Dictionary, kv: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for house: Dictionary in meta.houses + [kv.houses]:
		for kind: String in PARTS:
			out.append(int(house.get(kind, 0)))
	for pane: Dictionary in meta.get("extraPanes", []):
		out[int(pane.h) * PARTS.size() + PARTS.find("panes")] += 1
	return out


func _text(ev: Variant) -> void:
	if not ev is Dictionary or not ev.has("t"):
		return
	match ev.t:
		"full":
			_end("net.fullSpec" if mode == "spec" else "net.full")
			return
		"noroom":
			_end("net.noRoom")
			return
		"stale":
			push_warning("net: the server has protocol %s, this page %d" % [ev.v, PROTO])
			if newer.is_valid():
				newer.call()
			_end("net.stale" if OS.has_feature("web") else "net.staleApp")      # the app has no page to load again
			return
		"auth":
			if ev.ok:
				signed = true
				profile.accept(player_name, ev.get("token"))
			else:
				profile.refuse(ev.why)
				_end("")
				return
		"profile":
			if not profile.take(ev):
				send({"t": "save", "look": look})
			elif my_id == 0:
				look = int(ev.get("look", look))
		"welcome":
			if not ev.has("tables"):
				_end("net.updating")
				return
			if tests and str(ev.get("room", "")) != room:      # a server without rooms put him among the players
				_end("net.noRoom")
				return
			my_id = int(ev.id)
			welcome = ev
			report.open(ev.get("clog", false) == true)
			playout.reset()
			event.emit(ev)
			welcomed.emit()
			return
	event.emit(ev)


func _binary(data: PackedByteArray) -> void:
	match data[0]:
		2, 7, 8:
			if data.size() < 10:
				return
			if data[0] != 8:
				playout.arrive(data.decode_double(1), Time.get_ticks_usec() / 1e6)
			(snapshot if data[0] == 2 else cars if data[0] == 7 else zombies).emit(data)
		_:
			var ev := bullet_event(data)
			if not ev.is_empty():
				event.emit(ev)


## A binary bullet frame as the event that `event` gives.
static func bullet_event(data: PackedByteArray) -> Dictionary:
	var size := data.size()
	if data[0] == 3 and size >= 32:
		return {"t": "shot", "id": data.decode_u16(1), "w": data[3], "s": data.decode_u32(4), "o": _vec(data, 8), "d": _vec(data, 20)}
	if data[0] == 4 and size >= 37:
		var n := [data[34], data[35], data[36]]
		if size < 37 + 2 * (n[0] + n[1] + n[2]):
			return {}
		var ev := {"t": "land", "id": data.decode_u16(1), "w": data[3], "s": data.decode_u32(4), "o": _vec(data, 8), "p": _vec(data, 20)}
		var at := 37
		for i in 3:
			var list: Array[int] = []
			for k: int in n[i]:
				list.append(data.decode_u16(at))
				at += 2
			ev["glm"[i]] = list
		if data.decode_u16(32):
			ev.hit = data.decode_u16(32)
		return ev
	if data[0] == 5 and size >= 47:
		return {"t": "rico", "id": data.decode_u16(1), "s": data.decode_u32(3), "p": _vec(data, 7), "d": _vec(data, 19), "n": _vec(data, 31), "v": data.decode_float(43)}
	return {}


## As in the JSON events: a list of 3 numbers.
static func _vec(data: PackedByteArray, at: int) -> Array[float]:
	return [data.decode_float(at), data.decode_float(at + 4), data.decode_float(at + 8)]


## The doors of `welcome`, `set`, `gates` and of a restored map.
func _table(ev: Dictionary) -> void:
	if ev.t == "welcome":
		for d in _world.site.doors:
			if d.target != 0.0 or d.angle != 0.0:
				_world.site.turn(d.index, 0.0, true)
		for row: Array in ev.tables.door:
			_world.site.turn(int(row[0]), float(row[1]), true)
	elif ev.t == "set" and ev.k == "door":
		_world.site.turn(int(ev.i), float(ev.v))
	elif ev.t == "rebuild":              # the map is new: all its doors are shut, `gates` opens some boxes after it
		for d in _world.site.doors:
			if d.house == int(ev.h) and (d.target != 0.0 or d.angle != 0.0):
				_world.site.turn(d.index, 0.0, true)
	elif ev.t == "gates":
		for row: Array in ev.d:
			_world.site.turn(int(row[0]), float(row[1]), true)


func _send_state() -> void:
	var p := _world.player
	var flags := 0
	if mode == "play":
		# on foot bit 1 = looks round a corner, to the right with bit 6, else to the left; at a sill nobody does it
		var side := 0.0 if seated or absf(p.peek) < 0.35 else p.peek
		flags = int(p.crouched) | (2 if (seated and lean) or side != 0.0 else 0) | (4 if p.prone else 0) | (8 if device else 0) \
			| (16 if p.under else 0) | (32 if p.swims else 0) | (64 if p.mounted or side > 0.0 else 0)
	pack_state(_state, p.position, p.yaw, p.pitch, flags, weapon if mode == "play" else NONE)
	# the server sends a player to the others only when its state changed
	if _state == _sent:
		return
	_sent = _state.duplicate()
	_link.send(_state)


static func pack_state(to: PackedByteArray, at: Vector3, yaw: float, pitch: float, flags: int, gun: int) -> void:
	for i in 3:
		to.encode_s32(1 + 4 * i, roundi(at[i] * 100.0))
	to.encode_s16(13, roundi(wrapf(yaw, -PI, PI) * 10000.0))
	to.encode_s8(15, clampi(roundi(pitch * 80.0), -127, 127))
	to[16] = flags
	to[17] = gun
