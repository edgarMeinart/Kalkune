class_name LifeWell
extends LifeThing
## A village well: the crank lets the bucket down and brings it up. The server gives a wounded player health, once in a minute.

const DOWN := 1.35                 ## m: the water under the rim
const WAY_S := 3.4
const DRUM := 0.11                 ## m: its radius

var _drum: MeshInstance3D
var _bucket: MeshInstance3D
var _stand := Vector3.ZERO
var _hangs := Vector3.ZERO
var _time := INF


func make() -> void:
	mesh("well")
	_drum = mesh("well_drum")
	_bucket = mesh("well_bucket")
	_stand = _bucket.position
	_hangs = Vector3(0, _stand.y, 0)
	solid("concrete", [post(0.5, 0.85, Vector3.ZERO), post(0.07, 1.9, Vector3(-0.58, 0, 0)), post(0.07, 1.9, Vector3(0.58, 0, 0))])


func used(_by: int) -> void:
	if _time > WAY_S:
		_time = 0.0
		play("life_well", global_position + Vector3(0, 0.9, 0))


func _process(delta: float) -> void:
	if _time > WAY_S + 0.5:
		return
	_time += delta
	var t := minf(_time, WAY_S)
	# from the rim to the middle, down, up, back to the rim
	var side := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(WAY_S - 0.3, WAY_S, t))
	var deep := DOWN * smoothstep(0.3, 1.3, t) * (1.0 - smoothstep(1.6, WAY_S - 0.3, t))
	_bucket.position = _stand.lerp(_hangs, side) + Vector3(0, 0.05 * side - deep, 0)
	_drum.rotation.x = deep / DRUM


func usable(from: Vector3, to: Vector3) -> Dictionary:
	var d := aimed(from, to, 1.0, 0.6)
	if d < 0.0 or _time < WAY_S:
		return {}
	return {"dist": d, "parts": [{"icon": "water"}], "text": I18n.text("life.well"), "use": func() -> void: life.send({"t": "luse", "i": id})}
