class_name ZombieHorde
extends Node3D
## The bodies of the zombies: their models, the drawing, the dead, the torn parts that fly (zombieActors.js).
##
## The graphics card moves the skin. All bodies of one look at one level of detail are one MultiMesh; a body is a row of the
## texture `state` (skin.gdshaderinc): which frames of which clips, what is torn off, the wounds. Here a body costs its clock.

const ROWS := 240                ## 160, the dead bodies and the figures of an ambush
const CUT_S := 25.0                    ## s that a piece lies
const MANY := 48                 ## more bodies of level 2 than this: they come into the picture in each second frame
const LEVELS := [9.0, 24.0]            ## m: from here the level 1, 2
const FAR := 220.0                     ## m: farther a body is 2 pixels in the fog
const SHADOW := 28.0
const LIVE_RAGDOLLS := 6
const CORPSES := 16
const CORPSE_S := 40.0
const SINK_S := 4.0
const HANGS_S := 2.0
const FALL_FAR := 110.0                ## m: farther away the dead lie down without physics
const GIBS := 48
const GIB_OF := ["gib_head", "gib_arm", "gib_arm", "gib_leg", "gib_leg"]
const BOUNDS := AABB(Vector3(-4000, -200, -4000), Vector3(8000, 600, 8000))

class Gib:
	var title: String
	var at: Transform3D
	var velocity: Vector3
	var turn: Vector3
	var age := 0.0
	var floor_y := 0.0
	var still := false
	var piece: SpecialistPiece
	var quiet := 0.0
	var surface := Plane(Vector3.UP, 0.0)
	var sample_at := Vector2.ZERO

class Crowd:
	var node: MultiMeshInstance3D
	var data := PackedFloat32Array()
	var count := 0
	var far := false             ## of level 2
	var level := 0.0             ## how few bones move a vertex (body.gdshader)
	var torn := false            ## torn parts

var specialists := false
var ready_to_draw := false
var bodies: Array[ZombieBody] = []
var corpses: Array[ZombieBody] = []
var gibs: Array[Gib] = []
var shadows := true                    ## the sun and the lamps know the option of the player: without their shadows this costs nothing
var zoom := 1.0                        ## of the sight: the levels follow distance / zoom

var _effects: ZombieEffects
var _rigs: Dictionary[String, ZombieRig] = {}
var _by_kind: Dictionary[String, Array] = {}
var _gore: Dictionary[String, Mesh] = {}
var _crowds: Dictionary[String, Crowd] = {}
var _rows: Array[int] = []             ## the free rows
var _cut_rows: Array[int] = []         ## … of the pieces
var _state := PackedFloat32Array()
var _texture: ImageTexture
var _image: Image
var _loading := false
var _eye := Vector3.ZERO
var _planes: Array[Plane] = []


func _init(effects: ZombieEffects) -> void:
	name = "Horde"
	_effects = effects
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_state.resize(4 * ZombieRig.STATE * (ROWS + ZombieBody.CUT_ROWS))
	for i in ROWS:
		_rows.append(ROWS - 1 - i)
	for i in ZombieBody.CUT_ROWS:
		_cut_rows.append(ZombieBody.CUT_ROWS - 1 - i)
	_image = Image.create_empty(ZombieRig.STATE, ROWS + ZombieBody.CUT_ROWS, false, Image.FORMAT_RGBAF)
	_texture = ImageTexture.create_from_image(_image)


## Loads the models in the background: a rig after the other, a mesh or a picture in a frame.
func load_models() -> void:
	if _loading:
		return
	_loading = true
	var meta: Dictionary = await Files.json("models/zombies_meta.json")
	await Files.turn(&"zombies")
	var extra: Array = []
	if specialists:
		var extension: Dictionary = await Files.json("models/specialists/specialists.json")
		for look: Dictionary in extension.looks:
			extra.append(look.rig)
		meta.looks.append_array(extension.looks)
		meta.clips.merge(extension.clips)
	var gore := Glb.open(await Files.fetch("models/zombies_gore.glb", Files.FLAT))
	if gore == null:
		push_error("zombies: zombies_gore.glb did not load")
		_finish_turn(&"zombies")
		return
	var flesh := _flesh(gore)
	for n: Dictionary in gore.nodes:
		if n.has("mesh"):
			_gore[n.name] = _piece(gore.mesh(int(n.mesh)), flesh)
	var names: Array[String] = []
	for l: Dictionary in meta.looks:
		if not l.rig in names:
			names.append(l.rig)
	var turn := &"zombies"
	for title in names:
		if title != names[0]:
			turn = &"rigs"
			await Files.turn(turn)
		var dir := "models/specialists/" if title in extra else "models/"
		var pack := Pack.open(await Files.fetch(dir + "zombies_%s.glb" % title, Files.RIG))
		if pack == null:
			push_error("zombies: zombies_%s.glb did not load" % title)
			_finish_turn(turn)
			return
		var rig := ZombieRig.new()
		await rig.build(get_tree(), pack, meta.clips[title], _texture)
		for p: String in ["albedo_map", "orm_map"]:
			rig.stumps.set_shader_parameter(p, flesh.get_shader_parameter(p))
		_rigs[title] = rig
		await _warm_up(title, meta.looks)
		if Files.waits:
			_dress(meta.looks)
		_finish_turn(turn)
	_dress(meta.looks)
	for k in ZombieKinds.KINDS:
		if not _by_kind.has(k.id):
			push_error("zombies: no look for %s" % k.id)
			return
	if specialists and ready_to_draw:
		Files.over(&"zombies")


## The ordinary game can join with just the first rig. In the local preview
## the role is also its ability, so let other loads run but wait to join.
func _finish_turn(turn: StringName) -> void:
	if specialists and turn == &"zombies":
		Files.pass_on(turn)
	else:
		Files.over(turn)


## The looks of each kind with a rig that is there. While some are on their way, a kind without one has the looks of the others: nobody is invisible.
func _dress(looks: Array) -> void:
	var there := looks.filter(func(l: Dictionary) -> bool: return _rigs.has(l.rig))
	if specialists and there.size() < looks.size():
		return
	_by_kind.clear()
	for l: Dictionary in there:
		for k: String in l.kinds:
			_by_kind.get_or_add(k, []).append(l)
	if there.size() < looks.size():
		for k in ZombieKinds.KINDS:
			if not _by_kind.has(k.id):
				_by_kind[k.id] = there
	if specialists:
		for role: String in ZombieSpecialists.ROLES:
			if not _by_kind.has(role):
				push_error("zombies: no look for %s" % role)
				return
	ready_to_draw = true


func _flesh(gore: Glb) -> ShaderMaterial:
	var from := gore.material(0)
	var out := ShaderMaterial.new()
	out.shader = preload("res://zombies/body.gdshader")
	out.set_shader_parameter("form", ZombieRig.PIECE)
	out.set_shader_parameter("albedo_map", from.albedo_texture)
	out.set_shader_parameter("orm_map", from.roughness_texture)
	out.set_shader_parameter("normal_map", from.normal_texture)
	return out


## The mesh of a torn part in the form of the bodies, so it needs no render pipeline of its own.
static func _piece(from: ArrayMesh, flesh: Material) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in from.get_surface_count():
		var a := from.surface_get_arrays(s)
		var bones := PackedFloat32Array()
		bones.resize(4 * a[Mesh.ARRAY_VERTEX].size())
		a[Mesh.ARRAY_CUSTOM0] = bones
		a[Mesh.ARRAY_CUSTOM1] = bones
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, ZombieRig.FLAGS)
		out.surface_set_material(s, flesh)
	return out


## The driver makes a program at its first picture: a body of the first look stands far before the camera for 2 frames.
func _warm_up(rig: String, looks: Array) -> void:
	for l: Dictionary in looks:
		if l.rig != rig:
			continue
		var body := ZombieBody.new(0, l, _rigs[rig])
		_place(body)
		body.loop("Idle1")
		body.lost = ZombieKinds.HEAD
		var camera := get_viewport().get_camera_3d()
		if camera:
			body.position = camera.global_transform * Vector3(0, -1, -60)
		for i in 2:
			body.level = i
			body.visible = true
			_draw()
			await get_tree().process_frame
		dispose(body)
		_draw()
		if rig != "avg":
			break


func _place(body: ZombieBody) -> void:
	body.row = _rows.pop_back()
	bodies.append(body)
	body.write_wounds(_state)


## A new body of the kind `kind`; `v` = the random number of the server for the look. null while the models load, or when too many are there.
func create(kind: int, v: int, specialist := "") -> ZombieBody:
	if not ready_to_draw or _rows.is_empty():
		return null
	var role := specialists and ZombieSpecialists.accepts(specialist, kind)
	var list: Array = _by_kind[specialist if role else ZombieKinds.KINDS[kind].id]
	var l: Dictionary = list[v % list.size()]
	var body := ZombieBody.new(kind, l, _rigs[l.rig])
	_place(body)
	return body


func dispose(body: ZombieBody) -> void:
	if not body in bodies:
		return
	if body.ragdoll:
		body.ragdoll.queue_free()
		body.ragdoll = null
	bodies.erase(body)
	corpses.erase(body)
	_rows.append(body.row)
	if body.cut:
		_cut_rows.append(body.cut.row)


func clear() -> void:
	for body in bodies.duplicate():
		dispose(body)
	gibs.clear()


# ---------------------------------------------------------------- the frame

## Once in a frame, before the bodies move: the view.
func begin(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		_eye = camera.global_position
		_planes = camera.get_frustum()
		zoom = maxf(1.0, tan(deg_to_rad(37.5)) / tan(deg_to_rad(camera.fov) / 2.0))
	_move_gibs(delta)
	for i in range(corpses.size() - 1, -1, -1):
		_lie(corpses[i], delta)


func _seen(middle: Vector3, radius: float) -> bool:
	for p in _planes:
		if p.distance_to(middle) > radius:
			return false
	return true


## The body stands at `at` in this frame.
func move(body: ZombieBody, delta: float, at: Vector3, yaw: float) -> void:
	body.position = at
	body.yaw = yaw
	if body.tall == 0.0:
		body.tall = float(body.look.h)
	var middle := at + Vector3(0, body.tall / 2.0, 0)
	var d := middle.distance_to(_eye)
	var near := d / zoom
	body.visible = near < FAR and (d < 14.0 or _seen(middle, body.tall * 0.85))
	body.skip += delta
	if body.visible:
		_set_level(body, near)
	# a new body takes its pose at once: until then its row has the pose of the body before it
	if body.skip < ((0.0 if near < 25.0 else 0.05 if near < 60.0 else 0.1) if body.visible else 0.5) and (body.posed or not body.visible):
		return
	body.advance(body.skip)
	body.skip = 0.0
	if body.visible:
		body.posed = true
		body.write(_state)


## Between two calls of `move`: only the place. The next `move` gets the time of all.
func glide(body: ZombieBody, at: Vector3, yaw: float) -> void:
	body.position = at
	body.yaw = yaw


func _set_level(body: ZombieBody, d: float) -> void:
	body.level = 0 if d < LEVELS[0] else 1 if d < LEVELS[1] else 2


var _far := 0                       ## bodies of level 2 in the picture
var _rests := false                 ## this frame leaves them as they are


## Draws the bodies as they are now: after all moves of the frame.
## A body is in the picture.
func shows() -> bool:
	return _crowds.values().any(func(c: Crowd) -> bool: return c.node.visible)


func finish() -> void:
	_draw()


func _draw() -> void:
	_rests = _far > MANY and not _rests
	_far = 0
	for key in _crowds:
		if not (_rests and _crowds[key].far):
			_crowds[key].count = 0
	for body in bodies:
		if not body.visible:
			continue
		if body.level == 2:
			_far += 1
			if _rests:
				continue
		if body.crowd == null or body.crowd_level != body.level:
			var title := "%s_%d" % [body.look.id, body.level]
			_put(title, body.rig.looks[body.look.id][body.level], null, body.transform(), body.row, body.soil, body.shine)
			body.crowd = _crowds.get(title)
			body.crowd_level = body.level
		elif body.lean == Basis.IDENTITY:
			_put_upright(body.crowd, body)
		else:
			_put_in(body.crowd, body.transform(), body.row, body.soil, body.shine)
		if body.lost and body.level < 2:
			var at := body.transform()
			for cut in ZombieRig.CUTS.size():
				if body.lost >> cut & 1 and (body.cut == null or _holds(body, cut)):
					_put("stump_" + body.look.rig, _gore.get("stump"), body.rig.stumps, at, body.row, cut, ZombieRig.STUMPS[cut] * body.size)
	for g in gibs:
		_put(g.title, g.piece.mesh if g.piece else _gore[g.title], null, g.at, 0, 0.0, 0.0)
	for key in _crowds:
		var c := _crowds[key]
		var m := c.node.multimesh
		c.node.visible = c.count > 0
		if c.count == 0 or _rests and c.far:
			continue
		if m.instance_count * 16 != c.data.size():
			m.instance_count = c.data.size() / 16
		m.visible_instance_count = c.count
		m.buffer = c.data
		c.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows and not c.far and not c.torn else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if bodies.is_empty():
		return
	_image.set_data(ZombieRig.STATE, ROWS + ZombieBody.CUT_ROWS, false, Image.FORMAT_RGBAF, _state.to_byte_array())
	_texture.update(_image)


func _put(key: String, mesh: Mesh, material: Material, at: Transform3D, row: int, x: float, y: float) -> void:
	var c: Crowd = _crowds.get(key)
	if c == null:
		if mesh == null:
			return
		c = Crowd.new()
		c.node = MultiMeshInstance3D.new()
		c.node.name = key
		c.far = key.ends_with("_2")
		c.level = 2.0 if c.far else 1.0 if key.ends_with("_1") else 0.0
		c.torn = key.begins_with("gib_")
		c.node.multimesh = MultiMesh.new()
		c.node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		c.node.multimesh.use_custom_data = true
		c.node.multimesh.custom_aabb = BOUNDS
		c.node.multimesh.mesh = mesh
		c.node.material_override = material
		add_child(c.node)
		_crowds[key] = c
	_put_in(c, at, row, x, y)


## Most of them stand: no transform is made for them.
func _put_upright(c: Crowd, body: ZombieBody) -> void:
	var i := 16 * c.count
	c.count += 1
	if c.data.size() < i + 16:
		c.data.resize(maxi(4 * 16, 2 * c.data.size()))
	var d := c.data
	var s := -sin(body.yaw)
	var k := -cos(body.yaw)
	var p := body.position
	d[i] = k
	d[i + 1] = 0.0
	d[i + 2] = s
	d[i + 3] = p.x
	d[i + 4] = 0.0
	d[i + 5] = 1.0
	d[i + 6] = 0.0
	d[i + 7] = p.y - body.sunk
	d[i + 8] = -s
	d[i + 9] = 0.0
	d[i + 10] = k
	d[i + 11] = p.z
	d[i + 12] = body.row
	d[i + 13] = body.soil
	d[i + 14] = body.shine
	d[i + 15] = c.level


func _put_in(c: Crowd, at: Transform3D, row: int, x: float, y: float) -> void:
	var i := 16 * c.count
	c.count += 1
	if c.data.size() < i + 16:
		c.data.resize(maxi(4 * 16, 2 * c.data.size()))
	var d := c.data
	var b := at.basis
	d[i] = b.x.x
	d[i + 1] = b.y.x
	d[i + 2] = b.z.x
	d[i + 3] = at.origin.x
	d[i + 4] = b.x.y
	d[i + 5] = b.y.y
	d[i + 6] = b.z.y
	d[i + 7] = at.origin.y
	d[i + 8] = b.x.z
	d[i + 9] = b.y.z
	d[i + 10] = b.z.z
	d[i + 11] = at.origin.z
	d[i + 12] = row
	d[i + 13] = x
	d[i + 14] = y
	d[i + 15] = c.level


# ---------------------------------------------------------------- the damage

func wound(body: ZombieBody, at: Vector3, part: String, r := 0.05) -> void:
	body.wound(at, part, r)
	body.write_wounds(_state)


## The parts `bits` are gone. `fly`: they tear off now, with the push `way` (else they were gone before).
func set_lost(body: ZombieBody, bits: int, fly := false, way := Vector3.UP) -> void:
	for cut in ZombieRig.CUTS.size():
		var bit := 1 << cut
		if bits & bit == 0 or body.lost & bit:
			continue
		body.lost |= bit
		if not fly:
			continue
		var at := body.joint(ZombieRig.CUTS[cut])
		var velocity := way * 2.5 + Vector3(randf() - 0.5, 1.6 + randf() * 1.6, randf() - 0.5)
		if body.rig.pieces.is_empty():
			throw(GIB_OF[cut], at, velocity, body.size)
		else:
			var piece := body.rig.pieces[cut]
			var title := "gib_%s_%s" % [body.look.id, ZombieRig.CUTS[cut]]
			_launch(title, piece.pose(body, cut), velocity, piece)
		_effects.particles({"n": 30, "p": at, "dir": Vector3.UP, "cone": 0.7, "speed": [1.5, 4.5], "tile": ZombieEffects.Tile.DROP, "color": 0x4a0707, "size": 0.016, "life": 1.6, "gravity": 1.0,
			"drag": 0.3, "stretch": 0.02, "floor": _effects.floor_under(at), "stain": true, "hold": true})
	body.write(_state)


## The body dies. `cause` = {part, way, point, w}, {blast} or {} (players/ragdoll.gd).
func die(body: ZombieBody, cause := {}) -> void:
	if not body.alive:
		return
	body.alive = false
	body.swing = Vector3.ZERO
	body.write(_state)
	corpses.append(body)
	var whole := corpses.filter(func(b: ZombieBody) -> bool: return b.cut == null)
	if whole.size() > CORPSES:
		whole[0].dead = maxf(whole[0].dead, CORPSE_S)
	if body.position.distance_to(_eye) > FALL_FAR:
		body.play("LieBack", 1.0, 0.3, true)
		return
	body.ragdoll = ZombieRagdoll.new(body, cause)
	add_child(body.ragdoll)
	_calm()


## It dies in its hole: no parts that fly. `falls`: the chest falls on the edge. After HANGS_S it sinks, and the next one can come.
func hang(body: ZombieBody, falls: bool) -> void:
	body.alive = false
	body.swing = Vector3.ZERO
	if falls and body.has("HangDead"):
		body.play("HangDead", 1.0, 0.12, true)
	body.dead = CORPSE_S - HANGS_S
	body.sinks = 0.4
	body.write(_state)
	corpses.append(body)


## The stump of a limb that was lost before is on this piece.
static func _holds(body: ZombieBody, limb: int) -> bool:
	var j: Array = body.cut.joints.filter(func(x: Array) -> bool: return x[1] == ZombieRig.CUTS[limb])[0]
	return body.cut.ends.has(j[0]) and body.cut.planes.all(func(p: Plane) -> bool: return p.distance_to(j[2]) >= 0.0)


## A blade goes through a dead body or a piece at `plane` (world): each part that hangs together falls by itself. `way` = where the blade
## goes, `at` = where it met the body. Returns the pieces, [] = it did not divide it.
func slice(body: ZombieBody, plane: Plane, at: Vector3, way: Vector3) -> Array[ZombieBody]:
	var out: Array[ZombieBody] = []
	if body.cut and body.cut.planes.size() >= Slice.PLANES or body.ragdoll and body.cut == null and body.moves.is_empty():
		return out
	var from := body.cut if body.cut else body.open_cut()
	# the part under the blade tells how the plane lay in the pose of the death
	var anchor := ""
	var least := INF
	for part in from.ends:
		var to := body.transform() * from.moves[ZombieBody.PARTS.find(part)]
		var far := Geometry3D.get_closest_point_to_segment(at, to * from.ends[part][0], to * from.ends[part][1]).distance_to(at) - from.radius[part]
		if far < least:
			least = far
			anchor = part
	if anchor == "":
		return out
	var own := (body.transform() * from.moves[ZombieBody.PARTS.find(anchor)]).affine_inverse() * plane
	var pieces := Slice.cut(from.ends, from.radius, from.joints, own)
	if pieces.size() < 2:
		return out
	pieces.sort_custom(func(a: Slice.Piece, b: Slice.Piece) -> bool: return a.size > b.size)
	_make_room(pieces.size(), body)
	pieces.resize(mini(pieces.size(), mini(_cut_rows.size() + int(body.cut != null), _rows.size() + 1)))
	var speeds := {}
	if body.ragdoll:
		body.velocity = Vector3.ZERO
		for part: String in body.ragdoll.parts:
			speeds[part] = body.ragdoll.parts[part].linear_velocity
		body.ragdoll.queue_free()
		body.ragdoll = null
	body.alive = false
	body.swing = Vector3.ZERO
	var across := way - plane.normal * way.dot(plane.normal)
	for i in pieces.size():
		var one := body
		if i > 0:
			one = ZombieBody.new(body.kind, body.look, body.rig)
			one.twin(body)
			one.row = _rows.pop_back()
			bodies.append(one)
			one.write_wounds(_state)
		var row: int = body.cut.row if i == 0 and body.cut else _cut_rows.pop_back()
		one.become(pieces[i], from, own, anchor, row)
		one.dead = 0.0
		if not one in corpses:
			corpses.append(one)
		one.velocity = speeds.get(anchor, body.velocity)
		var side := pieces[i].side
		var upper := side * plane.normal.y > 0.0 or absf(plane.normal.y) < 0.3
		var light := clampf(20.0 / maxf(pieces[i].size, 4.0), 0.4, 2.0)
		var slide := across.normalized() * (0.9 if upper else 0.25) * light + plane.normal * side * 0.75 + Vector3(0, 0.5 if upper else 0.0, 0)
		one.ragdoll = ZombieRagdoll.new(one, {"slide": slide, "spin": plane.normal.cross(across).normalized() * side * (1.6 if upper else 0.5) * light})
		add_child(one.ragdoll)
		one.write(_state)
		one.write_parts(_state)
		one.write_cut(_state, ROWS)
		out.append(one)
	_calm()
	return out


## The pieces that lie longest go for the new ones.
func _make_room(n: int, but: ZombieBody) -> void:
	var old := corpses.filter(func(b: ZombieBody) -> bool: return b.cut != null and b != but)
	old.sort_custom(func(a: ZombieBody, b: ZombieBody) -> bool: return a.dead > b.dead)
	while old and _cut_rows.size() < n:
		dispose(old.pop_front())


## The oldest of those that fall lie still when they are too many; a piece counts by its parts.
func _calm() -> void:
	var live := falling()
	var sum := 0.0
	for b in live:
		sum += b.parts.size() / 11.0
	while sum > LIVE_RAGDOLLS and live and (live[0].ragdoll.age() > 1.4 or sum > 2.0 * LIVE_RAGDOLLS):
		var b: ZombieBody = live.pop_front()
		sum -= b.parts.size() / 11.0
		b.ragdoll.freeze()


## The dead and the pieces that a blade can meet near `at`.
func lying(at: Vector3, reach: float) -> Array[ZombieBody]:
	return corpses.filter(func(b: ZombieBody) -> bool: return b.sunk == 0.0 and b.middle().distance_to(at) < reach and (b.cut != null or not b.moves.is_empty()))


## The dead whose parts move.
func falling() -> Array[ZombieBody]:
	return corpses.filter(func(b: ZombieBody) -> bool: return b.ragdoll != null and not b.ragdoll.frozen)


func _lie(body: ZombieBody, delta: float) -> void:
	body.dead += delta
	var r := body.ragdoll
	var middle := body.position + Vector3(0, 0.3, 0)
	if r and not r.frozen:
		if r.age() > ZombieRagdoll.LIMP or (r.age() > 1.8 and falling().size() > LIVE_RAGDOLLS):
			r.freeze()
		else:
			r.follow()
		body.write_parts(_state)
		body.write(_state)
		if body.cut:
			body.write_cut(_state, ROWS)
	elif r == null:
		body.advance(delta)
		body.write(_state)
	if body.cut:
		middle = body.middle()
		if body.dead > CUT_S:
			body.dead = maxf(body.dead, CORPSE_S)
		if body.sunk > 0.0:              # its planes go down with it
			body.write_cut(_state, ROWS)
	elif not body.frozen.is_empty():
		# the pelvis: where the first part went
		middle = body.transform() * (Transform3D(Vector3(body.frozen[0], body.frozen[4], body.frozen[8]), Vector3(body.frozen[1], body.frozen[5], body.frozen[9]),
			Vector3(body.frozen[2], body.frozen[6], body.frozen[10]), Vector3(body.frozen[3], body.frozen[7], body.frozen[11])) * body.rig.rest[0])
	body.lies = middle
	var d := middle.distance_to(_eye)
	body.visible = d / zoom < FAR and (d < 8.0 or _seen(middle, 1.6 * body.size))
	_set_level(body, maxf(d / zoom, 5.0))
	if body.dead > CORPSE_S:
		if r:
			r.freeze()
		body.sunk += delta * body.sinks
	if body.dead > CORPSE_S + SINK_S:
		dispose(body)


# ---------------------------------------------------------------- torn parts that fly

func throw(title: String, at: Vector3, velocity: Vector3, scale_of := 1.0) -> void:
	if not _gore.has(title):
		return
	_launch(title, Transform3D(Basis(_any(), randf() * TAU).scaled(Vector3.ONE * scale_of), at), velocity)


func _launch(title: String, pose: Transform3D, velocity: Vector3, piece: SpecialistPiece = null) -> void:
	if gibs.size() >= GIBS:
		gibs.pop_front()
	var g := Gib.new()
	g.title = title
	g.piece = piece
	g.at = pose
	g.velocity = velocity
	g.turn = _any() * (4.0 + 8.0 * randf())
	if piece:
		_surface(g)
	else:
		g.floor_y = _effects.floor_under(pose.origin + Vector3(0, 0.2, 0), 12.0)
	gibs.append(g)


## Follow the relief under a bouncing part. Resample after 20 cm of travel.
func _surface(g: Gib) -> void:
	var p := g.at.origin
	g.sample_at = Vector2(p.x, p.z)
	var hit := _effects.world.ray(p + Vector3.UP * 0.2, p + Vector3.DOWN * 12.0, Site.LAYER_WORLD)
	g.surface = Plane(hit.normal, hit.position) if hit and hit.normal.y > 0.1 else Plane(Vector3.UP, -INF)


static func _any() -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()


func _move_gibs(delta: float) -> void:
	for i in range(gibs.size() - 1, -1, -1):
		var g := gibs[i]
		g.age += delta
		if g.age > 25.0:
			gibs.remove_at(i)
			continue
		if g.still:
			continue
		if g.piece:
			if g.sample_at.distance_squared_to(Vector2(g.at.origin.x, g.at.origin.z)) > 0.04:
				_surface(g)
			if g.piece.move(g, delta):
				_stain(g.surface.project(g.at.origin))
			continue
		g.velocity.y -= 9.81 * delta
		g.at.origin += g.velocity * delta
		var s := g.turn.length()
		if s > 0.01:
			g.at.basis = Basis(g.turn / s, s * delta) * g.at.basis
		if g.at.origin.y < g.floor_y + 0.05 and g.velocity.y < 0.0:
			g.at.origin.y = g.floor_y + 0.05
			if g.velocity.y < -1.5:
				_stain(Vector3(g.at.origin.x, g.floor_y, g.at.origin.z))
			g.velocity = Vector3(g.velocity.x * 0.45, -g.velocity.y * 0.25, g.velocity.z * 0.45)
			g.turn *= 0.4
			g.still = g.velocity.length_squared() < 0.15


func _stain(at: Vector3) -> void:
	_effects.stain(at, ZombieEffects.Mark.BLOOD_A if randf() < 0.5 else ZombieEffects.Mark.BLOOD_B, 0.25 + 0.3 * randf())


## A body goes to pieces at `at`.
func burst(at: Vector3, power := 1.0, big := false) -> void:
	var floor_y := _effects.floor_under(at)
	_effects.particles({"n": 26, "p": at, "jitter": 0.3, "spread": 3.0 * power, "tile": ZombieEffects.Tile.SMOKE, "color": 0x5a0808, "alpha": 0.75, "size": [0.25, 1.3], "life": 0.8, "drag": 3.0})
	_effects.particles({"n": 70, "p": at, "jitter": 0.3, "dir": Vector3.UP, "cone": 1.4, "speed": [2.0, 7.0 * power], "tile": ZombieEffects.Tile.DROP, "color": 0x4a0707, "size": 0.022, "life": 2.0, "gravity": 1.0,
		"drag": 0.4, "stretch": 0.02, "floor": floor_y, "stain": true, "hold": true})
	var names := ["gib_chunk_0", "gib_chunk_1", "gib_chunk_2", "gib_chunk_3", "gib_chunk_0", "gib_rib", "gib_arm", "gib_leg"]
	for title: String in names + names if big else names:
		var way := Vector3(randf() - 0.5, 0.4 + randf() * 0.7, randf() - 0.5).normalized() * (3.0 + 4.0 * randf()) * power
		throw(title, at + _any() * 0.25, way, 1.5 if big else 1.0)
	if floor_y == -INF:
		return
	for i in 6:
		var a := randf() * TAU
		var r := randf() * 1.8 * power
		_effects.stain(Vector3(at.x + cos(a) * r, floor_y, at.z + sin(a) * r), ZombieEffects.Mark.BLOOD_A if i & 1 else ZombieEffects.Mark.BLOOD_B, 0.6 + randf() * 0.9)
