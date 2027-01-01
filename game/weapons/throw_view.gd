class_name ThrowView
extends RefCounted
## The throw of a hand grenade in the own hands (throwView.js): the gun goes down, the left hand brings the grenade up, a
## finger of the right hand pulls the ring, the hand waits, then a throw over the arm or a toss from below, and the gun
## comes back. It turns the bones of the arms after the clips of the gun: 2-bone IK toward keys in the space of the view.
## Without arms the grenade goes the same way alone.

signal released                      ## the grenade leaves the hand at `point`
signal happened(title: String)       ## gun_down, grab, pin, lever, throw, gun_up: the sounds

const DRAW := 0.55
const THROW := 0.45
const BACK := 0.35
const PIN := 0.4
const OVER := 0.2
const UNDER := 0.25
const STOW := 0.2
const EARLY := 0.2                   ## s: the gun starts to come up before the end of the throw
const GUN_GONE := 0.17               ## s: the gun is under the view
const NAMES: Array[String] = ["f1", "rgd5", "rdg2", "flare", "vog", "bottle"]      ## by the numbers of `Grenades.KINDS`
const FINGERS: Array[String] = ["thumb_01", "thumb_02", "thumb_03", "index_01", "index_02", "index_03", "middle_01", "middle_02", "middle_03",
	"ring_01", "ring_02", "ring_03", "pinky_01", "pinky_02", "pinky_03"]

# Keys in the space of the view (+x right, +y up, −z ahead; m): `at` = the middle of the grenade (left) or of the ring
# (right), f = wrist → knuckles, p = out of the palm, e = the way of the elbow, g = the fingers: 0 as on the gun, 1 round
# the thing, o = open. `gun`: the hand is on the gun. `ring`: at the ring, `pull` = so far from it.
const HOLD := {"at": Vector3(-0.215, 0.015, -0.375), "f": Vector3(0.12, 0.86, -0.42), "p": Vector3(0.86, 0.02, 0.22), "e": Vector3(-0.7, -1, 0.15), "g": 1.0, "o": 0.0}
## A burning flare stands upright in the fist, away from the face.
const HOLD_FLARE := {"at": Vector3(-0.21, -0.1, -0.44), "f": Vector3(0.25, -0.1, -0.95), "p": Vector3(0.95, 0.0, 0.25), "e": Vector3(-0.5, -1, 0.1), "g": 1.0, "o": 0.0}
const DRAW_L: Array[Array] = [
	[0.0, {"gun": true}],
	[0.13, {"at": Vector3(-0.27, -0.36, -0.28), "f": Vector3(0.25, -0.25, -0.95), "p": Vector3(0.95, 0.1, 0.2), "g": 0.7}],
	[0.29, {"at": Vector3(-0.075, -0.115, -0.40), "f": Vector3(0.62, 0.42, -0.66), "p": Vector3(0.72, -0.1, 0.65), "g": 1.0}],
	[0.36, {"at": Vector3(-0.065, -0.105, -0.395), "f": Vector3(0.62, 0.42, -0.66), "p": Vector3(0.72, -0.1, 0.65)}],
	[PIN, {"at": Vector3(-0.085, -0.095, -0.39), "f": Vector3(0.56, 0.48, -0.68), "p": Vector3(0.76, -0.08, 0.58)}],
	[DRAW, HOLD]]
const OVER_L: Array[Array] = [
	[0.0, HOLD],
	[0.095, {"at": Vector3(-0.30, 0.13, -0.20), "f": Vector3(0.05, 0.92, 0.25), "p": Vector3(0.6, 0.12, -0.75), "e": Vector3(-0.7, -1, 0.2), "g": 1.0, "o": 0.0}],
	[OVER, {"at": Vector3(-0.07, 0.115, -0.60), "f": Vector3(0.12, 0.72, -0.68), "p": Vector3(0.2, -0.68, -0.7), "e": Vector3(-0.3, -1, 0.1), "g": 0.95, "o": 0.1}],
	[0.28, {"at": Vector3(0.09, -0.13, -0.58), "f": Vector3(0.38, -0.35, -0.85), "p": Vector3(0.1, -0.92, 0.38), "e": Vector3(-0.3, -1, 0.1), "o": 1.0}],
	[0.36, {"at": Vector3(0.12, -0.34, -0.45), "f": Vector3(0.5, -0.7, -0.5), "p": Vector3(0.3, -0.5, 0.8), "o": 0.9}],
	[THROW, {"at": Vector3(0.02, -0.56, -0.32), "f": Vector3(0.4, -0.7, -0.6), "p": Vector3(0.5, -0.4, 0.75), "e": Vector3(-0.5, -1, 0.2), "g": 0.3, "o": 0.5}]]
const UNDER_L: Array[Array] = [
	[0.0, HOLD],
	[0.13, {"at": Vector3(-0.25, -0.31, -0.27), "f": Vector3(0.05, -0.35, -0.93), "p": Vector3(0.55, 0.75, -0.25), "e": Vector3(-0.8, 0.1, 1), "g": 1.0, "o": 0.0}],
	[UNDER, {"at": Vector3(-0.08, -0.09, -0.60), "f": Vector3(0.10, 0.22, -0.97), "p": Vector3(0.15, 0.97, 0.22), "e": Vector3(-0.7, -1, 0.3), "g": 0.95, "o": 0.1}],
	[0.34, {"at": Vector3(-0.05, 0.02, -0.58), "f": Vector3(0.12, 0.72, -0.66), "p": Vector3(0.15, 0.66, 0.72), "e": Vector3(-0.8, -1, 0), "o": 1.0}],
	[THROW, {"at": Vector3(-0.16, -0.42, -0.42), "f": Vector3(0.1, 0.2, -0.95), "p": Vector3(0.5, 0.6, 0.3), "e": Vector3(-0.8, -1, 0.1), "g": 0.3, "o": 0.5}]]
const RING_F := Vector3(-0.42, 0.36, -0.83)
const RING_P := Vector3(-0.85, -0.1, 0.4)
const DRAW_R: Array[Array] = [
	[GUN_GONE, {"at": Vector3(0.16, -0.40, -0.28), "f": Vector3(-0.35, 0.5, -0.75), "p": Vector3(-0.85, -0.1, 0.4), "e": Vector3(0.8, -1, 0.1)}],
	[0.30, {"pull": Vector3.ZERO, "f": RING_F, "p": RING_P}],
	[0.355, {"pull": Vector3.ZERO, "f": RING_F, "p": RING_P}],
	[PIN, {"pull": Vector3(0.055, -0.012, 0.055), "f": Vector3(-0.40, 0.42, -0.80), "p": Vector3(-0.86, -0.1, 0.4)}],
	[0.46, {"pull": Vector3(0.15, -0.07, 0.09), "f": Vector3(-0.30, 0.45, -0.82), "p": Vector3(-0.9, 0, 0.35)}],
	[DRAW, {"at": Vector3(0.24, -0.40, -0.28), "f": Vector3(-0.4, -0.1, -0.9), "p": Vector3(-0.85, -0.2, 0.4), "e": Vector3(0.8, -1, 0.2)}]]

class Pose:
	var t := 0.0
	var gun := false
	var at := Vector3.ZERO
	var f := Vector3.FORWARD
	var p := Vector3.RIGHT
	var e := Vector3.DOWN
	var g := 0.0
	var o := 0.0
	func copy(a: Pose) -> void:
		at = a.at
		f = a.f
		p = a.p
		e = a.e
		g = a.g
		o = a.o
	func mix(a: Pose, b: Pose, k: float) -> void:
		at = a.at.lerp(b.at, k)
		f = a.f.lerp(b.f, k)
		p = a.p.lerp(b.p, k)
		e = a.e.lerp(b.e, k)
		g = lerpf(a.g, b.g, k)
		o = lerpf(a.o, b.o, k)

var phase := "idle"
var active: bool:
	get:
		return phase != "idle"
var point := Vector3.ZERO           ## where the grenade left the hand (world)
var view := Vector3.ZERO            ## rad: a visual offset of the view (pitch, yaw, roll)

var _hands: FirstPerson
var _data: Dictionary               ## `throw` of anims_meta.json for the body
var _t := 0.0
var _clock := 0.0
var _want := -1                     ## 0 over the arm, 1 from below
var _soft := false
var _thrown := false
var _kick := Vector3.ZERO
var _kick_v := Vector3.ZERO
var _now := {"l": Pose.new(), "r": Pose.new()}
var _from := {"l": Pose.new(), "r": Pose.new()}
var _gun := {"l": Pose.new(), "r": Pose.new()}
var _low: Pose
var _keys_l: Array[Pose] = []
var _keys_r: Array[Pose] = []
var _pivot := Vector3.ZERO
var _gun_k := 0.0
var _nade: Node3D
var _parts: Dictionary[String, Node3D] = {}
var _ring := Vector3.ZERO
var _grip := Transform3D.IDENTITY   ## the grenade in the axes of the left hand
var _hold: Dictionary
var _took := false
var _took_at := Transform3D.IDENTITY
var _loose: Array[Dictionary] = []


var bottle := Callable()          ## makes the bottle of the own player: a profession has another one


func _init(hands: FirstPerson, data: Dictionary) -> void:
	_hands = hands
	_data = data


## Key down with grenade `kind` (0 F-1, 1 RGD-5, 2 RDG-2, 3 a hand flare, 5 a bottle: no ring to pull).
func start(kind: int) -> bool:
	if active:
		return false
	_nade = bottle.call() if kind == Grenades.BOTTLE and bottle.is_valid() else _hands.models.held(NAMES[kind], true)
	if _nade == null:
		return false
	_want = -1
	_thrown = false
	_took = false
	_low = null
	_parts.clear()
	for role: String in ["pin", "lever", "cap"]:
		var node := GunModels.part(_nade, role)
		if node:
			_parts[role] = node
	_hold = _body().hold["stick" if kind >= 2 else "egg"]
	var turn := 0.0
	if _parts.has("lever"):       # the lever goes under the thumb
		var c: Vector3 = _parts.lever.transform * (_parts.lever as MeshInstance3D).mesh.get_aabb().get_center()
		turn = atan2(c.z, c.x)
	_grip = Transform3D(Basis(_quat(_hold.q)) * Basis(Vector3.UP, turn), _vec(_hold.p))
	_ring = _ring_of()
	_nade.visible = false
	_hands.add_child(_nade)
	_hands.keep_bones()
	_go("draw")
	_keys_l = _ready_keys(DRAW_L if kind != 3 else DRAW_L.slice(0, -1) + ([[DRAW, HOLD_FLARE]] as Array[Array]), "l", _vec(_hold.p))
	_keys_r = _ready_keys(DRAW_R if kind < 4 else DRAW_R.slice(0, 1) + DRAW_R.slice(-1), "r", _vec((_body().cap if _parts.has("cap") else _body().ring).p))
	return true


## The grenade in the hand, in the world; null = none.
func held() -> Node3D:
	return _nade if active and not _thrown else null


## Key up: the throw follows when the pin is out. `soft` = from below.
func release(soft: bool) -> void:
	if phase == "draw" or phase == "hold":
		_want = int(soft)


## The grenade goes back; `now`: without the way of the hands (a death, a seat, the inventory).
func cancel(now := false) -> void:
	_want = -1
	if now:
		if active:
			_end()
	elif phase == "draw" or phase == "hold":
		_go("return")


func _body() -> Dictionary:
	return _data[_hands.body]


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func _quat(a: Array) -> Quaternion:
	return Quaternion(a[0], a[1], a[2], a[3]).normalized()


static func _ease(k: float) -> float:
	return smoothstep(0.0, 1.0, k)


# the middle of the ring of the pin: the part that is the farthest from the axis (about 24 mm wide); of a cap: its middle
func _ring_of() -> Vector3:
	var part: MeshInstance3D = _parts.get("cap", _parts.get("pin"))
	if part == null:
		return Vector3.ZERO
	if _parts.has("cap"):
		return part.transform * part.mesh.get_aabb().get_center()
	var points: PackedVector3Array = part.transform * (part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var far := points[0]
	for v in points:
		if v.x * v.x + v.z * v.z > far.x * far.x + far.z * far.z:
			far = v
	var box := AABB(far, Vector3.ZERO)
	for v in points:
		if v.distance_to(far) < 0.026:
			box = box.expand(v)
	return box.get_center()


func _go(next: String) -> void:
	for s: String in ["l", "r"]:
		_from[s].copy(_now[s])
	phase = next
	_t = 0.0
	if next == "draw":
		happened.emit("gun_down")
	elif next == "return":
		happened.emit("gun_up")


func _end() -> void:
	phase = "idle"
	if _nade:
		_nade.queue_free()
	_nade = null
	_parts.clear()
	_hands.throwing = false


# f, p → the rotation of the frame of the hand (f, p, f × p)
static func _frame(f: Vector3, p: Vector3) -> Basis:
	var x := f.normalized()
	var y := (p - x * p.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


func _hand_basis(s: String, f: Vector3, p: Vector3) -> Basis:
	return _frame(f, p) * Basis(_quat(_body().frame[s]))


## The keys with all places as wrists. The ring: where it is while the left hand stands still (from 0.29 s).
func _ready_keys(list: Array[Array], s: String, local: Vector3) -> Array[Pose]:
	var last := Pose.new()
	last.e = Vector3(-0.7 if s == "l" else 0.8, -1, 0.1)
	var out: Array[Pose] = []
	for row in list:
		var key: Dictionary = row[1]
		var k := Pose.new()
		k.copy(last)
		k.t = row[0]
		k.gun = key.has("gun")
		if not k.gun:
			k.f = key.get("f", last.f)
			k.p = key.get("p", last.p)
			k.e = key.get("e", last.e)
			k.g = key.get("g", last.g)
			k.o = key.get("o", last.o)
			var at: Vector3
			if key.has("pull"):
				var pull: Vector3 = key.pull
				if _parts.has("cap") and pull:          # the cap of a smoke grenade: up and away
					pull = Vector3(pull.x * 0.9, pull.y + 0.055, pull.z)
				at = _ring_at() + pull
			else:
				at = key.at
			k.at = at - _hand_basis(s, k.f, k.p) * local
			last = k
		out.append(k)
	return out


func _ring_at() -> Vector3:
	var h := Pose.new()
	_along(_keys_l, 0.33, h)
	return Transform3D(_hand_basis("l", h.f, h.p), h.at) * (_grip * _ring)


# Hermite (Catmull-Rom over uneven times)
static func _spline(k: Array[Pose], i: int, t: float, field: StringName) -> Vector3:
	var b := k[i]
	var c := k[i + 1]
	var h := c.t - b.t
	var u := clampf((t - b.t) / h, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	var out: Vector3 = b.get(field) * (2.0 * u3 - 3.0 * u2 + 1.0) + c.get(field) * (3.0 * u2 - 2.0 * u3)
	if i > 0:
		out += (c.get(field) - k[i - 1].get(field)) * ((u3 - 2.0 * u2 + u) * h / (c.t - k[i - 1].t))
	if i + 2 < k.size():
		out += (k[i + 2].get(field) - b.get(field)) * ((u3 - u2) * h / (k[i + 2].t - b.t))
	return out


func _along(k: Array[Pose], t: float, out: Pose) -> void:
	for key in k:
		if key.gun:
			key.copy(_gun.l)
	var i := 0
	while i < k.size() - 2 and k[i + 1].t <= t:
		i += 1
	out.at = _spline(k, i, t, &"at")
	out.f = _spline(k, i, t, &"f")
	out.p = _spline(k, i, t, &"p")
	out.e = _spline(k, i, t, &"e")
	var u := _ease((t - k[i].t) / (k[i + 1].t - k[i].t))
	out.g = lerpf(k[i].g, k[i + 1].g, u)
	out.o = lerpf(k[i].o, k[i + 1].o, u)


## The hand on the gun, which is `_gun_k` under the view.
func _on_gun(s: String, out: Pose) -> void:
	var hand := _hands.hand_at(s)
	var k := _ease(_gun_k)
	var turn := Basis.from_euler(Vector3(-0.75, 0.35, 0.45) * k, EULER_ORDER_XYZ)
	if s == "r":
		_pivot = hand.origin
	out.at = turn * (hand.origin - _pivot) + _pivot + Vector3(0.05, -0.42, 0.10) * k
	var b := turn * hand.basis * Basis(_quat(_body().frame[s])).inverse()
	out.f = b.x
	out.p = b.y
	var elbow := _hands.bone_at("lowerarm_" + s).origin
	var middle := (_hands.bone_at("upperarm_" + s).origin + hand.origin) / 2.0
	out.e = (elbow - middle).normalized() if _hands.arms else Vector3.DOWN
	out.g = 0.0
	out.o = 0.0


## Once in a frame after FirstPerson.update.
func update(dt: float) -> void:
	_move_loose(dt)
	# critically damped springs of the view back to rest
	var decay := exp(-13.0 * dt)
	var c := _kick_v + 13.0 * _kick
	_kick = (_kick + c * dt) * decay
	_kick_v = (_kick_v - 13.0 * c * dt) * decay
	view = _kick
	if not active:
		return
	_clock += dt
	_t += dt
	if phase == "draw" and _t >= DRAW:
		var rest := _t - DRAW
		_go("hold")
		_t = rest
	if phase == "hold" and _want >= 0:
		_soft = _want == 1
		_want = -1
		_go("throw")
		_keys_l = _ready_keys(UNDER_L if _soft else OVER_L, "l", _vec(_hold.p))
		var first := _keys_l[0]            # from the place of the idle motion
		first.at = _from.l.at
		first.f = _from.l.f
		first.p = _from.l.p
		first.e = _from.l.e
		_kick_v += Vector3(0.10, 0, 0) if _soft else Vector3(0.35, 0.12, 0.10)
	if phase == "throw" and _t >= THROW:
		var rest := _t - THROW
		_go("return")
		_t = rest
	var back := BACK if _thrown else STOW + BACK
	if phase == "return" and _t >= back:
		_end()
		return

	# the gun: it comes up while the hand still falls after the throw
	var u := _t - (back - BACK) if phase == "return" else _t - THROW if phase == "throw" else -1.0
	_gun_k = 1.0 if _hands.gun == null else minf(1.0, _t / GUN_GONE) ** 1.7 if phase == "draw" else clampf((0.9 * BACK - u) / (0.9 * BACK + EARLY), 0.0, 1.0) ** 1.5
	_hands.throwing = true
	_on_gun("r", _gun.r)
	_on_gun("l", _gun.l)

	var l: Pose = _now.l
	var r: Pose = _now.r
	var wl := 1.0
	var wr := 1.0
	match phase:
		"draw":
			_along(_keys_l, _t, l)
			wl = _ease(_t / 0.09)
			if _t < GUN_GONE:
				r.copy(_gun.r)
				wr = _ease(_t / 0.09)
			else:
				_along(_keys_r, _t, r)
			r.g = _ease((_t - 0.2) / 0.1)
		"hold":
			_along(_keys_l, DRAW, l)
			_breathe(l)
			r.copy(_from.r)
			r.at.y -= 0.1 * _ease(_t / 0.2)
		"throw":
			_along(_keys_l, _t, l)
			var k := _ease(_t / (THROW - EARLY))
			r.mix(_from.r, _gun.r, k)
			r.g = 1.0 - k
		"return":
			var away := back - BACK
			if _t < away:          # the hand with a grenade that is not thrown goes down first
				var k := _ease(_t / away)
				l.copy(_from.l)
				l.at += Vector3(-0.06, -0.45, 0) * k
				r.mix(_from.r, _gun.r, k)
				r.g = _from.r.g * (1.0 - k)
				if _t > 0.8 * away:
					_nade.visible = false
			else:
				var k := clampf(u / (0.95 * BACK), 0.0, 1.0)
				var e := 1.0 - (1.0 - k) ** 3
				if _low == null:
					_low = Pose.new()
					_low.copy(l)
				l.mix(_low, _gun.l, e)
				l.at.y -= 0.05 * sin(PI * e)
				l.g = _low.g * (1.0 - _ease(k * 1.2))
				l.o = _low.o * (1.0 - _ease(k * 1.3))
				r.copy(_gun.r)
				wl = 1.0 - _ease((u - 0.72 * BACK) / (0.28 * BACK))
				wr = wl
	var take: Dictionary = _body().cap if _parts.has("cap") else _body().ring
	if _hands.arms:
		_reach("r", r, wr)
		_fingers("r", take.fingers, r.g, 0.0)
		_reach("l", l, wl)
		_fingers("l", _hold.fingers, l.g, l.o)
	_hands.lower_gun(_pivot, _gun_k, wr)
	_move_parts(l, r)


# what happens in the hand: the grenade shows, the ring and the lever go, the release
func _move_parts(l: Pose, r: Pose) -> void:
	var left := _hands.bone_at("hand_l") if _hands.arms else Transform3D(_hand_basis("l", l.f, l.p), l.at)
	var right := _hands.bone_at("hand_r") if _hands.arms else Transform3D(_hand_basis("r", r.f, r.p), r.at)
	_nade.transform = left * _grip
	var part: Node3D = _parts.get("cap", _parts.get("pin"))
	if phase == "draw":
		if not _nade.visible and _t >= 0.11:
			_nade.visible = true
			happened.emit("grab")
		if part and not _took and _t >= 0.355:        # the ring is on the finger now
			_took = true
			part.reparent(_hands, false)
			_took_at = right.affine_inverse() * (_nade.transform * part.transform)
			happened.emit("pin")
			_kick_v += Vector3(-0.12, -0.16, -0.10)
	if _took and part:
		part.transform = right * _took_at
		part.visible = phase == "draw"
	if phase == "throw" and not _thrown and _t >= (UNDER if _soft else OVER):
		_thrown = true
		point = _nade.global_position
		if _parts.has("lever"):
			var lever := _parts["lever"]
			var at := _nade.transform * lever.transform
			lever.reparent(_hands, false)
			lever.transform = at
			_parts.erase("lever")
			_loose.append({"node": lever, "v": Vector3(-0.5, 1.3, -1.0) if _soft else Vector3(-0.7, 1.5, -1.3), "t": 0.9})
			happened.emit("lever")
		_nade.visible = false
		_kick_v += Vector3(-0.28, -0.05, 0) if _soft else Vector3(-1.0, -0.30, -0.35)
		happened.emit("throw")
		released.emit()
	if phase == "return" and part and _took:
		part.queue_free()
		_parts.erase("cap")
		_parts.erase("pin")
		_took = false


# the breath and the weight of the grenade in the waiting hand
func _breathe(h: Pose) -> void:
	var k := _ease(_t / 0.35)
	var a := _clock
	h.at += Vector3(0.0035 * sin(1.7 * a), 0.005 * sin(2.3 * a + 0.6) + 0.0015 * sin(7.1 * a), 0.003 * sin(1.3 * a + 2.0)) * k
	h.p.z += k * 0.05 * sin(1.1 * a)
	h.f.x += k * 0.03 * sin(1.5 * a + 1.0)


func _move_loose(dt: float) -> void:
	for i in range(_loose.size() - 1, -1, -1):
		var o := _loose[i]
		o.t -= dt
		if o.t <= 0.0 or not is_instance_valid(o.node):
			if is_instance_valid(o.node):
				o.node.queue_free()
			_loose.remove_at(i)
			continue
		o.v.y -= 9.8 * dt
		o.node.position += o.v * dt
		o.node.basis = Basis(Vector3(0.8, 0.3, 0.5).normalized(), 19.0 * dt) * o.node.basis


## Puts the wrist of hand `s` to `h`. An arm that is too short moves its shoulder: the body behind the view turns with the
## throw. `w` = 0: as the clip.
func _reach(s: String, h: Pose, w: float) -> void:
	var bones := _hands.skeleton()
	var up := bones.find_bone("upperarm_" + s)
	var low := bones.find_bone("lowerarm_" + s)
	var hand := bones.find_bone("hand_" + s)
	var parent := _hands.bone_at(bones.get_bone_name(bones.get_bone_parent(up)))
	var root := _hands.bone_at("upperarm_" + s).origin
	var hand_basis := _hand_basis(s, h.f, h.p)
	var low_at := bones.get_bone_pose_position(low)
	var hand_at := bones.get_bone_pose_position(hand)
	var a := low_at.length()
	var b := hand_at.length()
	var far := 0.985 * (a + b)
	var way := h.at - root
	if way.length() > far:
		root += way * (way.length() - far) / way.length()
		bones.set_bone_pose_position(up, bones.get_bone_pose_position(up).lerp(parent.affine_inverse() * root, w))
	way = h.at - root
	var dist := clampf(way.length(), absf(a - b) + 0.02, far)
	way = way.normalized()
	var along := (a * a + dist * dist - b * b) / (2.0 * dist)
	var side := (h.e - way * h.e.dot(way)).normalized()
	var elbow := way * along + side * sqrt(maxf(0.0, a * a - along * along))
	var up_way := elbow.normalized()
	var low_way := (way * dist - elbow).normalized()
	var hinge := up_way.cross(low_way).normalized()
	var bend: Array = _body().bend[s]
	var up_basis := _aim_bone(low_at, _vec(bend[0]), up_way, hinge)
	var low_basis := _aim_bone(hand_at, _vec(bend[1]), low_way, hinge)
	# half of the roll of the hand is in the forearm: the wrist turns no more than it can
	var x := hand_at.normalized()
	var rest := bones.get_bone_rest(hand).basis.get_rotation_quaternion()
	var rel := (low_basis.inverse() * hand_basis).get_rotation_quaternion() * rest.inverse()
	var roll := wrapf(2.0 * atan2(rel.x * x.x + rel.y * x.y + rel.z * x.z, rel.w), -PI, PI)
	low_basis *= Basis(x, 0.5 * roll)
	_turn(bones, up, parent.basis.inverse() * up_basis, w)
	_turn(bones, low, up_basis.inverse() * low_basis, w)
	_turn(bones, hand, low_basis.inverse() * hand_basis, w)


# the rotation that brings the axis of a bone to `way` and its hinge to `hinge`
static func _aim_bone(axis: Vector3, bent: Vector3, way: Vector3, hinge: Vector3) -> Basis:
	var x := axis.normalized()
	var h := (bent - x * bent.dot(x)).normalized()
	return Basis(way, hinge, way.cross(hinge)) * Basis(x, h, x.cross(h)).inverse()


static func _turn(bones: Skeleton3D, bone: int, to: Basis, w: float) -> void:
	bones.set_bone_pose_rotation(bone, bones.get_bone_pose_rotation(bone).slerp(to.get_rotation_quaternion(), w))


## The fingers of hand `s`: from the clip to the grasp by `g`, then to the open hand by `o`.
func _fingers(s: String, grasp: Dictionary, g: float, o: float) -> void:
	var bones := _hands.skeleton()
	for title in FINGERS:
		var full := "%s_%s" % [title, s]
		var bone := bones.find_bone(full)
		var q := bones.get_bone_pose_rotation(bone)
		# the small fingers lead, the forefinger and the thumb follow
		var late := 0.25 if title.begins_with("thumb") or title.begins_with("index") else 0.0
		if g > 0.0:
			q = q.slerp(_quat(grasp[full]), _ease((g - late * (1.0 - g)) / 0.92))
		if o > 0.0 and s == "l":
			q = q.slerp(_quat(_body().open[full]), clampf(o, 0.0, 1.0))
		bones.set_bone_pose_rotation(bone, q)
