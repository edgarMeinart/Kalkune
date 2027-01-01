class_name Ambience
extends Node
## The sounds of the place that no player makes: the wind in the groups of trees near the ears and the birds in them, an owl
## and dogs at night, the roads far away and single cars on them, the shore, the stream, and the flats: a TV, a radio, talk,
## dishes, a baby behind the doors of the stair hall and through the lit windows in the evening. A flat door that opens
## hushes the flat. Each client has its own birds and neighbours.
## Late October: the trees are bare, so the wind whistles in them and their stems creak. The trains run on the real line (the
## rails of the map). In a house the room, the stair hall and the cellar have a tone of their own, the frame creaks and the pipes
## knock, and the rain is heard on the roof, on the pane and in the gutter.

const TICK := 0.25                ## s: a look at the place of the ears
const HUSH := 90.0                ## s: a flat stays silent after its door was open
const FADE := 1.5
const HUSHED := 0.2               ## the part of the volume that is left in the silence before an assault: −14 dB
const HUSH_FADE := 0.8
const FLAT_RANGE := 18.0          ## m: the flat doors that the ears hear
const FLAT_LOOPS := 4             ## the loudest flats have their TV or music, the others only events
## The way through a closed flat door [Hz, volume]: on the floor of the ears, 1 and 2 floors away; through the wall of a flat.
const HALL_WAYS: Array[Array] = [[520.0, 0.75], [380.0, 0.35], [300.0, 0.15]]
const WALL_WAY: Array[float] = [280.0, 0.3]
const STOREY := 2.8
const WINDOW_RANGE := 32.0        ## lit windows in the evening
const WINDOW_COUNT := 3
const WINDOW_WAY: Array[float] = [1100.0, 0.45]
const EVENING: Array[float] = [16.5, 1.0]
const TREE_RANGE := 70.0          ## m; m of a group; loops; trees of a group: least, full volume
const TREE_CELL := 16.0
const TREE_SLOTS := 3
const TREE_LEAST := 4.0
const TREE_FULL := 20.0
const BIRD_RATE := 7.0            ## calls a minute: in a full group by day, far away, an owl at night
const BIRD_FAR := 2.5
const OWL_RATE := 0.6
const BIRDS := [["bird_crow", 0.3], ["bird_jackdaw", 0.2], ["bird_magpie", 0.15], ["bird_tit", 0.2], ["bird_sparrow", 0.15]]
const SHORE_RANGE := 80.0
const SHORE_BIG := 60.0           ## m: a larger water has waves, a pond this part of them
const SHORE_SMALL := 0.35
const STREAM_RANGE := 32.0
const STREAM_FULL := 0.75         ## m/s of the full volume
const WIND: Dictionary[String, float] = {"clear": 0.3, "cloudy": 0.45, "overcast": 0.5, "drizzle": 0.55, "rain": 0.8, "fog": 0.12, "sleet": 0.85}
const TRAFFIC: Dictionary[String, float] = {"main": 1.0, "street": 0.3}
const CAR_EVERY := 25.0           ## s between cars at full traffic
const CAR_SPEED := 13.0
const CAR_NEAR := 40.0
const CAR_FAR := 450.0
const DOG_RATE := 1.2
const GROVE_LOOPS: Array[String] = ["wind_bare_loop", "wind_trees_loop", "wind_bare_loop"]      ## of the slots: most trees have no leaves
const CREAK_RATE := 2.2           ## creaks of a full group in a minute of full wind
const PECK_RATE := 0.25
const KNOCK_RATE := 1.0           ## a loose sheet of a roof in a minute of full wind
const ROOSTER: Array[float] = [5.0, 9.5, 0.8]      ## hours, calls a minute
const TRAIN_EVERY := 420.0        ## s between trains, on the average
const TRAIN_FAR := 3200.0         ## m: a line farther away than this is not heard
const TRAIN_SPEED := 14.0
const HOUSE_RATE: Array[float] = [0.7, 2.0]      ## creaks of a house in a minute: by day, at night
const PIPE_RATE := 0.5
const STAIRS_RATE := 0.3          ## a minute: somebody goes up or down in the stair hall
const DROP_RATE := 7.0            ## drops in a cellar
const TONES: Dictionary[String, String] = {"room": "room_tone_loop", "stair": "stair_tone_loop", "cellar": "cellar_tone_loop"}
const ROOF_NEAR := 5.0            ## m from the ears to the roof: the rain on it is heard
const PANE_NEAR := 7.0
const GUTTER_NEAR := 18.0
## The traffic of each hour (0..1): night, the morning rush, the day, the evening rush, the evening.
const HOURS: Array[float] = [0.08, 0.05, 0.05, 0.05, 0.1, 0.3, 0.7, 1, 1, 0.75, 0.6, 0.6, 0.65, 0.6, 0.6, 0.7, 0.9, 1, 0.9, 0.65, 0.45, 0.3, 0.2, 0.12]
const EVENTS_DAY := 2.2           ## events of a flat in a minute
const EVENTS_LATE := 0.6

class Flat:
	extends RefCounted
	var key: String
	var units: Array = []
	var door: Site.Door
	var hall := ""
	var at := Vector3.ZERO
	var floor_y := 0.0
	var hush := 0.0
	var voice: Voice
	var title := ""
	var lives: bool
	var baby: bool
	var dog: bool
	var kids: bool
	var quarrel: bool

class Pane:
	extends RefCounted
	var at: Vector3
	var lamp: Object
	var flat: Flat
	var kitchen: bool
	var voice: Voice
	var title := ""
	var key := ""

class Grove:
	extends RefCounted
	var voice: Voice
	var at := Vector3.ZERO
	var weight := 0.0
	var trees: Array[Vector3] = []
	var on := false

var _works: Array[Callable] = []      ## of the look at the place: one of them in a frame
var heard := {"flats": 0, "windows": 0, "groups": 0}
var events: Dictionary[String, int] = {}
var flats: Dictionary[String, Flat] = {}
var wind := 0.4

var _world: World
var _audio: Node
var _lamps: Node
var _door_flats: Array[Flat] = []
var _panes: Array[Pane] = []
var _halls: Dictionary[int, String] = {}      ## stair lamp -> its hall
var _trees: Dictionary[Vector2i, PackedVector3Array] = {}
var _willows := PackedVector3Array()
var _roads: Array[Array] = []                 ## [from, to, class]
var _shores: Array[Dictionary] = []
var _groves: Array[Grove] = []
var _road_voices: Dictionary[String, Array] = {"main": [null, Vector3.ZERO, INF], "street": [null, Vector3.ZERO, INF]}
var _car_roads: Array[Array] = []
var _shore: Voice
var _brook: Voice
var _wind: Voice
var _ready := false
var _clock := 0.0
var _wait := 0.0
var _second := 0.0
var _next_car := 5.0
var _last_event := 0.0
var _rails: Array[Array] = []                 ## [from, to]
var _gutters := PackedVector3Array()          ## the downpipes beside the street doors
var _next_train := 60.0
var _tone: Voice
var _tone_of := ""
var _on_roof: Voice
var _on_pane: Voice
var _on_leaves: Voice
var _in_gutter: Voice
var _room := ""                               ## room, stair, cellar; "" = the open air
var _roof := INF                              ## m from the ears to the roof above them
var _loops: Array[Voice] = []
var _hush_left := 0.0


func setup(world: World, audio: Node) -> void:
	_world = world
	_audio = audio
	for i in TREE_SLOTS:
		_groves.append(Grove.new())


## A number 0..1 of the parts (FNV-1a with a final mix): the same flat has the same habits on each client.
static func habit(parts: Array) -> float:
	var h := 2166136261
	for c in "|".join(parts.map(func(p: Variant) -> String: return str(p))).to_utf32_buffer().to_int32_array():
		h = ((h ^ c) * 16777619) & 0xFFFFFFFF
	h ^= h >> 15
	h = (h * 0x2c1b3c6d) & 0xFFFFFFFF
	h ^= h >> 12
	return h / 4294967296.0


static func _choose(list: Array) -> String:
	var sum := 0.0
	for e: Array in list:
		sum += e[1]
	var x := randf() * sum
	for e: Array in list:
		x -= e[1]
		if x < 0.0:
			return e[0]
	return list[-1][0]


# ---------------------------------------------------------------- what is there

## The map module comes after this one: the first tick finds all.
func _find() -> void:
	_ready = true
	var places: Places = _world.module(&"map").places
	var meta := _world.meta
	for t: Array in meta.trees.list:
		_add_tree(Vector3(t[1], t[2], t[3]))
	for node in _world.site.get_children():
		if node is MeshInstance3D and String(node.name).contains("pond_leaves"):
			var points: PackedVector3Array = (node as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, points.size(), 97):
				_willows.append(points[i])
	for r: Dictionary in places.town.roads:
		if TRAFFIC.has(r.cls):
			for i in range(0, r.pts.size() - 3, 2):
				_roads.append([Vector2(r.pts[i], r.pts[i + 1]) / 10.0, Vector2(r.pts[i + 2], r.pts[i + 3]) / 10.0, r.cls])
	for r: Dictionary in places.town.get("rails", []):
		for i in range(0, r.pts.size() - 3, 2):
			_rails.append([Vector2(r.pts[i], r.pts[i + 1]) / 10.0, Vector2(r.pts[i + 2], r.pts[i + 3]) / 10.0])
	for d in _world.site.doors:
		if d.kind == "entrance":
			_gutters.append(d.closed * d.box.get_center() + d.closed.basis.x.normalized() * 2.4)
	for w: Dictionary in places.town.water:
		for ring: Array in w.rings:
			var line := PackedVector2Array()
			for i in range(0, ring.size(), 2):
				line.append(Vector2(ring[i], ring[i + 1]) / 10.0)
			_add_shore(line, w.level)
	var pond := PackedVector2Array()
	for p: Array in meta.pond.poly:
		pond.append(Vector2(p[0], p[1]))
	_add_shore(pond, meta.pond.water)
	_lamps = _world.module(&"lamps")
	if _lamps:
		_find_flats()


func _add_tree(at: Vector3) -> void:
	var key := Vector2i(floori(at.x / TREE_CELL), floori(at.z / TREE_CELL))
	if not _trees.has(key):
		_trees[key] = PackedVector3Array()
	_trees[key].append(at)


func _add_shore(line: PackedVector2Array, level: float) -> void:
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	_shores.append({"line": line, "level": level, "box": box, "waves": 1.0 if box.size.length() > SHORE_BIG else SHORE_SMALL})


func _find_flats() -> void:
	for l: Object in _lamps.lamps:
		if l.stair:
			_halls[l.i] = "%d:%s" % [l.h, l.sec]
		if not l.apt:
			continue
		var key := "%d:%s" % [l.h, l.apt]
		if flats.has(key):
			continue
		var f := Flat.new()
		f.key = key
		f.lives = habit([key, "lives"]) >= 0.1
		f.baby = habit([key, "baby"]) < 0.08
		f.dog = habit([key, "dog"]) < 0.12
		f.kids = habit([key, "kids"]) < 0.2
		f.quarrel = habit([key, "quarrel"]) < 0.1
		flats[key] = f
	for u: Object in _lamps.units:
		if u.type == "flat" and u.lamps.size():
			var l: Object = _lamps.lamps[u.lamps[0]]
			if flats.has("%d:%s" % [l.h, l.apt]):
				flats["%d:%s" % [l.h, l.apt]].units.append(u)
	# the flat behind each flat door: the side of the leaf whose point is in a room of a flat
	for d in _world.site.doors:
		if d.kind != "apt_door":
			continue
		var middle := d.closed * d.box.get_center()
		var normal := d.closed.basis.z.normalized()
		if d.box.size.x < d.box.size.z:
			normal = d.closed.basis.x.normalized()
		for side: float in [1.0, -1.0]:
			var f := _flat_at(middle + normal * 0.6 * side)
			if f == null or f.door or _flat_at(middle - normal * 0.6 * side) == f:
				continue
			f.door = d
			f.hall = _hall_at(middle - normal * 0.6 * side)
			f.at = middle + normal * 1.2 * side + Vector3(0, 0.5, 0)      # behind the door, at the height of a head
			f.floor_y = middle.y - 1.05
			_door_flats.append(f)
			break
	for w: Dictionary in _lamps.windows():
		for i: int in _lamps.lamp_at(w.at + w.n * 1.2):
			var l: Object = _lamps.lamps[i]
			if l.apt:
				var p := Pane.new()
				p.at = w.at + w.n * 0.3
				p.lamp = l
				p.flat = flats.get("%d:%s" % [l.h, l.apt])
				p.kitchen = w.kitchen
				_panes.append(p)
				break


func _flat_at(p: Vector3) -> Flat:
	for i: int in _lamps.lamp_at(p):
		var l: Object = _lamps.lamps[i]
		if l.apt:
			return flats.get("%d:%s" % [l.h, l.apt])
	return null


func _hall_at(p: Vector3) -> String:
	for i: int in _lamps.lamp_at(p):
		if _halls.has(i):
			return _halls[i]
	return ""


# ---------------------------------------------------------------- the flats

## What the flat does at the hour `t` of the day number `day`: {loop, late, kitchen}, {} = nobody or asleep.
func mood(f: Flat, t: float, day: int) -> Dictionary:
	var lit := f.units.any(func(u: Object) -> bool: return u.on)
	if not lit and (not f.lives or t < 8.5 or t >= 22.5 or habit([f.key, day, "home"]) >= 0.55):
		return {}
	var late := t >= 23.0 or t < 6.5
	var h := habit([f.key, day, floori(t)])      # the loop changes each hour
	var loop := ""
	if t >= 9.0 and t < 19.0 and h < 0.07:
		loop = "flat_vacuum_loop"
	elif t >= 8.0 and t < 21.0 and h < 0.15:
		loop = "flat_wash_loop"
	elif h < (0.5 if t >= 17.0 or t < 1.0 else 0.3):
		loop = "flat_tv_loop"
	elif h < 0.62 and not late:
		loop = "flat_music_loop"
	return {"loop": loop, "late": late, "kitchen": not lit or f.units.any(func(u: Object) -> bool: return u.on and u.room == "kitchen")}


func _quiet(o: Object, fade := FADE) -> void:
	if o.voice:
		o.voice.stop(fade)
	o.voice = null
	o.title = ""


## The loop `title` of a flat or a window at its volume and cut-off; "" stops it.
func _keep(o: Object, title: String, at: Vector3, way: Array) -> void:
	if o.title != title:
		_quiet(o)
	if title == "":
		return
	if o.voice == null or not o.voice.is_playing():
		o.voice = _loop(title, at, {"loop": true, "volume": way[1], "cut": way[0], "fade": FADE, "rate": 0.96 + 0.08 * habit([o.key, title])})
		o.title = title if o.voice else ""
	else:
		o.voice.set_mix(way[1], way[0], 1.0)


func _update_flats(ears: Vector3, t: float, day: int) -> void:
	var own := _flat_at(ears)
	var hall := "" if own else _hall_at(ears)
	var inside: bool = _audio.inside
	var feet := ears.y - 1.6
	heard.flats = 0
	heard.windows = 0
	for f in _door_flats:
		if f.door.angle != 0.0:
			f.hush = _clock + HUSH
	if own:
		own.hush = _clock + HUSH
	# behind the flat doors: the doors of the stair hall of the ears, or the flats next to the flat of the ears
	var near: Array[Array] = []
	for f in _door_flats:
		var d := f.at.distance_to(ears)
		var way: Array = []
		if inside and d < FLAT_RANGE and f != own:
			var floors := roundi(absf(f.floor_y - feet) / STOREY)
			if own:
				way = WALL_WAY if floors == 0 and d < 9.0 else []
			elif hall and f.hall == hall and floors < HALL_WAYS.size():
				way = HALL_WAYS[floors]
		var m := mood(f, t, day) if way and f.hush < _clock else {}
		if m:
			near.append([f, m, way, f.at, way[1] / (1.0 + d / 3.0)])
		else:
			_quiet(f, HUSH_FADE if f.hush >= _clock else FADE)
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[4] > b[4])
	for k in near.size():
		_keep(near[k][0], near[k][1].loop if k < FLAT_LOOPS else "", near[k][3], near[k][2])
	heard.flats = near.size()
	# through the windows of the lit rooms, from the yard in the evening
	var lit: Array[Array] = []
	if not inside and (t >= EVENING[0] or t < EVENING[1]):
		for w in _panes:
			var d := w.at.distance_to(ears)
			if d < WINDOW_RANGE and w.lamp.lit and w.flat and w.flat.hush < _clock:
				lit.append([d, w])
		lit.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen: Dictionary[Pane, bool] = {}
	for row in lit.slice(0, WINDOW_COUNT):
		chosen[row[1]] = true
	for w in _panes:
		var m := mood(w.flat, t, day) if chosen.has(w) else {}
		if m.is_empty():
			if w.voice:
				_quiet(w)
			continue
		w.key = w.flat.key
		_keep(w, m.loop if m.loop in ["flat_tv_loop", "flat_music_loop"] else "", w.at, WINDOW_WAY)
		near.append([w.flat, m.merged({"kitchen": m.kitchen or w.kitchen, "window": true}, true), WINDOW_WAY, w.at])
		heard.windows += 1
	# talk, dishes, a dog ... of the flats that the ears hear, one at a time
	if near.is_empty() or _clock - _last_event < 0.7:
		return
	for row in near:
		if randf() > (EVENTS_LATE if row[1].late else EVENTS_DAY) / 60.0 * TICK:
			continue
		_once(_choose(_flat_events(row[0], row[1], t)), row[3], {"volume": row[2][1], "cut": row[2][0], "rate": randf_range(0.95, 1.05)})
		_last_event = _clock
		return


static func _flat_events(f: Flat, m: Dictionary, t: float) -> Array:
	var out := [["flat_talk", 4.0], ["flat_laugh", 1.5], ["flat_thump", 1.0], ["flat_cough", 0.8], ["flat_flush", 0.6], ["flat_tap", 1.2]]
	if not m.get("window", false):
		out.append_array([["flat_steps", 2.5], ["flat_door", 0.8]])
	if m.kitchen:
		out.append(["flat_dishes", 2.0])
	if f.baby:
		out.append(["flat_baby", 3.0])
	if f.dog:
		out.append(["flat_dog", 2.0])
	if f.kids and t < 21.5 and t > 8.0:
		out.append(["flat_kids", 3.0])
	if f.quarrel and (t > 18.0 or t < 1.0):
		out.append(["flat_argue", 2.0])
	return out


func _once(title: String, at: Vector3, options: Dictionary) -> void:
	if _hush_left > 0.0:
		return
	if _audio.voice(title, at, options):
		events[title] = events.get(title, 0) + 1


# ---------------------------------------------------------------- nature and roads

## A loop of the open air that follows the ears: started, moved or stopped by its volume.
func _follow(v: Voice, title: String, at: Vector3, level: float, least: float, rate := 1.0, glide := 2.0) -> Voice:
	if level < least:
		if v:
			v.stop(3.0)
		return null
	if v == null or not v.is_playing():
		return _loop(title, at, {"loop": true, "volume": level, "fade": 3.0, "outdoor": true, "rate": rate})
	v.move(at, glide)
	v.set_mix(level, 20000.0, maxf(2.0, glide))
	return v


## The densest groups of trees round the ears. Each group keeps the voice that was nearest to it: the loops glide.
func _update_trees(ears: Vector3) -> void:
	var groups: Array[Array] = []
	var plants := _world.module(&"plants")
	var more: PackedVector3Array = plants.trees_near(ears.x, ears.z, TREE_RANGE) if plants and plants.has_method("trees_near") else PackedVector3Array()
	var cells: Dictionary[Vector2i, Array] = {}
	var add := func(p: Vector3, weight: float) -> void:
		var key := Vector2i(floori(p.x / TREE_CELL), floori(p.z / TREE_CELL))
		if not cells.has(key):
			cells[key] = [Vector3.ZERO, 0.0, [] as Array[Vector3]]
		cells[key][0] += p * weight
		cells[key][1] += weight
		if cells[key][2].size() < 8:
			cells[key][2].append(p)
	if more:
		for p in more:
			add.call(p, 1.0)
	else:
		var reach := ceili(TREE_RANGE / TREE_CELL)
		var middle := Vector2i(floori(ears.x / TREE_CELL), floori(ears.z / TREE_CELL))
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				for p in _trees.get(middle + Vector2i(x, z), PackedVector3Array()):
					if Vector2(p.x - ears.x, p.z - ears.z).length() < TREE_RANGE:
						add.call(p, 1.0)
	for p in _willows:
		if Vector2(p.x - ears.x, p.z - ears.z).length() < TREE_RANGE:
			add.call(p - Vector3(0, 8, 0), 0.25)
	for c: Array in cells.values():
		if c[1] >= TREE_LEAST:
			var at: Vector3 = c[0] / c[1]
			groups.append([c[1] / (1.0 + Vector2(at.x - ears.x, at.z - ears.z).length() / 25.0), at, c[1], c[2]])
	groups.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var free := _groves.duplicate()
	for g in _groves:
		g.on = false
	heard.groups = mini(TREE_SLOTS, groups.size())
	for row in groups.slice(0, TREE_SLOTS):
		var best: Grove = null
		var bd := INF
		for g: Grove in free:
			var d := g.at.distance_squared_to(row[1]) if g.voice else 1e12
			if d < bd:
				bd = d
				best = g
		free.erase(best)
		best.on = true
		best.weight = row[2]
		best.trees.assign(row[3])
		best.at = row[1] + Vector3(0, 5, 0)
	for i in _groves.size():
		var g := _groves[i]
		g.voice = _follow(g.voice, GROVE_LOOPS[i], g.at, wind * minf(1.0, g.weight / TREE_FULL) if g.on else 0.0, 0.001, randf_range(0.9, 1.1))


## The nearest point of each kind of road, and the roads for single cars.
func _update_roads(ears: Vector3, level: float) -> void:
	var p := Vector2(ears.x, ears.z)
	for s: Array in _road_voices.values():
		s[2] = INF
	_car_roads.clear()
	for r in _roads:
		var near := Geometry2D.get_closest_point_to_segment(p, r[0], r[1])
		var d := near.distance_to(p)
		var s: Array = _road_voices[r[2]]
		if d < s[2]:
			s[2] = d
			s[1] = Vector3(near.x, 1, near.y)
		if d > CAR_NEAR and d < CAR_FAR and r[0].distance_squared_to(r[1]) > 400.0:
			_car_roads.append(r)
	for title in _road_voices:
		var s: Array = _road_voices[title]
		# near a road its far hum gives way to the single cars
		s[0] = _follow(s[0], "traffic_far_loop", s[1], level * TRAFFIC[title] * smoothstep(20.0, 90.0, s[2]), 0.01, 1.0, 3.0)


## The nearest point of a shore; over the water the waves are right below the ears.
func _update_shore(ears: Vector3) -> void:
	var p := Vector2(ears.x, ears.z)
	var best := SHORE_RANGE
	var at := Vector3.ZERO
	var waves := 0.0
	for s in _shores:
		if not (s.box as Rect2).grow(best).has_point(p):
			continue
		var line: PackedVector2Array = s.line
		if Geometry2D.is_point_in_polygon(p, line):
			at = Vector3(p.x, s.level, p.y)
			waves = s.waves
			break
		for i in line.size():
			var near := Geometry2D.get_closest_point_to_segment(p, line[i], line[(i + 1) % line.size()])
			var d := near.distance_to(p)
			if d < best:
				best = d
				at = Vector3(near.x, s.level, near.y)
				waves = s.waves
	_shore = _follow(_shore, "shore_loop", at, waves * (0.4 + 0.6 * wind), 0.001, 1.0, 1.0)


func _update_stream(ears: Vector3) -> void:
	var territory := _world.module(&"territory")
	var s: Dictionary = territory.stream(ears.x, ears.z, STREAM_RANGE) if territory and territory.has_method("stream") else {}
	var level: float = minf(1.0, s.v / STREAM_FULL) if s and s.kind != "ditch" else 0.0
	_brook = _follow(_brook, "stream_loop", Vector3(s.x, s.y, s.z) if s else Vector3.ZERO, level, 0.15, 1.0, 1.0)


## A car on a road far away: 5 s of its way.
func _pass(level: float) -> void:
	if _car_roads.is_empty():
		return
	var r: Array = _car_roads.pick_random()
	var at: Vector2 = r[0].lerp(r[1], randf())
	var way: Vector2 = (r[1] - r[0]).normalized() * CAR_SPEED * 2.5 * (-1.0 if randf() < 0.5 else 1.0)
	_once("car_pass", Vector3(at.x - way.x, 0.8, at.y - way.y), {"to": Vector3(at.x + way.x, 0.8, at.y + way.y), "outdoor": true,
		"volume": minf(1.0, 0.5 + level) * minf(1.0, TRAFFIC[r[2]] * 2.0), "rate": randf_range(0.9, 1.1)})


func _far(title: String, ears: Vector3, near: float, far: float, up: float) -> void:
	var a := Vector2.from_angle(randf() * TAU) * randf_range(near, far)
	_once(title, ears + Vector3(a.x, up, a.y), {"outdoor": true, "rate": randf_range(0.93, 1.07)})


func _birds(ears: Vector3, day: float, rain: float, t: float) -> void:
	var by_day := smoothstep(0.2, 0.7, day) * (1.0 - 0.85 * minf(1.0, rain))
	var night := day < 0.1 and (t > 18.0 or t < 6.0)
	var now := func(per_minute: float) -> bool: return randf() < per_minute / 60.0 * TICK
	if t > ROOSTER[0] and t < ROOSTER[1] and now.call(ROOSTER[2]):
		_far("rooster_far", ears, 150.0, 600.0, 0.0)
	if now.call(KNOCK_RATE * maxf(0.0, wind - 0.25)):
		_far("metal_knock", ears, 25.0, 110.0, 5.0)
	for g in _groves:
		if not g.on or g.trees.is_empty():
			continue
		var full := minf(1.0, g.weight / TREE_FULL)
		if now.call(CREAK_RATE * full * wind * wind):
			_once("tree_creak", g.trees.pick_random() + Vector3(0, 2.5, 0), {"outdoor": true, "rate": randf_range(0.85, 1.1)})
		if by_day > 0.0 and now.call(PECK_RATE * full * by_day):
			_once("woodpecker", g.trees.pick_random() + Vector3(0, 7, 0), {"outdoor": true, "rate": randf_range(0.95, 1.08)})
		var at: Vector3 = g.trees.pick_random() + Vector3(randf_range(-2, 2), randf_range(4, 9), randf_range(-2, 2))
		if by_day > 0.0 and now.call(BIRD_RATE * full * by_day):
			_once(_choose(BIRDS), at, {"outdoor": true, "rate": randf_range(0.93, 1.07)})
		if night and now.call(OWL_RATE * full / TREE_SLOTS):
			_once("owl", at, {"outdoor": true})
	if by_day > 0.0 and now.call(BIRD_FAR * by_day):
		_far("bird_crow" if randf() < 0.6 else "bird_jackdaw", ears, 60.0, 250.0, 15.0)
	if (t > 19.0 or t < 6.5) and now.call(DOG_RATE):
		_far("dog_far", ears, 150.0, 500.0, 0.0)


## A train on the nearest line: 24 s of its way; before it some of them blow the horn.
func _train(ears: Vector3) -> void:
	var p := Vector2(ears.x, ears.z)
	var best := TRAIN_FAR
	var at := Vector2.ZERO
	var way := Vector2.ZERO
	for r in _rails:
		var near := Geometry2D.get_closest_point_to_segment(p, r[0], r[1])
		var d := near.distance_to(p)
		if d < best and r[0].distance_squared_to(r[1]) > 1.0:
			best = d
			at = near
			way = (r[1] - r[0]).normalized()
	if way == Vector2.ZERO:
		return
	var run := way * TRAIN_SPEED * 12.0 * (-1.0 if randf() < 0.5 else 1.0)
	if randf() < 0.6:
		_once("train_horn", Vector3(at.x - run.x * 2.0, 3, at.y - run.y * 2.0), {"outdoor": true, "rate": randf_range(0.97, 1.03)})
	_once("train_far", Vector3(at.x - run.x, 2, at.y - run.y), {"outdoor": true, "to": Vector3(at.x + run.x, 2, at.y + run.y)})


## Where the ears are in a house: a room, a stair hall, a cellar; "" = the open air.
func _room_of(ears: Vector3) -> String:
	if not _audio.inside:
		return ""
	var places: Places = _world.module(&"map").places
	var feet := ears.y - 1.6
	var meta := _world.meta
	var cellar := feet < -1.6
	if Places.in_any(meta.k18.boxes, ears.x, ears.z):
		cellar = places.level_18(feet) == "B1"
	elif Places.in_any(meta.k14.boxes, ears.x, ears.z):
		cellar = places.level_14(ears.x, ears.z, feet) == "B1"
	elif not (ears.x > -2.0 and ears.x < 66.0 and ears.z > -2.0 and ears.z < 12.0):
		cellar = false
	return "cellar" if cellar else "stair" if _lamps and _hall_at(ears) else "room"


## A loop that fits the place or is silent: `title` at `level`, 0 stops it.
func _hold(v: Voice, title: String, at: Variant, level: float, cut := 20000.0) -> Voice:
	if level <= 0.01:
		if v:
			v.stop(1.5)
		return null
	if v == null or not v.is_playing():
		return _loop(title, at, {"loop": true, "volume": level, "cut": cut, "fade": 2.0})
	if at is Vector3:
		v.move(at, 1.0)
	v.set_mix(level, cut, 1.5)
	return v


## The tone of the room, and the rain on the roof, the pane, the leaves and in the gutter.
func _update_house(ears: Vector3, rain: float) -> void:
	_room = _room_of(ears)
	if _room != _tone_of:
		_tone = _hold(_tone, "", null, 0.0)
		_tone_of = _room
	if _room:
		_tone = _hold(_tone, TONES[_room], null, 1.0)
	var vehicles := _world.module(&"vehicles")
	var in_car: bool = vehicles != null and vehicles.seat_state().get("view", "") == "fp"
	_roof = INF
	if rain > 0.0 and _room in ["room", "stair"]:
		var hit := _world.ray(ears + Vector3(0, 40, 0), ears, Site.LAYER_WORLD)
		_roof = ears.distance_to(hit.position) if hit else INF
	_on_roof = _hold(_on_roof, "rain_roof_loop", null, rain * (0.8 if in_car else 0.9 * clampf(1.3 - _roof / ROOF_NEAR, 0.0, 1.0)), 6000.0 if in_car else 3500.0)
	var pane := Vector3.INF
	var gutter := Vector3.INF
	if rain > 0.0 and _room == "room":
		for w in _panes:
			if w.at.distance_squared_to(ears) < minf(PANE_NEAR * PANE_NEAR, pane.distance_squared_to(ears)):
				pane = w.at
	if rain > 0.0 and _room == "":
		for g in _gutters:
			if g.distance_squared_to(ears) < minf(GUTTER_NEAR * GUTTER_NEAR, gutter.distance_squared_to(ears)):
				gutter = g
	_on_pane = _hold(_on_pane, "rain_pane_loop", pane if pane.is_finite() else ears, rain if pane.is_finite() else 0.0)
	_in_gutter = _hold(_in_gutter, "gutter_loop", gutter if gutter.is_finite() else ears, 0.4 + 0.6 * rain if gutter.is_finite() else 0.0)
	var green := 0.0
	for g in _groves:
		if g.on:
			green = maxf(green, minf(1.0, g.weight / TREE_FULL) * (1.0 - smoothstep(15.0, 45.0, g.at.distance_to(ears))))
	_on_leaves = _hold(_on_leaves, "rain_leaves_loop", null, rain * green if _room == "" and not in_car else 0.0)


## The house itself: its frame cools and creaks, most of all at night and in the wind, the riser knocks, a cellar drips.
func _house(ears: Vector3, night: bool) -> void:
	if _room == "":
		return
	var now := func(per_minute: float) -> bool: return randf() < per_minute / 60.0 * TICK
	var beside := func(up: float) -> Vector3:
		var a := Vector2.from_angle(randf() * TAU) * randf_range(2.5, 7.0)
		return ears + Vector3(a.x, up, a.y)
	if now.call(HOUSE_RATE[1 if night else 0] * (0.6 + wind)):
		_once("house_creak", beside.call(randf_range(0.5, 2.5)), {"volume": randf_range(0.5, 1.0), "rate": randf_range(0.85, 1.1)})
	if now.call(PIPE_RATE * (1.6 if _room == "cellar" else 1.0)):
		_once("house_pipe", beside.call(randf_range(-2.0, 1.5)), {"volume": randf_range(0.4, 1.0), "rate": randf_range(0.92, 1.08)})
	if _room in ["room", "stair"] and now.call(STAIRS_RATE * (0.3 if night else 1.0)):
		_once("flat_stairs", beside.call(2.8 * [-2, -1, 1, 2].pick_random()), {"volume": 1.0 if _room == "stair" else 0.5, "cut": 2500.0 if _room == "stair" else 480.0})
	if _room == "cellar" and now.call(DROP_RATE):
		_once("cellar_drop", beside.call(-1.3), {"volume": randf_range(0.4, 1.0), "rate": randf_range(0.85, 1.15)})


func _loop(title: String, at: Variant, options: Dictionary) -> Voice:
	var v: Voice = _audio.voice(title, at, options)
	if v:
		v._mixed = options.get("volume", 1.0)
		_loops = _loops.filter(func(x: Voice) -> bool: return not x.stopped)
		_loops.append(v)
		if _hush_left > 0.0:
			v.quiet(HUSHED, 0.1)
	return v


## The place falls silent for `seconds` (0 = it is over): the wind and the roads go down in 2 s, no bird and no dog calls.
func hush(seconds: float) -> void:
	_hush_left = seconds
	for v in _loops:
		v.quiet(HUSHED if seconds > 0.0 else 1.0, 2.0)


func _process(delta: float) -> void:
	if _hush_left > 0.0:
		_hush_left -= delta
		if _hush_left <= 0.0:
			hush(0.0)
	_clock += delta
	_wait -= delta
	if _works and _world and Pace.turn():
		(_works.pop_front() as Callable).call()
	if _wait > 0.0 or _world == null or _works or not Pace.turn():
		return
	_wait = TICK
	var map := _world.module(&"map")
	if map == null or map.places == null:
		return
	if not _ready:
		_find()
	var env := _world.module(&"environment")
	var hours: float = env.abs if env else 14.5
	var t := fposmod(hours, 24.0)
	var weather: String = env.weather if env else "drizzle"
	wind += (WIND.get(weather, 0.4) - wind) * 0.02
	var ears: Vector3 = _audio.ears()
	var high := clampf((ears.y - 2.0) / 25.0, 0.0, 1.0)
	var gust := wind * (0.35 + 0.65 * high)
	if _wind:
		_wind.set_mix(gust, 20000.0, 2.0)
	else:
		_wind = _loop("wind_loop", null, {"loop": true, "volume": gust, "fade": 3.0, "outdoor": true})
	var level := HOURS[floori(t)]
	_second -= TICK
	if _second <= 0.0:
		_second = 1.0
		_works = [_update_trees.bind(ears), _update_roads.bind(ears, level), _update_shore.bind(ears), _update_stream.bind(ears), _update_house.bind(ears, env.rain if env else 0.0)]
	_next_car -= TICK
	if _next_car <= 0.0:
		_next_car = -log(1.0 - randf()) * CAR_EVERY / maxf(0.05, level)
		_pass(level)
	_next_train -= TICK
	if _next_train <= 0.0:
		_next_train = 90.0 - log(1.0 - randf()) * TRAIN_EVERY
		_train(ears)
	_house(ears, t > 22.0 or t < 6.0)
	_birds(ears, 1.0 - env.night if env else 1.0, env.rain if env else 0.0, t)
	if _lamps:
		_update_flats(ears, t, floori((hours - 4.0) / 24.0))
