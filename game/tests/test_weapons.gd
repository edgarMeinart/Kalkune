extends RefCounted
## The guns against the numbers of the old game (tests/data/weapons.json, made by tools/weapon_cases.mjs), then played in the
## site: each gun fires and reloads, a rocket and a charge explode, a grenade flies.

## [shot, pellet, its way along (0.6, 0, −0.8)] of the cone of the TOZ-34: `the_pattern_is_that_of_the_page` of the server has the same numbers.
const PATTERN := [[7, 0, Vector3(0.60486, 0.00554, -0.79631)], [7, 5, Vector3(0.61311, 0.01041, -0.78993)], [123456, 8, Vector3(0.60241, 0.02431, -0.79782)]]

var t: Object
var _cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/weapons.json"))
var _world: World
var _guns: Combat


func _near(a: float, b: float, slack: float, label: String) -> void:
	t.check(absf(a - b) <= slack, "%s: expected %s, got %s" % [label, b, a])


func _rolls(list: Array) -> Callable:
	var at := [0]
	return func() -> float:
		at[0] += 1
		return list[at[0] - 1]


func _ints(a: Array) -> Array:
	return a.map(func(x: float) -> int: return int(x))


func _v(a: Array, at := 0) -> Vector3:
	return Vector3(a[at], a[at + 1], a[at + 2])


func test_modules_give_the_numbers_of_the_old_game() -> bool:
	var wrong: Array[String] = []
	for c: Dictionary in _cases.guns:
		var e := Arsenal.effective(int(c.w), _ints(c.m))
		for key: String in ["dmg", "range", "reload", "mag", "cd", "hip", "ads", "heat", "ads_time", "fov", "move", "keep", "v0", "flash"]:
			if absf(float(e.get(key)) - float(c[key])) > 1e-6:
				wrong.append("%s %s %s: %s, not %s" % [c.w, c.m, key, e.get(key), c[key]])
		for key: String in ["quiet", "pierce", "tracer", "bipod"]:
			if e.get(key) != c[key]:
				wrong.append("%s %s %s" % [c.w, c.m, key])
		if absf(e.angle - float(c.get("angle", 0))) > 1e-9 or e.kick.distance_to(_v(c.kick)) > 1e-6 or e.scope.get("id", "") != c.scope:
			wrong.append("%s %s angle, kick or scope" % [c.w, c.m])
	t.equal(wrong, [] as Array[String], "%d builds" % _cases.guns.size())
	return true


func test_kits_are_checked_as_on_the_server() -> bool:
	var known: int = _cases.options.size()        # the old game has no flamethrower
	for w in known:
		for s in 7:
			t.equal(Array(Arsenal.options(w, s)), _ints(_cases.options[w][s]), "options of gun %d, slot %d" % [w, s])
	t.equal(Arsenal.free_guns(), int(_cases.free), "free guns")
	for c: Dictionary in _cases.kits:
		var out := Arsenal.sanitize(c.kit, int(c.own))
		t.equal([out.k, out.m.slice(0, known)], [_ints(c.out.k), c.out.m.map(_ints)], "kit %s of the owner of %d" % [c.kit, c.own])
	for c: Dictionary in _cases.effects:
		t.equal(Arsenal.effects(int(c.w), int(c.s), int(c.v)).map(func(e: Array) -> bool: return e[2]), c.good, "effects of %s %s %s" % [c.w, c.s, c.v])
	return true


func test_bullets_fly_as_in_the_old_game() -> bool:
	for c: Dictionary in _cases.flights:
		var e := Arsenal.effective(int(c.w), Arsenal.default_mods(int(c.w)))
		var b := Ballistics.Body.new()
		b.v = Vector3(cos(0.1), sin(0.1), 0) * e.v0
		for i in range(1, 76):
			Ballistics.step_bullet(b, e.k, 1.0 / 60.0)
			if i % 15 == 0:
				var want: Array = c.at[i / 15 - 1]
				t.check(b.p.distance_to(_v(want)) < 0.05 and b.v.distance_to(_v(want, 3)) < 0.05, "gun %d after %.2f s: %s, not %s" % [c.w, i / 60.0, b.p, want])
	return true


func test_ricochets_and_glances() -> bool:
	for c: Dictionary in _cases.ricochets:
		var out := Ballistics.ricochet(_v(c.d), Vector3.UP, c.surface, _rolls(c.rolls))
		_near(out.get("keep", 0.0), c.keep, 1e-5, "%s at %s" % [c.surface, c.d])
		if out:
			t.check(out.way.distance_to(_v(c.way)) < 1e-5, "the way off %s" % c.surface)
	for c: Dictionary in _cases.glances:
		var way := Ballistics.rocket_glance(_v(c.d), Vector3.UP, _rolls(c.rolls))
		t.equal(way != Vector3.ZERO, c.ok, "glance at %s" % [c.d])
		if c.ok:
			t.check(way.distance_to(_v(c.way)) < 1e-5, "the way of a glance")
	return true


func test_rocket_path() -> bool:
	for c: Dictionary in _cases.rocket:
		t.equal(Ballistics.rocket_stage(Ballistics.ROCKET, c.t), int(c.stage), "stage at %s" % c.t)
		_near(Ballistics.rocket_dist(Ballistics.ROCKET, c.t), c.dist, 1e-6, "way at %s" % c.t)
		_near(Ballistics.rocket_speed(Ballistics.ROCKET, c.t), c.speed, 1e-6, "speed at %s" % c.t)
		_near(Ballistics.rocket_time(Ballistics.ROCKET, c.dist), c.back, 1e-6, "time of %s m" % c.dist)
	return true


func test_grenades_bounce_as_in_the_old_game() -> bool:
	for c: Dictionary in _cases.grenades:
		var reach := func(o: Vector3, d: Vector3, length: float) -> Dictionary:
			var down := o.y / -d.y if d.y < 0.0 else INF
			var wall := (10.0 - o.x) / d.x if d.x > 0.0 else INF
			var dist := minf(down, wall)
			return {} if dist > length else {"position": o + d * dist, "surface": c.surface, "normal": Vector3.UP if down < wall else Vector3.LEFT}
		var b := Ballistics.Body.new()
		b.p = Vector3(0, 1.7, 0)
		b.v = _v(c.v)
		b.r = 0.028
		b.hard = 0.36
		var bounces := 0
		for i in range(1, 457):
			bounces += int(not Ballistics.step_grenade(b, 1.0 / 120.0, reach).is_empty())
			if i % 114 == 0:
				t.check(b.p.distance_to(_v(c.at[i / 114 - 1])) < 0.05, "%s %s after %.2f s: %s, not %s" % [c.surface, c.v, i / 120.0, b.p, c.at[i / 114 - 1]])
		t.equal(b.rest, c.rest, "rest on %s" % c.surface)
		t.check(absi(bounces - int(c.bounces)) <= 2, "bounces on %s: %d, not %d" % [c.surface, bounces, c.bounces])
	return true


## The cone of game.js `aimDir`, by hand for the AK-74M (hip 0.04, sights 0.0015).
func test_spread_follows_stance_and_movement() -> bool:
	var e := Arsenal.effective(1, Arsenal.default_mods(1))
	_near(Combat.spread(e, Combat.STAND, 0.0, 0.0, false, true, 0.0), 0.04, 1e-9, "standing, from the hip")
	_near(Combat.spread(e, Combat.STAND, 1.0, 0.0, false, true, 0.0), 0.0015, 1e-9, "in the sights")
	_near(Combat.spread(e, Combat.STAND, 0.0, 3.0, true, true, 0.0), 0.04 * 0.7 * 2.0, 1e-9, "crouched, 3 m/s")
	_near(Combat.spread(e, Combat.STAND, 1.0, 6.0, false, false, 0.004), 0.0015 * 2.5 * 7.0 + 0.004, 1e-9, "a jump in the sights with a hot barrel")
	_near(Combat.spread(e, Combat.BIPOD, 1.0, 0.0, false, true, 0.0), 0.00075, 1e-9, "on the bipod")
	return true


func test_damage_rules_of_the_server() -> bool:
	t.equal(LocalRules.bullet_damage(85, 0, 0), 85, "a hit of the SVD")
	t.equal(LocalRules.bullet_damage(85, 1, 2), 21, "after a ricochet and 2 panels")
	t.equal(LocalRules.blast_damage(120, 2.5, 5.0), 60, "a rocket 2.5 m away")
	t.equal(LocalRules.blast_damage(260, 9.0, 9.0), 0, "C4 at its radius")
	t.equal([LocalRules.absorbed(30, 100, false), LocalRules.absorbed(30, 100, true), LocalRules.absorbed(30, 5, false)], [20, 10, 5], "what the vest takes")
	return true


# ---------------------------------------------------------------- in the site

func _start() -> void:
	if _guns:
		return
	var tree: SceneTree = t
	_world = World.new()
	_world.meta = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	_world.kv = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json"))
	_world.player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	_world.player.add_child(camera)
	tree.root.add_child(_world)
	tree.root.add_child(_world.player)
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_world.player.site = _world.site
	for title: StringName in [&"fx", &"weapons"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		_world.modules[title] = node
		_world.add_child(node)
		await node.setup(_world)
	_guns = _world.module(&"weapons")
	_guns.always_active = true


## In the yard before house 16; `pitch` < 0 looks down.
func _stand(yaw := 0.0, pitch := 0.0) -> void:
	(_world.player.get_node("Camera") as Camera3D).make_current()      # not that of another suite: holes and sounds count from it
	_world.player.place(Vector3(24, -0.9, -9), yaw)
	_world.player.pitch = pitch
	await _wait(0.4)


func _wait(seconds: float) -> void:
	var tree: SceneTree = t
	# the time of the game: on a busy machine a frame is longer than the longest step of the guns
	var until := _guns._now + seconds
	while _guns._now < until:
		await tree.process_frame


## Gun `w` in the hand with a full magazine.
func _take(w: int) -> void:
	_guns.own |= 1 << w
	_guns.local.purse.own |= 1 << w
	if Arsenal.is_pistol(w):
		_guns.kit.k[2] = w
		_guns.local.kit.k = _guns.kit.k.duplicate()
	_guns.carried = Arsenal.carried(_guns.kit, _guns.own)
	_guns.ammo[w] = _guns.gun_stats(w).mag
	_guns.local.ammo[w] = _guns.ammo[w]
	_guns.select(w)
	_guns._reload = {}


func _all_guns() -> void:
	_guns.own = -1


func test_each_gun_fires_empties_and_reloads() -> bool:
	await _start()
	await _stand(PI, -0.6)       # the ground before house 16
	_all_guns()
	var marks: FxMarks = _world.module(&"fx").marks
	for w in Arsenal.guns.size():
		if not Arsenal.is_bullet(w):
			continue
		var next := Arsenal.default_kit()
		next.k = [1, 2, w] if Arsenal.is_pistol(w) else [w, 1 if w != 1 else 2, 0]
		_guns.set_kit(next, false)
		_guns.select(w)
		t.equal([_guns.current, _guns.hands.w], [w, w], "%s in the hand" % Arsenal.guns[w].id)
		_guns.ammo[w] = _guns.gun_stats(w).mag
		_guns.local.ammo[w] = _guns.ammo[w]
		_world.player.yaw = PI
		_world.player.pitch = -0.6
		await _wait(0.1)
		marks.clear()
		_guns.trigger(true)
		_guns.trigger(false)
		await _wait(0.35)
		var shots := 3 if _guns.fire_mode(w) == "burst" else 1
		t.equal(_guns.ammo[w], _guns.gun_stats(w).mag - shots, "%s: rounds after the trigger" % Arsenal.guns[w].id)
		t.check(marks.count >= 1, "%s: a hole in the ground" % Arsenal.guns[w].id)
		_guns.ammo[w] = 0
		_guns.local.ammo[w] = 0
		_guns._last_fire[w] = -99.0            # no hand is at the bolt
		_guns.start_reload(w)
		t.check(_guns.gun_state().reload != null, "%s reloads" % Arsenal.guns[w].id)
		_guns._reload.merge({"until": _guns._now, "from": -99.0}, true)
		await _wait(0.1)
		t.equal(_guns.ammo[w], _guns.gun_stats(w).mag, "%s: a full magazine" % Arsenal.guns[w].id)
	_guns.set_kit(Arsenal.default_kit(), false)
	return true


## The gun `w` in a kit, full, in the hands.
func _take_main(w: int, sight := -1) -> void:
	_all_guns()
	_guns.local.purse.own = _guns.own
	var next := Arsenal.default_kit()
	next.k = [w, 1, Arsenal.NONE]
	if sight >= 0:
		next.m[w][Arsenal.SIGHT] = sight
	_guns.set_kit(next, false)
	_guns._flush_kit()
	_take(w)


func test_pellets_have_the_pattern_of_the_server() -> bool:
	for row: Array in PATTERN:
		var way := Ballistics.pellet_way(Vector3(0.6, 0, -0.8), row[0], row[1], 9, 0.026)
		t.check(way.distance_to(row[2]) < 2e-5, "pellet %d of shot %d: %s" % [row[1], row[0], way])
	return true


func test_a_shotgun_makes_nine_holes_and_one_message() -> bool:
	await _start()
	await _stand(PI, -0.6)
	_take_main(Arsenal.number("toz34"))
	var marks: FxMarks = _world.module(&"fx").marks
	await _wait(0.1)
	marks.clear()
	_guns.trigger(true)
	_guns.trigger(false)
	t.equal(_guns.local._shots.size(), 1, "one shot is on its way")
	await _wait(0.3)
	t.check(marks.count >= 7, "the pellets make their holes: %d" % marks.count)
	t.equal([_guns.local._shots.size(), _guns.ammo[_guns.current]], [0, 1], "the rules got the end of it")
	return true


func test_the_bolt_moves_and_no_shot_goes_out() -> bool:
	await _start()
	await _stand(PI, -0.6)
	_take_main(Arsenal.number("mosin"))
	await _wait(0.5)
	var w := _guns.current
	var full := _guns.ammo[w]
	_guns.trigger(true)
	_guns.trigger(false)
	var until := _guns._now + 1.3
	while _guns._now < until:
		_guns.trigger(true)
		_guns.trigger(false)
		await (t as SceneTree).process_frame
	t.equal(_guns.ammo[w], full - 1, "no shot while it moves")
	await _wait(0.4)
	_guns.trigger(true)
	_guns.trigger(false)
	t.equal(_guns.ammo[w], full - 2, "then the next one")
	_guns.ammo[w] = 0
	_guns.start_reload(w)
	t.check(_guns._reload.is_empty(), "a reload waits for the bolt")
	await _wait(1.8)
	t.check(not _guns._reload.is_empty(), "and comes after it")
	return true


func test_rounds_go_in_one_by_one() -> bool:
	await _start()
	await _stand(PI, -0.6)
	_take_main(Arsenal.number("mosin"))
	await _wait(1.6)
	var w := _guns.current
	var whole := Arsenal.load_of(w, _guns.kit.m[w], 5)
	var part := Arsenal.load_of(w, _guns.kit.m[w], 2)
	t.check(is_equal_approx(part.all, whole.all - 3.0 * part.each), "two rounds need less time than five")
	t.check(is_equal_approx(part.at(part.all), whole.all), "the clip ends with its end: the bolt closes")
	_guns.ammo[w] = 1
	_guns.local.ammo[w] = 1
	_guns.start_reload(w)
	await _wait(whole.first + whole.each + 0.1)
	t.equal(_guns.ammo[w], 3, "two rounds are in")
	_guns.trigger(true)
	_guns.trigger(false)
	t.equal(_guns.ammo[w], 3, "the bolt is open")
	await _wait(whole.all - whole.first - 4.0 * whole.each + 0.3)
	t.equal([_guns.ammo[w], _guns._reload], [2, {}], "the trigger ended it, and the shot went out")
	return true


func test_a_launcher_throws_a_grenade_that_bursts_where_it_hits() -> bool:
	await _start()
	await _stand(PI, -0.05)
	_take_main(Arsenal.number("gl6"))
	var seen: Array[Dictionary] = []
	var note := func(ev: Dictionary) -> void: seen.append(ev)
	_guns.local.event.connect(note)
	await _wait(0.1)
	_guns.trigger(true)
	_guns.trigger(false)
	await _wait(0.8)
	_guns.local.event.disconnect(note)
	var ends := seen.filter(func(ev: Dictionary) -> bool: return ev.t == "gblast")
	t.equal([seen.filter(func(ev: Dictionary) -> bool: return ev.t == "lob").size(), ends.size()], [1, 1], "one grenade, one blast")
	if ends:
		t.check(absf(ends[0].p[2]) < 1.5, "at the facade of house 16: %s" % [ends[0].p])
	t.check(_guns.grenades.flying.is_empty() and _guns.grenades.waiting.is_empty(), "nothing flies any more")
	_guns.set_kit(Arsenal.default_kit(), false)
	return true


func test_an_automatic_gun_fires_while_the_button_is_held() -> bool:
	await _start()
	await _stand(PI)
	_take(1)
	var pitch := _world.player.pitch
	_guns.trigger(true)
	await _wait(1.0)
	_guns.trigger(false)
	var fired := 30 - _guns.ammo[1]
	t.check(fired >= 8 and fired <= 11, "10 shots in a second: %d" % fired)
	t.check(_world.player.pitch > pitch + 0.03, "the view climbs: %.3f" % _world.player.pitch)
	var top := _world.player.pitch
	await _wait(1.0)
	t.check(_world.player.pitch < top - 0.02, "and returns: %.3f" % _world.player.pitch)
	return true


func test_the_sights_zoom_and_the_scope_draws() -> bool:
	await _start()
	await _stand(PI)
	_take(2)
	var main := _guns.scope.get_parent().get_viewport()
	main.msaa_3d = Viewport.MSAA_4X
	_guns.hold_aim(true)
	await _wait(0.8)
	t.check(_guns.aimed > 0.99, "the SVD is at the eye: %.2f" % _guns.aimed)
	_near(_world.player.camera.fov, 55.0, 0.1, "field of view")
	t.check(_guns.scope.active, "the scope draws")
	t.equal(_guns.scope.msaa_3d, main.msaa_3d, "its target is like the one of the main view: no program is made anew")
	main.msaa_3d = Viewport.MSAA_DISABLED
	var axis := _guns.hands.transform * _guns.hands.gun.transform
	var line := axis * Vector3(_guns.hands.places.x, _guns.hands.places.y, -5.0)
	t.check(Vector2(line.x, line.y).length() < 0.05, "the line of the sights is the axis of the view: %s" % line)
	_guns.hold_aim(false)
	await _wait(0.8)
	t.check(not _guns.scope.active and _guns.aimed < 0.01, "the scope is down")
	return true


func test_a_rocket_explodes_at_the_house() -> bool:
	await _start()
	await _stand(PI)
	var seen: Array[Dictionary] = []
	var note := func(ev: Dictionary) -> void: seen.append(ev)
	_guns.local.event.connect(note)
	_take(Arsenal.RPG)
	await _wait(0.1)
	_guns.trigger(true)
	_guns.trigger(false)
	await _wait(0.6)
	_guns.local.event.disconnect(note)
	var boom := seen.filter(func(e: Dictionary) -> bool: return e.t == "boom")
	t.equal(boom.size(), 1, "one blast")
	if boom:
		t.check(absf(boom[0].p[2]) < 1.5 and boom[0].hole == 1.5, "at the facade of house 16, with a hole: %s" % [boom[0].p])
	t.check(_guns.rockets.flying.is_empty(), "no rocket is left")
	t.equal(_guns.gun_state().w, Arsenal.RPG, "the tube is in the hands")
	return true


func test_charges_explode_by_radio_and_can_be_defused() -> bool:
	await _start()
	await _stand(PI, -1.2)
	_take(Arsenal.C4)
	await _wait(0.1)
	_guns.trigger(true)
	_guns.trigger(false)
	await _wait(0.2)
	t.equal([_guns.charges.radio(), _guns.ammo[Arsenal.C4]], [1, 2], "a radio charge on the ground")
	var c: Charges.Charge = _guns.charges.all.values()[0]
	t.check(_guns.charges.aimed(_guns.view.origin, (c.node.global_position - _guns.view.origin).normalized()) == c, "it can be aimed at")
	_guns.tell({"t": "defuse", "id": c.id})
	t.equal(_guns.charges.radio(), 0, "defused")
	await _wait(1.0)
	_guns.trigger(true)
	_guns.trigger(false)
	await _wait(0.2)
	_world.player.place(Vector3(24, -0.9, -30), PI)
	await _wait(0.2)
	_guns.detonate()
	t.equal(_guns.charges.all.size(), 0, "it exploded")
	t.equal(_guns.hp, 100, "21 m away nobody is hurt")
	return true


func test_an_own_blast_hurts_and_the_vest_helps() -> bool:
	await _start()
	await _stand(PI)
	var rules := _guns.local
	rules.armor = 100
	rules.hurt(60, Arsenal.RPG)
	t.equal([_guns.hp, _guns.armor], [80, 60], "60 damage with a vest")
	rules.armor = 0
	rules.hurt(200, Arsenal.C4)
	t.equal([_guns.alive, _guns.current, _guns.ammo[1]], [false, Arsenal.NONE, -1], "dead: no gun in the hand")
	_guns.revive()
	t.equal([_guns.alive, _guns.hp, _guns.ammo[1]], [true, 100, 30], "alive again")
	return true


func test_the_left_hand_lies_on_a_fence() -> bool:
	await _start()
	await _stand()
	var players: Node = load("res://players/players.gd").new()
	_world.add_child(players)
	await players.setup(_world)
	_world.modules[&"players"] = players
	_take(0)
	await _wait(1.0)
	t.check(_guns.hands.arms != null, "he has arms")
	var eye: Vector3 = _guns.view.origin
	var top := eye + Vector3(-0.2, -0.22, -0.45)
	_guns.vault(top, Vector3.FORWARD, 0.6)
	t.check(_guns.lent != null, "the hands are at the fence")
	var best := INF
	var low := 0.0
	var until := _guns._now + 0.7
	while _guns._now < until:
		await (t as SceneTree).process_frame
		if _guns.hands.arms and _guns.lent:
			best = minf(best, (_guns.hands.get_global_transform_interpolated() * _guns.hands.bone_at("hand_l")).origin.distance_to(top))
			low = maxf(low, _guns.vault_view._gun_k)
	t.check(best < 0.12, "the left hand is %.2f m from its place" % best)
	t.check(low > 0.3, "the gun goes aside")
	t.check(_guns.lent == null and not _guns.hands.throwing and _guns.hands.gun.visible, "the gun is back")
	_guns.hands.set_arms(null, "m")
	_world.modules.erase(&"players")
	players.free()
	return true


## The shovel of the quiet mode (#311): the right fist is round its handle, raised and in the cut.
func test_the_fist_holds_the_shovel() -> bool:
	await _start()
	await _stand()
	var players: Node = load("res://players/players.gd").new()
	_world.add_child(players)
	await players.setup(_world)
	_world.modules[&"players"] = players
	_guns._look_id = -1
	_take(0)
	await _wait(1.0)
	var hands := ShovelView.new(_guns.hands, _guns._throw_data)
	hands.begin(false)
	_guns.lend(hands)
	await _wait(0.45)
	for part: String in ["raised", "cut"]:
		if part == "cut":
			hands.strike()
			await _wait(0.25)
		t.check(_guns.hands.arms != null and hands._shovel != null and hands.active, "%s: the shovel is in the hand" % part)
		var to: Transform3D = hands._shovel.transform.affine_inverse()
		var sides: Array[Vector2] = []
		for bone: String in ["middle_01_r", "middle_02_r", "middle_03_r", "ring_02_r", "thumb_02_r"]:
			var p: Vector3 = to * _guns.hands.bone_at(bone).origin
			var far := Vector2(p.x, p.z).length()
			sides.append(Vector2(p.x, p.z).normalized())
			t.check(far > 0.012 and far < (0.07 if bone.contains("01") or bone.contains("thumb") else 0.045) and absf(p.y) < 0.08, "%s: %s is %.3f m from the axis of the handle, %.3f m along it" % [part, bone, far, p.y])
		t.check(sides[0].dot(sides[2]) < 0.6, "%s: the finger goes round it: %s" % [part, sides])
	hands.cancel(true)
	_guns.lent = null
	_guns.hands.set_arms(null, "m")
	_world.modules.erase(&"players")
	players.free()
	return true


func test_a_flare_burns_in_the_hand_and_on_the_ground() -> bool:
	await _start()
	await _stand(0.0, 0.2)
	while not _guns.models.has("gr_rdg2"):
		await _wait(0.1)
	_guns.select(1)
	t.equal(_guns.flares, 0, "none at the start")
	_guns.local.purse.flares = 5
	_guns.local._tell_purse()
	_guns.flare_key(true)
	_guns.flare_key(false)
	await _wait(0.8)
	var lit: Grenades.Grenade = _guns.grenades.in_hand()
	t.check(lit != null and _guns.throw_view.phase == "hold" and _guns.flares == 4, "it burns in the hand, one less")
	if lit == null:
		return true
	var hand := lit.p
	await _wait(0.5)
	t.check(lit.p.distance_to(_guns.view.origin) < 1.0 and lit.held, "it stays in the hand: %s" % hand)
	_guns.flare_key(true)
	_guns.flare_key(false)
	await _wait(0.4)
	t.check(not lit.held and _guns.grenades.in_hand() == null, "it flies")
	await _wait(4.0)
	t.check(lit.rest and lit.p.distance_to(hand) > 8.0 and _guns.grenades.flying.has(lit.id), "it burns where it lies, %.1f m away" % lit.p.distance_to(hand))
	t.check(not _guns.throw_view.active and _guns.hands.gun.visible, "the gun is back")
	lit.t = lit.end
	await _wait(0.1)
	t.check(_guns.grenades.flying.is_empty(), "burnt out")
	# a server without flares: the key does nothing
	_guns._set_purse({"money": 0, "own": _guns.own, "gren": [1, 1, 1]})
	_guns.flare_key(true)
	t.check(not _guns.throw_view.active and _guns.nades_state().flares == -1, "an older server")
	return true


func test_the_torch_of_the_work_goes_back() -> bool:
	await _start()
	var sky := Node.new()
	sky.set_script(load("res://tests/night_sky.gd"))
	var had: Node = _guns.world.modules.get(&"environment")
	_guns.world.modules[&"environment"] = sky
	_guns._torch = false
	_guns.work_light(true)
	t.check(not _guns.torch_on(), "by day no lamp")
	sky.night = 1.0
	_guns.work_light(true)
	t.check(_guns.torch_on(), "at night the lamp goes on")
	_guns.work_light(false)
	t.check(not _guns.torch_on(), "and off after the work")
	_guns._torch = true
	_guns.work_light(true)
	_guns.work_light(false)
	t.check(_guns.torch_on(), "his own lamp stays on")
	_guns._torch = false
	_guns.work_light(true)
	_guns.toggle_device()
	t.check(not _guns.torch_on(), "his key switches it off")
	_guns.toggle_device()
	_guns.work_light(false)
	t.check(_guns._torch or _guns._device, "and a light that he switched on again is his")
	_guns._torch = false
	_guns._device = false
	_guns.work_light(true)
	_guns.light_torch()
	_guns.work_light(false)
	t.check(_guns.torch_on(), "a wave came: it stays on")
	_guns._torch = false
	_guns.world.modules.erase(&"environment")
	if had:
		_guns.world.modules[&"environment"] = had
	sky.free()
	return true


func test_the_gun_of_the_loadout_has_its_own_light() -> bool:
	await _start()
	_guns.inventory.toggle()
	var lit := 0
	for m: MeshInstance3D in _guns.inventory._gun.find_children("*", "MeshInstance3D", true, false):
		for i in m.get_surface_override_material_count():
			var skin := m.get_surface_override_material(i) as ShaderMaterial
			lit += int(skin != null and skin.get_shader_parameter("studio") != null and skin.get_shader_parameter("studio") > 0.0)
	t.check(lit > 0, "%d surfaces" % lit)
	_guns.inventory.toggle()
	var own := 0
	for m: MeshInstance3D in _guns.hands.gun.find_children("*", "MeshInstance3D", true, false):
		for i in m.get_surface_override_material_count():
			own += int((m.get_surface_override_material(i) as ShaderMaterial).get_shader_parameter("studio") != null)
	t.equal(own, 0, "the gun in the hands keeps the light of the world")
	return true


func test_a_flare_of_another_player() -> bool:
	await _start()
	while not _guns.models.has("gr_rdg2"):
		await _wait(0.1)
	var at := [24.0, 1.0, -30.0]
	_guns._on_event({"t": "hflare", "id": 900, "by": 77, "left": 40.0, "held": true, "p": at, "v": [0, 0, 0]})
	var g: Grenades.Grenade = _guns.grenades.flying[900]
	await _wait(0.2)
	t.check(g.held and not g.own and absf(g.end - g.t - 40.0) < 0.5, "a late page sees the rest of its time")
	_guns._on_event({"t": "hflare", "id": 900, "by": 77, "left": 39.0, "p": at, "v": [0, 0, 0]})
	await _wait(1.5)
	t.check(not g.held and g.node.visible and g.p.y < 0.5, "a dead hand drops it: %s" % g.p)
	_guns._on_event({"t": "gmove", "id": 900, "p": [20.0, 0.0, -30.0], "v": [0, 0, 0]})
	t.check(is_equal_approx(g.p.x, 20.0), "its bounces come as those of a grenade")
	_guns.grenades.clear()
	return true


func test_a_grenade_leaves_the_hand_and_explodes() -> bool:
	await _start()
	await _stand(0.0, 0.2)       # away from the house
	while not _guns.models.has("gr_f1"):
		await _wait(0.1)
	_guns.select(1)
	_guns.grenade_count.assign([1, 1, 1])
	_guns.local.purse.gren = [1, 1, 1]
	_guns.grip(true)
	await _wait(0.7)
	t.equal(_guns.throw_view.phase, "hold", "the hand waits")
	_guns.grip(false)
	await _wait(0.35)
	t.equal(_guns.grenades.flying.size(), 1, "it flies")
	t.equal(_guns.grenade_count[0], 0, "one grenade less")
	var g: Grenades.Grenade = _guns.grenades.flying.values()[0] if _guns.grenades.flying else null
	await _wait(3.4)
	if g:
		var far := Vector2(g.p.x - 24.0, g.p.z + 9.0).length()
		t.check(far > 12.0 and far < 60.0, "thrown %.1f m" % far)
	await _wait(1.0)
	t.check(_guns.grenades.flying.is_empty(), "exploded")
	t.check(not _guns.throw_view.active and _guns.hands.gun.visible, "the gun is back")
	return true


class Dead:
	extends Node
	var burrows: ZombieBurrows
	var doors: Object = null


## A grenade that comes over the mouth of a hole of the dead rolls down out of sight, and a charge flies in from 4 m (#221).
func test_what_falls_into_a_hole_of_the_dead() -> bool:
	await _start()
	await _stand(0.0, 0.0)
	while not _guns.models.has("gr_f1"):
		await _wait(0.1)
	var dead := Dead.new()
	dead.burrows = ZombieBurrows.new(_world, ZombieEffects.new(_world))
	_world.add_child(dead)
	dead.add_child(dead.burrows)
	_world.modules[&"zombies"] = dead
	var feet := _world.player.position
	var at := feet + Vector3(0, 0, -4)
	dead.burrows.take([{"id": 9.0, "p": [at.x, at.y, at.z], "r": 0.7, "g": 0.0, "st": "open", "at": 0.0}], true)
	dead.burrows.step(0.1, 1000.0)
	var hole := dead.burrows.all[9]
	t.check(hole.stands, "it is on the ground")
	# a grenade that rolls over the edge
	_guns.local.purse.gren = [1, 1, 1]
	_guns._on_event({"t": "gren", "id": 70, "by": 77, "k": 0, "o": Combat.point(hole.place.origin + Vector3(0, 0.9, 1.2)), "v": [0, 0, -2.6], "fuse": 9.0})
	var g: Grenades.Grenade = _guns.grenades.flying[70]
	await _wait(1.6)
	t.check(g.down == hole and not g.node.visible and g.p.distance_to(hole.place.origin - Vector3(0, ZombieBurrows.DOWN, 0)) < 0.5, "it lies out of sight: %s" % (g.p - hole.place.origin))
	_guns._on_event({"t": "gblast", "id": 70, "by": 77, "k": 0, "p": Combat.point(g.p), "deep": 9})
	t.check(not _guns.grenades.flying.has(70), "it explodes in the hole")
	# a charge
	_take(Arsenal.C4)
	var eye := feet + Vector3(0, 1.63, 0)
	_world.player.pitch = asin(eye.direction_to(hole.place.origin).y)
	_guns.select(Arsenal.C4)
	await _wait(1.0)
	_guns._plant()
	await _wait(0.2)
	var c: Charges.Charge = _guns.charges.all.values()[0] if _guns.charges.all else null
	t.check(c != null and c.fall < 1.0 and c.node.visible, "the charge is in the air")
	await _wait(0.8)
	t.check(c != null and not c.node.visible and dead.burrows.charge_place(hole).distance_to(c.node.global_position) < 0.6, "then nobody sees it")
	t.equal(_guns.charges.radio(), 1, "and it waits for the radio")
	_guns._on_event({"t": "blast", "id": c.id if c else 0, "p": Combat.point(hole.at), "hole": 0.0, "crater": 2.0, "deep": 9})
	t.equal([_guns.charges.all.size(), hole.st, hole.blown], [0, "closed", 2], "the hole is gone")
	_world.modules.erase(&"zombies")
	dead.free()
	_guns.select(1)
	return true


func test_the_light_of_the_torch_stands_before_a_person_who_is_near() -> bool:
	var eye := Vector3(0, 1.63, 0)
	var north := Vector3(0, 0, -1)
	var reach := func(at: Vector3) -> float: return Devices.reach_to(eye, north, 1.5, PackedVector3Array([at]))
	t.equal(snappedf(reach.call(Vector3(0.3, 0, -1.1)), 0.01), 0.65, "between the eye and a friend at 1.1 m, not behind him")
	t.equal(snappedf(reach.call(Vector3(0.3, 0, -3.0)), 0.01), 1.5, "one at 3 m changes nothing")
	t.equal(snappedf(reach.call(Vector3(0.3, 0, 1.1)), 0.01), 1.5, "nor does one behind the back")
	t.equal(snappedf(reach.call(Vector3(2.0, 0, -1.1)), 0.01), 1.5, "or far to the side")
	t.equal(snappedf(reach.call(Vector3(0.0, -2.8, -1.1)), 0.01), 1.5, "or on the storey below")
	return true


func test_a_module_changes_the_gun_and_no_magazine_is_filled() -> bool:
	await _start()
	_guns.select(1)
	_guns.ammo[1] = 7
	_guns.local.ammo[1] = 7
	var next := _guns.kit.duplicate(true)
	next.m[1] = [5, 1, 1, 1, 1, 2, 5]         # ACOG, suppressor, grip, laser, 45 rounds, armor-piercing, gold
	_guns.set_kit(next, false)
	await _wait(0.5)
	t.equal([_guns.ammo[1], _guns.gun_stats(1).mag, _guns.gun_stats(1).quiet], [7, 45, true], "7 of 45 rounds, quiet")
	t.equal(_guns.hands.places.scope.id, "acog", "the scope is on the gun")
	_guns.toggle_device()
	await _wait(0.1)
	t.equal(_guns.devices.holders.size(), 1, "the laser is on")
	_guns.toggle_device()
	_guns.set_kit(Arsenal.default_kit(), false)
	return true


func test_the_inventory_can_be_read_in_a_small_window() -> bool:
	var tree: SceneTree = t
	var was := tree.root.size
	await _start()
	_guns.inventory.toggle()
	for size: Vector2i in [Vector2i(700, 900), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = size
		for i in 3:
			await tree.process_frame
		var page: Inventory = _guns.inventory
		var px := page.scale.x * tree.root.get_screen_transform().get_scale().x
		t.check(18.0 * px >= 12.0, "a window of %s: the letters have %.1f px" % [size, 18.0 * px])
		var left := page._columns[0].get_global_rect()
		var right := page._columns[1].get_global_rect()
		t.check(left.end.x < right.position.x and right.end.x <= page.get_global_rect().end.x and page._bottom.get_combined_minimum_size().x <= page.size.x, "the columns and the buttons are in it")
	_guns.inventory.close()
	tree.root.size = was
	await tree.process_frame
	return true


func test_esc_closes_the_inventory() -> bool:
	await _start()
	_guns.inventory.toggle()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _wait(0.1)
	t.check(not _guns.inventory.open, "Esc closes it, as I and the button")
	_guns.inventory.close()
	return true


func test_bullets_wear_a_fence_and_a_tree_without_a_server() -> bool:
	await _start()
	_take(1)
	var rules := LocalRules.new(_world)
	rules.begin(true)
	rules.send({"t": "buy", "i": "rgd5"})
	t.equal([rules.purse.money, rules.purse.gren], [1000 - int(Shops.item("rgd5").price), [2, 3, 0]], "a visitor pays for a grenade")
	rules.spawn(Arsenal.default_kit())
	var seen: Array[Dictionary] = []
	rules.event.connect(func(ev: Dictionary) -> void: if ev.t in ["tfell", "trees"]: seen.append(ev))
	for i in 6:                    # 17 a shot, toward +z: 16 of 64 parts of the circle
		rules.now += 1.0
		rules.send({"t": "fire", "w": 1, "s": i, "o": [0, 1, 0], "d": [0.0, 0.0, 1.0]})
		rules.send({"t": "land", "s": i, "p": [0, 1, 5], "hit": null, "th": [[77, 80.0]], "tr": [[99, 100.0, 12]]})
	t.equal(seen.filter(func(ev: Dictionary) -> bool: return ev.t == "tfell").map(func(ev: Dictionary) -> Array: return ev.f), [[77, 16]], "the fence falls at the 5th bullet, once")
	t.equal(seen.filter(func(ev: Dictionary) -> bool: return ev.t == "trees").map(func(ev: Dictionary) -> int: return ev.f[1]), [3, 6, 9, 12, 15, 58], "the tree leans more and falls")
	return true


func test_alone_the_page_does_the_work_of_the_server() -> bool:
	await _start()
	await (t as SceneTree).physics_frame
	var rules := LocalRules.new(_world)
	var seen: Array[Dictionary] = []
	rules.event.connect(func(ev: Dictionary) -> void: seen.append(ev))
	rules.begin(true)
	rules.spawn(Arsenal.default_kit())
	t.equal([rules.items.size(), rules._flat_of.values().size()], [10, 10], "vests at the start")
	var flats := {}
	for id in rules._flat_of:
		flats[rules._flat_of[id]] = true
		var p := rules.items[id]
		var room: bool = _world.meta.levels.values().any(func(l: Dictionary) -> bool: return absf(l.z - p.y) < 0.01 and l.rooms.any(func(r: Dictionary) -> bool:
			return r.get("apt") == rules._flat_of[id] and r.X0 < p.x and p.x < r.X1 and r.Y0 < p.z and p.z < r.Y1))
		t.check(room, "a vest in a room of its flat")
	t.equal(flats.size(), 10, "each in another flat")
	var places := {}
	for i in 12:
		var at := rules.yard_place()
		places[at.p] = true
		t.check(at.p[1] < 0.6 and at.p[1] > -2.5 and not (at.p[0] > -2.0 and at.p[0] < 66.0 and at.p[2] > -3.0 and at.p[2] < 12.0), "on the ground beside the house: %s" % [at.p])
	t.check(places.size() > 6, "another place each time")
	seen.clear()
	rules.send({"t": "smash", "g": [5]})
	rules.send({"t": "tbreak", "g": [2048], "l": [2049]})
	rules.now += 301.0
	rules._weather_at = INF
	rules.tick(0.0)
	t.equal(seen, [{"t": "mend", "i": [5]}, {"t": "tmend", "g": [2048], "l": [2049]}] as Array[Dictionary], "all is whole after 5 minutes")
	rules.armor = 100
	_world.player.air = 0.0
	rules.tick(0.0)
	t.equal([rules.hp, rules.armor], [80, 100], "no air: the vest does not help")
	rules.tick(0.5)
	t.equal(rules.hp, 80, "once in a second")
	_world.player.air = Player.AIR
	return true


## A connection that keeps what the page sends.
class Wire extends Node:
	signal event(ev: Dictionary)
	signal closed
	signal mode_changed(mode: String, problem: String)
	var mode := "play"
	var my_id := 7
	var signed := false
	var look := 0
	var weapon := 255
	var device := false
	var kit := {}
	var sent: Array[Dictionary] = []
	func send(ev: Dictionary) -> void:
		sent.append(ev)
	func of(kind: String) -> Array[Dictionary]:
		return sent.filter(func(e: Dictionary) -> bool: return e.t == kind)


func test_online_the_server_gets_the_events_of_the_protocol() -> bool:
	await _start()
	_guns.set_kit(Arsenal.default_kit(), false)
	await _wait(0.5)
	var rules := _guns.local
	var wire := Wire.new()
	_world.add_child(wire)
	_world.modules[&"net"] = wire
	wire.event.connect(_guns._on_event)
	_guns.local = null
	wire.event.emit({"t": "welcome", "id": 7, "charges": [{"id": 3, "by": 9, "p": [20.0, 0.5, -6.0], "n": [0.0, 1.0, 0.0], "fuse": 8.0}], "items": [], "smokes": []})
	_guns.die()
	_guns.revive()
	var full: Array = Arsenal.guns.map(func(g: Dictionary) -> int: return Arsenal.effective(int(Arsenal.guns.find(g)), _guns.kit.m[Arsenal.guns.find(g)]).mag)
	wire.event.emit({"t": "inv", "hp": 90, "armor": 40, "ammo": full})
	t.equal([_guns.hp, _guns.armor, _guns.ammo[1], _guns.charges.all.size()], [90, 40, 30, 1], "the state of the server")
	await _stand(PI, -0.6)
	_guns.select(1)
	await _wait(0.1)
	_guns.trigger(true)
	_guns.trigger(false)
	await _wait(0.4)
	var fire := wire.of("fire")
	var land := wire.of("land")
	t.equal([fire.size(), land.size()], [1, 1], "one shot and its end")
	if fire and land:
		t.equal([fire[0].w, fire[0].s], [1, land[0].s], "gun and number of the shot")
		t.equal([land[0].hit, land[0].g, land[0].l, land[0].m], [null, [], [], []], "it hit the ground only")
		t.check(land[0].p.size() == 3 and land[0].p[1] < 0.0, "at %s" % [land[0].p])
	# the server has not seen the shot yet: its older count does not win
	wire.event.emit({"t": "inv", "hp": 90, "armor": 40, "ammo": full})
	t.equal(_guns.ammo[1], 29, "the lower count stays")
	# a shot of another player: its hole
	var marks: FxMarks = _world.module(&"fx").marks
	marks.clear()
	wire.event.emit({"t": "shot", "id": 9, "w": 1, "s": 4, "o": [24.0, 0.6, -14.0], "d": [0.0, -0.2, 0.98]})
	t.equal(_guns.shots.find(9, 4) != null, true, "it flies")
	var ground := _guns.trace.reach(Vector3(24, 1, -9), Vector3.DOWN, 5.0)
	wire.event.emit({"t": "land", "id": 9, "w": 1, "s": 4, "o": [24.0, 0.6, -14.0], "p": Combat.point(ground.position), "g": [], "l": [], "m": []})
	t.equal([marks.count, _guns.shots.find(9, 4)], [1, null], "the hole where it landed")
	wire.event.emit({"t": "defused", "id": 3, "by": 9})
	t.equal(_guns.charges.all.size(), 0, "another player defused the charge")
	# a rocket comes back as an event with its number
	_guns.select(Arsenal.RPG)
	await _wait(0.1)
	_guns.trigger(true)
	_guns.trigger(false)
	t.equal(wire.of("fire").size(), 2, "the launch")
	wire.event.emit({"t": "rocket", "rid": 5, "id": 7, "o": wire.of("fire")[1].o, "d": wire.of("fire")[1].d})
	await _wait(0.6)
	var boom := wire.of("boom")
	t.check(boom.size() == 1 and int(boom[0].id) == 5 and boom[0].v is Array and boom[0].d is bool, "the blast: %s" % [boom])
	wire.event.emit({"t": "kill", "id": 7, "by": 9, "w": 1})
	t.check(not _guns.alive and _guns.current == Arsenal.NONE, "dead")
	_world.modules.erase(&"net")
	wire.queue_free()
	_guns.local = rules
	_guns._on_event({"t": "welcome"})
	_guns.revive()
	return true


## A module `vehicles` with the own player in a seat.
class Cars extends Node:
	var state := {}
	func seat_state() -> Dictionary:
		return state


func test_a_driver_has_no_gun_in_the_view() -> bool:
	await _start()
	_take(1)
	var cars := Cars.new()
	_world.add_child(cars)
	_world.modules[&"vehicles"] = cars
	for c: Array in [[{"c": 0, "s": 0, "view": "fp"}, false], [{"c": 0, "s": 1, "view": "fp"}, true], [{"c": 0, "s": 1, "view": "tp"}, false], [{"c": 0, "s": 1, "view": "fp", "btr": true}, false], [{}, true]]:
		cars.state = c[0]
		await _wait(0.1)
		t.equal(_guns.hands.visible, c[1], "the gun in the seat %s" % c[0])
	_world.modules.erase(&"vehicles")
	cars.queue_free()
	return true


## All bones of the own arms and the gun in the axes of the camera, at one moment of the idle motion, without the bob and the kick.
func _held_now() -> Dictionary:
	var hands := _guns.hands
	hands.restore_bones(false)
	hands._clip = ""
	hands._raise = 0.0
	hands._idle_t = 0.4
	hands._sway = Vector2.ZERO
	hands._kick = Vector3.ZERO
	hands._place(0.0)
	var out := {"gun": hands.transform * hands.gun.transform}
	var bones := hands.skeleton()
	for i in bones.get_bone_count():
		out[bones.get_bone_name(i)] = hands.transform * hands.bone_at(bones.get_bone_name(i))
	return out


## The largest way of a point 10 cm beside each bone (and the gun): places and turns count.
static func _apart(a: Dictionary, b: Dictionary) -> Array:
	var worst := [0.0, ""]
	for title: String in a:
		for v: Vector3 in [Vector3(0.1, 0, 0), Vector3(0, 0.1, 0), Vector3(0, 0, 0.1)]:
			var d: float = (a[title] * v).distance_to(b[title] * v)
			if d > worst[0]:
				worst = [d, title]
	return worst


func _frames(seconds: float) -> void:
	for i in ceili(seconds * 60.0):
		_guns._process(1.0 / 60.0)


## An owner saw his SVD turned before his face after he placed a turret (2026-12-29): the grip was measured on arms that worked.
func test_the_hold_comes_back_after_the_work_of_the_hands() -> bool:
	await _start()
	await _stand()
	var bodies := Bodies.new()
	await bodies.load_all(t as SceneTree)
	var hands := _guns.hands
	hands.set_arms(Arms.new(bodies, 0), bodies.looks[0].body)
	_guns.set_process(false)
	var ak: int = Arsenal.guns.find_custom(func(g: Dictionary) -> bool: return g.id == "ak74m")
	var svd: int = Arsenal.guns.find_custom(func(g: Dictionary) -> bool: return g.id == "svd")
	var old := _guns.kit
	var guns: Array = range(Arsenal.guns.size()).filter(func(w: int) -> bool: return Arsenal.is_held(w))
	_guns.carried.assign(guns)
	for w: int in guns:
		_guns.ammo[w] = maxi(_guns.ammo[w], 5)
	var other := func(w: int) -> int: return ak if w != ak else svd
	var usual := {}
	for w: int in guns:              # each gun once from each other side, as a player changes them
		_guns.select(other.call(w))
		_frames(1.0)
		_guns.select(w)
		_frames(1.5)
		usual[w] = _held_now()
	var cars := Cars.new()
	_world.add_child(cars)
	_world.modules[&"vehicles"] = cars
	var ends := {
		"placed": func(_w: int, view: WorkView) -> void:
			_frames(0.6)
			view.cancel()
			view.begin(null)           # `turret` comes: the hands build
			view.works = true
			_frames(4.0)
			view.cancel(),
		"cancelled at once": func(_w: int, view: WorkView) -> void:
			_frames(0.05)
			view.cancel(),
		"cancelled and begun in one frame": func(_w: int, view: WorkView) -> void:
			_frames(0.6)
			view.cancel(true)
			view.begin(null)
			_guns.lend(view)
			_frames(0.6)
			view.cancel(),
		"another gun during it": func(w: int, view: WorkView) -> void:
			_guns.select(other.call(w))
			_frames(0.6)
			_guns.select(w)
			_frames(0.6)
			view.cancel(),
		"another gun on the way back": func(w: int, view: WorkView) -> void:
			_guns.select(other.call(w))
			_frames(0.6)
			view.cancel()
			_frames(0.15)
			_guns.select(w),
		"a reload before it": func(_w: int, view: WorkView) -> void:
			hands.reload(true, 3.0)
			_frames(1.0)
			view.cancel(),
		"other modules": func(w: int, view: WorkView) -> void:
			_frames(0.6)
			hands.hold(w, Arsenal.default_mods(other.call(w)))
			_frames(0.1)
			_guns._show_hands()
			view.cancel(),
		"a page over the game": func(w: int, view: WorkView) -> void:
			_frames(0.6)
			hands.hold(-1, [])
			_frames(0.2)
			_guns._show_hands()
			view.cancel(),
		"a ride": func(_w: int, view: WorkView) -> void:
			_frames(0.6)
			cars.state = {"c": 0, "s": 0, "view": "fp"}
			_frames(0.05)
			t.check(not view.active and not hands.visible, "a driver has no working hands")
			_frames(0.5)
			cars.state = {},
		"a death": func(w: int, view: WorkView) -> void:
			_frames(0.6)
			_guns.die()
			t.check(not view.active and not hands.visible, "a dead man has no working hands")
			_frames(0.5)
			_guns.alive = true
			_guns.hp = 100
			for i: int in guns:
				_guns.ammo[i] = 5
			_guns.select(w),
	}
	for title: String in ends:
		var worst := [0.0, "", -1]
		for w: int in guns:
			_guns.select(w)
			_frames(1.5)
			var view := WorkView.new(hands, _guns.throw_view._data)
			view.begin(null)
			_guns.lend(view)
			ends[title].call(w, view)
			_frames(1.6)
			t.check(not view.active and not hands.throwing and _guns.lent == null and hands.gun.visible, "%s, %s: the hands are free" % [title, Arsenal.guns[w].id])
			var d := _apart(usual[w], _held_now())
			if d[0] > worst[0]:
				worst = [d[0], d[1], w]
		t.check(worst[0] < 0.001, "%s: the usual hold; the worst is %s of %s, %.1f mm" % [title, worst[1], Arsenal.guns[worst[2]].id, 1000.0 * worst[0]])
	# the way back: the gun comes up from below the view
	_guns.select(svd)
	_frames(1.5)
	var back := WorkView.new(hands, _guns.throw_view._data)
	back.begin(null)
	_guns.lend(back)
	_frames(0.6)
	t.check(not hands.gun.visible, "the gun is under the view while he works")
	back.cancel()
	var heights: Array[float] = []
	for i in 6:
		_frames(0.066)
		heights.append((hands.transform * hands.gun.transform).origin.y)
	t.check(range(1, 6).all(func(i: int) -> bool: return heights[i] > heights[i - 1] - 0.001) and heights[5] - heights[0] > 0.1, "it is raised: %s" % [heights])
	_world.modules.erase(&"vehicles")
	cars.queue_free()
	_guns.revive()
	_guns.set_kit(old)
	hands.set_arms(null, "m")
	_guns.set_process(true)
	return true


## The last one: the run counts what is left in the memory.
func test_nothing_stays_after_the_game() -> bool:
	var tree: SceneTree = t
	_guns = null
	_world.player.queue_free()
	_world.queue_free()
	_world = null
	for i in 3:
		await tree.process_frame
	return true
