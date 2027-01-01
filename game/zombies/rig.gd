class_name ZombieRig
extends RefCounted
## One skeleton of the zombies with its looks and clips (web/src/zombieRig.js). The clips are a texture of bone matrices for the
## shader and a table of the large bones for the hits.

const FPS := 30.0                 ## rows a second of a hit
const STATE := 45                 ## texels of a row of the state of a body (horde.gd)
const CUTS := ["head", "lowerarm_l", "lowerarm_r", "calf_l", "calf_r"]
const HOLDERS := ["neck_01", "upperarm_l", "upperarm_r", "thigh_l", "thigh_r"]      ## the bone that carries the stump of a cut
const STUMPS := [0.062, 0.047, 0.047, 0.062, 0.062]                                 ## m: its radius
## The bones of the table `poses`.
const LARGE: Dictionary[String, int] = {"pelvis": 0, "spine_01": 1, "spine_02": 2, "spine_03": 3, "neck_01": 4, "head": 5, "upperarm_l": 6, "lowerarm_l": 7, "hand_l": 8, "upperarm_r": 9,
	"lowerarm_r": 10, "hand_r": 11, "thigh_l": 12, "calf_l": 13, "foot_l": 14, "thigh_r": 15, "calf_r": 16, "foot_r": 17}
const STEP := 216                 ## floats of a row of `poses`: 18 bones × 12

var bones: Array
var clips: Dictionary             ## name -> [first row, rows, s, rows a second]
var hits: Dictionary
var meta: Dictionary              ## name -> {dur, hit, speed}
var poses: PackedFloat32Array
var rest: Array[Vector3] = []     ## the joints of LARGE in the pose of the mesh
var looks: Dictionary[String, Array] = {}      ## look -> [mesh of level 0, 1, 2]
## CUSTOM0 = the bones, CUSTOM1 = their weights, as floats: the web renderer gives the shader only the first of 4 packed bytes
const FLAGS := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
const STUMP := 1                   ## `form` of body.gdshader
const PIECE := 2

var pieces: Array[SpecialistPiece] = []
var stumps: ShaderMaterial
var spans: Dictionary[Vector2, Dictionary] = {}      ## for the bodies: size and width -> ZombieBody._spans
var _pack: Pack


## Makes the textures and the meshes, a piece in a frame: the game runs meanwhile.
func build(tree: SceneTree, pack: Pack, info: Dictionary, state: Texture2D) -> void:
	_pack = pack
	var doc := pack.doc
	bones = doc.bones
	clips = doc.clips
	hits = doc.hits
	meta = info.merged(doc.more)
	poses = pack.floats(doc.poses)
	var places := pack.floats(doc.rest)
	for bone: String in LARGE:
		var i := 16 * bones.find(bone) + 12
		rest.append(Vector3(places[i], places[i + 1], places[i + 2]))
	var image := Image.create_from_data(3 * bones.size(), int(doc.rows), false, Image.FORMAT_RGBAH, pack.bytes(doc.matrices))
	var matrices := ImageTexture.create_from_image(image)
	await tree.process_frame
	var flags := PackedInt32Array(doc.info)
	var joints := PackedVector3Array()
	for bone: String in CUTS + ["spine_01", "spine_03"]:
		joints.append(rest[LARGE[bone]])
	var textures: Array[ImageTexture] = []
	for entry: Dictionary in doc.images:
		textures.append(ImageTexture.create_from_image(pack.image(entry)))
		await tree.process_frame
	var materials: Array[ShaderMaterial] = []
	var spine := 16 * bones.find("spine_01")
	var frame := Transform3D(Vector3(places[spine], places[spine + 1], places[spine + 2]), Vector3(places[spine + 4], places[spine + 5], places[spine + 6]),
		Vector3(places[spine + 8], places[spine + 9], places[spine + 10]), Vector3(places[spine + 12], places[spine + 13], places[spine + 14]))
	for m: Dictionary in doc.materials:
		var out := ShaderMaterial.new()
		out.shader = preload("res://zombies/body.gdshader")
		out.set_shader_parameter("albedo_map", textures[int(m.albedo)])
		out.set_shader_parameter("orm_map", textures[int(m.orm)])
		out.set_shader_parameter("normal_map", textures[int(m.normal)])
		out.set_shader_parameter("glow_map", textures[int(m.glow)])
		out.set_shader_parameter("glow", m.strength)
		out.set_shader_parameter("cutoff", m.cutoff)
		out.set_shader_parameter("distant_weights", bool(doc.get("distantWeights", false)))
		_common(out, matrices, state, flags, joints, frame)
		materials.append(out)
	stumps = ShaderMaterial.new()
	stumps.shader = preload("res://zombies/body.gdshader")
	stumps.set_shader_parameter("form", STUMP)
	_common(stumps, matrices, state, flags, joints, frame)
	var holders := PackedInt32Array()
	var ends := PackedVector3Array()
	for i in CUTS.size():
		holders.append(bones.find(HOLDERS[i]))
		ends.append((rest[LARGE[CUTS[i]]] - rest[LARGE[HOLDERS[i]]]).normalized())
	stumps.set_shader_parameter("holders", holders)
	stumps.set_shader_parameter("ends", ends)
	for title: String in doc.meshes:
		var level := int(title.right(1)) if title[-2] == "_" and title[-1] in ["1", "2"] else 0
		var look := title.trim_prefix("z_").left(-2 if level else 999)
		if not looks.has(look):
			looks[look] = [null, null, null]
		if doc.meshes[title].has("motion"):
			var skin := materials[int(doc.meshes[title].material)]
			if look == "chainsawhead":
				skin.set_shader_parameter("moving_chain", true)
			elif look in ["frog", "sharkhead"]:
				var bite: Array = clips.Bite
				var fps: float = bite[3]
				var jaw := Vector3(bite[0] + meta.Bite.hit * fps, 1.0 / fps, 0.218 if look == "frog" else 0.273)
				skin.set_shader_parameter("jaw_motion", jaw)
		looks[look][level] = _mesh(doc.meshes[title], materials)
		await tree.process_frame
	if doc.has("fragments"):
		var skin: ShaderMaterial = materials[0].duplicate()
		skin.set_shader_parameter("form", PIECE)
		skin.set_shader_parameter("glow", 0.0)
		for entry: Dictionary in doc.fragments:
			pieces.append(SpecialistPiece.new(pack, entry, skin))
	_pack = null


func _common(m: ShaderMaterial, matrices: Texture2D, state: Texture2D, flags: PackedInt32Array, joints: PackedVector3Array, frame: Transform3D) -> void:
	m.set_shader_parameter("bones", matrices)
	m.set_shader_parameter("state", state)
	m.set_shader_parameter("info", flags)
	m.set_shader_parameter("joints", joints)
	m.set_shader_parameter("cuts", PackedInt32Array(CUTS.map(func(bone: String) -> int: return bones.find(bone))))
	m.set_shader_parameter("spine", bones.find("spine_01"))
	m.set_shader_parameter("spine_rest", frame)


func _mesh(d: Dictionary, materials: Array[ShaderMaterial]) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _pack.vec3(d.pos)
	a[Mesh.ARRAY_NORMAL] = _pack.vec3(d.nor)
	a[Mesh.ARRAY_TANGENT] = _pack.floats(d.tan)
	a[Mesh.ARRAY_TEX_UV] = _pack.vec2(d.uv)
	if d.has("motion"):
		a[Mesh.ARRAY_TEX_UV2] = _pack.vec2(d.motion)
	a[Mesh.ARRAY_CUSTOM0] = _pack.floats(d.bones)
	a[Mesh.ARRAY_CUSTOM1] = _pack.floats(d.weights)
	a[Mesh.ARRAY_INDEX] = _pack.ints(d.idx)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, FLAGS)
	mesh.surface_set_material(0, materials[int(d.material)])
	return mesh


func has(clip: String) -> bool:
	return clips.has(clip)


## The clip of a walk: `wanted`, or the first of `others` that is here. A body that stands in for another kind has neither: it
## walks as its own kind does.
func gait(wanted: String, others: Array) -> String:
	if has(wanted):
		return wanted
	for clip: String in others:
		if has(clip):
			return clip
	for kind in ZombieKinds.KINDS:
		if not kind.has("low"):
			for clip: String in kind.walk:
				if has(clip):
					return clip
	return "Idle1"


## The place of the vector `v` of the rest pose with the large bone `bone`, between two rows of the table.
func at(bone: int, v: Vector3, row0: int, row1: int, k: float) -> Vector3:
	var i := row0 * STEP + 12 * bone
	var j := row1 * STEP + 12 * bone
	var a := Vector3(poses[i], poses[i + 1], poses[i + 2]) * v.x + Vector3(poses[i + 3], poses[i + 4], poses[i + 5]) * v.y + Vector3(poses[i + 6], poses[i + 7], poses[i + 8]) * v.z \
		+ Vector3(poses[i + 9], poses[i + 10], poses[i + 11])
	if row0 == row1:
		return a
	var b := Vector3(poses[j], poses[j + 1], poses[j + 2]) * v.x + Vector3(poses[j + 3], poses[j + 4], poses[j + 5]) * v.y + Vector3(poses[j + 6], poses[j + 7], poses[j + 8]) * v.z \
		+ Vector3(poses[j + 9], poses[j + 10], poses[j + 11])
	return a.lerp(b, k)


## The matrix of the large bone `bone` in one row: from the rest pose to the pose of the clip.
func matrix(bone: int, row: int) -> Transform3D:
	var i := row * STEP + 12 * bone
	return Transform3D(Vector3(poses[i], poses[i + 1], poses[i + 2]), Vector3(poses[i + 3], poses[i + 4], poses[i + 5]), Vector3(poses[i + 6], poses[i + 7], poses[i + 8]), Vector3(poses[i + 9], poses[i + 10], poses[i + 11]))
