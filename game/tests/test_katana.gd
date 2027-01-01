extends RefCounted
## The katana (#259) in the own hands: the line of the mouse, the times, what the edge meets, and what the server says about it.

const Zombies := preload("res://tests/test_zombies.gd")
const FEET := Vector3(24, -0.96, -9)

var t: Object
var _base := Zombies.new()
var _guns: Combat
var _blade: Katana


func _start() -> void:
	_base.t = t
	await _base._start()
	_base._reset(FEET)
	var world := _base._world
	if _guns == null:
		_guns = Combat.new()
		_guns.always_active = true
		world.modules.erase(&"net")
		world.modules.erase(&"hud")          # the one of that suite takes only titles
		world.modules[&"weapons"] = _guns
		world.add_child(_guns)
		await _guns.setup(world)
		world.modules[&"net"] = _base._net
		_base._net.event.connect(_guns._from_net)
		_guns.set_process(false)
		_blade = _guns.blade
		_blade.set_process(false)
	_guns.local = null
	_guns._welcomed = true
	_base._net.my_id = 1
	world.player.camera = world.player.get_node("Camera")
	world.player.camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -0.22), FEET + Vector3(0, 1.62, 0))
	_guns.view = world.player.camera.global_transform
	_guns._on_event({"t": "purse", "money": 100, "own": Arsenal.free_guns() | 1 << Arsenal.KATANA, "gren": [1, 1, 1], "flares": 1})
	_guns.alive = true
	_guns.ammo.fill(1)
	_guns.current = Arsenal.KATANA
	_guns._show_hands()
	_blade.take({"t": "welcome"})
	_blade._ready_at = 0.0
	_blade._next_side = 0.0
	_base._net.sent.clear()


func _wait(s: float) -> void:
	for i in roundi(s * 100.0):
		_blade._process(0.01)


## Draws a line and lets go. Returns {slash, cut}.
func _stroke(held: float, way: Vector2) -> Dictionary:
	_blade.press(true)
	_wait(held / 2.0)
	for i in 5:
		_blade.moved(way * 6.0)
	_wait(held / 2.0)
	_blade.press(false)
	_wait(0.3)
	var out := {}
	for ev: Dictionary in _base._net.sent:
		if ev.t in ["slash", "cut"]:
			out[ev.t] = ev
	_base._net.sent.clear()
	return out


func _stand(at: Vector3, kind := 0) -> Zombie:
	var z := _base._add(kind, at, {"yaw": PI})
	_base._zombies._body(z)
	z.body.loop("Idle1")
	_base._zombies.horde.move(z.body, 0.1, at, PI)
	return z


func test_the_line_of_the_mouse_is_the_plane() -> bool:
	await _start()
	var s := _stroke(0.5, Vector2(1, -1))
	t.check(absf(float(s.slash.a) - PI / 4.0) < 0.01 and s.slash.held >= Katana.HEAVY, "up and to the right: %s" % s.slash)
	_wait(2.0)
	s = _stroke(0.2, Vector2(0, 1))
	t.check(absf(float(s.slash.a) + PI / 2.0) < 0.01 and s.slash.held < Katana.HEAVY, "a quick one straight down: %s" % s.slash)
	# clicks without a way go to and fro
	var sides := []
	for i in 3:
		_wait(2.0)
		sides.append(_stroke(0.1, Vector2.ZERO).slash.a)
	t.equal(sides, [0.0, snappedf(PI, 0.001), 0.0], "clicks go to and fro")
	# the plane goes through the eye and the line, as on the server
	var p := Katana.plane_of(Vector3(1, 2, 3), Vector3(0.6, -0.8, 0.0), PI / 2.0)
	t.check(absf(p.normal.dot(Vector3(0.6, -0.8, 0.0))) < 1e-5 and absf(p.normal.y) < 1e-5 and absf(p.distance_to(Vector3(1, 2, 3))) < 1e-5, "a stroke straight up: %s" % p)
	return true


func test_one_line_meets_three_in_their_order_and_a_wall_saves() -> bool:
	await _start()
	var list := [_stand(FEET + Vector3(-0.35, 0, -1.0)), _stand(FEET + Vector3(0.05, 0, -1.35)), _stand(FEET + Vector3(0.45, 0, -1.6))]
	var s := _stroke(0.5, Vector2(1, 0))
	t.equal(s.cut.z.map(func(h: Array) -> int: return int(h[0])), list.map(func(z: Zombie) -> int: return z.id), "from the left to the right")
	t.check(list.all(func(z: Zombie) -> bool: return z.body.wound_count() == 4), "each has its slit at once")
	t.equal(s.cut.n, s.slash.n, "of the same stroke")
	# too far
	_base._reset(FEET)
	_stand(FEET + Vector3(0, 0, -3.4))
	_wait(3.0)
	t.equal(_stroke(0.5, Vector2(1, 0)).cut.z, [], "3.4 m is too far")
	# a wall before the last one
	_base._reset(FEET)
	var near := _stand(FEET + Vector3(-0.2, 0, -0.9))
	_stand(FEET + Vector3(0.0, 0, -1.8))
	var wall := StaticBody3D.new()
	wall.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(6, 4, 0.1)
	wall.add_child(shape)
	wall.position = FEET + Vector3(0, 1.5, -1.35)
	_base._world.add_child(wall)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	_wait(3.0)
	t.equal(_stroke(0.5, Vector2(1, 0)).cut.z.map(func(h: Array) -> int: return int(h[0])), [near.id], "a wall saves the one behind it")
	wall.free()
	_base._reset(FEET)
	return true


func test_the_answer_of_the_server_divides_him() -> bool:
	await _start()
	var z := _stand(FEET + Vector3(0, 0, -1.2))
	_guns.view = Transform3D(Basis(Vector3.RIGHT, -0.4), _guns.view.origin)
	var s := _stroke(0.5, Vector2(1, 0.2))
	var body := z.body
	# he moved on before the answer came: the cut stays where the edge was in him
	body.position += Vector3(0.3, 0, 0.1)
	z.draw = body.position
	var want: Plane = body.transform() * (_base._zombies._last_hits[z.id].cut as Plane)
	_base._net.event.emit({"t": "zdie", "z": float(z.id), "by": 1, "w": 15, "part": 1, "p": [0, 0, 0], "gib": false, "b": {"o": s.slash.o, "d": s.slash.d, "a": s.slash.a}})
	var pieces: Array = _base._zombies.horde.corpses.filter(func(b: ZombieBody) -> bool: return b.cut != null)
	t.check(pieces.size() >= 2 and body in pieces, "%d pieces" % pieces.size())
	var now: Plane = body.transform() * body.cut.planes[0]
	t.check(minf(absf(now.d - want.d), absf(now.d + want.d)) < 0.02, "within 2 cm of the plane")
	t.check(not _base._zombies.all.has(z.id), "and he is dead once")
	# another player sees the same stroke later, and the body is not where it was
	var other := _stand(FEET + Vector3(0, 0, -4.0))
	_base._net.event.emit({"t": "zdie", "z": float(other.id), "by": 7, "w": 15, "part": 0, "p": [0, 0, 0], "gib": false, "b": {"o": s.slash.o, "d": s.slash.d, "a": 0.9}})
	t.check(other.body.cut != null, "the others see him in two parts too")
	# a stroke through what lies there
	var before: int = pieces.size()
	for i in 60:
		await (t as SceneTree).physics_frame
		_base._zombies.horde.begin(1.0 / 60.0)
	var at := body.middle()
	var eye := at + Vector3(0, 1.4, 0.5)
	var d := eye.direction_to(at)
	t.check(_base._zombies.slice_dead(eye, d, Katana.plane_of(eye, d, 0.3), Katana.way_of(d, 0.3), Katana.CUTS[1]), "the blade meets the dead")
	t.check(_base._zombies.horde.corpses.size() > before, "and divides them again")
	_base._reset(FEET)
	return true


func test_a_fat_one_bursts_and_a_hole_keeps_its_own() -> bool:
	await _start()
	var z := _stand(FEET + Vector3(0, 0, -1.2), 2)
	_base._net.event.emit({"t": "zdie", "z": float(z.id), "by": 1, "w": 15, "part": 0, "p": [0, 0, 0], "gib": true, "b": {"o": [24, 0.6, -9], "d": [0, 0, -1], "a": 0.0}})
	t.check(not z.body in _base._zombies.horde.bodies and _base._zombies.horde.gibs.size() >= 10, "he bursts as before")
	_base._reset(FEET)
	return true


func test_strength_and_times() -> bool:
	await _start()
	_stroke(0.5, Vector2(1, 0))
	t.check(absf(_blade.left() - 64.0) < 0.5, "a heavy cut costs 36: %.1f" % _blade.left())
	_blade.press(true)
	t.equal(_blade.phase, "back", "0.76 s until the next one")
	_blade.press(false)
	_wait(3.0)
	t.equal(_blade.left(), 100.0, "it comes back")
	_blade.press(true)
	_wait(0.05)
	t.equal([_blade.slow(), _blade.walk()], [Katana.SLOW, Katana.WALK], "the view is slow at the start of a line")
	_wait(0.1)
	t.equal(_blade.slow(), 1.0, "and then free")
	_wait(1.2)
	t.check(_blade.phase in ["sweep", "back"], "after 1.2 s it goes by itself: %s" % _blade.phase)
	# the block, and what stops a stroke
	_wait(3.0)
	_blade.press(true)
	_blade.block()
	t.equal([_blade.phase, _base._net.sent.filter(func(e: Dictionary) -> bool: return e.t == "block").size()], ["block", 1], "the right button takes the cut back")
	_wait(3.0)
	_blade.press(true)
	_wait(0.2)
	_base._net.sent.clear()
	_guns.select(_guns.kit.k[0])
	t.equal([_blade.phase, _base._net.sent.filter(func(e: Dictionary) -> bool: return e.t == "slash").size()], ["idle", 0], "another gun: nothing goes on")
	_blade.press(false)
	return true


func test_it_has_its_own_place() -> bool:
	await _start()
	t.equal([Arsenal.places(_guns.kit, _guns.own)[5], _guns.kit.k.has(15)], [Arsenal.KATANA, false], "the sixth place; both guns stay")
	t.equal(Arsenal.guns[Arsenal.KATANA].price, 900, "900 Ls")
	t.check(Arsenal.guns[Arsenal.KATANA].id in Shops.goods("blade"), "a dealer sells it")
	var fit := _guns.models.fitted(Arsenal.KATANA, Arsenal.default_mods(Arsenal.KATANA), true)
	t.check(fit.has("node") and GunModels.part(fit.node, "blade") != null, "it has a model")
	if fit:
		fit.node.free()
	_guns.inventory.toggle()
	var named := func(l: Label) -> bool: return l.text == I18n.named(Arsenal.guns[Arsenal.KATANA].name)
	var rows := [_guns.inventory._left, _guns.inventory._rack].map(func(n: Node) -> int: return n.find_children("*", "Label", true, false).filter(named).size())
	t.check(rows == [1, 1] and _guns.inventory._bars.is_empty(), "in the inventory it is in his things and on the rack, without the numbers of a gun")
	_guns.inventory.close()
	_guns.current = _guns.kit.k[0]
	_guns._on_event({"t": "purse", "money": 100, "own": Arsenal.free_guns(), "gren": [1, 1, 1], "flares": 1})
	t.equal(_guns.carried, [1, 2, Arsenal.C4] as Array[int], "who bought nothing has two guns and C4")
	return true


## The player sees what he cuts: in each frame of each stroke both fists are in the lower third of the view, and the point crosses the dot.
func test_the_hands_stay_low() -> bool:
	await _start()
	var view := _blade.hands
	var high := -INF
	var near := INF
	for i in 16:
		var a := i / 16.0 * TAU
		var least := INF
		for step in [["charge", 40], ["sweep", 20], ["back", 40]]:
			for k in int(step[1]) + 1:
				view.show_blade(step[0], a, k / float(step[1]), 0.96, 0.012)
				for m: float in [KatanaView.GRIP, KatanaView.LEFT]:
					var p := view.blade * Vector3(0, m, 0)
					high = maxf(high, (p.y + 0.045) / -p.z)
					near = minf(near, -p.z)
				if step[0] == "sweep":
					for m: float in [0.4, 0.5, 0.6, 0.7]:
						var tip := view.blade * Vector3(0, m, 0)
						if tip.z < -0.2:
							least = minf(least, Vector2(tip.x, tip.y).length() / -tip.z)
		t.check(least < 0.12, "stroke %d: the blade goes through the dot: %.2f" % [i, least])
	t.check(high < -tan(deg_to_rad(36.0)) / 3.0, "the fists: %.3f" % high)
	t.check(near > 0.25, "not before the eye: %.2f m" % near)
	return true


## "Reduced gore": the damage and the messages are the same, and each body stays whole.
func test_reduced_gore() -> bool:
	await _start()
	Options.opts.lessGore = true
	var horde: ZombieHorde = _base._zombies.horde
	var z := _stand(FEET + Vector3(0, 0, -1.2))
	var s := _stroke(0.5, Vector2(1, 0.1))
	_blade.show_hands(0.01)
	var red := GunModels.part(_guns.hands.gun, "blood") if _guns.hands.gun else null
	t.check(s.cut.z.size() == 1 and z.body.wound_count() == 0, "the server hears of the cut, and no wound shows")
	t.check(red == null or not red.visible, "the blade stays clean")
	var body := z.body
	_base._net.event.emit({"t": "zdie", "z": float(z.id), "by": 1, "w": 15, "part": 1, "p": [0, 0, 0], "gib": false, "b": {"o": s.slash.o, "d": s.slash.d, "a": s.slash.a}})
	t.check(body.cut == null and body.lost == 0 and body.ragdoll != null and body in horde.corpses, "he falls whole")
	var eye := body.middle() + Vector3(0, 1.4, 0.5)
	var d := eye.direction_to(body.middle())
	_base._zombies.slice_dead(eye, d, Katana.plane_of(eye, d, 0.3), Katana.way_of(d, 0.3), Katana.CUTS[1])
	t.equal([body.cut, horde.corpses.size(), horde.gibs.size()], [null, 1, 0], "and a stroke at the dead divides nobody")
	Options.opts.lessGore = false
	_base._reset(FEET)
	return true


class Fences:
	extends Node
	func thing_of(_hit: Dictionary) -> int:
		return 77
	func thing_strength(id: int) -> float:
		return 120.0 if id == 77 else 0.0


## A fence takes the edge: the server hears which one, and how strong it is.
func test_a_fence_takes_the_edge() -> bool:
	await _start()
	var world := _base._world
	var was: Variant = world.modules.get(&"territory")
	var fences := Fences.new()
	world.modules[&"territory"] = fences
	var board := StaticBody3D.new()
	board.collision_layer = TownTile.LAYER_THINGS
	board.set_meta("surface", "wood")
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4, 3, 0.05)
	board.add_child(shape)
	board.position = FEET + Vector3(0, 1.5, -1.2)
	world.add_child(board)
	await (t as SceneTree).physics_frame
	await (t as SceneTree).physics_frame
	_wait(3.0)
	t.equal(_stroke(0.5, Vector2(1, 0)).cut.get("th"), [[77, 120.0]], "the cut tells the fence and its strength")
	board.free()
	fences.free()
	if was:
		world.modules[&"territory"] = was
	else:
		world.modules.erase(&"territory")
	return true
