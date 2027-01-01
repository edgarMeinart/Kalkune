extends RefCounted
## The missions and the dealers against events of the server: a recorded mission from its start to its reward, the steps, which cards
## and marks the screen has room for, a crate, the rules of the shop, a purchase.

const FRAME := 1.0 / 60.0

class Net extends Node:
	signal event(ev: Dictionary)
	signal closed(reason: String)
	var my_id := 1
	var mode := "play"
	var alive := true
	var seated := false
	var signed := false
	var profile := Signed.new()
	var weapon := 1
	var kit := {"k": [1, 2, 0, 3, 4], "m": []}
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

## The module `weapons` for the kit.
class Weapons extends Node:
	var armor := 0.0
	var kit := {"k": [1, 2, 0, 3, 4], "m": []}
	var selected := -1
	var flushed := false
	var since_shot := INF
	var gun := {"w": 1, "n": 30, "max": 30, "reload": null, "c4": false}

	func gun_state() -> Dictionary:
		return gun

	func set_kit(next: Dictionary) -> void:
		kit = next

	func flush_kit() -> void:
		flushed = true

	func select(w: int) -> void:
		selected = w

class Zombies extends Node:
	var all: Dictionary[int, Zombie] = {}
	var state := {"st": "idle"}

	func fight() -> Dictionary:
		return state

class Map extends Node:
	var open := false

class Signed extends RefCounted:
	var stats := {}

## The module `hud` for the title and the lines of the first steps.
class Hud extends Node:
	var titles: Array[String] = []
	var tips: Array[String] = []
	var cards: Array[String] = []
	var now := ""

	func guide(id: String, _learned := false) -> bool:
		now = "card " + id if id else ""
		if id:
			cards.append(id)
		return true

	func title(text: String, _mood := "", _sub := "") -> void:
		titles.append(text)

	func tip(_parts: Array, words := "") -> void:
		now = words
		if words:
			tips.append(words)

	func note(_parts: Array, _words := "") -> void:
		pass

	func say(_words: String) -> void:
		pass

## The module `folk` with wounded survivors.
class Folk extends Node:
	var down: Array[Vector3] = []

	func wounded() -> Array[Survivor]:
		var out: Array[Survivor] = []
		for at in down:
			out.append(Survivor.new({"id": 1, "p": [at.x, at.y, at.z]}))
		return out

	func use_at(_feet: Vector3) -> Dictionary:
		return {}

var t: Object
var _world: World
var _people: Node
var _net: Net
var _weapons: Weapons


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	player.active = true
	camera.make_current()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(600, 1, 600)
	shape.position.y = -0.5
	ground.add_child(shape)
	_world.add_child(ground)
	_net = Net.new()
	_weapons = Weapons.new()
	for row: Array in [[&"net", _net], [&"weapons", _weapons]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_people = load("res://people/people.gd").new()
	_world.modules[&"people"] = _people
	_world.add_child(_people)
	_people.setup(_world)
	await _people.shops.load_models()
	await tree.physics_frame
	await tree.physics_frame


## As the server sends it: all numbers are floats.
func _tell(ev: Dictionary) -> void:
	_net.event.emit(JSON.parse_string(JSON.stringify(ev)))


func _welcome(more := {}) -> void:
	_net.sent.clear()
	_net.alive = true
	_world.player.position = Vector3(0, 0, 0)
	_world.player.yaw = 0.0
	_tell({"t": "welcome", "id": 1, "npcs": [{"id": 1, "name": "Zinaida Petrovna", "role": "the eyes of house 16", "look": 5, "p": [0, 0, -3], "yaw": 3.0}], "quests": [], "crates": []}.merged(more, true))
	_people.first_steps._judged = true      # his purse came
	_people.first_steps.evening.on = false


func _frames(n := 2) -> void:
	for i in n:
		await (t as SceneTree).process_frame


func _use() -> void:
	var u: Dictionary = _people.usable(Vector3.ZERO, Vector3.FORWARD)
	if u.get("use") is Callable:
		u.use.call()


func _quest(step: Dictionary, more := {}) -> Dictionary:
	return {"t": "quest", "q": {"id": 7, "kind": "job", "title": "The parcel", "text": "Bring it to the mechanic", "by": 1, "all": false, "mine": true, "step": step, "at": 0, "n": 2, "reward": "a vest"}.merged(more, true)}


## A whole signal mission as a server of protocol 17 sent it to a player who only walked, held the use key and shot.
func test_a_recorded_mission() -> bool:
	await _start()
	var scene: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/proto17.json")).trip
	var steps: Array[String] = []
	var used := 0
	var q: Quests.Quest
	_net.sent.clear()
	_net.alive = true
	for ev: Dictionary in scene:
		_net.event.emit(ev)
		if ev.t == "welcome":
			t.check((ev.npcs as Array).size() == 6 and _people.quests.list.is_empty(), "the people of the present server are ignored")
		if ev.t != "quest":
			continue
		q = _people.quests.list[int(ev.q.id)]
		if steps.is_empty() or steps[-1] != q.step.type:
			steps.append(q.step.type)
		if steps.size() == 1:
			t.check(not q.mine and _people.page._far_of.has(q.id), "far away: the short card with the distance")
			continue
		t.check(q.mine and not _people.page._far_of.has(q.id), "near: his own card, without a key")
		if q.step.type == "knock":
			_world.player.position = Quests.point(q.step.p)
			t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.use"), "the switch")
			_use()
			t.equal(_net.sent.size(), used, "a tap does nothing")
			_world.player.keys[&"use"] = true
			_people._step_hold(1.5)
			t.check(str(_people.usable(Vector3.ZERO, Vector3.ZERO).text).ends_with("50%"), "the hint shows how far it is")
			_people._step_hold(1.6)
			_world.player.keys.clear()
			used += 1
			t.equal(_net.sent[-1], {"t": "use", "q": q.id}, "3 s on the switch")
	t.equal(steps, ["reach", "knock", "hold", "reach", "knock", "hold", "reach", "knock", "hold"] as Array[String], "three radio points")
	t.check(_net.sent.all(func(ev: Dictionary) -> bool: return ev.t == "use") and used == 3, "the page sends only the use of the switches: %s" % [_net.sent])
	t.check(q.over > 0.0 and q.ok and not q.reward.is_empty(), "the reward")
	_people.quests.step(Quests.END + 0.1)
	t.check(_people.quests.list.is_empty() and _people.page._card_of.is_empty(), "its card goes")
	return true


## The steps that the recorded mission does not have.
func test_steps() -> bool:
	await _start()
	_welcome()
	_world.player.position = Vector3(50, 0, 0)
	_tell(_quest({"type": "find", "text": "Search", "p": [50, 0, 5], "r": 15, "thing": [51, 0, 0], "hold": 1}, {"kind": "medicine"}))
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.find"), "the hidden thing")
	t.check(_people.quests.needs_bag(7) and _people.things.count() == 1, "the wounded wait for the bag, and it lies there")
	_tell(_quest({"type": "bring", "text": "Take it", "p": [50, 0, -1], "carrier": 0}, {"at": 1}))
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.take"), "he takes it")
	_use()
	t.equal(_net.sent[-1], {"t": "use", "q": 7}, "... and tells the server")
	_tell(_quest({"type": "bring", "text": "To them", "p": [70, 0, 0], "carrier": 1}, {"at": 1}))
	t.check(_people.things.count() == 0 and _people.usable(Vector3.ZERO, Vector3.ZERO).is_empty(), "he carries it: nothing lies there")
	_world.player.position = Vector3(68, 0, 0)
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("quest.give"), "he hands it over")
	_tell(_quest({"type": "board", "text": "Take them along", "p": [60, 0, 0], "folk": [60001, 60002]}, {"at": 3, "kind": "evac"}))
	t.equal([_people.quests.leads(7), _people.quests.needs_bag(7)], [true, false], "they come along")
	t.equal(_people.map_marks(), [{"kind": "sos", "x": 60.0, "z": 0.0, "name": "The parcel"}] as Array[Dictionary], "their mark on the map")
	var quests := Quests.new()
	quests.car_at = func(c: int) -> Vector3: return Vector3(20, 0, 0) if c == 2 else Vector3.INF
	quests.take(_quest({"type": "drive", "text": "Drive", "p": [90, 0, 0], "car": 2}).q)
	t.equal(quests.mark(quests.list[7], Vector3.ZERO), Vector3(20, 1.8, 0), "the mark is over the car")
	t.equal(quests.mark(quests.list[7], Vector3(19, 0, 0)), Vector3(90, 1.4, 0), "at the car: over the goal")
	# steps of an old server that this page does not know
	for kind: String in ["defuse", "tag", "choose", "talk"]:
		_tell(_quest({"type": kind, "text": "Do it", "p": [68, 0, 0], "carrier": 0, "options": ["Tea", "War"]}, {"at": 4}))
		t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO), {}, "%s: no use key" % kind)
		t.check("Do it" in _words(7) and _people._marks().size() == 1 and _people.things.count() == 0, "%s: its text and its mark" % kind)
	# a crate
	_tell({"t": "crate", "id": 3, "p": [68, 0, 1]})
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("crate.open"), "a crate")
	_use()
	t.equal(_net.sent[-1], {"t": "crateuse", "id": 3}, "the use key opens it")
	_tell({"t": "crateoff", "id": 3, "by": 1})
	t.check(_people.quests.crates.is_empty(), "it is gone")
	_net.closed.emit("")
	t.check(_people.quests.list.is_empty() and _people.page._card_of.is_empty() and _people.things.count() == 0, "a lost link clears all")
	return true


## All words of the card of mission `id`.
func _words(id: int) -> Array:
	return _people.page._card_of[id].find_children("*", "Label", true, false).map(func(n: Label) -> String: return n.text)


## Mission `id` at `x` m from the start.
func _far(id: int, x: float, mine := false) -> void:
	_tell(_quest({"type": "reach", "text": "Go there", "p": [x, 0, 0], "left": 90}, {"id": id, "title": "Mission %d" % id, "text": "The story", "all": true, "mine": mine}))


func _cards() -> Array:
	return _people.page._cards.get_children().map(func(n: Node) -> int: return _people.page._card_of.find_key(n))


## The x of the marks in the view.
func _marks_at() -> Array:
	return _people._marks().map(func(m: Array) -> float: return m[0].x)


func test_two_cards_and_three_marks() -> bool:
	await _start()
	var folk := Folk.new()
	_world.modules[&"folk"] = folk
	_welcome()
	for row: Array in [[1, 500.0], [2, 300.0], [3, 200.0], [4, 100.0], [5, 400.0]]:
		_far(row[0], row[1])
	t.equal([_cards(), _marks_at()], [[4, 3], [100.0, 200.0, 300.0]], "five missions of others: the two nearest have a card, three a mark")
	t.equal(_words(4), ["Mission 4", I18n.text("dist", {"n": 100}), "1:30"], "one line: title, distance, time")
	t.equal(_people.map_marks().size(), 5, "the map shows all")
	_far(1, 500.0, true)
	t.equal([_cards(), _marks_at()], [[1, 4], [500.0, 100.0, 200.0]], "his own one is first, also when it is the farthest")
	t.check("The story" in _words(1) and "Go there" in _words(1), "the story and the order")
	_people.quests.step(Quests.STORY + 0.1)
	t.check("The story" not in _words(1) and "Go there" in _words(1), "14 s later only the order")
	# he walks: the selection follows within a second
	_world.player.position = Vector3(290, 0, 0)
	_people._process(Quests.STORY)
	t.equal(_cards(), [1, 2], "the nearest one changes with his way")
	# the wounded come first
	folk.down = [Vector3(280, 0, 0)]
	t.equal(_marks_at(), [280.0, 500.0, 300.0], "a wounded survivor has a mark beside the own goal and the nearest other one")
	folk.down = [Vector3(250, 0, 0), Vector3(280, 0, 0), Vector3(320, 0, 0), Vector3(291, 0, 0)]
	t.equal(_marks_at(), [291.0, 280.0, 320.0], "four wounded: the three nearest")
	folk.down = []
	# the end of his mission stays for its time
	_tell({"t": "qend", "id": 1, "ok": false, "text": "Too late."})
	t.check(_cards() == [1, 2] and "Too late." in _words(1) and 500.0 not in _marks_at(), "he reads why it failed")
	_people.quests.step(Quests.END + 0.1)
	t.equal(_cards(), [2, 3], "then the next ones")
	_net.alive = false
	t.equal(_marks_at(), [], "the dead see no marks")
	_net.mode = "spec"
	_people._pick()
	t.equal([_cards(), _people.map_marks()], [[], []], "a spectator has no missions")
	_net.mode = "play"
	_net.closed.emit("")
	_world.modules.erase(&"folk")
	folk.free()
	return true


## `welcome.quests` with two missions and a call for help: two cards and three marks. The first call of a new player always has a card.
func test_two_missions_and_a_call() -> bool:
	await _start()
	var steps: FirstSteps = _people.first_steps
	var entry := func(id: int, x: float, kind: String, mine := false) -> Dictionary:
		return _quest({"type": "reach", "text": "Go there", "p": [x, 0, 0], "left": 90}, {"id": id, "kind": kind, "title": "Mission %d" % id, "mine": mine}).q
	steps.known = {"call": true}
	_welcome({"quests": [entry.call(1, 30.0, "signal", true), entry.call(2, 700.0, "convoy"), entry.call(3, 300.0, "rescue")]})
	t.equal([_cards(), _marks_at()], [[1, 3], [30.0, 300.0, 700.0]], "the nearest own one, the nearest other one, and all three marks")
	_welcome({"quests": [entry.call(1, 100.0, "signal"), entry.call(2, 200.0, "convoy"), entry.call(3, 800.0, "rescue")]})
	t.equal([_cards(), _marks_at()], [[1, 2], [100.0, 200.0, 800.0]], "who had a call before sees the two nearest")
	steps.known = {}
	_welcome({"quests": [entry.call(1, 100.0, "signal"), entry.call(2, 200.0, "convoy")]})
	_tell({"t": "quest", "q": entry.call(3, 800.0, "rescue")})
	t.equal([_cards(), _marks_at()], [[1, 3], [800.0, 100.0, 200.0]], "the first call has a card and the first mark, also behind two missions")
	_tell({"t": "quest", "q": entry.call(1, 100.0, "signal", true)})
	t.equal(_cards(), [1, 3], "... and beside his own mission")
	_tell({"t": "qend", "id": 3, "ok": true, "text": "Saved."})
	_people.quests.step(Quests.END + 0.1)
	_tell({"t": "quest", "q": entry.call(4, 900.0, "rescue")})
	_people._pick()
	t.equal(_cards(), [1, 2], "the second call has no such right")
	# a later server leaves out what it always sent the same
	var bare: Dictionary = entry.call(5, 50.0, "signal")
	bare.erase("by")
	bare.erase("all")
	_tell({"t": "welcome", "id": 1, "quests": [bare], "crates": []})
	t.equal([_cards(), _marks_at()], [[5], [50.0]], "a mission without `by` and `all`")
	_net.closed.emit("")
	_forget()
	return true


func _forget() -> void:
	var steps: FirstSteps = _people.first_steps
	steps.rest()
	steps.known = {}
	steps._judged = false
	steps._raided = false
	steps._hits = 0
	steps._pause = 0.0
	steps._quiet = 0.0
	steps._next.clear()
	steps.watch = GuideWatch.new(_world)
	_purse()
	Prefs.put(FirstSteps.STORE, "")
	steps.evening.on = false
	steps.known = {"goal": true, "walk": true, "kit": true}      # `goal` = no first evening (test_evening.gd); test_guide.gd has the cards; here only those of the first minutes


func _purse(money := 1000) -> void:
	_people.first_steps.take({"t": "purse", "money": money, "own": 0b10110})


## 12 s of the screen: not of a hidden tab and not under a menu.
func test_the_war_report() -> bool:
	await _start()
	var page: QuestPage = _people.page
	_welcome()
	_tell({"t": "news", "title": "War report", "items": []})
	t.check(page._report == null, "nothing to tell: no paper")
	_tell({"t": "news", "title": "War report", "items": ["Horde beaten (the mill), waves: 4.", "A giant is dead (the sands)."]})
	var words := page._report.find_children("*", "Label", true, false).map(func(n: Label) -> String: return n.text)
	t.equal(words, ["War report", "•  Horde beaten (the mill), waves: 4.", "•  A giant is dead (the sands)."], "the title and the lines of the server")
	for i in 20:
		page.step(0.1, true)
	page.step(3600.0, true)
	t.check(page._report != null and page._report.modulate.a == 1.0 and page._report_for > 9.7, "an hour in a hidden tab counts as one frame")
	for i in 200:
		page.step(0.1, false)
		page.step(0.1, true, false)
	t.check(page._report_for > 9.7, "under a menu or the map nobody reads: the time stands still")
	var map := Map.new()
	_world.modules[&"map"] = map
	map.open = true
	var was: float = page._report_for
	_people._process(0.1)
	var held: float = page._report_for
	map.open = false
	_people._process(0.1)
	t.check(held == was and page._report_for < was, "the module looks at the map")
	page._report_for = was
	_world.modules.erase(&"map")
	map.free()
	for i in 96:
		page.step(0.1, true)
	t.equal(page._report.modulate.a, 1.0, "11.9 s: it is there")
	for i in 20:
		page.step(0.1, true)
	t.check(page._report == null, "then it goes")
	page._say_for = 0.0
	_tell({"t": "say", "npc": 0, "text": "One guard less at the door.", "radio": true})
	t.check(page._say.find_children("*", "Label", true, false)[0].text == I18n.text("radio") + ":", "the radio speaks without a person")
	_net.closed.emit("")
	return true


## High over the houses that other tests left in the world.
const HIGH := 500.0


## A walker at `far` m from the player.
func _zombie(id: int, far: float) -> Zombie:
	return Zombie.new({"id": float(id), "k": 0.0, "p": [far, HIGH, 0.0], "yaw": 0.0, "v": 1.0, "hp": 100.0, "max": 100.0, "own": 1.0, "how": 0.0, "lost": 0.0})


func _pass(seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		_people.first_steps.step(0.1)


func test_the_first_steps() -> bool:
	await _start()
	var steps: FirstSteps = _people.first_steps
	var zombies := Zombies.new()
	var hud := Hud.new()
	_world.modules[&"zombies"] = zombies
	_world.modules[&"hud"] = hud
	_forget()
	_net.seated = false
	_weapons.since_shot = INF
	_welcome()
	_world.player.position.y = HIGH
	_pass(20.0)
	t.equal(hud.tips, [] as Array[String], "no line without a cause")
	# the first group digs out far away
	zombies.all[1] = _zombie(1, 58.0)
	_pass(5.5)
	t.equal(steps.marks().size(), 0, "he may find it himself")
	_pass(1.0)
	t.check(steps.marks().size() == 1 and absf(steps.marks()[0][0].x - 58.0) < 0.1 and hud.now == "", "6 s without a shot: a mark at 58 m, no line yet")
	zombies.all[1].draw.x = 39.0
	_pass(0.5)
	t.equal(hud.now, I18n.text("hint.shoot"), "at 39 m the line")
	_pass(3.0)
	t.equal(hud.now, I18n.text("hint.shoot"), "it stays for 5 s of the screen")
	_pass(2.5)
	t.equal([hud.now, steps.marks().size()], ["", 0], "then it goes with its mark")
	_pass(30.0)
	t.equal(hud.tips.size(), 1, "it shows once")
	steps.known = Prefs.table(FirstSteps.STORE)
	_pass(30.0)
	t.equal(hud.tips.size(), 1, "... also after a new visit")
	# one behind a house
	_forget()
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(1, 12, 12)
	wall.position = Vector3(20, HIGH, 0)
	wall.add_child(box)
	_world.add_child(wall)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	_pass(20.0)
	t.equal([hud.tips.size(), steps.marks().size()], [1, 0], "no word of one behind a wall")
	# one that hides
	zombies.all[1].mode = ZombieKinds.Mode.HIDDEN
	wall.free()
	await (t as SceneTree).physics_frame
	_pass(20.0)
	t.equal([hud.tips.size(), steps.marks().size()], [1, 0], "no word of one that hides")
	zombies.all.clear()
	# ten hits, not one head; hits of others do not count
	for i in 9:
		_tell({"t": "zhurt", "z": 1, "hp": 50, "part": 0, "by": 1, "lost": 0, "cut": 0})
		_tell({"t": "zhurt", "z": 1, "hp": 50, "part": 0, "by": 2, "lost": 0, "cut": 0})
	_pass(1.0)
	t.equal(hud.now, "", "nine hits")
	_tell({"t": "zhurt", "z": 1, "hp": 50, "part": 0, "by": 1, "lost": 0, "cut": 0})
	_pass(0.5)
	t.equal(hud.now, I18n.text("hint.head"), "ten hits")
	_tell({"t": "zhurt", "z": 1, "hp": 0, "part": 1, "by": 1, "lost": 1, "cut": 1})
	t.equal(hud.now, "", "a head: the line goes at once")
	# an empty gun
	_weapons.gun.n = 0
	_pass(5.5)
	t.equal(hud.now, I18n.text("hint.reload"), "3 s empty")
	_weapons.gun.n = 30
	_pass(8.0)
	# the second group: it comes, it is dead
	_tell({"t": "purse", "money": 1200, "own": 0b10110, "gren": [1, 1, 1], "gain": 25})
	_tell({"t": "raid", "id": 1, "p": [97, HIGH, 0], "n": 5, "left": 1})
	_tell({"t": "raid", "id": 1, "p": [97, HIGH, 0], "n": 5, "left": 0})
	_pass(3.0)
	t.equal(hud.now, "", "they are not here yet")
	zombies.all[2] = _zombie(2, 97.0)
	_pass(3.0)
	t.equal(hud.now, "", "they come")
	zombies.all.clear()
	_pass(0.5)
	t.equal([hud.now, steps.marks().size()], ["card buy", 1], "all are dead: the dealer with his mark")
	_pass(20.0)
	t.equal([hud.now, steps.marks().size()], ["", 1], "the mark stays longer than the line")
	_pass(45.0)
	t.equal(steps.marks().size(), 0, "... but not for ever")
	# the first call, 700 m away
	_tell(_quest({"type": "reach", "text": "Go there", "p": [700, HIGH, 0]}, {"kind": "rescue", "mine": false}))
	_pass(20.0)
	t.equal(hud.now, "", "he stands")
	_world.player.velocity = Vector3(4, 0, 0)
	_pass(15.5)
	t.equal(hud.now, "card car", "he walked for 15 s")
	_pass(35.0)
	t.equal(hud.now, "card map", "60 s after the call")
	_pass(2.0)
	_people.first_steps.rest()
	t.equal(hud.now, "", "the dead read nothing")
	t.equal([hud.tips.size(), hud.cards], [3, ["buy", "car", "map"] as Array[String]], "three lines and three cards, each once: %s" % [hud.tips])
	_world.player.velocity = Vector3.ZERO
	# who does all by himself sees none
	_net.closed.emit("")
	_forget()
	hud.tips.clear()
	hud.cards.clear()
	_welcome()
	_world.player.position.y = HIGH
	_weapons.since_shot = 0.1
	_net.seated = true
	_weapons.gun = {"w": 1, "n": 12, "max": 30, "reload": 0.4, "c4": false}
	_tell({"t": "zdie", "z": 9, "by": 1, "w": 1, "part": 1, "p": [0, 0, 0], "gib": false})
	_tell({"t": "purse", "money": 200, "own": 0b10110 | 1 << Guns.number("deagle"), "gren": [1, 1, 1], "gain": -800, "why": "buy"})
	_pass(0.5)
	steps.did("map")
	steps.did("buy")
	_net.seated = false
	_weapons.gun = {"w": 1, "n": 0, "max": 30, "reload": null, "c4": false}
	zombies.all[3] = _zombie(3, 20.0)
	for i in 12:
		_tell({"t": "zhurt", "z": 3, "hp": 50, "part": 0, "by": 1, "lost": 0, "cut": 0})
	_tell(_quest({"type": "reach", "text": "Go there", "p": [700, HIGH, 0]}, {"kind": "rescue", "mine": false}))
	_pass(10.0)
	zombies.all.clear()
	_world.player.velocity = Vector3(4, 0, 0)
	_pass(80.0)
	_world.player.velocity = Vector3.ZERO
	t.equal(hud.tips + hud.cards, [] as Array[String], "he shot, hit a head, loaded, bought, drove and read the map: no line")
	# the option
	_forget()
	_weapons.since_shot = INF
	_weapons.gun.n = 30
	hud.titles.clear()
	Options.opts.hints = false
	zombies.all[4] = _zombie(4, 20.0)
	_pass(20.0)
	t.equal([hud.titles.size(), hud.tips.size(), steps.marks().size()], [0, 0, 0], "hints off")
	Options.opts.hints = true
	_net.closed.emit("")
	_forget()
	for l: Array in I18n.LANGS:
		for id: String in ["goal", "goalSub"] + FirstSteps.LINES.keys():
			var text: String = I18n._texts[l[0]]["hint." + id]
			t.check(text != "" and text.split(" ").size() <= 8, "%s: at most 8 words: %s" % [l[0], text])
	for title: StringName in [&"zombies", &"hud"]:
		_world.modules.erase(title)
	zombies.free()
	hud.free()
	return true


## What the review found: a fight, a death, a lost link, a raid that was called off, a player who is not new.
func test_the_first_steps_in_a_fight() -> bool:
	await _start()
	var steps: FirstSteps = _people.first_steps
	var zombies := Zombies.new()
	var hud := Hud.new()
	var folk := Folk.new()
	_world.modules[&"zombies"] = zombies
	_world.modules[&"hud"] = hud
	_world.modules[&"folk"] = folk
	_net.seated = false
	_weapons.since_shot = INF
	_weapons.gun = {"w": 1, "n": 30, "max": 30, "reload": null, "c4": false}
	_forget()
	_welcome()
	_world.player.position.y = HIGH
	# this raid is called off: no second group
	_tell({"t": "raid", "id": 7, "p": [97, HIGH, 0], "n": 5, "left": 10})
	_tell({"t": "raid", "id": 7, "p": [97, HIGH, 0], "n": 5, "left": 0})
	t.check(not steps._raided, "a raid that ends 10 s too early did not come")
	# "Buy a gun" gives way to a zombie, and a short sight does not count
	steps.watch.beaten = true
	steps.watch.money = 1000
	_pass(1.0)
	t.equal([hud.now, steps.known.has("buy")], ["card buy", false], "the dealer")
	zombies.all[2] = _zombie(2, 30.0)
	_pass(0.5)
	t.equal([hud.now, steps.known.has("buy")], ["", false], "a zombie is near: the line goes, unread")
	_pass(6.5)
	t.equal(hud.now, I18n.text("hint.shoot"), "... and makes room for the other one")
	zombies.all.clear()
	_net.closed.emit("")
	_welcome()
	_world.player.position.y = HIGH
	_pass(3.0)
	steps._quiet = 0.0
	_pass(0.5)
	t.equal(hud.now, "card buy", "after a new link the second group still counts")
	_pass(1.5)
	_pass(1.0)
	t.equal(steps.seen("buy"), 1, "read")
	# the mark of the first call stays beside a wounded survivor, the dealer and a nearer mission
	folk.down = [Vector3(10, HIGH, 0)]
	_tell(_quest({"type": "reach", "text": "Go there", "p": [200, HIGH, 0]}, {"id": 1, "mine": false}))
	_tell(_quest({"type": "reach", "text": "Go there", "p": [700, HIGH, 0]}, {"id": 2, "kind": "rescue", "mine": false}))
	t.check(_people._marks().size() == 3 and _marks_at()[0] == 10.0 and _marks_at()[1] == 700.0, "the wounded, the first call, the dealer: %s" % [_marks_at()])
	folk.down = []
	# who is new: an old server does not say it, then the kills and the purse of the first moment count
	for old: Array in [[1000, 40, true, null], [1350, 0, false, null], [1000, 4, false, null], [1000, 40, false, null], [1000, 0, false, false], [1350, 0, false, true]]:
		_net.closed.emit("")
		steps.known = {}
		_net.signed = old[1] > 0 and old[2] or old[1] == 4
		_net.profile.stats = {"kills": float(old[1])}
		var ev := {"t": "welcome", "id": 1, "quests": [], "crates": []}
		if old[3] != null:
			ev.beginner = old[3]
		_tell(ev)
		_pass(1.0)
		t.check(not steps._judged, "nothing before his purse came")
		_purse(old[0])
		var is_new: bool = old[3] if old[3] != null else not old[2] and old[0] == 1000
		t.equal([steps.evening.on, steps.known.has("old")], [is_new, not is_new], "%s" % [old])
	_net.signed = false
	_net.closed.emit("")
	_forget()
	for title: StringName in [&"zombies", &"hud", &"folk"]:
		_world.modules.erase(title)
	for n: Node in [zombies, hud, folk]:
		n.free()
	return true


## Who is there at the start gets the cards of `welcome.quests`; a server without the people of the yard sends no `npcs`.
func test_a_late_player_and_who_speaks() -> bool:
	await _start()
	_welcome({"quests": [_quest({"type": "reach", "text": "Go there", "p": [80, 0, 0]}, {"mine": false}).q]})
	t.equal([_cards(), _marks_at()], [[7], [80.0]], "the card and the mark of a mission that runs")
	# the link drops and comes back within one picture
	_net.closed.emit("")
	t.equal([_marks_at(), _people.stats().cards], [[], []], "the link is lost: no mark of an old mission")
	var ev := {"t": "welcome", "id": 1, "quests": [], "crates": []}
	_tell(ev)
	t.equal([_cards(), _marks_at(), _people.stats().cards], [[], [], []], "a server without people and missions")
	_welcome({"quests": [_quest({"type": "reach", "text": "Go there", "p": [80, 0, 0]}).q]})
	_tell(ev)
	t.equal([_cards(), _marks_at(), _people.stats().cards], [[], [], []], "a new `welcome` without the end of the old link")
	_people.page._say_for = 0.0
	for other: Dictionary in [{"t": "npcs", "npcs": []}, {"t": "talk", "npc": 1, "text": "Hello"}, {"t": "reveal", "left": 60}, {"t": "say", "npc": 1, "text": "Pickles", "radio": false}]:
		_tell(other)
	t.equal(_people.page._say_for, 0.0, "a person of the yard has no voice here")
	_tell({"t": "say", "npc": 6, "text": "The big one is down", "radio": true})
	t.check(_people.page._say_for > 0.0, "the radio has one")
	_net.closed.emit("")
	return true


## No text of a card is cut: each label has the room for its words, and the cards are in the picture.
func test_the_cards_have_room() -> bool:
	await _start()
	var tree: SceneTree = t
	var was := tree.root.size
	var words := {     # the longest texts of the server in each language
		"en": ["The Foreman of Pit Four, his Brother", "Take them into the car: {use} beside them, then sit down at the wheel."],
		"lv": ["Ceturtās bedres brigadieris un brālis", "Paņem viņus mašīnā: {use} blakus viņiem, tad sēdies pie stūres."],
		"ru": ["Бригадир с четвёртого карьера и брат", "Забери их в машину: {use} рядом с ними, потом садись за руль."]}
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = size
		for l: String in words:
			I18n.language = l
			_welcome()
			var step := {"type": "board", "text": words[l][1], "p": [2400, 0, 0], "left": 599, "quiet": true, "have": 1, "need": 25, "carrier": 1}
			_tell(_quest(step, {"id": 1, "title": words[l][0], "text": words[l][1] + " " + words[l][1]}))
			_tell(_quest(step, {"id": 2, "title": words[l][0], "mine": false}))
			await _frames(3)
			var screen := Rect2(Vector2.ZERO, _people.page._view.size)
			for id: int in [1, 2]:
				var card: Control = _people.page._card_of[id]
				t.check(screen.encloses(card.get_global_rect()), "%s %s: card %d is in the picture: %s in %s" % [l, size, id, card.get_global_rect(), screen])
				for n: Label in card.find_children("*", "Label", true, false):
					t.check(n.get_visible_line_count() == n.get_line_count() and (n.autowrap_mode != TextServer.AUTOWRAP_OFF or n.size.x + 0.5 >= n.get_minimum_size().x), "%s %s: a cut text: %s" % [l, size, n.text])
				if id == 2:
					var lines := card.find_children("*", "Label", true, false).map(func(n: Label) -> int: return n.get_line_count())
					t.equal(lines, [1, 1, 1], "%s %s: the card of others is one line" % [l, size])
	I18n.language = "en"
	tree.root.size = was
	_net.closed.emit("")
	await _frames(1)
	return true


func test_marks() -> bool:
	await _start()
	var camera := _world.player.camera
	camera.fov = 75.0
	camera.global_transform = Transform3D.IDENTITY
	var size := Vector2(1600, 900)
	t.check((QuestPage.pin(camera, Vector3(0, 0, -10), size)[0] as Vector2).distance_to(Vector2(800, 450)) < 0.1, "straight ahead = the middle")
	t.check(absf((QuestPage.pin(camera, Vector3(0, 2, -10), size)[0] as Vector2).y - camera.unproject_position(Vector3(0, 2, -10)).y / camera.get_viewport().get_visible_rect().size.y * 900.0) < 1.0, "as the camera projects")
	var right := QuestPage.pin(camera, Vector3(100, 0, -10), size)
	t.check(right[1] and right[0].x > 1500.0 and right[0].x < 1600.0, "outside: at the edge")
	var behind := QuestPage.pin(camera, Vector3(1, 0, 10), size)
	t.check(behind[1] and behind[0].y > 800.0, "behind: at the lower edge")
	return true


func test_shop() -> bool:
	await _start()
	_welcome()
	# prices and rules of the server (data/arsenal.json, src/game/shop.rs)
	t.equal([Shops.item("deagle").price, Shops.item("val").price, Shops.item("pkp").price, Shops.item("vest").price, Shops.item("f1").max], [800, 1900, 2600, 500, 4], "the prices")
	t.equal(Shops.goods("pistol") + Shops.goods("rifle"), ["pm", "tt", "deagle", "val", "m16", "aks74u", "mp5", "akm", "sks", "mosin", "toz34", "saiga12", "ppsh"] as Array[String], "only guns with a price are for sale")
	Arsenal.known = 17
	t.equal(Shops.goods("heavy"), ["rpk74m", "pkp", "m249", "flamer", "chainsaw"] as Array[String], "an older server sells only what it knows")
	Arsenal.known = Arsenal.guns.size()
	var rich := {"money": 1000, "own": 0, "gren": [4, 1, 0]}
	t.equal([Shops.stop("deagle", rich, 0), Shops.stop("val", rich, 0), Shops.stop("f1", rich, 0), Shops.stop("rgd5", rich, 0), Shops.stop("vest", rich, 100), Shops.stop("vest", rich, 40)], ["", "money", "full", "", "full", ""], "what stops a purchase")
	t.equal(Shops.stop("deagle", {"money": 9999, "own": 1 << Guns.number("deagle"), "gren": [0, 0, 0]}, 0), "full", "a gun is bought once")
	await _frames(3)
	var s: Shops.Shop = _people.shops.list[0]
	t.check(_people.shops.list.all(func(x: Shops.Shop) -> bool: return x.built) and absf(s.at.origin.y) < 0.01, "three tents stand on the ground")
	_tell({"t": "purse", "money": 1000, "own": 0b10110, "gren": [1, 1, 1], "gain": 0})
	_world.player.camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	_world.player.position = s.counter
	_world.player.yaw = s.yaw + PI
	await _frames(1)
	t.equal(_people.usable(Vector3.ZERO, Vector3.ZERO).get("text"), I18n.text("shop.hint", {"name": I18n.named("Гаражи")}), "the counter")
	_world.player.yaw = s.yaw
	_world.player.position = s.at * Vector3(0, 0, -2.2)
	_world.player.camera.global_position = _world.player.position + Vector3(0, 1.6, 0)
	t.check(not Shops.faces(s, _world.player.position, s.yaw), "not with the back to it")
	_world.player.yaw = s.yaw + PI
	_use()
	t.check(_people.shop_open() and not _world.player.active, "the use key opens the goods")
	_people.shop_page.pick("deagle")
	(_people.shop_page._card.find_child("buy", true, false) as Button).pressed.emit()
	t.equal(_net.sent[-1], {"t": "buy", "s": 0, "i": "deagle"}, "the purchase goes to the server")
	var w := Guns.number("deagle")
	_tell({"t": "purse", "money": 200, "own": 0b10110 | 1 << w, "gren": [1, 1, 1], "gain": -800, "why": "buy"})
	await _frames(2)
	t.check(_weapons.selected == w and int(_weapons.kit.k[2]) == w and _weapons.flushed, "the pistol goes into its slot and into the hand")
	var kit: Array = _weapons.kit.k.duplicate()
	_tell({"t": "purse", "money": 200, "own": 0b10110 | 1 << w | 1 << Guns.number("katana"), "gren": [1, 1, 1], "gain": -900, "why": "buy"})
	await _frames(2)
	t.equal([_weapons.selected, _weapons.kit.k], [Guns.number("katana"), kit], "the katana goes into the hand and takes the place of no gun")
	_people.shop_page.pick("katana")
	t.check((_people.shop_page._card.find_child("buy", true, false) as Button).disabled, "he has it")
	_people.shop_page.pick("m16")
	t.check((_people.shop_page._card.find_child("buy", true, false) as Button).disabled, "200 Ls are not enough for the next gun")
	_tell({"t": "nobuy", "i": "m16", "why": "far"})
	t.equal(_people.shop_page._why, "far", "the server refuses")
	var tree: SceneTree = t
	var was := tree.root.size
	for size: Vector2i in [Vector2i(700, 900), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = size
		for i in 3:
			await tree.process_frame
		var page: ShopPage = _people.shop_page
		var px := page._root.get_global_transform_with_canvas().get_scale().x * tree.root.get_screen_transform().get_scale().x
		t.check(22.0 * px >= 12.0, "a window of %s: the letters have %.1f px" % [size, 22.0 * px])
		t.check(page._goods.size.x <= page._scroll.size.x + 1.0 and page._paper.get_global_rect().end.x <= page._root.get_global_rect().end.x + 1.0, "all goods and the card are in it")
	tree.root.size = was
	await tree.process_frame
	_people.shop_page.close()
	t.check(not _people.shop_open() and _world.player.active, "he leaves")
	_world.queue_free()
	for i in 3:
		await (t as SceneTree).process_frame
	return true


## `report` comes after `news` and adds what the war report has no line for; each text fits a window of 1280 x 720.
func test_the_report_after_an_absence() -> bool:
	await _start()
	var page: QuestPage = _people.page
	var words := func() -> Array: return page._report.find_children("*", "Label", true, false).map(func(n: Label) -> String: return n.text)
	var ground := preload("res://tests/front_ground.gd")
	var was: Variant = _world.modules.get(&"sectors")
	var ids := ["darza", "sidings", "jeruzaleme", "zemnieku", "south_field"]
	var facts := {"t": "report", "hours": 80, "lost": ids.map(func(i: String) -> Array: return [i, "nobody"]), "held": [], "freed": [["brick", ["Anna"]]], "cut": ids, "weak": "south_field", "line": 5}
	for l: String in ["en", "lv", "ru"]:
		I18n.language = l
		var s: Sectors = ground.open(l)
		_world.modules[&"sectors"] = s
		_welcome()
		var line := "Орда заняла: Конный завод, Мичуринское озеро, улица Стрельниеку +5. Там никого не было."      # 88 of the 90 letters
		_tell({"t": "news", "title": "T", "items": [line, line, line, line]})
		_tell(facts)
		var all: Array = words.call()
		t.equal([all.size(), all[0]], [8, I18n.text("away.title")], "the four lines of the server and three more, %s" % l)
		t.check(all[5].contains("5") and all[6].contains("+2") and all[7].contains(s.row("south_field").name.get_slice(", ", 0)), "the facts: %s" % [all.slice(5)])
		await _frames()
		var high := page._report.get_combined_minimum_size().y
		# a window of 1280 x 720: 1080 units / 1.05 (`hud_scale`), and 330 below the paper
		t.check(high < 690.0, "it fits in a small window, %s: %d px" % [l, high])
		_tell({"t": "news", "title": "T", "items": ["one"]})
		_tell(facts.merged({"hours": 9, "cut": [], "weak": null}, true))
		t.equal(words.call(), ["T", "•  one"], "nothing to add: the paper of the server stays")
		s.free()
	I18n.language = "en"
	_world.modules.erase(&"sectors")
	if was != null:
		_world.modules[&"sectors"] = was
	_tell(facts)
	t.equal(words.call(), ["T", "•  one"], "a page without sectors")
	return true
