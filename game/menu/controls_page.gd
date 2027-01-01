class_name ControlsPage
extends Control
## The keys: a keyboard and a mouse with what each key does here, the chosen key below them, the combinations.

const MOVE := {"KeyW": ["up", "up"], "KeyS": ["down", "down"], "KeyA": ["left", "left"], "KeyD": ["right", "right"]}
const COMMON := {"KeyM": ["map", "map"], "KeyP": ["sun", "env"], "KeyK": ["eye", "hintsOff"]}
const CROUCH := ["crouch", "crouch", "crouchToggle"]
## The slots of each tab: [pictogram or gun number, text `keys.<name>`, the option `press in place of hold`].
const TABS: Array[Array] = [["foot", "stand", "keys.foot"], ["car", "car", "keys.car"], ["btr", "btr", "keys.btr"], ["c4", "c4", "keys.c4"], ["water", "water", "keys.water"]]
const FOOT := {
	"ShiftLeft": ["run", "run"], "Space": ["jump", "jump"], "KeyC": CROUCH, "ControlLeft": CROUCH, "KeyZ": ["prone", "prone"],
	"KeyE": ["door", "use"], "KeyV": ["bipod", "sill"], "KeyQ": ["peekL", "peekL"], "KeyX": ["peekR", "peekR"], "KeyR": ["reload", "reload"], "KeyB": ["mode", "mode"],
	"KeyN": ["torch", "torch"], "KeyI": ["bag", "kit"], "KeyG": ["gr0", "nade"], "KeyH": ["gr2", "nadeNext"], "KeyL": ["flare", "flare"], "KeyY": ["wall", "build"], "KeyU": ["people", "squad"], "KeyJ": ["claymore", "mine"], "Tab": ["tag", "tag"], "Digit7": ["book", "tool"], "KeyO": ["eye", "glass", "aimToggle"],
}
const GUN_KEYS: Array[String] = ["main1", "main2", "pistol", "rpg", "c4", "blade"]
const EMPTY: Array[int] = [1, 2, 0, 3, 4]      ## the pale picture of a key without its gun; the key of the blade then has none
const CAR := {
	"KeyW": ["gas", "gas"], "KeyS": ["brake", "reverse"], "KeyA": ["wheel", "steerL"], "KeyD": ["wheel", "steerR"], "Space": ["brake", "brake"],
	"ShiftLeft": ["park", "park"], "KeyE": ["exit", "exit"], "KeyV": ["cam", "cam"], "KeyQ": ["lean", "lean"], "KeyL": ["beam", "beam"], "KeyH": ["horn", "horn"], "KeyR": ["reload", "reload"],
}
const BTR := {
	"KeyW": ["gas", "btrGas"], "KeyS": ["brake", "reverse"], "KeyA": ["wheel", "steerL"], "KeyD": ["wheel", "steerR"], "Space": ["brake", "brake"],
	"ShiftLeft": ["park", "park"], "KeyE": ["exit", "exit"], "KeyV": ["cam", "btrCam"], "KeyQ": ["port", "btrAim"], "KeyL": ["beam", "beam"], "KeyH": ["horn", "horn"],
	"KeyX": ["kpvt", "btrGun"], "KeyR": ["reload", "btrBelt"], "Digit1": ["wheel", "btrDriver"], "Digit2": ["eye", "btrCommander"], "Digit3": ["aim", "btrGunner"], "Digit4": ["people", "btrTroops"], "Digit5": ["people", "btrTroops"],
}
const CHARGE := {"Digit5": ["c4", "charge"], "KeyT": ["timer", "timer"], "KeyF": ["radio", "radio"], "KeyE": ["check", "defuse"]}
const WATER := {"Space": ["up", "surface"], "KeyC": ["down", "dive"], "ControlLeft": ["down", "dive"], "ShiftLeft": ["run", "swim"]}
const MOUSE: Array[Array] = [["fire", "fire"], ["aim", "aim", "aimToggle"], ["bag", "wheel"]]
const ROWS: Array[Array] = [
	[["Escape"], ["Digit1"], ["Digit2"], ["Digit3"], ["Digit4"], ["Digit5"], ["Digit6"], ["Digit7"], ["Digit8"], ["Digit9"], ["Digit0"], ["Minus"], ["Equal"]],
	[["Tab", 1.5], ["KeyQ"], ["KeyW"], ["KeyE"], ["KeyR"], ["KeyT"], ["KeyY"], ["KeyU"], ["KeyI"], ["KeyO"], ["KeyP"], ["BracketLeft"], ["BracketRight"]],
	[["CapsLock", 1.75], ["KeyA"], ["KeyS"], ["KeyD"], ["KeyF"], ["KeyG"], ["KeyH"], ["KeyJ"], ["KeyK"], ["KeyL"], ["Semicolon"], ["Quote"]],
	[["ShiftLeft", 2.25], ["KeyZ"], ["KeyX"], ["KeyC"], ["KeyV"], ["KeyB"], ["KeyN"], ["KeyM"], ["Comma"], ["Period"], ["Slash"]],
	[["ControlLeft", 1.5], [""], ["AltLeft", 1.25], ["Space", 5.4], ["AltRight", 1.25], ["ControlRight", 1.5]],
]
const KEY := 86.0
const GAP := 8.0
## The steps of the combinations: `K:slot` the key of a slot, `H:slot` a held key, m0 m1 m2 the mouse (h = held), + and > between them, else a pictogram.
const COMBOS := {
	"foot": [["hm2 + H:ShiftLeft", "breath"], ["hm1 > right > m1", "wheel"], ["K:KeyZ > bipod", "bipod"], ["eye + K:KeyV > m0", "sill"], ["eye + K:Space", "vault"],
		["H:ShiftLeft + H:KeyW", "run"], ["ladder + H:KeyW", "ladder"], ["H:KeyQ + hm2 + m0", "corner"], ["H:KeyG + hm2", "lob"], ["K:KeyL > H:KeyL", "flare"], ["shop + K:KeyE", "buy"], ["K:KeyM > K:Digit1 K:Digit2", "layers"], ["K:KeyY > m0 > H:KeyE", "build"], ["eye > K:KeyU", "squad"], ["H:KeyO + m1", "glass"]],
	"car": [["K:KeyE > K:Digit1 right K:Digit5", "seat"], ["K:KeyQ > m0", "window"], ["brake > H:KeyS", "reverse"], ["K:KeyQ > K:Digit4 > m0", "rpg"]],
	"btr": [["K:KeyE > K:Digit1 right K:Digit8", "seat"], ["K:Digit3 > m0", "turret"], ["K:Digit4 > K:KeyQ > m0", "port"], ["hm2", "zoom"], ["m1", "guns"]],
	"c4": [["K:Digit5 > m0 > K:KeyF", "radio"], ["K:Digit5 > K:KeyT > m0", "timer"], ["eye + K:KeyE", "defuse"]],
	"water": [["H:KeyW + down", "dive"], ["H:Space", "surface"]],
}

signal changed                    ## an option of `Options.opts`

var tab := "foot"
var selected := "KeyE"
var capture := ""                 ## the slot that waits for its new key
var guns := PackedInt32Array([1, 2, 0, 3, 4, Arsenal.NONE])      ## the gun of each key (`Arsenal.places`), NONE = he does not have it

var _set_tab: Callable
var _board := Control.new()
var _mouse: Array[Button] = []
var _mouse_at := -1
var _row := HBoxContainer.new()
var _combos := GridContainer.new()
var _taken := false

func _init() -> void:
	size = Stage.SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	Stage.sheet(self)
	var head := Stage.head(self)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 44)
	head.add_child(tabs)
	Stage.put(self, _board, 80, 240)
	_build_mouse()
	var frame := PanelContainer.new()
	var lines := Stage.flat(Color.TRANSPARENT, Color(Glyphs.PAINT, 0.36))
	lines.border_width_top = 3
	lines.border_width_bottom = 3
	frame.add_theme_stylebox_override("panel", lines)
	Stage.put(self, frame, 80, 736, 1760, 96)
	_row.add_theme_constant_override("separation", 26)
	frame.add_child(_row)
	_combos.columns = 3
	_combos.add_theme_constant_override("h_separation", 40)
	_combos.add_theme_constant_override("v_separation", 5)
	Stage.put(self, _combos, 80, 850)
	_set_tab = Stage.tabs(tabs, TABS, func(id: String) -> void:
		tab = id
		capture = ""
		_mouse_at = -1
		render())
	_set_tab.call("foot")


func slots() -> Dictionary:
	match tab:
		"foot":
			var out := MOVE.merged(COMMON).merged(FOOT)
			for i in GUN_KEYS.size():
				if guns[i] != Arsenal.NONE or i < EMPTY.size():
					out["Digit%d" % (i + 1)] = [EMPTY[i] if guns[i] == Arsenal.NONE else guns[i], GUN_KEYS[i]]
			return out
		"car":
			return CAR.merged(COMMON)
		"btr":
			return BTR.merged(COMMON)
		"c4":
			return CHARGE
	return MOVE.merged(WATER)


## True: the key takes a gun that the player does not have.
func _lacks(slot: String) -> bool:
	var i := int(slot.trim_prefix("Digit")) - 1 if tab == "foot" and slot.begins_with("Digit") else -1
	return i >= 0 and i < guns.size() and guns[i] == Arsenal.NONE


func _picture(what: Variant, side: float) -> Pict:
	return Glyphs.gun(what, side * 0.62) if what is int else Glyphs.icon(what, side)


func render() -> void:
	var acts := slots()
	if _mouse_at < 0 and not acts.has(selected):
		selected = acts.keys()[0]
	var focus := ""
	for n in _board.get_children():
		if n.has_focus():
			focus = n.get_meta("code", "")
		_board.remove_child(n)
		n.queue_free()
	var y := 0.0
	for row: Array in ROWS:
		var x := 0.0
		for k: Array in row:
			var width: float = (k[1] if k.size() > 1 else 1.0) * (KEY + GAP) - GAP
			_add_key(k[0], acts, x, y, width, focus)
			x += width + GAP
		y += KEY + GAP
	for i in _mouse.size():
		_mouse[i].set_pressed_no_signal(i == _mouse_at)
	_render_row(acts)
	for n in _combos.get_children():
		_combos.remove_child(n)
		n.queue_free()
	for c: Array in COMBOS[tab]:
		_combos.add_child(_combo(c[0], "combo.%s" % c[1]))


func _add_key(code: String, acts: Dictionary, x: float, y: float, width: float, focus: String) -> void:
	var slot := Binds.slot_of(code) if code else ""
	var act: Array = ["pause", "pause"] if code == "Escape" else acts.get(slot, []) if slot else []
	var on := _mouse_at < 0 and act and slot == selected
	var ink := Glyphs.DADO if on else Glyphs.PAINT
	var n: Control
	if act and code != "Escape":
		var b := Button.new()
		var edge := Glyphs.PAINT
		b.add_theme_stylebox_override("normal", Stage.flat(Color("e8d9ae") if on else Color(8 / 255.0, 20 / 255.0, 12 / 255.0, 0.62), Color("e8d9ae") if on else edge, 3, 8))
		b.add_theme_stylebox_override("hover", Stage.flat(Color("e8d9ae") if on else Color("2a4a35"), edge, 3, 8))
		b.add_theme_stylebox_override("pressed", b.get_theme_stylebox("hover"))
		b.add_theme_stylebox_override("focus", Stage.focus_box())
		b.tooltip_text = "keys.%s" % act[1]
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.set_meta("code", code)
		b.pressed.connect(func() -> void:
			if _mouse_at < 0 and selected == slot:
				capture = slot      # a second click: the new key
			selected = slot
			_mouse_at = -1
			render())
		n = b
		if code == focus:
			b.grab_focus.call_deferred()
	else:
		var p := Panel.new()
		p.mouse_filter = MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", Stage.flat(Color(8 / 255.0, 20 / 255.0, 12 / 255.0, 0.62) if act else Color.TRANSPARENT, Glyphs.PAINT if act else Color(Glyphs.PAINT, 0.34), 3, 8))
		n = p
	Stage.put(_board, n, x, y, width, KEY)
	if code:
		var letter := Stage.word(n, Binds.key_name(code), 22, 11, 7, 0, 800, Color(ink, 1.0 if act else 0.62))
		letter.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if act:
		var pic := _picture(act[0], 45)
		pic.moves = false            # one icon moves, that of the chosen key
		pic.modulate.a = 0.5 if _lacks(slot) else 1.0
		Stage.put(n, pic, width - 10 - pic.size.x, KEY - 8 - pic.size.y, pic.size.x, pic.size.y)


func _build_mouse() -> void:
	var paint := "stroke=\"#e2d5b4\" stroke-width=\"3\""
	var shell := Stage.picture(Glyphs.svg("<path d=\"M66 150C66 60 110 14 171 14s105 46 105 136v150c0 90-44 146-105 146S66 390 66 300z\" fill=\"#08140c\" fill-opacity=\"0.62\" %s/><path d=\"M66 178h210M171 14v40M171 146v32\" fill=\"none\" %s/><rect x=\"153\" y=\"54\" width=\"36\" height=\"92\" rx=\"18\" fill=\"none\" %s/>" % [paint, paint, paint], Vector2(342, 462)))
	Stage.put(self, shell, 1500, 240, 342, 462)
	var places: Array[Vector2] = [Vector2(76, 76), Vector2(190, 76), Vector2(108, 230)]
	for i in 3:
		var b := Button.new()
		b.toggle_mode = true
		for state: String in ["normal", "disabled"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for state: String in ["pressed", "hover", "hover_pressed"]:
			b.add_theme_stylebox_override(state, Stage.flat(Color("e8d9ae") if "pressed" in state else Color(Color("e8d9ae"), 0.3), Color.TRANSPARENT, 0, 8))
		b.add_theme_stylebox_override("focus", Stage.focus_box())
		b.tooltip_text = "keys.%s" % MOUSE[i][1]
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		var pic := Glyphs.gun(guns[0], 44) if i == 2 else Glyphs.icon(MOUSE[i][0], 56)
		Stage.put(shell, b, places[i].x, places[i].y, pic.size.x + 20, pic.size.y + 20)
		b.add_child(pic)
		pic.position = Vector2(10, 10)
		b.pressed.connect(func() -> void:
			_mouse_at = i
			capture = ""
			render())
		_mouse.append(b)


## The chosen key: what it does, its key, `change`, hold or press, `reset all`.
func _render_row(acts: Dictionary) -> void:
	var holder := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var refocus := _taken or (holder != null and _row.is_ancestor_of(holder))
	_taken = false
	for n in _row.get_children():
		_row.remove_child(n)
		n.queue_free()
	var act: Array = MOUSE[_mouse_at] if _mouse_at >= 0 else acts[selected]
	var pic := _picture(act[0], 62)
	pic.modulate.a = 0.5 if _mouse_at < 0 and _lacks(selected) else 1.0
	_row.add_child(pic)
	_row.add_child(Glyphs.label("keys.%s" % act[1], 50, 800, Glyphs.CREAM))
	var change: WordButton = null
	if _mouse_at >= 0:
		_row.add_child(_mouse_pic([0, 2, 1][_mouse_at], 56))
	elif capture:
		_row.add_child(Glyphs.keycap("…", 40, Glyphs.BRASS))
		_row.add_child(Glyphs.label("keys.press", 40, 600, Glyphs.BRASS))
	else:
		change = WordButton.make("keys.change", 40, Glyphs.CREAM).as_line()
		change.pressed.connect(func() -> void:
			capture = selected
			render())
		_row.add_child(Glyphs.keycap(Binds.label(selected), 40, Glyphs.CREAM))
		_row.add_child(change)
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	_row.add_child(gap)
	if act.size() > 2:
		_row.add_child(_swap(act[2]))
	var reset := WordButton.make("keys.reset", 40, Glyphs.CREAM).as_line()
	reset.pressed.connect(func() -> void:
		Binds.reset()
		capture = ""
		render())
	_row.add_child(reset)
	for n in _row.get_children():
		n.size_flags_vertical = SIZE_SHRINK_CENTER
	if refocus and change:
		change.grab_focus.call_deferred()


## `hold` (a pill) `press`.
func _swap(option: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	var hold := Glyphs.label("keys.hold", 40, 600, Glyphs.CREAM)
	var toggle := Glyphs.label("keys.toggle", 40, 600, Glyphs.CREAM)
	var pill := Pill.make("", Options.opts[option], true)
	pill.tooltip_text = "keys.toggleLabel"
	var mark := func() -> void:
		var on: bool = Options.opts[option]
		hold.modulate.a = 0.7 if on else 1.0
		toggle.modulate.a = 1.0 if on else 0.7
		hold.add_theme_font_override("font", Glyphs.font(600 if on else 800))
		toggle.add_theme_font_override("font", Glyphs.font(800 if on else 600))
	mark.call()
	pill.toggled.connect(func(on: bool) -> void:
		Options.opts[option] = on
		mark.call()
		changed.emit())
	box.add_child(hold)
	box.add_child(pill)
	box.add_child(toggle)
	return box


## The mouse with its left button, its wheel or its right button lit.
static func _mouse_pic(button: int, side: float) -> Pict:
	return Glyphs.icon(["click", "mouse", "clickR"][button], side)


func _combo(steps: String, key: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	for step in steps.split(" "):
		var held := step.begins_with("H:") or step.begins_with("hm")
		var n: Control
		if step == ">":
			n = Glyphs.icon("nav.next", 22)
		elif step == "+":
			n = Glyphs.label("+", 24, 600, Color(Glyphs.CREAM, 0.75))
		elif step.contains(":"):
			var slot := step.get_slice(":", 1)
			n = Glyphs.keycap(Binds.label(slot), 24, Glyphs.CREAM)
		elif step.trim_prefix("h") in ["m0", "m1", "m2"]:
			n = _mouse_pic(int(step.right(1)), 36)
		else:
			n = Glyphs.icon(step, 34)
		if held:
			n.draw.connect(func() -> void: n.draw_rect(Rect2(2, n.size.y + 4, n.size.x - 4, 5), Glyphs.CREAM))
		box.add_child(n)
	var text := Glyphs.label(key, 26, 600, Glyphs.CREAM)
	var gap := Control.new()
	box.add_child(gap)
	box.add_child(text)
	return box


## The next key is the new one of `capture`. True = the key is used up.
func take(event: InputEventKey) -> bool:
	if not capture:
		return false
	if event.pressed and not event.echo:
		var code := Binds.code_of(event)
		if code != "Escape" and Binds.can_bind(code):
			Binds.bind(capture, code)
			selected = capture
		capture = ""
		_taken = true
		render()
	return true
