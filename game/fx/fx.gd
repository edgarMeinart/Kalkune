class_name FxModule
extends Node3D
## Shot and blast effects (fx.js, rubble.js, pits.js): marks on the surfaces, dust, chips, sparks, blood, muzzle flashes,
## trails, fire and smoke, electric arcs. The atlases are fx/marks.webp (tools/marks.py), fx/particles.webp (4 x 4 tiles) and
## the flipbooks of fx/blasts.webp (tools/flames.py). `way` is the direction of the shot.

enum { SMOKE, DUST, SPARK, DROP, CHIP, GLITTER, SHARD, GLOW, SPLASH, LEAF, JET_TILE = 11, FLASH_FRONT, FIRE_BOOK = 16, SMOKE_BOOK, DUST_BOOK }
## The tiles of the marks.
enum Mark { PLASTER_A, PLASTER_B, PLASTER_SOFT, BRICK, WOOD_A, WOOD_B, METAL, CERAMIC, ASPHALT, BLOOD_A, BLOOD_B, DROPS, SCORCH, CLOTH, SKIN, SCUFF }
const HOLES: Dictionary[String, Array] = {"plaster": [0, 1], "soft": [2], "brick": [3], "wood": [4, 5], "metal": [6], "tile": [7], "asphalt": [8], "sandbag": [15], "grass": []}
const HOLE_SIZE: Dictionary[String, float] = {"metal": 0.05, "asphalt": 0.08, "sandbag": 0.1}
const PITS: Dictionary[String, int] = {"plaster": 0, "tile": 0, "asphalt": 0, "brick": 1, "wood": 2, "metal": 3}
const DUSTS: Dictionary[String, int] = {"plaster": 0xcfcac0, "soft": 0x6b5d4f, "brick": 0xa3745e, "wood": 0x8a6a48, "metal": 0x8c8c8a, "tile": 0xd8d6d0, "asphalt": 0x5d5d5a, "sandbag": 0xb8a07a, "grass": 0x7a6a55}
const CHIPS: Dictionary[String, int] = {"plaster": 0xe8e4dc, "soft": 0x6b5d4f, "brick": 0x8a3b26, "wood": 0xa07850, "metal": 0x9a9ea2, "tile": 0xf0f0ec, "asphalt": 0x3a3a38, "sandbag": 0xb79a6c, "grass": 0x4a3a28}
const JET := 4.6
const JET_DRAG := 6.0
const MAX_ZAPS := 12
const SKY := Vector3.UP
const HOT := Color(4.2, 5.4, 1.5)          ## the light of burning fuel (linear), × heat_color of the books. More blue, and the picture makes it pink
const EMBER := Color(2.4, 2.3, 0.6)
const WIND := Vector2(0.42, 0.18)         ## m/s: the smoke of a hand flare drifts

var world: World
var marks: FxMarks
var flashes: MuzzleFlash
var soot: FxSoot
var rubble: FxRubble
var _mix: FxParticles
var _add: FxParticles
var _fire: FxParticles
var _smoke: FxParticles
var _flame: FxParticles
var _stains: Array[Dictionary] = []      ## drops on their way to the floor: {t, at, size}
var _zaps: Array[Dictionary] = []
var air: FxAir
var _clock := 0.0
var _open := 1.0                         ## the part of the wind at the blast that is made now: little under a roof


func setup(game: World) -> void:
	world = game
	var images: Dictionary[String, Texture2D] = {}
	for file: String in ["pits.webp", "pits_n.webp"]:
		images[file] = await picture("models/fx/" + file)
		if images[file] == null:
			return
	var volumes := preload("res://fx/blasts.webp")
	var atlas := preload("res://fx/particles.webp")
	_mix = FxParticles.new(2200, FxParticles.Look.MIX, atlas, volumes)
	_add = FxParticles.new(2000, FxParticles.Look.ADD, atlas, volumes)
	_smoke = FxParticles.new(3200, FxParticles.Look.SMOKE, atlas, volumes)
	_fire = FxParticles.new(700, FxParticles.Look.FIRE, atlas, volumes)
	_flame = FxParticles.new(1500, FxParticles.Look.FIRE, atlas, preload("res://fx/flames.webp"))
	marks = FxMarks.new(world, preload("res://fx/marks.webp"), preload("res://fx/marks_n.webp"), images["pits.webp"], images["pits_n.webp"])
	soot = FxSoot.new(world, marks.flat_material(), Rect2(Mark.SCORCH % 4 * 0.25, Mark.SCORCH / 4 * 0.25, 0.25, 0.25))
	rubble = FxRubble.new(world)
	flashes = MuzzleFlash.new(false, 32)
	air = FxAir.new(world, self, atlas, volumes)
	for node: Node in [marks, soot, rubble, flashes, _smoke, _mix, _add, _fire, _flame, air]:
		add_child(node)
	# `destruction` starts after this module
	_listen.call_deferred()


func _listen() -> void:
	if world.has_signal(&"built"):
		await Signal(world, &"built")
	var territory := world.module(&"territory")
	if territory:
		territory.things.changed.connect(soot.changed)
		territory.houses.cut_done.connect(soot.changed)
	var destruction := world.module(&"destruction")
	if destruction == null:
		return
	for title: String in ["hole_made", "crater_made", "restored"]:
		if destruction.has_signal(title):
			destruction.connect(title, marks.recheck)
			destruction.connect(title, soot.changed)
			destruction.connect(title, rubble.changed)


## A picture of the page with its mipmaps.
static func picture(path: String) -> Texture2D:
	var bytes: PackedByteArray = await Files.fetch(path)
	var image := Image.new()
	var err := image.load_webp_from_buffer(bytes) if path.ends_with(".webp") else image.load_png_from_buffer(bytes)
	if err != OK:
		push_error("fx: %s: %s" % [path, error_string(err)])
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Draws each kind of effect once, too small to see, at `at` before the camera. The driver compiles a shader at its first
## use: else the first shot and the first blast stop the game.
func warm(at: Vector3) -> void:
	var tiny := FxParticles.pack(Color(0.01, 0.01, 0.01))
	for set_: FxParticles in [_mix, _add, _smoke, _fire, _flame]:
		set_.add(at, Vector3.ZERO, 0.5, 0.001, 0.001, tiny, tiny, 0, Vector3.ZERO, Color(0, 0, 1, 0.01))
	marks.warm(at)


func _process(delta: float) -> void:
	if marks == null:
		return
	_clock += delta
	var light := ambient()
	var blows := wind()
	for set_: FxParticles in [_mix, _add, _fire, _smoke, _flame]:
		set_.step(delta, light, blows)
	air.step(delta, light, blows)
	marks.step()
	soot.step()
	rubble.step(world.player.camera.global_position)
	_zap(delta)
	for i in range(_stains.size() - 1, -1, -1):
		if _clock >= _stains[i].t:
			marks.add(_stains[i].at, SKY, Mark.DROPS, _stains[i].size)
			_stains.remove_at(i)


## s since the start, for what sways.
func clock() -> float:
	return _clock


## The light on smoke, dust and chips.
func ambient() -> Color:
	var environment := world.module(&"environment")
	if environment == null:
		return Color(0.95, 0.95, 0.95)
	var light: Variant = environment.get("light")
	if light is Color:
		return light
	var k := lerpf(0.95, 0.06, float(environment.get("night")))
	return Color(k, k, k)


## The wind (m/s) that takes smoke along.
func wind() -> Vector3:
	var environment := world.module(&"environment")
	var w: Vector3 = environment.wind if environment else Vector3(0.8, 0.35, 0.6)
	return Vector3(w.x, 0.0, w.z) * w.y * 1.5


## The linear colour `color` of a smoke that a fire lights with `fire` from inside: also at night it is not a black hole beside the flames.
func _lit(color: Color, fire: float) -> Color:
	var k := fire / maxf(0.06, ambient().r)
	return Color(minf(color.r + k, 120.0), minf(color.g + 0.32 * k, 120.0), minf(color.b + 0.07 * k, 120.0))


## A short light, or a held one until `end()`: from the module `lamps`, without it a small light of this module.
func flash(at: Vector3, kind: String, strength := 1.0, also: Array = []) -> Object:
	var lamps := world.module(&"lamps")
	return lamps.flash(at, kind, strength, also) if lamps else null


# ---------------------------------------------------------------- particles

static func _between(x: Variant) -> float:
	return randf_range(x[0], x[1]) if x is Array else float(x)


static func _cone(axis: Vector3, angle: float) -> Vector3:
	var z := randf_range(cos(angle), 1.0)
	var side := axis.cross(Vector3.RIGHT if absf(axis.y) > 0.9 else SKY).normalized().rotated(axis, randf() * TAU)
	return side * sqrt(1.0 - z * z) + axis * z


static func _any() -> Vector3:
	var u := randf_range(-1.0, 1.0)
	var a := randf() * TAU
	return Vector3(sqrt(1.0 - u * u) * cos(a), u, sqrt(1.0 - u * u) * sin(a))


## Particles by a recipe: n, p, v (base velocity), dir + cone (rad) + speed (number or [a, b]), spread (random m/s), jitter
## (m), tile or tiles, color (0xrrggbb), alpha, size (number or [at birth, at death]), size_jitter, life (number or
## [a, b]), drag, gravity (× 9.81), stretch (s per m/s), axis + axis_len (a fixed way of the long side), spin (rad/s),
## floor (y where they lie), stain (a drop leaves one there), hold (they fade only at their end), additive.
func particles(spec: Dictionary) -> void:
	if marks == null:
		return
	var set_: FxParticles = _add if spec.get("additive", false) else _mix
	var tile: int = spec.get("tile", 0)
	var size: Variant = spec.get("size", 0.1)
	# a frame of the smoke and dust books shows its cloud smaller than the quad: `size` is the size of the cloud
	var fill := 1.8 if tile == SMOKE_BOOK or tile == DUST_BOOK else 1.0
	var s0: float = (size[0] if size is Array else size) * fill
	var s1: float = (size[1] if size is Array else size) * fill
	var alpha: float = spec.get("alpha", 1.0)
	var color := Soil.linear(spec.get("color", 0xffffff))
	if spec.get("additive", false) and alpha > 1.0:      # a target of 8 bits cuts the alpha: the light goes to the colour
		color *= alpha
		alpha = 1.0
	var packed := FxParticles.pack(color)
	var drag: float = spec.get("drag", 0.5)
	var fall: float = spec.get("gravity", 0.0)
	var jitter: float = spec.get("size_jitter", 0.25)
	var floor_y: float = spec.get("floor", -INF)
	var stain: bool = spec.get("stain", false)
	var flags := FxParticles.HOLD if spec.get("hold", false) else 0
	var axis: Variant = spec.get("axis")
	var more := Vector3(drag, fall, spec.get("stretch", 0.0))
	if axis != null:
		flags |= FxParticles.AXIS
		more.z = spec.get("axis_len", 2.0)
	for i: int in spec.get("n", 1):
		var p: Vector3 = spec.p
		if spec.has("jitter"):
			p += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spec.jitter
		var v: Vector3 = spec.get("v", Vector3.ZERO)
		if spec.has("dir"):
			v += _cone(spec.dir, spec.get("cone", 0.0)) * _between(spec.get("speed", 1.0))
		if spec.has("spread"):
			v += _any() * spec.spread * randf()
		var f := 1.0 + randf_range(-jitter, jitter)
		var life := _between(spec.get("life", 1.0)) * randf_range(0.85, 1.15)
		var kind: int = spec.tiles.pick_random() if spec.has("tiles") else tile
		var book := kind >= FIRE_BOOK
		var lies := FxParticles.FOREVER
		if floor_y > -1e8:
			lies = FxParticles.landing(v.y, maxf(0.0, p.y - floor_y), drag, fall)
			if stain and lies < life:
				life = lies
				if randf() < 0.4:
					var k := (1.0 - exp(-drag * lies)) / drag if drag > 0.001 else lies
					_stains.append({"t": _clock + lies, "at": Vector3(p.x + v.x * k, floor_y, p.z + v.z * k), "size": randf_range(0.05, 0.12)})
		var turn := randf_range(-0.35, 0.35) if book else randf() * TAU
		set_.add(p, axis if axis != null else v, life, s0 * f, s1 * f, packed, packed, kind | flags, more,
			Color(turn, randf_range(-1, 1) * float(spec.get("spin", 0.0)) * (0.3 if book else 1.0), minf(lies, FxParticles.FOREVER), alpha))


## A cloud of a blast. `c0`, `c1` = its linear colour at birth and death; `book`: 0 fire, 1 smoke, 2 dust, −1 a disc of light;
## `from` = the part of the book that is over at birth; it is born `later` s from now; `stretch` s: how long its speed makes it.
func _cloud(set_: FxParticles, p: Vector3, v: Vector3, life: float, s0: float, s1: float, c0: Color, c1: Color, alpha: float, drag := 1.5, lift := 0.0, book := -1, from := 0.0, later := 0.0, stretch := 0.0) -> void:
	var fill := 1.8 if book > 0 else 1.45 if book == 0 else 1.0
	var turn := randf_range(-1, 1) * (PI if book < 0 else 1.2 if book == 0 else 0.3)
	set_.add(p, v, life, s0 * fill, s1 * fill, FxParticles.pack(c0), FxParticles.pack(c1), FxParticles.DISC if book < 0 else FIRE_BOOK + book,
		Vector3(drag, -lift / 9.81, stretch), Color(turn, from, (-1.0 if randf() < 0.5 else 1.0) * (1.0 + _open), alpha), later)


## One cloud of smoke that the fog of the world does not hide: a column that is seen from far away. `color` is linear, the light of the day comes to it.
func smoke(p: Vector3, v: Vector3, life: float, from: float, to: float, color: Color, alpha: float) -> void:
	if marks:
		_cloud(_smoke, p, v, life, from, to, color, color, alpha, 0.0, 0.0, 1)


## The height of the floor under `p`, −INF = none.
func floor_under(p: Vector3, most := 6.0) -> float:
	var hit := world.ray(p, p + Vector3.DOWN * most, Site.LAYER_WORLD)
	return hit.position.y if hit else -INF


func _puff(p: Vector3, n: Vector3, color: int, count: int, soft := false) -> void:
	particles({"n": count, "p": p, "v": n * 1.2, "spread": 0.6, "tile": DUST_BOOK, "color": color, "alpha": 0.45 if soft else 0.6, "size": [0.12, 0.45], "life": 0.9, "drag": 3.0})


## The dust of a hit: thin jets that the bullet drives out of its hole along `out`, a cloud that rolls off them, and a veil that hangs there
## for some seconds and sinks. `k` = how much, 1 = plaster.
func _burst(p: Vector3, n: Vector3, out: Vector3, color: int, k: float) -> void:
	var root := sqrt(k)
	particles({"n": roundi(4.0 * root), "p": p, "dir": out, "cone": 0.28, "speed": [3.0, 11.0], "tile": DUST_BOOK, "color": color, "alpha": 0.65, "size": [0.05, 0.3 * root], "life": [0.25, 0.6], "drag": 7.0, "stretch": 0.09, "gravity": 0.1})
	particles({"n": roundi(3.0 * root), "p": p + n * 0.03, "v": n * 0.9 * root, "spread": 0.7 * root, "tile": DUST_BOOK, "color": color, "alpha": 0.5, "size": [0.09, 0.5 * root], "size_jitter": 0.4, "life": [0.5, 1.1], "drag": 3.5, "gravity": 0.03, "spin": 0.5})
	particles({"n": 1 + int(k > 0.6), "p": p + n * 0.08, "v": n * 0.3 + Vector3(0, -0.05, 0), "spread": 0.15, "tile": SMOKE_BOOK, "color": color, "alpha": 0.22 * minf(1.0, root), "size": [0.2, 1.1 * root], "life": [1.6, 3.2], "drag": 1.6, "gravity": 0.008, "spin": 0.3})


## Pieces that fly off, fall and lie on the floor for some seconds.
func _chips(p: Vector3, way: Vector3, color: int, count: int, size := 0.012, floor_y := -INF) -> void:
	particles({"n": count, "p": p, "dir": way, "cone": deg_to_rad(40), "speed": [1.2, 4.6], "tiles": [CHIP, SHARD], "color": color, "size": size, "size_jitter": 0.7, "life": [5.0, 9.0] if floor_y > -1e8 else 0.9, "gravity": 1.0, "drag": 0.6, "spin": 14.0, "hold": true, "floor": floor_y})


func _splinters(p: Vector3, way: Vector3, count: int, cone: float, speed: Array) -> void:
	particles({"n": count, "p": p, "dir": way, "cone": cone, "speed": speed, "tile": SHARD, "color": CHIPS.wood, "size": 0.012, "life": 0.8, "gravity": 1.0, "drag": 0.6, "stretch": 0.35, "hold": true})


func sparks(p: Vector3, way: Vector3, count: int, speed: Array = [6.0, 9.0], size := 0.025) -> void:
	particles({"n": count, "p": p, "dir": way, "cone": 0.7, "speed": speed, "tile": SPARK, "color": 0xffd27a, "size": size, "life": 0.25, "gravity": 1.0, "drag": 0.8, "stretch": 0.012, "additive": true})


# ---------------------------------------------------------------- shots

func _hole(at: Vector3, normal: Vector3, surface: String, k: float, along: Vector3, stretch: float, thing: Node3D) -> void:
	var tiles: Array = HOLES.get(surface, HOLES.plaster)
	if tiles:
		if along == Vector3.ZERO and absf(normal.y) < 0.7:
			if surface == "wood":        # the grain of boards and doors stands
				along = SKY
			elif surface == "sandbag":   # the sand runs down
				along = SKY.cross(normal)
		marks.add(at, normal, tiles.pick_random(), HOLE_SIZE.get(surface, 0.07) * k, along, stretch, thing)


## How much one hit of gun `w` throws out: a pellet little, the heavy gun of a vehicle much.
static func _weight(w: int) -> float:
	if w >= 100:            # VehicleGuns.FIRST: the KPVT, and the NSV on a wall; its PKT is as a PKP
		return 1.0 if w == 101 else 2.5
	return 0.35 if int(Arsenal.guns[w].get("pellets", 1)) > 1 else 1.0


## Bullet `w` hits a surface. `thing`: the leaf of a door or the car that the hole moves with.
func impact(at: Vector3, normal: Vector3, surface: String, w := 0, way := Vector3.ZERO, thing: Node3D = null) -> void:
	if marks == null:
		return
	if surface == "glass":        # a pane of the streets breaks: nothing is left that could have a hole
		particles({"n": 26, "p": at, "v": normal * 1.5, "spread": 2.2, "tile": SHARD, "color": 0xdfe9e6, "size": 0.05, "life": 1.2, "gravity": 1.0, "drag": 0.4, "spin": 12.0, "hold": true})
		return
	if way == Vector3.ZERO:
		way = -normal
	var k := _weight(w)
	_hole(at, normal, surface, 1.0 if k == 1.0 else 0.6 if k < 1.0 else 1.8, Vector3.ZERO, 1.0, thing)
	var back := way.bounce(normal).normalized()
	var out := (normal + back * 0.5).normalized()
	var p := at + normal * 0.01
	var under := floor_under(at + normal * 0.1, 8.0) + 0.006
	match surface:
		"metal":
			sparks(p, back, ceili(14 * k), [5.0, 14.0], 0.022)
			particles({"n": 5, "p": p, "dir": out, "cone": 1.1, "speed": [1.5, 5.0], "tile": SPARK, "color": 0xffb45a, "size": 0.012, "life": [0.35, 0.8], "gravity": 1.0, "drag": 0.5, "stretch": 0.02, "additive": true, "hold": true, "floor": under})
			particles({"p": p + normal * 0.02, "tile": GLOW, "color": 0xffe0a8, "alpha": 2.0, "size": [0.16, 0.05], "life": 0.05, "additive": true})
			_burst(p, normal, out, DUSTS.metal, 0.25 * k)
		"wood":
			_burst(p, normal, out, DUSTS.wood, 0.55 * k)
			_splinters(p, back, ceili(9 * k), 0.7, [1.5, 5.5])
			_chips(p, out, CHIPS.wood, 3, 0.016, under)
		"tile":
			_burst(p, normal, out, DUSTS.tile, 0.7 * k)
			_chips(p, out, CHIPS.tile, ceili(11 * k), 0.016, under)
			particles({"n": 2, "p": p, "dir": out, "cone": 0.9, "speed": [2.0, 4.0], "tile": GLITTER, "color": 0xffffff, "alpha": 0.5, "size": 0.05, "life": 0.25, "gravity": 1.0, "additive": true})
		"sandbag":
			_burst(p, normal, out, DUSTS.sandbag, 0.5 * k)
			_sand(p, (normal + back * 0.4 + Vector3.UP * 0.3).normalized(), 9)
		"grass", "soft":
			_earth(p, normal, out, surface == "grass", under, k)
		"asphalt":
			_burst(p, normal, out, DUSTS.asphalt, 0.9 * k)
			_chips(p, out, CHIPS.asphalt, ceili(8 * k), 0.016, under)
			if randf() < 0.35:
				sparks(p, back, 4, [5.0, 10.0], 0.016)
		_:
			_burst(p, normal, out, DUSTS.get(surface, DUSTS.plaster), 1.0 * k)
			_chips(p, out, CHIPS.get(surface, CHIPS.plaster), ceili(8 * k), 0.014, under)
			if randf() < 0.25:
				sparks(p, back, 3, [5.0, 10.0], 0.014)
	if normal.y > 0.7:
		_splash(p, surface)


## A bullet in the ground throws up a narrow fountain of earth, crumbs and torn grass.
func _earth(p: Vector3, n: Vector3, out: Vector3, grown: bool, under: float, k: float) -> void:
	var root := sqrt(k)
	particles({"n": roundi(5.0 * root), "p": p, "dir": out, "cone": 0.16, "speed": [2.5 * root, 8.5 * root], "tile": DUST_BOOK, "color": 0x3b2d20, "alpha": 0.95, "size": [0.08, 0.34 * root], "life": [0.35, 0.75], "drag": 3.2, "gravity": 0.7, "stretch": 0.1})
	particles({"n": roundi(3.0 * root), "p": p + n * 0.05, "v": n * 0.8, "spread": 0.5, "tile": DUST_BOOK, "color": DUSTS.grass, "alpha": 0.5, "size": [0.15, 0.8], "life": [0.9, 1.9], "drag": 2.5, "gravity": 0.01, "spin": 0.4})
	particles({"n": ceili(12.0 * k), "p": p, "dir": out, "cone": 0.5, "speed": [1.5, 6.5], "tiles": [CHIP, SHARD], "color": 0x2c2016, "size": 0.024, "size_jitter": 0.8, "life": [4.0, 8.0], "gravity": 1.0, "drag": 0.4, "spin": 10.0, "hold": true, "floor": under})
	if grown:
		particles({"n": ceili(6.0 * k), "p": p, "dir": out, "cone": 0.8, "speed": [1.0, 4.0], "tile": SHARD, "color": 0x55632c, "size": 0.03, "life": [1.2, 2.2], "gravity": 0.6, "drag": 2.2, "spin": 9.0, "stretch": 0.25, "hold": true, "floor": under})


## Water on the ground jumps up.
func _splash(p: Vector3, surface: String) -> void:
	var environment := world.module(&"environment")
	var wet: float = environment.wet if environment else 0.0
	if wet < 0.7 or surface == "wood" or _roofed(p):
		return
	particles({"n": 12 if surface == "asphalt" else 5, "p": p, "dir": SKY, "cone": 0.55, "speed": [1.5, 4.2], "tile": DROP, "color": 0xaeb8be, "alpha": 0.5, "size": 0.014, "size_jitter": 0.6, "life": [0.4, 0.8], "gravity": 1.0, "drag": 0.5, "stretch": 0.12})
	particles({"n": 2, "p": p, "v": SKY * 1.4, "spread": 0.4, "tile": SMOKE_BOOK, "color": 0xa8b2b8, "alpha": 0.3, "size": [0.1, 0.5], "life": [0.35, 0.6], "drag": 3.0})


func _roofed(p: Vector3) -> bool:
	return not world.ray(p + SKY * 0.3, p + SKY * 30.0, Site.LAYER_WORLD).is_empty()


## A round comes out of a wall of sacks at `at`: no whole round, but its bits and the sand.
func sand_out(at: Vector3, way: Vector3) -> void:
	if marks == null:
		return
	_puff(at, way, DUSTS.sandbag, 2, true)
	_sand(at, way, 10)


func _sand(at: Vector3, way: Vector3, n: int) -> void:
	particles({"n": n, "p": at, "dir": way, "cone": 0.45, "speed": [1.0, 3.6], "tile": CHIP, "color": CHIPS.sandbag, "size": 0.012, "life": 0.7, "gravity": 1.0, "drag": 0.9, "hold": true, "size_jitter": 0.6})


## A bullet glances off and flies on along `way`: a scrape, and what it throws along the way. True: it made sparks.
func ricochet(at: Vector3, normal: Vector3, way: Vector3, surface: String, thing: Node3D = null) -> bool:
	if marks == null:
		return false
	_hole(at, normal, surface, 0.7, way, 3.0, thing)
	var p := at + normal * 0.01
	match surface:
		"metal":
			sparks(p, way, 16, [8.0, 14.0])
			return true
		"wood":
			_splinters(p, way, 5, 0.4, [2.0, 4.0])
			_puff(p, normal, DUSTS.wood, 3, true)
			return false
		"grass", "soft":
			particles({"n": 6, "p": p, "dir": way, "cone": 0.5, "speed": [1.5, 3.0], "tile": DUST_BOOK, "color": DUSTS[surface], "alpha": 0.7, "size": [0.1, 0.4], "life": 0.8, "drag": 3.0})
			if surface == "grass":
				_chips(p, way, CHIPS.grass, 4, 0.02)
			return false
	_puff(p, normal, DUSTS.get(surface, DUSTS.plaster), 5)
	_chips(p, way, CHIPS.get(surface, CHIPS.plaster), 4)
	if randf() >= 0.6:
		return false
	sparks(p, way, 6, [6.0, 10.0], 0.02)
	return true


## A rocket glances off: a long scorch, a fan of sparks, chips, dust.
func glance(at: Vector3, normal: Vector3, way: Vector3, surface: String) -> void:
	if marks == null:
		return
	soot.add(at, normal, 1.4, 0.35, way)
	var p := at + normal * 0.03
	particles({"n": 50, "p": p, "dir": way, "cone": 0.45, "speed": [6.0, 18.0], "tile": SPARK, "color": 0xffd27a, "alpha": 2.0, "size": 0.03, "life": [0.25, 0.6], "gravity": 1.0, "drag": 1.5, "stretch": 0.03, "additive": true})
	_chips(p, way, CHIPS.get(surface, CHIPS.plaster), 14, 0.02)
	_puff(p, normal, DUSTS.get(surface, DUSTS.plaster), 10)


## A bullet hits flesh: mist, drops that stain the floor, and a splat on the wall behind (within 2.5 m). `size` = the
## stain of the gun (`blood` of arsenal.json).
func blood(at: Vector3, way: Vector3, size := 0.35) -> void:
	if marks == null:
		return
	if Options.opts.lessGore:      # a hit shows as dust
		particles({"n": 6, "p": at, "spread": 0.6, "tile": SMOKE, "color": 0x6a645a, "alpha": 0.6, "size": [0.05, 0.25], "life": 0.3, "drag": 4.0})
		return
	var under := floor_under(at)
	# a fine mist that hangs for a moment, torn threads, then the drops
	particles({"n": 4, "p": at, "dir": way, "cone": 0.3, "speed": [1.5, 6.0], "tile": DUST_BOOK, "color": 0x6a0808, "alpha": 0.85, "size": [0.05, 0.28], "life": [0.2, 0.5], "drag": 6.0, "stretch": 0.07})
	particles({"n": 3, "p": at, "v": way * 0.5 + SKY * 0.1, "spread": 0.5, "tile": SMOKE_BOOK, "color": 0x7a1010, "alpha": 0.4, "size": [0.07, 0.42], "life": [0.4, 0.9], "drag": 4.0})
	particles({"n": 5, "p": at, "dir": way, "cone": 0.5, "speed": [2.0, 5.0], "tile": DROP, "color": 0x4c0606, "size": 0.014, "life": [0.3, 0.6], "gravity": 1.0, "drag": 1.0, "stretch": 1.1})
	particles({"n": 18, "p": at, "dir": way, "cone": deg_to_rad(25), "speed": [2.0, 5.0], "tile": DROP, "color": 0x5a0a0a, "size": 0.012, "size_jitter": 0.7, "life": 1.6, "gravity": 1.0, "drag": 0.3, "stretch": 0.02, "floor": under, "stain": true, "hold": true})
	particles({"n": 4, "p": at, "dir": -way, "cone": 0.6, "speed": [1.0, 2.5], "tile": DROP, "color": 0x5a0a0a, "size": 0.01, "life": 1.6, "gravity": 1.0, "drag": 0.3, "stretch": 0.02, "floor": under, "stain": true, "hold": true})
	var hit := world.ray(at, at + way * 2.5, Site.LAYER_WORLD)
	if hit:
		var flat: Vector3 = way - hit.normal * way.dot(hit.normal)
		if absf(hit.normal.y) > 0.7 or flat.length() > 0.55:      # along the surface: a tail
			marks.add(hit.position + flat * size * 0.3, hit.normal, Mark.BLOOD_B, size * 1.3, flat)
		else:
			marks.add(hit.position, hit.normal, Mark.BLOOD_A, size * 1.2, SKY.cross(hit.normal))      # it runs down


## A bullet hits the vest: dust of the cloth, fibres, a few sparks.
func armor_hit(at: Vector3, normal: Vector3, way: Vector3) -> void:
	_puff(at, normal, 0x5a5e48, 8, true)
	particles({"n": 4, "p": at, "dir": normal, "cone": 0.8, "speed": [1.0, 2.5], "tile": SHARD, "color": 0x3e4230, "size": 0.012, "life": 0.7, "gravity": 1.0, "drag": 1.0, "stretch": 0.3, "hold": true})
	sparks(at, way.bounce(normal).normalized(), 3, [3.0, 5.0], 0.015)


## Gun `w` with the modules `mods` fires at `at`. `own`: the own hands show the flash, and here is only the smoke of the RPG-7.
func muzzle(at: Vector3, way: Vector3, w := 1, own := false, mods: Array = []) -> void:
	if marks == null:
		return
	if not own:
		var look := MuzzleFlash.shot(w, mods, ambient().r)
		flash_at(at, way, look)
		if w == Arsenal.RPG:
			flash_at(at, -way, MuzzleFlash.Shot.new(MuzzleFlash.Form.CONE, 1.5, ambient().r))
		else:
			gas(at, way, look)
	if w == Arsenal.RPG:
		# the blast behind the tube: grey smoke in a cone, a puff before it
		particles({"n": 8, "p": at - way * 0.9, "dir": -way, "cone": 0.3, "speed": [5.0, 16.0], "tile": SMOKE_BOOK, "color": 0xb8b4ac, "alpha": 0.6, "size": [0.35, 1.9], "life": [0.9, 1.8], "drag": 3.0, "spin": 0.8})
		particles({"n": 3, "p": at + way * 1.3, "dir": way, "cone": 0.4, "speed": [2.0, 5.0], "tile": SMOKE_BOOK, "color": 0x9a968e, "alpha": 0.45, "size": [0.25, 1.0], "life": [0.6, 1.1], "drag": 3.0, "spin": 0.8})


## The flash of a gun that is not in the own hands.
func flash_at(at: Vector3, way: Vector3, look: MuzzleFlash.Shot) -> void:
	if flashes:
		flashes.add(Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.99 else SKY), at), look)


## What a shot blows out beside its flash: thin gas that stays in the air, and in some shots grains of powder that still burn.
func gas(at: Vector3, way: Vector3, look: MuzzleFlash.Shot) -> void:
	# the flame lights its own gas from inside: for a moment it is a cloud of light, then grey and nearly nothing
	var light := look.light() if look.length > 0.0 else 0.0
	var grey := Soil.linear(0xb4b4b0)
	_open = 1.0
	for i in 1 if light < 0.9 else 2:
		_cloud(_smoke, at + way * (0.06 + 0.16 * i), (way + _any() * 0.3) * randf_range(1.5, 5.0), randf_range(0.5, 1.2), 0.05, randf_range(0.22, 0.42) * (1.0 + 0.5 * look.length), _lit(grey, 0.35 * light), grey, randf_range(0.1, 0.22), 4.5, 0.15, 1, 0.05)
	if look.length > 0.5:      # a strong muzzle low over the ground blows its dust away
		var ground := world.ray(at, at - SKY * 0.9, Site.LAYER_WORLD)
		if ground and ground.surface in ["grass", "asphalt", "soft"]:
			for i in 5:
				var side := (way + _any() * 0.8).slide(SKY).normalized()
				_cloud(_smoke, ground.position + way * 0.5 + SKY * 0.05, side * randf_range(1.5, 4.5), randf_range(0.7, 1.6), 0.12, randf_range(0.5, 0.9), Soil.linear(DUSTS[ground.surface]), Soil.linear(DUSTS[ground.surface], 1.3), 0.28, 3.0, 0.05, 2)
	var grains := randi_range(0, 3) + (randi_range(3, 9) if look.second > 0.0 else 0) + (4 if look.form == MuzzleFlash.Form.CONE else 0)
	if look.length > 0.0 and grains:
		particles({"n": grains, "p": at + way * 0.04, "dir": way, "cone": 0.42, "speed": [9.0, 38.0], "tile": SPARK, "color": 0xff9a30, "alpha": 1.6, "size": 0.008, "size_jitter": 0.5, "life": [0.03, 0.11], "gravity": 1.0, "drag": 9.0, "stretch": 0.5, "additive": true})


## A burning hand flare in this frame: its flame at `at` along `way`, `seconds` after it was lit. `near`: in the own hand.
func torch(at: Vector3, way: Vector3, seconds: float, strength: float, near: bool) -> void:
	if flashes:
		flashes.torch(Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.99 else SKY), at), randf_range(0.27, 0.32), seconds, strength, near)


## One veil of its smoke, `seconds` after the flare was lit: together they are one column that leans in the wind and sways slowly. The flame
## lights it from below, also at night: orange at the flame, then red, then the grey red of the smoke in the light of the day.
func flare_smoke(at: Vector3, way: Vector3, alpha: float, seconds: float) -> void:
	if marks == null:
		return
	var k := 1.0 / maxf(0.08, ambient().r)
	var sway := Vector3(sin(seconds * 1.9) + 0.6 * sin(seconds * 4.3), 0.0, cos(seconds * 1.6) + 0.6 * cos(seconds * 3.7)) * 0.14
	var up := Vector3(WIND.x, randf_range(1.2, 1.6), WIND.y) + sway + way * 0.25 + _any() * 0.12
	_smoke.add(at + way * 0.18 + _any() * 0.03, up, randf_range(4.6, 5.6), 0.4, randf_range(2.4, 3.8),
		FxParticles.pack(Color(0.28, 0.045, 0.03) + Color(0.36, 0.022, 0.002) * k), FxParticles.pack(Color(0.22, 0.055, 0.042) + Color(0.016, 0.0008, 0.0005) * k),
		FxParticles.VEIL, Vector3(0.12, -0.012, 0.0), Color(randf_range(-PI, PI), randf(), 1.0, alpha))


## Drops of burning slag.
func flare_sparks(at: Vector3, way: Vector3, count: int) -> void:
	particles({"n": count, "p": at + way * 0.03, "dir": way, "cone": 0.9, "speed": [0.8, 3.6], "tile": SPARK, "color": 0xff7a28, "alpha": 2.0, "size": 0.012, "size_jitter": 0.5, "life": [0.25, 0.8], "gravity": 1.0, "drag": 0.8, "stretch": 0.06, "additive": true})


## Smoke out of a hot barrel; `heat` 0..1.
func wisp(at: Vector3, heat: float) -> void:
	particles({"p": at, "v": Vector3(0, 0.25, 0), "spread": 0.06, "tile": SMOKE_BOOK, "color": 0xc8c8c6, "alpha": 0.14 + 0.2 * heat, "size": [0.03, 0.26], "life": [0.9, 1.5], "drag": 0.8, "gravity": -0.02, "spin": 0.8})


## The light of a tracer on its way from `a` to `b` in this frame: a hot core in a red glow, never thinner than a pixel. `heavy` 2 = of a large gun.
func tracer(a: Vector3, b: Vector3, color := 0xff6a30, heavy := 1.0) -> void:
	var length := a.distance_to(b)
	if marks == null or length < 0.3:
		return
	var middle := (a + b) / 2.0
	var wide := maxf(0.03 * heavy, 0.0021 * middle.distance_to(get_viewport().get_camera_3d().global_position))
	for row: Array in [[4.5, color, 0.5], [1.0, 0xffc890, 3.0]]:
		var size: float = wide * row[0]
		particles({"p": middle, "tile": SPARK, "color": row[1], "alpha": row[2], "size": size, "axis": (b - a) / length, "axis_len": maxf(1.01, length / size), "life": 0.02, "additive": true, "hold": true, "size_jitter": 0.0})


## The way of a rocket in one frame. `stage` 0: no flame, no smoke; 1: the motor burns; 2: only the tracer glows. At 294 m/s
## a frame is 5 m: one streak over the whole way with puffs on it, so that there are no gaps. `head`: also the flame.
func trail(from: Vector3, to: Vector3, stage := 1, head := true) -> void:
	var length := from.distance_to(to)
	if stage == 0 or length < 1e-3:
		return
	var way := (to - from) / length
	var burns := stage == 1
	var middle := (from + to) / 2.0
	var wide := 0.3 if burns else 0.14
	particles({"p": middle, "tile": SMOKE, "color": 0xa8a8a2, "alpha": 0.6 if burns else 0.15, "size": [wide, wide * 1.6], "axis": way, "axis_len": maxf(1.01, length / wide), "life": 2.0 if burns else 0.9, "size_jitter": 0.1})
	if burns:
		var n := mini(6, ceili(length / 2.5))
		for i in n:
			particles({"p": from.lerp(to, (i + randf()) / n), "spread": 0.3, "tile": SMOKE_BOOK, "color": 0xa8a8a2, "alpha": 0.6, "size": [0.2, 1.1], "life": 1.8, "drag": 1.2, "spin": 0.6})
	var glow := 0.1 if burns else 0.05
	particles({"p": middle, "tile": SPARK, "color": 0xffb060 if burns else 0xff6a30, "alpha": 2.2 if burns else 1.5, "size": glow, "axis": way, "axis_len": maxf(1.01, length / glow), "life": 0.04, "additive": true, "hold": true, "size_jitter": 0.0})
	if not head:
		return
	if burns:
		particles({"p": to - way * 0.9, "tile": JET_TILE, "color": 0xffc070, "alpha": 3.0, "size": 0.3, "axis": -way, "axis_len": 3.0, "life": 0.05, "additive": true, "size_jitter": 0.2})
	particles({"p": to - way * 0.5, "tile": GLOW, "color": 0xffb060 if burns else 0xff7040, "alpha": 3.0, "size": 0.3 if burns else 0.12, "life": 0.05, "additive": true})


## The flames of burning fuel: a set with the shader of the fireballs and with its own books (tools/flames.py): a rolling lump that burns out into
## black smoke, a low fire on the ground, a tall one.
enum Burn { ROLL = FIRE_BOOK, GROUND, TALL }

## One flame that stands on `foot`: `wide` m = the side of its picture; its part `from` 0..0.4 is over. `heat` 1 = fuel.
func flame(foot: Vector3, v: Vector3, life: float, wide: float, kind: Burn, heat := 1.0) -> void:
	if marks == null:
		return
	var up := wide * (0.47 if kind == Burn.GROUND else 0.49)
	_flame.add(foot + SKY * up, v, life, wide * 0.94, wide * 1.06, FxParticles.pack(HOT * heat), FxParticles.pack(HOT * heat * 0.75), kind, Vector3(0.6, -0.03, 0.0),
		Color(randf_range(-0.09, 0.09), randf() * 0.4, -1.0 if randf() < 0.5 else 1.0, 1.0))


## A lump of burning fuel in the air: it goes with `v`, `drag` brakes it, `fall` m/s2; it grows from `from` to `to` m. `over` = the part of its book
## that is over at birth: 0 = young and white, 0.6 = nearly only black smoke.
func roll(at: Vector3, v: Vector3, life: float, from: float, to: float, drag: float, fall: float, heat := 1.0, over := 0.0, alpha := 1.0, stretch := 0.0) -> void:
	if marks:
		_flame.add(at, v, life, from, to, FxParticles.pack(HOT * heat * 1.25), FxParticles.pack(EMBER * heat), Burn.ROLL, Vector3(drag, fall / 9.81, stretch),
			Color(randf_range(-PI, PI), over, -1.0 if randf() < 0.5 else 1.0, alpha))


## The glow in the middle of a fire, `wide` m.
func glow(at: Vector3, life: float, wide: float) -> void:
	if marks:
		_add.add(at, SKY * 0.5, life, wide * 0.9, wide * 1.3, FxParticles.pack(Color(0.9, 0.5, 0.03)), 0.0, GLOW, Vector3(0.0, 0.0, 0.0), Color(0.0, 0.0, FxParticles.FOREVER, 0.22))


## The liquid itself from `a` to `b`, for one frame: thin, dense, nearly white; `k` 1 at the nozzle, 0 at the end.
func fuel(a: Vector3, b: Vector3, k: float) -> void:
	var way := a.direction_to(b)
	for row: Array in [[0.05, 0xfff2cc, 3.2], [0.16, 0xffa838, 1.1]]:
		var wide: float = row[0] * (2.2 - 1.2 * k)
		particles({"p": (a + b) * 0.5, "tile": SPARK, "color": row[1], "alpha": row[2] * (0.25 + 0.75 * k), "size": wide, "axis": way, "axis_len": maxf(1.01, a.distance_to(b) * 1.35 / wide), "life": 0.045, "additive": true, "hold": true, "size_jitter": 0.3})


## Burning drops that fall out of the stream.
func drops(at: Vector3, v: Vector3, count: int) -> void:
	particles({"n": count, "p": at, "v": v, "spread": 1.6, "tile": SPARK, "color": 0xffb050, "alpha": 2.6, "size": 0.022, "size_jitter": 0.6, "life": [0.45, 0.9], "gravity": 1.0, "drag": 0.5, "stretch": 0.05, "additive": true, "floor": floor_under(at)})


## The small blue flame that lights the fuel.
func pilot(at: Vector3) -> void:
	particles({"p": at, "v": Vector3(0, 0.25, 0), "tile": GLOW, "color": 0x4a86ff, "alpha": 2.2, "size": [0.03, 0.012], "life": 0.09, "additive": true, "size_jitter": 0.3})


## Drops of burning fuel and sparks over a fire.
func embers(at: Vector3, count: int) -> void:
	particles({"n": count, "p": at, "v": Vector3(0, 1.6, 0), "spread": 1.4, "tile": SPARK, "color": 0xff8a30, "alpha": 2.0, "size": 0.014, "size_jitter": 0.5, "life": [0.5, 1.2], "gravity": 0.12, "drag": 0.9, "stretch": 0.03, "additive": true})
	# some of them the hot air takes up high, with the wind
	particles({"n": ceili(count * 0.5), "p": at, "v": wind() * 0.8 + Vector3(0, 0.6, 0), "spread": 0.7, "tile": SPARK, "color": 0xff7a24, "alpha": 1.8, "size": 0.011, "size_jitter": 0.5, "life": [1.4, 3.6], "gravity": -0.16, "drag": 0.9, "stretch": 0.05, "additive": true})


## The motor of a rocket starts, 11 m from the tube.
func ignite(at: Vector3, way: Vector3) -> void:
	particles({"p": at, "tile": FLASH_FRONT + randi() % 4, "color": 0xffc070, "alpha": 2.0, "size": 0.5, "life": 0.05, "additive": true, "hold": true})
	particles({"p": at, "tile": FIRE_BOOK, "color": 0xffd090, "alpha": 2.5, "size": [0.35, 0.9], "life": 0.25, "additive": true, "size_jitter": 0.1})
	particles({"n": 4, "p": at, "dir": -way, "cone": 0.6, "speed": [2.0, 6.0], "tile": SMOKE_BOOK, "color": 0x9a968e, "alpha": 0.55, "size": [0.25, 1.3], "life": [0.8, 1.4], "drag": 3.0, "spin": 0.8})


# ---------------------------------------------------------------- blasts

## A blast at `at`. `kind`: "heat" (a shaped charge that flew along `jet`: a white flash, a flat ring of smoke, no ball of
## fire), "c4", "car", "frag" and "rgd" (the hand grenades F-1 and RGD-5), "collapse" (only the dust of a balcony that hits the ground). `surface`
## and `normal` = what it hit; `ground` = the kind of the ground that it dug (−1 = none), `hole` = the radius of the hole
## that it made in a wall. A wall that still stands gets a pit; round a hole there is soot on what is left.
func blast(at: Vector3, kind: StringName, surface := "", normal := Vector3.ZERO, jet := Vector3.ZERO, ground := -1, hole := 0.0) -> void:
	if marks == null:
		return
	if kind == &"collapse":
		_eject(Soil.wall("plaster"), at, 1.5, SKY)
		return
	if kind == &"frag" or kind == &"rgd":
		_frag(at, surface, normal, 80 if kind == &"frag" else 46)
		return
	var heat := kind == &"heat"
	var power := 1.0 if heat else 2.0 if kind == &"car" else 3.0
	var dug := ground >= 0
	_open = 0.1 if _roofed(at + normal * 0.3) else 1.0
	var of := Soil.GROUND[ground] if dug else Soil.wall(surface) if surface else {}
	if dug:
		_eject(of, at, power, SKY)
	elif hole <= 0.0 and of:
		_eject(of, at, power, normal if normal else SKY)
	if heat:
		_shaped(at, jet, of)
	else:
		_ball(at, power, of, kind == &"car")
	if hole > 0.0:
		var d0 := Soil.linear(of.dust[0] if of else 0xa49a8a)
		var d1 := Soil.linear(of.dust[1] if of else 0xc9c2b6)
		for i in int(12.0 * power):
			var way := _any()
			_cloud(_smoke, at + way * hole * 0.6, way * randf_range(1.0, 3.5), randf_range(4.0, 9.0), 0.7 * power, randf_range(2.2, 4.2) * power, d0, d1, 0.6, 0.9, -0.08, 2)
	# the marks
	if dug:
		sparks(at + SKY * 0.1, SKY, of.sparks * (1 if heat else 2), [6.0, 16.0], 0.03)
		_debris(at, SKY, "grass")
		if heat:
			_jet(at + SKY * 0.05, SKY, jet)
		return
	if normal == Vector3.ZERO:
		var near := _nearest(at, 1.5)
		if near.is_empty():
			if heat:
				_jet(at, -jet, jet)
			return
		at = near.position
		normal = near.normal
		surface = near.surface
	sparks(at, normal, of.sparks if of else 0, [5.0, 14.0], 0.03)
	if hole <= 0.0 and PITS.has(surface):
		marks.pit(at, normal, PITS[surface], 0.62 if heat else 1.35)
	else:
		soot.add(at, normal, 2.2)
	_debris(at, normal, surface)
	if heat:
		_jet(at + normal * 0.05, normal, jet)


## A blast deep in the ground: fire that shows only down in the hole, then earth, mud and stones straight up through its mouth as through a
## pipe, a rain of clods, and dust that stays. `k` 1 = C4, a column of about 15 m; a grenade 0.3.
func column(at: Vector3, ground: int, k := 1.0) -> void:
	if marks == null:
		return
	_open = 1.0
	var root := sqrt(k)
	var hot := at - SKY * 0.45
	_cloud(_fire, hot, SKY * 1.5, 0.12, 0.45 * root, 1.0 * root, Soil.linear(0xfff0d0, 20.0), Soil.linear(0xff9a40, 4.0), 1.0)
	flash(at + SKY * 0.2, "frag", 0.8 * root)      # out of the hole it lights the column from below
	particles({"n": int(60 * root), "p": hot, "dir": SKY, "cone": 0.09, "speed": [5.0 * root, 22.0 * root], "tile": SPARK, "color": 0xffb060, "alpha": 2.5, "size": 0.035, "life": [0.35, 1.0], "gravity": 1.0, "drag": 0.8, "stretch": 0.04, "additive": true})
	var dust: Array = Soil.GROUND[clampi(ground, 0, 7)].dust
	var earth := Soil.linear(0x3a2b1e)
	var pale := Soil.linear(dust[1], 0.8).lerp(Soil.linear(0x6b5945), 0.5)
	# the pipe: long jets of mud, the fastest ones lead, so the column grows; between them finer earth without an edge
	for row: Array in [[80, 0.05, [9.0, 27.0], 0x1b120b, [0.22, 0.75], 0.09, 0.95], [90, 0.075, [4.0, 25.0], 0x2c2016, [0.4, 1.5], 0.05, 0.6], [50, 0.11, [2.0, 14.0], 0x4a3a2a, [0.5, 2.0], 0.03, 0.45]]:
		particles({"n": int(row[0] * root), "p": at, "jitter": 0.25 * root, "dir": SKY, "cone": row[1], "speed": [row[2][0] * root, row[2][1] * root], "tiles": [DUST_BOOK, SMOKE_BOOK, DUST], "color": row[3], "size": [row[4][0] * root, row[4][1] * root],
			"stretch": row[5], "alpha": row[6], "life": [1.5, 3.0], "gravity": 0.55, "drag": 0.9, "size_jitter": 0.5})
	# clods, stones and drops of mud: narrow, up for more than a second, then they rain down
	particles({"n": int(150 * root), "p": at, "jitter": 0.3 * root, "dir": SKY, "cone": 0.07, "speed": [7.0 * root, 24.0 * root], "tile": SHARD, "color": 0x19110a, "size": 0.2 * root, "size_jitter": 0.85, "life": [2.8, 4.4], "gravity": 1.0, "drag": 0.3, "spin": 9.0, "hold": true, "floor": at.y})
	particles({"n": int(170 * root), "p": at, "jitter": 0.3 * root, "dir": SKY, "cone": 0.12, "speed": [4.0 * root, 21.0 * root], "tile": CHIP, "color": 0x2c2016, "size": 0.075, "size_jitter": 0.8, "life": [2.4, 3.8], "gravity": 1.0, "drag": 0.35, "stretch": 0.05, "hold": true, "floor": at.y})
	# what stays: a thin pillar that leans in the wind, and dust that creeps over the ground
	for i in int(26 * root):
		var up := randf()
		_cloud(_smoke, at + SKY * (0.4 + 8.0 * up) * k + _any() * 0.5 * root, Vector3(WIND.x, 0.25, WIND.y) + _any() * 0.25 + SKY * 2.5 * up * root, randf_range(6.0, 12.0), 1.3 * root, randf_range(2.6, 4.4) * root, earth, pale, 0.3, 0.8, 0.0, 2, 0.35)
	for i in int(16 * root):
		var a := (i + randf()) / (16.0 * root) * TAU
		_cloud(_smoke, at + Vector3(cos(a), 0.15, sin(a)) * 0.6 * root, Vector3(cos(a), 0.12, sin(a)) * randf_range(1.5, 4.0) * root, randf_range(3.0, 6.0), 0.5 * root, randf_range(1.6, 2.6) * root, earth, pale, 0.5, 2.0, 0.0, 2)


func _debris(at: Vector3, normal: Vector3, surface: String) -> void:
	particles({"n": 44, "p": at + normal * 0.05, "dir": normal, "cone": 1.2, "speed": [3.0, 9.0], "tiles": [CHIP, SHARD], "color": CHIPS.get(surface, CHIPS.plaster), "size": 0.032, "life": [7.0, 14.0], "gravity": 1.0, "drag": 0.3, "spin": 12.0, "hold": true, "size_jitter": 0.75, "floor": floor_under(at + normal * 0.2, 20.0) + 0.01})


## The nearest surface round `at`: {position, normal, surface} or {}.
func _nearest(at: Vector3, r: float) -> Dictionary:
	var best := {}
	for x: float in [-1, 0, 1]:
		for y: float in [-1, 0, 1]:
			for z: float in [-1, 0, 1]:
				if x or y or z:
					var hit := world.ray(at, at + Vector3(x, y, z).normalized() * r, Site.LAYER_WORLD)
					if hit and (best.is_empty() or at.distance_squared_to(hit.position) < at.distance_squared_to(best.position)):
						best = hit
	return best


# the cloud of what a blast throws out of the ground or of a wall that stands
func _eject(spec: Dictionary, at: Vector3, power: float, n: Vector3) -> void:
	var k := sqrt(power / 3.0)
	var d0 := Soil.linear(spec.dust[0])
	var d1 := Soil.linear(spec.dust[1])
	var much := float(spec.cloud)
	# jets of earth and splinters, long and narrow at first
	for i in int(34.0 * k * much):
		var way := _cone(n, 0.75)
		_cloud(_smoke, at + way * 0.3, way * randf_range(7.0, 24.0) * k * minf(1.2, spec.up + 0.2), randf_range(1.0, 2.6), 0.4 * k, randf_range(1.2, 2.6) * k, _lit(d0, randf_range(0.0, 0.3)), d1, 0.85, 2.4, -3.0, 2, 0.0, 0.0, 0.045)
	# the shock drives the dust along the surface
	var x := n.cross(Vector3.RIGHT if absf(n.y) > 0.9 else SKY).normalized()
	var y := n.cross(x)
	var many := int(26.0 * k)
	for i in many:
		var a := (i + randf()) / many * TAU
		var side := x * cos(a) + y * sin(a)
		_cloud(_smoke, at + side * 0.5 * k + n * 0.15, (side + n * 0.08) * randf_range(9.0, 20.0) * k, randf_range(1.6, 3.8), 0.5 * k, randf_range(1.6, 3.0) * k, _lit(d0.lerp(d1, 0.5), 0.15), d1, 0.55, 3.4, 0.1, 2, 0.15)
	# what hangs in the air
	for i in int(11.0 * k * much):
		_cloud(_smoke, at + _any() * 1.2 * k + n * 1.2 * k, _any() * 1.1 + n * randf_range(0.5, 2.4), randf_range(5.0, 11.0), 1.4 * k, randf_range(3.0, 5.2) * k, d0.lerp(d1, 0.6), d1, 0.4, 0.9, 0.0, 1, 0.2, randf_range(0.1, 0.5))


## Burning or smoking pieces fly out of a blast, each with its tail of smoke. Their whole way is known at once: each puff waits for its time.
func _streamers(at: Vector3, n: Vector3, count: int, k: float, color: Color, hot: float) -> void:
	var under := floor_under(at + n * 0.5, 30.0)
	for i in count:
		var way := _cone(n, 1.05)
		var v := way * randf_range(9.0, 21.0) * k
		var step := randf_range(0.045, 0.06)
		var last := at
		for j in 13:
			var t := step * (j + 1)
			var p := at + v * t - SKY * 4.9 * t * t
			if p.y < under:
				break
			_cloud(_smoke, p, (p - last) / step * 0.06 + _any() * 0.3, randf_range(0.7, 1.8), 0.16 * k, randf_range(0.5, 1.0) * k, _lit(color, hot * (1.0 - j / 13.0)), color * 1.6, 0.6 * (1.0 - j / 16.0), 1.6, 0.25, 1, 0.1, t)
			last = p
		particles({"p": at, "v": v, "tile": SHARD, "color": 0x1c1612, "size": 0.09 * k, "life": 2.2, "gravity": 1.0, "drag": 0.0, "spin": 14.0, "hold": true, "floor": under + 0.03})


## Glowing bits that fly far, slow down and sink.
func _cinders(at: Vector3, n: Vector3, count: int, k: float) -> void:
	particles({"n": count, "p": at, "dir": n, "cone": 1.25, "speed": [3.0 * k, 24.0 * k], "tile": SPARK, "color": 0xff9a3c, "alpha": 2.6, "size": 0.024, "size_jitter": 0.6, "life": [0.5, 2.6], "gravity": 0.45, "drag": 1.9, "stretch": 0.028, "additive": true})


# a flash, lumps of fire that fly apart, tear and go out, and the smoke that comes out of them and rises. `fuel` = a tank burns: more fire, black smoke
func _ball(at: Vector3, power: float, of: Dictionary, fuel := false) -> void:
	var k := sqrt(power / 3.0)
	_cloud(_fire, at, Vector3.ZERO, 0.07, 3.0 * k, 9.0 * k, Soil.linear(0xfff0d0, 30.0), Soil.linear(0xffc070, 9.0), 1.0)
	_cloud(_fire, at + SKY * 0.5, Vector3.ZERO, 0.32, 7.0 * k, 9.0 * k, Soil.linear(0xff9a40, 1.6), Soil.linear(0xff5a18, 0.3), 1.0)
	var lumps := 13 if fuel else 10
	for i in lumps:
		var way := _any()
		way.y = absf(way.y) * 0.8 + 0.1
		var core := i < 3
		var s0 := randf_range(0.9, 1.5) * k
		_cloud(_fire, at + way * 0.5 * k + SKY * 0.3 * k, way * (randf_range(1.0, 3.0) if core else randf_range(6.0, 15.0)) * k, randf_range(0.5, 0.95) * (1.7 if fuel else 1.0), s0, s0 * (3.4 if core else randf_range(1.9, 2.8)),
			HOT * randf_range(0.8, 1.2), EMBER, 1.0, 4.5, 1.5, 0, randf_range(0.0, 0.1), randf() * 0.04)
	var soot0 := Soil.linear(0x14110f) if fuel else Soil.linear(0x2a2420)
	var soot1 := Soil.linear(0x2e2a27) if fuel else Soil.linear(0x6a635b)
	if of:
		soot1 = soot1.lerp(Soil.linear(of.dust[1], 0.8), 0.25 if fuel else 0.45)
	for i in int((20.0 if fuel else 16.0) * k):
		var way := _any()
		way.y = absf(way.y)
		_cloud(_smoke, at + way * randf_range(0.6, 1.8) * k, way * randf_range(1.5, 5.5) * k, randf_range(2.6, 6.0), 1.0 * k, randf_range(2.6, 4.4) * k, _lit(soot0, randf_range(0.15, 0.9)), soot1, 0.8, 1.4, 0.9, 1, 0.0, randf_range(0.03, 0.22))
	# the hot middle goes up as a column and takes the smoke with it
	for i in int((16.0 if fuel else 10.0) * k):
		var up := randf()
		_cloud(_smoke, at + SKY * (0.8 + 1.6 * up) * k + _any() * 0.6 * k, SKY * lerpf(1.6, 5.2, up) * k + _any() * 0.5, randf_range(5.0, 10.0), 1.3 * k, lerpf(2.6, 5.4, up) * k, _lit(soot0, randf_range(0.1, 0.5)), soot1, 0.6, 0.55, 0.15, 1, 0.1, randf_range(0.15, 0.6))
	_streamers(at + SKY * 0.3, SKY, int(9.0 * k), k, soot0 * 1.5, 0.8)
	_cinders(at + SKY * 0.3, SKY, int(90.0 * k), k)


# the blast of a shaped charge: its force goes into the jet
func _shaped(at: Vector3, jet: Vector3, of: Dictionary) -> void:
	var soften := func(soot: int, i: int) -> Color: return Soil.linear(soot).lerp(Soil.linear(of.dust[i]), 0.75) if of else Soil.linear(soot)
	var ring0: Color = soften.call(0x2e2b29, 0)
	var ring1: Color = soften.call(0x74706b, 1)
	var puff1: Color = soften.call(0x8d8984, 1)
	var x := jet.cross(Vector3.RIGHT if absf(jet.y) > 0.9 else SKY).normalized()
	var y := jet.cross(x)
	var white := Soil.linear(0xffb050, 7.0)
	_cloud(_fire, at, Vector3.ZERO, 0.07, 0.8, 3.2, Soil.linear(0xfff4dc, 34.0), white, 1.0)
	_cloud(_fire, at, jet * -3.0, 0.16, 0.5, 1.6, white, Soil.linear(0xa02808, 1.2), 0.9, 4.0)
	for i in 26:           # the ring: fast along the wall, soon still
		var a := (i + randf()) / 26.0 * TAU
		_cloud(_smoke, at - jet * 0.15, (x * cos(a) + y * sin(a)) * randf_range(6.0, 13.0) - jet * randf_range(1.0, 3.0), randf_range(1.8, 4.0), 0.45, randf_range(1.6, 2.6), ring0, ring1, 0.5, 4.5, 0.25, 1, 0.35)
	for i in 5 if of else 9:       # the puff back
		_cloud(_smoke, at - jet * 0.2, _any() * 1.2 - jet * randf_range(3.0, 9.0), randf_range(2.2, 4.7), 0.5, randf_range(1.9, 3.2), ring0, puff1, 0.55, 3.0, 0.4, 1, 0.25)
	_streamers(at - jet * 0.2, -jet, 6, 0.6, Soil.linear(0x2a2624), 0.7)
	_cinders(at - jet * 0.2, -jet, 50, 0.7)
	for i in 8:            # behind the wall: smoke and dust into the room
		_cloud(_smoke, at + jet * 0.5, _any() * 1.5 + jet * randf_range(4.0, 12.0), randf_range(1.5, 3.5), 0.4, randf_range(1.3, 2.1), Soil.linear(0x4a4642), Soil.linear(0xc9c2b6), 0.6, 3.5, 0.2, 2)


# the white-hot metal: a thin flame along the jet to the next wall, sparks back and along it
func _jet(at: Vector3, back: Vector3, jet: Vector3) -> void:
	var hit := world.ray(at, at + jet * JET, Site.LAYER_WORLD)
	var free := minf(JET, at.distance_to(hit.position) if hit else JET)
	var length := maxf(0.5, free)
	particles({"n": 2, "p": at + jet * length / 2.0, "tile": JET_TILE, "color": 0xfff0c8, "alpha": 4.0, "size": [0.42, 0.3], "axis": jet, "axis_len": length / 0.42, "life": 0.16, "additive": true, "size_jitter": 0.1})
	particles({"n": 44, "p": at, "dir": back, "cone": 1.25, "speed": [6.0, 26.0], "tile": SPARK, "color": 0xffe2a8, "alpha": 3.0, "size": 0.035, "life": [0.25, 0.7], "gravity": 1.0, "drag": 4.0, "stretch": 0.08, "additive": true})
	if free >= 1.0:
		particles({"n": 36, "p": at + jet * 0.35, "dir": jet, "cone": 0.2, "speed": [0.35 * free * JET_DRAG, free * JET_DRAG], "tile": SPARK, "color": 0xfff0c8, "alpha": 3.0, "size": 0.04, "life": [0.3, 0.8], "gravity": 1.0, "drag": JET_DRAG, "stretch": 0.1, "additive": true})


# a hand grenade: a flash that is over before the eye knows it, the black breath of the TNT, a ring of dust, a fountain of earth
func _frag(at: Vector3, surface: String, normal: Vector3, splinters: int) -> void:
	# without ground under it: the wall beside it
	var near := {"position": at, "normal": normal, "surface": surface} if surface else _nearest(at, 1.5)
	if near:
		soot.add(near.position, near.normal, 2.2)
		_debris(near.position, near.normal, near.surface)
	var soft := surface in Ballistics.NADE_SOFT
	_open = 0.1 if _roofed(at + SKY * 0.3) else 1.0
	var mud := Soil.linear(0x3f352a if soft else 0x77726a)
	var pale := Soil.linear(0x7d705c if soft else 0xa9a49a)
	var black := Soil.linear(0x1d1a18)
	var grey := Soil.linear(0x5c5650)
	var middle := at + SKY * 0.35
	_cloud(_fire, middle, Vector3.ZERO, 0.06, 1.0, 4.2, Soil.linear(0xfff0d0, 26.0), Soil.linear(0xffc070, 6.0), 1.0)
	for i in 5:      # TNT burns for a tenth of a second
		var way := _cone(SKY, 1.5)
		_cloud(_fire, middle + way * 0.15, way * randf_range(3.0, 9.0), randf_range(0.12, 0.24), 0.5, randf_range(1.0, 1.7), HOT, EMBER, 1.0, 5.0, 0.0, 0, randf_range(0.0, 0.2))
	for i in 9:      # its black breath
		var way := _cone(SKY, 1.3)
		_cloud(_smoke, middle + way * 0.3, way * randf_range(2.0, 6.5), randf_range(1.2, 3.2), 0.5, randf_range(1.5, 2.7), _lit(black, randf_range(0.2, 0.8)), grey, 0.85, 2.6, 0.5, 1, 0.0, randf_range(0.0, 0.08))
	for i in 18:      # a fountain, narrow jets first
		var way := _cone(SKY, 0.6)
		_cloud(_smoke, at + way * 0.1, way * randf_range(6.0, 17.0), randf_range(0.8, 1.9), 0.25, randf_range(0.7, 1.6), _lit(mud, 0.2), pale, 0.9, 2.6, -3.5, 2, 0.0, 0.0, 0.045)
	for i in 20:      # the shock drives the dust over the ground
		var a := (i + randf()) / 20.0 * TAU
		_cloud(_smoke, at + SKY * 0.12, Vector3(cos(a), 0.06, sin(a)) * randf_range(7.0, 15.0), randf_range(1.3, 3.0), 0.3, randf_range(1.0, 2.0), _lit(mud, 0.1), pale, 0.6, 3.8, 0.1, 2, 0.1)
	for i in 6:      # it hangs there
		_cloud(_smoke, at + _any() * 0.6 + SKY * 0.9, _any() * 0.6 + SKY * 0.5, randf_range(4.0, 8.0), 1.0, randf_range(2.0, 3.4), mud.lerp(pale, 0.7), pale, 0.35, 0.9, 0.0, 1, 0.2, randf_range(0.05, 0.3))
	particles({"n": 80 if soft else 46, "p": at, "dir": SKY, "cone": 0.85, "speed": [4.0, 17.0], "tiles": [SHARD, CHIP], "color": 0x241d15 if soft else 0x5d5851, "size": 0.055, "size_jitter": 0.85, "life": [6.0, 12.0], "gravity": 1.0, "drag": 0.3, "spin": 12.0, "hold": true, "floor": at.y - 0.02})
	particles({"n": splinters, "p": middle, "dir": SKY, "cone": 1.5, "speed": [18.0, 60.0], "tile": SPARK, "color": 0xffd9a0, "alpha": 3.0, "size": 0.03, "life": [0.06, 0.24], "gravity": 0.4, "drag": 2.5, "stretch": 0.05, "additive": true})
	_cinders(middle, SKY, 22, 0.7)


# ---------------------------------------------------------------- electric arcs

## A short circuit at `at` on a surface: sparks, hot drops, a puff of smoke, then arcs that crackle for `life` s. `power`
## scales the sparks and the light, `size` the arcs (1 = up to 16 cm).
func electric(at: Vector3, normal: Vector3, power := 1.0, life := 1.0, size := 1.0) -> void:
	if marks == null:
		return
	if _zaps.size() >= MAX_ZAPS:
		_zaps.pop_front()
	_zaps.append({"p": at, "n": normal.normalized(), "power": power, "life": life, "size": size, "t": 0.0, "next": 0.0})
	sparks(at, normal, roundi(16.0 * power), [2.0, 6.0], 0.02)
	particles({"n": roundi(8.0 * power), "p": at, "dir": normal, "cone": 1.3, "speed": [0.5, 2.2], "tile": SPARK, "color": 0xffe2a8, "size": 0.012, "life": [0.7, 1.3], "gravity": 1.0, "drag": 0.4, "stretch": 0.01, "additive": true, "hold": true})
	particles({"n": 3, "p": at, "v": normal * 0.3, "spread": 0.2, "tile": SMOKE_BOOK, "color": 0x55575a, "alpha": 0.55, "size": [0.08, 0.45], "life": 1.6, "drag": 2.0, "spin": 0.6})
	flash(at + normal * 0.1, "arc", power)


func _zap(dt: float) -> void:
	for k in range(_zaps.size() - 1, -1, -1):
		var z := _zaps[k]
		z.t += dt
		z.next -= dt
		if z.t >= z.life:
			_zaps.remove_at(k)
			continue
		if z.next > 0.0:
			continue
		var left: float = 1.0 - z.t / z.life
		z.next = randf_range(0.025, 0.08) / (0.5 + left)
		if randf() > 0.3 + 0.6 * left:       # a pause in the crackle
			continue
		for j in 1 + int(randf() * (1.0 + 3.0 * left * minf(1.0, z.power))):
			_bolt(z.p + _in_plane(z.n) * randf_range(0.0, 0.04) * z.size + z.n * 0.01, z.p + _in_plane(z.n) * randf_range(0.05, 0.16) * z.size + z.n * randf_range(0.0, 0.06) * z.size, 0.008 * z.size)
		particles({"p": z.p + z.n * 0.03, "tile": GLOW, "color": 0x8fb0ff, "alpha": 0.8, "size": randf_range(0.12, 0.3) * z.size * (0.5 + left), "life": 0.05, "additive": true})
		if randf() < 0.15 + 0.5 * left:
			sparks(z.p, z.n, 1 + int(5.0 * left * z.power), [1.5, 4.0], 0.014)
		flash(z.p + z.n * 0.1, "arc", randf_range(0.4, 1.0) * (0.3 + 0.7 * left) * z.power)


static func _in_plane(n: Vector3) -> Vector3:
	return n.cross(SKY if absf(n.y) < 0.9 else Vector3.RIGHT).normalized().rotated(n, randf() * TAU)


func _bolt(a: Vector3, b: Vector3, width: float) -> void:
	var points: Array[Vector3] = []
	points.resize(9)
	points[0] = a
	points[8] = b
	var step := 8
	while step > 1:
		for i in range(0, 8, step):
			points[i + step / 2] = points[i].lerp(points[i + step], randf_range(0.4, 0.6)) + _any() * points[i].distance_to(points[i + step]) * 0.35
		step /= 2
	for i in 8:
		var way := points[i + 1] - points[i]
		var length := way.length()
		if length < 1e-4:
			continue
		var middle := (points[i] + points[i + 1]) / 2.0
		particles({"p": middle, "tile": SPARK, "color": 0xeef3ff, "alpha": 2.0, "size": width, "axis": way / length, "axis_len": maxf(1.01, length / width + 0.5), "life": 0.1, "additive": true, "hold": true, "size_jitter": 0.0})
		particles({"p": middle, "tile": SPARK, "color": 0x4a6cff, "alpha": 0.8, "size": width * 4.0, "axis": way / length, "axis_len": maxf(1.01, length / (width * 4.0) + 1.0), "life": 0.1, "additive": true, "hold": true, "size_jitter": 0.0})


## All marks and particles go: a house is new.
func clear() -> void:
	if marks == null:
		return
	marks.clear()
	soot.clear()
	for set_: FxParticles in [_mix, _add, _fire, _smoke, _flame]:
		set_.clear()
	air.clear()
	_zaps.clear()
	_stains.clear()
