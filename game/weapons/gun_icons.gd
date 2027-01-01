class_name GunIcons
extends Node
## Pictures of the guns with their modules and their finish for the wheel and the inventory: the models themselves, drawn once for each build by a
## small viewport of its own and brought to the pixels, the outline and the palette of the icons. The side of the gun, the muzzle on the right. The
## charge, the flamethrower and the katana have an icon. `tools/guns.mjs` takes the pictures of the plain guns for the HUD from here.

const REAL := Vector2i(150, 62)       ## px of a picture
const FINE := 4                       ## px of the viewport for one of them
const SIZE := REAL * FINE
const SMALL := REAL / 2               ## px of a picture of a module
## The light of the icons: a low warm sun from the right, a cold sky from the left. Black steel gets lighter: it must read on a dark field.
const CODE := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_always;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 finish = vec4(0.0);
varying vec3 at;
void vertex() { at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 n = normalize(cross(dFdx(at), dFdy(at)));
	n *= sign(n.z);
	vec3 base = texture(albedo_map, UV, 1.5).rgb * albedo.rgb;
	float shade = clamp(dot(base, vec3(0.3, 0.6, 0.1)) * 5.0, 0.0, 1.0);
	base = mix(base, finish.rgb * (0.7 + 0.6 * shade), finish.a);
	base = pow(base, vec3(0.62)) * 0.9 + 0.035;
	float sun = max(dot(n, normalize(vec3(0.55, 0.62, 0.42))), 0.0), sky = max(dot(n, normalize(vec3(-0.5, 0.55, 0.5))), 0.0);
	ALBEDO = base * (vec3(0.20, 0.21, 0.27) + 1.15 * sun * vec3(1.0, 0.76, 0.55) + 0.55 * sky * vec3(0.62, 0.74, 1.0));
	ALPHA = 1.0;      // so it writes its own depth: the page leaves the depth pass of an unlit material out (web/src/shaders.js)
}"

static var outline := Glyphs.nearest(Color8(18, 18, 26))
var _models: GunModels
var _ready_made: Dictionary[String, ImageTexture] = {}
var _waiting: Array[Dictionary] = []
var _stage: SubViewport
var _camera := Camera3D.new()
var _shader := Shader.new()
var _busy := false


func _init(models: GunModels) -> void:
	_models = models
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_shader.code = CODE
	_stage = SubViewport.new()
	_stage.size = SIZE
	_stage.own_world_3d = true
	_stage.transparent_bg = true
	_stage.msaa_3d = Viewport.MSAA_4X
	_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.01
	_camera.far = 10.0
	_camera.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF      # a SubViewport turns it on again
	_stage.add_child(_camera)
	add_child(_stage)


## The picture of gun `w`; it is empty until the viewport drew it (some frames later).
func of(w: int, mods: Array) -> Texture2D:
	# the rounds make no new picture
	var key := "%d|%s|%s" % [w, mods.slice(0, Arsenal.MAG + 1), mods[Arsenal.SKIN] if mods.size() > Arsenal.SKIN else 0]
	if not _ready_made.has(key) and Glyphs.SQUARE.has(w):
		var part := Glyphs.picture(Glyphs.SQUARE[w])
		var whole := Image.create_empty(REAL.x, REAL.y, false, Image.FORMAT_RGBA8)
		whole.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), (REAL - part.get_size()) / 2)
		_ready_made[key] = ImageTexture.create_from_image(_large(whole))
	elif not _ready_made.has(key):
		var blank := Image.create_empty(REAL.x * Glyphs.SCALE, REAL.y * Glyphs.SCALE, true, Image.FORMAT_RGBA8)
		_ready_made[key] = ImageTexture.create_from_image(blank)
		_wait_for(func() -> Node3D: return _models.fitted(w, mods).node, _ready_made[key], REAL)
	return _ready_made[key]


## The picture of value `v` of slot `s` of gun `w`: the module alone. Null = there is nothing to see.
func module(w: int, s: int, v: int) -> Texture2D:
	var root := "mag" if s == Arsenal.MAG else _models.module_root(w, s, v)
	if root == "":
		return null
	var key := "%s|%d|%d" % [root, w, v] if s == Arsenal.MAG else root
	if not _ready_made.has(key):
		_ready_made[key] = ImageTexture.create_from_image(Image.create_empty(SMALL.x * Glyphs.SCALE, SMALL.y * Glyphs.SCALE, true, Image.FORMAT_RGBA8))
		_wait_for(_magazine.bind(w, v) if s == Arsenal.MAG else _models.model.bind(root), _ready_made[key], SMALL)
	return _ready_made[key]


func _magazine(w: int, v: int) -> Node3D:
	var mods := Arsenal.default_mods(w)
	mods[Arsenal.MAG] = v
	var gun: Node3D = _models.fitted(w, mods).node
	var out := GunModels.part(gun, "mag")
	if out:
		out.get_parent().remove_child(out)
		out.owner = null
	gun.free()
	return out


## `make` gives the model; its picture goes to `to`, `real` px large.
func _wait_for(make: Callable, to: ImageTexture, real: Vector2i) -> void:
	_waiting.append({"make": make, "to": to, "real": real})
	if not _busy:
		_work.call_deferred()


## For tools/guns.mjs: the modules of a new gun, and its picture as a PNG in base64, "" until it is drawn.
func plain(w: int) -> Array:
	return Arsenal.default_mods(w)


func png(w: int) -> String:
	var image := of(w, plain(w)).get_image()
	image.clear_mipmaps()
	image.resize(REAL.x, REAL.y, Image.INTERPOLATE_NEAREST)
	return "" if image.is_invisible() else Marshalls.raw_to_base64(image.save_png_to_buffer())


func _work() -> void:
	if _busy or DisplayServer.get_name() == "headless":
		return
	_busy = true
	while _waiting:
		var job: Dictionary = _waiting.pop_front()
		var node: Node3D = job.make.call()
		if node == null:
			continue
		_stage.add_child(node)
		_frame(node)
		await get_tree().process_frame              # the camera is at its new place in the next frame
		_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await RenderingServer.frame_post_draw
		while Shaders.waiting() > 0:                 # its first picture is empty until the program is ready
			await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		_stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await Shaders.quiet(get_tree())
		var image := _stage.get_texture().get_image()
		if image and not image.is_empty():
			job.to.update(_large(pixels(image, job.real)))
		node.queue_free()
		await get_tree().process_frame
	_busy = false


func _frame(node: Node3D) -> void:
	# the camera at +x sees the muzzle (−z) on its right
	var look := Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
		if not m.is_visible_in_tree() or m.has_meta("window"):
			m.visible = false
			continue
		m.lod_bias = 1000.0      # the far levels of detail lose the plates of a grip
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, _paint(m.get_active_material(i) as ShaderMaterial))
		var part := Transform3D(look.inverse(), Vector3.ZERO) * m.global_transform * m.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	var room := Vector2(SIZE) - Vector2(4, 4) * FINE
	_camera.size = maxf(box.size.y / room.y, box.size.x / room.x) * SIZE.y
	_camera.transform = Transform3D(look, look * (box.get_center() + Vector3(0, 0, box.size.z / 2.0 + 0.5)))


## The colours of `from`, a material of GunModels, in the light of the icons.
func _paint(from: ShaderMaterial) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = _shader
	if from:
		for title: StringName in [&"albedo_map", &"albedo", &"finish"]:
			var value: Variant = from.get_shader_parameter(title)
			if value != null:
				out.set_shader_parameter(title, value)
	return out


static func _large(image: Image) -> Image:
	image.resize(image.get_width() * Glyphs.SCALE, image.get_height() * Glyphs.SCALE, Image.INTERPOLATE_NEAREST)
	image.generate_mipmaps()
	return image


## The picture of the viewport in real px: whole ones only, in the palette of the icons, with a dark outline.
static func pixels(image: Image, real := REAL) -> Image:
	image.convert(Image.FORMAT_RGBA8)
	image.resize(real.x, real.y, Image.INTERPOLATE_TRILINEAR)
	var from := image.get_data()
	var to := PackedByteArray()
	to.resize(from.size())
	var wide := real.x * 4
	for i in range(0, from.size(), 4):
		if from[i + 3] >= 110:
			var c := Glyphs.nearest(Color8(from[i], from[i + 1], from[i + 2]))
			to[i] = c.r8
			to[i + 1] = c.g8
			to[i + 2] = c.b8
			to[i + 3] = 255
		else:
			var x := i % wide
			if x > 0 and from[i - 1] >= 110 or x < wide - 4 and from[i + 7] >= 110 or i >= wide and from[i + 3 - wide] >= 110 or i + wide < from.size() and from[i + 3 + wide] >= 110:
				to[i] = outline.r8
				to[i + 1] = outline.g8
				to[i + 2] = outline.b8
				to[i + 3] = 255
	return Image.create_from_data(real.x, real.y, false, Image.FORMAT_RGBA8, to)
