class_name VehicleSeats
extends Node
## The own player in a vehicle (the seat part of main.js and game.js): the wheel of the seats, the keys, the three views, the
## look out of the window, the way in and out, the flight out of a crashing car.
##
## In a car the mouse turns the head against the car (`_yaw`, `_pitch`) or the camera of the outer views. The camera in a BTR has 4
## modes: `cabin` (the eye in the seat), `sight` (the sight of the guns: the seat of the gunner, or the right mouse button of the
## player who works the guns), `tp` (behind the hull) and `drone`. In `sight` and `tp` the look is free of the hull, and the turret
## comes after it. `port` = the lean key put the own gun into the firing port of the seat: the look stays in the angle of the port.

const JOLT_S := 0.16
const VIEWS: Array[String] = ["fp", "tp", "drone"]
const TO_PORT := 0.30                      ## s: the eye between the seat and the port
const REACH := 2.6                         ## m on the view
const BESIDE := 2.2                        ## m from the feet
const BOARD := 0.8                         ## s: the eye on its way into the seat
const BOARD_BTR := 1.15
const ALIGHT := 0.5
const MOVE_WAIT := 3.0                     ## s from the wish for another seat of the BTR to the answer of the server
const CREW := 3
const THROWN_REST := 1.0                   ## s that a thrown player lies
const THROWN_MAX := 6.0
const DOWN_EYE := 0.5                      ## m: his eye is this much lower
const SIGHT_ZOOM: Array[float] = [1.3, 4.0]     ## the 1PZ-2: wide and near
const CHASE := 10.5                        ## m: the camera behind the hull of a BTR
const CHASE_UP := 3.3
const OVER_ROOF := Vector2(3.0, 1.2)       ## m: a camera nearer than this to the middle of a car would be in it: it goes up to so much

var _jolt := Vector3.ZERO                ## the side, the power, s that are left
var vehicles: Node
var player: Player
var v: Vehicle                             ## null = on foot
var s := 0
var view := "fp"
var lean := false
var wheel := SeatWheel.new()
var wheel_of := -1                         ## the vehicle of the open wheel
var aim_held := false
var mode := ""                             ## of the camera in a BTR
var thrown := {}                           ## {c, age, rest}: he flew out of a crashing car
var keys: Dictionary[StringName, bool] = {}     ## so that a test can press them without a keyboard

var _last_view := "fp"
var _yaw := 0.0
var _pitch := 0.0
var _cam_yaw := 0.0
var _drone := 0.0
var _drone_h := 9.0
var _board := {}
var _alight := {}
var _moving := -INF
var _crew := Vector2.ZERO                  ## yaw, pitch in the world
var _way := Vector2.ZERO                   ## of the guns
var _head_back := false
var _pivot_y := 0.0
var _fov := 0.0
var _hip_fov := 0.0
var _down := 0.0
var _boom := CameraBoom.new()             ## the arm of the camera behind the vehicle and over it
var _mast := CameraBoom.new()             ## from the hull of a BTR up to the point that the arm begins at
var _port := 0.0                           ## 0 = the eye is at the seat, 1 = at the port
var _port_from := Vector2.ZERO             ## the look (yaw, pitch) that turns to the port
var _port_frame: PortFrame
var _own_body: Node3D
var _own_look := -1


func _init(module: Node) -> void:
	vehicles = module
	player = module.world.player
	name = "seats"
	process_priority = -4                     # after the view of the player, before the gun in his hands
	Binds.apply()                             # the keys are there before the menu
	var layer := CanvasLayer.new()
	layer.add_child(wheel)
	add_child(layer)
	_boom.indoors = _indoors


func state() -> Dictionary:
	if v == null:
		return {}
	return {"c": v.c, "s": s, "view": view if _board.is_empty() else "board", "lean": lean, "btr": v.kind.armour, "port": at_port()}


## What `Hud.aim_marks` needs of the seat, also on foot: `state` is empty while he comes out of a car or flies out of it.
func aim_state() -> Dictionary:
	return {"seat": s if v else -1, "view": view if v else "fp", "btr": crew() and not at_port(), "lean": lean, "works": works(), "zoom": sight_zoom(), "since": vehicles.guns.since_use,
		"moves": eye_moves() or not thrown.is_empty(), "wheel": wheel.open}


## In a BTR.
func crew() -> bool:
	return v != null and v.kind.armour


## The own gun is in the port of his seat.
func at_port() -> bool:
	return lean and crew()


## `way` of a shot (unit, in the world) inside the angle of the port.
func in_port(way: Vector3) -> Vector3:
	return v.port_gun(s, atan2(-way.x, -way.z), asin(clampf(way.y, -1.0, 1.0))).way


## He works the guns of a BTR.
func works() -> bool:
	return crew() and v.operator() == s


func boarding() -> bool:
	return not _board.is_empty()


## The eye goes into a seat or comes out of one: no gun in the picture, no shot.
func eye_moves() -> bool:
	return not _board.is_empty() or not _alight.is_empty() or vehicles.pulls.own != null or (crew() and _port != float(lean))


## Where the guns must point: what the turret of his BTR follows.
func gun_way() -> Vector2:
	return _way


## 1 = the sight is open, 2 = its near picture.
func sight_zoom() -> int:
	return (2 if aim_held else 1) if crew() and mode == "sight" else 0


func _busy() -> bool:
	var weapons: Node = vehicles.world.module(&"weapons")
	return weapons != null and bool(weapons.get("page_open"))


func _net() -> Node:
	return vehicles.world.module(&"net")


func _plays() -> bool:
	var net := _net()
	return net != null and net.mode == "play" and not vehicles.offline


func _alive() -> bool:
	var net := _net()
	return net == null or net.mode == "menu" or (net.mode == "play" and (net.alive or vehicles.offline))


# ---------------------------------------------------------------- the keys

func _unhandled_input(event: InputEvent) -> void:
	if not player.active or event.is_echo() or _busy():
		return
	if wheel.open and event is InputEventMouseMotion:
		wheel.move(event.relative)
		_take()
		return
	if event is InputEventMouseMotion:
		return
	if v == null and event.is_action_released("use"):
		var c: int = vehicles.work.release()
		if c >= 0 and not wheel.open:
			open_wheel(c)
			_take()
		return
	if wheel.open:
		if event.is_action_pressed("fire"):
			_pick(wheel.hover)
		elif event.is_action_pressed("wheel"):
			_pick(wheel.hover)
		elif event.is_action_released("wheel"):
			if wheel.moved():
				_pick(wheel.hover)
		elif event.is_action_pressed("aim") or event.is_action_pressed("use"):
			_close_wheel()
		elif event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_8:
			_pick(event.physical_keycode - KEY_1)
		else:
			return
		_take()
		return
	if v == null:
		if event.is_action_pressed("use") and thrown.is_empty() and not player.flies and _alive():
			var c := in_reach()
			if c >= 0 and not _asked_elsewhere():
				if not vehicles.work.begin(c) or vehicles.work.waits_for_wheel():
					open_wheel(c)
				_take()
		return
	if event.is_action_pressed("use"):
		leave()
	elif event.is_action_pressed("camera"):
		next_view()
	elif event.is_action_pressed("lights") and s == 0:
		v.set_lights(not v.lights)
	elif event.is_action_pressed("lean"):
		if crew() and s == 2:
			_head_back = not _head_back
		else:
			toggle_lean()
	elif crew() and not lean:
		if event.is_action_pressed("vehicle_gun"):
			vehicles.guns.next()
		elif event.is_action_pressed("reload"):
			vehicles.guns.reload()
		elif event.is_action_pressed("fire"):
			vehicles.guns.trigger(true)
		elif event.is_action_released("fire"):
			vehicles.guns.trigger(false)
		elif event.is_action_pressed("aim"):
			aim_held = not (Options.opts.aimToggle and aim_held)
		elif event.is_action_released("aim"):
			aim_held = aim_held and Options.opts.aimToggle
		elif event.is_action_pressed("wheel"):
			open_wheel(v.c)
		elif event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_5:
			move_seat(event.physical_keycode - KEY_1)
		elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP] and event.pressed:
			vehicles.guns.next()
		else:
			return
	elif s == 0 and event.is_action_pressed("reload"):
		pass                                  # the driver has no gun in the hand
	else:
		return
	_take()


func _take() -> void:
	get_viewport().set_input_as_handled()


func _held(action: StringName) -> bool:
	return keys.get(action, false) or (player.active and not _busy() and Input.is_action_pressed(action))


## The vehicle in reach of the use key: on the view, or beside the feet; −1 = none.
func in_reach() -> int:
	var eye := player.camera.global_position
	var c: int = vehicles.aimed(eye, -player.camera.global_basis.z, REACH)
	return c if c >= 0 else vehicles.near(player.position, BESIDE)


## Somebody to talk to, a dealer, a charge or a hole of the dead has the use key before a vehicle.
func _asked_elsewhere() -> bool:
	var eye := player.camera.global_position
	for title: StringName in [&"people", &"weapons", &"sectors"]:
		var module: Node = vehicles.world.module(title)
		var found: Dictionary = module.usable(eye, eye - player.camera.global_basis.z * Player.REACH) if module and module.has_method("usable") else {}
		if UseKey.before_vehicle(found):
			return true
	return false


## The wheel of the seats of vehicle `c`, on its first free seat.
func open_wheel(c: int) -> void:
	var to: Vehicle = vehicles.list[c]
	var picture := "btr" if to.kind.armour else "car"
	if to.st == 1:
		vehicles.note([{"icon": picture}, {"icon": "fire2", "cls": "bad"}])
	elif to.st == 2:
		vehicles.note([{"icon": picture, "cls": "ban"}])
	elif to.over > 0.0:
		var hud: Node = vehicles.world.module(&"hud")
		if hud:
			hud.note([{"icon": picture, "cls": "over"}], I18n.text("work.right"))
	elif to.flood > vehicles.FULL:
		vehicles.note([{"icon": "car"}, {"icon": "water"}])
	else:
		wheel_of = c
		var names: Array[String] = []
		for i in to.seats.size():
			names.append(I18n.text(to.kind.seat_names[i]))
		wheel.show_for(names, _sitters(to), to.kind.id, maxi(0, to.seats.find(0)), to.kind.plan)
		vehicles.sound("ui_click")


func _sitters(of: Vehicle) -> Array[String]:
	var players: Node = vehicles.world.module(&"players")
	var out: Array[String] = []
	for id in of.seats:
		out.append("" if id == 0 else players.name_of(id) if players else "#%d" % id)
	return out


func _close_wheel() -> void:
	wheel.close()
	wheel_of = -1


func _pick(i: int) -> void:
	var c := wheel_of
	_close_wheel()
	sit(c, i)


## The own player wants seat `to` of vehicle `c`.
func sit(c: int, to: int) -> void:
	if not vehicles.has_vehicle(c) or to < 0 or to >= vehicles.list[c].seats.size():
		return
	var t: Vehicle = vehicles.list[c]
	var inside := v == t
	if inside and to == s:
		return
	if t.seats[to]:
		vehicles.note([{"icon": "stand", "cls": "ban"}])
		return
	if inside:
		_moving = vehicles.clock()
	if _plays():
		_net().send({"t": "sit", "c": c, "s": to})
		return
	if v:
		v.set_seat(s, 0)
	t.set_seat(to, vehicles.me)
	_enter(t, to)


## The keys 1..5 in a BTR: the 3 seats of the crew, then the next free seat of the troops.
func move_seat(i: int) -> void:
	var to := i
	if i >= CREW:
		var n := v.seats.size() - CREW
		var from := s - CREW + 1 if s >= CREW else 0
		to = -1
		for k in n:
			var seat := CREW + (from + k) % n
			if v.seats[seat] == 0:
				to = seat
				break
		if to < 0:
			vehicles.note([{"icon": "stand", "cls": "ban"}])
			return
	sit(v.c, to)


## Key E in a vehicle: out.
func leave() -> void:
	if v == null:
		return
	_moving = -INF
	if v.locked():
		vehicles.note([{"icon": "closed", "cls": "ban"}, {"icon": "water"}, "%d%%" % floori(v.flood * 100.0)])
	elif _plays():
		_net().send({"t": "unsit"})
	else:
		v.set_seat(s, 0)
		_exit(false)


func next_view() -> void:
	if at_port():
		toggle_lean()
	view = VIEWS[(VIEWS.find(view) + 1) % VIEWS.size()]
	_last_view = view
	if view != "fp" and not crew():
		_pitch = clampf(_pitch, -0.3, 0.9)
		_cam_yaw = vehicles.yaw_of(v) + _yaw


## Out of the window of a car, or the gun into the port of a BTR, and back.
func toggle_lean() -> void:
	if crew():
		if not v.kind.ports.has(s) or not _board.is_empty():
			return
		lean = not lean
		view = "fp"
		_last_view = view
		aim_held = false
		vehicles.guns.trigger(false)
		vehicles.sound("bipod" if lean else "light_click", null)
		_tell_net()
		return
	if not v.kind.leans.has(s):
		return
	lean = not lean
	vehicles.lower_window(v.c, s, lean)
	if lean:
		_yaw = clampf(_yaw, _lean_side() - 1.75, _lean_side() + 1.75)


## The way out of the window of the own seat (rad, + = left).
func _lean_side() -> float:
	return -PI / 2.0 if v.kind.leans[s].x > 0.0 else PI / 2.0


## The mouse (and the recoil of a gun) turns the view; `Player.look` calls it.
func look(d_yaw: float, d_pitch: float) -> void:
	if wheel.open:
		return
	if v == null:                             # he flies out of a car or lies: he looks round
		player.yaw = wrapf(player.yaw + d_yaw, -PI, PI)
		player.pitch = clampf(player.pitch + d_pitch, -1.5, 1.5)
		return
	if view == "drone":
		_drone += d_yaw
		_drone_h = clampf(_drone_h - d_pitch * 6.0, 4.0, 20.0)
	elif at_port():
		var held := v.kind.ports[s].held(_yaw + d_yaw, _pitch + d_pitch)
		_yaw = held.x
		_pitch = held.y
	elif crew() and mode != "cabin":
		_crew.x = wrapf(_crew.x + d_yaw, -PI, PI)
		_crew.y = clampf(_crew.y + d_pitch, -0.35 if mode == "sight" else -0.9, 1.05)
	else:
		_yaw += d_yaw
		if crew():
			_yaw = wrapf(_yaw, -PI, PI)
			_pitch = clampf(_pitch + d_pitch, -1.2, 1.1)
		elif view == "tp":
			_pitch = clampf(_pitch + d_pitch, -0.3, 0.9)
		elif lean:
			_yaw = clampf(_yaw, _lean_side() - 1.75, _lean_side() + 1.75)
			_pitch = clampf(_pitch + d_pitch, -1.0, 1.2)
		else:
			_yaw = wrapf(_yaw, -PI, PI)
			_pitch = clampf(_pitch + d_pitch, -0.9, 0.6)


# ---------------------------------------------------------------- in and out

## The event `seat` of the server: seat `to` of `c` is now player `id`, 0 = free. `eject` = its player died or left.
func on_seat(c: int, to: int, id: int, eject: bool) -> void:
	var t: Vehicle = vehicles.list[c]
	var before := t.seats[to]
	t.set_seat(to, id)
	if before and before != id and before == vehicles.me and v == t:
		# from seat to seat in the BTR: the event of the new seat follows, he stays inside
		if not (t.kind.armour and not eject and vehicles.clock() - _moving < MOVE_WAIT):
			_exit(eject and not _net().alive)
	if id == vehicles.me and id:
		_moving = -INF
		_enter(t, to)
	if wheel.open and wheel_of == c:
		wheel.names_of(_sitters(t))


func _enter(t: Vehicle, to: int) -> void:
	var inside := v == t
	if v == null:
		_start_board(t, to)
	if v and lean:
		vehicles.lower_window(v.c, s, false)
	v = t
	s = to
	view = _last_view
	lean = false
	thrown = {}
	_alight = {}
	_port = 0.0
	_yaw = 0.0
	_pitch = 0.0
	_cam_yaw = vehicles.yaw_of(v)
	_drone = _cam_yaw
	aim_held = false
	if crew():
		_enter_crew(inside)
	_hip_fov = player.camera.fov if _hip_fov == 0.0 else _hip_fov
	player.seat = self
	player.leave_stance()
	player.set_solid(false)
	player.crouched = true
	_tell_net()
	_place()
	vehicles.seat_changed.emit(v.c, s)


## `keep` = he died in the seat: the respawn places him.
func _exit(keep: bool) -> void:
	if v == null:
		return
	var from := v
	if crew():
		player.yaw = _crew.x
		player.pitch = clampf(_crew.y, -1.5, 1.5)
	if lean:
		vehicles.lower_window(v.c, s, false)
	_board = {}
	_alight = {} if keep or view != "fp" else {"t": 0.0, "from": player.camera.global_position, "off": null}
	v = null
	lean = false
	vehicles.guns.trigger(false)
	player.seat = null
	player.set_solid(true)
	_end_view()
	if not keep:
		player.place(from.exit_point(s), player.yaw)
		player.velocity = from.velocity
		player.reset_physics_interpolation()
	player.stand_up()
	_tell_net()
	vehicles.seat_changed.emit(-1, -1)


## The own player flies out of a crashing car.
func on_throw(ev: Dictionary) -> void:
	var t: Vehicle = vehicles.list[int(ev.c)]
	var from := t.throw_point(int(ev.s), int(ev.way), VehicleKind.vec(ev.v))
	t.set_seat(int(ev.s), 0, true)
	if wheel.open and wheel_of == t.c:
		wheel.names_of(_sitters(t))
	if int(ev.id) == vehicles.me and v == t:
		throw_out(from)


func throw_out(from: Dictionary) -> void:
	if lean:
		vehicles.lower_window(v.c, s, false)
	thrown = {"c": v.c, "age": 0.0, "rest": 0.0}
	v = null
	lean = false
	_board = {}
	_end_view()
	player.leave_stance()
	player.set_solid(true)
	player.crouch_now()
	player.place(from.at, player.yaw)
	player.velocity = from.velocity
	player.reset_physics_interpolation()
	player.pitch = clampf(player.pitch, -1.5, 1.5)
	player.seat = self
	_tell_net()
	vehicles.seat_changed.emit(-1, -1)


## A zombie has him: he is out of the seat, and `CarPulls` moves him and his eye.
func let_go() -> void:
	if wheel.open:
		_close_wheel()
	if v:
		if lean:
			vehicles.lower_window(v.c, s, false)
		vehicles.guns.trigger(false)
		v.set_seat(s, 0, true)
	v = null
	lean = false
	_board = {}
	_alight = {}
	thrown = {}
	_down = 0.0
	_end_view()
	_tell_net()
	vehicles.seat_changed.emit(-1, -1)


func leave_all() -> void:
	if wheel.open:
		_close_wheel()
	if v:
		_exit(true)
	if thrown:
		thrown = {}
		player.seat = null


func _tell_net() -> void:
	var net := _net()
	if net:
		net.seated = v != null
		net.lean = lean


func _end_view() -> void:
	aim_held = false
	mode = ""
	_port = 0.0
	if _port_frame:
		_port_frame.visible = false
	_look_through(null)
	if _hip_fov > 0.0:
		player.camera.fov = _hip_fov
		_hip_fov = 0.0
	if _own_body:
		_own_body.visible = false


# ---------------------------------------------------------------- the frame

# without control: he flies and slides, and lies for a second
func _physics_process(dt: float) -> void:
	if thrown.is_empty():
		return
	var damping := exp(-6.0 * dt)
	if player.is_on_floor():
		player.velocity.x *= damping
		player.velocity.z *= damping
	else:
		player.velocity.y -= Player.GRAVITY * dt
	player.floor_snap_length = 0.0
	player.move_and_slide()
	player.on_floor = player.is_on_floor()
	thrown.age += dt
	thrown.rest += dt if player.on_floor else 0.0
	if thrown.rest > THROWN_REST or thrown.age > THROWN_MAX:
		thrown = {}
		player.seat = null
		player.stand_up()


## After the vehicles have their pose of this frame.
func update(dt: float) -> void:
	if wheel.open and not player.active:
		_close_wheel()
	if v == null:
		_show_hud()
		return
	if s == 0:
		var on := _plays() == false or _alive()
		var f := func(action: StringName) -> float: return 1.0 if on and _held(action) else 0.0
		var ambush: Node = vehicles.world.module(&"ambush")
		var chokes: bool = ambush != null and ambush.chokes      # in the fog the engine misses
		v.set_keys(0.0 if chokes else f.call(&"forward"), f.call(&"back"), f.call(&"brake"), f.call(&"left") - f.call(&"right"), f.call(&"handbrake") > 0.0)
		v.body.driven = v.is_mine() and v.st == 0
		v.horn = f.call(&"horn") > 0.0
	_place()
	_camera(dt)
	_move_jolt(dt)
	player.breathe(dt, v.head_under(s, lean))
	_tell_net()
	_show_body(dt)
	_show_hud()


## On foot, after the view of the player: he lies on the side after a flight, and his eye comes out of the car.
func _process(dt: float) -> void:
	if v:
		return
	_down = clampf(_down + (dt / 0.2 if thrown and _alive() else -dt / 0.6), 0.0, 1.0)
	if thrown:
		player.show_view(dt)
	if _down > 0.0:
		var k := smoothstep(0.0, 1.0, _down)
		player.camera.position.y = maxf(minf(0.3, player.camera.position.y), player.camera.position.y - DOWN_EYE * k)
		player.camera.rotation.z += k
	if _alight:
		_move_alight(dt)


## The feet at the seat, the look of the head and the velocity of the vehicle: what the server and the others get.
func _place() -> void:
	var at := v.seat_pose(s, lean)
	player.position = at.origin - Vector3(0, 0.43, 0)
	player.reset_physics_interpolation()
	player.velocity = v.velocity
	player.swims = false
	player.on_floor = true
	player.on_ladder = false
	if crew():                                    # the way of the guns, not of the camera
		player.yaw = _way.x
		player.pitch = clampf(_way.y, -1.5, 1.5)
	else:
		player.yaw = wrapf(vehicles.yaw_of(v) + _yaw, -PI, PI)
		player.pitch = _pitch


func _camera(dt: float) -> void:
	var camera := player.camera
	if crew():
		_crew_camera(dt)
		_look_through(v if mode in ["tp", "drone"] else null)
		return
	if view == "fp":
		_look_through(null)
		var turn := v.basis.orthonormalized() * Basis.from_euler(Vector3(_pitch, _yaw, 0) + _recoil_view())
		camera.global_transform = Transform3D(turn, v.eye(s, lean))
		if _board:
			_move_board(dt)
		return
	_board = {}
	var middle := v.position + Vector3.UP
	if view == "tp":
		var want: float = vehicles.yaw_of(v) + _yaw
		_cam_yaw = lerp_angle(_cam_yaw, want, 1.0 - exp(-4.0 * dt))
		var way := Vector3(0, 1.4 + 3.0 * sin(_pitch), 6.5).rotated(Vector3.UP, _cam_yaw)
		camera.global_position = _behind(middle, way, 0.5, dt)
	else:
		_drone += 0.25 * dt
		camera.global_position = _behind(middle, Vector3(14.0 * sin(_drone), _drone_h - 1.0, 14.0 * cos(_drone)), 0.5, dt)
	camera.look_at(middle)
	_look_through(v)


## The camera of an outer view: `way` from `middle`, or nearer when something solid is between; `least` (m) = never nearer than this.
func _behind(middle: Vector3, way: Vector3, least: float, dt: float) -> Vector3:
	var length := way.length()
	way /= length
	var room := maxf(least, _boom.reach(_space(), middle, way, length, v.body.get_rid(), dt))
	var at := middle + way * room
	if not crew() and room < OVER_ROOF.x:
		var up := OVER_ROOF.y * (1.0 - room / OVER_ROOF.x)
		var roof: Dictionary = vehicles.world.ray(at, at + Vector3.UP * (up + CameraBoom.BALL), CameraBoom.MASK & ~Chassis.LAYER)
		at.y += maxf(0.0, at.distance_to(roof.position) - CameraBoom.BALL) if roof else up
	return at


func _space() -> PhysicsDirectSpaceState3D:
	return vehicles.world.get_world_3d().direct_space_state


func _indoors(at: Vector3) -> bool:
	var map: Node = vehicles.world.module(&"map")
	return map != null and map.places != null and map.indoors(at)


## The camera has its place for this frame. The crowns between it and this vehicle open; null = it is not outside of the vehicle.
func _look_through(t: Vehicle) -> void:
	if t == null:
		_boom.reset()
		_mast.reset()
	var plants: Node = vehicles.world.module(&"plants")
	if plants == null or not plants.has_method("set_vehicle_seen"):
		return
	var at := player.camera.global_transform.affine_inverse() * (t.position + Vector3.UP) if t else Vector3.ZERO
	plants.set_vehicle_seen(Vector2(at.y, maxf(0.1, -at.z)) if t else Vector2.ZERO)


# the visual offset of a hit and of the gun
func _recoil_view() -> Vector3:
	var weapons: Node = vehicles.world.module(&"weapons")
	var off: Vector2 = weapons.view_offset if weapons else Vector2.ZERO
	return Vector3(off.y, off.x, 0)


# ---- the way of the eye into the seat and out of it: by the door, below the edge of the roof

func _start_board(t: Vehicle, to: int) -> void:
	_board = {}
	_alight = {}
	var side := float(Ride.side_of(to))
	var inverse := t.transform.affine_inverse()
	var from := inverse * player.camera.global_transform
	if _last_view != "fp":
		return
	if t.kind.armour:                             # through the hatch over the crew, or the door in the side
		if from.origin.length() < 7.0:
			_board = {"t": 0.0, "from": from, "door": t.door_point(to), "time": BOARD_BTR}
	elif from.origin.x * side > 0.7 and from.origin.length() < 4.0:
		_board = {"t": 0.0, "from": from, "side": side, "time": BOARD}


func _move_board(dt: float) -> void:
	_board.t += dt
	var k := minf(1.0, _board.t / _board.time)
	var e := k * k * (3.0 - 2.0 * k)
	var camera := player.camera
	var to := v.transform.affine_inverse() * camera.global_transform
	var door: Vector3 = _board.get("door", Vector3(1.05 * _board.get("side", 1.0), to.origin.y, to.origin.z + 0.1))
	var from: Transform3D = _board.from
	var at := from.origin * (1.0 - e) * (1.0 - e) + door * 2.0 * e * (1.0 - e) + to.origin * e * e
	var turn := from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), e)
	camera.global_transform = v.transform * Transform3D(Basis(turn), at)
	if k == 1.0:
		_board = {}


func _move_alight(dt: float) -> void:
	var camera := player.camera
	if _alight.off == null:
		_alight.off = _alight.from - camera.global_position
	_alight.t += dt
	var k := minf(1.0, _alight.t / ALIGHT)
	var e := 1.0 - k * k * (3.0 - 2.0 * k)
	var off: Vector3 = _alight.off
	camera.global_position += Vector3(off.x * e, off.y * (1.0 - smoothstep(0.35, 1.0, k)), off.z * e)
	if k == 1.0 or off.length_squared() > 6.0:
		_alight = {}


# ---------------------------------------------------------------- the crew of a BTR

func _mode_now() -> String:
	if at_port():
		return "port"
	if view == "drone":
		return "drone"
	if works() and _board.is_empty() and (aim_held or (s == 2 and view == "fp" and not _head_back)):
		return "sight"
	return "tp" if view == "tp" else "cabin"


# the look goes along the turret, or as the seat stands; from another seat the camera behind the hull stays
func _enter_crew(inside: bool) -> void:
	mode = ""
	_head_back = false
	if inside and view != "fp":
		return
	_crew = Vector2(vehicles.yaw_of(v) + v.facing(s), v.turret_pitch if s == 2 else 0.0)
	_way = _crew


# which way the camera looks changes its frame with the mode; the picture must not turn
func _crew_frame() -> void:
	var to := _mode_now()
	if to == mode:
		return
	if to == "cabin":
		_yaw = wrapf(_crew.x - vehicles.yaw_of(v), -PI, PI)
		_pitch = clampf(_crew.y, -1.2, 1.1)
	elif to == "port":
		_port_from = Vector2(wrapf(_crew.x - vehicles.yaw_of(v), -PI, PI), _crew.y)
		_yaw = v.kind.ports[s].middle
		_pitch = 0.0
	elif to == "sight":
		if mode == "tp":                          # the same target stays in the middle
			_crew = _way
		_crew.y = clampf(_crew.y, -0.35, 1.05)
	elif to == "tp":
		if mode != "sight":
			_crew.y = minf(_crew.y, -0.06)
		_pivot_y = v.position.y
	mode = to


## A hit moves the picture for a moment, not the aim: a dip of the nose and a roll to the side of the hit (−1 left, 1 right).
func jolt(side: float, power: float) -> void:
	_jolt = Vector3(side, maxf(power, _jolt.y if _jolt.z > 0.0 else 0.0), JOLT_S)


func _move_jolt(dt: float) -> void:
	if _jolt.z <= 0.0 or v == null:
		return
	_jolt.z -= dt
	var part := 1.0 - maxf(0.0, _jolt.z) / JOLT_S
	var k := _jolt.y * sin(PI * part) * (1.0 - 0.5 * part)
	if mode != "sight" and not (s != 0 and aim_held):
		player.camera.rotate_object_local(Vector3.RIGHT, deg_to_rad(-0.7) * k)
		player.camera.rotate_object_local(Vector3.BACK, deg_to_rad(-0.4) * k * _jolt.x)


func _crew_camera(dt: float) -> void:
	_crew_frame()
	_port = move_toward(_port, float(lean), dt / TO_PORT)
	if mode != "cabin":                           # the camera key on the way into the seat
		_board = {}
	var camera := player.camera
	var start := v.position
	if mode == "drone":
		_drone += 0.2 * dt
		camera.global_position = _behind(v.position + Vector3(0, 1.2, 0), Vector3(22.0 * sin(_drone), 4.8 + _drone_h, 22.0 * cos(_drone)), 1.2, dt)
		camera.look_at(v.position + Vector3(0, 1.2, 0))
	elif mode == "cabin" or mode == "port":
		var k := smoothstep(0.0, 1.0, _port)
		var look_now := Vector2(lerp_angle(_port_from.x, _yaw, k), lerpf(_port_from.y, _pitch, k)) if mode == "port" else Vector2(_yaw, _pitch)
		var at := v.eye(s, false).lerp(v.eye(s, true), k) if k > 0.0 else v.eye(s, false)
		camera.global_transform = Transform3D(v.basis.orthonormalized() * Basis.from_euler(Vector3(look_now.y, look_now.x, 0) + (_recoil_view() if mode == "port" else Vector3.ZERO)), at)
		if _board:
			_move_board(dt)
		var ahead := -camera.global_basis.z
		_crew = Vector2(atan2(-ahead.x, -ahead.z), asin(clampf(ahead.y, -1.0, 1.0)))
	else:
		camera.global_basis = Basis.from_euler(Vector3(_crew.y, _crew.x, 0))
		var ahead := -camera.global_basis.z
		if mode == "sight":
			camera.global_position = v.turret_point(v.kind.sight_at, true) + vehicles.guns.shake() * 0.4
			start = camera.global_position
		else:                                     # the springs of the hull do not shake the picture
			_pivot_y += (v.position.y - _pivot_y) * (1.0 - exp(-9.0 * dt))
			start = Vector3(v.position.x, _pivot_y + 1.2, v.position.z)
			start.y += _mast.reach(_space(), start, Vector3.UP, CHASE_UP - 1.2, v.body.get_rid(), dt)      # under a roof it is lower
			camera.global_position = _behind(start, -ahead * CHASE, 1.2, dt) + vehicles.guns.shake()
	# the guns go to what the line of sight meets behind the own hull
	if works() and _board.is_empty() and mode != "drone":
		_way = vehicles.guns.aim(v, start if mode not in ["cabin", "port"] else camera.global_position, -camera.global_basis.z)
	elif mode != "drone":
		_way = _crew
	_show_port()
	_zoom(dt)


## The port round the picture, when the eye is there.
func _show_port() -> void:
	var on := at_port() and _port > 0.7
	if on and _port_frame == null and vehicles.models.btr_parts:
		_port_frame = PortFrame.new(vehicles.models)
		player.camera.add_child(_port_frame)
	if _port_frame:
		_port_frame.visible = on
		if on:
			_port_frame.turn(Vector2(_yaw - v.kind.ports[s].middle, _pitch))


func _zoom(dt: float) -> void:
	var to := _hip_fov
	if mode == "sight":
		to = 2.0 * rad_to_deg(atan(tan(deg_to_rad(_hip_fov / 2.0)) / SIGHT_ZOOM[1 if aim_held else 0]))
	_fov = _hip_fov if _fov == 0.0 else _fov
	_fov += (to - _fov) * (1.0 - exp(-14.0 * dt))
	if absf(_fov - to) < 0.05:
		_fov = to
	player.camera.fov = _fov


# ---------------------------------------------------------------- what he sees

## The own body in the vehicle, for the views from outside.
func _show_body(dt: float) -> void:
	var players: Node = vehicles.world.module(&"players")
	if view == "fp" or players == null or players.bodies == null:
		if _own_body:
			_own_body.visible = false
		return
	var net := _net()
	var which: int = net.look if net else 0
	if _own_look != which:
		if _own_body:
			_own_body.queue_free()
		_own_body = players.body(which)
		players.add_child(_own_body)
		_own_look = which
	var st := Actor.State.new()
	st.velocity = v.velocity
	st.pitch = player.pitch
	RemotePlayer.seat_state(vehicles, st, v.c, s, lean, player.yaw, false)
	var weapons: Node = vehicles.world.module(&"weapons")
	var w: int = net.weapon if net and s != 0 and not crew() else 255
	(_own_body as Actor).set_weapon(w, players._own_mods(w) if w != 255 else [])
	(_own_body as Actor).set_armor(weapons != null and float(weapons.armor) > 0.0)
	var eye := Actor.View.new()
	eye.eye = player.camera.global_position
	eye.planes = player.camera.get_frustum()
	(_own_body as Actor).update(dt, st, eye)


func _show_hud() -> void:
	var hud: Node = vehicles.world.module(&"hud")
	if hud == null or not hud.has_method("car"):
		return
	if v == null or not _alive():
		hud.car({})
		hud.crew({})
		hud.sight(0)
		hud.fumes(0.0)
		return
	hud.fumes(v.fumes if crew() and view == "fp" else 0.0)
	if not crew():
		hud.car(v.hud(), s, v.seats, v.lights, v.c, v.locked())
		return
	var h := v.hud()
	h.merge({"id": v.c, "s": s, "ids": v.seats, "lights": v.lights, "turret": v.turret_yaw, "look": _crew.x - vehicles.yaw_of(v), "pitch": v.turret_pitch, "fires": works(), "port": 0 if not v.kind.ports.has(s) else 2 if at_port() else 1,
		"gun": vehicles.guns.gun, "belts": vehicles.guns.belts(v), "swims": v.body.wade > 1.1 or vehicles.water_depth(v.position) > 1.1})
	hud.crew(h)
	hud.sight(sight_zoom())
