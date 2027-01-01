class_name WorksHeap
extends Node3D
## The picture of the walls in one cell of the map: one MultiMesh for each mesh and level that is there now. The node stands at the
## middle of its cell, so the frustum and the lamps of a cell are its own. The boxes for `Occlusion` are here too (`version`).

const BOX := AABB(Vector3(-1.7, -0.7, -1.7), Vector3(3.4, 2.5, 3.4))      ## a piece in the axes of the world, round its place

## A MultiMesh is known by [far, kind or shape, stage or level].
const ROPE := -2                  ## in place of a shape: the pegs and the rope of a site, one mesh for each kind

static var CUBE := _cube()        ## 1 m, as triangles
static var _ropes: Dictionary[int, ArrayMesh] = {}

var version := 0                  ## another number: other nodes or another box
var box := AABB()                 ## in the world
var dirty := false
var drawn := 0                    ## MultiMeshes with something in them

var _nodes: Dictionary[Array, MultiMeshInstance3D] = {}
var _shadow: MeshInstance3D       ## boxes in the sacks: they cast the shadow of both near levels


## Draws `pieces` (Works.Piece) new.
func draw(sacks: Sacks, pieces: Array) -> void:
	dirty = false
	var runs: Dictionary[Array, PackedFloat32Array] = {}
	var shade := PackedVector3Array()
	var bounds := AABB()
	for p: Object in pieces:
		if p.level < 0:
			continue
		var own := AABB(p.place + BOX.position, BOX.size)
		bounds = own if bounds.size == Vector3.ZERO else bounds.merge(own)
		if p.mark:
			_append(runs, [false, ROPE, p.kind], p.mark)
		if p.level == 2 and p.far:
			_append(runs, [true, p.kind, p.stage], p.far)
			continue
		for shape: int in p.near:
			_append(runs, [false, shape, mini(p.level, 1)], p.near[shape])
		shade.append_array(p.shade)
	drawn = 0
	for key in _nodes.keys():
		if not runs.has(key):
			_nodes[key].free()
			_nodes.erase(key)
	for key in runs:
		var node: MultiMeshInstance3D = _nodes.get(key)
		if node == null:
			node = _node(sacks, key)
			_nodes[key] = node
		var n := runs[key].size() / 16
		if node.multimesh.instance_count != n:
			node.multimesh.instance_count = n
		node.multimesh.buffer = runs[key]
		if node.layers == Occlusion.HIDDEN:      # its box is another one now: it shows until the next look of Occlusion
			node.layers = Occlusion.layers_of(node)
		node.custom_aabb = AABB(bounds.position - position, bounds.size)
		drawn += 1
	_cast(shade)
	box = bounds
	version += 1


func nodes() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for key in _nodes:
		out.append(_nodes[key])
	return out


## Only the places of the corners and no material: the engine draws the shadow of all such meshes with one program.
func _cast(points: PackedVector3Array) -> void:
	if _shadow == null:
		_shadow = MeshInstance3D.new()
		_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(_shadow)
	_shadow.visible = not points.is_empty()
	if points.is_empty():
		_shadow.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shadow.mesh = mesh
	drawn += 1


static func _cube() -> PackedVector3Array:
	var out := PackedVector3Array()
	_stick(out, Vector3.DOWN * 0.5, Vector3.UP * 0.5, 0.5)
	return out


static func _append(runs: Dictionary[Array, PackedFloat32Array], key: Array, buffer: PackedFloat32Array) -> void:
	if buffer.is_empty():
		return
	if runs.has(key):
		runs[key].append_array(buffer)
	else:
		runs[key] = buffer.duplicate()


func _node(sacks: Sacks, key: Array) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	if key[1] is int and key[1] == ROPE:
		node.multimesh.mesh = _rope(sacks, key[2])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		node.multimesh.mesh = sacks.piece(key[1], key[2]) if key[0] else sacks.sack(key[1], key[2])
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## 4 pegs round the foot of a piece and a rope from peg to peg.
static func _rope(sacks: Sacks, k: int) -> ArrayMesh:
	if _ropes.has(k):
		return _ropes[k]
	var kind: Dictionary = WorksLayout.WALLS.kinds[k]
	var half := WorksLayout.half_of(kind)
	var points := PackedVector3Array()
	var ring: Array[Vector3] = []
	for side: float in [-0.24, 0.24]:
		var row: Array[Vector3] = [WorksLayout.on_line(kind, -half) * Vector3(0, 0, side), WorksLayout.on_line(kind, half) * Vector3(0, 0, side)]
		for p in row:
			_stick(points, p + Vector3.DOWN * 0.1, p + Vector3.UP * 0.3, 0.018)
		if WorksLayout.is_round(kind):
			row = []
			for i in 9:
				row.append(WorksLayout.on_line(kind, lerpf(-half, half, i / 8.0)) * Vector3(0, 0, side))
				if i % 4 == 2:
					_stick(points, row[-1] + Vector3.DOWN * 0.1, row[-1] + Vector3.UP * 0.3, 0.018)
		elif kind.legs.size() > 1:
			row.insert(1, Vector3(0, 0, side * 1.4))
		if side > 0.0:
			row.reverse()
		ring.append_array(row)
	for i in ring.size():
		_stick(points, ring[i] + Vector3.UP * 0.24, ring[(i + 1) % ring.size()] + Vector3.UP * 0.24, 0.006)
	_ropes[k] = sacks.alike(points)
	return _ropes[k]


## A square bar from `a` to `b`, `r` = half of its side; the ends are shut.
static func _stick(points: PackedVector3Array, a: Vector3, b: Vector3, r: float) -> void:
	var way := (b - a).normalized()
	var x := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.UP).normalized() * r
	var y := way.cross(x)
	var ring: Array[Vector3] = [x + y, y - x, -x - y, x - y]
	for i in 4:
		var c := ring[i]
		var d := ring[(i + 1) % 4]
		points.append_array([a + c, b + c, b + d, a + c, b + d, a + d])
	points.append_array([a + ring[0], a + ring[1], a + ring[2], a + ring[0], a + ring[2], a + ring[3]])
	points.append_array([b + ring[0], b + ring[2], b + ring[1], b + ring[0], b + ring[3], b + ring[2]])


## One instance in the order of `MultiMesh.buffer`.
static func instance(pose: Transform3D, four: Color) -> PackedFloat32Array:
	var b := pose.basis
	var o := pose.origin
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z, four.r, four.g, four.b, four.a])
