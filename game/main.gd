extends Node3D
## The page: loads the site, then starts the modules in their order (docs/modules.md).

const MODULES: Array[StringName] = [&"net", &"environment", &"lamps", &"audio", &"fx", &"territory", &"plants", &"destruction", &"glass",
	&"players", &"weapons", &"gear", &"vehicles", &"garages", &"works", &"turrets", &"zombies", &"quiet", &"fire", &"folk", &"jobs", &"people", &"ambush", &"sectors", &"commander", &"campaign", &"local", &"battles", &"hud", &"map", &"menu"]

## The files of the start in the order in which the modules take them (Files.prepare). What the first picture does not show waits in the line
## of `Files.turn`.
const EARLY: Array[String] = ["raw models/fx/decals.png", "raw models/fx/decals_n.png", "raw models/fx/particles.png", "raw models/fx/pits.webp", "raw models/fx/pits_n.webp",
	"raw models/drive-wear.webp", "flat models/lights.glb", "raw models/town_meta.json", "raw models/detail.json", "tile parts", "tile far", "tile site",
	"flat models/trees.glb", "raw models/anims_meta.json", "body models/chars_m.glb", "flat models/weapons.glb", "flat models/attachments.glb",
	"flat models/c4.glb", "raw models/weapon_anims.json", "flat models/car.glb"]

## The loading bar without a page. In a page its first 0.6 are the download (menu.gd asks the page). The files of the app are on
## its disk, so the same bar shows the steps of the start: the files are read, the site is built, then the modules up to 0.8.
const APP_FILES := 0.05
const APP_SITE := 0.35

const AIM_EVERY := 0.1             ## s: the search for a thing that he can use asks 13 modules, 2.5 ms of a frame

@onready var player: Player = $Player
@onready var hint: Label = $Hud/Hint

var world: World
var _aimed := -1                    ## the door on the view
var _other := {}                    ## another thing on the view (`usable` of a module)
var _aim_in := 0.0
var _file := PackedByteArray()      ## the site, as the worker made it
var _downloading := false
var _scripts: Array[Script] = []       ## the modules, read before they are needed

signal _downloaded


func _ready() -> void:
	hint.text = ""
	var fps := Engine.max_fps
	if OS.has_feature("web"):
		Engine.max_fps = Shaders.FPS
	get_tree().root.disable_3d = true      # each frame with half of the world costs its shaders
	if not await AppUpdate.check(self):
		get_tree().quit()
		return
	world = World.new()
	world.name = "World3D"
	world.player = player
	player.world = world
	add_child(world)
	# the first page shows at once, with the profile of the player; the site downloads behind it
	_make(&"net")
	var menu := _make(&"menu")
	if menu:
		menu.open(world)
		if not (OS.has_feature("web") and JavaScriptBridge.eval("!!navigator.connection?.saveData", true)):
			_download()
		_read_scripts()
		await menu.chosen
	var net := world.module(&"net")
	if net:
		net.report.chosen = Time.get_ticks_msec()
	var app := menu != null and not OS.has_feature("web")
	if app:
		menu.progress(0.0, "load.files")
	var pack := Pack.open(await _site_file())
	while pack == null:
		if menu == null:
			hint.text = "The model did not load. Load the page again."
			return
		menu.failed("k16.glb")
		await menu.chosen
		pack = Pack.open(await _site_file())
	Report.mark(&"file")
	var began := Time.get_ticks_msec()
	if app:
		menu.progress(0.6 * APP_FILES, "load.files")
	world.meta = await Files.json("models/k16_meta.json")
	world.kv = await Files.json("models/kvartal.json")
	world.site = Site.new()
	world.add_child(world.site)
	if app:
		menu.progress(APP_FILES, "load.world")
	await world.site.build(pack, (func(part: float) -> void: menu.progress(lerpf(APP_FILES, APP_SITE, part), "load.world")) if app else Callable())
	Report.mark(&"site")
	world.floors = Floors.open(pack)
	pack = null
	_file = PackedByteArray()
	var spawn: Dictionary = world.meta.spawn
	player.ladders = Player.ladders_of(world.meta, world.kv)
	player.place(Vector3(spawn.x, spawn.y + 0.05, spawn.z), PI)
	player.site = world.site
	player.active = menu == null
	for i in MODULES.size():
		await Pace.rest(get_tree())
		if MODULES[i] == &"menu":      # the last one: it opens the game (the page may be without it)
			Report.mark(&"modules")
			await _warm_up(menu)
		var node := _make(MODULES[i])
		if node:
			if menu and not (app and MODULES[i] == &"menu"):      # in the app the bar is full then; a page says its old text once more
				menu.progress(lerpf(APP_SITE if app else 0.6, 0.8, float(i) / MODULES.size()), "load.world")
			var from := Time.get_ticks_msec()
			await node.setup(world)
			Report.modules[MODULES[i]] = Time.get_ticks_msec() - from
			print("%s: %d ms" % [MODULES[i], Report.modules[MODULES[i]]])
	Engine.max_fps = fps
	Files.start()
	Occlusion.open(world)      # after `built`: the first picture needs the programs of all things
	Probe.open(world)
	print("site: ready in %d ms" % (Time.get_ticks_msec() - began))
	print("load: %s" % Report.load_of(net.report.chosen if net else began, Time.get_ticks_msec(), Report.stages, Report.modules))


## The first picture needs some hundred programs of the graphics card: they compile behind the loading page. A module with
## `warm_up()` shows a grain of each of its materials until `Shaders.settle`.
func _warm_up(menu: Node) -> void:
	get_tree().root.disable_3d = world.module(&"environment") != null      # it has its own view
	Files.open_line()
	Shaders.hold()
	for node: Node in world.modules.values():
		if node.has_method("warm_up"):
			await Pace.rest(get_tree())
			node.warm_up()
	await get_tree().process_frame
	Shaders.reveal(get_tree(), world)
	await Shaders.settle(get_tree(), func(part: float) -> void:
		if menu:
			menu.progress(0.8 + 0.2 * part, "load.shaders", {"n": floori(100.0 * part)}))
	Report.mark(&"shaders")
	world.built.emit()                  # what begins now has its first long frames behind the loading page too
	await Shaders.settle(get_tree(), Callable(), true)
	Shaders.loading = false             # in the game the picture does not rest for the driver
	var net := world.module(&"net")
	if net:
		await net.settled()             # the page joins the server when its frames come in time
	Report.mark(&"calm")


## The node of the module `title`, null while its script is not in the project.
func _make(title: StringName) -> Node:
	var path := "res://%s/%s.gd" % [title, title]
	if not world.modules.has(title) and ResourceLoader.exists(path):
		var node: Node = load(path).new()
		node.name = title
		world.modules[title] = node
		world.add_child(node)
	return world.module(title)


## The scripts of all modules, one in a step, while the site downloads: the engine needs 2 s to read them.
func _read_scripts() -> void:
	for title in MODULES:
		for file in ResourceLoader.list_directory("res://%s" % title):
			if file.ends_with(".gd"):
				_scripts.append(load("res://%s/%s" % [title, file]))
				await Pace.rest(get_tree())


func _download() -> void:
	_file = PackedByteArray()
	_downloading = true
	for how: String in [Files.NOISE, Files.LAMPS, Files.CURTAINS, Files.PLANTS]:      # the workers begin while the site is built
		Files.begin.call_deferred("models", how)
	Files.prepare(EARLY)
	_file = await Files.fetch("models", Files.SITE)
	_downloading = false
	_downloaded.emit()


func _site_file() -> PackedByteArray:
	if not _downloading and _file.is_empty():
		_download()
	if _downloading:
		await _downloaded
	return _file


func _process(delta: float) -> void:
	if world == null or world.site == null or not player.active:
		return
	_aim_in -= delta
	if player.can_act() and player.on_foot():
		if _aim_in <= 0.0:
			_aim_in = AIM_EVERY
			_aim()
		_show_aim()
	else:
		_aim_in = 0.0
		_aimed = -1
		_other = {}


## What the use key uses: a door, or a thing that a module finds on the view (`usable`), in the order of `UseKey`.
func _aim() -> void:
	var from := player.camera.global_position
	var to := from - player.camera.global_basis.z * Player.REACH
	var hit := world.touch(from, to)
	_aimed = hit.door if hit else -1
	var list: Array[Dictionary] = []
	for title in world.modules:
		var node := world.modules[title]
		if node.has_method("usable"):
			var found: Dictionary = node.usable(from, to)
			if found:
				found.module = node
				list.append(found)
	_other = UseKey.choose(list, from.distance_to(hit.position) if hit else Player.REACH, _aimed >= 0)
	if _other:
		_aimed = -1


## The HUD forgets the hint after each frame.
func _show_aim() -> void:
	var hud := world.module(&"hud")
	if hud == null:
		hint.text = "F" if _aimed >= 0 or _other else ""
	elif _aimed >= 0:
		hud.hint_door(world.site.doors[_aimed].kind, world.site.doors[_aimed].target != 0.0)
	elif _other.get("wait", false):
		hud.hint(&"", [&"wait"], I18n.text("hud.loading"))
	elif _other.has("parts"):
		hud.hint(&"" if _other.get("dead", false) else &"use", _other.parts, _other.get("text", ""), _other.module.name in [&"people", &"folk"])
	elif _other.has("kind"):
		hud.hint_door(_other.kind, _other.get("open", false))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and world.module(&"menu") == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif player.can_act() and event.is_action_pressed("use"):
		if player.on_foot():
			_aim()      # what is on the view now, not 0.1 s ago
		var eye := player.camera.global_position
		if _aimed >= 0:
			world.site.use(_aimed, eye)
		elif _other.get("wait", false):
			pass      # his house still loads
		elif _other.get("use") is Callable:
			if _other.module.name in [&"lamps", &"territory"] and world.module(&"players"):      # a switch, a curtain, a door, a gate
				world.module(&"players").act("Use")
			_other.use.call()
		elif _other and _other.module.has_method("use"):
			_other.module.use(eye, eye - player.camera.global_basis.z * Player.REACH)
