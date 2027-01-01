class_name LifeChimney
extends LifeThing
## Smoke of a stove over a chimney: in the morning and in the evening of a house where somebody heats, by the same schedule on each page.

const EACH := 0.55                 ## s between two clouds

var _next := 0.0


func _process(delta: float) -> void:
	_next -= delta
	if _next > 0.0:
		return
	_next = EACH * randf_range(0.8, 1.2)
	var environment := world.module(&"environment")
	var fx := world.module(&"fx")
	if environment == null or fx == null or not heats(id, environment.abs):
		return
	var w: Vector3 = environment.wind
	var c: Color = environment.light
	var v := Vector3(w.x, 0, w.z).normalized() * (0.25 + 1.5 * w.y) + Vector3(0, 1.15 - 0.5 * w.y, 0)
	fx.smoke(global_position + Vector3(0, 0.1, 0), v * randf_range(0.85, 1.15), randf_range(5.0, 7.5), 0.22, randf_range(1.6, 2.6), Color(0.42, 0.44, 0.48) * Color(c.r, c.g, c.b), 0.3)


## Somebody heats the house `of` at `hours` (since the first midnight).
static func heats(of: int, hours: float) -> bool:
	var day := floori(hours / 24.0)
	var hour := fposmod(hours, 24.0)
	var h := Ambience.habit([of, day, "stove"])
	return hour > 5.0 + h and hour < 9.0 + 2.0 * h or hour > 14.5 + 2.0 * h and hour < 21.5 + 2.0 * h
