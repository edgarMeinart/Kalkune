extends SceneTree
## Run from tools/specialist_physics.mjs. Use each frame interval six times
## per piece, first on level ground and then on different inclined planes.

const DELTAS := [0.0069, 0.0083, 0.01667, 0.025, 0.0333, 0.04, 0.08, 0.107]

var gib: GDScript
var rng := RandomNumberGenerator.new()
var gap := 0.0
var count := 0
var slowest := 0.0
var rays := 0
var heads := 0


func _initialize() -> void:
	await process_frame
	# Load these after the game autoloads, as tests/run.gd does.
	gib = load("res://zombies/horde.gd").Gib
	var rig_script: GDScript = load("res://zombies/rig.gd")
	var body_script: GDScript = load("res://zombies/body.gd")
	var roles: Dictionary = load("res://zombies/specialists.gd").ROLES
	var skulls: Dictionary = load("res://zombies/specialists.gd").SKULLS
	var dir := OS.get_cmdline_user_args()[0]
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("raw/zombies_meta.json")))
	var parts := {}
	for look: Dictionary in meta.looks:
		var id: String = look.id
		if not roles.has(id):
			continue
		var pack := Pack.open(FileAccess.get_file_as_bytes(dir.path_join("rig/zombies_%s.glb" % id)))
		var rig: Object = rig_script.new()
		await rig.build(self, pack, meta.clips[id], null)
		var body: Object = body_script.new(roles[id].family, look, rig)
		if not _edges(body, skulls[id], int(rig.poses.size() / rig_script.STEP)):
			quit(1)
			return
		parts[id] = rig.pieces
	if heads * 2 < rays or rays == 0:
		printerr("Too few hits at the edges of the heads")
		quit(1)
		return
	print(rays, " edge shots passed, ", heads, " head hits")
	for incline in [false, true]:
		rng.seed = 20261230
		slowest = 0.0
		for id: String in roles:
			for piece: Object in parts[id]:
				for i in 48:
					if not _throw(piece, DELTAS[i % DELTAS.size()], incline):
						printerr("No stable contact for ", id, " piece ", parts[id].find(piece), " throw ", i)
						quit(1)
						return
		print("Slope " if incline else "Flat ", "slowest landing ", snappedf(slowest, 0.001), " s, max error ", gap * 1000.0, " mm")
	print("PASS ", count, " drops")
	quit()


## Graze both ends of the fitted capsule, 2 mm inside its outer edge.
## Compare the fast test with a ray that has to consider all parts.
func _edges(body: Object, face: Array, rows: int) -> bool:
	var to: Transform3D = body.transform()
	var spans: Dictionary = body._spans
	for row in rows:
		var m := PackedFloat32Array([row, row, 0, 0, 0, 0, 0, 0])
		var seen := {"to": to, "mix": m, "lost": 0}
		for i in 2:
			var p: Vector3 = body._local("head", m, face[i])
			var radial := Vector3(p.x, 0.0, p.z).normalized()
			if radial.is_zero_approx():
				radial = Vector3.FORWARD
			var aim := to * (p + radial * (float(face[2]) - 0.002))
			var way := to.basis * radial.cross(Vector3.UP)
			var from := aim - way * 3.0
			body._spans = {row: INF}
			var expected: Dictionary = body.raycast(from, way, 6.0, seen)
			body._spans = spans
			if body.raycast(from, way, 6.0, seen) != expected:
				printerr("Ray rejected at ", body.look.id, " row ", row, " end ", i)
				return false
			heads += int(expected.get("part") == "head")
			rays += 1
	return true


func _throw(piece: Object, dt: float, incline: bool) -> bool:
	count += 1
	var g: Object = gib.new()
	if incline:
		g.surface = Plane(Vector3(rng.randf_range(-0.21, 0.21), 1, rng.randf_range(-0.21, 0.21)).normalized(), 0.0)
	g.at = Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)), Vector3(0, 1.9, 0))
	g.velocity = Vector3(rng.randf_range(-2.5, 2.5), rng.randf_range(1.0, 3.8), rng.randf_range(-2.5, 2.5))
	g.turn = Vector3(rng.randf_range(-10, 10), rng.randf_range(-10, 10), rng.randf_range(-10, 10))
	var bounced := false
	for i in int(20.0 / dt):
		bounced = piece.move(g, dt) or bounced
		if g.still:
			slowest = maxf(slowest, (i + 1) * dt)
			break
	if not (g.still and bounced and g.at.is_finite()):
		return false
	var lowest := INF
	for v in piece.vertices:
		lowest = minf(lowest, g.surface.distance_to(g.at * v))
	gap = maxf(gap, absf(lowest))
	return gap < 0.0001
