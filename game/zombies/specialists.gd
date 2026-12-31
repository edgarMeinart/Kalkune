class_name ZombieSpecialists
extends RefCounted
## The specialists of the great siege. The server chooses a role. Keep the ten wire
## families and the original dictionaries intact for ordinary arrivals.

## gap is the distance from the root to the player at contact, in metres.
## Allow for the muzzle, teeth or fingertips at full extension and the
## front of the player's capsule. The server still uses reach.
const ROLES := {
	"sprinter": {"family": 1, "speed": 4.6, "burst": 9.2, "reach": 1.4, "gap": 1.33, "cd": 0.9, "rate": 1.24, "walk": ["Run1"]},
	"jumper": {"family": 5, "speed": 4.3, "reach": 1.8, "gap": 1.33, "cd": 1.6, "from": 3.2, "to": 9.5, "apex": 1.85, "jump_gap": 4.7},
	"frog": {"family": 5, "speed": 3.3, "reach": 1.6, "gap": 1.19, "cd": 1.1, "from": 1.85, "to": 5.4, "apex": 0.89, "jump_gap": 1.75, "walk": ["Run1"], "attacks": ["Bite"]},
	"vomit": {"family": 2, "speed": 1.65, "reach": 1.7, "gap": 1.31, "cd": 2.0, "rate": 1.0, "spit": 5.0, "from": 3.0, "to": 18.0},
	"gas": {"family": 2, "speed": 1.9, "reach": 1.7, "gap": 1.31, "cd": 2.1, "rate": 1.0, "spit": 8.3, "from": 0.0, "to": 4.7},
	"sharkhead": {"family": 1, "speed": 3.9, "frenzy": 6.8, "reach": 1.95, "gap": 1.31, "cd": 1.55, "walk": ["Run1"], "attacks": ["Bite"]},
	"chainsawhead": {"family": 0, "speed": 2.65, "reach": 2.05, "gap": 1.66, "cd": 1.2, "walk": ["Walk2"], "attacks": ["Bite"]},
	"pinhead": {"family": 7, "speed": 2.6, "charge": 9.4, "reach": 2.45, "gap": 1.6, "cd": 2.3, "attacks": ["Slam"]},
	"succubus": {"family": 1, "speed": 4.45, "reach": 1.65, "gap": 1.13, "cd": 1.65, "walk": ["Run2"], "attacks": ["Bite"]},
	"incubus": {"family": 0, "speed": 2.9, "reach": 1.75, "gap": 1.36, "cd": 1.8, "walk": ["Walk3"], "scream": 12.5},
	"witch": {"family": 6, "speed": 2.25, "reach": 1.6, "gap": 1.21, "cd": 1.8, "walk": ["Walk1"], "scream": 16.0},
}


# Capsule ends in metres relative to the head joint in the bind pose of
# each sculpt. The muzzle, gills, pump case and visor can take a head hit.
# Keep the horns, saw bar, pins, leaf crown and wing tips out of the skull.
const SKULLS := {
	"sprinter": [Vector3(0.021, 0.006, 0.053), Vector3(0.021, 0.071, 0.053), 0.091],
	"jumper": [Vector3(-0.02, 0.004, 0.048), Vector3(-0.02, 0.057, 0.053), 0.09],
	"frog": [Vector3(0, -0.035, 0.109), Vector3(0, 0.003, 0.16), 0.148],
	"vomit": [Vector3(0, -0.015, 0.06), Vector3(0, 0.058, 0.055), 0.103],
	"gas": [Vector3(0, 0.023, 0.028), Vector3(0, -0.012, 0.157), 0.118],
	"sharkhead": [Vector3(-0.025, 0.0, 0.033), Vector3(-0.009, -0.03, 0.253), 0.135],
	"chainsawhead": [Vector3(0.029, 0.003, 0.013), Vector3(0.023, 0.025, 0.117), 0.154],
	"pinhead": [Vector3(-0.006, -0.011, 0.051), Vector3(-0.006, 0.038, 0.047), 0.064],
	"succubus": [Vector3(0.016, 0.003, 0.043), Vector3(0.016, 0.061, 0.027), 0.083],
	"incubus": [Vector3(0, 0.0, 0.052), Vector3(0, 0.054, 0.039), 0.095],
	"witch": [Vector3(0.006, 0.003, 0.05), Vector3(0.006, 0.064, 0.04), 0.092],
}


## Locations on the near meshes in metres from the rest head joint.
## The tip of the bar is much farther out than the engine under it.
const OUTLETS := {
	"chainsawhead": Vector3(0.014, 0.356, 0.725),
	"gas": Vector3(-0.006, -0.05, 0.257),
	"vomit": Vector3(0.018, -0.095, 0.156),
	"sharkhead": Vector3(-0.031, -0.038, 0.35),
	"frog": Vector3(0.008, -0.094, 0.251),
}


## A page can receive the attack before its copy of the rig is loaded.
static func outlet(z: Zombie, fallback: Vector3) -> Vector3:
	var body := z.body
	if not body or not body.posed or not OUTLETS.has(z.specialist):
		return fallback
	return body.transform() * body._local("head", body.mix(), OUTLETS[z.specialist])


## Use the two ends of the sculpted head on the same pair of poses as
## the visible skin. Stop the chest at the collar, even on a large carrier.
static func upper_body(body: ZombieBody, from: Vector3, way: Vector3, far: float, to: Transform3D, mix_: PackedFloat32Array, lost: int) -> Dictionary:
	var p := body.parts[1]
	var a := to * body._local(p.a, mix_)
	var b := to * body._local(p.b, mix_)
	b = b.move_toward(a, maxf(0.0, p.r - ZombieRig.STUMPS[0] * body.size))
	var chest := Actor.ray_capsule(from, way, a, b, p.r)
	if not body.gone("head", lost):
		var face: Array = SKULLS[body.look.id]
		a = to * body._local("head", mix_, face[0])
		b = to * body._local("head", mix_, face[1])
		var hit := Actor.ray_capsule(from, way, a, b, face[2])
		if hit >= 0.0 and hit <= far and (chest < 0.0 or hit < chest):
			return {"part": "head", "position": from + way * hit, "dist": hit}
	if chest >= 0.0 and chest <= far:
		return {"part": "chest", "position": from + way * chest, "dist": chest}
	return {}


static func accepts(id: String, family: int) -> bool:
	return ROLES.has(id) and ROLES[id].family == family


## Only the owner simulates a burst. The other pages choose the gait
## from the measured speed so they can also enter halfway through it.
static func speed(z: Zombie, distance: float) -> float:
	if z.specialist == "sprinter":
		if z.special <= 0.0 and z.sees and distance > 3.0:
			z.special = 5.4
		if z.special > 4.0:
			return z.kind.burst
	elif z.specialist == "sharkhead" and z.hp * 2 <= z.most:
		return z.kind.frenzy
	return z.kind.speed


static func stride(z: Zombie, speed_now: float) -> String:
	if z.specialist in ["sprinter", "sharkhead"] and speed_now > 5.3:
		return "Run2"
	# Five walkers hurry at 2.1 times their normal pace in the fields.
	# Avoid switching back and forth during turns or between network poses.
	if not z.kind.has("run") and not z.boss():
		if speed_now > z.kind.speed * (1.13 if z.gait == "Run1" else 1.32):
			return "Run1"
	return z.walk


## The left foot lands at zero on every upright gait. Match the planted
## foot across a speed change and keep the two clocks together in the fade.
static func gait(body: ZombieBody, clip: String, rate: float) -> void:
	body.leave_landing(rate)
	var old := body.base
	if old and old.clip != clip and clip != "Crawl" and old.clip != "Crawl" and body.info(old.clip).has("speed"):
		body.loop(clip, rate, 0.11)
		body.base.time = (old.time / old.length) * body.base.length
		old.rate = rate * old.length / body.base.length
	else:
		body.loop(clip, rate)


## The apex fixes the flight time even on a page that receives only snapshots.
static func fly(z: Zombie, delta: float, owner: bool) -> void:
	var duration := sqrt(8.0 * float(z.kind.apex) / ZombieBrain.GRAVITY)
	z.body.flight(z.hop.get("t", -1.0) if owner else -1.0, delta, duration)


## A crowd has one role label. Keep the current one through small
## changes of aim between two adjacent heads. A clear turn wins at once.
## Only add and _drop change this list. Clear the effects between waves
## without discarding a live body that has yet to leave the field.
var members: Array[Zombie] = []
var _focused := -1


func aimed(eye: Vector3, forward: Vector3, range_squared: float) -> Zombie:
	var chosen: Zombie
	var best := -INF
	for z in members:
		if not z.body or not z.body.visible or z.hp <= 0.0 or z.mode in [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.DEAD, ZombieKinds.Mode.RISE]:
			continue
		var distance := z.draw.distance_squared_to(eye)
		if distance >= range_squared:
			continue
		var chest := z.draw + Vector3.UP * (0.45 if z.crawls() else z.height() * 0.72)
		var aim := forward.dot(eye.direction_to(chest))
		if aim <= 0.982:
			continue
		var score := aim - 0.00008 * sqrt(distance) + (0.0005 if z.id == _focused else 0.0)
		if score > best:
			best = score
			chosen = z
	_focused = chosen.id if chosen else -1
	return chosen


## Clouds are visual only on this page. The server decides whom they hurt.
var clouds: Array[Dictionary] = []
var _saw: Object
var _loudest := -1


func _quiet() -> void:
	if _saw:
		_saw.stop(0.18)
		_saw = null
	_loudest = -1


## One motor per listener. Leave a metre of slack so that two saws
## running side by side do not throw the sound from left to right.
func hear(fx: ZombieEffects) -> void:
	var ears := fx.ears()
	var nearest: Zombie
	var head := Vector3.ZERO
	var limit := 28.0
	for z in members:
		if z.specialist != "chainsawhead" or z.hp <= 0.0 or z.lost & ZombieKinds.HEAD:
			continue
		if z.mode in [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.DEAD, ZombieKinds.Mode.RISE]:
			continue
		var at := z.draw + Vector3.UP * z.height() * (0.25 if z.crawls() else 0.88)
		var distance := ears.distance_to(at) - (1.0 if z.id == _loudest else 0.0)
		if distance < limit:
			nearest = z
			limit = distance
			head = at
	if not nearest:
		_quiet()
		return
	if nearest.id != _loudest:
		_quiet()
	if nearest.body and nearest.body.posed:
		head = nearest.body.joint("head")
	if not _saw:
		_saw = fx.engine("saw_idle_loop", head)
	if _saw:
		_loudest = nearest.id
		_saw.move(head, 0.1)
		_saw.gain(0.53 * (1.0 - smoothstep(21.0, 29.0, ears.distance_to(head))))
		# Only the owner runs the attack clock. A listener sees its clip.
		var cutting := nearest.body and nearest.body.shot and nearest.body.shot.clip in ["Bite", "CrawlAttack"]
		_saw.rate(1.17 if cutting or nearest.attack else 0.81)


func fumes(at: Vector3, radius: float, seconds: float, until := INF) -> void:
	clouds.append({"at": at, "r": radius, "left": seconds, "until": until, "next": 0.0, "phase": 0.0, "hiss": null})


func clear() -> void:
	_focused = -1
	_quiet()
	for c: Dictionary in clouds:
		if c.hiss:
			c.hiss.stop(0.18)
	clouds.clear()


func step(delta: float, fx: ZombieEffects, now := INF) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		var c := clouds[i]
		# A frame can stall during the join. The server clock is shared
		# by all viewers as soon as the first snapshot has arrived.
		if is_finite(now) and is_finite(c.until):
			c.left = minf(c.left, c.until - now)
		else:
			c.left -= delta
		if c.left <= 0.0:
			if c.hiss:
				c.hiss.stop(0.25)
			clouds.remove_at(i)
			continue
		c.next -= delta
		if c.next > 0.0:
			continue
		c.next = 0.13
		var distance := fx.ears().distance_squared_to(c.at)
		if distance > 64.0 * 64.0:
			continue
		if not c.hiss and distance < 28.0 * 28.0:
			c.hiss = fx.voice("smoke_loop", c.at, {"loop": true, "rate": 0.78, "volume": 0.62, "fade": 0.25})
		c.phase += 0.67
		# Low sulphur rolls at the rim and a higher column over the source.
		# Luminous droplets mark the edge above tall grass and after dark.
		for j in 7:
			var a: float = c.phase + TAU * j / 7.0
			var axis := Vector3(cos(a), 0.0, sin(a))
			var rim := j % 2 == 0
			var puff: Vector3 = c.at + axis * c.r * (0.82 if rim else 0.34)
			fx.particles({"n": 1, "p": puff + Vector3.UP * 0.36, "v": Vector3.UP * (0.56 if rim else 1.04) + axis * 0.17,
				"spread": 0.23, "tile": ZombieEffects.Tile.SMOKE_BOOK, "color": 0xd8e247 if rim else 0x8db42a,
				"alpha": 0.49, "size": [0.89, 1.83 if rim else 2.16], "life": minf(1.48, c.left),
				"drag": 0.45, "jitter": 0.21, "spin": 1.4})
			if rim:
				fx.particles({"n": 2, "p": puff + Vector3.UP * 0.5, "v": Vector3.UP * 0.58,
					"spread": 0.29, "tile": ZombieEffects.Tile.SPARK, "color": 0xe7fb66, "additive": true,
					"alpha": 0.75, "size": [0.044, 0.014], "life": minf(1.15, c.left), "jitter": 0.22})


## Three groups follow the same arc to the recipient. Each has a different
## flight time. Their velocity compensates for gravity at the end of the arc.
static func mend(z: Zombie, hp: int, fx: ZombieEffects, source: Zombie = null) -> void:
	z.hp = minf(z.most, hp)
	var chest := z.draw + Vector3.UP * z.height() * 0.6
	if chest.distance_squared_to(fx.ears()) > 64.0 * 64.0:
		return
	var ahead := Vector3(-sin(z.yaw), 0.0, -cos(z.yaw))
	fx.flash(chest + ahead * 0.51 + Vector3.UP * 0.23, "z_mend")
	if source and source != z:
		var hand := source.draw + Vector3.UP * 1.4
		if source.body and source.body.posed:
			var joint := "hand_l" if source.lost & ZombieKinds.ARM_R else "hand_r"
			hand = source.body.joint("spine_03" if source.lost & ZombieKinds.ARMS == ZombieKinds.ARMS else joint)
		for flight: float in [0.39, 0.52, 0.67]:
			var speed := (chest - hand) / flight + Vector3.UP * (0.5 * 9.81 * flight)
			fx.particles({"n": 8, "p": hand, "v": speed, "spread": 0.32, "jitter": 0.083,
				"tile": ZombieEffects.Tile.SPARK, "color": 0xffbc79, "stretch": 0.22, "additive": true,
				"alpha": 2.1, "hold": true, "size": [0.1, 0.063], "life": flight, "gravity": 1.0, "drag": 0.0})
			fx.particles({"p": hand, "v": speed, "tile": ZombieEffects.Tile.GLOW, "color": 0xf55c32,
				"additive": true, "size": [0.41, 0.21], "life": flight, "gravity": 1.0, "drag": 0.0})
	fx.particles({"n": 18, "p": chest, "dir": Vector3.UP, "cone": 0.75, "speed": [0.4, 1.1],
		"tile": ZombieEffects.Tile.SPARK, "color": 0xff5457, "additive": true, "alpha": 1.9,
		"size": [0.139, 0.04], "life": 0.9, "gravity": 0.08, "jitter": 0.29, "stretch": 0.85})


## Local tells for the start of a skill. Damage, clouds and heals wait for
## confirmation from the server. A feint must give the player time to move.
static func wind_up(z: Zombie, attack: int, at: Vector3, fx: ZombieEffects) -> void:
	var ahead := Vector3(-sin(z.yaw), 0.0, -cos(z.yaw))
	if attack == ZombieKinds.Attack.SPIT:
		var gas := z.specialist == "gas"
		fx.particles({"n": 13, "p": outlet(z, at + ahead * 0.2), "dir": (ahead + Vector3.DOWN * 0.3).normalized(),
			"speed": [0.2, 0.8], "cone": 0.77, "color": 0xb7bd4c if gas else 0x9cac32,
			"tile": ZombieEffects.Tile.SMOKE if gas else ZombieEffects.Tile.DROP,
			"size": [0.07, 0.17] if gas else [0.015, 0.049], "alpha": 0.67,
			"life": 0.82, "gravity": -0.02 if gas else 0.45, "drag": 0.3})
	elif attack == ZombieKinds.Attack.SCREAM:
		fx.flash(at + ahead * 0.61, "z_summon" if z.specialist == "witch" else "z_mend")
		fx.particles({"n": 24, "p": z.draw + Vector3.UP * 0.2, "dir": Vector3.UP,
			"speed": [1.5, 2.4], "cone": 0.25, "jitter": 0.45,
			"tile": ZombieEffects.Tile.SPARK, "color": 0x97e893 if z.specialist == "witch" else 0xe7a881,
			"stretch": 0.35, "alpha": 1.85, "additive": true, "size": 0.092, "life": 0.83, "gravity": 0.0, "drag": 0.25})
	elif attack == ZombieKinds.Attack.BITE and z.specialist == "chainsawhead":
		fx.particles({"n": 10, "p": outlet(z, at + ahead * 0.32), "dir": Vector3.DOWN,
			"speed": [1.0, 3.4], "cone": 0.78, "tile": ZombieEffects.Tile.SPARK,
			"color": 0xffaa45, "additive": true, "stretch": 0.045, "size": 0.044, "life": 0.38, "gravity": 0.64})


## Cross the hit frame exactly once, including a long frame or a remote
## attack. The flying drops and hot flecks have no bearing on damage.
static func strike(z: Zombie, previous: float, fx: ZombieEffects) -> void:
	var shot := z.body.shot
	if not shot or shot.time <= previous or shot.clip not in ["Bite", "Spit", "CrawlAttack"]:
		return
	if z.lost & ZombieKinds.HEAD or not OUTLETS.has(z.specialist):
		return
	var contact: float = z.body.info(shot.clip).get("hit", INF)
	if previous >= contact or shot.time < contact or z.draw.distance_squared_to(fx.ears()) > 28.0 * 28.0:
		return
	var at := outlet(z, z.draw + Vector3.UP * z.height() * 0.82)
	var ahead := Vector3(-sin(z.yaw), 0.0, -cos(z.yaw))
	match z.specialist:
		"chainsawhead":
			fx.particles({"n": 18, "p": at, "dir": (Vector3.UP - ahead).normalized(), "cone": 1.25,
				"speed": [1.8, 5.2], "tile": ZombieEffects.Tile.SPARK, "color": 0xffc971, "additive": true,
				"alpha": 1.8, "stretch": 0.13, "size": [0.063, 0.01], "life": 0.32, "gravity": 1.0, "drag": 0.75})
		"gas":
			fx.particles({"n": 9, "p": at, "dir": ahead, "cone": 0.69, "speed": [1.7, 3.6],
				"tile": ZombieEffects.Tile.SMOKE, "color": 0xb9c75f, "alpha": 0.64,
				"size": [0.09, 0.55], "life": 0.62, "gravity": 0.19, "drag": 1.6})
		_:
			fx.particles({"n": 14, "p": at, "dir": ahead, "speed": [0.53, 2.8], "cone": 1.24,
				"tile": ZombieEffects.Tile.DROP, "color": 0xb3c933 if z.specialist == "vomit" else 0xd5cfaa,
				"alpha": 0.72, "size": [0.025, 0.012], "stretch": 0.038, "life": 0.42, "gravity": 0.79, "drag": 0.18})


static func land(z: Zombie, fx: ZombieEffects) -> void:
	fx.particles({"n": 15, "p": z.draw + Vector3.UP * 0.06, "jitter": 0.2,
		"dir": Vector3.UP, "speed": [0.75, 2.8], "cone": 1.46, "tile": ZombieEffects.Tile.DUST,
		"color": 0x94846b, "alpha": 0.5, "size": [0.08, 0.31], "life": 0.5,
		"gravity": 0.36, "drag": 1.6})
