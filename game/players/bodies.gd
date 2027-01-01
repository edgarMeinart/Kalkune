class_name Bodies
extends RefCounted
## The two body files (chars_m.glb, chars_f.glb with their clips) and the looks: 0 .. 12 of the menu, behind them those that only people of the server have. web/src/body.js prepares them: a mesh
## of each look without the skin under the clothes, levels of detail, and the clips as key arrays.

const LOWER := ["Root", "pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r"]
## The clips that also run under the weapon pose of the upper body: `<name>_lower` has only the legs and the hips.
const LEGS := ["Idle", "Walk", "Jog", "Sprint", "CrouchIdle", "CrouchWalk", "Jump", "Sit", "Drive", "ProneIdle", "ProneCrawl", "SwimIdle",
	"Sill0", "Sill1", "Sill2", "Sill3", "Sill4", "Sill5", "StepL", "StepR", "JumpStart", "JumpLand", "TurnL", "TurnR"]
const HITS := ["HitChest", "HitHead"]
const UNPACKED := 64      ## IMPORT_FORCE_DISABLE_MESH_COMPRESSION of EditorSceneFormatImporter, a class that only the editor has
const OVER_WORLD := "res://weapons/first_person.gdshaderinc"      ## of the module `weapons`
const SOFT := "hair|eyebrow|eyelash|ponytail|bob0|short0|long0|braid|afro"

class Body:
	var key: String
	var library := AnimationLibrary.new()
	var skeleton: Skeleton3D          ## without meshes
	var skin: Skin
	var meshes: Dictionary[String, Mesh] = {}
	var coarse: Dictionary[String, Mesh] = {}          ## those that `Bodies.coarse` made
	var materials: Dictionary[String, Array] = {}
	var stocks: Dictionary = {}        ## gun -> the end of its stock
	var looks: Dictionary             ## look -> names of its meshes
	var arms: Dictionary
	var eye: Vector3
	var aim: Dictionary               ## gun -> {pos, quat}: the gun in the space of the actor
	var hits: Dictionary[String, Dictionary] = {}      ## clip -> bone -> Animation track
	var hands: Dictionary[String, Transform3D] = {}    ## gun -> the gun in the space of the right hand
	var chests: Dictionary[String, Transform3D] = {}   ## gun -> the chest (spine_03) in the clips of this gun, in the space of the skeleton
	var lines: Dictionary[String, Quaternion] = {}     ## gun -> its barrel to the look
	var solid: Dictionary[String, Array] = {}          ## mesh -> [faces, uv of each corner] at rest
	var pelvis: Dictionary[String, Transform3D] = {}   ## clip -> the pelvis of its first frame

var looks: Array                      ## of chars_meta.json: {body, name, meshes}
var folk: Array                       ## the number of a person of the server -> his look: nobody of them has the face of a player (#164)
var more: Dictionary                  ## anims_meta.json
var speeds: Dictionary = {}
var load_ms := 0                      ## the time on the thread of the game
var vest_item: Mesh
var _bodies: Dictionary[String, Body] = {}
var _shaders: Dictionary[String, Shader] = {}
var _textures: Dictionary[String, Texture2D] = {}


func of(look: int) -> Body:
	return _bodies[looks[look].body]


func has(look: int) -> bool:
	return _bodies.has(looks[look].body)


## Reads all files. The work on the thread of the game is cut into pieces of one frame. In a page the women come after the first picture, but not
## when `own`, the look of the player, is a woman: he sees her arms.
func load_all(tree: SceneTree, own := 0) -> void:
	var meta: Dictionary = await Files.json("models/chars_meta.json")
	more = await Files.json("models/anims_meta.json")
	looks = meta.looks
	folk = meta.folk
	await _load(tree, "m", meta)
	if Files.waits and looks[clampi(own, 0, looks.size() - 1)].body == "m":
		_load_later(tree, "f", meta)
	else:
		await _load(tree, "f", meta)
		Files.over(&"bodies")
	for title: String in meta.clips:
		speeds[title] = meta.clips[title]
	speeds.merge(more.speeds, true)


func _load_later(tree: SceneTree, body: String, meta: Dictionary) -> void:
	await Files.turn(&"bodies")
	await _load(tree, body, meta)
	Files.over(&"bodies")


func _load(tree: SceneTree, body: String, meta: Dictionary) -> void:
	var pack := Pack.open(await Files.fetch("models/chars_%s.glb" % body, Files.BODY))
	if pack == null:
		push_error("bodies: chars_%s.glb did not load" % body)
		return
	await _read(tree, body, pack, meta)


func _read(tree: SceneTree, key: String, pack: Pack, meta: Dictionary) -> void:
	var began := Time.get_ticks_msec()
	var body := Body.new()
	body.key = key
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	# without compressed vertices, as all other meshes of the game: another form is one more pipeline for each kind of pass (docs/modules.md)
	var err := doc.append_from_buffer(pack.bytes(pack.doc.glb), "", state, UNPACKED)
	if err != OK:
		push_error("bodies: chars_%s.glb: %s" % [key, error_string(err)])
		return
	load_ms += Time.get_ticks_msec() - began
	await tree.process_frame
	began = Time.get_ticks_msec()
	_add_levels(state, pack)
	var scene := doc.generate_scene(state)
	_meshes(body, scene, state, pack)
	body.looks = pack.doc.looks
	body.arms = pack.doc.arms
	for title: String in pack.doc.solid:
		body.solid[title] = [pack.vec3(pack.doc.solid[title][0]), pack.vec2(pack.doc.solid[title][1])]
	body.eye = Vector3(meta.eye[key][0], meta.eye[key][1], meta.eye[key][2])
	body.aim = meta.aim[key]
	scene.free()
	load_ms += Time.get_ticks_msec() - began
	await tree.process_frame
	began = Time.get_ticks_msec()
	for clip: Dictionary in pack.doc.clips:
		body.library.add_animation(clip.name, _clip(pack, clip, false))
		if clip.name in LEGS:
			body.library.add_animation(clip.name + "_lower", _clip(pack, clip, true))
		if Time.get_ticks_msec() - began > 12:
			load_ms += Time.get_ticks_msec() - began
			await tree.process_frame
			began = Time.get_ticks_msec()
	_add_pulls(body)
	for title: String in HITS:
		body.hits[title] = _moving(body, title)
	_bodies[key] = body
	load_ms += Time.get_ticks_msec() - began
	await tree.process_frame


## GLTF has no levels of detail: they go into the meshes before the scene is made.
func _add_levels(state: GLTFState, pack: Pack) -> void:
	for m: GLTFMesh in state.get_meshes():
		var from := m.mesh
		var levels: Array = pack.doc.lods.get(state.json.meshes[state.get_meshes().find(m)].name, [])
		if levels.is_empty() or from.get_surface_count() != 1:
			continue
		var lods := {}
		for l: Array in levels:
			lods[float(l[0])] = pack.ints(l[1])
		var to := ImporterMesh.new()
		to.add_surface(Mesh.PRIMITIVE_TRIANGLES, from.get_surface_arrays(0), [], lods, from.get_surface_material(0), "", from.get_surface_format(0))
		m.mesh = to


## The first coarser level of the mesh `title` alone: for the shadow of the own body. The engine takes the finest one for each thing at
## the eye, and draws it into the 6 sides of each lamp.
static func coarse(body: Body, title: String) -> Mesh:
	if not body.coarse.has(title):
		body.coarse[title] = body.meshes[title]
		var fine := body.meshes[title] as ArrayMesh
		var levels: Array = RenderingServer.mesh_get_surface(fine.get_rid(), 0).get("lods", []) if fine and fine.get_surface_count() == 1 else []
		var arrays := fine.surface_get_arrays(0) if levels else []
		if arrays:
			var data: PackedByteArray = levels[0].index_data
			var index := PackedInt32Array()
			if arrays[Mesh.ARRAY_VERTEX].size() > 65535:
				index = data.to_int32_array()
			else:
				index.resize(data.size() / 2)
				for i in index.size():
					index[i] = data.decode_u16(2 * i)
			arrays[Mesh.ARRAY_INDEX] = index
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, fine.surface_get_material(0))
			body.coarse[title] = mesh
	return body.coarse[title]


func _meshes(body: Body, scene: Node, state: GLTFState, pack: Pack) -> void:
	var names: Array = pack.doc.materials
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var materials := []
		for s in node.mesh.get_surface_count():
			var from: BaseMaterial3D = node.mesh.surface_get_material(s)
			var index := state.get_materials().find(from)
			var title: String = names[index]
			materials.append(_material(from, title, state, pack, index, node.name.begins_with("fp_")))
			node.mesh.surface_set_material(s, materials[-1])
		if node.name == "vest_item":
			vest_item = node.mesh
			continue
		body.meshes[String(node.name)] = node.mesh
		body.materials[String(node.name)] = materials
		if body.skin == null:
			body.skin = node.skin
	body.skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	for c in body.skeleton.get_children():
		c.free()
	body.skeleton.get_parent().remove_child(body.skeleton)
	body.skeleton.owner = null
	body.skeleton.name = "S"


## Equal pictures of the two files are one texture.
func _shared(from: Texture2D, state: GLTFState, pack: Pack) -> Texture2D:
	var index := state.get_images().find(from)
	if index < 0:
		return from
	var hash_of: String = pack.doc.images[index]
	if not _textures.has(hash_of):
		_textures[hash_of] = from
	return _textures[hash_of]


func _material(from: BaseMaterial3D, title: String, state: GLTFState, pack: Pack, index: int, arms: bool) -> ShaderMaterial:
	var hair := RegEx.create_from_string("(?i)" + SOFT).search(title) != null
	var d: Dictionary = state.json.materials[index]
	var pbr: Dictionary = d.pbrMetallicRoughness
	var head := ""
	for flag: Array in [["HAIR", hair], ["ARMS", arms]]:
		if flag[1]:
			head += "#define %s\n" % flag[0]
	# the arms and the gun in them need the same way to draw over the world
	if arms and ResourceLoader.exists(OVER_WORLD):
		head += "#define OVER_WORLD\n#include \"%s\"\n" % OVER_WORLD
	if not _shaders.has(head):
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nrender_mode cull_disabled, specular_occlusion_disabled%s;\n%s#include \"res://players/actor.gdshaderinc\"\n" % [", depth_draw_opaque" if hair else "", head]
		_shaders[head] = shader
	var out := ShaderMaterial.new()
	out.resource_name = title
	out.shader = _shaders[head]
	if hair:
		out.render_priority = 1
	out.set_shader_parameter("albedo_map", _shared(from.albedo_texture, state, pack))
	var tint: Array = pbr.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])      # linear, as glTF has it: the grey hair of the old people
	out.set_shader_parameter("tint", Vector3(tint[0], tint[1], tint[2]))
	out.set_shader_parameter("rough", pbr.get("roughnessFactor", 1.0))
	out.set_shader_parameter("metal", pbr.get("metallicFactor", 1.0))
	if from.normal_texture:
		out.set_shader_parameter("has_normal", true)
		out.set_shader_parameter("normal_map", _shared(from.normal_texture, state, pack))
		out.set_shader_parameter("normal_scale", from.normal_scale)
	if pbr.has("metallicRoughnessTexture"):
		out.set_shader_parameter("orm_map", _shared(from.roughness_texture, state, pack))
	return out


func _clip(pack: Pack, clip: Dictionary, legs: bool) -> Animation:
	var a := Animation.new()
	a.length = maxf(clip.length, 0.001)
	a.loop_mode = Animation.LOOP_LINEAR
	for t: Array in clip.tracks:
		if legs and not t[0] in LOWER:
			continue
		var i := a.add_track(Animation.TYPE_POSITION_3D if t[1] == "position" else Animation.TYPE_ROTATION_3D)
		a.track_set_path(i, NodePath("S:" + t[0]))
		a.track_set_interpolation_loop_wrap(i, false)
		a.set("tracks/%d/keys" % i, pack.floats(t[2]))
	return a


## The clips of a player whom a zombie pulls out of a car (`players/pulls.json`).
func _add_pulls(body: Body) -> void:
	var file := CarPulls.data()
	var names: Array = file.bones[body.key]
	for title: String in file.clips[body.key]:
		var clip: Dictionary = file.clips[body.key][title]
		var turns := Marshalls.base64_to_raw(clip.q)
		var places := Marshalls.base64_to_raw(clip.p)
		var rows := int(clip.rows)
		var a := Animation.new()
		a.length = (rows - 1) / float(clip.fps)
		for b in names.size():
			var track := a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(track, NodePath("S:" + str(names[b])))
			for r in rows:
				var at := 8 * (r * names.size() + b)
				a.rotation_track_insert_key(track, r / float(clip.fps), Quaternion(turns.decode_s16(at), turns.decode_s16(at + 2), turns.decode_s16(at + 4), turns.decode_s16(at + 6)).normalized())
		var hips := a.add_track(Animation.TYPE_POSITION_3D)
		a.track_set_path(hips, NodePath("S:pelvis"))
		for r in rows:
			a.position_track_insert_key(hips, r / float(clip.fps), Vector3(places.decode_s16(6 * r), places.decode_s16(6 * r + 2), places.decode_s16(6 * r + 4)) / 8192.0)
		body.library.add_animation(title, a)


## The bones of the upper body that a hit clip moves against its first frame.
func _moving(body: Body, title: String) -> Dictionary:
	var a := body.library.get_animation(title)
	var out := {}
	for t in a.get_track_count():
		var bone := a.track_get_path(t).get_concatenated_subnames()
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D or String(bone) in LOWER:
			continue
		var rest := a.rotation_track_interpolate(t, 0.0)
		var most := 0.0
		for k in a.track_get_key_count(t):
			most = maxf(most, rest.angle_to(a.track_get_key_value(t, k)))
		if most > 0.01:
			out[body.skeleton.find_bone(bone)] = t
	return out
