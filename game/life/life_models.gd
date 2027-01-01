class_name LifeModels
extends RefCounted
## life_props.glb and life_animals.glb (blender/build_life_props.py and build_life_animals.py of kalkune-16): meshes by the name of their node. An animal has no skeleton:
## each pose is a mesh, and a frame shows the next one.

var ready := false
var _meshes: Dictionary[String, ArrayMesh] = {}
var _pivots: Dictionary[String, Vector3] = {}
var _materials: Dictionary[Material, ShaderMaterial] = {}
var _white: ImageTexture


func load_files(tree: SceneTree) -> void:
	for title: String in ["life_props", "life_animals"]:
		if not await _read(tree, title):
			return
	ready = true


func _read(tree: SceneTree, title: String) -> bool:
	var glb := Glb.open(await Files.fetch("models/%s.glb" % title, Files.FLAT))
	if glb == null:
		return false
	await glb.unpack(tree)
	for node: Dictionary in glb.nodes:
		if not node.has("mesh"):
			continue
		await Pace.rest(tree)
		var from := glb.mesh(int(node.mesh))
		var out := ArrayMesh.new()
		for s in from.get_surface_count():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Lit.whiten(from.surface_get_arrays(s)))
			out.surface_set_material(s, _lit(from.surface_get_material(s)))
		_meshes[node.name] = out
		_pivots[node.name] = glb.transform(node).origin
	return true


func _lit(from: Material) -> ShaderMaterial:
	if not _materials.has(from):
		var m := Lit.from(from as BaseMaterial3D)
		if (from as BaseMaterial3D).albedo_texture == null:      # an animal: its colours are in the vertices
			m.set_shader_parameter("vertex_color", true)
			m.set_shader_parameter("albedo_map", white())
		_materials[from] = m
	return _materials[from]


func white() -> ImageTexture:
	if _white == null:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(image)
	return _white


func has(title: String) -> bool:
	return _meshes.has(title)


func mesh(title: String) -> ArrayMesh:
	return _meshes.get(title)


func pivot(title: String) -> Vector3:
	return _pivots.get(title, Vector3.ZERO)


## The material of `title` with its own light.
func glowing(title: String) -> ShaderMaterial:
	return mesh(title).surface_get_material(0).duplicate() if has(title) else null


## For tests and a run without the file.
func add(title: String, mesh_: ArrayMesh, at := Vector3.ZERO) -> void:
	_meshes[title] = mesh_
	_pivots[title] = at
