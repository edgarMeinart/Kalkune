extends RefCounted
## The time line of the other players against a link that jitters, the frames of the protocol, the tables of the doors.

const TICK := 1.0 / 30.0
const FRAME := 1.0 / 60.0

var t: Object


## Plays a walk along +x at `speed` through a link with a random delay, so that now and then 2 frames come at once (TCP
## loses none). Returns the shown places at each frame of the page.
func _play(speed: float, seed_of: int) -> Array[Track]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_of
	var track := Track.new()
	var playout := Playout.new()
	var way: Array[Dictionary] = []      # {page: arrival, t: server time, x}
	var free := 0.0
	for i in 300:
		var server := 1000.0 + i * TICK
		# a link of 40 ms with 0..60 ms on top; a frame never overtakes the one before it
		var arrival := maxf(free, i * TICK + 0.04 + rng.randf() * (0.06 if rng.randf() < 0.3 else 0.015))
		free = arrival
		way.append({"page": arrival, "t": server, "x": speed * i * TICK})
	var out: Array[Track] = []
	var now := 0.0
	while now < 9.5:
		now += FRAME
		while way and way[0].page <= now:
			var f: Dictionary = way.pop_front()
			playout.arrive(f.t, f.page)
			track.push(f.t, Vector3(f.x, 0, 0), 0.0)
		if track.poses.is_empty():
			continue
		track.sample(playout.time(now, FRAME))
		var shown := Track.new()
		shown.at = track.at
		shown.velocity = track.velocity
		shown.yaw = now
		out.append(shown)
	return out


func test_a_walk_over_a_jittered_link_is_even() -> bool:
	for seed_of in 6:
		var shown := _play(4.0, seed_of)
		var steps := PackedFloat32Array()
		for i in range(90, shown.size()):
			steps.append((shown[i].at.x - shown[i - 1].at.x) / FRAME)
		var least := 99.0
		var most := 0.0
		for s in steps:
			least = minf(least, s)
			most = maxf(most, s)
		# without the time line the steps are 0 (no frame came) and 8 m/s and more (two at once)
		t.check(least > 3.2 and most < 4.8, "seed %d: the shown speed stays near 4 m/s: %.2f .. %.2f" % [seed_of, least, most])
	return true


func test_only_a_local_server_takes_debug_commands() -> bool:
	var net: GDScript = load("res://net/net.gd")
	for url: String in ["ws://127.0.0.1:8787/ws", "ws://localhost:9000/ws"]:
		t.check(net.is_local(url), "%s is for tests" % url)
	for url: String in [net.PRODUCTION, "wss://K16.70-34-221-126.sslip.io:443/ws", "wss://127.0.0.1@k16.70-34-221-126.sslip.io/ws", "wss://127.0.0.1.example.org/ws", ""]:
		t.check(not net.is_local(url), "%s is a server of players" % url)
	return true


## A page without all modules must not join the players. The address is a stand-in that nobody answers: if the guard fails,
## the test must not reach the real server. For the real address only the decision is checked.
func test_an_unfinished_page_stays_alone() -> bool:
	var tree: SceneTree = t
	var world := World.new()
	tree.root.add_child(world)
	world.meta = {"spawn": {"x": 24.0, "y": -0.95, "z": -9.0}}
	world.site = Site.new()
	world.add_child(world.site)
	world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	world.player.add_child(camera)
	world.add_child(world.player)
	var net: Node = load("res://net/net.gd").new()
	net._page = {"join": "Anna", "look": "3"}
	net._url = "ws://127.0.0.2:9/ws"
	net.modules = [&"net", &"not_written_yet"] as Array[StringName]
	world.add_child(net)
	net.setup(world)
	var modes := []
	net.mode_changed.connect(func(mode: String, _problem: String) -> void: modes.append(mode))

	world.built.emit()
	t.equal([net.mode, net.alive, net.alone, net.connected, net._link.state], ["play", true, true, false, NetLink.CLOSED], "?join: he walks, without a socket")
	net.leave()
	net.play("Anna", 2, {"pass": "code"})
	t.equal([net._link.state, net._access, net.look, net.alive], [NetLink.CLOSED, {}, 2, true], "Play: no socket, the code word is forgotten")
	t.check(world.player.position.distance_to(Vector3(24, -0.9, -9)) < 0.1, "he starts in the yard")
	net.spectate()
	t.equal([net._link.state, net.mode, net.alive], [NetLink.CLOSED, "spec", false], "Spectate: no socket")
	net._retry = 0.01
	net._poll(1.0)
	t.equal(net._link.state, NetLink.CLOSED, "a spectator who tries again: no socket")
	net.forget()
	net.language = "lv"
	net.send({"t": "restore"})
	for i in 40:
		await tree.process_frame
	t.equal([net._link.state, net.mode], [NetLink.CLOSED, "spec"], "nothing else opens one, and nothing throws him out")
	t.equal(modes, ["play", "menu", "play", "spec"], "the modes as with a server")

	# the decision, without a connection
	net._url = net.PRODUCTION
	t.check(net.is_alone(), "the players, not all modules: alone")
	net.modules = [&"net"] as Array[StringName]
	net.accepted = false
	t.check(net.complete() and net.is_alone(), "all modules, but no acceptance: alone")
	net.accepted = true
	t.check(net.is_alone(), "accepted, but a build that is not the published page: a test never joins the players")
	net.published = true
	t.check(not net.is_alone(), "the published page with all modules: he joins the players")
	net.accepted = false
	t.check(net.is_alone(), "the published page without the acceptance: alone")
	net.accepted = true
	net.modules = [&"net", &"not_written_yet"] as Array[StringName]
	net._url = "ws://localhost:9/ws"
	t.check(not net.is_alone(), "a server for tests always")
	# a complete page makes the socket
	net.modules = [&"net"] as Array[StringName]
	net._url = "ws://127.0.0.2:9/ws"
	net.play("Anna", 0, {})
	t.check(net._wants_link and not net.alone, "with all modules the socket is made")
	world.free()
	return true


## A link that only writes down what it was asked for: the test can use the address of the players.
class Spy extends NetLink:
	var opened: Array[String] = []

	func open(url: String) -> void:
		opened.append(url)
		state = CONNECTING


## The app may join the players (owner, 2026-12-30), but only a build of mac-app.yml from `main`, and only after the gate is open.
func test_only_the_app_of_the_owner_joins_the_players() -> bool:
	var tree: SceneTree = t
	var script: GDScript = load("res://net/net.gd")
	t.check(not script.APP_PLAYS, "the gate is shut: the 30 minutes of the app and a browser together are not played yet")
	t.equal(script.page_of(["net", "join=Anna", "room=r7", "look=3"]), {"join": "Anna", "room": "r7", "look": "3"}, "the parameters of the app, without the name of a suite")
	for mark: Array in [[{"run": 52617138586.0, "ref": "main", "repo": "edgarMeinart/Kalkune"}, true], [{"run": 52617138586.0, "ref": "feat/app-players", "repo": "edgarMeinart/Kalkune"}, false],
			[{"run": 52617138586.0, "ref": "main", "repo": "somebody/Kalkune"}, false], [{"run": 52617138586.0}, false], [{"ref": "main", "repo": "edgarMeinart/Kalkune"}, false], [{}, false]]:
		t.equal(AppUpdate.is_official(mark[0]), mark[1], "the mark %s" % [mark[0]])
	t.equal(AppUpdate.build(), {}, "a test has no mark")
	var kept := {}
	for title: String in ["CI", "GITHUB_ACTIONS"]:
		kept[title] = OS.get_environment(title) if OS.has_environment(title) else null
		OS.unset_environment(title)
	t.check(not script.in_check(), "no check runs this build")
	for title: String in kept:
		OS.set_environment(title, "true")
		t.check(script.in_check(), "%s: a workflow runs it" % title)
		OS.unset_environment(title)
	for title: String in kept:
		if kept[title] != null:
			OS.set_environment(title, kept[title])

	var net: Node = script.new()
	var spy := Spy.new()
	net._link = spy
	net.modules = [&"net"] as Array[StringName]
	net._url = net.PRODUCTION
	tree.root.add_child(net)
	t.equal([net.official, net.published, net.app_plays, spy.origin], [false, false, false, NetLink.DEVELOPER], "a test is no app of the owner and no published page")
	# a build of a developer, a test and the CI: nothing asks the link for the address of the players
	net.play("Anna", 0, {})
	net.spectate()
	net._retry = 0.01
	for i in 40:
		await tree.process_frame
	t.equal([spy.opened, net.alone, net.mode], [[], true, "spec"], "alone: no socket to the players")
	net.leave()
	# the decision for the app
	net.official = true
	t.check(net.is_alone(), "the app of the owner before the gate opens: alone")
	net.tests = true
	t.check(not net.is_alone(), "… but it joins a test room")
	net.tests = false
	net.official = false
	net.app_plays = true
	net.tests = true
	t.check(net.is_alone(), "another build stays alone after the gate opens, also with a room")
	net.tests = false
	net.official = true
	t.check(not net.is_alone(), "the app of the owner after the gate opens: it joins")
	net.modules = [&"net", &"not_written_yet"] as Array[StringName]
	t.check(net.is_alone(), "… not without all modules")
	net.modules = [&"net"] as Array[StringName]
	net.accepted = false
	t.check(net.is_alone(), "… and not without the acceptance")
	net.accepted = true
	# the spy shows that `play` asks the link when the decision says so
	net.play("Anna", 0, {})
	t.check(await _until(func() -> bool: return not spy.opened.is_empty()), "then the link is asked")
	t.equal(spy.opened, [net.PRODUCTION], "for the server of the players")
	net.free()
	return true


## The other end of a link on a thread of its own, strict as the server of the players: it ends a link that is silent for `SILENT` ms.
class Strict:
	const SILENT := 1000
	var tcp := TCPServer.new()
	var thread := Thread.new()
	var lock := Mutex.new()
	var secure: TLSOptions       ## the link is `wss`
	var ends := false
	var silent := false          ## it ended the link
	var poses := 0               ## that it sent
	var words := 0
	var got: Array[String] = []

	func _init(options: TLSOptions = null) -> void:
		secure = options
		tcp.listen(0, "127.0.0.1")
		thread.start(_run)

	func _run() -> void:
		var peer: WebSocketPeer
		var heard := 0
		var told := 0
		while true:
			lock.lock()
			var stop := ends
			lock.unlock()
			if stop:
				return
			OS.delay_msec(2)
			if tcp.is_connection_available():
				peer = WebSocketPeer.new()
				var stream: StreamPeer = tcp.take_connection()
				if secure:
					var safe := StreamPeerTLS.new()
					safe.accept_stream(stream, secure)
					stream = safe
				peer.accept_stream(stream)
				heard = Time.get_ticks_msec()
			if peer == null:
				continue
			peer.poll()
			if peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
				continue
			var now := Time.get_ticks_msec()
			while peer.get_available_packet_count() > 0:
				var text := peer.get_packet().get_string_from_utf8()
				heard = now
				var ev: Dictionary = JSON.parse_string(text)
				if ev.t == "ping":
					peer.send_text(JSON.stringify({"t": "pong", "c": ev.c}, "", false, true))
				else:
					lock.lock()
					got.append(text)
					lock.unlock()
			if now - heard > SILENT:
				peer.close(4000, "silent")
				lock.lock()
				silent = true
				lock.unlock()
			elif now - told >= 100:
				told = now
				var pose := PackedByteArray([2, 0, 0, 0, 0, 0, 0, 0, 0, 0])
				peer.send(pose)
				peer.send_text(JSON.stringify({"t": "set", "k": "door", "i": 0, "v": 0}))
				lock.lock()
				poses += 1
				words += 1
				lock.unlock()

	func end() -> void:
		lock.lock()
		ends = true
		lock.unlock()
		thread.wait_to_finish()


## The link of the app lives on a thread (web/src/link.js in the page): the thread of the game can stand still for longer than the
## server waits. Here the server waits 1 s and the game stands 4 s; the server of the players waits 30 s.
func test_the_link_lives_while_the_game_stands_still() -> bool:
	var server := Strict.new()
	var url := "ws://127.0.0.1:%d/ws" % server.tcp.get_local_port()
	var link := NetLink.new()
	link.ping_each = 0.2
	link.open(url)
	t.check(await _until(func() -> bool:
		link.frames()
		return link.state == NetLink.OPEN), "the link opens")
	link.send_text(JSON.stringify({"t": "join"}))
	await _until(func() -> bool:
		link.frames()
		return link.ping >= 0.0)
	t.check(link.ping >= 0.0 and link.ping < 100.0, "the round trip is measured on the thread of the link: %.1f ms" % link.ping)
	server.lock.lock()
	var before := server.words
	server.lock.unlock()
	OS.delay_msec(4 * Strict.SILENT)
	var stood := Time.get_ticks_msec()
	var came := link.frames()
	server.lock.lock()
	var state := [server.silent, server.got]
	var sent := [server.poses, server.words - before]
	server.lock.unlock()
	t.equal([link.state, state], [NetLink.OPEN, [false, ["{\"t\":\"join\"}"]]], "after 4 times the patience of the server the link is open")
	var texts := came.filter(func(f: NetLink.Frame) -> bool: return f.text)
	var poses := came.filter(func(f: NetLink.Frame) -> bool: return not f.text)
	t.check(texts.size() >= sent[1] - 2 and sent[1] >= 20, "no event is lost in that time: %d of %d" % [texts.size(), sent[1]])
	t.check(poses.size() >= 15 and poses.size() <= 32 and poses.all(func(f: NetLink.Frame) -> bool: return f.at >= stood - NetLink.Wire.OLD),
		"of the poses only the last 3 s are left: %d" % poses.size())
	# the game goes on: what it says reaches the server
	link.send_text(JSON.stringify({"t": "lang"}))
	t.check(await _until(func() -> bool:
		server.lock.lock()
		var n := server.got.size()
		server.lock.unlock()
		return n == 2), "and the game talks to the server again")
	link.close()
	# without the pings the same server ends the link: so the test above sees more than a link that only looks alive
	link.ping_each = 3600.0
	link.open(url)
	t.check(await _until(func() -> bool:
		link.frames()
		return link.state == NetLink.OPEN), "a second link opens")
	t.check(await _until(func() -> bool:
		link.frames()
		return link.state == NetLink.CLOSED, 4.0), "a silent link ends")
	t.equal([link.why, link._thread], ["4000 silent", null], "with the words of the server, and its thread is gone")
	server.end()
	return true


## The server of the players has `wss`: the same talk through TLS, with a certificate that this test made.
func test_the_link_through_tls() -> bool:
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var paper := crypto.generate_self_signed_certificate(key, "CN=localhost,O=Kalkune,C=LV")
	var server := Strict.new(TLSOptions.server(key, paper))
	var link := NetLink.new()
	link.ping_each = 0.2
	link.tls = TLSOptions.client(paper)
	link.open("wss://localhost:%d/ws" % server.tcp.get_local_port())
	t.check(await _until(func() -> bool:
		link.frames()
		return link.state == NetLink.OPEN), "the link opens: %s" % link.why)
	link.send_text(JSON.stringify({"t": "join"}))
	var texts := [0]
	t.check(await _until(func() -> bool:
		for f in link.frames():
			texts[0] += int(f.text and JSON.parse_string(f.data.get_string_from_utf8()) == {"t": "set", "k": "door", "i": 0.0, "v": 0.0})
		server.lock.lock()
		var heard := server.got.size()
		server.lock.unlock()
		return heard == 1 and texts[0] >= 3 and link.ping >= 0.0), "both ends read each other, and the round trip has its answer")
	link.close()
	server.end()
	return true


## What the server can send, as bytes (RFC 6455): lengths of 7, 16 and 64 bits, a message in pieces, pieces of a frame.
func test_the_frames_of_the_protocol() -> bool:
	var wire := NetLink.Wire.new()
	var long := PackedByteArray()
	long.resize(70000)
	long.fill(7)
	var middle := "é".repeat(150).to_utf8_buffer()
	var bytes := PackedByteArray([0x81, 2, 0x68, 0x69])                   # the text "hi"
	bytes.append_array([0x82, 126, 300 >> 8, 300 & 0xff])                 # 300 bytes
	bytes.append_array(middle)
	bytes.append_array([0x01, 3, 0x7b, 0x22, 0x74])                       # a text in three pieces …
	bytes.append_array([0x8a, 0])                                         # … with a pong of the protocol between them
	bytes.append_array([0x00, 2, 0x22, 0x3a])
	bytes.append_array([0x80, 2, 0x31, 0x7d])
	bytes.append_array([0x82, 127, 0, 0, 0, 0, 0, 1, 0x11, 0x70])        # 70000 bytes
	bytes.append_array(long)
	var got: Array[NetLink.Frame] = []
	var fed := 0
	for cut: int in [1, 3, 5, 200, 311, 318, 330, 5000, bytes.size()]:   # the socket gives them in any pieces
		wire._in.append_array(bytes.slice(fed, cut))
		fed = cut
		t.equal(wire._frames(got, 5), "", "the link goes on at byte %d" % cut)
	t.equal(got.map(func(f: NetLink.Frame) -> Array: return [f.text, f.data.size(), f.at]), [[true, 2, 5], [false, 300, 5], [true, 7, 5], [false, 70000, 5]], "four messages")
	t.equal([got[0].data.get_string_from_utf8(), got[1].data == middle, got[2].data.get_string_from_utf8(), got[3].data == long], ["hi", true, "{\"t\":1}", true], "with their bytes")
	t.check(wire._in.is_empty(), "nothing is left")
	# the mask of a client
	for n in 21:
		var data := PackedByteArray()
		for i in n:
			data.append(i * 13 + 1)
		var key := PackedByteArray([0x9c, 0x01, 0xff, 0x40])
		var hidden := data.duplicate()
		NetLink.Wire._mask(hidden, key)
		var right := true
		for i in n:
			right = right and hidden[i] == data[i] ^ key[i & 3]
		NetLink.Wire._mask(hidden, key)
		t.check(right and hidden == data, "the mask over %d bytes" % n)
	return true


## The app does not say that it is the page of a developer.
func test_the_app_has_its_own_origin() -> bool:
	var tcp := TCPServer.new()
	tcp.listen(0, "127.0.0.1")
	var heads: Array[String] = []
	for origin: String in [NetLink.DEVELOPER, NetLink.APP]:
		var link := NetLink.new()
		link.origin = origin
		link.open("ws://127.0.0.1:%d/ws" % tcp.get_local_port())
		await _until(func() -> bool: return tcp.is_connection_available())
		var stream := tcp.take_connection()
		heads.append("")
		await _until(func() -> bool:      # a lambda keeps a copy of a text, so the list holds it
			stream.poll()
			if stream.get_available_bytes() > 0:
				heads[-1] += stream.get_utf8_string(stream.get_available_bytes())
			return heads[-1].contains("\r\n\r\n"))
		link.close()
		t.equal([link.state, link._thread], [NetLink.CLOSED, null], "the link closes with its thread")
	t.check(heads[0].contains("\r\nOrigin: http://127.0.0.1:5173\r\n"), "the editor and the tests: the page of a developer")
	t.check(heads[1].contains("\r\nOrigin: app://io.github.edgarmeinart.kalkune\r\n"), "the app: its own name")
	return true


## The zombies and the cars that the server gave this app go on while its window is hidden: the engine must not sleep then.
func test_a_hidden_window_does_not_stop_the_game() -> bool:
	t.check(not ProjectSettings.get_setting("application/run/low_processor_mode"), "no mode that waits for an input or a change of the picture")
	t.check(not OS.low_processor_usage_mode, "… and nothing switched it on")
	t.check(not (t as SceneTree).paused, "the tree is not paused")
	var presets := ConfigFile.new()
	presets.load("res://export_presets.cfg")
	var mac := ""
	for section in presets.get_sections():
		if presets.get_value(section, "platform", "") == "macOS":
			mac = section
	t.check(str(presets.get_value(mac + ".options", "application/additional_plist_content", "")).contains("<key>NSAppSleepDisabled</key><true/>"), "macOS does not put the hidden app to sleep (App Nap)")
	return true


func test_the_players_are_100_ms_behind() -> bool:
	var shown := _play(4.0, 3)
	var last := shown[-1]
	# the best link delay is 40 ms: the page shows server time − 40 ms − 100 ms
	var behind := last.yaw * 4.0 - last.at.x
	t.check(absf(behind - 4.0 * 0.14) < 0.12, "behind the server by the link and the buffer: %.3f m" % behind)
	return true


func test_a_player_who_stands_starts_without_a_glide() -> bool:
	var track := Track.new()
	track.push(1.0, Vector3.ZERO, 0.0)
	track.push(1.033, Vector3(0.1, 0, 0), 0.0)
	# a snapshot has changes only: he stood for 2 s
	track.push(3.0, Vector3(0.2, 0, 0), 0.0)
	track.sample(2.5)
	t.check(is_equal_approx(track.at.x, 0.1) and track.velocity == Vector3.ZERO, "he still stands in the pause: %s" % track.at)
	track.sample(3.0 - Track.STEP / 2.0)
	t.check(absf(track.at.x - 0.15) < 0.01, "the move takes one tick: %s" % track.at)
	return true


func test_a_jump_of_more_than_5_m_is_no_walk() -> bool:
	var track := Track.new()
	track.push(1.0, Vector3.ZERO, 0.0)
	track.push(1.033, Vector3(80, 0, 0), 1.0)
	track.sample(1.01)
	t.equal(track.at, Vector3(80, 0, 0), "he is there at once")
	return true


func test_the_turn_takes_the_short_way() -> bool:
	var track := Track.new()
	track.push(1.0, Vector3.ZERO, 3.1)
	track.push(1.1, Vector3(0.1, 0, 0), -3.1)
	track.sample(1.05)
	t.check(absf(absf(wrapf(track.yaw, -PI, PI)) - PI) < 0.01, "over ±π, not through 0: %.3f" % track.yaw)
	return true


func test_the_track_of_a_car() -> bool:
	var track := PoseTrack.new()
	track.push(1.0, Transform3D(Basis(Vector3.UP, 0.0), Vector3.ZERO), Vector3(0, 0, -10), PackedByteArray([1]))
	track.push(1.1, Transform3D(Basis(Vector3.UP, 1.0), Vector3(0, 0, -1)), Vector3(0, 0, -12), PackedByteArray([2]))
	t.check(track.sample(1.05), "it has a pose")
	t.check(absf(track.at.origin.z + 0.5) < 0.001 and absf(track.at.basis.get_euler().y - 0.5) < 0.01, "half way: %s" % track.at)
	t.equal(track.bytes[0], 2, "the lamps of the newer frame")
	return true


func test_the_state_frame() -> bool:
	var net: GDScript = load("res://net/net.gd")
	var data := PackedByteArray()
	data.resize(18)
	data[0] = 1
	net.pack_state(data, Vector3(-3999.994, 1.234, 2500.5), 3.5, -0.5, 5, 11)
	t.equal([data.decode_s32(1), data.decode_s32(5), data.decode_s32(9)], [-399999, 123, 250050], "the place in cm")
	t.check(absf(data.decode_s16(13) / 10000.0 - (3.5 - TAU)) < 0.001, "the yaw within ±π")
	t.equal([data.decode_s8(15), data[16], data[17]], [-40, 5, 11], "pitch, flags, weapon")
	return true


func test_the_bullet_frames() -> bool:
	var net: GDScript = load("res://net/net.gd")
	var data := PackedByteArray()
	data.resize(43)
	data[0] = 4
	data.encode_u16(1, 700)
	data[3] = 2
	data.encode_u32(4, 99)
	for i in 6:
		data.encode_float(8 + 4 * i, i + 0.5)
	data.encode_u16(32, 12)
	data[34] = 2
	data[36] = 1
	for i in 3:
		data.encode_u16(37 + 2 * i, 100 + i)
	var ev: Dictionary = net.bullet_event(data)
	t.equal([ev.t, ev.id, ev.w, ev.s, ev.hit, ev.g, ev.l, ev.m], ["land", 700, 2, 99, 12, [100, 101], [], [102]], "land")
	t.equal(ev.p, [3.5, 4.5, 5.5], "its end")
	data[34] = 200
	t.equal(net.bullet_event(data), {}, "a frame that is too short is nothing")
	return true


func test_the_parts_are_those_of_the_server() -> bool:
	var net: GDScript = load("res://net/net.gd")
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	var kv: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json"))
	var n: Array[int] = net.part_counts(meta, kv)
	t.equal(n.size(), 56, "7 kinds of 8 houses")
	t.equal(n.slice(0, 7), [444, 492, 358, 324, 20, 80, 320], "house 16")
	t.equal(n[49], 435, "the doors of the quarter")
	return true


## A server in this process: takes the connections, keeps what comes, says what the test says.
class Server extends Node:
	var tcp := TCPServer.new()
	var peer: WebSocketPeer
	var joins := 0
	var texts: Array[Dictionary] = []
	var states: Array[PackedByteArray] = []

	func _ready() -> void:
		tcp.listen(0, "127.0.0.1")

	func _process(_delta: float) -> void:
		if tcp.is_connection_available():
			peer = WebSocketPeer.new()
			peer.accept_stream(tcp.take_connection())
		if peer == null:
			return
		peer.poll()
		while peer.get_available_packet_count() > 0:
			var data := peer.get_packet()
			if not peer.was_string_packet():
				states.append(data)
				continue
			var ev: Dictionary = JSON.parse_string(data.get_string_from_utf8())
			if ev.t == "ping":
				tell({"t": "pong", "c": ev.c})
			else:
				joins += int(ev.t == "join")
				texts.append(ev)

	func tell(ev: Dictionary) -> void:
		peer.send_text(JSON.stringify(ev, "", false))

var _world: World
var _net: Node
var _server: Server


func _link() -> void:
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	_world.meta = {"houses": [{"doors": 2, "panes": 1}], "extraPanes": [{"h": 1}]}
	_world.kv = {"houses": {"doors": 3}}
	_world.site = Site.new()
	_world.add_child(_world.site)
	var door := {"name": "D1", "house": 0, "kind": "door", "fixed": false, "steel": false, "blows": 5, "open": 1.5, "quat": [0, 0, 0, 1], "at": [0, 0, 0], "box": [[0, 0, 0], [0.9, 2, 0.05]]}
	await _world.site._build_doors([door, door])
	_world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_world.player.add_child(camera)
	_world.add_child(_world.player)
	_server = Server.new()
	_world.add_child(_server)
	OS.set_environment("KALKUNE_SERVER", "ws://127.0.0.1:%d" % _server.tcp.get_local_port())
	_net = load("res://net/net.gd").new()
	_world.add_child(_net)
	_net.setup(_world)
	OS.unset_environment("KALKUNE_SERVER")


func _until(done: Callable, seconds := 5.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await (t as SceneTree).process_frame
	return false


const WELCOME := {"t": "welcome", "id": 5, "players": [], "tables": {"door": [[1, -0.7]], "sw": [], "panel": [], "meter": [], "curtain": []}}


func test_the_link() -> bool:
	await _link()
	_net.kit = {"k": [1, 2, 0], "m": []}
	_net.play("Anna", 5, {"pass": "code"})
	t.check(await _until(func() -> bool: return _server.joins == 1), "the page joins")
	var join := _server.texts[0]
	t.equal([join.name, join.look, join.spec, join.v, join.pass, join.lang, join.k, join.n], ["Anna", 5.0, false, float(load("res://net/net.gd").PROTO), "code", "en", [1.0, 2.0, 0.0], [2.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0]], "its message")
	_server.tell(WELCOME)
	await _until(func() -> bool: return _net.my_id == 5)
	t.check(absf(_world.site.doors[1].angle + 0.7) < 0.001, "a door that somebody opened stands open")
	t.check(await _until(func() -> bool: return _net.ping >= 0.0), "the round trip")

	# the own state: only while he lives, and only when it changed
	await _until(func() -> bool: return false, 0.2)
	t.equal(_server.states.size(), 0, "a dead player sends no state")
	_net.alive = true
	await _until(func() -> bool: return false, 0.4)
	t.equal(_server.states.size(), 1, "he stands: one state")
	var walk := Time.get_ticks_msec()
	await _until(func() -> bool:
		_world.player.position.x += 0.02
		return false, 1.0)
	var rate := _server.states.size() / ((Time.get_ticks_msec() - walk) / 1000.0)
	t.check(rate > 24.0 and rate < 32.0, "he walks: 30 states in a second, not each frame: %.1f" % rate)

	# the doors in both directions
	_server.texts.clear()
	_world.site.use(0, Vector3(0.4, 1.6, 1.0))
	await _until(func() -> bool: return not _server.texts.is_empty())
	t.equal([_server.texts[0].t, _server.texts[0].k, _server.texts[0].i, absf(_server.texts[0].v)], ["set", "door", 0.0, 1.5], "the own door reaches the server")
	_server.tell({"t": "set", "k": "door", "i": 0, "v": 0})
	t.check(await _until(func() -> bool: return _world.site.doors[0].target == 0.0), "another player closes it")
	t.equal(_server.texts.size(), 1, "and that does not go back to the server")

	# the link breaks after some time in the game: he goes to the menu
	_net._played = _net.EARLY + 1.0
	var problems := []
	_net.mode_changed.connect(func(mode: String, problem: String) -> void: problems.append([mode, problem]))
	_server.peer.close()
	t.check(await _until(func() -> bool: return _net.mode == "menu"), "the link broke")
	t.equal(problems, [["menu", "net.offline"]], "the menu says why")
	return true


## `restore` of the server: one `rebuild` for each house, then `gates`.
func test_a_restored_map_has_shut_doors() -> bool:
	_world.site.doors[1].house = 1
	_world.site.turn(0, 1.5, true)
	_world.site.turn(1, 1.5, true)
	_net.event.emit({"t": "rebuild", "h": 0.0, "items": [], "by": 5.0})
	t.equal(_world.site.doors.map(func(d: Site.Door) -> Array: return [d.target, d.angle]), [[0.0, 0.0], [1.5, 1.5]], "the doors of this house")
	_world.site.show_leaf(1, false)       # a blast tore it off: it comes back when the wall is whole again
	_net.event.emit({"t": "rebuild", "h": 1.0, "items": [], "by": 5.0})
	t.equal([_world.site.doors[1].target, _world.site.doors[1].angle], [0.0, 0.0], "a torn leaf hangs shut")
	_net.event.emit({"t": "gates", "d": [[1.0, -1.85]]})
	_world.site.show_leaf(1, true)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	t.check(absf(_world.site.doors[1].angle + 1.85) < 0.001 and _world.site.doors[1].body.transform.is_equal_approx(_world.site.doors[1].pose()), "`gates` of the server counts for it too")
	_world.site.turn(1, 0.0, true)
	return true


func test_a_link_that_breaks_early_comes_back_once() -> bool:
	_server.joins = 0
	var said := [0]
	var problems := []
	var note := func(mode: String, problem: String) -> void: problems.append([mode, problem])
	_net.mode_changed.connect(note)
	_net.joining_again.connect(func() -> void: said[0] += 1)
	_net.play("Anna", 3, {"pass": "code"})
	await _until(func() -> bool: return _server.joins == 1)
	_server.tell(WELCOME)
	await _until(func() -> bool: return _net.my_id == 5)
	_net.alive = true
	_server.peer.close()
	t.check(await _until(func() -> bool: return _server.joins == 2), "a new try by itself")
	t.equal([_server.texts[-1].name, _server.texts[-1].look, _server.texts[-1].pass], ["Anna", 3.0, "code"], "the same player")
	t.equal([said[0], problems, _net.mode, _net.alive], [1, [["play", ""]], "play", false], "a message, not the menu")
	_server.peer.close()
	t.check(await _until(func() -> bool: return _net.mode == "menu"), "the second time it is the menu")
	t.equal([_server.joins, problems[-1]], [2, ["menu", "net.offline"]], "without a third try")
	_net.mode_changed.disconnect(note)
	return true


func test_a_page_that_stands_still_does_not_join() -> bool:
	_server.joins = 0
	# the shaders compile: some frames in time, then one that takes too long, again and again
	_net.play("Anna", 0, {})
	for i in 4:
		for k in 20:
			await (t as SceneTree).process_frame
		OS.delay_msec(300)
	t.equal([_server.joins, _net.connected, _net.mode], [0, false, "play"], "no link in this time")
	t.check(await _until(func() -> bool: return _server.joins == 1), "it joins when the frames come in time")
	_net.leave()
	return true


func test_a_server_that_refuses() -> bool:
	var asked := []
	_net.newer = func() -> void: asked.append(_net.mode)
	for answer: Array in [[{"t": "stale", "v": 19}, "net.staleApp"], [{"t": "full"}, "net.full"], [{"t": "auth", "ok": false, "why": "taken"}, ""]]:
		_server.joins = 0
		var reasons := []
		var note := func(reason: String) -> void: reasons.append(reason)
		_net.closed.connect(note)
		_net.play("Anna", 0, {})
		await _until(func() -> bool: return _server.joins == 1)
		_server.tell(answer[0])
		if answer[0].t != "auth":       # the server of the players ends the link at once then: the words must not be lost with it
			_server.peer.close(1000)
		await _until(func() -> bool: return not reasons.is_empty())
		await _until(func() -> bool: return false, 0.3)
		t.equal([reasons, _net.mode, _net.connected], [[answer[1]], "menu", false], answer[0].t)
		_net.closed.disconnect(note)
	t.equal(_net.profile.problem, "taken", "the profile knows why")
	t.equal(asked, ["play"], "an old app opens the page of the new build, once and only for `stale`")
	t.equal(I18n.text("net.staleApp"), "Your version of the game is old. Download the new version.", "and says it")
	_net.newer = Callable()
	return true


func test_a_player_whom_no_server_answers_plays_alone() -> bool:
	var url: String = _net._url
	_world.meta.spawn = {"x": 24.0, "y": -0.95, "z": -9.0}
	var deaf := TCPServer.new()           # it takes the call and never answers, as a host behind a broken way
	deaf.listen(0, "127.0.0.1")
	for case: Array in [["ws://127.0.0.1:9/ws", "nobody listens"], ["ws://127.0.0.1:%d/ws" % deaf.get_local_port(), "no answer"]]:
		var modes := []
		var note := func(mode: String, problem: String) -> void: modes.append([mode, problem])
		_net.mode_changed.connect(note)
		_net._url = case[0]
		_net.play("Anna", 0, {"pass": "code"})
		t.check(await _until(func() -> bool:
			if _net._calls > 0.0:
				_net._calls = _net.REACH      # the test does not wait so long
			return _net.alone), case[1])
		t.equal([_net.mode, _net.alive, _net.unreached, _net._access, _net._wants_link], ["play", true, true, {}, false], "he plays: " + case[1])
		t.equal(modes, [["play", ""], ["play", ""]], "not back to the menu: " + case[1])
		t.check(_world.player.position.distance_to(Vector3(24, -0.9, -9)) < 0.1, "in the yard: " + case[1])
		_net.mode_changed.disconnect(note)
		_net.leave()
		t.check(not _net.alone and not _net.unreached, "the next choice asks the server again: " + case[1])
	_net._url = url
	return true


func test_the_load_line_tells_each_stage() -> bool:
	var at := {&"file": 3000, &"site": 6100, &"modules": 16000, &"shaders": 57000, &"calm": 57400}
	var took := {&"net": 0, &"players": 2040, &"plants": 1700, &"territory": 1400, &"map": 400}
	t.equal(Report.load_of(1000, 58000, at, took),
		"play=57.0 s file=2.0 site=3.1 modules=9.9(players 2.0 plants 1.7 territory 1.4) shaders=41.0 calm=0.4 join=0.6", "the seconds after Play")
	at[&"click"] = 57700
	t.check(Report.load_of(1000, 58000, at, took).ends_with(" calm=0.4 click=0.3 join=0.3"), "the time until he clicks is not that of the server")
	t.equal(Report.load_of(1000, 3000, {}, {}), "play=2.0 s join=2.0", "a stage that did not come has no number")
	return true


func test_the_page_reports_what_the_engine_tells() -> bool:
	var report: Report = _net.report
	var told := []
	var own := report.tell
	report.take_all()
	report.tell = func(kind: String, text: String, n: int) -> void: told.append([kind, text, n])
	for i in 3:
		push_warning("net: a report of the test")
	report.take_all()
	t.equal(told, [["warn", "net: a report of the test", 3]], "a warning with its number")
	told.clear()
	report._loaded = false
	_net.play("Anna", 0, {})
	await _until(func() -> bool: return _server.peer != null and _net.connected)
	_server.tell(WELCOME)
	await _until(func() -> bool: return _net.my_id == 5)
	t.equal(told, [], "a server that does not know the reports gets none")
	report.open(true)
	report.open(true)
	t.check(told.size() == 1 and told[0][0] == "load" and told[0][1].begins_with("play="), "the load once: %s" % [told])
	told.clear()
	# a minute of 60 Hz with a slow frame in each second
	for second in 61:
		for i in 60:
			report.step(1.0 / 60.0 if i else 0.05, _world)
	t.check(told.size() == 1 and told[0][1].begins_with("fps=6") and told[0][1].contains("late=1.6%") and told[0][1].contains("zombies=0"), "the speed once in a minute: %s" % [told])
	var began := Time.get_ticks_usec()
	for i in 10000:
		report.step(0.0, _world)
	var each := (Time.get_ticks_usec() - began) / 10000.0
	t.check(each < 10.0, "it costs nothing in a frame: %.2f µs" % each)
	print("report: %.2f µs in a frame" % each)
	_net.leave()
	report.tell = own
	return true


## A game without a page sends what the page sends (`clog`, game/net/faults.gd), and only through a link to a server that knows the message.
func test_the_app_sends_its_reports_only_through_a_link() -> bool:
	var report: Report = _net.report
	var visit := report.faults
	report.take_all()
	var clock := [1000000.0]
	report.faults = Faults.new()         # a new visit, with a clock of the test
	report.faults.clock = func() -> float: return clock[0]
	report.faults.send = _net._send_report
	report._loaded = false
	_server.texts.clear()
	var clogs := func() -> Array: return _server.texts.filter(func(ev: Dictionary) -> bool: return ev.t == "clog")
	var pass_time := func(ms: float) -> void:
		clock[0] += ms
		await _until(func() -> bool: return false, 0.3)

	push_warning("net: a report of the test")
	report.take_all()
	await pass_time.call(60000.0)
	t.equal([_net.connected, clogs.call(), report.faults._kept.size()], [false, [], 1], "no link: nothing goes out, and the report waits")

	_server.joins = 0
	_net.play("Anna", 0, {})
	await _until(func() -> bool: return _server.joins == 1)
	_server.tell(WELCOME)
	await _until(func() -> bool: return _net.my_id == 5)
	await pass_time.call(60000.0)
	t.equal([_net.connected, clogs.call()], [true, []], "a link to a server that does not know the message: nothing")
	_net.leave()

	_server.joins = 0
	_net.play("Anna", 0, {})
	await _until(func() -> bool: return _server.joins == 1)
	_server.tell(WELCOME.merged({"clog": true}))
	t.check(await _until(func() -> bool: return clogs.call().size() == 1), "a server that knows it gets the first report")
	var first: Dictionary = clogs.call()[0]
	t.equal([first.k, first.n], ["load", 1.0], "the load comes first")
	t.check(first.m.begins_with("play=") and first.m.contains(" version=dev on app / %s" % OS.get_name()) and first.m.length() <= Faults.LONG, "it says that it is the app, with its version, the system and the card: %s" % first.m)
	await pass_time.call(4800.0)
	t.equal(clogs.call().size(), 1, "the next one waits 5 s")
	await pass_time.call(300.0)
	t.check(await _until(func() -> bool: return clogs.call().size() == 2), "then it goes out")
	t.equal(clogs.call()[1], {"t": "clog", "k": "warn", "m": "net: a report of the test", "n": 1.0}, "the warning that waited for the link")

	_net.leave()
	push_warning("net: a report of the test after the link")
	report.take_all()
	await pass_time.call(600000.0)
	t.equal([_net.connected, clogs.call().size(), report.faults._kept.size()], [false, 2, 1], "after the link: nothing more")
	report.faults = visit
	return true


func test_a_test_room_leaves_all_as_it_is() -> bool:
	Prefs.put("k16.test", "mine")
	_net.profile.accept("Anna", "token")
	var url: String = _net._url
	var kept: Profile = _net.profile
	_net._enter_room({"room": "r7"})
	t.check(_net.get_node("TestSign").get_child(0).text.contains("TEST"), "the sign on the screen")
	t.check(not _net.profile.on, "no profile there")
	Prefs.put("k16.test", "test")
	t.equal(Prefs.text("k16.test"), "test", "a choice counts in the room")
	var reasons := []
	var note := func(reason: String) -> void: reasons.append(reason)
	_net.closed.connect(note)
	for case: Array in [["r7", 5, []], ["", 0, ["net.noRoom"]]]:
		_server.joins = 0
		reasons.clear()
		_net.play("Anna", 0, {"pass": "code"})
		await _until(func() -> bool: return _server.joins == 1)
		t.equal([_server.texts[-1].get("room"), _server.texts[-1].has("pass")], ["r7", false], "the join names the room, without a code word")
		_server.tell(WELCOME.merged({"room": case[0]} if case[0] else {}))
		await _until(func() -> bool: return _net.my_id == 5 or not reasons.is_empty())
		t.equal([_net.my_id, reasons], [case[1], case[2]], "the room %s of the server" % case[0])
		_net.leave()
	reasons.clear()
	_net.room = ""
	_net.play("Anna", 0, {})
	t.equal([reasons, _net._wants_link], [["net.noRoom"], false], "an address without the name of the room: nobody is asked")
	# nobody answers: no game alone, the test would not see it
	_net.room = "r7"
	_net._url = "ws://127.0.0.1:9/ws"
	reasons.clear()
	_net.play("Anna", 0, {})
	await _until(func() -> bool: return reasons.has("net.offline"), 8.0)
	t.equal([_net.mode, _net.alone], ["menu", false], "no server: back to the menu")
	_net.closed.disconnect(note)
	_net._url = url
	_net.get_node("TestSign").free()
	_net._enter_room({})
	_net.profile = kept
	t.equal(Prefs.text("k16.test"), "mine", "the choices of the player are as before")
	kept.clear()
	Prefs.put("k16.test", "")
	return true


func test_a_spectator_comes_back() -> bool:
	_server.joins = 0
	_net.spectate()
	await _until(func() -> bool: return _server.joins == 1)
	t.check(_server.texts[-1].spec, "a spectator")
	_server.tell(WELCOME)
	await _until(func() -> bool: return _net.my_id == 5)
	_server.peer.close()
	await _until(func() -> bool: return _net.my_id == 0)
	t.equal(_net.mode, "spec", "he stays a spectator")
	t.check(await _until(func() -> bool: return _server.joins == 2, 6.0), "and joins again by himself")
	_world.free()
	return true
