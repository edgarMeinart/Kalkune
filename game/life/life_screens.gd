class_name LifeScreens
extends Node3D
## The blue light of a television behind a window: where `Ambience` plays one for the ears, the eyes see it. At most MOST at one time, because
## each one is a short light of the module `lamps`.

const MOST := 2
const REACH := 60.0
const LOOK_S := 1.1

class Screen:
	var light: Object
	var next := 0.0

var _world: World
var _lit: Dictionary[Object, Screen] = {}      ## a pane of `Ambience`
var _look_in := 2.0


func _init(world: World) -> void:
	_world = world
	name = "Screens"


func lit() -> int:
	return _lit.size()


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_S
		_look()
	for s: Screen in _lit.values():      # a cut of the film
		s.next -= delta
		if s.next <= 0.0 and s.light:
			s.next = randf_range(0.12, 1.6)
			s.light.gain = randf_range(0.25, 1.0)


func _look() -> void:
	var audio := _world.module(&"audio")
	var environment := _world.module(&"environment")
	var lamps := _world.module(&"lamps")
	if audio == null or environment == null or lamps == null or audio.ambience == null:
		return
	var eye := _world.player.camera.global_position
	var near: Array[Array] = []
	if environment.night > 0.25:
		var hour := fposmod(environment.abs, 24.0)
		for p: Ambience.Pane in audio.ambience._panes:
			var d := p.at.distance_to(eye)
			if d < REACH and not p.kitchen and p.flat and audio.ambience.mood(p.flat, hour, floori(environment.abs / 24.0)).get("loop", "") == "flat_tv_loop":
				near.append([d, p])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var want := near.slice(0, MOST).map(func(a: Array) -> Object: return a[1])
	for p: Object in _lit.keys():
		if not p in want:
			_lit[p].light.end()
			_lit.erase(p)
	for p: Ambience.Pane in want:
		if not _lit.has(p):
			var s := Screen.new()
			s.light = lamps.flash(p.at + Vector3(0, -0.2, 0), "screen", 1.0)
			_lit[p] = s


func _exit_tree() -> void:
	for s in _lit.values():
		s.light.end()
	_lit.clear()
