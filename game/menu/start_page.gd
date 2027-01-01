class_name StartPage
extends Control
## The front of the war for the sectors as a picture of an old console: the list at the left, the card of the player at the right (his look, name and
## code word), the languages over it. In the pause the list stands alone over the picture of the game.

signal play(name: String, code: String)
signal spectate
signal pressed(what: String)      ## resume, kit, siege, restore, page:<id>, sign_out, page:settings:profile, quit
signal look_changed
signal language_chosen

const LEFT := 130.0
const EDGE := 80.0                ## from the card and the languages to the right edge
const CARD := Vector2(560, 880)
const LOOKS := 13                 ## art/look_<n>.webp, the first ones of chars_meta.json
const NAME_X := 60.0
const NIGHT := Color("0b1210")
const REFUSED := 0.4              ## s
const STATS: Array[String] = ["kills", "heads", "deaths", "waves", "sieges", "freed", "quests", "best"]

var name_input: LineEdit
var code_input: LineEdit
var looks: Array = []             ## the Russian names of chars_meta.json
var look := 0:
	set(value):
		look = posmod(value, LOOKS)
		_face.texture = load("res://menu/art/look_%d.webp" % look)
		_look_name.text = I18n.named(looks[look]) if look < looks.size() else ""

var _scene := Control.new()
var _back := FrontPicture.new()
var _shade := TextureRect.new()
var _title := Control.new()
var _fields := Panel.new()
var _face := TextureRect.new()
var _look_name: Label
var _bar: ColorRect
var _front: Label                 ## who plays and how the war is
var _numbers := {}                ## {players, free, sectors} of the server, {} = it did not tell them
var _name_box := Control.new()
var _code_box: Control
var _alone: Label                 ## in place of the name and the code word
var _eye: Button
var _about: Label
var _problem: Label
var _signed: VBoxContainer
var _signed_name: Label
var _job := Button.new()          ## the line of the record book (#311)
var _list := Lines.new()
var _langs := Lines.new()          ## the first page of a new player
var _switch := HBoxContainer.new()  ## the languages of the menu
var _join := Lines.new()
var _net_status: Label
var _status: Label
var _buttons: Dictionary[String, WordButton] = {}
var _paused_only: Array[Control] = []
var _part := 0.0                  ## of the load
var _refused := 0.0               ## s: the plate of the name still shakes


## `page` = the game runs in a page of a browser: the tab ends it, so the list has no line for that.
func _init(page := OS.has_feature("web")) -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	_scene.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_scene)
	_scene.add_child(_back)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.55])
	gradient.colors = PackedColorArray([Color(NIGHT, 0.82), Color(NIGHT, 0.6), Color(NIGHT, 0.0)])
	var shade := GradientTexture2D.new()
	shade.gradient = gradient
	shade.width = 256
	shade.height = 4
	_shade.texture = shade
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = MOUSE_FILTER_IGNORE
	_scene.add_child(_shade)
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_scene, _title, LEFT, 80)
	for row: Array in [["menu.title", 48, 150, Stage.TEXT], ["menu.place", 96, 222, Stage.TEXT], ["menu.goal", 24, 380, Glyphs.BRASS]]:
		var n := Stage.word(_title, row[0], row[1], 0, row[2], 0, 600, row[3])
		n.add_theme_font_override("font", Glyphs.pixel_font())
	_front = Glyphs.label("", 28, 600, Glyphs.PAINT)
	_front.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Stage.put(_title, _front, 0, 408, 700, 32)
	Stage.rect(_title, Color(Glyphs.PAINT, 0.18), 0, 446, 700, 6)
	_bar = Stage.rect(_title, Glyphs.BRASS, 0, 446, 0, 6)
	_build_card()
	_build_list()
	if not page:
		_add("quit", "menu.quit", false, _list)
	_build_languages()


func _build_card() -> void:
	_fields.add_theme_stylebox_override("panel", Stage.flat(Color(NIGHT, 0.78), Color(Glyphs.BRASS, 0.35), 2, 6))
	Stage.put(_scene, _fields, 0, 0, CARD.x, CARD.y)
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_face.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_fields, _face, 100, 32, 360, 360)
	_look_name = Glyphs.label("", 34, 600, Glyphs.PAINT)
	_look_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_look_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Stage.put(_fields, _look_name, 20, 400, 520, 44)
	for side: int in [-1, 1]:
		var b := Stage.icon_button("nav.prev" if side < 0 else "nav.next", 60)
		b.tooltip_text = "menu.lookPrev" if side < 0 else "menu.lookNext"
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			var pad := StyleBoxEmpty.new()
			pad.set_content_margin_all(8)
			b.add_theme_stylebox_override(state, pad)
		Stage.put(_fields, b, 14 if side < 0 else 472, 161, 74, 102)
		b.pressed.connect(func() -> void:
			look += side
			look_changed.emit())
	_name_box.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_fields, _name_box, NAME_X, 458, 440, 100)
	Stage.put(_name_box, Stage.plate(440, 100, true), 0, 0, 440, 100)
	name_input = Stage.field("menu.name", 54, 16)
	Stage.put(_name_box, name_input, 0, 0, 440, 100)
	_code_box = Control.new()
	_code_box.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_fields, _code_box, NAME_X, 578, 440, 80)
	Stage.put(_code_box, Stage.plate(440, 80, false), 0, 0, 440, 80)
	code_input = Stage.field("profile.code", 40, 64)
	code_input.secret = true
	code_input.secret_character = "•"
	for state: String in ["normal", "read_only", "focus"]:      # the letters stay beside the eye, the frame goes round the plate
		var box := code_input.get_theme_stylebox(state).duplicate() as StyleBox
		box.content_margin_left = 68
		box.content_margin_right = 68
		code_input.add_theme_stylebox_override(state, box)
	Stage.put(_code_box, code_input, 0, 0, 440, 80)
	_eye = Stage.icon_button("eye", 44)
	_eye.tooltip_text = "profile.show"
	_eye.modulate.a = 0.55
	Stage.put(_code_box, _eye, 382, 18, 44, 44)
	_eye.pressed.connect(func() -> void:
		show_code(code_input.secret)
		code_input.grab_focus())
	_problem = _note(34, Color("ffb08f"))
	_about = _note(28, Color("ecd9ae"))
	_about.text = "profile.about"
	_alone = _note(40, Color("ecd9ae"))
	_alone.text = "net.alone"
	_alone.position.y = 480
	_alone.visible = false
	_signed = VBoxContainer.new()
	_signed.add_theme_constant_override("separation", 14)
	Stage.put(_fields, _signed, 30, 590, 500)
	_signed_name = Glyphs.label("", 34, 600, Color("ecd9ae"))
	_signed_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_signed_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_signed_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_signed_name.custom_minimum_size.x = 500
	_signed.add_child(_signed_name)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	_signed.add_child(row)
	for what: Array in [["profile.title", "page:settings:profile"], ["profile.signOut", "sign_out"]]:
		var b := WordButton.make(what[0], 34, Color("ecd9ae")).as_line()
		b.pressed.connect(pressed.emit.bind(what[1]))
		row.add_child(b)
	_signed.visible = false
	_job.flat = true
	_job.tooltip_text = "job.open"
	_job.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed"]:
		_job.add_theme_stylebox_override(state, Stage.flat(Color(NIGHT, 0.6), Color(Glyphs.BRASS, 1.0 if state == "hover" else 0.55), 3, 4))
	_job.add_theme_stylebox_override("focus", Stage.focus_box())
	_job.flat = false
	_job.pressed.connect(pressed.emit.bind("page:book"))
	Stage.put(_fields, _job, NAME_X, 742, 440, 110)
	show_job()
	name_input.text_submitted.connect(func(_t: String) -> void: _submit())
	code_input.text_submitted.connect(func(_t: String) -> void: _submit())


## The profession of his last stamp, on the line that opens the book.
func show_job() -> void:
	for n in _job.get_children():
		_job.remove_child(n)
		n.queue_free()
	var now := JobBook.chosen()
	var pic := Glyphs.icon(JobBook.icon(now[0]) if now else "stamp", 80, "" if now else "dim")
	_job.add_child(pic)
	pic.position = Vector2(16, 15)
	var book := Glyphs.icon("book", 64)
	_job.add_child(book)
	book.position = Vector2(360, 23)
	var title := Glyphs.label("job.%s" % now[0] if now else "job.free", 32, 800, Glyphs.CREAM)
	_job.add_child(title)
	title.position = Vector2(112, 14)
	var below := Glyphs.label("job.%s" % now[1] if now else "job.page", 28, 600, Glyphs.BRASS)
	_job.add_child(below)
	below.position = Vector2(112, 54)


## The languages by their own names, without flags: a player who took the wrong one finds his here in each language.
func _build_languages() -> void:
	_switch.alignment = BoxContainer.ALIGNMENT_END
	_switch.add_theme_constant_override("separation", 36)
	_scene.add_child(_switch)
	for l: Array in I18n.LANGS:
		var b := WordButton.make(l[1], 24, Stage.TEXT).as_line().as_pixel()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.set_meta("language", l[0])
		b.chosen = l[0] == I18n.language
		b.pressed.connect(_choose_language.bind(l[0]))
		_switch.add_child(b)
	Stage.put(self, _langs, LEFT, 560)
	_langs.visible = false


func _choose_language(l: String) -> void:
	I18n.choose(l)
	language_chosen.emit()


func _note(px: int, color: Color) -> Label:
	var n := Glyphs.label("", px, 600, color, true)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Stage.put(_fields, n, 30, 666, 500, 72)
	return n


func _build_list() -> void:
	Stage.put(self, _list, LEFT, 556, 700)
	_net_status = _line(Color("ffb08f"))
	_status = _line(Glyphs.PAINT)
	_add("resume", "menu.resume", true, _list)
	_list.add_child(_join)
	_add("play", "menu.play", true, _join).pressed.connect(_submit)
	_add("spectate", "menu.spectate", false, _join).pressed.connect(spectate.emit)
	_add("kit", "menu.kit", false, _list)
	_add("page:controls", "menu.controls", false, _list)
	_add("page:guide", "menu.guide", false, _list)
	_add("page:book", "job.page", false, _list)
	_add("page:wars", "menu.wars", false, _list)
	_add("page:settings", "menu.settings", false, _list)
	_add("page:credits", "menu.credits", false, _list)
	_add("page:envpage", "menu.env", false, _list)
	_add("siege", "siege.start", false, _list)
	_add("restore", "menu.restore", false, _list)
	_paused_only = [_buttons["kit"], _buttons["page:book"], _buttons["page:envpage"]]


func _line(color: Color) -> Label:
	var n := Glyphs.label("", 35, 600, color)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.custom_minimum_size.x = 700
	n.visible = false
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_list.add_child(n)
	return n


func _add(id: String, key: String, first: bool, box: Container) -> WordButton:
	var b := WordButton.make(key, 64 if first else 32, Stage.TEXT if first else Glyphs.PAINT, 800 if first else 600).as_list().as_pixel()
	_buttons[id] = b
	box.add_child(b)
	if id not in ["play", "spectate"]:
		b.pressed.connect(pressed.emit.bind(id))
	return b


## The names of the looks and the one that he had the last time.
func dress(names: Array, chosen: int) -> void:
	looks = names
	look = chosen if chosen < LOOKS else 0


## The list and the card stay in the window, the picture covers it. In a pause there is no picture: only the list counts.
func fit(view: Vector2, paused: bool) -> void:
	var k := minf(view.x / 840.0, view.y / 1080.0) if paused else minf(view.x / 1920.0, view.y / 1080.0)
	scale = Vector2(k, k)
	var room := view / k              # the window in the px of the stage: never less than 1920 × 1080 on the first page
	_scene.visible = not paused
	for n: Control in [_back, _shade]:
		n.size = room
	var top := (room.y - 1080.0) / 2.0
	_title.position.y = 80 + top
	_fields.position = Vector2(room.x - EDGE - CARD.x, 140 + top)
	_switch.size = _switch.get_combined_minimum_size()
	_switch.position = Vector2(room.x - EDGE - _switch.size.x, 48 + top)
	_langs.position.y = 560 + top
	_list.position = Vector2(LEFT, 270 if paused else 556 + top)
	for id: String in _buttons:
		var b := _buttons[id]
		b.set_meta("line", 96 if b.heavy else 60 if paused else 52)
	for n in _paused_only:
		n.visible = paused
	if not paused:
		_buttons["siege"].visible = false
		_buttons["restore"].visible = false


## The buttons of this moment of the game.
func show_buttons(resume: String, joinable: bool, kit: bool, siege: String, restore: bool) -> void:
	_buttons["resume"].visible = resume != ""
	if resume:
		_buttons["resume"].text = resume
	_join.visible = joinable
	for n: LineEdit in [name_input, code_input]:
		n.editable = joinable and not (n == name_input and _signed.visible)
		n.focus_mode = FOCUS_ALL if n.editable else FOCUS_NONE
	_buttons["kit"].disabled = not kit
	_buttons["siege"].visible = siege != ""
	_buttons["siege"].text = "siege.stop" if siege == "stop" else "siege.start"
	_buttons["restore"].visible = restore


## A message over the list: `net` = red, of the connection.
func say(key: String, params: Dictionary = {}, net := false) -> void:
	var n := _net_status if net else _status
	n.text = I18n.text(key, params) if key else ""
	n.visible = key != ""
	n.set_meta("said", [key, params])


## The numbers of the server ("ok players=3 spectators=0 free=10 sectors=29"). An older server does not know the sectors: then no line.
func tell_front(text: String) -> void:
	_numbers = {}
	for word in text.split(" ", false):
		if word.get_slice("=", 1).is_valid_int():
			_numbers[word.get_slice("=", 0)] = int(word.get_slice("=", 1))
	_write_front()


func _write_front() -> void:
	if not _numbers.has_all(["players", "free", "sectors"]) or _numbers.sectors <= 0:
		_front.text = ""
		return
	var who := I18n.plural("front.players", _numbers.players) if _numbers.players > 0 else I18n.text("front.nobody")
	_front.text = "%s, %s" % [who, I18n.plural("front.free", _numbers.free, {"m": _numbers.sectors})]


func progress(part: float) -> void:
	_bar.custom_minimum_size.x = 0
	_part = clampf(part, 0.0, 1.0)


func _process(delta: float) -> void:
	_bar.size.x = lerpf(_bar.size.x, 700.0 * _part, 1.0 - exp(-15.0 * delta))
	if _refused > 0.0:
		_refused = maxf(0.0, _refused - delta)
		_name_box.position.x = NAME_X + 14.0 * _refused / REFUSED * sin(_refused * 45.0)


func show_code(on: bool) -> void:
	code_input.secret = not on
	_eye.modulate.a = 1.0 if on else 0.55


## The profile on the card: `profile` of the module net, or null. `alone` = no server can check a name or a code word.
func show_profile(profile: Object, alone := false) -> void:
	_alone.visible = alone
	_name_box.visible = not alone
	if alone:
		_code_box.visible = false
		_signed.visible = false
		_problem.visible = false
		_about.visible = false
		return
	var on: bool = profile != null and profile.on
	var problem: String = profile.problem if profile else ""
	if on:
		name_input.text = profile.name
	name_input.editable = not on
	name_input.focus_mode = FOCUS_NONE if on else FOCUS_ALL      # after a sign-out he can type another name at once
	_code_box.visible = not on
	_signed.visible = on
	_signed_name.text = I18n.text("profile.signedIn", {"name": name_input.text}) if on else ""
	complain("profile.%s" % problem if problem else "")
	_about.visible = not on and problem == ""


## Play without a name: the plate shakes, and the line over Play says why.
func refuse_name() -> void:
	say("menu.noName", {}, true)
	_refused = REFUSED
	name_input.grab_focus()


func complain(key: String) -> void:
	_problem.text = key
	_problem.visible = key != ""
	_about.visible = key == "" and not _signed.visible and not _alone.visible


func _submit() -> void:
	play.emit(name_input.text.strip_edges(), code_input.text)


## The first page of a new player: only the languages.
func ask_language(done: Callable) -> void:
	_fields.visible = false
	_list.visible = false
	_switch.visible = false
	_langs.visible = true
	for l: Array in I18n.LANGS:
		var b := WordButton.make(l[1], 56, Stage.TEXT, 800).as_list().as_pixel()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.set_meta("line", 92 * 1.16)
		b.pressed.connect(func() -> void:
			_choose_language(l[0])
			_fields.visible = true
			_list.visible = true
			_langs.visible = false
			_switch.visible = true
			for n in _langs.get_children():
				n.queue_free()
			done.call())
		_langs.add_child(b)
		if l[0] == I18n.language:
			b.grab_focus.call_deferred()


func first() -> Control:
	for id: String in ["resume", "play"]:
		if _buttons[id].is_visible_in_tree():
			return name_input if id == "play" and name_input.text == "" and _name_box.visible else _buttons[id]
	return _buttons["page:controls"]


func button(id: String) -> WordButton:
	return _buttons[id]


func has_button(id: String) -> bool:
	return _buttons.has(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _status:
		for n: Label in [_status, _net_status]:
			var said: Array = n.get_meta("said", ["", {}])
			n.text = I18n.text(said[0], said[1]) if said[0] else ""
		look = look
		_write_front()
		for b: WordButton in _switch.get_children():
			b.chosen = b.get_meta("language") == I18n.language
		if _signed.visible:
			_signed_name.text = I18n.text("profile.signedIn", {"name": name_input.text})
