class_name NestGun
extends Node3D
## The picture of the machine gun of one nest: the mount, the cradle with its shield, the gun and its parts in three levels (`nest.glb`, made by
## blender/build_nest.py of kalkune-16). There are no clips: `step` turns and moves the nodes. The materials are those of the guns.

const FILE := "models/nest.glb"
const NEAR := 9.0                 ## m: all triangles below it
const MIDDLE := 25.0
const FAR := 220.0
const MARGIN := 1.0
const SLIDE := 0.022              ## m: the gun in its cradle at a shot
const LID := deg_to_rad(74.0)
const BOLT := 0.16                ## m
const DROOP := deg_to_rad(-6.0)   ## of a gun that nobody holds
const TURN := 2.6                 ## rad/s of a gun that another player turns
## What a belt change looks like, as parts of its time: the lid opens, the old belt goes, the new one comes, the lid closes, the bolt goes back.
const OPENS := Vector2(0.06, 0.18)
const GONE := 0.3
const COMES := 0.5
const SHUTS := Vector2(0.66, 0.76)
const PULL := Vector3(0.82, 0.88, 0.94)
const PARTS: Array[StringName] = [&"nest_lid", &"nest_bolt", &"nest_box", &"nest_belt"]

static var _asked := false

var turn := 0.0                   ## of the barrel against the front of the nest, rad, + = left
var pitch := DROOP
var speed := 0.0                  ## rad/s of the turn now, 0 or more
var level := -1                   ## 0, 1, 2; −1 = not drawn
var change := -1.0                ## 0..1 of a belt change, −1 = none
var rounds := 50
var fallen := 0.0                 ## 1 = its wall is a stump: the mount leans
var built := false

var _cradle := Node3D.new()
var _axis := Node3D.new()
var _slide := Node3D.new()
var _shown: Array[Array] = [[], [], []]
var _parts: Dictionary[StringName, MeshInstance3D] = {}
var _rests: Dictionary[StringName, Vector3] = {}
var _marks: Dictionary[String, Node3D] = {}
var _kick := 0.0
var _shake := 0.0
var _clock := 0.0


func _init(def: Dictionary) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var pivot := Vector3(def.pivot[0], def.pivot[1], def.pivot[2])
	position = Vector3(pivot.x, 0, pivot.z)
	add_child(_cradle)
	_cradle.position.y = pivot.y - 0.1
	_cradle.add_child(_axis)
	_axis.position.y = 0.1
	_axis.add_child(_slide)
	var post := CylinderShape3D.new()
	post.radius = 0.14
	post.height = pivot.y - 0.1
	_solid(self, post, Transform3D(Basis.IDENTITY, Vector3(0, post.height / 2.0, 0)))
	for side: float in [-1.0, 1.0]:
		var plate := BoxShape3D.new()
		plate.size = Vector3(0.29, 0.32, 0.02)
		_solid(_cradle, plate, Transform3D(Basis(Vector3.UP, -side * 0.18), Vector3(side * 0.205, 0.15, -0.31)))


static func _solid(parent: Node3D, shape: Shape3D, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", "metal")
	var node := CollisionShape3D.new()
	node.shape = shape
	body.transform = at
	body.add_child(node)
	parent.add_child(body)


## The file comes when the first nest comes. True = it is there.
static func load_models(world: World) -> bool:
	var weapons := world.module(&"weapons")
	if weapons == null or weapons.models == null:
		return false
	if weapons.models.has("nest_gun"):
		return true
	if not _asked:
		_asked = true
		if not weapons.models.add_file("nest", await Files.fetch(FILE, Files.FLAT)):
			push_warning("nest: no %s" % FILE)
			return false
	return weapons.models.has("nest_gun")


func build(models: GunModels) -> void:
	built = true
	for i in 2:
		var by := "_1" if i else ""
		for row: Array in [[self, "nest_mount"], [_cradle, "nest_cradle"], [_slide, "nest_gun"]]:
			_shown[i].append(_add(models, row[0], row[1] + by, Vector3.ZERO))
	for role: String in ["muzzle", "case", "eye", "grip_l", "grip_r"]:
		_marks[role] = GunModels.part(_shown[0][2], role)
	for title in PARTS:
		var node := _add(models, _slide, title, Vector3.INF)
		_parts[title] = node
		_rests[title] = node.position
		_shown[0].append(node)
	_shown[2].append(_add(models, self, "far_nest_mount", Vector3.ZERO))
	_shown[2].append(_add(models, _cradle, "far_nest_top", Vector3.ZERO))
	for list in _shown:
		for node: Node3D in list:
			node.visible = false


## `at` INF = the place that the model names.
func _add(models: GunModels, parent: Node3D, title: String, at: Vector3) -> MeshInstance3D:
	var node := models.model(title) as MeshInstance3D
	node.position = TurretModels.pivot(node) if at == Vector3.INF else at
	parent.add_child(node)
	return node


## A place of the gun in the world: muzzle, case, eye, grip_l, grip_r.
func mark(role: String) -> Vector3:
	if _marks.get(role):
		return _marks[role].global_position
	return _axis.global_transform * {"muzzle": Vector3(0, 0, -1.04), "case": Vector3(0.07, 0, -0.2), "eye": Vector3(0, 0.118, 0.56), "grip_l": Vector3(-0.095, 0, 0.5), "grip_r": Vector3(0.095, 0, 0.5)}[role]


## The axes of the gun without its recoil: the origin is the pivot, −z is the barrel.
func axis() -> Transform3D:
	return global_transform * Transform3D(Basis.from_euler(Vector3(pitch, turn, 0)), _cradle.position + Vector3(0, 0.1, 0))


func ahead() -> Vector3:
	return -axis().basis.orthonormalized().z


## The handles of the lid and of the bolt, for the hands.
func lid_at() -> Vector3:
	return _parts[&"nest_lid"].global_transform * Vector3(0, 0.03, 0.2) if built else axis() * Vector3(0, 0.1, 0.15)


func bolt_at() -> Vector3:
	return _parts[&"nest_bolt"].global_transform * Vector3(0.03, 0, 0) if built else axis() * Vector3(0.1, 0, 0.1)


func kick() -> void:
	_kick = 1.0
	_shake = 1.0


## Toward `to` (yaw against the front, pitch) at the speed `most`.
func aim(to: Vector2, most: float, delta: float) -> void:
	var was := turn
	turn = move_toward(turn, to.x, most * delta)
	pitch = move_toward(pitch, to.y, most * 0.7 * delta)
	speed = absf(turn - was) / maxf(delta, 1e-4)


func step(delta: float, eye: Vector3, zoom: float) -> void:
	_clock += delta
	_kick = move_toward(_kick, 0.0, delta * 11.0)
	_shake *= exp(-delta / 0.07)
	rotation = Vector3(-0.3, 0.0, 0.22) * fallen * fallen
	_cradle.rotation.y = turn + _shake * 0.006 * sin(_clock * 97.0)
	_axis.rotation.x = pitch - 0.45 * fallen + _shake * 0.006 * sin(_clock * 71.0)
	_slide.position.z = SLIDE * _kick * _kick
	_level(eye, zoom)
	if level == 0 and built:
		_move_parts()


func _move_parts() -> void:
	var open := 0.0
	var pulled := 0.0
	var belt := rounds > 0
	if change >= 0.0:
		open = smoothstep(OPENS.x, OPENS.y, change) * (1.0 - smoothstep(SHUTS.x, SHUTS.y, change))
		pulled = smoothstep(PULL.x, PULL.y, change) * (1.0 - smoothstep(PULL.y, PULL.z, change))
		belt = change > COMES or change < GONE and rounds > 0
	else:
		pulled = _kick * 0.5          # the handle stands with the bolt in a burst
	_parts[&"nest_lid"].rotation.x = -LID * open
	_parts[&"nest_bolt"].position.z = _rests[&"nest_bolt"].z + BOLT * pulled
	_parts[&"nest_belt"].visible = belt
	_parts[&"nest_belt"].position = _rests[&"nest_belt"] + Vector3(0, -0.006 * _kick, 0)


func _level(eye: Vector3, zoom: float) -> void:
	var d := global_position.distance_to(eye) * zoom
	var want := -1
	var borders := [NEAR, MIDDLE, FAR]
	for i in 3:
		if d < borders[i] + (MARGIN if level == i else 0.0):
			want = i
			break
	if not built or want == level:
		return
	level = want
	for i in 3:
		for node: Node3D in _shown[i]:
			node.visible = i == level
