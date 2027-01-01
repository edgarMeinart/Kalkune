extends RefCounted
## The life of the map: what the server says of the crows, the animals and the things, and the places of the file.

class Net extends Node:
	signal event(ev: Dictionary)
	var my_id := 1
	var mode := "play"
	var alive := true
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

var t: Object
var _world: World
var _life: Node3D
var _net: Net


func _start() -> void:
	if _world:
		return
	_world = World.new()
	_world.meta = {"levels": {}}
	_world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_world.player.add_child(camera)
	(t as SceneTree).root.add_child(_world)
	_world.add_child(_world.player)
	_world.player.set_physics_process(false)
	_net = Net.new()
	_world.modules[&"net"] = _net
	_world.add_child(_net)
	_life = load("res://life/life.gd").new()
	_world.modules[&"life"] = _life
	_world.add_child(_life)
	await _life.setup(_world)
	# no model file is needed: each name is a small box
	_life.models = LifeModels.new()
	for title: String in ["gas_bottle", "gas_bottle_burst", "radio", "radio_antenna", "radio_dial", "block", "crow_glide", "crow_caw", "crow_crouch", "crow_far_sit", "cat_alert", "cat_sit_0", "cat_sit_1"] \
			+ range(16).map(func(i: int) -> String: return "crow_fly_%02d" % i) + range(4).map(func(i: int) -> String: return "crow_far_%d" % i) + range(4).map(func(i: int) -> String: return "crow_sit_%d" % i) \
			+ range(12).map(func(i: int) -> String: return "cat_run_%02d" % i):
		var box := BoxMesh.new()
		box.size = Vector3(0.1, 0.1, 0.1)
		box.material = Lit.from(StandardMaterial3D.new())
		_life.models.add(title, Lit.painted(box))
	_life.models.ready = true
	var rows: Dictionary[int, Dictionary] = {
		1: {"i": 1, "k": "crows", "p": [0, 6, -20], "yaw": 0.0, "on": "wire", "perch": [[-1, 6, -20, 0.0], [0, 6, -20, 0.1], [1, 6, -20, 0.2]]},
		2: {"i": 2, "k": "cat", "p": [8, 0, 0], "yaw": 0.0, "to": [[14, 0, 0], [14, 0, 8]]},
		3: {"i": 3, "k": "gas", "p": [0, 0, -2], "yaw": 0.0},
		4: {"i": 4, "k": "radio", "p": [0, 0.44, -1.4], "yaw": 0.0, "on": "block"}}
	_life.places = rows


func _run(seconds: float) -> void:      # the time of the things alone
	for i in roundi(seconds * 30.0):
		for thing: LifeThing in _life.shown.values():
			thing._process(1.0 / 30.0)


func _show_all() -> void:
	for i in 8:
		_life._look_in = 0.0
		_life._process(0.1)
		await (t as SceneTree).process_frame


func test_an_old_server_has_no_shared_things() -> bool:
	await _start()
	_net.event.emit({"t": "welcome", "id": 1})
	await _show_all()
	t.equal(_life.shown.size(), 0, "nothing that only this page would see")
	_net.event.emit({"t": "welcome", "id": 1, "life": {"set": [[3, 2]]}})
	await _show_all()
	t.equal(_life.shown.size(), 4, "all of them with a server that knows them")
	var gas: LifeGasBottle = _life.shown[3]
	t.check(gas._burst.visible and not gas._whole.visible and gas._body.collision_layer == 0, "a late page sees the burst bottle")
	return true


func test_crows_rise_from_the_danger_and_come_back_to_their_places() -> bool:
	await _start()
	_net.event.emit({"t": "welcome", "id": 1, "life": {"set": []}})
	await _show_all()
	var flock: LifeFlock = _life.shown[1]
	_run(1.0)
	t.check(flock.birds.all(func(b: LifeFlock.Bird) -> bool: return b.does == LifeFlock.SITS and b.at == b.perch), "they sit")
	_net.event.emit({"t": "lset", "i": 1, "v": 1, "by": 0, "p": [0, 0, -10]})
	_run(3.0)
	t.check(flock.birds.all(func(b: LifeFlock.Bird) -> bool: return b.at.y > 7.5 and b.node.visible), "they are in the air, over the wire")
	_run(30.0)
	t.check(flock.birds.all(func(b: LifeFlock.Bird) -> bool: return not b.node.visible), "then they are gone")
	_net.event.emit({"t": "lset", "i": 1, "v": 0, "by": 0})
	_run(45.0)
	t.check(flock.birds.all(func(b: LifeFlock.Bird) -> bool: return b.does == LifeFlock.SITS and b.at == b.perch and b.node.visible), "each one is on its place again")
	return true


func test_a_cat_runs_round_the_corner() -> bool:
	await _start()
	var cat: LifeRunner = _life.shown[2]
	_net.event.emit({"t": "lset", "i": 2, "v": 1, "by": 0, "p": [0, 0, 0]})
	_run(0.8)
	t.check(cat.visible and cat.position.x > 8.3, "it runs away from him")
	_run(4.0)
	t.check(not cat.visible and cat.position.z > 7.0, "round the corner, and it is gone")
	_net.event.emit({"t": "lset", "i": 2, "v": 0, "by": 0})
	t.check(cat.visible and cat.position == Vector3(8, 0, 0), "it sits at home again")
	return true


func test_the_hand_asks_the_server() -> bool:
	await _start()
	_net.sent.clear()
	var found: Dictionary = _life.usable(Vector3(0, 1.5, 0), Vector3(0, 0.55, -1.4))
	t.check(not found.is_empty(), "the radio is in reach")
	if found:
		found.use.call()
	t.equal(_net.sent, [{"t": "luse", "i": 4}] as Array[Dictionary], "only the server switches it on")
	t.equal(_life.shown[4].state, 0, "and until its answer it is silent")
	_net.event.emit({"t": "lset", "i": 4, "v": 2, "by": 1})
	t.check(_life.usable(Vector3(0, 1.5, 0), Vector3(0, 0.55, -1.4)).is_empty(), "nobody switches a broken one on")
	return true


func test_the_file_is_whole() -> bool:
	var rows: Array = (load("res://life/places.json") as JSON).data.list
	var seen := {}
	var kinds: Dictionary = load("res://life/life.gd").KINDS
	var good := true
	for row: Dictionary in rows:
		good = good and not seen.has(row.i) and kinds.has(row.k) and (row.k != "crows" or row.perch.size() >= 3) and (not row.k in ["cat", "dog"] or row.to.size() > 0)
		seen[row.i] = true
		if row.k == "note":
			good = good and I18n.has("life." + row.text) and I18n.has("life.%s.title" % row.text) and (not row.has("photo") or ResourceLoader.exists("res://life/art/%s.webp" % row.photo))
	t.check(good and rows.size() > 100, "%d rows, each with its number, its kind and its words" % rows.size())
	return true
