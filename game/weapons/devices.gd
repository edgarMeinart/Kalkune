class_name Devices
extends Node3D
## The lasers and the lights on the guns of all players (devices.js): the red dot where the line of the shot meets the
## first surface, a faint beam before the gun, and the light of a lamp as one held light near the place it points at.

const LASER_RANGE := 120.0
const BEAM := 3.0
const TORCH_REACH := 5.0
const BEFORE := 0.45             ## m from the middle of a person to the light of the own torch before him
const LONGER := 3.0              ## m in a second that this light goes out again when he is gone

class Holder:
	var laser := false
	var red := false              ## the torch of an electrician
	var dot: MeshInstance3D
	var beam: MeshInstance3D
	var light: Object
	var reach := INF              ## m from the eye to the light, for the own torch
	var seen := true

var combat: Combat
var holders: Dictionary[int, Holder] = {}
var _dot_material := StandardMaterial3D.new()
var _glow_material := StandardMaterial3D.new()
var _beam_material := StandardMaterial3D.new()


func _init(weapons: Combat) -> void:
	combat = weapons
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var spot := GradientTexture2D.new()
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	spot.width = 64
	spot.height = 64
	spot.gradient = Gradient.new()
	spot.gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 1.0])
	spot.gradient.colors = PackedColorArray([Color.WHITE, Color(0.9, 0.9, 0.9), Color(0.25, 0.25, 0.25), Color.BLACK])
	for m: StandardMaterial3D in [_dot_material, _glow_material, _beam_material]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_fog = true
	for m: StandardMaterial3D in [_dot_material, _glow_material]:
		m.albedo_texture = spot
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	_dot_material.albedo_color = Color(2.5, 0.6, 0.45)
	_glow_material.albedo_color = Color(1.25, 1.2, 1.1)
	_beam_material.vertex_color_use_as_albedo = true


func _make(laser: bool) -> Holder:
	var h := Holder.new()
	h.laser = laser
	h.dot = MeshInstance3D.new()
	h.dot.mesh = QuadMesh.new()
	h.dot.material_override = _dot_material if laser else _glow_material
	h.dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(h.dot)
	if laser:
		h.beam = MeshInstance3D.new()
		h.beam.mesh = ImmediateMesh.new()
		h.beam.material_override = _beam_material
		h.beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h.beam)
	return h


## In each frame for each holder whose device is on. `from` = the front of the device, `eye`, `way` = the line of the
## shot, `own` = the own player (no glow of the lamp in the own eyes), `reach` = how far from the eye the light stands.
func show_device(id: int, laser: bool, from: Vector3, eye: Vector3, way: Vector3, own: bool, reach := TORCH_REACH) -> void:
	var h: Holder = holders.get(id)
	var red := not laser and combat.job_of(combat.my_id() if id < 0 else id) == "electrician"
	if h and (h.laser != laser or h.red != red and h.light != null):
		_drop(id)
		h = null
	if h == null:
		h = _make(laser)
		holders[id] = h
	h.seen = true
	var far := LASER_RANGE if laser else reach + 0.5
	var hit := combat.trace.reach(eye, way, far)
	var d: float = hit.dist if hit else far
	var body := combat.trace.living(eye, eye + way * d, -1, id)
	if body:
		d = body.dist
	if not laser:
		if own:
			h.reach = minf(reach_to(eye, way, reach, people()), h.reach + LONGER * get_process_delta_time())
			reach = h.reach
		var at := eye + way * maxf(0.3, minf(reach, d - 0.4))
		if h.light:
			h.light.position = at
		else:
			h.red = red
			h.light = combat.flash("torch_red" if red else "torch", at)
		h.dot.visible = not own
		h.dot.position = from
		h.dot.scale = Vector3.ONE * 0.14
		return
	h.dot.visible = d < LASER_RANGE
	h.dot.position = eye + way * maxf(0.0, d - 0.015)      # a little toward the eye of the shooter
	h.dot.scale = Vector3.ONE * maxf(0.022, 0.0045 * h.dot.position.distance_to(combat.view.origin))
	var to := eye + way * d - from
	var length := to.length()
	var mesh := h.beam.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	mesh.surface_set_color(Color(0.38, 0.06, 0.04))
	mesh.surface_add_vertex(from)
	mesh.surface_set_color(Color.BLACK)
	mesh.surface_add_vertex(from + to * minf(BEAM, length) / maxf(length, 1e-3))
	mesh.surface_end()


## How far from the eye the light of the own torch stands: before each of `feet` that is near in the view. The light is a point. Behind somebody
## it shone on his far side, and the player saw a black figure.
static func reach_to(eye: Vector3, way: Vector3, reach: float, feet: PackedVector3Array) -> float:
	var flat := Vector2(way.x, way.z)
	if flat.length() < 0.3:                # he looks at the ground or into the sky
		return reach
	flat = flat.normalized()
	for at in feet:
		var to := Vector2(at.x - eye.x, at.z - eye.z)
		var ahead := to.dot(flat)
		if ahead > 0.0 and ahead - BEFORE < reach and absf(to.cross(flat)) < 0.3 + ahead and absf(at.y + 1.0 - eye.y) < 2.0:
			reach = ahead - BEFORE
	return reach


## The feet of all who can stand before the own torch.
func people() -> PackedVector3Array:
	var out := PackedVector3Array()
	var players := combat.world.module(&"players")
	if players:
		for p: Dictionary in players.living():
			if not p.get("seat"):
				out.append(p.feet)
	var folk := combat.world.module(&"folk")
	if folk:
		for n: Survivor in folk.all.values():
			out.append(n.position)
	var zombies := combat.world.module(&"zombies")
	if zombies:
		for z: Zombie in zombies.all.values():
			if z.mode != ZombieKinds.Mode.HIDDEN and z.mode != ZombieKinds.Mode.DEAD:
				out.append(z.draw)
	return out


## After the calls of a frame: the devices that are off now go out.
func sweep() -> void:
	for id: int in holders.keys():
		if holders[id].seen:
			holders[id].seen = false
		else:
			_drop(id)


func _drop(id: int) -> void:
	var h := holders[id]
	if h.light:
		h.light.end()
	h.dot.queue_free()
	if h.beam:
		h.beam.queue_free()
	holders.erase(id)


func clear() -> void:
	for id: int in holders.keys():
		_drop(id)
