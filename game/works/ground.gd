class_name WorksGround
extends RefCounted
## Can a piece of a wall stand there? `check` gives &"" or the reason (a text `works.<reason>`), in the order in which a player can do something
## about it. The server checks sector, zone, room, limit, money and distance again (README of kalkune-16-server, "Sandbag walls"); the page
## alone knows slope, water, roofs, doors and the things of the map.

const REACH := 5.9                ## m from the feet; the server permits 6
const FLOOR := 1.9                ## m up or down; the server permits 2
const STEP := 0.35                ## m between two places of the ground 0.25 m apart
const SIDE := 0.145               ## m across the sacks, 0.5 m: 15 degrees and a small bump
const DEEP := 0.1                 ## m of water
const ROOF := 2.5
const DOOR := 1.2                 ## m free in front of a door
const GATE := 3.0                 ## … and of a garage
const SPAWN := 3.5
const SHOP := 3.0
const BREACH := 6.0
const PERSON := 0.5               ## m from the middle line to the middle of a person
const BESIDE := 0.05              ## m of free space round the sacks
const OVER := 0.36                ## m: what is lower is ground (STEP)
const JOINT := 0.2                ## as in shape.rs of the server: two pieces that join share this much of their lines …
const APART := 0.3                ## … and lines nearer than this lie in each other
const OFF := 0.8                  ## m: a ground farther from the place is another floor
const BUMP := 0.25                ## m: what is higher over the land is a thing (a stump, a bench) and no ground
const SOLID := Site.LAYER_WORLD | Site.LAYER_DOORS | TownTile.LAYER_THINGS | 16 | 32 | 256 | 512      ## 16 vehicles, 32 debris, 256 and 512 trunks
const DOORS_FOR := 2.0            ## s that the list of the doors near is good
const DOORS_IN := 12.0
## The places of the yard where players come (`YARD` of the server): x0, z0, x1, z1, one each 3 m; none within 12.5 m of the strongpoint of Home.
const YARD: Array[Rect2] = [Rect2(-10, -18, 84, 0), Rect2(-10, -15, 75, 0), Rect2(-10, -12, 54, 0), Rect2(-10, -9, 84, 2), Rect2(-10, 16, 84, 8), Rect2(-14, -6, 7, 21), Rect2(71, -6, 7, 21)]
const YARD_STEP := 3.0
const HOME_FREE := 12.5

var _world: World
var _works: Node3D
var _doors: Array[Array] = []     ## [a, b (x, z), y, m that stay free]
var _boxes: Array = []            ## the garages near
var _doors_at := Vector3.INF
var _doors_until := 0


func _init(world: World, works: Node3D) -> void:
	_world = world
	_works = works


## The ground under a place: [its height, NAN = nothing there; something stands on it].
static func land(world: World, at: Vector3) -> Array:
	var from := at + Vector3.UP * OFF
	var to := at + Vector3.DOWN * OFF
	var territory := world.module(&"territory")
	var y: float = territory.ground(at.x, at.z) if territory else NAN
	for i in 4:
		var hit := world.ray(from, to, Site.LAYER_WORLD)
		if hit.is_empty():
			break
		if not hit.collider.has_meta("work"):
			var thing: bool = hit.position.y > y + BUMP and y > to.y      # false with a NAN
			return [y if thing else hit.position.y, thing]
		from = hit.position + Vector3.DOWN * 0.01
		if from.y <= to.y:
			break
	return [NAN, false]


## The middle lines of a piece in the world (x, z).
static func lines(kind: Dictionary, pose: Transform3D) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for l: Array in kind.legs:
		var a := pose * Vector3(l[0], 0, l[1])
		var b := pose * Vector3(l[2], 0, l[3])
		out.append(PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z)]))
	return out


static func between(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if a[0].is_equal_approx(a[1]):
		return Geometry2D.get_closest_point_to_segment(a[0], b[0], b[1]).distance_to(a[0])
	var two := Geometry2D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
	return two[0].distance_to(two[1])


## The two pieces lie in each other; a joint of a row does not count. The same rule as `overlaps` of the server.
static func overlap(a: Array[PackedVector2Array], b: Array[PackedVector2Array]) -> bool:
	for m in a:
		for n in b:
			if between(_short(m), _short(n)) < APART:
				return true
	return false


static func _short(l: PackedVector2Array) -> PackedVector2Array:
	var by := (l[1] - l[0]).normalized() * JOINT
	return PackedVector2Array([l[0] + by, l[1] - by])


## A line lies on the floor of a nest at `at`.
static func _inside(kind: Dictionary, at: Vector3, list: Array[PackedVector2Array]) -> bool:
	return WorksLayout.is_round(kind) and _near(list, Vector2(at.x, at.z)) < -float(kind.legs[0][0]) + 0.05


static func _near(list: Array[PackedVector2Array], at: Vector2) -> float:
	var least := INF
	for l in list:
		least = minf(least, Geometry2D.get_closest_point_to_segment(at, l[0], l[1]).distance_to(at))
	return least


## `feet` = the player who wants to build, `money` = what he has.
func check(k: int, pose: Transform3D, feet: Vector3, money: int) -> StringName:
	var kind: Dictionary = _works.walls.kinds[k]
	var at := pose.origin
	if is_nan(at.y) or Vector2(at.x - feet.x, at.z - feet.z).length() > REACH or absf(at.y - feet.y) > FLOOR:
		return &"far"
	var own := lines(kind, pose)
	if not _ours(at):
		return &"sector"
	_look_round(at)
	var why := _soil(kind, pose)
	if why:
		return why
	if _shut(own, at):
		return &"door"
	why = zone(own, at)
	if why:
		return why
	if _taken(kind, pose, own):
		return &"room"
	why = limit(at)
	if why:
		return why
	return &"money" if money < _works.price_of(kind, _works.part_at(at)) else &""


## The people of the town have the sector, or they take it back and its holes are shut (stage 3).
func _ours(at: Vector3) -> bool:
	var sectors := _world.module(&"sectors")
	var s: Variant = sectors.row(sectors.sector_at(at)) if sectors else null
	return s == null or s.ours() or int(s.stage.get("n", 0)) >= 3


static var _yard := PackedVector2Array()
## Each place of the yard where players come, as the server has them: the grid of `YARD`.
static func spawns() -> PackedVector2Array:
	if _yard.is_empty():
		for r in YARD:
			for i in floori(r.size.x / YARD_STEP + 0.001) + 1:
				for k in floori(r.size.y / YARD_STEP + 0.001) + 1:
					_yard.append(r.position + Vector2(i, k) * YARD_STEP)
	return _yard


## Slope, water, a roof, a thing under the sacks.
func _soil(kind: Dictionary, pose: Transform3D) -> StringName:
	var half := WorksLayout.half_of(kind)
	var n := roundi(2.0 * half / WorksLayout.REACH)
	var before := NAN
	var first := NAN
	var thing := false
	var map := _world.module(&"map")
	for i in n + 1:
		var line := pose * WorksLayout.on_line(kind, lerpf(-half, half, float(i) / n))
		var p := line.origin
		var here := land(_world, p)
		var y: float = here[0]
		thing = thing or here[1]
		p.y = y
		if not is_nan(y) and _water(p) > DEEP:
			return &"water"
		if is_nan(y) or not is_nan(before) and absf(y - before) > STEP:
			return &"steep"
		var front: float = land(_world, p - line.basis.z * 0.25)[0]
		var back: float = land(_world, p + line.basis.z * 0.25)[0]
		if is_nan(front) or is_nan(back) or absf(front - back) > SIDE:
			return &"steep"
		var over := _world.ray(p + Vector3.UP * 0.4, p + Vector3.UP * ROOF, Site.LAYER_WORLD)
		if over and not over.collider.has_meta("work"):
			return &"roof"
		if i % 4 == 0 and (_in_garage(p) or map and map.places and map.indoors(p + Vector3.UP)):
			return &"roof"
		if i == 0:
			first = y
		before = y
	if absf(before - first) > WorksLayout.STEEP * 2.0 * half:
		return &"steep"
	return &"room" if thing else &""


func _in_garage(p: Vector3) -> bool:
	var garages := _world.module(&"garages")
	return garages != null and _boxes.any(func(b: Variant) -> bool: return garages.holds(b, p + Vector3.UP * 0.5))


func _water(at: Vector3) -> float:
	var out := 0.0
	for title: StringName in [&"plants", &"territory"]:
		var module := _world.module(title)
		if module:
			out = maxf(out, module.water_depth(at))
	return out


# ---------------------------------------------------------------- doors

## The doors and the garages near, for some time.
func _look_round(at: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if now > _doors_until or _doors_at.distance_to(at) > 4.0:
		_doors_until = now + int(DOORS_FOR * 1000.0)
		_doors_at = at
		_boxes.clear()
		_doors = _find_doors(at)


func _shut(own: Array[PackedVector2Array], at: Vector3) -> bool:
	for d in _doors:
		if absf(d[2] - at.y) > ROOF:
			continue
		for l in own:
			if between(l, PackedVector2Array([d[0], d[1]])) < d[3] + WorksLayout.THICK / 2.0:
				return true
	return false


## The doors near that lead outside, as they are when they are shut.
func _find_doors(at: Vector3) -> Array[Array]:
	var out: Array[Array] = []
	if _world.site:
		for d in _world.site.doors:
			if d.closed.origin.distance_squared_to(at) < DOORS_IN * DOORS_IN and not _world.site.gates.has(d.index):
				_add_door(out, d.closed, d.box)
	var garages := _world.module(&"garages")
	if garages:
		for b: Variant in garages.boxes:
			if b.corner.distance_to(Vector2(at.x, at.z)) < DOORS_IN:
				_boxes.append(b)
				out.append([b.corner, b.corner + b.along, b.heights.x, GATE])
	var territory := _world.module(&"territory")
	if territory == null:
		return out
	for d: Variant in territory.houses.doors.values():
		if d.outside and d.hinge.distance_squared_to(at) < DOORS_IN * DOORS_IN:
			_add_door(out, Transform3D(Basis(Vector3.UP, d.yaw), d.hinge), AABB(Vector3(0, 0, 0), d.size))
	for layer: Variant in territory.things.layers.values():
		if not layer.rect.grow(DOORS_IN).has_point(Vector2(at.x, at.z)):
			continue
		for list: Array in layer.doors.values():
			for leaf: Variant in list:
				if leaf.hinge.distance_squared_to(at) < DOORS_IN * DOORS_IN:
					_add_door(out, Transform3D(Basis(Vector3.UP, leaf.yaw), leaf.hinge), leaf.box)
	return out


func _add_door(out: Array[Array], shut: Transform3D, box: AABB) -> void:
	var middle := shut * box.get_center()
	var wide := box.size.x >= box.size.z
	var along := shut.basis * (Vector3(box.size.x, 0, 0) if wide else Vector3(0, 0, box.size.z)) / 2.0
	var front := (shut.basis * (Vector3.BACK if wide else Vector3.RIGHT)).normalized() * 0.8
	var map := _world.module(&"map")
	if map and map.places and map.indoors(middle + front) and map.indoors(middle - front):      # a door between two rooms
		return
	out.append([Vector2(middle.x - along.x, middle.z - along.z), Vector2(middle.x + along.x, middle.z + along.z), middle.y - box.size.y / 2.0, DOOR])


# ---------------------------------------------------------------- what the server refuses too

## Ground that stays free. The posts of the defenders are only on the server.
func zone(own: Array[PackedVector2Array], at: Vector3) -> StringName:
	var sectors := _world.module(&"sectors")
	var home: Variant = null
	if sectors:
		home = sectors.row("home")
		var s: Variant = sectors.row(sectors.sector_at(at))
		if s:
			for p: Array in s.breach:
				if _near(own, Vector2(p[0], p[2])) < BREACH:
					return &"soft"
	for r in YARD:
		if not r.grow(6.0).has_point(Vector2(at.x, at.z)):
			continue
		var x := r.position.x + maxf(0.0, floorf((at.x - 6.0 - r.position.x) / YARD_STEP)) * YARD_STEP
		while x <= minf(r.end.x, at.x + 6.0):
			var z := r.position.y + maxf(0.0, floorf((at.z - 6.0 - r.position.y) / YARD_STEP)) * YARD_STEP
			while z <= minf(r.end.y, at.z + 6.0):
				var p := Vector2(x, z)
				if (home == null or p.distance_to(home.at()) >= HOME_FREE) and _near(own, p) < SPAWN:
					return &"spawn"
				z += YARD_STEP
			x += YARD_STEP
	var people := _world.module(&"people")
	if people and people.get("shops"):
		for s: Variant in people.shops.list:
			if _near(own, Vector2(s.at.origin.x, s.at.origin.z)) < SHOP:
				return &"keep"
	return &""


## The reason of `zone` of the server, where this page found none: a place beside a hole, or a post.
func zone_of_server(at: Vector3) -> StringName:
	var sectors := _world.module(&"sectors")
	var s: Variant = sectors.row(sectors.sector_at(at)) if sectors else null
	if s and s.breach.any(func(p: Array) -> bool: return Vector2(p[0] - at.x, p[2] - at.z).length() < 2.0 * BREACH):
		return &"soft"
	return &"keep"


func _taken(kind: Dictionary, pose: Transform3D, own: Array[PackedVector2Array]) -> bool:
	var at := pose.origin
	var skip: Array[RID] = []
	for p: Variant in _works.near(at, 3.0):
		if p.body:
			skip.append(p.body.get_rid())
		if (p.health <= 0.0 and p.sacks > 0) or absf(p.place.y - at.y) >= 2.0:
			continue
		var there := lines(_works.kind_of(p), p.pose())
		if overlap(own, there) or _inside(kind, at, there) or _inside(_works.kind_of(p), p.place, own):
			return true
	var people: Array[Vector3] = [_world.player.global_position]
	for title: StringName in [&"players", &"zombies", &"folk"]:
		var module := _world.module(title)
		if module:
			for one: Variant in (module.list if title == &"players" else module.all).values():
				people.append(one.position)
	for p in people:
		if absf(p.y - at.y) < 2.0 and minf(_near(own, Vector2(p.x, p.z)), _at_gun(kind, pose, p)) < PERSON:
			return true
	var plants := _world.module(&"plants")
	if plants and plants.get("trees"):
		for t: Variant in plants.trees.near(at.x, at.z, 2.5):
			if _near(own, Vector2(t.at.x, t.at.z)) < t.r + WorksLayout.THICK / 2.0 + BESIDE:
				return true
	var space := _world.get_world_3d().direct_space_state
	for i in own.size():
		var l := own[i]
		var high: float = kind.tops[i] if WorksLayout.is_round(kind) else kind.height
		var a := Vector3(l[0].x, 0, l[0].y)
		var b := Vector3(l[1].x, 0, l[1].y)
		for end: int in 2:
			var p := b if end else a
			var y: float = land(_world, Vector3(p.x, at.y, p.z))[0]
			if end:
				b.y = y
			else:
				a.y = y
		var box := BoxShape3D.new()
		box.size = Vector3(a.distance_to(b) + 2.0 * BESIDE, high - OVER, WorksLayout.THICK + 2.0 * BESIDE)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = box
		var way := (b - a).normalized()
		var back := way.cross(Vector3.UP).normalized()
		query.transform = Transform3D(Basis(way, back.cross(way), back), (a + b) / 2.0 + Vector3.UP * (OVER + (high - OVER) / 2.0))
		query.collision_mask = SOLID
		query.exclude = skip
		if space.intersect_shape(query, 1):
			return true
	return false


## From a person to the mount of the gun, INF = the piece has none.
static func _at_gun(kind: Dictionary, pose: Transform3D, p: Vector3) -> float:
	if not kind.has("gun"):
		return INF
	var g := pose * Vector3(kind.gun.pivot[0], 0, kind.gun.pivot[2])
	return Vector2(g.x - p.x, g.z - p.z).length()


func limit(at: Vector3) -> StringName:
	var sectors := _world.module(&"sectors")
	var here: String = sectors.sector_at(at) if sectors else ""
	var mine := 0
	var there := 0
	for p: Variant in _works.pieces.values():
		if p.health <= 0.0 and p.sacks > 0:      # a heap
			continue
		mine += int(p.own == 1)
		there += int(p.own != 2 and here != "" and sectors.sector_at(p.place) == here)
	return &"limit" if mine >= OWN_MAX else &"crowd" if there >= SECTOR_MAX else &""

const OWN_MAX := 12
const SECTOR_MAX := 40
