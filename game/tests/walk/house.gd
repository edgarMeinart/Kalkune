extends RefCounted
## The bot at one house: its walls keep him out, a way leads from the road to its door, he opens it and goes through the rooms of
## the entrance storey, the switch turns the light, a hole in the wall comes and goes.

const Bot := preload("res://tests/walk/world.gd")
const Way := preload("res://tests/walk/way.gd")
const Legs := preload("res://tests/walk/legs.gd")
const RUNS: Array[float] = [-0.3, 0.05, 0.35]      ## the places of a side where he runs against it, parts of its length
const CORE := 0.7             ## m: a porch and the eaves are not the house
const NEAR_ROAD := 100.0      ## m
const WING := 6.0             ## m: a wing or a porch goes so far out of the rectangle of the house at most
const EASY := 1.35            ## m from the eye to a switch: at the end of the reach a step to the side is too far

var ways := 0                 ## houses with a way from the road …
var walked := 0               ## … and those whose way he walked to the end

var _bot: Bot
var _houses: TownHouses
var _legs: Legs
var _fault: Callable          ## (kind, text, house, place or null)
var _done: Callable
var _lamp := ""
var _house: TownHouses.House
var _doors: Array[TownHouses.Door]
var _core: Array[PackedVector2Array]      ## the ground plan without its rim
var _shut_out := false                    ## a gate on the way did not open


func _init(bot: Bot, fault: Callable, done: Callable) -> void:
	_bot = bot
	_houses = bot.houses
	_legs = bot.legs
	_fault = fault
	_done = done


func _tell(kind: String, text: String, at: Variant = null) -> void:
	_fault.call(kind, text, _house.id, at)


## The house `id` with its interiors round (x, z), false = it did not load.
func _load(id: int, x: float, z: float, inside: bool) -> bool:
	if not await _bot.settle(x, z) or not _houses.houses.has(id):
		_fault.call("house", "дом не загрузился", id, null)
		return false
	_house = _houses.houses[id]
	_doors.assign(_houses.doors.values().filter(func(d: TownHouses.Door) -> bool: return d.house == _house))
	return not inside or await _interiors()


func _interiors() -> bool:
	var end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < end:
		var eye := _bot.player.camera.global_position
		if _house.interiors.all(func(c: TownHouses.Interior) -> bool: return c.ready or TownHouses._far(c.box, eye) > TownHouses.LOAD_R - 1.0):
			await _legs.frames(3)
			return true
		if _house.interiors.any(func(c: TownHouses.Interior) -> bool: return c.fails > 0):
			break
		await _bot.tree.process_frame
	_tell("door", "интерьер не загрузился")
	return false


# ---------------------------------------------------------------- places

## A point of the local frame of the house (along, across) in the world.
func _world(u: float, v: float) -> Vector3:
	var r := _house.rect
	return Vector3(r[0] + u * cos(r[2]) + v * sin(r[2]), _house.y0, r[1] - u * sin(r[2]) + v * cos(r[2]))


## The room whose floor is under the feet, not nearer than `pad` to its walls.
func _room(feet: Vector3, pad := 0.1) -> TownHouses.Room:
	var p := _house.local(feet.x, feet.z)
	for r in _house.rooms:
		if r.has_rect and feet.y > r.y - 0.4 and feet.y < r.y + r.height - 0.5 and r.rect.grow(-pad).has_point(p):
			return r
	return null


func _in(r: TownHouses.Room) -> Callable:
	return func(feet: Vector3) -> bool: return _room(feet) == r


## The middle of the doorway, `off` m before it on the side `way`.
static func _before(d: TownHouses.Door, off := 0.0) -> Vector3:
	var turn := Basis(Vector3.UP, d.yaw)
	return d.hinge + turn.x * d.size.x / 2.0 + turn.z * off


## +1 or −1: the side of the street door where no room is.
func _outside(d: TownHouses.Door) -> float:
	for off: float in [0.6, 1.0]:
		var front := _room(_before(d, off), 0.0) != null
		var back := _room(_before(d, -off), 0.0) != null
		if front != back:
			return -1.0 if front else 1.0
	var middle := _world(0, 0)
	return 1.0 if _before(d, 1.0).distance_to(middle) > _before(d, -1.0).distance_to(middle) else -1.0


func _street_doors() -> Array[TownHouses.Door]:
	return _doors.filter(func(d: TownHouses.Door) -> bool: return d.outside and d.style != "gate")


# ---------------------------------------------------------------- from the road to a door

## {way, points, near, left, low, door} from where he stands to the nearest street door. `no_leaves` = as if no gate had a leaf.
func _to_door(doors: Array[TownHouses.Door], no_leaves := false) -> Dictionary:
	var goals: Array[Vector3] = []
	var of: Array[TownHouses.Door] = []
	for d in doors:
		for off: float in [1.3, 0.85, 0.6]:      # a fence can stand 1.3 m before the door: then the porch itself
			goals.append(_before(d, off * _outside(d)))
			of.append(d)
	var way := _bot.finder(0.3, true, no_leaves)
	var from := _bot.player.position
	var out := way.search(from, goals, 0.3, maxf(75.0, Way._left(from, goals) * 1.3 + 25.0))
	out.way = way
	_bottomless(way)
	var least := INF
	for k in goals.size():
		if Legs.flat(goals[k], out.near) < least:
			least = Legs.flat(goals[k], out.near)
			out.door = of[k]
	return out


## Holes in the ground that the search met.
func _bottomless(way: Way) -> void:
	for at in way.bottomless:
		if _bot.land.tiles.has(_bot.land.key_at(at.x, at.z)):
			_fault.call("ground", "нет земли под ногами в [%.1f, %.1f]" % [at.x, at.z], null, at)


func _no_way(found: Dictionary, to: String, doors: Array[TownHouses.Door]) -> String:
	if found.low > 0.0:
		return "к двери можно подойти, но порог на %.2f м выше земли: шаг игрока %.2f м" % [found.low, Way.STEP]
	var text := "от дороги нет прохода %s: дальше [%.1f, %.1f] не пройти, до двери %.1f м" % [to, found.near.x, found.near.z, found.left]
	# is it only the leaf of a gate that stands open?
	var free := _to_door(doors, true)
	if not free.points.is_empty():
		for leaf in _bot.leaves(found.near, 6.0):
			if _bot.land.things.is_open(leaf):
				return text + "; мешает открытая створка калитки у [%.1f, %.1f]" % [leaf.hinge.x, leaf.hinge.z]
	return text


## A closed gate on the next steps of the way: a person opens it, and then the way can be another one.
func _open_gate(points: PackedVector3Array, at: int) -> bool:
	var feet := _bot.player.position
	for leaf in _bot.leaves(feet, 6.0):
		if _bot.land.things.is_open(leaf):
			continue
		var back := leaf.pose().affine_inverse()
		for k in range(at, mini(points.size() - 1, at + 6)):
			# where the body meets the leaf between two points
			var cross := Vector3.INF
			for part: float in [0.0, 0.33, 0.67, 1.0]:
				var p := back * (points[k].lerp(points[k + 1], part) + Vector3.UP * 0.9)
				if cross == Vector3.INF and leaf.box.grow(Way.BODY).has_point(p):
					cross = leaf.pose() * p.clamp(leaf.box.position, leaf.box.end)
			if cross == Vector3.INF:
				continue
			if Legs.flat(cross, feet) > 1.3:
				break      # not yet
			_bot.player.keys.clear()
			var open := func() -> bool: return _bot.land.things.is_open(leaf)
			if not await _bot.use(cross, open) and not await _bot.use(leaf.pose() * leaf.box.get_center(), open):
				_tell("gate", "ворота в [%.1f, %.1f] не открываются клавишей F" % [cross.x, cross.z])
				_shut_out = true
			while leaf.angle != leaf.target:
				await _legs.frames(1)
			return true
	return false


## Walks to the door that the search found; after a gate or a stumble he looks for the way again.
func _walk_to(found: Dictionary) -> Dictionary:
	_shut_out = false
	for i in 8:
		if await _legs.follow(found.way, found.points, _open_gate) or _legs.fell or _shut_out:
			break
		_bot.player.keys[&"back"] = true
		await _legs.frames(15)
		_bot.player.keys.clear()
		await _legs.frames(10)
		var again := _to_door([found.door] as Array[TownHouses.Door])
		if again.points.is_empty():
			again.door = found.door
			return again
		found = again
	return found


# ---------------------------------------------------------------- all of a house

func play(id: int, road: Variant, center: Vector3, r: float) -> void:
	if not await _load(id, center.x + r + 3.0, center.z, true):
		return
	await _walls()
	var doors := _street_doors()
	if doors.is_empty() or _house.interiors.is_empty():
		_done.call("%d: снаружи (закрытый)" % id)
		return
	var door := doors[0]
	var beside: TownHouses.Door = null
	for d in doors:      # of two doors side by side the one of the staircase, not the one of the basement
		var behind := _house.rooms[d.room - _house.room_base]
		if behind.stair and behind.height > 3.0:
			door = d
			for other in doors:
				if other != d and other.hinge.distance_to(d.hinge) < 3.5:
					beside = other
			doors = [d]
			break
	var there := false
	var start := Vector3(road[0], 0, road[1]) if road else Vector3.INF
	if road and Legs.flat(start, _before(door)) < NEAR_ROAD and await _bot.settle(start.x, start.z) and await _bot.stand(start.x, start.z):
		var found := _to_door(doors)
		if found.points.is_empty():
			_tell("way", _no_way(found, "к входной двери", doors), found.near)
		else:
			ways += 1
			door = found.door
			found = await _walk_to(found)
			there = not found.points.is_empty() and Legs.flat(_bot.player.position, found.points[-1]) < 0.8
			if there:
				walked += 1
			elif _shut_out:
				_done.call("%d: проход закрыт воротами" % id)
			elif found.points.is_empty():
				_tell("way", _no_way(found, "к входной двери после ворот", doors), found.near)
			else:
				var p := _bot.player.position
				_done.call("%d: проход к двери есть, бот на нём споткнулся в [%.1f, %.1f]" % [id, p.x, p.z])
	if not await _enter(door, there):
		return
	await _rooms(door)
	if beside:
		await _cellar(beside)


## The door beside that of the staircase: down the stairs into the passage of the basement.
func _cellar(door: TownHouses.Door) -> void:
	if not await _enter(door, false):
		return
	var near: TownHouses.Room = null
	for r in _house.rooms:
		if r.title == "Подвал" and (near == null or r.at.distance_to(door.hinge) < near.at.distance_to(door.hinge)):
			near = r
	if near == null:
		return
	if await _go([], _in(near)):
		_done.call("%d: в подвал спустился" % _house.id)
	else:
		var end := _bot.finder(0.1).search(_bot.player.position, [], 0.25, 14.0, _in(near))
		_tell("stairs", "в подвал не спуститься: бот в %s, дальше %s, осмотрено мест %d" % [_bot.player.position, end.near, end.points.size()], _before(door))


## Runs against each side of the house; nobody comes in.
func _walls() -> void:
	var ring := PackedVector2Array()
	var flat: Array = _bot.land._house_of[_house.id].p
	for k in range(0, flat.size(), 2):
		ring.append(Vector2(flat[k], flat[k + 1]) / 10.0)
	_core = Geometry2D.offset_polygon(ring, -CORE)
	if _core.any(Geometry2D.is_polygon_clockwise):
		_core.clear()
	var u := _house.rect[3] / 2.0
	var v := _house.rect[4] / 2.0
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		for part in RUNS:
			var along := Vector2(side.y, side.x).abs() * part * 2.0 * Vector2(u, v)
			# the rooms of a house can go on in a wing of its plan: he starts before that one
			var out := 1.5
			var at := _before_wall(along, side, out)
			while out < WING and Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), ring):
				out += 0.5
				at = _before_wall(along, side, out)
			if not await _bot.stand(at.x, at.z) or _inside(_bot.player.position) or Geometry2D.is_point_in_polygon(Vector2(_bot.player.position.x, _bot.player.position.z), ring):
				continue
			var to := _world(along.x, along.y)
			await _legs.walk(to, 0.3, 1.0 + out, true, _inside)
			if _inside(_bot.player.position):
				_tell("wall", "через стену можно пройти в дом, бег от [%.1f, %.1f]" % [at.x, at.z])
				return


## A place `out` m before the side `side` of the rectangle of the house.
func _before_wall(along: Vector2, side: Vector2, out: float) -> Vector3:
	var p := along + side * (Vector2(_house.rect[3], _house.rect[4]) / 2.0 + Vector2(out, out))
	return _world(p.x, p.y)


func _enter(door: TownHouses.Door, there: bool) -> bool:
	var out := _outside(door)
	var porch := _before(door, out * 1.2)
	if not await _load(_house.id, porch.x, porch.z, true) if not there else not await _interiors():
		return false
	var sees := func(feet: Vector3) -> bool:
		return _room(feet, 0.0) == null and _bot.meets(feet, _before(door) + Vector3.UP * 1.1) == door.body
	if not there or not sees.call(_bot.player.position):
		# a fence can stand on the porch: a place from where the key meets the door
		for off: float in [1.2, 0.8, 0.6, 2.0]:
			var p := _before(door, out * off)
			if await _bot.stand(p.x, p.z, door.hinge.y) and sees.call(_bot.player.position):
				break
	if not await _bot.use(_before(door) + Vector3.UP * 1.1, func() -> bool: return door.target != 0.0):
		_tell("door", "входная дверь не открывается клавишей F (подсказка: %s)" % await _bot.hint(_before(door) + Vector3.UP * 1.1))
		return false
	await _turned(door)
	var inside := func(feet: Vector3) -> bool: return _room(feet) != null and _beyond(door, feet, -out)
	for i in 2:
		if await _go([_before(door, -out * 1.1)], inside):
			return true
		await _bot.stand(porch.x, porch.z, door.hinge.y)      # from the middle of the porch
	_tell("door", "через открытую дверь нельзя войти")
	return false


## He is through the doorway on the side `way`.
static func _beyond(d: TownHouses.Door, feet: Vector3, way: float) -> bool:
	return (feet - d.hinge).dot(Basis(Vector3.UP, d.yaw).z) * way > 0.25


func _turned(d: TownHouses.Door) -> void:
	while d.angle != d.target:
		await _legs.frames(1)
	await _legs.frames(2)


## Goes there round the furniture, to a goal or to where `there` is true.
func _go(goals: Array[Vector3], there := Callable(), near := 0.25) -> bool:
	for i in 3:
		var way := _bot.finder(0.1)
		var found := way.search(_bot.player.position, goals, near, 14.0, there)
		if found.points.is_empty():
			return false
		if await _legs.follow(way, found.points) or (there.is_valid() and there.call(_bot.player.position)):
			if not there.is_valid() or there.call(_bot.player.position):
				return true
			await _legs.walk(found.points[-1], 0.1, 1.0)      # from the threshold into the room
			if there.call(_bot.player.position):
				return true
	return false


# ---------------------------------------------------------------- the rooms

func _rooms(door: TownHouses.Door) -> void:
	var first := _room(_bot.player.position)
	var level := first.y
	var seen: Dictionary[TownHouses.Room, bool] = {first: true}
	var reached: Array[TownHouses.Room] = [first]
	_lamp = ""
	await _shut(door)      # its leaf can stand before another door of the hall
	await _visit(first, level, seen, reached)
	await _storeys(first, seen, reached)
	if _bot.player.position.y < _house.y0 - 1.0 or _legs.fell:
		_tell("floor", "провалился под пол")
	_done.call("%d: комнат %d из %d, свет %s" % [_house.id, reached.size(), seen.size(), _lamp if _lamp else "не проверен"])


## Up the stairs of a block of flats with half landings: to each door of a flat over the street door, and into the rooms behind it.
func _storeys(first: TownHouses.Room, seen: Dictionary[TownHouses.Room, bool], reached: Array[TownHouses.Room]) -> void:
	if not first.stair:
		return
	var flats: Array[TownHouses.Door] = []
	for d in _doors:
		if d.outside or d.body == null or d.style != "padded" or d.hinge.y < first.y + 0.6:
			continue
		if _sides(d).any(func(r: TownHouses.Room) -> bool: return r != null and r.stair and r.rect.grow(0.2).has_point(first.rect.get_center())):
			flats.append(d)
	flats.sort_custom(func(a: TownHouses.Door, b: TownHouses.Door) -> bool: return a.hinge.y < b.hinge.y - 0.1)
	for d in flats:
		var sides := _sides(d)
		var side := 1.0 if sides[0] and sides[0].stair else -1.0
		var hall := sides[0] if side > 0.0 else sides[1]
		var to := sides[1] if side > 0.0 else sides[0]
		if to == null or seen.has(to):
			continue
		if not await _go([_before(d, side * 0.8)]):
			_tell("stairs", "по лестнице не подняться к двери в «%s», высота %.1f м" % [to.title, d.hinge.y - _house.y0], _before(d))
			return
		seen[to] = true
		if await _through(d, hall, to, side):
			reached.append(to)
			await _visit(to, d.hinge.y, seen, reached)
			await _at_door(d, side)
			if d.target != 0.0:
				await _shut(d)


## He is in the house: in a room, or under the roof of a closed house.
func _inside(feet: Vector3) -> bool:
	if not _house.interiors.is_empty():
		return _room(feet) != null
	var p := _house.local(feet.x, feet.z).abs()
	if feet.y < _house.y0 - 0.5 or p.x > _house.rect[3] / 2.0 - CORE or p.y > _house.rect[4] / 2.0 - CORE or not _core.any(func(ring: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(Vector2(feet.x, feet.z), ring)):
		return false
	return not _bot.world.ray(feet + Vector3.UP * 1.9, feet + Vector3.UP * 40.0, Site.LAYER_WORLD).is_empty()


## The two rooms of an inner door: [the one at the front of the leaf, the one behind].
func _sides(d: TownHouses.Door) -> Array[TownHouses.Room]:
	var out: Array[TownHouses.Room] = []
	for way: float in [1.0, -1.0]:
		var room: TownHouses.Room = null
		for off: float in [0.45, 0.3, 0.7]:
			if room == null:
				room = _room(_before(d, way * off), 0.0)
		out.append(room)
	return out


func _visit(r: TownHouses.Room, level: float, seen: Dictionary[TownHouses.Room, bool], reached: Array[TownHouses.Room]) -> void:
	if _lamp.is_empty() and r.has_switch and r.fixture:
		await _switch(r)
	for d in _doors:
		if d.outside or d.body == null or absf(d.hinge.y - level) > 0.6:
			continue
		var sides := _sides(d)
		if r not in sides:
			continue
		var side := 1.0 if sides[0] == r else -1.0
		var to := sides[1] if sides[0] == r else sides[0]
		if to == null or seen.has(to) or absf(to.y - level) > 0.6:
			continue
		seen[to] = true
		if await _through(d, r, to, side):
			reached.append(to)
			await _visit(to, level, seen, reached)
			# he closes it behind him: the open leaf would stand in the way to the next one
			await _at_door(d, side)
			if d.target != 0.0:
				await _shut(d)


func _at_door(d: TownHouses.Door, side: float) -> void:
	for off: float in [1.1, 0.9, 0.7, 1.4]:
		var p := _before(d, side * off)
		if _room(p) and await _bot.stand(p.x, p.z, d.hinge.y):
			return


## The middle of the leaf as it stands now.
static func _leaf(d: TownHouses.Door) -> Vector3:
	return d.pose() * Vector3(d.size.x / 2.0, 1.0, 0)


## Closes it from a place in his room where the leaf does not push him; without such a place it stays open.
func _shut(d: TownHouses.Door) -> void:
	var here := _room(_bot.player.position, 0.0)
	var sees := func(feet: Vector3) -> bool: return _room(feet, 0.0) == here and Legs.flat(feet, d.hinge) > d.size.x + 0.35 and _bot.meets(feet, _leaf(d)) == d.body
	if not sees.call(_bot.player.position) and not await _go([], sees):
		return
	await _bot.use(_leaf(d), func() -> bool: return d.target == 0.0)
	await _turned(d)


func _through(d: TownHouses.Door, r: TownHouses.Room, to: TownHouses.Room, side: float) -> bool:
	var sees := func(feet: Vector3) -> bool: return _room(feet, 0.0) == r and _bot.meets(feet, _leaf(d)) == d.body
	var said := "-"
	for i in 2:
		if i == 0:
			if not await _go([_before(d, side * 0.9)]) or not sees.call(_bot.player.position):
				await _go([], sees)
		else:
			await _at_door(d, side)      # open doors can shut a corridor: he begins here, and closes them
			await _shut_others(d)
		if d.target == 0.0:
			var press := func() -> bool: return d.target != 0.0
			if not await _bot.use(_leaf(d), press):
				await _shut_others(d)
				await _bot.use(_leaf(d), press)
			said = await _bot.hint(_leaf(d))
			await _turned(d)
		if await _go([_before(d, -side * 1.0)], _in(to)):
			return true
	var way := _bot.finder(0.1)
	var found := way.search(_bot.player.position, [_before(d, -side * 1.0)] as Array[Vector3], 0.25, 14.0, _in(to))
	_tell("room", "не попасть в «%s» из «%s» (%s; дверь %.1f; подсказка: %s; до двери %.1f м)" % [to.title, r.title,
		"пути нет: проход заставлен" if found.points.is_empty() else "путь есть, %d шагов" % found.points.size(), d.angle, said, Legs.flat(_bot.player.position, _before(d))], _before(d))
	return false


## Another open door hides this one, or stands before it.
func _shut_others(d: TownHouses.Door) -> void:
	for other in _doors:
		if other != d and other.target != 0.0 and other.hinge.distance_to(d.hinge) < 2.2:
			await _shut(other)


func _switch(r: TownHouses.Room) -> void:
	var way := Vector3(sin(r.switch_turn), 0, cos(r.switch_turn))
	var sees := func(feet: Vector3) -> bool:
		var eye := feet + Vector3.UP * (Player.STAND_H - Player.EYE_DROP)
		return _room(feet, 0.0) == r and eye.distance_to(r.switch_at) < EASY and _bot.land.usable(eye, eye + (r.switch_at - eye).normalized() * Player.REACH).get("kind", "") == "switch"
	if not await _go([r.switch_at + way * 0.9]) or not sees.call(_bot.player.position):
		await _go([], sees)
	var was := r.lit
	var good := await _bot.use(r.switch_at, func() -> bool: return r.lit != was)
	_lamp = "переключился" if good else "не переключился"
	if not good:
		_tell("light", "выключатель не меняет свет («%s», подсказка: %s)" % [r.title, await _bot.hint(r.switch_at)], r.switch_at)


# ---------------------------------------------------------------- a way only

## 1 = a way leads from the road to a door, 0 = none (a fault), −1 = the house is closed.
func reach(id: int, road: Array) -> int:
	if not await _load(id, road[0], road[1], false):
		return 0
	var doors := _street_doors()
	if _house.interiors.is_empty():
		return -1      # no plan fitted: nothing inside
	if doors.is_empty():
		_tell("way", "у дома нет ни одной наружной двери")
		return 0
	if not await _bot.stand(road[0], road[1]):
		_tell("way", "на дороге в [%.1f, %.1f] негде встать" % road)
		return 0
	var found := _to_door(doors)
	if found.points.is_empty():
		_tell("way", _no_way(found, "ни к одной двери", doors), found.near)
		return 0
	return 1


# ---------------------------------------------------------------- the hole of a rocket

## The bodies in the reach of a hole change one after the other, one in a frame.
func _cut() -> void:
	var end := Time.get_ticks_msec() + 20000
	while not _houses.is_cut() and Time.get_ticks_msec() < end:
		await _legs.frames(1)
	await _legs.frames(2)


func hole(id: int, center: Vector3, r: float) -> void:
	if not await _load(id, center.x + r + 3.0, center.z, true):
		return
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		for part in RUNS:
			var size := Vector2(_house.rect[3], _house.rect[4]) / 2.0
			var along := Vector2(side.y, side.x).abs() * part * 2.0 * size
			var out := along + side * (size + Vector2.ONE)
			var up := Vector3.UP * 1.4
			var from := _world(out.x, out.y) + up
			var hit := _bot.world.ray(from, _world(along.x, along.y) + up)
			if hit.is_empty() or not hit.collider.has_meta("house_cut"):
				continue
			var shut := func() -> bool:
				return not _bot.world.ray(hit.position + hit.normal * 0.3, hit.position - hit.normal * 0.15).is_empty()
			_bot.land.add_hole(hit.position, 1.2)
			await _cut()
			var opened: bool = not shut.call()
			if not opened:
				_tell("restore", "ракета не делает дыру в стене", hit.position)
			_houses.heal(_houses.holes.size())
			await _cut()
			var healed: bool = shut.call()
			if not healed:
				_tell("restore", "дыра не чинится", hit.position)
			if opened and healed:
				_done.call("ракета: дыра появилась и исчезла")
			return
	_done.call("ракета: в дом не попала (что-то стоит на пути)")
