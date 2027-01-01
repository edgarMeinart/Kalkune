class_name LifeSwing
extends LifeThing
## A swing of a yard: a pendulum that the wind moves and a hand pushes.

const LONG := 1.7                  ## m
const LOSS := 0.22                 ## 1/s
const PUSH := 1.9                  ## rad/s

var _seat: MeshInstance3D
var _angle := 0.0
var _speed := 0.0
var _clock := randf() * 20.0
var _voice: Voice


func make() -> void:
	mesh("swing_frame")
	_seat = mesh("swing_seat")
	var legs := []
	for x: float in [-0.9, 0.9]:
		for z: float in [-0.62, 0.62]:
			var leg := post(0.03, 2.25, Vector3.ZERO)
			var foot := Vector3(x, 0, z)
			leg[1] = Transform3D(Basis(Quaternion(Vector3.UP, foot.direction_to(Vector3(x, 2.2, 0)))), (foot + Vector3(x, 2.2, 0)) / 2.0)
			legs.append(leg)
	solid("metal", legs)


func used(by: int) -> void:
	var from := eye()
	var players := world.module(&"players")
	if players and by != world.module(&"net").my_id:
		var other: RemotePlayer = players.get_player(by)
		if other:
			from = other.position
	_speed += PUSH * (1.0 if to_local(from).z > 0.0 else -1.0)


func _process(delta: float) -> void:
	_clock += delta
	var w := wind()
	var gust := maxf(0.0, sin(_clock * 0.37 + id) * sin(_clock * 0.83) + 0.25) * w.y
	var along := (global_basis.inverse() * Vector3(w.x, 0, w.z)).z
	var dt := minf(delta, 0.05)
	_speed += (-9.81 / LONG * sin(_angle) - LOSS * _speed - along * gust * 1.1) * dt
	_angle += _speed * dt
	_seat.rotation.x = _angle
	if eye().distance_squared_to(global_position) > 900.0:
		if _voice:
			_voice.stop(0.5)
			_voice = null
		return
	if _voice == null and absf(_speed) > 0.12:
		_voice = loop("life_swing_loop", 0.01)
	if _voice:
		_voice.gain(snappedf(clampf(absf(_speed) * 0.9, 0.0, 1.0), 0.1))


func _exit_tree() -> void:
	if _voice:
		_voice.stop(0.2)


func usable(from: Vector3, to: Vector3) -> Dictionary:
	var d := aimed(from, to, 0.6, 0.45)
	return {} if d < 0.0 else {"dist": d, "rank": UseKey.THING, "parts": [{"icon": "fast" if Glyphs.has("fast") else "run"}], "text": I18n.text("life.swing"), "use": func() -> void: life.send({"t": "luse", "i": id})}
