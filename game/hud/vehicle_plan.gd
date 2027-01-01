class_name VehiclePlan
extends Control
## The own vehicle from above, the front up: tyres, engine, seats; of the BTR the turret and the view too. A seat with somebody is bright.

const AREA := Vector2(130, 250)      ## the units of all places here
const HULL := Rect2(-5, 0, 140, 250)
const TYRES: Array[Rect2] = [Rect2(6, 44, 17, 38), Rect2(107, 44, 17, 38), Rect2(6, 172, 17, 38), Rect2(107, 172, 17, 38)]
const SEATS: Array[Rect2] = [Rect2(37, 112, 27, 32), Rect2(66, 112, 27, 32), Rect2(32, 160, 21, 28), Rect2(54.5, 160, 21, 28), Rect2(77, 160, 21, 28)]
const BTR_Y: Array[float] = [46, 88, 132, 174]
const BTR_SEATS: Array[Vector2] = [Vector2(49, 68), Vector2(81, 68), Vector2(65, 108), Vector2(52, 147), Vector2(78, 147), Vector2(52, 171), Vector2(78, 171), Vector2(52, 195)]
const TURRET := Vector2(65, 104)
const PIVOT := Vector2(26, 64)       ## of the turret, in px of its picture
const LOST := Color(1.0, 0.36, 0.3)

var btr := false
var flat := 0                 ## bits: the tyres without air
var engine := 100.0
var taken: Array = []
var places: Array[Rect2] = []      ## of the seats of a kind that is no Moskvich (`VehicleKind.plan`)
var own := -1
var turret := 0.0
var look := 0.0


static func make(is_btr: bool) -> VehiclePlan:
	var n := VehiclePlan.new()
	n.btr = is_btr
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.custom_minimum_size = Vector2(158, 290) if is_btr else Vector2(146, 232)
	n.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return n


func _draw() -> void:
	var k := size.y / (290.0 if btr else 250.0)
	var base := Transform2D(0.0, Vector2(k, k), 0.0, Vector2(14, 44 if btr else 0) * k)
	paint(self, base, btr, func(i: int) -> bool: return i < taken.size() and bool(taken[i]), own, flat, engine if btr else 100.0, 1.0, places)
	if not btr:
		draw_rect(Rect2(45, 24, 40, 8), Color(0.08, 0.09, 0.12, 0.8))
		draw_rect(Rect2(46, 25, 38.0 * clampf(engine / 100.0, 0.0, 1.0), 6), Glyphs.RED if engine < 35.0 else Color("8fdc8f"))
		draw_set_transform(Vector2.ZERO)
		return
	draw_set_transform_matrix(base * Transform2D(-look, TURRET))
	var cone := PackedVector2Array([Vector2.ZERO])
	for i in 9:
		cone.append(Vector2(0, -142).rotated(lerpf(-0.18, 0.18, i / 8.0)))
	draw_colored_polygon(cone, Color(Glyphs.BRASS, 0.3))
	draw_set_transform_matrix(base * Transform2D(-turret, TURRET))
	var side := Vector2(52, 92) * 0.92
	draw_texture_rect(Glyphs.texture("plan.turret"), Rect2(-PIVOT * 0.92, side), false)
	draw_set_transform_matrix(base)
	_seat(self, Rect2(BTR_SEATS[2] - Vector2(9, 10), Vector2(18, 20)), 2 < taken.size() and bool(taken[2]), own == 2, 1.0)
	draw_set_transform(Vector2.ZERO)


## The vehicle without its turret, in the units of `AREA` under `base`: `sits.call(i)` = somebody sits there, `mine` = the seat with the red edge.
static func paint(on: CanvasItem, base: Transform2D, is_btr: bool, sits: Callable, mine: int, no_air := 0, health := 100.0, alpha := 1.0, seats: Array[Rect2] = []) -> void:
	on.draw_set_transform_matrix(base)
	for i in 8 if is_btr else 4:
		var box := Rect2(4 if i % 2 == 0 else 109, BTR_Y[i >> 1], 17, 36) if is_btr else TYRES[i]
		var bad := (no_air >> i) & 1 == 1
		on.draw_texture_rect(Glyphs.mask("tyre") if bad else Glyphs.texture("tyre"), box.grow(4.0) if bad else box, false, Color(Glyphs.RED if bad else Color.WHITE, alpha))
	on.draw_texture_rect(Glyphs.texture("plan.btr" if is_btr else "plan.car"), HULL, false, Color(LOST.lerp(Color.WHITE, clampf(health / 60.0, 0.0, 1.0)), alpha))
	if seats.is_empty():
		seats = SEATS
	for i in BTR_SEATS.size() if is_btr else seats.size():
		_seat(on, Rect2(BTR_SEATS[i] - Vector2(10, 11), Vector2(20, 22)) if is_btr else seats[i], sits.call(i), i == mine, alpha)


static func _seat(on: CanvasItem, box: Rect2, sits: bool, mine: bool, alpha: float) -> void:
	if mine:
		on.draw_texture_rect(Glyphs.mask("seat"), box.grow(6.0), false, Color(Glyphs.RED, alpha))
	on.draw_texture_rect(Glyphs.texture("seat"), box, false, Color(Color(1.25, 1.1, 0.8) if sits or mine else Color(0.42, 0.45, 0.55), alpha))
