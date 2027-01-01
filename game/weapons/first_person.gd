class_name FirstPerson
extends Node3D
## The gun in the own hands (class FirstPerson of actors.js): it bobs, sways behind the mouse, kicks, breathes in the
## sights and goes to the eye. A child of the camera. The arms come from the module `players`; without them the gun
## hangs where the hands would hold it.

signal clip_event(title: String)       ## mag_out, mag_in, bolt, round_in, … of the clip that plays

const FADE_IN := 0.06
const FADE_OUT := 0.15
const HOLD_MAX := 4.0        ## s: the breath is held at most
const HOLD_TIRED := 3.0      ## s: the sway is heavier after it
const LEGS_TIME := 0.25

## What the player does in this frame.
class Motion:
	var speed := 0.0
	var on_floor := true
	var crouched := false
	var sway := -1.0          ## the factor of the breath sway of a rested gun, −1 = by the stance
	var legs := false         ## the bipod stands open
	var hold := false         ## the key of the breath
	var turn := Vector2.ZERO  ## the turn of the view since the last frame, rad

var models: GunModels
var clips: Dictionary = {}             ## weapon_anims.json
var aims: Dictionary = {}              ## `aim` and `eye` of chars_meta.json for this body
var body := "m"
var arms: Node3D                       ## players.first_person(look), or null
var scope: Scope

var w := -1
var gun: Node3D
var places: Dictionary = {}            ## S of GunModels.fitted
var lens: MeshInstance3D
var ads := 0.0
var aim_off := Vector2.ZERO            ## rad (x yaw, y pitch): the breath; the bullet follows it
var throwing := false                  ## ThrowView moves the hands
var shown := true:
	set(on):
		shown = on
		visible = on and gun != null

var _key := ""
var _clean: Array[Transform3D] = []    ## the bones without the work of a view (ThrowView), [] = no view moves them
var _rest := Transform3D.IDENTITY      ## the gun in the axes of the actor in the aim pose
var _grip := Transform3D.IDENTITY      ## the gun in the axes of the right hand
var _hand := -1
var _actor := Transform3D.IDENTITY     ## the actor in the axes of the camera
var _ads_pose := Transform3D.IDENTITY
var _parts: Dictionary[String, Node3D] = {}
var _flash: MuzzleFlash
var _clip := ""
var _clip_t := 0.0
var _clip_dur := 0.0
var _clip_fade := FADE_IN
var _load: Arsenal.Load                ## of the clip of a reload: it can jump over rounds that are not missing
var _idle_t := 0.0
var _raise := 0.0
var _legs := 0.0
var _bob := 0.0
var _sway := Vector2.ZERO
var _sway_v := Vector2.ZERO
var _kick := Vector3.ZERO              ## z back (m), pitch, yaw
var _kick_v := Vector3.ZERO
var _t := 0.0
var _hold := 1.0
var _held := 0.0
var _tired := 0.0


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


func setup(gun_models: GunModels, meta: Dictionary, anims: Dictionary, optics: Scope) -> void:
	models = gun_models
	clips = anims
	scope = optics
	aims = meta


## The arms of a look, or null; `body_id` = its body, "m" or "f".
func set_arms(node: Node3D, body_id: String) -> void:
	if arms:
		arms.queue_free()
	var works := not _clean.is_empty()
	_clean.clear()
	arms = node
	body = body_id
	if arms:
		add_child(arms)
		for mesh: VisualInstance3D in arms.find_children("*", "VisualInstance3D", true, false):
			mesh.layers = GunModels.LAYER_OWN      # else the thumb is large in the picture of a scope
		_hand = skeleton().find_bone("hand_r")
	var was := w
	var mods: Array = str_to_var(_key.get_slice("|", 1)) if _key else []
	_key = ""
	w = -1
	if was >= 0:
		hold(was, mods)
	if works:
		keep_bones()


## A view begins to move the arms: the bones stay as they are now for `restore_bones`. The clips move only some of the bones, so a
## shoulder or a finger without a track would keep its place. A view that begins before the bones of the last one are back changes nothing.
func keep_bones() -> void:
	if arms == null or _clean:
		return
	var bones := skeleton()
	for i in bones.get_bone_count():
		_clean.append(bones.get_bone_pose(i))


## Once in a frame before `update`: takes the arms back out of the work. `works` = a view goes on.
func restore_bones(works: bool) -> void:
	if arms:
		var bones := skeleton()
		for i in _clean.size():
			bones.set_bone_pose(i, _clean[i])
	if not works:
		_clean.clear()


## Gun `number` with its modules into the hands; −1 = empty hands.
func hold(number: int, mods: Array) -> void:
	var key := "%d|%s" % [number, mods] if number >= 0 else ""
	if key == _key and (number < 0) == (gun == null):
		return
	var same := number == w and number >= 0      # new modules on the gun in the hands: it is not drawn again
	_key = key
	w = number
	_clip = ""
	_legs = 0.0
	_parts.clear()
	places = {}
	lens = null
	_flash = null
	if scope:
		scope.lens = null
	if gun:
		gun.queue_free()
		remove_child(gun)
		gun = null
	if number < 0:
		visible = false
		return
	var fit := models.fitted(number, mods, true)
	if fit.is_empty():
		_key = ""
		w = -1
		return
	gun = fit.node
	places = fit.S
	add_child(gun)
	for role: String in Guns.roles(clips[Arsenal.poses(number)]):
		var node := GunModels.part(gun, role)
		if node:
			_parts[role] = node
	var id := Arsenal.poses(number)
	_set_actor()
	var aim: Dictionary = aims.aim[body][id]
	_rest = Transform3D(Basis(Quaternion(aim.quat[0], aim.quat[1], aim.quat[2], aim.quat[3]).normalized()), Vector3(aim.pos[0], aim.pos[1], aim.pos[2]))
	if arms:
		# the gun can change while the hands work: the grip is that of the arms at rest
		var works := not _clean.is_empty()
		restore_bones(false)
		arms.call("pose", id, 0.0, 1.0, "", 0.0, 0.0)
		_grip = _hand_pose().affine_inverse() * _rest
		if works:
			keep_bones()
	# in the sights the line of the sights lies on the axis of the view, the eye behind it
	_ads_pose = Transform3D(Basis.IDENTITY, Vector3(-places.x, -places.y, -places.eye)) * (_actor * _rest).affine_inverse()
	var e := Arsenal.effective(number, mods)
	if e.flash > 0.0:
		_flash = MuzzleFlash.new(true, 1)
		_flash.layers = GunModels.LAYER_OWN
		places.muzzle.add_child(_flash)
	if places.lens and scope:
		lens = GunModels.disc(places.lens.r)
		lens.position = Vector3(places.lens.x, places.lens.y, places.lens.z)
		lens.layers = GunModels.LAYER_OWN
		lens.extra_cull_margin = 1.0       # the lens of a short eye relief is before the near plane of the camera
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.material_override = scope.material
		lens.visible = false
		gun.add_child(lens)
		scope.configure(places.scope.id, places.scope.scope, places.lens.r)
		scope.lens = lens
	visible = shown
	_idle_t = 0.0
	_raise = 0.0
	if not same:
		play("draw", 0.0, 0.0)
		if arms == null:
			_raise = 1.0      # nobody lifts it: it comes up from below
	_place(0.0)


## The eye of the aim pose is at the camera.
func _set_actor() -> void:
	var eye: Array = aims.eye[body]
	_actor = Transform3D(Basis(Vector3.UP, PI), Vector3(eye[0], -eye[1], eye[2]))
	if arms:
		arms.transform = _actor


## The right hand in the axes of the actor.
func _hand_pose() -> Transform3D:
	return _bones_at() * skeleton().get_bone_global_pose(_hand)


func skeleton() -> Skeleton3D:
	return arms.get("skeleton")


func _bones_at() -> Transform3D:
	var out := Transform3D.IDENTITY
	var node: Node3D = skeleton()
	while node != arms:
		out = node.transform * out
		node = node.get_parent()
	return out


## A bone in the axes of this node; without arms its place on the gun.
func bone_at(title: String) -> Transform3D:
	if arms == null:
		return hand_at(title.right(1))
	return arms.transform * _bones_at() * skeleton().get_bone_global_pose(skeleton().find_bone(title))


## Hand "l" or "r" in the axes of this node.
func hand_at(side: String) -> Transform3D:
	if arms:
		return bone_at("hand_" + side)
	var grip := GunModels.part(gun, "grip_" + side) if gun else null
	return gun.transform * grip.transform if grip else Transform3D(Basis.IDENTITY, Vector3(0.12 if side == "r" else -0.12, -0.2, -0.35))


## The gun goes `k` (0..1) under the view, about the wrist `pivot`; with arms it stays in the right hand (`w` = how much
## that hand has its new place).
func lower_gun(pivot: Vector3, k: float, w: float) -> void:
	visible = true
	if gun == null:
		return
	gun.visible = k < 1.0
	if arms:
		gun.transform = gun.transform.interpolate_with(_actor * _hand_pose() * _grip, w)
		return
	var e := smoothstep(0.0, 1.0, k)
	var turn := Basis.from_euler(Vector3(-0.75, 0.35, 0.45) * e, EULER_ORDER_XYZ)
	gun.transform = Transform3D(turn, pivot - turn * pivot + Vector3(0.05, -0.42, 0.10) * e) * gun.transform


## Plays a clip once in `dur` s (0 = its own length). False: the gun has no such clip.
func play(title: String, dur := 0.0, fade := FADE_IN) -> bool:
	if w < 0:
		return false
	var set_: Dictionary = clips[Arsenal.poses(w)].clips
	if not set_.has(title):
		return false
	_clip = title
	_clip_t = 0.0
	_clip_dur = dur if dur > 0.0 else float(set_[title].duration)
	_clip_fade = fade
	_load = null
	return true


## The time in the clip `clip` after `t` s.
func _clip_at(clip: Dictionary, t: float) -> float:
	return _load.at(t) / _load.whole * float(clip.duration) if _load else t / _clip_dur * float(clip.duration)


## A reload in `dur` s; `empty`: it also works the bolt. `load` = its rounds, when they go in one by one.
func reload(empty: bool, dur: float, load: Arsenal.Load = null) -> void:
	if not play("reload_empty" if empty else "reload", dur):
		play("reload", dur)
	if load and load.each > 0.0:
		_load = load


## The reload ends after the rounds that are in: `_load` has its new end.
func cut_reload() -> void:
	if _load and _clip.begins_with("reload"):
		_clip_dur = _load.all


func stop_reload() -> void:
	if _clip.begins_with("reload"):
		_clip = ""


## The PG-7V in the tube.
func set_round(on: bool) -> void:
	if w == Arsenal.RPG and _parts.has("mag"):
		_parts.mag.visible = on


## `look`: the flash of this shot.
func fire(look: MuzzleFlash.Shot) -> void:
	if gun == null:
		return
	# from the hip the clip moves the arms too: the springs give half of the kick then
	var k := 0.5 + 0.5 * ads if play("fire") and arms else 1.0
	if w == Arsenal.RPG:
		set_round(false)
	var r: Array = Arsenal.guns[w].recoil
	_kick_v += Vector3(r[0], r[1], randf_range(-1.0, 1.0) * r[2]) * 25.0 * k
	if _flash:
		_flash.add(Transform3D.IDENTITY, look)


## The hose and the pressure shake the gun a little.
func shake_gun(dt: float) -> void:
	_kick_v += Vector3(randf_range(0.0, 1.0) * 0.25, randf_range(-1.0, 1.0) * 0.2, randf_range(-1.0, 1.0) * 0.2) * dt * 60.0 * 0.1


## The breath for the HUD: 1..0 while it is held, −1..0 in the pause after it, NAN = neither.
func breath() -> float:
	return -_tired / HOLD_TIRED if _tired > 0.0 else 1.0 - _held / HOLD_MAX if _held > 0.0 else NAN


## `e` = the way to the sights, eased: 0 = at the hip, 1 = at the eye.
func update(dt: float, move: Motion, e: float) -> void:
	ads = e
	if scope:
		scope.active = lens != null and visible and e > 0.01
		if lens:
			lens.visible = scope.active
	if throwing and gun == null:
		# empty hands throw: the arms stand as on a rifle
		visible = true
		if arms:
			_set_actor()
			arms.call("pose", "ak74m", 0.0, 1.0, "", 0.0, 0.0)
		return
	visible = shown and gun != null
	if gun:
		gun.visible = true
	if not visible or dt <= 0.0:
		aim_off = Vector2.ZERO
		return
	_t += dt
	_idle_t += dt
	_step_clip(dt)
	_raise = maxf(0.0, _raise - dt / 0.35)
	if places.legs:
		var to := clampf(_legs + (dt if move.legs else -dt) / LEGS_TIME, 0.0, 1.0)
		if to != _legs:
			_legs = to
			GunModels.set_legs(places.legs, to)
	# the bob of a walk
	if move.on_floor and move.speed > 0.3:
		_bob += dt * PI * move.speed / 1.4
	var amp := minf(1.0, move.speed / 3.0) if move.on_floor else 0.0
	var bob := Vector2(sin(_bob) * 0.008, absf(sin(_bob)) * 0.012) * amp
	# the gun lags behind the mouse
	var n := ceili(dt * 120.0)
	var h := dt / n
	for i in n:
		_sway_v += (-move.turn * 3.0 / dt - _sway * 60.0 - _sway_v * 12.0) * h
		_sway = (_sway + _sway_v * h).clampf(-0.03, 0.03)
	# the kick: critically damped springs (an exact step)
	var decay := exp(-20.0 * dt)
	var c := _kick_v + 20.0 * _kick
	_kick = (_kick + c * dt) * decay
	_kick_v = (_kick_v - 20.0 * c * dt) * decay
	_breathe(dt, move, e)
	_place(e, bob)


func _breathe(dt: float, move: Motion, e: float) -> void:
	var want := 1.0
	if _tired > 0.0:
		_tired -= dt
		_held = 0.0
		want = 2.5
	elif e > 0.9 and move.hold:
		_held += dt
		want = 0.15
		if _held > HOLD_MAX:
			_tired = HOLD_TIRED
			_held = 0.0
	else:
		_held = 0.0
	_hold += (want - _hold) * minf(1.0, dt * 5.0)
	var stance := move.sway if move.sway >= 0.0 else 0.6 if move.crouched else 1.0
	var a: float = places.sway * stance * (1.0 + move.speed / 1.5) * _hold
	aim_off = Vector2(a * (0.6 * sin(1.3 * _t) + 0.4 * sin(0.7 * _t + 1.0)), 0.8 * a * (0.6 * sin(1.9 * _t + 0.5) + 0.4 * sin(0.9 * _t)))


func _step_clip(dt: float) -> void:
	if _clip == "":
		return
	var clip: Dictionary = clips[Arsenal.poses(w)].clips[_clip]
	var from := _clip_t
	_clip_t += dt
	var was := _clip_at(clip, from)
	var now := _clip_at(clip, _clip_t)
	var jumps := _load != null and from <= _load.cut and _clip_t > _load.cut      # not the sounds of what it leaves out
	for ev: Array in clip.events:
		if ev[0] > was and ev[0] <= now and not jumps:
			clip_event.emit(ev[1])
	if _clip_t >= _clip_dur:
		_clip = ""


## The pose of the arms, the parts and the holder for the state of now.
func _place(e: float, bob := Vector2.ZERO) -> void:
	var id := Arsenal.poses(w)
	var weight := 0.0
	var at := 0.0
	var own := _rest
	var clip: Dictionary = {}
	if _clip:
		clip = clips[id].clips[_clip]
		at = _clip_at(clip, _clip_t)
		weight = clampf(minf(_clip_t / _clip_fade if _clip_fade > 0.0 else 1.0, (_clip_dur - _clip_t) / FADE_OUT), 0.0, 1.0) * (1.0 - 0.85 * e)
	for role: String in _parts:
		_parts[role].transform = _track(clip[role], at) if clip.has(role) else Transform3D.IDENTITY
	for role: String in Guns.HIDDEN:
		if _parts.has(role):
			_parts[role].visible = Guns.shown(clip.get("show", {}), role, at)
	if arms:
		arms.call("pose", id, _idle_t, e, _clip, at, weight)
		own = _hand_pose() * _grip
	if clip.has("W"):       # the right hand leaves the grip: the gun has a way of its own, and in the sights it stays at the eye
		own = own.interpolate_with(_rest, e).interpolate_with(_track(clip.W[body], at), weight)
	gun.transform = _actor * own

	var r := _raise * _raise
	var hip := Transform3D(Basis.from_euler(Vector3(_sway.y + _kick.y - 0.6 * r, _sway.x + _kick.z, 0.3 * r), EULER_ORDER_XYZ), Vector3(bob.x, -bob.y - 0.25 * r, _kick.x + 0.05 * r))
	if e > 0.0:
		var turn := Basis.from_euler(Vector3(aim_off.y + 0.3 * _sway.y + _kick.y, aim_off.x + 0.3 * _sway.x + _kick.z, 0.0), EULER_ORDER_XYZ)
		var eye := Transform3D(turn * _ads_pose.basis, turn * _ads_pose.origin + Vector3(0.15 * bob.x, -0.15 * bob.y, 0.6 * _kick.x))
		hip = Transform3D(Basis(hip.basis.get_rotation_quaternion().slerp(eye.basis.get_rotation_quaternion(), e)), hip.origin.lerp(eye.origin, e))
	aim_off *= e
	transform = hip


## A track of weapon_anims.json at `t` s: {p: [x, y, z, …], q: [x, y, z, w, …]}.
func _track(track: Dictionary, t: float) -> Transform3D:
	var fps: float = clips[Arsenal.poses(w)].fps
	var p: Array = track.p
	var q: Array = track.q
	var last := p.size() / 3 - 1
	var f := clampf(t * fps, 0.0, last)
	var i := mini(int(f), maxi(0, last - 1))
	var j := mini(i + 1, last)
	var k := f - i
	var a := Quaternion(q[4 * i], q[4 * i + 1], q[4 * i + 2], q[4 * i + 3]).normalized()
	var b := Quaternion(q[4 * j], q[4 * j + 1], q[4 * j + 2], q[4 * j + 3]).normalized()
	return Transform3D(Basis(a.slerp(b, k)), Vector3(p[3 * i], p[3 * i + 1], p[3 * i + 2]).lerp(Vector3(p[3 * j], p[3 * j + 1], p[3 * j + 2]), k))


## A place of the gun in the world, for the camera as it is drawn (`view`).
func _world(node: Node3D, view: Transform3D) -> Vector3:
	return view * (get_parent() as Node3D).global_transform.affine_inverse() * node.global_position


func muzzle_at(view: Transform3D) -> Vector3:
	return _world(places.muzzle, view) if gun and visible else view * Vector3(0.22, -0.18, -0.8)


## The front of the laser or the light; INF = the gun has none.
func beam_at(view: Transform3D) -> Vector3:
	return _world(places.beam, view) if gun and visible and places.beam else Vector3.INF
