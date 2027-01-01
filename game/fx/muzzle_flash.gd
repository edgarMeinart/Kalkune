class_name MuzzleFlash
extends MultiMeshInstance3D
## The burning gas at the muzzles, after photos of real shots (changelog/2026-12-28-muzzle-flash.md): a short core, jets by the form of
## the muzzle, and in some shots a second, larger flame. All flashes of a node are one draw call.

enum Form { PLAIN, SLOTS, BRAKE, CONE, PORTS, TORCH }
## The muzzle of a gun: its form, and the length of its flash for 1 m of `flashSize`.
const FORMS: Dictionary[String, Form] = {"pm": Form.PLAIN, "tt": Form.PLAIN, "deagle": Form.PLAIN, "mp5": Form.PLAIN, "ak74m": Form.BRAKE, "rpk74m": Form.SLOTS, "m16": Form.SLOTS,
	"m249": Form.SLOTS, "svd": Form.SLOTS, "pkp": Form.SLOTS, "aks74u": Form.CONE, "rpg7": Form.CONE,
	"akm": Form.BRAKE, "sks": Form.PLAIN, "mosin": Form.PLAIN, "toz34": Form.PLAIN, "saiga12": Form.PLAIN, "ppsh": Form.SLOTS, "dp27": Form.CONE, "gl6": Form.PLAIN}
const SCALE: Array[float] = [2.1, 1.5, 1.5, 1.6, 1.6]
const TORCH_CLOCK := 40.0         ## s: the instance data has 16 bits a number
const LIFE := 0.045              ## s: at least one frame, and the longest that a photo of 1/30 s shows
## How often the gas burns a second time in the air, in the dark and by day.
const SECOND: Array[Vector2] = [Vector2(0.55, 0.15), Vector2(0.3, 0.08), Vector2(0.35, 0.1), Vector2(0.95, 0.5), Vector2(0.4, 0.12)]

static var _material: ShaderMaterial

var _own: bool
var _live: Array[Shot] = []
var _torches: Array[Shot] = []           ## for one frame


## One shot: no two are alike.
class Shot:
	var form := Form.PLAIN
	var length := 0.0            ## m, 0 = a suppressor: only gas
	var core := 0.0              ## the strength of the light at the muzzle
	var second := 0.0            ## of the flame in the air, mostly 0
	var seed := randf()
	var time := -1.0             ## s, below 0 = not drawn yet
	var frame := Transform3D.IDENTITY
	var near := false            ## over the world, as the own hands

	## `day` = the light round the gun, 0..1: the eye sees less of a flash by day.
	func _init(form_: Form, length_: float, day: float) -> void:
		form = form_
		length = length_
		if length <= 0.0:
			return
		core = randf_range(0.55, 1.15) * lerpf(1.0, 0.6, day)
		if randf() < lerpf(SECOND[form].x, SECOND[form].y, day):
			second = randf_range(0.5, 1.0) * lerpf(1.0, 0.65, day)

	## The light on the hands and the walls, about 1.
	func light() -> float:
		return 0.7 * core + 0.6 * second


## `own`: the flash of the gun in the own hands, over the world like the gun; a child of its muzzle.
func _init(own: bool, capacity: int) -> void:
	_own = own
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://fx/muzzle_flash.gdshader")
		_material.render_priority = 4
	var quad := QuadMesh.new()
	quad.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = capacity
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3.ONE * -16384.0, Vector3.ONE * 32768.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## The shot of gun `w` with its modules.
static func shot(w: int, mods: Array, day: float) -> Shot:
	var e := Arsenal.effective(w, mods if mods else Arsenal.default_mods(w))
	var form: Form = FORMS.get(Arsenal.guns[w].id, Form.PLAIN)
	if mods and Arsenal.mod(mods, Arsenal.MUZZLE).id == "comp":
		form = Form.PORTS
	return Shot.new(form, e.flash * SCALE[form], day)


## A flash at `frame`: the muzzle, −z = the way of the shot. With no place left the oldest one ends.
func add(frame: Transform3D, one: Shot) -> void:
	if one.length <= 0.0:
		return
	if _live.size() == multimesh.instance_count:
		_live.pop_front()
	one.frame = frame.scaled_local(Vector3.ONE * one.length)
	_live.append(one)
	_send()


## The flame of a hand flare in this frame, `seconds` after it was lit.
func torch(frame: Transform3D, length: float, seconds: float, strength: float, near: bool) -> void:
	var one := Shot.new(Form.TORCH, 0.0, 0.0)
	one.frame = frame.scaled_local(Vector3.ONE * length)
	one.seed = fmod(seconds, TORCH_CLOCK)
	one.core = strength
	one.near = near
	_torches.append(one)


## It stands still: for the first compilation of the shader.
func hold() -> void:
	add(Transform3D.IDENTITY, Shot.new(Form.PLAIN, 0.3, 0.0))
	set_process(false)


func _process(delta: float) -> void:
	if _live.is_empty() and _torches.is_empty() and not visible:
		return
	for one in _live:
		one.time = one.time + delta if one.time >= 0.0 else 0.0         # the first frame shows the whole flash
	while _live and _live[0].time >= LIFE:
		_live.pop_front()
	_send()
	_torches.clear()


func _send() -> void:
	var all: Array[Shot] = _live + _torches.slice(0, multimesh.instance_count - _live.size())
	for i in all.size():
		var one: Shot = all[i]
		multimesh.set_instance_transform(i, one.frame)
		multimesh.set_instance_color(i, Color(one.form, one.seed, maxf(0.0, one.time) / LIFE, one.core))
		multimesh.set_instance_custom_data(i, Color(1.0 if _own or one.near else 0.0, one.second, 0.0))
	multimesh.visible_instance_count = all.size()
	visible = not all.is_empty()
