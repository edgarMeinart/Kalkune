extends Node3D
## The small life of the map (docs/modules.md, "The life of the map"): crows, a cat, a dog, radios, bottles of gas, wells, swings, laundry,
## notes, smoke over chimneys, televisions behind windows, leaves and papers in the wind. `places.json` has the places (tools/life_places.mjs).
##
## What counts in a fight comes from the server: `welcome.life` and `lset` give the states, `lused` a hand at a well or a swing. An old
## server has no such field: then the shared things do not show, and the rest lives on.

const NEAR := 150.0                ## m: a place shows
const NEAR_CROWS := 240.0
const SLACK := 25.0
const LOOK_S := 0.4
const SHARED: Array[String] = ["crows", "cat", "dog", "radio", "gas", "well", "swing"]
const KINDS := {"crows": preload("res://life/flock.gd"), "cat": preload("res://life/runner.gd"), "dog": preload("res://life/runner.gd"), "radio": preload("res://life/radio_set.gd"),
	"gas": preload("res://life/gas_bottle.gd"), "well": preload("res://life/well.gd"), "swing": preload("res://life/swing.gd"), "laundry": preload("res://life/laundry.gd"),
	"note": preload("res://life/note.gd"), "smoke": preload("res://life/chimney.gd")}

var places: Dictionary[int, Dictionary] = {}
var states: Dictionary[int, int] = {}      ## what is not 0
var shown: Dictionary[int, LifeThing] = {}
var on := false                            ## the server knows the life of the map
var models := LifeModels.new()
var page: LifeNotePage
var litter: LifeLitter
var screens: LifeScreens

var _world: World
var _look_in := 0.0


func setup(world: World) -> void:
	_world = world
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for row: Dictionary in (load("res://life/places.json") as JSON).data.list:
		places[int(row.i)] = row
	page = LifeNotePage.new(world)
	add_child(page)
	litter = LifeLitter.new(world, models)
	add_child(litter)
	screens = LifeScreens.new(world)
	add_child(screens)
	var net := world.module(&"net")
	if net:
		net.event.connect(take)
	if Files.waits:
		_load_models()
	else:      # without a page the files are on the disk
		await _load_models()


func _load_models() -> void:
	await Files.turn(&"life")
	await models.load_files(get_tree())
	Files.over(&"life")


func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			on = ev.has("life")
			clear()
			for row: Array in ev.get("life", {}).get("set", []):
				states[int(row[0])] = int(row[1])
		"lset":
			var i := int(ev.i)
			var was: int = states.get(i, 0)
			states[i] = int(ev.v)
			if int(ev.v) == 0:
				states.erase(i)
			if shown.has(i) and was != int(ev.v):
				shown[i].change(int(ev.v), Combat.vec(ev.p) if ev.get("p") else Vector3.INF, int(ev.get("by", 0)))
			elif places.has(i) and int(ev.v) == 2 and places[i].k == "gas":      # a blast is heard from far away
				LifeGasBottle.bang(_world, Combat.vec(places[i].p), false)
		"lused":
			if shown.has(int(ev.i)):
				shown[int(ev.i)].used(int(ev.by))


func clear() -> void:
	states.clear()
	for i: int in shown.keys():
		_drop(i)


func _drop(i: int) -> void:
	shown[i].queue_free()
	shown.erase(i)


func send(ev: Dictionary) -> void:
	var net := _world.module(&"net")
	if net:
		net.send(ev)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0 or not models.ready or not Pace.turn() and _look_in > -1.0:      # with few frames in a second the others take each turn
		return
	_look_in = LOOK_S
	var eye := _world.player.camera.global_position
	var territory := _world.module(&"territory")
	for i: int in places:
		var row := places[i]
		if row.k in SHARED and not on:
			continue
		var at := Combat.vec(row.p)
		var far := eye.distance_to(at)
		var reach := NEAR_CROWS if row.k in ["crows", "smoke"] else NEAR
		if shown.has(i):
			if far > reach + SLACK:
				_drop(i)
		elif far < reach and (territory == null or territory.ready_at(at.x, at.z)):
			var thing: LifeThing = KINDS[row.k].new()
			thing.open(_world, self, row, states.get(i, 0))
			shown[i] = thing
			add_child(thing)
			return      # one in a look: none costs a long frame


func usable(from: Vector3, to: Vector3) -> Dictionary:
	if page.visible:
		return page.usable()
	var best := {}
	for thing: LifeThing in shown.values():
		if thing.position.distance_squared_to(from) > 16.0:
			continue
		var found := thing.usable(from, to)
		if found and (best.is_empty() or found.dist < best.dist):
			best = found
	return best


func stats() -> Dictionary:
	var out := {"on": on, "places": places.size(), "shown": {}, "states": states.duplicate(), "litter": litter.count(), "screens": screens.lit()}
	for thing: LifeThing in shown.values():
		out.shown[thing.kind] = out.shown.get(thing.kind, 0) + 1
	return out
