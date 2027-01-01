class_name SeatWheel
extends Control
## The wheel of the seats (wheel.js, icons.js): one sector for each seat with its picture and the name of who sits there. The
## mouse moves a virtual pointer from the middle; the sector in its direction is picked.

const R_IN := 92.0
const R_OUT := 262.0
const PICK := 28.0                 ## px of travel before a sector follows the pointer
const REACH := 140.0
const GAP := 0.018
const ICON := Vector2(150, 62)
const LEAST := Vector2(552, 552)      ## px of the page
const GOLD := Color(0.94, 0.84, 0.59, 0.95)

var open := false
var hover := 0
var _names: Array[String] = []
var _who: Array[String] = []
var _kind := 0
var _plan: Array[Rect2] = []     ## `VehicleKind.plan`
var _pointer := Vector2.ZERO
var _travel := 0.0


func _init() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_for(names: Array[String], who: Array[String], kind: int, first: int, plan: Array[Rect2] = []) -> void:
	_plan = plan
	_names = names
	_who = who
	_kind = kind
	hover = first
	_pointer = Vector2.ZERO
	_travel = 0.0
	Stage.fit_page(self, LEAST)
	open = true
	visible = true
	queue_redraw()


func names_of(who: Array[String]) -> void:
	_who = who
	queue_redraw()


func close() -> void:
	open = false
	visible = false


## The pointer went far enough to pick by its direction.
func moved() -> bool:
	return _travel >= PICK


func move(by: Vector2) -> void:
	_pointer += by
	_travel += by.length()
	if _pointer.length() >= PICK:
		hover = posmod(roundi((_pointer.angle() + PI / 2.0) / (TAU / _names.size())), _names.size())
	_pointer = _pointer.limit_length(REACH)
	queue_redraw()


func _draw() -> void:
	if _names.is_empty():
		return
	var c := size / 2.0
	var part := TAU / _names.size()
	for i in _names.size():
		var on := i == hover
		var middle := i * part - PI / 2.0
		var ring := PackedVector2Array()
		for k in 25:
			ring.append(c + Vector2.from_angle(lerpf(middle - part / 2.0 + GAP, middle + part / 2.0 - GAP, k / 24.0)) * (R_OUT + (10.0 if on else 0.0)))
		for k in 25:
			ring.append(c + Vector2.from_angle(lerpf(middle + part / 2.0 - GAP, middle - part / 2.0 + GAP, k / 24.0)) * R_IN)
		draw_colored_polygon(ring, Color(0.878, 0.706, 0.353, 0.34) if on else Color(0.047, 0.086, 0.059, 0.78))
		ring.append(ring[0])
		draw_polyline(ring, GOLD if on else Color(1, 1, 1, 0.18), 3.0 if on else 1.0, true)
		var at := c + Vector2.from_angle(middle) * ((R_IN + R_OUT) / 2.0 + (6.0 if on else 0.0))
		_icon(at - Vector2(0, 12), i, (0.72 if _names.size() > 5 else 1.0), 1.0 if on else 0.8)
		_write(_who[i], at + Vector2(0, 34), 20, Color.WHITE, 130.0)
		_write(_key(i), at - Vector2(0, ICON.y / 2.0 + 22), 16, Color(1, 1, 1, 0.55))
	draw_circle(c, R_IN - 8.0, Color(0.047, 0.086, 0.059, 0.84), true, -1.0, true)
	_write(_names[hover], c - Vector2(0, 10), 27, Color.WHITE, 2.0 * (R_IN - 16.0))
	_write(_who[hover], c + Vector2(0, 16), 19, GOLD, 2.0 * (R_IN - 20.0))


func _key(i: int) -> String:
	return str(i + 1)


# the vehicle from above with this seat bright, its front to the right
func _icon(at: Vector2, seat: int, scale_: float, alpha: float) -> void:
	var k := ICON.y / VehiclePlan.AREA.x * scale_ * 1.08
	var base := Transform2D(PI / 2.0, Vector2(k, k), 0.0, at) * Transform2D(0.0, -VehiclePlan.AREA / 2.0)
	VehiclePlan.paint(self, base, _kind == 1, func(i: int) -> bool: return i == seat, seat, 0, 100.0, alpha, _plan)
	draw_set_transform(Vector2.ZERO)


func _write(words: String, at: Vector2, points: int, color: Color, most := 0.0) -> void:
	if words.is_empty():
		return
	var path := "res://hud/glyphs.gd"
	var font: Font = load(path).font(600) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	if most > 0.0 and wide > most:
		points = int(points * most / wide)
		wide = most
	draw_string(font, at + Vector2(-wide / 2.0, points * 0.36), words, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)
