class_name ShopPage
extends CanvasLayer
## The counter of an arms dealer (shopView.js): his guns, grenades and vests with their prices, the purse of the player, what a gun
## does against the one in the hand. The game goes on behind it; the server sells.

const GROUPS := [["pistol", "kit.pistols"], ["rifle", "shop.rifles"], ["heavy", "shop.machineGuns"], ["launcher", "shop.launchers"], ["blade", "kit.blades"]]
const ICONS := {"f1": "gr0", "rgd5": "gr1", "rdg2": "gr2", "flare": "flare", "charge": "c4", "claymore": "claymore", "travel": "travel", "strike": "strike", "vest": "vest", "tur_sg": "tur_sg", "tur_mg": "tur_mg", "tur_mk": "tur_mk"}
const WHY := {"money": "shop.money", "full": "shop.full", "far": "shop.far"}
const BACK := Color(10 / 255.0, 18 / 255.0, 13 / 255.0, 0.9)
const GREEN := Color(43 / 255.0, 62 / 255.0, 48 / 255.0, 0.62)
const ARSENAL := "res://weapons/arsenal.gd"
const LETTER := 20.16                ## px of the letters of this page; the old page: 1.05 % of the width of the window, 15 to 21 px
const NARROW := 1200.0               ## px: a page less wide has smaller letters, so that all fits
const TILE := 240.0

signal buys(id: String)
signal takes(w: int)
signal closes

var shop: Shops.Shop                 ## the open one, or null
var title := ""                     ## the name of its dealer
var picked := ""
var world: World
var purse := {}                      ## {money, own, gren}
var armor := 0.0
var kit: Array = []                  ## the numbers of the carried guns
var in_hand := 255

var _root := PanelContainer.new()
var _head := PeopleUi.row(16)
var _goods := PeopleUi.column(9)
var _scroll := ScrollContainer.new()
var _card := PeopleUi.column(9)
var _why := ""
var _covered: Array[CanvasLayer] = []
var _frame := PeopleUi.plate(BACK, Color.TRANSPARENT, SIDE_LEFT, 0)
var _paper: PanelContainer
var _columns := 3


func _init(game: World) -> void:
	world = game
	layer = 15                 # over the HUD and the minimap, under the menu
	visible = false
	_root.add_theme_stylebox_override("panel", _frame)
	add_child(_root)
	var all := PeopleUi.column(14)
	_root.add_child(all)
	all.add_child(_head)
	var line := ColorRect.new()
	line.color = Color("14281b")
	line.custom_minimum_size.y = 5
	all.add_child(line)
	var middle := PeopleUi.row(46)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(middle)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_goods.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_goods)
	middle.add_child(_scroll)
	_paper = PeopleUi.panel(PeopleUi.plate(PeopleUi.TEXT, Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(22, 18, 22, 20)), _card)
	_paper.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	middle.add_child(_paper)
	var foot := PeopleUi.row()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.name = "Foot"
	all.add_child(foot)


func _ready() -> void:
	get_viewport().size_changed.connect(fit)
	fit()


## The letters have at least the px of the old page.
func fit() -> void:
	var view := _root.get_viewport_rect().size
	var px := Stage.page_px(_root)
	var k := maxf(1.0, minf(clampf(0.0105 * view.x / px, 15.0, 21.0) * px / LETTER, view.x / NARROW))
	_root.scale = Vector2(k, k)
	_root.size = view / k
	var side := minf(110.0, 0.06 * _root.size.x)
	var top := minf(54.0, 0.05 * _root.size.y)
	_frame.content_margin_left = side
	_frame.content_margin_right = side
	_frame.content_margin_top = top
	_frame.content_margin_bottom = top
	_paper.custom_minimum_size.x = clampf(0.26 * _root.size.x, 400.0, 500.0)
	_columns = clampi(floori((_root.size.x - 2.0 * side - _paper.custom_minimum_size.x - 46.0) / TILE), 1, 3)
	if shop:
		Stage.sharpen(_root, k)
	draw()


func open(s: Shops.Shop) -> void:
	shop = s
	_why = ""
	if picked.is_empty():
		picked = "f1"
		for group: Array in GROUPS:
			for id in Shops.goods(group[0]):
				if picked == "f1" and int(purse.get("own", 0)) >> Guns.number(id) & 1 == 0:
					picked = id
	visible = true
	Stage.cover(world, self, _covered, true)
	fit()


func close() -> void:
	if shop:
		shop = null
		visible = false
		Stage.cover(world, self, _covered, false)
		closes.emit()


func refuse(why: String) -> void:
	_why = why
	draw()


func pick(id: String) -> void:
	picked = id
	_why = ""
	draw()


func _button(content: Control, box: StyleBoxFlat, over: Color, act: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("normal", box)
	var lit := box.duplicate() as StyleBoxFlat
	lit.bg_color = over
	for style: String in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(style, lit)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = PeopleUi.BRASS
	ring.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", ring)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = box.content_margin_left
	content.offset_top = box.content_margin_top
	content.offset_right = -box.content_margin_right
	content.offset_bottom = -box.content_margin_bottom
	b.add_child(content)
	b.pressed.connect(act)
	return b


func _tile(id: String) -> Button:
	var it := Shops.item(id)
	var why := Shops.stop(id, purse, armor)
	var n := Shops.count(id, purse)
	var on := id == picked
	var box := PeopleUi.column(6)
	var top := PeopleUi.row()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(PeopleUi.gun(it.w, 84) if it.w >= 0 else PeopleUi.icon(ICONS[id], 70))
	box.add_child(top)
	var foot := PeopleUi.row(8)
	var title := PeopleUi.label(I18n.named(it.name), 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(title)
	if n >= 0:
		foot.add_child(PeopleUi.label("%d/%d" % [n, it.max], 22, 600, PeopleUi.GREEN))
	elif why == "full":
		foot.add_child(PeopleUi.icon("check", 26))
	var cost := PeopleUi.label(Shops.price(it.price), 22, 800, PeopleUi.RED if why == "money" else PeopleUi.BRASS)
	if why == "full":
		cost.modulate.a = 0.35
	foot.add_child(cost)
	box.add_child(foot)
	var b := _button(box, PeopleUi.plate(Color(76 / 255.0, 100 / 255.0, 74 / 255.0, 0.85) if on else GREEN, PeopleUi.BRASS if on else Color(0, 0, 0, 0.01), SIDE_LEFT, 5, Vector4(14, 12, 14, 12)),
		Color(62 / 255.0, 88 / 255.0, 68 / 255.0, 0.8), func() -> void:
			pick(id)
			_click())
	b.custom_minimum_size.y = 165
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.name = "item_" + id
	return b


func _click() -> void:
	var audio := world.module(&"audio")
	if audio:
		audio.play("ui_click")


func _grid(ids: Array[String], columns: int, title: String) -> void:
	if ids.is_empty():
		return
	_goods.add_child(PeopleUi.label(I18n.text(title), 21, 600, Color("c3bfa9")))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	for id in ids:
		grid.add_child(_tile(id))
	_goods.add_child(grid)


func draw() -> void:
	if shop == null:
		return
	PeopleUi.empty(_head)
	_head.add_child(PeopleUi.icon("shop", 54))
	var sign := PeopleUi.label(title, 52, 800)
	sign.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(sign)
	_head.add_child(PeopleUi.label(Shops.price(int(purse.money)), 46, 800, PeopleUi.BRASS))
	var at := _scroll.scroll_vertical
	PeopleUi.empty(_goods)
	for group: Array in GROUPS:
		_grid(Shops.goods(group[0]), _columns, group[1])
	_grid(Shops.gear(purse), 4 if _columns == 3 else _columns, "shop.gear")
	_grid(Shops.turret_goods(), _columns, "shop.turrets")
	_scroll.set_deferred("scroll_vertical", at)
	_draw_card()
	var foot := _root.find_child("Foot", true, false)
	PeopleUi.empty(foot)
	var word := PeopleUi.label(I18n.text("shop.leave"), 24)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var leave := _button(word, PeopleUi.plate(Color(GREEN, 0.8), Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(26, 10, 26, 10)), Color(62 / 255.0, 88 / 255.0, 68 / 255.0, 0.8), close)
	leave.custom_minimum_size = Vector2(150, 50)
	leave.name = "leave"
	foot.add_child(leave)


## The gun against which the picked one stands: the pistol of the kit, or the main gun in the hand.
func rival(w: int) -> int:
	if kit.is_empty():
		return 1
	if Guns.list[w].cls == "pistol":
		return int(kit[2]) if int(kit[2]) < Guns.list.size() else int(kit[0])
	var g: Dictionary = Guns.list[in_hand] if in_hand < Guns.list.size() else {}
	return in_hand if g.has("v0") and g.cls != "pistol" and g.has("ads") else int(kit[0])


## The five bars of a gun, 0.03..1: damage, rate, accuracy, range, magazine.
static func bars(w: int) -> Array[float]:
	var e: Variant = load(ARSENAL).effective(w, Guns.default_mods(w)) if ResourceLoader.exists(ARSENAL) else Guns.list[w]
	var out: Array[float] = [e.dmg * maxi(1, e.pellets if e is Object else 0) / 90.0, 0.067 / e.cd, 1.0 - e.ads / 0.0036, e.range / 400.0, sqrt(e.mag / 200.0)]
	for i in out.size():
		out[i] = clampf(out[i], 0.03, 1.0)
	return out


func _bar(old: float, new: float) -> Control:
	var n := Control.new()
	n.custom_minimum_size = Vector2(120, 9)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.draw.connect(func() -> void:
		var least := minf(old, new)
		n.draw_rect(Rect2(Vector2.ZERO, n.size), Color(28 / 255.0, 44 / 255.0, 33 / 255.0, 0.16))
		n.draw_rect(Rect2(0, 0, n.size.x * least, n.size.y), Color("1c2c21"))
		n.draw_rect(Rect2(n.size.x * least, 0, n.size.x * absf(new - old), n.size.y), Color("3d8b4c") if new >= old else Color("d4553d")))
	return n


func _draw_card() -> void:
	var ink := Color("1c2c21")
	var it := Shops.item(picked)
	var why := Shops.stop(picked, purse, armor)
	var wide := _paper.custom_minimum_size.x - 60.0
	PeopleUi.empty(_card)
	var pic := PeopleUi.row()
	pic.custom_minimum_size.y = 160
	pic.alignment = BoxContainer.ALIGNMENT_CENTER
	pic.add_child(PeopleUi.gun(it.w, 140) if it.w >= 0 else PeopleUi.icon(ICONS[picked], 144))
	_card.add_child(pic)
	_card.add_child(PeopleUi.label(I18n.named(it.name), 42, 800, ink))
	var blade: bool = it.w >= 0 and Guns.list[it.w].cls in ["blade", "launcher"]      # nothing to compare it with
	if it.w >= 0 and not blade and not I18n.has("shop." + picked):      # a tool has words in place of the numbers of a gun
		var other := rival(it.w)
		var old := bars(other)
		var new := bars(it.w)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 7)
		var names := ["stat.dmg", "shop.rate", "stat.ads", "shop.range", "stat.mag"]
		for i in names.size():
			grid.add_child(PeopleUi.label(I18n.text(names[i]), 21, 600, ink))
			grid.add_child(_bar(old[i], new[i]))
		_card.add_child(grid)
		_card.add_child(PeopleUi.lines(I18n.text("shop.compare", {"name": I18n.named(Guns.list[other].name)}), 20, wide, Color("55614f")))
	else:
		_card.add_child(PeopleUi.lines(I18n.text("shop." + picked), 20, wide, Color("55614f")))
	var has: bool = it.w >= 0 and why == "full"
	var off: bool = (blade or it.w in kit) if has else why != ""
	var word := PeopleUi.label(I18n.text("shop.take") if has else I18n.text("shop.buy", {"price": Shops.price(it.price)}), 28, 800, Color("59604f") if off else PeopleUi.TEXT)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := _button(word, PeopleUi.plate(Color("a9ab98") if off else Color("1f4a30"), Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(10, 14, 10, 14)), Color("a9ab98") if off else Color("2b6b45"),
		(func() -> void: takes.emit(it.w)) if has else (func() -> void: buys.emit(picked)))
	b.custom_minimum_size.y = 64
	b.disabled = off
	b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
	b.name = "buy"
	_card.add_child(b)
	var reason := _why if _why else "" if has else why
	var note := PeopleUi.label(I18n.text(WHY[reason]) if WHY.has(reason) else "", 20, 600, Color("b53a22"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.custom_minimum_size.y = 26
	_card.add_child(note)


func _input(event: InputEvent) -> void:
	if shop == null or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE or event.is_action(&"use"):
		get_viewport().set_input_as_handled()
		close()
