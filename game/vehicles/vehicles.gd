extends Node3D
## The vehicles: the Moskvich in the yards and garages, the BTR-80 (vehicles.js, btr.js and the car part of game.js).
##
## One page simulates each vehicle: the one with its authority (`auth` of the server), or this page while there is no server. It
## sends its state 30 times a second (type 6); the others draw it from the frames of type 7 on the time line of the players. The
## server owns the seats, the damage, the fire, the explosion and the new vehicle at home.

## The own player sits down (`c`, `s`) or is out again (−1, −1).
signal seat_changed(c: int, s: int)
## Vehicle `c` exploded at `at`.
signal exploded(c: int, at: Vector3)

const RESTS := 4                      ## frames: a parked car gets a look in each fourth one
const OFFLINE := 0xffff                  ## the own number without a server
const SEND := 1.0 / 30.0
const RUN_MIN := 4.2                     ## m/s
const BLOW := 0.2                          ## of its health in one hit: a Brute hit the BTR
const RUN_GAP := 1.0                     ## s between two runs over one player
const WHEEL_NEAR := 0.55                 ## m: a body on the ground so near to a wheel goes under it
const BOX_GAP := 0.08                     ## m: a zombie that stands at the hull of the BTR is no farther from its box (CarRing.OFF)
const CROWD := 5                         ## hits in CROWD_S s stop a car that is slower than CROWD_STOPS m/s, for CHOKE_S s
const CROWD_S := 0.9
const CROWD_STOPS := 9.0
const CHOKE_S := 0.65
const THUDS := 4                         ## sounds of hits in THUDS_S s
const THUDS_S := 0.2
const STAINS := 6                        ## on one vehicle, below STAIN_TOP m
const STAIN_TOP := 0.95
const RUN_SLACK := 2.9                   ## m/s: a zombie that runs into a vehicle counts so much more, as on the server
const BRACE := 20.0                      ## N for each kg of a zombie that stands against a slow vehicle
const WAKE_GAP := 2.0
const SHOVE_S := 0.6                     ## s: a rammed car that this page gets in this time takes the push
const BLAST_S := 0.5                     ## s: … and the push of a blast
const ROCKET_R := 5.0
const C4_R := 9.0
const BOOM_R := 7.0                      ## m, as on the server
const LOWEST := -60.0
const BASE_CARS := 6                     ## the page makes so many cars for the bases before the first one is needed
const BASE_SEEN := 420.0                 ## m: a car of a base is not drawn farther away
## The events of one vehicle `c`.
const OF_ONE: Array[String] = ["cdmg", "crash", "cover", "cauth", "flood", "cfire", "cboom", "cspawn", "seat", "throw", "carms", "impact", "shove", "gun", "vwork", "upright", "cfuel"]
const FULL := 0.3                        ## a car with more water in it takes nobody

var world: World
var models := VehicleModels.new()
var list: Array[Vehicle] = []
var me := OFFLINE
var offline := true
var marks: TyreMarks
var seats: VehicleSeats                  ## the own player in a seat
var work: VehicleWork                      ## the hands of players at a vehicle
var pulls: CarPulls                       ## the players whom the dead pull out of cars
var guns: VehicleGuns
var ready_ms := 0

var _net: Node
var _is_built := false
var _garages: Node
var _blasts: Array[Dictionary] = []
var _late: Dictionary[int, Array] = {}   ## vehicle -> what the server said of it while its model loads
var _loading: Dictionary[int, bool] = {}
var _send_in := 0.0
var _clock := 0.0
var _deck := {}                          ## the vehicle on which the own player stands: {v, at}
var _thuds: Array[float] = []
var _body_shape := CapsuleShape3D.new()
var _lying := CapsuleShape3D.new()
var _standing := CapsuleShape3D.new()    ## before a vehicle
var _crouched := CapsuleShape3D.new()
var _stands := PhysicsShapeQueryParameters3D.new()


func setup(game: World) -> void:
	game.built.connect(func() -> void: _is_built = true)
	world = game
	var began := Time.get_ticks_msec()
	_body_shape.radius = 0.28
	_body_shape.height = 1.66
	_lying.radius = 0.3
	_lying.height = 0.88
	_standing.radius = 0.3
	_standing.height = 1.75
	_crouched.radius = 0.3
	_crouched.height = 0.88
	_stands.collision_mask = Chassis.LAYER_SHELL
	var file := await Files.fetch("models/car.glb", Files.FLAT)
	var spots: Dictionary = await Files.json("models/cars.json")
	models.btr = VehicleKind.btr(await Files.json("models/btr_meta.json"))
	models.btr_shell = VehicleModels.shell_of_hulls(models.btr.hulls)
	if not models.open_car(file):
		push_error("vehicles: car.glb did not load")
		return
	if DisplayServer.get_name() != "headless":
		Dash.paint(self, models)
		world.built.connect(func() -> void:
			var menu := world.module(&"menu")
			if menu:
				menu.language_changed.connect(Dash.repaint.bind(self)), CONNECT_ONE_SHOT)
	marks = TyreMarks.new(world, water_depth)
	add_child(marks)
	seats = VehicleSeats.new(self)
	add_child(seats)
	work = VehicleWork.new(self)
	pulls = CarPulls.new(self)
	add_child(pulls)
	guns = VehicleGuns.new(self)
	add_child(guns)
	world.player.collision_mask |= Chassis.LAYER_SHELL
	world.player.platform_floor_layers &= ~Chassis.LAYER_SHELL      # `_ride_deck` turns him too
	# in a frame: the time of the server, the vehicles, the own view in them (seats.gd), then all who look from there
	process_priority = -10
	world.player.process_priority = -5
	if world.module(&"net"):
		world.module(&"net").process_priority = -20
	var homes: Array[Dictionary] = []
	for kind in 2:
		for s: Dictionary in spots["btrs" if kind else "cars"]:
			homes.append({"home": [s.x, s.get("y", NAN), s.z, s.yaw], "kind": kind})
	create(homes)
	_net = world.module(&"net")
	if _net:
		_net.event.connect(_on_event)
		_net.cars.connect(_on_cars)
		_net.closed.connect(func(_reason: String) -> void: _go_offline())
	var destruction := world.module(&"destruction")
	if destruction:
		destruction.crater_made.connect(func(at: Vector3, radius: float, _bowl: float, _kind: int) -> void: marks.cut(at, radius))
		destruction.restored.connect(func(_house: int) -> void: marks.clear())
	ready_ms = Time.get_ticks_msec() - began
	print("vehicles: ready in %d ms, %d ms of them the car" % [ready_ms, models.load_ms])
	_dress_btrs()


## `environment` warms what stands in the world; here is what comes later: the marks, the paint of the cars of the garages.
func warm_up() -> void:
	var looks := models.btr_looks()
	looks.append(marks.material())
	for m: ShaderMaterial in models.cars[0].materials(VehicleModels.YARD_CARS).values():
		looks.append(m)
	await Shaders.grains(self, world.player.camera, looks, [])
	if DisplayServer.get_name() != "headless":
		Dash.repaint(self)                    # its pictures are drawn once: perhaps before their programs were ready


# the start does not wait for the picture of the BTR
func _dress_btrs() -> void:
	await Files.turn(&"btr")
	var file := await Files.fetch("models/btr.glb", Files.FLAT)
	var glb := Glb.open(file)
	if glb == null:
		Files.over(&"btr")
		push_error("vehicles: btr.glb did not load")
		return
	await glb.unpack(get_tree())
	await Shaders.quiet(get_tree())           # `open_btr` reads its meshes back
	models.open_btr(glb)
	for v in list:
		if v.kind.armour:
			v.dress_btr()
	if _is_built:                             # too late for `warm_up`
		Shaders.grains(self, world.player.camera, models.btr_looks(), [])
	Files.over(&"btr")


func create(homes: Array[Dictionary]) -> void:
	for v in list:
		v.gone()
	list.clear()
	for h in homes:
		var v := _add(models.kind(int(h.get("kind", 0))))
		v.home = (h.home as Array).duplicate()
		if v.home[1] == null or is_nan(v.home[1]):
			v.home[1] = ground_at(v.home[0], v.home[2], 40.0)
		v.body.set_mine(true)
		v.put_home()


func _add(kind_: VehicleKind) -> Vehicle:
	var v := _make(kind_, list.size())
	list.append(v)
	return v


func _make(kind_: VehicleKind, c: int) -> Vehicle:
	var v := Vehicle.new(self, models, c, kind_)
	add_child(v)
	add_child(v.body)
	v.body.crashed.connect(_on_crashed)
	v.body.started.connect(func() -> void: sound(v.kind.sounds.start, v.position))
	return v


# ---------------------------------------------------------------- the cars of the bases

## The server makes a car of a base a vehicle while a player is near it: `cbase` {c, home, paint}. Their numbers come after those of all others, and
## a car that is off waits far under the map and costs nothing.
func _base_on(c: int, home: Array, paint: String) -> void:
	_make_base_cars(c + 1)
	_be_kind(c, 0)
	var v := list[c]
	v.off = false
	v.paint(Color(paint))
	v.respawn(home)
	set_auth(c, 0)


func _base_off(c: int) -> void:
	if not has_vehicle(c) or not list[c].base:
		return
	if seats.v == list[c]:
		seats.leave_all()
	set_auth(c, 0)
	list[c].put_off()


# ---------------------------------------------------------------- the vehicles that stand about in the land

## A thing of the map (a tractor in a field, an old car in a yard) is vehicle `c` now: `cpark`, a row as in `welcome.cars` with `paint` and `fuel`. The thing does not show until the
## server says so (`cplace`). The first vehicle of a kind loads its model; what the server says of it until then waits in `_late`.
func _park_on(ev: Dictionary) -> void:
	var c := int(ev.c)
	var id := int(ev.kind)
	if models.kind(id) == null:
		_late[c] = [ev]
		_load_kind(id)
		return
	_make_base_cars(c + 1)
	_be_kind(c, id)
	list[c].off = false
	list[c].paint(Color(str(ev.paint)))
	_take_row(ev)
	_hide_thing(Vector2(ev.home[0], ev.home[2]), true)


func _park_off(c: int) -> void:
	_late.erase(c)
	_base_off(c)


func _place(p: Vector2, shows: bool) -> void:
	_hide_thing(p, not shows)


func _hide_thing(p: Vector2, hidden: bool) -> void:
	var territory := world.module(&"territory")
	var things: Object = territory.get("things") if territory else null
	if things and things.has_method("hide_at"):
		things.hide_at(p, hidden)


## Number `c` comes and goes, and it can come again as another kind.
func _be_kind(c: int, id: int) -> void:
	var kind_ := models.kind(id)
	if list[c].kind == kind_:
		return
	if seats.v == list[c]:
		seats.leave_all()
	list[c].gone()
	var v := _make(kind_, c)
	v.base = true
	v.put_off()
	list[c] = v


func _load_kind(id: int) -> void:
	if _loading.has(id):
		return
	_loading[id] = true
	await Files.turn(&"vehicle")
	var title: String = CarModel.FILES.get(id, "")
	var file := await Files.fetch("models/" + title, Files.FLAT) if title else PackedByteArray()
	await Shaders.quiet(get_tree())
	if file.is_empty() or not models.open_car(file, id):
		push_warning("vehicles: no model of kind %d (%s), the Moskvich stands for it" % [id, title])
		models.stand_in(id)
	elif _is_built:
		var looks: Array[Material] = []
		looks.assign(models.cars[id].materials(0).values())
		Shaders.grains(self, world.player.camera, looks, [])
	Files.over(&"vehicle")
	for c: int in _late.keys():
		var waits: Array = _late[c]
		if int(waits[0].kind) == id:
			_late.erase(c)
			_park_on(waits[0])                # a row of `welcome` has no type
			for ev: Dictionary in waits.slice(1):
				_on_event(ev)


func _make_base_cars(count: int) -> void:
	while list.size() < count:
		var v := _add(models.cars[0].kind)
		v.base = true
		v.put_off()


func _drop_base_cars() -> void:
	while list and list[-1].base:
		list.pop_back().gone()


# ---------------------------------------------------------------- what the other modules ask

func has_vehicle(c: int) -> bool:
	return c >= 0 and c < list.size()


## The drawn pose of vehicle `c`: the origin on the ground midway between its axles, the front along −z.
func pose(c: int) -> Transform3D:
	return list[c].transform


## Its row in `VehicleKind.ROWS`: 0 = Moskvich, 1 = BTR-80, 2 = MTZ-80, …
func kind(c: int) -> int:
	return list[c].kind.id


## The clips of people and zombies that fit vehicle `c`: 0 = those of the Moskvich, 1 = those of the BTR, −1 = none.
func clips(c: int) -> int:
	return list[c].kind.clips


func armoured(c: int) -> bool:
	return list[c].kind.armour


## The part of the cabin that is full of water.
func flood(c: int) -> float:
	return list[c].flood


func seat_pose(c: int, s: int, lean: bool) -> Transform3D:
	return list[c].seat_pose(s, lean)


func foot_points(c: int, s: int) -> Array[Vector3]:
	return list[c].foot_points(s)


func exit_point(c: int, s: int) -> Vector3:
	return list[c].exit_point(s)


## The pose of a player whom a zombie pulls out of a car: {clip, t, at, yaw}, {} = nobody pulls him.
func pull_pose(id: int) -> Dictionary:
	return pulls.pose_of(id) if pulls else {}


func facing(c: int, s: int, lean := false) -> float:
	return list[c].facing(s, lean)


## The gun of a player in a port of a BTR: {at, way, up}; {} = there is none.
func port_gun(c: int, s: int, yaw: float, pitch: float) -> Dictionary:
	return list[c].port_gun(s, yaw, pitch)


## Somebody fired through a port of vehicle `c`: smoke in the hull, and the ears of those in it.
func port_shot(c: int, own: bool, quiet := false) -> void:
	list[c].port_shot()
	if seats.v != list[c] or seats.view != "fp":
		return
	sound("lmg_clank", null, 0.6)              # the bolt and the case in a steel box
	var audio := world.module(&"audio")
	if audio and not quiet:
		audio.deafen(0.10 if own else 0.06, 0.0, 0.5)


func hold_door(c: int, s: int, seconds: float) -> void:
	list[c].hold_door(s, seconds)


func lower_window(c: int, s: int, down: bool) -> void:
	var v := list[c]
	var i := v.kind.seat_pane[s] if s < v.kind.seat_pane.size() else -1
	if i >= 0:
		v.panes[i].target = 1.0 if down else 0.0


func throw_point(c: int, s: int, way: int, v: Variant) -> Dictionary:
	return list[c].throw_point(s, way, v if v is Vector3 else VehicleKind.vec(v))


## The node that moves with vehicle `c`: for a charge or a mark on it.
func body_of(c: int) -> Node3D:
	return list[c] if has_vehicle(c) else null


## The parts of all vehicles on a ray (`way` = unit), except vehicle `skip`, the nearest first: the panes up to the first solid part,
## and that part. {dist, car, kind ("pane", "body", "wheel"), pane, part (0 body, 1 engine, 2 tank, 3 + wheel), position, normal
## (against the ray), armour, node}.
func ray(from: Vector3, way: Vector3, length: float, skip := -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in list:
		if v.c != skip:
			out.append_array(v.ray(from, way, length))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
	for i in out.size():
		if out[i].kind != "pane":
			out.resize(i + 1)
			break
	return out


func break_pane(c: int, pane: int, at: Variant = null, way := Vector3.ZERO) -> void:
	if has_vehicle(c):
		list[c].break_pane(pane, at, way)


## The own seat: {c, s, view ("fp", "tp", "drone"), lean, btr}, or {} on foot.
func seat_state() -> Dictionary:
	if pulls and pulls.own:                   # no gun in his hands, as for a driver
		return {"c": pulls.own.c, "s": 0, "view": "tp", "lean": false, "btr": false, "port": false}
	return seats.state() if seats else {}


func eye_of(seat: Dictionary) -> Vector3:
	return list[seat.c].eye(seat.s, seat.lean)


func seated() -> bool:
	return seats != null and seats.v != null


## The free vehicles for the map: [{kind ("car", "btr"), x, z, yaw}].
func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for v in list:
		if not v.off and v.st != 2 and v.seats.all(func(id: int) -> bool: return id == 0 or id == me):
			out.append({"kind": "btr" if v.kind.armour else "car", "x": v.position.x, "z": v.position.z, "yaw": yaw_of(v)})
	return out


static func yaw_of(v: Vehicle) -> float:
	return atan2(v.basis.z.x, v.basis.z.z)


## A blast of a rocket or a charge pushes the vehicles of this page near it. A hand grenade moves none.
func blast(at: Vector3, radius: float, _own := false) -> void:
	if radius >= ROCKET_R - 0.5:
		_push(at, ROCKET_R if radius < C4_R - 0.5 else C4_R, 3.0 if radius < C4_R - 0.5 else 8.0)


## The nearest vehicle whose box is within `most` m of the feet, or −1.
func near(feet: Vector3, most: float) -> int:
	var best := -1
	for v in list:
		if v.position.distance_to(feet) > v.kind.near_r:
			continue
		var top := v.kind.high
		var p := v.transform.affine_inverse() * feet
		p.y = clampf(p.y, 0.0, top)
		var h := v.kind.half
		var d := p.distance_to(p.clamp(Vector3(-h.x, 0, v.kind.box_z - h.z), Vector3(h.x, top, v.kind.box_z + h.z)))
		if d < most:
			most = d
			best = v.c
	return best


## The vehicle on the view within `length` m, or −1.
func aimed(from: Vector3, way: Vector3, length: float) -> int:
	var hits := ray(from, way, length)
	return hits[-1].car if hits else -1


## For the hint and the use key of main.gd; the seats take the key before it.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	if seated():
		return {}
	var hits := ray(from, from.direction_to(to), 2.6)
	if hits.is_empty():
		return {}
	var v := list[hits[-1].car]
	var picture := "btr" if v.kind.armour else "car"
	var out := {"dist": hits[-1].dist, "use": func() -> void: pass}
	var hands := work.hint(v.c)
	if hands:
		out.merge(hands)
		return out
	if v.st == 0:
		out.parts = [{"icon": picture}]
		out.text = I18n.text(v.kind.enter)
	elif v.st == 1:
		out.parts = [{"icon": picture}, {"icon": "fire2", "cls": "bad"}]
	else:
		out.parts = [{"icon": picture, "cls": "ban"}]
	return out


# ---------------------------------------------------------------- the world for the vehicles

func clock() -> float:
	return _clock


func sound(title: String, at: Variant = null, level := 1.0, delay := 0.0, rate := 1.0) -> void:
	var audio := world.module(&"audio") if world else null
	if audio:
		audio.play(title, at, level, delay, null, rate)


func flash(at: Vector3, kind_: String, also: Array = []) -> Object:
	for title: StringName in [&"lamps", &"fx"]:
		var module := world.module(title)
		if module and module.has_method("flash"):
			return module.flash(at, kind_, 1.0, also)
	return null


## Below the crosshair; the parts are those of `hud.note`.
func note(parts: Array) -> void:
	var hud := world.module(&"hud")
	if hud and hud.has_method("note"):
		hud.note(parts)


func wet() -> float:
	var environment := world.module(&"environment")
	return float(environment.wet) if environment else 0.0


func dark() -> bool:
	var environment := world.module(&"environment")
	return environment != null and float(environment.night) > 0.5


func time_of_day() -> String:
	var environment := world.module(&"environment")
	var hour: float = environment.hour if environment else 12.0
	return "%02d:%02d" % [int(hour) % 24, int(hour * 60.0) % 60]


func water_depth(at: Vector3) -> float:
	var deep := 0.0
	for title: StringName in [&"territory", &"plants"]:
		var m := world.module(title)
		if m and m.has_method("water_depth"):
			deep = maxf(deep, m.water_depth(at))
	return deep


## The height of what stands under (x, z), from `from` down.
func ground_at(x: float, z: float, from: float) -> float:
	var hit := world.ray(Vector3(x, from, z), Vector3(x, from - 80.0, z), Site.LAYER_WORLD)
	if hit:
		return hit.position.y
	var territory := world.module(&"territory")
	var y: float = territory.ground(x, z) if territory and territory.has_method("ground") else NAN
	return 0.0 if is_nan(y) else y


func land_ready(at: Vector3) -> bool:
	var territory := world.module(&"territory")
	return territory == null or territory.ready_at(at.x, at.z)


func ground_ready(at: Vector3) -> bool:
	return land_ready(at) and not world.ray(at + Vector3(0, 1, 0), at + Vector3(0, -3, 0), Site.LAYER_WORLD).is_empty()


func _free(shape: CapsuleShape3D, at: Vector3, mask: int) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform.origin = at
	q.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## A player can stand with the feet at `feet`.
func free_for_player(feet: Vector3) -> bool:
	return _free(_body_shape, feet + Vector3(0, 0.92, 0), Site.LAYER_WORLD | Site.LAYER_DOORS | Chassis.LAYER_SHELL)


## There is room for a body that flies out of a car; it starts over the bonnet, so the cars do not count.
func free_for_body(feet: Vector3) -> bool:
	return _free(_lying, feet + Vector3(0, 0.46, 0), Site.LAYER_WORLD | Site.LAYER_DOORS)


## A body that starts at `p` with the velocity `v` goes past the trunk that the car hit, not into it.
func past_trees(p: Vector3, v: Vector3) -> Vector3:
	var plants := world.module(&"plants")
	var trees: Object = plants.get("trees") if plants else null
	var way := Vector2(v.x, v.z)
	if trees == null or not trees.has_method("near") or way.length() < 1.0:
		return p
	var right := Vector2(-way.y, way.x).normalized()
	for t: Object in trees.near(p.x, p.z, 2.0):
		if t.down:
			continue
		var trunk: Vector3 = t.over(maxf(0.0, p.y - t.at.y))
		var to := Vector2(trunk.x - p.x, trunk.z - p.z)
		if to.dot(way) < 0.0:
			continue
		var off := -to.dot(right)
		var need: float = t.r + 0.35 - absf(off)
		if need > 0.0:
			p += Vector3(right.x, 0, right.y) * (-need if off < 0.0 else need)
	return p


## A Brute hit a BTR: the people in it must see at once what it costs.
func _struck(v: Vehicle, part: float) -> void:
	v.effects.sparks(v.position + Vector3(0, 1.2, 0), 30)
	var hud: Node = world.module(&"hud")
	if v != seats.v or hud == null or not hud.has_method("btr_struck"):
		return
	hud.btr_struck()
	hud.note([{"icon": "btr", "cls": "bad"}, "−%d %%" % roundi(100.0 * part)], I18n.text("btr.blow", {"n": roundi(100.0 * part)}))
	var destruction: Node = world.module(&"destruction")
	if destruction:
		destruction.quake(v.position, 1.0)


## The pose of vehicle `c` in the hands of a Brute in this frame, or null; how fast it turns, rad/s.
func roll_of(c: int) -> Variant:
	var heaves := _heaves()
	return heaves.roll_of(c) if heaves else null


func turn_of(c: int) -> Vector3:
	var heaves := _heaves()
	return heaves.turn_of(c) if heaves else Vector3.ZERO


func _heaves() -> BruteHeaves:
	var zombies := world.module(&"zombies") if world else null
	return zombies.get("heaves") if zombies else null


## Where player `id` looks: (yaw, pitch), or null. The turret of his BTR turns there.
func look_of(id: int) -> Variant:
	if id == me:
		return seats.gun_way()
	var players := world.module(&"players")
	var p: Object = players.get_player(id) if players else null
	return Vector2(p.yaw, p.pitch) if p else null


# ---------------------------------------------------------------- the frame

func _physics_process(dt: float) -> void:
	if list.is_empty():
		return
	for v in list:
		if not v.still():
			v.body.look(dt, v.velocity)
	for v in list:
		if v.still():
			continue
		if v.is_mine():
			v.body.step(dt)
			if v.position.y < LOWEST:
				v.respawn()
		else:
			v.body.follow(v.transform)
		_meet_things(v, dt)
	_run_over(dt)
	_ride_deck()


# the fences and trees that a vehicle knocks down, before the physics touches them
func _meet_things(v: Vehicle, dt: float) -> void:
	var plants := world.module(&"plants")
	if plants and plants.has_method("vehicle") and (not v.body.at_rest()) and not v.asleep:
		var out: Vector3 = plants.vehicle(v.c, v.kind.id, v.is_mine(), v.kind.mass, v.body.global_transform, v.body.linear_velocity if v.is_mine() else v.velocity, dt)
		if v.is_mine() and out != v.body.linear_velocity:
			v.body.linear_velocity = out
	if not v.is_mine() or v.body.at_rest():
		return
	var works := world.module(&"works")
	if works:
		var broken := []
		var after: Vector3 = works.drive(v.body.global_transform, v.body.linear_velocity, v.kind.mass, v.kind.things, dt, broken)
		if broken:
			v.body.linear_velocity = after
			for row: Array in broken:
				_tell({"t": "bcar", "b": row[0], "c": v.c, "v": snappedf(row[1], 0.01)})
	var territory := world.module(&"territory")
	var things: Object = territory.get("things") if territory else null
	if things and things.has_method("drive"):
		var k := v.kind
		var middle := v.body.global_transform if k.armour else v.body.global_transform.translated_local(Vector3(0, 0, k.box_z))
		var out: Vector3 = things.drive(middle, v.body.linear_velocity, k, k.things, dt, v.body.pushes(), v.body.angular_velocity.y)
		if things.loose.spin != 0.0:
			v.body.angular_velocity.y += things.loose.spin
		if out != v.body.linear_velocity:
			v.body.linear_velocity = out      # a loss of more than `hit_dv` is a crash, as at a tree


# the vehicles of this page against the players, the zombies, and a vehicle at rest that nobody simulates
func _run_over(dt: float) -> void:
	var zombies := world.module(&"zombies")
	for v in list:
		v.body.corpses = PackedVector3Array()
		if not v.is_mine() or (v.velocity.length_squared() < 0.5 and not v.body.pushes()):
			continue
		var reach := v.kind.near_r
		for p in _living(v.position, reach):
			var hit := _touches(v, p)
			if hit:
				_run(v, p, hit)
		if zombies and zombies.has_method("car_bodies"):
			v.body.corpses = zombies.lying(v.position, reach)
			for z: Dictionary in zombies.car_bodies(v.position, reach):
				var hit := _meets_box(v, z, dt) if v.kind.armour else _touches(v, z)
				if hit:
					_crush(v, z, hit, zombies, dt)
		for other in list:
			if other == v or other.auth != 0 or offline or other.is_mine() or other.position.distance_squared_to(v.position) > (150.0 if v.kind.armour or other.kind.armour else 49.0):
				continue
			if v.body.time - v.wakes.get(other.c, -INF) < WAKE_GAP or not _boxes_meet(v, other, 0.3 + (0.2 * v.velocity.length() if v.kind.armour else 0.0)):
				continue
			v.wakes[other.c] = v.body.time
			_tell({"t": "cwake", "c": other.c})


func _run(v: Vehicle, p: Dictionary, hit: Dictionary) -> void:
	var speed: float = (v.velocity - p.velocity).dot(hit.normal)
	if speed <= RUN_MIN or v.body.time - v.runs.get(p.id, -INF) < RUN_GAP:
		return
	v.runs[p.id] = v.body.time
	_tell({"t": "run", "id": p.id, "c": v.c, "v": snappedf(speed, 0.01)})
	v.body.kick(Vector3(-hit.normal.x, 0, -hit.normal.z) * 40.0 * speed, hit.point)


## A zombie before a vehicle of this page. This page shows the hit at once; the server decides what it did. Against a slow car the zombie
## braces itself, and five quick hits in a row stop a car: a crowd holds it.
func _crush(v: Vehicle, z: Dictionary, hit: Dictionary, zombies: Node, dt: float) -> void:
	var key := -1 - int(z.id)
	if v.body.time - v.runs.get(key, -INF) < RUN_GAP:
		return                                # it falls
	var k := v.kind
	var goes := v.body.linear_velocity
	var out := Vector3(hit.normal.x, 0, hit.normal.z)
	out = out.normalized() if out.length_squared() > 0.1 else Vector3(goes.x, 0, goes.z).normalized()
	var into := goes.dot(out)
	var speed := minf(into - z.velocity.dot(out), goes.length() + RUN_SLACK)
	var rolls: bool = k.crushes != Vector2.ZERO and z.heavy != ZombieKinds.HEAVY_BOSS
	if rolls:
		speed = maxf(speed, into)             # who walks away from its wheels does not make it lighter
	if into <= 0.0 or speed <= 0.0:
		return
	var frame := v.body.global_transform
	var at := Vector3(hit.point.x, (frame * k.com).y, hit.point.z)
	var flies := v.body.time < v.body.flies_until      # a Brute threw it: who is in its way does not brake it
	if into < k.crushes.x if rolls else speed <= VehicleKind.FALL_MIN:
		if not k.armour and not flies:
			v.body.yields(out * -minf(BRACE * z.kg * dt, into * k.mass), at)
		return
	if v.runs.size() > 64:
		v.runs.clear()
	v.runs[key] = v.body.time
	var place: Vector3 = frame.affine_inverse() * (z.feet as Vector3)
	var side := clampf(place.x / k.half.x, -1.0, 1.0)
	var under: bool = z.crouched and k.wheels.any(func(w: Vector2) -> bool: return Vector2(place.x, place.z).distance_to(w) < WHEEL_NEAR)
	var ahead: bool = absf(out.dot(frame.basis.z)) > 0.7
	_tell({"t": "zrun", "z": z.id, "c": v.c, "v": snappedf(speed, 0.01), "s": snappedf(side, 0.01), "w": int(under)})
	var loss := minf(into, k.body_loss(speed, z.heavy))
	if flies:
		loss = 0.0
	elif speed > VehicleKind.RUN_MIN and ahead and not rolls:
		v.crowd = v.crowd.filter(func(t: float) -> bool: return v.body.time - t < CROWD_S)
		v.crowd.append(v.body.time)
		if v.crowd.size() >= CROWD and into - loss < CROWD_STOPS:
			loss = into
			v.crowd.clear()
			v.body.choke = CHOKE_S
	v.body.yields(out * -loss * k.mass, at)
	v.body.goes_over(z.feet, out)
	_show_hit(v, zombies, z.id, goes, VehicleKind.fall_of(speed, side, under), side, hit.point, out, k.crush(speed, z.heavy == ZombieKinds.HEAVY_BOSS, under))


## What is seen and heard of a hit, on each page. `damage`: what this page expects before the server says it (0 = it waits for the server).
func _show_hit(v: Vehicle, zombies: Node, id: int, way: Vector3, fall: VehicleKind.Fall, side: float, at: Vector3, out: Vector3, damage: float) -> void:
	zombies.run_over(id, VehicleKind.launch(fall, way, side), at, damage, v.kind.armour)
	_thuds = _thuds.filter(func(t: float) -> bool: return _clock - t < THUDS_S)
	if _thuds.size() < THUDS:
		_thuds.append(_clock)
		var power := clampf(way.length() / 15.0, 0.25, 1.0)
		sound("hit_flesh", at, power, 0.0, randf_range(0.94, 1.06))
		sound("heavy_hit_metal", at, 0.6 * power, 0.0, randf_range(0.94, 1.06))
		sound("body_fall", at, power, 0.3, randf_range(0.94, 1.06))
	var fx := world.module(&"fx")
	var here := v.transform.affine_inverse() * at
	if fx and fx.get("marks") and not Options.opts.lessGore and v.stains < STAINS and here.y < STAIN_TOP:      # the windscreen stays clear
		v.stains += 1
		fx.marks.add(at, out, ZombieEffects.Mark.BLOOD_A if randf() < 0.5 else ZombieEffects.Mark.BLOOD_B, randf_range(0.12, 0.35), Vector3.ZERO, 1.0, v)
	if seats.v == v:
		seats.jolt(side, clampf(way.length() / 15.0, 0.2, 1.0) * (0.2 if v.kind.armour else 1.0))


# the players outside the vehicles within `reach` of `at`: {id, feet, velocity, crouched}
func _living(at: Vector3, reach: float) -> Array[Dictionary]:
	var players := world.module(&"players")
	var out: Array[Dictionary] = []
	if players:
		for p: Dictionary in players.living():
			if p.seat.is_empty() and p.feet.distance_to(at) <= reach:
				out.append(p)
	return out


# the contact of a standing body with the hulls of `v`: {normal (out of the vehicle), point} or {}
func _touches(v: Vehicle, p: Dictionary) -> Dictionary:
	var there := (v.body.global_transform.affine_inverse() * (p.feet as Vector3) - Vector3(0, 0, v.kind.box_z)).abs()
	if there.x > v.kind.half.x + 0.6 or there.z > v.kind.half.z + 0.6:
		return {}
	_stands.shape = _crouched if p.crouched else _standing
	_stands.transform.origin = p.feet + Vector3(0, (_stands.shape as CapsuleShape3D).height / 2.0, 0)
	var others: Array[RID] = []
	for o in list:
		if o != v:
			others.append(o.body.shell_rid())
	_stands.exclude = others
	var hit := get_world_3d().direct_space_state.get_rest_info(_stands)
	return {"normal": hit.normal, "point": hit.point} if hit else {}


# The contact of a zombie with the box of the BTR: {normal (out of the vehicle), point} or {}. The zombies stand before this box, not before the
# plates (`ZombieHulls.out`). The plates of the nose and the tail go back below it: a crawling body never touches them, and at the speed
# of a walk nobody does.
func _meets_box(v: Vehicle, z: Dictionary, dt: float) -> Dictionary:
	var frame := v.body.global_transform
	var at: Vector3 = frame.affine_inverse() * (z.feet as Vector3)
	var b := ZombieHulls.box(v.kind)
	var tall: float = _crouched.height if z.crouched else _standing.height
	if at.y > b.end.y - ZombieHulls.DECK or at.y + tall < b.position.y:
		return {}
	var room: float = maxf(ZombieHulls.ROOM, z.r) + BOX_GAP + v.body.linear_velocity.length() * dt
	var face := Vector3(clampf(at.x, b.position.x, b.end.x), at.y, clampf(at.z, b.position.z, b.end.z))
	var off := at - face
	if absf(off.x) >= room or absf(off.z) >= room:
		return {}
	# before an end when it is not beside the vehicle; under the hull: the way that the vehicle goes
	var normal := Vector3(0, 0, signf(off.z)) if off.z else Vector3(signf(off.x), 0, 0)
	if off == Vector3.ZERO:
		normal = (frame.basis.inverse() * v.body.linear_velocity) * Vector3(1, 0, 1)
		if normal.length_squared() < 1e-6:
			return {}
	return {"normal": (frame.basis * normal).normalized(), "point": frame * (face + Vector3(0, tall / 2.0, 0))}


# the boxes of two vehicles, the first one `grown` m larger (the separating axis test)
static func _boxes_meet(a: Vehicle, b: Vehicle, grown: float) -> bool:
	var ha := a.kind.half + Vector3.ONE * grown
	var hb := b.kind.half
	var ta := a.basis.orthonormalized()
	var tb := b.basis.orthonormalized()
	var d := b.transform * Vector3(0, b.kind.box_y, b.kind.box_z) - a.transform * Vector3(0, a.kind.box_y, a.kind.box_z)
	var axes: Array[Vector3] = [ta.x, ta.y, ta.z, tb.x, tb.y, tb.z]
	for i in 3:
		for j in 3:
			axes.append(ta[i].cross(tb[j]))
	for x in axes:
		if x.length_squared() < 1e-6:
			continue
		var reach := ha.x * absf(x.dot(ta.x)) + ha.y * absf(x.dot(ta.y)) + ha.z * absf(x.dot(ta.z)) + hb.x * absf(x.dot(tb.x)) + hb.y * absf(x.dot(tb.y)) + hb.z * absf(x.dot(tb.z))
		if absf(d.dot(x)) > reach:
			return false
	return true


# the own player who stands on a vehicle goes with it, and turns with it
func _ride_deck() -> void:
	var player := world.player
	if player.seat or player.flies or not player.active:
		_deck = {}
		return
	var under: Vehicle = null
	for i in player.get_slide_collision_count():
		var hit := player.get_slide_collision(i)
		var other := hit.get_collider()
		if other and other.has_meta("vehicle") and hit.get_normal().y > 0.35:
			under = list[other.get_meta("vehicle")]
	if under == null and _deck and player.is_on_floor() == false and _deck.wait < 0.25:
		_deck.wait += get_physics_process_delta_time()      # the springs of the hull let the feet go for a moment
		under = _deck.v
	elif under:
		_deck = {"v": under, "at": _deck.at if _deck and _deck.v == under else under.body.global_transform, "wait": 0.0}
	if under == null:
		_deck = {}
		return
	var now := under.body.global_transform
	var by: Transform3D = now * (_deck.at as Transform3D).affine_inverse()
	var to := by * player.position
	if to.distance_squared_to(player.position) < 4.0:
		player.position = to
		player.yaw = wrapf(player.yaw + by.basis.get_euler().y, -PI, PI)
	_deck.at = now


func _process(dt: float) -> void:
	_clock += dt
	if list.is_empty():
		return
	var time: float = _net.time if _net else INF
	var eye := get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else Vector3.ZERO
	if _garages == null:
		_garages = world.module(&"garages")
	for v in list:
		if v.off or v.rests() and (Engine.get_process_frames() + v.c) % RESTS != 0:
			continue
		v.take_pose(time, dt)
		v.visible = not v.is_shut_in(_garages, eye) and (not v.base or v.position.distance_squared_to(eye) < BASE_SEEN * BASE_SEEN)
		v.update(dt, eye)
	seats.update(dt)
	guns.update(dt)
	work.update(dt)
	marks.update(dt)
	_press_lawn(eye)
	if not offline:
		_send(dt)


func _press_lawn(eye: Vector3) -> void:
	var plants := world.module(&"plants")
	if plants and plants.has_method("set_vehicles"):
		var near_ones := []
		for v in list:
			if v.position.distance_squared_to(eye) < 3600.0:
				near_ones.append([v.position, -v.basis.z, v.kind.id])
		plants.set_vehicles(near_ones)
	var territory := world.module(&"territory")
	if territory and "velocity" in territory:
		territory.velocity = seats.v.velocity if seats.v else world.player.velocity


# the vehicles that this page simulates: 30 frames a second while awake or driven
func _send(dt: float) -> void:
	for v in list:
		if v.is_mine():
			_tell_flood(v, dt)
			if v.asleep and not v.rest_sent:
				v.rest_sent = true
				_net.send_car(v.pack_state())
				_tell({"t": "crest", "c": v.c})
			elif not v.asleep:
				v.rest_sent = false
	_send_in -= dt
	if _send_in > 0.0:
		return
	_send_in = maxf(_send_in + SEND, 0.0)
	for v in list:
		if v.is_mine() and (not v.asleep or v.seats[0]):
			_net.send_car(v.pack_state())


func _tell_flood(v: Vehicle, dt: float) -> void:
	v.flood_t -= dt
	var level := 1.0 if v.flood == 1.0 else minf(0.99, snappedf(v.flood, 0.01))
	if v.kind.swims or (level == v.flood_sent and v.deep == v.deep_sent) or (v.flood_t > 0.0 and level != 1.0):
		return
	v.flood_t = 0.25
	v.flood_sent = level
	v.deep_sent = v.deep
	_tell({"t": "flood", "c": v.c, "v": level, "deep": v.deep})


func _tell(ev: Dictionary) -> void:
	if _net and not offline:
		_net.send(ev)


# ---------------------------------------------------------------- crashes and blasts

func _on_crashed(report: Dictionary) -> void:
	if report.has("o") and not offline:
		var other := list[report.o.c]
		if not other.is_mine() and other.auth == 0:
			# a resting car without a page is a wall: this page takes it and gives it the push then (`set_auth`)
			other.body.shove.t = clock()
			_tell({"t": "cwake", "c": other.c})
		elif other.is_mine() and other.body.shove.get("wall", false):    # this page got it between the contact and the report
			other.body.kick(other.body.shove.j, other.body.shove.at)
			other.body.shove = {}
	if not offline:
		_tell(report.merged({"t": "crash"}))
		return
	# without a server: the dents, nobody flies out
	for part: Dictionary in [report] + ([report.o.merged({"v": report.v, "w": report.w})] if report.has("o") else []):
		crash(int(part.c), {"v": part.v, "p": part.p, "d": part.d, "w": part.w, "lost": 0, "dent": absf(part.d[1]) <= 0.7})


## The event `crash` of the server: {v, p, d, w, lost, dent}.
func crash(c: int, ev: Dictionary) -> void:
	var v := list[c]
	sound(v.kind.sounds.crash, v.position, clampf(ev.v / 14.0, 0.4, 1.0))
	if v.kind.armour:                         # it has no dents: the paint and the dust fly off
		v.effects.sparks(v.transform * VehicleKind.vec(ev.p), mini(24, roundi(2.0 * ev.v)))
		return
	if ev.get("dent"):
		v.add_dent(Dent.of(ev.p + ev.d + [ev.w, ev.v]))
	v.set_lost(int(ev.get("lost", 0)), true, ev.v)


func _push(at: Vector3, radius: float, strength: float, only: Vehicle = null) -> void:
	if only == null:
		_blasts = _blasts.filter(func(b: Dictionary) -> bool: return clock() - b.t < BLAST_S)
		_blasts.append({"at": at, "radius": radius, "strength": strength, "t": clock()})
	for v: Vehicle in ([only] if only else list):
		if not v.is_mine():
			continue
		var k := v.kind
		var middle := v.transform * Vector3(0, k.box_y, k.box_z)
		var d := middle.distance_to(at)
		if d >= radius:
			continue
		var part := (1.0 - d / radius) * k.push
		var box := k.box()
		var p := v.transform * (v.transform.affine_inverse() * at).clamp(box.position, box.end)
		v.body.kick(((middle - at).normalized() * strength + Vector3(0, 2, 0)) * k.mass * part, p)


func _explode(c: int, at: Vector3, own: bool) -> void:
	var v := list[c]
	v.explode(at)
	var destruction := world.module(&"destruction")
	if destruction:
		destruction.blast(at, 0.0, 0.0, &"car")
	var fx := world.module(&"fx")
	if fx:
		fx.blast(at, &"car", "asphalt")
	flash(at, "c4")
	var audio := world.module(&"audio")
	if audio and audio.has_method("blast"):
		audio.blast("c4", at)
	_push(at, BOOM_R, 8.0)
	for title: StringName in [&"plants", &"territory", &"zombies"]:
		var module := world.module(title)
		if module and module.has_method("blast"):
			module.blast(at, BOOM_R, own)
	exploded.emit(c, at)


# ---------------------------------------------------------------- the server

## Player `id` simulates vehicle `c` now, 0 = nobody.
func set_auth(c: int, id: int) -> void:
	var v := list[c]
	var before := v.is_mine()
	v.auth = id
	var now := offline or (id != 0 and id == me)
	if now == before:
		return
	if now:                                   # the velocity of the time line goes on in the physics
		v.body.set_mine(true)
		v.body.flood = v.flood
		v.body.deep = v.deep
		v.body.put(v.transform, v.velocity)
		v.body.settling = v.velocity.length_squared() < 0.01
		for b in _blasts:
			if clock() - b.t < BLAST_S:
				_push(b.at, b.radius, b.strength, v)
		if v.body.shove and clock() - v.body.shove.get("t", -INF) < SHOVE_S:
			v.body.kick(v.body.shove.j, v.body.shove.at)
		v.body.shove = {}
	else:                                     # its time line starts at the pose of this page
		v.track.reset(v.transform, v.velocity)
		v.body.set_mine(false)
	v.rest_sent = false


func _on_cars(data: PackedByteArray) -> void:
	var t := data.decode_double(1)
	var count := data[9]
	if data.size() < 10 + 36 * count:
		return
	for i in count:
		var at := 10 + 36 * i
		var c := data[at]
		if has_vehicle(c) and not list[c].is_mine():
			list[c].apply_remote(t - data[at + 1] / 1000.0, data.slice(at + 2, at + 36))


func _on_event(ev: Dictionary) -> void:
	if ev.t == "welcome":
		_take_all(ev)
		return
	if ev.t == "cbase":
		_base_on(int(ev.c), ev.home, str(ev.paint))
		return
	if ev.t == "cbaseoff":
		_base_off(int(ev.c))
		return
	if ev.t == "cpark":
		_park_on(ev)
		return
	if ev.t == "cparkoff":
		_park_off(int(ev.c))
		return
	if ev.t == "cplace":
		_place(Vector2(ev.p[0], ev.p[1]), bool(ev.on))
		return
	if ev.has("c") and _late.has(int(ev.c)) and ev.t in OF_ONE:
		_late[int(ev.c)].append(ev)
		return
	if ev.t == "rebuild":
		marks.clear()
		return
	if ev.t in OF_ONE and not has_vehicle(int(ev.c)):
		return
	match ev.t:
		"pull":
			if has_vehicle(int(ev.c)):
				pulls.take(ev)
		"seat":
			seats.on_seat(int(ev.c), int(ev.s), int(ev.id), bool(ev.get("eject", false)))
		"throw":
			seats.on_throw(ev)
		"crash":
			crash(int(ev.c), ev)
		"impact":
			var v := list[int(ev.c)]
			var zombies := world.module(&"zombies")
			var z: Zombie = zombies.all.get(int(ev.z)) if zombies else null
			if z:
				var way := v.velocity
				var out := way.normalized() if way else Vector3.UP
				var at := z.draw + Vector3(0, 0.8, 0)
				at -= out * out.dot(at - v.transform * Vector3(0, 0.8, v.kind.box_z - v.kind.half.z))      # on the bumper
				_show_hit(v, zombies, z.id, way, int(ev.k) as VehicleKind.Fall, float(ev.s), at, out, 0.0)
		"cover":
			list[int(ev.c)].over = clock() + float(ev.left) if float(ev.left) >= 0.0 else 0.0
		"cauth":
			set_auth(int(ev.c), int(ev.id))
		"cdmg":
			var v := list[int(ev.c)]
			var had := v.hp
			v.set_damage(ev)
			if v.kind.armour and had - v.hp >= BLOW * v.kind.hp:
				_struck(v, (had - v.hp) / v.kind.hp)
		"flood":
			var v := list[int(ev.c)]
			if not v.is_mine():
				v.flood = float(ev.v)
				v.deep = bool(ev.deep)
				v.flood_sent = v.flood
				v.deep_sent = v.deep
		"cfire":
			list[int(ev.c)].burn(float(ev.left))
		"cboom":
			_explode(int(ev.c), VehicleKind.vec(ev.p), int(ev.get("by", 0)) == me)
			_feed(ev)
		"cspawn":
			list[int(ev.c)].respawn(ev.home)
		"cfuel":
			var v := list[int(ev.c)]
			if v.fuel > 0.0 and float(ev.v) <= 0.0 and v.rpm > 0.0 and v.kind.sounds.has("stop"):
				sound(v.kind.sounds.stop, v.position)
			v.fuel = float(ev.v)
			v._tell_body()
		"carms":
			guns.on_belts(ev)
		"shove":
			list[int(ev.c)].shoved(VehicleKind.vec(ev.v), VehicleKind.vec(ev.w))
			if seats.thrown.get("c", -1) == int(ev.c):      # the dead keep off who just flew out
				pulls.safe = _clock + 4.0
		"gun":
			list[int(ev.c)].gun_broken = bool(ev.broken)
		"vwork":
			work.take(ev)
		"upright":
			list[int(ev.c)].right_up()
		"shot":
			guns.on_shot(ev)
		"land":
			guns.on_land(ev)
			for key: float in ev.get("cg", []):
				break_pane(int(key) >> 3, int(key) & 7)
		"rico":
			guns.on_rico(ev)


func _feed(ev: Dictionary) -> void:
	var hud := world.module(&"hud")
	if hud == null or not hud.has_method("feed"):
		return
	var players := world.module(&"players")
	var parts: Array = [players.name_of(int(ev.by))] if ev.get("by") and players else []
	hud.feed(parts + [{"icon": "boom"}, {"icon": "btr" if list[int(ev.c)].kind.armour else "car"}])


## All vehicles as the server has them.
func _take_all(ev: Dictionary) -> void:
	offline = false
	me = int(ev.id)
	guns.on_rules(ev.get("vguns", []))
	_drop_base_cars()
	var rows: Array = ev.get("cars", [])
	if rows.size() != list.size() or rows.any(func(e: Dictionary) -> bool: return int(e.get("kind", 0)) != list[int(e.c)].kind.id):
		var homes: Array[Dictionary] = []
		homes.assign(rows)
		create(homes)
	var bases: Array = ev.get("bases", [])
	if ev.has("war") or bases:
		_make_base_cars(list.size() + BASE_CARS)
	for e: Dictionary in bases:
		_base_on(int(e.c), e.home, str(e.paint))
	for e: Dictionary in rows + bases:
		_take_row(e)
	_late.clear()
	_show_things()
	for p: Array in ev.get("places", []):
		_hide_thing(Vector2(p[0], p[1]), true)
	for e: Dictionary in ev.get("parked", []):
		_park_on(e)
	seats.leave_all()
	pulls.take_all(ev.get("pulls", []))


func _show_things() -> void:
	var territory := world.module(&"territory")
	var things: Object = territory.get("things") if territory else null
	if things and things.has_method("show_all"):
		things.show_all()


## A vehicle as the server has it: a row of `welcome`, or `cpark`.
func _take_row(e: Dictionary) -> void:
	var v := list[int(e.c)]
	v.respawn(e.home)
	var q: Array = e.q
	v.put(Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()), VehicleKind.vec(e.p)))
	v.auth = int(e.auth)
	v.body.set_mine(v.auth != 0 and v.auth == me)
	for s: int in mini(e.seats.size(), v.seats.size()):      # the stand-in of a kind has only 5
		v.seats[s] = int(e.seats[s])
	v.hp = float(e.hp)
	v.gun_broken = bool(e.get("gun", false))
	for d: Array in e.get("dents", []):
		v.add_dent(Dent.of(d))
	v.set_lost(int(e.get("lost", 0)), false)
	for i in v.panes.size():             # broken before this page came: no shards, no sound
		if (int(e.glass) >> i) & 1:
			v.panes[i].gone = v.panes[i].gone or i > 0
			v.panes[i].crack = true
	v.glass = int(e.glass)
	v.flat = int(e.flat)
	v.over = clock() + float(e.over) if float(e.get("over", -1.0)) >= 0.0 else 0.0
	if v.kind.armour:
		v.arms.assign(e.arms)
	else:
		v.flood = float(e.get("flood", 0.0))
		v.body.flood = v.flood
		v.deep = bool(e.get("deep", false))
	if int(e.st) == 1:
		v.burn(float(e.left))
	elif int(e.st) == 2:
		v.be_wreck()
	v.fuel = float(e.get("fuel", INF))
	v._tell_body()


## No server: this page has all vehicles again.
func _go_offline() -> void:
	if offline:
		return
	seats.leave_all()
	pulls.clear()
	_late.clear()
	_show_things()
	_drop_base_cars()
	offline = true
	me = OFFLINE
	for v in list:
		v.seats.fill(0)
		set_auth(v.c, 0)


## For the checks in a browser (k16('module("vehicles").probe({})')): {"put": [c, x, y, z, yaw, m/s, roll]} places a vehicle that this page simulates. The
## answer: the vehicles near the player and the own seat.
func probe(command: Dictionary) -> String:
	if command.has("put"):
		var p: Array = command.put
		var v := list[int(p[0])]
		if v.is_mine():
			var turn := Basis(Vector3.UP, p[4]) * Basis(Vector3.BACK, float(p[6]) if p.size() > 6 else 0.0)
			v.put(Transform3D(turn, Vector3(p[1], p[2], p[3])))
			v.body.put(v.transform, turn * Vector3(0, 0, -float(p[5]) if p.size() > 5 else 0.0))
			v.body.wake()
	var rows := []
	for v in list:
		if v.position.distance_to(world.player.position) < 80.0:
			var h := v.hud()
			rows.append({"c": v.c, "kind": v.kind.id, "at": [snappedf(v.position.x, 0.01), snappedf(v.position.y, 0.01), snappedf(v.position.z, 0.01)], "yaw": snappedf(yaw_of(v), 0.01), "up": snappedf(v.basis.y.y, 0.01),
				"kmh": snappedf(h.kmh, 0.1), "gear": h.gear, "rpm": roundi(v.rpm), "hp": v.hp, "flat": v.flat, "st": v.st, "seats": v.seats, "auth": v.auth, "mine": v.is_mine(), "asleep": v.asleep,
				"dents": v.dents.size(), "lost": v.lost, "stalled": v.stalled, "boom": h.boom, "flood": snappedf(v.flood, 0.01), "arms": v.arms, "turret": [snappedf(v.turret_yaw, 0.01), snappedf(v.turret_pitch, 0.01)], "shown": v.visible})
	return JSON.stringify({"seat": seat_state(), "wheel": seats.wheel.open if seats else false, "list": rows, "offline": offline, "marks": marks.count() if marks else 0})
