class_name ZombieDoors
extends Node3D
## The dead break doors (server: src/game/breach.rs). The server says who works at a leaf, when each blow lands and what it did; all
## pages show the blow at that time. The page that moves a zombie brings it to its place at the leaf. A player behind the leaf
## holds it with the use key.

const Mode := ZombieKinds.Mode
## m from the root of the body to the leaf, by skeleton, and for one that crawls: blender/zombies/doors.py of kalkune-16.
const FAR := {"avg": 0.62, "thin": 0.62, "fem": 0.60, "fat": 0.68, "siren": 0.80, "brute": 1.10, "glutton": 1.02}
const LOW := 0.95
const BACK := 0.40                ## a helper stands so far behind the first one …
const SIDE := 0.65                ## … and beside it
const HIT := 0.40                 ## s of the contact in the clips of the blows, of the ram
const RAM := 0.90
const TEST_S := 0.50
const FIRST_S := 0.90             ## as on the server: s until the first blow, between two blows
const NEXT_S := 0.75
const HOLDS := 2
const ENTER_S := 0.80             ## the first one catches its weight: until then it hurts nobody
const STEP_IN := 1.1              ## m that it goes meanwhile, in STEP_S
const STEP_S := 0.70
const FOLLOW_S := 0.45            ## one after the other
const ASK := 0.6                  ## s between two asks for a place at a leaf
const REACH := 2.0                ## m from the leaf: here a zombie asks
const WAITS := 1.35               ## … and here it stops while others work there
const GOES := 1.7                 ## m/s to its place at the leaf
const WALK := 1.3                 ## m/s: what a second at a door is worth on the way
const TOUCH := 3.0                ## m: the blow is felt
const SHOWS := 45.0               ## m: farther away nobody sees the pieces
const ARM := 1.25                 ## m from the leaf: he can hold it (the server: 1.35)
const TAP := 0.25                 ## s: a shorter press opens the door
const LATE := 0.35                ## s after a blow: the news of it did not come, it did not land
const WOOD := 0xb08a5a
const DUST := 0x9a9184

## A door under attack, or with damage.
class Breach:
	var town := false
	var index := 0
	var middle: Vector3           ## of the leaf, at its threshold
	var along: Vector3
	var width := 0.8
	var height := 2.0
	var steel := false
	var gate := false
	var side := 1                 ## 1 = the blows come from (along.z, 0, −along.x)
	var rev := -1
	var dmg := 0
	var need := 5
	var held := 0
	var crew: Array[int] = []
	var at := INF                 ## the next blow, by the clock of the server
	var fresh := true             ## the first one of the crew did not strike yet
	var tests := false            ## … and it feels the leaf before
	var brace := 0
	var broken := false
	var reaches := false          ## the last blow made the hole: the hand goes through
	var guess := INF              ## the time of a blow that this page showed before the server told it
	var enters: Dictionary[int, float] = {}      ## who comes in: id -> its time
	var view: DoorView

	## From the leaf to the dead.
	func out() -> Vector3:
		return Vector3(along.z, 0, -along.x) * side

	func strikes() -> int:
		return dmg + held

var all: Dictionary[int, Breach] = {}      ## the door, for the territory −1 − its key
var brain: ZombieBrain

var _world: World
var _net: Node
var _effects: ZombieEffects
var _of: Dictionary[int, Breach] = {}      ## zombie -> the door where it works or comes in
var _press: Breach                         ## the use key is down for this door …
var _pressed := 0.0                        ## … since
var _holding: Breach
var _clock := 0.0


func _init(world: World, effects: ZombieEffects) -> void:
	name = "Doors"
	_world = world
	_net = world.module(&"net")
	_effects = effects
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func now() -> float:
	var t: float = _net.server_time() if _net else INF
	return t if is_finite(t) else _clock


# ---------------------------------------------------------------- the doors

static func _key(town: bool, index: int) -> int:
	return -1 - index if town else index


## The door `index`, also when nobody touched it yet; null = it is not there (its tile is not loaded).
func _door(town: bool, index: int) -> Breach:
	var key := _key(town, index)
	if all.has(key):
		return all[key]
	var b := Breach.new()
	b.town = town
	b.index = index
	if not _measure(b):
		return null
	return b


## The place of the leaf. False = the page does not have it now.
func _measure(b: Breach) -> bool:
	if b.town:
		var houses := _houses()
		var t: Object = houses.doors.get(b.index) if houses else null
		if t == null:
			return false
		b.along = Vector3(cos(t.yaw), 0, -sin(t.yaw))
		b.middle = t.hinge + b.along * t.size.x / 2.0
		b.width = t.size.x
		b.height = t.size.y
		b.steel = t.style == "metal"
		b.gate = t.style == "gate"
		b.need = t.blows()
		return true
	if b.index < 0 or b.index >= _world.site.doors.size():
		return false
	var d := _world.site.doors[b.index]
	var wide := 0 if d.box.size.x > d.box.size.z else 2
	var middle := d.box.get_center()
	middle.y = d.box.position.y
	b.middle = d.closed * middle
	b.along = d.closed.basis * (Vector3.RIGHT if wide == 0 else Vector3.BACK)
	b.width = d.box.size[wide]
	b.height = d.box.size.y
	b.steel = d.steel
	b.gate = d.kind == "garage" or d.kind == "gate"
	b.need = d.blows
	return b.need > 0


func _houses() -> Node:
	var territory := _world.module(&"territory")
	return territory.get("houses") if territory else null


static func key_of(leaf: WayFinder.Leaf) -> int:
	return _key(leaf.town != null, leaf.town.key if leaf.town else leaf.index)


## m that a shut door is worth on the way: the time until it breaks. `b` = what the zombies did to it, null = nothing.
func cost_of(leaf: WayFinder.Leaf, b: Breach) -> float:
	var need: int = b.need if b else leaf.town.blows() if leaf.town else _world.site.doors[leaf.index].blows
	return WALK * (FIRST_S + NEXT_S * maxi(0, need - 1 - (b.dmg if b else 0)))


# ---------------------------------------------------------------- the server

## `first` = the list of a join: no blow of it shows again.
func take(ev: Dictionary, first := false) -> void:
	var town: bool = ev.get("town", false)
	var index := int(ev.d)
	var key := _key(town, index)
	var b := _door(town, index)
	if b == null:              # its tile comes later
		b = Breach.new()
		b.town = town
		b.index = index
	if int(ev.rev) <= b.rev:
		return
	all[key] = b
	_effects.load_sounds()
	var was := b.crew[0] if b.crew else 0
	var strikes := b.strikes()
	b.rev = int(ev.rev)
	b.need = int(ev.need)
	b.side = int(ev.side)
	var crew: Array[int] = []
	for id: float in ev.crew:
		crew.append(int(id))
	var lost := b.crew.filter(func(id: int) -> bool: return id not in crew)
	b.crew = crew
	for id: int in lost:
		_of.erase(id)
	for id in crew:
		_of[id] = b
	var braced := b.brace == _me()
	var held_by := b.brace
	b.brace = int(ev.get("brace", 0))
	if b.brace and b.brace != held_by and b.brace != _me():      # the arm of another player goes to the leaf
		var players := _world.module(&"players")
		var p: RemotePlayer = players.get_player(b.brace) if players else null
		if p and p.actor:
			p.actor.do_act("Use")
	b.at = ev.get("at", INF)
	var dmg := int(ev.dmg)
	var held := HOLDS - int(ev.left)
	# a blow that this page did not show yet: a short hole in the link, or its clock is behind
	if not first and b.guess == INF and dmg + held > strikes and not ev.get("broken", false):
		_strike(b, dmg > b.dmg, dmg)
	b.guess = INF
	b.dmg = dmg
	b.held = held
	if not crew.is_empty() and crew[0] != was:
		b.fresh = true
		b.tests = b.at - now() > NEXT_S + 0.05
		if not first and b.tests and not _is_heavy(crew[0]) and _near(b, 30.0):      # a palm on the leaf, the handle, nails on the wood
			_effects.sound("door_try", b.middle + Vector3(0, 1.1, 0), 1.0, 0.1)
	if ev.get("broken", false) and not b.broken:
		_breaks(b, lost, first)
	elif b.gate and lost and dmg >= b.need:
		_strike(b, true, dmg)
		_come_in(b, lost)
	if b.view and not b.broken:
		b.view.set_side(b.side)
		b.view.set_damage(dmg, b.need)
	if b.rev > 0 and dmg == 0 and held == 0 and crew.is_empty() and not b.broken:
		_whole(b)
	if b == _holding and braced and b.brace != _me():      # he moved, fired, was hurt, or his arms are done
		_let_go()


## The leaf is out of its frame.
func _breaks(b: Breach, crew: Array, first: bool) -> void:
	b.broken = true
	if b.view == null and _near(b, SHOWS):
		_show(b)
	if first:
		if b.view:
			b.view.fall(true)
		_open(b)
		return
	if b.guess == INF:
		_strike(b, true, b.need)
	_open(b)
	if b.view:
		b.view.set_damage(b.need, b.need)
		b.view.fall()
	var at := b.middle + Vector3(0, 1.0, 0)
	_effects.sound("door_fall_steel" if b.steel else "door_fall", at, 1.0, 0.0)
	_effects.sound("wall_debris", b.middle + Vector3(0, 0.3, 0), 0.5, DoorView.FALL_S - 0.05)
	_chips(b, 6 if b.steel else 24, 1.6)
	_after(DoorView.FALL_S, func() -> void: _dust(b, b.middle - b.out() * b.height * 0.6, 14, 1.6))
	if _near(b, TOUCH):
		_punch(0.25)
	_come_in(b, crew)


## Nothing stops a body or a shot here any more.
func _open(b: Breach) -> void:
	if b.town:
		var houses := _houses()
		if houses:
			houses.break_door(b.index, true)
	else:
		_world.site.show_leaf(b.index, false)


func _whole(b: Breach) -> void:
	if b.view:
		b.view.remove()
		b.view = null
	if b.broken:
		if b.town:
			var houses := _houses()
			if houses:
				houses.break_door(b.index, false)
		else:
			_world.site.show_leaf(b.index, true)
	for id in _of.keys():
		if _of[id] == b:
			_of.erase(id)
	if _holding == b:
		_holding = null
	all.erase(_key(b.town, b.index))


## The house `house` of the site is as new, −1 = the houses of the territory.
func restore(house: int) -> void:
	for b: Breach in all.values():
		if b.town if house < 0 else not b.town and _world.site.doors[b.index].house == house:
			_whole(b)


func clear() -> void:
	for b: Breach in all.values():
		_whole(b)
	_of.clear()


# ---------------------------------------------------------------- the zombies of this page

## Zombie `z` comes to a shut door. True = it works or waits there in this step.
func work(z: Zombie, h: float, leaf: WayFinder.Leaf) -> bool:
	return work_at(z, h, leaf.town != null, leaf.town.key if leaf.town else leaf.index)


func work_at(z: Zombie, h: float, town: bool, index: int) -> bool:
	var b := _door(town, index)
	if b == null or b.need == 0:
		return false
	var off := z.position - b.middle
	var d := _away(b, z.position)
	if d > REACH or absf(off.y) > 1.3:
		return false
	if z.id in b.crew:
		_to_place(z, h, b)
		return true
	z.ask_in -= h
	if z.ask_in <= 0.0:
		z.ask_in = ASK
		var ev := {"t": "zbash", "z": z.id, "d": b.index}
		if b.town:
			ev.town = true
		brain.says.emit(ev)
	if b.crew.is_empty() or d > WAITS + 0.45 * (z.id % 3):
		return b.crew.is_empty() and d < 1.0 and _stand(z, h, b)
	return _stand(z, h, b)


## m on the ground from `at` to the shut leaf.
func _away(b: Breach, at: Vector3) -> float:
	var off := at - b.middle
	return Vector2(off.dot(b.out()), maxf(0.0, absf(off.dot(b.along)) - b.width / 2.0)).length()


## It waits before the door and pushes nobody through it.
func _stand(z: Zombie, h: float, b: Breach) -> bool:
	z.velocity = z.velocity.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * h))
	brain.face(z, b.middle, h, 4.0)
	brain.stay(z, h, Mode.CRAWL if z.crawls() else Mode.IDLE)
	return true


## While it works at a door it does not look for another way. False = it is free.
func keeps(z: Zombie, h: float) -> bool:
	var b: Breach = _of.get(z.id)
	if b == null:
		return false
	if b.enters.has(z.id):
		return _enter(z, h, b)
	if b.broken or _is_open(b):
		return false
	_to_place(z, h, b)
	return true


func _is_open(b: Breach) -> bool:
	if b.town:
		var houses := _houses()
		var t: Object = houses.doors.get(b.index) if houses else null
		return t == null or t.target != 0.0
	return _world.site.doors[b.index].target != 0.0


static func far_of(z: Zombie) -> float:
	return LOW if z.crawls() else FAR[z.body.family] if z.body else 0.62


## Where the zombie `z` stands at the leaf: the first one before it, the others beside and behind him where a body has room.
func _place(z: Zombie, b: Breach, i: int) -> Vector3:
	var out := b.out()
	var floor_y := z.position.y
	if i == 0:
		return Vector3(b.middle.x, floor_y, b.middle.z) + out * (far_of(z) + 0.02)
	var side := b.along * (1.0 if i == 1 else -1.0)
	var back: float = 0.62 + BACK + 0.02
	for by: Vector2 in [Vector2(SIDE, 0), Vector2(-SIDE, 0), Vector2(0.45, 0.2), Vector2(-0.45, 0.2), Vector2(0.2, 0.45 if i == 1 else 1.0)]:
		if by.x < 0.0 and b.crew.size() > 2:
			continue           # the other helper is there
		var at := Vector3(b.middle.x, floor_y, b.middle.z) + out * (back + by.y) + side * by.x
		if brain.fits(z, at):
			return at
	return Vector3(b.middle.x, floor_y, b.middle.z) + out * (back + 0.6)


func _to_place(z: Zombie, h: float, b: Breach) -> void:
	var i := b.crew.find(z.id)
	z.place_in -= h
	if z.place_in <= 0.0 or z.place_door != b.index:
		z.place_in = 0.5
		z.place_door = b.index
		z.place = _place(z, b, i)
	var way := z.place - z.position
	way.y = 0.0
	z.velocity = way.normalized() * minf(GOES, way.length() / h)
	brain.face(z, z.position - b.out(), h, 8.0)
	brain.stay(z, h, Mode.BASH)


## The way in after the leaf fell: first the one who broke it, with two steps in which it finds its balance.
func _enter(z: Zombie, h: float, b: Breach) -> bool:
	var i: int = b.enters.keys().find(z.id)
	var t := now() - b.enters[z.id]
	if t > (ENTER_S if i == 0 else 0.0):
		b.enters.erase(z.id)
		_of.erase(z.id)
		z.cooldown = maxf(z.cooldown, 0.0 if i == 0 else 0.35)
		brain.set_mode(z, Mode.WALK)
		return false
	z.cooldown = maxf(z.cooldown, 0.1)
	z.velocity = Vector3.ZERO
	if i == 0 and t > 0.0:
		var go := STEP_IN * (_ease(t / STEP_S) - _ease((t - h) / STEP_S))
		z.velocity = -b.out() * go / h
	brain.face(z, z.position - b.out(), h, 8.0)
	brain.stay(z, h, Mode.BASH)
	return true


static func _ease(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _come_in(b: Breach, crew: Array) -> void:
	b.enters.clear()
	var t := now()
	for i in crew.size():
		if brain.all.has(crew[i]):
			b.enters[crew[i]] = t + FOLLOW_S * i
			_of[crew[i]] = b


func gone(id: int) -> void:
	var b: Breach = _of.get(id)
	if b:
		b.crew.erase(id)
		b.enters.erase(id)
		_of.erase(id)


# ---------------------------------------------------------------- the clips

## The clip of zombie `z` at a door in this frame. False = it is not at one.
func pose(z: Zombie) -> bool:
	var b: Breach = _of.get(z.id)
	if b == null or z.body == null or z.mode != Mode.BASH:
		return false
	var body := z.body
	var t := now()
	if b.enters.has(z.id):
		var since := t - b.enters[z.id]
		if z.crawls():
			_rests(z)
		elif since >= 0.0 and (b.enters.keys()[0] == z.id) and body.has("DoorEnter"):
			# the heavy ones are still in their ram
			if body.has("DoorRam") and since < 0.1:
				body.pose("DoorRam", RAM + since)
			else:
				body.pose("DoorEnter", since, 0.2 if body.has("DoorRam") else 0.06)
		else:
			_helps(z, b, 1)
		return true
	var i := b.crew.find(z.id)
	if i > 0:
		_helps(z, b, i)
	elif i == 0:
		_leads(z, b, b.at - t)
	else:
		return false
	return true


func _rests(z: Zombie) -> void:
	z.body.stop(0.12)
	z.body.loop("CrawlIdle" if z.crawls() else "Idle1", 1.0, 0.15)


func _helps(z: Zombie, b: Breach, _i: int) -> void:
	var right := (z.draw - b.middle).dot(b.along) * b.side < 0.0      # of the first one, who looks at the leaf
	var clip := "DoorPressR" if right else "DoorPressL"
	if z.crawls() or not z.body.has(clip):
		_rests(z)
		return
	z.body.stop(0.15)
	z.body.loop(clip, 1.0, 0.15)


## The first one: `left` = s until its next blow.
func _leads(z: Zombie, b: Breach, left: float) -> void:
	var body := z.body
	if body.has("DoorRam"):
		body.pose("DoorRam", maxf(0.0, RAM - left), 0.12)
		return
	var since := NEXT_S - left        # after the last blow
	if z.crawls():
		if left <= HIT:
			body.pose("DoorLow", HIT - left, 0.08)
		elif not b.fresh and since < 0.3:
			body.pose("DoorLow", HIT + since)
		else:
			_rests(z)
		return
	var hand := "R" if b.strikes() & 1 == 0 else "L"
	var last := "L" if hand == "R" else "R"
	if z.lost & ZombieKinds.ARMS:     # the arm that it still has
		hand = "R" if z.lost & ZombieKinds.ARM_L else "L"
		last = hand
	if left <= HIT:
		body.pose("DoorHit" + hand, HIT - maxf(left, -0.25), 0.07)
	elif b.fresh:
		if b.tests:
			body.pose("DoorTest", clampf(FIRST_S - left, 0.0, TEST_S), 0.10)
		else:
			body.pose("DoorHit" + hand, 0.0, 0.15)
	elif b.reaches:
		body.pose("DoorReach" + last, since, 0.03)
	else:
		body.pose("DoorHit" + last, HIT + since, 0.07)


# ---------------------------------------------------------------- the blows

func step(delta: float) -> void:
	_clock += delta
	var t := now()
	var eye := _effects.ears()
	for b: Breach in all.values():
		if b.crew and t >= b.at:
			# at the time of the server, before its news: the ear and the eye get the blow in the same frame
			var heavy := _is_heavy(b.crew[0])
			var holds := b.brace != 0 and b.held < HOLDS and not heavy
			b.guess = b.at
			_strike(b, not holds, b.need if heavy else b.dmg if holds else b.dmg + 1)
			b.at += NEXT_S
		elif b.guess < INF and t > b.guess + LATE:
			b.guess = INF             # the server knows of no blow: the leaf is as it was
			if b.view:
				b.view.set_damage(b.dmg, b.need)
		_see(b, eye)
		if b.view:
			b.view.step(delta)
	_step_key(delta)


func _is_heavy(id: int) -> bool:
	var z: Zombie = brain.all.get(id)
	return z != null and z.k in [ZombieKinds.BRUTE, ZombieKinds.GLUTTON]


## The pieces of a damaged leaf are there while somebody is near.
func _see(b: Breach, eye: Vector3) -> void:
	if b.gate:
		return
	var d := b.middle.distance_squared_to(eye)
	if b.middle == Vector3.ZERO and not _measure(b):      # its tile is not here
		return
	if b.view == null and d < SHOWS * SHOWS and (b.crew or b.dmg > 0 or b.broken):
		_show(b)
		if b.broken and b.view:
			b.view.fall(true)
	elif b.view and (d > 1.8 * SHOWS * SHOWS or b.view.lost()):
		b.view.remove()
		b.view = null


func _show(b: Breach) -> void:
	var leaf: Object = null if b.town else _world.site.doors[b.index]
	if b.town:
		var houses := _houses()
		leaf = houses.doors.get(b.index) if houses else null
		if leaf == null or not _measure(b):
			return
	b.view = DoorView.new(_world, leaf, b.side)
	add_child(b.view)
	b.view.build(b.dmg if b.steel else 0)
	b.view.set_damage(b.dmg, b.need)


func _near(b: Breach, far: float) -> bool:
	return b.middle.distance_to(_effects.ears()) < far + 1.0


## A blow lands now; `dmg` = the damage after it.
func _strike(b: Breach, hurts: bool, dmg: int) -> void:
	var heavy: bool = not b.crew.is_empty() and _is_heavy(b.crew[0])
	var z: Zombie = brain.all.get(b.crew[0]) if b.crew else null
	var low := z != null and z.crawls()
	var at := b.middle + Vector3(0, 0.38 if low else minf(1.35, b.height - 0.45), 0) + b.along * randf_range(-0.08, 0.08)
	b.fresh = false
	b.reaches = hurts and not b.steel and not b.gate and dmg == b.need - 2 and not low
	if hurts:
		b.dmg = mini(dmg, b.need)
	else:
		b.held += 1
	_effects.sound("z_door", at, 1.0 if hurts else 0.75, 0.0, 0.7 if heavy else 1.0)
	_effects.sound("hit_metal" if b.steel or b.gate else "hit_wood", at, 0.8, 0.0, randf_range(0.6, 0.72))
	if hurts:
		if dmg == b.need - 3 or dmg == b.need - 2 or heavy:
			_effects.sound("door_bend" if b.steel else "door_split", at, 1.0)
		if dmg == b.need - 1:
			_effects.sound("door_hinge", b.middle + Vector3(0, 1.7, 0))
		_chips(b, 6 if b.steel else 8, 1.0, at)
	_dust(b, b.middle + Vector3(0, b.height - 0.03, 0) - b.out() * 0.06, 7 if hurts else 4, 0.45)
	if not b.town and not b.gate and b.need > 0 and hurts:
		var glass := _world.module(&"glass")
		if glass and glass.has_method("break_leaf"):
			glass.break_leaf(b.index, at + b.out())
	if b.view:
		b.view.hit(3.0 if heavy else 1.0, not hurts)
		b.view.set_damage(b.dmg, b.need)
	if _near(b, TOUCH):
		_punch(0.9 if b.brace == _me() and b.brace else 0.08)


## Splinters of the wood or sparks of the steel, on both sides of the leaf.
func _chips(b: Breach, n: int, power: float, from := Vector3.INF) -> void:
	var at := from if from.is_finite() else b.middle + Vector3(0, 1.2, 0)
	if not _near(b, 25.0):
		return
	if b.steel or b.gate:
		_effects.particles({"n": n, "p": at + b.out() * 0.05, "dir": b.out(), "cone": 0.9, "speed": [2.0, 5.0], "tile": ZombieEffects.Tile.SPARK, "color": 0xffd27a, "size": 0.018, "life": 0.22, "gravity": 1.0, "drag": 0.8, "stretch": 0.012, "additive": true})
		return
	_effects.particles({"n": n, "p": at - b.out() * 0.05, "jitter": 0.10 * power, "dir": (-b.out() + Vector3.UP * 0.25).normalized(), "cone": 0.75, "speed": [1.2 * power, 3.4 * power], "tile": ZombieEffects.Tile.SHARD, "color": WOOD, "size": 0.014,
		"life": 1.1, "gravity": 1.0, "drag": 0.6, "stretch": 0.3, "hold": true, "floor": b.middle.y})


func _dust(b: Breach, at: Vector3, n: int, wide: float) -> void:
	if _near(b, 25.0):
		_effects.particles({"n": n, "p": at, "jitter": wide * 0.5, "dir": Vector3.DOWN if wide < 1.0 else Vector3.UP, "cone": 1.2, "speed": [0.1, 0.5], "tile": ZombieEffects.Tile.SMOKE, "color": DUST, "alpha": 0.3,
			"size": [0.06, 0.22] if wide < 1.0 else [0.2, 0.9], "life": 1.1, "drag": 2.4, "gravity": 0.12 if wide < 1.0 else 0.0})


## The view of the own player jerks by `degrees`; the option for less shaking counts.
func _punch(degrees: float) -> void:
	_world.player.punch += Vector2(randf_range(-0.4, 0.4), 1.0) * deg_to_rad(degrees) * Options.opts.shake / 100.0


func _after(s: float, what: Callable) -> void:
	get_tree().create_timer(s).timeout.connect(what)


# ---------------------------------------------------------------- shots

## A shot a → b goes through the hole of the leaf that it meets at `body`.
func lets_through(body: Object, a: Vector3, b: Vector3) -> bool:
	if all.is_empty() or not (body.has_meta("door") or body.has_meta("town_door")):
		return false
	var d: Breach = all.get(int(body.get_meta("door")) if body.has_meta("door") else _key(true, body.get_meta("town_door").key))
	return d != null and d.view != null and d.view.open(a, b)


# ---------------------------------------------------------------- the player who holds the door

func _me() -> int:
	return _net.my_id if _net else 0


## The door that the own player can hold: the dead strike it from the other side.
func _to_hold(from: Vector3, to: Vector3) -> Breach:
	var hit := _world.touch(from, to)
	if hit.is_empty():
		return null
	var key: int = hit.door if hit.door >= 0 else _key(true, hit.collider.get_meta("town_door").key) if hit.collider.has_meta("town_door") else 1 << 30
	var b: Breach = all.get(key)
	if b == null or b.crew.is_empty() or b.broken or (from - b.middle).dot(b.out()) > 0.0 or _away(b, from) > ARM:
		return null
	return b


## What the use key does at a door under attack (docs/modules.md): held it holds the leaf, a tap opens it.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	var b := _to_hold(from, to)
	if b == null:
		return {}
	var left := HOLDS - b.held
	var mine := b == _holding and b.brace == _me()
	var text := I18n.text("door.holds" if mine else "door.hold" if left > 0 else "door.tired")
	return {"rank": UseKey.THING, "dist": 0.0, "parts": [{"icon": "door", "cls": "" if left > 0 else "ban"}, "%d" % left], "text": text, "use": press.bind(b)}


func press(b: Breach) -> void:
	_press = b
	_pressed = 0.0


func holds() -> bool:
	return _holding != null


func _step_key(delta: float) -> void:
	if _press == null:
		return
	var down: bool = Input.is_action_pressed("use") or _world.player.keys.get(&"use", false)
	_pressed += delta
	if down and _holding == null and _pressed >= TAP and _press.held < HOLDS and not _press.crew.is_empty():
		_holding = _press
		_tell_brace(true)
	elif down and _holding and _pressed > TAP + 1.0 and _holding.brace != _me():      # the server did not take him
		_holding = null
		_press = null
	elif not down:
		if _pressed < TAP and not _press.broken:
			_open_by_hand(_press)
		_let_go()


func _let_go() -> void:
	if _holding:
		_tell_brace(false)
	_holding = null
	_press = null


func _tell_brace(on: bool) -> void:
	if _net == null:
		return
	var ev := {"t": "brace", "d": _press.index if _press else _holding.index, "on": on}
	if (_press if _press else _holding).town:
		ev.town = true
	_net.send(ev)


func _open_by_hand(b: Breach) -> void:
	var eye := _world.player.camera.global_position
	if b.town:
		var houses := _houses()
		if houses and houses.doors.has(b.index):
			houses.use_door(houses.doors[b.index], eye)
	else:
		_world.site.use(b.index, eye)


func stats() -> Array:
	return all.values().map(func(b: Breach) -> Array: return [b.index, b.town, b.dmg, b.need, b.crew, b.held, b.brace, b.broken, snappedf(b.at - now(), 0.01) if b.at < INF else -1.0, b.view != null and b.view.ready_to_show])
