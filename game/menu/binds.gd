class_name Binds
extends RefCounted
## The keys of the player. An action of the InputMap has a slot; a slot has the name of the first default key of what it
## does, by the name of the browser (`KeyW` = forward; `MOVED` = the slots with another default key today). The player gives
## a slot another key, and all actions of the slot follow. One slot does different things on foot, in a car and in the water.

const STORE := "k16.keys2"
const OLD := "k16.keys"          ## the keys that a player changed when each slot was on its own key
## Use; look round a corner to the right (the other gun in a BTR); the radio charges.
const MOVED: Dictionary[String, String] = {"KeyE": "KeyF", "KeyX": "KeyE", "KeyF": "KeyX"}
const SLOTS: Array[String] = [
	"KeyW", "KeyA", "KeyS", "KeyD", "Space", "ShiftLeft", "KeyC", "ControlLeft", "KeyZ", "KeyE", "KeyR", "KeyB", "KeyN", "KeyF", "KeyT",
	"KeyI", "KeyM", "KeyP", "KeyV", "KeyQ", "KeyX", "KeyL", "KeyH", "KeyG", "KeyY", "KeyU", "KeyK", "KeyO", "KeyJ", "Tab", "Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7",
]
## Slots that a saved table can be without: they came after it.
const ADDED: Array[String] = ["KeyY", "KeyU", "KeyK", "KeyO", "KeyJ", "Tab", "Digit7"]
## The browser and the pause take these.
const FIXED: Array[String] = ["Escape", "F5", "F11", "F12", "MetaLeft", "MetaRight"]
const ACTIONS: Dictionary[StringName, Array] = {
	&"forward": ["KeyW"], &"back": ["KeyS"], &"left": ["KeyA"], &"right": ["KeyD"], &"jump": ["Space"], &"sprint": ["ShiftLeft"],
	&"crouch": ["KeyC", "ControlLeft"], &"prone": ["KeyZ"], &"use": ["KeyE"], &"reload": ["KeyR"], &"fire_mode": ["KeyB"], &"device": ["KeyN"],
	&"detonate": ["KeyF"], &"fuse": ["KeyT"], &"inventory": ["KeyI"], &"map": ["KeyM"], &"environment": ["KeyP"], &"sill": ["KeyV"],
	&"peek_left": ["KeyQ"], &"peek_right": ["KeyX"], &"grenade": ["KeyG"], &"next_grenade": ["KeyH"], &"flare": ["KeyL"], &"build": ["KeyY"], &"squad_order": ["KeyU"], &"hints_off": ["KeyK"], &"binoculars": ["KeyO"], &"claymore": ["KeyJ"], &"tag": ["Tab"],
	&"weapon_1": ["Digit1"], &"weapon_2": ["Digit2"], &"weapon_3": ["Digit3"], &"weapon_4": ["Digit4"], &"weapon_5": ["Digit5"], &"weapon_6": ["Digit6"], &"tool": ["Digit7"],
	&"brake": ["Space"], &"handbrake": ["ShiftLeft"], &"camera": ["KeyV"], &"lean": ["KeyQ"], &"lights": ["KeyL"], &"horn": ["KeyH"], &"vehicle_gun": ["KeyX"],
	&"dive": ["KeyC", "ControlLeft"],
	&"map_travel": ["KeyT"], &"map_strike": ["KeyG"],
}
## The buttons of the mouse; they have no slot.
const BUTTONS: Dictionary[StringName, MouseButton] = {
	&"fire": MOUSE_BUTTON_LEFT, &"aim": MOUSE_BUTTON_RIGHT, &"wheel": MOUSE_BUTTON_MIDDLE, &"next_weapon": MOUSE_BUTTON_WHEEL_DOWN, &"previous_weapon": MOUSE_BUTTON_WHEEL_UP,
}
const NAMES: Dictionary[String, String] = {
	"ShiftLeft": "Shift", "ShiftRight": "R Shift", "ControlLeft": "Ctrl", "ControlRight": "R Ctrl", "AltLeft": "Alt", "AltRight": "R Alt", "Escape": "Esc",
	"Backspace": "Bksp", "CapsLock": "Caps", "ArrowUp": "↑", "ArrowDown": "↓", "ArrowLeft": "‹", "ArrowRight": "›", "Backquote": "`", "Minus": "-", "Equal": "=",
	"BracketLeft": "[", "BracketRight": "]", "Semicolon": ";", "Quote": "'", "Comma": ",", "Period": ".", "Slash": "/", "Backslash": "\\", "IntlBackslash": "\\",
}
const _KEYS: Dictionary[String, Key] = {
	"Space": KEY_SPACE, "Shift": KEY_SHIFT, "Control": KEY_CTRL, "Alt": KEY_ALT, "Meta": KEY_META, "Escape": KEY_ESCAPE, "Tab": KEY_TAB, "Enter": KEY_ENTER, "Backspace": KEY_BACKSPACE,
	"CapsLock": KEY_CAPSLOCK, "ArrowUp": KEY_UP, "ArrowDown": KEY_DOWN, "ArrowLeft": KEY_LEFT, "ArrowRight": KEY_RIGHT, "Backquote": KEY_QUOTELEFT, "Minus": KEY_MINUS,
	"Equal": KEY_EQUAL, "BracketLeft": KEY_BRACKETLEFT, "BracketRight": KEY_BRACKETRIGHT, "Semicolon": KEY_SEMICOLON, "Quote": KEY_APOSTROPHE, "Comma": KEY_COMMA,
	"Period": KEY_PERIOD, "Slash": KEY_SLASH, "Backslash": KEY_BACKSLASH, "Insert": KEY_INSERT, "Delete": KEY_DELETE, "Home": KEY_HOME, "End": KEY_END,
	"PageUp": KEY_PAGEUP, "PageDown": KEY_PAGEDOWN, "NumpadAdd": KEY_KP_ADD, "NumpadSubtract": KEY_KP_SUBTRACT, "NumpadMultiply": KEY_KP_MULTIPLY,
	"NumpadDivide": KEY_KP_DIVIDE, "NumpadDecimal": KEY_KP_PERIOD, "NumpadEnter": KEY_KP_ENTER, "IntlBackslash": KEY_SECTION, "Pause": KEY_PAUSE, "ScrollLock": KEY_SCROLLLOCK, "ContextMenu": KEY_MENU,
}

static var _key_of: Dictionary[String, String] = {}
static var _codes: Dictionary[Key, String] = {}


static func _static_init() -> void:
	for code: String in _KEYS:
		_codes[_KEYS[code]] = code
	for i in 26:
		_codes[(KEY_A + i) as Key] = "Key" + char(65 + i)
	for i in 10:
		_codes[(KEY_0 + i) as Key] = "Digit%d" % i
		_codes[(KEY_KP_0 + i) as Key] = "Numpad%d" % i
	for i in 12:
		_codes[(KEY_F1 + i) as Key] = "F%d" % (i + 1)
	_read()
	apply()


## The name of the browser for a pressed key, "" = none.
static func code_of(event: InputEventKey) -> String:
	var code: String = _codes.get(event.physical_keycode if event.physical_keycode else event.keycode, "")
	if code in ["Shift", "Control", "Alt", "Meta"]:
		code += "Right" if event.location == KEY_LOCATION_RIGHT else "Left"
	return code


## The key of a slot, and the name that a prompt shows.
static func key_for(slot: String) -> String:
	return _key_of.get(slot, slot)


static func label(slot: String) -> String:
	return key_name(key_for(slot))


## The name of the key of an action (the first of its slots).
static func action_label(action: StringName) -> String:
	return label(ACTIONS[action][0]) if ACTIONS.has(action) else ""


static func key_name(code: String) -> String:
	return NAMES.get(code, code.trim_prefix("Key").trim_prefix("Digit").replace("Numpad", "Num "))


## What the pressed key `code` does: its slot, "" = its action has another key now. A key without an action stays.
static func slot_of(code: String) -> String:
	for slot in SLOTS:
		if _key_of[slot] == code:
			return slot
	return "" if code in SLOTS else code


static func can_bind(code: String) -> bool:
	return code != "" and code not in FIXED


## The slot gets the key `code`; the slot that had it gets the old key of this one.
static func bind(slot: String, code: String) -> bool:
	if slot not in SLOTS or not can_bind(code):
		return false
	for other in SLOTS:
		if other != slot and _key_of[other] == code:
			_key_of[other] = _key_of[slot]
	_key_of[slot] = code
	_save()
	return true


static func reset() -> void:
	_defaults()
	_save()


static func _defaults() -> void:
	for slot in SLOTS:
		_key_of[slot] = MOVED.get(slot, slot)


static func _read() -> void:
	_defaults()
	var old := Prefs.text(STORE) == ""
	var saved := Prefs.table(OLD if old else STORE)
	# old keys: the new defaults only where the player changed none of the 3 slots and uses none of their keys
	if old and (saved.keys() + saved.values()).any(func(code: Variant) -> bool: return MOVED.has(str(code))):
		for slot in SLOTS:
			_key_of[slot] = slot
	for slot: String in saved:
		if slot in SLOTS and saved[slot] is String and can_bind(saved[slot]):
			_key_of[slot] = saved[slot]
	# a new slot does not take a key from the player: it gets a free one
	for slot in ADDED:
		if not saved.has(slot) and SLOTS.any(func(other: String) -> bool: return other != slot and _key_of[other] == _key_of[slot]):
			_key_of[slot] = _free_key()
	# two slots on one key cannot come from `bind`: a value like this is broken
	var seen: Dictionary[String, bool] = {}
	for slot in SLOTS:
		seen[_key_of[slot]] = true
	if seen.size() < SLOTS.size():
		_defaults()


static func _free_key() -> String:
	for i in 26:
		var code := "Key" + char(65 + i)
		if not _key_of.values().has(code):
			return code
	return "Backquote"


static func _save() -> void:
	Prefs.put(STORE, JSON.stringify(_key_of))      # all of them: a table without changes too, or the old keys would come back
	apply()


## The InputMap follows the keys of the player.
static func apply() -> void:
	for action: StringName in ACTIONS:
		_clear(action)
		for slot: String in ACTIONS[action]:
			var event := InputEventKey.new()
			var code := _key_of[slot]
			var side := "Right" if code.ends_with("Right") else "Left"
			var both := code.trim_suffix(side) in ["Shift", "Control", "Alt", "Meta"]
			event.physical_keycode = _KEYS[code.trim_suffix(side)] if both else _codes.find_key(code)
			# the left key also means the right one, while the right one has no slot of its own
			if both and (side == "Right" or _key_of.values().has(code.trim_suffix(side) + "Right")):
				event.location = KEY_LOCATION_RIGHT if side == "Right" else KEY_LOCATION_LEFT
			InputMap.action_add_event(action, event)
	for action: StringName in BUTTONS:
		_clear(action)
		var event := InputEventMouseButton.new()
		event.button_index = BUTTONS[action]
		InputMap.action_add_event(action, event)


static func _clear(action: StringName) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action, 0.2)
