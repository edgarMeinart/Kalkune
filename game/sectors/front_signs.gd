class_name FrontSigns
extends RefCounted
## The signs of the sectors: each state has its own outline and pictogram, so it can be read without its colour. All signs lie in one
## picture: many of them are few draw calls. The colours come from the palette of the options.

const CELL := 112                  ## px of a cell of the picture: a plate of 48 real px twice as large, with a free edge
const DARK := Color("0e1512")
const PALETTES: Array[Dictionary] = [
	{"free": Color("0072b2", 0.22), "threatened": Color("f0e442", 0.3), "assault": Color("e69f00", 0.35), "held": Color("d55e00", 0.3)},
	{"free": Color("0058c8", 0.45), "threatened": Color("fff04a", 0.55), "assault": Color("ff9d00", 0.6), "held": Color("c62a10", 0.52)},
]
const OWN: Array[Color] = [Color("0072b2"), Color("56b4e9"), Color("009e73"), Color("cc79a7"), Color("d55e00"), Color("8b2e16"), Color("f1ecdd")]      ## the player's choice
const OWN_AREA := 0.34
## state -> [its pictogram, the colour of that, px of the sheet for one of its px, its middle]. The plate `plate.<state>` is its outline.
const SHAPES: Dictionary[String, Array] = {
	"free": ["", Glyphs.CREAM, 0, Vector2i.ZERO],
	"threatened": ["warning", DARK, 3, Vector2i(56, 66)],
	"assault": ["bones", DARK, 3, Vector2i(56, 56)],
	"held": ["skull", Glyphs.CREAM, 3, Vector2i(56, 56)],
	"contested": ["flag", Glyphs.CREAM, 2, Vector2i(58, 56)],
}
const BARS: Array[Rect2i] = [Rect2i(36, 72, 40, 10), Rect2i(34, 54, 44, 10), Rect2i(34, 36, 44, 10)]      ## of the shield: the defence
## The final operation, the command post, and what the commander of the horde did at a sector -> its pictogram, at the corner of the sign.
const MARKS: Dictionary[String, String] = {"last": "flare", "post": "post", "nest": "nest", "strong": "stronger", "left": "exit", "probe": "eye", "feint": "feint"}
const LEAST_MARK := 9.0           ## px: half of the side of such a mark

static var _sheet: Texture2D
static var _cells: Dictionary[String, int] = {}


static func sheet() -> Texture2D:
	if _sheet:
		return _sheet
	var parts: Array[Array] = []      # [cell, picture, px for one of its px, its middle]
	var middle := Vector2i(CELL, CELL) / 2
	for st in SHAPES:
		parts.append(["back." + st, "plate.%s.back" % st, 2, middle])
		parts.append(["plate." + st, "plate." + st, 2, middle])
		if SHAPES[st][0]:
			parts.append(["sign." + st, "ink." + SHAPES[st][0], SHAPES[st][2], SHAPES[st][3]])
	parts.append(["safe", "sign.safe", 2, middle])
	for mark in MARKS:
		parts.append(["mark." + mark, "sign.mark", 2, middle])
	var image := Image.create_empty(CELL * (parts.size() + BARS.size()), CELL, false, Image.FORMAT_RGBA8)
	for i in parts.size():
		_cells[parts[i][0]] = i
		_blend(image, i, parts[i][1], parts[i][2], parts[i][3])
	for mark in MARKS:
		_blend(image, _cells["mark." + mark], "ink." + MARKS[mark], 2, middle)
	for i in BARS.size():
		_cells["bar.%d" % i] = parts.size() + i
		image.fill_rect(Rect2i(BARS[i].position + Vector2i(CELL * (parts.size() + i), 0), BARS[i].size), Color.WHITE)
	image.generate_mipmaps()
	_sheet = ImageTexture.create_from_image(image)
	return _sheet


static func _blend(image: Image, cell: int, name: String, k: int, middle: Vector2i) -> void:
	var part := Glyphs.picture(name)
	part.resize(part.get_width() * k, part.get_height() * k, Image.INTERPOLATE_NEAREST)
	image.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(CELL * cell, 0) + middle - part.get_size() / 2)


## The colour of a state; its strength over the ground is the alpha.
static func area(st: String) -> Color:
	var palette: int = Options.opts.palette
	var key := "held" if st == "contested" else st
	if palette < PALETTES.size():
		return PALETTES[palette][key]
	if key in ["free", "held"]:
		return Color(OWN[clampi(Options.opts["freeColor" if key == "free" else "heldColor"], 0, OWN.size() - 1)], OWN_AREA)
	return PALETTES[0][key]


static func color(st: String) -> Color:
	return Color(area(st), 1.0)


## The strength of the patterns.
static func ink() -> float:
	return 0.95 if Options.opts.palette == 1 else 0.7


static func _put(on: CanvasItem, cell: String, at: Vector2, r: float, tint: Color) -> void:
	var side := CELL / 96.0 * r
	on.draw_texture_rect_region(sheet(), Rect2(at - Vector2(side, side), Vector2(side, side) * 2.0), Rect2(_cells[cell] * CELL, 0, CELL, CELL), tint)


## The sign of a state, `r` = half of its side. `defence` 0..100 gives the bars of a shield and the ring of an assault. Safe land has a
## tick at its corner.
static func sign(on: CanvasItem, st: String, at: Vector2, r: float, defence := 100, hot := false, safe := false) -> void:
	sheet()
	if hot:
		r *= 1.2
	_put(on, "back." + st, at, r, Color.WHITE if hot else Color(DARK, 0.9))
	_put(on, "plate." + st, at, r, color(st))
	if st == "free":
		for i in bars(defence):
			_put(on, "bar.%d" % i, at, r, Glyphs.CREAM)
	else:
		_put(on, "sign." + st, at, r, SHAPES[st][1])
	if st == "assault":
		ring(on, at, r, defence)
	if safe:
		_put(on, "safe", at + Vector2(0.85, 0.75) * r, 0.62 * r, Color.WHITE)


## Sector `s` has the mark `name`.
static func has_mark(s: Sectors.Sector, name: String) -> bool:
	return s.last != "" if name == "last" else s.post if name == "post" else s.nest if name == "nest" else s.sign == name


static func marked(s: Sectors.Sector) -> bool:
	return s.nest or s.post or s.sign != "" or s.last != "" or s.belief != ""


## The marks at the corners of a sign: the final operation, the command post or the nest on the left, the last deed of the horde on the right; over it, what a detonator made the
## commander believe: one or two notes, or a crossed one.
static func marks(on: CanvasItem, s: Sectors.Sector, at: Vector2, r: float) -> void:
	var first := "last" if s.last else "post" if s.post else "nest" if s.nest else ""
	if first:
		mark(on, first, at + Vector2(-1.0, -0.95) * r, maxf(LEAST_MARK, 0.66 * r))
	if s.sign:
		mark(on, s.sign, at + Vector2(1.0, -0.95) * r, maxf(LEAST_MARK, 0.66 * r))
	if s.belief:
		var side := maxf(LEAST_MARK, 0.66 * r) * 1.7
		var n := 2 if s.belief == "many" else 1
		for i in n:
			var place := at + Vector2((i - (n - 1) / 2.0) * side * 0.9, -2.1 * r)
			on.draw_circle(place, side * 0.56, Color(DARK, 0.9))
			Glyphs.stamp(on, "sound", place, side * 0.8)
			if s.belief == "deaf":
				on.draw_line(place - Vector2.ONE * side * 0.36, place + Vector2.ONE * side * 0.36, Glyphs.CREAM, maxf(1.5, side * 0.1), true)


static func mark(on: CanvasItem, name: String, at: Vector2, r: float) -> void:
	sheet()
	_put(on, "mark." + name, at, r, Color.WHITE)


static func ring(on: CanvasItem, at: Vector2, r: float, defence: int) -> void:
	on.draw_arc(at, r * 1.24, 0, TAU, 32, Color(DARK, 0.9), 0.4 * r, true)
	if defence > 0:
		on.draw_arc(at, r * 1.24, -PI / 2.0, -PI / 2.0 + TAU * clampf(defence / 100.0, 0.0, 1.0), 32, Glyphs.CREAM, 0.2 * r, true)


## 1 to 3 bars of a shield.
static func bars(defence: int) -> int:
	return clampi(ceili(defence / 34.0), 1, 3)
