class_name FxAir
extends Node3D
## What the air carries round the player: the splashes of the rain, drops that fall from the edges of roofs and canopies, leaves, patches of
## fog, the breath in the cold, and the dust in a room where the sun comes in. It is only to look at: each page makes its own.

const RAIN_R := 9.0                ## m round the eye: farther away a splash is no pixel
const SPLASHES := 620.0            ## a second in full rain
const MOST := 24                   ## … in one frame: each is a ray
const EDGES := 26                  ## places that drip
const EDGE_R := 13.0
const EDGE_TOP := 24.0             ## m over the feet
const DRY_UP := 0.45               ## the wetness at which the last drop falls
const LEAF_R := 38.0
const LEAVES: Array[int] = [0xb8791f, 0xa35a17, 0xc99a35, 0x7d4a1c, 0x8f3417, 0xa88a3a]
const SHADE_R := 55.0              ## a tree so far away can take the sun from a window
const WILLOW := 4                  ## one of them at each 4th corner of the shore, so high over the water
const WILLOW_UP := 7.5
const COLD := 0.75                 ## the breath shows by night, at dawn and in wet weather
const BREATH_S := 3.4
const BREATH_FAR := 22.0
const MOTES := 46.0                ## a second, where the sun comes into a room
const MOTE_R := 4.5

var world: World
var fx: Node
var _near: FxParticles             ## drops, leaves, breath
var _rain: FxParticles             ## splashes: so many that they have their own ring, else they push the leaves out
var _shine: FxParticles            ## dust in the sun
var _haze: FxParticles             ## patches of fog
var _edges: Array[Dictionary] = []       ## {at, next, floor}
var _due := {"splash": 0.0, "leaf": 0.0, "mote": 0.0, "fog": 0.0}
var _edge_in := 0.0
var _trees_in := 0.0
var _trees: Array[Vector4] = []    ## the middle of each crown near the player, and its radius
var _breath: Dictionary[int, float] = {}       ## a player, −1 = the own one: s to his next breath
var _gust := 0.0
var _inside := false


func _init(game: World, effects: Node, atlas: Texture2D, volumes: Texture2D) -> void:
	world = game
	fx = effects
	_near = FxParticles.new(900, FxParticles.Look.MIX, atlas, volumes)
	_rain = FxParticles.new(360, FxParticles.Look.MIX, atlas, volumes)
	_shine = FxParticles.new(420, FxParticles.Look.ADD, atlas, volumes)
	_haze = FxParticles.new(90, FxParticles.Look.SMOKE, atlas, volumes)
	for set_: FxParticles in [_near, _rain, _shine, _haze]:
		add_child(set_)


func clear() -> void:
	for set_: FxParticles in [_near, _rain, _shine, _haze]:
		set_.clear()


## For the tools: what there is now.
func told() -> String:
	return "%d places that drip, %d trees, %d particles near, %d in the sun, %d of fog, gust %.2f%s" % [_edges.size(), _trees.size(), _near._used + _rain._used, _shine._used, _haze._used, _gust, ", under a roof" if _inside else ""]


func step(dt: float, light: Color, wind: Vector3) -> void:
	for set_: FxParticles in [_near, _rain, _shine, _haze]:
		set_.step(dt, light, wind)
	var environment := world.module(&"environment")
	if environment == null or environment.rests():
		return
	dt = minf(dt, 0.1)
	var eye := _eye()
	_gust = 0.5 + 0.5 * sin(fx.clock() * 0.37) * sin(fx.clock() * 0.11 + 1.3)
	if Engine.get_process_frames() % 12 == 0:
		_inside = _roof(eye, 40.0) < INF
	if environment.rain > 0.02 and environment._now.snow < 0.6:
		_splashes(dt, eye, environment.rain)
	if environment.wet > DRY_UP:
		_drips(dt, eye, environment.rain, environment.wet)
	else:
		_edges.clear()
	_fall(dt, eye, wind)
	_breathe(dt, eye, environment)
	if _inside and environment.night < 0.6 and environment.sun.light_energy > 0.12:
		_motes(dt, eye, environment)
	elif not _inside and environment.fog > 0.006:
		_fog(dt, eye, environment, wind)


func _eye() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else world.player.global_position


func _ahead() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return -camera.global_basis.z if camera else Vector3.FORWARD


## How often something happened in this frame that happens `rate` times a second.
func _times(what: String, rate: float, dt: float) -> int:
	_due[what] += rate * dt
	var n := int(_due[what])
	_due[what] -= n
	return n


## The height of the roof over `p`, INF = the sky.
func _roof(p: Vector3, most: float) -> float:
	var hit := world.ray(p, p + Vector3.UP * most, Site.LAYER_WORLD)
	return hit.position.y if hit else INF


static func _tint(color: int, k := 1.0) -> float:
	return FxParticles.pack(Soil.linear(color, k))


# ---------------------------------------------------------------- rain

## A place in front of the eye more often than behind it.
func _spot(eye: Vector3, r: float) -> Vector3:
	var a := randf() * TAU
	var ahead := _ahead()
	return eye + Vector3(ahead.x, 0.0, ahead.z) * r * 0.55 + Vector3(cos(a), 0.0, sin(a)) * r * sqrt(randf())


func _splashes(dt: float, eye: Vector3, rain: float) -> void:
	for i in mini(MOST, _times("splash", SPLASHES * rain, dt)):
		var p := _spot(eye, RAIN_R)
		var hit := world.ray(p + Vector3.UP * 14.0, p - Vector3.UP * 9.0, Site.LAYER_WORLD | Site.LAYER_DOORS)
		if hit and hit.normal.y > 0.5:
			_splash(hit.position, randf_range(0.07, 0.17))
			if i % 6 == 0:      # the fine spray over it
				_rain.add(hit.position + Vector3.UP * 0.06, fx.wind() * 0.5, 0.7, 0.25, 0.8, _tint(0xb4bec4), 0.0, FxModule.SMOKE_BOOK, Vector3(1.0, 0.0, 0.0), Color(randf() * 0.6, 0.0, FxParticles.FOREVER, 0.1))


func _splash(at: Vector3, size: float) -> void:
	_rain.add(at + Vector3.UP * size * 0.32, Vector3.ZERO, randf_range(0.14, 0.24), size * 0.45, size, _tint(0xdde6ea, 1.9), 0.0, FxModule.SPLASH, Vector3.ZERO, Color(0.0, 0.0, FxParticles.FOREVER, 0.6))


## A roof near the player gets one more place that drips.
func _look_for_edge(eye: Vector3) -> void:
	var p := _spot(eye, EDGE_R * 0.8)
	p.y = world.player.global_position.y + 1.2
	if world.ray(eye, p, Site.LAYER_WORLD):
		return
	var edge := edge_from(p, Vector3.RIGHT.rotated(Vector3.UP, (randi() % 8) * PI / 4.0))
	if edge == Vector3.INF or _edges.any(func(e: Dictionary) -> bool: return e.at.distance_to(edge) < 0.35):
		return
	var under := world.ray(edge, edge - Vector3.UP * EDGE_TOP * 1.5, Site.LAYER_WORLD)
	if under:
		_edges.append({"at": edge, "next": randf(), "floor": under.position.y})


## The edge of the roof over `p`, from there along `way` at most 3.5 m; INF = no roof, no free way or no sky at its end.
func edge_from(p: Vector3, way: Vector3) -> Vector3:
	var top := _roof(p, EDGE_TOP)
	var dry := 0.0
	var wet := 3.5
	if top == INF or _roof(p + way * wet, EDGE_TOP) < INF or world.ray(p, p + way * wet, Site.LAYER_WORLD):
		return Vector3.INF
	for i in 7:
		var k := (dry + wet) / 2.0
		if _roof(p + way * k, EDGE_TOP) < INF:
			dry = k
		else:
			wet = k
	var edge := p + way * (wet + 0.015)
	return Vector3(edge.x, top, edge.z)


func _drips(dt: float, eye: Vector3, rain: float, wet: float) -> void:
	_edge_in -= dt
	if _edge_in <= 0.0:
		_edge_in = 0.07
		for i in 3 if _edges.size() < EDGES else 0:
			_look_for_edge(eye)
		for i in range(_edges.size() - 1, -1, -1):
			if _edges[i].at.distance_to(eye) > EDGE_R + EDGE_TOP * 0.5:
				_edges.remove_at(i)
	for e in _edges:
		if e.has("lands"):
			e.lands -= dt
			if e.lands <= 0.0:
				_splash(Vector3(e.at.x, e.floor, e.at.z), randf_range(0.09, 0.15))
				e.erase("lands")
		e.next -= dt
		if e.next > 0.0:
			continue
		e.next = randf_range(0.12, 0.5) if rain > 0.05 else randf_range(0.8, 3.5) / maxf(0.1, wet - DRY_UP + 0.1)
		var lies := FxParticles.landing(0.0, e.at.y - e.floor, 0.05, 1.0)
		_near.add(e.at, Vector3(0.0, -0.01, 0.0), lies, 0.028, 0.028, _tint(0xd8e2e8, 1.9), 0.0, FxModule.DROP | FxParticles.HOLD, Vector3(0.05, 1.0, 0.45), Color(0.0, 0.0, FxParticles.FOREVER, 0.8))
		if not e.has("lands"):
			e.lands = lies


# ---------------------------------------------------------------- leaves, fog

func _fall(dt: float, eye: Vector3, wind: Vector3) -> void:
	_trees_in -= dt
	if _trees_in <= 0.0:
		_trees_in = 2.0
		_look_for_trees(eye)
	if _trees.is_empty() or _inside:
		return
	for i in _times("leaf", (10.0 + 36.0 * _gust * wind.length()) * minf(1.0, _trees.size() / 3.0), dt):
		var crown := _trees[0]
		for k in 3:      # most of them from the near trees: a leaf 30 m away is 2 pixels
			var other := _trees.pick_random() as Vector4
			if k == 0 or Vector2(other.x - eye.x, other.z - eye.z).length() < Vector2(crown.x - eye.x, crown.z - eye.z).length():
				crown = other
		if crown.w > 0.0:      # below 0: a conifer
			var a := randf() * TAU
			var p := Vector3(crown.x + cos(a) * crown.w * 0.9, crown.y + randf_range(-0.5, 0.5) * crown.w, crown.z + sin(a) * crown.w * 0.9)
			var ground := world.ray(p, p - Vector3.UP * 30.0, Site.LAYER_WORLD)
			if ground:
				_leaf(p, wind * randf_range(0.6, 1.3) * (0.5 + _gust), ground.position.y + 0.015)
	# a gust lifts some of those that lie
	if _gust > 0.8 and randf() < dt * 1.6:
		var p := _spot(eye, 10.0)
		var ground := world.ray(p + Vector3.UP * 3.0, p - Vector3.UP * 6.0, Site.LAYER_WORLD)
		if ground and ground.surface == "grass":
			for i in randi_range(2, 6):
				_leaf(ground.position + Vector3(randf_range(-0.7, 0.7), 0.05, randf_range(-0.7, 0.7)), wind * randf_range(1.2, 2.2) + Vector3.UP * randf_range(0.5, 1.4), ground.position.y + 0.015)


func _look_for_trees(eye: Vector3) -> void:
	_trees.clear()
	var far := SHADE_R if _inside else LEAF_R
	var plants := world.module(&"plants")
	if plants and plants.get("trees"):
		for t: Object in plants.trees.near(eye.x, eye.z, far):
			if not t.down:
				var crown: Vector2 = plants.trees.crown(t)
				var at: Vector3 = t.point(crown.y)
				_trees.append(Vector4(at.x, at.y, at.z, -crown.x if plants.trees.conifer(t) else crown.x))
	# the willows round the pond are one model
	var ring: Array = world.meta.get("pond", {}).get("poly", [])
	for i in range(0, ring.size(), WILLOW):
		var at := Vector3(ring[i][0], float(world.meta.pond.water) + WILLOW_UP, ring[i][1])
		if at.distance_to(eye) < far:
			_trees.append(Vector4(at.x, at.y, at.z, 3.5))


func _leaf(p: Vector3, v: Vector3, lies_at: float) -> void:
	const DRAG := 1.4
	const FALL := 0.12
	var lies := FxParticles.landing(v.y, maxf(0.0, p.y - lies_at), DRAG, FALL)
	# the air carries it: without drag in the sum its way would end at once, so the wind is in its start speed
	_near.add(p, Vector3(v.x * DRAG * minf(lies, 3.0), v.y, v.z * DRAG * minf(lies, 3.0)), lies + randf_range(3.0, 7.0), 0.11, 0.11, _tint(LEAVES.pick_random(), 1.6), 0.0, FxModule.LEAF | FxParticles.HOLD,
		Vector3(DRAG, FALL, 0.0), Color(randf() * TAU, randf_range(-2.5, 2.5), lies, 1.0))


## Slow banks low over the ground: the fog of the engine is even, and nothing in it moves.
func _fog(dt: float, eye: Vector3, environment: Node, wind: Vector3) -> void:
	var k := clampf(environment.fog / 0.05, 0.0, 1.0)
	for i in _times("fog", 1.0 + 3.0 * k, dt):
		var p := _spot(eye, 34.0)
		if Vector2(p.x - eye.x, p.z - eye.z).length() < 9.0:
			continue
		var ground := world.ray(p + Vector3.UP * 6.0, p - Vector3.UP * 12.0, Site.LAYER_WORLD)
		if ground.is_empty():
			continue
		var wide := randf_range(7.0, 13.0)
		var haze: Vector3 = environment.fog_color * 1.12 / maxf(0.05, fx.ambient().r)
		var color := FxParticles.pack(Color(haze.x, haze.y, haze.z))
		_haze.add(ground.position + Vector3.UP * wide * 0.16, wind * 0.5, randf_range(9.0, 15.0), wide, wide * 1.3, color, color, FxParticles.VEIL, Vector3.ZERO, Color(randf() * TAU, randf(), 1.0, 0.1 + 0.2 * k))


# ---------------------------------------------------------------- breath, dust

func _breathe(dt: float, eye: Vector3, environment: Node) -> void:
	var cold: float = maxf(environment.night, maxf(environment.rain * 0.8, clampf(environment.fog * 25.0, 0.0, 1.0)))
	if cold < 0.3 or _inside and cold < COLD:
		return
	var weapons := world.module(&"weapons")
	if weapons == null or weapons.alive:
		_breath_of(-1, dt, eye - Vector3.UP * 0.13, _ahead(), world.player.velocity, cold * (0.35 if _inside else 1.0))
	var players := world.module(&"players")
	for p: Dictionary in players.living() if players else []:
		var mouth: Vector3 = p.feet + Vector3.UP * (0.35 if p.prone else 1.1 if p.crouched else 1.6)
		if p.seat.is_empty() and mouth.distance_to(eye) < BREATH_FAR:
			_breath_of(p.id, dt, mouth, Vector3(-sin(p.yaw) * cos(p.pitch), sin(p.pitch), -cos(p.yaw) * cos(p.pitch)), p.velocity, cold)


func _breath_of(id: int, dt: float, mouth: Vector3, way: Vector3, moves: Vector3, much: float) -> void:
	var fast := clampf(moves.length() / 6.0, 0.0, 1.0)
	var left: float = _breath.get(id, randf() * BREATH_S) - dt
	if left > 0.0:
		_breath[id] = left
		return
	_breath[id] = lerpf(BREATH_S, 1.1, fast) * randf_range(0.85, 1.15)
	for i in 4:
		_near.add(mouth + way * 0.25, moves * 0.8 + way * randf_range(0.5, 1.1) + Vector3(0, 0.06, 0) + fx._any() * 0.07, randf_range(0.9, 1.6), 0.04, randf_range(0.22, 0.4), _tint(0xd8dde0, 1.2), 0.0, FxModule.SMOKE_BOOK,
			Vector3(2.2, -0.012, 0.0), Color(randf_range(-0.4, 0.4), 0.1, FxParticles.FOREVER, much * randf_range(0.035, 0.07) * (0.7 if id < 0 else 1.6)), i * 0.09)


## Dust shows only where the sun meets it: together the bright grains and their faint glow draw the shaft of each window.
func _motes(dt: float, eye: Vector3, environment: Node) -> void:
	var sun: Vector3 = environment.sun.global_basis.z
	if sun.y < 0.03:
		return
	var color: Color = environment.sun.light_color.srgb_to_linear() * environment.sun.light_energy
	for i in _times("mote", MOTES * 6.0, dt):
		var p := eye + _ahead() * 1.6 + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.45), randf_range(-1, 1)) * MOTE_R
		if p.distance_to(eye) < 0.8 or _in_a_crown(p, sun) or world.ray(p, p + sun * 60.0, Site.LAYER_WORLD) or world.ray(eye, p, Site.LAYER_WORLD):
			continue
		var drift := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.5), randf_range(-1, 1)) * 0.045
		_shine.add(p, drift, randf_range(3.0, 6.0), 0.005, 0.005, FxParticles.pack(color * 1.4), 0.0, FxModule.GLOW | FxParticles.BREATHES, Vector3.ZERO, Color(0.0, 0.0, FxParticles.FOREVER, 1.0))
		if i % 2 == 0:
			_shine.add(p, drift * 0.3, randf_range(2.5, 4.0), 0.5, 0.6, FxParticles.pack(color * 0.03), 0.0, FxModule.GLOW | FxParticles.BREATHES, Vector3.ZERO, Color(0.0, 0.0, FxParticles.FOREVER, 1.0))


## A crown stands between `p` and the sun.
func _in_a_crown(p: Vector3, sun: Vector3) -> bool:
	for c in _trees:
		if World.off_the_way(Vector3(c.x, c.y, c.z), p, sun, 70.0) < c.w * c.w * 0.7:
			return true
	return false
