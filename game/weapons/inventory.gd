class_name Inventory
extends Control
## The inventory (inventory.js; key I): the 5 carried weapons and the arsenal on the left, the gun with its modules in the
## middle, the modules of each slot and the numbers of the gun on the right, 3 stored kits below. The game goes on; a
## change applies at once.

const GROUPS: Array[Array] = [["pistol", "kit.pistols"], ["rifle", "kit.rifles"], ["heavy", "kit.heavy"], ["launcher", "kit.launchers"], ["blade", "kit.blades"]]
const PAINTS: Dictionary[String, Color] = {"stock": Color("4a433d"), "black": Color("16181a"), "sand": Color("b99f74"), "olive": Color("5b6440"), "winter": Color("dfe5e8"), "gold": Color("d9a526")}
const LINES: Array[String] = ["stat.dmg", "stat.ads", "stat.hip", "stat.kick", "stat.adsTime", "stat.mag", "stat.reload", "stat.noise"]
const MORE_IS_BETTER: Array[bool] = [true, true, true, false, false, true, false, false]
const SIDE := 330.0            ## px of a column, at most this part of the page
const SIDE_PART := 0.3
const LEAST := Vector2(960, 480)
const DAY_EXPOSURE := 1.15       ## of the environment: the brightness of the gun was chosen with it
const FOOT := 64.0

var open := false
var combat: Combat
var shown := 1                 ## the gun in the middle
var _slot := Arsenal.SIGHT
var _left := VBoxContainer.new()
var _left_scroll: ScrollContainer
var _left_foot := VBoxContainer.new()       ## under the list: it does not scroll
var _right := VBoxContainer.new()
var _right_foot := VBoxContainer.new()
var _bars: Array[Dictionary] = []
var _bottom := HBoxContainer.new()
var _stage := Control.new()
var _rows: Dictionary[int, Control] = {}
var _points: Array[Dictionary] = []       ## {slot, at (in the axes of the gun), button}
var _holder := Node3D.new()
var _gun: Node3D
var _lit: Dictionary[Material, ShaderMaterial] = {}       ## the materials of the guns with the lamps of this page
var _yaw := 0.35
var _pitch := 0.12
var _dist := 1.0
var _zoom := 1.0
var _idle := 0.0
var _drag := false
var _covered: Array[CanvasLayer] = []
var _columns: Array[VBoxContainer] = []


func _init(weapons: Combat) -> void:
	combat = weapons
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false      # a list at its end does not give the wheel to the game
	var back := TextureRect.new()
	var shade := GradientTexture2D.new()
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	var dark := Color(0.04, 0.07, 0.05)
	shade.gradient.colors = PackedColorArray([Color(dark, 0.8), Color(dark, 0.35), Color(dark, 0.35), Color(dark, 0.8)])
	back.texture = shade
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.gui_input.connect(_on_stage)
	_stage.draw.connect(_draw_line)
	add_child(_stage)
	_left_scroll = _column(_left, _left_foot, false)
	_column(_right, _right_foot, true)
	var foot := PanelContainer.new()
	foot.add_theme_stylebox_override("panel", PageLook.box(Color(dark, 0.7), Color.TRANSPARENT, Vector2(8, 8), 0))
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -FOOT
	_bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom.add_theme_constant_override("separation", 10)
	foot.add_child(_bottom)
	add_child(foot)
	_holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _column(box: VBoxContainer, under: VBoxContainer, right: bool) -> ScrollContainer:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE if right else Control.PRESET_LEFT_WIDE)
	column.offset_top = 16.0
	column.offset_bottom = -FOOT - 8.0
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 5)
	scroll.add_child(box)
	column.add_child(scroll)
	column.add_child(under)
	add_child(column)
	_columns.append(column)
	return scroll


func _ready() -> void:
	get_viewport().size_changed.connect(fit)
	fit()


func fit() -> void:
	Stage.fit_page(self, LEAST)
	var side := minf(SIDE, SIDE_PART * size.x)
	_columns[0].offset_left = 16.0
	_columns[0].offset_right = side + 16.0
	_columns[1].offset_left = -side - 16.0
	_columns[1].offset_right = -16.0
	if open:
		Stage.sharpen(self, scale.x)


func toggle() -> void:
	if open:
		close()
	elif combat.alive and combat.seat().is_empty() and not combat.wheel.open:
		_start()


func _input(event: InputEvent) -> void:
	if open and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _start() -> void:
	open = true
	visible = true
	Stage.cover(combat.world, self, _covered, true)
	shown = combat.current if Arsenal.is_held(combat.current) else combat.kit.k[0]
	_yaw = 0.35
	_pitch = 0.12
	_zoom = 1.0
	_idle = 0.0
	combat.world.player.camera.add_child(_holder)
	var menu := combat.world.module(&"menu")
	if menu:
		menu.take_mouse(self)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	combat._firing = false
	combat._aim_held = false
	combat._show_hands()
	select(shown)
	fit()
	combat.sound(&"play", ["ui_click"])


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	Stage.cover(combat.world, self, _covered, false)
	_drag = false
	if _gun:
		_gun.queue_free()
		_gun = null
	_holder.get_parent().remove_child(_holder)
	combat.flush_kit()
	combat._show_hands()
	var menu := combat.world.module(&"menu")
	if menu:
		menu.give_back(self)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_holder) and not _holder.is_inside_tree():
		_holder.free()


func _change(edit: Callable, noise := "weapon_switch") -> void:
	var next: Dictionary = combat.kit.duplicate(true)
	edit.call(next)
	combat.set_kit(next)
	combat.sound(&"play", [noise])
	render()


## Module value `v` in slot `s` of gun `w`; false = the gun cannot have it.
func set_module(w: int, s: int, v: int) -> bool:
	if not v in Arsenal.options(w, s) or combat.kit.m[w][s] == v:
		return false
	_change(func(k: Dictionary) -> void: k.m[w][s] = v, "light_click" if s == Arsenal.SKIN else "weapon_switch")
	return true


## Gun `w` into the carry slot `i` (0, 1 = main weapons, 2 = the pistol); the gun of the other main slot swaps.
func carry(i: int, w: int) -> bool:
	if not Arsenal.owns(combat.own, w) or not (Arsenal.is_main(w) or Arsenal.is_pistol(w)) or (i == 2) != Arsenal.is_pistol(w) or combat.kit.k[i] == w:
		return false
	_change(func(k: Dictionary) -> void:
		if i < 2 and k.k[1 - i] == w:
			k.k[1 - i] = k.k[i]
		k.k[i] = w)
	return true


func select(w: int) -> void:
	if not Arsenal.is_held(w):
		return
	shown = w
	if Arsenal.options(w, _slot).size() < 2:
		for s in 7:
			_slot = s
			if Arsenal.options(w, s).size() > 1:
				break
	render()


func render() -> void:
	if not open:
		return
	var at := _left_scroll.scroll_vertical
	_render_left()
	_left_scroll.set_deferred("scroll_vertical", at)
	_render_right()
	_render_bottom()
	_build_gun()


static func _empty(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _icon(w: int, wide: float, tall: float) -> TextureRect:
	var out := TextureRect.new()
	out.texture = combat.icons.of(w, combat.kit.m[w])
	out.custom_minimum_size = Vector2(wide, tall)
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


func _render_left() -> void:
	_empty(_left)
	_empty(_left_foot)
	_left.add_child(PageLook.label(combat.text("kit.carried"), 24, PageLook.BRASS))
	var notes := [combat.text("kit.main", {"n": 1}), combat.text("kit.main", {"n": 2}), combat.text("kit.pistol"), combat.text("kit.own"), combat.text("kit.own"), combat.text("kit.own")]
	var places := Arsenal.places(combat.kit, combat.own)
	for i in places.size():
		var w := places[i]
		if w == Arsenal.NONE:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(PageLook.label(str(i + 1), 18, PageLook.BRASS, 800))
		row.add_child(_icon(w, 92, 38))
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", -4)
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		words.add_child(PageLook.label(combat.named(Arsenal.guns[w].name)))
		words.add_child(PageLook.label(notes[i] if w != Arsenal.C4 else combat.mag_text(w), 15, PageLook.PALE))
		row.add_child(words)
		var b := PageLook.button(row, select.bind(w), w == shown)
		b.disabled = w == Arsenal.C4
		_left.add_child(b)
	_left.add_child(PageLook.label(combat.text("kit.gear"), 24, PageLook.BRASS))
	_left.add_child(_gear())
	_left.add_child(PageLook.label(combat.text("kit.arsenal"), 24, PageLook.BRASS))
	for group in GROUPS:
		_left.add_child(PageLook.label(combat.text(group[1]), 16, PageLook.PALE))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 5)
		grid.add_theme_constant_override("v_separation", 5)
		for w in mini(Arsenal.guns.size(), Arsenal.known):
			if Arsenal.guns[w].cls != group[0]:
				continue
			var mine := Arsenal.owns(combat.own, w)
			var cell := VBoxContainer.new()
			cell.add_theme_constant_override("separation", 0)
			var picture := _icon(w, 84, 35)
			picture.modulate.a = 1.0 if mine else 0.35
			cell.add_child(picture)
			var words := PageLook.label(combat.named(Arsenal.guns[w].name) if mine else "%s Ls" % I18n.number(Arsenal.guns[w].price), 14, PageLook.BRASS if w in combat.kit.k else PageLook.CREAM if mine else PageLook.PALE)
			words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			words.clip_text = true
			words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			cell.add_child(words)
			var b := PageLook.button(cell, select.bind(w), w == shown, Color(0.078, 0.125, 0.094, 0.88), Vector2(2, 5))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(b)
		_left.add_child(grid)
	var take := HBoxContainer.new()
	take.add_theme_constant_override("separation", 6)
	if not Arsenal.owns(combat.own, shown):
		take.add_child(PageLook.label(combat.text("kit.sold", {"price": "%s Ls" % I18n.number(Arsenal.guns[shown].price)}), 15, PageLook.PALE))
	elif Arsenal.is_main(shown) or Arsenal.is_pistol(shown):
		for i: int in [2] if Arsenal.is_pistol(shown) else [0, 1]:
			var words := PageLook.label(combat.text("kit.takePistol") if i == 2 else combat.text("kit.take", {"n": i + 1}))
			words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var b := PageLook.button(words, carry.bind(i, shown), false, PageLook.GREEN, Vector2(4, 9))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = combat.kit.k[i] == shown
			take.add_child(b)
	else:
		take.add_child(PageLook.label(combat.text("kit.alwaysCarried"), 15, PageLook.PALE))
	_left_foot.add_child(take)


## What he has besides the guns, with the number of each and its key.
func _gear() -> Control:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	var rows: Array[Array] = [["glass", "gear.glass", -1, &"binoculars"], ["claymore", "gear.claymore", combat.bag.get("claymore", 0), &"claymore"], ["travel", "gear.travel", combat.bag.get("travel", 0), &"map"],
		["strike", "gear.strike", combat.bag.get("strike", 0), &"map"]]
	for k in 3:
		rows.append(["gr%d" % k, "name.%s" % Grenades.KINDS[k].id, combat.grenade_count[k], &"grenade"])
	rows.append(["flare", "name.flare", maxi(0, combat.flares), &"flare"])
	for r in rows:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		cell.tooltip_text = combat.text(r[1])
		var pic := Glyphs.icon(r[0], 40)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.modulate.a = 1.0 if r[2] else 0.35
		cell.add_child(pic)
		var words := PageLook.label("%s%s" % [Binds.action_label(r[3]), " · %d" % r[2] if r[2] >= 0 else ""], 15, PageLook.CREAM if r[2] else PageLook.PALE)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(words)
		grid.add_child(cell)
	return grid


func _render_right() -> void:
	_empty(_right)
	_empty(_right_foot)
	_rows.clear()
	_bars.clear()
	var g: Dictionary = Arsenal.guns[shown]
	var m: Array = combat.kit.m[shown]
	_right.add_child(PageLook.label(combat.named(g.name), 24, PageLook.BRASS))
	for s in Arsenal.slots.size():
		var id: String = Arsenal.slots[s]
		var all: Array = Arsenal.mods[id]
		var can := Arsenal.options(shown, s)
		var built: String = g.get("built", {}).get(id, "")
		if can.size() < 2 and built == "":
			continue
		var built_name := ""
		if built:
			built_name = combat.named(all[all.find_custom(func(x: Dictionary) -> bool: return x.id == built)].name)
		var row := HBoxContainer.new()
		row.add_child(PageLook.label(combat.text("slot." + id), 18, PageLook.PALE))
		var words := PageLook.label(combat.text("kit.isBuiltIn", {"name": built_name}) if built and m[s] == 0 else combat.named(all[m[s]].name))
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(words)
		var head := PageLook.button(row, _open_slot.bind(s), s == _slot, Color(0.078, 0.125, 0.094, 0.88), Vector2(10, 6))
		_right.add_child(head)
		_rows[s] = head
		if s == _slot:
			_right.add_child(_values(s, can, built))
	if Arsenal.is_bullet(shown):
		_right_foot.add_child(_make_bars())
		_fill_bars()


func _open_slot(s: int) -> void:
	_slot = s
	_render_right.call_deferred()


func _values(s: int, can: Array[int], built: String) -> Control:
	var inset := MarginContainer.new()
	inset.add_theme_constant_override("margin_left", 12)
	var paints := s == Arsenal.SKIN
	var list: Container = GridContainer.new() if paints else VBoxContainer.new()
	if paints:
		(list as GridContainer).columns = 3
	else:
		list.add_theme_constant_override("separation", 3)
	inset.add_child(list)
	for v in can:
		var row: Dictionary = Arsenal.mods[Arsenal.slots[s]][v]
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		if paints:
			var swatch: Control
			if row.id == "stock":                  # worn steel: brown to dark grey
				var worn := GradientTexture2D.new()
				worn.gradient = Gradient.new()
				worn.gradient.colors = PackedColorArray([Color("5b5148"), Color("2b2b2c")])
				worn.fill_to = Vector2.ONE
				worn.width = 64
				worn.height = 18
				swatch = TextureRect.new()
				(swatch as TextureRect).texture = worn
			else:
				swatch = ColorRect.new()
				(swatch as ColorRect).color = PAINTS[row.id]
			swatch.custom_minimum_size = Vector2(64, 18)
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(swatch)
		cell.add_child(PageLook.label(combat.text("kit.builtIn") if built and v == 0 else combat.named(row.name), 15 if paints else 18))
		var effects := Arsenal.effects(shown, s, v)
		if effects:
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 8)
			flow.add_theme_constant_override("v_separation", -2)
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for e in effects:
				flow.add_child(PageLook.label(combat.text("fx." + e[0], {"n": e[1]}), 15, PageLook.GOOD if e[2] else PageLook.BAD))
			cell.add_child(flow)
		var b := PageLook.button(cell, set_module.bind(shown, s, v), combat.kit.m[shown][s] == v, Color(0.078, 0.125, 0.094, 0.88), Vector2(9, 5))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.mouse_entered.connect(_fill_bars.bind(s, v))
		b.mouse_exited.connect(_fill_bars)
		list.add_child(b)
	return inset


## The numbers of a gun: [part of the bar 0..1, text] for each line.
func _numbers(m: Array) -> Array[Array]:
	var e := Arsenal.effective(shown, m)
	var seen := minf(1.0, (0.12 if e.quiet else 0.45 + e.flash) + [0.0, 0.08, 0.2][m[Arsenal.SIDE]] + (0.12 if e.tracer else 0.0) + (0.08 if e.v0 > 343.0 else 0.0))
	return [[e.dmg * maxi(1, e.pellets) / 90.0, "%d × %d" % [e.pellets, e.dmg] if e.pellets else str(e.dmg)], [1.0 - e.ads / 0.0036, combat.text("unit.mrad", {"n": "%.1f" % (e.ads * 1000.0)})], [1.0 - e.hip / 0.1, combat.text("unit.mrad", {"n": "%.0f" % (e.hip * 1000.0)})],
		[e.kick.x / 0.062, "%.0f" % (e.kick.x * 1000.0)], [e.ads_time / 0.65, combat.text("unit.s", {"n": "%.2f" % e.ads_time})], [sqrt(e.mag / 200.0), str(e.mag)],
		[e.reload / 7.4, combat.text("unit.s", {"n": "%.1f" % e.reload})], [seen, "%d %%" % roundi(seen * 100.0)]]


func _make_bars() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PageLook.box(Color(0.047, 0.086, 0.059, 0.92), Color.TRANSPARENT, Vector2(4, 10), 0))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	panel.add_child(list)
	for key in LINES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var title := PageLook.label(combat.text(key), 16)
		title.custom_minimum_size.x = 98
		row.add_child(title)
		var track := ColorRect.new()
		track.color = Color(1, 1, 1, 0.14)
		track.custom_minimum_size.y = 7
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := ColorRect.new()
		fill.color = Color("cfd8d6")
		var diff := ColorRect.new()
		track.add_child(fill)
		track.add_child(diff)
		row.add_child(track)
		var value := PageLook.label("", 16)
		value.custom_minimum_size.x = 66
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		list.add_child(row)
		_bars.append({"fill": fill, "diff": diff, "value": value})
	return panel


## The bars of the gun; with `s`, `v` also the difference that this module makes.
func _fill_bars(s := -1, v := 0) -> void:
	if _bars.is_empty():
		return
	var now: Array = combat.kit.m[shown]
	var next := now.duplicate()
	if s >= 0:
		next[s] = v
	var a := _numbers(now)
	var b := _numbers(next)
	for i in _bars.size():
		var x := clampf(a[i][0], 0.02, 1.0)
		var y := clampf(b[i][0], 0.02, 1.0)
		var bar := _bars[i]
		bar.fill.anchor_right = minf(x, y)
		bar.fill.anchor_bottom = 1.0
		bar.diff.anchor_left = minf(x, y)
		bar.diff.anchor_right = maxf(x, y)
		bar.diff.anchor_bottom = 1.0
		var same := absf(y - x) < 1e-6
		var color := PageLook.CREAM if same else PageLook.GOOD if (y > x) == MORE_IS_BETTER[i] else PageLook.BAD
		bar.diff.visible = not same
		bar.diff.color = color
		bar.value.text = b[i][1]
		bar.value.add_theme_color_override("font_color", color)


func _render_bottom() -> void:
	_empty(_bottom)
	var stored := Arsenal.presets()
	for i in 3:
		var pair := HBoxContainer.new()
		pair.add_theme_constant_override("separation", 0)
		var load_it := _plain(combat.text("kit.preset", {"n": i + 1}), func() -> void: _change(func(k: Dictionary) -> void: k.merge(stored[i].duplicate(true), true)))
		load_it.disabled = stored[i] == null
		pair.add_child(load_it)
		pair.add_child(_plain(combat.text("kit.save"), func() -> void:
			Arsenal.save_preset(i, combat.kit)
			combat.sound(&"play", ["ui_click"])
			_render_bottom.call_deferred()))
		_bottom.add_child(pair)
	_bottom.add_child(_plain(combat.text("kit.random"), randomize_gun))
	_bottom.add_child(_plain(combat.text("kit.reset"), func() -> void: _change(func(k: Dictionary) -> void: k.m[shown] = Arsenal.default_mods(shown))))
	var menu := combat.world.module(&"menu")
	_bottom.add_child(_plain(combat.text("kit.done", {"key": menu.key_label("inventory") if menu else "I"}), close, PageLook.GREEN))


func _plain(words: String, press: Callable, fill := Color(0.078, 0.125, 0.094, 0.88)) -> Button:
	var inside := PageLook.label(words)
	inside.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var out := PageLook.button(inside, press, false, fill, Vector2(14, 9))
	out.custom_minimum_size.x = inside.get_combined_minimum_size().x + 28.0
	return out


func randomize_gun() -> void:
	_change(func(k: Dictionary) -> void:
		for s in Arsenal.slots.size():
			k.m[shown][s] = Arsenal.options(shown, s).pick_random())


# ---------------------------------------------------------------- the gun in the middle

func _build_gun() -> void:
	if _gun:
		_gun.queue_free()
		_holder.remove_child(_gun)
	var fit := combat.models.fitted(shown, combat.kit.m[shown], true)
	_gun = fit.node
	var box := AABB()
	var first := true
	for m: MeshInstance3D in _gun.find_children("*", "MeshInstance3D", true, false):
		var at := m.transform
		var up := m.get_parent()
		var seen := m.visible
		while up != _gun:
			at = (up as Node3D).transform * at
			seen = seen and (up as Node3D).visible
			up = up.get_parent()
		if not seen:
			continue
		var part := at * m.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	_light_up()
	_dist = maxf(0.45, 0.95 * maxf(box.size.z, box.size.y * 1.6))
	_gun.position = -box.get_center()
	_holder.add_child(_gun)
	for p in _points:
		p.button.queue_free()
	_points.clear()
	_add_point(Arsenal.SIGHT, GunModels.part(_gun, "mount_sight"))
	_add_point(Arsenal.MUZZLE, fit.S.muzzle)
	_add_point(Arsenal.UNDER, GunModels.part(_gun, "mount_under"))
	_add_point(Arsenal.SIDE, GunModels.part(_gun, "mount_side"))
	var mag := GunModels.part(_gun, "mag")
	if mag:
		var mesh: MeshInstance3D = mag if mag is MeshInstance3D else mag.get_child(0)
		_add_point(Arsenal.MAG, mag, (mesh.transform if mesh != mag else Transform3D.IDENTITY) * mesh.mesh.get_aabb().get_center())


## The gun is as bright at night as by day: it has lamps of its own, and they follow the exposure of the picture.
func _light_up() -> void:
	var environment := combat.world.module(&"environment")
	var strength: float = DAY_EXPOSURE / environment.exposure if environment else 1.0
	for m: MeshInstance3D in _gun.find_children("*", "MeshInstance3D", true, false):
		for i in m.get_surface_override_material_count():
			var from := m.get_surface_override_material(i) as ShaderMaterial
			if from == null or not from.shader.code.contains("weapons/gun.gdshaderinc"):
				continue
			if not _lit.has(from):
				_lit[from] = from.duplicate()
			_lit[from].set_shader_parameter("studio", strength)
			m.set_surface_override_material(i, _lit[from])


func _add_point(s: int, node: Node3D, offset := Vector3.ZERO) -> void:
	if node == null or Arsenal.options(shown, s).size() < 2:
		return
	var b := Button.new()
	b.custom_minimum_size = Vector2(16, 16)
	b.size = b.custom_minimum_size
	b.tooltip_text = combat.text("slot." + Arsenal.slots[s])
	for state: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, PageLook.box(Color(PageLook.BRASS, 1.0 if state != "normal" else 0.5), PageLook.CREAM, Vector2.ZERO, 8))
	b.pressed.connect(_open_slot.bind(s))
	_stage.add_child(b)
	_points.append({"slot": s, "node": node, "offset": offset, "button": b})


func _process(delta: float) -> void:
	if not open:
		return
	_idle += delta
	if _idle > 2.0 and not _drag:
		_yaw += delta * 0.25
	# the muzzle to the left, the gun from its left side: the side of the module on it
	_holder.transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw + PI / 2.0, 0), EULER_ORDER_XYZ), Vector3(0, 0.04 * _dist, -_dist * _zoom))
	var camera := combat.world.player.camera
	for p in _points:
		var at: Vector3 = p.node.global_transform * p.offset
		p.button.visible = not camera.is_position_behind(at)
		p.button.position = camera.unproject_position(at) * size / camera.get_viewport().get_visible_rect().size - Vector2(8, 8)
		p.button.modulate = Color.WHITE if p.slot == _slot else Color(1, 1, 1, 0.8)
	_stage.queue_redraw()


## From the point of the open slot to its row.
func _draw_line() -> void:
	for p in _points:
		if p.slot != _slot or not _rows.has(_slot):
			continue
		var row := _rows[_slot]
		_stage.draw_dashed_line(p.button.position + Vector2(8, 8), _stage.get_global_transform().affine_inverse() * (row.get_global_transform() * Vector2(0, row.size.y / 2.0)), Color(PageLook.BRASS, 0.8), 1.5, 5.0)


func _on_stage(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * exp(0.1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -0.1), 0.45, 1.6)
			_idle = 0.0
	elif event is InputEventMouseMotion and _drag:
		_yaw += event.relative.x * 0.008
		_pitch = clampf(_pitch + event.relative.y * 0.008, -1.4, 1.4)
		_idle = 0.0
