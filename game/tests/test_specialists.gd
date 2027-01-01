extends RefCounted
## The specialists of the great siege: their movement and the signals of their attacks, without their models.

var t: Object

class Vapor extends RefCounted:
	var stopped := false

	func stop(_fade: float) -> void:
		stopped = true


class Motor extends Vapor:
	var at := Vector3.ZERO
	var speed := 0.0
	var volume := 0.0

	func move(to: Vector3, _fade: float) -> void:
		at = to

	func rate(to: float) -> void:
		speed = to

	func gain(to: float) -> void:
		volume = to


class Effects extends ZombieEffects:
	var emitted: Array[Dictionary] = []
	var played: Array[String] = []
	var lights: Array[String] = []
	var hiss: Vapor
	var motor: Motor

	func engine(title: String, _at: Vector3) -> Object:
		played.append(title)
		motor = Motor.new()
		return motor

	func flash(_at: Vector3, kind: String) -> void:
		lights.append(kind)

	func voice(title: String, _at: Variant, _options: Dictionary) -> Object:
		played.append(title)
		hiss = Vapor.new()
		return hiss

	func particles(spec: Dictionary) -> void:
		emitted.append(spec)


class Arena extends ZombieBrain:
	var ceiling := INF
	var closed := false

	func _door_between(_a: Vector3, _b: Vector3) -> bool:
		return closed

	func reach(from: Vector3, way: Vector3, most: float) -> float:
		if way.y > 0.0:
			return minf(most, (ceiling - from.y) / way.y)
		return most


func _spawn(role: String, family := -1) -> Zombie:
	var k: int = ZombieSpecialists.ROLES[role].family if family < 0 else family
	return Zombie.new({"id": 13, "k": k, "v": 0, "p": [0.0, 0.0, 0.0], "yaw": 0.0,
		"hp": 80, "max": 100, "own": 1, "how": 0, "specialist": role})


func test_roles() -> bool:
	t.equal(ZombieSpecialists.ROLES.size(), 11, "the eleven specialists")
	for role: String in ZombieSpecialists.ROLES:
		t.check(ZombieSpecialists.SKULLS.has(role), role + " has a fitted head target")
		var z := _spawn(role)
		t.equal(z.specialist, role, role + " by the word of the server")
		t.equal(z.kind.family, z.k, role + " belongs to its wire family")
		t.equal(_spawn(role, (z.k + 1) % 10).specialist, "", role + " cannot change families")
		var plain := _spawn("", z.k)
		t.equal(plain.kind, ZombieKinds.KINDS[z.k], role + " leaves the family alone")
	t.equal(_spawn("unknown", 1).specialist, "", "an unknown role is an ordinary runner")
	return true


## The game does not wait for the models of the specialists: until then they have a body of their family.
func test_a_specialist_before_his_model() -> bool:
	var group: Node = load("res://zombies/zombies.gd").new()
	var horde := ZombieHorde.new(null)
	group.horde = horde
	horde.came.connect(group._change_bodies)
	var looks := [{"id": "avg_worker", "kinds": ["walker"], "rig": "avg", "h": 1.8}, {"id": "thin_jaw", "kinds": ["runner"], "rig": "thin", "h": 1.8},
		{"id": "sprinter", "kinds": ["sprinter"], "rig": "sprinter", "source": "thin", "h": 1.8}]
	horde._rigs["avg"] = ZombieRig.new()
	horde._dress(looks)
	t.check(horde.ready_to_draw, "the game joins after one rig")
	t.equal(horde._by_kind["runner"], [looks[0]], "a runner has the body of another one")
	horde._rigs["thin"] = ZombieRig.new()
	horde._dress(looks)
	var z := _spawn("sprinter")
	var other := _spawn("gas")
	var walker := Zombie.new({"id": 15, "k": 0, "v": 0, "p": [0.0, 0.0, 0.0], "yaw": 0.0, "hp": 80, "max": 100, "own": 1, "how": 0})
	group.all.assign({13: z, 14: other, 15: walker})
	walker.body = ZombieBody.new(0, looks[1], horde._rigs["thin"])
	horde._place(walker.body)
	z.body = horde.create(z.k, 0, z.specialist)
	other.body = horde.create(ZombieKinds.KINDS.find_custom(func(k: Dictionary) -> bool: return k.id == "walker"), 0)
	t.equal(z.body.look.id, "thin_jaw", "a sprinter without his model is a runner")
	horde._rigs["sprinter"] = ZombieRig.new()
	horde._dress(looks)
	horde.came.emit("sprinter")
	t.check(z.body == null and other.body != null, "his model came: he gets a new body")
	t.check(walker.body == null, "… and a walker that had to take the body of a runner gets his own")
	t.equal(horde.bodies.size(), 1, "the old one is gone")
	t.equal(horde.create(z.k, 0, z.specialist).look.id, "sprinter", "his own")
	t.equal(horde.create(z.k, 0).look.id, "thin_jaw", "an ordinary runner stays one")
	group.ways.free()
	horde.free()
	group.free()
	return true


## While the models load, a walker can have the body of a runner, whose skeleton has no clip of a walker.
func test_the_walk_of_a_stand_in() -> bool:
	var thin := ZombieRig.new()
	thin.clips = {"Idle1": [], "Crawl": [], "Run1": [], "Run2": []}
	t.equal(thin.gait("Walk1", ["Walk1", "Walk3", "Walk2"]), "Run1", "a walker in the body of a runner")
	t.equal(thin.gait("Walk1", ["Crawl"]), "Crawl", "… and on the ground")
	t.equal(thin.gait("Run2", ["Run1", "Run2"]), "Run2", "a runner keeps his own")
	var fat := ZombieRig.new()
	fat.clips = {"Idle1": [], "Crawl": [], "BellyWalk": []}
	t.equal(fat.gait("Run1", ["Run1"]), "BellyWalk", "a runner in the body of a fat one")
	return true


## A closed door before him: each skeleton has its place at the leaf, and a specialist has that of his family.
func test_at_a_door() -> bool:
	var doors: Script = load("res://zombies/doors.gd")
	for role: String in ZombieSpecialists.ROLES:
		var z := _spawn(role)
		var source: String = {"sprinter": "thin", "jumper": "thin", "frog": "thin", "sharkhead": "thin", "vomit": "fat", "gas": "fat",
			"chainsawhead": "avg", "incubus": "avg", "pinhead": "brute", "succubus": "fem", "witch": "fem"}[role]
		z.body = ZombieBody.new(z.k, {"id": role, "rig": role, "source": source, "h": 1.8}, ZombieRig.new())
		t.equal(doors.far_of(z), doors.FAR[source], role + " stands where his family does")
	return true


func test_one_role_label() -> bool:
	var roles := ZombieSpecialists.new()
	var a := _spawn("gas")
	var b := _spawn("vomit")
	b.id += 1
	roles.members.assign([a, b])
	for z in roles.members:
		z.body = ZombieBody.new(z.k, {"h": z.height()}, ZombieRig.new())
		z.body.visible = true
		z.draw = Vector3(-0.45 if z == a else 0.45, 0.0, -4.0)
	var eye := Vector3.UP * a.height() * 0.72
	var left := Vector3(-0.1, 0, -1).normalized()
	var right := Vector3(0.1, 0, -1).normalized()
	t.check(roles.aimed(eye, left, 200) == a, "aim at the carrier next to the spewer")
	t.check(roles.aimed(eye, Vector3(0.001, 0, -1).normalized(), 200) == a, "no flicker at the boundary")
	t.check(roles.aimed(eye, right, 200) == b, "a clear turn selects the spewer")
	b.body.visible = false
	t.check(roles.aimed(eye, Vector3.FORWARD, 200) == a, "an invisible body cannot win")
	t.check(roles.aimed(eye, left, 12) == null, "no label outside the radius")
	t.check(roles.aimed(eye, Vector3.BACK, 200) == null, "no label behind the viewer")
	a.mode = ZombieKinds.Mode.DEAD
	t.check(roles.aimed(eye, left, 200) == null, "a corpse cannot win")
	roles.members.clear()
	t.check(roles.aimed(eye, left, 200) == null, "an empty roster has no label")
	return true


## A face in front of the joint, halfway between two rows. Aiming at
## the shark's muzzle from the side misses the original human skull.
func test_aim() -> bool:
	var rig := ZombieRig.new()
	rig.clips = {"Idle1": [0, 2, 1.0, 1.0]}
	for bone: String in ZombieRig.LARGE:
		rig.rest.append(Vector3.ZERO)
	rig.rest[ZombieRig.LARGE.spine_02] = Vector3(0, 1.20, 0)
	rig.rest[ZombieRig.LARGE.neck_01] = Vector3(0, 1.48, 0)
	rig.rest[ZombieRig.LARGE.head] = Vector3(0, 1.64, 0)
	for frame in 2:
		for bone: String in ZombieRig.LARGE:
			var by := 0.36 if frame and bone == "head" else 0.0
			rig.poses.append_array(PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, by]))
	var look := {"id": "sharkhead", "source": "thin", "h": 1.8}
	var body := ZombieBody.new(_spawn("sharkhead").k, look, rig)
	# Warm the cache with the human head of the same size first.
	var normal := ZombieBody.new(body.kind, {"id": "thin_jaw", "h": 1.8}, rig)
	t.check(normal._span(1) < 0.72, "the usual head falls short of the end of the jaw")
	t.check(body._span(1) > 0.74, "the reach includes the tip of the muzzle and its radius")
	t.check(normal._span(1) < 0.72, "the usual head keeps its smaller reach")
	body.yaw = 0.0
	var from := Vector3(3.0, 1.64, -0.43)
	body.pose("Idle1", 0.0)
	t.check(body.raycast(from, Vector3.LEFT, 5.0).is_empty(), "the snout has yet to reach this point")
	body.pose("Idle1", 0.5)
	var seen := {"to": body.transform(), "mix": body.mix(), "lost": 0}
	t.equal(body.raycast(from, Vector3.LEFT, 5.0).get("part"), "head", "at the muzzle")
	t.check(body.raycast(from, Vector3.LEFT, 2.0).is_empty(), "out of range")
	var end := {"to": seen.to, "mix": PackedFloat32Array([1, 1, 0, 0]), "lost": 0}
	t.equal(body.raycast(Vector3(3.0, 1.61, -0.72), Vector3.LEFT, 5.0, end).get("part"), "head", "on the far edge of the muzzle")
	body.lost = ZombieKinds.HEAD
	t.check(body.raycast(from, Vector3.LEFT, 5.0).is_empty(), "after the cut")
	t.equal(body.raycast(from, Vector3.LEFT, 5.0, seen).get("part"), "head", "at the earlier pose")
	var owner := _spawn("sharkhead")
	owner.body = body
	body.lost = 0
	t.equal(ZombieSpecialists.outlet(owner, Vector3.ZERO), Vector3.ZERO, "the mesh has yet to draw")
	body.posed = true
	var teeth := ZombieSpecialists.outlet(owner, Vector3.ZERO)
	t.check(teeth.distance_to(Vector3(0.031, 1.602, -0.53)) < 0.001, "the teeth follow the head half way between two poses")
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var effects := Effects.new(world)
	rig.clips.Bite = [0, 2, 1.0, 1.0]
	rig.meta = {"Bite": {"hit": 0.5}}
	body.pose("Bite", 0.47)
	ZombieSpecialists.strike(owner, 0.37, effects)
	t.check(effects.emitted.is_empty(), "no drops before the jaws close")
	body.pose("Bite", 0.5)
	ZombieSpecialists.strike(owner, 0.47, effects)
	t.check(effects.emitted.size() == 1 and effects.emitted[0].p.distance_to(teeth) < 0.001, "the drops start on the teeth on the hit frame")
	body.pose("Bite", 0.63)
	ZombieSpecialists.strike(owner, 0.5, effects)
	t.equal(effects.emitted.size(), 1, "the next frame sends no second burst")
	owner.lost = ZombieKinds.HEAD
	ZombieSpecialists.strike(owner, 0.1, effects)
	t.equal(effects.emitted.size(), 1, "no spray after a cut")
	world.free()
	return true


func test_boss_caption() -> bool:
	var group = load("res://zombies/zombies.gd").new()
	var wave := {"st": "wave", "boss": [13.0]}
	var hud := load("res://hud/hud.gd")
	var causes := ["sprinter", "jumper", "frog", "vomit", "gas", "sharkhead", "chainsawhead", "pinhead", "succubus", "incubus", "witch"]
	var previous := I18n.language
	for choice: Array in I18n.LANGS:
		I18n.language = choice[0]
		for role: String in ZombieSpecialists.ROLES:
			t.check(I18n._texts[choice[0]].has(_spawn(role).title_key()), choice[0] + " " + role)
		for i in causes.size():
			var actor := _spawn(causes[i])
			t.equal(hud.cause(241 + i), {"text": I18n.text(actor.title_key())}, choice[0] + " death by " + actor.specialist)
		t.check(I18n._texts[choice[0]].has("z.fumes"), "poison is named in " + choice[0])
		t.equal(hud.cause(252), {"text": I18n.text("z.fumes")}, "death by fumes")
		t.equal(hud.cause(240), {"text": I18n.text("z.acid")}, "ordinary acid")
		t.equal(ZombieKinds.killer(253), "", "unassigned cause")
		group.all[13] = _spawn("pinhead")
		var title := I18n.text("z.special.pinhead")
		t.equal(group.bosses(wave)[0].name, title, "the giant has its own bar")
		group.all.erase(13)
		t.equal(group.bosses(wave)[0].name, title, "its name stays on the empty bar")
		group.all[13] = _spawn("", ZombieKinds.BRUTE)
		t.equal(group.bosses(wave)[0].name, I18n.text("z.brute"), "ordinary siege")
	I18n.language = previous
	group.ways.free()
	group.free()
	return true


func test_chase() -> bool:
	var runner := _spawn("sprinter")
	t.equal(ZombieSpecialists.speed(runner, 12.0), 4.6, "no burst without sight")
	runner.sees = true
	t.equal(ZombieSpecialists.speed(runner, 12.0), 9.2, "burst in the open")
	t.equal(ZombieSpecialists.stride(runner, 9.2), "Run2", "burst visible on the other page")
	runner.special -= 1.5
	t.equal(ZombieSpecialists.speed(runner, 7.0), 4.6, "breather after a burst")
	runner.special = 0.0
	t.equal(ZombieSpecialists.speed(runner, 1.0), 4.6, "no burst at arm's length")
	var shark := _spawn("sharkhead")
	t.equal(ZombieSpecialists.speed(shark, 10.0), 3.9, "no frenzy at full strength")
	shark.hp = shark.most / 2.0
	t.equal(ZombieSpecialists.speed(shark, 10.0), 6.8, "frenzy after a wound")
	t.equal(shark.kind.attacks, ["Bite"], "shark attacks mouth first")
	t.equal(_spawn("pinhead").kind.charge, 9.4, "charge of the large boss")
	for role: String in ["gas", "vomit", "chainsawhead", "incubus", "witch"]:
		var walker := _spawn(role)
		t.equal(ZombieSpecialists.stride(walker, walker.kind.speed * 2.1), "Run1", role + " runs in from the field")
		walker.gait = "Run1"
		t.equal(ZombieSpecialists.stride(walker, walker.kind.speed * 1.2), "Run1", role + " keeps its run after a small slowdown")
		t.equal(ZombieSpecialists.stride(walker, walker.kind.speed), walker.walk, role + " returns to its walk nearby")
	var rig := ZombieRig.new()
	rig.clips = {"Run1": [0, 25, 0.8, 30], "Run2": [25, 19, 0.6, 30]}
	rig.meta = {"Run1": {"speed": 4.694}, "Run2": {"speed": 5.306}}
	var body := ZombieBody.new(runner.k, {"h": 1.75}, rig)
	body.loop("Run1")
	var before := body.base
	before.time = 0.37
	ZombieSpecialists.gait(body, "Run2", 1.62)
	t.check(is_equal_approx(body.base.time / body.base.length, before.time / before.length), "same foot on the floor at the start of the burst")
	body.advance(0.054)
	t.check(is_equal_approx(body.base.time / body.base.length, before.time / before.length), "feet stay together in the fade")
	return true


func test_shoulder() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var brain := Arena.new(world, null, Effects.new(world))
	var sent: Array[Dictionary] = []
	brain.says.connect(func(event: Dictionary) -> void: sent.append(event))
	for point: Vector3 in [Vector3(1.15, 0, -0.75), Vector3(0, 0, 0.85)]:
		var miss := _spawn("pinhead")
		brain.prey.feet = point
		brain._ram(miss, Vector3.FORWARD, 2.6)
		brain._charge(miss, 1.0 / 30.0, true, point.length())
		t.equal(miss.mode, ZombieKinds.Mode.CHARGE, "the giant runs past")
		t.check(not miss.hit_one and sent.is_empty(), "a sidestep or a step behind evades the blow")
	brain.prey.feet = Vector3.FORWARD * 1.72
	brain.closed = true
	var door := _spawn("pinhead")
	brain._ram(door, Vector3.FORWARD, 2.6)
	brain._charge(door, 1.0 / 30.0, true, 1.72)
	t.check(not door.hit_one and sent.is_empty(), "the giant cannot hit through a door")
	brain.closed = false
	var z := _spawn("pinhead")
	brain._ram(z, Vector3.FORWARD, 2.6)
	brain._charge(z, 1.0 / 30.0, true, 1.72)
	t.equal(sent, [{"t": "zhit", "z": 13, "id": 1, "a": ZombieKinds.Attack.SLAM}], "one shoulder hit")
	t.equal(z.mode, ZombieKinds.Mode.STAGGER, "the giant recoils")
	t.check(z.hit_one and z.velocity.length() < 1.7 and z.cooldown > z.time, "no pass through the eye or instant second hit")
	for i in 23:
		brain.think(z, 1.0 / 30.0)
	t.check(z.position.distance_to(brain.prey.feet) >= z.kind.gap and sent.size() == 1, "the giant slides to a stop before the player")
	# From a little beyond contact it used to cover almost another metre
	# in one long step, then slide a third of a metre while staggering.
	for h: float in [1.0 / 60.0, 1.0 / 30.0, 0.1]:
		var dodge := _spawn("pinhead")
		brain.prey.feet = Vector3(1.2, 0, -1.6)
		brain._ram(dodge, Vector3.FORWARD, 2.6)
		brain._charge(dodge, h, true, brain.prey.feet.length())
		t.check(not dodge.hit_one and is_equal_approx(dodge.velocity.length(), 9.4), "a sidestep leaves the course clear")
		for distance: float in [1.901, 2.14, 2.55, 2.83, 4.12]:
			brain.prey.feet = Vector3.FORWARD * distance
			var ram := _spawn("pinhead")
			brain._ram(ram, Vector3.FORWARD, 2.6)
			sent.clear()
			for i in 30:
				brain._charge(ram, h, true, ram.position.distance_to(brain.prey.feet))
				if ram.hit_one:
					break
			t.check(ram.hit_one and sent.size() == 1, "one hit from %.3f m at %.0f Hz" % [distance, 1.0 / h])
			for i in int(0.82 / h):
				brain.think(ram, h)
			var gap := ram.position.distance_to(brain.prey.feet)
			t.check(gap >= ram.kind.gap - 0.001 and gap < 1.9, "giant stops at %.3f m at %.0f Hz" % [gap, 1.0 / h])
	brain.prey.feet = Vector3.FORWARD * 1.72
	var ordinary := _spawn("", ZombieKinds.BRUTE)
	brain._ram(ordinary, Vector3.FORWARD, 2.6)
	brain._charge(ordinary, 1.0 / 30.0, true, 1.72)
	t.check(ordinary.hit_one and ordinary.mode == ZombieKinds.Mode.CHARGE, "the ordinary Brute continues his charge")
	world.free()
	return true


func test_contact_distance() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var effects := Effects.new(world)
	var brain := Arena.new(world, null, effects)
	brain.doors = ZombieDoors.new(world, effects)
	var sent: Array[Dictionary] = []
	brain.says.connect(func(event: Dictionary) -> void: sent.append(event))
	# Run the final approach and the entire wind-up at several tick rates.
	for role: String in ZombieSpecialists.ROLES:
		for h: float in [1.0 / 60.0, 1.0 / 30.0, 0.1]:
			var z := _spawn(role)
			z.sees = true
			z.velocity = Vector3.FORWARD * 9.2
			var reach: float = z.kind.reach
			var gap: float = z.kind.gap
			brain.prey.feet = Vector3.FORWARD * (reach - 0.02)
			brain._walk(z, h, brain.prey.feet, reach - 0.02, 0.0, reach)
			t.check(z.position.distance_to(brain.prey.feet) >= gap - 0.001, role + " brakes before the lens")
			sent.clear()
			brain.attack(z)
			for i in 120:
				if z.attack.is_empty() or z.attack.done:
					break
				brain._strike(z, h, true, z.position.distance_to(brain.prey.feet), 0.0)
			var away := z.position.distance_to(brain.prey.feet)
			t.check(away >= gap - 0.001 and away <= reach, role + " stops at the body")
			t.check(sent.size() == 2 and sent.back().t == "zhit", role + " hits once")
	brain.doors.free()
	world.free()
	return true


func test_takeoff() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var brain := Arena.new(world, null, Effects.new(world))
	var target := Vector3(0, 0, -4)
	brain.prey.feet = target
	var sent: Array[Dictionary] = []
	brain.says.connect(func(event: Dictionary) -> void: sent.append(event))
	var torn := _spawn("frog")
	torn.sees = true
	torn.special = 0.0
	torn.lost = ZombieKinds.LEG_L
	t.check(not brain._special(torn, target, 4.0, true), "a frog with a severed calf has to crawl")
	brain.ceiling = 3.0
	var high := _spawn("jumper")
	high.sees = true
	high.special = 0.0
	t.check(not brain._special(high, target, 4.0, true), "no head through a low ceiling")
	t.equal(high.special, 0.0, "a blocked jump saves its cooldown")
	for role: String in ["frog", "jumper"]:
		var z := _spawn(role)
		z.sees = true
		z.special = 0.0
		t.check(brain._special(z, target, 4.0, true), role + " takes off")
		t.equal(z.mode, ZombieKinds.Mode.AIR, "the leap is a real move")
		var half: float = z.hop.dur / 2.0
		brain._fly(z, half, false, 4.0)
		t.check(is_equal_approx(z.position.y, 0.89 if role == "frog" else 1.85), role + " at the apex")
		sent.clear()
		brain._fly(z, half, true, 2.0)
		t.check(is_equal_approx(z.position.distance_to(target), z.kind.gap), role + " lands in reach")
		t.check(sent.size() == 1 and sent.back().a == ZombieKinds.Attack.LEAP, role + " lands a hit on the last step")
		t.check(not brain._special(z, target, 4.0, true), role + " cannot jump twice at once")
		t.check(z.landing >= 0.25, role + " settles before chasing")
		z.landed = true
		brain.think(z, 0.16)
		t.check(z.velocity.is_zero_approx() and z.landing > 0.0, role + " keeps both feet planted on impact")
		brain.ceiling = INF
	world.free()
	return true


func test_flight_clock() -> bool:
	var rig := ZombieRig.new()
	rig.clips = {"Leap": [0, 25, 0.8, 30], "LeapLand": [25, 31, 1.0, 30], "Run1": [56, 25, 0.8, 30]}
	for role: String in ["frog", "jumper"]:
		var z := _spawn(role)
		z.body = ZombieBody.new(z.k, {"h": 1.75}, rig)
		ZombieSpecialists.fly(z, 0.025, false)
		t.equal(z.body.base.time, 0.0, role + " starts at takeoff")
		var half := sqrt(2.0 * float(z.kind.apex) / ZombieBrain.GRAVITY)
		ZombieSpecialists.fly(z, half, false)
		z.body.advance(half)
		t.check(is_equal_approx(z.body.base.time, 0.4), role + " apex of a remote leap")
		ZombieSpecialists.fly(z, half * 1.2, false)
		t.check(z.body.base.time > 0.79 and z.body.base.time < 0.8, role + " waits for the landing packet")
		z.hop = {"t": 0.25}
		ZombieSpecialists.fly(z, half, true)
		t.check(is_equal_approx(z.body.base.time, 0.2), role + " owner follows the actual flight")
		z.body.play("LeapLand", 1.0, 0.05)
		ZombieSpecialists.gait(z.body, "Run1", 0.9)
		t.check(z.body.shot != null, "late movement cannot skip the impact")
		z.body.advance(0.25)
		ZombieSpecialists.gait(z.body, "Run1", 0.35)
		t.check(z.body.shot != null, "finish the landing over a stationary loop")
		ZombieSpecialists.gait(z.body, "Run1", 0.85)
		t.check(z.body.shot == null, "begin a stride when the actor starts to run")
	return true


func test_motor() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var effects := Effects.new(world)
	var visuals := ZombieSpecialists.new()
	var a := _spawn("chainsawhead")
	var b := _spawn("chainsawhead")
	b.id = 14
	a.draw = Vector3.RIGHT * 32.0
	b.draw = Vector3.LEFT * 12.0
	b.mode = ZombieKinds.Mode.HIDDEN
	visuals.members.assign([a, b, _spawn("gas")])
	visuals.hear(effects)
	t.check(effects.played.is_empty(), "hidden and distant saws stay quiet")
	a.draw = Vector3.RIGHT * 9.0
	b.mode = ZombieKinds.Mode.WALK
	visuals.hear(effects)
	var first := effects.motor
	t.equal(effects.played, ["saw_idle_loop"], "the nearest saw warns of its approach")
	t.check(first.at.x == a.draw.x and first.at.y > 1.0, "the engine is at head level")
	var idle := first.speed
	a.draw.x = 12.4
	a.attack = {"a": ZombieKinds.Attack.BITE}
	visuals.hear(effects)
	t.check(effects.motor == first and is_equal_approx(first.at.x, 12.4), "small changes keep the same source")
	t.check(first.speed > idle, "the engine revs for the strike")
	a.lost = ZombieKinds.HEAD
	b.lost = ZombieKinds.LEG_L
	visuals.hear(effects)
	t.check(first.stopped and effects.motor.at.x < 0.0 and effects.motor.at.y < 0.8, "a severed saw falls silent and the crawling one takes over")
	var full := effects.motor.volume
	b.draw.x = -27.0
	visuals.hear(effects)
	t.check(effects.motor.volume > 0.0 and effects.motor.volume < full, "the warning fades over the final metres")
	b.hp = 0.0
	visuals.hear(effects)
	t.check(effects.motor.stopped, "death stops the engine")
	b.hp = 1.0
	visuals.hear(effects)
	visuals.clear()
	t.check(effects.motor.stopped, "leaving the siege stops the engine")
	world.free()
	return true


func test_cloud_expiry() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var effects := Effects.new(world)
	var visuals := ZombieSpecialists.new()
	visuals.fumes(Vector3.ZERO, 3.6, 3.0, 26.0)
	visuals.step(0.125, effects)
	t.equal(visuals.clouds[0].left, 2.875, "use the time left in the greeting before the first snapshot")
	effects.emitted.clear()
	visuals.step(0.2, effects, 25.75)
	t.equal(visuals.clouds[0].left, 0.25, "match the server clock even when the frame took longer than its delta")
	t.check(not effects.emitted.is_empty(), "the cloud still warns until it expires")
	for puff: Dictionary in effects.emitted:
		t.check(puff.life <= 0.25, "the last puff ends with the server cloud")
	visuals.step(0.02, effects, 25.7)
	t.equal(visuals.clouds[0].left, 0.25, "a clock correction cannot extend a cloud")
	visuals.step(0.01, effects, 26.0)
	t.check(visuals.clouds.is_empty() and effects.hiss.stopped, "stop at the server expiry")
	effects.emitted.clear()
	visuals.fumes(Vector3.ZERO, 3.6, 1.0, 31.0)
	visuals.step(0.01, effects, 31.1)
	t.check(visuals.clouds.is_empty() and effects.emitted.is_empty(), "a late packet for an expired cloud produces no smoke")
	t.equal(effects.played.size(), 1, "an expired cloud has no sound")
	world.free()
	return true


func test_special_attacks() -> bool:
	var world := World.new()
	(t as SceneTree).root.add_child(world)
	var effects := Effects.new(world)
	var brain := Arena.new(world, null, effects)
	var sent: Array[Dictionary] = []
	var acid: Array[Vector3] = []
	brain.says.connect(func(event: Dictionary) -> void: sent.append(event))
	brain.spits.connect(func(_from: Vector3, velocity: Vector3) -> void: acid.append(velocity))
	for role: String in ["gas", "vomit", "witch", "incubus"]:
		var z := _spawn(role)
		z.sees = true
		z.special = 0.0
		var distance := 3.5 if role == "gas" else 10.0
		brain.prey.feet = Vector3.FORWARD * distance
		t.check(brain._special(z, brain.prey.feet, distance, true), role + " winds up")
		t.equal(sent.back().t, "zatk", role + " starts with an attack")
		t.check(not brain._special(z, brain.prey.feet, distance, true), role + " has a cooldown")
		if role in ["witch", "incubus"]:
			t.equal(z.attack.a, ZombieKinds.Attack.SCREAM, role + " calls")
		else:
			t.equal(z.attack.a, ZombieKinds.Attack.SPIT, role + " spits")
			brain._spit(z)
			t.equal(sent.back().t, "zspit", role + " releases")
			t.equal(acid.size(), 0 if role == "gas" else 1, "only vomit makes an acid projectile")
	var visuals := ZombieSpecialists.new()
	visuals.fumes(Vector3.ZERO, 3.6, 5.0)
	visuals.step(0.1, effects)
	t.equal(effects.emitted.size(), 11, "seven billows and four clusters of droplets")
	t.equal(effects.played, ["smoke_loop"], "a nearby cloud has a warning hiss")
	for puff: Dictionary in effects.emitted:
		t.check(puff.p.length() <= 3.6, "each puff starts inside the danger zone")
	visuals.step(5.0, effects)
	t.check(visuals.clouds.is_empty(), "the cloud ends on time")
	t.check(effects.hiss.stopped, "the hiss stops when the cloud expires")
	visuals.fumes(Vector3.ZERO, 3.6, 5.0)
	visuals.step(0.1, effects)
	visuals.step(0.2, effects)
	t.equal(effects.played.size(), 2, "one loop per cloud")
	visuals.clear()
	t.check(effects.hiss.stopped, "leaving the siege stops a live loop")
	effects.emitted.clear()
	visuals.fumes(Vector3.RIGHT * 120.0, 3.6, 5.0)
	visuals.step(0.1, effects)
	t.check(effects.emitted.is_empty(), "a distant cloud costs no particles")
	t.equal(effects.played.size(), 2, "the distant cloud is silent")
	for role: String in ["gas", "vomit"]:
		var carrier := _spawn(role)
		carrier.yaw = 0.8
		ZombieSpecialists.wind_up(carrier, ZombieKinds.Attack.SPIT, Vector3.ZERO, effects)
		var direction: Vector3 = effects.emitted.back().dir
		t.check(direction.is_normalized() and direction.y < 0.0, role + " has a unit cone axis")
	var wounded := _spawn("succubus")
	ZombieSpecialists.mend(wounded, 95, effects)
	t.equal(wounded.hp, 95.0, "healing follows server HP")
	ZombieSpecialists.mend(wounded, 110, effects)
	t.equal(wounded.hp, 100.0, "no overheal")
	var healer := _spawn("incubus")
	healer.draw = Vector3(3.0, 0.4, -2.0)
	effects.emitted.clear()
	ZombieSpecialists.mend(wounded, 89, effects, healer)
	t.equal(effects.emitted.size(), 7, "three groups of sparks and a flash")
	t.equal(effects.lights.back(), "z_mend", "the recipient catches the warm light")
	for group: Dictionary in effects.emitted:
		if group.has("v"):
			var at: Vector3 = group.p + group.v * group.life + Vector3.DOWN * (4.905 * group.life ** 2)
			t.check(at.distance_to(wounded.draw + Vector3.UP * wounded.height() * 0.6) < 0.001, "the arc ends on the recipient")
	wounded.draw = Vector3.RIGHT * 100.0
	effects.emitted.clear()
	ZombieSpecialists.mend(wounded, 99, effects, healer)
	t.equal(wounded.hp, 99.0, "a distant heal still counts")
	t.check(effects.emitted.is_empty(), "a distant heal costs no particles")
	world.free()
	return true


## A long, narrow object hits the slope at a corner. Exercise the same
## packed mesh and spin code as a severed saw without the optional pack.
func test_bounce() -> bool:
	var box := BoxMesh.new()
	box.size = Vector3(0.13, 0.18, 0.74)
	var a := box.get_mesh_arrays()
	var pack := Pack.new()
	var entry := {"centre": [0.0, 0.0, 0.0]}
	for key: String in ["pos", "nor", "uv", "tan", "idx"]:
		var slot: int = {"pos": Mesh.ARRAY_VERTEX, "nor": Mesh.ARRAY_NORMAL,
			"uv": Mesh.ARRAY_TEX_UV, "tan": Mesh.ARRAY_TANGENT, "idx": Mesh.ARRAY_INDEX}[key]
		var bytes: PackedByteArray = a[slot].to_byte_array()
		entry[key] = [pack._data.size(), bytes.size()]
		pack._data.append_array(bytes)
	entry.support = entry.pos
	var part := SpecialistPiece.new(pack, entry, ShaderMaterial.new())
	for dt: float in [1.0 / 60.0, 0.04, 0.08]:
		var g := ZombieHorde.Gib.new()
		g.at.origin.y = 1.8
		g.velocity = Vector3(1.7, 1.3, -0.61)
		g.turn = Vector3(3.2, 2.0, -0.7)
		g.surface = Plane(Vector3(0.1, 1, -0.08).normalized(), 0.0)
		var bounced := false
		for i in int(5.0 / dt):
			bounced = part.move(g, dt) or bounced
			if g.still:
				break
		t.check(g.still and bounced, "hit the ground and came to rest")
		var gap := INF
		for v in part.vertices:
			gap = minf(gap, g.surface.distance_to(g.at * v))
		t.check(absf(gap) < 0.0001, "the lowest point touches the slope")
	return true
