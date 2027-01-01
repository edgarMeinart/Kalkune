extends RefCounted
## The start of the game without a page (the app): the loading bar, a file that is missing, a process of Bun that ends, the numbers
## of the war and the way out. The server and the host of these tests are on this computer.

const ECHO := "game/tests/data/helper_echo.js"

var t: Object


## A run of a probe in a tree of its own: [exit code, output].
func _probe(script: String, args: PackedStringArray = [], env := {}) -> Array:
	var out := []
	var all := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/%s.gd" % script, "--"]) + args
	for key: String in env:
		OS.set_environment(key, env[key])
	var code := OS.execute(OS.get_executable_path(), all, out, true)
	for key: String in env:
		OS.unset_environment(key)
	return [code, "".join(out)]


func _frames(n: int) -> void:
	for i in n:
		await (t as SceneTree).process_frame


func _until(done: Callable, seconds := 10.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not done.call() and Time.get_ticks_msec() < end:
		await (t as SceneTree).process_frame
	return done.call()


func _forget_sign() -> void:
	if Files.sign:
		Files.sign.free()
		Files.sign = null


## The whole start of main.gd, as the app does it. No tile comes from the host: the directory of TILES is empty.
func test_the_loading_bar_rises_from_zero_in_steps() -> bool:
	var empty := OS.get_cache_dir().path_join("kalkune-no-tiles-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(empty)
	var got := await _probe("start_probe", [], {"TILES": empty})
	DirAccess.remove_absolute(empty)
	var parts: Array[float] = []
	var keys: Array[String] = []
	for line: String in (got[1] as String).split("\n"):
		if line.begins_with("bar: ") and line != "bar: end":
			parts.append(float(line.get_slice(" ", 1)))
			keys.append(line.get_slice(" ", 3))
	# up to the end of the start: what the engine still holds when it closes does not count here
	t.check("bar: end" in got[1] and not "ERROR:" in (got[1] as String).get_slice("bar: end", 0), "the start ends without a fault: %s" % (got[1] as String).right(600))
	if parts.size() < 2:
		t.check(false, "no values of the bar")
		return true
	t.equal([parts[0], parts[-1]], [0.0, 1.0], "from nothing to all")
	var back := 0
	var jump := 0.0
	for i in range(1, parts.size()):
		back += int(parts[i] < parts[i - 1])
		jump = maxf(jump, parts[i] - parts[i - 1])
	t.equal(back, 0, "no value is less than the one before")
	# a run without a window has no programs of the graphics card to wait for: its last step is the whole part of the shaders
	t.check(jump <= 0.25, "the longest step: %.3f" % jump)
	var early := parts.filter(func(p: float) -> bool: return p > 0.0 and p < 0.3)
	t.check(early.size() >= 20, "the bar moves while the site is built: %d values below 0.3" % early.size())
	t.check(parts.all(func(p: float) -> bool: return p <= 0.0 or p >= 0.02) and parts[1] <= 0.05, "the first step is small: %.3f" % parts[1])
	t.check(not "load.model" in keys and keys.has("load.files") and keys.has("load.world"), "the texts of the app, not of a download: %s" % [keys.slice(0, 3)])
	return true


func test_a_missing_file_gives_the_text_and_the_button_that_ends_the_app() -> bool:
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		Files.stop("k16_meta.json")
		var sign: AppSign = Files.sign
		t.check(sign.stopped and "k16_meta.json" in sign.words.text and sign.words.text == I18n.text("load.failed", {"why": "k16_meta.json"}), "%s: the text names the file: %s" % [l[0], sign.words.text])
		t.check(not "F5" in sign.words.text and I18n.text("load.failedReload", {"why": "x"}).contains("F5"), "%s: no word of a page to load again" % l[0])
		await _frames(2)
		t.check(sign.button.is_visible_in_tree() and sign.button.has_focus() and sign.button.get_rect().size.x > 60.0, "%s: the button shows and has the focus" % l[0])
		t.equal((t as SceneTree).root.tr(sign.button.text), I18n.text("menu.quit"), "%s: its word" % l[0])
		Files.stop("other.glb")
		t.check("k16_meta.json" in sign.words.text, "the first fault stays")
		_forget_sign()
	I18n.language = "en"
	# the real ways to it, each in a tree that the button must end
	for how: String in ["stop", "file"]:
		var got := await _probe("end_probe", [how])
		var file := "k16_meta.json" if how == "stop" else "not_there.json"
		t.check(got[0] == 0 and "text: Loading failed: %s\n" % file in got[1] and "button: true" in got[1] and not "did not end" in got[1], "%s: the screen is there and the button ends the app: %d %s" % [how, got[0], (got[1] as String).right(300)])
	return true


func test_the_way_out_is_in_the_menu_only_without_a_page() -> bool:
	var page := StartPage.new(true)
	t.check(not page.has_button("quit"), "a page of a browser has no such line")
	page.free()
	var app := StartPage.new(false)
	(t as SceneTree).root.add_child(app)
	t.check(app.has_button("quit"), "the app has it")
	for paused: bool in [false, true]:
		app.show_buttons("menu.resume" if paused else "", not paused, false, "", false)
		app.fit(Stage.SIZE, paused)
		await _frames(2)
		var b := app.button("quit")
		var last := b.get_parent().get_child(-1) == b
		t.check(b.is_visible_in_tree() and last and b.get_global_rect().end.y <= 1080.0, "%s: the last line, in the window: %.0f" % ["pause" if paused else "first page", b.get_global_rect().end.y])
	var words: Array[String] = []
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		words.append(I18n.text("menu.quit"))
	I18n.language = "en"
	t.equal(words, ["Quit", "Iziet", "Выйти"] as Array[String], "three languages")
	app.free()
	var got := await _probe("end_probe", ["menu"])
	t.check(got[0] == 0 and "text: menu.quit" in got[1] and "button: true" in got[1] and not "did not end" in got[1], "the line ends the tree: %d %s" % [got[0], (got[1] as String).right(300)])
	return true


## Ends a process as a fault of its own does. `OS.kill` would also take it out of the list of the engine.
func _end(pid: int) -> void:
	OS.execute("kill", ["-9", str(pid)])


func _said(bytes: PackedByteArray) -> Variant:
	return (JSON.parse_string(bytes.get_string_from_utf8()) as Dictionary).get("say") if not bytes.is_empty() else null


## The answers of some questions, in their order; null = an empty answer. Ends when each one has its answer.
func _ask_all(helper: Helper, questions: Array) -> Array:
	var answers := []
	var left := [questions.size()]
	answers.resize(questions.size())
	for i in questions.size():
		var one := func() -> void:
			answers[i] = _said(await helper.ask(questions[i]))
			left[0] -= 1
		one.call()
	t.check(await _until(func() -> bool: return left[0] == 0), "no question is left without an answer: %d of %d" % [left[0], questions.size()])
	return answers


func test_a_process_that_ends_starts_again_once_and_then_the_player_reads_it() -> bool:
	var helper := Helper.new(ECHO, [], "ways")
	var news := [0]
	helper.again.connect(func() -> void: news[0] += 1)
	t.equal(await _ask_all(helper, [{"say": "a"}, {"say": "b"}]), ["a", "b"], "it answers")
	var first: int = helper._pipe.pid
	# it ends in the middle of three questions: the one before has its answer, the others get an empty one
	t.equal(await _ask_all(helper, [{"say": "c"}, {"end": true}, {"say": "d"}]), ["c", null, null], "the questions of the end")
	t.equal([news[0], helper.alive(), helper._pipe.pid != first, Files.sign == null], [1, true, true, true], "a new process, the owner hears it, the player hears nothing")
	t.equal(await _ask_all(helper, [{"say": "e"}]), ["e"], "the new one answers")
	t.equal(await _ask_all(helper, [{"end": true}, {"say": "f"}]), [null, null], "the second end")
	t.equal([news[0], helper.alive()], [1, false], "no third process")
	t.check(Files.sign != null and Files.sign.warned() == (["app.lost.ways"] as Array[String]), "the player reads it")
	t.equal(await _ask_all(helper, [{"say": "g"}]), [null], "a question after it gets its empty answer at once")
	for title: String in ["holes", "ways", "tiles", "map"]:
		var texts := {}
		for l: Array in I18n.LANGS:
			I18n.language = l[0]
			texts[I18n.text("app.lost.%s" % title)] = true
		t.check(texts.size() == 3 and not texts.has("app.lost.%s" % title), "three languages for %s" % title)
	I18n.language = "en"
	_forget_sign()
	return true


## The process of the tiles keeps nothing between two questions (`plain`): the new one gets the questions that waited.
func test_a_plain_process_that_ends_answers_all_questions_after_its_new_start() -> bool:
	var helper := Helper.new(ECHO, [], "tiles", true)
	var asked := [{"say": "slow", "wait": 400}, {"say": "next"}]
	var answers := []
	var left := [2]
	answers.resize(2)
	for i in 2:
		var one := func() -> void:
			answers[i] = _said(await helper.ask(asked[i]))
			left[0] -= 1
		one.call()
	await _frames(3)
	var first: int = helper._pipe.pid
	_end(first)
	t.check(await _until(func() -> bool: return left[0] == 0), "both questions have an answer")
	t.equal([answers, helper._pipe.get("pid", first) != first, Files.sign == null], [["slow", "next"], true, true], "the real answers, from a new process, and nobody reads of it")
	_end(helper._pipe.pid)
	t.equal(await _ask_all(helper, [{"say": "late"}]), [null], "after the second end the answer is empty")
	t.check(not helper.alive() and Files.sign != null and Files.sign.warned() == (["app.lost.tiles"] as Array[String]), "… and the player reads it")
	_forget_sign()
	return true


## A host that answers one question for the numbers as the server does (GET /healthz).
class Stub:
	var server := TCPServer.new()
	var port := 0
	var asked: Array[String] = []
	var answer := ""

	func open() -> bool:
		for p in range(18500, 18540):
			if server.listen(p, "127.0.0.1") == OK:
				port = p
				return true
		return false

	var _peer: StreamPeerTCP
	var _text := ""

	## One step in a frame: the question comes in parts, and the engine sends it from the same thread.
	func step() -> void:
		if _peer == null:
			if server.is_connection_available():
				_peer = server.take_connection()
				_text = ""
			return
		_peer.poll()
		if _peer.get_available_bytes() > 0:
			_text += _peer.get_utf8_string(_peer.get_available_bytes())
		if not _text.contains("\r\n\r\n"):
			return
		asked.append(_text.get_slice("\r\n", 0))
		var body := answer.to_utf8_buffer()
		_peer.put_data(("HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer() + body)
		_peer.disconnect_from_host()
		_peer = null


func test_the_numbers_of_the_war_come_without_a_page() -> bool:
	var stub := Stub.new()
	if not stub.open():
		t.check(false, "no free port for the stub")
		return true
	stub.answer = "ok players=3 spectators=0 free=10 sectors=29"
	var tree := t as SceneTree
	var world := World.new()
	tree.root.add_child(world)
	var net: Node = load("res://net/net.gd").new()
	net.name = "net"
	net._url = "ws://127.0.0.1:%d/ws" % stub.port
	world.modules[&"net"] = net
	world.add_child(net)
	var menu: Node = load("res://menu/menu.gd").new()
	tree.root.add_child(menu)
	menu.world = world
	t.equal([net.is_alone(), net.health_url()], [false, "http://127.0.0.1:%d/healthz" % stub.port], "a server on this computer")
	menu._ask_numbers()
	var line: Label = menu._start._front
	t.check(await _until(func() -> bool:
		stub.step()
		return line.text != "", 6.0), "the line below the title has the numbers")
	t.equal([line.text, stub.asked], ["3 players at the front, 10 of 29 sectors are free", ["GET /healthz HTTP/1.1"] as Array[String]], "one question, the text of the page")
	# a build that may not join the players asks nobody
	net._url = net.PRODUCTION
	t.equal([net.is_alone(), net.health_url()], [true, ""], "the players: this build is alone")
	menu._ask_numbers()
	t.check(menu._asker.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED, "no question goes to the server of the players")
	stub.server.stop()
	menu.free()
	world.free()
	return true


func _box(on: Node3D, size: Vector3, at: Vector3) -> void:
	var node := CollisionShape3D.new()
	node.shape = BoxShape3D.new()
	(node.shape as BoxShape3D).size = size
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	body.add_child(node)
	on.add_child(body)
	body.position = at


## The process of the ways knows the bodies round the player. A new one knows nothing: the finder tells it all again.
func test_the_ways_come_again_after_a_new_process() -> bool:
	var world := World.new()
	world.position = Vector3(7000, 0, 7000)
	(t as SceneTree).root.add_child(world)
	_box(world, Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	_box(world, Vector3(24, 3, 0.4), Vector3(-6, 1.5, 0))      # a wall with its gap at x = 6 to 8
	_box(world, Vector3(12, 3, 0.4), Vector3(14, 1.5, 0))
	var ways := WayFinder.new()
	world.add_child(ways)
	ways.setup(world)
	var eye := world.position + Vector3(-6, 0.02, 8)
	var zombie := Zombie.new({"id": 1, "k": 0, "v": 0, "p": [world.position.x - 6.0, 0.02, world.position.z - 8.0], "yaw": 0.0, "hp": 100.0, "max": 100.0, "own": 0, "how": 0})
	var list: Array[Zombie] = [zombie]
	var finds := func() -> bool:
		zombie.way.clear()
		return await _until(func() -> bool:
			ways.step(0.016, eye, list)
			return zombie.way.size() >= 10, 20.0)
	t.check(await finds.call(), "a way through the gap")
	var before := zombie.way.duplicate()
	var through := func(way: PackedFloat32Array) -> bool:
		for i in range(0, way.size(), 5):
			if absf(way[i + 2] - world.position.z) < 1.5 and (way[i] < world.position.x + 5.5 or way[i] > world.position.x + 8.5):
				return false
		return true
	t.check(through.call(before), "… and not through the wall")
	var news := [0]
	ways._helper.again.connect(func() -> void: news[0] += 1)
	var first: int = ways._helper._pipe.pid
	_end(first)
	t.check(await finds.call(), "a way after the end of the process")
	t.equal([news[0], ways._helper._pipe.pid != first, Files.sign == null], [1, true, true], "from a new process, and the player reads nothing")
	t.check(through.call(zombie.way) and zombie.way.size() == before.size(), "the new process knows the wall: %d places, %d before" % [zombie.way.size() / 5, before.size() / 5])
	world.free()
	_forget_sign()
	return true
