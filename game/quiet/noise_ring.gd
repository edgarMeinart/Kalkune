class_name NoiseRing
extends MeshInstance3D
## A dashed ring on the ground round a place, `r` m wide: so far a sound is heard (#311). It lies on the ground of the page, and it has the paint of the
## outline of a wall (WorksOutline): no program of its own.

const STEPS := 64
const DASH := 2                     ## steps of a dash, and as many of the gap …
const THICK := 0.05                 ## m: half of its line
const HIGH := 0.38                  ## m: of its curtain
const OVER := 0.07                  ## m over the ground
const AGAIN := 0.15                 ## m: it moved so far

var _at := Vector3.INF
var _r := 0.0
var _heights := PackedFloat32Array()
var _seen := 0.0


func _init() -> void:
	material_override = WorksOutline.new_paint()
	(material_override as StandardMaterial3D).no_depth_test = false
	mesh = ImmediateMesh.new()
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## A grain of it before the eye, for the compiler.
func speck(eye: Transform3D) -> void:
	_heights.resize(STEPS)
	_heights.fill(0.0)
	_draw_ring(Vector3.ZERO, 1.0, 1.0)
	transform = eye * Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -0.3, -1.5))
	visible = true
	await get_tree().create_timer(1.0).timeout
	visible = false
	transform = Transform3D.IDENTITY


func step(world: World, want: Dictionary, delta: float) -> void:
	_seen = move_toward(_seen, 0.0 if want.is_empty() else 1.0, delta * 7.0)
	if want.is_empty():
		if _seen <= 0.0 and visible and _at.is_finite():
			visible = false
			_at = Vector3.INF
		elif visible and _at.is_finite():
			_draw_ring(_at, _r, _seen)
		return
	transform = Transform3D.IDENTITY
	if _at.distance_squared_to(want.at) > AGAIN * AGAIN or _r != want.r:
		_at = want.at
		_r = want.r
		_heights.resize(STEPS)
		for i in STEPS:
			var p := _at + _way(i) * _r
			var hit := world.ray(p + Vector3(0, 2.2, 0), p - Vector3(0, 5.0, 0), Site.LAYER_WORLD)
			_heights[i] = hit.position.y if hit else _at.y
	visible = true
	_draw_ring(_at, _r, _seen)


static func _way(i: int) -> Vector3:
	return Vector3(cos(TAU * i / STEPS), 0, sin(TAU * i / STEPS))


func _draw_ring(at: Vector3, r: float, k: float) -> void:
	var m := mesh as ImmediateMesh
	m.clear_surfaces()
	m.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var high := HIGH * clampf(r / 8.0, 0.4, 1.0)
	var paint := Color(0.98, 0.80, 0.36, 0.9 * k)
	var wide := r * (0.9 + 0.1 * k)
	for i in STEPS:
		if i % (2 * DASH) >= DASH:
			continue
		var j := (i + 1) % STEPS
		var a := _way(i)
		var b := _way(j)
		var ya := Vector3(0, _heights[i] + OVER, 0)
		var yb := Vector3(0, _heights[j] + OVER, 0)
		var flat := Vector3(at.x, 0, at.z)
		# a line on the ground, and a low curtain that fades upwards: the grass hides the line alone
		for two: Array in [[flat + a * (wide - THICK) + ya, flat + a * (wide + THICK) + ya, flat + b * (wide - THICK) + yb, flat + b * (wide + THICK) + yb, 1.0],
				[flat + a * wide + ya, flat + a * wide + ya + Vector3(0, high, 0), flat + b * wide + yb, flat + b * wide + yb + Vector3(0, high, 0), 0.12]]:
			for v: int in [0, 1, 2, 2, 1, 3]:
				m.surface_set_color(Color(paint, paint.a * (two[4] if v & 1 else 1.0)))
				m.surface_add_vertex(two[v])
	m.surface_end()
