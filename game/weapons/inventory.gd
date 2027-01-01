class_name Inventory
extends Control
## The inventory (key I) as a kit on tent canvas: what he carries and his equipment on the left, all guns on the rack below, the gun with its modules
## in the middle, its modules and numbers on the right. The values of a module come out beside its row. All is on one page, nothing scrolls in a
## window of 16:9. The game goes on; a change applies at once.

const ORDER: Array[Array] = [["rifle", "launcher", "blade"], ["pistol", "heavy"]]      ## the classes on each row of the rack
const PAINTS: Dictionary[String, Color] = {"stock": Color("4a433d"), "black": Color("16181a"), "sand": Color("b99f74"), "olive": Color("5b6440"), "winter": Color("dfe5e8"), "gold": Color("d9a526")}
const LINES: Array[String] = ["stat.dmg", "stat.ads", "stat.hip", "stat.kick", "stat.adsTime", "stat.mag", "stat.reload", "stat.noise"]
const MORE_IS_BETTER: Array[bool] = [true, true, true, false, false, true, false, false]
const LEAST := Vector2(960, 720)      ## px of the page; a wide window has 1280 x 720
const GAP := 8.0
const LEFT := 268.0
const RIGHT := 300.0
const DRAWER := 268.0
const RACK := 164.0
const FOOT := 50.0
const TAKE := 44.0
const NEAR := 0.12               ## m: the far end of the gun. The whole gun gets smaller and comes nearer, so the picture is the same and DARK is behind it
const DAY_EXPOSURE := 1.15       ## of the environment: the brightness of the gun was chosen with it
const WIDE := 1200.0             ## px: in a page less wide the names on the rack are cut
const SWAY := 0.3                ## rad: an idle gun turns so far to each side: its modules stay in the view
const CLOSED := -1
const EMPTY: Dictionary[int, int] = {2: 0, 3: Arsenal.RPG}      ## the pale gun of a place without one, as on the page Controls
## The world behind the gun gets dark, the gun does not: the plane lies just behind the depth of the gun (first_person.gdshaderinc).
const DARK := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;
void vertex() { POSITION = vec4(VERTEX.xy, 0.06, 1.0); }
void fragment() { ALBEDO = vec3(0.004, 0.008, 0.012); ALPHA = 0.5; }"

var open := false
var combat: Combat
var shown := 1                 ## the gun in the middle
var _slot := CLOSED            ## the module whose values are out
var _left := VBoxContainer.new()
var _right := VBoxContainer.new()
var _values := VBoxContainer.new()
var _values_scroll: ScrollContainer
var _rack := VBoxContainer.new()
var _take := HBoxContainer.new()
var _bars: Array[Dictionary] = []
var _bottom := HBoxContainer.new()
var _foot := PanelContainer.new()
var _stage := Control.new()
var _points: Array[Dictionary] = []       ## {slot, node, offset (in the axes of the node), button}
var _holder := Node3D.new()
var _gun: Node3D
var _box := Vector3.ONE        ## the size of the gun
var _lit: Dictionary[Material, ShaderMaterial] = {}       ## the materials of the guns with the lamps of this page
var _yaw := 0.2
var _pitch := 0.12
var _zoom := 1.0
var _at := Vector3.ZERO        ## the middle of the gun before the camera, m
var _idle := 0.0
var _drag := false
var _covered: Array[CanvasLayer] = []
var _columns: Array[PanelContainer] = []      ## left, right, the values, the rack


func _init(weapons: Combat) -> void:
	combat = weapons
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false      # a list at its end does not give the wheel to the game
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.gui_input.connect(_on_stage)
	add_child(_stage)
	_sheet(_left)
	_sheet(_right)
	_values_scroll = _sheet(_values)
	_sheet(_rack)
	_left.add_theme_constant_override("separation", 0)
	_right.add_theme_constant_override("separation", 0)
	_values.add_theme_constant_override("separation", 0)
	_values.minimum_size_changed.connect(_fit_values)
	_take.alignment = BoxContainer.ALIGNMENT_CENTER
	_take.add_theme_constant_override("separation", 8)
	_take.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_take)
	_foot.add_theme_stylebox_override("panel", PageLook.flat(PageLook.NIGHT, Vector2(12, 8)))
	_bottom.add_theme_constant_override("separation", 4)
	_foot.add_child(_bottom)
	add_child(_foot)
	_holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_holder.add_child(_night())


static func _night() -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(2, 2)
	out.mesh = plane
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = DARK
	paint.render_priority = 2          # after all glass and smoke of the world, before the glass of a sight
	out.material_override = paint
	out.layers = GunModels.LAYER_OWN
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.extra_cull_margin = 1000.0
	return out


## A piece of canvas with `box` on it.
func _sheet(box: VBoxContainer) -> ScrollContainer:
	var sheet := PanelContainer.new()
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sheet.add_theme_stylebox_override("panel", PageLook.canvas())
	var scroll := ScrollContainer.new()
	scroll.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	sheet.add_child(scroll)
	add_child(sheet)
	_columns.append(sheet)
	return scroll


func _ready() -> void:
	get_viewport().size_changed.connect(fit)
	fit()


## The page has the same form in each window, as the menu.
func fit() -> void:
	var view := get_viewport_rect().size
	var k := minf(view.x / LEAST.x, view.y / LEAST.y)
	scale = Vector2(k, k)
	size = view / k
	var low := _rail()
	var tall := minf(low, LEAST.y - FOOT - RACK - 2.0 * GAP) - GAP      # a high window gets no more bare canvas
	_put(_columns[0], GAP, GAP, LEFT, tall)
	_put(_columns[1], size.x - GAP - RIGHT, GAP, RIGHT, tall if Arsenal.is_bullet(shown) else 0.0)      # (0 = as high as its title)
	_put(_columns[3], GAP, low + GAP, size.x - 2.0 * GAP, RACK)
	_put(_foot, 0.0, size.y - FOOT, size.x, FOOT)
	_columns[1].get_child(0).custom_minimum_size.y = _right.get_combined_minimum_size().y if not Arsenal.is_bullet(shown) else 0.0
	_fit_values()
	if open:
		Stage.sharpen(self, scale.x)
		_render_rack()


## The lower edge of the canvas at the sides.
func _rail() -> float:
	return size.y - FOOT - RACK - 2.0 * GAP


func _put(n: Control, x: float, y: float, w: float, h: float) -> void:
	n.position = Vector2(x, y)
	n.size = Vector2(w, h)


## The values are as high as their list. The gun and the buttons under it stay in the place that is left.
func _fit_values() -> void:
	var out := _slot != CLOSED
	_columns[2].visible = out
	if out:
		var tall := _values.get_combined_minimum_size().y + _columns[2].get_theme_stylebox("panel").get_minimum_size().y
		_put(_columns[2], size.x - RIGHT - DRAWER - 2.0 * GAP, GAP, DRAWER, minf(tall, _rail() - GAP))
	var free := _free()
	_put(_take, free.position.x, _rail() - TAKE, free.size.x, TAKE - 4.0)


## The part of the page between the sheets.
func _free() -> Rect2:
	var right := size.x - RIGHT - 2.0 * GAP - (DRAWER + GAP if _slot != CLOSED else 0.0)
	return Rect2(LEFT + 2.0 * GAP, GAP, right - LEFT - 2.0 * GAP, _rail() - GAP)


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
	_yaw = 0.2
	_pitch = 0.12
	_zoom = 1.0
	_idle = 0.0
	_slot = CLOSED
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
	_at = _place()
	combat.sound(&"play", ["ui_open"])


func close() -> void:
	if not open:
		return
	open = false
	visible = false
	Stage.cover(combat.world, self, _covered, false)
	_drag = false
	combat.sound(&"play", ["ui_close"])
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
	if _slot != CLOSED and Arsenal.options(w, _slot).size() < 2:
		_slot = CLOSED
	render()


func render() -> void:
	if not open:
		return
	_render_left()
	_render_right()
	_render_bottom()
	_build_gun()
	fit()


static func _empty(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


static func _picture(texture: Texture2D, wide: float, tall: float) -> TextureRect:
	var out := TextureRect.new()
	out.texture = texture
	out.custom_minimum_size = Vector2(wide, tall)
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	out.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


func _icon(w: int, wide: float, tall: float) -> TextureRect:
	return _picture(combat.icons.of(w, combat.kit.m[w]), wide, tall)


static func _line(gap: int) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", gap)
	return out


static func _words(above: Control, below: Control) -> VBoxContainer:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", -4)
	out.alignment = BoxContainer.ALIGNMENT_CENTER
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(above)
	out.add_child(below)
	return out


func _price(w: int) -> String:
	return "%s Ls" % I18n.number(Arsenal.guns[w].price)


func _render_left() -> void:
	_empty(_left)
	_left.add_child(PageLook.title(combat.text("kit.carried")))
	var places := Arsenal.places(combat.kit, combat.own)
	for i in places.size():
		var mine := places[i] != Arsenal.NONE
		if not mine and not EMPTY.has(i):
			continue
		var w: int = places[i] if mine else EMPTY[i]
		var row := _line(8)
		row.add_child(PageLook.label(str(i + 1), 20, PageLook.BRASS if mine else PageLook.PALE, 800))
		var picture := _icon(w, 104, 43)
		picture.modulate.a = 1.0 if mine else 0.35
		row.add_child(picture)
		var name_ := PageLook.label(combat.named(Arsenal.guns[w].name), 18, PageLook.CREAM if mine else PageLook.PALE)
		row.add_child(_words(name_, PageLook.label(combat.mag_text(w), 15, PageLook.PALE)) if mine and combat.mag_text(w) else name_)
		var b := PageLook.row(row, select.bind(w), w == shown and mine, Vector2(6, 0))
		b.disabled = w == Arsenal.C4
		_left.add_child(b)
	_left.add_child(PageLook.title(combat.text("kit.gear"), 12))
	_left.add_child(_gear())


## All guns in two rows, a wide gap between the classes. A gun of a dealer has a tag with its price, a carried one the number of its key.
func _render_rack() -> void:
	_empty(_rack)
	var places := Arsenal.places(combat.kit, combat.own)
	for classes in ORDER:
		var row := _line(2)
		for id: String in classes:
			if id != classes[0]:
				var gap := Control.new()
				gap.custom_minimum_size.x = 14
				row.add_child(gap)
			for w in mini(Arsenal.guns.size(), Arsenal.known):
				if Arsenal.guns[w].cls == id:
					row.add_child(_on_rack(w, places.find(w)))
		_rack.add_child(row)
	_empty(_take)
	if not Arsenal.owns(combat.own, shown):
		_take.add_child(PageLook.tag(combat.text("kit.sold", {"price": _price(shown)}), 17))
	elif Arsenal.is_main(shown) or Arsenal.is_pistol(shown):
		for i: int in [2] if Arsenal.is_pistol(shown) else [0, 1]:
			var b := PageLook.push(combat.text("kit.takePistol") if i == 2 else combat.text("kit.take", {"n": i + 1}), carry.bind(i, shown), true)
			b.disabled = combat.kit.k[i] == shown
			_take.add_child(b)


func _on_rack(w: int, place: int) -> Button:
	var mine := Arsenal.owns(combat.own, w)
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", -2)
	var picture := _icon(w, 96, 40)
	picture.modulate.a = 1.0 if mine else 0.6
	cell.add_child(picture)
	var words := PageLook.label(combat.named(Arsenal.guns[w].name), 15, PageLook.CREAM if mine else PageLook.PALE)
	var under := _line(6)
	under.alignment = BoxContainer.ALIGNMENT_CENTER
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.add_child(words)
	if size.x < WIDE:
		words.clip_text = true
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not mine:
		under.add_child(PageLook.tag(_price(w), 13))
	cell.add_child(under)
	var b := PageLook.row(cell, select.bind(w), w == shown, Vector2(2, 1))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if place >= 0:
		var key := PageLook.label(str(place + 1), 18, PageLook.BRASS, 800)
		b.add_child(key)
		key.position = Vector2(8, 0)
	return b


## What he has besides the guns, with the number of each and its key.
func _gear() -> Control:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 6)
	var rows: Array[Array] = [["glass", "gear.glass", -1, &"binoculars"], ["claymore", "gear.claymore", combat.bag.get("claymore", 0), &"claymore"], ["travel", "gear.travel", combat.bag.get("travel", 0), &"map"],
		["strike", "gear.strike", combat.bag.get("strike", 0), &"map"]]
	for k in 3:
		rows.append(["gr%d" % k, "name.%s" % Grenades.KINDS[k].id, combat.grenade_count[k], &"grenade"])
	rows.append(["flare", "name.flare", maxi(0, combat.flares), &"flare"])
	for r in rows:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", -2)
		cell.tooltip_text = combat.text(r[1])
		var pic := Glyphs.icon(r[0], 44)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pic.modulate.a = 1.0 if r[2] else 0.35
		cell.add_child(pic)
		var line := _line(5)
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(PageLook.label(Binds.action_label(r[3]), 15, PageLook.PALE))
		if r[2] >= 0:
			line.add_child(PageLook.label("×%d" % r[2], 16, PageLook.CREAM if r[2] else PageLook.PALE, 800))
		cell.add_child(line)
		grid.add_child(cell)
	return grid


func _render_right() -> void:
	_empty(_right)
	_bars.clear()
	var g: Dictionary = Arsenal.guns[shown]
	var m: Array = combat.kit.m[shown]
	_right.add_child(PageLook.title(combat.named(g.name)))
	for s in Arsenal.slots.size():
		var id: String = Arsenal.slots[s]
		var built := _built(s)
		if Arsenal.options(shown, s).size() < 2 and built == "":
			continue
		var row := _line(10)
		var bare: bool = m[s] == 0 and built == "" and s < Arsenal.MAG
		var sample := _sample(s, Arsenal.options(shown, s)[1] if bare else m[s])      # an empty place shows faintly what fits it
		sample.modulate.a = 0.25 if bare else 1.0
		row.add_child(sample)
		row.add_child(_words(PageLook.label(combat.text("slot." + id), 14, PageLook.PALE), PageLook.label(combat.text("kit.isBuiltIn", {"name": built}) if built and m[s] == 0 else combat.named(Arsenal.mods[id][m[s]].name), 17)))
		var b := PageLook.row(row, _open_slot.bind(s), s == _slot, Vector2(6, 0))
		b.disabled = Arsenal.options(shown, s).size() < 2
		_right.add_child(b)
	if Arsenal.is_bullet(shown):
		_right.add_child(_make_bars())
		_fill_bars()
	_render_values()


## The name of the module that is a part of the gun, or "".
func _built(s: int) -> String:
	var id: String = Arsenal.slots[s]
	var built: String = Arsenal.guns[shown].get("built", {}).get(id, "")
	var all: Array = Arsenal.mods[id]
	return combat.named(all[all.find_custom(func(x: Dictionary) -> bool: return x.id == built)].name) if built else ""


## The picture of value `v` of slot `s`: the module itself, the paint, a round.
func _sample(s: int, v: int) -> Control:
	if s != Arsenal.SKIN:
		return _picture(Glyphs.texture("bullet1") if s == Arsenal.AMMO else combat.icons.module(shown, s, v), 68, 30)
	var place := CenterContainer.new()
	place.custom_minimum_size = Vector2(68, 30)
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ColorRect.new()
	paint.color = PAINTS[Arsenal.mods.skin[v].id]
	paint.custom_minimum_size = Vector2(52, 16)
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place.add_child(paint)
	return place


## The values of slot `s` come out; a second press puts them away.
func _open_slot(s: int) -> void:
	_slot = CLOSED if s == _slot else s
	_render_right.call_deferred()


func _render_values() -> void:
	_empty(_values)
	if _slot != CLOSED:
		var id: String = Arsenal.slots[_slot]
		_values.add_child(PageLook.title(combat.text("slot." + id)))
		for v in Arsenal.options(shown, _slot):
			_values.add_child(_value(_slot, v))
		_values_scroll.scroll_vertical = 0
	_fit_values()


func _value(s: int, v: int) -> Button:
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", -3)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(PageLook.label(combat.text("kit.builtIn") if _built(s) and v == 0 else combat.named(Arsenal.mods[Arsenal.slots[s]][v].name), 17))
	var effects := Arsenal.effects(shown, s, v)
	if effects:
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", -4)
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for e in effects:
			flow.add_child(PageLook.label(combat.text("fx." + e[0], {"n": e[1]}), 14, PageLook.GOOD if e[2] else PageLook.BAD))
		words.add_child(flow)
	var row := _line(8)
	row.add_child(_sample(s, v))
	row.add_child(words)
	var b := PageLook.row(row, set_module.bind(shown, s, v), combat.kit.m[shown][s] == v, Vector2(4, 3))
	b.mouse_entered.connect(_fill_bars.bind(s, v))
	b.mouse_exited.connect(_fill_bars)
	b.focus_entered.connect(_fill_bars.bind(s, v))
	b.focus_exited.connect(_fill_bars)
	return b


## The numbers of a gun: [part of the bar 0..1, text] for each line.
func _numbers(m: Array) -> Array[Array]:
	var e := Arsenal.effective(shown, m)
	var seen := minf(1.0, (0.12 if e.quiet else 0.45 + e.flash) + [0.0, 0.08, 0.2][m[Arsenal.SIDE]] + (0.12 if e.tracer else 0.0) + (0.08 if e.v0 > 343.0 else 0.0))
	return [[e.dmg * maxi(1, e.pellets) / 90.0, "%d × %d" % [e.pellets, e.dmg] if e.pellets else str(e.dmg)], [1.0 - e.ads / 0.0036, combat.text("unit.mrad", {"n": "%.1f" % (e.ads * 1000.0)})], [1.0 - e.hip / 0.1, combat.text("unit.mrad", {"n": "%.0f" % (e.hip * 1000.0)})],
		[e.kick.x / 0.062, "%.0f" % (e.kick.x * 1000.0)], [e.ads_time / 0.65, combat.text("unit.s", {"n": "%.2f" % e.ads_time})], [sqrt(e.mag / 200.0), str(e.mag)],
		[e.reload / 7.4, combat.text("unit.s", {"n": "%.1f" % e.reload})], [seen, "%d %%" % roundi(seen * 100.0)]]


func _make_bars() -> Control:
	var inset := MarginContainer.new()
	for side: String in ["left", "right"]:
		inset.add_theme_constant_override("margin_" + side, 6)
	inset.add_theme_constant_override("margin_top", 6)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", -2)
	inset.add_child(list)
	for key in LINES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var title := PageLook.label(combat.text(key), 15, PageLook.PALE)
		title.custom_minimum_size.x = 92
		row.add_child(title)
		var track := ColorRect.new()
		track.color = Color(0, 0, 0, 0.45)
		track.custom_minimum_size.y = 6
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := ColorRect.new()
		fill.color = PageLook.PALE
		var diff := ColorRect.new()
		track.add_child(fill)
		track.add_child(diff)
		row.add_child(track)
		var value := PageLook.label("", 15)
		value.custom_minimum_size.x = 66
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		list.add_child(row)
		_bars.append({"fill": fill, "diff": diff, "value": value})
	return inset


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


## The stored kits: the numbers on the left load, those after "save to" write. Done is the last one (tools/mouse.mjs).
func _render_bottom() -> void:
	_empty(_bottom)
	var stored := Arsenal.presets()
	_bottom.add_child(PageLook.label(combat.text("kit.sets") + " ", 17, PageLook.PALE))
	for i in 3:
		var load_it := PageLook.push(str(i + 1), func() -> void: _change(func(k: Dictionary) -> void: k.merge(stored[i].duplicate(true), true)))
		load_it.disabled = stored[i] == null
		_bottom.add_child(load_it)
	_bottom.add_child(PageLook.label("   %s " % combat.text("kit.saveTo"), 17, PageLook.PALE))
	for i in 3:
		_bottom.add_child(PageLook.push(str(i + 1), func() -> void:
			Arsenal.save_preset(i, combat.kit)
			combat.sound(&"play", ["ui_click"])
			_render_bottom.call_deferred()))
	_bottom.add_spacer(false)
	_bottom.add_child(PageLook.push(combat.text("kit.random"), randomize_gun))
	_bottom.add_child(PageLook.push(combat.text("kit.reset"), func() -> void: _change(func(k: Dictionary) -> void: k.m[shown] = Arsenal.default_mods(shown))))
	var menu := combat.world.module(&"menu")
	_bottom.add_child(PageLook.push(combat.text("kit.done", {"key": menu.key_label("inventory") if menu else "I"}), close, true))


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
	_box = box.size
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
	b.custom_minimum_size = Vector2(14, 14)
	b.size = b.custom_minimum_size
	b.tooltip_text = combat.text("slot." + Arsenal.slots[s])
	for state: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, PageLook.flat(PageLook.BRASS if state != "normal" else PageLook.NIGHT, Vector2.ZERO, PageLook.BRASS, 2))
	b.pressed.connect(_open_slot.bind(s))
	_stage.add_child(b)
	_points.append({"slot": s, "node": node, "offset": offset, "button": b})


## The place of the gun before the camera: it fills the part of the page between the sheets.
func _place() -> Vector3:
	var free := _free()
	free.size.y -= TAKE
	var half := tan(deg_to_rad(combat.world.player.camera.fov) / 2.0) * Vector2(size.x / size.y, 1.0)
	var part := free.size / size * half * 2.0
	var far := maxf(1.4 * _box.z / part.x, 1.7 * _box.y / part.y) * _zoom
	var middle := (free.get_center() / size * 2.0 - Vector2.ONE) * half * far
	return Vector3(middle.x, -middle.y, -far)


func _process(delta: float) -> void:
	if not open:
		return
	_idle += delta
	var turn := _yaw + (SWAY * sin((_idle - 2.0) * 0.5) if _idle > 2.0 and not _drag else 0.0)
	_at = _at.lerp(_place(), 1.0 - exp(-14.0 * delta))
	# the muzzle to the left, the gun from its left side: the side of the module on it
	var k := NEAR / (0.6 * _box.z - _at.z)
	_holder.transform = Transform3D(Basis.from_euler(Vector3(_pitch, turn + PI / 2.0, 0), EULER_ORDER_XYZ).scaled(Vector3.ONE * k), _at * k)
	var camera := combat.world.player.camera
	for p in _points:
		var at: Vector3 = p.node.global_transform * p.offset
		p.button.visible = not camera.is_position_behind(at)
		p.button.position = camera.unproject_position(at) * size / camera.get_viewport().get_visible_rect().size - Vector2(7, 7)
		p.button.modulate.a = 1.0 if p.slot == _slot else 0.75


func _on_stage(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
			_idle = 0.0
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * exp(0.1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -0.1), 0.6, 1.6)
			_idle = 0.0
	elif event is InputEventMouseMotion and _drag:
		_yaw += event.relative.x * 0.008
		_pitch = clampf(_pitch + event.relative.y * 0.008, -1.4, 1.4)
		_idle = 0.0
