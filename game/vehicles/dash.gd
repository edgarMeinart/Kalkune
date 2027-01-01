class_name Dash
extends Control
## The instruments of the Moskvich (dash.js): the picture of the dash, its needles, the lamps and the clock.
## blender/vehicles/moskvich_dash.py made the parts after the factory photo of the 2140 SL and gives their places in the
## picture (extras of `dash_face`: `rects` in px, `face` in m). The tachometer in the left dial is a wish of the owner.
##
## The picture is drawn once for all cars, by day and with the light on. The lamps and the clock are one more small picture, for
## the car of the player. This control draws them in a SubViewport.

enum Page { DAY, NIGHT, LIVE }

const SIZE := Vector2i(2048, 1024)
const LIVE_PX := 512
const SWEEP := deg_to_rad(114.0)          ## from the middle of a dial to an end of its scale
const SPEED_MAX := 160.0
const RPM_MAX := 7000.0
const RPM_RED := 5800.0
const NEEDLE_TAU := 0.09                  ## s: a needle follows its value
const NEAR := 5.0                         ## m: no needles farther than this from the eye
const BLACK := Color("121312")
const PANEL := Color("1b1c1b")
const EDGE := Color("8d8f8b")
const PALE := Color("e9e4c8")
const DIM := Color("4b4d49")
const RED := Color("d2392b")
const GREEN := Color("2fbf71")
const AMBER := Color("ffb43c")
const SEGMENTS: Array[String] = ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg"]

static var _day: ShaderMaterial
static var _night: ShaderMaterial
static var _live: ShaderMaterial
static var _live_port: SubViewport
static var _live_page: Dash
static var _live_state := {}
static var _font: FontVariation               ## the numbers are bold

var page: Page
var rects: Dictionary
var face: Array
var state := {}


## The instruments of one car.
class Face:
	extends Node3D

	var _face: MeshInstance3D
	var _live_part: MeshInstance3D
	var _needles: Array[MeshInstance3D] = []
	var _parts: Array[VehicleModels.Part] = []
	var _angles: Array[float] = [-SWEEP, -SWEEP]
	var _lit := false
	var _bent: Array[ShaderMaterial] = []     ## the pictures of a dash with dents, by day and with the light on

	var _own: Array[ShaderMaterial] = []      ## a kind with instruments of its own: by day, with the light on
	var _full: Array[float] = [RPM_MAX, SPEED_MAX]
	var _sweeps: Array[Vector2] = [Vector2(-SWEEP, SWEEP), Vector2(-SWEEP, SWEEP)]      ## of the two needles, rad from up

	func _init(model: CarModel) -> void:
		var parts := model.parts
		_own = model.dash_materials()
		if _own:
			_full = [model.dash_extras.get("rpm_max", RPM_MAX), model.dash_extras.get("speed_max", SPEED_MAX)]
			for i in 2:
				var sweep: Array = model.dash_extras.get("sweep" if i else "sweep_tach", [-SWEEP, SWEEP])
				_sweeps[i] = Vector2(sweep[0], sweep[1])
				_angles[i] = sweep[0]
		_face = _add(parts.dash_face, 40.0)
		if parts.has("dash_live"):
			_live_part = _add(parts.dash_live, 0.0)
		for title: String in ["needle_tach", "needle_speed"]:
			if parts.has(title):
				_parts.append(parts[title])
				_needles.append(_add(parts[title], 0.0))
		if _own:
			_dress()
		elif Dash._day:
			for node: MeshInstance3D in [_face] + _needles:
				node.material_override = Dash._day
			if _live_part:
				_live_part.material_override = Dash._live

	func _add(part: VehicleModels.Part, far: float) -> MeshInstance3D:
		var out := MeshInstance3D.new()
		out.mesh = part.mesh
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.visibility_range_end = far
		add_child(out)
		return out

	## The face goes in with the body; the needles stay straight.
	func bend(dents: Array[Dent]) -> void:
		if Dash._day == null and _own.is_empty():
			return
		_bent.clear()
		if dents:
			_bent = [_look(0).duplicate(), _look(1).duplicate()]
			VehicleModels.show_dents({"day": _bent[0], "night": _bent[1]}, dents)
		_dress()

	func _look(night: int) -> ShaderMaterial:
		return _own[night] if _own else Dash._night if night else Dash._day

	func _dress() -> void:
		var shared := _look(int(_lit))
		for n in _needles:
			n.material_override = shared
		_face.material_override = _bent[int(_lit)] if _bent else shared

	func show_state(v: Vehicle, kmh: float, far: float, dt: float) -> void:
		var near := far < NEAR and v.st != 2
		var own: bool = v.vehicles.me in v.seats
		_face.visible = v.st != 2
		if _live_part:
			_live_part.visible = near and own
		for n in _needles:
			n.visible = near
		if not near:
			return
		if v.lights != _lit and _look(0):
			_lit = v.lights
			_dress()
		var f := 1.0 - exp(-dt / NEEDLE_TAU)
		for i in _needles.size():
			_angles[i] += (lerpf(_sweeps[i].x, _sweeps[i].y, clampf((kmh if i else v.rpm) / _full[i], 0.0, 1.0)) - _angles[i]) * f
			# clockwise for the driver
			_needles[i].transform = Transform3D(Basis(_parts[i].axis, -_angles[i]), _parts[i].hinge)
		if own and _live_part:
			Dash.show_live({"lights": v.lights, "brake": v.handbrake or v.braking, "reverse": v.reverse, "off": v.rpm == 0.0, "night": v.vehicles.dark(), "clock": v.vehicles.time_of_day()})


static func turn(part: float) -> float:
	return (2.0 * clampf(part, 0.0, 1.0) - 1.0) * SWEEP


## Makes the pictures. `home` holds the viewports.
static func paint(home: Node, models: VehicleModels) -> void:
	var ports: Array[SubViewport] = []
	for p: Page in [Page.DAY, Page.NIGHT, Page.LIVE]:
		var port := SubViewport.new()
		var live: bool = p == Page.LIVE
		var ratio: float = models.cars[0].dash_extras.face[5] / models.cars[0].dash_extras.face[4]
		port.size = Vector2i(LIVE_PX, roundi(LIVE_PX * ratio)) if live else SIZE
		port.render_target_update_mode = SubViewport.UPDATE_ONCE
		port.disable_3d = true
		var sheet := Dash.new()
		sheet.page = p
		sheet.rects = models.cars[0].dash_extras.rects
		sheet.face = models.cars[0].dash_extras.face
		sheet.size = port.size
		port.add_child(sheet)
		home.add_child(port)
		ports.append(port)
		if live:
			_live_port = port
			_live_page = sheet
			_live_state = {}
	_day = _plate(models, ports[0].get_texture(), null)
	_night = _plate(models, ports[0].get_texture(), ports[1].get_texture())
	_live = _plate(models, null, ports[2].get_texture())
	_live.set_shader_parameter("albedo", Vector3.ZERO)
	_live.set_shader_parameter("glow", Vector3.ONE)


static func _plate(models: VehicleModels, picture: Texture2D, glow: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = models._shader([], true)
	m.set_shader_parameter("albedo_map", picture)
	m.set_shader_parameter("rough", 0.6)
	if glow:
		m.set_shader_parameter("glow_map", glow)
		m.set_shader_parameter("glow", Vector3.ONE * 0.55)
	return m


## The lamps and the clock; the picture changes only when one of them changes.
static func show_live(to: Dictionary) -> void:
	if to == _live_state or _live_page == null:
		return
	_live_state = to
	_live_page.state = to
	_live_page.queue_redraw()
	_live_port.render_target_update_mode = SubViewport.UPDATE_ONCE


## The words changed.
static func repaint(home: Node) -> void:
	for port in home.get_children():
		if port is SubViewport and port.get_child_count() and port.get_child(0) is Dash:
			(port.get_child(0) as Dash).queue_redraw()
			port.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	match page:
		Page.DAY:
			draw_rect(Rect2(Vector2.ZERO, size), BLACK)
			_fill("cluster", PANEL)
			_scales(Color.WHITE)
			_plates()
			_fill("needle", AMBER)
			_fill("plain", BLACK)
		Page.NIGHT:                           # the scales and the needles glow with the lights on
			draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
			_scales(Color("9fd8a8"), true)
			_fill("needle", AMBER)
		Page.LIVE:
			if state:
				_lamps()


func _rect(title: String) -> Rect2:
	var r: Array = rects[title]
	return Rect2(r[0], r[1], r[2], r[3])


func _fill(title: String, color: Color) -> void:
	draw_rect(_rect(title), color)


func _box(r: Rect2, fill: Color, line := Color.TRANSPARENT, radius := 10.0, width := 4.0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(roundi(radius))
	if line.a > 0.0:
		box.border_color = line
		box.set_border_width_all(roundi(width))
		r = r.grow(width / 2.0)
	draw_style_box(box, r)


func _write(words: String, at: Vector2, px: int, color: Color) -> void:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.5
	var font := _font
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	draw_string(font, at + Vector2(-wide.x / 2.0, font.get_ascent(px) - wide.y / 2.0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


# the two dials: the scales and the numbers. `only` = without the dark grounds
func _scales(tint: Color, only := false) -> void:
	var cluster := _rect("cluster")
	var k: float = cluster.size.x / face[0]
	var r: float = face[3] * k
	var pale := PALE * tint
	var red := RED * tint
	var ground := Color.BLACK if only else Color("20211f")
	for side: float in [1.0, -1.0]:
		var at := cluster.get_center() + Vector2(side * face[2] * k, 0)
		draw_circle(at, r, ground, true, -1.0, true)
		if not only:
			draw_arc(at, r - 3.0, 0, TAU, 96, Color("070707"), 6.0, true)
		var most := SPEED_MAX if side > 0.0 else RPM_MAX
		var fine := 10.0 if side > 0.0 else 500.0
		if side < 0.0:
			draw_arc(at, r * 0.89, turn(RPM_RED / RPM_MAX) - PI / 2.0, turn(1.0) - PI / 2.0, 32, red, r * 0.12, true)
		for i in roundi(most / fine) + 1:
			var way := Vector2.from_angle(turn(i * fine / most) - PI / 2.0)
			var large := i % 2 == 0
			draw_line(at + way * r * (0.83 if large else 0.88), at + way * r * 0.95, pale, 9.0 if large else 5.0, true)
			if large:
				var v := i * fine
				if side > 0.0:
					_write(str(roundi(v)), at + way * r * (0.60 if v >= 100.0 else 0.65), 50, pale)
				else:
					_write(str(roundi(v / 1000.0)), at + way * r * 0.66, 62, red if v > RPM_RED else pale)
		if side > 0.0:
			_write(I18n.text("dash.kmh"), at + Vector2(0, r * 0.64), 30, pale)
			_write(I18n.text("dash.maker"), at + Vector2(0, r * 0.84), 17, DIM * tint)
			if not only:
				_box(Rect2(at + Vector2(-72, r * 0.30), Vector2(144, 36)), Color("0b0b0b"), DIM, 4, 2)
			for i in 6:
				if not only:
					_box(Rect2(at + Vector2(-69 + 23.3 * i, r * 0.30 + 3), Vector2(21, 30)), PALE if i == 5 else Color("151515"), Color.TRANSPARENT, 2)
				_write("068836"[i], at + Vector2(-58.5 + 23.3 * i, r * 0.30 + 19), 25, Color("151515") if i == 5 and not only else pale)
		else:
			_write(I18n.text("dash.rpm"), at + Vector2(0, r * 0.30), 30, pale)
			_write("×1000", at + Vector2(0, r * 0.46), 28, pale)
			# fuel and temperature: the two sectors of the real dial, small
			for g: Array in [[-1.0, I18n.text("dash.fuel"), "0", "1", 0.72], [1.0, "t°", "50", "110", 0.48]]:
				var x: float = g[0] * r * 0.24
				var w := r * 0.36
				var y := r * 0.80
				_write(g[1], at + Vector2(x, y - 20), 15, pale)
				_box(Rect2(at + Vector2(x - w / 2.0, y - 8), Vector2(w, 12)), pale, Color.TRANSPARENT, 3)
				draw_rect(Rect2(at + Vector2(x - w / 2.0 if g[0] < 0.0 else x + w / 2.0 - w * 0.18, y - 8), Vector2(w * 0.18, 12)), red)
				draw_rect(Rect2(at + Vector2(x - w / 2.0 + w * g[4] - 2, y - 11), Vector2(5, 18)), Color("111111"))
				_write(g[2], at + Vector2(x - w / 2.0 + 5, y + 16), 13, pale)
				_write(g[3], at + Vector2(x + w / 2.0 - 6, y + 16), 13, pale)


func _vent(r: Rect2) -> void:
	_box(r, Color("0a0a0a"), EDGE, 8, 5)
	for i in range(1, 6):
		draw_rect(Rect2(r.position + Vector2(12, i * r.size.y / 6.0 - 4), Vector2(r.size.x - 24, 8)), Color("2d2e2c"))
	for i in range(1, 4):
		draw_rect(Rect2(r.position + Vector2(i * r.size.x / 4.0 - 3, 10), Vector2(6, r.size.y - 20)), Color("1a1b1a"))
	_box(Rect2(r.get_center() - Vector2(14, 9), Vector2(28, 18)), Color("3a3b39"), Color.TRANSPARENT, 4)


func _knob(at: Vector2, r: float) -> void:
	draw_circle(at, r, Color("0c0c0c"), true, -1.0, true)
	draw_arc(at, r, 0, TAU, 48, EDGE, 4.0, true)
	draw_rect(Rect2(at + Vector2(-2, -r + 4), Vector2(4, r * 0.5)), PALE)


# the plates of the dash: switches, vents, heater, the radio А-275, the tray
func _plates() -> void:
	var r := _rect("switches")
	_box(r, PANEL, EDGE, 6, 5)
	for i in 3:
		var key := Rect2(r.position + Vector2(14 + i * 100, 16), Vector2(92, r.size.y - 32))
		_box(key, Color("0e0f0e"), Color("2b2c2a"), 8)
		var m := key.get_center() + Vector2(0, 14)
		match i:
			0:                                    # the heated rear window
				draw_rect(Rect2(m - Vector2(22, 15), Vector2(44, 30)), PALE, false, 3)
				for x: float in [-10.0, 0.0, 10.0]:
					draw_line(m + Vector2(x, -10), m + Vector2(x, 10), PALE, 3)
			1:                                    # the fan
				for a in 4:
					draw_line(m, m + Vector2.from_angle(a * PI / 2.0 + 0.4) * 19.0, PALE, 7, true)
			2:                                    # the light
				draw_arc(m, 9, 0, TAU, 24, PALE, 3, true)
				for a in 8:
					draw_line(m + Vector2.from_angle(a * PI / 4.0) * 14.0, m + Vector2.from_angle(a * PI / 4.0) * 20.0, PALE, 3, true)
	r = _rect("vents")
	draw_rect(r, PANEL)
	_vent(Rect2(r.position + Vector2(8, 8), Vector2(r.size.x * 0.40, r.size.y - 16)))
	_vent(Rect2(r.position + Vector2(r.size.x * 0.6 - 8, 8), Vector2(r.size.x * 0.40, r.size.y - 16)))
	_box(Rect2(r.position + Vector2(r.size.x * 0.43, 22), Vector2(r.size.x * 0.14, r.size.y - 44)), Color("0e0f0e"), Color("3a3b39"), 8)
	draw_arc(r.get_center() - Vector2(0, 8), 13, 0, TAU, 32, Color("b9d3ea"), 4, true)
	draw_line(r.get_center() + Vector2(0, 5), r.get_center() + Vector2(0, 26), Color("b9d3ea"), 4)
	r = _rect("heater")
	_box(r, PANEL, EDGE, 6, 4)
	_knob(r.position + Vector2(78, r.size.y / 2.0), 40)
	draw_polyline(PackedVector2Array([r.position + Vector2(78, r.size.y / 2.0 - 14), r.position + Vector2(92, r.size.y / 2.0 + 10), r.position + Vector2(64, r.size.y / 2.0 + 10), r.position + Vector2(78, r.size.y / 2.0 - 14)]), RED, 3, true)
	for s: Array in [[0.32, 0.45], [0.68, 0.38]]:
		_box(Rect2(r.position + Vector2(170, r.size.y * s[0] - 9), Vector2(250, 18)), Color("050505"), Color.TRANSPARENT, 6)
		_box(Rect2(r.position + Vector2(170 + 250 * s[1], r.size.y * s[0] - 17), Vector2(62, 34)), Color("3b3c3a"), Color("0a0a0a"), 5, 3)
	_box(Rect2(r.position + Vector2(440, r.size.y * 0.32 - 12), Vector2(44, 24)), Color("2c69b4"), Color.TRANSPARENT, 4)
	_box(Rect2(r.position + Vector2(440, r.size.y * 0.68 - 12), Vector2(44, 24)), Color("d9d9d2"), Color.TRANSPARENT, 4)
	_knob(r.position + Vector2(550, r.size.y / 2.0), 34)
	r = _rect("radio")
	_box(r, Color("161716"), Color("c9cac4"), 6, 6)
	_knob(r.position + Vector2(72, r.size.y / 2.0), 46)
	_knob(r.position + Vector2(r.size.x - 72, r.size.y / 2.0), 46)
	_box(Rect2(r.position + Vector2(145, 24), Vector2(r.size.x - 290, 74)), Color("23302b"), Color("777a74"), 4, 3)
	for i in 13:
		draw_rect(Rect2(r.position + Vector2(165 + i * 22, 56), Vector2(2, 10 if i % 3 else 18)), PALE)
	_write("52  60  75  100  150", r.position + Vector2(r.size.x / 2.0, 42), 18, PALE)
	_write("66  68  70  72  73", r.position + Vector2(r.size.x / 2.0, 86), 16, PALE)
	draw_rect(Rect2(r.position + Vector2(r.size.x * 0.44, 28), Vector2(4, 66)), RED)
	for i in 5:
		_box(Rect2(r.position + Vector2(150 + i * 61, 118), Vector2(54, 40)), Color("d6d5cc"), Color("0a0a0a"), 4, 3)
	r = _rect("tray")
	_box(r, Color("101110"), Color("30312f"), 8, 5)
	_box(Rect2(r.position + Vector2(18, 14), Vector2(74, r.size.y - 28)), Color("1f201e"), Color("3a3b39"), 6)
	_box(Rect2(r.position + Vector2(112, 14), Vector2(r.size.x - 130, r.size.y - 28)), Color("050505"), Color("2a2b29"), 14)


func _lamps() -> void:
	var dark: bool = state.night
	draw_rect(Rect2(Vector2.ZERO, size), Color("050505") if dark else Color("1a1b1a"))
	var list: Array[Array] = [
		[state.lights, GREEN, I18n.text("dash.lights"), 38], [state.reverse, Color("c9c9bf"), "R", 50], [state.brake, RED, "( ! )", 50],
		[state.lights, Color("2c7be0"), "≡D", 50], [state.off, RED, I18n.text("dash.oil"), 32], [state.off, RED, "− +", 52]]
	for i in 6:
		var r := Rect2(14 + i % 3 * 164, 22 + i / 3 * 100, 156, 84)
		_box(r, list[i][1] if list[i][0] else Color("0c0d0c"), Color("303230"), 8, 4)
		_write(list[i][2], r.get_center(), list[i][3], Color.WHITE if list[i][0] else Color("3b3d3a"))
		draw_circle(Vector2(66 + i * 76, size.y * 0.545), 17, Color("060606"), true, -1.0, true)
		draw_arc(Vector2(66 + i * 76, size.y * 0.545), 17, 0, TAU, 32, Color("3a3b39"), 4, true)
	var top := size.y * 0.64
	var high := size.y * 0.31
	_box(Rect2(14, top, size.x - 28, high), Color("020604"), Color("30322f"), 10, 6)
	var on := Color(0.275, 1.0, 0.588, 0.55 if dark else 1.0)
	var digits: String = state.clock.replace(":", "")
	for i in mini(4, digits.length()):
		_digit(int(digits[i]), Rect2([62, 156, 282, 376][i], top + high * 0.19, 74, high * 0.62), on)
	for f: float in [0.28, 0.64]:
		draw_rect(Rect2(249, top + high * 0.19 + high * 0.62 * f, 13, 13), on)


# 7 segments as the green display Электроника Б12-22 of the car
func _digit(d: int, r: Rect2, on: Color) -> void:
	var w := r.size.x
	var h := r.size.y
	var t := w * 0.17
	var m := h / 2.0
	var bars := {"a": [t, 0, w - 2 * t, t], "g": [t, m - t / 2, w - 2 * t, t], "d": [t, h - t, w - 2 * t, t], "f": [0, t, t, m - 1.5 * t], "b": [w - t, t, t, m - 1.5 * t],
		"e": [0, m + t / 2, t, m - 1.5 * t], "c": [w - t, m + t / 2, t, m - 1.5 * t]}
	for s: String in bars:
		var b: Array = bars[s]
		draw_rect(Rect2(r.position + Vector2(b[0], b[1]), Vector2(b[2], b[3])), on if SEGMENTS[d].contains(s) else Color(0.157, 0.353, 0.235, 0.18))
