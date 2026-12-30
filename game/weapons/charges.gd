class_name Charges
extends Node3D
## The C4 on the walls and cars (game.js): the charge with a timer and its display, or a radio receiver with an antenna.

const REACH := 2.2           ## m: to take one off

class Charge:
	var id := 0
	var own := false
	var end := 0.0             ## the time of the blast, 0 = radio
	var node: Node3D
	var led: StandardMaterial3D
	var screen: Label3D
	var lit := false
	var fall := 1.0            ## 0..1 of its way from the hand into a hole of the dead, 1 = it lies
	var from := Vector3.ZERO
	var mouth := Vector3.ZERO

var combat: Combat
var all: Dictionary[int, Charge] = {}
var _now := 0.0
var _body: ShaderMaterial        ## with the light of the lamps of a room
var _bright := _shine()          ## it stays: without one of its kind the engine throws the shader away and makes it again for the next charge


func _init(weapons: Combat) -> void:
	combat = weapons
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.106, 0.114, 0.118)
	paint.roughness = 0.55
	paint.metallic = 0.2
	_body = Lit.from(paint)
	_bright.get_rid()      # a material without a mesh has no shader until somebody asks


## `first`: it was there before this page came.
func add(ev: Dictionary, first := false) -> void:
	remove(int(ev.id))
	var c := Charge.new()
	c.id = int(ev.id)
	c.own = int(ev.by) == combat.my_id()
	c.end = _now + float(ev.fuse) if float(ev.fuse) > 0.0 else 0.0
	c.node = Node3D.new()
	var model := combat.models.held("charge")
	var top := 0.08
	if model:
		c.node.add_child(model)
		top = (model as MeshInstance3D).mesh.get_aabb().end.y if model is MeshInstance3D else top
	var box := BoxMesh.new()
	box.size = Vector3(0.075, 0.026, 0.05)
	c.node.add_child(_part(Lit.painted(box), _body, Vector3(0, top + 0.013, 0.02)))
	c.led = _shine()
	var bulb := SphereMesh.new()
	bulb.radius = 0.005
	bulb.height = 0.01
	bulb.radial_segments = 8
	bulb.rings = 4
	c.node.add_child(_part(bulb, c.led, Vector3(0.027, top + 0.027, 0.036)))
	if c.end > 0.0:
		var glass := _shine()
		glass.albedo_color = Color(0.07, 0.016, 0.012)
		var plate := PlaneMesh.new()
		plate.size = Vector2(0.056, 0.028)
		c.node.add_child(_part(plate, glass, Vector3(-0.006, top + 0.0265, 0.018)))
		c.screen = Label3D.new()
		c.screen.font_size = 48
		c.screen.pixel_size = 0.0004
		c.screen.outline_size = 0
		c.screen.modulate = Color(1.0, 0.165, 0.07)
		c.screen.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(-0.006, top + 0.0272, 0.018))
		c.node.add_child(c.screen)
	else:
		var rod := CylinderMesh.new()
		rod.top_radius = 0.0018
		rod.bottom_radius = 0.0025
		rod.height = 0.16
		rod.radial_segments = 6
		var antenna := _part(Lit.painted(rod), _body, Vector3(-0.028 - 0.08 * sin(0.25), top + 0.026 + 0.08 * cos(0.25), 0.035))
		antenna.rotation.z = 0.25
		c.node.add_child(antenna)
	var n := Combat.vec(ev.n).normalized()
	var turn := Basis(Quaternion(Vector3.UP, n)) if n.y > -0.999 else Basis(Vector3.RIGHT, PI)
	c.node.transform = Transform3D(turn * Basis(Vector3.UP, c.id * 2.39), Combat.vec(ev.p) + n * 0.004)
	# on a car the place is in its axes, and the charge moves with it
	var vehicles := combat.world.module(&"vehicles")
	var car: Node3D = vehicles.body_of(int(ev.car)) if ev.get("car") != null and vehicles and vehicles.has_method("body_of") else null
	(car if car else self).add_child(c.node)
	all[c.id] = c
	# one in a hole of the dead: it flies there from the hand, then nobody sees it
	var hole := combat.hole_of(Combat.vec(ev.p)) if car == null else null
	if hole:
		c.mouth = hole.place.origin
		c.from = combat.view.origin - combat.view.basis.y * 0.25 if c.own else combat.hand_of(int(ev.by), c.mouth)
		c.fall = 0.0 if not first else 1.0
		c.node.visible = not first


static func _shine() -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	out.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return out


func _part(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.material_override = material
	out.position = at
	return out


## The charge goes; the way into its wall, DOWN when nobody knows it.
func remove(id: int) -> Vector3:
	var c: Charge = all.get(id)
	if c == null:
		return Vector3.DOWN
	var into := -c.node.global_basis.y.normalized()
	c.node.queue_free()
	all.erase(id)
	return into


func clear() -> void:
	for id: int in all.keys():
		remove(id)


## The own charges that wait for the radio.
func radio() -> int:
	var n := 0
	for c: Charge in all.values():
		n += int(c.own and c.end == 0.0)
	return n


func step(dt: float) -> void:
	_now += dt
	for c: Charge in all.values():
		if c.fall < 1.0:
			c.fall = minf(1.0, c.fall + dt / 0.55)
			c.node.global_position = c.from.lerp(c.mouth, c.fall) + Vector3(0, 1.6 * c.fall * (1.0 - c.fall), 0)
			c.node.rotate_object_local(Vector3.RIGHT, 9.0 * dt)
			if c.fall >= 1.0:
				c.node.global_position = c.mouth - Vector3(0, ZombieBurrows.CHARGE, 0)
				c.node.visible = false
				combat.sound(&"play", ["nade_bounce_soft", c.mouth])
		var on: bool
		if c.end > 0.0:
			var left := maxf(0.0, c.end - _now)
			c.screen.text = "0:%02d" % ceili(left)
			var period := 0.15 if left < 3.0 else 0.5 if left < 10.0 else 1.0
			on = fmod(_now, period) < period * 0.35
			if on and not c.lit:
				combat.sound(&"play", ["c4_beep", c.node.global_position])
			c.lit = on
		else:
			on = fmod(_now, 1.2) < 0.12
		c.led.albedo_color = (Color(1.0, 0.125, 0.06) if c.end > 0.0 else Color(0.125, 1.0, 0.25)) if on else Color(0.1, 0.04, 0.03)


## The charge under the crosshair, in reach and not behind a wall, or null.
func aimed(eye: Vector3, way: Vector3) -> Charge:
	if all.is_empty():
		return null
	var wall := combat.world.ray(eye, eye + way * REACH)
	var far: float = eye.distance_to(wall.position) if wall else REACH
	var best: Charge = null
	var best_t := INF
	for c: Charge in all.values():
		var to := c.node.global_position - eye
		var t := to.dot(way)
		if t >= 0.0 and t <= REACH and t <= far + 0.25 and t < best_t and (to - way * t).length() < 0.2:
			best = c
			best_t = t
	return best


func left(c: Charge) -> int:
	return maxi(0, ceili(c.end - _now)) if c.end > 0.0 else 0
