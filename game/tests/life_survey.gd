extends RefCounted
## Looks for the places of the small life (`game/life/places.json`) in the loaded world: tools/life_places.mjs asks it at each strongpoint.
## All places stand on what is really there: a ray finds the roof, the wire, the bench and the ground.

const REACH := 75.0                ## m round the middle
const WORLD_MASK := 1 | 2 | 16 | 32 | 128 | 256 | 512

var _world: World
var _land: GearLand
var _rng := RandomNumberGenerator.new()
var _taken: Array[Vector3] = []    ## [x, z, radius] of what stands already
var _roads: Array[Array] = []


func _init(world: World) -> void:
	_world = world
	_land = world.module(&"gear").land
	for r: Dictionary in world.module(&"territory").meta.roads:
		for i in range(0, r.pts.size() - 3, 2):
			_roads.append([Vector2(r.pts[i], r.pts[i + 1]) / 10.0, Vector2(r.pts[i + 2], r.pts[i + 3]) / 10.0, float(r.get("w", 3.0)) / 2.0 + 0.8])


## The rows of one place as JSON: {k, p, yaw, perch, to}.
func at(x: float, z: float, seed: int, own: bool) -> String:
	_rng.seed = seed
	_taken.clear()
	var c := Vector2(x, z)
	var out: Array[Dictionary] = []
	for row: Dictionary in [_wire(c), _roof(c), _field(c), _roof(c)]:
		if row:
			out.append(row)
	for i in 3 if own else 2:
		out.append_array(_wall(c, "gas", 0.4, Vector3(0.34, 1.0, 0.34), 0.0))
	out.append_array(_benches(c))
	out.append_array(_open(c, "well", 1.5, 1))
	out.append_array(_open(c, "swing", 2.2, 1))
	out.append_array(_open(c, "laundry", 3.2, 1))
	out.append_array(_animal(c, "cat"))
	out.append_array(_animal(c, "dog"))
	out.append_array(_chimneys(c))
	return JSON.stringify(out)


func _spot(c: Vector2, least: float, most: float) -> Vector2:
	return c + Vector2.from_angle(_rng.randf() * TAU) * lerpf(least, most, sqrt(_rng.randf()))


static func _row(k: String, p: Vector3, yaw := 0.0, more := {}) -> Dictionary:
	return {"k": k, "p": _list(p), "yaw": snappedf(yaw, 0.01)}.merged(more)


static func _list(p: Vector3) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]


func _hit(p: Vector2, from := 120.0) -> Dictionary:
	return _world.ray(Vector3(p.x, from, p.y), Vector3(p.x, -80, p.y), WORLD_MASK)


func _free(p: Vector2, r: float) -> bool:
	return not _taken.any(func(t: Vector3) -> bool: return Vector2(t.x, t.y).distance_to(p) < r + t.z)


func _take(p: Vector2, r: float) -> void:
	_taken.append(Vector3(p.x, p.y, r))


func _on_road(p: Vector2, pad: float) -> bool:
	return _roads.any(func(r: Array) -> bool: return Geometry2D.get_closest_point_to_segment(p, r[0], r[1]).distance_to(p) < r[2] + pad)


## Nothing stands in the box over `p`.
func _clear(p: Vector3, size: Vector3, yaw := 0.0) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	q.shape.size = size
	q.collision_mask = WORLD_MASK | 4
	q.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, size.y / 2.0 + 0.2, 0))
	return _world.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## The flat ground at `p` under the open sky, NAN = it is none.
func _floor(p: Vector2, r: float) -> float:
	var hit := _hit(p)
	var ground := _land.ground(p)
	if hit.is_empty() or absf(hit.position.y - ground) > 0.35 or hit.normal.y < 0.97 or not _land.inside(p) or _land.wet(p):
		return NAN
	for i in 6:
		var h := _hit(p + Vector2.from_angle(TAU * i / 6.0) * r)
		if h.is_empty() or absf(h.position.y - hit.position.y) > 0.05 + 0.09 * r:
			return NAN
	return hit.position.y


# ---------------------------------------------------------------- the crows

func _flock(points: Array[Vector3]) -> Dictionary:
	if points.size() < 3:
		return {}
	var mid := Vector3.ZERO
	var perch := []
	for p in points:
		mid += p / points.size()
		perch.append(_list(p) + [snappedf(_rng.randf() * TAU, 0.01)])
	return _row("crows", mid, 0.0, {"perch": perch})


## Along the wires between two posts.
func _wire(c: Vector2) -> Dictionary:
	var best: Array[Array] = []
	for l: TownThings.Layer in _world.module(&"territory").things.layers.values():
		if not l.rect.grow(REACH).has_point(c):
			continue
		for node in l.tile.find_children("*", "MeshInstance3D", true, false):
			if node.get_meta("layer", "") != "cable":
				continue
			for s in node.mesh.get_surface_count():
				var a: Array = node.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for i in range(0, index.size(), 3):
					var p: Vector3 = node.global_transform * v[index[i]]
					var q: Vector3 = node.global_transform * v[index[i + 1]]
					if p.distance_to(q) > 1.2 and Vector2(p.x, p.z).distance_to(c) < REACH:
						best.append([p, q])
	if best.is_empty():
		return {}
	var pick: Array = best[_rng.randi() % best.size()]
	var way: Vector3 = pick[0].direction_to(pick[1])
	var yaw := atan2(way.z, -way.x)
	var out: Array[Vector3] = []
	# the next pieces of the same wire go on from its end
	var from: Vector3 = pick[0]
	var t := 0.2
	for step in 12:
		while t < from.distance_to(pick[1]) and out.size() < 9:
			out.append(from + way * t)
			t += _rng.randf_range(0.28, 0.9)
		if out.size() >= 9:
			break
		t -= from.distance_to(pick[1])
		var end: Vector3 = pick[1]
		var next := best.filter(func(e: Array) -> bool: return e[0].distance_to(end) < 0.06 and e[0].direction_to(e[1]).dot(way) > 0.9 or e[1].distance_to(end) < 0.06 and e[1].direction_to(e[0]).dot(way) > 0.9)
		if next.is_empty():
			break
		pick = next[0] if next[0][0].distance_to(end) < 0.06 else [next[0][1], next[0][0]]
		from = pick[0]
		way = pick[0].direction_to(pick[1])
		t = maxf(t, 0.0)
	var row := _flock(out)
	if row:
		for p: Array in row.perch:      # across the wire, to one of its sides
			p[3] = snappedf(yaw + (0.0 if _rng.randf() < 0.6 else PI) + _rng.randf_range(-0.3, 0.3), 0.01)
		row.on = "wire"
	return row


## The tops of what stands at `p`, if it is a house: a flat list of the roof within 12 m.
func _tops(p: Vector2, step: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var x := -12.0
	while x <= 12.0:
		var z := -12.0
		while z <= 12.0:
			var q := p + Vector2(x, z)
			var hit := _hit(q)
			if hit and hit.position.y > _land.ground(q) + 2.2 and hit.collider is StaticBody3D and hit.collider.collision_layer & 1:
				out.append(hit.position)
			z += step
		x += step
	return out


## The highest line of a roof.
func _roof(c: Vector2) -> Dictionary:
	for i in 80:
		var p := _spot(c, 12.0, REACH)
		var hit := _hit(p)
		if hit.is_empty() or hit.position.y < _land.ground(p) + 2.4 or not _free(p, 12.0) or hit.collider.collision_layer & 1 == 0:
			continue
		var points := _tops(p, 0.5)
		if points.size() < 60:      # a tree, a pole
			continue
		points.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
		var top: float = points[points.size() / 40].y      # a chimney is higher than the ridge, but it has few points
		var ridge := points.filter(func(q: Vector3) -> bool: return q.y > top - 0.12 and q.y < top + 1.6)
		var out: Array[Vector3] = []
		for k in 60:
			var q: Vector3 = ridge[_rng.randi() % ridge.size()]
			if out.size() < 8 and not out.any(func(o: Vector3) -> bool: return o.distance_to(q) < 0.45) and (out.is_empty() or out[0].distance_to(q) < 7.0):
				out.append(q)
		_take(p, 8.0)
		var row := _flock(out)
		if row:
			row.on = "roof"
			return row
	return {}


## They feed on open ground.
func _field(c: Vector2) -> Dictionary:
	for i in 60:
		var p := _spot(c, 20.0, REACH)
		if _on_road(p, 1.0) or not _free(p, 5.0) or is_nan(_floor(p, 2.5)) or not _clear(Vector3(p.x, _floor(p, 2.5), p.y), Vector3(5, 1, 5)):
			continue
		var out: Array[Vector3] = []
		for k in 40:
			var q := p + Vector2.from_angle(_rng.randf() * TAU) * 2.6 * sqrt(_rng.randf())
			var at := Vector3(q.x, _hit(q).position.y, q.y)
			if out.size() < 7 and not out.any(func(o: Vector3) -> bool: return o.distance_to(at) < 0.6):
				out.append(at)
		_take(p, 4.0)
		var row := _flock(out)
		row.on = "ground"
		return row
	return {}


# ---------------------------------------------------------------- at the houses

## Walls round `c`: [a point of the wall 1 m over the ground, its normal]. A ray finds them from open ground.
func _walls(c: Vector2, n: int) -> Array[Array]:
	var out: Array[Array] = []
	for i in 700:
		if out.size() >= n:
			break
		var p := _spot(c, 6.0, REACH)
		var y := _floor(p, 0.4)
		if is_nan(y):
			continue
		var way := Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU)
		var from := Vector3(p.x, y + 1.0, p.y)
		var hit := _world.ray(from, from + way * 14.0, 1)
		if hit.is_empty() or absf(hit.normal.y) > 0.05:
			continue
		# a wall of a house: high and wide
		var side: Vector3 = hit.normal.cross(Vector3.UP)
		var whole := true
		for q: Vector3 in [Vector3(0, 1.4, 0), side * 1.0, side * -1.0, side * 1.0 + Vector3(0, 1.3, 0)]:
			var at: Vector3 = hit.position + q + hit.normal * 0.6
			var more := _world.ray(at, at - hit.normal * 1.0, 1)
			whole = whole and not more.is_empty() and absf((more.position - hit.position).dot(hit.normal)) < 0.12
		if whole:
			out.append([hit.position, hit.normal])
	return out


func _wall(c: Vector2, kind: String, off: float, size: Vector3, turn: float) -> Array[Dictionary]:
	for w in _walls(c, 40):
		var at: Vector3 = w[0] + w[1] * (off - 0.15)
		var p := Vector2(at.x, at.z)
		var y := _floor(p, 0.15)
		if is_nan(y) or not _free(p, 9.0) or _on_road(p, 0.3) or not _clear(Vector3(p.x, y, p.y), size) or _door_near(Vector3(p.x, y + 1, p.y)):
			continue
		_take(p, 1.0)
		return [_row(kind, Vector3(p.x, y, p.y), atan2(w[1].x, w[1].z) + turn)]
	return []


func _door_near(p: Vector3) -> bool:
	for i in 12:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0)
		var hit := _world.ray(p, p + way * 1.6, 2)
		if hit:
			return true
	return false


## A radio on a bench, else on a chopping block at a wall (the page draws it).
func _benches(c: Vector2) -> Array[Dictionary]:
	var things: TownThings = _world.module(&"territory").things
	var found: Array[Array] = []
	for l: TownThings.Layer in things.layers.values():
		for n in l.ids.size():
			if things.class_of(l, n).title == "bench" and not things._down(l, n):
				var b := things.boxes(l, n)
				var at := things._at(l, n)
				if b and Vector2(at.x, at.z).distance_to(c) < REACH:
					found.append([at.distance_to(Vector3(c.x, at.y, c.y)), at, b])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f in found:
		var at: Vector3 = f[1]
		for k in 16:
			var q := Vector2(at.x, at.z) + Vector2(_rng.randf_range(-0.7, 0.7), _rng.randf_range(-0.7, 0.7))
			var hit := _hit(q, at.y + 1.6)
			if hit and hit.normal.y > 0.95 and hit.position.y > at.y + 0.3 and hit.position.y < at.y + 0.6:
				var box: Transform3D = f[2][0][0]
				return [_row("radio", hit.position, box.basis.get_euler().y, {"on": "bench"})]
	var row := _wall(c, "radio", 0.5, Vector3(0.5, 0.8, 0.5), 0.0)
	if row:
		row[0].p[1] = snappedf(row[0].p[1] + 0.44, 0.01)
		row[0].on = "block"
	return row


func _open(c: Vector2, kind: String, r: float, n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in 400:
		if out.size() >= n:
			break
		var p := _spot(c, 8.0, REACH)
		if _on_road(p, r) or not _free(p, r + 2.0) or _land.built(p):
			continue
		# in a yard: a house is near
		var y := _floor(p, r)
		if is_nan(y) or not range(10).any(func(k: int) -> bool:
				var from := Vector3(p.x, y + 2.2, p.y)
				return not _world.ray(from, from + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 10.0) * 16.0, 1).is_empty()):
			continue
		var yaw := snappedf(_rng.randf() * PI, 0.01)
		if not _clear(Vector3(p.x, y, p.y), Vector3(r * 1.7, 2.4, r * 1.7), yaw) or _plant_near(p, r):
			continue
		_take(p, r)
		out.append(_row(kind, Vector3(p.x, y, p.y), yaw))
	return out


func _plant_near(p: Vector2, r: float) -> bool:
	var plants := _world.module(&"plants")
	for t: Vector3 in plants.trees_near(p.x, p.y, r + 2.0):
		if Vector2(t.x, t.z).distance_to(p) < r * 0.8 + 0.6:
			return true
	return false


## It sits before a wall and runs to where nobody before the wall sees it.
func _animal(c: Vector2, kind: String) -> Array[Dictionary]:
	for w in _walls(c, 40):
		var foot: Vector3 = w[0] + w[1] * 1.2
		var p := Vector2(foot.x, foot.z)
		var y := _floor(p, 0.4)
		if is_nan(y) or not _free(p, 4.0) or not _clear(Vector3(p.x, y, p.y), Vector3(0.6, 0.6, 0.6)):
			continue
		var watch: Vector3 = Vector3(p.x, y + 1.5, p.y) + w[1] * 5.0
		for i in 50:
			var side: Vector3 = w[1].cross(Vector3.UP) * (1.0 if i % 2 else -1.0)
			var mid := p + Vector2(side.x, side.z).rotated(_rng.randf_range(-0.5, 0.5)) * _rng.randf_range(4.0, 13.0)
			var end := mid + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(4.0, 11.0)
			if is_nan(_land.ground(end)) or _world.ray(watch, Vector3(end.x, _land.ground(end) + 0.4, end.y), 1).is_empty() or not _passable([p, mid, end]):
				continue
			_take(p, 2.0)
			var to := [_list(Vector3(mid.x, _hit(mid).position.y, mid.y)), _list(Vector3(end.x, _hit(end).position.y, end.y))]
			return [_row(kind, Vector3(p.x, y, p.y), atan2(-w[1].x, -w[1].z), {"to": to})]
	return []


static func _long(path: Array) -> float:
	var out := 0.0
	for i in path.size() - 1:
		out += path[i].distance_to(path[i + 1])
	return out


func _passable(path: Array) -> bool:
	if _long(path) < 8.0:
		return false
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		var n := ceili(a.distance_to(b) / 0.8)
		var last := Vector3.ZERO
		for k in n + 1:
			var q := a.lerp(b, float(k) / maxi(n, 1))
			var hit := _hit(q)
			if hit.is_empty() or absf(hit.position.y - _land.ground(q)) > 0.4:
				return false
			if k > 0 and (absf(hit.position.y - last.y) > 0.5 or _world.ray(last + Vector3(0, 0.25, 0), hit.position + Vector3(0, 0.25, 0), WORLD_MASK)):
				return false
			last = hit.position
	return true


## The chimneys: a small top over the ridge.
func _chimneys(c: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen: Array[Vector2] = []
	for i in 260:
		if out.size() >= 4 or seen.size() > 22:
			break
		var p := _spot(c, 5.0, 120.0)
		var hit := _hit(p)
		if hit.is_empty() or hit.position.y < _land.ground(p) + 2.4 or seen.any(func(q: Vector2) -> bool: return q.distance_to(p) < 12.0) or hit.collider.collision_layer & 1 == 0:
			continue
		seen.append(p)
		var tops := _tops(p, 0.3)
		if tops.size() < 150:
			continue
		tops.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
		var ridge: float = tops[tops.size() / 20].y
		if tops[0].y < ridge + 0.3 or tops[0].y > ridge + 3.0:
			continue
		var mid := Vector3.ZERO
		var n := 0
		for t in tops.slice(0, 40):
			if t.y > tops[0].y - 0.12 and t.distance_to(tops[0]) < 1.0:
				mid += t
				n += 1
		out.append(_row("smoke", mid / n))
	return out


# ---------------------------------------------------------------- a table for a letter

## [x, floor, z] in a house near `c` where the table of a note can be, [] = none.
func room(x: float, z: float, seed: int, own: bool) -> String:
	_rng.seed = seed
	if own:      # a flat of house 16: behind one of its doors
		var doors := _world.site.doors.filter(func(d: Site.Door) -> bool: return d.kind == "apt_door" and d.index < 200)
		for i in 40:
			var d: Site.Door = doors[_rng.randi() % doors.size()]
			var mid: Vector3 = d.closed * d.box.get_center()
			var n: Vector3 = d.closed.basis.z if d.box.size.x > d.box.size.z else d.closed.basis.x
			for side: float in [1.0, -1.0]:
				var p := mid + n * 3.0 * side
				var hit := _world.ray(p, p - Vector3(0, 2, 0), 1)
				if hit and hit.position.y < mid.y - 0.7 and _world.module(&"map").places.indoors(p):
					return JSON.stringify(_list(hit.position))
		return "[]"
	var near := _land._houses.filter(func(h: Dictionary) -> bool: return h.box.get_center().distance_to(Vector2(x, z)) < 110.0 and h.box.size.length() > 8.0)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.box.position.x < b.box.position.x)
	for i in 30:
		if near.is_empty():
			break
		var h: Dictionary = near[_rng.randi() % near.size()]
		var c: Vector2 = h.box.get_center()
		if Geometry2D.is_point_in_polygon(c, h.ring):
			return JSON.stringify([snappedf(c.x, 0.1), snappedf(_land.ground(c) + 0.5, 0.1), snappedf(c.y, 0.1)])
	return "[]"


## The top of a table, a chest or a sill within 6 m: flat, 0.4 to 1.0 m over the floor, and free.
func table(x: float, y: float, z: float, seed: int) -> String:
	_rng.seed = seed
	for i in 900:
		var p := Vector2(x, z) + Vector2.from_angle(_rng.randf() * TAU) * 6.0 * sqrt(_rng.randf())
		var hit := _world.ray(Vector3(p.x, y + 1.7, p.y), Vector3(p.x, y - 1.2, p.y), 1 | 128)
		if hit.is_empty() or hit.normal.y < 0.99:
			continue
		var at: Vector3 = hit.position
		var inside: bool = _world.module(&"map").indoors(at + Vector3(0, 0.3, 0))
		if not inside:
			continue
		var floor_ := INF
		var even := true
		for k in 8:
			var q := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0) * 0.14
			var h := _world.ray(q + Vector3(0, 0.3, 0), q - Vector3(0, 1.4, 0), 1 | 128)
			even = even and h and absf(h.position.y - at.y) < 0.01
			var f := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0) * 1.0
			var g := _world.ray(f + Vector3(0, 0.3, 0), f - Vector3(0, 1.4, 0), 1)
			if g:
				floor_ = minf(floor_, g.position.y)
		if even and at.y - floor_ > 0.4 and at.y - floor_ < 1.0 and _world.ray(at + Vector3(0, 0.02, 0), at + Vector3(0, 0.35, 0), 1 | 128).is_empty():
			return JSON.stringify(_list(at))
	return "[]"
