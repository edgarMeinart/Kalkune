extends Node
## The menus: the first page (language, then the yard with the card of the player), the pause, keys, settings, time and weather. main.gd
## calls `open` before the world loads and waits for `chosen`; `setup` runs last and starts the game.

signal chosen                       ## the player took Play or Spectate (or the page has ?debug): the world loads
signal progressed(part: float, key: String)      ## the load went on: the part that main.gd told, before the bar smooths it
signal options_changed
signal graphics_changed
signal language_changed

const NAME_KEY := "k16.name"
const LOOK_KEY := "k16.look"
const LOADING_KEY := "k16.loading"      ## stays when the tab stopped in the load: the next visit starts with light graphics
const CODE_MIN := 4
const RESTORE_NAME := "SuperEdgar"
const PATIENCE := 2.0               ## s: a browser refuses the mouse for about 1.3 s after Esc
const ASK := 0.25
const LIGHT := {"ao": false, "shadows": false, "grass": false, "trees3d": false, "dof": false, "scale": 60}

var world: World
var open_page := ""                 ## the page that shows, "" = the game
var debug := false
var hud_scale := 1.0
var fps := 0

var _layer := CanvasLayer.new()
var _root := Control.new()
var _ground := Control.new()        ## the wall of the pages, or the shade of the pause
var _front := FrontPicture.new()    ## the picture of the first page behind the other ones, dark
var _veil := Control.new()
var _shade := TextureRect.new()
var _start := StartPage.new()
var _controls := ControlsPage.new()
var _settings := SettingsPage.new()
var _env := EnvPage.new()
var _guide := GuidePage.new()
var _wars := WarsPage.new()
var _credits := CreditsPage.new()
var _book := JobPage.new()
var _direct := false                ## the page opened over the game: it goes back there and not to the list
var _pages: Dictionary[String, Control] = {}
var _opener: Control
var _running := false               ## a game runs: the pause replaces the first page
var _ready_to_enter := false
var _waits := false                 ## the world is ready, the mouse needs one more click
var _choice := {}                   ## {spectate, name, look, access}
var _loading := false
var _holders: Dictionary[Object, bool] = {}
var _wants := false                 ## the game asks for the mouse and does not have it yet
var _asking := 0.0                  ## s: so long it asks again by itself
var _ask_in := 0.0
var _frames := 0
var _frames_from := 0
var _part := 0.0
var _by_key := true
var _heard: JavaScriptObject        ## takes the numbers of the server
var _asker: HTTPRequest             ## … without a page
var _sounds: Object                 ## has `front(volume)`: the page, or `MenuSound`


func _init() -> void:
	_layer.layer = 50
	add_child(_layer)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	_ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_ground)
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.62, 1.0])
	var green := Color(12 / 255.0, 24 / 255.0, 16 / 255.0)
	gradient.colors = PackedColorArray([Color(green, 0.94), Color(green, 0.8), Color(green, 0.25), Color(green, 0.1)])
	var shade := GradientTexture2D.new()
	shade.gradient = gradient
	shade.width = 256
	shade.height = 4
	_shade.texture = shade
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.draw.connect(_draw_ground)
	_front.still = true
	for n: Control in [_front, _veil]:
		n.set_anchors_preset(Control.PRESET_FULL_RECT)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ground.add_child(n)
	_veil.draw.connect(_draw_veil)
	_root.add_child(_shade)
	_pages = {"menu": _start, "controls": _controls, "settings": _settings, "envpage": _env, "guide": _guide, "wars": _wars, "credits": _credits, "book": _book}
	for id in _pages:
		_root.add_child(_pages[id])
		_pages[id].visible = false
		var back := _pages[id].find_child("Back", true, false) as Button
		if back:
			back.pressed.connect(_back)
	_controls.changed.connect(_store_opts)
	_guide.changed.connect(_store_opts)
	_settings.options_changed.connect(_store_opts)
	_settings.graphics_changed.connect(_store_gfx)
	_settings.language_chosen.connect(_on_language)
	_settings.sign_out.connect(_sign_out)
	_settings.forget.connect(func() -> void: _net().forget())
	_env.choose.connect(_choose_env)
	_start.language_chosen.connect(_on_language)
	_start.play.connect(_on_play)
	_start.spectate.connect(func() -> void: _choose({"spectate": true}))
	_start.pressed.connect(_on_pressed)
	_book.stamped.connect(_on_stamp)
	_start.look_changed.connect(func() -> void:
		if _profile():
			_profile().look_changed = true)


func _ready() -> void:
	get_viewport().size_changed.connect(fit)
	fit()


## The first page. `at` has the module net already (its profile), not the world.
func open(at: World) -> void:
	world = at
	debug = OS.has_feature("web") and str(JavaScriptBridge.eval("((q) => String((q.has('debug') || q.has('join')) && !q.has('menu')))(new URLSearchParams(location.search))", true)) == "true"
	if not OS.has_feature("web"):
		debug = _net() != null and _net().joins() or Probe.wanted()
	if Prefs.text(LOADING_KEY):
		Prefs.put(LOADING_KEY, "")
		Options.gfx.merge(LIGHT, true)
		_settings.sync()
		_start.say("load.light", {}, true)
	_start.name_input.text = Prefs.text(NAME_KEY)
	if _net():
		_net().language = I18n.language
		_net().profile.changed.connect(_on_profile)
	_show_profile()
	_apply_opts()
	_apply_gfx()
	if debug:
		_root.visible = false
		chosen.emit.call_deferred()
	else:
		show_page("menu")
		if OS.has_feature("web") and JavaScriptBridge.eval("String(matchMedia('(any-pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches)", true) == "true":
			_start.say("menu.needKeys", {}, true)
		if not I18n.chosen():
			_start.ask_language(func() -> void:
				_start.first().grab_focus())
	_ask_numbers()
	await _load_pictures()


## Who plays and how the war is, for the line below the title. Nothing waits for the answer, and without one there is no line.
func _ask_numbers() -> void:
	var url: String = _net().health_url() if _net() and not debug else ""
	if url == "":
		return
	if not OS.has_feature("web"):
		_ask_app(url)
		return
	if _heard == null:
		_heard = JavaScriptBridge.create_callback(func(args: Array) -> void: _start.tell_front.call_deferred(str(args[0])))
	JavaScriptBridge.get_interface("kalkune").health(url, _heard)


## Without a page the engine asks: one GET without a login, 3 s for the answer, as `health` of web/src/loader.js.
func _ask_app(url: String) -> void:
	if _asker == null:
		_asker = HTTPRequest.new()
		_asker.timeout = 3.0
		add_child(_asker)
		_asker.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
			var text := body.get_string_from_utf8()
			if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300 and text:
				_start.tell_front(text))
	_asker.cancel_request()
	_asker.request(url, ["Cache-Control: no-store"])


func _load_pictures() -> void:
	await get_tree().process_frame
	DisplayServer.window_set_title(I18n.text("page.title"))      # the engine wrote the name of the project over it at its start
	var meta: Dictionary = await Files.json("models/chars_meta.json")
	var names: Array = meta.looks.map(func(l: Dictionary) -> String: return l.name)
	_start.dress(names, int(Prefs.text(LOOK_KEY)))


## All modules are there: the choice of the player starts the game.
func setup(at: World) -> void:
	world = at
	var net := _net()
	if net:
		net.mode_changed.connect(_on_mode)
	var sectors := world.module(&"sectors") as Sectors
	if sectors:
		sectors.war_changed.connect(func() -> void: _settings.show_front(not sectors.rows.is_empty()))
	_apply_opts()
	_apply_gfx()
	Prefs.put(LOADING_KEY, "")
	_loading = false
	_ready_to_enter = true
	world.player.active = false
	if debug:
		_running = true
		_show_game()
		return
	if _choice.is_empty():
		return
	# a long load makes the click on the first page too old for the mouse: then one more click starts the game
	if not OS.has_feature("web") or JavaScriptBridge.eval("navigator.userActivation?.isActive ?? false", true):
		_enter()
	else:
		_waits = true
		_start.say("load.done")
		_refresh()
		_start.button("resume").grab_focus()


## The progress of the load, 0..1, with its text.
func progress(part: float, key := "", params: Dictionary = {}) -> void:
	progressed.emit(part, key)
	_part = maxf(_part, part)
	_start.progress(_part)
	if key:
		_start.say(key, params)


func failed(why: String) -> void:
	Prefs.put(LOADING_KEY, "")
	_loading = false
	_choice = {}
	_refresh()                      # Play and Spectate are there again
	_start.say("load.failedReload" if OS.has_feature("web") else "load.failed", {"why": why})      # an app has no page to load again


# ---------------------------------------------------------------- texts and keys for the other modules

func text(key: String, params: Dictionary = {}) -> String:
	return I18n.text(key, params)


func plural(key: String, n: int, params: Dictionary = {}) -> String:
	return I18n.plural(key, n, params)


func named(russian: String) -> String:
	return I18n.named(russian)


func key_label(action: StringName) -> String:
	return Binds.action_label(action)


# ---------------------------------------------------------------- the mouse: game, pause, pages of other modules

## A page of another module (inventory, shop) takes the mouse pointer: no pause panel, the player stands.
func take_mouse(who: Object) -> void:
	_holders[who] = true
	_wants = false
	_root.visible = false
	open_page = ""
	world.player.active = false
	_release_keys()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A pause that lets the game shine through.
func paused_over_game() -> bool:
	return _running and open_page in ["menu", "envpage"]


func give_back(who: Object) -> void:
	_holders.erase(who)
	if _holders.is_empty() and _running:
		_show_game()
		resume()


## Back to the game. When the browser refuses the mouse, the game asks again for `PATIENCE`, then at each key and click. An open
## page stays until the mouse is there.
func resume() -> void:
	_wants = true
	_asking = PATIENCE
	_ask()
	if debug or DisplayServer.get_name() == "headless":      # the game does not wait for the mouse there
		_wants = false
		_show_game()


func _ask() -> void:
	_ask_in = ASK
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func pause(page := "menu") -> void:
	if not _running or not _holders.is_empty():
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	world.player.active = false
	_release_keys()
	show_page(page)


## A page over the running game, without the list before it.
func open_over_game(page: String) -> void:
	pause(page)
	_direct = open_page == page


func _back() -> void:
	if _direct:
		resume()
	else:
		show_page("menu")


func _show_game() -> void:
	_direct = false
	_root.visible = false
	open_page = ""
	_sharpen()
	world.player.active = _net() == null or _net().mode != "play" or _net().alive      # the spawn wakes a dead player
	_start.say("")
	var focus := get_viewport().gui_get_focus_owner()
	if focus:
		focus.release_focus()


func _release_keys() -> void:
	for action: StringName in Binds.ACTIONS:
		Input.action_release(action)


func _process(delta: float) -> void:
	_measure()
	if _loading and _part < 0.6 and world and OS.has_feature("web"):      # after it main.gd tells of the building and the shaders
		var part: float = JavaScriptBridge.get_interface("kalkune").progress()
		progress(0.6 * part, "load.model" if part < 1.0 else "load.world", {"n": floori(100.0 * part)})
	if not _running:
		return
	if open_page == "envpage" and world.module(&"environment") and world.module(&"environment").rushing:
		_env.run(world.module(&"environment").hour)
	if not debug and DisplayServer.get_name() != "headless":
		_follow_mouse(delta)


## The browser gives the mouse some time after the request, or not at all, and takes it away with Esc.
func _follow_mouse(delta: float) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _wants:
			_wants = false
			if open_page:
				_show_game()
		elif open_page or not _holders.is_empty():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE      # the answer came after a page opened
	elif _wants:
		_asking -= delta
		_ask_in -= delta
		if _asking > 0.0 and _ask_in <= 0.0:
			_ask()
	elif not open_page and _holders.is_empty():
		pause()


func _measure() -> void:
	_frames += 1
	var now := Time.get_ticks_msec()
	if now - _frames_from >= 500:
		fps = roundi(_frames * 1000.0 / (now - _frames_from))
		_frames = 0
		_frames_from = now
		if open_page == "settings":
			_settings.meter(fps if _running else -1, 1000.0 / maxi(1, fps) if _running else 0.0)


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		_by_key = event is InputEventKey
	if event is InputEventKey and open_page == "controls" and _controls.take(event):
		get_viewport().set_input_as_handled()
		return
	if _wants and not open_page and event.is_pressed() and (event is InputEventMouseButton or event is InputEventKey and event.physical_keycode != KEY_ESCAPE):
		_ask()
		if event is InputEventMouseButton:
			get_viewport().set_input_as_handled()      # this click is for the mouse, not a shot
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_ESCAPE or event.keycode == KEY_ESCAPE:
		if open_page and open_page != "menu":
			_back()
			get_viewport().set_input_as_handled()
		elif not open_page and _running and _holders.is_empty():
			pause()
			get_viewport().set_input_as_handled()
	elif not open_page and _running and _holders.is_empty() and event.is_action_pressed(&"environment"):
		pause("envpage")
		get_viewport().set_input_as_handled()
	elif open_page and event.keycode == KEY_ENTER and get_viewport().gui_get_focus_owner() is CheckButton:
		var box := get_viewport().gui_get_focus_owner() as CheckButton
		box.button_pressed = not box.button_pressed
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- the pages

func show_page(id: String, tab := "") -> void:
	var from := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if open_page == "menu" and id != "menu":
		_opener = from
	open_page = id
	_wants = false
	_sharpen()
	_root.visible = true
	_ground.mouse_filter = Control.MOUSE_FILTER_STOP
	_controls.capture = ""
	for other in _pages:
		_pages[other].visible = other == id
	_shade.visible = _running and id in ["menu", "envpage"]
	_front.visible = id not in ["menu", "envpage", "book"]
	_veil.visible = _front.visible
	_ground.queue_redraw()
	_show_profile()
	_refresh()
	var jobs := world.module(&"jobs") if world else null
	match id:
		"controls":
			var weapons := world.module(&"weapons") if world else null
			if weapons:
				_controls.guns = PackedInt32Array(Arsenal.places(weapons.kit, weapons.own))
			_controls.render()
		"settings":
			_settings.sync()
			if tab:
				_settings.set_tab.call(tab)
			_settings.meter(fps if _running else -1, 1000.0 / maxi(1, fps) if _running else 0.0)
		"envpage":
			_sync_env()
		"guide":
			var people := world.module(&"people") if world else null
			_guide.steps = people.first_steps if people and _running else null
			_guide.render()
		"wars":
			_wars.open()
		"credits":
			_credits.open()
		"book":
			_book.open(jobs.stamps if jobs else 0, _running)
	var target: Control = _start.first() if id == "menu" else _first_in(_pages[id])
	if id == "menu" and _opener and _opener.is_visible_in_tree():
		target = _opener
	if id == "menu":
		_opener = null
	if target and target.is_visible_in_tree():
		target.grab_focus(not _by_key)      # after a click the focus has no frame


func _first_in(page: Control) -> Control:
	for n: Node in page.find_children("*", "Button", true, false):
		if n.name != "Back" and (n as Control).is_visible_in_tree() and (n as Control).focus_mode == Control.FOCUS_ALL and (not n.toggle_mode or n.button_pressed or page == _env):
			return n
	return page.find_child("Back", true, false)


func fit() -> void:
	var view := _root.get_viewport_rect().size if is_inside_tree() else Stage.SIZE
	var contain := minf(view.x / 1920.0, view.y / 1080.0)
	_start.fit(view, _running)
	for id: String in ["controls", "settings", "envpage", "guide", "wars", "credits", "book"]:
		_pages[id].scale = Vector2(contain, contain)
		_pages[id].position = Vector2((view.x - 1920.0 * contain) / 2.0, 0)
	# one px of the HUD: the canvas has 1080 px in the height already, a small window has larger pictograms
	var css := contain * _canvas_scale() / maxf(1.0, DisplayServer.screen_get_scale())
	hud_scale = Options.opts.hud / 100.0 * clampf(css, 0.7, 1.6) / maxf(css, 0.01) * contain
	_ground.queue_redraw()
	_veil.queue_redraw()
	_sharpen()


## Letters for the page that shows, or for the HUD. A page of another module does it by itself (`take_mouse`).
func _sharpen() -> void:
	if is_inside_tree() and _holders.is_empty():
		Stage.sharpen(self, _pages[open_page].scale.x if open_page else hud_scale)


func _canvas_scale() -> float:
	return get_viewport().get_screen_transform().get_scale().x if is_inside_tree() else 1.0


func _draw_ground() -> void:
	if open_page in ["menu", "envpage"] and not _running:
		_ground.draw_rect(Rect2(Vector2.ZERO, _ground.size), StartPage.NIGHT)


## The night over the picture of a page, and the line below its title.
func _draw_veil() -> void:
	var view := _veil.size
	var k := _pages["settings"].scale.x
	_veil.draw_rect(Rect2(Vector2.ZERO, view), Color(StartPage.NIGHT, 0.4))
	_veil.draw_rect(Rect2(0, 0, view.x, 176 * k), Color(StartPage.NIGHT, 0.4))
	_veil.draw_rect(Rect2(0, 176 * k, view.x, 6 * k), Color(Glyphs.BRASS, 0.5))


## The buttons of the list for this moment.
func _refresh() -> void:
	var net := _net()
	var siege := ""
	if _running and net and net.mode == "play" and net.alive and not net.alone:
		var zombies := world.module(&"zombies")
		siege = zombies.siege_can() if zombies and zombies.has_method("siege_can") else ""
	var weapons := world.module(&"weapons") if world else null
	var kit: bool = _running and weapons != null and (not weapons.has_method("can_open_kit") or weapons.can_open_kit())
	var restore: bool = _running and net and net.mode != "menu" and net.signed and _profile().name == RESTORE_NAME
	_start.button("page:wars").visible = not Wars.list().is_empty()
	_start.show_buttons("menu.begin" if _waits else "menu.resume" if _running else "", not _loading and not _waits and not _running, kit, siege, restore)
	fit()


func _on_pressed(what: String) -> void:
	match what:
		"resume":
			if _running:
				resume()
			else:
				_enter()
		"kit":
			var weapons := world.module(&"weapons")
			if weapons and weapons.has_method("open_kit"):
				weapons.open_kit()
		"siege":
			_net().send({"t": "siege", "on": _start.button("siege").text == "siege.start"})
			resume()
		"restore":
			_net().send({"t": "restore"})
			resume()
		"sign_out":
			_sign_out()
		"quit":
			get_tree().quit()
		_:
			if what.begins_with("page:"):
				show_page(what.get_slice(":", 1), what.get_slice(":", 2) if what.count(":") > 1 else "")


# ---------------------------------------------------------------- the choice

func _on_play(name: String, code: String) -> void:
	if _is_alone():
		Prefs.put(LOOK_KEY, str(_start.look))
		_choose({"name": "", "look": _start.look, "access": {}})
		return
	if name == "":
		_start.refuse_name()
		return
	var profile := _profile()
	if not (profile and profile.on) and code != "" and code.length() < CODE_MIN:
		_start.complain("profile.short")
		_start.code_input.grab_focus()
		return
	Prefs.put(NAME_KEY, name)
	Prefs.put(LOOK_KEY, str(_start.look))
	_choose({"name": name, "look": _start.look, "access": profile.access(code) if profile else {}})


func _choose(choice: Dictionary) -> void:
	_choice = choice
	if _net():
		_net().look = int(choice.get("look", 0))      # `players` loads his body first
	_start.say("", {}, true)
	if _ready_to_enter:
		_enter()
		return
	_loading = true
	Prefs.put(LOADING_KEY, "1")
	_start.say("load.game")
	_refresh()
	chosen.emit()


func _enter() -> void:
	if not Report.stages.has(&"click"):
		Report.mark(&"click")
	_waits = false
	_running = true
	_sound(0.0)
	var net := _net()
	_start.say("")
	if net:
		if _choice.get("spectate", false):
			net.spectate()
		else:
			net.play(_choice.name, _choice.look, _choice.access)
	resume()


## The server took or closed the connection: `problem` = the key of a text.
func _on_mode(mode: String, problem: String) -> void:
	if mode != "menu":
		return
	_running = false
	_sound(Options.opts.volume / 100.0)
	_holders.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	world.player.active = false
	show_page("menu")
	_ask_numbers()
	_start.say(problem, {}, true)
	_start.say("")


# ---------------------------------------------------------------- profile, options

func _net() -> Node:
	return world.module(&"net") if world else null


## This build has not all modules: no server, no name, no code word.
func _is_alone() -> bool:
	return _net() != null and _net().is_alone()


func _profile() -> Object:
	return _net().profile if _net() else null


func _show_profile() -> void:
	var alone := _is_alone()
	var profile := null if alone else _profile()
	_start.show_profile(profile, alone)
	_settings.show_profile(profile, _running, _net() != null and _net().signed, alone)


func _on_profile(look := -1) -> void:
	var profile := _profile()
	if look >= 0:
		_start.look = look
		Prefs.put(LOOK_KEY, str(look))
	if profile.on:
		_start.code_input.text = ""
		_start.show_code(false)
		Prefs.put(NAME_KEY, profile.name)
	_show_profile()
	if profile.problem in ["pass", "expired", "taken", "many"]:      # the server refused: the field that needs a new text
		_opener = _start.code_input
		if open_page == "menu":
			_start.code_input.grab_focus()
		_start.code_input.select_all.call_deferred()      # the page shows again after this and takes the selection away: the next text must replace the wrong one


## A new stamp in the record book: in a game the server decides, before it the choice goes with the join.
func _on_stamp() -> void:
	_start.show_job()
	var now := JobBook.chosen()
	var net := _net()
	if _running and net and now and world.module(&"jobs") and world.module(&"jobs").rules:
		net.send({"t": "job", "j": now[0], "s": now[1]})
	var audio := world.module(&"audio") if world else null
	if audio:
		audio.play("nade_bounce_soft", null, 1.0, 0.35)


func _sign_out() -> void:
	if _profile():
		_profile().clear()
	_show_profile()
	if open_page == "menu":
		_start.code_input.grab_focus()


func _on_language() -> void:
	if _net():
		_net().language = I18n.language
	_show_profile()
	fit()                           # a word of another length
	language_changed.emit()


func _store_opts() -> void:
	Options.store_opts()
	_apply_opts()


func _apply_opts() -> void:
	fit()
	_sound(Options.opts.volume / 100.0)
	if world and world.module(&"audio"):
		world.module(&"audio").volume = Options.opts.volume / 100.0
	options_changed.emit()


## The wind and the far shots behind the first page (web/src/menuSound.js, or `MenuSound` without a page); 0 = they end.
func _sound(volume: float) -> void:
	if debug:
		return
	if _sounds == null:
		if OS.has_feature("web"):
			_sounds = JavaScriptBridge.get_interface("kalkune")
		else:
			_sounds = MenuSound.new()
			add_child(_sounds)
	_sounds.front(0.0 if _running else volume)


func _store_gfx() -> void:
	Options.store_gfx()
	_apply_gfx()


func _apply_gfx() -> void:
	for title: StringName in world.modules if world else {}:
		if title != &"menu" and world.modules[title].has_method("set_graphics"):
			world.modules[title].set_graphics(Options.gfx)
	graphics_changed.emit()


# ---------------------------------------------------------------- time and weather

func _can_set_env() -> bool:
	var net := _net()
	return net == null or net.mode == "menu" or (net.mode == "play" and net.alive)


func _sync_env() -> void:
	var env := world.module(&"environment") if world else null
	_env.sync(env.hour if env else 14.5, env.weather if env else "drizzle", _can_set_env())


## A living player sets the clock and the weather for all; without a server the page changes only itself.
func _choose_env(change: Dictionary) -> void:
	var net := _net()
	if net and net.mode != "menu" and not net.alone:
		if _can_set_env():
			net.send({"t": "env"}.merged(change))
		return
	var env := world.module(&"environment")
	if env == null:
		return
	if change.has("hour"):      # the clock goes forward to this hour, as on the server
		env.set_env({"hour": env.goal + fposmod(change.hour - env.goal, 24.0)}, false, true)
	else:
		env.set_env(change, false, true)
