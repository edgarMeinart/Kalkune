class_name Vehicle
extends Node3D
## One vehicle as this page shows it: its picture, seats, damage, doors, panes and turret. `body` is it in the physics. The
## transform of this node is the drawn pose: of the physics for a vehicle of this page, of the time line for the others.
##
## Panes: 0 windshield, 1 rear window, 2..5 the doors FL FR RL RR. Wheels FL FR RL RR. Seats: 0 driver, 1 front right, 2 rear
## left, 3 rear middle, 4 rear right; those of the BTR are in vehicle_kind.gd.

const FUMES_SHOT := 0.05                    ## a magazine makes the hull grey …
const FUMES_S := 7.0                         ## … and the fan takes it out
const MAX_DENTS := 8                         ## as the server
const LOST_WINDSHIELD := 1 << 4
const WINDOW_DROP := 0.45
const DOOR_SWING := 1.22
const DOOR_LIFE := 10.0                      ## s: a door that flew off leaves the physics
const SEAT_MOVE := 0.12                      ## s: a player who left a seat and has another one of the same BTR by then only moved
const BROKEN := 30.0                         ## hp: with so little a car does not drive (`BROKEN` of mounts.rs: fists leave so much)
const RISES_S := 1.3                        ## players put it back on its wheels
const CALM_S := 4.0                         ## after a Brute its landing is no crash
const LIMP := 0.4                            ## of its hp: with less the engine smokes, also that of a wreck
const SKIN_FAR := 60.0                       ## m: nearer than this a mark on a BTR lies on its plates
const YAW_RATE := PI / 3.0                   ## rad/s: the turret
const PITCH_RATE := PI / 4.0
const PITCH_MIN := -PI / 45.0
const PITCH_MAX := PI / 3.0

class Door:
	var title: String
	var node: Node3D                         ## null in a BTR without its picture
	var hinge: Vector3
	var axis: Vector3
	var swing: float
	var rest := Basis.IDENTITY
	var a := 0.0
	var target := 0.0
	var close := NAN                         ## s until it closes
	var hold := NAN                          ## `hold_door` before it opened
	var lost := false

class Pane:
	var gone := false
	var crack := false
	var drop := 0.0
	var target := 0.0

var c: int
var base := false                            ## it comes and goes: a car of a base (`cbase`), a parked vehicle (`cpark`) …
var off := false                             ## … that is not there now
var loaded := false                          ## the car of a convoy: boxes on its roof, and the server drives it
var kind: VehicleKind
var body: Chassis
var vehicles: Node                           ## the module
var home := [0.0, 0.0, 0.0, 0.0]
var auth := 0
var seats: Array[int] = []
var hp := 0.0
var flat := 0
var glass := 0
var st := 0                                  ## 0 drives, 1 burns, 2 wreck
var lights := false
var horn := false
var over := 0.0                              ## s of the page clock: it explodes then; 0 = it stands
var burn_until := 0.0
var dents: Array[Dent] = []
var lost := 0
var doors: Dictionary[String, Door] = {}
var panes: Array[Pane] = []
var velocity := Vector3.ZERO
var susp: Array[float] = []
var steer := 0.0
var rpm := 0.0
var gear := 1
var pedal := 0.0
var engine_on := false
var braking := false
var handbrake := false
var reverse := false
var stalled := false
var asleep := true
var fuel := INF                              ## s that the engine still runs; INF = nobody counts
var flood := 0.0
var deep := false
var track := PoseTrack.new()
var spin: Array[float] = []
var arms: Array[int] = []                    ## the rounds of the two guns of a BTR
var arms_end: Array[float] = [0.0, 0.0]
var turret_yaw := 0.0
var turret_pitch := 0.0
var turret_moves := 0.0
var recoil: Array[float] = [0.0, 0.0]
var materials: Dictionary[String, ShaderMaterial] = {}
var effects: VehicleEffects
var dash: Dash.Face
var rest_sent := false
var flood_sent := 0.0
var deep_sent := false
var flood_t := 0.0
var runs: Dictionary[int, float] = {}        ## when it ran over a player (his number) or a zombie (−1 − its number)
var crowd: Array[float] = []                 ## the times of the last quick hits of zombies with the nose
var stains := 0                              ## of blood on it
var wakes: Dictionary[int, float] = {}
var bases: Array[Vector2] = []               ## of the wheels: a dent moves them

var _models: VehicleModels
var _model: CarModel                         ## null for the BTR
var fumes := 0.0                             ## 0..1: the smoke of the shots in the hull of a BTR
var _rock := Vector2.ZERO                    ## the blows of the dead rock the car: rad, rad/s (only the picture)
var gun_broken := false                      ## a Brute broke the gun of the BTR: it does not turn and does not fire
var _bent := 0                               ## how the barrel hangs: 1 aside over the deck, 2 down beside the hull
var _whole_guns: Mesh
var _rising := {}                            ## {from, to, t}: hands put it up
var _handled := false
var _shell: TriangleMesh                     ## for the bullets; null = make it at the next shot
var _wheels: Array[Node3D] = []
var _steering: Node3D
var _steer_axis := Vector3.BACK
var _steer_rest := Basis.IDENTITY
var _turret: Node3D
var _guns: Node3D
var _needles: Array[Node3D] = [null, null]
var _needle_rest: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _whole: MeshInstance3D
var _body_mesh: MeshInstance3D
var _idle := 0.0
var _load: Node3D                            ## the boxes of a convoy
var _ground := Vector3.ZERO                  ## of a convoy against the road of the server: up, pitch, roll
var _far := INF                              ## m to the eye at the last update
var _box: Object                             ## its box in the garages
var _box_at := Vector3.INF
var _skipped := 0.0
var _skins: Array[Array] = []                ## [node, surface, material number] of a BTR
var _panes_dirty := true
var _moved: Array[Array] = []                ## players who left a seat of the BTR: [id, seat, s]
var _flying: Array[Dictionary] = []


func _init(module: Node, models: VehicleModels, number: int, k: VehicleKind) -> void:
	c = number
	kind = k
	vehicles = module
	_models = models
	name = "vehicle_%d" % number
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	hp = k.hp
	seats.resize(k.seats.size())
	spin.resize(k.wheels.size())
	bases = k.wheels.duplicate()
	for i in k.wheels.size():
		susp.append(k.connect_y - k.radius)
	body = Chassis.new(k, number, module)
	effects = VehicleEffects.new(self)
	if not k.armour:
		_model = models.cars[k.id]
		_dress_car()
	else:
		arms = [50, 250]
		for list in k.doors_of:
			for title: String in list:
				if not doors.has(title):
					var h: Dictionary = k.meta.hinges[title]
					var d := Door.new()
					d.title = title
					d.hinge = VehicleKind.vec(h.origin)
					d.axis = VehicleKind.vec(h.axis).normalized()
					d.swing = h.openRad
					doors[title] = d
		_shell = models.btr_shell
		if models.btr_parts:
			dress_btr()


# ---------------------------------------------------------------- the picture

func _mesh(part: VehicleModels.Part, material: Material, shadow := true, far := 0.0) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = part.mesh
	out.material_override = material
	if not shadow:
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.visibility_range_end = far
	return out


func _dress_car() -> void:
	var parts := _model.parts
	materials = _model.materials(c)
	_whole = _mesh(parts.whole, materials.body)
	add_child(_whole)
	_body_mesh = _mesh(parts.body, materials.body)
	add_child(_body_mesh)
	add_child(_mesh(parts.lamp_front, materials.lamp_front, false))
	add_child(_mesh(parts.lamp_rear, materials.lamp_rear, false))
	var pane_node := _mesh(parts.glass, materials.glass, false)
	pane_node.sorting_offset = 0.5
	add_child(pane_node)
	for i in CarModel.PANES:
		panes.append(Pane.new())
		panes[i].gone = _model.panes[i] == null
	for title in _model.doors:
		var d := Door.new()
		d.title = title
		d.hinge = parts[title].hinge
		d.axis = parts[title].axis
		d.swing = -DOOR_SWING if title.ends_with("L") else DOOR_SWING
		if d.hinge.z > _model.door_boxes[title].get_center().z:      # the hinge at its rear edge
			d.swing = -d.swing
		d.node = _mesh(parts[title], materials.body)
		add_child(d.node)
		doors[title] = d
	for w in VehicleModels.WHEELS:
		var node := _mesh(parts["wheel_" + w], materials.wheel)
		_wheels.append(node)
		add_child(node)
	_steering = _mesh(parts.steering, materials.wheel, false, 40.0)      # a dent does not reach it
	_steer_axis = parts.steering.axis
	add_child(_steering)
	if parts.has("dash_face"):
		dash = Dash.Face.new(_model)
		add_child(dash)
	_show_whole()


## The file of the BTR is here.
func dress_btr() -> void:
	for title in _models.btr_parts:
		_btr_node(title)
	for i in 8:
		_wheels.append(find_child("btr_wheel_%d" % i, true, false))
	_turret = find_child("btr_turret", true, false)
	_guns = find_child("btr_guns", true, false)
	_steering = find_child("btr_steer", true, false)
	_steer_rest = _steering.basis
	for i in 2:
		_needles[i] = find_child(["needle_speed", "needle_rpm"][i], true, false)
		_needle_rest[i] = _needles[i].basis
	for title in doors:
		doors[title].node = find_child(title, true, false)
		doors[title].rest = doors[title].node.basis
	for lamp: String in ["lamp_front", "lamp_rear"]:
		materials[lamp] = find_child(lamp, true, false).get_surface_override_material(0)
	_whole = find_child(VehicleModels.BTR_WHOLE, true, false)
	_body_mesh = find_child("btr_hull", true, false)
	_show_whole()
	if st == 2:
		_burnt_look(true)


## With all doors shut the hull and the doors are one mesh.
func _show_whole() -> void:
	if _whole == null:
		return
	var shut := true
	for title in doors:
		shut = shut and doors[title].a == 0.0 and not doors[title].lost
	_whole.visible = shut
	_body_mesh.visible = not shut
	for title in doors:
		if doors[title].node:
			doors[title].node.visible = not shut and not doors[title].lost


func _btr_node(title: String) -> MeshInstance3D:
	var had := find_child(title, true, false)
	if had:
		return had
	var part: VehicleModels.Part = _models.btr_parts[title]
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = part.mesh
	node.transform = Transform3D(part.basis, part.hinge)
	var inside := true
	for i in part.materials.size():
		var material := _models.btr_material_name(part.materials[i])
		var own := material.contains("lamp")
		inside = inside and (material.ends_with("_enamel") or material.ends_with("_gear") or material.ends_with("_dash"))
		node.set_surface_override_material(i, _models.btr_material(part.materials[i], false, own))
		if material.contains("glass") or own:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not own:
			_skins.append([node, i, part.materials[i]])
	if inside:                                # the cabin behind the small windows
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 25.0
	var parent: String = _models.btr_children.get(title, "btr")
	(self if parent == "btr" else _btr_node(parent)).add_child(node)
	return node


# ---------------------------------------------------------------- who has it

func is_mine() -> bool:
	return body.mine


func driver_here() -> bool:
	return seats[0] != 0 and seats[0] == vehicles.me


func turned_over() -> float:
	return basis.y.y


## At its home, or at `at`; whole.
func put_home() -> void:
	body.settling = true
	put(Transform3D(Basis(Vector3.UP, home[3]), Vector3(home[0], home[1] + 0.02, home[2])))


## A car of a base goes: it waits far under the map.
func put_off() -> void:
	mend()
	effects.stop_all()
	seats.fill(0)
	st = 0
	asleep = true
	off = true
	if loaded:
		set_load(false)
	visible = false
	body.settling = false
	put(Transform3D(Basis.IDENTITY, Vector3(20.0 * c, -1000.0, 0)))


## Nothing of it changes: it is off, or it rests far from the eye.
func still() -> bool:
	return off or (base and asleep and _idle > 1.5 and _far > 80.0 and not is_mine())


## The colour of the body.
func paint(color: Color) -> void:
	var linear := color.srgb_to_linear()
	materials.body.set_shader_parameter("painted", true)
	materials.body.set_shader_parameter("coat", Vector3(linear.r, linear.g, linear.b))


func put(at: Transform3D) -> void:
	velocity = Vector3.ZERO
	transform = at
	track.reset(at)
	body.put(at)


## `quiet` = no door opens (the player flew out).
func set_seat(s: int, id: int, quiet := false) -> void:
	if s < 0 or s >= seats.size():
		return
	var before := seats[s]
	seats[s] = id
	if s == 0:
		if id != vehicles.me:                 # the pedals of the own driver
			body.driven = false
			set_keys(0.0, 0.0, 0.0, 0.0, false)
			horn = horn and id != 0
		if id:
			rest_sent = false
			body.wake()
		if id and id == vehicles.me and st == 0:
			vehicles.sound(kind.sounds.start, position)
		if id == 0:
			if before and st == 0 and kind.sounds.has("stop"):
				vehicles.sound(kind.sounds.stop, position)
			set_keys(0, 0, 0, 0, false)
			horn = false
	if quiet or before == id:
		return
	if not kind.armour:
		open_door(s, 0.35)
	elif id == 0:
		_moved.append([before, s, SEAT_MOVE])
	else:                                     # from seat to seat inside: only one who does not come to another seat used the hatch
		for m in _moved:
			if m[0] == id:
				_moved.erase(m)
				return
		open_door(s, 1.1)


func set_keys(throttle: float, back: float, only_brake: float, steer_key: float, hand: bool) -> void:
	body.throttle = throttle
	body.back = back
	body.only_brake = only_brake
	body.steer_key = steer_key
	body.hand_key = hand
	if throttle or back or only_brake or steer_key:
		body.wake()


func open_door(s: int, hold: float) -> void:
	var opened := false
	for title: String in kind.doors_of[s]:
		var d := doors[title]
		if d.lost:
			continue
		d.target = 1.0
		d.close = hold if is_nan(d.hold) else d.hold
		d.hold = NAN
		opened = true
	if opened:
		vehicles.sound(kind.sounds.open, position)


## The door of seat `s` stays open for `seconds`; also when it opens only after this call in the same frame.
func hold_door(s: int, seconds: float) -> void:
	for title: String in kind.doors_of[s]:
		var d := doors[title]
		if is_nan(d.close):
			d.hold = seconds
		else:
			d.close = seconds


## The water holds the doors: deep water, the cabin not full yet.
func locked() -> bool:
	return not kind.swims and deep and flood < 1.0 and (vehicles.offline or auth != 0)


# ---------------------------------------------------------------- damage

func break_pane(i: int, at: Variant = null, way := Vector3.ZERO) -> void:
	if i < 0 or i >= panes.size() or panes[i].gone:
		return
	var p := panes[i]
	var place: Vector3 = at if at != null else transform * _model.pane_middle[i]
	if i == 0:                                # the laminated windshield cracks and stays; bullets go through
		if at != null:
			effects.crack(place, -way if way else -basis.z, not p.crack)
		p.crack = true
		vehicles.sound("glass_break", place, 0.6)
		return
	_shatter(p, place, way)


func _shatter(p: Pane, at: Vector3, way := Vector3.ZERO) -> void:
	p.gone = true
	_idle = 0.0                               # a parked car shows it now, not half a second after the sound
	_panes_dirty = true
	effects.shards(at, way)
	vehicles.sound("glass_break", at)
	vehicles.sound("glass_shards", at, 1.0, 0.25)


func set_damage(ev: Dictionary) -> void:
	hp = ev.get("hp", hp)
	if ev.has("glass"):
		var bits := int(ev.glass)
		for i in panes.size():
			if (bits >> i) & 1 and not (glass >> i) & 1:
				break_pane(i)
		glass = bits
	if ev.has("flat"):
		var bits := int(ev.flat)
		for i in kind.wheels.size():
			if (bits >> i) & 1 and not (flat >> i) & 1:
				_idle = 0.0
				vehicles.sound("tire_burst", transform * Vector3(kind.wheels[i].x, kind.wheel_radius(i), kind.wheels[i].y))
		flat = bits
	_tell_body()


# what the physics must know of the damage
func _tell_body() -> void:
	body.flat = flat
	body.wreck = st == 2
	body.broken = broken()
	body.open = lost != 0 or glass != 0 or panes.any(func(p: Pane) -> bool: return p.drop > 0.5)


func add_dent(d: Dent) -> void:
	if dents.size() >= MAX_DENTS or kind.armour:
		return
	dents.append(d)
	_show_dents()
	for i in bases.size():
		var at := Vector3(bases[i].x, kind.wheel_radius(i), bases[i].y)
		var to := d.bend(at)
		bases[i] += 0.6 * Vector2(to.x - at.x, to.z - at.z)
	_bend_hulls()
	_shell = null
	effects.drop_marks()


func _show_dents() -> void:
	VehicleModels.show_dents(materials, dents)
	if dash:
		dash.bend(dents)


func _bend_hulls() -> void:
	var list: Array[PackedVector3Array] = []
	for h in kind.hulls:
		list.append(Dent.bend_all(dents, h) if dents else h)
	body.set_hulls(list)


## The parts of `mask` are gone (bits 0..3 the doors, 4 the windshield); `fly` = they go now, at a crash with `speed` m/s.
func set_lost(mask: int, fly: bool, speed := 17.0) -> void:
	var fresh := mask & ~lost
	if fresh == 0:
		return
	lost |= mask
	if fresh & LOST_WINDSHIELD and panes and not panes[0].gone:
		if fly:
			_shatter(panes[0], transform * _model.pane_middle[0], basis * Vector3(0, 0.5, -2))
		panes[0].gone = true
		effects.drop_marks()
	for i in 4:
		if (fresh >> i) & 1 == 0 or panes.is_empty():
			continue
		if fly:
			break_pane(i + 2)
		panes[i + 2].gone = true
		if not doors.has(VehicleModels.DOORS[i]):
			continue
		var d := doors[VehicleModels.DOORS[i]]
		if fly:
			_fly_door(d, speed)
		d.lost = true
		_show_whole()
	_panes_dirty = true
	if fresh & 15:
		_shell = null
	_tell_body()


func _fly_door(d: Door, speed: float) -> void:
	var out := basis.x * signf(d.hinge.x)
	var box := _model.door_boxes[d.title]
	var leaf := RigidBody3D.new()
	leaf.collision_layer = 32
	leaf.collision_mask = Site.LAYER_WORLD | Chassis.LAYER_SHELL
	leaf.mass = 22.0
	leaf.linear_damp = 0.05
	leaf.angular_damp = 0.4
	leaf.continuous_cd = true
	leaf.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	leaf.set_meta("surface", "metal")
	leaf.add_child(Chassis._box(AABB(box.position - box.get_center(), box.size)))
	var mesh := _mesh(_model.parts[d.title], materials.body.duplicate())      # later dents do not reach it
	mesh.position = -box.get_center()
	leaf.add_child(mesh)
	vehicles.add_child(leaf)
	var at := transform * _door_pose(d) * Transform3D(Basis.IDENTITY, box.get_center())
	leaf.global_transform = at.translated(out * 0.3)
	leaf.linear_velocity = velocity + out * (3.0 + 0.25 * speed) + Vector3(0, 2, 0)
	leaf.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	leaf.reset_physics_interpolation()
	_flying.append({"body": leaf, "t": 0.0})


func _move_doors_that_fly(dt: float) -> void:
	for f in _flying:
		if f.t > DOOR_LIFE:
			continue
		f.t += dt
		if f.body.sleeping or f.t > DOOR_LIFE:
			f.t = INF
			f.body.freeze = true
			f.body.collision_layer = 0
			f.body.collision_mask = 0


## Whole again, with all its parts.
func mend() -> void:
	for f in _flying:
		f.body.queue_free()
	_flying.clear()
	var bent := not dents.is_empty()
	dents.clear()
	lost = 0
	for title in doors:
		var d := doors[title]
		d.lost = false
		d.a = 0.0
		d.target = 0.0
		d.close = NAN
		d.hold = NAN
		if d.node:
			d.node.transform = _door_pose(d)
	_show_whole()
	_idle = 0.0
	for i in panes.size():
		var p := panes[i]
		p.gone = _model.panes[i] == null
		p.crack = false
		p.drop = 0.0
		p.target = 0.0
	_panes_dirty = true
	if bent:
		_show_dents()
		_bend_hulls()
	bases = kind.wheels.duplicate()
	fuel = INF
	if not kind.armour:
		_shell = null
	over = 0.0
	flood = 0.0
	flood_sent = 0.0
	deep = false
	deep_sent = false
	stalled = false
	body.renew()


func _burnt_look(on: bool) -> void:
	if not kind.armour:
		for title: String in ["body", "wheel", "glass"]:
			materials[title].set_shader_parameter("burnt", 1.0 if on else 0.0)
		for i in 4:
			(_wheels[i] as MeshInstance3D).mesh = _model.parts[("bare_" if on else "wheel_") + VehicleModels.WHEELS[i]].mesh
		if on:
			for p in panes:
				p.gone = true
		_panes_dirty = true
	else:
		for s in _skins:
			(s[0] as MeshInstance3D).set_surface_override_material(s[1], _models.btr_material(s[2], on))
		var pane := find_child("btr_glass", true, false)
		if pane:
			pane.visible = not on
	if on:
		set_lights(false)


func burn(seconds: float) -> void:
	if st == 2:
		return
	st = 1
	over = 0.0
	burn_until = vehicles.clock() + seconds


## It explodes at the place `at`.
func explode(_at: Vector3) -> void:
	st = 2
	hp = 0.0
	glass = 0xff
	flat = (1 << kind.wheels.size()) - 1
	over = 0.0
	_burnt_look(true)
	effects.stop_engine()
	_tell_body()
	if is_mine():
		body.wake()
		var turn := kind.wreck_turn
		body.kick(Vector3(0, kind.mass * kind.lifts, 0), body.global_transform * kind.fuel_at, Vector3(randf_range(-turn, turn), randf_range(-turn, turn), randf_range(-turn, turn)))


## The state of the wreck without its explosion (a page that joined later).
func be_wreck() -> void:
	st = 2
	hp = 0.0
	_burnt_look(true)
	_tell_body()


func respawn(to: Array = []) -> void:
	if to:
		home = to.duplicate()
	st = 0
	hp = kind.hp
	flat = 0
	glass = 0
	seats.fill(0)
	_moved.clear()
	turret_yaw = 0.0
	turret_pitch = 0.0
	if kind.armour:
		arms = [50, 250]
		arms_end = [0.0, 0.0]
	gun_broken = false
	_rising = {}
	mend()
	effects.drop_marks()
	_burnt_look(false)
	set_lights(false)
	effects.stop_engine()
	rest_sent = false
	put_home()


func set_lights(on: bool) -> void:
	lights = on


# ---------------------------------------------------------------- the frame

## Before the picture: the pose, what the wheels and the engine do. `time` = the server time to show.
## A Brute has it in his hands (`roll` = the pose of the scene in this frame), or players put it back on its wheels.
func _in_hands(dt: float) -> void:
	var roll: Variant = vehicles.roll_of(c)
	if roll == null and not _rising.is_empty():
		_rising.t += dt / RISES_S
		var k := smoothstep(0.0, 1.0, _rising.t)
		roll = (_rising.from as Transform3D).interpolate_with(_rising.to, k)
		roll.origin.y += 0.7 * sin(PI * k)
		if _rising.t >= 1.0:
			_rising = {}
	if roll == null:
		if _handled and is_mine():
			# his hands leave it. The BTR stands before its balance: a last push takes it over. Broken off, it has no turn and falls back.
			var turn: Vector3 = vehicles.turn_of(c)
			body.wake()
			body.angular_velocity = turn.normalized() * maxf(turn.length(), 1.5 if kind.armour else 0.0)
		_handled = false
		return
	_handled = true
	transform = roll
	velocity = Vector3.ZERO
	if is_mine():
		body.calm_until = body.time + CALM_S
		body.thrown_from = Vector3.INF
		body.put(roll)


## A blow of a Brute: the page with the authority gives it this push (m/s, rad/s).
func shoved(v: Vector3, w: Vector3) -> void:
	if is_mine():
		body.wake()
		body.calm_until = body.time + CALM_S
		body.off_until = body.time + 0.45
		body.flies_until = body.time + 1.0
		body.thrown_from = body.global_transform * kind.com
		body.linear_velocity += v
		body.angular_velocity += w


## Players put it back on its wheels.
func right_up() -> void:
	var ahead := -basis.z
	ahead.y = 0.0
	if ahead.length() < 0.2:                   # it stands on its nose
		ahead = basis.y * Vector3(1, 0, 1)
	ahead = ahead.normalized()
	var up := Transform3D(Basis(ahead.cross(Vector3.UP), Vector3.UP, -ahead), position)
	up.origin.y = vehicles.ground_at(position.x, position.z, position.y + 1.0) + 0.05
	if is_mine():
		_rising = {"from": transform.orthonormalized(), "to": up, "t": 0.0}


func take_pose(time: float, dt: float) -> void:
	if is_mine():
		transform = body.get_global_transform_interpolated() if body.is_inside_tree() else body.transform
		velocity = body.now
		for i in susp.size():
			susp[i] = body.susp[i]
		var d := body.drive
		steer = d.steer
		rpm = d.rpm
		gear = d.gear
		pedal = d.pedal
		engine_on = body.engine_on
		braking = body.braking
		handbrake = body.handbrake
		reverse = gear == 0 and engine_on
		stalled = body.stalled
		flood = body.flood
		deep = body.deep
		asleep = seats[0] == 0 and (body.sleeping or body.rest_t > Chassis.REST_S) and not body.filling
	elif track.sample(time):
		transform = track.at
		velocity = track.velocity
		if track.bytes.size() == 34:
			_read_bytes(track.bytes, dt)
		if loaded:
			_to_ground(dt)
	_rock_it(dt)
	_in_hands(dt)


## The server knows the road only by its points: on this page the wheels stand on its ground.
func _to_ground(dt: float) -> void:
	if _far > 150.0 or not vehicles.land_ready(position):
		return
	var y: Array[float] = []
	for w: Vector2 in kind.wheels:
		var p := transform * Vector3(w.x, 0, w.y)
		y.append(vehicles.ground_at(p.x, p.z, p.y + 1.2))
	var up := (y[0] + y[1] + y[2] + y[3]) / 4.0 - position.y
	if absf(up) > 1.0:                        # a bridge, a tile that still loads
		return
	var long: float = absf(kind.wheels[2].y - kind.wheels[0].y)
	var wide: float = absf(kind.wheels[1].x - kind.wheels[0].x)
	var k := 1.0 - exp(-8.0 * dt)
	_ground = _ground.lerp(Vector3(up, atan2((y[0] + y[1] - y[2] - y[3]) / 2.0, long), atan2((y[1] + y[3] - y[0] - y[2]) / 2.0, wide)), k)
	var yaw := atan2(basis.z.x, basis.z.z)
	transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _ground.y) * Basis(Vector3.BACK, _ground.z), position + Vector3(0, _ground.x, 0))


## Two crates and a sack on the roof, of the shapes and the materials that the page has.
func set_load(on: bool) -> void:
	loaded = on
	_ground = Vector3.ZERO
	if on and _load == null:
		_load = Node3D.new()
		for b: Array in [[Vector3(0.95, 0.34, 0.62), Vector3(0, 1.60, -0.18), Color("5d6f4a")], [Vector3(0.62, 0.30, 0.52), Vector3(-0.18, 1.58, 0.48), Color("4b5a3a")], [Vector3(0.34, 0.24, 0.48), Vector3(0.34, 1.55, 0.50), Color("6b5a3c")]]:
			var box := BoxMesh.new()
			box.size = b[0]
			var part := MeshInstance3D.new()
			part.mesh = Lit.painted(box)
			part.position = b[1]
			part.material_override = vehicles.models.load_material(b[2])
			_load.add_child(part)
		add_child(_load)
	if _load:
		_load.visible = on


## A body falls against the car from the left (1) or from the right (−1).
func knock(side: float) -> void:
	_rock.y -= 0.35 * side


func _rock_it(dt: float) -> void:
	if _rock.is_zero_approx():
		return
	var h := minf(dt, 0.04)
	_rock.y += (-_rock.x * 260.0 - _rock.y * 9.0) * h
	_rock.x = clampf(_rock.x + _rock.y * h, -0.026, 0.026)
	if _rock.length_squared() < 1e-7:
		_rock = Vector2.ZERO
	transform = transform * Transform3D(Basis(Vector3.BACK, _rock.x), Vector3.ZERO)


## In a shut box of the garages, and the eye is not in it.
## Nobody is in it and nothing moves: `update` found that for some time.
func rests() -> bool:
	return _idle > 1.5 and asleep and seats.max() == 0 and not is_mine()


func is_shut_in(garages: Node, eye: Vector3) -> bool:
	if garages == null:
		return false
	if _box_at.distance_squared_to(position) > 0.01:      # 117 boxes: only for a car that moved
		_box_at = position
		_box = garages.place_of(position)
	return _box != null and garages.covers(_box, eye)


## The engine smokes: it burns, it is a wreck, or little of it is left.
## So beaten that its engine does not run.
func broken() -> bool:
	return not kind.armour and (hp <= BROKEN or fuel <= 0.0)


func smokes() -> bool:
	return st != 0 or hp < LIMP * kind.hp or over > 0.0


## A vehicle at rest without anybody changes nothing: it gets two updates in a second.
func update(dt: float, eye: Vector3) -> void:
	fumes = maxf(0.0, fumes * exp(-dt / FUMES_S) - 0.01 * dt)
	_idle = _idle + dt if asleep and lost == 0 and not smokes() and _moved.is_empty() and seats.max() == 0 else 0.0
	_skipped += dt
	if _idle > 1.5 and _skipped < 0.5:
		return
	dt = _skipped
	_skipped = 0.0
	_far = position.distance_to(eye)
	if kind.armour:
		_move_turret(dt)
		for i in range(_moved.size() - 1, -1, -1):
			_moved[i][2] -= dt
			if _moved[i][2] <= 0.0:
				var m: Array = _moved.pop_at(i)
				open_door(m[1], 1.1)
	_move_doors(dt)
	_draw_parts(dt, _far)
	_move_doors_that_fly(dt)
	effects.update(dt, _far)


func _move_doors(dt: float) -> void:
	for i in panes.size():
		var p := panes[i]
		if p.drop != p.target:
			p.drop = move_toward(p.drop, p.target, dt / 0.5)
			_panes_dirty = true
			_tell_body()
	for title in doors:
		var d := doors[title]
		if d.lost:
			continue
		if not is_nan(d.close) and d.target == 1.0:
			d.close -= dt
			if d.close <= 0.0 and d.a >= 1.0:
				d.target = 0.0
				d.close = NAN
				vehicles.sound(kind.sounds.close, position)
		if d.a == d.target:
			continue
		d.a = move_toward(d.a, d.target, dt / (0.5 if kind.armour else 0.35))
		_panes_dirty = _panes_dirty or not kind.armour
		if d.node:
			d.node.transform = _door_pose(d)
		_show_whole()


## A blow bent the barrels behind the mantlet: beside the hull they hang down, over the deck they lie aside. The same materials and the same
## form of the vertices, so no new pipeline.
func _bend_guns() -> void:
	_bent = 0 if not gun_broken else 2 if absf(sin(turret_yaw)) > 0.76 else 1
	var node := _guns as MeshInstance3D
	if _whole_guns == null:
		_whole_guns = node.mesh
	if _bent == 0:
		node.mesh = _whole_guns
		return
	var turn := Basis(Vector3.RIGHT, -0.62) if _bent == 2 else Basis(Vector3.UP, 0.42) * Basis(Vector3.RIGHT, -0.07)
	var knee := Vector3(0.05, 0, -0.42)
	var out := ArrayMesh.new()
	for i in _whole_guns.get_surface_count():
		var arrays := _whole_guns.surface_get_arrays(i)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for k in at.size():
			var part := clampf((knee.z - at[k].z) / 0.16, 0.0, 1.0)
			if part > 0.0:
				var by := Basis.IDENTITY.slerp(turn, part)
				at[k] = knee + by * (at[k] - knee)
				normals[k] = by * normals[k]
		arrays[Mesh.ARRAY_VERTEX] = at
		arrays[Mesh.ARRAY_NORMAL] = normals
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, (_whole_guns as ArrayMesh).surface_get_format(i) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	node.mesh = out


func _door_pose(d: Door) -> Transform3D:
	if kind.armour:
		return Transform3D(Basis(d.axis, smoothstep(0.0, 1.0, d.a) * d.swing) * d.rest, d.hinge)
	var turn := Basis(d.axis, d.a * d.swing)      # its vertices are in the frame of the car
	return Transform3D(turn, d.hinge - turn * d.hinge)


func _draw_parts(dt: float, far: float) -> void:
	var vf := -velocity.dot(basis.z)
	for i in spin.size():
		var r := kind.wheel_radius(i, (flat >> i) & 1 == 1)
		spin[i] = fmod(spin[i] + vf / r * dt, TAU)
		if i < _wheels.size() and _wheels[i]:
			var tyre := Basis.from_scale(Vector3(1, 0.85, 1)) if (flat >> i) & 1 and st != 2 and not kind.armour else Basis.IDENTITY
			_wheels[i].transform = Transform3D(Basis(Vector3.UP, kind.steer_by[i] * steer) * tyre * Basis(Vector3.RIGHT, -spin[i]),
				Vector3(bases[i].x, kind.connect_of(i) - susp[i] + r - kind.wheel_radius(i), bases[i].y))
	if _steering and far < 40.0:
		if not kind.armour:
			var turn := Basis(_steer_axis, steer * 8.0)
			_steering.transform = Transform3D(turn, _model.parts.steering.hinge - turn * _model.parts.steering.hinge)
		else:
			_steering.basis = _steer_rest * Basis(Vector3.BACK, steer * 8.0)
	if dash:
		dash.show_state(self, absf(vf) * 3.6, far, dt)
	if materials.has("lamp_front"):
		var front := VehicleModels.LAMP_FRONT.srgb_to_linear() * (1.6 if lights else 0.0)
		var rear := VehicleModels.LAMP_REAR.srgb_to_linear() * (2.0 if braking else 0.6 if lights else 0.0)
		materials.lamp_front.set_shader_parameter("glow", Vector3(front.r, front.g, front.b))
		materials.lamp_rear.set_shader_parameter("glow", Vector3(rear.r, rear.g, rear.b))
	if _panes_dirty and not kind.armour:
		_panes_dirty = false
		var list := PackedVector4Array()
		for i in panes.size():
			var d: Door = doors.get(VehicleModels.DOORS[i - 2]) if i >= 2 else null
			list.append(Vector4(float(panes[i].gone), WINDOW_DROP * panes[i].drop, d.a * d.swing if d else 0.0, 0.0))
		materials.glass.set_shader_parameter("panes", list)
	if _turret:
		var ring := Basis(Vector3.UP, turret_yaw)
		_turret.transform = Transform3D(ring, kind.turret_at)
		if st == 2:                               # the explosion lifted the turret out of its ring
			_turret.transform = Transform3D(ring * Basis(Vector3(0.8, 0, 0.6), 0.13), kind.turret_at + Vector3(0, 0.08, 0))
		if _bent != (0 if not gun_broken else 2 if absf(sin(turret_yaw)) > 0.76 else 1):
			_bend_guns()
		var up := Basis(Vector3.RIGHT, -0.05 if st == 2 or gun_broken else turret_pitch)
		_guns.transform = Transform3D(up, kind.guns_at - kind.turret_at + up * Vector3(0, 0, 0.05 * recoil[0] + 0.012 * recoil[1]))
	if _needles[0] and far < 6.0:
		for i in 2:
			var dial: Dictionary = kind.meta.dials["rpm" if i else "speed"]
			_needles[i].basis = _needle_rest[i] * Basis(Vector3.BACK, dial.sweep * clampf((rpm if i else absf(vf) * 3.6) / dial.max, 0.0, 1.0))


# ---------------------------------------------------------------- the turret of the BTR

## The seat whose player works the turret: the gunner, or the driver while nobody is the gunner; −1 = none.
func operator() -> int:
	return -1 if not kind.armour or st != 0 else 2 if seats[2] else 0 if seats[0] else -1


## The turret goes the short way to `yaw`, `pitch` (rad, against the hull), at its rates, in its limits.
func slew(yaw: float, pitch: float, dt: float) -> void:
	turret_yaw = wrapf(turret_yaw + clampf(wrapf(yaw - turret_yaw, -PI, PI), -YAW_RATE * dt, YAW_RATE * dt), -PI, PI)
	turret_pitch = move_toward(turret_pitch, clampf(pitch, PITCH_MIN, PITCH_MAX), PITCH_RATE * dt)


func _move_turret(dt: float) -> void:
	var s := operator()
	var before := turret_yaw
	var look: Variant = vehicles.look_of(seats[s]) if s >= 0 and not gun_broken else null
	if look != null and dt > 0.0:
		var way: Vector3 = Vector3(-sin(look.x) * cos(look.y), sin(look.y), -cos(look.x) * cos(look.y)) * basis.orthonormalized()
		slew(atan2(-way.x, -way.z), atan2(way.y, Vector2(way.x, way.z).length()), dt)
	var moves := absf(sin(turret_yaw - before)) / dt if dt > 0.0 else 0.0
	turret_moves += ((minf(1.0, 0.35 + moves) if moves > 0.02 else 0.0) - turret_moves) * minf(1.0, 12.0 * dt)
	recoil[0] *= exp(-dt / 0.055)
	recoil[1] *= exp(-dt / 0.03)


## The place in the world of the point `p` of the turret at rest; `guns` = it goes up with the guns.
func turret_point(p: Vector3, guns: bool) -> Vector3:
	if guns:
		p = (p - kind.guns_at).rotated(Vector3.RIGHT, turret_pitch) + kind.guns_at
	return transform * ((p - kind.turret_at).rotated(Vector3.UP, turret_yaw) + kind.turret_at)


func gun_way() -> Vector3:
	return basis.orthonormalized() * Vector3(0, sin(turret_pitch), -cos(turret_pitch)).rotated(Vector3.UP, turret_yaw)


# ---------------------------------------------------------------- the seats

## Where seat `s` looks against the hull (rad, + = left); the gunner turns with the turret. `lean` = out of the window, or at the port.
func facing(s: int, lean := false) -> float:
	if lean and kind.ports.has(s):
		return kind.ports[s].middle
	return kind.seat_yaw[s] + (turret_yaw if kind.armour and s == 2 else 0.0)


func seat_pose(s: int, lean: bool) -> Transform3D:
	var turn := basis * Basis(Vector3.UP, facing(s, lean))
	if lean and kind.ports.has(s):
		var at := kind.ports[s].at + Vector3(0, 0, VehicleKind.PORT_BACK).rotated(Vector3.UP, kind.ports[s].middle)
		return Transform3D(turn, transform * Vector3(at.x, VehicleKind.PORT_HIPS, at.z))
	if kind.armour and s == 2:
		return Transform3D(turn, turret_point(kind.seats[2], false))
	if lean and kind.leans.has(s):
		return Transform3D(turn, transform * (kind.leans[s] - Vector3(0, 0.70, 0)))
	return Transform3D(turn, transform * kind.seats[s])


func eye(s: int, lean: bool) -> Vector3:
	if kind.armour and s == 2:
		return turret_point(kind.eyes[2], false)
	if lean and kind.ports.has(s):
		return transform * kind.ports[s].eye
	return transform * (kind.leans[s] if lean and kind.leans.has(s) else kind.eyes[s])


## The gun of seat `s` in its port, for the others: {at (its ball), way}. `yaw`, `pitch` = the look of the player in the world.
func port_gun(s: int, yaw: float, pitch: float) -> Dictionary:
	var port: VehicleKind.Port = kind.ports.get(s)
	if port == null:
		return {}
	var turn := basis.orthonormalized()
	var way := turn.inverse() * (Basis.from_euler(Vector3(pitch, yaw, 0)) * Vector3.FORWARD)
	var held := port.held(port.middle + wrapf(atan2(-way.x, -way.z) - port.middle, -PI, PI), asin(clampf(way.y, -1.0, 1.0)))
	return {"at": transform * port.at, "way": turn * (Basis.from_euler(Vector3(held.y, held.x, 0)) * Vector3.FORWARD), "up": turn.y}


## A shot through a port: a part of its smoke stays in the hull.
func port_shot() -> void:
	fumes = minf(1.0, fumes + FUMES_SHOT)


## The two ankles of the player of seat `s` with the soles on the floor.
func foot_points(s: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		if kind.armour:
			var p := kind.seats[s] + Vector3(0.12 * side, 0, -0.62 if s == 0 else -0.42).rotated(Vector3.UP, kind.seat_yaw[s])
			p.y = kind.floor_y + 0.10
			out.append(turret_point(p, false) if s == 2 else transform * p)
		else:
			out.append(transform * (kind.seats[s] + Vector3(0.1 * side, 0, -0.636 if s < 2 else -0.516).rotated(Vector3.UP, kind.seat_yaw[s])) * Vector3(1, 0, 1) + Vector3(0, kind.floor_y + 0.10, 0))
	return out


## The eye of seat `s` is under water: in the cabin the level inside counts, out of the window the one outside.
func head_under(s: int, lean: bool) -> bool:
	var p := eye(s, lean)
	if vehicles.water_depth(p) <= 0.0:
		return false
	if kind.swims:
		return st == 2
	if flood >= 1.0 or (lean and kind.leans.has(s)):
		return true
	return p.y < position.y + kind.cabin_y * basis.y.y + kind.cabin_h * (flood - 0.5)


## The feet of a player who leaves seat `s`: a free place beside the vehicle.
func exit_point(s: int) -> Vector3:
	var left := kind.seats[s].x < 0.0 or s == 0 or kind.id == 0 and s == 3
	var z := kind.seats[s].z
	var tries: Array[Vector2] = []
	if s < kind.exits.size() and kind.exits[s] != Vector3.ZERO:
		var e := kind.exits[s]
		tries = [Vector2(e.x, e.z), Vector2(-e.x, e.z), Vector2(e.x, 0), Vector2(-e.x, 0), Vector2(0, kind.box_z + kind.half.z + 0.7), Vector2(0, kind.box_z - kind.half.z - 0.7)]
	else:
		tries = [Vector2(kind.exit_l.x if left else kind.exit_r.x, z), Vector2(kind.exit_r.x if left else kind.exit_l.x, z), Vector2(0, kind.box_z + kind.half.z + 0.6)]
	# a vehicle on its side or its roof: its frame is far above the ground
	var reach := 2.4 if basis.y.y > 0.5 else 3.6
	for t in tries:
		var p := transform * Vector3(t.x, 0.05, t.y)
		if flood >= 1.0:                      # out of a sunk car: he swims beside the door, with no ground under him
			if vehicles.free_for_player(p):
				return p
			continue
		var hit: Dictionary = vehicles.world.ray(p + Vector3(0, 1.2, 0), p + Vector3(0, 1.2 - reach, 0), Site.LAYER_WORLD)
		if hit and vehicles.free_for_player(hit.position):
			return hit.position
	return position + Vector3(0, 2.5 if kind.armour else 1.6, 0)


## Where the player of seat `s` leaves a crashing car: {at (the feet), velocity}. `way` 0 = through the windshield, 1 = left,
## 2 = right; `v` = the velocity of the server. No room there: a place beside the car, almost without speed.
func throw_point(s: int, way: int, v: Vector3) -> Dictionary:
	var p := transform * (Vector3(kind.seats[s].x, 1.45, -1.6) if way == 0 else Vector3(-1.75 if way == 1 else 1.75, 1.25, kind.seats[s].z))
	p = vehicles.past_trees(p, v)
	var feet := p - Vector3(0, 0.9, 0)
	if not vehicles.free_for_body(feet):
		return {"at": exit_point(s), "velocity": Vector3(0, 2, 0)}
	return {"at": feet, "velocity": v}


## Where the player of seat `s` goes through the hull of a BTR: over his hatch, or at the side door (frame of the vehicle).
func door_point(s: int) -> Vector3:
	if s < 2:
		return kind.eyes[s] + Vector3(0, 0.95, 0)
	return Vector3(0.72 * kind.exits[s].x, 1.55, kind.exits[s].z)


# ---------------------------------------------------------------- the bullets

func shell() -> TriangleMesh:
	if _shell == null:
		_shell = _model.shell_of(dents, lost)
	return _shell


## What a ray meets: the panes before the first solid part, and that part. See `ray` of the module.
func ray(from: Vector3, way: Vector3, length: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var middle := transform * Vector3(0, kind.box_y, kind.box_z if not kind.armour else 0.0)
	var along := (middle - from).dot(way)
	if along < -kind.sphere or along > length + kind.sphere or (from + way * along).distance_squared_to(middle) > kind.sphere * kind.sphere:
		return out
	var inverse := transform.affine_inverse()
	var o := inverse * from
	var d := (inverse.basis * way).normalized()
	var solid := {}
	var hit := shell().intersect_ray(o, d)
	if hit and o.distance_to(hit.position) <= length:
		solid = {"dist": o.distance_to(hit.position), "kind": "body", "part": 0, "normal": hit.normal}
	for w in kind.wheels.size():
		var t := _ray_wheel(w, o, d, length)
		if t and (solid.is_empty() or t.dist < solid.dist):
			solid = t
	if solid and solid.kind == "body" and not kind.armour:
		# the engine bay and the fuel tank behind the panel, within 1 m
		var p: Vector3 = o + d * solid.dist
		solid.part = 1 if _behind(kind.engine_box, p, d) else 2 if _behind(kind.tank_box, p, d) else 0
	elif solid and solid.kind == "body" and _far < SKIN_FAR:
		_on_skin(solid, o, d)
	for i in panes.size():
		if panes[i].gone or panes[i].drop > 0.5:
			continue
		var from_pane := o
		var way_pane := d
		var turn := Transform3D.IDENTITY
		if i >= 2 and doors.has(VehicleModels.DOORS[i - 2]):
			turn = _door_pose(doors[VehicleModels.DOORS[i - 2]])
		turn.origin.y -= WINDOW_DROP * panes[i].drop
		if turn != Transform3D.IDENTITY:
			from_pane = turn.affine_inverse() * o
			way_pane = turn.basis.inverse() * d
		hit = _model.panes[i].intersect_ray(from_pane, way_pane)
		if hit.is_empty():
			continue
		var t := from_pane.distance_to(hit.position)
		if t <= length and (solid.is_empty() or t <= solid.dist + 0.02):
			out.append(_hit(from, way, {"dist": t, "kind": "pane", "pane": i, "part": -1, "normal": turn.basis * (hit.normal as Vector3)}))
	if solid:
		out.append(_hit(from, way, solid))
	return out


# The hulls lie some cm over the plates of the model: the mark of a bullet goes onto the plate.
func _on_skin(h: Dictionary, o: Vector3, d: Vector3) -> void:
	var from := o + d * maxf(0.0, h.dist - 0.05)
	var to: Vector3 = o + d * (h.dist + 0.4)
	var best := INF
	for title in _models.btr_skins:
		var node: Node3D = _turret if title == "btr_turret" else _guns if title == "btr_guns" else doors[title].node if doors.has(title) else _body_mesh
		if node == null:
			return
		var at := _turret.transform * _guns.transform if title == "btr_guns" else node.transform
		var back := at.affine_inverse()
		var hit := _models.btr_skins[title].intersect_segment(back * from, back * to)
		if hit and o.distance_to(at * (hit.position as Vector3)) < best:
			best = o.distance_to(at * (hit.position as Vector3))
			h.dist = best
			h.normal = at.basis * (hit.normal as Vector3)


static func _behind(box: AABB, p: Vector3, d: Vector3) -> bool:
	if box.has_point(p):
		return true
	var at: Variant = box.intersects_ray(p, d)
	return at != null and (at as Vector3).distance_to(p) < 1.0


# a cylinder across the vehicle: its tread, then the two flat sides
func _ray_wheel(w: int, o: Vector3, d: Vector3, length: float) -> Dictionary:
	var r := kind.wheel_radius(w, (flat >> w) & 1 == 1)
	var hub := Vector3(bases[w].x, kind.connect_of(w) - susp[w] + r - kind.wheel_radius(w), bases[w].y)
	var half := kind.wheel_w / 2.0
	var p := o - hub
	var best := INF
	var cap := false
	var a := d.y * d.y + d.z * d.z
	var b := 2.0 * (p.y * d.y + p.z * d.z)
	var disc := b * b - 4.0 * a * (p.y * p.y + p.z * p.z - r * r)
	if a > 1e-9 and disc >= 0.0:
		var t := (-b - sqrt(disc)) / (2.0 * a)
		if t >= 0.0 and absf(p.x + t * d.x) <= half:
			best = t
	if absf(d.x) > 1e-6:
		for side: float in [-half, half]:
			var t := (side - p.x) / d.x
			if t >= 0.0 and t < best and Vector2(p.y + t * d.y, p.z + t * d.z).length() <= r:
				best = t
				cap = true
	if best > length:
		return {}
	return {"dist": best, "kind": "wheel", "part": 3 + w, "normal": Vector3(-signf(d.x), 0, 0) if cap else Vector3(0, p.y + best * d.y, p.z + best * d.z).normalized()}


func _hit(from: Vector3, way: Vector3, h: Dictionary) -> Dictionary:
	h.car = c
	h.position = from + way * h.dist
	h.normal = (basis.orthonormalized() * (h.normal as Vector3)).normalized()
	if h.normal.dot(way) > 0.0:
		h.normal = -h.normal
	h.armour = kind.armour
	h.burning = st != 0
	h.node = self
	if not h.has("pane"):
		h.pane = -1
	return h


# ---------------------------------------------------------------- the wire format

## Type 6, 36 bytes: the state of a vehicle that this page simulates.
func pack_state() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(36)
	out[0] = 6
	out[1] = c
	var at := body.global_transform
	var q := at.basis.get_rotation_quaternion()
	if q.w < 0.0:
		q = -q                                # one sign: the bytes do not change at rest
	var v := Vector3.ZERO if asleep else body.linear_velocity
	for i in 3:
		out.encode_s32(2 + 4 * i, roundi(at.origin[i] * 100.0))
		out.encode_s16(22 + 2 * i, clampi(roundi(v[i] * 100.0), -32767, 32767))
	for i in 4:
		out.encode_s16(14 + 2 * i, roundi(clampf([q.x, q.y, q.z, q.w][i], -1.0, 1.0) * 32767.0))
	out.encode_s8(28, clampi(roundi(body.drive.steer * 100.0), -127, 127))
	out[29] = clampi(roundi(body.drive.rpm / 40.0), 0, 255)
	out[30] = int(body.braking) | (2 if lights else 0) | (4 if horn else 0) | (8 if body.drive.gear == 0 and body.engine_on else 0) \
		| (16 if body.drive.pedal > 0.05 else 0) | (32 if asleep else 0) | (64 if body.handbrake else 0) | (128 if body.stalled else 0)
	out[31] = body.drive.gear if body.engine_on else 255
	for i in 4:
		if kind.armour:
			out[32 + i] = _nibble(2 * i) | _nibble(2 * i + 1) << 4
		else:
			out[32 + i] = clampi(roundi(body.susp[i] * 100.0), 0, 255)
	return out


func _nibble(i: int) -> int:
	return clampi(roundi(body.susp[i] / VehicleKind.NIBBLE), 0, 15)


## A pose of another page: the server time and the 34 bytes of a frame of type 7.
func apply_remote(t: float, data: PackedByteArray) -> void:
	if is_mine():
		return
	var at := Vector3(data.decode_s32(0), data.decode_s32(4), data.decode_s32(8)) / 100.0
	var q := Quaternion(data.decode_s16(12), data.decode_s16(14), data.decode_s16(16), data.decode_s16(18)).normalized()
	track.push(t, Transform3D(Basis(q), at), Vector3(data.decode_s16(20), data.decode_s16(22), data.decode_s16(24)) / 100.0, data)


func _read_bytes(b: PackedByteArray, dt: float) -> void:
	steer = b.decode_s8(26) / 100.0
	rpm = b[27] * 40.0
	var f := b[28]
	braking = f & 1 != 0
	if (f & 2 != 0) != lights and st != 2:
		set_lights(f & 2 != 0)
	horn = f & 4 != 0
	reverse = f & 8 != 0
	pedal = 1.0 if f & 16 else 0.0
	asleep = f & 32 != 0
	handbrake = f & 64 != 0
	stalled = f & 128 != 0
	engine_on = b[29] != 255
	gear = b[29] if engine_on else kind.engine.first
	for i in susp.size():
		if kind.armour:                       # a nibble is 3 cm: a jump
			susp[i] += ((b[30 + (i >> 1)] >> 4 if i & 1 else b[30 + (i >> 1)] & 15) * VehicleKind.NIBBLE - susp[i]) * (1.0 - exp(-14.0 * dt))
		else:
			susp[i] = b[30 + i] / 100.0


## For the HUD: km/h, the gear, the engine in %, … `boom` = s to the explosion of a burning one, or null.
func hud() -> Dictionary:
	return {
		"kmh": absf(velocity.dot(basis.z)) * 3.6, "gear": "N" if not engine_on and rpm == 0.0 else kind.engine.names[gear],
		"engine": maxf(0.0, roundf(hp / kind.hp * 100.0)), "braking": braking, "handbrake": handbrake, "flat": flat, "st": st, "stalled": stalled or broken(),
		"plan": kind.plan, "flood": flood, "over": over > 0.0, "boom": maxf(0.0, burn_until - vehicles.clock()) if st == 1 else null,
	}


func gone() -> void:
	mend()
	effects.stop_all()
	body.queue_free()
	queue_free()
