class_name LifeFlock
extends LifeThing
## A flock of crows on a wire, a roof or the ground. The server says when it flies up and when it is back (`lset`), so all players see the
## same sign. The ways of the birds are each page's own.

enum { SITS, LEAVES, AWAY, RETURNS }
const FLAPS := 4.4                 ## in a second
const SPEED := 11.0                ## m/s
const TURN := 2.6                  ## m/s2 for each m/s that it must change
const GONE_S := 26.0
const GONE := 230.0                ## m from the eye
const FAR := 55.0                  ## m: from here on the small mesh
const SITTING: Array[String] = ["crow_sit_0", "crow_sit_0", "crow_sit_1", "crow_sit_2", "crow_sit_3"]

class Bird:
	var node: MeshInstance3D
	var perch: Vector3
	var yaw: float
	var at: Vector3
	var v := Vector3.ZERO
	var does := SITS
	var wait := 0.0
	var time := 0.0
	var flap := 0.0
	var bank := 0.0
	var side := 1.0                ## the way round in which it circles
	var high := 0.0
	var pose := ""

var birds: Array[Bird] = []
var _from := Vector3.ZERO          ## they fly away from here
var _caw_in := randf_range(8.0, 30.0)


func make() -> void:
	top_level = true
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	for p: Array in row.perch:
		var b := Bird.new()
		b.perch = _stand(Vector3(p[0], p[1], p[2]))
		b.yaw = p[3]
		b.at = b.perch
		b.side = 1.0 if randf() < 0.8 else -1.0
		b.high = randf_range(13.0, 24.0)
		b.does = AWAY if state else SITS
		b.wait = randf_range(0.5, 6.0)
		b.node = MeshInstance3D.new()
		b.node.visible = state == 0
		b.node.transform = Transform3D(Basis(Vector3.UP, b.yaw), b.at)
		add_child(b.node)
		_show(b, "crow_sit_0")
		birds.append(b)


func home() -> Vector3:
	return Combat.vec(row.p)


## The roof can have moved a little since the places were measured. A wire has no body.
func _stand(p: Vector3) -> Vector3:
	if row.get("on", "") == "wire":
		return p
	var hit := world.ray(p + Vector3(0, 0.8, 0), p - Vector3(0, 1.2, 0), Site.LAYER_WORLD)
	return hit.position if hit else p


func change(to: int, from: Vector3, _by: int) -> void:
	super(to, from, _by)
	if to:
		_from = from if from.is_finite() else home() + Vector3(0, -5, 0)
		for b in birds:
			b.does = LEAVES
			b.time = 0.0
			b.wait = 0.1 + 0.05 * b.at.distance_to(_from) * randf() * 0.4 + randf() * 0.25
			_show(b, "crow_crouch")
		play("life_crows_up", home())
		if not world.module(&"audio") or not world.module(&"audio").has("life_crows_up"):
			play("amb_crows", home())
	else:
		for b in birds:
			b.does = RETURNS
			b.time = 0.0
			b.wait = randf() * 5.0
			if not b.node.visible:
				var side := Vector3.FORWARD.rotated(Vector3.UP, randf() * 0.7 + id)
				b.at = b.perch + side * randf_range(110.0, 150.0) + Vector3(0, 32, 0)
				b.v = -side * SPEED


func _show(b: Bird, pose: String) -> void:
	if b.pose != pose:
		b.pose = pose
		b.node.mesh = life.models.mesh(pose)


func _process(delta: float) -> void:
	var see := eye()
	var resting := 0
	for b in birds:
		match b.does:
			SITS:
				resting += 1
				_sit(b, delta, see)
			LEAVES, RETURNS:
				b.wait -= delta
				if b.wait <= 0.0:
					_fly(b, minf(delta, 0.05), see)
	_caw_in -= delta
	if resting and _caw_in <= 0.0:
		_caw_in = randf_range(14.0, 45.0)
		var b: Bird = birds.pick_random()
		if b.does == SITS and b.at.distance_to(see) < 120.0:
			_show(b, "crow_caw")
			b.wait = 0.9
			play("bird_crow", b.at, 0.8)


func _sit(b: Bird, delta: float, see: Vector3) -> void:
	b.wait -= delta
	if b.at.distance_to(see) > FAR:
		_show(b, "crow_far_sit")
		return
	if b.wait > 0.0 and b.pose != "crow_far_sit":
		return
	b.wait = randf_range(0.6, 5.0)
	_show(b, SITTING.pick_random() if row.get("on", "") != "ground" or randf() < 0.5 else "crow_sit_3")
	if row.get("on", "") == "ground" and randf() < 0.3:
		b.yaw += randf_range(-0.9, 0.9)
		b.node.rotation.y = b.yaw


func _fly(b: Bird, dt: float, see: Vector3) -> void:
	if b.time == 0.0:
		b.node.visible = true
		if b.does == LEAVES:
			var away := (b.at - _from) * Vector3(1, 0, 1)
			away = (away.normalized() if away.length() > 0.5 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)).rotated(Vector3.UP, randf_range(-0.6, 0.6))
			b.v = away * randf_range(2.0, 4.0) + Vector3(0, randf_range(3.0, 4.5), 0)
			play("life_crow_wings", b.at, 0.7)
	b.time += dt
	var want: Vector3
	var landing := false
	if b.does == LEAVES:
		# up and round over its place, then away
		var middle := home() + Vector3(0, b.high, 0)
		var out := (b.at - middle) * Vector3(1, 0, 1)
		var round_ := out.normalized().rotated(Vector3.UP, 1.25 * b.side) if out.length() > 1.0 else Vector3.RIGHT
		want = middle + round_ * (14.0 + b.high * 0.5) if b.time < 9.0 + b.high * 0.3 else b.at + ((home() - _from) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, 0.3) * 60.0 + Vector3(0, 8, 0)
		if b.time > GONE_S or b.time > 10.0 and b.at.distance_to(see) > GONE:
			b.does = AWAY
			b.node.visible = false
			return
	else:
		var far := b.at.distance_to(b.perch)
		landing = far < 14.0
		want = b.perch + Vector3(0, clampf(far * 0.25, 0.0, 14.0), 0)
		if far < 0.5 or landing and b.time > 60.0:
			b.does = SITS
			b.at = b.perch
			b.wait = 0.5
			b.bank = 0.0
			b.node.transform = Transform3D(Basis(Vector3.UP, b.yaw), b.at)
			_show(b, "crow_crouch")
			return
	var speed := SPEED if not landing else clampf(b.at.distance_to(b.perch) * 1.1, 1.6, SPEED)
	var pull := (b.at.direction_to(want) * speed - b.v) * TURN
	var limit := 9.0 if b.time > 1.0 or landing else 14.0
	pull = pull.limit_length(limit * (1.0 if not landing else 2.0))
	# it does not cut through what is before it
	b.v += pull * dt
	b.at += b.v * dt
	var ahead := Vector3(b.v.x, b.v.y * 0.55, b.v.z)
	if ahead.length() < 0.2:
		ahead = Vector3.FORWARD
	var right := ahead.cross(Vector3.UP).normalized()
	b.bank = lerpf(b.bank, clampf(pull.dot(right) * 0.07, -0.8, 0.8), 1.0 - exp(-5.0 * dt))
	var basis_ := Basis.looking_at(ahead.normalized()) * Basis(Vector3.FORWARD, b.bank)
	if landing:
		basis_ = basis_ * Basis(Vector3.RIGHT, 0.5 * (1.0 - clampf(b.at.distance_to(b.perch) / 6.0, 0.0, 1.0)))
	b.node.transform = Transform3D(basis_, b.at)
	var works := b.v.y > 0.6 or b.time < 3.0 or landing or fmod(b.time + b.high, 3.2) < 2.1
	b.flap += dt * FLAPS * (1.35 if b.time < 1.2 or landing else 1.0)
	if b.at.distance_to(see) > FAR:
		_show(b, "crow_far_%d" % (int(b.flap * 4.0) % 4 if works else 1))
	else:
		_show(b, "crow_fly_%02d" % (int(b.flap * 16.0) % 16) if works else "crow_glide")
