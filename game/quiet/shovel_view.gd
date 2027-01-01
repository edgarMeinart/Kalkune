class_name ShovelView
extends ThrowView
## The own hands with the sapper shovel (#311): the gun goes down, the right fist lifts the shovel over the shoulder and waits, the left hand reaches out.
## Then one cut with its edge, and the gun comes back. 2-bone IK as in a throw, no clips. All places are in the space of the view.

const RAISE := 0.34
const STRIKE := 0.17
const CONTACT := 0.10               ## s after `strike`: the edge arrives
const REST := 0.24                  ## s that it stays in the cut
const AWAY := 0.42
## The fist, the way of the handle to the blade, the edge that leads.
const LOW := [Vector3(0.24, -0.50, -0.26), Vector3(0.1, 0.9, -0.35), Vector3(-0.4, 0.2, -1.0)]
const UP := [Vector3(0.25, -0.17, -0.47), Vector3(-0.10, 0.96, -0.12), Vector3(-0.60, -0.1, -0.80)]
const CUT := [Vector3(0.10, -0.15, -0.60), Vector3(-0.42, 0.42, -0.80), Vector3(-0.80, -0.55, 0.15)]
const CUT_DOWN := [Vector3(0.10, -0.30, -0.56), Vector3(-0.15, -0.35, -0.93), Vector3(-0.35, -0.92, 0.25)]
const LEFT_LOW := {"at": Vector3(-0.2, -0.60, -0.3), "f": Vector3(0.1, -0.2, -1), "p": Vector3(0.6, -0.8, 0), "e": Vector3(-0.8, -1, 0.3), "o": 0.5}
const LEFT_WAITS := {"at": Vector3(-0.20, -0.27, -0.44), "f": Vector3(0.30, 0.42, -0.85), "p": Vector3(0.5, -0.45, -0.7), "e": Vector3(-0.8, -1, 0.2), "o": 0.9}
const LEFT_GRABS := {"at": Vector3(-0.13, -0.16, -0.62), "f": Vector3(0.45, 0.45, -0.77), "p": Vector3(0.75, -0.2, -0.3), "e": Vector3(-0.7, -1, 0.1), "o": 0.35}

var turn := NAN                    ## rad: how the fist lies round the handle, NAN = the best one for the raised shovel
var _shovel: Node3D
var _down := false
var _from_r: Array = LOW
var _at: Array = LOW
var _left: Dictionary[String, Pose] = {}


func _init(hands: FirstPerson, data: Dictionary) -> void:
	super(hands, data)
	for key: String in ["low", "waits", "grabs"]:
		_left[key] = _ready_keys([[0.0, {"low": LEFT_LOW, "waits": LEFT_WAITS, "grabs": LEFT_GRABS}[key]]] as Array[Array], "l", Vector3.ZERO)[0]


## `down` = it lies or crawls: the cut goes to the ground.
func begin(down: bool) -> void:
	_down = down
	if _shovel == null:
		_shovel = _hands.models.held("mpl50", true)
		if _shovel:
			_hands.add_child(_shovel)
	if not active:
		_hands.keep_bones()
		_at = LOW
	_from_r = _at
	if is_nan(turn):
		turn = _best_turn()
	_go("draw")


func strike() -> void:
	if active and phase != "return":
		_from_r = _at
		_go("throw")


func cancel(now := false) -> void:
	if not active:
		return
	if now:
		_end()
	elif phase != "return" and phase != "throw":
		_from_r = _at
		_go("return")


func _end() -> void:
	if _shovel:
		_shovel.queue_free()
		_shovel = null
	super()


static func _mixed(a: Array, b: Array, k: float) -> Array:
	return [a[0].lerp(b[0], k), a[1].lerp(b[1], k), a[2].lerp(b[2], k)]


## The shovel for a fist at `p[0]`: +y = the handle to the blade, +x = the edge that leads.
static func frame_of(p: Array) -> Transform3D:
	var y: Vector3 = p[1].normalized()
	var x: Vector3 = (p[2] - y * p[2].dot(y)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), p[0])


func update(dt: float) -> void:
	if not active:
		return
	_clock += dt
	_t += dt
	# critically damped springs of the view back to rest
	var decay := exp(-13.0 * dt)
	var c := _kick_v + 13.0 * _kick
	_kick = (_kick + c * dt) * decay
	_kick_v = (_kick_v - 13.0 * c * dt) * decay
	view = _kick
	if phase == "draw" and _t >= RAISE:
		_go("hold")
	if phase == "throw" and _t >= STRIKE + REST:
		_from_r = _at
		_go("return")
	if phase == "return" and _t >= AWAY:
		_end()
		return
	_gun_k = 1.0 if _hands.gun == null or phase in ["hold", "throw"] else minf(1.0, _t / GUN_GONE) ** 1.7 if phase == "draw" else clampf((AWAY - _t) / (AWAY - 0.12), 0.0, 1.0) ** 1.5
	_hands.throwing = true
	_on_gun("l", _gun.l)
	_on_gun("r", _gun.r)
	var l: Pose = _now.l
	var on := 1.0
	var w := 1.0
	match phase:
		"draw":
			var k := _ease(_t / RAISE)
			_at = _mixed(LOW, UP, k)
			l.mix(_gun.l, _left.waits, k)
			w = _ease((_t - 0.06) / 0.1)
			on = _ease(_t / 0.09)
		"hold":
			_at = UP.duplicate()
			_at[0] += Vector3(0.0022 * sin(_clock * 9.1), 0.003 * sin(_clock * 7.3), 0.0)
			l.copy(_left.waits)
			l.at += Vector3(0.0, 0.003 * sin(_clock * 6.1), -0.03 * _ease(_t / 0.26))
		"throw":
			var k := clampf(_t / STRIKE, 0.0, 1.0)
			_at = _mixed(_from_r, CUT_DOWN if _down else CUT, k * k * (3.0 - 2.0 * k))
			l.mix(_from.l, _left.grabs, _ease(_t / 0.1))
			if _t - dt < CONTACT and _t >= CONTACT:
				_kick_v += Vector3(-0.5, 0.22, 0.16)
		"return":
			var k := _ease(_t / AWAY)
			_at = _mixed(_from_r, LOW, _ease(_t / (0.6 * AWAY)))
			l.mix(_from.l, _gun.l, k)
			w = 1.0 - _ease((_t - 0.5 * AWAY) / (0.3 * AWAY))
			on = 1.0 - _ease((_t / AWAY - 0.75) / 0.25)
	var held := frame_of(_at)
	var r: Pose = _now.r
	_fist(held, r)
	r.mix(_gun.r, r, w)
	if _hands.arms:
		_reach("r", r, on)
		_close(w * on)
		_reach("l", l, on)
		_fingers("l", _body().hold.stick.fingers, 0.0, l.o * on)
	_hands.lower_gun(_pivot, _gun_k, on)
	if _shovel:
		_shovel.visible = phase != "return" or _t < 0.7 * AWAY
		_shovel.transform = held


## The wrist for a fist round the handle. The left hand holds a stick as `hold.stick` says; the right hand is its mirror picture in the x of its bone.
func _fist(held: Transform3D, out: Pose) -> void:
	var hold: Dictionary = _body().hold.stick
	var stick := Transform3D(Basis(_mirrored(hold.q)), _vec(hold.p) * Vector3(-1, 1, 1))
	var hand := held * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * stick.affine_inverse()
	var frame := hand.basis * Basis(_quat(_body().frame.r)).inverse()
	out.at = hand.origin
	out.f = frame.x
	out.p = frame.y
	out.e = Vector3(0.6, -1.0, 0.15)


## A turn of the left hand or of its finger, for the right one.
static func _mirrored(a: Array) -> Quaternion:
	return Quaternion(a[0], -a[1], -a[2], a[3]).normalized()


## The fist of a raised shovel: the knuckles look ahead and to the left, the back of the hand to the right.
func _best_turn() -> float:
	var best := 0.0
	var most := -INF
	for i in 72:
		turn = TAU * i / 72.0
		_fist(frame_of(UP), _now.r)
		var good: float = _now.r.f.normalized().dot(Vector3(-0.45, 0.1, -0.88)) + 0.5 * _now.r.p.normalized().dot(Vector3(-0.9, 0.0, 0.3))
		if good > most:
			most = good
			best = turn
	return best


## The right fingers close round the handle.
func _close(k: float) -> void:
	var bones := _hands.skeleton()
	var grasp: Dictionary = _body().hold.stick.fingers
	for title in FINGERS:
		var bone := bones.find_bone(title + "_r")
		bones.set_bone_pose_rotation(bone, bones.get_bone_pose_rotation(bone).slerp(_mirrored(grasp[title + "_l"]), clampf(k, 0.0, 1.0)))
