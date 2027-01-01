class_name PageLook
## Colours, boxes and letters of the wheel and the inventory: canvas, paper and brass, square corners. The font is that of the HUD, a title has
## the letters of the first page.

const CREAM := Color("f1ecdd")
const BRASS := Color("e0b45a")
const PALE := Color("b3b097")
const GOOD := Color("8fcf7c")
const BAD := Color("f0876b")
const NIGHT := Color("0b1210")
const INK := Color("2c1c08")
const PAPER := Color("dec3a8")
const CLOTH := Color("3d4a35")

static var _boxes: Dictionary[String, StyleBoxFlat] = {}


static func font(weight := 600) -> Font:
	return Glyphs.font(weight)


static func flat(fill: Color, pad := Vector2.ZERO, edge := Color.TRANSPARENT, left := 0, top := left, right := left, bottom := left) -> StyleBoxFlat:
	var key := "%s|%s|%s|%d|%d|%d|%d" % [fill, pad, edge, left, top, right, bottom]
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.bg_color = fill
		b.border_color = edge
		b.border_width_left = left
		b.border_width_top = top
		b.border_width_right = right
		b.border_width_bottom = bottom
		b.content_margin_left = pad.x
		b.content_margin_right = pad.x
		b.content_margin_top = pad.y
		b.content_margin_bottom = pad.y
		b.anti_aliasing = false
		_boxes[key] = b
	return _boxes[key]


## Tent canvas with a hem: weapons/art/canvas.webp, 2 px for a px of the picture.
static func canvas() -> StyleBoxTexture:
	var out := StyleBoxTexture.new()
	out.texture = load("res://weapons/art/canvas.webp")
	out.set_texture_margin_all(16)
	out.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	out.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	out.set_content_margin_all(18)
	out.content_margin_top = 24
	return out


static func label(words: String, size := 18, color := CREAM, weight := 600) -> Label:
	var out := Label.new()
	out.text = words
	out.add_theme_font_override("font", font(weight))
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


## The name of a part of the page, `above` px under what is before it.
static func title(words: String, above := 0) -> Control:
	var out := MarginContainer.new()
	out.add_theme_constant_override("margin_left", 6)
	out.add_theme_constant_override("margin_top", above)
	out.add_theme_constant_override("margin_bottom", 6)
	var inside := label(words, 16, BRASS)
	inside.add_theme_font_override("font", Glyphs.pixel_font())
	inside.clip_text = true
	out.add_child(inside)
	return out


## A paper tag.
static func tag(words: String, size: int) -> Label:
	var out := label(words, size, INK)
	out.add_theme_stylebox_override("normal", flat(PAPER, Vector2(size * 0.4, 0)))
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out


## A row of a list: `inside` (a control that does not take the mouse) on the bare canvas. The chosen one has a brass edge.
static func row(inside: Control, press: Callable, on := false, pad := Vector2(6, 2)) -> Button:
	var out := Button.new()
	out.add_theme_stylebox_override("normal", flat(Color(BRASS, 0.2), pad, BRASS, 4, 0, 0, 0) if on else flat(Color.TRANSPARENT, pad))
	out.add_theme_stylebox_override("disabled", flat(Color.TRANSPARENT, pad))
	out.add_theme_stylebox_override("hover", flat(Color(BRASS, 0.3), pad, BRASS, 4, 0, 0, 0) if on else flat(Color(CREAM, 0.1), pad))
	out.add_theme_stylebox_override("pressed", flat(Color(BRASS, 0.34), pad, BRASS, 4, 0, 0, 0))
	out.add_theme_stylebox_override("focus", flat(Color.TRANSPARENT, pad, BRASS, 2))
	out.pressed.connect(press)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = pad.x
	inside.offset_right = -pad.x
	inside.offset_top = pad.y
	inside.offset_bottom = -pad.y
	out.add_child(inside)
	var fit := func() -> void: out.custom_minimum_size.y = inside.get_combined_minimum_size().y + 2.0 * pad.y
	inside.minimum_size_changed.connect(fit)
	fit.call()
	return out


## A button that does something; `strong` = the one that most players want.
static func push(words: String, press: Callable, strong := false) -> Button:
	var out := Button.new()
	out.text = words
	out.add_theme_font_override("font", font())
	out.add_theme_font_size_override("font_size", 18)
	var fill := BRASS if strong else CLOTH
	var pad := Vector2(13, 5)
	out.add_theme_stylebox_override("normal", flat(fill, pad, fill.darkened(0.45), 0, 0, 0, 3))
	out.add_theme_stylebox_override("hover", flat(fill.lightened(0.15), pad, fill.darkened(0.45), 0, 0, 0, 3))
	out.add_theme_stylebox_override("pressed", flat(fill.darkened(0.15), pad, fill.darkened(0.45), 0, 3, 0, 0))
	out.add_theme_stylebox_override("disabled", flat(Color(CLOTH, 0.45), pad))
	out.add_theme_stylebox_override("focus", flat(Color.TRANSPARENT, pad, CREAM, 2))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		out.add_theme_color_override(state, INK if strong else CREAM)
	out.add_theme_color_override("font_disabled_color", Color(PALE, 0.6))
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.pressed.connect(press)
	return out
