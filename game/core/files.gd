extends Node
## The files that are not in the build: models and data from the page (web) or from `build/` of the checkout (editor, tests).

const FLAT := "flat"      ## for Glb: static models
const SCENE := "scene"    ## for GLTFDocument: skeletons and clips
const SITE := "site"      ## the site as a Pack; the path is the directory of the models
const NOISE := "noise"    ## the noise of the weather as RGB bytes
const LAMPS := "lamps"    ## the lamps of the site as a Pack
const CURTAINS := "curtains"
const PLANTS := "plants"
const BODY := "body"      ## a character: skeleton and meshes for GLTFDocument, clips as key arrays (web/src/body.js)
const RIG := "rig"        ## a skeleton of the zombies: skins, clips as a texture of bone matrices (web/src/zombieRig.js)
const SHARP := "sharp"    ## the whole pictures of a model of tools/later.mjs as a Pack
const RAW := "raw"
const PICTURE := "picture"  ## a square JPG as RGB bytes with all mip levels; only in a page

static var started := false     ## the game runs: a file that does not come stops it no more

## What the first picture does not need, one after the other in this order (`turn`). The page joins the server when it has all of JOIN: nobody is
## invisible, no gun is missing, no fight is silent, and what stops the picture for a moment is over. REST comes while he plays, and rests while he fights.
const JOIN: Array[StringName] = [&"sounds", &"zombies", &"bodies", &"guns", &"smoke", &"trees", &"btr", &"gear", &"city"]
## The files of JOIN, as in `prepare`: they come while the ones before them are built. Without the sounds: their packs come from the page.
const JOIN_FILES: Dictionary[StringName, Array] = {
	&"zombies": ["flat models/zombies_gore.glb", "rig models/zombies_thin.glb"], &"bodies": ["body models/chars_f.glb"],
	&"guns": ["flat models/weapons_more.glb", "flat models/arsenal.glb", "flat models/arsenal2.glb"], &"smoke": ["raw models/fx/volumes.png"], &"trees": ["sharp models/trees.glb"], &"btr": ["flat models/btr.glb"],
	&"gear": ["flat models/gear.glb", "flat models/field_kit.glb"], &"city": ["tile city"]}
const HORDE: Array[StringName] = [&"voices", &"rigs"]      ## also in a fight
const REST: Array[StringName] = [&"soil"]
const LOOK_AGAIN := 0.5         ## s

static var waits := OS.has_feature("web")      ## without a page the files are on the disk: each module takes them in its `setup`
var fights := Callable()        ## -> bool: he fights now (module `zombies`)
var _line: Array[StringName] = []
var _whose := &""               ## the turn that runs
var _missing := JOIN.duplicate()
var _look_in := 0.0
var _is_open := false
signal _moved

var sign: AppSign               ## without a page: the stop screen and the lines about a part that stopped; null = nothing to tell

var _callbacks: Dictionary[int, JavaScriptObject] = {}
var _next := 0

var _early := {}
signal _came(key: String)
signal _arrived(id: int, bytes: PackedByteArray)


func _ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").formats(JSON.stringify(Pack.formats()))


## All modules are there: the line begins, beside the driver, which makes the programs of the first picture for some seconds.
func open_line() -> void:
	_is_open = true
	var next: Array[String] = []
	for title: StringName in JOIN:
		if title in _missing:
			next.append_array(JOIN_FILES.get(title, []))
	prepare(next)
	_moved.emit.call_deferred()


## Waits until the files of the first picture are there and all before `title` are done. The caller ends its turn with `over`, also after a fault.
func turn(title: StringName) -> void:
	if not waits:
		return
	_line.append(title)
	while _whose or not _may(title):
		await _moved
	_line.erase(title)
	_whose = title


func over(title: StringName) -> void:
	_missing.erase(title)
	pass_on(title)


## The next one begins, and `title` goes on beside it. The join still waits for its `over`.
func pass_on(title: StringName) -> void:
	if _whose == title:
		_whose = &""
		_moved.emit.call_deferred()


## All that a player must have before he meets others.
func is_whole() -> bool:
	return not waits or _missing.is_empty()


func _may(title: StringName) -> bool:
	var order := JOIN + HORDE + REST
	if not _is_open or _line.any(func(t: StringName) -> bool: return order.find(t) < order.find(title)):
		return false
	return not title in REST or not fights.is_valid() or not fights.call()


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0 and _line and not _whose:      # the end of a fight has no signal
		_look_in = LOOK_AGAIN
		_moved.emit()


## The page begins with a file that `fetch` takes later: the workers and the network work while the game builds.
func begin(path: String, how := RAW) -> void:
	if not OS.has_feature("web"):
		return
	var key := path + "|" + how
	_early[key] = null
	_early[key] = await _load(path, how)
	_came.emit(key)


## The bytes of `path` ("models/k16.glb"), empty after a fault.
func fetch(path: String, how := RAW) -> PackedByteArray:
	var key := path + "|" + how
	if not _early.has(key):
		return await _load(path, how)
	while _early[key] == null:
		await _came
	var bytes: PackedByteArray = _early[key]
	_early.erase(key)
	return bytes


func _load(path: String, how := RAW) -> PackedByteArray:
	if not OS.has_feature("web"):
		var local := Helper.root().path_join("build/%s" % how).path_join(path.trim_prefix("models/"))
		var has := FileAccess.file_exists(local)
		var read := FileAccess.get_file_as_bytes(local) if has else PackedByteArray()
		if read.is_empty():
			push_error("files: %s %s (tools/models.mjs pull)" % ["nothing in" if has else "no", local])
			if not started and how != SITE:      # as in the page below
				stop(path.get_file())
		return read
	var bytes := await _wait_for(func(done: JavaScriptObject) -> void: JavaScriptBridge.get_interface("kalkune").load(path, how, done))
	if bytes.is_empty() and not started and how != SITE:      # the first page tells of the site by itself and asks again
		stop(path.get_file())
	return bytes


## The start is not possible without `file`: the page says so, with a button that loads it again. Without a page nothing can be
## loaded again: the button ends the app.
func stop(file: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").stop(I18n.text("load.failedReload", {"why": file}))
	else:
		_sign().stop(I18n.text("load.failed", {"why": file}))


## A part of the game stopped for good (Helper): a line with the text `key` stays on the screen. Only without a page.
func warn(key: String) -> void:
	_sign().warn(key)


func _sign() -> AppSign:
	if sign == null:
		sign = AppSign.new()
		sign.ended.connect(get_tree().quit)
		add_child(sign)
	return sign


## The files of the start as "how path" or "tile name", in the order in which the modules take them with `fetch`: they come and are
## unpacked while the site is built. 130 MB one after the other were 25 s of the first visit.
func prepare(list: Array[String]) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").begin(JSON.stringify(list))


## The first picture is there.
func start() -> void:
	started = true
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").started()


func _wait_for(start: Callable) -> PackedByteArray:
	_next += 1
	var id := _next
	_callbacks[id] = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var bytes := PackedByteArray()
		if args[0] == null:
			push_error("files: %s" % args[1])
		else:
			bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(args[0])
		_arrived.emit.call_deferred(id, bytes))
	start.call(_callbacks[id])
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			_callbacks.erase(id)
			return got[1]
	return PackedByteArray()


## The answer of a worker file with its own state (loader.js `call`); empty after a fault and outside of a page.
func ask(worker: String, message: Dictionary) -> PackedByteArray:
	if not OS.has_feature("web"):
		return PackedByteArray()
	return await _wait_for(func(done: JavaScriptObject) -> void:
		JavaScriptBridge.get_interface("kalkune").task(worker, JSON.stringify(message), done))


func json(path: String) -> Variant:
	return JSON.parse_string((await fetch(path)).get_string_from_utf8())
