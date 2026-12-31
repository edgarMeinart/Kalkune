class_name ZombieEffects
extends RefCounted
## What the zombies need of the modules fx, audio, destruction and hud. Each of them can be missing.

enum Tile { SMOKE = 0, DUST = 1, SPARK = 2, DROP = 3, CHIP = 4, SHARD = 6, GLOW = 7, SMOKE_BOOK = 17 }                 ## fx/particles.png and volumes.png
enum Mark { BLOOD_A = 9, BLOOD_B = 10, SCORCH = 12 }                               ## fx/decals.png

var world: World


func _init(game: World) -> void:
	world = game


func ears() -> Vector3:
	var camera := world.get_viewport().get_camera_3d()
	return camera.global_position if camera else Vector3.ZERO


func floor_under(at: Vector3, most := 6.0) -> float:
	var hit := world.ray(at, at + Vector3.DOWN * most, Site.LAYER_WORLD)
	return hit.position.y if hit else -INF


func particles(spec: Dictionary) -> void:
	var fx := world.module(&"fx")
	if fx and fx.has_method("particles"):
		fx.particles(spec)


func flash(at: Vector3, kind: String) -> void:
	var lamps := world.module(&"lamps")
	if lamps:
		lamps.flash(at, kind)


func blood(at: Vector3, way: Vector3, size := 0.35) -> void:
	var fx := world.module(&"fx")
	if fx:
		fx.blood(at, way, size)


## A blow at a wall of sandbags: sand jumps out of the cloth.
func sand(at: Vector3, way: Vector3, hard := false) -> void:
	var many := 2 if hard else 1
	particles({"n": 9 * many, "p": at, "dir": (way + Vector3.UP * 0.8).normalized(), "cone": 0.7, "speed": [0.8, 2.6], "tile": Tile.CHIP, "color": 0xb79a6c, "size": 0.014, "life": 0.8, "gravity": 1.0, "drag": 0.8, "hold": true, "jitter": 0.15})
	particles({"n": 3 * many, "p": at, "v": way * 0.5 + Vector3.UP * 0.3, "spread": 0.4, "tile": 18, "color": 0xb8a07a, "alpha": 0.35, "size": [0.15, 0.55], "life": 1.1, "drag": 2.0, "jitter": 0.15})
	sound("dig_push" if hard else "dig_hand", at, 1.0, 0.0, randf_range(0.85, 1.05))
	sound("dig_soil_fall", at, 0.6, 0.1, randf_range(1.1, 1.3))


## A stain on the floor.
func stain(at: Vector3, tile: Mark, size: float) -> void:
	var fx := world.module(&"fx")
	if fx and fx.get("marks"):
		fx.marks.add(at, Vector3.UP, tile, size)


## The first alarm of a visit asks for its sound file: it plays when the file is there.
func alarm(title: String, delay := 0.0) -> void:
	var audio := world.module(&"audio")
	if audio == null:
		return
	var until := Time.get_ticks_msec() + 20000
	if delay > 0.0:
		await world.get_tree().create_timer(delay).timeout
	while audio.has_method("has") and not audio.has(title) and Time.get_ticks_msec() < until:
		await world.get_tree().create_timer(0.1).timeout
	audio.play(title)


func sound(title: String, at: Variant = null, volume := 1.0, delay := 0.0, rate := 1.0) -> void:
	var audio := world.module(&"audio")
	if audio == null:
		return
	if delay > 0.0 or rate != 1.0:
		audio.play(title, at, volume, delay, null, rate)
	else:
		audio.play(title, at, volume)


## A voice of module `audio` that stays, or null.
func voice(title: String, at: Variant, options: Dictionary) -> Object:
	var audio := world.module(&"audio")
	return audio.voice(title, at, options) if audio and audio.has_method("voice") else null


## A moving source with the same wall filter and travel time as a car.
func engine(title: String, at: Vector3) -> Object:
	var audio := world.module(&"audio")
	return audio.loop(title, at) if audio and audio.has_method("loop") else null


func load_sounds() -> void:
	var audio := world.module(&"audio")
	if audio and audio.has_method("load_siege"):
		audio.load_siege()


func deafen(by: float) -> void:
	var audio := world.module(&"audio")
	if audio and audio.has_method("deafen"):
		audio.deafen(by)


func quake(at: Vector3, power: float) -> void:
	var destruction := world.module(&"destruction")
	if destruction and destruction.has_method("quake"):
		destruction.quake(at, power)


## The own player sits in a vehicle: his sight stays still.
func rides() -> bool:
	var vehicles := world.module(&"vehicles")
	return vehicles != null and vehicles.has_method("seated") and vehicles.seated()


func water_over(at: Vector3) -> float:
	var deep := 0.0
	for title: StringName in [&"territory", &"plants"]:
		var module := world.module(title)
		if module and module.has_method("water_depth"):
			deep = maxf(deep, module.water_depth(at))
	return deep


