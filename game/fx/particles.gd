class_name FxParticles
extends MultiMeshInstance3D
## Camera-facing particles that the GPU moves (particles.gdshaderinc): a particle costs the CPU only its start. The ring
## has `capacity` places; a new particle takes the place of the oldest one.

enum Look { MIX, ADD, FIRE, SMOKE }
const FOREVER := 60000.0      ## s: it never lands (the instance data has 16 bits a number)
const DISC := 31              ## the tile of a soft disc of light in a cloud
const VEIL := 30              ## the tile of a soft veil of smoke in a cloud
const HOLD := 32
const AXIS := 64
const BREATHES := 128          ## it comes and goes softly
# the fog of the engine does not know the alpha of a premultiplied colour: it filled the whole square of each cloud with white
const MODES: Array[String] = ["blend_mix", "blend_premul_alpha, fog_disabled"]

static var _shaders: Array[Shader] = [null, null]      ## of the mist, of the others

var clock := 0.0
var material := ShaderMaterial.new()
var _next := 0
var _used := 0
var _until := 0.0             ## the last particle ends here


func _init(capacity: int, look: Look, atlas: Texture2D, volumes: Texture2D) -> void:
	var shines := mini(look, 1)
	if _shaders[shines] == null:
		_shaders[shines] = Shader.new()
		_shaders[shines].code = "shader_type spatial;\nrender_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, %s;\n%s#include \"res://fx/particles.gdshaderinc\"\n" % [MODES[shines], "" if shines else "#define MIST\n"]
	material.shader = _shaders[shines]
	if shines:
		material.set_shader_parameter("look", look)
	material.set_shader_parameter("atlas", atlas)
	material.set_shader_parameter("volumes", volumes)
	material.render_priority = [3, 4, 6, 5][look]
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = material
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


## A linear colour (also brighter than 1) as one number.
static func pack(c: Color) -> float:
	var top := maxf(maxf(c.r, c.g), c.b)
	var power := clampi(ceili(log(maxf(top, 1e-6)) / log(2.0)), 0, 7)
	var k := 1.0 / (1 << power)
	return float(roundi(sqrt(minf(1.0, c.r * k)) * 127.0) << 17 | roundi(sqrt(minf(1.0, c.g * k)) * 127.0) << 10 | roundi(sqrt(minf(1.0, c.b * k)) * 127.0) << 3 | power)


## One particle. `kind` = tile + flags; `more` = (drag, gravity × 9.81, stretch); `four` = the custom data of the shader; it is born `later` s from now.
func add(p: Vector3, v: Vector3, life: float, s0: float, s1: float, c0: float, c1: float, kind: int, more: Vector3, four: Color, later := 0.0) -> void:
	multimesh.set_instance_transform(_next, Transform3D(v, Vector3(clock + later, life, c0), Vector3(s0, s1, c1), p))
	multimesh.set_instance_color(_next, Color(kind, more.x, more.y, more.z))
	multimesh.set_instance_custom_data(_next, four)
	_next = (_next + 1) % multimesh.instance_count
	if _used < multimesh.instance_count:
		_used += 1
		multimesh.visible_instance_count = _used
	_until = maxf(_until, clock + later + life)
	visible = true


func step(dt: float, ambient: Color, wind := Vector3.ZERO) -> void:
	clock += dt
	if not visible:
		return
	if clock > _until:
		clear()
		return
	material.set_shader_parameter("now", clock)
	material.set_shader_parameter("ambient", Vector3(ambient.r, ambient.g, ambient.b))
	material.set_shader_parameter("wind", wind)


func clear() -> void:
	visible = false
	_next = 0
	_used = 0
	_until = 0.0
	multimesh.visible_instance_count = 0


## The time (s) after which a particle that starts with the speed `up` reaches `drop` m below its start.
static func landing(up: float, drop: float, drag: float, fall: float) -> float:
	if fall <= 0.0:
		return FOREVER
	var g := fall * 9.81
	var t := (up + sqrt(up * up + 2.0 * g * drop)) / g       # without the air; the air changes little: 3 steps of Newton
	for i in 3:
		var y: float
		var v: float
		if drag > 0.001:
			var e := exp(-drag * t)
			y = (up + g / drag) * (1.0 - e) / drag - g / drag * t
			v = (up + g / drag) * e - g / drag
		else:
			y = up * t - 0.5 * g * t * t
			v = up - g * t
		if absf(v) < 0.01:
			break
		t = maxf(0.0, t - (y + drop) / v)
	return t
