extends Node
## Key M: the world map outside the houses, the plan of the house inside; the minimap; the way point over the picture; the
## place texts; the signs at the roads.

const TICK := 0.1                ## s: the place and the plan
const REHEARSAL := 4             ## frames: the map comes nearer at its opening, and each size has letters of its own
const MINI := 432.0              ## px of the minimap: the ground outside, the plan of a house
const MINI_PLAN := 240.0
const MINI_M := 60.0             ## m from its middle to its rim: on foot, in a car
const MINI_CAR_M := 130.0
const SHEET := Vector2(1200, 0)
const SOMETIMES: Array[String] = ["cut", "march", "rounds", "convoy", "supply", "mine", "strike", "tag"]      ## marks that the legend has only while they are on the map
const PAPER := Color("f4f1e6")
const INK := Color("1f3527")

var world: World
var places: Places
var world_map := WorldMap.new()
var letters := MapLetters.new()
var _rehearses := false
var open := false                ## the sheet of key M
var world_shown := false         ## … and it is the world map: it takes the mouse, the keys 1 and 2, the slot KeyF

var _hud := CanvasLayer.new()
var _layer := CanvasLayer.new()
var _mini_port := SubViewport.new()
var _mini := Control.new()
var _mini_ground := Control.new()
var _mini_plan := PlanView.new()
var _mini_signs := Control.new()
var _mini_view := TextureRect.new()
var _marker := Control.new()
var _sheet := PanelContainer.new()
var _frame := Control.new()      ## of the plan, which is as wide as the sheet
var _plan := PlanView.new()
var _caption: Label
var _note: Label
var _place: Array[RichTextLabel] = []
var _online: Array[HBoxContainer] = []
var _clock: Array[HBoxContainer] = []
var _panels := Control.new()
var _tabs := HBoxContainer.new()
var _legend := PanelContainer.new()
var _legend_rows := GridContainer.new()
var _campaign := CampaignCard.new()
var _commander := CommanderCard.new()
var _journal := JournalCard.new()
var _horde_marks: Array[String] = []      ## of the horde and of the front that the legend explains now
var _heat_bar := PanelContainer.new()
var _keys := HBoxContainer.new()
var _tools: MapTools             ## the journey and the artillery
var _scale_text: Label
var _silent := PanelContainer.new()   ## no news from the front
var _bar := Control.new()
var _head := HBoxContainer.new()
var _wait := 0.0
var _half := MINI_M
var _turn := false
var _plan_z := 0.0
var _indoors := false
var _seen := ""


func _init() -> void:
	_hud.layer = 11
	_layer.layer = 20
	add_child(_hud)
	add_child(_layer)
	_layer.visible = false
	_build_mini()
	world_map.visible = false
	_layer.add_child(world_map)
	_build_sheet()
	_build_panels()
	_layer.move_child(_panels, 1)


# ---------------------------------------------------------------- construction

func _build_mini() -> void:
	_mini_port.size = Vector2i(int(MINI), int(MINI))
	_mini_port.disable_3d = true
	_mini_port.transparent_bg = true
	_mini_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_mini_port)
	_mini.size = Vector2(MINI, MINI)
	_mini_port.add_child(_mini)
	for n: Control in [_mini_ground, _mini_plan, _mini_signs]:
		n.size = Vector2(MINI, MINI)
		n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_mini.add_child(n)
	_mini_plan.size = Vector2(MINI_PLAN, MINI_PLAN)
	_mini_plan.scale = Vector2.ONE * MINI / MINI_PLAN
	_mini_ground.draw.connect(func() -> void: world_map.draw_mini(_mini_ground, MINI, _half, func(on: CanvasItem, s: float) -> void: _draw_marks(on, _plan_z, 1.0, 1.0 / s)))
	# the shade of the rim lies over the ground and under the signs
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.7, 1.0])
	fall.colors = PackedColorArray([Color(8 / 255.0, 14 / 255.0, 10 / 255.0, 0.0), Color(8 / 255.0, 14 / 255.0, 10 / 255.0, 0.72)])
	var rim := GradientTexture2D.new()
	rim.gradient = fall
	rim.fill = GradientTexture2D.FILL_RADIAL
	rim.fill_from = Vector2(0.5, 0.5)
	rim.fill_to = Vector2(1.0, 0.5)
	rim.width = 256
	rim.height = 256
	_mini_signs.draw.connect(func() -> void: _mini_signs.draw_texture_rect(rim, Rect2(0, 0, MINI, MINI), false))
	_mini_signs.draw.connect(func() -> void: world_map.draw_mini_signs(_mini_signs, MINI, _half))
	_mini_view.texture = _mini_port.get_texture()
	_mini_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mini_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var round := ShaderMaterial.new()
	round.shader = load("res://map/minimap.gdshader")
	_mini_view.material = round
	_mini_view.visible = false
	_hud.add_child(_mini_view)
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_marker.visible = false
	_marker.draw.connect(func() -> void:
		WorldMap.pin(_marker, Vector2.ZERO, 9.6)
		var font := Glyphs.font()
		var note := WorldMap.metres(_marker.get_meta("far", 0.0))
		var from := Vector2(-font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x / 2.0, 22)
		_marker.draw_string_outline(font, from, note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color(0, 0, 0, 0.7))
		_marker.draw_string(font, from, note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffe7b4")))
	_hud.add_child(_marker)


## Where the minimap lies on the screen; an empty one = it does not show.
func minimap_rect() -> Rect2:
	return _mini_view.get_global_rect() if _mini_view.is_visible_in_tree() else Rect2()


func _head_parts(box: HBoxContainer, color: Color) -> void:
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_override("normal_font", Glyphs.font())
	text.add_theme_font_override("bold_font", Glyphs.font(800))
	text.add_theme_color_override("default_color", color)
	box.add_child(text)
	_place.append(text)
	for list: Array in [_online, _clock]:
		var part := HBoxContainer.new()
		part.add_theme_constant_override("separation", 9)
		part.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		part.set_meta("color", color)
		box.add_child(part)
		list.append(part)


## The plan of a house: a sheet of paper in the middle.
func _build_sheet() -> void:
	var paper := Stage.flat(PAPER)
	paper.content_margin_left = 22
	paper.content_margin_right = 22
	paper.content_margin_top = 16
	paper.content_margin_bottom = 20
	paper.shadow_color = Color(0, 0, 0, 0.5)
	paper.shadow_size = 30
	_sheet.add_theme_stylebox_override("panel", paper)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_sheet.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 30)
	column.add_child(head)
	_head_parts(head, INK)
	_place[0].add_theme_font_size_override("normal_font_size", 28)
	_place[0].add_theme_font_size_override("bold_font_size", 38)
	_plan.names = true
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_frame)
	_frame.add_child(_plan)
	_caption = Glyphs.label("", 17, 800, PlanView.INK)
	_note = Glyphs.label("", 15, 600, PlanView.INK)
	for n: Label in [_caption, _note]:
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Stage.put(_plan, _caption, 20, 4)
	Stage.put(_plan, _note, 20, 24)


## The panels round the world map.
func _build_panels() -> void:
	_panels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_panels)
	var shade := ColorRect.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://map/panels.gdshader")
	shade.material = m
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.name = "Shade"
	_panels.add_child(shade)
	_head.add_theme_constant_override("separation", 30)
	_panels.add_child(_head)
	_head_parts(_head, Glyphs.CREAM)
	_place[1].add_theme_font_size_override("normal_font_size", 30)
	_place[1].add_theme_font_size_override("bold_font_size", 51)
	_place[1].custom_minimum_size.x = 560
	_place[1].size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_head.move_child(_head.add_spacer(false), 1)
	_tabs.add_theme_constant_override("separation", 44)
	_panels.add_child(_tabs)
	var dark := Stage.flat(Color(16 / 255.0, 28 / 255.0, 20 / 255.0, 0.78), Glyphs.BRASS)
	dark.border_width_left = 4
	for side: Array in [[SIDE_LEFT, 18], [SIDE_RIGHT, 26], [SIDE_TOP, 18], [SIDE_BOTTOM, 18]]:
		dark.set_content_margin(side[0], side[1])
	_legend.add_theme_stylebox_override("panel", dark)
	_legend_rows.add_theme_constant_override("v_separation", 6)
	_legend_rows.add_theme_constant_override("h_separation", 30)
	_legend.add_child(_legend_rows)
	_panels.add_child(_legend)
	for n: Control in [_campaign, _commander, _journal]:
		_panels.add_child(n)
	var plain := Stage.flat(Color(16 / 255.0, 28 / 255.0, 20 / 255.0, 0.78))
	plain.set_content_margin_all(12)
	_heat_bar.add_theme_stylebox_override("panel", plain)
	_silent.add_theme_stylebox_override("panel", plain)
	_silent.add_child(Glyphs.label("war.noNews", 25))
	_panels.add_child(_silent)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_heat_bar.add_child(row)
	row.add_child(Glyphs.label("map.less", 25))
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.234, 0.468, 0.723, 1.0])
	gradient.colors = PackedColorArray([Color("264abe"), Color("16aac8"), Color("46be60"), Color("f6d03e"), Color("e8341a")])
	var scale := GradientTexture2D.new()
	scale.gradient = gradient
	var strip := Stage.picture(scale)
	strip.custom_minimum_size = Vector2(260, 14)
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(strip)
	row.add_child(Glyphs.label("map.more", 25))
	_panels.add_child(_heat_bar)
	_keys.add_theme_constant_override("separation", 40)
	_panels.add_child(_keys)
	# the compass and the scale bar: a round length near 150 px
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.custom_minimum_size = Vector2(200, 140)
	_bar.draw.connect(_draw_bar)
	_scale_text = Glyphs.label("", 24, 800, Glyphs.CREAM, true)
	_scale_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_scale_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar.add_child(_scale_text)
	_panels.add_child(_bar)
	world_map.layer_changed.connect(_fill_panels)
	_tools = MapTools.new(self)
	_panels.add_child(_tools)


func _draw_bar() -> void:
	var at := Vector2(158, 42)
	_bar.draw_circle(at, 36.75, Color(16 / 255.0, 28 / 255.0, 20 / 255.0, 0.78), true, -1.0, true)
	_bar.draw_arc(at, 36.75, 0, TAU, 48, Color(Glyphs.PAINT, 0.55), 2.1, true)
	var turn := deg_to_rad(-72.4)
	for half: Array in [[-17.0, Glyphs.RED], [17.0, Color(Glyphs.PAINT, 0.55)]]:
		var shape := PackedVector2Array()
		for p: Vector2 in [Vector2(0, half[0]), Vector2(6, 1), Vector2(-6, 1)]:
			shape.append(at + (p * 1.75).rotated(turn))
		_bar.draw_colored_polygon(shape, half[1])
	var north := I18n.text("map.north")
	_bar.draw_string(Glyphs.font(800), at + Vector2(-56, -14) - Vector2(6, 0), north, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Glyphs.CREAM)
	var w: float = _bar.get_meta("wide", 100.0)
	var from := Vector2(195 - w, 122)
	for pass_: Array in [[Color(0, 0, 0, 0.6), 6.0], [Glyphs.CREAM, 3.0]]:
		_bar.draw_polyline(PackedVector2Array([from, from + Vector2(0, 9), from + Vector2(w, 9), from + Vector2(w, 0)]), pass_[0], pass_[1])


func _fill_panels() -> void:
	_clear(_tabs)
	for n: int in [1, 2]:
		var on := world_map.layer == n
		var tab := PanelContainer.new()
		var line := Stage.flat(Color.TRANSPARENT, Glyphs.RED if on else Color.TRANSPARENT)
		line.border_width_bottom = 5
		line.content_margin_bottom = 10
		tab.add_theme_stylebox_override("panel", line)
		tab.modulate.a = 1.0 if on else 0.62
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(Glyphs.keycap(Binds.label("Digit%d" % n), 24, Glyphs.CREAM, true))
		row.add_child(Glyphs.label("map.terrain" if n == 1 else "map.crowds", 34, 800 if on else 600, Glyphs.CREAM, true))
		tab.add_child(row)
		_tabs.add_child(tab)
	_clear(_legend_rows)
	var view := Vector2(32, 32)
	_legend_row(Glyphs.texture("map.you"), "map.you")
	_legend_row(Glyphs.texture("map.way"), "map.way")
	_legend_rows.columns = 2 if world_map.layer == 1 and world_map.front.shown() else 1
	if world_map.layer == 1:
		if world_map.front.shown():
			for mark in _horde_marks:
				if WorldMap.KINDS.has(mark):
					continue
				var sign := Control.new()
				sign.draw.connect(func() -> void: FrontSigns.mark(sign, mark, Vector2(16, 16), 14.0))
				_legend_row(sign, "cmd.mark.%s" % mark)
			for st in FrontSigns.SHAPES:
				var sign := Control.new()
				sign.draw.connect(func() -> void: FrontSigns.sign(sign, st, Vector2(16, 16), 12.0))
				_legend_row(sign, "war.st.%s" % st)
			if world_map.front.knows_safe():
				var safe := Control.new()
				safe.draw.connect(func() -> void: FrontSigns.sign(safe, "free", Vector2(16, 16), 12.0, 100, false, true))
				_legend_row(safe, "war.safeLand")
			var line := Control.new()
			line.draw.connect(func() -> void: FrontView.draw_sample(line))
			_legend_row(line, "war.line")
		for kind in WorldMap.KINDS:
			if kind == "shop" and world_map.shops.is_empty() or kind in SOMETIMES and not kind in _horde_marks:
				continue
			var sign := Control.new()
			sign.draw.connect(func() -> void: WorldMap.blip(sign, kind, Vector2(16, 16), 15.0))
			_legend_row(sign, WorldMap.KINDS[kind][3])
		_legend_row(Glyphs.texture("map.flats"), "map.flats")
	_legend_row(Glyphs.svg("<path d=\"M2 16H30\" stroke=\"#d8492e\" stroke-width=\"4\"/>", view), "map.fence")
	_clear(_keys)
	for hint: Array in [["mouse", "map.zoom"], ["click", "map.drag"], ["clickR", "map.clear"], [&"detonate", "map.center"], [&"map", "map.close"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 11)
		row.modulate.a = 0.85
		if hint[0] is StringName:
			row.add_child(Glyphs.keycap(Binds.action_label(hint[0]), 22, Glyphs.CREAM, true))
		else:
			row.add_child(Glyphs.icon(hint[0], 34))
		row.add_child(Glyphs.label(hint[1], 25, 600, Glyphs.CREAM, true))
		_keys.add_child(row)
	_fit()


func _legend_row(sign: Variant, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var pic: Control = Stage.picture(sign) if sign is Texture2D else sign
	pic.custom_minimum_size = Vector2(32, 32)
	row.add_child(pic)
	row.add_child(Glyphs.label(key, 25))
	_legend_rows.add_child(row)


static func _clear(box: Node) -> void:
	for n in box.get_children():
		box.remove_child(n)
		n.queue_free()


# ---------------------------------------------------------------- start

func setup(at: World) -> void:
	world = at
	places = Places.new(world.meta, world.kv, await Files.json("models/town_meta.json"))
	places.territory = world.module(&"territory")
	world_map.shops = (load("res://map/shops.json") as JSON).data
	for n: PlanView in [_plan, _mini_plan]:
		n.setup(places, _draw_marks)
	var sectors := world.module(&"sectors") as Sectors
	if sectors:
		world_map.front.open(sectors)
		sectors.war_changed.connect(_fill_panels)
		sectors.war_changed.connect(_order_letters)
	var menu := world.module(&"menu")
	if menu:
		menu.options_changed.connect(_fit)
		menu.options_changed.connect(func() -> void:
			world_map.front.recolor()
			_fill_panels())
		menu.language_changed.connect(func() -> void:
			_seen = ""
			_bar.remove_meta("wide")      # the unit has another word
			_fill_panels()
			letters.clear()
			_order_letters())
	var environment := world.module(&"environment")
	if environment:      # each way to take the map away ends here, also a page that hides its layer
		world_map.visibility_changed.connect(func() -> void: environment.cover(world_map.is_visible_in_tree() and not _rehearses))
	get_viewport().size_changed.connect(_fit)
	get_viewport().size_changed.connect(_order_letters)
	_fill_panels()
	var signs := RoadSigns.new()
	signs.name = "Signs"
	add_child(signs)
	signs.setup(world, (await Files.json("models/detail.json")).tiles, places.town.tiles)
	add_child(letters)
	world_map.named.connect(_order_letters)
	world_map.setup(places)


## While the page loads, the map opens once and is clear as air: its first picture needs 60 ms, for the most part for letters that the engine draws for the
## first time. The names of the war come later, with the join (`_order_letters`).
func warm_up() -> void:
	if not world_map.ready_to_draw:
		await world_map.named
	if open or not Shaders.loading:
		return
	_rehearses = true
	var p := world.player.position
	world_map.me = Vector3(p.x, world.player.yaw, p.z)
	world_map.reopen()
	_write_head(p)
	_show_scale()
	for n: CanvasItem in [world_map, _panels]:
		n.modulate.a = 0.0      # the engine makes the letters all the same, and shows nothing
		n.visible = true
	_layer.visible = true
	for i in REHEARSAL:
		await get_tree().process_frame
	_layer.visible = false
	for n: CanvasItem in [world_map, _panels]:
		n.visible = false
		n.modulate.a = 1.0
	_rehearses = false


## All letters of the first look at the map, in small parts (map_letters.gd).
func _order_letters() -> void:
	world_map.order_letters(letters)
	letters.order_labels(_panels)


func _zoom() -> float:
	var menu := world.module(&"menu") if world else null
	return menu.hud_scale if menu else 1.0


func _fit() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport().get_visible_rect().size
	var z := _zoom()
	# the world map counts in px of the page
	var k := Stage.page_px(world_map)
	world_map.scale = Vector2(k, k)
	world_map.size = view / k
	world_map.front.card.zoom = z / k
	_mini_view.size = Vector2(228, 228) * z
	_mini_view.position = Vector2(view.x - (40 + 222) * z, 30 * z)
	_marker.scale = Vector2(z, z)
	_panels.size = view
	(_panels.get_node("Shade") as Control).size = view
	# a narrow window: the address goes on in more lines and does not lie over the tabs
	_place[1].custom_minimum_size.x = clampf((view.x / z - _tabs.get_combined_minimum_size().x) / 2.0 - 74.0, 230.0, 560.0)
	for row: Array in [[_head, Vector2(0, 0), Vector2(44, 34)], [_tabs, Vector2(0.5, 0), Vector2(0, 34)], [_silent, Vector2(0.5, 0), Vector2(0, 104)], [_campaign, Vector2(1, 0), Vector2(-44, 104)], [_commander, Vector2(1, 0), Vector2(-44, 104)], [_journal, Vector2(0, 0), Vector2(44, 150)], [_legend, Vector2(0, 1), Vector2(44, -96)], [_bar, Vector2(1, 1), Vector2(-44, -96)],
			[_heat_bar, Vector2(0.5, 1), Vector2(0, -96)], [_tools, Vector2(0.5, 1), Vector2(0, -96)], [_keys, Vector2(0.5, 1), Vector2(0, -26)]]:
		var n: Control = row[0]
		n.scale = Vector2(z, z)
		n.size = n.get_combined_minimum_size()
		if n == _head:
			n.size.x = view.x / z - 88.0
		n.position = view * (row[1] as Vector2) + ((row[2] as Vector2) - n.size * (row[1] as Vector2)) * z
	if _campaign.visible:      # one below the other
		_commander.position.y = _campaign.position.y + (_campaign.size.y + 10.0) * z


# ---------------------------------------------------------------- what the other modules ask

## The text of a place, with [b] for the first part.
func place_of(at: Vector3) -> String:
	return places.where(at.x, at.z, at.y)


## The address of the house `id` of the territory.
func address_of(id: int, seen := "") -> String:
	return places.address_of(id, seen)


## Where the card of the first evening lies while the world map is open, and what it must leave free there.
func guide_layer() -> CanvasLayer:
	return _layer


func areas() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n: Control in [_place[1], _tabs, _online[1], _clock[1], _legend, _campaign, _commander, _journal, _silent, _heat_bar, _tools, _keys, _bar]:
		if n.is_visible_in_tree() and n.size.x > 0.0:
			out.append(n.get_global_rect())
	if world_map.goal:
		var side := Vector2.ONE * 2.0 * WorldMap.RING * world_map.scale.x
		out.append(Rect2(world_map.position + world_map.goal_px() * world_map.scale.x - side / 2.0, side))
	return out


## A point under a roof: the site, the garages, the quarter, a detailed house.
func indoors(at: Vector3) -> bool:
	return places.indoors(at) or (places.territory != null and places.territory.has_method("room_at") and not (places.territory.room_at(at) as Dictionary).is_empty())


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if world == null or places == null or not world.player.active:
		return
	if event.is_action_pressed(&"map") and not event.is_echo():
		show_map(not open)
	elif not world_shown:
		return
	elif _tools.input(event):
		pass
	elif event is InputEventMouseMotion:
		world_map.move(event.screen_relative / maxf(1.0, DisplayServer.screen_get_scale()))
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT when event.pressed:
				world_map.press()
			MOUSE_BUTTON_LEFT:
				world_map.release()
			MOUSE_BUTTON_RIGHT when event.pressed:
				world_map.way = {}
			MOUSE_BUTTON_WHEEL_UP when event.pressed:
				world_map.zoom(exp(100.0 * maxf(0.1, event.factor) * 0.0038))
			MOUSE_BUTTON_WHEEL_DOWN when event.pressed:
				world_map.zoom(exp(-100.0 * maxf(0.1, event.factor) * 0.0038))
	elif event.is_action_pressed(&"detonate"):
		world_map.center()
	elif event.is_action_pressed(&"weapon_1") or event.is_action_pressed(&"weapon_2"):
		world_map.layer = 1 if event.is_action_pressed(&"weapon_1") else 2
	else:
		return
	get_viewport().set_input_as_handled()


func show_map(on: bool) -> void:
	var audio := world.module(&"audio") if on != open else null
	if audio:
		audio.play("ui_open" if on else "ui_close")
	open = on
	_update()


func _update() -> void:
	var p := world.player.position
	var me := Vector3(p.x, world.player.yaw, p.z)
	var c := _levels_at(p)
	_indoors = c.plans.size() > 0
	_plan_z = c.z
	if _indoors:
		_mini_plan.show_plans(c.plans, c.z, Vector2(p.x, p.z), 11.0, 0.0, me)
	var was := world_shown
	world_shown = open and not _indoors
	if not world_shown:
		_tools.cancel()
	if world_shown and not was:
		world.player.blind[&"map"] = true
		world_map.me = Vector3(p.x, world.player.yaw, p.z)
		world_map.reopen()
	elif not world_shown:
		world.player.blind.erase(&"map")
	_layer.visible = open and world.player.active      # a pause shows the world
	world_map.visible = world_shown
	_panels.visible = world_shown
	_sheet.visible = open and _indoors
	if not open:
		return
	_write_head(p)
	_silent.visible = world_map.front.silent()
	var commander := world.module(&"commander")
	var horde_marks: Array[String] = []
	if commander:
		horde_marks = commander.legend()
	var battles := world.module(&"battles")
	if battles and battles.march.n:
		horde_marks.append("march")
	var local := world.module(&"local")
	if local:
		for mark: String in local.legend():
			if not mark in horde_marks:
				horde_marks.append(mark)
	for title: StringName in [&"gear", &"quiet"]:
		var node := world.module(title)
		for m: Dictionary in node.map_marks() if node else []:
			if not m.kind in horde_marks:
				horde_marks.append(m.kind)
	if horde_marks != _horde_marks:
		_horde_marks = horde_marks
		_fill_panels()
	var sectors := world.module(&"sectors") as Sectors
	var campaign := world.module(&"campaign")
	var peace: bool = campaign != null and campaign.peace()      # nobody commands then
	var silent := world_map.front.silent()
	var there: bool = world_map.layer == 1 and sectors != null
	var new_size := _campaign.show_campaign(campaign if there else null, sectors.number if sectors else 0, silent)
	new_size = _commander.show_commander(commander if there and not peace else null, sectors, silent) or new_size
	new_size = _journal.show_journal(commander if there and not peace else null, sectors, silent) or new_size
	new_size = _tools.refresh() or new_size
	if new_size:
		_fit()
	if _indoors:
		_draw_sheet(p, me)


## The plans round a point: in a house the rooms 11 m to each side for the minimap; the house for the sheet.
func _levels_at(p: Vector3) -> Dictionary:
	var meta := world.meta
	var house := places.house_at(p.x, p.z, p.y)
	var own := places.storey_at(p.x, p.z, p.y)
	var l := places.k20.local(p.x, p.z)
	var at20 := Places.in_rect(Places.BOX16, l[0], l[1], 3)
	var level := Places.level_16(p.y - places.k20.y if at20 else p.y)
	var lv: Dictionary = meta.levels["F1" if level == "entry" else "AT" if level == "RF" else level]
	var lv18: Dictionary = meta.k18.levels[Places.PLAN18[places.level_18(p.y)]]
	var lv14: Dictionary = meta.k14.levels[Places.PLAN14[places.level_14(p.x, p.z, p.y)]]
	var kv := places.storey_at(p.x, p.z, p.y, 3)
	var plans: Array = []
	if house or own:
		if Places.in_rect(Places.BOX16, p.x, p.z, 12):
			plans.append([lv, null])
		if Places.in_rect(places.bounds18, p.x, p.z, 12):
			plans.append([lv18, null])
		if Places.in_rect(places.bounds14, p.x, p.z, 12):
			plans.append([lv14, null])
		if Places.in_rect(Places.BOX16, l[0], l[1], 12):
			plans.append([lv, places.k20])
		var near := kv if kv else places.storey_at(p.x, p.z, p.y, 12)
		if near:
			plans.append([near.level, near.part.frame])
	var z: float = lv.z
	if kv:
		z = kv.level.z + kv.part.frame.y
	elif Places.in_any(places.rects18, p.x, p.z, 3):
		z = lv18.z
	elif Places.in_rect(places.bounds14, p.x, p.z, 3):
		z = lv14.z
	elif at20:
		z = lv.z + places.k20.y
	return {"plans": plans, "z": z, "house": house, "own": own, "level": level, "lv": lv, "lv18": lv18, "lv14": lv14}


func _draw_sheet(p: Vector3, me: Vector3) -> void:
	var c := _levels_at(p)
	var wide := SHEET.x
	var high := 260.0
	var caption := ""
	var note := ""
	var plans: Array = []
	var z := 0.0
	var middle := Vector2.ZERO
	var px := 1.0
	var turn := 0.0
	if c.own:
		var part: Places.Part = c.own.part
		var e: Array = part.data.extent
		high = 440.0
		px = minf(minf((wide - 40) / (e[2] - e[0]), (high - 70) / (e[3] - e[1])), 40.0)
		var m := part.frame.world((e[0] + e[2]) / 2.0, (e[1] + e[3]) / 2.0)
		middle = Vector2(m[0], m[1])
		turn = part.frame.yaw
		plans = [[c.own.level, part.frame]]
		z = c.own.level.z + part.frame.y
		caption = I18n.named(part.data.title) + (" · %s" % I18n.text("level.n", {"n": c.own.i + 1}) if part.data.levels.size() > 1 else "")
	elif c.house in ["18", "14"]:
		# alone, turned: the street doors at the bottom, as from the street
		var in18: bool = c.house == "18"
		var b := places.bounds18 if in18 else places.bounds14
		var own: Dictionary = c.lv18 if in18 else c.lv14
		high = 520.0 if in18 else 440.0
		px = minf((wide - 40) / (b[3] - b[1]), (high - 70) / (b[2] - b[0]))
		middle = Vector2(b[0] + b[2], b[1] + b[3]) / 2.0
		turn = -PI / 2.0
		plans = [[own, null]]
		z = own.z
		var level := places.level_18(p.y) if in18 else places.level_14(p.x, p.z, p.y)
		caption = I18n.text("map.turned", {"where": "%s · %s" % [I18n.text("place.house", {"n": int(c.house)}), Places.level_name(level)]})
		note = I18n.text("map.note18" if in18 else "map.note14")
	else:
		# house 16, or house 20 alone in its own frame: the same plan
		var in20: bool = c.house == "20"
		px = (wide - 40) / 64.0
		var m: Array = places.k20.world(32, 4.9) if in20 else [32, 4.9]
		middle = Vector2(m[0], m[1])
		turn = places.k20.yaw if in20 else 0.0
		plans = [[c.lv, places.k20 if in20 else null]]
		z = c.lv.z + (places.k20.y if in20 else 0.0)
		caption = I18n.text("map.top", {"where": ("%s · " % I18n.text("place.house", {"n": 20}) if in20 else "") + Places.level_name(c.level)})
	_plan.size = Vector2(wide, high)
	_plan.show_plans(plans, z, middle, px, turn, me)
	_caption.text = caption
	_note.text = note
	var view := get_viewport().get_visible_rect().size
	# as in the page: the letters have the size of its points, the sheet takes at most half of the width
	var css := view.x / maxf(1.0, get_window().size.x / maxf(1.0, DisplayServer.screen_get_scale()))
	var k := minf(1.0, (view.x / css / 2.0 - 44.0) / wide)
	_plan.scale = Vector2(k, k)
	_frame.custom_minimum_size = _plan.size * k
	_sheet.scale = Vector2(css, css)
	_sheet.size = _sheet.get_combined_minimum_size()
	_sheet.position = (view - _sheet.size * css) / 2.0


func _write_head(p: Vector3) -> void:
	var text := place_of(p)
	if world.player.on_ladder:
		text += " · %s" % I18n.text("place.ladder" if world.player._ladder().get("tower", false) else "place.hatchLadder")
	var territory := places.territory
	if territory and territory.has_method("aim_house"):      # the placeholder house the player looks at
		var eye := world.player.camera.global_position
		var id: int = territory.aim_house(eye, eye - world.player.camera.global_basis.z * 80.0)
		if id >= 0:
			text += " · %s" % I18n.text("place.ahead", {"what": address_of(id)})
	var players := world.module(&"players")
	var net := world.module(&"net")
	var online: int = players.online() if players and players.has_method("online") and net and not net.welcome.is_empty() else 0
	var env := world.module(&"environment")
	var hour: float = env.hour if env else 14.5
	var weather: String = env.weather if env and env.get("weather") is String else "drizzle"
	var clock := "%02d:%02d" % [floori(hour), floori(fposmod(hour, 1.0) * 60.0)]
	var now := "%s|%s|%s|%s" % [text, online, clock, weather]
	if now == _seen:
		return
	_seen = now
	for n in _place:
		n.text = text
	for row: Array in [[_online, "people", str(online)], [_clock, Glyphs.WEATHER[weather], clock]]:
		for box: HBoxContainer in row[0]:
			_clear(box)
			box.visible = row[0] == _clock or online > 0
			var color: Color = box.get_meta("color")
			var pic := Glyphs.icon(row[1], 34)
			var word := Glyphs.label(row[2], 28, 600, color)
			for n: Control in ([word, pic] if row[0] == _clock else [pic, word]):
				box.add_child(n)
	_fit()


# ---------------------------------------------------------------- the marks on a plan

## Holes, charges, items and (for a spectator) players: the modules give them with `plan_marks(z) -> Array` of
## {x, z, r (m) or px, color, square}; `one` = the size of a px in the units of `on`.
func _draw_marks(on: CanvasItem, z: float, px: float, one := 1.0) -> void:
	for title in world.modules:
		var node := world.modules[title]
		if node != self and node.has_method("plan_marks"):
			for m: Dictionary in node.plan_marks(z):
				var at := Vector2(m.x, m.z) * px
				var r: float = m.r * px if m.has("r") else m.get("px", 3.0) * one
				if m.get("square", false):
					on.draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), m.color)
				else:
					on.draw_circle(at, r, m.color)
	var players := world.module(&"players")
	if players and players.has_method("plan_dots"):
		for p: Vector3 in players.plan_dots():
			if p.y - z >= -0.6 and p.y - z < 2.2:
				on.draw_circle(Vector2(p.x, p.z) * px, 3.0 * one, Color("111111"))


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if places == null or _rehearses:
		return
	var menu := world.module(&"menu")
	var hud := world.module(&"hud")
	var plays: bool = world.player.active
	if open and menu and menu.open_page and not menu._running:
		show_map(false)
	_layer.visible = open and plays
	_wait -= delta
	if _wait <= 0.0:
		_wait = TICK
		_update()
	var p := world.player.position
	var vehicles := world.module(&"vehicles")
	world_map.me = Vector3(p.x, world.player.yaw, p.z)
	world_map.marks = []
	for title in world.modules:
		if world.modules[title].has_method("map_marks"):
			world_map.marks.append_array(world.modules[title].map_marks())
	var people := world.module(&"people")
	if people and people.has_method("shop_places"):
		world_map.shops = people.shop_places()
	if world_shown:
		var players := world.module(&"players")
		world_map.players = players.crowd() if players else PackedVector2Array()
		_heat_bar.visible = world_map.layer == 2 and not world_map.crowd.is_empty()
		_show_scale()
	_guide(plays and not open)
	var shows: bool = plays and Options.opts.minimap and not world_shown and not (hud and hud.away())
	_turn = not _turn or shows and not _mini_view.visible      # it is new in the first picture after the map
	_mini_view.visible = shows
	if shows and _turn:
		var driving: bool = vehicles != null and vehicles.has_method("seated") and vehicles.seated()
		_half += ((MINI_CAR_M if driving else MINI_M) - _half) * 0.06
		_mini_plan.visible = _indoors
		_mini_ground.visible = not _indoors
		_mini_signs.visible = not _indoors
		# the ground covers all of it. Then it has the format of the screen and no pipelines of its own (docs/modules.md, "Rules of the shaders")
		_mini_port.transparent_bg = _indoors
		_mini_ground.queue_redraw()
		_mini_signs.queue_redraw()
		_mini_port.render_target_update_mode = SubViewport.UPDATE_ONCE


func _show_scale() -> void:
	var k := world_map.scale.x / _bar.scale.x
	for len: int in [2000, 1000, 500, 200, 100, 50, 20]:
		var w := len * world_map.scale_now * k
		if w <= 190.0 or len == 20:
			if absf(w - _bar.get_meta("wide", 0.0)) > 0.5:
				_bar.set_meta("wide", w)
				_scale_text.text = I18n.text("map.km", {"n": len / 1000}) if len >= 1000 else I18n.text("map.m", {"n": len})
				_scale_text.size = Vector2(w, 26)
				_scale_text.position = Vector2(195 - w, 90)
				_bar.queue_redraw()
			return


## The sign of the way point over the picture: in its direction, at the rim when it is out of the view.
func _guide(shown: bool) -> void:
	var way := world_map.way
	var camera := get_viewport().get_camera_3d()
	if way and camera:
		var eye := camera.global_position
		var far := Vector2(way.x - eye.x, way.z - eye.z).length()
		if far < WorldMap.ARRIVED:
			world_map.way = {}
		elif shown:
			var at := camera.global_basis.inverse() * Vector3(way.x - eye.x, 0, way.z - eye.z)
			var depth := maxf(0.01 * far, -at.z)      # behind: far to the side
			var view := get_viewport().get_visible_rect().size
			var f := 1.0 / tan(deg_to_rad(camera.fov) / 2.0)
			var x := clampf(f * view.y / view.x * at.x / depth, -0.95, 0.95)
			var y := clampf(f * at.y / depth, -0.55, 0.72)
			_marker.position = Vector2(1.0 + x, 1.0 - y) * view / 2.0
			_marker.modulate.a = 0.8 if absf(x) >= 0.95 else 1.0
			if WorldMap.metres(far) != WorldMap.metres(_marker.get_meta("far", 0.0)) or not _marker.visible:
				_marker.set_meta("far", far)
				_marker.queue_redraw()
	_marker.visible = shown and not world_map.way.is_empty()
