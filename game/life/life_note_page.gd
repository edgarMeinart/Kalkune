class_name LifeNotePage
extends CanvasLayer
## The sheet of a note before the eyes: the player can walk on, and it goes when he leaves the place or uses the key again. The list of what he
## found is on his computer only.

const KEY := "kalkune.notes"
const AWAY := 2.6                  ## m
const PAPER := Color("e9dfc4")
const INK := Color("27304a")
const WIDE := 560.0

static var _photos: Dictionary[String, Texture2D] = {}

var _world: World
var _sheet: PanelContainer
var _at := Vector3.ZERO
var _opened := 0


func _init(world: World) -> void:
	_world = world
	name = "Note"
	layer = 12
	visible = false


static func found() -> Dictionary:
	return Prefs.table(KEY)


static func total() -> int:
	return (load("res://life/places.json") as JSON).data.list.filter(func(r: Dictionary) -> bool: return r.k == "note").size()


func show_note(row: Dictionary) -> void:
	hide_note()
	var list := found()
	list[row.text] = 1
	Prefs.put(KEY, JSON.stringify(list))
	_at = _world.player.global_position
	_opened = Time.get_ticks_msec()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	if row.has("photo"):
		var picture := TextureRect.new()
		picture.texture = load("res://life/art/%s.webp" % row.photo)
		picture.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size = Vector2(WIDE, WIDE * 0.67)
		box.add_child(picture)
	box.add_child(PeopleUi.bold(PeopleUi.lines(I18n.text("life.%s.title" % row.text), 30, WIDE, INK)))
	box.add_child(PeopleUi.lines(I18n.text("life.%s" % row.text), 25, WIDE, INK))
	var foot := PeopleUi.label(I18n.text("life.found", {"n": list.size(), "all": total()}), 19, 600, Color(INK, 0.6))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(foot)
	var style := PeopleUi.plate(PAPER, Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(34, 28, 34, 22))
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 14
	_sheet = PeopleUi.panel(style, box)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sheet)
	_sheet.rotation = deg_to_rad(-0.8)
	visible = true
	_fit()
	var hud := _world.module(&"hud")
	if hud:
		hud.say("%s. %s" % [I18n.text("life.%s.title" % row.text), I18n.text("life.%s" % row.text)])


func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	var k := minf(view.y / 1080.0, view.x / 1100.0)
	_sheet.scale = Vector2.ONE * k
	_sheet.reset_size()
	_sheet.position = Vector2(view.x * 0.5 + 60.0 * k, (view.y - _sheet.size.y * k) / 2.0)
	if _sheet.position.x + _sheet.size.x * k > view.x - 10.0:
		_sheet.position.x = (view.x - _sheet.size.x * k) / 2.0


func hide_note() -> void:
	visible = false
	if _sheet:
		_sheet.queue_free()
		_sheet = null


func usable() -> Dictionary:
	return {"dist": 0.0, "rank": UseKey.CHARGE, "parts": [{"icon": "closed"}], "text": I18n.text("life.close"), "use": hide_note}


func _process(_delta: float) -> void:
	if not visible:
		return
	_fit()
	var net := _world.module(&"net")
	if _world.player.global_position.distance_to(_at) > AWAY or net and net.mode == "play" and not net.alive:
		hide_note()
