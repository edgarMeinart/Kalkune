class_name QuietEye
extends Control
## The eye of the quiet mode (#311): how near the dead are to seeing him. One eye only, for the resident that is nearest to it. Beside it the cause: he is
## in the light of a lamp, in the shade, or in the light of the day.

const SIDE := 84.0
const UP := 196.0                   ## px over the lower edge of a picture of 900 px
const BAR := Vector2(150, 9)
const HALF := 0.02                  ## of the sense: the lid goes up
const OPEN := 0.72

var value := 0.0
var cause := ""
var _seen := 0.0
var _clock := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(PRESET_FULL_RECT)
	visible = false


static func icon_of(v: float) -> String:
	return "eye.closed" if v < HALF else "eye.half" if v < OPEN else "eye.open"


static func cause_of(light: int, night: bool) -> String:
	if light == Sight.Light.LAMP and night:
		return "lit"
	return "shade" if night or light == Sight.Light.DARK else "sun"


func show_eye(level: float, v: float, light: int, night: bool, delta: float) -> void:
	_clock += delta
	_seen = level
	value = v
	cause = cause_of(light, night)
	visible = level > 0.01
	if visible:
		queue_redraw()


func _draw() -> void:
	var k := size.y / 900.0
	var at := Vector2(size.x / 2.0, size.y - UP * k)
	var tint := Color(1, 1, 1, _seen * (0.72 if value < HALF else 1.0))
	var beat := 1.0 + (0.06 * sin(_clock * 14.0) if value >= OPEN else 0.0)
	Glyphs.stamp(self, icon_of(value), at, SIDE * k * beat, 0.0, tint)
	Glyphs.stamp(self, cause, at + Vector2(118, 4) * k, 44.0 * k, 0.0, Color(tint, 0.85 * tint.a))
	if value < HALF:
		return
	var box := Rect2(at + Vector2(-BAR.x / 2.0, 42.0) * k, BAR * k)
	draw_rect(box.grow(2.0 * k), Color(0.03, 0.05, 0.04, 0.8 * _seen))
	draw_rect(Rect2(box.position, box.size * Vector2(value, 1)), Color(Glyphs.BRASS.lerp(Glyphs.RED, smoothstep(0.5, 1.0, value)), _seen))
