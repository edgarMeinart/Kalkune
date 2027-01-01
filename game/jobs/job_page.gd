class_name JobPage
extends Control
## The employment record book (#311): a page of the menu. A tab for each profession; to choose one is to put the stamp. Each sector that the player helped to hold has its own small
## stamp: the only progress, and it gives no stronger numbers.

signal stamped                     ## a new choice; `JobBook.chosen` has it

const INK := Color("3a2a1e")
const RUST := Color("7c2f2a")
const VIOLET := Color("4a4590")
const CARD := Color("f8e4ae")
const SECTORS := 29
const FALL := 1.0                  ## s: the stamp comes down

var job := "walker"
var spec := "signalman"
var stamps := 0                    ## bits of the server
var running := false               ## a game runs: the server must allow another job

var _sheet := Control.new()
var _tabs: Dictionary[String, Button] = {}
var _stamp: Button
var _falls := 0.0
var _pict: TextureRect


func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	Stage.rect(self, Color("17110f"), -3000, -3000, 8000, 8000)
	var book := Stage.picture(load("res://jobs/art/book.webp"))
	book.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	Stage.put(self, book, 0, 0, 1920, 1080)
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(self, _sheet, 0, 0, 1920, 1080)
	var i := 0
	for id: String in JobBook.ids():
		var b := Button.new()
		b.toggle_mode = true
		b.tooltip_text = "job.%s" % id
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(state, Stage.flat(Color("efe7da") if "pressed" in state else Color("d9c08a") if state == "hover" else Color("cbb07a"), Color("8a6c3c"), 3) if state != "focus" else Stage.focus_box())
		var pic := Glyphs.icon(JobBook.icon(id), 76)
		b.add_child(pic)
		pic.position = Vector2(36, 7)
		b.pressed.connect(open_job.bind(id))
		Stage.put(self, b, 1672, 174 + i * 109, 148, 90)
		_tabs[id] = b
		i += 1
	var back := Stage.back()
	back.name = "Back"
	Stage.put(self, back, 40, 960, 72, 72)


## `bits` = the stamps, `plays` = a game runs.
func open(bits: int, plays: bool) -> void:
	stamps = bits
	running = plays
	var now := JobBook.chosen()
	if now:
		job = now[0]
		spec = now[1]
	render()


func open_job(id: String) -> void:
	if id != job:
		job = id
		var now := JobBook.chosen()
		spec = now[1] if now and now[0] == id else str(JobBook.row(id).specs[0])
	render()
	_tabs[id].grab_focus()


func _turn(by: int) -> void:
	var all := JobBook.ids()
	open_job(all[posmod(all.find(job) + by, all.size())])


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).physical_keycode:
		KEY_Q, KEY_PAGEUP: _turn(-1)
		KEY_E, KEY_PAGEDOWN: _turn(1)
		_: return
	get_viewport().set_input_as_handled()


func is_stamped() -> bool:
	return JobBook.chosen() == [job, spec]


func stamp() -> void:
	if is_stamped():
		return
	JobBook.choose(job, spec)
	_falls = FALL
	stamped.emit()
	render()
	if is_visible_in_tree():
		_tabs[job].grab_focus()


func render() -> void:
	PeopleUi.empty(_sheet)
	for id in _tabs:
		_tabs[id].set_pressed_no_signal(id == job)
	_left()
	_right()


func _head(key: String, x: float, y: float, px := 24, color := RUST, params := {}) -> Label:
	var n := PeopleUi.label(I18n.text(key, params), px, 600, color)
	n.add_theme_font_override("font", Glyphs.pixel_font())
	Stage.put(_sheet, n, x, y)
	return n


func _lines(text: String, px: int, x: float, y: float, wide: float, color := INK, bold := false) -> Label:
	var n := PeopleUi.lines(text, px, wide, color)
	if bold:
		PeopleUi.bold(n)
	Stage.put(_sheet, n, x, y, wide)
	return n


func _icon(title: String, side: float, x: float, y: float) -> void:
	Stage.put(_sheet, Glyphs.icon(title, side), x, y, side, side)


## What everybody can do, and he does in another way.
const TWISTS: Dictionary[String, String] = {"walker": "tin", "electrician": "torch_red", "poacher": "shovel_wrapped", "feldsher": "dressing"}


func _left() -> void:
	var photo := Control.new()
	photo.mouse_filter = MOUSE_FILTER_IGNORE
	Stage.put(_sheet, photo, 288, 116, 276, 364)
	photo.rotation = -0.02
	Stage.rect(photo, Color(0, 0, 0, 0.25), 6, 8, 276, 364)
	Stage.rect(photo, Color("efe4c6"), 0, 0, 276, 364)
	Stage.put(photo, Stage.picture(load("res://jobs/art/%s.webp" % job)), 10, 10, 256, 342)
	var words := Array(I18n.text("job.%s" % job).split(" "))
	var font := Glyphs.pixel_font()
	var px := 32
	while px > 20 and words.any(func(w: String) -> bool: return font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 340.0):
		px -= 2
	var title := _head("job.%s" % job, 590, 122, px)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_constant_override("line_spacing", 12)
	title.custom_minimum_size.x = 350
	title.size.x = 350
	_lines(I18n.text("job.says.%s" % job), 29, 590, 232, 330, INK, true)
	_icon(JobBook.icon(job), 84, 590, 396)
	var owns := _head("job.owns.%s" % job, 690, 408, 24, VIOLET)
	owns.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	owns.custom_minimum_size.x = 240
	owns.size.x = 240
	_head("job.knack", 288, 524)
	_lines(I18n.text("job.knack.%s" % job), 30, 288, 560, 620)
	_head("job.twist", 288, 638)
	_icon(TWISTS[job], 72, 288, 676)
	_lines(I18n.text("job.twist.%s" % job), 27, 376, 678, 530)
	_head("job.stamps", 288, 776, 24, RUST, {"n": JobBook.stamps(stamps)})
	for i in SECTORS:
		var at := Vector2(312 + (i % 15) * 42, 838 + (i / 15) * 44)
		if stamps >> i & 1:
			_icon("stamp", 40, at.x - 20, at.y - 20)
			_sheet.get_child(-1).modulate = Color("b9b4ff")
		else:
			var ring := Control.new()
			ring.mouse_filter = MOUSE_FILTER_IGNORE
			ring.draw.connect(func() -> void:
				for k in 9:
					ring.draw_arc(Vector2.ZERO, 16.0, k * TAU / 9.0, (k + 0.6) * TAU / 9.0, 4, Color(INK, 0.45), 2.0))
			Stage.put(_sheet, ring, at.x, at.y)


func _right() -> void:
	_head("job.tool", 1008, 122)
	var row := JobBook.row(job)
	_icon(JobBook.tool_icon(row.tool), 128, 1012, 158)
	_lines(I18n.text("job.tool.%s" % job), 34, 1164, 160, 440, INK, true)
	_lines(I18n.text("job.tells.%s" % job), 27, 1164, 202, 450)
	_lines(I18n.text("job.numbers.%s" % job), 29, 1164, 322, 450, VIOLET, true)
	_head("job.spec", 1008, 378)
	var i := 0
	for id: String in row.specs:
		_spec(id, 416 + i * 130)
		i += 1
	_head("job.with", 1008, 690)
	i = 0
	for other: String in JobBook.ids():
		if I18n.has("job.with.%s.%s" % [job, other]):
			_icon(JobBook.icon(other), 56, 1008, 722 + i * 66)
			_lines(I18n.text("job.with.%s.%s" % [job, other]), 25, 1080, 724 + i * 66, 420)
			i += 1
	_stamp_button()
	if is_stamped():
		_mark()


func _spec(id: String, y: float) -> void:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = id == spec
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.tooltip_text = "job.%s" % id
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var on := "pressed" in state
		b.add_theme_stylebox_override(state, Stage.flat(CARD if on else Color(CARD, 0.35 if state == "hover" else 0.0), RUST if on else Color("a98d68"), 4 if on else 3))
	b.add_theme_stylebox_override("focus", Stage.focus_box())
	b.pressed.connect(func() -> void:
		spec = id
		render()
		for n in _sheet.get_children():
			if n is Button and n.tooltip_text == "job.%s" % id:
				n.grab_focus())
	Stage.put(_sheet, b, 1006, y, 628, 120)
	var pic := Glyphs.icon(JobBook.spec_icon(id), 80)
	b.add_child(pic)
	pic.position = Vector2(16, 20)
	var title := PeopleUi.bold(PeopleUi.label(I18n.text("job.%s" % id), 31, 800, INK))
	b.add_child(title)
	title.position = Vector2(108, 10)
	var text := PeopleUi.lines(I18n.text("job.about.%s" % id), 26, 505, INK)
	b.add_child(text)
	text.position = Vector2(108, 48)


func _stamp_button() -> void:
	_stamp = WordButton.make("", 34, Stage.TEXT, 800)
	_stamp.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_stamp.name = "Stamp"
	_stamp.text = I18n.text("job.stamp")
	_stamp.icon = Glyphs.texture("move.stamp")
	_stamp.add_theme_constant_override("icon_max_width", 56)
	_stamp.add_theme_constant_override("h_separation", 14)
	_stamp.disabled = is_stamped()
	_stamp.pressed.connect(stamp)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", PeopleUi.plate(Color(StartPage.NIGHT, 0.85), Color.TRANSPARENT, SIDE_LEFT, 0, Vector4(22, 4, 26, 4)))
	box.add_child(_stamp)
	Stage.put(_sheet, box, 1170, 1002)
	var keys := HBoxContainer.new()
	keys.mouse_filter = MOUSE_FILTER_IGNORE
	keys.add_theme_constant_override("separation", 12)
	for part: Control in [Glyphs.keycap("Q", 26), Glyphs.keycap("E", 26), PeopleUi.label(I18n.text("job.pages"), 28), Glyphs.keycap("Esc", 26), PeopleUi.label(I18n.text("menu.back"), 28)]:
		keys.add_child(part)
	Stage.put(_sheet, keys, 560, 1014)
	if running and not is_stamped():
		_lines(I18n.text("job.later"), 24, 1010, 872, 480, RUST)


## The stamp of the chosen profession on the paper.
func _mark() -> void:
	var box := Control.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.rotation = -0.14
	box.modulate = Color(VIOLET, 0.85) if _falls <= 0.0 else Color(VIOLET, 0.0)
	box.name = "Mark"
	var font := Glyphs.pixel_font()
	var word := I18n.text("job.%s" % spec).to_upper()
	var wide := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 40.0
	box.draw.connect(func() -> void:
		box.draw_rect(Rect2(0, 0, wide, 62), Color.WHITE, false, 5.0)
		box.draw_rect(Rect2(9, 9, wide - 18, 44), Color.WHITE, false, 2.0)
		box.draw_string(font, Vector2(20, 43), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE))
	Stage.put(_sheet, box, 1620 - wide, 872)
	if _falls > 0.0:
		_pict = Stage.picture(Glyphs.texture("move.stamp", 0))
		_pict.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		Stage.put(_sheet, _pict, 1620 - wide / 2.0 - 130, 680, 260, 260)


func _process(delta: float) -> void:
	if _falls <= 0.0 or not is_instance_valid(_pict):
		return
	_falls = maxf(0.0, _falls - delta)
	var k := 1.0 - _falls / FALL
	_pict.texture = Glyphs.texture("move.stamp", mini(5, int(k * 6.0)))
	_pict.modulate.a = 1.0 - smoothstep(0.75, 1.0, k)
	var mark: Control = _sheet.get_node_or_null("Mark")
	if mark:
		mark.modulate.a = 0.85 if k > 0.4 else 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_visible_in_tree():
		render()
