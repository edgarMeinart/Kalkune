class_name GuideWatch
extends RefCounted
## When a card of the guide is useful, and when the player has learned the thing. It only reads what the page knows already. FirstSteps asks
## it 4 times in a second.

const PULL := 1.2                 ## m from the feet to a door under attack behind which he stands
const DEALER := 12.0              ## m
const CAR := 3.0                  ## m to its side
const BTR := 6.0
const DRIVE := 400.0              ## m to the goal …
const WALK := 15.0                ## … and s on foot: he needs a car
const CALL := 60.0                ## s after the first call for help: the map
const FIRST := 240.0              ## s of the game: the map also without a call
const KIT := 150.0                ## s of the game
const CROWD := 3                  ## zombies …
const THROW := Vector2(9, 32)     ## … so many m away: a grenade
const LIT := 55.0                 ## m to a zombie in the dark: a flare
const STRONGPOINT := 150.0        ## m
const HAND := 5                   ## the slot of the charge
const LEAVE := 120.0              ## s of the game …
const AWAKE := 40.0               ## … and m to a zombie that is awake: who leaves now stays as a body

var walked := 0.0                 ## s on foot while the goal is far
var called := NAN                 ## s since the first call, NAN = none came
var played := 0.0                 ## s
var beaten := false               ## the first groups are dead: money for a gun
var money := 0
var goal := 0.0                   ## m
var moved := 0.0                  ## m on foot
var placed := false               ## he put a wall on the ground
var offered := false              ## at his last death he could choose his place

var _world: World
var _was := Vector3.INF


func _init(world: World) -> void:
	_world = world


func _module(title: StringName) -> Node:
	return _world.module(title)


## Each frame while he is dead, and at a new link: he does not walk from his grave to his new place.
func rest() -> void:
	walked = 0.0
	_was = Vector3.INF
	var players := _module(&"players")
	if players and players.get("back") != null and players.back.offers:
		offered = true


func step(dt: float) -> void:
	var player := _world.player
	var on_foot := player.on_foot()
	played += dt
	if not is_nan(called):
		called += dt
	var flat := Vector3(player.position.x, 0, player.position.z)
	if on_foot and _was.is_finite():
		moved += minf(flat.distance_to(_was), 3.0)
	_was = flat if on_foot else Vector3.INF
	if goal <= DRIVE:
		walked = 0.0
	elif on_foot and Vector2(player.velocity.x, player.velocity.z).length() > 1.0:
		walked += dt


## News of the server that say that the own player did something: the id of a card, "" = nothing.
func of_event(ev: Dictionary, me: int) -> String:
	match ev.t:
		"bnew":
			placed = placed or ev.b.any(func(row: Array) -> bool: return int(row[8]) == 1)
		"forder":
			return "squad" if int(ev.get("by", 0)) == me else ""
	return ""


## A key that he pressed by himself.
func of_key(event: InputEvent) -> String:
	var weapons := _module(&"weapons")
	if weapons == null or not weapons.has_method("nades_state"):
		return ""
	var nades: Dictionary = weapons.nades_state()
	if event.is_action_pressed(&"inventory"):      # its page takes the game away: `done` would not see it
		return "kit"
	if event.is_action_pressed(&"device"):
		return "lamp"
	if event.is_action_pressed(&"grenade") and nades.get("counts", []).any(func(n: int) -> bool: return n > 0):
		return "grenade"
	if event.is_action_pressed(&"flare") and nades.get("flares", 0) > 0:
		return "flare"
	if event.is_action_pressed(&"detonate") and weapons.gun_state().get("radio", 0) > 0:
		return "c4"
	return ""


func _vehicle() -> VehicleSeats:
	var vehicles := _module(&"vehicles")
	return vehicles.seats if vehicles else null


func done(id: String) -> bool:
	match id:
		"walk":
			return moved > 8.0
		"map":
			var map := _module(&"map")
			return map != null and map.open
		"turret":
			var turrets := _module(&"turrets")
			return turrets != null and turrets.all.values().any(func(t: Turret) -> bool: return t.me)
		"build":                        # the key of the wall and the sacks: an empty site is no wall
			var works := _module(&"works")
			return placed and works != null and works.builder.work_id != 0
		"car":
			var net := _module(&"net")
			return net != null and net.seated
		"btr":
			var seats := _vehicle()
			return seats != null and seats.crew()
		"port":
			var seats := _vehicle()
			return seats != null and seats.v != null and seats.lean
		"sector":
			var sectors := _module(&"sectors") as Sectors
			return sectors != null and not sectors.work.held.is_empty()
		"door":
			var zombies := _module(&"zombies")
			return zombies != null and zombies.get("doors") != null and zombies.doors.holds()
		"back":
			return offered and Prefs.text(ComeBack.KEY) != ""
	return false


## `far` = m to the nearest zombie.
func wants(id: String, far: float) -> bool:
	var player := _world.player
	var feet := player.position
	var weapons := _module(&"weapons")
	var vehicles := _module(&"vehicles")
	var on_foot := player.on_foot()
	match id:
		"throw":
			return vehicles != null and vehicles.get("pulls") != null and vehicles.pulls._shown().has("key")
		"port":
			var seats := _vehicle()
			if seats == null or seats.v == null or seats.boarding() or seats.lean:
				return false
			return seats.v.kind.ports.has(seats.s) if seats.crew() else seats.v.kind.leans.has(seats.s) and far < 80.0
	if not on_foot:
		return false
	match id:
		"walk":
			return moved < 1.0
		"door":
			return _door(feet)
		"c4":
			return weapons != null and (weapons.get("current") == Arsenal.C4 or weapons.gun_state().get("radio", 0) > 0)
		"squad":
			var folk := _module(&"folk")
			return folk != null and folk.get("squads") != null and not folk.squads.orders.now.is_empty()
		"sector":
			var sectors := _module(&"sectors") as Sectors
			var s := sectors.row(sectors.sector_at(feet)) if sectors and not sectors.rows.is_empty() else null
			return s != null and s.st in ["held", "contested"] and s.live and sectors.barred(s) == "" and Vector2(feet.x, feet.z).distance_to(s.at()) < STRONGPOINT
		"grenade":
			return _nades(weapons).get("counts", []).any(func(n: int) -> bool: return n > 0) and _crowd(feet, THROW.x, THROW.y) >= CROWD
		"flare":
			return _nades(weapons).get("flares", 0) > 0 and _dark() and far < LIT and far > 12.0
		"lamp":
			return _dark() and not weapons.gun_state().get("device", false) and weapons.alive
		"buy":
			return beaten and money >= FirstSteps.PRICE or _dealer(feet) < DEALER
		"turret":
			var turrets := _module(&"turrets")
			return turrets != null and turrets.on and not turrets.stock.is_empty() and _free_land()
		"build":
			return _free_land()
		"car":
			return walked >= WALK or _beside(feet, false) < CAR
		"btr":
			return _beside(feet, true) < BTR
		"back":                         # he lives again, and the other place was free to him
			return offered
		"map":
			return not is_nan(called) and called >= CALL or played >= FIRST
		"kit":
			return played >= KIT
		"leave":
			return played >= LEAVE and far < AWAKE
	return false


## The wheel or the outline of a wall is open, or he fills one.
func builds() -> bool:
	var works := _module(&"works")
	return works != null and (works.builder.mode != WorksBuilder.OFF or works.builder.work_id != 0)


func _nades(weapons: Node) -> Dictionary:
	return weapons.nades_state() if weapons and weapons.has_method("nades_state") else {}


func _dark() -> bool:
	var weapons := _module(&"weapons")
	return weapons != null and weapons.has_method("_is_dark") and weapons._is_dark()


func _crowd(feet: Vector3, from: float, to: float) -> int:
	var zombies := _module(&"zombies")
	var n := 0
	for z: Zombie in (zombies.all.values() if zombies else []):
		var d := z.draw.distance_to(feet)
		n += int(d > from and d < to and z.mode != ZombieKinds.Mode.DEAD and z.mode != ZombieKinds.Mode.HIDDEN)
	return n


## The dead strike a door from the other side, and he stands behind it.
func _door(feet: Vector3) -> bool:
	var zombies := _module(&"zombies")
	if zombies == null or zombies.get("doors") == null:
		return false
	for b: ZombieDoors.Breach in zombies.doors.all.values():
		if not b.crew.is_empty() and not b.broken and b.held < ZombieDoors.HOLDS and absf(b.middle.y - feet.y) < 1.5:
			var way := feet - b.middle
			if way.dot(b.out()) < 0.0 and Vector2(way.x, way.z).length() < PULL + 2.0:
				return true
	return false


func _dealer(feet: Vector3) -> float:
	var people := _module(&"people")
	var best := INF
	for s in people.shops.list if people else []:
		if s.open and s.built:
			best = minf(best, s.counter.distance_to(feet))
	return best


## m to the nearest whole car or BTR.
func _beside(feet: Vector3, btr: bool) -> float:
	var vehicles := _module(&"vehicles")
	var best := INF
	for v: Vehicle in vehicles.list if vehicles else []:
		if v.kind.armour == btr and v.st == 0 and v.position.distance_to(feet) < 12.0:
			best = minf(best, maxf(0.0, v.position.distance_to(feet) - (3.6 if btr else 2.0)))
	return best


## A wall of the first kind can stand where he looks, and he can pay it.
func _free_land() -> bool:
	var works := _module(&"works")
	if works == null or not works.on:
		return false
	var builder: WorksBuilder = works.builder
	if builds() or works.walls.kinds.is_empty():
		return false
	var player := _world.player
	var feet := player.global_position
	var flat := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var at := feet + flat * 2.5
	at.y = WorksGround.land(_world, at)[0]
	return not is_nan(at.y) and builder.ground.check(0, Transform3D(Basis(Vector3.UP, player.yaw), at), feet, _purse()) == &""


func _purse() -> int:
	var weapons := _module(&"weapons")
	return weapons.money if weapons and weapons.get("money") is int else money
