extends RefCounted
## The squads of the strongpoints on this page: who is there after a join, a lost link and a hidden tab, and two pages that hear the same.

const Folk := preload("res://tests/test_folk.gd")
const FRAME := 1.0 / 60.0
const SEC := "manor"

var t: Object
var _base: Object                ## the world of test_folk.gd
var _folk: Node
var _world: SubViewport          ## a space of its own: the bodies of the other suites are in the way of a ray


func _start() -> void:
	if _base:
		return
	_base = Folk.new()
	_base.t = t
	_world = SubViewport.new()
	_world.own_world_3d = true
	_world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	(t as SceneTree).root.add_child(_world)
	_base.room = _world
	await _base._start()
	_folk = _base._folk


func _person(id: int, more := {}) -> Dictionary:
	return {"id": id, "name": ["Jānis", "Marta", "Igors", "Ilze"][id % 4], "look": [0, 6, 2, 7][id % 4], "w": [11, 1, 8, 9][id % 4], "p": [2.0 * (id % 4) - 3.0, 0, -4], "yaw": 0.0, "hp": 160, "max": 160, "st": "stand",
		"sec": SEC, "role": [0, 1, 1, 2][id % 4], "pose": [0, id % 4]}.merged(more, true)


func _welcome(folk: Array) -> Dictionary:
	return {"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": folk}


func _four() -> Array:
	return range(60000, 60004).map(func(id: int) -> Dictionary: return _person(id))


## What a page knows of its people.
static func _known(folk: Node) -> Array:
	return folk.all.values().map(func(n: Survivor) -> Array: return [n.id, n.name, n.sec, n.role, n.weapon, n.state, n.hp, n.pose, n.post, n.battles, n.saves, n.goal])


func test_a_page_that_comes_later_knows_the_same_people() -> bool:
	await _start()
	var news: Array[Dictionary] = [
		{"t": "folk", "list": _four()},
		{"t": "fpose", "l": [[60000, 2, 0], [60001, 1, 1], [60003, 3, 3]]},
		{"t": "fmove", "f": [[60003, 1.0, 0.0, 1.0, 0.5]]},
		{"t": "fhurt", "f": 60002, "hp": 70},
		{"t": "folk", "list": [_person(60001, {"st": "down", "hp": 0, "left": 31.0, "pose": [0, 5], "battles": 3, "saves": 1})]},
		{"t": "fgone", "f": 60002, "why": "dead"},
		{"t": "folk", "list": [_person(60006, {"name": "Olga", "st": "walk", "p": [0, 0, 20]})]}]
	# two pages with the same news
	var second: Node = load("res://folk/folk.gd").new()
	_base._world.add_child(second)
	second.setup(_base._world)
	second.set_process(false)
	_base._tell(_welcome([]))
	for ev in news:
		_base._tell(ev)
	t.equal(_known(_folk), _known(second), "two pages, the same news")
	t.equal(_folk.squads.of(SEC).size(), 4, "the dead one is not of the squad any more")
	# the welcome of a page that comes now
	var late := [_person(60000, {"pose": [2, 0]}), _person(60001, {"st": "down", "hp": 0, "left": 31.0, "pose": [0, 5], "battles": 3, "saves": 1}),
		_person(60003, {"pose": [3, 3], "p": [1.0, 0.0, 1.0], "yaw": 0.5}), _person(60006, {"name": "Olga", "st": "walk", "p": [0, 0, 20]})]
	var before := _known(_folk).filter(func(row: Array) -> bool: return row[5] != "dead")
	_base._tell(_welcome(late))
	t.equal(_known(second), before, "a late page knows the same")
	t.check(absf(second.all[60001].left() - 31.0) < 0.5, "also how long the wounded one has: %.1f" % second.all[60001].left())
	second.free()
	return true


func test_a_lost_link_and_a_hidden_tab() -> bool:
	await _start()
	_base._tell(_welcome(_four()))
	_base._run(0.3)
	t.check(_folk.all.values().all(func(n: Survivor) -> bool: return n.actor != null), "all have bodies")
	# a hidden tab draws nothing for a minute while the news comes
	_base._tell({"t": "fmove", "f": [[60001, 9.0, 0.0, 9.0, 0.0]]})
	_base._tell({"t": "fpose", "l": [[60001, 0, 5]]})
	_base._tell({"t": "folk", "list": [_person(60002, {"st": "down", "hp": 0, "left": 12.0})]})
	_folk._process(60.0)
	var n: Survivor = _folk.all[60001]
	t.check(Vector2(n.position.x - 9.0, n.position.z - 9.0).length() < 0.01 and n.post == 5, "he is where the server has him: %s" % n.position)
	t.equal([_folk.all[60002].state, _folk.wounded().size()], ["down", 1], "the wounded one lies")
	_base._net.closed.emit("net.offline")
	t.equal([_folk.all.size(), _folk.squads.stats()], [0, {}], "without a link nobody stays")
	_base._tell(_welcome(_four()))
	t.equal(_folk.squads.of(SEC).size(), 4, "they are back with the link")
	return true


## The people of a squad stand on the ground of this page, at their post.
func test_they_stand_at_their_posts() -> bool:
	await _start()
	_base._tell(_welcome(range(60000, 60004).map(func(id: int) -> Dictionary: return _person(id, {"p": [2.0 * (id % 4) - 3.0, 1.4, -4]}))))
	_base._run(0.5)
	for n in _folk.squads.of(SEC):
		t.check(absf(n.position.y) < 0.01 and absf(n.position.x - (2.0 * (n.id % 4) - 3.0)) < 0.01, "%s stands on the ground at his post: %s" % [n.name, n.position])
		t.check(n.actor.position.distance_to(n.position) < 0.01, "and so does his body")
	return true


func test_each_strongpoint_has_a_crate() -> bool:
	var sectors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../data/sectors.json"))
	for s: Dictionary in sectors.sectors:
		var p: Squads.Point = Squads.points.get(s.id)
		t.check(p != null and p.crate.distance_to(Vector3(s.sp.p[0], s.sp.p[1], s.sp.p[2])) < 7.0, "%s: the crate is at the strongpoint" % s.id)
	return true


func test_the_map_shows_how_many_live() -> bool:
	const Ground := preload("res://tests/front_ground.gd")
	var s := Ground.open()
	var words := func() -> Array: return FrontCard.content(s, s.row(SEC), Vector2.ZERO).map(func(r: Array) -> String: return r[0])
	t.check(not words.call().any(func(w: String) -> bool: return "Squad" in w), "a server without squads")
	s.take({"t": "sector", "row": [SEC, "free", 0, 60, 0, "", 0, -1, 3, 0]})
	t.check("Squad: 3" in words.call(), "three people: %s" % [words.call()])
	s.take({"t": "sector", "row": [SEC, "assault", 40, 60, 0, "", 0, -1, 2, 1]})
	t.check("Squad: 2, wounded: 1" in words.call(), "one of them is wounded: %s" % [words.call()])
	s.take({"t": "sector", "row": [SEC, "held", 40, 0, 0, "", 0, -1, 0, 0]})
	t.check(not words.call().any(func(w: String) -> bool: return "Squad" in w), "nobody of us is in a held sector")
	s.free()
	return true


func _zombie(id: int, at: Vector3, more := {}) -> Zombie:
	var z := Zombie.new({"id": id, "k": 0, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0, "hp": 100, "max": 100, "lost": 0, "how": 0, "own": 2})
	z.draw = at
	z.mode = more.get("mode", ZombieKinds.Mode.WALK)
	_base._zombies.all[id] = z
	return z


func _wall(at: Vector3, size: Vector3, layer := Site.LAYER_WORLD) -> StaticBody3D:
	var out := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	out.add_child(shape)
	out.collision_layer = layer
	out.position = at
	_base._world.add_child(out)
	return out


## The reports of `seconds`: [{person -> zombies}].
func _reports(seconds: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_base._net.sent.clear()
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		_folk.squads.step(FRAME)
		t.check(_folk.squads.watch.rays <= FolkWatch.RAYS, "at most 6 rays in a frame")
		await (t as SceneTree).physics_frame
	for ev: Dictionary in _base._net.sent:
		if ev.t == "fsee":
			t.equal(ev.s, SEC, "the sector")
			var row := {}
			for pair: Array in ev.l:
				row[int(pair[0])] = pair[1]
			out.append(row)
	return out


func test_the_watcher_tells_what_each_person_sees() -> bool:
	await _start()
	_base._tell(_welcome(_four()))
	_base._world.player.position = Vector3(0, 0, 30)
	_base._net.alive = true
	_base._run(0.1)
	for id in range(1, 9):
		_zombie(id, Vector3(id - 4.0, 0, -20.0 - 2.0 * id))
	_zombie(20, Vector3(0, 0, -8), {"mode": ZombieKinds.Mode.HIDDEN})
	_zombie(21, Vector3(0, 0, -70))
	t.equal((await _reports(0.3)).size(), 0, "nobody asked: no report")
	_base._tell({"t": "fwatch", "sec": SEC, "on": true})
	var list := await _reports(1.7)
	t.check(list.size() in [3, 4], "two in a second: %d in 1.7 s" % list.size())
	t.equal(list[0], {60000: [1, 2, 3, 4, 5, 6], 60001: [1, 2, 3, 4, 5, 6], 60002: [1, 2, 3, 4, 5, 6], 60003: [1, 2, 3, 4, 5, 6]}, "the 6 nearest ones, not those who sleep")
	t.check(JSON.stringify({"t": "fsee", "s": SEC, "l": [[60000, [60001, 60002, 60003, 60004, 60005, 60006]], [60000, [60001, 60002, 60003, 60004, 60005, 60006]], [60000, [60001, 60002]]]}).length() < 200, "short")
	# a house between them, and a vehicle
	for layer: int in [Site.LAYER_WORLD, Site.LAYER_DOORS, Chassis.LAYER]:
		var house := _wall(Vector3(0, 3, -12), Vector3(60, 6, 1), layer)
		await (t as SceneTree).physics_frame
		_folk.squads.watch.looks[SEC].next = 0
		list = await _reports(0.4)
		t.equal(list[-1], {}, "nobody sees through it (layer %d), and the page says so" % layer)
		house.free()
	await (t as SceneTree).physics_frame
	# a wounded person looks at nothing
	_base._tell({"t": "folk", "list": [_person(60002, {"st": "down", "hp": 0, "left": 30.0})]})
	_folk.squads.watch.looks[SEC].next = 0
	t.check(not (await _reports(0.4))[-1].has(60002), "a wounded person does not count")
	_base._tell({"t": "fwatch", "sec": SEC, "on": false})
	t.equal((await _reports(0.7)).size(), 0, "another page looks now")
	_base._zombies.all.clear()
	return true


func test_no_round_goes_through_a_player() -> bool:
	await _start()
	_base._tell(_welcome([_person(60000, {"p": [0, 0, 0]}), _person(60001, {"p": [6, 0, 0]})]))
	_base._run(0.1)
	_zombie(1, Vector3(0, 0, -30))
	_base._tell({"t": "fwatch", "sec": SEC, "on": true})
	var player: Player = _base._world.player
	for row: Array in [[Vector3(0.0, 0, -10), {60001: [1]}], [Vector3(0.55, 0, -10), {60001: [1]}], [Vector3(0.75, 0, -10), {60000: [1], 60001: [1]}], [Vector3(0, 0, -27), {60000: [1], 60001: [1]}]]:
		player.position = row[0]
		_folk.squads.watch.looks[SEC].next = 0
		t.equal((await _reports(0.3))[-1], row[1], "a player at %s" % row[0])
	# he walks through the line for a minute: a streak never passes his head
	var heads := 0
	for i in 600:
		player.position = Vector3(sin(i * 0.1) * 2.0, 0, -8.0)
		_folk._tracers.clear()
		_base._tell({"t": "fshot", "f": 60000, "z": 1, "hit": 0 if i % 3 else 1})
		for line: Array in _folk._tracers:
			var near := Geometry3D.get_closest_point_to_segment(player.position + Vector3(0, 1.65, 0), line[0], line[1])
			heads += int(near.distance_to(player.position + Vector3(0, 1.65, 0)) < 0.5)
	t.equal(heads, 0, "no streak within 0.5 m of his head")
	player.position = Vector3(0, 0, 30)
	_base._zombies.all.clear()
	return true


## The dead lose a hidden person and go to the wall.
func test_the_dead_see_a_hidden_person_low() -> bool:
	await _start()
	_base._tell(_welcome([_person(60000, {"pose": [1, 0]})]))
	_base._run(0.1)
	t.equal(_folk.prey(60000).eye, 0.6, "hidden")
	_base._tell({"t": "fpose", "l": [[60000, 0, 0]]})
	_base._run(0.1)
	t.equal(_folk.prey(60000).eye, 1.3, "up")
	return true


## The body follows the pose of the server: at once for a late page, else on the way; a shot that is here brings him up.
func test_the_body_follows_the_pose() -> bool:
	await _start()
	_base._tell(_welcome([_person(60001, {"pose": [1, 1], "st": "shoot", "p": [0, 0, 0]}), _person(60002, {"p": [2, 0, 0], "st": "shoot"})]))
	var n: Survivor = _folk.all[60001]
	var other: Survivor = _folk.all[60002]
	_base._run(0.1)
	for i in 200:                      # the clips come in the pauses of the frames
		if CoverClips.ready(n.actor.body):
			break
		await (t as SceneTree).process_frame
	_base._tell(_welcome([_person(60001, {"pose": [1, 1], "st": "shoot", "p": [0, 0, 0]}), _person(60002, {"p": [2, 0, 0], "st": "shoot"})]))
	n = _folk.all[60001]
	other = _folk.all[60002]
	_base._run(0.05)
	t.equal([n.actor._cover, n.actor._base_key], [1.0, "CoverIdle_lower"], "a late page finds him hidden, without the way down")
	_zombie(1, Vector3(0, 0, -20))
	_base._run(1.0)
	_base._tell({"t": "fpose", "l": [[60001, 0, 1]]})
	_base._tell({"t": "fshot", "f": 60001, "z": 1, "hit": 1})
	_base._run(0.25)
	t.check(n.actor.bone_world("head").origin.y > 1.4, "his shot brings him up at once: %.2f" % n.actor.bone_world("head").origin.y)
	# he loads when he goes down with less than half of his rounds
	for i in 16:
		_base._tell({"t": "fshot", "f": 60001, "z": 1, "hit": 0})
	_base._tell({"t": "fpose", "l": [[60001, 1, 1]]})
	t.equal(n.actor._shot.title, "reload", "and loads behind the wall")
	_base._run(0.6)
	t.equal(n.actor._cover, 1.0, "down in 0.4 s")
	# without rounds the squad has pistols
	_base._tell({"t": "folk", "list": [_person(60002, {"w": 0, "p": [2, 0, 0], "st": "shoot"})]})
	_base._run(0.1)
	t.equal(other.actor.gun, "pm", "the pistol is in his hand")
	# back to the second row: bent, with the gun low
	_base._tell({"t": "folk", "list": [_person(60001, {"pose": [0, 5], "st": "walk", "p": [0, 0, 0]})]})
	for i in 30:
		_base._tell({"t": "fmove", "f": [[60001, 0.0, 0.0, 0.34 * i, 0.0]]})
		_base._run(0.1)
	t.equal(n.actor._base_key, "CoverRun_lower", "he runs bent")
	# after a quiet time the gun hangs on the back, and he looks at who comes near
	_base._tell({"t": "folk", "list": [_person(60001, {"pose": [0, 1], "p": [0, 0, 10.2]})]})
	n._fight_at = Survivor.FIGHT
	_base._run(1.0)
	t.check(n.actor._slung and n.actor._base_key == "Idle", "in quiet times his gun hangs on the back: %s" % n.actor._base_key)
	_base._zombies.all.clear()
	return true


## The sacks and the walls of a squad without the module `works`.
class Walls extends Node:
	class Piece:
		var id := 7
		var own := 2
		var health := 200.0
		var sacks := 24
		var rows := 5
		var place := Vector3.ZERO
		var body: Node = null
	var walls := WorksLayout.WALLS
	var pieces := {7: Piece.new()}
	var models: Sacks

	func sacks() -> Sacks:
		return models

	func near(_at: Vector3, _r: float) -> Array:
		return pieces.values()

	func piece_at(_at: Vector3) -> int:
		return 0

	func kind_of(_p: Object) -> Dictionary:
		return walls.kinds[0]


func test_a_worker_carries_builds_and_drops() -> bool:
	await _start()
	var walls := Walls.new()
	walls.models = await Sacks.open(t as SceneTree)
	_base._world.modules[&"works"] = walls
	var point := Squads.points[SEC]
	_base._world.player.position = point.crate + Vector3(0, 0, 8)
	_base._world.player.camera.global_position = point.crate + Vector3(0, 2, 8)
	var at := [point.crate.x, 0, point.crate.z]
	# a page that comes now: he has the sack already
	_base._tell(_welcome([_person(60003, {"pose": [3, 3], "p": at}), _person(60001, {"p": at})]))
	for i in 60:
		_base._run(0.05)
		await (t as SceneTree).process_frame
	var store: SquadStore = _folk.squads.stores[SEC]
	var n: Survivor = _folk.all[60003]
	t.equal(store.hands.size(), 1, "a late page sees the sack in his hands")
	t.check(store.hands[0].origin.distance_to(n.position + Vector3(0, 0.86, 0)) < 0.5, "it is between his hands: %s" % (store.hands[0].origin - n.position))
	t.equal(store._sacks.multimesh.instance_count, 13, "12 lie on the cart")
	# he puts it down: gone at the moment when the server adds it
	_base._audio.played.clear()
	_base._tell({"t": "fpose", "l": [[60003, 4, 3]]})
	_base._run(1.0)
	t.equal([store.hands.size(), n.high], [1, 2], "still in his hands, it goes on top")
	_base._run(0.25)
	t.equal([store.hands.size(), store.fallen()], [0, 0], "the wall has it")
	t.check("land" in _base._audio.played, "a sound: %s" % [_base._audio.played])
	# in danger he lets the next one fall
	_base._tell({"t": "fpose", "l": [[60003, 0, 3]]})
	_base._run(0.5)
	_base._tell({"t": "fpose", "l": [[60003, 3, 3]]})
	_base._run(1.5)
	_base._tell({"t": "fpose", "l": [[60003, 0, 3]]})
	_base._run(0.3)
	t.equal([store.hands.size(), store.fallen(), n.actor._base_key.begins_with("Sack")], [0, 1, false], "the sack lies on the ground, his gun is in the hands after 0.3 s")
	store._fallen[0][1] = 0
	_base._run(0.1)
	t.equal(store.fallen(), 0, "after 30 s it is gone")
	# a car stands on his way
	var car := _wall(n.position + Vector3(1.5, 0.7, 0), Vector3(1.0, 1.4, 4.0), Chassis.LAYER)
	await (t as SceneTree).physics_frame
	_base._net.sent.clear()
	for i in 20:
		_base._tell({"t": "fmove", "f": [[60003, at[0] + 0.16 * i, 0, at[2], 0]]})
		_base._run(0.1)
		if _base._net.sent.is_empty():
			t.check(n.position.x < car.position.x - 0.7, "he stands before it")
	t.equal(_base._net.sent.filter(func(e: Dictionary) -> bool: return e.t == "fstuck"), [{"t": "fstuck", "f": 60003}] as Array[Dictionary], "the server hears once that he cannot go on")
	car.free()
	_base._net.closed.emit("net.offline")
	t.equal(_folk.squads.stores.size(), 0, "without a link the cart goes")
	_base._world.modules.erase(&"works")
	walls.free()
	_base._world.player.position = Vector3(0, 0, 30)
	return true


## The sign over a wounded person tells how long he has, also on a page that came later.
func test_the_sign_has_the_time_that_is_left() -> bool:
	await _start()
	_base._world.player.position = Vector3(0, 0, 10)
	_base._net.alive = true
	_base._tell(_welcome([_person(60001, {"st": "down", "hp": 0, "left": 23.4})]))
	var began := Time.get_ticks_msec()
	_base._run(0.1)
	var mark: Array = _base._people._marks()[0]
	t.check(absf(mark[3] - 23.4) < 0.5, "a late page: %.1f s" % mark[3])
	while Time.get_ticks_msec() - began < 1200:
		await (t as SceneTree).process_frame
	mark = _base._people._marks()[0]
	t.check(absf(mark[3] - 23.4 + (Time.get_ticks_msec() - began) / 1000.0) < 0.1, "it runs with the clock and not with the frames: %.1f s" % mark[3])
	_base._tell({"t": "folk", "list": [_person(60001, {"hp": 80})]})
	t.equal([_folk.wounded().size(), _folk.all[60001].left()], [0, 0.0], "somebody lifted him")
	return true


# ---------------------------------------------------------------- words and orders

## All lines of the server in three languages, short, and without a place that stays empty.
func test_every_line_has_three_languages() -> bool:
	var was := I18n.language
	var seen := 0
	for rule: Dictionary in Barks.data.rules:
		for i in rule.t.size():
			for l: String in ["en", "lv", "ru"]:
				I18n.language = l
				var words := Barks.text({"k": "%s.%d" % [rule.k, i], "a": {"n": 6, "s": "left", "w": "Marta", "p": SEC}}, func(id: String) -> String: return "[%s]" % id)
				seen += 1
				if words.is_empty() or "{" in words or String(rule.t[i][l]).length() > 60:
					t.check(false, "%s.%d %s: %s" % [rule.k, i, l, words])
				if not Barks.data.events.has(rule.e):
					t.check(false, "no event %s" % rule.e)
	t.check(seen >= 600, "all lines: %d" % seen)
	I18n.language = "en"
	t.equal(Barks.text({"k": "seen.1.0", "a": {"n": 6, "s": "left", "w": "", "p": ""}}, str), "6 of them, from the left!", "the values")
	t.equal(Barks.text({"k": "news.9.0", "a": {}}, str), "", "a line of a newer server says nothing")
	t.equal([Barks.voice({"k": "seen.1.0"}), Barks.voice({"k": "falls.1.0"}), Barks.voice({"k": "thanks.1.0"}), Barks.voice({"k": "load.1.0"})], ["call_shout", "call_pain", "call_relief", ""], "the shouts")
	I18n.language = was
	return true


func test_a_line_is_over_the_head_and_the_radio_on_the_map() -> bool:
	await _start()
	I18n.language = "en"
	_base._tell(_welcome([_person(60000, {"p": [0, 0, 0]}), _person(60001, {"p": [60, 0, 0]})]))
	var camera: Camera3D = _base._world.player.camera
	_base._world.player.position = Vector3(0, 0, 6)
	_base._run(0.2)
	var hud: Object = _base._hud
	hud.lines.clear()
	_base._audio.played.clear()
	_base._tell({"t": "bark", "f": 60000, "k": "seen.1.0", "a": {"n": 6, "s": "left", "w": "", "p": ""}, "radio": false})
	_base._tell({"t": "bark", "f": 60001, "k": "seen.1.1", "a": {"n": 6, "s": "left", "w": "", "p": ""}, "radio": false})
	_base._run(0.05)
	var tag: SquadTags.Tag = _folk.squads._tags.all[60000]
	t.check(tag.visible and tag.text == "6 of them, from the left!", "the line over his head: %s" % tag.text)
	t.equal(hud.lines, [["Jānis:", "6 of them, from the left!"]], "in the feed once: nobody hears the other one 60 m away")
	t.check(_base._audio.played.any(func(s: String) -> bool: return s.begins_with("call_shout")), "he shouts it")
	# the tab was hidden for a while
	_folk.squads._lines[60000].from -= 9000
	_folk.squads._lines[60000].until -= 9000
	_base._run(0.05)
	t.equal(tag.text, "Jānis", "an old line is gone, his name stays")
	# the radio: heard everywhere, its place is on the map
	_base._tell({"t": "bark", "k": "r_weak.1.0", "a": {"n": 1, "s": "", "w": "", "p": SEC}, "radio": true})
	t.equal(_folk.map_marks().map(func(m: Dictionary) -> Array: return [m.kind, m.name]), [["sos", SEC]], "on the map")
	t.check(_base._people.page._say_for > 5.0, "the page shows its words")
	_folk.squads.calls[SEC] = 0
	t.equal(_folk.map_marks(), [], "20 s")
	t.check(camera != null, "")
	return true


## What the player looks at decides the order; the hint names it before; the key sends it, and all pages hear who gave it.
func test_each_order_comes_from_the_view() -> bool:
	await _start()
	I18n.language = "en"
	var walls := Walls.new()
	walls.models = await Sacks.open(t as SceneTree)
	_base._world.modules[&"works"] = walls
	var point := Squads.points[SEC]
	var player: Player = _base._world.player
	player.active = true
	player.world = _base._world
	player.site = _base._world.site
	_base._net.alive = true
	# flat ground at the strongpoint, the crate is at z = 0 and the front at −z
	var ground := _wall(Vector3(point.crate.x, -0.5, point.crate.z), Vector3(200, 1, 200))
	var place := func(x: float, y: float, z: float) -> Vector3: return Vector3(point.crate.x, 0, point.crate.z) + Basis(Vector3.UP, point.yaw) * Vector3(x, y, z)
	var people := func(post: int, z: float) -> Array: return [_person(60000, {"p": [place.call(0, 0, z).x, 0, place.call(0, 0, z).z], "pose": [0, post]})]
	player.position = place.call(0, 0, -1)
	_base._tell(_welcome(people.call(0, -7.0)))
	for i in 20:
		_base._run(0.05)
		await (t as SceneTree).process_frame
	t.check(_folk.squads.stores.has(SEC), "the squad is there")
	var orders: SquadOrders = _folk.squads.orders
	var camera: Camera3D = player.camera
	var look := func(at: Vector3) -> Dictionary:
		camera.global_position = player.position + Vector3(0, 1.6, 0)
		camera.look_at(at)
		return orders.look()
	await (t as SceneTree).physics_frame
	t.equal(look.call(place.call(0.0, 0.0, 6.0)).get("k"), "back", "the way behind him")
	t.equal(look.call(place.call(0.5, 0.0, -8.0)).get("k"), "watch", "the front, and all are there")
	t.equal(look.call(place.call(0.0, 6.0, -60.0)).get("k"), "watch", "far away")
	# a piece of the front without half of its sacks
	var torn := _wall(place.call(0, 0.5, -8.6), Vector3(2, 1, 0.4))
	torn.set_meta("work", 7)
	await (t as SceneTree).physics_frame
	t.equal(look.call(place.call(0.0, 0.5, -8.6)), {"s": SEC, "k": "repair", "b": 7}, "a torn piece")
	walls.pieces[7].health = 240.0
	t.equal(look.call(place.call(0.0, 0.5, -8.6)).get("k"), "watch", "a whole one")
	# they are behind the second row
	_base._tell({"t": "fpose", "l": [[60000, 0, 4]]})
	walls.pieces[7].health = 60.0
	t.equal(look.call(place.call(0.0, 0.5, -8.6)).get("k"), "front", "from behind: back to the front, also when it is torn")
	# the zombie on the view goes before all
	_zombie(9, place.call(0.0, 0.0, -20.0))
	_base._zombies.set_meta("hit", {"id": 9, "dist": 19.0})
	t.equal(look.call(place.call(0.0, 1.0, -20.0)), {"s": SEC, "k": "shoot", "z": 9, "name": "Walker"}, "a zombie")
	# the hint, then the key
	_base._hud.offers.clear()
	_base._net.sent.clear()
	orders._next = 0
	orders.step()
	t.equal(_base._hud.offers, [[&"squad_order", "All on: Walker"]], "the hint names it before")
	orders.press()
	orders.press()
	t.equal(_base._net.sent, [{"t": "forder", "s": SEC, "k": "shoot", "z": 9}] as Array[Dictionary], "one order in 5 s")
	# two players: the newer one counts, and all see whose it is
	_base._hud.lines.clear()
	_base._tell({"t": "forder", "s": SEC, "by": 1, "k": "shoot", "z": 9})
	t.check(orders.marked().distance_to(place.call(0.0, 2.0, -20.0)) < 0.4, "a mark over the target")
	_base._tell({"t": "forder", "s": SEC, "by": 5, "k": "back"})
	t.equal(orders.runs[SEC].k, "back", "the later one counts")
	t.equal(_base._hud.lines, [["me", &"aim", "All on: Walker"], ["#5", &"down", "Fall back"]], "both see the name of the other")
	orders.mark_until = 0
	t.equal(orders.marked(), Vector3.INF, "the mark goes after 1 s")
	# The hint at the crosshair and the order on the other page use the same local name.
	_base._zombies.all[9].specialist = "chainsawhead"
	t.equal(look.call(place.call(0.0, 1.0, -20.0)).name, "Chainsaw head", "the specialist in the sights")
	_base._tell({"t": "forder", "s": SEC, "by": 1, "k": "shoot", "z": 9})
	t.equal(_base._hud.lines.back(), ["me", &"aim", "All on: Chainsaw head"], "the specialist named by a squad")
	# too far, wounded, dead
	player.position = place.call(0, 0, 40)
	t.equal(look.call(place.call(0, 0, 0)), {}, "from 40 m nobody hears him")
	player.position = place.call(0, 0, -1)
	_base._tell({"t": "folk", "list": [_person(60000, {"st": "down", "hp": 0, "left": 20.0, "p": [player.position.x, 0, player.position.z]})]})
	t.equal(look.call(place.call(0, 0, 6)), {}, "nobody stands who could do it")
	for key: String in SquadOrders.ICONS:
		t.check(Glyphs.has(SquadOrders.ICONS[key]) and I18n.has("squad.order." + key), "%s has a pictogram and words" % key)
	_base._zombies.remove_meta("hit")
	_base._zombies.all.clear()
	# the crate
	_base._tell(_welcome(people.call(0, -7.0)))
	_base._run(0.1)
	_base._tell({"t": "fammo", "s": SEC, "n": 900})
	player.position = point.at(0, -1)
	camera.global_position = player.position + Vector3(0, 1.6, 0)
	var box := point.at(SquadStore.CRATE.x, SquadStore.CRATE.z) + Vector3(0, 0.3, 0)
	var u: Dictionary = _folk.usable(camera.global_position, box)
	t.check("900 / 1,500" in u.get("text", "") and not u.dead, "the rounds and the price: %s" % u.get("text"))
	_base._net.sent.clear()
	u.use.call()
	t.equal(_base._net.sent, [{"t": "fammo", "s": SEC}] as Array[Dictionary], "he buys")
	_base._tell({"t": "fammo", "s": SEC, "n": 1500})
	u = _folk.usable(camera.global_position, box)
	t.check(u.dead and "full" in u.text, "a full crate takes nothing: %s" % u.text)
	t.equal(_folk.usable(camera.global_position, camera.global_position + Vector3.UP), {}, "he has to look at it")
	for n: Node in [ground, torn]:
		n.free()
	_base._net.closed.emit("net.offline")
	_base._world.modules.erase(&"works")
	walls.free()
	player.position = Vector3(0, 0, 30)
	return true


func test_the_guards_look_to_the_front() -> bool:
	await _start()
	var walls := Walls.new()
	walls.models = await Sacks.open(t as SceneTree)
	_base._world.modules[&"works"] = walls
	var point := Squads.points[SEC]
	var list := range(60000, 60004).map(func(id: int) -> Dictionary:
		var at := point.at(id % 4 * 1.5 - 2.0, -7.0)
		return _person(id, {"p": [at.x, 0, at.z], "yaw": point.yaw + PI}))      # the last target was behind them
	_base._world.player.position = point.at(0, 3)
	_base._tell(_welcome(list))
	var squads: Squads = _folk.squads
	var people := squads.of(SEC)
	_base._zombies.all.clear()
	_base._run(0.6)
	for n in people:
		n._fight_at = Survivor.FIGHT
	_base._run(1.0)
	t.check(people.all(func(n: Survivor) -> bool: return absf(wrapf(n._yaw - point.yaw, -PI, PI)) < 0.05), "all look to the front")
	t.equal(people.map(func(n: Survivor) -> bool: return n._st.calm), [false, true, true, true], "one has his gun ready")
	# a player tells the riflemen to watch another side
	_base._tell({"t": "forder", "s": SEC, "by": 1, "k": "watch"})
	_base._tell({"t": "fmove", "f": [[60001, people[1].goal.x, 0.0, people[1].goal.z, point.yaw + 1.2]]})
	_base._run(1.0)
	t.check(absf(wrapf(people[1]._yaw - point.yaw - 1.2, -PI, PI)) < 0.05, "he looks where the player told him to")
	t.check(absf(wrapf(people[0]._yaw - point.yaw, -PI, PI)) < 0.05, "the gunner stays at the front")
	squads.orders.clear()
	# a raid is announced, from behind
	var from := point.at(0, 60)
	_base._tell({"t": "raid", "id": 4, "p": [from.x, from.y, from.z], "left": 20.0})
	_base._run(1.0)
	for n in people:
		var way := from - n.position
		t.check(absf(wrapf(n._yaw - atan2(-way.x, -way.z), -PI, PI)) < 0.05 and not n._st.calm, "%s turns to the raid with his gun" % n.name)
	_base._net.closed.emit("net.offline")
	_base._world.modules.erase(&"works")
	walls.free()
	_base._world.player.position = Vector3(0, 0, 30)
	return true


func test_no_words_lie_over_other_words() -> bool:
	await _start()
	var camera: Camera3D = _base._world.player.camera
	_base._tell(_welcome([_person(60000, {"p": [0, 0, 0]}), _person(60001, {"p": [0.2, 0, 0]}), _person(60002, {"p": [3, 0, -8]})]))
	camera.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 6))
	_base._run(0.3)
	var squads: Squads = _folk.squads
	for n in squads.of(SEC):
		squads.tag(n, camera.global_position)
	squads.part_tags(camera)
	t.equal([60000, 60001, 60002].map(func(id: int) -> bool: return squads._tags.all[id].visible), [true, false, true], "the name behind another name gives way")
	t.check(squads._tags.all[60002].modulate.a < squads._tags.all[60000].modulate.a and squads._tags.all[60002].modulate.a > 0.0, "beyond 12 m a name fades")
	_base._net.closed.emit("net.offline")
	return true


func test_a_wall_hides_a_name() -> bool:
	await _start()
	var camera: Camera3D = _base._world.player.camera
	_base._world.player.position = Vector3(0, 0, 6)
	camera.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 6))
	_base._tell(_welcome([_person(60000, {"p": [0, 0, 0]})]))
	_base._run(0.3)
	var tag: SquadTags.Tag = _folk.squads._tags.all[60000]
	t.check(tag.visible, "his name shows")
	var wall := StaticBody3D.new()
	wall.collision_layer = Site.LAYER_WORLD
	wall.position = Vector3(0, 1.5, 3)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4, 4, 0.2)
	wall.add_child(shape)
	_base._world.add_child(wall)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	tag.next = 0
	_base._run(0.02)
	t.check(not tag.visible, "not through a wall")
	wall.free()
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	tag.next = 0
	_base._run(0.02)
	t.check(tag.visible, "it is back")
	_base._net.closed.emit("net.offline")
	return true


## The record of a person (#159): the card, the badge, the news of a new rank.
func test_the_record_of_a_person() -> bool:
	await _start()
	I18n.language = "en"
	t.equal([0, 2, 3, 7, 8, 15, 29, 30, 99].map(Squads.rank), [0, 0, 1, 1, 2, 3, 3, 4, 4], "the ranks")
	_base._world.player.position = Vector3(0, 0, 2)
	_base._tell(_welcome([_person(60000, {"p": [0, 0, 0], "battles": 7, "saves": 1})]))
	_base._run(0.2)
	var n: Survivor = _folk.all[60000]
	var from := Vector3(0, 1.6, 2)
	var u: Dictionary = _folk.usable(from, n.actor.bone_world("spine_03").origin)
	t.equal(u.text, "Jānis, Gunner, Fighter, 7 battles, saved 1 time", "his card")
	_base._hud.lines.clear()
	_base._tell({"t": "folk", "list": [_person(60000, {"p": [0, 0, 0], "battles": 8, "saves": 1})]})
	t.equal(_base._hud.lines, [["Jānis", &"rank2", "Guard"]], "a new rank is news")
	_base._tell({"t": "folk", "list": [_person(60000, {"p": [0, 0, 0], "battles": 9, "saves": 1})]})
	t.equal(_base._hud.lines.size(), 1, "one more battle is none")
	# the next one with another number has his own record
	_base._tell({"t": "fgone", "f": 60000, "why": "dead"})
	_base._tell({"t": "folk", "list": [_person(60004, {"p": [0, 0, 0]})]})
	_base._run(0.2)
	t.equal(_folk.squads.card(_folk.all[60004])[1], "Jānis, Gunner", "no history")
	_base._world.player.position = Vector3(0, 0, 30)
	return true


## A head at the eye needs large letters: they come from a few sizes, because each new size keeps an atlas of many MB for ever.
func test_a_name_at_the_eye_takes_no_new_letters() -> bool:
	var sizes := {}
	for i in 3000:
		var wanted := 6.0 + 0.2 * i
		var size := SquadTags.size_for(wanted)
		sizes[size] = true
		t.check(size >= wanted or size == SquadTags.SIZES[-1], "letters for %.1f px are not blurred without need: %d" % [wanted, size])
	t.check(sizes.size() <= 5, "%d sizes from 6 to 606 px" % sizes.size())
	return true


func test_end() -> bool:
	if _base:
		_folk.clear()
		_base._world.free()
	return true
