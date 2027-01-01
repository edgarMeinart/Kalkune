extends Node
## The HUD: pictograms in place of text, no panels. Each part keeps what it shows and is built again only when that
## changes. The sizes are px of a stage of 1920 × 1080 times the option `HUD size` (`menu.hud_scale`).

const SIGHT := Vector2(150, 70)      ## the middle that names leave free
const LOW_HP := 30             ## the figure and its number are red
const TICKS_MAX := 45          ## a larger magazine: tens and the rest
const SLOTS_S := 1.2           ## s: the carried guns after a change
const PURSE_S := 4.0           ## s: the money after a change
const NOTE_S := 2.0            ## s: a note under the crosshair
const FEED_S := 6.0
const FEED_MAX := 5
const HURT_S := 1.4            ## s: the arc toward the shooter
const KEYS_S := 6.0            ## s: the keys of the seat after getting in
const TITLE_S := 4.5
const CARD_S := 12.0
const RESPAWN := 5.0
const HIT_S := 0.12            ## s: the X
const MARK_S := 2.0            ## s: the mark of a gun in an outer view after its use
const DROWNED := 202
const TURRETS := 220           ## … by a turret, and its kind
const ZOMBIES: Array[int] = [230, 252]      ## `w` of a death by a zombie
const MODES: Dictionary[String, String] = {"semi": "semi", "burst": "burst", "auto": "mode"}      ## one shot, three shots, on and on
## The pictogram and the text of a door by its kind.
const DOORS: Dictionary[String, String] = {"gate": "gate", "house_gate": "gate", "fence_gate": "gate", "wicket": "gate", "garage": "gate", "lift": "gate", "hatch": "hatch"}
const DOOR_TEXTS: Dictionary[String, String] = {"entrance": "entrance", "basement": "basement", "refuse": "refuse", "apt_door": "apt", "balcony": "balcony", "gate": "gate", "house_gate": "leaf",
	"fence_gate": "gate", "wicket": "wicket", "garage": "garage", "lift": "garage", "hatch": "hatch"}

var world: World
var siege := SiegeHud.new()
var sector := SectorHud.new()  ## the same place: module `sectors` fills it while no siege shows
var aims := TurretAims.new()   ## a turret aims at the own player: module `turrets` fills it
var turrets := TurretHud.new() ## the own turrets that need something: module `turrets` fills it
var hint_text := ""            ## what the hint says in words, for a screen reader and the tests

var _layer := CanvasLayer.new()
var _view := Control.new()
var _front := Control.new()                      ## the feed and the notes: also over the inventory and the counter of a dealer
var _grown := 0.0                                ## of the big title: it comes nearer while it shows
var _docks: Dictionary[Control, Array] = {}      ## [part of the view, offset in px, its own point (0..1)]
var _seen: Dictionary[StringName, String] = {}
var _timers: Dictionary[StringName, float] = {}
var _zoom := 1.0

var _body := HBoxContainer.new()
var _man := BodyFigure.new()
var _life: Label
var _gun := VBoxContainer.new()
var _nades := HBoxContainer.new()
var _purse := HBoxContainer.new()
var _slots := HBoxContainer.new()
var _feed := VBoxContainer.new()
var _note := HBoxContainer.new()
var _tip := HBoxContainer.new()
var _guide := GuideCard.new()       ## the card of the guide, at the side
var _hint := HBoxContainer.new()
var _at_person := false             ## the hint is about a person
var _acts := HBoxContainer.new()
var _dead := HBoxContainer.new()
var back := BackCards.new()              ## the yard or the front, after a death
var _boom := HBoxContainer.new()
var _pulled := HBoxContainer.new()        ## the dead at the own car, and the key that throws one off
var _pull_ring: Ring
var _breath := Ring.make(220)
var _air := Ring.make(108, "lungs")
var _cross := Control.new()          ## the dot in the middle; `_show_marks` alone shows it, the X and the ring
var _struck := Control.new()         ## the X of a hit
var _dirs := Control.new()
var _arcs: Array[Array] = []         ## [yaw of the way to the shooter, s left]
var _car := VBoxContainer.new()
var _car_keys := HBoxContainer.new()
var _car_row := HBoxContainer.new()
var _car_plan := VehiclePlan.make(false)
var _btr := VBoxContainer.new()
var _nest := HBoxContainer.new()
var _btr_keys := HBoxContainer.new()
var _btr_belts := HBoxContainer.new()
var _btr_row := HBoxContainer.new()
var _btr_plan := VehiclePlan.make(true)
var _btr_life: Label
var _mark := Control.new()
var _fumes := ColorRect.new()
var _sight := ColorRect.new()
var _reticle: TextureRect
var _blood := ColorRect.new()
var _hurt := ColorRect.new()
var _water := ColorRect.new()
var _flash := ColorRect.new()
var _grade := ColorRect.new()
var _title := Lines.new()
var _card := Lines.new()          ## the result of an assault, under its title
var _perf: Label
var _alone: Label              ## no other players: this version is not finished, or no server answers
var _hit := 0.0
var _offers: Array[Array] = []       ## `offer` of this frame
var _want: Array = []                ## the hint of this frame: [action, parts, text]
var _dead_from := {}                 ## {until, parts, text}


func _init() -> void:
	_layer.layer = 10
	add_child(_layer)
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_layer.add_child(_view)
	var over := CanvasLayer.new()
	over.layer = 16
	_layer.add_child(over)
	_front.set_anchors_preset(Control.PRESET_FULL_RECT)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	over.add_child(_front)
	_build_overlays()
	_build_cross()
	_life = Glyphs.label("", 76, 800, Glyphs.CREAM, true)
	_body.add_theme_constant_override("separation", -14)
	_body.add_child(_man)
	var number := Lines.one(_life, 76)
	number.size_flags_vertical = Control.SIZE_SHRINK_END
	_body.add_child(number)
	_gun.add_theme_constant_override("separation", 12)
	_feed.add_theme_constant_override("separation", 9)
	_dock(_body, Vector2(0, 1), Vector2(40, -36), Vector2(0, 1))
	_dock(_gun, Vector2(1, 1), Vector2(-50, -44), Vector2(1, 1))
	_dock(_nades, Vector2(1, 1), Vector2(-50, -238), Vector2(1, 1), 10)
	_dock(_purse, Vector2(1, 0), Vector2(-50, 300), Vector2(1, 0), 12)
	_dock(_slots, Vector2(1, 1), Vector2(-50, -300), Vector2(1, 1), 20)
	_dock(_feed, Vector2(0, 0), Vector2(50, 42), Vector2(0, 0))
	_dock(_hint, Vector2(0.5, 0.5), Vector2(0, 46), Vector2(0.5, 0), 16)
	_dock(_acts, Vector2(0.5, 0.5), Vector2(0, 122), Vector2(0.5, 0), 16)
	_dock(_note, Vector2(0.5, 0.68), Vector2.ZERO, Vector2(0.5, 0), 16)
	_dock(_tip, Vector2(0.5, 0.75), Vector2.ZERO, Vector2(0.5, 0), 16)
	_dock(_boom, Vector2(0.5, 0.24), Vector2.ZERO, Vector2(0.5, 0), 16)
	_dock(_pulled, Vector2(0.5, 0.24), Vector2.ZERO, Vector2(0.5, 0), 16)
	_dock(_dead, Vector2(0.5, 0.36), Vector2.ZERO, Vector2(0.5, 0), 26)
	_dock(back, Vector2(0.5, 0.5), Vector2.ZERO, Vector2(0.5, 0))
	_breath.stroke = 3.0
	_dock(_breath, Vector2(0.5, 0.5), Vector2.ZERO, Vector2(0.5, 0.5))
	_dock(_air, Vector2(0.5, 1), Vector2(0, -60), Vector2(0.5, 1))
	_dock(siege, Vector2(0.5, 0), Vector2(0, 30), Vector2(0.5, 0))
	_dock(sector, Vector2(0.5, 0), Vector2(0, 8), Vector2(0.5, 0))
	_view.add_child(sector.marks)
	aims.look = _look_yaw
	_view.add_child(aims)
	_dock(turrets, Vector2(1, 0.5), Vector2(-50, -20), Vector2(1, 0.5))
	_view.add_child(_guide)
	_title.gap = 10
	_title.centre = true
	_dock(_title, Vector2(0.5, 0.34), Vector2.ZERO, Vector2(0.5, 0))
	_card.gap = 6
	_card.centre = true
	_card.modulate.a = 0.0
	_dock(_card, Vector2(0.5, 0.52), Vector2.ZERO, Vector2(0.5, 0))
	_perf = Glyphs.label("", 22, 600, Glyphs.CREAM, true)
	_dock(_perf, Vector2(0.5, 1), Vector2(0, -8), Vector2(0.5, 1))
	_alone = Glyphs.label("net.alone", 26, 600, Glyphs.CREAM, true)
	_alone.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	_dock(_alone, Vector2(0.5, 1), Vector2(0, -36), Vector2(0.5, 1))
	_build_car()
	_build_btr()
	_nest.add_theme_constant_override("separation", 18)
	_nest.alignment = BoxContainer.ALIGNMENT_END
	_nest.visible = false
	_dock(_nest, Vector2(1, 1), Vector2(-50, -40), Vector2(1, 1))
	for n: Control in [_body, _gun, _nades, _hint, _acts, _boom, _pulled, _dead, back, _breath, _air, _car, _btr, _struck, _mark, _sight, _reticle, _perf, _alone]:
		n.visible = false
	for n: Control in [_purse, _slots, _title, _card]:
		n.modulate.a = 0.0


## Words over things of the world: they lie under all that the HUD has.
func under(n: Control) -> void:
	_view.add_child(n)
	_view.move_child(n, 0)


func _dock(n: Control, at: Vector2, by: Vector2, own: Vector2, gap := -1) -> void:
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if gap >= 0:
		n.add_theme_constant_override("separation", gap)
	(_front if n == _feed or n == _note else _view).add_child(n)
	_docks[n] = [at, by, own]
	n.minimum_size_changed.connect(_place.bind(n))


func view_size() -> Vector2:
	return _view.get_viewport_rect().size


## The words in the middle of the view and the place of the sight: no name lies there.
func middle() -> Array[Rect2]:
	var out: Array[Rect2] = [Rect2(_view.get_global_rect().get_center() - SIGHT / 2.0, SIGHT)]
	for n: Control in [_hint, _acts, _tip, _note, _title, _card]:
		if n.is_visible_in_tree() and n.modulate.a > 0.05 and n.get_child_count() > 0:
			out.append(n.get_global_rect())
	return out


## The parts of the screen that a mark of a goal must not cover: what shows now in the corners and at the edges, and the minimap. Without
## `guide` also the card of the guide looks for its place.
func areas(guide := true) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not _view.is_visible_in_tree():
		return out
	for n: Control in [_body, _gun, _nades, _slots, _purse, _car, _btr, _feed, _air, _perf, _alone, siege, sector, turrets] + ([_guide] if guide else []):
		if n.is_visible_in_tree() and n.modulate.a > 0.05 and n.size.x > 0.0:
			out.append(n.get_global_rect())
	var map := world.module(&"map") if world else null
	if map and map.has_method("minimap_rect"):
		out.append(map.minimap_rect())
	return out


func _place(n: Control) -> void:
	var d: Array = _docks[n]
	n.size = n.get_combined_minimum_size()
	n.scale = Vector2(_zoom, _zoom)
	n.position = _view.size * (d[0] as Vector2) + ((d[1] as Vector2) - n.size * (d[2] as Vector2)) * _zoom


func _build_overlays() -> void:
	for n: ColorRect in [_grade, _water, _fumes, _hurt, _blood, _flash, _sight]:
		n.set_anchors_preset(Control.PRESET_FULL_RECT)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_view.add_child(n)
		n.visible = false
	var grade := ShaderMaterial.new()
	grade.shader = load("res://hud/grade.gdshader")
	_grade.material = grade
	_hurt.color = Color(0.733, 0, 0, 0.35)
	_flash.color = Color("e9ecee")
	_blood.material = _overlay(Color(90 / 255.0, 0, 0, 0), Color(110 / 255.0, 0, 0, 0.55), Color(60 / 255.0, 0, 0, 0.9), Vector2(0.45, 0.75))
	_water.material = _overlay(Color(24 / 255.0, 66 / 255.0, 68 / 255.0, 0.55), Color(16 / 255.0, 47 / 255.0, 51 / 255.0, 0.715), Color(8 / 255.0, 28 / 255.0, 34 / 255.0, 0.88), Vector2(0.0, 0.5))
	_fumes.material = _overlay(Color(0.52, 0.51, 0.48, 0.10), Color(0.46, 0.45, 0.42, 0.42), Color(0.36, 0.35, 0.33, 0.72), Vector2(0.1, 0.6))
	var sight := ShaderMaterial.new()
	sight.shader = load("res://hud/sight.gdshader")
	_sight.material = sight
	var d := "M-14 22L0 0l14 22M0 60v44M0 128v26M0 180v16M0 224v10M-9 60h18M-15 104h30M-9 154h18M-15 196h30M-430 0h130M300 0h130M0 -430v110"
	for i in range(1, 5):
		for s: int in [-1, 1]:
			d += "M%d %dv%d" % [s * i * 62, -11 if i % 2 else -20, 22 if i % 2 else 40]
	_reticle = Stage.picture(Glyphs.svg("<g transform=\"translate(500 500)\"><path d=\"%s\" fill=\"none\" stroke=\"#ffbe6e\" stroke-opacity=\"0.4\" stroke-width=\"5\"/><path d=\"%s\" fill=\"none\" stroke=\"#0c0f0b\" stroke-width=\"3\"/></g>" % [d, d], Vector2(1000, 1000), 1.0))
	_view.add_child(_reticle)


func _overlay(inner: Color, middle: Color, outer: Color, stops: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://hud/overlay.gdshader")
	m.set_shader_parameter("inner", inner)
	m.set_shader_parameter("middle", middle)
	m.set_shader_parameter("outer", outer)
	m.set_shader_parameter("stops", stops)
	return m


func _build_cross() -> void:
	for n: Control in [_dirs, _cross, _struck, _mark]:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_view.add_child(n)
	_cross.draw.connect(func() -> void:
		_cross.draw_circle(Vector2.ZERO, 4.2, Color(0, 0, 0, 0.4), true, -1.0, true)
		_cross.draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1, 0.85), true, -1.0, true))
	_struck.draw.connect(func() -> void:
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_struck.draw_line(s * 21, s * 9, Color(0, 0, 0, 0.6), 6.0, true)
			_struck.draw_line(s * 20, s * 10, Color.WHITE, 3.5, true))
	_dirs.draw.connect(func() -> void:
		for a in _arcs:
			var turn: float = _look_yaw() - a[0] - PI / 2.0
			_dirs.draw_arc(Vector2.ZERO, 142.0, turn - 0.28, turn + 0.28, 16, Color(Glyphs.RED, minf(1.0, a[1] / HURT_S * 2.0)), 16.0, true))
	_mark.draw.connect(func() -> void:
		var bad: bool = _mark.get_meta("bad", false)
		_mark.draw_arc(Vector2.ZERO, 13.7, 0, TAU, 40, Color(0, 0, 0, 0.6), 5.0, true)
		if bad:
			for i in 8:
				_mark.draw_arc(Vector2.ZERO, 13.7, i * TAU / 8.0, (i + 0.55) * TAU / 8.0, 6, Glyphs.RED, 2.5, true)
		else:
			_mark.draw_arc(Vector2.ZERO, 13.7, 0, TAU, 40, Color(1, 1, 1, 0.92), 2.5, true)
		_mark.draw_circle(Vector2.ZERO, 2.0, Color.WHITE))


func _build_car() -> void:
	_car.add_theme_constant_override("separation", 20)
	_car.alignment = BoxContainer.ALIGNMENT_END
	_car_keys.add_theme_constant_override("separation", 12)
	_car_keys.alignment = BoxContainer.ALIGNMENT_END
	_car.add_child(_car_keys)
	var dash := HBoxContainer.new()
	dash.alignment = BoxContainer.ALIGNMENT_END
	dash.add_theme_constant_override("separation", 24)
	_car_row.add_theme_constant_override("separation", 24)
	_car_row.size_flags_vertical = Control.SIZE_SHRINK_END
	dash.add_child(_car_row)
	dash.add_child(_car_plan)
	_car.add_child(dash)
	_dock(_car, Vector2(1, 1), Vector2(-50, -40), Vector2(1, 1))


func _build_btr() -> void:
	_btr.add_theme_constant_override("separation", 16)
	_btr_keys.add_theme_constant_override("separation", 12)
	_btr_keys.alignment = BoxContainer.ALIGNMENT_END
	_btr.add_child(_btr_keys)
	var dash := HBoxContainer.new()
	dash.alignment = BoxContainer.ALIGNMENT_END
	dash.add_theme_constant_override("separation", 24)
	var numbers := VBoxContainer.new()
	numbers.add_theme_constant_override("separation", 26)
	numbers.size_flags_vertical = Control.SIZE_SHRINK_END
	_btr_belts.add_theme_constant_override("separation", 26)
	_btr_belts.alignment = BoxContainer.ALIGNMENT_END
	_btr_row.add_theme_constant_override("separation", 22)
	_btr_row.alignment = BoxContainer.ALIGNMENT_END
	numbers.add_child(_btr_belts)
	numbers.add_child(_btr_row)
	dash.add_child(numbers)
	dash.add_child(_btr_plan)
	_btr_life = Glyphs.label("", 30, 800, Glyphs.CREAM, true)
	_btr_life.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Stage.put(_btr_plan, _btr_life, 4, 236, 154, 34)
	_btr.add_child(dash)
	_dock(_btr, Vector2(1, 1), Vector2(-50, -40), Vector2(1, 1))


func setup(at: World) -> void:
	world = at
	var menu := world.module(&"menu")
	if menu:
		menu.options_changed.connect(_fit)
		menu.language_changed.connect(func() -> void:
			_seen.clear()
			_guide.again())
	get_viewport().size_changed.connect(_fit)
	siege.beat.connect(func() -> void: _sound("siege_heart"))
	var net := world.module(&"net")
	if net:
		net.joining_again.connect(func() -> void: note([&"net", I18n.text("net.again")]))
	var players := world.module(&"players")
	if players:
		players.hurt.connect(func(_by: int, dmg: float, way: float) -> void:
			hurt()
			blood(dmg)
			if not is_nan(way):
				hurt_from(way))
		players.died.connect(_on_died)
		players.revived.connect(func() -> void: _dead_from = {})
		players.grade.connect(grade)
	_fit()


func _fit() -> void:
	var menu := world.module(&"menu") if world else null
	_zoom = menu.hud_scale if menu else 1.0
	for n in _docks:
		_place(n)
	for n: Control in [_cross, _struck, _dirs, _mark]:
		n.position = _view.size / 2.0
	var css := _view.size.x / maxf(1.0, get_window().size.x / _dpr())      # these keep their size in the points of the page
	for n: Control in [_cross, _struck, _dirs, _mark]:
		n.scale = Vector2(css, css)
	var side := minf(_view.size.x, _view.size.y) * 0.92
	_reticle.size = Vector2(side, side)
	_reticle.position = (_view.size - _reticle.size) / 2.0
	(_sight.material as ShaderMaterial).set_shader_parameter("view", _view.size)


## Real pixels in one point of the page.
func _dpr() -> float:
	return maxf(1.0, DisplayServer.screen_get_scale())


## True when `value` is new for the part `key`.
func _fresh(key: StringName, value: Variant) -> bool:
	var s := str(value)
	if _seen.get(key, "?") == s:
		return false
	_seen[key] = s
	return true


func _sound(title: String) -> void:
	var audio := world.module(&"audio")
	if audio:
		audio.play(title)


# ---------------------------------------------------------------- what the other modules call

## The own body: stance `stand`, `crouch`, `prone`; "" = no body (dead, spectator, menu).
func body(stance: String, hp := 100, armor := 0) -> void:
	if not _fresh(&"body", [stance, hp, armor]):
		return
	_body.visible = stance != ""
	if stance == "":
		return
	_man.stance = stance
	_man.hp = hp
	_man.armor = armor
	_man.low = hp <= LOW_HP
	_man.queue_redraw()
	_life.text = str(hp)
	_life.add_theme_color_override("font_color", Glyphs.RED if _man.low else Glyphs.CREAM)
	_body.add_theme_constant_override("separation", 10 if stance == "prone" else -14)


## The gun in the hand: {w, n, max, mode, c4, fuse (s, 0 = radio), radio (own radio charges), legs, rest, device, reload
## (0..1, null or −1 = none)}; {} = none.
func gun(g: Dictionary) -> void:
	var reload: float = g.reload if g.get("reload") != null and g.get("reload") is float and g.reload >= 0.0 else -1.0
	var n := int(floorf(g.max * reload)) if reload >= 0.0 else int(g.get("n", 0))
	if not _fresh(&"gun", [g.get("w"), n, g.get("max"), g.get("mode"), g.get("c4"), g.get("fuse"), g.get("radio"), g.get("legs"), g.get("rest"), g.get("device"), snappedf(reload, 0.05)]):
		return
	_gun.visible = not g.is_empty()
	if g.is_empty():
		return
	_clear(_gun)
	var pic := Glyphs.gun(int(g.w), 110)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_END
	if reload >= 0.0:
		pic.modulate.a = 0.5
	_gun.add_child(pic)
	var row: Array = []
	var c4: bool = g.get("c4", false)
	if g.get("radio"):
		row.append_array([&"radio", str(int(g.radio))])
	if c4:
		row.append_array([&"timer", str(int(g.fuse))] if g.get("fuse") else [{"icon": "radio", "cls": "" if g.get("radio") else "dim"}])
	for flag: Array in [["device", &"torch"], ["legs", &"bipod"], ["rest", &"rest"]]:
		if g.get(flag[0]):
			row.append(flag[1])
	if reload >= 0.0:
		row.append(&"reload")
	elif MODES.has(g.get("mode", "")):
		row.append(StringName(MODES[g.mode]))
	var most := int(g.max)
	if int(g.w) == Glyphs.KATANA:
		pass                    # nothing to count
	elif int(g.w) in [Glyphs.FLAMER, Glyphs.CHAINSAW]:      # fuel is no round
		row.append("%d %%" % ceili(100.0 * n / most))
	elif c4 or most == 1:
		for i in most:
			row.append({"icon": "c4" if c4 else "bullet1", "cls": "" if i < n else "dim"})
	else:
		var big := most > TICKS_MAX
		var tens := maxi(0, ceili(n / 10.0) - 1) if big else 0
		if tens:
			row.append("%d0+" % tens)
		row.append(Rounds.make(n - tens * 10, 10, 11, 32, n <= most * 0.2) if big else Rounds.make(n, most, 5 if most > 30 else 7, 28, n <= most * 0.2))
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_END
	box.custom_minimum_size.y = 44
	box.add_theme_constant_override("separation", 13)
	Glyphs.fill(box, row, 36, 34, 34, true, 800)
	_gun.add_child(box)


var bottle_icon := "bottle"        ## `tin` for a track walker (module `jobs`)


## The grenades: `counts` of the 3 kinds, `kind` = the one that the key throws; [] = none in the hand. `flares` = the hand flares,
## -1 = the server has none; `lit` = one burns in the hand. `mines` = the Claymores, as `flares`, `bottles` the same.
func nades(counts: Array, kind := 0, flares := -1, lit := false, mines := -1, bottles := -1) -> void:
	if not _fresh(&"nades", [counts, kind, flares, lit, mines, bottles, bottle_icon, Binds.action_label(&"claymore"), Binds.action_label(&"grenade"), Binds.action_label(&"flare")]):
		return
	_nades.visible = not counts.is_empty()
	var row: Array = [Glyphs.keycap(Binds.action_label(&"grenade"), 20, Glyphs.CREAM, true)]
	for i in counts.size():
		if i == kind:
			row.append_array([Glyphs.icon("gr%d" % i, 50, "" if counts[i] else "dim"), str(int(counts[i]))])
		elif counts[i]:
			row.append(Glyphs.icon("gr%d" % i, 34, "dim"))
	if kind == Grenades.BOTTLE:
		row.append_array([Glyphs.icon(bottle_icon, 50, "" if bottles > 0 else "dim"), str(maxi(0, bottles))])
	elif bottles > 0:
		row.append(Glyphs.icon(bottle_icon, 34, "dim"))
	if flares >= 0:
		row.append_array([Glyphs.keycap(Binds.action_label(&"flare"), 20, Glyphs.CREAM, true), Glyphs.icon("flare", 40, "bad" if lit else "" if flares else "dim"), str(flares)])
	if mines >= 0:
		row.append_array([Glyphs.keycap(Binds.action_label(&"claymore"), 20, Glyphs.CREAM, true), Glyphs.icon("claymore", 44, "" if mines else "dim"), str(mines)])
	Glyphs.fill(_nades, row, 34, 34, 34, true, 800)


## The money for some seconds, with its change `gain`.
func purse(money: int, gain := 0) -> void:
	var row: Array = [Glyphs.icon("money", 44), I18n.number(money)]
	if gain:
		var change := Glyphs.label(("+" if gain > 0 else "−") + I18n.number(absi(gain)), 34, 600, Color("8fdc8f") if gain > 0 else Glyphs.RED, true)
		row.append(change)
	Glyphs.fill(_purse, row, 44, 44, 44, true, 800)
	_timers[&"purse"] = PURSE_S


## The carried guns for a moment, `w` = the one in the hand.
func slots(list: Array, w: int) -> void:
	var row: Array = []
	for x: int in list:
		var n := Glyphs.gun(x, 46 if x == w else 32)
		n.modulate.a = 1.0 if x == w else 0.55
		row.append(n)
	Glyphs.fill(_slots, row, 32, 32)
	_timers[&"slots"] = SLOTS_S


## A note under the crosshair. The parts: Glyphs.controls.
## `words` = the same for a screen reader, when the parts are only pictures.
func note(parts: Array, words := "") -> void:
	say(words if words else " ".join(parts.filter(func(p: Variant) -> bool: return p is String)))
	Glyphs.fill(_note, parts, 40, 58, 54)
	_timers[&"note"] = NOTE_S


## One line of advice for a new player, until the next call; [] = none. The parts and `words`: as in `note`.
func tip(parts: Array, words := "") -> void:
	say(words)
	Glyphs.fill(_tip, parts, 40, 58)


## A card of the guide until the next call; "" = none, `learned` = he did the thing. False = the picture or the place for it is missing now,
## or a title has the attention.
func guide(id: String, learned := false) -> bool:
	if id == "":
		_guide.show_card("", learned)
		return true
	var of_step := Guide.STEPS.has(id)      # its words count, the picture can come later
	if Guide.picture(id) == null and not of_step or _timers.has(&"title") or _timers.has(&"card") and not of_step and not Guide.row(id).get("life", false):
		return false
	_guide.show_card(id)
	_step_guide(0.0)
	if not _guide.fits:
		_guide.show_card("")
		return false
	say(Guide.title(id) if of_step else "%s. %s" % [Guide.title(id), Guide.words(id)])
	return true


## What stands on the card of a step now: its number, the line below it; `bright` = he does not go on, the key calls him.
func guide_note(number: int, words: String, bright: bool) -> void:
	_guide.show_note(number, words, bright)


func _step_guide(delta: float) -> void:
	if _guide.id == "":
		return
	var weapons := world.module(&"weapons")
	var map := world.module(&"map")
	var people := world.module(&"people")
	var page: Object = people.get("page") if people else null
	var away: bool = map != null and map.open or weapons != null and weapons.get("page_open") == true
	# the first evening goes on over the world map: the same card lies there
	var on_map: bool = map != null and map.get("world_shown") == true and Guide.STEPS.has(_guide.id)
	var home: Node = map.guide_layer() if on_map else _view
	if _guide.get_parent() != home:
		_guide.reparent(home, false)
		_guide.visible = false
	_guide.on_map = on_map
	var parts: Array[Rect2] = map.areas() if on_map else page.areas(false) if page else areas(false)
	_guide.step(delta, _view.size, parts, _zoom, on_map or not away)


## For screen readers: the picture of the game says nothing to them.
static func say(words: String) -> void:
	Access.say(words)


## A line of the feed, top left.
func feed(parts: Array) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 13)
	Glyphs.fill(row, parts, 32, 34, 36)
	_feed.add_child(row)
	row.set_meta("until", Time.get_ticks_msec() + int(FEED_S * 1000.0))
	while _feed.get_child_count() > FEED_MAX:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


## What the use key does here, for this frame. `action` = the action of the key, "" = no key; `text` = the same in words; `people` = it
## is about a person.
func hint(action: StringName, parts: Array = [], text := "", people := false) -> void:
	_want = [action, parts, text]
	_at_person = people


## One more thing that a key does here, for this frame, with a few words beside its pictogram.
func offer(action: StringName, pic: String, cls: String, text: String) -> void:
	_offers.append([action, pic, cls, text, true])


## What the keys do at a window: [[action, pictogram, its class, text, true = the text shows too]].
func acts(list: Array) -> void:
	if not _fresh(&"acts", list.map(func(a: Array) -> Array: return [Binds.action_label(a[0]), a[1], a[2], a[3]])):
		return
	_acts.visible = not list.is_empty()
	var row: Array = []
	for a: Array in list:
		if row:
			row.append(_space(10))
		row.append_array([{"key": a[0]}, {"icon": a[1], "cls": a[2]}])
		if a.size() > 4:
			row.append({"text": a[3], "cls": a[2]})
	Glyphs.fill(_acts, row, 40, 58)


## The shot of the own player hit somebody: the X, where `aim_marks` permits it.
func hit() -> void:
	_hit = HIT_S


## The own player is hit: a red flash; `blood` = the rim, by the damage; `hurt_from` = an arc toward the shooter (the
## yaw of the way to him, 0 = −z).
func hurt() -> void:
	_timers[&"hurt"] = 0.2


func blood(dmg: float) -> void:
	_blood.set_meta("amount", minf(0.8, dmg / 60.0))


func hurt_from(yaw: float) -> void:
	_arcs.append([yaw, HURT_S])


## The air of the held breath, 0..1; below 0 = the pause after it; NAN = none.
func breath(part: float) -> void:
	_breath.visible = not is_nan(part)
	if not _breath.visible:
		return
	_breath.part = absf(part)
	_breath.color = Glyphs.RED if part < 0.0 else Glyphs.CREAM


## The air under water, 0..1; NAN = not in the water. `under` = the eyes are under water.
func air(part: float, under := false) -> void:
	_air.visible = not is_nan(part)
	_water.visible = under
	if _air.visible:
		_air.part = part
		_air.color = Glyphs.RED if part < 0.25 else Glyphs.CREAM
		(_air.inner as Pict).mark("bad" if part < 0.25 else "")


func _space(wide: float) -> Control:
	var n := Control.new()
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.custom_minimum_size.x = wide
	return n


func _seat_keys(box: HBoxContainer, keys: Array, before: Array = []) -> void:
	var row := before + ([_space(2)] if before else [])
	for k: Array in keys:
		row.append_array([Glyphs.keycap(Binds.action_label(k[0]), 28, Glyphs.CREAM, true), Glyphs.icon(k[1], 42), _space(2)])
	Glyphs.fill(box, row, 28, 42)
	_timers[&"keys"] = KEYS_S


## The own car: `h` = {kmh, gear, engine (0..100), flat (bits), handbrake, braking, stalled, flood (0..1), boom (s or null)},
## `seat`, `ids` = who sits where, `lights`, `id` of the car, `locked` = the water keeps the door shut; {} = on foot.
func car(h: Dictionary, seat := 0, ids: Array = [], lights := false, id := 0, locked := false) -> void:
	if h.is_empty():
		if _fresh(&"car", ""):
			_car.visible = false
			_boom.visible = false
			_seen.erase(&"seat")
			_drives()
		return
	if _fresh(&"seat", [id, seat]):
		var keys: Array = [[&"use", "exit"], [&"camera", "cam"]]
		if seat in [1, 2, 4]:
			keys.append([&"lean", "lean"])
		if seat == 0:
			keys.append_array([[&"brake", "brake"], [&"handbrake", "park"], [&"lights", "beam"], [&"horn", "horn"]])
		_seat_keys(_car_keys, keys)
	var boom: float = h.boom if h.get("boom") != null else -1.0
	var wet := floori(h.get("flood", 0.0) * 100.0)
	if not _fresh(&"car", [roundi(h.kmh), h.gear, roundi(h.engine), h.flat, h.handbrake, h.braking, h.stalled, wet, ceili(boom), lights, locked, ids.map(func(x: Variant) -> bool: return bool(x))]):
		return
	_car.visible = true
	_drives()
	var row: Array = []
	if wet:
		var drop := Glyphs.icon("water", 40)
		var flood := HBoxContainer.new()
		flood.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flood.add_theme_constant_override("separation", 8)
		flood.size_flags_vertical = Control.SIZE_SHRINK_END
		flood.add_child(drop)
		flood.add_child(Lines.one(Glyphs.label("%d%%" % wet, 40, 600, Color("8fd4f0"), true), 40))
		row.append(flood)
	if h.stalled:
		row.append(_low("gauge", "bad ban"))
	_dash(row, roundi(h.kmh), str(h.gear), lights, h.braking, h.handbrake, 142, 150)
	Glyphs.fill(_car_row, row, 46, 46)
	_car_plan.flat = int(h.flat)
	_car_plan.engine = h.engine
	_car_plan.taken = ids
	_car_plan.places.assign(h.get("plan", []))
	_car_plan.queue_redraw()
	_show_boom(boom, [{"key": &"use"}, {"icon": "closed", "cls": "bad ban"} if locked else {"icon": "exit"}])


## A pictogram on the ground line of the dashboard.
func _low(pic: String, cls := "") -> Pict:
	var n := Glyphs.icon(pic, 46, cls)
	n.size_flags_vertical = Control.SIZE_SHRINK_END
	return n


func _dash(row: Array, kmh: int, gear: String, lights: bool, braking: bool, handbrake: bool, px: int, wide: float) -> void:
	for lamp: Array in [["beam", lights], ["brake", braking], ["park", handbrake]]:
		row.append(_low(lamp[0], "" if lamp[1] else "off"))
	for word: Array in [[str(kmh), px, wide], [gear, 62, 0.0]]:
		var n := Glyphs.label(word[0], word[1], 800, Glyphs.CREAM, true)
		n.custom_minimum_size.x = word[2]
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var line := Lines.one(n, word[1] * 0.76)
		line.size_flags_vertical = Control.SIZE_SHRINK_END
		row.append(line)


func _show_boom(boom: float, parts: Array) -> void:
	_boom.visible = boom >= 0.0
	if boom >= 0.0:
		var ring := Ring.make(116, "fire2", "bad")
		ring.part = boom / 10.0
		Glyphs.fill(_boom, [ring] + parts, 40, 58)


## The dead at the own car (CarPulls): {warn (0..1 of the time until one opens a door), own (it is the door of the own player)},
## {key} = he lies and the use key throws it off, {} = nothing. Also in the picture from behind the car and from the drone.
func pulled(h: Dictionary) -> void:
	var kind := "" if h.is_empty() else "key" if h.has("key") else "own" if h.own else "other"
	if _fresh(&"pulled", kind):
		_pulled.visible = kind != ""
		_pull_ring = null
		match kind:
			"key":
				Glyphs.fill(_pulled, [{"key": &"use"}, {"text": I18n.text("pull.free")}], 48, 64)
			"own", "other":
				_pull_ring = Ring.make(116, "skull", "bad")
				Glyphs.fill(_pulled, [_pull_ring, {"icon": "exit", "cls": "bad"}, {"text": I18n.text("pull.own" if kind == "own" else "pull.other"), "cls": "bad"}], 40, 58)
	if _pull_ring:
		_pull_ring.part = h.warn


## The gun of a passenger stands left of the car.
func _drives() -> void:
	var by := -560.0 if _car.visible or _btr.visible else -50.0
	for n: Control in [_gun, _slots]:
		_docks[n][1].x = by
		_place(n)


## The own BTR: what `car` gets and {id, s (the seat), ids, lights, turret, look (rad against the hull), fires (he works
## the guns), port (1 = his seat has a firing port, 2 = his gun is in it), gun (0, 1), belts ([{n, max, part (0..1 while it is changed, else null)}]), swims}; {} = not in one.
func crew(h: Dictionary) -> void:
	if h.is_empty():
		if _fresh(&"btr", ""):
			_btr.visible = false
			_show_boom(-1.0, [])
			_seen.erase(&"crew")
			_drives()
		return
	if _fresh(&"crew", [h.id, h.s, h.fires, h.get("port", 0)]):
		var keys: Array = [[&"use", "exit"], [&"camera", "cam"]]
		if h.fires:
			keys.append_array([[&"vehicle_gun", "kpvt"], [&"reload", "reload"]])
		if h.s == 2:
			keys.append([&"lean", "eye"])
		if h.s == 0:
			keys.append([&"lights", "beam"])
		if h.get("port", 0) == 1:
			keys.push_front([&"lean", "port"])
		if h.get("port", 0) == 2:              # the numbers choose the gun there
			_seat_keys(_btr_keys, [[&"lean", "people"], [&"use", "exit"], [&"reload", "reload"]])
		else:
			_seat_keys(_btr_keys, keys, [Glyphs.keycap("1–5", 28, Glyphs.CREAM, true), Glyphs.icon("people", 42)])
	if absf(_btr_plan.turret - h.turret) + absf(_btr_plan.look - h.look) > 0.002:
		_btr_plan.turret = h.turret
		_btr_plan.look = h.look
		_btr_plan.queue_redraw()
	var boom: float = h.boom if h.get("boom") != null else -1.0
	var belts: Array = h.belts.map(func(b: Dictionary) -> Array: return [int(b.n), -1 if b.get("part") == null else roundi(b.part * 40.0)])
	if not _fresh(&"btr", [roundi(h.kmh), h.gear, roundi(h.engine), h.flat, h.handbrake, h.braking, h.lights, h.swims, ceili(boom), h.s, h.ids.map(func(x: Variant) -> bool: return bool(x)), h.fires, h.gun, belts]):
		return
	_btr.visible = true
	_drives()
	_btr_plan.flat = int(h.flat)
	_btr_plan.engine = h.engine
	_btr_plan.taken = h.ids
	_btr_plan.own = h.s
	_btr_plan.queue_redraw()
	_btr_life.text = str(roundi(h.engine))
	_btr_life.add_theme_color_override("font_color", Color("ff8a78") if h.engine < 35.0 else Glyphs.CREAM)
	_btr_belts.visible = h.fires
	_clear(_btr_belts)
	for i in h.belts.size():
		_btr_belts.add_child(_belt(["kpvt", "pkt"][i], h.belts[i], h.gun == i and h.fires))
	var row: Array = [_low("water")] if h.swims else []
	_dash(row, roundi(h.kmh), str(h.gear), h.lights, h.braking, h.handbrake, 118, 124)
	Glyphs.fill(_btr_row, row, 46, 46)
	_show_boom(boom, [{"key": &"use"}, &"exit"])


## One blow took a large part of the health of the BTR: its number grows and is red for a moment.
func btr_struck() -> void:
	_btr_life.pivot_offset = _btr_life.size / 2.0
	var tween := _btr_life.create_tween().set_parallel()
	tween.tween_property(_btr_life, "scale", Vector2.ONE, 1.2).from(Vector2.ONE * 2.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_btr_plan, "modulate", Color.WHITE, 1.2).from(Color(2.0, 0.35, 0.25))


func _belt(title: String, b: Dictionary, on: bool) -> Control:
	var loads: bool = b.get("part") != null
	var low: bool = not loads and b.n <= b.max * 0.2
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.modulate.a = 1.0 if on else 0.45
	if not loads:
		box.add_child(Lines.one(Glyphs.label(str(int(b.n)), 56 if on else 34, 800, Glyphs.RED if low else Glyphs.CREAM, true), 56 if on else 34))
	var ring := Ring.make(92 if on else 66, title)
	ring.part = b.part if loads else float(b.n) / b.max
	ring.color = Glyphs.BRASS if loads else Glyphs.RED if low else Glyphs.CREAM
	box.add_child(ring)
	return box


## The machine gun of a nest in the own hands: {n, max, part (0..1 while the belt is changed, else null), heat (0..1), hot (it is jammed)}; {} = none.
func nest(h: Dictionary) -> void:
	if h.is_empty():
		if _fresh(&"nest", ""):
			_nest.visible = false
		return
	var bad: bool = h.hot or h.heat > 0.8
	if not _fresh(&"nest", [h.n, -1 if h.part == null else roundi(h.part * 40.0), roundi(h.heat * 24.0), bad]):
		return
	_nest.visible = true
	_clear(_nest)
	var keys := HBoxContainer.new()
	Glyphs.fill(keys, [Glyphs.keycap(Binds.action_label(&"reload"), 28, Glyphs.CREAM, true), Glyphs.icon("reload", 42), _space(2), Glyphs.keycap(Binds.action_label(&"use"), 28, Glyphs.CREAM, true), Glyphs.icon("exit", 42), _space(2)], 28, 42)
	keys.size_flags_vertical = Control.SIZE_SHRINK_END
	_nest.add_child(keys)
	var heat := Ring.make(66, "fire2", "bad" if bad else "")
	heat.part = h.heat
	heat.color = Glyphs.RED if bad else Glyphs.BRASS
	heat.size_flags_vertical = Control.SIZE_SHRINK_END
	_nest.add_child(heat)
	_nest.add_child(_belt("kpvt", h, true))


## The smoke of the shots in the hull of a BTR, 0..1.
func fumes(k: float) -> void:
	k = snappedf(k, 0.01)
	if _fresh(&"fumes", k):
		_fumes.visible = k > 0.0
		(_fumes.material as ShaderMaterial).set_shader_parameter("amount", k)


## The picture of the sight of the BTR: 0 = none, 1 = wide, 2 = near.
func sight(zoom: int) -> void:
	if _fresh(&"sight", zoom):
		_sight.visible = zoom > 0
		_reticle.visible = zoom > 0
		for n: Control in [_body, _feed, _btr]:
			n.modulate.a = 0.85 if zoom else 1.0
		(_sight.material as ShaderMaterial).set_shader_parameter("far", zoom > 1)


## Which marks the picture has: the dot in its middle, the ring where the guns of a BTR point now, the X of a hit.
## The radius of the picture of the sight in heights of the view; all outside of it is black (sight.gdshader). 0 = there is no sight.
func sight_field() -> float:
	if not _sight.is_visible_in_tree():
		return 0.0
	return (0.465 if _sight.material.get_shader_parameter("far") else 0.47) * minf(_view.size.x, _view.size.y) / _view.size.y


## `s`: {seat (−1 = on foot), view ("fp", "tp", "drone"), btr, lean, works (he works the guns of the BTR), zoom (0 = the sight is
## closed), since (s after the last use of his gun), moves (the eye goes in or out, or he flies out of the car), aims (the key is
## held), sights (the gun is at his eye), alive, flies (a spectator), away (a wheel or the world map is open)}.
static func aim_marks(s: Dictionary) -> Dictionary:
	var dot := false
	var ring := false
	var x := false
	if not s.alive or s.flies or s.away or s.moves or s.view == "drone":
		pass
	elif s.seat < 0:
		dot = not s.sights
		x = true
	elif s.btr:
		dot = s.view == "fp" and s.zoom == 0
		ring = s.works and (s.zoom > 0 or s.view == "fp" or s.seat != 0 or s.since < MARK_S)      # the driver has the guns only beside his work
		x = s.works
	elif s.seat == 0:
		dot = s.view == "fp"
	else:
		x = s.view == "fp" or s.lean or s.aims or s.since < MARK_S
		dot = x and not s.sights
	return {"dot": dot, "ring": ring, "hit": x}


## After all that moves the view and the guns in this frame.
func _show_marks() -> void:
	var weapons := world.module(&"weapons")
	var vehicles := world.module(&"vehicles")
	var net := world.module(&"net")
	var seats: VehicleSeats = vehicles.seats if vehicles else null
	var s := seats.aim_state() if seats else {"seat": -1, "view": "fp", "moves": false, "wheel": false}
	s.alive = net == null or net.mode != "play" or net.alive
	s.flies = world.player.flies or net != null and net.mode == "spec"
	s.away = s.wheel or weapons != null and weapons.wheel_open or not world.player.blind.is_empty()
	s.aims = weapons != null and weapons.aim_held
	var works := world.module(&"works")
	s.sights = weapons != null and (weapons.aimed > 0.5 or weapons.binoculars.up) or works != null and works.get("nests") != null and works.nests.aims > 0.3
	if not s.get("btr", false):
		s.since = weapons.since_shot if weapons else INF
	var marks := aim_marks(s)
	_cross.visible = marks.dot
	_struck.visible = marks.hit and _hit > 0.0
	var at: Dictionary = vehicles.guns.mark if marks.ring else {}
	_mark.visible = at.get("on", false)
	if _mark.visible:
		if _mark.get_meta("bad", false) != at.blocked:
			_mark.set_meta("bad", at.blocked)
			_mark.queue_redraw()
		_mark.position = _view.size * Vector2(1.0 + at.x, 1.0 - at.y) / 2.0


## The picture after the own death: without colour (`gray` 0..1), the light of a cut (`white` 0..1).
func grade(gray: float, white: float) -> void:
	_grade.visible = gray > 0.004
	(_grade.material as ShaderMaterial).set_shader_parameter("gray", gray)
	_flash.visible = white > 0.004
	_flash.color.a = white


## The time after the own death: who, with what; `left` of `total` s; [] = alive.
func dead(parts: Array, left := 0.0, total := 0.0) -> void:
	var s := maxi(1, ceili(left))
	if not _fresh(&"dead", [parts, s if total else 0]):
		return
	_dead.visible = not parts.is_empty()
	var row := parts.duplicate()
	if total:
		var ring := Ring.make(100, "", "", 54)
		ring.part = s / total
		(ring.inner as Label).text = str(s)
		row.append(ring)
	Glyphs.fill(_dead, row, 54, 84, 70, true, 800)


## True = the death screen hides the minimap.
func away() -> bool:
	return _dead.visible


## A big title for some seconds; `mood` = "bad", "win" or "".
func title(text: String, mood := "", sub := "") -> void:
	say("%s. %s" % [text, sub])
	_clear(_title)
	for row: Array in [[text, 96, 800, Color("e0523c") if mood == "bad" else Color("e8d9ae") if mood == "win" else Glyphs.CREAM], [sub, 38, 600, Glyphs.RED if mood == "bad" else Glyphs.CREAM]]:
		if row[0]:
			var n := Glyphs.label(row[0], row[1], row[2], row[3], true)
			n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.set_meta("line", row[1] * (1.0 if row[1] == 96 else 1.15))
			_title.add_child(n)
	_timers[&"title"] = TITLE_S


## The result of an assault for CARD_S s: a line for each text.
func card(lines: Array[String]) -> void:
	_clear(_card)
	for text in lines:
		var n := Glyphs.label(text, 34, 600, Glyphs.CREAM, true)
		n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.set_meta("line", 40)
		_card.add_child(n)
	say(". ".join(lines))
	_timers[&"card"] = CARD_S


## The picture of the cause of a death: the gun, the car, its fire, the water.
static func cause(w: int) -> Dictionary:
	if w >= ZOMBIES[0] and w <= ZOMBIES[1] and ResourceLoader.exists("res://zombies/kinds.gd"):
		return {"text": I18n.text(load("res://zombies/kinds.gd").killer(w))}
	if w >= TURRETS and w < TURRETS + 3:
		return {"icon": ["tur_sg", "tur_mg", "tur_mk"][w - TURRETS]}
	if w in [210, 211]:
		return {"icon": "gr%d" % (w - 210)}
	if w in [213, 214]:
		return {"icon": "claymore" if w == 213 else "strike"}
	if w == 216:      # a bottle of gas
		return {"icon": "fire2"}
	if w < Arsenal.guns.size():
		return {"gun": w}
	return {"icon": {100: "kpvt", 101: "pkt", 103: "kpvt", DROWNED: "water", 200: "boom"}.get(w, "car")}


# ---------------------------------------------------------------- each frame

func _clear(box: Container) -> void:
	for n in box.get_children():
		box.remove_child(n)
		n.queue_free()


func _look_yaw() -> float:
	return world.player.camera.global_rotation.y if world else 0.0


func _on_died(by: int, w: int, seconds: float) -> void:
	var players := world.module(&"players")
	var own: bool = by == 0 or by == world.module(&"net").my_id
	_dead_from = {"until": Time.get_ticks_msec() / 1000.0 + seconds, "total": seconds, "parts": [&"skull"] + ([] if own else [players.name_of(by)]) + [cause(w)]}


func _process(delta: float) -> void:
	if world == null:
		return
	var menu := world.module(&"menu")
	var shows: bool = menu == null or menu.open_page == "" or menu.paused_over_game()      # the pause is a shade over the picture
	_view.visible = shows
	_front.visible = shows
	for key in _timers.keys():
		_timers[key] -= delta
		if _timers[key] <= 0.0:
			_timers.erase(key)
			if key == &"note":
				_clear(_note)
	_hurt.visible = _timers.has(&"hurt")
	_purse.modulate.a = move_toward(_purse.modulate.a, 1.0 if _timers.has(&"purse") else 0.0, delta / 0.35)
	_slots.modulate.a = 1.0 if _timers.has(&"slots") else move_toward(_slots.modulate.a, 0.0, delta / 0.25)
	if _purse.modulate.a > 0.0 and _purse.modulate.a < 1.0:      # it slides down while it comes
		_docks[_purse][1].y = 300.0 - 8.0 * (1.0 - _purse.modulate.a)
		_place(_purse)
	_card.modulate.a = move_toward(_card.modulate.a, 1.0 if _timers.has(&"card") else 0.0, delta / 0.5)
	_title.modulate.a = move_toward(_title.modulate.a, 1.0 if _timers.has(&"title") else 0.0, delta / 0.7)
	if _title.modulate.a > 0.0:
		_grown = move_toward(_grown, 1.0 if _timers.has(&"title") else 0.0, delta / 1.4)
		_title.pivot_offset = _title.size / 2.0
		_title.scale = Vector2.ONE * _zoom * lerpf(1.12, 1.0, smoothstep(0.0, 1.0, _grown))
	for box: HBoxContainer in [_car_keys, _btr_keys]:
		box.modulate.a = move_toward(box.modulate.a, 1.0 if _timers.has(&"keys") else 0.0, delta / 0.6)
	var amount: float = _blood.get_meta("amount", 0.0)
	_blood.visible = amount > 0.004
	if amount > 0.0:
		(_blood.material as ShaderMaterial).set_shader_parameter("amount", amount)
		_blood.set_meta("amount", amount * exp(-3.0 * delta) - 0.01 * delta)
	_hit = maxf(0.0, _hit - delta)
	if _arcs:
		for a in _arcs:
			a[1] -= delta
		_arcs = _arcs.filter(func(a: Array) -> bool: return a[1] > 0.0)
		_dirs.queue_redraw()
	for row in _feed.get_children():
		if row.get_meta("until") < Time.get_ticks_msec():
			_feed.remove_child(row)
			row.queue_free()
	var net := world.module(&"net")
	_alone.visible = net != null and net.alone
	if _alone.visible:
		_alone.text = "net.noServer" if net.unreached else "net.alone"
	_read_weapons()
	var zombies := world.module(&"zombies")
	var here: bool = zombies == null or not zombies.has_method("here") or zombies.here()
	siege.tick(delta, world.player.position, _look_yaw(), here)
	if _dead_from:
		var fight: Variant = zombies.fight() if zombies else null
		var left: float = _dead_from.until - Time.get_ticks_msec() / 1000.0
		if _timers.has(&"title"):
			dead([])              # "They took the place" stands where the line of the death is
		elif left <= 0.0 and fight is Dictionary and fight.get("lives", 1) == 0 and fight.get("st", "idle") in ["prep", "wave"]:
			dead([&"skull", I18n.text("siege.noLives")])      # he waits for the rest between two waves
		else:
			dead(_dead_from.parts, left, _dead_from.total)
	else:
		if net and net.mode == "play" and not net.alive and net.welcome.is_empty():
			dead([&"net"])
		else:
			dead([])
	_show_back()
	_show_marks()
	_step_guide(delta)
	_show_hint()
	_show_window()
	_show_perf()


## The two places where he can come back, while the line of his death shows.
func _show_back() -> void:
	var players := world.module(&"players")
	var sectors := world.module(&"sectors") as Sectors
	var choice: ComeBack = players.get("back") if players else null
	if choice == null or not choice.offers or not _dead.visible or not _dead_from or sectors == null or not sectors.rows.has(choice.front):
		if back.visible:
			back.hide_choice()
		return
	var from := world.player.position
	var own := Vector2(from.x, from.z)
	var front := sectors.rows[choice.front]
	var yard := sectors.row("home")
	var ways: Array[String] = [WorldMap.metres(own.distance_to(yard.at() if yard else Vector2.ZERO)), WorldMap.metres(own.distance_to(front.at()))]
	back.show_choice([I18n.text("back.yard"), front.name], ways, [Binds.action_label(&"left"), Binds.action_label(&"right")], choice.home, players.choice_left() <= 0.0)


## The own player and his gun come from the module weapons.
func _read_weapons() -> void:
	var weapons := world.module(&"weapons")
	var net := world.module(&"net")
	var player := world.player
	var lives: bool = net == null or (net.mode == "play" and net.alive)
	var hp: int = weapons.hp if weapons else 100
	body(("prone" if player.prone or player.swims else "crouch" if player.crouched else "stand") if lives else "", hp, int(weapons.armor) if weapons else 0)
	var audio := world.module(&"audio")
	air(player.air / Player.AIR if player.air < Player.AIR and lives else NAN, audio.submerged if audio else player.under)
	if weapons == null:
		return
	gun({} if _nest.visible else weapons.gun_state())
	var g: Dictionary = weapons.nades_state()
	nades(g.get("counts", []), g.get("k", 0), g.get("flares", -1), g.get("lit", false), g.get("mines", -1), g.get("bottles", -1))
	breath(weapons.breath_state())
	var s: Dictionary = weapons.slots_state()
	if s and _fresh(&"slots", s.time):
		slots(s.list, s.w)


func _show_hint() -> void:
	var now := _want
	_want = []
	var shows := not now.is_empty()
	if not _fresh(&"hint", [now, Binds.action_label(now[0]) if shows and now[0] else ""]):
		return
	_hint.visible = shows
	hint_text = now[2] if shows else ""
	if shows:
		Glyphs.fill(_hint, ([{"key": now[0]}] if now[0] else []) + now[1], 40, 58)


## At a window or a sandbag wall: Space jumps out or climbs over, V rests the gun there and takes it off.
func _show_window() -> void:
	var list := []
	var player := world.player
	var weapons := world.module(&"weapons")
	if player and not player.window.is_empty() and not (weapons and weapons.aiming):
		var gun: String = weapons.sill_gun() if weapons else ""
		var fence: bool = player.window.has("fence")
		var wall: bool = fence or player.window.has("work")
		if player.window.get("jump", false):
			list.append([&"jump", "wall" if wall else "window", "", I18n.text("hud.fence" if fence else "hud.over" if wall else "hud.vault")])
		if player.mounted:
			list.append([&"sill", gun if gun else "rest", "ban", I18n.text("hud.sillOff")])
		elif player.window.get("rest", false) and gun:
			list.append([&"sill", gun, "", I18n.text("hud.sillBipod" if gun == "bipod" else "hud.wallRest" if wall else "hud.sillRest")])
	if not (_hint.visible and _at_person) and _tip.get_child_count() == 0:      # one hint about people in the middle, and advice goes first
		list.append_array(_offers)
	_offers.clear()
	acts(list)


## The hint of a door: `kind` of the door, `open` = its target is open. Kind `switch` = a lamp, `open` = it is on.
func hint_door(kind: String, open: bool) -> void:
	if kind == "switch":
		hint(&"use", [{"icon": "lamp", "cls": "ban" if open else ""}], I18n.text("light.off" if open else "light.on"))
		return
	var pic: String = DOORS.get(kind, "closed" if open else "door")
	hint(&"use", [{"icon": pic}], I18n.text("door.close" if open else "door.open", {"what": I18n.text("door.%s" % DOOR_TEXTS.get(kind, "door"))}))


func _show_perf() -> void:
	_perf.visible = Options.opts.perf
	var menu := world.module(&"menu")
	if not _perf.visible or menu == null:
		return
	var net := world.module(&"net")
	var ping: float = net.ping if net else -1.0
	var env := world.module(&"environment")
	var scale: float = env.picture_scale() if env else 1.0
	if _fresh(&"perf", [menu.fps, roundi(ping), scale]):
		_perf.text = "FPS %d · PING %s · 3D %d%%" % [menu.fps, "—" if ping < 0.0 else I18n.text("perf.ms", {"n": roundi(ping)}), roundi(scale * 100.0)]
