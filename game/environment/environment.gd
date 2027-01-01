extends Node
## Clock, weather, sky, sun and moon, fog, rain, the tone of the picture and the options of the graphics (autumn.js of
## the old game). The numbers go to the shaders as globals `env_*` (world/weather.gdshaderinc).
##
## The 3D picture is drawn in the SubViewport `view` with half floats and no tone; `final.gdshader` puts it on the
## screen. The root viewport keeps the camera of the player and draws only the 2D layers.

const LATITUDE := 0.97563905              ## 55.9 degrees
const SUN_DECL := -0.21816616             ## -12.5 degrees: late October
const MOON_DECL := 0.26179939
const MOON_LAG_H := 12.6
const AZIMUTH_OFFSET := 0.03665191        ## the sun of 14:30 is 40 degrees from the entrance side toward +x
const START_HOUR := 14.5
const DAY_RATE := 1.0 / 300.0             ## game hours in a real second, as the server
const START_WEATHER := 3
const BLEND_S := 20.0
const RUSH_S := Vector2(3.5, 7.0)         ## a player chose another time: the clock runs there
const RUSH_H := 0.15
const RUSH_CLOUDS := 80.0
const WET_S := 20.0
const DRY_S := 180.0
const SUN_STEP := 0.05                    ## degrees: the shadows keep still between two steps
const SUN_STEP_RUSH := 0.6
const SHADOW_FAR := 100.0
const SHADOW_NEAR := 40.0                   ## without the option for shadows: it costs 1.3 ms of a frame, the rooms in the sun would look wrong
const SHADOW_FADE := 0.7
const BOOST := 8.0                        ## the picture is stored brighter: its sRGB code has no value below 0.0008
const DROPS := 16000
const ROW_MAX := 76
const HOUSE_ROWS := 4
const DRY_MAX := 36
const LAYER_SCREEN := 1 << 18             ## quads over the whole picture: no light, no shadow
const SHARPEST := 1.5             ## pixels of the 3D picture in a point of the page, as in the old game: a Retina display has 2, which is 1.8 times the work

const WEATHERS: Array[Dictionary] = [
	{"id": "clear", "cover": 0.10, "sun": 2.2, "hemi": 0.75, "fog": 0.0016, "rain": 0.0, "snow": 0.0, "wet": 0.15, "fog_h": 120.0, "scatter": 0.6},
	{"id": "cloudy", "cover": 0.50, "sun": 1.6, "hemi": 0.85, "fog": 0.0022, "rain": 0.0, "snow": 0.0, "wet": 0.20, "fog_h": 100.0, "scatter": 0.4},
	{"id": "overcast", "cover": 0.92, "sun": 1.1, "hemi": 0.90, "fog": 0.0034, "rain": 0.0, "snow": 0.0, "wet": 0.35, "fog_h": 70.0, "scatter": 0.15},
	{"id": "drizzle", "cover": 0.92, "sun": 1.1, "hemi": 0.90, "fog": 0.0055, "rain": 0.35, "snow": 0.0, "wet": 1.0, "fog_h": 50.0, "scatter": 0.1},
	{"id": "rain", "cover": 1.00, "sun": 0.5, "hemi": 0.75, "fog": 0.0100, "rain": 1.0, "snow": 0.0, "wet": 1.0, "fog_h": 40.0, "scatter": 0.05},
	{"id": "fog", "cover": 0.85, "sun": 0.45, "hemi": 0.85, "fog": 0.0500, "rain": 0.0, "snow": 0.0, "wet": 0.6, "fog_h": 14.0, "scatter": 0.25},
	{"id": "sleet", "cover": 1.00, "sun": 0.6, "hemi": 0.85, "fog": 0.0120, "rain": 0.25, "snow": 1.0, "wet": 1.0, "fog_h": 35.0, "scatter": 0.05},
]
const FIELDS: Array[String] = ["cover", "sun", "hemi", "fog", "rain", "snow", "wet", "fog_h", "scatter"]

# colours of the old game (sRGB): [clear, overcast]
const DAY_ZENITH: Array[Color] = [Color("3b6ea8"), Color("737f88")]
const DAY_HORIZON: Array[Color] = [Color("a7c3dc"), Color("a9b0b3")]
const NIGHT_ZENITH: Array[Color] = [Color("04070d"), Color("090b0f")]
const NIGHT_HORIZON: Array[Color] = [Color("0a111c"), Color("14161a")]
const GROUND_DAY := Color("6d6a5f")
const GROUND_NIGHT := Color("060606")
const HEMI_OVER := Color("a9b3ba")
const HEMI_GROUND := Color("5f584a")
const AMBIENT := Color("c8d0d6")
const SUN_LOW := Color("ff9a5a")
const SUN_HIGH := Color("f1dfc2")
const MOON := Color("9db4d8")

const GRAPHICS := {"ao": true, "shadows": true, "bump": true, "bloom": false, "rays": false, "dof": true, "lod": true, "grass": true, "trees3d": true,
	"aa": false, "fxaa": false, "ssr": false, "scale": 100.0, "dynres": true, "retro": false, "retroLines": 270.0, "retroTexels": true, "retroDither": true}
const RETRO_TEXELS := 64.0                ## the texels of a picture on a side in the retro look (world/texels.gdshaderinc)

var hour := START_HOUR                    ## of the day, as shown
var abs := START_HOUR                     ## game hours since the first midnight, as shown
var goal := START_HOUR                    ## the hours of the server
var night := 0.0                          ## 0 by day .. 1 by night
var _quiet := 0.0
var wet := 1.0
var rain := 0.0
var fog := 0.0
var weather := ""
var clock := ""
var rushing := false
var wind := Vector3(0.8, 0.35, 0.6)       ## x, z = the direction, y = the strength
var exposure := 1.15
var light := Color.WHITE                  ## the light on smoke and dust (linear); lamps adds the lamps and flashes
var fog_color := Vector3.ZERO             ## of the horizon, linear
var sun: DirectionalLight3D
var environment: Environment
var view: SubViewport
var covered := false                      ## something opaque lies over the whole window: `cover`
var graphics := GRAPHICS.duplicate()

var _world: World
var _now := {}                            # the weather now, blended
var _from := {}
var _to := START_WEATHER
var _blend_start := -INF
var _blend_s := BLEND_S
var _blend_k := 1.0
var _wet_from := 1.0
var _first := true
var _time := 0.0
var _real := RealClock.new()
var _clouds := 0.0
var _base_hour := START_HOUR
var _base_time := 0.0
var _rate := DAY_RATE
var _rush_lag := 0.0
var _rush_time := -INF
var _rush_s := 1.0
var _sky := ShaderMaterial.new()
var _sky_day := -1.0
var _sky_k := -1.0
var _sky_time := -INF
var _shadow_dir := Vector3.ZERO
var _final := ShaderMaterial.new()
var _picture := ColorRect.new()           ## `view` on the screen
var _fed: Array[RID] = []                 ## the viewports of `feed`
var _drawn := true                        ## `view` and `_fed` are in the work of the engine
var _sky_late := false                    ## the light of the sky changed while nothing was drawn
var _drops: MeshInstance3D
var _drop: ShaderMaterial
var _fall := Vector3.ZERO
var _rows := PackedVector4Array()
var _row_sizes := PackedVector4Array()
var _rays: MeshInstance3D
var _camera_rid := RID()
var _aim := 0.0
var _size := PictureSize.new()
var _page: JavaScriptObject
var _card: CardTime                       ## without a page
var _dry := {}
var _sun_mirror := Vector3.UP
var _wear: Texture2D


func setup(world: World) -> void:
	_world = world
	_now = WEATHERS[START_WEATHER].duplicate()
	_from = _now.duplicate()
	_build_view()
	_build_sky()
	_build_rain()
	var noise := await Files.fetch("models", Files.NOISE)
	if noise.size() == 1632 * 1088 * 3:
		var image := Image.create_from_data(1632, 1088, false, Image.FORMAT_RGB8, noise)
		image.generate_mipmaps()
		RenderingServer.global_shader_parameter_set("env_noise", ImageTexture.create_from_image(image))
	if world.site:
		_dress_site()
	refresh(0.0)
	set_graphics(graphics)


## The browser compiles a shader when something is drawn with it for the first time, and again for each kind of light on it: the
## picture stood still for seconds at the first lamp of the evening. So one mesh of each shader is drawn now, with a lamp.
func warm_up() -> void:
	Shaders.loading = true
	Shaders.resting = Shaders.holds()
	update_view()
	var lamp := OmniLight3D.new()
	lamp.shadow_enabled = true
	lamp.light_energy = 0.0001
	lamp.omni_range = 30.0
	lamp.position.y = -500.0                  # its shadow has only the probes in it
	lamp.light_specular = 1.0
	add_child(lamp)
	var plain := lamp.duplicate()             # a flash without a shadow
	plain.shadow_enabled = false
	add_child(plain)
	var seen := {}
	var probes: Array[Node] = [lamp, plain]
	for node: GeometryInstance3D in _world.find_children("*", "GeometryInstance3D", true, false):
		var many := node is MultiMeshInstance3D
		var mesh: Mesh = node.mesh if node is MeshInstance3D else node.multimesh.mesh if many and node.multimesh else null
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var material: Material = mesh.surface_get_material(0) if many else (node as MeshInstance3D).get_active_material(0)
		if node.material_override:
			material = node.material_override
		var key := [material.shader if material is ShaderMaterial else material, many]
		if material == null or seen.has(key):
			continue
		seen[key] = true
		var probe: GeometryInstance3D
		if many:
			var one := MultiMesh.new()
			one.transform_format = MultiMesh.TRANSFORM_3D
			one.use_colors = node.multimesh.use_colors
			one.use_custom_data = node.multimesh.use_custom_data
			one.mesh = mesh
			one.instance_count = 1
			one.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
			probe = MultiMeshInstance3D.new()
			probe.multimesh = one
		else:
			probe = MeshInstance3D.new()
			probe.mesh = mesh
			for i in mesh.get_surface_count():      # without them the engine draws its grey material, and nobody prepares the right one
				probe.set_surface_override_material(i, node.get_surface_override_material(i))
		probe.material_override = node.material_override
		probe.extra_cull_margin = 16384.0
		probe.layers = node.layers
		probe.position.y = -500.0              # under the ground: no pixel of it
		probes.append(probe)
	# the list is complete before the first frame: other modules remove their nodes in these frames
	for i in range(2, probes.size()):
		add_child(probes[i])
		if i % 4 == 0:                         # some in each frame: the page has to answer
			await get_tree().process_frame
	await Shaders.settle(get_tree())
	for probe in probes:
		probe.queue_free()


# ---------------------------------------------------------------- the clock and the weather
## The direction to the sun or the moon at `at` (hour). autumn.js `celestial`.
static func celestial(at: float, decl: float) -> Vector3:
	var h := (at - 12.0) * PI / 12.0
	var y := sin(LATITUDE) * sin(decl) + cos(LATITUDE) * cos(decl) * cos(h)
	var az := atan2(sin(h), cos(h) * sin(LATITUDE) - tan(decl) * cos(LATITUDE)) + AZIMUTH_OFFSET
	var c := sqrt(1.0 - y * y)
	return Vector3(sin(az) * c, y, -cos(az) * c)


func set_clock(to_hour: float, rate: float, to_weather: int) -> void:
	set_env({"hour": to_hour, "rate": rate, "weather": to_weather})


## The clock and the weather of the server. `change`: hour (since the first midnight), rate (hours in a second), weather
## (index or id); what is missing stays. A new weather comes in 20 s. `now` = at once; `run` = a player chose it: the
## clock runs there in some seconds.
func set_env(change: Dictionary, now := false, run := false) -> void:
	_time += _real.step()          # the event is of now, not of the last frame
	var shown := _shown_hour()
	_base_hour = float(change.get("hour", _goal_hour()))
	_base_time = _time
	_rate = float(change.get("rate", _rate))
	if now or _first:
		_rush_lag = 0.0
		_rush_time = -INF
	elif run:
		_rush_lag = maxf(0.0, _base_hour - shown)
		_rush_time = _time
		_rush_s = clampf(RUSH_S.x + RUSH_H * _rush_lag, RUSH_S.x, RUSH_S.y)
	var next: Variant = change.get("weather")
	if next is String:
		next = WEATHERS.find_custom(func(w: Dictionary) -> bool: return w.id == next)
	if next != null and int(next) >= 0 and int(next) < WEATHERS.size() and int(next) != _to:
		_from = _now.duplicate()
		_wet_from = wet
		_to = int(next)
		_blend_start = _time
		_blend_s = _rush_s if run else BLEND_S
		_sky_k = 0.0
	if now or _first:
		_blend_start = -INF
		wet = WEATHERS[_to].wet
		_sky_time = -INF
	_first = false
	refresh(0.0)


## The player chose an hour of the day or a weather on the page of the menu: the clock goes forward to it. The server
## does it for all; without a server it is only this page.
func choose(change: Dictionary) -> void:
	var out := {}
	if change.has("hour"):
		out.hour = goal + fposmod(float(change.hour) - goal, 24.0)
	if change.has("weather"):
		out.weather = change.weather
	set_env(out, false, true)


func _goal_hour() -> float:
	return _base_hour + (_time - _base_time) * _rate


func _rush_k() -> float:
	return minf(1.0, (_time - _rush_time) / _rush_s)


func _shown_hour() -> float:
	return _goal_hour() - _rush_lag * (1.0 - smoothstep(0.0, 1.0, _rush_k()))


func _process(delta: float) -> void:
	_time += _real.step()
	_clouds += delta * (1.0 + RUSH_CLOUDS * sin(PI * maxf(0.0, _rush_k())))
	refresh(delta)
	_follow_camera()
	_resolution(delta)


## All that follows from the clock and the weather; `real` = seconds since the last call.
func refresh(real: float) -> void:
	_blend_k = minf(1.0, (_time - _blend_start) / _blend_s)
	rushing = _rush_k() < 1.0
	var to := WEATHERS[_to]
	for f in FIELDS:
		_now[f] = lerpf(_from[f], to[f], _blend_k)
	if _blend_s != BLEND_S:
		wet = lerpf(_wet_from, to.wet, _blend_k)
	else:
		wet = move_toward(wet, to.wet, real / (WET_S if wet < to.wet else DRY_S))
	rain = _now.rain
	fog = _now.fog
	weather = to.id
	wind.y = 0.35 + 0.65 * rain
	abs = _shown_hour()
	goal = _goal_hour()
	hour = fposmod(abs, 24.0)
	clock = "%02d:%02d" % [int(hour), int(hour * 60.0) % 60]

	var to_sun := celestial(hour, SUN_DECL)
	var to_moon := celestial(hour + MOON_LAG_H, MOON_DECL)
	var el := asin(to_sun.y)
	var day := smoothstep(deg_to_rad(-7), deg_to_rad(5), el)
	night = 1.0 - day
	var by_day := el > deg_to_rad(-4)
	var dir := to_sun if by_day else to_moon
	var color := _mix(SUN_LOW, SUN_HIGH, smoothstep(0.0, deg_to_rad(12), el)) if by_day else MOON.srgb_to_linear()
	var power := 0.0
	if by_day:
		power = _now.sun * smoothstep(deg_to_rad(-1), deg_to_rad(9), el)
	else:
		power = 0.09 * (1.0 - _now.cover) * smoothstep(0.0, deg_to_rad(10), asin(to_moon.y)) * smoothstep(deg_to_rad(4), deg_to_rad(8), -el)
	# The light never goes away, also when it gives nothing (dusk, a cloudy night): without it each material needs another program, and
	# the world was black until the driver had made them. Its shadow then has nothing in it.
	sun.directional_shadow_max_distance = (SHADOW_FAR if graphics.shadows else SHADOW_NEAR) if power > 0.0005 else 1.0
	sun.light_color = color.linear_to_srgb()
	sun.light_energy = power / PI
	if _shadow_dir == Vector3.ZERO or dir.angle_to(_shadow_dir) > deg_to_rad(SUN_STEP_RUSH if rushing else SUN_STEP):
		_shadow_dir = dir
		sun.look_at_from_position(dir, Vector3.ZERO, Vector3.UP)

	var over := smoothstep(0.2, 0.8, _now.cover)
	var zenith := _mix(NIGHT_ZENITH[0], NIGHT_ZENITH[1], over).lerp(_mix(DAY_ZENITH[0], DAY_ZENITH[1], over), day)
	fog_color = _vec(_mix(NIGHT_HORIZON[0], NIGHT_HORIZON[1], over).lerp(_mix(DAY_HORIZON[0], DAY_HORIZON[1], over), day))
	var ground := _mix(GROUND_NIGHT, GROUND_DAY, day)
	var hemi := _mix(NIGHT_HORIZON[0], NIGHT_HORIZON[1], over).lerp(_mix(DAY_HORIZON[0], HEMI_OVER, over), day)
	var hemi_power: float = _now.hemi * lerpf(0.07, 1.0, day)
	var soft := _vec(AMBIENT.srgb_to_linear()) * 0.22 * lerpf(0.25, 1.0, day)
	var up := (_vec(hemi) * hemi_power + soft) / PI
	var down := (_vec(_mix(GROUND_NIGHT, HEMI_GROUND, day)) * hemi_power + soft) / PI
	if _world.module(&"lamps") == null:
		light = Color(lerpf(0.1, 1.0, day), lerpf(0.1, 1.0, day), lerpf(0.1, 1.0, day))
	exposure = lerpf(1.5, 1.15, day)
	_final.set_shader_parameter("exposure", exposure)
	_final.set_shader_parameter("seconds", _time)
	var dusk := exp(-pow(el / deg_to_rad(5), 2.0))

	var rs := RenderingServer
	rs.global_shader_parameter_set("env_sun", dir)
	rs.global_shader_parameter_set("env_sun_dir", to_sun)
	rs.global_shader_parameter_set("env_moon", to_moon)
	rs.global_shader_parameter_set("env_sun_color", _vec(color) * power)
	rs.global_shader_parameter_set("env_zenith", _vec(zenith))
	rs.global_shader_parameter_set("env_horizon", fog_color)
	rs.global_shader_parameter_set("env_ground", _vec(ground))
	rs.global_shader_parameter_set("env_hemi_up", up)
	rs.global_shader_parameter_set("env_hemi_down", down)
	rs.global_shader_parameter_set("env_fog", Vector4(_now.fog, 1.0 / _now.fog_h, _now.scatter * day, -1.0))
	rs.global_shader_parameter_set("env_sky", Vector4(_now.cover, night, dusk, _clouds))
	rs.global_shader_parameter_set("env_state", Vector4(_time, rain, wet, night))
	rs.global_shader_parameter_set("env_wind", Vector4(wind.x, wind.z, wind.y, 0.0))
	environment.fog_light_color = _color(fog_color).linear_to_srgb()
	environment.fog_density = 0.83 * _now.fog

	if (absf(day - _sky_day) > 0.04 or absf(_blend_k - _sky_k) > 0.08 or (_blend_k == 1.0 and _sky_k != 1.0)) and _time - _sky_time >= (0.3 if rushing else 1.0):
		_sky_day = day
		_sky_k = _blend_k
		_sky_time = _time
		_sky_late = _sky_late or not _drawn
		_sky.set_shader_parameter("renew", _time)
		_sky_light(_vec(zenith), fog_color, _vec(ground), to_sun, dusk, up, down)

	_drops.visible = rain > 0.0
	if _drops.visible:
		var snow: float = _now.snow
		var speed := Vector3(lerpf(0.9, 0.6, snow), lerpf(-6.5 - 4.0 * rain, -2.2, snow), lerpf(0.5, 0.3, snow))
		_fall += speed * minf(real, 0.1)
		_drop.set_shader_parameter("fall", _fall)
		_drop.set_shader_parameter("speed", speed)
		_drop.set_shader_parameter("len", lerpf(0.035 + 0.05 * rain, 0.006, snow))
		_drop.set_shader_parameter("strength", lerpf(0.22 * (0.5 + 0.9 * rain), 0.8, snow))
		_drop.set_shader_parameter("snow", snow)
		_drop.set_shader_parameter("part", 0.3 + 0.7 * rain)
		_drop.set_shader_parameter("day", lerpf(0.1, 1.0, day))
	_sun_mirror = to_sun


## The bank of fog of an ambush round `at`: `density` in its middle (1/m), 0 = none; `color` is linear. There is one at a time.
func set_bank(at: Vector3, radius: float, color: Vector3, density: float) -> void:
	RenderingServer.global_shader_parameter_set("env_bank", Vector4(at.x, at.y, at.z, radius))
	RenderingServer.global_shader_parameter_set("env_bank_color", Vector4(color.x, color.y, color.z, density))


## The mean light of the sky on a surface that looks up, to the side and down: `sky.gdshader` without its noise.
func _sky_light(zenith: Vector3, horizon: Vector3, ground: Vector3, to_sun: Vector3, dusk: float, up: Vector3, down: Vector3) -> void:
	var cover: float = _now.cover
	var lo := 0.75 - 0.49 * cover
	var decks: Array[float] = []          # the noise of the clouds has a mean of 0.48 and a deviation of 0.1
	for c: float in [0.35, 0.44, 0.52, 0.62]:
		decks.append(smoothstep(lo, lo + 0.45, c))
	var sum: Array[Vector3] = []
	for n: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK, Vector3.DOWN]:
		var frame := Basis(Quaternion(Vector3.UP, n)) if n != Vector3.DOWN else Basis.from_scale(Vector3(1, -1, 1))
		var total := Vector3.ZERO
		for i in 6:
			for j in 8:
				var u := (i + 0.5) / 6.0
				var phi := (j + 0.5) / 8.0 * TAU
				var d := frame * Vector3(sqrt(u) * cos(phi), sqrt(1.0 - u), sqrt(u) * sin(phi))
				if d.y < 0.0:
					total += horizon.lerp(ground, smoothstep(0.0, 0.25, -d.y))
					continue
				var col := horizon.lerp(zenith, smoothstep(0.0, 0.55, d.y))
				var flat := Vector2(d.x, d.z).normalized().dot(Vector2(to_sun.x, to_sun.z).normalized())
				col += Vector3(1.0, 0.54, 0.235) * dusk * (1.0 - 0.8 * cover) * pow(maxf(flat, 0.0), 3.0) * (1.0 - smoothstep(0.0, 0.35, d.y))
				var lit := (horizon * 1.7 + Vector3.ONE * 0.01).lerp(Vector3(0.96, 0.95, 0.93), 1.0 - night)
				var s := maxf(d.dot(to_sun), 0.0)
				for deck in decks:
					var k := deck * smoothstep(0.0, 0.12, d.y)
					var thin := 1.0 - 0.85 * deck
					total += (col.lerp(lit.lerp(col * Vector3(0.80, 0.82, 0.85), cover), k) + Vector3(1.0, 0.86, 0.66) * (pow(s, 6.0) * 0.18 + pow(s, 64.0) * 0.35) * thin * (1.0 - night)) / decks.size()
		sum.append(total / 48.0)
	var side := (sum[1] + sum[2] + sum[3] + sum[4]) / 4.0
	RenderingServer.global_shader_parameter_set("env_sky_up", sum[0])
	RenderingServer.global_shader_parameter_set("env_sky_side", side)
	RenderingServer.global_shader_parameter_set("env_sky_down", sum[5])
	# a StandardMaterial3D gets the mirror of the sky and one colour: with the part 0.5 and the energy 2 they add up
	environment.ambient_light_color = _color((up + down) / 2.0).linear_to_srgb()


static func _mix(a: Color, b: Color, k: float) -> Color:
	return a.srgb_to_linear().lerp(b.srgb_to_linear(), k)


static func _vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func _color(v: Vector3) -> Color:
	return Color(v.x, v.y, v.z)


# ---------------------------------------------------------------- the picture
func _build_view() -> void:
	Shaders.picture = self
	view = SubViewport.new()
	view.name = "View"
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED      # warm_up starts it: nothing is drawn while the game loads
	view.handle_input_locally = false
	view.gui_disable_input = true
	view.positional_shadow_atlas_size = 2048
	view.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1      # a quarter for each of the 3 lamps with shadows
	view.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	view.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
	view.size = Vector2i(16, 16)
	add_child(view)
	if not OS.has_feature("web"):
		_card = CardTime.new()
		_card.open(get_tree(), view.get_viewport_rid())
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	_picture.name = "Picture"
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_final.shader = load("res://environment/final.gdshader")
	_final.set_shader_parameter("view", view.get_texture())
	_picture.material = _final
	layer.add_child(_picture)


func _exit_tree() -> void:
	get_tree().root.disable_3d = false


## `port` has a picture that the world shows (the map of the lawn, the city, a scope): it is drawn before the world. Without this the engine
## draws the viewports in the order of their nodes, and the world gets the picture of the last frame with the numbers of this one.
func feed(port: SubViewport) -> void:
	var rid := port.get_viewport_rid()
	RenderingServer.viewport_set_parent_viewport(rid, view.get_viewport_rid())
	RenderingServer.viewport_set_active(rid, false)      # the engine sorts them again only after such a change
	RenderingServer.viewport_set_active(rid, _drawn)
	_fed.append(rid)
	port.tree_exiting.connect(_fed.erase.bind(rid), CONNECT_ONE_SHOT)


## The world map lies over the whole window, or it is away again: the world is not drawn under it. All else goes on, so the first picture
## after it is a new one, in the same frame.
func cover(on: bool) -> void:
	covered = on
	update_view()


## Nothing of the world is drawn now: what waits for a picture of it has to wait longer.
func rests() -> bool:
	return not _drawn


## The only place that switches the picture of the world. The driver stops only `view`, by its mode: the map of the lawn needs its programs
## too. The map stops `view` and all of `feed` by their part in the work of the engine: their modules set the modes of their own.
func update_view() -> void:
	if Shaders.loading:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED if Shaders.resting else SubViewport.UPDATE_ALWAYS
	var draw := not covered or Shaders.asks > 0
	if draw == _drawn:
		return
	_drawn = draw
	_picture.visible = draw
	for rid: RID in _fed + [view.get_viewport_rid()]:
		RenderingServer.viewport_set_active(rid, draw)
	if draw and _sky_late:      # its light comes in 8 parts, one in a frame: now all in one
		_sky_late = false
		environment.sky.process_mode = Sky.PROCESS_MODE_QUALITY
		await RenderingServer.frame_post_draw
		environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL


## The view has the camera of the player, or the one that is the current camera now (a death, a spectator).
func _follow_camera() -> void:
	var camera := get_tree().root.get_camera_3d()
	get_tree().root.disable_3d = camera != null
	if camera == null:
		return
	RenderingServer.global_shader_parameter_set("env_bank_eye", camera.global_position)
	if camera.get_camera_rid() != _camera_rid:
		_camera_rid = camera.get_camera_rid()
		RenderingServer.viewport_attach_camera(view.get_viewport_rid(), _camera_rid)
	var size := Vector2i((Vector2(get_tree().root.size) * _size.scale * _sharp()).round()).max(Vector2i(16, 16))
	if view.size != size:
		view.size = size
	_final.set_shader_parameter("aim", _aim if graphics.dof else 0.0)
	_rays.visible = false
	if graphics.rays and night < 1.0:
		var facing := smoothstep(0.0, 0.5, -camera.global_basis.z.dot(_sun_mirror)) * (1.0 - night) * minf(1.0, sun.light_energy * PI)
		if facing > 0.0:
			_rays.visible = true
			var m: ShaderMaterial = _rays.material_override
			m.set_shader_parameter("sun", camera.unproject_position(camera.global_position + _sun_mirror * 400.0) / Vector2(get_tree().root.size))
			# more in wet air; the low sun makes them red
			var low := 1.0 - smoothstep(0.05, 0.3, _sun_mirror.y)
			m.set_shader_parameter("strength", facing * (0.55 + clampf(fog * 30.0, 0.0, 0.5)))
			m.set_shader_parameter("tint", Vector3(0.8, 0.704, 0.56).lerp(Vector3(0.95, 0.55, 0.28), low))


## 0..1: the quiet mode (module `quiet`): the rim of the picture loses its colour.
func set_quiet(k: float) -> void:
	if k != _quiet:
		_quiet = k
		_final.set_shader_parameter("quiet", smoothstep(0.0, 1.0, k))


## Down the sights: `a` 0..1; `scoped` = a magnifying sight with the lens radius `radius` (a part of the height).
func set_aim(a: float, scoped := false, radius := 0.0) -> void:
	_aim = a
	if _world.site:
		_world.site.set_sight(scoped)
	var plants := _world.module(&"plants")      # the trees in the field of the sight are near ones
	if plants:
		var weapons := _world.module(&"weapons")
		var scope: Node = weapons.get("scope") if weapons and scoped else null
		plants.set_sight(deg_to_rad(scope.camera.fov) / 2.0 if scope else 0.0)
	_final.set_shader_parameter("sharp", Vector2(radius + 0.02, radius + 0.12) if scoped else Vector2(0.1, 0.4))
	_final.set_shader_parameter("clear", radius if scoped and a > 0.5 else 0.0)


func _build_sky() -> void:
	environment = Environment.new()
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_sky.shader = load("res://environment/sky.gdshader")
	sky.sky_material = _sky
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 0.5
	environment.ambient_light_energy = 2.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = BOOST
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.0
	# beside the old game (GTAO, 0.5 m): the numbers of this method that darken a corner and the foot of a post as much, without an outline
	environment.ssao_radius = 2.5
	environment.ssao_intensity = 3.5
	environment.glow_intensity = 0.3
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 2.4      # the code of the light 1.0 x BOOST
	var node := WorldEnvironment.new()
	node.environment = environment
	add_child(node)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL      # one map, as in the old game: each split draws all houses again
	sun.directional_shadow_max_distance = SHADOW_FAR
	sun.directional_shadow_fade_start = SHADOW_FADE
	sun.shadow_enabled = true
	sun.shadow_normal_bias = 1.0
	sun.shadow_bias = 0.04
	sun.light_specular = 1.0
	sun.light_cull_mask &= ~LAYER_SCREEN
	RenderingServer.directional_shadow_atlas_set_size(4096, true)
	add_child(sun)
	_rays = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_rays.mesh = quad
	var m := ShaderMaterial.new()
	m.shader = load("res://environment/rays.gdshader")
	m.render_priority = 100
	_rays.material_override = m
	_rays.layers = LAYER_SCREEN
	_rays.extra_cull_margin = 16384.0
	_rays.visible = false
	add_child(_rays)


func _build_rain() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 16
	var points := PackedVector3Array()
	var ends := PackedVector2Array()
	points.resize(2 * DROPS)
	ends.resize(2 * DROPS)
	for i in DROPS:
		var p := Vector3(random.randf(), random.randf(), random.randf())
		points[2 * i] = p
		points[2 * i + 1] = p
		ends[2 * i] = Vector2(0.0, float(i) / DROPS)
		ends[2 * i + 1] = Vector2(1.0, float(i) / DROPS)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_TEX_UV] = ends
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
	_drop = ShaderMaterial.new()
	_drop.shader = load("res://environment/rain.gdshader")
	_drop.render_priority = 5
	_drops = MeshInstance3D.new()
	_drops.name = "Rain"
	_drops.mesh = mesh
	_drops.material_override = _drop
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.layers = LAYER_SCREEN
	_drops.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(_drops)
	_rows.resize(ROW_MAX)
	_row_sizes.resize(ROW_MAX)
	_row_sizes.fill(Vector4(0, 0, -1e3, 0))
	_send_rows()


# ---------------------------------------------------------------- the dry places
## No rain and no wet surface under these roofs. `places` = [{rects: [[x0, z0, x1, z1], ...], roof}], `frame20` = the
## frame of house 20 (it has the roof of house 16). A wall face on an edge is wet (6 cm); an edge that another rectangle
## covers moves out: no wet strip between the two.
func set_dry(places: Array, frame20: Dictionary) -> void:
	const M := 0.06
	const EPS := 0.01
	var rects: Array = []
	for p: Dictionary in places:
		rects.append_array(p.rects)
	var covered := func(own: Array, x0: float, z0: float, x1: float, z1: float) -> bool:
		return rects.any(func(r: Array) -> bool: return not is_same(r, own) and r[0] <= x0 + EPS and r[2] >= x1 - EPS and r[1] <= z0 + EPS and r[3] >= z1 - EPS)
	var move := func(own: Array, x0: float, z0: float, x1: float, z1: float) -> float:
		return -2.0 * M if covered.call(own, x0, z0, x1, z1) else M
	var box := PackedVector4Array([Vector4(-0.1, -0.1, 64.1, 9.9)])
	var top := PackedFloat32Array([15.25])
	for p: Dictionary in places:
		for r: Array in p.rects:
			var x0: float = r[0]
			var z0: float = r[1]
			var x1: float = r[2]
			var z1: float = r[3]
			box.append(Vector4(x0 + move.call(r, x0 - M, z0, x0 - M, z1), z0 + move.call(r, x0, z0 - M, x1, z0 - M),
				x1 - move.call(r, x1 + M, z0, x1 + M, z1), z1 - move.call(r, x0, z1 + M, x1, z1 + M)))
			top.append(p.roof - 0.05)
	assert(box.size() <= DRY_MAX)
	_dry = {"env_dry_count": box.size(), "env_dry20": Vector4(frame20.x, frame20.z, cos(frame20.yaw), sin(frame20.yaw)), "env_dry20_up": frame20.y}
	box.resize(DRY_MAX)
	top.resize(DRY_MAX)
	_dry.env_dry = box
	_dry.env_dry_top = top
	dry(_drop)


## The dry places for a material of its own (a shader with weather.gdshaderinc).
func dry(material: ShaderMaterial) -> void:
	for k: String in _dry:
		material.set_shader_parameter(k, _dry[k])


## The numbers of the weather and the dry places for a material of the site.
func dress(material: ShaderMaterial, title: String) -> void:
	EnvironmentWeather.dress(material, title)
	dry(material)


## No drop falls in the garages and under the roofs of the quarter: [{q: 4 corners [x, z], top}].
func set_rows(rows: Array) -> void:
	assert(rows.size() <= ROW_MAX - HOUSE_ROWS)
	for i in rows.size():
		var q: Array = rows[i].q
		var a := Vector2(q[0][0], q[0][1])
		var b := Vector2(q[1][0], q[1][1])
		var c := Vector2(q[2][0], q[2][1])
		var axis := (b - a).normalized()
		_rows[i] = Vector4((a.x + c.x) / 2.0, (a.y + c.y) / 2.0, axis.x, axis.y)
		_row_sizes[i] = Vector4(a.distance_to(b) / 2.0, b.distance_to(c) / 2.0, rows[i].top, 0)
	_send_rows()


## No drop falls in the nearest detailed houses: at most 4 of {rect: [cx, cz, yaw, length, width], top}.
func set_houses(list: Array) -> void:
	for k in HOUSE_ROWS:
		var i := ROW_MAX - HOUSE_ROWS + k
		_row_sizes[i] = Vector4(0, 0, -1e3, 0)
		if k < list.size():
			var r: Array = list[k].rect
			_rows[i] = Vector4(r[0], r[1], cos(r[2]), -sin(r[2]))
			_row_sizes[i] = Vector4(r[3] / 2.0 + 0.1, r[4] / 2.0 + 0.1, list[k].top + 0.3, 0)
	_send_rows()


func _send_rows() -> void:
	_drop.set_shader_parameter("row", _rows)
	_drop.set_shader_parameter("row_size", _row_sizes)


## The roofs of the site from the meta, and the weather of its materials.
func _dress_site() -> void:
	var meta := _world.meta
	var frame := func(d: Dictionary, r: Array) -> Array:
		var at := Player.frame(d)
		var out := Rect2()
		for k in 4:
			var p := at * Vector3(r[0] if k % 2 == 0 else r[2], 0, r[1] if k < 2 else r[3])
			out = Rect2(Vector2(p.x, p.z), Vector2.ZERO) if k == 0 else out.expand(Vector2(p.x, p.z))
		return [out.position.x, out.position.y, out.end.x, out.end.y]
	var k22: Dictionary = meta.k22
	set_dry([{"rects": meta.k18.boxes + meta.k18.loggias, "roof": meta.k18.roof}, {"rects": [meta.k14.boxes[0]], "roof": meta.k14.roof},
		{"rects": meta.k14.boxes.slice(1), "roof": meta.k14.top}, {"rects": [frame.call(meta.wt, meta.wt.shaft)], "roof": meta.wt.y + meta.wt.deck + 2.0},
		{"rects": [frame.call(meta.wt, meta.wt.blocks.T2)], "roof": meta.wt.y + 3.3},
		{"rects": [k22.wings.A, k22.wings.B] + k22.boxes.slice(3), "roof": k22.roof}, {"rects": [k22.wings.J], "roof": k22.link_roof}], meta.k20)
	var rows: Array = []
	for q: Array in meta.gar.rows:
		var ring := PackedVector2Array()
		for p: Array in q:
			ring.append(Vector2(p[0], p[1]))
		var top := -INF
		for g: Dictionary in meta.gar.gates:
			if Geometry2D.is_point_in_polygon(Vector2((g.q[0][0] + g.q[2][0]) / 2.0, (g.q[0][1] + g.q[2][1]) / 2.0), ring):
				top = maxf(top, g.y.max())
		rows.append({"q": q, "top": top})
	for p: Dictionary in _world.kv.parts:
		var at := Player.frame(p)
		for r: Array in p.rects:
			var q: Array = []
			for c: Vector3 in [Vector3(r[0], 0, r[1]), Vector3(r[2], 0, r[1]), Vector3(r[2], 0, r[3]), Vector3(r[0], 0, r[3])]:
				var g := at * c
				q.append([g.x, g.z])
			rows.append({"q": q, "top": p.y + r[4]})
	set_rows(rows)
	var image := Image.new()
	if image.load_webp_from_buffer(await Files.fetch("models/drive-wear.webp")) == OK:
		image.generate_mipmaps()
		_wear = ImageTexture.create_from_image(image)
	for m in site_materials():
		_dress(m)
	_world.site.dress = _dress                # also the pieces and the edges that a blast makes later


## The weather and the options of a material of the site.
func _dress(m: ShaderMaterial) -> void:
	dress(m, m.resource_name)
	m.set_shader_parameter("drive_wear", _wear)
	_options(m)


func _options(m: ShaderMaterial) -> void:
	if EnvironmentWeather.BUMP.has(m.resource_name.trim_prefix("k16_")):
		m.set_shader_parameter("bump_on", 1.0 if graphics.bump else 0.0)
	if EnvironmentWeather.row(m.resource_name)[0].z > 0.0:      # puddles
		_world.site.set_mirror(m, graphics.ssr)


func site_materials() -> Array[ShaderMaterial]:
	return _world.site.materials()


# ---------------------------------------------------------------- the options
## The page Graphics of the menu (GRAPHICS has the names); what is missing stays.
func set_graphics(options: Dictionary) -> void:
	graphics.merge(options, true)
	environment.ssao_enabled = graphics.ao
	environment.glow_enabled = graphics.bloom
	# the walls near the eye always keep the sun out of the rooms (`SHADOW_NEAR`): without the option it lit them. People and zombies cast by choice
	for node: Node in _world.modules.values():
		if node.has_method("set_shadows"):
			node.set_shadows(graphics.shadows)
	view.msaa_3d = Viewport.MSAA_4X if graphics.aa else Viewport.MSAA_DISABLED
	view.mesh_lod_threshold = 1.0 if graphics.lod else 0.0
	_final.set_shader_parameter("fxaa", graphics.fxaa)
	# the retro look is only paint: it changes no distance, no LOD and no fog
	_final.set_shader_parameter("retro_lines", float(graphics.retroLines) if graphics.retro else 0.0)
	_final.set_shader_parameter("retro_dither", graphics.retroDither)
	RenderingServer.global_shader_parameter_set("retro_texels", RETRO_TEXELS if graphics.retro and graphics.retroTexels else 0.0)
	if not graphics.dynres:
		_size.scale = _scale_max()
	if _world.site:
		for m in site_materials():
			_options(m)


## The largest part of the canvas for the 3D picture; the HUD and the menu keep all pixels.
func _sharp() -> float:
	return minf(1.0, SHARPEST / maxf(1.0, DisplayServer.screen_get_scale()))


## The size of the 3D picture as the player set it or as the frame time made it, 0..1.
func picture_scale() -> float:
	return _size.scale


func _scale_max() -> float:
	return clampf(float(graphics.scale) / 100.0, 0.5, 1.0)


func _resolution(delta: float) -> void:
	if not _drawn:      # these short frames say nothing of the world
		_size.forget()
	elif graphics.dynres:
		_size.step(delta, _scale_max(), Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, _needs)


## For the line of the speed in the log (game/net/report.gd).
func picture_told() -> String:
	return _size.told()


## The ms of the graphics card and of the page for a frame (web/src/cardTime.js; without a page card_time.gd); true while a program or a tile loads.
func _needs() -> Array:
	var land := _world.module(&"territory")
	var loads: bool = Shaders.waiting() > 0 or land != null and not land.settled()
	if not OS.has_feature("web"):
		return [_card.ms(), _card.page(), loads]
	if _page == null:
		_page = JavaScriptBridge.get_interface("kalkune")
	return [float(_page.card()), float(_page.work()), loads]
