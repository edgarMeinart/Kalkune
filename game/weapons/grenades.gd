class_name Grenades
extends Node3D
## The hand grenades in the world (grenades.js): the flight with its bounces, the blast with its splinters, the smoke. The
## page of the thrower decides the way (`gmove` at each bounce, `gboom` at the end); the others fly by the same rule from
## the same start.

const KINDS: Array[Dictionary] = [
	{"id": "f1", "r": 0.028, "radius": 14.0, "spin": 9.0, "hard": 0.36},
	{"id": "rgd5", "r": 0.028, "radius": 9.0, "spin": 10.0, "hard": 0.4},
	{"id": "rdg2", "r": 0.023, "radius": 0.0, "spin": 6.0, "hard": 0.25},
	{"id": "flare", "r": 0.016, "radius": 0.0, "spin": 5.0, "hard": 0.25},
	{"id": "vog", "r": 0.02, "radius": 7.0, "spin": 0.0, "hard": 0.0},
	{"id": "bottle", "r": 0.034, "radius": 0.0, "spin": 11.0, "hard": 0.0}]
const SMOKE := 2
const BOTTLE := 5              ## it breaks at the first thing that it meets, and the dead hear it: `bottle` and `clink` in place of `gren` and `gblast`
const FLARE := 3               ## a hand flare: `hflare` in place of `gren`, it burns in the hand and where it lies
const LOB := 4                 ## of a launcher: `lob` in place of `gren`, it bursts where it hits
const LOB_S := 12.0            ## s: … or after so long
const FLARE_S := 60.0
const PUFFS := 11.0            ## of the smoke of a flare in a second
const STEP := 1.0 / 120.0
const BOTTLE_S := 8.0          ## s: the server said nothing of its end
const TELL_V := 0.8            ## m/s: slower bounces are not told
const HOLD_S := 2.5            ## s: a grenade without an answer of the server goes
const SMOKE_S := 40.0
const SMOKE_R := 4.6
const PUFF_S := 0.085
const RAYS := 26               ## splinters that show
const SEEN := 60.0             ## m: nobody sees the holes of the splinters farther away

class Grenade:
	extends Ballistics.Body
	var id := 0
	var own := false
	var k := 0
	var t := 0.0
	var end := INF
	var left := 0.0
	var down: ZombieBurrows.Burrow = null      ## it rolls into this hole of the dead
	var done := 0.0            ## s since its end, 0 = it flies
	var broke := false         ## a bottle: in shards, at `p`
	var laid := false
	var axis := Vector3.RIGHT
	var spin := 0.0
	var node: Node3D
	var by := 0
	var held := false          ## a flare in the hand of player `by`
	var tip := Vector3.UP      ## of a flare: from the middle to the flame, in the axes of the node
	var puff := 0.0
	var lamp: Object
	var hiss: Object

var combat: Combat
var flying: Dictionary[int, Grenade] = {}
var waiting: Array[Grenade] = []        ## own ones that the server has not numbered yet
var clouds: Array[Dictionary] = []      ## {p, left, age, t, sound}


func _init(weapons: Combat) -> void:
	combat = weapons
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _start(own: bool, k: int, o: Vector3, v: Vector3, fuse: float, by := 0) -> Grenade:
	var g := Grenade.new()
	g.own = own
	g.by = combat.my_id() if own else by
	g.k = k
	g.p = o
	g.v = v
	g.r = KINDS[k].r
	g.hard = KINDS[k].hard
	g.end = fuse
	g.spin = KINDS[k].spin
	g.axis = (Vector3(-v.z, 0, v.x).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * 0.35).normalized()
	g.node = combat.bottle_model(g.by) if k == BOTTLE else combat.models.held("rdg2" if k == LOB else KINDS[k].id)      # a tube of 46 mm flies as the 40 mm grenade
	if g.node == null:
		g.node = Node3D.new()
	elif k == LOB:
		g.node.scale = Vector3(0.87, 0.75, 0.87)
	for role: String in ["pin", "lever", "cap"]:        # it flies without them
		var part := GunModels.part(g.node, role)
		if part:
			part.free()
	g.node.position = o
	add_child(g.node)
	return g


## The event `hflare`, and `welcome.flares`: a flare was lit, thrown or dropped.
func flare(ev: Dictionary, own: bool) -> void:
	var g: Grenade = flying.get(int(ev.id))
	var held: bool = ev.get("held", false)
	if g == null:
		g = _start(own, FLARE, Combat.vec(ev.p), Combat.vec(ev.v), INF)
		g.id = int(ev.id)
		g.by = int(ev.by)
		g.tip = _tip(g.node)
		g.t = FLARE_S - float(ev.left)
		g.lamp = combat.flash("handflare", g.p)
		g.hiss = combat.sound(&"smoke", [g.p])
		flying[g.id] = g
	elif not held and g.held:
		_let_go(g, Combat.vec(ev.p), Combat.vec(ev.v))
	g.end = g.t + float(ev.left)
	g.held = held
	g.node.visible = not held


## The flare that burns in the own hand.
func in_hand() -> Grenade:
	for g: Grenade in flying.values():
		if g.own and g.held:
			return g
	return null


## The own hand throws it: at once, the server says it to the others.
func let_fly(o: Vector3, v: Vector3) -> void:
	var g := in_hand()
	if g:
		_let_go(g, o, v)


func _let_go(g: Grenade, o: Vector3, v: Vector3) -> void:
	g.held = false
	g.node.visible = true
	g.p = o
	g.v = v
	g.rest = false
	g.laid = false
	g.axis = (Vector3(-v.z, 0, v.x).normalized() + Vector3(0.2, 0.1, 0.1)).normalized()


# the end with the cap, where it burns
static func _tip(node: Node3D) -> Vector3:
	var box := AABB()
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var at := Transform3D.IDENTITY
		var up: Node3D = m
		while up != node:
			at = up.transform * at
			up = up.get_parent()
		box = at * m.mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(at * m.mesh.get_aabb())
	return Vector3(0, box.end.y, 0)


## The own throw, at once; its number comes with `add`.
func launch(k: int, o: Vector3, v: Vector3) -> void:
	waiting.append(_start(true, k, o, v, INF))


## The event `lob`: a grenade left a launcher.
func lob(ev: Dictionary, own: bool) -> void:
	add({"id": ev.id, "by": ev.by, "k": LOB, "o": ev.o, "v": ev.v, "fuse": LOB_S}, own)


## It flies nose first, without a bounce; the page of the shooter says where it bursts.
func _fly_lob(g: Grenade, dt: float) -> void:
	g.t += dt
	if g.rest:
		if g.own and g.id and g.done == 0.0:      # it hit something before the server had its number
			g.end = 0.0
		return
	var from := g.p
	g.v.y -= Ballistics.G * dt
	g.p += g.v * dt
	var way := from.direction_to(g.p)
	var length := from.distance_to(g.p)
	var hit: Dictionary = combat.trace.reach(from, way, length)
	var body: Dictionary = combat.trace.living(from, from + way * (hit.dist if hit else length)) if g.own else {}
	if g.own and body.is_empty():
		combat.break_glass(from, hit.position if hit else g.p, way)
	if body:
		g.p = body.position
	elif hit:
		g.p = hit.position + hit.normal * 0.03
	if body or hit:
		g.rest = true
		g.node.visible = false
		if g.own and g.id:
			g.end = 0.0
	elif g.t > 0.05 and from.distance_to(combat.view.origin) < 80.0:
		_puff(g.p, 0.03, 0.14, 0.35, 0.16)
	g.node.position = g.p
	if length > 1e-4:
		var side := way.cross(Vector3.UP)
		side = side.normalized() if side.length() > 1e-3 else Vector3.RIGHT
		g.node.basis = Basis(side, way, side.cross(way)).scaled_local(Vector3(0.87, 0.75, 0.87))


## The event `gren`.
func add(ev: Dictionary, own: bool) -> void:
	var g: Grenade = null
	for x in waiting:
		if own and x.k == int(ev.k):
			g = x
			break
	if g:
		waiting.erase(g)
	else:
		g = _start(own, int(ev.k), Combat.vec(ev.o), Combat.vec(ev.v), ev.fuse, int(ev.get("by", 0)))
	g.id = int(ev.id)
	g.end = g.t + float(ev.fuse)
	flying[g.id] = g
	if own and g.down:
		_tell_down(g)
	if g.broke:
		_tell_clink(g)


## The event `clink`: a bottle broke there. The own one broke already.
func clink(ev: Dictionary) -> void:
	var g: Grenade = flying.get(int(ev.id))
	if g == null:
		return
	if not g.broke:
		g.p = Combat.vec(ev.p)
		_shatter(g, Vector3.UP)
	_remove(g)


# s of its flight; the page of the thrower says where it ends
func _sail(g: Grenade, dt: float) -> void:
	g.t += dt
	if g.broke:
		return
	g.left += minf(dt, 0.1)
	while g.left >= STEP:
		g.left -= STEP
		var h := Ballistics.step_grenade(g, STEP, combat.trace.reach)
		if h:
			_shatter(g, h.normal)
			return
	g.node.position = g.p
	g.node.basis = Basis(g.axis, g.spin * dt) * g.node.basis


func _shatter(g: Grenade, normal: Vector3) -> void:
	g.broke = true
	g.node.visible = false
	if combat.job_of(g.by) == "walker":
		combat.sound(&"rattle", [g.p])
		_tell_clink(g)
		return
	combat.sound(&"glass", [g.p])
	combat.sound(&"grenade_bounce", [g.p, true, 0.6])
	for i in 3:
		combat.fx_call(&"impact", [g.p + normal * 0.03, (normal + Vector3(randf_range(-0.6, 0.6), 0.2, randf_range(-0.6, 0.6))).normalized(), "glass", 0, -normal, null])
	_tell_clink(g)


func _tell_clink(g: Grenade) -> void:
	if g.own and g.id:
		combat.tell({"t": "clink", "id": g.id, "p": Combat.point(g.p)})


func move(ev: Dictionary) -> void:
	var g: Grenade = flying.get(int(ev.id))
	if g and not g.own:
		g.p = Combat.vec(ev.p)
		g.v = Combat.vec(ev.v)
		g.rest = g.v == Vector3.ZERO


func _remove(g: Grenade) -> void:
	if g.lamp:
		g.lamp.end()
	if g.hiss:
		g.hiss.stop()
	g.node.queue_free()
	flying.erase(g.id)
	waiting.erase(g)


func clear() -> void:
	for g: Grenade in flying.values() + waiting:
		_remove(g)
	for c in clouds:
		if c.sound:
			c.sound.stop()
	clouds.clear()


func _fly(g: Grenade, dt: float) -> void:
	if g.k == LOB:
		_fly_lob(g, dt)
		return
	g.t += dt
	if g.down:
		_roll(g, dt)
		return
	g.left += minf(dt, 0.1)
	var hit := {}
	while g.left >= STEP:
		g.left -= STEP
		if g.own and not g.rest and combat.break_glass(g.p, g.p + g.v * STEP + g.v.normalized() * g.r, g.v.normalized()):
			g.v *= 0.7
		var h := Ballistics.step_grenade(g, STEP, combat.trace.reach)
		if h and (hit.is_empty() or h.speed > hit.speed):
			hit = h
		if g.rest:
			break
	if hit:
		if hit.speed > 0.5:
			combat.sound(&"grenade_bounce", [g.p, not hit.soft, minf(1.0, hit.speed / 7.0)])
		# it tumbles slower, least on earth
		g.spin = minf(g.spin * (0.35 if hit.soft else 0.75), g.v.length() / g.r * 0.5)
		if g.own and g.id and (hit.speed > TELL_V or g.rest):
			combat.tell({"t": "gmove", "id": g.id, "p": Combat.point(g.p), "v": Combat.point(g.v)})
	if g.k != FLARE:
		g.down = combat.mouth(g.p)
		if g.down and g.own and g.id:
			_tell_down(g)
	g.node.position = g.p
	if not g.rest:
		g.node.basis = Basis(g.axis, g.spin * dt) * g.node.basis
	elif not g.laid:
		# at rest the long axis lies on the floor
		g.laid = true
		var lie := g.node.basis.y
		lie.y = 0.0
		g.node.basis = Basis(Quaternion(Vector3.UP, lie.normalized() if lie.length_squared() > 1e-4 else Vector3.RIGHT))
	if g.k == SMOKE and g.t > 0.6 and randf() < dt * 30.0:
		_puff(g.p, 0.15, 0.7, 1.6)


# over the edge of a hole of the dead: down to its bottom, out of sight
func _roll(g: Grenade, dt: float) -> void:
	var middle := g.down.place.origin
	var bottom := middle - Vector3(0, ZombieBurrows.DOWN, 0)
	if g.p.y > bottom.y + 0.01:
		var away := Vector2(g.p.x - middle.x, g.p.z - middle.z).move_toward(Vector2.ZERO, 1.6 * dt)
		g.p = Vector3(middle.x + away.x, move_toward(g.p.y, bottom.y, (1.2 + 3.0 * (middle.y + 0.2 - g.p.y)) * dt), middle.z + away.y)
		g.node.basis = Basis(g.axis, 14.0 * dt) * g.node.basis
		if g.p.y <= bottom.y + 0.01:
			combat.sound(&"grenade_bounce", [g.p, false, 0.35])
	g.node.position = g.p
	g.node.visible = g.p.y > middle.y - 0.62


func _tell_down(g: Grenade) -> void:
	combat.sound(&"grenade_bounce", [g.p, false, 0.5])
	combat.tell({"t": "gmove", "id": g.id, "p": Combat.point(g.down.at - Vector3(0, ZombieBurrows.DOWN, 0)), "v": [0, 0, 0]})


func _puff(p: Vector3, from: float, to: float, life: float, alpha := 0.55) -> void:
	combat.fx_call(&"particles", [{"p": p, "v": Vector3(0, 0.5, 0), "spread": 0.6, "tile": 17, "color": 0xb9b7ae, "alpha": alpha, "size": [from, to], "life": life, "drag": 1.2, "spin": 0.4}])


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	for g in waiting.duplicate():
		if g.k == BOTTLE:
			_sail(g, dt)
		else:
			_fly(g, dt)
		if g.t > HOLD_S:
			_remove(g)
	for g: Grenade in flying.values():
		if g.k == FLARE:
			_burn(g, dt)
			continue
		if g.k == BOTTLE:
			_sail(g, dt)
			if g.t > BOTTLE_S:
				_remove(g)
			continue
		if g.done > 0.0:
			g.done += dt
			if g.done > (SMOKE_S if g.k == SMOKE and g.laid else HOLD_S):
				_remove(g)
			continue
		_fly(g, dt)
		if g.t >= g.end:
			g.done = 0.001
			if g.own:
				combat.grenade_ends(g)
	_smoke(dt)


func _burn(g: Grenade, dt: float) -> void:
	if g.t >= g.end:
		_remove(g)
		return
	var tube: Node3D = null
	if g.held:
		g.t += dt
		tube = combat.throw_view.held() if g.own else combat.flare_hand(g.by)
		if tube:
			g.p = tube.global_position
		elif not g.own:
			g.p = combat.hand_of(g.by, g.p)
	else:
		_fly(g, dt)
		tube = g.node
	# the last seconds are weaker, the first half second grows
	var strength := minf(1.0, minf((g.end - g.t) / 5.0 + 0.15, 0.3 + 1.4 * (g.t - g.end + FLARE_S)))
	var way := (tube.global_basis * g.tip).normalized() if tube else Vector3.UP
	var at := tube.global_transform * g.tip if tube else g.p + Vector3(0, 0.1, 0)
	if g.rest:                 # the flame rises
		way = (way + Vector3.UP * 0.7).normalized()
	var near := g.own and g.held
	if g.lamp:
		# over the ground, so that a flare that lies there lights it
		g.lamp.position = at + way * 0.1 + Vector3(0, 0.12 if g.held else 0.3, 0)
		g.lamp.gain = strength
	if g.hiss:
		g.hiss.at = at
	if near and tube == null:
		return
	combat.fx_call(&"torch", [at, way, g.t, strength, near])
	var far := at.distance_to(combat.view.origin)
	g.puff += dt * PUFFS * (1.0 if far < 40.0 else 0.6 if far < 120.0 else 0.3)
	if g.puff >= 1.0:
		g.puff = fmod(g.puff, 1.0)
		combat.fx_call(&"flare_smoke", [at, way, (0.3 if near else 0.42) * strength, g.t])
	if far < 60.0 and randf() < dt * 14.0 * strength:
		combat.fx_call(&"flare_sparks", [at, way, randi_range(1, 3)])


## The event `gblast` of one that lay in a hole of the dead: the module of the holes has the picture.
func gone(id: int) -> void:
	if flying.has(id):
		_remove(flying[id])


## The event `gblast`: the blast, or the cloud. Returns its place.
func end(ev: Dictionary) -> Vector3:
	var p := Combat.vec(ev.p)
	var k := int(ev.k)
	var g: Grenade = flying.get(int(ev.id))
	if g and k != SMOKE:
		_remove(g)
	elif g:
		g.p = p            # the pot lies in its cloud
		g.laid = true
		g.done = 0.001
	if k == SMOKE:
		add_cloud(p, SMOKE_S)
	else:
		_blast(k, p, g != null and g.k == LOB)
	return p


func _blast(k: int, p: Vector3, launched := false) -> void:
	var ground := combat.trace.reach(p + Vector3(0, 0.15, 0), Vector3.DOWN, 0.8)
	combat.flash("frag", p + Vector3(0, 0.4, 0))
	combat.fx_call(&"blast", [p, &"frag" if k == 0 or launched else &"rgd", ground.surface if ground else "", ground.normal if ground else Vector3.ZERO])
	if p.distance_to(combat.view.origin) < SEEN:
		var from := p + Vector3(0, 0.12, 0)
		for i in int(RAYS * (1.0 if k == 0 else 0.6)):
			var way := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
			way.y = absf(way.y) * 0.8 - 0.08
			way = way.normalized()
			var hit := combat.trace.reach(from, way, KINDS[k].radius * 0.7)
			if hit and hit.dist > 0.5:
				combat.fx_call(&"impact", [hit.position, hit.normal, hit.surface, 0, way, hit.node])
	var audio := combat.world.module(&"audio")
	combat.sound(&"blast", ["gl" if launched and audio and audio._t.blasts.has("gl") else "grenade", p])


func add_cloud(p: Vector3, left: float) -> void:
	clouds.append({"p": p, "left": left, "age": SMOKE_S - left, "t": 0.0, "sound": combat.sound(&"smoke", [p])})


func _smoke(dt: float) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		var c := clouds[i]
		c.left -= dt
		c.age += dt
		if c.left < 8.0 and c.sound:         # the pot is empty, the cloud stays
			c.sound.stop()
			c.sound = null
		if c.left <= 0.0:
			clouds.remove_at(i)
			continue
		if c.left < 5.0:                     # the last puffs fade by themselves
			continue
		c.t += dt
		var r := SMOKE_R * minf(1.0, 0.15 + c.age / 5.0)
		while c.t > PUFF_S:
			c.t -= PUFF_S
			var a := randf() * TAU
			var far := sqrt(randf()) * r
			var book := randf() < 0.35         # soft clouds hide, a few curls between them give the form
			var at: Vector3 = c.p + Vector3(cos(a) * far, 0.4 + randf() * minf(2.4, r * 0.6), sin(a) * far)
			combat.fx_call(&"particles", [{"p": at, "v": Vector3(cos(a) * 0.2, 0.14, sin(a) * 0.2), "tile": 17 if book else 0, "color": 0xb4b2aa if book else 0xc6c4bc,
				"alpha": 0.6 if book else 0.95, "size": [0.8, 2.4] if book else [2.6, 5.4], "life": [5.0, 7.5], "drag": 0.7, "spin": 0.2}])
		if randf() < dt * 14.0:
			_puff(c.p + Vector3(0, 0.1, 0), 0.12, 0.9, 1.3, 0.8)
