class_name LifeThing
extends Node3D
## One thing of the life of the map: a row of places.json that is near.

const HAND := 2.2                  ## m

var world: World
var life: Node3D
var row: Dictionary
var id := 0
var kind := ""
var state := 0


func open(game: World, module: Node3D, of: Dictionary, now: int) -> void:
	world = game
	life = module
	row = of
	id = int(of.i)
	kind = of.k
	state = now
	position = Combat.vec(of.p)
	rotation.y = float(of.get("yaw", 0.0))
	make()


func make() -> void:
	pass


## The server tells a new state; `from` = what an animal flees from, INF = nothing.
func change(to: int, _from: Vector3, _by: int) -> void:
	state = to


func used(_by: int) -> void:
	pass


func usable(_from: Vector3, _to: Vector3) -> Dictionary:
	return {}


## The view goes by the point `up` m over the foot, nearer than `wide`: the distance to it, −1 = no.
func aimed(from: Vector3, to: Vector3, up: float, wide: float) -> float:
	var at := global_position + Vector3(0, up, 0)
	var p := Geometry3D.get_closest_point_to_segment(at, from, from + from.direction_to(to) * HAND)
	return from.distance_to(at) if p.distance_to(at) < wide else -1.0


func mesh(title: String, to: Node3D = self) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = life.models.mesh(title)
	n.position = life.models.pivot(title)
	to.add_child(n)
	return n


## A body for people, bullets and the dead. `shapes`: [[shape, its transform]].
func solid(surface: String, shapes: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", surface)
	for s: Array in shapes:
		var n := CollisionShape3D.new()
		n.shape = s[0]
		n.transform = s[1]
		body.add_child(n)
	add_child(body)
	return body


static func post(r: float, h: float, at: Vector3) -> Array:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return [s, Transform3D(Basis.IDENTITY, at + Vector3(0, h / 2.0, 0))]


static func box(size: Vector3, at: Vector3) -> Array:
	var s := BoxShape3D.new()
	s.size = size
	return [s, Transform3D(Basis.IDENTITY, at)]


func play(title: String, at := Vector3.INF, level := 1.0) -> void:
	var audio := world.module(&"audio")
	if audio and audio.has(title):
		audio.play(title, global_position if at == Vector3.INF else at, level)


func loop(title: String, level := 1.0) -> Voice:
	var audio := world.module(&"audio")
	return audio.voice(title, global_position + Vector3(0, 0.3, 0), {"loop": true, "fade": 0.5, "volume": level}) if audio and audio.has(title) else null


func wind() -> Vector3:
	var environment := world.module(&"environment")
	return environment.wind if environment else Vector3(0.8, 0.35, 0.6)


func eye() -> Vector3:
	return world.player.camera.global_position
