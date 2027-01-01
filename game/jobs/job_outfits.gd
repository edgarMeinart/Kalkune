class_name JobOutfits
extends RefCounted
## What a player wears over his clothes, so that his profession shows from 30 m: one skinned mesh for each body and profession (job_outfits.glb, blender/build_job_outfits.py of kalkune-16),
## on the bones of the actor and in the shader of his clothes: no new program.

const FILE := "models/job_outfits.glb"
const FAR := 90.0                  ## m: behind it nobody sees the difference
const FLAGS := 64 | 8              ## of EditorSceneFormatImporter, which only the editor has: vertices as in `Bodies`, and tangents

var _meshes: Dictionary[String, Mesh] = {}        ## "m_walker"
var _skins: Dictionary[String, Skin] = {}


func load_all(tree: SceneTree, bodies: Bodies) -> void:
	var data: PackedByteArray = await Files.fetch(FILE, Files.SCENE)
	if data.is_empty() or bodies._shaders.is_empty():
		return
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	var err := doc.append_from_buffer(data, "", state, FLAGS)
	if err != OK:
		push_error("jobs: job_outfits.glb: %s" % error_string(err))
		return
	await tree.process_frame
	var scene := doc.generate_scene(state)
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var from: BaseMaterial3D = node.mesh.surface_get_material(0)
		var to := ShaderMaterial.new()
		to.shader = bodies._shaders[""]
		to.set_shader_parameter("albedo_map", from.albedo_texture)
		to.set_shader_parameter("has_normal", from.normal_texture != null)
		to.set_shader_parameter("normal_map", from.normal_texture)
		to.set_shader_parameter("orm_map", from.roughness_texture)
		to.set_shader_parameter("metal", 1.0)
		node.mesh.surface_set_material(0, to)
		_meshes[String(node.name)] = node.mesh
		_skins[String(node.name)] = node.skin
	scene.free()


## `job` = "" takes it off. False = the file is not there yet.
func dress(actor: Actor, job: String) -> bool:
	if job and _meshes.is_empty():
		return false
	var title := "%s_%s" % [actor._bodies.of(actor.look).key, job]
	actor.wear(_meshes.get(title), _skins.get(title), FAR)
	return true
