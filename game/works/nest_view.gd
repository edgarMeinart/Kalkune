class_name NestView
extends ThrowView
## The own hands at the machine gun of a nest: the gun of the player goes down, both hands close round the spade grips and stay there while the gun
## turns and kicks. In a belt change the left hand opens the lid and the right one pulls the bolt.

const TAKE := 0.3                 ## s from the own gun to the grips
const AWAY := 0.35
const BEHIND := 0.085             ## m from the middle of a grip to the wrist, and
const BESIDE := 0.03              ## … from the grip to the middle of the palm
const LID := Vector4(0.03, 0.09, 0.74, 0.8)       ## parts of a belt change: the left hand leaves, is there, goes back, is back
const BOLT := Vector4(0.77, 0.82, 0.95, 1.0)

var gun: NestGun                  ## the gun in the hands

var _take := 0.0


func begin(of: NestGun) -> void:
	gun = of
	if not active:
		_hands.keep_bones()
	_take = 0.0
	_go("draw")


func cancel(now := false) -> void:
	if not active:
		return
	if now:
		_end()
	elif phase != "return":
		_go("return")


func update(dt: float) -> void:
	if not active:
		return
	_clock += dt
	_t += dt
	if phase == "draw" and _t >= GUN_GONE:
		_go("hold")
	if phase == "return" and _t >= AWAY or not is_instance_valid(gun):
		_end()
		return
	_gun_k = 1.0 if _hands.gun == null or phase == "hold" else (_t / GUN_GONE) ** 1.7 if phase == "draw" else (1.0 - _t / AWAY) ** 1.5
	_hands.throwing = true
	_on_gun("l", _gun.l)
	_on_gun("r", _gun.r)
	var on := 1.0
	var into := _hands.global_transform.affine_inverse()
	match phase:
		"draw", "hold":
			_take = minf(1.0, _take + dt / TAKE)
			for s: String in ["l", "r"]:
				var to := _grip_of(s, into)
				(_now[s] as Pose).mix(_gun[s], to, _ease(_take))
			on = _ease(_take * 3.0)
		"return":
			var k := _ease(_t / AWAY)
			for s: String in ["l", "r"]:
				(_now[s] as Pose).mix(_from[s], _gun[s], k)
			on = 1.0 - _ease((_t / AWAY - 0.75) / 0.25)
	if _hands.arms:
		var close: Dictionary = _body().hold.stick.fingers
		var mirrored := {}
		for title: String in close:       # the local turns of a finger are the same in both hands of this skeleton
			mirrored[title.trim_suffix("_l") + "_r"] = close[title]
		for s: String in ["l", "r"]:
			_reach(s, _now[s], on)
			_fingers(s, close if s == "l" else mirrored, _now[s].g * on, 0.0)
	_hands.lower_gun(_pivot, _gun_k, on)


static func _part(t: float, k: Vector4) -> float:
	return smoothstep(k.x, k.y, t) * (1.0 - smoothstep(k.z, k.w, t))


## The hand on its grip, in the axes of the view; on the lid or on the bolt in a belt change.
func _grip_of(s: String, into: Transform3D) -> Pose:
	var side := -1.0 if s == "l" else 1.0
	var axes := gun.axis().basis.orthonormalized()
	var out := Pose.new()
	out.f = into.basis * (axes * Vector3(-side * 0.12, 0.28, -0.95))
	out.p = into.basis * (axes * Vector3(-side * 0.92, 0.0, -0.38))
	out.e = into.basis * Vector3(side * 0.85, -0.75, 0.25)
	out.g = 1.0
	out.at = into * gun.mark("grip_" + s) - out.f.normalized() * BEHIND - out.p.normalized() * BESIDE
	var away := _part(gun.change, LID if s == "l" else BOLT) if gun.change >= 0.0 else 0.0
	if away > 0.0:
		var to := Pose.new()
		to.copy(out)
		var flat := s == "l"
		to.f = into.basis * (axes * Vector3(-side * 0.5, -0.1, -0.85))
		to.p = into.basis * (axes * (Vector3(0.1, -1.0, 0.1) if flat else Vector3(-1.0, 0.0, -0.2)))
		to.g = 0.35 if flat else 0.9
		to.at = into * (gun.lid_at() if flat else gun.bolt_at()) - to.f.normalized() * 0.12 - to.p.normalized() * 0.03
		out.mix(out, to, away)
	return out


func _end() -> void:
	super()
	gun = null
