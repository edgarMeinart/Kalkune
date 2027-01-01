class_name Walker
extends RefCounted
## The steps of one player from the way of his feet: the stride, a jump and a landing, the rungs of a ladder, the wading and
## the strokes in the water. `own` = the own player: his sounds have no direction.

const SWIM_DEPTH := 1.2      ## m of water over the feet: no steps, the strokes of a swimmer
## The sound of a foot on a surface; another one is a hard floor.
const STEPS: Dictionary[String, String] = {"wood": "step_wood", "soft": "step_soft", "tile": "step_tile", "grass": "step_grass", "metal": "step_ladder"}
const RUNS := 3.6            ## m/s: from here on the load of a man rattles

var own := false
var ground := ""             ## the surface of his last step
var _audio: Node
var _last := Vector3(INF, 0, 0)
var _walked := 0.0
var _climbed := 0.0
var _in_air := false
var _fall := 0.0
var _low := false
var _deep := INF


func _init(audio: Node, is_own: bool) -> void:
	_audio = audio
	own = is_own


## `on_floor` is known only for the own player; null = by the speed of the fall.
func move(feet: Vector3, delta: float, crouched: bool, on_floor: Variant = null, on_ladder := false) -> void:
	if delta <= 0.0:
		return
	var run := Vector2(feet.x - _last.x, feet.z - _last.z).length()
	var vy := (feet.y - _last.y) / delta
	_last = feet
	if not run < 1.0:      # the first frame, a new place after a death
		_walked = 0.0
		_in_air = false
		_low = crouched
		_deep = INF
		return
	var at: Variant = null if own else feet
	var deep: float = _audio.water_over(feet + Vector3(0, 0.02, 0))
	if deep > 0.3 and _deep <= 0.3 and vy < -1.5:
		_audio.play("water_in", at, clampf(-vy / 7.0, 0.25, 1.0))
		_walked = -3.0      # the fall goes on under water, no strokes yet
	_deep = deep
	if deep > SWIM_DEPTH:
		_in_air = false
		_low = crouched
		_walked += Vector2(run, vy * delta).length()
		if _walked > 1.3:
			_walked = 0.0
			_audio.play("swim", at, 1.0 if deep < 1.8 else 0.5)
		return
	if _low != crouched:
		_low = crouched
		_audio.play("cloth", at)
	if on_ladder:
		_in_air = false
		_climbed += absf(vy) * delta
		if _climbed > 0.3:      # one rung
			_climbed = 0.0
			_audio.play("step_ladder", at)
		return
	var floor_now: bool = absf(vy) < 3.5 if on_floor == null else on_floor
	if own and not _in_air and not floor_now and vy > 2.0:
		_audio.play("jump")
	if own and _in_air and floor_now and _fall < -3.0:
		_audio.play("land", null, minf(1.0, -_fall / 8.0))
		_audio.foot(_audio.floor_at(feet), feet, null, minf(1.0, -_fall / 6.0), deep > 0.0)
		_audio.play("gear_run", null, minf(1.0, -_fall / 7.0))
	_in_air = not floor_now
	if not floor_now:
		_fall = vy
		return
	_walked += run
	var speed := run / delta
	if _walked < 0.7 + 0.16 * speed:      # the stride becomes longer with the speed
		return
	_walked = 0.0
	if deep > 0.15:
		_audio.play("step_wade", at, clampf(speed / 4.0, 0.4, 1.0))
		return
	ground = _audio.floor_at(feet)
	_audio.foot(ground, feet, at, clampf(speed / 5.0, 0.3, 1.0) * (0.5 if crouched else 1.0), deep > 0.0)
	if own or feet.distance_to(_audio.ears()) < _audio.GEAR_FAR:
		_audio.play("gear_run" if speed > RUNS else "gear_walk", at, 0.4 if crouched else 1.0)
