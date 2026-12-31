class_name SpecialistPiece
extends RefCounted
## One rigid part of an optional look. The worker has closed the skin at
## the joint and selected the contact points. Copies share the same mesh.

var mesh: ArrayMesh
var centre: Vector3
var points: PackedVector3Array
var inertia: float
var radius: float
var vertices: PackedVector3Array


func _init(pack: Pack, entry: Dictionary, material: ShaderMaterial) -> void:
	centre = Vector3(entry.centre[0], entry.centre[1], entry.centre[2])
	points = pack.vec3(entry.support)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	vertices = pack.vec3(entry.pos)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = pack.vec3(entry.nor)
	arrays[Mesh.ARRAY_TANGENT] = pack.floats(entry.tan)
	arrays[Mesh.ARRAY_TEX_UV] = pack.vec2(entry.uv)
	arrays[Mesh.ARRAY_INDEX] = pack.ints(entry.idx)
	# The same vertex format and shader as the existing loose parts.
	var empty := PackedFloat32Array()
	empty.resize(4 * arrays[Mesh.ARRAY_VERTEX].size())
	arrays[Mesh.ARRAY_CUSTOM0] = empty
	arrays[Mesh.ARRAY_CUSTOM1] = empty
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, ZombieRig.FLAGS)
	mesh.surface_set_material(0, material)
	# Mean of the three moments per unit mass of the bounding box.
	radius = mesh.get_aabb().size.length() * 0.5
	inertia = maxf(radius * radius / 4.5, 0.001)


## Carry the pose at separation into the first frame of flight.
func pose(body: ZombieBody, cut: int) -> Transform3D:
	var mix_ := body.mix()
	var bone: String = ZombieRig.CUTS[cut]
	var offset := centre - body.rig.rest[ZombieRig.LARGE[bone]]
	var at := body._local(bone, mix_, offset)
	var axes := Basis(body._local(bone, mix_, offset + Vector3.RIGHT) - at,
		body._local(bone, mix_, offset + Vector3.UP) - at, body._local(bone, mix_, offset + Vector3.BACK) - at)
	return body.transform() * Transform3D(axes.orthonormalized(), at)


## Use the lowest point on the moving hull. A long saw or boot tips over
## instead of balancing on its end. Friction at contact slows the spin.
func move(g: ZombieHorde.Gib, delta: float) -> bool:
	var steps := clampi(ceili(delta * 100.0), 1, 12)
	var dt := minf(delta / steps, 0.012)
	var stain := false
	var up := g.surface.normal
	for i in steps:
		g.velocity.y -= 9.81 * dt
		g.at.origin += g.velocity * dt
		var spin := g.turn.length()
		if spin > 0.001:
			g.at.basis = Basis(g.turn / spin, spin * dt) * g.at.basis
		var gap := g.surface.distance_to(g.at.origin)
		if gap > radius:
			continue
		var down := g.at.basis.transposed() * -up
		var end := points[0]
		for point in points:
			if down.dot(point) > down.dot(end):
				end = point
		var depth := down.dot(end) - gap
		if depth < 0.0:
			continue
		g.at.origin += up * depth
		var r := g.at.basis * end
		var speed := up.dot(g.velocity + g.turn.cross(r))
		if speed >= 0.0:
			continue
		stain = stain or speed < -1.5
		var bounce := 0.24 if speed < -0.75 else 0.0
		var impulse := -(1.0 + bounce) * speed / (1.0 + r.cross(up).length_squared() / inertia)
		g.velocity += up * impulse
		g.turn += r.cross(up) * (impulse / inertia)
		var slide := (g.velocity + g.turn.cross(r)).slide(up)
		var brake := -slide / (1.0 + r.cross(slide.normalized()).length_squared() / inertia)
		brake = brake.limit_length(0.7 * impulse)
		g.velocity += brake
		g.turn = (g.turn + r.cross(brake) / inertia) * exp(-4.2 * dt)
		var energy := g.velocity.length_squared() + inertia * g.turn.length_squared()
		g.quiet = g.quiet + dt if energy < 0.15 else 0.0
		if g.quiet > 0.17:
			# One exact pass places a horn, hand or boot on the floor.
			var height := 0.0
			for point in vertices:
				height = maxf(height, down.dot(point))
			g.at.origin += up * (height - down.dot(end))
			g.still = true
			break
	return stain
