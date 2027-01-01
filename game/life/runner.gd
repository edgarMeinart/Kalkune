class_name LifeRunner
extends LifeThing
## A cat or a dog before a house. The server says when it flees: it runs round the corner (`to` of its row) and is gone until nobody is near.

const SPEED := {"cat": 7.2, "dog": 8.5}
const STRIDE := {"cat": 1.05, "dog": 1.7}      ## m of one gallop
const FRAMES := 12

var _node: MeshInstance3D
var _path: PackedVector3Array = []
var _leg := 0
var _runs := false
var _way := 0.0
var _speed := 0.0
var _wait := 0.0
var _yaw := 0.0
var _home := Vector3.ZERO
var _home_yaw := 0.0


func make() -> void:
	_home = position
	_home_yaw = rotation.y
	_yaw = _home_yaw
	_node = MeshInstance3D.new()
	add_child(_node)
	visible = state == 0
	_floor()
	_pose("%s_sit_0" % kind)


func _pose(title: String) -> void:
	_node.mesh = life.models.mesh(title)


func _floor() -> void:
	var hit := world.ray(position + Vector3(0, 0.7, 0), position - Vector3(0, 1.0, 0), Site.LAYER_WORLD)
	if hit:
		position.y = hit.position.y


func change(to: int, from: Vector3, _by: int) -> void:
	super(to, from, _by)
	_runs = to != 0
	if to == 0:
		position = _home
		_yaw = _home_yaw
		rotation = Vector3(0, _yaw, 0)
		_floor()
		_pose("%s_sit_0" % kind)
		visible = true
		return
	_path.clear()
	for p: Array in row.to:
		_path.append(Combat.vec(p))
	_leg = 0
	_way = 0.0
	_speed = 0.0
	_wait = 0.35 if kind == "cat" else 0.6
	_pose("cat_alert" if kind == "cat" else "dog_bark")
	play("life_meow" if kind == "cat" else "life_bark")


func _process(delta: float) -> void:
	if not visible:
		return
	_wait -= delta
	if not _runs:
		if _wait <= 0.0:
			_wait = randf_range(2.0, 7.0)
			_pose("%s_sit_%d" % [kind, randi() % 2])
		return
	if _wait > 0.0:
		return
	if _speed == 0.0 and kind == "dog":
		play("life_whine")
	_speed = minf(SPEED[kind], _speed + 14.0 * delta)
	var step := _speed * delta
	var goal := _path[_leg]
	var way := (goal - position) * Vector3(1, 0, 1)
	if way.length() <= maxf(step, 0.5):
		_leg += 1
		if _leg >= _path.size():
			_runs = false
			visible = false
			return
	_yaw = rotate_toward(_yaw, atan2(-way.x, -way.z), 9.0 * delta)
	position += Vector3.FORWARD.rotated(Vector3.UP, _yaw) * step
	rotation = Vector3(0, _yaw, 0)
	_floor()
	_way += step
	_pose("%s_run_%02d" % [kind, int(_way / STRIDE[kind] * FRAMES) % FRAMES])
