class_name LifeLitter
extends Node3D
## Dry leaves and papers round the eye: they lie, and a gust lifts them, rolls them and lets them fall. They mean nothing for the game, so
## each page has its own.

const AREA := 20.0                 ## m round the eye
const SORTS := {"leaf_maple": 46, "leaf_birch": 50, "leaf_linden": 40, "newspaper": 4}
const RAYS := 3                    ## in a frame

class Piece:
	var at := Vector3.INF
	var v := Vector3.ZERO
	var turn := Basis.IDENTITY
	var spin := Vector3.ZERO
	var floor_y := 0.0
	var flies := false
	var paper := false

var _world: World
var _models: LifeModels
var _meshes: Array[MultiMesh] = []
var _pieces: Array[Array] = []
var _all: Array[Piece] = []
var _next := 0
var _clock := 0.0


func _init(world: World, models: LifeModels) -> void:
	_world = world
	_models = models
	name = "Litter"
	top_level = true


func count() -> int:
	return _all.filter(func(p: Piece) -> bool: return p.at.is_finite()).size()


func _make() -> void:
	for title: String in SORTS:
		if not _models.has(title):
			continue
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.mesh = _models.mesh(title)
		m.instance_count = SORTS[title]
		m.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_meshes.append(m)
		var list := []
		for i in int(SORTS[title]):
			var p := Piece.new()
			p.paper = title == "newspaper"
			list.append(p)
			_all.append(p)
			m.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_pieces.append(list)


## A new place on open ground; `edge` = at the border of the area, where nobody sees it come.
func _put(p: Piece, eye: Vector3, edge: bool) -> void:
	var a := randf() * TAU
	var r := AREA * (randf_range(0.85, 1.0) if edge else sqrt(randf_range(0.01, 1.0)))
	var at := Vector3(eye.x + cos(a) * r, eye.y, eye.z + sin(a) * r)
	var hit := _world.ray(at + Vector3(0, 40, 0), at - Vector3(0, 14, 0), Site.LAYER_WORLD)
	p.at = Vector3.INF
	if hit.is_empty() or hit.normal.y < 0.8 or hit.position.y > eye.y + 1.0:      # a roof
		return
	p.at = hit.position + Vector3(0, 0.012, 0)
	p.floor_y = p.at.y
	p.turn = Basis(Quaternion(Vector3.UP, hit.normal)) * Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2.0 if randf() < 0.5 else PI / 2.0)
	p.flies = false


func _process(delta: float) -> void:
	if not _models.ready:
		return
	if _meshes.is_empty():
		_make()
		if _meshes.is_empty():
			set_process(false)
			return
	_clock += delta
	var eye := _world.player.camera.global_position
	var environment := _world.module(&"environment")
	var w: Vector3 = environment.wind if environment else Vector3(0.8, 0.35, 0.6)
	var wet: float = environment.wet if environment else 0.0
	var blow := Vector3(w.x, 0, w.z).normalized()
	var dt := minf(delta, 0.05)
	for i in RAYS:
		var p := _all[_next]
		_next = (_next + 1) % _all.size()
		if not p.at.is_finite():
			_put(p, eye, _clock > 4.0 and randf() < 0.7)
		elif p.flies:      # the ground below it
			var hit := _world.ray(p.at + Vector3(0, 0.5, 0), p.at - Vector3(0, 6, 0), Site.LAYER_WORLD)
			if hit:
				p.floor_y = hit.position.y + 0.012
	for s in _meshes.size():
		var m := _meshes[s]
		for i in _pieces[s].size():
			var p: Piece = _pieces[s][i]
			if not p.at.is_finite():
				continue
			if Vector2(p.at.x - eye.x, p.at.z - eye.z).length_squared() > AREA * AREA * 1.1:
				p.at = Vector3.INF
				m.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
				continue
			# gusts travel with the wind over the ground
			var gust := w.y * clampf(sin((p.at.x * blow.x + p.at.z * blow.z) * 0.23 - _clock * 1.5) + 0.45 * sin(p.at.x * 0.9 + p.at.z * 0.7 + _clock), 0.0, 1.4)
			if not p.flies:
				if gust > 0.22 + 0.5 * wet and randf() < dt * (1.6 if not p.paper else 0.8):
					p.flies = true
					p.v = blow * randf_range(1.0, 2.5) + Vector3(0, randf_range(0.8, 2.2), 0)
					p.spin = Vector3(randf_range(-6, 6), randf_range(-5, 5), randf_range(-6, 6)) * (0.5 if p.paper else 1.0)
				else:
					m.set_instance_transform(i, Transform3D(p.turn, p.at))
					continue
			var drag := 2.2
			p.v += ((blow * (1.0 + 8.0 * gust) - p.v * Vector3(1, 0, 1)) * drag + Vector3(sin(_clock * 5.0 + i) * 1.5, 0, cos(_clock * 4.3 + i * 2) * 1.5)) * dt
			p.v.y += (-4.0 + 5.5 * gust - 2.0 * p.v.y) * dt
			p.at += p.v * dt
			p.turn = Basis(p.spin.normalized(), p.spin.length() * dt) * p.turn
			if p.at.y <= p.floor_y:
				p.at.y = p.floor_y
				if gust < 0.3 and randf() < 0.2:
					p.flies = false
					p.turn = (Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, -PI / 2.0 if randf() < 0.5 else PI / 2.0))
				else:
					p.v.y = randf_range(0.2, 1.1)
			m.set_instance_transform(i, Transform3D(p.turn, p.at))
