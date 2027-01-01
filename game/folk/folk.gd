extends Node3D
## The survivors (folk.js): people in different parts of the map who are under attack, shoot back and call for help, and the squads
## of the strongpoints (#95; squads.gd). The server owns their health, their shots and their ways (they follow
## the trail of a player); this page draws them, their shots, their wounds and the signal rockets.

const LIFT := 4.0                  ## s of the held key
const REACH := 2.0                 ## m to a wounded one
const SPEAK := 2.6
const MISS := 0.04                 ## m for each m of the way, at most
const TRACER := 0.09               ## s
const CLEAR := 0.55                ## m between a streak and a player
const FALLEN := 25.0               ## s that a dead one lies
const FLARE_UP := 2.7              ## s
const FLARE_FOR := 13.0
const FLARE_HIGH := 70.0           ## m
const SOUND := 340.0               ## m/s: the pop of a rocket comes later

class Flare:
	var node: MeshInstance3D
	var light: ShaderMaterial
	var from: Vector3
	var t := 0.0
	var smoke := 0.0
	var lean := randf() * TAU

var all: Dictionary[int, Survivor] = {}
var squads := Squads.new()
var warnings: FolkWarnings
var lines: FolkLines                     ## what the people without a squad have before their guns

var _world: World
var _net: Node
var _effects: ZombieEffects
var _view := Actor.View.new()
var _flares: Array[Flare] = []
var _tracers: Array[Array] = []    ## [from, to, s left]
var _lines := ImmediateMesh.new()
var _light := ShaderMaterial.new()      ## of a signal rocket
var _trace := _shine()             ## of a bullet on its way


func setup(world: World) -> void:
	_world = world
	_effects = ZombieEffects.new(world)
	_net = world.module(&"net")
	squads.name = "Squads"
	add_child(squads)
	warnings = FolkWarnings.new(self, world)
	squads.setup(world, self)
	lines = FolkLines.new(world, self, squads.say)
	var node := MeshInstance3D.new()
	node.mesh = _lines
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	_trace.vertex_color_use_as_albedo = true
	_trace.vertex_color_is_srgb = true
	node.material_override = _trace
	add_child(node)
	_light.shader = load("res://folk/flare.gdshader")
	_light.set_shader_parameter("spot", _spot())
	if _net:
		_net.event.connect(_on_event)
		_net.closed.connect(func(_reason: String) -> void: clear())


func warm_up() -> void:
	await Shaders.grains(self, _world.player.camera, [_trace, _light], [])


static func _shine() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.disable_fog = true
	return m


## The light of a signal rocket: white, then red.
static func _spot() -> GradientTexture2D:
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.12, 0.4, 1.0])
	fall.colors = PackedColorArray([Color8(255, 240, 225), Color8(255, 90, 60), Color8(255, 40, 20, 64), Color8(255, 20, 10, 0)])
	var out := GradientTexture2D.new()
	out.gradient = fall
	out.fill = GradientTexture2D.FILL_RADIAL
	out.fill_from = Vector2(0.5, 0.5)
	out.fill_to = Vector2(1.0, 0.5)
	return out


# ---------------------------------------------------------------- for the other modules

## Survivor `id` for the zombies, null = he is dead, gone or rides.
func prey(id: int) -> ZombieBrain.Prey:
	var n: Survivor = all.get(id)
	return n.prey if n and n.state != "dead" and (n.state != "ride" or n.convoy) else null


func name_of(id: int) -> String:
	return all[id].name if all.has(id) else ""


## What the use key does at a survivor for a player at `feet`: as Quests.usable, or {}.
func use_at(feet: Vector3) -> Dictionary:
	var best: Survivor = null
	var least := SPEAK
	for id in all:
		var n := all[id]
		if n.state == "dead" or n.state == "ride" or absf(n.position.y - feet.y) > 1.8:
			continue
		var down := n.state == "down"
		var d := Vector2(n.position.x - feet.x, n.position.z - feet.z).length() - (1.0 if down else 0.0)
		var first := down and best and best.state != "down"      # a wounded one goes before all who stand
		if (d < least or first) and (not down or d < REACH) and not (best and best.state == "down" and not down):
			best = n
			least = d
	if best == null:
		return {}
	var people := _world.module(&"people")
	var quests: Quests = people.quests if people else null
	var who := {"name": best.name}
	if best.state == "down":
		if quests and quests.needs_bag(best.quest):
			return {}
		return {"rank": UseKey.WOUNDED, "key": "f%d" % best.id, "text": "call.lift", "with": who, "hold": LIFT, "event": {"t": "lift", "f": best.id}, "sound": "call_bandage"}
	var sectors := _world.module(&"sectors") as Sectors
	if best.convoy == "crew":
		return {}
	if (best.quest or best.convoy) and best.state != "follow" and (best.convoy or quests and quests.leads(best.quest) or sectors and sectors.leads(best.id)):
		return {"key": "f%dl" % best.id, "text": "call.lead", "with": who, "hold": 0.0, "event": {"t": "lead", "f": best.id}}
	if best.sec:
		return {}                      # `squads.usable`, for those who look at him
	if best.quest == 0:
		return {"key": "f%dg" % best.id, "text": "call.greet", "with": who, "hold": 0.0, "event": {"t": "greet", "f": best.id}}
	return {}


## Those who lie wounded near the player: marks on the screen.
func wounded() -> Array[Survivor]:
	var out: Array[Survivor] = []
	for id in all:
		if all[id].state == "down" and _away(all[id]) < 90.0:
			out.append(all[id])
	return out


## The use key at the crate of a squad and at one of its people.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	if _net == null or _net.mode != "play" or not _net.alive or _net.seated:
		return {}
	var crate := squads.usable(from, to)
	if crate:
		return crate
	var best: Survivor = null
	var least := SPEAK
	for id in all:
		var n := all[id]
		if n.sec.is_empty() or n.state in ["dead", "down"] or n.actor == null:
			continue
		var d := n.position.distance_to(_world.player.position)
		if d < least and from.direction_to(to).dot(from.direction_to(n.actor.bone_world("spine_03").origin)) > 0.9:
			best = n
			least = d
	if best == null:
		return {}
	var who := squads.card(best)
	return {"dist": least, "parts": who[0], "text": who[1], "use": func() -> void: _net.send({"t": "greet", "f": best.id})}


func map_marks() -> Array[Dictionary]:
	return squads.map_marks()


func stats() -> Dictionary:
	return {"squads": squads.stats(), "folk": all.values().map(func(n: Survivor) -> Array: return [n.id, n.name, n.state, ZombieBrain.rounded(n.position), n.hp, n.quest, n.actor != null]), "flares": _flares.size()}


# ---------------------------------------------------------------- the server

func _away(n: Survivor) -> float:
	return n.position.distance_to(_effects.ears())


func _female(n: Survivor) -> bool:
	var players := _world.module(&"players")
	return players != null and n.look < players.looks.size() and players.looks[n.look].body == "f"


func voice(n: Survivor, title: String, up := 0.0, level := 1.0) -> void:
	_effects.sound("%s_%s" % [title, "f" if _female(n) else "m"], n.position + Vector3(0, up, 0), level)


func _put(e: Dictionary, first := false) -> void:
	var n: Survivor = all.get(int(e.id))
	if n == null:
		_effects.load_sounds()
		n = Survivor.new(e)
		all[n.id] = n
	var was := n.state
	var battles := n.battles
	n.take(e, first or was == "")
	if n.sec and was and not first:
		squads.promoted(n, battles)
	if first or was == "":
		return
	if n.state == "down" and was != "down":
		voice(n, "call_pain")
		var hud := _world.module(&"hud")
		if hud and _away(n) < 60.0:
			hud.note([&"skull", I18n.text("call.down", {"name": n.name})])
	elif was == "down" and n.state != "down" and n.state != "dead":
		voice(n, "call_relief")


func _drop(n: Survivor) -> void:
	squads.left(n)
	n.leave()
	all.erase(n.id)


func clear() -> void:
	for id: int in all.keys():
		_drop(all[id])
	for f in _flares:
		f.node.queue_free()
	_flares.clear()
	_tracers.clear()
	_lines.clear_surfaces()
	squads.clear()
	if warnings:
		warnings.clear()
	lines.clear()


func _on_event(ev: Dictionary) -> void:
	var n: Survivor = all.get(int(ev.f)) if ev.get("f") is float or ev.get("f") is int else null
	match ev.t:
		"welcome":
			clear()
			for e: Dictionary in ev.get("folk", []):
				_put(e, true)
			lines.hello()
		"folk":
			for e: Dictionary in ev.list:
				_put(e)
		"fmove":
			for row: Array in ev.f:
				if all.has(int(row[0])):
					all[int(row[0])].goal = Vector3(row[1], row[2], row[3])
					all[int(row[0])].turn_to(row[4])
		"fpose":
			for row: Array in ev.l:
				if all.has(int(row[0])):
					all[int(row[0])].pose_to(int(row[1]), int(row[2]))
		"fshot":
			if n:
				_shot(n, int(ev.z), int(ev.hit))
		"fhurt":
			if n:
				if ev.hp < n.hp:
					if n.actor:
						n.actor.hit_react("chest", Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), 0)
					_effects.sound("z_claw", n.position, 0.8)
				n.hp = ev.hp
		"fgone":
			if n and ev.why == "dead" and n.sec:
				squads.fell(n)
			if n and ev.why == "dead" and n.actor:
				n.state = "dead"
				n.gone_in = FALLEN
				n.actor.die()
			elif n:
				_drop(n)
		"flare":
			fire_flare(Vector3(ev.p[0], ev.p[1], ev.p[2]))
	squads.take(ev)


## One round at zombie `id`: `hit` = 0 a miss, 1 the body, 2 the head.
func _shot(n: Survivor, id: int, hit: int) -> void:
	var zombies := _world.module(&"zombies")
	var z: Zombie = zombies.all.get(id) if zombies else null
	if z == null:
		return
	var works := _world.module(&"works")
	var mounted: bool = works != null and works.nests != null and works.nests.has_gun(n.id)
	n.fires(not mounted)
	n.aim_to(z, 1.6)
	var to := z.draw + (Survivor.head(z) if hit == 2 else Survivor.chest(z))
	if hit == 0:                       # beside him, but no farther than a barrel in the hands goes aside
		to = z.draw + n.aim_at + Vector3(randf_range(-0.8, 0.8), randf_range(-0.4, 0.7), randf_range(-0.8, 0.8)).limit_length(MISS * n.position.distance_to(z.draw))
	var from := n.position + Vector3(0, 1.4, 0)
	if mounted:
		from = works.nests.muzzle_of(n.id)
	elif n.actor and n.actor.has_model():
		n.actor.fire()
		from = n.actor.muzzle_world()
	var wall: Dictionary = FolkLines.hit(_world, from, to, squads.watch.own(n))      # what came between him and the zombie since the last report
	if wall:
		to = wall.position
		hit = 0
	var way := from.direction_to(to)
	var audio := _world.module(&"audio")
	if mounted:
		works.nests.fires(n.id, from, way)
	elif audio:
		audio.shot(n.weapon, from)
	if _away(n) > 220.0:
		var battles := _world.module(&"battles")
		if battles:
			battles.far_shot(from, to)
		return
	var fx := _world.module(&"fx")
	if n.actor and fx and not mounted:
		fx.flash(from + way * 0.25, Guns.id(n.weapon), 1.0, [from])
		fx.muzzle(from, way, n.weapon)
	if not mounted and not FolkWatch.meets(from, to, FolkWatch.standing(_world), CLEAR):      # a miss goes aside: never past the ear of a player
		_tracers.append([from, to, TRACER])
	if hit:
		_effects.blood(to, way)
		if audio:
			audio.impact("flesh", to)


# ---------------------------------------------------------------- the signal rockets

## The flare of a call for help, of a strongpoint, or one of those after a won war (`campaign`).
func fire_flare(at: Vector3) -> void:
	var f := Flare.new()
	f.from = at
	f.node = MeshInstance3D.new()
	f.light = _light.duplicate()
	f.node.mesh = QuadMesh.new()
	f.node.material_override = f.light
	f.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	f.node.position = at
	add_child(f.node)
	_flares.append(f)
	_effects.sound("call_flare", at, 1.0, at.distance_to(_effects.ears()) / SOUND)


func _burn(delta: float) -> void:
	var eye := _effects.ears()
	for i in range(_flares.size() - 1, -1, -1):
		var f := _flares[i]
		f.t += delta
		if f.t > FLARE_FOR:
			f.node.queue_free()
			_flares.remove_at(i)
			continue
		var up := minf(1.0, f.t / FLARE_UP)
		var fall := maxf(0.0, f.t - FLARE_UP)
		var side := up * 6.0 + fall * 0.9
		f.node.position = f.from + Vector3(cos(f.lean) * side, FLARE_HIGH * (1.0 - (1.0 - up) ** 2) - fall * 3.6, sin(f.lean) * side)
		# it stays visible from a kilometre: never smaller than some pixels
		var d := f.node.position.distance_to(eye)
		f.node.scale = Vector3.ONE * maxf(3.0, d * 0.035) * randf_range(0.85, 1.15) * (0.5 if up < 1.0 else 1.0)
		f.light.set_shader_parameter("strength", minf(1.0, (FLARE_FOR - f.t) / 2.0))
		f.smoke -= delta
		if f.smoke < 0.0 and d < 500.0:
			f.smoke = 0.09
			var fx := _world.module(&"fx")
			if fx:
				fx.particles({"n": 1, "p": f.node.position, "spread": 0.2, "tile": fx.SMOKE_BOOK, "color": 0x8a5a55, "alpha": 0.35, "size": [0.4, 2.4], "life": 4.0, "drag": 0.5})


# the light of the bullets on their way
func _draw_tracers(delta: float) -> void:
	if _tracers.is_empty():
		return
	_lines.clear_surfaces()
	for i in range(_tracers.size() - 1, -1, -1):
		_tracers[i][2] -= delta
		if _tracers[i][2] <= 0.0:
			_tracers.remove_at(i)
	if _tracers.is_empty():
		return
	_lines.surface_begin(Mesh.PRIMITIVE_LINES)
	for row in _tracers:
		_lines.surface_set_color(Color(1.0, 0.776, 0.416, 0.6 * row[2] / TRACER))
		_lines.surface_add_vertex(row[0])
		_lines.surface_add_vertex(row[1])
	_lines.surface_end()


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	_burn(delta)
	_draw_tracers(delta)
	squads.step(delta)
	if warnings:
		warnings.step(delta)
	lines.step()
	if all.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_view.eye = camera.global_position
	_view.planes = camera.get_frustum()
	for id: int in all.keys():
		var n := all[id]
		if n.gone_in > 0.0:
			n.gone_in -= delta
			if n.gone_in <= 0.0:
				_drop(n)
				continue
		var stands := n.step(delta, _world, _view, self)
		if n.sec:
			squads.tag(n, _view.eye)
		if stands and not n.sec and n.state == "shoot" and _away(n) < 90.0:
			n.voice_in -= delta
			if n.voice_in < 0.0:
				n.voice_in = randf_range(6.0, 14.0)
				voice(n, "call_shout", 1.6)
	squads.part_tags(camera)

