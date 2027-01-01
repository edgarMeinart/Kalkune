class_name Glyphs
extends RefCounted
## The icons of the HUD and of the menus (hud/art: pixel pictures of tools/icons.py, some with frames), the guns, the font and the small parts that all pages share.

const CREAM := Color("f1ecdd")
const PAINT := Color("e2d5b4")
const BRASS := Color("e0b45a")
const DADO := Color("14281b")
const RED := Color("ff5a3c")
## The pictogram of each weather.
const WEATHER: Dictionary[String, String] = {"clear": "clear", "cloudy": "sun", "overcast": "cloud", "drizzle": "drizzle", "rain": "rain", "fog": "fog", "sleet": "snow"}
const SCALE := 3               ## px of a texture for a px of a picture: its squares stay sharp at each size on the screen
const GUN_ASPECT := 150.0 / 62.0
const C4 := 4                  ## the charge is a brick: its silhouette says nothing, the pictogram does
const FLAMER := 14
const KATANA := 15
const CHAINSAW := 16
const SQUARE := {C4: "c4", FLAMER: "flame", KATANA: "katana", CHAINSAW: "chainsaw"}      ## guns with an icon

static var _icons: Dictionary = (load("res://hud/art/icons.json") as JSON).data
static var _atlas: Image = load("res://hud/art/icons.webp")
static var _textures: Dictionary[String, ImageTexture] = {}
static var _fonts: Dictionary[int, Font] = {}
static var _palette: Array = (load("res://hud/art/palette.json") as JSON).data.map(func(c: String) -> Color: return Color(c))
static var _palette_at: Array = _palette.map(_lab)
static var _near: Dictionary[int, Color] = {}


static func has(name: String) -> bool:
	return _icons.has(name)


## The row of an icon in icons.json: at, size, frames, fps, once, rest, box.
static func info(name: String) -> Dictionary:
	if not _icons.has(name):         # the build of the page has no script errors: say it
		push_error("glyphs: no icon %s" % name)
	return _icons.get(name, {})


static func frames(name: String) -> int:
	return info(name).get("frames", 1)


## The frame that stands still.
static func rest(name: String) -> int:
	return info(name).get("rest", 0)


## The frame at `now` ms, `age` ms after it came to the screen. All loops have one clock: a row that is built again does not jump.
static func frame_at(name: String, now: int, age: int) -> int:
	var row := info(name)
	if row.get("once", false):
		var k := int(age * row.fps / 1000.0)
		return k if k < row.frames else rest(name)
	return int(now * row.get("fps", 0) / 1000.0) % int(row.get("frames", 1))


## A frame of the icon `name` in its colours, −1 = the still one.
static func texture(name: String, frame := -1) -> Texture2D:
	return _of(name, frame, false)


## Its outline, filled white.
static func mask(name: String, frame := -1) -> Texture2D:
	return _of(name, frame, true)


static func _of(name: String, frame: int, white: bool) -> Texture2D:
	var key := "%s|%d|%s" % [name, frame, white]
	if not _textures.has(key):
		var image := picture(name, frame, white)
		if image == null:
			return null
		image.resize(image.get_width() * SCALE, image.get_height() * SCALE, Image.INTERPOLATE_NEAREST)
		image.generate_mipmaps()
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## A frame in its real px.
static func picture(name: String, frame := -1, white := false) -> Image:
	var row := info(name)
	if row.is_empty():
		return null
	var side := Vector2i(int(row.size[0]), int(row.size[1]))
	var image := _atlas.get_region(Rect2i(Vector2i(int(row.at[0]) + (side.x + 1) * (rest(name) if frame < 0 else frame), int(row.at[1])), side))
	image.convert(Image.FORMAT_RGBA8)
	if white:
		image.adjust_bcs(50.0, 1.0, 1.0)
	return image


## Draws the still icon with its middle at `at`, `side` px wide, turned by `angle`.
static func stamp(on: CanvasItem, name: String, at: Vector2, side: float, angle := 0.0, tint := Color.WHITE) -> void:
	var t := texture(name)
	var box := Vector2(side, side * t.get_height() / t.get_width())
	if angle == 0.0:
		on.draw_texture_rect(t, Rect2(at - box / 2.0, box), false, tint)
		return
	on.draw_set_transform(at, angle)
	on.draw_texture_rect(t, Rect2(-box / 2.0, box), false, tint)
	on.draw_set_transform(Vector2.ZERO)


## A drawing as a texture with levels for smaller sizes. `scale` = px for a unit of the drawing.
static func svg(body: String, view: Vector2, scale := 2.0) -> Texture2D:
	var key := "%s|%s" % [scale, body]
	if not _textures.has(key):
		var image := Image.new()
		var err := image.load_svg_from_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 %s %s\" width=\"%s\" height=\"%s\">%s</svg>" % [view.x, view.y, view.x, view.y, body], scale)
		if err != OK:
			push_error("glyphs: %s" % error_string(err))
			return null
		image.generate_mipmaps()
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]


## The colour of the palette of all icons that is next to `c`.
static func nearest(c: Color) -> Color:
	var key := c.to_rgba32() & 0xF8F8F8FF
	if not _near.has(key):
		var at := _lab(c)
		var least := INF
		for i in _palette.size():
			var d := at.distance_squared_to(_palette_at[i])
			if d < least:
				least = d
				_near[key] = _palette[i]
	return _near[key]


## OKLab with a stronger hue, as in tools/icons.py.
static func _lab(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	var m := Vector3(pow(0.4122214708 * l.r + 0.5363325363 * l.g + 0.0514459929 * l.b, 1.0 / 3.0), pow(0.2119034982 * l.r + 0.6806995451 * l.g + 0.1073969566 * l.b, 1.0 / 3.0), pow(0.0883024619 * l.r + 0.2817188376 * l.g + 0.6299787005 * l.b, 1.0 / 3.0))
	return Vector3(m.dot(Vector3(0.2104542553, 0.7936177850, -0.0040720468)), 2.8 * m.dot(Vector3(1.9779984951, -2.4285922050, 0.4505937099)), 2.8 * m.dot(Vector3(0.0259040371, 0.7827717662, -0.8086757660)))


static func icon(name: String, side := 48.0, cls := "") -> Pict:
	return _pict(name, Vector2(side, side), cls)


## Gun `w` (its index in arsenal.json) `height` px high, or its icon.
static func gun(w: int, height := 48.0, cls := "") -> Pict:
	return icon(SQUARE[w], height, cls) if SQUARE.has(w) else _pict("gun.%d" % drawn(w), Vector2(height * GUN_ASPECT, height), cls)


## The gun whose picture gun `w` has: its own, or that of the gun whose clips it uses.
static func drawn(w: int) -> int:
	return w if has("gun.%d" % w) or w < 0 or w >= Arsenal.guns.size() else Arsenal.number(Arsenal.poses(w))


static func _pict(name: String, side: Vector2, cls: String) -> Pict:
	var n := Pict.new()
	n.custom_minimum_size = side
	n.size = side
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.icon = name
	return n.mark(cls)


## Fira Sans Extra Condensed (OFL), 600 or 800: Latin with Latvian, Cyrillic.
static func font(weight := 600) -> Font:
	if not _fonts.has(weight):
		var files: Array[Font] = []
		for part: String in ["latin", "latin-ext", "cyrillic"]:
			files.append(load("res://hud/font/fira-sans-xc-%d-%s.woff2" % [weight, part]))
		var f := FontVariation.new()
		f.base_font = files[0]
		f.fallbacks = [files[1], files[2]]
		_fonts[weight] = f
	return _fonts[weight]


## Press Start 2P (OFL): the letters of the first page and of the pause. Its grid is 8 × 8, so a size of 8 px × n is even.
static func pixel_font() -> Font:
	return load("res://hud/font/press-start-2p.ttf")


static func label(text: String, px: int, weight := 600, color := CREAM, shadow := false) -> Label:
	var n := Label.new()
	n.text = text
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.add_theme_font_override("font", font(weight))
	n.add_theme_font_size_override("font_size", px)
	n.add_theme_color_override("font_color", color)
	n.add_theme_constant_override("line_spacing", 0)
	if shadow:
		n.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		n.add_theme_constant_override("outline_size", 8)
		n.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.3))
		n.add_theme_constant_override("shadow_offset_x", 0)
		n.add_theme_constant_override("shadow_offset_y", 1)
		n.add_theme_constant_override("shadow_outline_size", 12)
	return n


## A key with its letter, `px` = the size of the letter.
static func keycap(text: String, px := 40, color := CREAM, shadow := false) -> Control:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = color
	box.set_border_width_all(maxi(2, roundi(0.09 * px)))
	box.set_corner_radius_all(roundi(0.22 * px))
	box.content_margin_left = 0.32 * px
	box.content_margin_right = 0.32 * px
	if shadow:
		box.draw_center = true         # a white door behind it: the key is dark inside
		box.bg_color = Color(0, 0, 0, 0.55)
		box.shadow_color = Color(0, 0, 0, 0.7)
		box.shadow_size = 3
	var n := label(text, px, 800, color, shadow)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.custom_minimum_size = Vector2(1.45, 1.45) * px
	n.add_theme_stylebox_override("normal", box)
	return n


## The controls of `parts`. A part is a text (String), a pictogram ({icon, cls} or a StringName), a gun ({gun, cls}), a key
## ({key: action}), a coloured text ({text, cls}) or a Control.
static func controls(parts: Array, px: int, icon_px: float, gun_px := icon_px, shadow := true, weight := 600) -> Array[Control]:
	var out: Array[Control] = []
	for p: Variant in parts:
		if p is Control:
			out.append(p)
		elif p is StringName:
			out.append(icon(p, icon_px))
		elif p is Dictionary and p.has("icon"):
			out.append(icon(p.icon, icon_px, p.get("cls", "")))
		elif p is Dictionary and p.has("gun"):
			out.append(gun(int(p.gun), gun_px, p.get("cls", "")))
		elif p is Dictionary and p.has("key"):
			out.append(keycap(Binds.action_label(p.key), px, CREAM, shadow))
		else:
			var word: String = p.get("text", "") if p is Dictionary else str(p)
			var n := label(word, px, weight, RED if p is Dictionary and p.get("cls", "").contains("bad") else CREAM, shadow)
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			out.append(Lines.one(n, px))
	return out


## `parts` become the content of `box`.
static func fill(box: Container, parts: Array, px: int, icon_px: float, gun_px := icon_px, shadow := true, weight := 600) -> void:
	for n in box.get_children():
		box.remove_child(n)
		n.queue_free()
	for n in controls(parts, px, icon_px, gun_px, shadow, weight):
		box.add_child(n)
