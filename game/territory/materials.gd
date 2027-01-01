class_name TownMaterials
extends RefCounted
## The materials of the tiles: a mesh holds all opaque ones (web/src/territory/materials.js), so that a tile is a few draw
## calls. The textures are arrays of one size; `table` has the numbers of each material in one column.

const ROWS := 6
const SIDE := 256      ## px of each texture (CAPS in tools/textures.mjs)
## Layers without a shadow. The ground has one: a bank darkens its ditch.
const NO_SHADOW: Array[StringName] = [&"glass", &"window", &"decal", &"film", &"lakefilm", &"veil", &"wire", &"cable", &"river", &"lake", &"flow", &"treeline"]
const SOLID: Array[StringName] = [&"inside", &"ground", &"town"]      ## one code; the place is `solid`: a uniform, for the ground a constant (GROUND)
const PANES: Array[StringName] = [&"glass", &"window", &"lakefilm"]      ## one shader; its uniform `pane_kind`
## Layers outside the houses. Each light with a shadow draws a thing a second time and needs 2 more programs of each shader.
const OUTSIDE: Array[StringName] = [&"town", &"cable", &"far", &"film", &"lakefilm", &"veil", &"mesh", &"shrub", &"window", &"wire", &"treeline", &"river", &"lake", &"flow"]
const INSIDE := 0.35
## The walls and roofs of the houses that show their age: the number of their kind in age.gdshaderinc, below 0.
const AGES: Dictionary[String, int] = {"dt_ex_plaster": -10, "dt_ex_plaster_worn": -10, "town_wall_plaster": -10, "dt_ex_brick_red": -11, "dt_ex_brick_old": -11, "dt_ex_brick_silicate": -11, "town_wall_brick": -11, "town_wall_silicate": -11,
	"dt_ex_boards_h": -12, "dt_ex_boards_peel": -12, "town_wall_wood": -12, "dt_ex_boards_v": -13, "dt_ex_boards_green": -13, "dt_ex_log": -14, "dt_ex_panel": -15, "dt_ex_plinth": -15, "dt_ex_concrete": -15, "town_wall_panel": -15, "town_plinth": -15,
	"dt_ex_roof_slate": -16, "dt_ex_roof_tile": -16, "dt_ex_roof_felt": -16, "town_roof_slate": -16, "town_roof_felt": -16, "dt_ex_roof_metal": -17, "town_roof_metal": -17}

var made: Dictionary[StringName, ShaderMaterial] = {}
var table: ImageTexture
var rooms: ImageTexture
var panes: ImageTexture
var room_image: Image
var pane_image: Image
var cutting := false
## Materials that others made with `variant`: they follow the clock and the holes too.
var others: Array[ShaderMaterial] = []

var _arrays: Dictionary[StringName, Texture] = {}
var _images: Dictionary[int, Image] = {}
var _pack: Pack
var _list: Array
var _site: Dictionary[String, Array]
var _code := FileAccess.get_file_as_string("res://territory/town.gdshaderinc")
var _shaders: Dictionary[String, Shader] = {}
var samples: Dictionary[Shader, ShaderMaterial] = {}      ## a material with each shader, to compile them in advance
var cut_ready := false                    ## the page has the programs of `cut_samples`
var _weather: Script
var _water: Script


## `pack`: the answer `parts`; `site`: name of a material of the site -> [image, normal image] (Site.shared_images);
## `pause` is called between long steps.
func build(pack: Pack, site: Dictionary[String, Array], pause: Callable) -> void:
	_pack = pack
	_list = pack.doc.materials
	_site = site
	if ResourceLoader.exists("res://plants/water.gd"):
		_water = load("res://plants/water.gd")
	if ResourceLoader.exists("res://environment/weather_table.gd"):
		_weather = load("res://environment/weather_table.gd")
	var layers: Dictionary[StringName, Array] = {}      # name of the array -> its images
	var width: int = pack.doc.names.size()
	var data := Image.create_empty(width, ROWS, false, Image.FORMAT_RGBAF)
	for m: Dictionary in _list:
		if int(m.number) < 0:
			continue
		var x := int(m.number)
		_tune(m)
		var color := _color(m)
		data.set_pixel(x, 0, Color(color.r, color.g, color.b, m.rough))
		var strength: float = m.scale
		var flags := (1 if m.nr else 0) + (2 if String(m.name).ends_with("_lamp") else 0) + (4 if _colored(m.name) else 0)
		var kind := -2.0 if m.name == "k16_dt_blind" else float(AGES.get(String(m.name).trim_prefix("k16_"), _ground(m.name)))
		data.set_pixel(x, 1, Color(m.metal, strength, flags, kind))
		var albedo := _place(m, false, layers)
		var normal := _place(m, true, layers)
		data.set_pixel(x, 2, Color(albedo.x, albedo.y, normal.x, normal.y))
		var row := weather_row(m.name)
		data.set_pixel(x, 3, Color(row[0].x, row[0].y, row[0].z, row[0].w))
		data.set_pixel(x, 4, Color(row[1].x, row[1].y, row[1].z, row[1].w))
		data.set_pixel(x, 5, Color(row[2], row[3].x, row[3].y))
		await pause.call()
	table = ImageTexture.create_from_image(data)
	for title: StringName in layers:
		var a := Texture2DArray.new()
		var err := a.create_from_images(layers[title])
		if err != OK:
			push_error("territory: textures %s: %s" % [title, error_string(err)])
		_arrays[title] = a
		await pause.call()
	_arrays[&"signs"] = ImageTexture.create_from_image(_image(_named("k16_dt_st_sign"), false))
	var pairs := ceili(float(pack.doc.rooms) / 256.0)
	room_image = Image.create_empty(512, maxi(1, pairs), false, Image.FORMAT_RGBAF)
	room_image.fill(Color(0, 0, 0, 0.2))
	rooms = ImageTexture.create_from_image(room_image)
	pane_image = Image.create_empty(512, maxi(1, ceili(float(pack.doc.panes) / 512.0)), false, Image.FORMAT_R8)
	panes = ImageTexture.create_from_image(pane_image)
	_make_all()
	_images.clear()
	_pack = null


## [wx_a, wx_b, wx_part, wx_pave] of the weather table.
func weather_row(title: String) -> Array:
	return _weather.row(title) if _weather else [Vector4.ZERO, Vector4.ZERO, INSIDE if title.begins_with("k16_dt_in_") else 1.0, Vector2.ZERO]


func _named(title: String) -> Dictionary:
	for m: Dictionary in _list:
		if m.name == title:
			return m
	return {}


## What the files cannot say of a material (tuneMaterial of detail.js).
func _tune(m: Dictionary) -> void:
	match m.name:
		"k16_dt_rd_dirt":
			m.scale = 0.45      # trodden earth: the wet light made waves of the gravel in the picture
		"k16_town_far":
			m.color = [1.0, 1.0, 1.0, 1.0]      # the vertices have the colours of the houses (web/src/territory/far.js)
		"k16_dt_rd_puddle":
			m.color = [4.6, 3.6, 2.6, 1.0]      # muddy water: the picture is that of a black hole
		"k16_dt_rd_ploughed":
			m.color = [1.9, 2.25, 2.6, 1.0]      # wet loam has an albedo near 0.09, 0.066, 0.045; the picture alone was black from the air
		"k16_dt_rd_mud":
			m.color = [1.35, 1.45, 1.5, 1.0]
	if m.name in ["k16_dt_rd_dirt", "k16_dt_rd_gravel", "k16_dt_rd_mud"]:
		m.rough = 1.0      # dry sand has no blue shine of the sky far away


func _color(m: Dictionary) -> Color:
	var c: Array = m.tint if m.tint != null else m.color
	return Color(c[0], c[1], c[2])


## The vertex colour means something: paint, or the distance to the border of the ground.
func _colored(title: String) -> bool:
	return title.begins_with("k16_dt_") or title.begins_with("k16_sands_") or title.begins_with("k16_lake_") or _ground(title) >= 0


static func _ground(title: String) -> int:
	const KINDS: Dictionary[String, int] = {"town_grass": 0, "town_dirt": 0, "lake_soil": 0, "lake_bed": 0, "sands_turf": 0, "dt_rd_dirt": 0, "dt_rd_mud": 0, "dt_rd_puddle": 0, "dt_rd_ploughed": 0,
		"dt_rd_stubble": 0, "dt_rd_winter": 0, "town_asphalt": 1, "dt_rd_asphalt": 1, "dt_rd_asphalt_old": 1, "dt_rd_tar": 1, "dt_rd_sett": 2, "town_pavement": 3, "dt_rd_paver": 3, "dt_rd_concrete_slab": 4,
		"town_ballast": 5, "lake_gravel": 5, "sands_road": 5, "dt_rd_gravel": 5, "lake_sand": 6, "sands_sand": 6, "sands_cliff": 6}
	return KINDS.get(title.trim_prefix("k16_"), -1)


func _image(m: Dictionary, normal: bool) -> Image:
	if _site.has(m.share):
		return _site[m.share][1 if normal else 0]
	var index := int(m.normal if normal else m.map)
	if index < 0:
		return null
	if not _images.has(index):
		_images[index] = _pack.image(_pack.doc.images[index])
	return _images[index]


## [1 = the array, 2 = the picture of the signs, 0 = none; layer] of a texture.
func _place(m: Dictionary, normal: bool, layers: Dictionary[StringName, Array]) -> Vector2:
	if m.name == "k16_dt_st_sign":
		return Vector2.ZERO if normal else Vector2(2, 0)
	var image := _image(m, normal)
	if image == null:
		return Vector2.ZERO
	if image.get_width() != SIDE or image.get_height() != image.get_width():
		if image.get_width() > 4:
			push_error("territory: the texture of %s has %s px" % [m.name, image.get_size()])
		return Vector2.ZERO
	var title := StringName("%s_%d" % ["normal" if normal else "albedo", image.get_width()])
	var list: Array = layers.get_or_add(title, [])
	var layer := list.find(image)
	if layer < 0:
		layer = list.size()
		list.append(image)
	return Vector2(1, layer)


## The visual layers of a node with the material of `layer`.
static func seen(layer: StringName) -> int:
	return Site.SEEN_OUTSIDE if layer in OUTSIDE else 1


## Its own material with the shader of `layer` and more defines: door leaves, cut wires.
func variant(layer: StringName, extra: Array = []) -> ShaderMaterial:
	var m := _make(layer, extra)
	others.append(m)
	return m


func drop_variant(m: ShaderMaterial) -> void:
	others.erase(m)


func _make_all() -> void:
	for layer: StringName in [&"ground", &"town", &"inside", &"cable", &"far", &"decal", &"film", &"lakefilm", &"veil", &"mesh", &"shrub", &"glass", &"window", &"wire", &"treeline"]:
		made[layer] = _make(layer)
	for kind: StringName in [&"river", &"lake", &"flow"]:
		made[kind] = _water.material(String(kind)) if _water else _still(kind)


func _make(layer: StringName, extra: Array = []) -> ShaderMaterial:
	var modes: Array[String] = ["cull_disabled"]
	var heads: Array = ["LAYER_%s" % ("SOLID" if layer in SOLID else "PANE" if layer in PANES else String(layer).to_upper())] + extra
	if layer in OUTSIDE and layer not in SOLID and layer not in PANES:
		heads.append("NO_REAL_LAMPS")
	var texture := ""
	var own := ""
	var color := Color.WHITE
	match layer:
		&"far":
			heads.append("USES_MAPS")
		&"cable":
			heads.append_array(["USES_MAPS", "BLENDS"])
			modes.append("depth_draw_never")
		&"inside", &"town":
			heads.append_array(["USES_MAPS", "USES_ROOMS"])
		&"ground":
			heads.append_array(["GROUND", "USES_MAPS"])
		&"decal":
			heads.append_array(["HAS_MAP", "BLENDS"])
			modes.append("depth_draw_never")
			texture = "k16_dt_decal"
		&"film":
			heads.append_array(["HAS_MAP", "BLENDS"])
			modes.append("depth_draw_never")
			texture = "k16_dt_st_film"
		&"lakefilm", &"glass", &"window":
			heads.append("BLENDS")
			modes.append("depth_draw_never")
			own = {&"lakefilm": "k16_lake_film", &"glass": "k16_dt_glass", &"window": "k16_town_window"}[layer]
		&"veil":
			heads.append_array(["HAS_MAP", "BLENDS"])
			modes.append("depth_draw_never")
			texture = "k16_lake_mesh"
		&"mesh":
			heads.append_array(["HAS_MAP", "SCISSOR 0.4"])
			texture = "k16_dt_st_mesh"
		&"shrub":
			heads.append_array(["HAS_MAP", "SCISSOR 0.5", "COVERAGE 0.22"])
			texture = "k16_dt_st_shrub"
		&"treeline":
			heads.append_array(["HAS_MAP", "SCISSOR 0.5"])
			texture = "k16_treeline"
		&"wire":
			heads.append("BLENDS")
			modes.append("depth_draw_never")
			own = "k16_lake_wire"
		&"fixture":
			heads.append_array(["HAS_MAP", "USES_ROOMS"])
	var key := "\n".join(heads)
	if not _shaders.has(key):
		var shader := Shader.new()
		var code := "shader_type spatial;\nrender_mode %s;\n" % ", ".join(modes)
		for h in heads:
			code += "#define %s\n" % h
		shader.code = code + _code
		_shaders[key] = shader
	var out := ShaderMaterial.new()
	out.resource_name = "town_%s" % layer
	out.shader = _shaders[key]
	samples[out.shader] = out
	if "USES_MAPS" in heads:
		out.set_shader_parameter("table", table)
		for title: StringName in _arrays:
			if title != &"signs" or layer in SOLID:
				out.set_shader_parameter(title, _arrays[title])
	elif texture or own:
		var m := _named(texture if texture else own)
		color = _color(m)
		var row := weather_row(m.name)
		out.set_shader_parameter("own_base", Vector4(color.r, color.g, color.b, m.rough))
		out.set_shader_parameter("own_more", Vector4(m.metal, 1.0, 4.0 if _colored(m.name) and layer != &"glass" else 0.0, 0.0))
		out.set_shader_parameter("own_a", row[0])
		out.set_shader_parameter("own_b", row[1])
		out.set_shader_parameter("own_part", 1.0)
		if texture:
			out.set_shader_parameter("map", ImageTexture.create_from_image(_image(m, false)))
			out.set_shader_parameter("color", Vector4(color.r, color.g, color.b, 1.0))
	if "USES_ROOMS" in heads:
		out.set_shader_parameter("rooms", rooms)
	if layer in SOLID and layer != &"ground":
		out.set_shader_parameter("solid", SOLID.find(layer))
	if layer in PANES:
		out.set_shader_parameter("panes", panes)
		out.set_shader_parameter("pane_kind", PANES.find(layer))
	if layer in [&"decal", &"glass", &"window", &"film", &"lakefilm", &"veil"]:
		out.render_priority = {&"decal": -2, &"glass": 1, &"window": 1, &"film": 1, &"lakefilm": 1, &"veil": 2}[layer]
	return out


## The material of a lamp model (lights.glb) in the light of its room; `glow` = its own light.
func fixture(source: StandardMaterial3D, glow: float) -> ShaderMaterial:
	var out := _make(&"fixture", ["ROOM_OF_INSTANCE"] + (["BLENDS"] if source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA else []))
	var c := source.albedo_color.srgb_to_linear()
	out.set_shader_parameter("own_base", Vector4(1, 1, 1, source.roughness if source.albedo_texture == null else 0.6))
	out.set_shader_parameter("own_part", INSIDE)
	out.set_shader_parameter("color", Vector4(c.r, c.g, c.b, source.albedo_color.a))
	var picture := source.albedo_texture
	if picture == null:
		var white := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		white.fill(Color.WHITE)
		picture = ImageTexture.create_from_image(white)
	out.set_shader_parameter("map", picture)
	out.set_shader_parameter("emissive", glow)
	return out


## The waters without the module `plants`: dark and still.
func _still(kind: StringName) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode cull_disabled;\nvoid fragment() { ALBEDO = vec3(0.13, 0.16, 0.13); ROUGHNESS = 0.06; ALPHA = %s; }" % ("0.95" if kind == &"river" else "smoothstep(0.0, 0.1, COLOR.r)")
	var out := ShaderMaterial.new()
	out.shader = shader
	return out


## The clock of the windows and the lamps.
func set_time(hour: float, day: float, night: float) -> void:
	for m: ShaderMaterial in made.values() + others:
		m.set_shader_parameter("town_time", Vector3(hour, day, night))


## The holes near the camera. A `discard` turns the early depth test off: the shaders have it only while there is a hole.
func set_holes(list: Array[Vector4]) -> void:
	if list.is_empty() and not cutting:
		return
	if not cutting and not cut_ready and OS.has_feature("web"):
		return          # the next call comes soon
	if cutting != not list.is_empty():
		cutting = not cutting
		for m in _cuttable():
			m.shader = _cut(m.shader, cutting)
	var data := PackedVector4Array(list)
	data.resize(32)
	for m: ShaderMaterial in made.values() + others:
		m.set_shader_parameter("cut_holes", data)
		m.set_shader_parameter("cut_count", mini(32, list.size()))


func _cuttable() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for m: ShaderMaterial in made.values() + others:
		if ["LAYER_SOLID", "LAYER_PANE"].any(func(layer: String) -> bool: return m.shader.code.contains("#define %s\n" % layer)):
			out.append(m)
	return out


## A material with each shader that has holes. `Territory.warm_up` compiles them behind the loading page: in the game the first hole stopped the
## picture for 1 to 4 s. A draw call without its program is left out, so until they are ready all houses stay whole (`cut_ready`).
func cut_samples() -> Array[ShaderMaterial]:
	var seen: Dictionary[Shader, bool] = {}
	var list: Array[ShaderMaterial] = []
	for m in _cuttable():
		var shader := _cut(m.shader, true)
		if seen.has(shader):
			continue
		seen[shader] = true
		var sample := m.duplicate() as ShaderMaterial
		sample.shader = shader
		list.append(sample)
	return list


func _cut(shader: Shader, on: bool) -> Shader:
	var code := shader.code.replace("#define CUT\n", "")
	if on:
		code = code.replace("#define LAYER_", "#define CUT\n#define LAYER_")
	if not _shaders.has(code):
		var out := Shader.new()
		out.code = code
		_shaders[code] = out
	return _shaders[code]
