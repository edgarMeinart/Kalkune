extends RefCounted
## The binoculars of the own player: up, down, what puts them away, the power, the place in the middle; and the pose of another player with them.

const FRAME := 1.0 / 60.0
const WALL := 100.0                ## m from the eye to the wall

class Net extends Node:
	var mode := "play"
	var alone := false
	var alive := true
	var my_id := 1
	var look := 0
	var lean := false
	var weapon := 255
	var device := false
	var kit := {}
	var time := INF
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

class Seats extends RefCounted:
	var thrown := {}
	var _hip_fov := 9.0            ## he got in while the field was narrow

	func eye_moves() -> bool:
		return false

class Vehicles extends Node:
	var state := {}
	var seats := Seats.new()

	func seat_state() -> Dictionary:
		return state

	func near(_at: Vector3, _reach: float) -> int:
		return -1

## Its collision is not loaded; the ground is flat, `far` m away nobody knows it.
class Land extends Node:
	var y := 0.0
	var far := INF

	func ready_at(_x: float, _z: float, _y := NAN) -> bool:
		return false

	func ground(x: float, z: float) -> float:
		return y if Vector2(x, z).length() < far else NAN

class Battles extends Node:
	var relief: BattleRelief

var t: Object
var _world: World
var _guns: Combat
var _glass: Binoculars
var _players: Node


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	_world.add_child(body)


func _start() -> void:
	if _world:
		return
	_world = World.new()
	(t as SceneTree).root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	player.world = _world
	_world.site = Site.new()
	_world.add_child(_world.site)
	_box(Vector3(60, 1, 60), Vector3(0, -0.5, 0))
	_box(Vector3(60, 60, 1), Vector3(0, 0, -WALL - 0.5))
	for title: StringName in [&"players", &"weapons"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		_world.modules[title] = node
		_world.add_child(node)
		await node.setup(_world)
	camera.make_current()
	_players = _world.module(&"players")
	_guns = _world.module(&"weapons")
	_guns.always_active = true
	_glass = _guns.binoculars
	while not _guns.models.has("gr_f1"):
		await (t as SceneTree).process_frame


## By the time of the game: a frame of a busy machine is longer than the longest step of the guns.
func _wait(seconds: float) -> void:
	var until := _guns._now + seconds
	while _guns._now < until:
		await (t as SceneTree).process_frame


## Alive, on the floor, the gun in the hand, the wall before him.
func _ready_again() -> void:
	await _start()
	if not _guns.alive:
		_guns.revive()
	_world.player.set_physics_process(false)      # what a test says of the player stays
	_world.player.place(Vector3.ZERO, 0.0)
	_world.player.pitch = 0.0
	_glass.lower()
	_guns.select(1)
	await _wait(0.5)
	t.check(not _glass.busy and _guns.hands.shown and _guns.hands.visible, "the gun is in the hands")


func _up() -> void:
	await _ready_again()
	_glass.raise()
	await _wait(0.6)
	t.check(_glass.up and _glass.visible, "at the eyes")


func _key(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = OS.find_keycode_from_string(Binds.label("KeyO"))
	e.pressed = down
	_guns._unhandled_input(e)


func _wheel(up: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	_guns._unhandled_input(e)


func test_the_key_raises_and_lowers_them() -> bool:
	await _ready_again()
	_key(true)
	await _wait(0.6)
	t.check(_glass.up and not _guns.hands.visible, "the key is down: at the eyes, the gun is away")
	var m := tan(deg_to_rad(36.0)) / tan(deg_to_rad(_world.player.camera.fov / 2.0))
	t.check(absf(m - 8.0) < 0.05, "8 times larger: %.2f" % m)
	t.check(_glass.open_fields().is_equal_approx(Binoculars.fields(_glass._scale.size) / _glass._scale.size.y), "what is outside of the fields need not be drawn: %s" % _glass.open_fields())
	t.check(absf(_guns.sensitivity * 8.0 - 1.0) < 0.02, "the mouse is as much slower: %.3f" % _guns.sensitivity)
	t.check(_guns.aiming and _guns.move_factor < 0.6, "no sprint")
	_key(false)
	await _wait(0.6)
	t.check(not _glass.busy and not _glass.visible and _guns.hands.visible, "the key is up: the gun is back")
	t.equal(_glass.open_fields(), Vector2.ZERO, "and all is drawn")
	t.check(absf(_world.player.camera.fov - 72.0) < 0.01, "the usual field: %.2f" % _world.player.camera.fov)
	Options.opts.aimToggle = true
	_key(true)
	_key(false)
	await _wait(0.5)
	t.check(_glass.up, "with the option a press raises them …")
	_key(true)
	_key(false)
	t.check(not _glass.up, "… and the next one lowers them")
	Options.opts.aimToggle = false
	return true


func test_what_puts_them_away() -> bool:
	await _ready_again()
	var player := _world.player
	var cars := Vehicles.new()
	_world.add_child(cars)
	_world.modules[&"vehicles"] = cars
	var other := ThrowView.new(_guns.hands, _guns._throw_data)
	var nothing := func() -> void: pass
	var causes: Array[Array] = [
		["a hit", func() -> void: _guns.local.hurt(10, 1), nothing],
		["a death", func() -> void: _guns.local.hurt(900, 1), func() -> void: _guns.revive()],
		["a seat", func() -> void: cars.state = {"c": 0, "s": 1, "view": "fp"}, func() -> void: cars.state = {}],
		["the water", func() -> void: player.swims = true, func() -> void: player.swims = false],
		["a ladder", func() -> void: player.on_ladder = true, func() -> void: player.on_ladder = false],
		["a vault", func() -> void: player._vault = {"t": 0.0}, func() -> void: player._vault = {}],
		["the inventory", func() -> void: _guns.open_kit(), func() -> void: _guns.inventory.close()],
		["the world map", func() -> void: player.blind[&"map"] = true, func() -> void: player.blind.clear()],
		["the menu", func() -> void: _guns.always_active = false, func() -> void: _guns.always_active = true],
		["a throw", func() -> void: _guns.throw_view.start(0), func() -> void: _guns.throw_view.cancel(true)],
		["work of the hands", func() -> void: other.start(0); _guns.lend(other), func() -> void: other.cancel(true)],
		["another gun", func() -> void: _guns.select(2), nothing]]
	for cause in causes:
		await _up()
		cause[1].call()
		await _wait(0.1)
		t.check(not _glass.up, "%s lowers them" % cause[0])
		if cause[0] in ["the water", "a ladder", "a vault", "the world map", "the menu", "a seat", "a death"]:
			_glass.raise()
			t.check(not _glass.up, "%s: they stay down" % cause[0])
		if cause[0] == "a seat":
			t.check(not _glass.busy and _world.player.camera.fov == 72.0 and cars.seats._hip_fov == 72.0, "the seat has the usual field")
		cause[2].call()
		await _wait(0.5)
		t.check(not _glass.busy and _guns.hands.visible, "after %s the hands have the gun" % cause[0])
	_world.modules.erase(&"vehicles")
	cars.queue_free()
	return true


func test_no_shot_but_a_call() -> bool:
	await _up()
	var places: Array[Vector3] = []
	var note := func(at: Vector3) -> void: places.append(at)
	_glass.called.connect(note)
	_guns.ammo[1] = 20
	_guns.trigger(true)
	_guns.hold_aim(true)
	_guns.start_reload(1)
	_guns.grip(true)
	await _wait(0.4)
	t.check(_glass.up and _guns.ammo[1] == 20 and _guns._reload.is_empty() and _guns.aimed == 0.0 and not _guns.throw_view.active, "no shot, no reload, no sights, no grenade")
	_guns.trigger(false)
	_guns.hold_aim(false)
	t.check(places.size() == 1 and absf(places[0].z + WALL) < 0.01, "one call, at the wall: %s" % [places])
	_world.player.pitch = 1.0
	await _wait(0.1)
	_guns.trigger(true)
	_guns.trigger(false)
	t.equal(places.size(), 1, "the sky is no place for a call")
	_glass.called.disconnect(note)
	_world.player.pitch = 0.0
	_glass.lower()
	await _wait(0.5)
	_guns.trigger(true)
	_guns.trigger(false)
	t.equal(_guns.ammo[1], 19, "the hands are free: a shot")
	# they stop a reload that runs
	await _wait(0.3)
	_guns.start_reload(1)
	_glass.raise()
	t.check(_glass.up and _guns._reload.is_empty(), "the reload ends")
	return true


func test_the_wheel_stays_in_its_range() -> bool:
	await _up()
	var last := _glass.power
	var most := 0.0
	for up: bool in [true, false]:
		for i in 14:
			_wheel(up)
			for k in 3:
				await (t as SceneTree).process_frame
				most = maxf(most, absf(_glass.power - last))
				last = _glass.power
				t.check(_glass.power >= 4.0 and _glass.power <= 12.0, "the power %.2f" % _glass.power)
		await _wait(0.6)
		t.check(absf(_glass.power - (12.0 if up else 4.0)) < 0.05, "at its end: %.2f" % _glass.power)
	t.equal([_glass.up, _guns.current], [true, 1], "the wheel takes no other gun")
	for i in 4:
		_wheel(true)
	await _wait(0.6)
	return true


func test_the_place_in_the_middle() -> bool:
	await _up()
	var at := _glass.target()
	t.check(at and absf(at.distance - WALL) < 0.02 and absf(at.position.z + WALL) < 0.01, "the wall is %s m away: %s" % [WALL, at])
	_world.player.pitch = 0.6
	_world.player.yaw = PI
	await _wait(0.1)
	t.equal(_glass.target(), {}, "the sky")
	# no collision there: the ground of the territory, then the map of the heights
	var land := Land.new()
	var eye := _world.player.camera.global_position
	land.y = eye.y - 10.0
	_guns.view = Transform3D(Basis.looking_at(Vector3(300, -10, 0)), eye)
	_world.modules[&"territory"] = land
	at = _glass.target()
	t.check(at and absf(at.distance - Vector2(300, 10).length()) < 0.1, "the ground 300 m away: %s" % at)
	land.far = 100.0
	t.equal(_glass.target(), {}, "nobody knows that ground")
	var bytes := PackedByteArray()
	bytes.resize(10 + 2 * 200 * 20)
	for row: Array in [[0, 0], [2, -80], [4, 8], [6, 200], [8, 20]]:
		bytes.encode_s16(row[0], row[1])
	for i in 200 * 20:
		bytes.encode_s16(10 + 2 * i, roundi((land.y + BattleRelief.DATUM) * 10.0))
	var battles := Battles.new()
	battles.relief = BattleRelief.new(bytes)
	_world.modules[&"battles"] = battles
	at = _glass.target()
	t.check(at and absf(at.distance - 300.0) < 3.0, "the map knows it: %s" % at)
	for title: StringName in [&"territory", &"battles"]:
		_world.modules[title].free()
		_world.modules.erase(title)
	t.equal([Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD].map(Binoculars.bearing), [162, 252, 342, 72], "the bearings of the four sides")
	return true


func test_both_fields_are_whole_in_each_window() -> bool:
	for view: Vector2 in [Vector2(1920, 1080), Vector2(2520, 1080), Vector2(1440, 1080), Vector2(607, 1080)]:
		var f := Binoculars.fields(view)
		t.check(f.x + f.y <= view.x / 2.0 and f.x <= view.y / 2.0, "%s: whole" % view)
		t.check(f.x * 0.9 > f.y, "%s: the middle is clear" % view)
	var font := Glyphs.font(800)
	for letter in "0m°×—":
		t.check(font.has_char(letter.unicode_at(0)), "the letter %s" % letter)
	return true


func test_the_others_hear_of_it() -> bool:
	await _ready_again()
	var net := Net.new()
	_world.modules[&"net"] = net
	_players._net = net
	_glass.raise()
	_glass.raise()
	_glass.lower()
	_glass.lower()
	var acts := net.sent.filter(func(ev: Dictionary) -> bool: return ev.t == "act").map(func(ev: Dictionary) -> int: return ev.a)
	t.equal(acts, [Actor.ACTS.find("Glass"), Actor.ACTS.find("Unglass")], "up once, down once")
	t.equal([Actor.ACTS.size(), Actor.ACTS.slice(-4)], [12, ["Unpin", "Glass", "Unglass", "Pin4"]], "the numbers of the server")
	_players._net = null
	_world.modules.erase(&"net")
	net.free()
	return true


func test_another_player_holds_them_at_his_eyes() -> bool:
	await _start()
	var view := Actor.View.new()
	view.eye = Vector3(0, 1.6, 4)
	for row: Array in [[0, 1, false, false, 0.0], [0, 1, true, false, -0.3], [7, 0, false, true, 0.2], [7, 255, false, false, 0.5]]:
		var a := Actor.new(_world, _players.bodies, _players.guns, row[0])
		_world.add_child(a)
		a.set_weapon(row[1], Guns.default_mods(row[1]) if row[1] < 14 else [])
		var st := Actor.State.new()
		st.crouched = row[2]
		st.prone = row[3]
		st.pitch = row[4]
		st.yaw = 0.7
		var run := func(seconds: float) -> void:
			for i in int(seconds / FRAME):
				a.update(FRAME, st, view)
		run.call(0.6)
		a.do_act("Glass")
		run.call(0.6)
		var label := "look %d, gun %d" % [row[0], row[1]]
		t.check(a._glass != null and a.rests(), "%s: he has them" % label)
		var glass := a._glass.global_transform
		var look := Basis.from_euler(Vector3(st.pitch, st.yaw, 0))
		t.check((-glass.basis.z).angle_to(-look.z) < 0.03, "%s: they point where he looks: %.3f" % [label, (-glass.basis.z).angle_to(-look.z)])
		t.check(glass.origin.distance_to(a.bone_world("head").origin) < 0.2, "%s: at the eyes" % label)
		for side: String in ["l", "r"]:
			var palm := glass.affine_inverse() * a.bone_world("middle_01_" + side).origin
			t.check(palm.length() < 0.16 and signf(palm.x) == (1.0 if side == "r" else -1.0), "%s: the hand %s is at its side: %s" % [label, side, palm])
		# each end
		a.do_act("Unglass")
		run.call(0.6)
		t.check(a._glass == null and a.rests(), "%s: away" % label)
		a.do_act("Glass")
		run.call(0.1)
		if row[1] < 14:
			a.fire()
			t.check(a._glass == null, "%s: a shot ends it" % label)
			a.do_act("Glass")
			run.call(0.1)
		st.seat = "sit"
		run.call(0.1)
		t.check(a._glass == null, "%s: a seat ends it" % label)
		st.seat = ""
		run.call(0.1)
		a.do_act("Glass")
		run.call(0.1)
		a.die()
		t.check(a._glass == null, "%s: death ends it" % label)
		a.queue_free()
	# the own body is only a shadow: else the binoculars stand before the own eye
	var own := Actor.new(_world, _players.bodies, _players.guns, 0)
	own.shadow_only = true
	own.set_shadows(true)
	_world.add_child(own)
	own.do_act("Glass")
	var parts: Array = own._glass.find_children("*", "GeometryInstance3D", true, false)
	if own._glass is GeometryInstance3D:
		parts.append(own._glass)
	t.check(parts and parts.all(func(m: GeometryInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY), "the own binoculars are only a shadow")
	own.queue_free()
	return true
