class_name Actor
extends Puppet
## The body of a player, seen from outside: its clips from the state of the player, the gun in its hands, the hits and the
## death (actors.js). The node stands at the feet; the skeleton in it turns with the hips.

signal clip_event(title: String)                ## mag_out, mag_in, bolt, round_in, … as a clip passes them
signal threw(kind: int, at: Vector3)            ## the grenade leaves the hand

## What `update` needs of a player.
class State:
	var position := Vector3.ZERO        ## the feet; in a car the point of the seat (the pelvis goes there)
	var velocity := Vector3.ZERO
	var yaw := 0.0
	var pitch := 0.0
	var crouched := false
	var prone := false
	var on_floor := true
	var mounted := false                ## the gun lies on a sill …
	var sill := NAN                     ## … this high above the feet (NAN: not known)
	var peek := 0.0                     ## round a corner: −1 = left .. 1 = right
	var swims := false
	var ladder := {}                    ## {yaw: toward the rungs, h: m above its foot}
	var thrown := {}                    ## out of a car: {axis, k: 1 = lies in the air .. 0 = upright, h: its middle above the feet}
	var seat := ""                      ## "drive", "sit"
	var car := Quaternion.IDENTITY      ## the rotation of the car
	var ankles: Array[Vector3] = []     ## on the floor of the car
	var rel_yaw := 0.0                  ## the look against the car
	var seat_dead := false
	var pull := {}                      ## a zombie pulls him out of a car: {clip, t, at, yaw} (CarPulls)
	var headless := false               ## the own eye is in this body
	var port := {}                      ## his gun is in a port of a BTR: {at (the ball), way, up}
	var window := 0.0                   ## out of the window: the yaw of its side against the car, 0 = he sits inside
	var cover := 0.0                    ## behind a wall: 0 = stands .. 1 = hidden (CoverClips); the way there takes time
	var quick := false                  ## … he comes up at once: his shot is here
	var wall := NAN                     ## the yaw to his wall: his feet keep it while he looks to the sides
	var low := false                    ## on the way with the gun low; a run is bent
	var calm := false                   ## the gun hangs on the back
	var task := &""                     ## a clip of CoverClips for the whole body: he carries, builds, helps
	var task_t := 0.0                   ## s since its start, for one that runs once
	var face := Vector3.INF             ## the place that his head turns to
	var pace := 1.0                     ## of the clips of a person who stands or kneels
	var grips: Array[Transform3D] = []  ## his hands are at the grips of a mounted gun (`NestGun.grips`): left, right, −z = along the barrel
	var ride := {}                      ## on the way into the seat: {k: 0 = beside the door .. 1 = sits, at, right}

## The eye of this frame: what it does not see is not animated.
class View:
	var eye := Vector3.ZERO
	var planes: Array[Plane] = []

	func sees(at: Vector3, radius: float) -> bool:
		return planes.all(func(p: Plane) -> bool: return p.distance_to(at) < radius)

## One clip over the pose of the moment.
class Extra:
	var act: Act
	var clip: String
	var arm: bool                       ## a clip of the left arm goes along with a clip of the body
	var t := 0.0
	var length: float
	var fade_in: float
	var fade_out: float
	var weight: float
	var k := 0.0

## The one-shot clip of the gun.
class Shot:
	var load: Arsenal.Load            ## the rounds of a reload that go in one by one, null = all at once
	var speed := 1.0                  ## s of the clip in a second
	var title: String
	var clip: Guns.Clip
	var arms: Act
	var prone: Act
	var t := 0.0
	var length: float
	var fade_in: float
	var w := 0.0

class Spring:
	var turn := Vector3.ZERO
	var speed := Vector3.ZERO

## The hit capsules: from the head of bone `a` to that of `b` (or `ext` m past it), or `len` m from `a` in the direction
## `from` → `a`; `r` = the radius.
const BODY := [
	{"part": "pelvis", "a": "pelvis", "b": "spine_01", "r": 0.15, "mass": 12.0},
	{"part": "chest", "a": "spine_02", "b": "neck_01", "r": 0.17, "mass": 22.0},
	{"part": "head", "a": "head", "from": "neck_01", "len": 0.22, "r": 0.10, "mass": 5.0},
	{"part": "upperarm_l", "a": "upperarm_l", "b": "lowerarm_l", "r": 0.055, "mass": 2.2},
	{"part": "upperarm_r", "a": "upperarm_r", "b": "lowerarm_r", "r": 0.055, "mass": 2.2},
	{"part": "lowerarm_l", "a": "lowerarm_l", "b": "hand_l", "ext": 0.08, "r": 0.045, "mass": 1.6},
	{"part": "lowerarm_r", "a": "lowerarm_r", "b": "hand_r", "ext": 0.08, "r": 0.045, "mass": 1.6},
	{"part": "thigh_l", "a": "thigh_l", "b": "calf_l", "r": 0.085, "mass": 8.5},
	{"part": "thigh_r", "a": "thigh_r", "b": "calf_r", "r": 0.085, "mass": 8.5},
	{"part": "calf_l", "a": "calf_l", "b": "foot_l", "r": 0.06, "mass": 4.5},
	{"part": "calf_r", "a": "calf_r", "b": "foot_r", "r": 0.06, "mass": 4.5},
]
const PART_BONE := {"chest": "spine_02"}
## The actions that a player tells the others (`act {a}`: the index).
const ACTS := ["Vault", "Use", "Take", "Pin0", "Pin1", "Pin2", "Over", "Under", "Unpin", "Glass", "Unglass", "Pin5"]
const THROWS := ["ThrowReady", "ThrowOver", "ThrowUnder"]
const FLINCH := {"chest": [["spine_01", 0.3], ["spine_02", 0.4], ["spine_03", 0.3]], "head": [["neck_01", 0.64], ["head", 0.96]], "pelvis": [["pelvis", 0.5], ["spine_01", 0.3]]}
const SPINE := ["spine_01", "spine_02", "spine_03"]
const RIGHT := Vector3(-1, 0, 0)        ## of the actor, in the space of the skeleton
const SPRING_K := 220.0
const SPRING_C := 16.0
const FAR := 90.0
const NEAR := 30.0                      ## m: farther away the animation runs at 15 Hz
const SHADOW_NEAR := 12.0               ## m: nearer than this also behind the camera: its shadow is in the view
const CROUCH_DOWN := 0.10               ## m: the upright chest of a crouched player ends as high as the leaning one of the clip
const PRONE_TIME := 0.25
const CARRY_TIME := 0.22                ## s: the gun goes down for a sprint, or up
const AIR_MIN := 0.07                   ## s: shorter than this is a step of a stair
const TURN_AT := 0.95                   ## rad: the look against the feet that starts a turn on the spot
const TURN_MAX := 1.4
const TURN_CLIP := 0.6
const TURN_TIME := 0.5
const SILL_USUAL := 0.9
const SWIM_STROKE := 1.5                ## m/s of the clip SwimFwd at its own speed
const SWIM_HIPS := 1.06
const SWIM_UP := 0.34                   ## m: the body higher, so that it lies at the surface
const FADE_IN := 0.06
const FADE_OUT := 0.15
const PORT_OUT := 0.32                  ## m: the muzzle before the ball of a port
const COVER_UP := 0.45                  ## s: behind the wall to upright, down again, and up for a shot that is here
const COVER_DOWN := 0.35
const COVER_QUICK := 0.2
const COVER_FADE := 0.08               ## s: these clips begin where the one before ends; a longer mix moves the feet
const BENT_RUN := 2.0                   ## m/s: slower than this he walks also with a low gun
const FACE_MOST := 1.05                 ## rad: a head turns so far
const VERY_FAR := 90.0                  ## m: from here on 5 times a second
const DOWN := 0.2                        ## rad: how much a hidden person lowers his gun
const SLING := Transform3D(Basis(Vector3(0, 0, 1), Vector3(-0.9, -0.436, 0), Vector3(0.436, -0.9, 0)), Vector3(-0.05, 1.18, -0.17))      ## the gun on the back, at rest
# a gun with a stock at the shoulder (`_shoulder`)
const BLADE := 0.7                        ## rad: the line of the shoulders against the look, the left one ahead
const POCKET := Vector3(-0.045, 0.03, -0.035)      ## the middle of the stock against the right shoulder joint, in the axes of the look
const CHEEK := Vector2(0.16, 0.13)        ## rad: the head goes down to the stock, and over to it
const REACH := 0.92                       ## of the arm: a hand that is farther away goes back along the handguard …
const SLIDE := 0.10                       ## m: … at most so far
const UPRIGHT := 0.8                      ## the part of the lean of the hips that a person who stands and aims takes back …
const OVER_FEET := 0.5                    ## … and of their way behind the feet
const KICK := Vector2(0.022, 0.02)       ## m back and rad up of a round
const LEGS_TIME := 0.25                 ## s: the legs of a bipod open or fold
# the binoculars, in the axes of the look (`_look_through`)
const GLASS := Vector3(0, 0.026, -0.176)      ## their middle against the head joint: the eyecups touch the brow
const GLASS_TIME := 0.28                ## s: the hands bring them up, or go back
## The hands on their housings against their middle: the place of the palm, wrist -> knuckles, out of the palm, the way of the elbow.
const GLASS_HANDS := {
	"r": [Vector3(0.093, -0.012, -0.002), Vector3(-0.22, 0.72, -0.66), Vector3(-0.96, -0.1, 0.2), Vector3(0.45, -1.0, 0.1)],
	"l": [Vector3(-0.093, -0.012, -0.002), Vector3(0.22, 0.72, -0.66), Vector3(0.96, -0.1, 0.2), Vector3(-0.45, -1.0, 0.1)]}
const GLASS_PALM := 0.075               ## m from the wrist to the middle of the palm

var look: int
var shadow_only: bool
var _idles := false                     ## out of the view and without a fight: at most its shadow is in the picture, 15 poses a second do for it
var alive := true
var yaw := 0.0
var pitch := 0.0
var velocity := Vector3.ZERO
var gun := ""                           ## its id, "" = empty hands
var armored := false
var ragdoll: Ragdoll
var wounds: Wounds

var _bodies: Bodies
var _guns: Guns
var _world: World
var _port := {}
var _base: Act
var _base_key := ""
var _leaving: Array[Act] = []           ## the bases before, on their way out
var _base_in := 1.0
var _melts: Array[Quaternion] = []      ## the pose before a clip that is far from it, and its hips
var _melt_hips := Vector3.ZERO
var _melt_t := 0.0                      ## s that are left of the way from it
var _melt_s := 1.0
var _aim: Act
var _prone_aim: Act
var _carry: Act
var _shot: Shot
var _gun_key := ""
var _gun_number := -1
var _gun_node: Node3D
var _gun_places := {}
var _gun_rest := Transform3D.IDENTITY   ## in the space of the right hand
var _in_hand := Transform3D.IDENTITY    ## the same in this frame: in some clips the right hand leaves the grip
var _butt := Vector3.ZERO                ## of butt(), in the turn of the look
var _stock := Vector3.INF                ## the middle of the end of the stock on the gun, INF = it has none
var _part := 0.0                         ## how much of the pose is the aim of the gun
var _palm := Transform3D.IDENTITY        ## his left hand on the gun before the round: the clip of a round takes it off
var _slid := 0.0                         ## m that his left hand is nearer than in the clip: it does not go ahead again
var _stands := 0.0                       ## 1 = he stands still and upright with a gun
var _kick := 0.0                         ## 1 = he fired now
var _line := Quaternion.IDENTITY         ## of _line_up
var _gun_at := Transform3D.IDENTITY
var _gun_parts: Dictionary[String, Node3D] = {}
var _reload := 2.0
var _held: Node3D                       ## the charge on the right palm
var _held_rest := Transform3D.IDENTITY
var _held_arm: Act
var _held_k := 0.0
var _held_away := 0.0                   ## s: the hand is empty
var _held_stays := 0.0
var _throw := {}
var _glass: Node3D                      ## the binoculars at his eyes
var _glass_on := false                  ## … and his pose is that of them
static var _fingers: Dictionary[String, Dictionary] = {}      ## body -> `_bent_fingers`
var _glass_rest := Transform3D.IDENTITY      ## in the space of the right hand
var _sill: Act
var _sill_name := ""
var _sill_k := 0.0
var _springs: Dictionary[int, Spring] = {}
var _stroke := {}                     ## of the katana: {a, t, from, sweep, all, k}
var _stroke_now := Vector2.ZERO
var saw := 0                           ## the state of his chainsaw (Chainsaw.OFF …)
var _hit_clip := ""
var _hit_t := 0.0
var _hit_weight := 0.0
var _extras: Array[Extra] = []
var phase := 0.0                        ## 0..1: where his quiet loops begin, so that no two people breathe together
var far_sight := FAR                    ## m: farther away he is not drawn
var _cover := 0.0                       ## 0 = upright .. 1 = hidden
var _slung := false                     ## the gun is on his back
var _grips: Array[Transform3D] = []     ## of a mounted gun in his hands
var _face := Quaternion.IDENTITY        ## the turn of the head to `State.face`
var _dropped: RigidBody3D
var _dropped_t := 0.0
var _clock := 0.0
var _prone_t := 0.0                     ## 0 = upright .. 1 = lies
var _legs_t := 0.0
var _still := 0.0
var _offset := 0.0                      ## the hips toward a sideways move
var _bent := 0.0                         ## 1 = the bent run: the chest keeps the lean of the clip
var _free := 1.0                        ## 1 = the chest may go to the look, 0 = the clip has the whole body
var _twist := 0.0                       ## the part of it that the spine turns back
var _planted := NAN                     ## the yaw of the feet of a player who stands
var _turning := {}
var _carry_t := 0.0                     ## 0 = the gun is up .. 1 = carried in a sprint
var _busy := 0.0                        ## s: he shoots or reloads, no carry
var _air := 0.0
var _fall := 0.0
var _lay := -1                          ## the last `prone`; −1 = not known
var _peek := 0.0
var _low := 0.0                         ## 0 = upright .. 1 = crouches
var _wet := 0.0                         ## 0 = upright .. 1 = swims along
var _worn: MeshInstance3D               ## of `wear`
var _tilt := 0.0
var _swing := 0.0
var _seated := false
var _seat_dead := false
var _riding := false
var _ride_yaw := 0.0
var _feet_k := 0.0
var _ankles: Array[Vector3] = []
var _tossed := false
var _crouched := false
var _cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _init(world: World, bodies: Bodies, guns: Guns, which: int, shadow := false) -> void:
	look = which if which >= 0 and which < bodies.looks.size() else 0
	shadow_only = shadow
	_world = world
	_bodies = bodies
	_guns = guns
	var from := bodies.of(look)
	super(from, from.looks[str(look)])
	name = "Shadow" if shadow else "Actor"
	visible = false
	wounds = Wounds.new(self)
	for title in meshes:
		if title.begins_with("vest"):
			meshes[title].visible = false
		if shadow_only:
			meshes[title].mesh = Bodies.coarse(from, title)
	set_shadows(true)
	_set_base("Idle", 1.0)


## Does the body cast a shadow, with all that it holds? That of the own player does nothing else.
func set_shadows(on: bool) -> void:
	_cast = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow_only else GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):      # also the gun that fell
		m.cast_shadow = _cast


func _ready() -> void:
	advance(0.0)


# ---------------------------------------------------------------- what he wears and holds

func set_armor(on: bool) -> void:
	armored = on
	for title in meshes:
		if title.begins_with("vest"):
			meshes[title].visible = on


## A garment over his clothes, null = none (module `jobs`).
func wear(mesh: Mesh, over: Skin, far: float) -> void:
	if mesh == null:
		if _worn:
			_worn.queue_free()
			_worn = null
		return
	if _worn == null:
		_worn = MeshInstance3D.new()
		_worn.visibility_range_end = far
		_worn.cast_shadow = _cast
		skeleton.add_child(_worn)
		_worn.skeleton = NodePath("..")
	_worn.mesh = mesh
	_worn.skin = over


## `w` = the number of a gun that the arms hold, or anything else for empty hands.
func set_weapon(w: int, mods: Array = []) -> void:
	var id := Guns.poses(w) if Guns.held(w) else ""
	var key := "%s|%s" % [Guns.id(w), mods] if id else "c4" if w == Guns.C4 else ""
	if key == _gun_key and (id.is_empty() or _gun_node):
		return
	var model := _guns.model(_world, w, mods) if id else {}
	if key == _gun_key and model.is_empty():
		return                                    # its file is still on the way
	var had := gun
	_gun_key = key
	_gun_number = w if id else -1
	_drop_held()
	_end_throw()
	_stop_shot()
	if _gun_node:
		_gun_node.queue_free()
	_gun_node = null
	_gun_places = {}
	_gun_parts.clear()
	_legs_t = 0.0
	_carry_t = 0.0
	if id.is_empty() and alive and _base:       # the arms go down in 0.2 s
		for a: Act in [_aim, _prone_aim]:
			if a:
				_leaving.append(a)
		stop(_carry)
		stop(_sill)
	else:
		stop_all()
		_extras.clear()
		_leaving.clear()
		_base = null
		_base_key = ""
	_sill = null
	_sill_name = ""
	_aim = null
	_prone_aim = null
	_carry = null
	gun = id
	if key == "c4":
		_take_held()
	if id:
		_gun_rest = _hand_of(id)
		_line = _line_up(id)
		_gun_at = _gun_rest
		if not model.is_empty():
			_gun_node = model.node
			_gun_places = model.S
			_carry_node(_gun_node)
			_stock = _stock_of(id)
			_slid = 0.0
			_palm = Transform3D.IDENTITY
			for role: String in _guns.parts_of(id) + (["chain", "chain_b", "run"] if Guns.id(w) == "chainsaw" else []):
				var part := Guns.find(_gun_node, role)
				if part:
					_gun_parts[role] = part
		_reload = Guns.effect(w, mods).reload
		_aim = play("FP_%s_idle" % id if has_clip("FP_%s_idle" % id) else "Aim_%s" % id, false, 1.0)
		_prone_aim = play("AimProne_%s" % id)
		if has_clip("Carry_%s" % id):
			_carry = play("Carry_%s" % id)
			_carry.speed = 0.0                    # its time is the time of the sprint
		if had and had != id:
			_play_shot("draw", 0.0, 0.0)
	_set_base("Idle", 1.0)


func _carry_node(node: Node3D) -> void:
	skeleton.add_child(node)
	if node is GeometryInstance3D:      # a model of one mesh
		node.cast_shadow = _cast
	for m: GeometryInstance3D in node.find_children("*", "GeometryInstance3D", true, false):
		m.cast_shadow = _cast


## The turn that brings the barrel of the gun `id` to the look: its quiet clip holds it up to 5° beside it.
func _line_up(id: String) -> Quaternion:
	if not body.lines.has(id):
		stop_all()
		var a := play("FP_%s_idle" % id if has_clip("FP_%s_idle" % id) else "Aim_%s" % id, false, 1.0)
		play("Idle_lower", false, 1.0).speed = 0.0
		var way := Vector3.ZERO
		for i in 8:                                # the mean of a breath
			a.time = a.length * i / 8.0
			advance(0.0)
			var hips := _pelvis("Idle").basis.get_rotation_quaternion() * bone_pose(bones.pelvis).basis.get_rotation_quaternion().inverse()
			way += Quaternion(Vector3.UP, -PI) * hips * (bone_pose(bones.hand_r).basis * _gun_rest.basis * Vector3.FORWARD)
		body.lines[id] = Quaternion(way.normalized(), Vector3.BACK)
		stop_all()
	return body.lines[id]


## The middle of the last 3 cm of the gun: there the shoulder is.
func _stock_of(id: String) -> Vector3:
	if Guns.list[Guns.number(id)].cls not in ["rifle", "heavy"]:
		return Vector3.INF
	if not body.stocks.has(id):
		var parts: Array[Array] = []              # [how far back it can go, its way into the gun, its mesh]
		var into := _gun_node.global_transform.affine_inverse()
		for m: MeshInstance3D in _gun_node.find_children("*", "MeshInstance3D", true, false) + ([_gun_node] if _gun_node is MeshInstance3D else []):
			if m.mesh:
				var way := into * m.global_transform
				parts.append([(way * m.mesh.get_aabb()).end.z, way, m.mesh])
		parts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		# most parts lie far ahead of the end: nobody looks at their vertices
		var rear := -INF
		var near: Array[PackedVector3Array] = []
		for part in parts:
			if part[0] < rear - 0.03:
				break
			for i in (part[2] as Mesh).get_surface_count():
				var list: PackedVector3Array = part[1] * GunModels.points(part[2], i)
				near.append(list)
				for v in list:
					rear = maxf(rear, v.z)
		var low := INF
		var high := -INF
		for list in near:
			for v in list:
				if v.z > rear - 0.03:
					low = minf(low, v.y)
					high = maxf(high, v.y)
		body.stocks[id] = Vector3(0, (low + high) / 2.0, rear)
	return body.stocks[id]


## The gun in the space of the right hand, from the pose in which the build aimed it.
func _hand_of(id: String) -> Transform3D:
	if not body.hands.has(id):
		stop_all()
		play("Aim_%s" % id, false, 1.0)
		play("Idle_lower", false, 1.0)
		advance(0.0)
		var aim: Dictionary = body.aim[id]
		body.hands[id] = bone_pose(bones.hand_r).affine_inverse() * _placed(aim.pos, aim.quat)
		if has_clip("FP_%s_idle" % id):
			stop_all()
			play("FP_%s_idle" % id, false, 1.0)
			play("Idle_lower", false, 1.0)
			advance(0.0)
		body.chests[id] = bone_pose(bones.spine_03)
		stop_all()
	return body.hands[id]


static func _placed(p: Array, q: Array) -> Transform3D:
	return Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3]).normalized()), Vector3(p[0], p[1], p[2]))


## The model `title` of the module `weapons` for a hand: charge, f1, rgd5, rdg2.
func _model(title: String) -> Node3D:
	var weapons := _world.module(&"weapons")
	return weapons.held_model(title) if weapons and weapons.has_method("held_model") else null


## The charge on the open palm of the right hand.
func _take_held() -> void:
	_held = _model("charge")
	if _held == null:
		_held = Node3D.new()
	_carry_node(_held)
	var at: Dictionary = _bodies.more.charge[body.key]
	_held_rest = _placed(at.p, at.q)
	_held_arm = play("HoldC4")
	_held_k = 0.0
	_held_away = 0.0
	_held_stays = 0.0


func _drop_held() -> void:
	if _held:
		_held.queue_free()
		stop(_held_arm)
		_held = null


## The hand puts the charge on a wall.
func plant() -> void:
	if _held:
		play_act("PlantC4")
		_held_away = 0.9
		_held_stays = 0.5


func _step_held(delta: float, on: bool) -> void:
	if _held == null:
		return
	_held_stays = maxf(0.0, _held_stays - delta)
	_held_away = maxf(0.0, _held_away - delta)
	_held_k = move_toward(_held_k, 1.0 if on else 0.0, delta / 0.2)
	_held.visible = _held_k > 0.0 and (_held_away == 0.0 or _held_stays > 0.0)
	_held_arm.weight = over(0.999 * ease_in_out(_held_k))


## Where a sack lies between the palms, in the space of the skeleton: its bottom middle, x along it.
func between_palms() -> Transform3D:
	var at: Array[Vector3] = []
	for side: String in ["l", "r"]:
		var hand := bone_pose(bones["hand_" + side]).origin
		at.append(hand + hand.direction_to(bone_pose(bones["middle_01_" + side]).origin) * CoverClips.PALM)
	var x := at[0].direction_to(at[1]) * -1.0
	var z := x.cross(Vector3.UP).normalized()
	var turned := Basis(x, z.cross(x), z)
	return Transform3D(turned, (at[0] + at[1]) / 2.0 - turned.y * CoverClips.GRIP.y)


# ---------------------------------------------------------------- a grenade

## An action of ACTS.
func do_act(title: String) -> void:
	if title == "Glass":
		_take_glass()
	elif title == "Unglass":
		_drop_glass()
	elif title.begins_with("Pin"):
		_throw_start(int(title[3]))
	elif title == "Unpin":
		_throw_cancel()
	elif title == "Over" or title == "Under":
		# over the arm or from below; during the pin: when it is out
		if _throw and _throw.i == 0:
			_throw.want = 2 if title == "Under" else 1
	else:
		play_act(title)


## Both hands hold the binoculars at his eyes, and the gun hangs on his back, until `_drop_glass`.
func _take_glass() -> void:
	if not alive or _seated or _glass:
		return
	_end_throw()
	_stop_shot()
	_glass = _model("binoculars")
	if _glass == null:
		_glass = Node3D.new()
	_carry_node(_glass)


func _drop_glass() -> void:
	if _glass:
		_glass.queue_free()
		_glass = null


## A burning hand flare in the left hand: it takes it if it has none. null = the body cannot show it.
func flare_in_hand() -> Node3D:
	if _throw.is_empty():
		_throw_start(Grenades.FLARE)
	return _throw.node if _throw and _throw.kind == Grenades.FLARE and _throw.node.visible else null


## The left hand takes grenade `kind` (0 F-1, 1 RGD-5, 2 RDG-2b, 3 a hand flare), pulls the pin and waits behind the ear.
func _throw_start(kind: int) -> void:
	if not alive or _seated:
		return
	_end_throw()
	_drop_glass()
	var node := _model(Grenades.KINDS[kind].id)
	if node == null:
		node = Node3D.new()
	_carry_node(node)
	node.visible = false
	var at: Dictionary = _bodies.more.throw[body.key].hold["stick" if kind >= 2 else "egg"]
	# the lever lies under the thumb
	var lever := _named(node, "_lever")
	var turned := 0.0
	if lever:
		var to := (node.global_transform.affine_inverse() * lever.global_transform) * lever.get_aabb().get_center()
		turned = atan2(to.z, to.x)
	var pin := _named(node, "_cap")
	if pin == null:
		pin = _named(node, "_pin")
	var acts := []
	for clip: String in THROWS:
		var two := [play(clip), play(clip + "Low")]
		for a: Act in two:
			a.speed = 0.0                         # _step_throw sets its time
			a.once = true
		acts.append(two)
	_throw = {"kind": kind, "node": node, "pin": pin, "rest": _placed(at.p, at.q) * Transform3D(Basis(Vector3.UP, turned)), "acts": acts,
		"i": 0, "t": 0.0, "k": 0.0, "want": 0, "low": 1.0 if _crouched else 0.0, "out": false}


static func _named(node: Node, end: String) -> MeshInstance3D:
	for m: MeshInstance3D in node.find_children("*%s*" % end, "MeshInstance3D", true, false):
		return m
	return null


## The grenade goes back to the vest.
func _throw_cancel() -> void:
	if _throw:
		_throw.out = true
		_throw.node.visible = false


func _end_throw() -> void:
	if _throw.is_empty():
		return
	_throw.node.queue_free()
	for two: Array in _throw.acts:
		stop(two[0])
		stop(two[1])
	_throw = {}


func _step_throw(delta: float) -> void:
	if _throw.is_empty():
		return
	var numbers: Dictionary = _bodies.more.throw
	# the others see a throw that is on its way at once: a late pin goes at twice its speed
	_throw.t += 2.0 * delta if _throw.i == 0 and _throw.want else delta
	if _throw.i == 0:
		if not _throw.out:
			_throw.node.visible = _throw.t >= numbers.grab
		if _throw.pin and _throw.t >= numbers.pin:
			_throw.pin.visible = false
		if _throw.want and _throw.t >= numbers.ready:
			_throw.i = _throw.want
			_throw.t = 0.0
	var way: Dictionary = {} if _throw.i == 0 else numbers.over if _throw.i == 1 else numbers.under
	if way and _throw.node.visible and _throw.t >= way.release:
		_throw.node.visible = false
		threw.emit(_throw.kind, _throw.node.global_position)
	var length: float = way.dur if way else numbers.ready
	if _throw.out or (way and _throw.t > length - 0.22):
		_throw.k -= delta / 0.22
	else:
		_throw.k = minf(1.0, _throw.k + delta / 0.1)
	# the hips of a crouch lean ahead: the chest goes back up, else the gun in the one hand touches the ground
	_throw.low = move_toward(_throw.low, 1.0 if _crouched and _lay != 1 else 0.0, delta / 0.2)
	if _throw.k <= 0.0 and (_throw.out or way):
		_end_throw()
		return
	var k := ease_in_out(_throw.k)
	var p := ease_in_out(_prone_t)
	for i in 3:
		for low in 2:
			var a: Act = _throw.acts[i][low]
			a.weight = over(k) * (p if low else 1.0 - p) if i == _throw.i else 0.0
			a.time = minf(1.0, _throw.t / length) * a.length


# ---------------------------------------------------------------- the frame

## No clip runs but that of the stance.
func rests() -> bool:
	return _extras.is_empty() and _leaving.is_empty() and _throw.is_empty() and _shot == null and _glass_on == (_glass != null)


func update(delta: float, st: State, view: View) -> void:
	if not alive:
		_update_dead(delta)
		return
	position = st.position
	yaw = st.yaw
	pitch = 0.0 if st.seat_dead else st.pitch
	velocity = st.velocity
	_crouched = st.crouched
	var middle := st.position + (Vector3.ZERO if st.seat else Vector3(0, 0.9, 0))
	var far := middle.distance_to(view.eye)
	var seen := shadow_only or view.sees(middle, 1.3)
	_idles = not seen and st.calm
	visible = shadow_only or (far < far_sight and (far < SHADOW_NEAR or seen))
	if st.pull:
		_update_pulled(delta, st, far)
	elif st.seat:
		_update_seated(delta, st, far)
	else:
		_update_walking(delta, st, far)


## Dragged out of a car, on the ground under a zombie, up again: the whole body from the clip at its time.
func _update_pulled(delta: float, st: State, far: float) -> void:
	_seated = false
	_riding = false
	_set_sill(delta, NAN)
	_step_held(delta, false)
	_end_throw()
	_drop_glass()
	_reset_walk()
	if _gun_node:
		_gun_node.visible = false
	position = st.pull.at
	quaternion = Quaternion(Vector3.UP, st.pull.yaw)
	yaw = st.pull.yaw
	pitch = 0.0
	_offset = 0.0
	_twist = 0.0
	skeleton.position = Vector3.ZERO
	skeleton.rotation = Vector3(0, PI, 0)
	_set_base(st.pull.clip, 0.0, true)
	_base.time = clampf(st.pull.t, 0.0, _base.length)
	_animate(delta, minf(far, NEAR), true)
	if st.headless:
		skeleton.set_bone_pose_scale(bones.head, Vector3.ONE * 0.01)


func _reset_walk() -> void:
	_planted = NAN
	_turning = {}
	_lay = -1
	_carry_t = 0.0
	_wet = 0.0
	_tilt = 0.0
	_air = 0.0
	_fall = 0.0
	_swing = 0.0
	_prone_t = 0.0
	_low = 0.0
	for e in _extras:
		stop(e.act)
	_extras.clear()


func _update_seated(delta: float, st: State, far: float) -> void:
	_seated = true
	_seat_dead = st.seat_dead
	_ankles = st.ankles
	_port = st.port
	quaternion = st.car
	var clip := "Drive" if st.seat == "drive" else "Sit"
	_set_sill(delta, NAN)
	_step_held(delta, false)
	_end_throw()
	_drop_glass()
	_riding = not st.ride.is_empty()
	_feet_k = 1.0
	_reset_walk()
	if _riding:
		_update_ride(delta, st, far, clip)
		return
	# the driver holds the wheel, a dead occupant drops the pose of the gun: the whole body from the clip
	var full := clip == "Drive" or _seat_dead or gun.is_empty()
	if _gun_node:
		_gun_node.visible = not full
	_offset = 0.0 if _seat_dead else clampf(st.rel_yaw, -PI / 3.0, PI / 3.0)
	var hips := 0.0
	if st.window and not _seat_dead:
		# he shoots to all sides of his window: what the spine cannot turn, the hips do
		var to := st.window + wrapf(st.rel_yaw - st.window, -PI, PI)
		_offset = clampf(to, -TURN_MAX, TURN_MAX)
		hips = to - _offset
	_twist = _offset
	skeleton.rotation = Vector3(0, PI + hips, 0)
	skeleton.position = -(Basis(Vector3.UP, hips) * _sit_pelvis(clip))
	_free = 0.0 if full else 1.0
	_set_base(clip, 1.0, full)
	_animate(delta, far, full)


## The way into the seat or out of it: the clip, and the root on the path that the build made for it.
func _update_ride(delta: float, st: State, far: float, seat: String) -> void:
	var k: float = st.ride.k
	var clip := "CarDrive" if seat == "Drive" else "CarSitR" if st.ride.right else "CarSitL"
	var path: Array = _bodies.more.car[body.key][clip]
	var n := path.size() / 4 - 1
	var i := mini(n - 1, int(k * n))
	var at: Array[float] = []
	for c in 4:
		at.append(lerpf(path[4 * i + c], path[4 * i + 4 + c], k * n - i))
	var hips := _sit_pelvis(seat)
	if _gun_node:
		_gun_node.visible = false
	_offset = 0.0
	_twist = 0.0
	_free = 0.0
	pitch *= k
	# beside the car he stands upright, in it he leans with it
	var up := Quaternion(Vector3.UP, atan2(2.0 * (st.car.w * st.car.y + st.car.x * st.car.z), 1.0 - 2.0 * (st.car.x * st.car.x + st.car.y * st.car.y)))
	var start := up * (Vector3(-path[0], path[1], -path[2]) - hips) + st.position
	position += (st.ride.at - start) * (1.0 - ease_in_out(clampf(k / 0.75, 0.0, 1.0)))
	quaternion = up.slerp(st.car, k)
	skeleton.position = Vector3(-at[0], at[1], -at[2]) - hips
	skeleton.rotation = Vector3(0, PI + at[3], 0)
	_ride_yaw = basis.get_euler().y + at[3]
	_feet_k = smoothstep(0.8, 1.0, k)
	_set_base(clip, 0.0, true)
	_base.time = k * _base.length
	_animate(delta, far, true)


func _sit_pelvis(clip: String) -> Vector3:
	return _pelvis(clip).origin


## The pelvis of the first frame of a clip against the node, with the skeleton turned by π.
func _pelvis(clip: String) -> Transform3D:
	if not body.pelvis.has(clip):
		var a := body.library.get_animation(clip)
		var at := Transform3D(Basis(Vector3.UP, PI))
		for bone: String in ["Root", "pelvis"]:
			var local := skeleton.get_bone_rest(bones[bone])
			var p := a.find_track(NodePath("S:" + bone), Animation.TYPE_POSITION_3D)
			var r := a.find_track(NodePath("S:" + bone), Animation.TYPE_ROTATION_3D)
			if p >= 0:
				local.origin = a.position_track_interpolate(p, 0.0)
			if r >= 0:
				local.basis = Basis(a.rotation_track_interpolate(r, 0.0))
			at *= local
		body.pelvis[clip] = at
	return body.pelvis[clip]


func _speed_of(clip: String) -> float:
	return _bodies.speeds[clip][body.key]


func _update_walking(delta: float, st: State, far: float) -> void:
	if _seated:
		_seated = false
		_seat_dead = false
		quaternion = Quaternion.IDENTITY
		skeleton.position = Vector3.ZERO
		# out of a car: the feet stand as the clip left them, `_stand` turns them to the look
		if _riding:
			_offset = wrapf(st.yaw - _ride_yaw, -PI, PI)
		_riding = false
	if st.thrown:
		_tossed = true
		quaternion = Quaternion(st.thrown.axis, st.thrown.k * 1.5)
		position.y += 0.9 + st.thrown.k * (st.thrown.h - 0.9)
		position -= quaternion * Vector3(0, 0.9, 0)
	elif _tossed:
		_tossed = false
		quaternion = Quaternion.IDENTITY
	_busy = maxf(0.0, _busy - delta)
	var ladder := not st.ladder.is_empty()
	var aside := 0.0 if st.prone or st.thrown or st.swims or ladder else st.peek
	_peek += (aside - _peek) * (1.0 - exp(-11.0 * delta))
	if absf(_peek) < 0.005:
		_peek = 0.0
	var speed := Vector2(st.velocity.x, st.velocity.z).length()
	var ahead := Vector2(-sin(st.yaw), -cos(st.yaw))
	var forward := st.velocity.x * ahead.x + st.velocity.z * ahead.y
	var side := st.velocity.x * -ahead.y + st.velocity.z * ahead.x       # + = to the right
	var clip := "Idle"
	var rate := 1.0
	var armed := not gun.is_empty()
	var still := speed < 0.3 and not st.prone and st.thrown.is_empty() and not st.swims and not ladder and st.on_floor
	var full := false           # the whole body from the clip, the gun away
	var at := -1.0              # s: the clip stands at this time
	var steps := false          # a step aside: the hips stay on `yaw`
	if _lay >= 0 and _lay != int(st.prone) and st.thrown.is_empty() and not st.swims:
		play_act("LieDown" if st.prone else "GetUp", false, 0.12, 0.18)
	_lay = int(st.prone)
	_jump(delta, st, speed, armed)
	_prone_t = move_toward(_prone_t, 1.0 if st.prone else 0.0, delta / PRONE_TIME)
	_low = move_toward(_low, 1.0 if st.crouched and not st.prone and st.thrown.is_empty() and not st.swims and not ladder else 0.0, delta / 0.2)
	# the legs of the bipod open by themselves when the player lies still or rests the gun on a sill
	_step_cover(delta, st)
	_still = _still + delta if (st.prone or st.mounted) and speed < 0.2 else 0.0
	_move_legs(delta, _still > LEGS_TIME)
	if ladder:
		clip = "Climb"
		rate = 0.0
		full = true
	elif st.swims:
		# along: the whole body lies in the water (a shot brings the gun up again)
		full = speed >= 0.5 and forward > -0.2 * speed and not (armed and _busy > 0.0)
		clip = "SwimFwd" if full else "SwimIdle"
		if full:
			rate = clampf(Vector2(speed, st.velocity.y).length() / SWIM_STROKE, 0.7, 1.5)
	elif st.prone:
		clip = "ProneIdle"
		if speed >= 0.15:
			clip = "ProneCrawl"
			rate = clampf(speed / _speed_of(clip), 0.4, 1.6)
	elif st.task:
		clip = st.task
		full = true
		if clip == "SackCarry":
			rate = clampf(speed / _speed_of("Walk"), 0.6, 1.6)
		elif clip != "LiftKneel":
			at = st.task_t
	elif st.low and speed >= BENT_RUN:
		clip = "CoverRun"
		rate = clampf(speed / _speed_of("Jog"), 0.6, 1.6)
	elif _cover > 0.0 and speed < 0.3:
		clip = "CoverIdle" if _cover == 1.0 else "CoverRise"
		rate = st.pace
		if _cover < 1.0:
			at = (1.0 - _cover) * CoverClips.RISE
	elif st.crouched and st.thrown.is_empty():
		clip = "CrouchIdle"
		if speed >= 0.3:
			clip = "CrouchWalk"
			rate = clampf(speed / _speed_of(clip), 0.6, 1.6)
	elif st.thrown or _air > AIR_MIN:
		clip = "Jump"
	elif st.mounted and speed < 0.3 and armed:
		clip = "Sill0"
	elif speed >= 0.3 and speed < 2.0 and absf(side) > 1.4 * absf(forward):
		clip = "StepR" if side > 0.0 else "StepL"
		rate = clampf(speed / _speed_of(clip), 0.6, 1.6)
		steps = true
	elif speed >= 0.3:
		clip = "Walk" if speed < 2.0 else "Jog" if speed < 3.6 else "Sprint"
		rate = clampf(speed / _speed_of(clip), 0.6, 1.6)
	var back := forward < -0.3 * speed
	if back and speed >= 0.3 and not steps and not full:
		rate = -rate
	# sideways: the hips turn toward the move (up to 60°), the spine keeps the upper body on `yaw`
	var target := 0.0
	if full and st.swims:
		target = atan2(side, forward)
	elif speed >= 0.3 and not st.prone and not steps and not ladder:
		target = clampf(atan2(side, absf(forward)) * (-1.0 if back else 1.0), -PI / 3.0, PI / 3.0)
	if still:
		_stand(delta, st.yaw, clip == "Idle", st.wall)
	else:
		_planted = NAN
		_turning = {}
		_offset += (target - _offset) * minf(1.0, delta * 8.0)
	_twist = 0.0 if full else _offset
	skeleton.rotation = Vector3(0, st.yaw + PI - _offset, 0)
	if ladder:
		# the face to the rungs; the head and the chest turn a little toward the look
		_offset = wrapf(st.yaw - st.ladder.yaw, -PI, PI)
		skeleton.rotation.y = st.ladder.yaw + PI
		_twist = clampf(_offset, -0.6, 0.6)
		pitch = clampf(pitch, -0.5, 0.5) * 0.6
	if full or st.thrown:
		_drop_glass()
	var slung := _slung
	var looked := _glass_on
	_glass_on = _glass != null
	_grips.assign([] if full else st.grips)
	_slung = full and st.task or not _grips.is_empty() or st.calm and clip in ["Idle", "Walk", "Jog", "TurnL", "TurnR"] or _glass_on
	full = full or _slung
	_free = 0.0 if full or st.thrown else 1.0
	_bent = move_toward(_bent, 1.0 if clip == "CoverRun" else 0.0, delta / 0.2)
	if slung != _slung and _base and not st.task:
		_melt(GLASS_TIME if looked != _glass_on else 0.25)
		_base_key = ""
	if _gun_node:
		_gun_node.visible = not full or _slung and not ((_glass_on or _grips) and _stock == Vector3.INF)      # a pistol goes into its holster
	if clip == "Idle":
		rate = st.pace
	_swim_tilt(delta, st, full and st.swims, speed)
	var at_sill := _set_sill(delta, NAN if clip != "Sill0" else SILL_USUAL if is_nan(st.sill) else st.sill)
	if at_sill:
		clip = at_sill
	_step_held(delta, not st.swims and not ladder and st.thrown.is_empty() and not st.prone and not _glass_on)
	if full or st.thrown:
		_throw_cancel()
	_step_throw(delta)
	_set_base(clip, rate, full)
	if at >= 0.0:
		_base.speed = 0.0
		_base.time = minf(at, _base.length - 0.001)
	# the hands and the feet stay on the rungs: the time of the clip is the height
	if ladder:
		_base.time = fposmod(st.ladder.h / (2.0 * _bodies.more.rung), 1.0) * _base.length
	var carries := (clip == "Sprint" and rate > 0.0 or st.low and speed >= 0.3) and _carry and _busy == 0.0 and _shot == null and _throw.is_empty()
	_carry_t = move_toward(_carry_t, 1.0 if carries else 0.0, delta / CARRY_TIME)
	# an armed player who walks: the chest turns against the hips
	_turn_face(delta, st)
	_stands = move_toward(_stands, 1.0 if clip == "Idle" and armed and not full else 0.0, delta / 0.25)
	_swing = minf(1.0, speed / 2.0) if armed and not full and clip in ["Walk", "Jog", "CrouchWalk"] else 0.0
	_animate(delta, far, full)


## The jump: the push with the legs, and the legs that take the landing.
func _jump(delta: float, st: State, speed: float, armed: bool) -> void:
	var held := st.thrown or st.swims or st.ladder or st.prone
	if st.on_floor or held:
		if not held and _air > 0.25 and _fall > 2.0:
			var run := speed > 1.0
			play_act("JumpLand", armed, 0.05, 0.25 if run else 0.4, 0.38 if run else 0.0, clampf(_fall / 6.5, 0.35, 1.0) * (0.7 if run else 1.0))
		_air = 0.0
		_fall = 0.0
		return
	var was := _air
	_air += delta
	_fall = maxf(_fall, -st.velocity.y)
	if was <= AIR_MIN and _air > AIR_MIN and st.velocity.y > 1.2 and not st.crouched:
		play_act("JumpStart", armed, 0.05, 0.2)


## A person at a wall goes down and comes up; a gun that rests on the wall needs no way upright.
func _step_cover(delta: float, st: State) -> void:
	if st.mounted or st.prone:
		_cover = 0.0
	elif _base_key.begins_with("Sill") and st.cover == 1.0:
		_cover = 1.0
	else:
		_cover = move_toward(_cover, st.cover, delta * st.pace / (COVER_DOWN if st.cover > _cover else COVER_QUICK if st.quick else COVER_UP))


## Without the way there: he was in this pose before the page saw him.
func set_cover(k: float) -> void:
	_cover = k


## The part of the turn of the head to `st.face`; the bones get it after the clips.
func _turn_face(delta: float, st: State) -> void:
	var want := Quaternion.IDENTITY
	if st.face != Vector3.INF:
		var head := bone_world("head")
		var into := skeleton.global_basis.inverse().get_rotation_quaternion()
		var now := (skeleton.get_bone_global_pose(bones.head).basis.get_rotation_quaternion() * skeleton.get_bone_global_rest(bones.head).basis.get_rotation_quaternion().inverse()) * Vector3.BACK
		var from := _face.inverse() * now          # without the turn that he has already
		var by := Quaternion(from.normalized(), (into * (st.face - head.origin)).normalized())
		want = Quaternion.IDENTITY.slerp(by, minf(1.0, FACE_MOST / maxf(by.get_angle(), 0.01)))
	_face = _face.slerp(want, 1.0 - exp(-6.0 * delta))


## The feet of a player who stands stay where they are; the hips follow the look by steps. `clip`: he stands upright. `wall`: the yaw
## that the feet of a person at a wall keep.
func _stand(delta: float, to: float, clip: bool, wall := NAN) -> void:
	if is_nan(_planted):
		_planted = to - _offset
	if not is_nan(wall) and absf(wrapf(to - wall, -PI, PI)) < TURN_MAX:
		_planted = wrapf(rotate_toward(_planted, wall, 4.0 * delta), -PI, PI)
		_turning = {}
		_offset = clampf(wrapf(to - _planted, -PI, PI), -TURN_MAX, TURN_MAX)
		return
	var off := wrapf(to - _planted, -PI, PI)
	if _turning.is_empty() and absf(off) > TURN_AT:
		_turning = {"t": 0.0, "side": signf(off), "done": 0.0}
		if clip:
			play_act("TurnL" if off > 0.0 else "TurnR", true, 0.08, 0.1, 0.0, 1.0, TURN_CLIP / TURN_TIME)
	if _turning:
		_turning.t += delta
		var k := minf(1.0, _turning.t / TURN_TIME)
		var part := ease_in_out(k) * deg_to_rad(_bodies.more.turn)
		_planted += _turning.side * (part - _turning.done)
		_turning.done = part
		if k == 1.0:
			_turning = {}
		off = wrapf(to - _planted, -PI, PI)
	_offset = clampf(off, -TURN_MAX, TURN_MAX)
	if off != _offset:
		_planted = to - _offset


## `along`: he swims along, near the surface level, in a dive along his way.
func _swim_tilt(delta: float, st: State, along: bool, speed: float) -> void:
	_wet += ((1.0 if along else 0.0) - _wet) * minf(1.0, delta * 6.0)
	_tilt += ((clampf(atan2(st.velocity.y, speed), -1.2, 1.2) if along else 0.0) - _tilt) * minf(1.0, delta * 5.0)
	if _wet < 0.003:
		if skeleton.position.y != 0.0:
			skeleton.position.y = 0.0
			quaternion = Quaternion.IDENTITY
		return
	skeleton.position.y = SWIM_UP * _wet
	if _tossed:
		return
	quaternion = Quaternion(Vector3(-1, 0, 0).rotated(Vector3.UP, skeleton.rotation.y), _tilt)
	var hips := Vector3(0, SWIM_HIPS + SWIM_UP, 0)
	position += hips - quaternion * hips


func _move_legs(delta: float, open: bool) -> void:
	var legs: Variant = _gun_places.get("legs")
	if not legs:                       # null or {}: no bipod
		return
	var to := move_toward(_legs_t, 1.0 if open else 0.0, delta / LEGS_TIME)
	if to == _legs_t:
		return
	_legs_t = to
	var turned := Basis(Vector3.RIGHT, legs.fold * (1.0 - to))
	legs.node.transform = Transform3D(turned, legs.hinge - turned * legs.hinge)


## The legs at a sill `h` m above the feet (NAN: he is not at one): returns the clip of the height below it; the clip of the
## height above it gets its part here.
func _set_sill(delta: float, h: float) -> String:
	var k := 0.0
	var below := ""
	var above := ""
	if not is_nan(h):
		var heights: Array = _bodies.more.sills
		var x := clampf((h - heights[0]) / (heights[1] - heights[0]), 0.0, heights.size() - 1.0)
		var i := mini(heights.size() - 2, int(x))
		below = "Sill%d" % i
		above = "Sill%d" % (i + 1)
		k = x - i
	if above and above != _sill_name:
		stop(_sill)
		_sill = play(above + "_lower")
		_sill_name = above
		_sill_k = 0.0
	if _sill == null:
		return below
	_sill_k = move_toward(_sill_k, k, delta / 0.2)
	if _sill_k <= 0.0 and above.is_empty():
		stop(_sill)
		_sill = null
		_sill_name = ""
	else:
		_sill.weight = over(_sill_k)
		if _base:
			_sill.time = fposmod(_base.time, _sill.length)
	return below


# ---------------------------------------------------------------- the clips

## `full` = the whole body from the clip, also with a gun (the driver, a climber).
func _set_base(clip: String, rate: float, full := false) -> void:
	var lower := not gun.is_empty() and not full
	var key := clip + ("_lower" if lower else "")
	if key != _base_key:
		if _base:
			_leaving.append(_base)
		_base_in = 0.0 if _base else 1.0
		if _apart(clip) or _apart(_base_key):
			_melt(COVER_FADE if clip.begins_with("Cover") and _base_key.get_slice("_", 0) in ["Idle", "CoverIdle", "CoverRise"] else 0.2)
			_base_in = 1.0
		_base = play(key)
		_base_key = key
		if phase and clip in ["Idle", "CoverIdle", "LiftKneel"]:
			_base.time = phase * _base.length
	_base.speed = rate


## A pose of CoverClips is up to half a turn from the rest of a bone: the engine mixes it with another clip the wrong way round. So the
## body goes from its last pose to the new one by itself (`_from_melt`).
static func _apart(clip: String) -> bool:
	return clip.begins_with("Cover") or clip.begins_with("Sack") or clip.begins_with("LiftKneel")


func _melt(s: float) -> void:
	if not visible or not is_inside_tree():
		return
	for a in _leaving:
		stop(a)
	_leaving.clear()
	stop(_base)
	_base = null
	_melts.resize(skeleton.get_bone_count())
	for i in _melts.size():
		_melts[i] = skeleton.get_bone_pose_rotation(i)
	_melt_hips = skeleton.get_bone_pose_position(bones.pelvis)
	_melt_s = s
	_melt_t = s


func _from_melt(delta: float) -> void:
	if _melt_t <= 0.0:
		return
	_melt_t -= delta
	var k := 1.0 - smoothstep(0.0, 1.0, _melt_t / _melt_s)
	for i in _melts.size():
		skeleton.set_bone_pose_rotation(i, _melts[i].slerp(skeleton.get_bone_pose_rotation(i), k))
	skeleton.set_bone_pose_position(bones.pelvis, _melt_hips.lerp(skeleton.get_bone_pose_position(bones.pelvis), k))


func _fade_base(delta: float) -> void:
	_base_in = minf(1.0, _base_in + delta / 0.2)
	_base.weight = maxf(_base_in, 0.001)
	for i in range(_leaving.size() - 1, -1, -1):
		var a := _leaving[i]
		a.weight = minf(a.weight, 1.0) - delta / 0.2
		if a.weight <= 0.0:
			stop(a)
			_leaving.remove_at(i)


## Plays the clip once over the pose of the moment. `lower`: only the legs (the arms hold the gun); `length` = 0: the
## whole clip; `weight` = its part of the pose.
func play_act(clip: String, lower := false, fade_in := 0.1, fade_out := 0.2, length := 0.0, weight := 1.0, speed := 1.0) -> void:
	if not visible or not alive or _seated:
		return
	var arm := clip in ["Use", "Take", "PlantC4"]
	for o in _extras.duplicate():
		if o.clip == clip:
			stop(o.act)
			_extras.erase(o)
		elif o.arm == arm:
			o.weight = o.k
			o.fade_in = 0.0
			o.fade_out = 0.1
			o.length = minf(o.length, o.t + 0.1)
	var e := Extra.new()
	e.clip = clip
	e.arm = arm
	e.act = play(clip + ("_lower" if lower else ""), true)
	e.act.speed = speed
	e.length = length if length > 0.0 else e.act.length / speed
	e.fade_in = fade_in
	e.fade_out = fade_out
	e.weight = weight
	_extras.append(e)


func _step_extras(delta: float) -> void:
	for i in range(_extras.size() - 1, -1, -1):
		var e := _extras[i]
		e.t += delta
		if e.t >= e.length:
			stop(e.act)
			_extras.remove_at(i)
			continue
		var k := minf(minf(1.0, e.t / e.fade_in if e.fade_in > 0.0 else 1.0), (e.length - e.t) / e.fade_out)
		e.k = e.weight * ease_in_out(k)
		e.act.weight = over(e.k)


## The clip `title` of the gun once, in `length` s (0: its own length).
func _play_shot(title: String, length := 0.0, fade_in := FADE_IN, load: Arsenal.Load = null) -> bool:
	var clip: Guns.Clip = _guns.clips.get(gun, {}).get(title)
	if clip == null or not has_clip("FP_%s_%s" % [gun, title]):
		return false
	_stop_shot()
	_shot = Shot.new()
	_shot.title = title
	_shot.clip = clip
	_shot.length = length if length > 0.0 else clip.length
	_shot.fade_in = fade_in
	_shot.arms = play("FP_%s_%s" % [gun, title], true)
	_shot.load = load
	_shot.speed = clip.length / (load.whole if load else _shot.length)
	_shot.arms.speed = _shot.speed
	# a reload of a player who lies has a clip of its own
	if has_clip("Prone_%s_%s" % [gun, title]):
		_shot.prone = play("Prone_%s_%s" % [gun, title], true)
		_shot.prone.speed = _shot.arms.speed
	return true


func _stop_shot() -> void:
	if _shot == null:
		return
	stop(_shot.arms)
	stop(_shot.prone)
	for role: String in _shot.clip.parts:
		if _gun_parts.has(role):
			_gun_parts[role].transform = Transform3D.IDENTITY
	_shot = null


## The part of the gun clip in the pose now; the base clips get the rest.
func _step_shot(delta: float, p: float) -> float:
	if _shot == null:
		return 0.0
	var before := _shot.t
	_shot.t += delta
	var load := _shot.load
	var was := (load.at(before) if load else before) * _shot.speed
	var now := (load.at(_shot.t) if load else _shot.t) * _shot.speed
	var jumps := load != null and before <= load.cut and _shot.t > load.cut      # over the rounds that are not missing
	if jumps:
		for a: Act in [_shot.arms, _shot.prone]:
			if a:
				a.time += load.jump * _shot.speed
	for e: Array in _shot.clip.events:
		if e[0] > was and e[0] <= now and not jumps:
			if e[1] == "round_in" or e[1] == "mag_in":
				set_round(true)
			clip_event.emit(e[1])
	if _shot.t >= _shot.length:
		_stop_shot()
		return 0.0
	var w := clampf(minf(_shot.t / _shot.fade_in if _shot.fade_in > 0.0 else 1.0, (_shot.length - _shot.t) / FADE_OUT), 0.0, 1.0)
	if _shot.prone:
		_shot.arms.weight = w * (1.0 - p)
		_shot.prone.weight = w * p
	else:
		w *= 1.0 - p          # the arms of the clip belong to an upright chest: only the parts of the gun move
		_shot.arms.weight = w
	_shot.w = w
	return w


## `full`: no pose of the upper body for the gun.
func _animate(delta: float, far: float, full: bool) -> void:
	if not visible:
		return
	_clock += delta
	if (far > NEAR or _idles) and _clock < (1.0 / 15.0 if far < VERY_FAR else 0.2):
		return
	var step := _clock
	_clock = 0.0
	_stroke_now = _stroke_at(step)
	var p := ease_in_out(_prone_t)
	var w := 0.0 if full else _step_shot(step, p)
	_fade_base(step)
	if _aim:
		_aim.weight = 0.0 if full else (1.0 - w) * (1.0 - p)
		_prone_aim.weight = 0.0 if full else (1.0 - w) * p
	if _shot:                                    # a reload waits while the whole body climbs or swims, and goes on after it
		for a: Act in [_shot.arms, _shot.prone]:
			if a:
				a.speed = 0.0 if full else _shot.speed
				if full:
					a.weight = 0.0
	_step_extras(step)
	if _carry:
		var k := 0.0 if full else ease_in_out(_carry_t)
		_carry.weight = over(k)
		_carry.time = fposmod(_base.time, _carry.length) if _base_key.begins_with("Sprint") or _base_key.begins_with("CoverRun") else 0.0
	advance(step)
	if gun:
		share_twist(rests())
	_post_pose(step)
	_from_melt(step)
	_place_gun(p)


## Each thing in a hand goes with its bone.
func _place_gun(p: float) -> void:
	var hand := bone_pose(bones.hand_r)
	if _gun_node:
		_gun_at = _in_hand
		if _shot:
			for role: String in _shot.clip.parts:
				if _gun_parts.has(role):
					_gun_parts[role].transform = _shot.clip.at(_shot.clip.parts[role], _shot.arms.time)
			if _shot.prone and p > 0.5:
				var run: Array = _guns.prone.get("%s %s %s" % [body.key, gun, _shot.title], [])
				_gun_at = _gun_rest if run.is_empty() else _gun_rest.interpolate_with(hand.affine_inverse() * _shot.clip.at(run, _shot.arms.time), _shot.w)
		for role: String in Guns.HIDDEN:
			if _gun_parts.has(role):
				_gun_parts[role].visible = _shot != null and Guns.shown(_shot.clip.show, role, _shot.arms.time)
		if _stroke and gun and _gun_places.has("muzzle"):      # the blade goes ahead of the hands
			var a: float = _stroke.a
			var k := _stroke_now.x * _stroke_now.y
			var by := Basis(Vector3.BACK, 1.2 * _stroke_now.y) if is_nan(a) else Basis(Vector3.BACK, -1.3 * cos(a) * _stroke_now.y) * Basis(Vector3.RIGHT, 1.1 * k)
			_gun_at = Transform3D(_gun_at.basis * by, _gun_at.origin)
		if saw >= Chainsaw.IDLE:
			var much := 0.35 if saw in [Chainsaw.IDLE, Chainsaw.STUCK] else 1.0
			_gun_at.origin += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.004 * much
			var odd := Engine.get_process_frames() % 2 == 1
			var fast := saw in [Chainsaw.REVS, Chainsaw.CUTS]
			for row: Array in [["chain", not (fast and odd)], ["chain_b", fast and odd], ["run", fast]]:
				if _gun_parts.has(row[0]):
					_gun_parts[row[0]].visible = row[1]
		_gun_node.transform = hand * _gun_at if not _slung else bone_pose(bones.spine_03) * skeleton.get_bone_global_rest(bones.spine_03).affine_inverse() * SLING
		if _port and _seated:
			_gun_node.transform = skeleton.global_transform.affine_inverse() * _in_port()
	if _held:
		_held.transform = hand * _held_rest
	if _throw:
		_throw.node.transform = bone_pose(bones.hand_l) * _throw.rest
	if _glass:
		_glass.transform = hand * _glass_rest


## The gun in the world, its muzzle before the ball of the port.
func _in_port() -> Transform3D:
	var turn := Basis.looking_at(_port.way, _port.up)
	var m: Node3D = _gun_places.get("muzzle")
	var ahead := (_gun_node.global_transform.affine_inverse() * m.global_position) if m else Vector3(0, 0, -0.6)
	return Transform3D(turn, _port.at + _port.way * PORT_OUT - turn * ahead)


## After the clips: the turn of the hips and the spine, the pitch of the look, the hits. All in the space of the skeleton.
func _post_pose(delta: float) -> void:
	if _hit_clip:
		_hit_t += delta
		var a := body.library.get_animation(_hit_clip)
		if _hit_t >= a.length:
			_hit_clip = ""
		else:
			var moved: Dictionary = body.hits[_hit_clip]
			for bone: int in moved:
				var by := a.rotation_track_interpolate(moved[bone], 0.0).inverse() * a.rotation_track_interpolate(moved[bone], _hit_t)
				skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion.IDENTITY.slerp(by, _hit_weight))
	_aim_chest()
	_in_hand = _gun_rest
	if _shot and _shot.clip.way.has(body.key):       # the gun goes its own way: with the chest, which has turned to the look
		var at := bone_pose(bones.spine_03) * body.chests[gun].affine_inverse() * _shot.clip.at(_shot.clip.way[body.key], _shot.arms.time)
		_in_hand = _gun_rest.interpolate_with(bone_pose(bones.hand_r).affine_inverse() * at, _shot.w)
	var hand := (bone_pose(bones.hand_r) * _in_hand).affine_inverse() * bone_pose(bones.hand_l) if gun else Transform3D.IDENTITY
	if _shot and _shot.title == "fire" and _palm != Transform3D.IDENTITY:
		hand = _palm
	elif _shot == null:
		_palm = hand
	if _swing > 0.0 and not _seated:
		var a := _base.time / _base.length * TAU
		var k := _swing * (1.0 - _carry_t)
		turn(bones.spine_02, Quaternion(Vector3.UP, 0.075 * k * cos(a)) * Quaternion(RIGHT, 0.02 * k * cos(2.0 * a)))
	if _cover > 0.0 and gun and not _slung:
		# both arms round the line through the shoulders: the hands stay on the gun
		var by := Quaternion(bone_pose(bones.upperarm_r).origin.direction_to(bone_pose(bones.upperarm_l).origin), DOWN * _cover)
		turn(bones.upperarm_l, by)
		turn(bones.upperarm_r, by)
	if _face.w < 0.9999:
		var half := Quaternion.IDENTITY.slerp(_face, 0.5)
		turn(bones.neck_01, half)
		turn(bones.head, half)
	var n := ceili(delta * 120.0)
	var h := delta / maxi(n, 1)
	for bone: int in _springs.keys():
		var s := _springs[bone]
		for i in n:
			s.speed += (s.turn * -SPRING_K - s.speed * SPRING_C) * h
			s.turn += s.speed * h
		if s.turn.length_squared() < 1e-7 and s.speed.length_squared() < 1e-5:
			_springs.erase(bone)
		elif not s.turn.is_zero_approx():
			turn(bone, Quaternion(s.turn.normalized(), s.turn.length()))
	_kick *= exp(-delta / 0.09)
	if gun and _gun_node and _part > 0.01:
		_shoulder(hand)
	if _glass_on and _glass:
		_look_through()
	elif _grips and not _seated:
		_hold_grips()
	if _seated and _feet_k > 0.0 and _ankles.size() == 2:
		var into := skeleton.global_transform.affine_inverse()
		_leg_to("l", bone_pose(bones.foot_l).origin.lerp(into * _ankles[0], _feet_k))
		_leg_to("r", bone_pose(bones.foot_r).origin.lerp(into * _ankles[1], _feet_k))


## The chest, the gun and the head go to the look. The clips of a gun belong to the hips of a person who stands or lies: the hips of
## another clip (a crouch leans 25° ahead) must not turn the barrel, so the spine takes that turn back.
func _aim_chest() -> void:
	var aside := 0.0 if _seated else _peek
	var lower := CROUCH_DOWN * _low if gun and _free > 0.0 and not _seated else 0.0
	if aside != 0.0 or lower > 0.0 or _stands > 0.0 and not _seated:
		# round a corner: the hips and the spine bend aside, the head stays more upright, the feet stay where they are
		var left := bone_pose(bones.foot_l).origin
		var right := bone_pose(bones.foot_r).origin
		var soles: Array[Quaternion] = [bone_pose(bones.foot_l).basis.get_rotation_quaternion(), bone_pose(bones.foot_r).basis.get_rotation_quaternion()]
		turn(bones.pelvis, Quaternion(Vector3.BACK, 0.16 * aside))
		var hips := bone_pose(bones.pelvis).origin
		if _stands > 0.0:
			# the clip stands with the hips behind the feet and bent ahead
			var lean := bone_pose(bones.pelvis).basis.get_rotation_quaternion() * skeleton.get_bone_global_rest(bones.pelvis).basis.get_rotation_quaternion().inverse() * Vector3.UP
			turn(bones.pelvis, Quaternion.IDENTITY.slerp(Quaternion(lean.normalized(), Vector3.UP), UPRIGHT * _stands))
			hips += ((left + right) / 2.0 - hips) * Vector3(1, 0, 1) * OVER_FEET * _stands
		var up := bone_pose(skeleton.get_bone_parent(bones.pelvis))
		skeleton.set_bone_pose_position(bones.pelvis, up.affine_inverse() * (hips + Vector3.DOWN * lower))
		_leg_to("l", left, true)
		_leg_to("r", right, true)
		for i in 2:
			var foot: int = bones[["foot_l", "foot_r"][i]]
			turn(foot, soles[i] * bone_pose(foot).basis.get_rotation_quaternion().inverse())
	var part: float = _free * (1.0 if gun else _throw.k * _throw.low if _throw else 0.0) * (1.0 - ease_in_out(_carry_t)) * (1.0 - _cover) * (1.0 - _bent)
	for e in _extras:
		if not e.arm and not e.act.clip.ends_with("_lower"):
			part *= 1.0 - e.k
	_part = part if gun and _throw.is_empty() else 0.0
	var hips := Quaternion.IDENTITY
	if part > 0.0:
		var right_hips := _pelvis("Idle").basis.get_rotation_quaternion().slerp(_pelvis("ProneIdle").basis.get_rotation_quaternion(), ease_in_out(_prone_t))
		var back := Quaternion(Vector3.UP, -PI) * right_hips * bone_pose(bones.pelvis).basis.get_rotation_quaternion().inverse()
		if gun:
			back = Quaternion.IDENTITY.slerp(_line, 1.0 - ease_in_out(_prone_t)) * back
		hips = Quaternion.IDENTITY.slerp(back, part)
	# a third for each bone of the whole turn: the lean about the barrel, then up, then to the side
	var nod := pitch * (1.0 - 0.5 * _prone_t * (1.0 - part))
	var lean := Quaternion(Vector3.BACK, (0.57 + 0.16 * part) * aside)
	var turn_of := Quaternion.IDENTITY
	if _stroke:
		var k := _stroke_now.x * _stroke_now.y
		var a: float = _stroke.a
		turn_of = Quaternion(Vector3.UP, 0.5 * _stroke_now.y) if is_nan(a) else Quaternion(Vector3.UP, -1.15 * k * cos(a)) * Quaternion(RIGHT, 0.75 * k * sin(a))
	var whole := Quaternion(Vector3.UP, _twist) * turn_of * Quaternion(RIGHT, nod) * lean * hips
	var bend := Quaternion.IDENTITY.slerp(whole, 1.0 / 3.0)
	for bone: String in SPINE:
		turn(bones[bone], bend)
	# the cheek is at the stock; without a gun the head goes ahead of the chest
	turn(bones.head, Quaternion(RIGHT, -1.2 if _seat_dead else pitch * 0.3 * (1.0 - part)))
	if aside != 0.0:
		turn(bones.head, Quaternion(Vector3.BACK, -0.3 * aside))


## Both hands on the gun, after all that moves the chest: `hand` = the left hand on the gun as the clip has it. The clips of the guns are
## those of a camera: they hold a long gun far before the chin with a straight arm. Here its stock goes into the shoulder, the left shoulder
## comes ahead, and the head to the stock.
func _shoulder(hand: Transform3D) -> void:
	var k := _part
	if _shot and _shot.title != "fire":            # the hands leave the gun in this clip
		k *= 1.0 - _shot.w
	if k < 0.01:
		return
	var up := (1.0 - ease_in_out(_prone_t)) * k if not _seated and _stock != Vector3.INF else 0.0
	if up > 0.0:
		var into := skeleton.global_basis.orthonormalized().inverse()
		var look := into * Basis.from_euler(Vector3(pitch, yaw, 0))
		var line := look.inverse() * (bone_pose(bones.upperarm_l).origin - bone_pose(bones.upperarm_r).origin)
		var blade := (BLADE - atan2(-line.z, -line.x)) * up
		turn(bones.spine_03, Quaternion(Vector3.UP, -blade))
		turn(bones.neck_01, Quaternion(Vector3.UP, blade))
		turn(bones.head, Quaternion(look.x, -CHEEK.x * up) * Quaternion(look.z, -CHEEK.y * up))
		var gun_now := bone_pose(bones.hand_r) * _in_hand
		var held := Transform3D(look * Basis(Vector3.RIGHT, KICK.y * _kick), Vector3.ZERO)
		held.origin = bone_pose(bones.upperarm_r).origin + look * (POCKET + Vector3(0, 0, KICK.x * _kick)) - held.basis * _stock
		held = gun_now.interpolate_with(held, up)
		_arm_to("r", held * _in_hand.affine_inverse(), look * Vector3(0.75, -0.65, 0.1))
		var from := held.affine_inverse() * bone_pose(bones.upperarm_l).origin
		var aside := Vector2(hand.origin.x - from.x, hand.origin.y - from.y).length()
		var ahead := sqrt(maxf(0.0, (REACH * _arm_length("l")) ** 2 - aside * aside))
		_slid = clampf(from.z - ahead - hand.origin.z, _slid, SLIDE)
		hand.origin.z += _slid * up
	_arm_to("l", bone_pose(bones.hand_l).interpolate_with(bone_pose(bones.hand_r) * _in_hand * hand, k), into_down())


## The head goes to the look, the binoculars to the eyes, both hands to them.
func _look_through() -> void:
	var look := skeleton.global_basis.orthonormalized().inverse() * Basis.from_euler(Vector3(pitch, yaw, 0))
	var face := look * Basis(Vector3.UP, PI) * skeleton.get_bone_global_rest(bones.head).basis
	for share: Array in [["neck_01", 0.5], ["head", 1.0]]:
		var by := (face * bone_pose(bones.head).basis.inverse()).get_rotation_quaternion()
		turn(bones[share[0]], Quaternion.IDENTITY.slerp(by, share[1]))
	var middle := Transform3D(look, bone_pose(bones.head).origin + look * GLASS)
	var frames: Dictionary = _bodies.more.throw[body.key].frame
	for side: String in GLASS_HANDS:
		var h: Array = GLASS_HANDS[side]
		var way: Vector3 = h[1].normalized()
		var to := middle * Transform3D(ThrowView._frame(way, h[2]) * Basis(ThrowView._quat(frames[side])), h[0] - way * GLASS_PALM)
		_arm_to(side, to, look * h[3])
		if side == "r":
			_glass_rest = to.affine_inverse() * middle
	var bent := _bent_fingers()
	for finger in bent:
		skeleton.set_bone_pose_rotation(finger, bent[finger])


## Both hands round the grips of a mounted gun, the head to the look.
func _hold_grips() -> void:
	var into := skeleton.global_transform.affine_inverse()
	var look := into.basis.orthonormalized() * Basis.from_euler(Vector3(pitch, yaw, 0))
	var face := look * Basis(Vector3.UP, PI) * skeleton.get_bone_global_rest(bones.head).basis
	turn(bones.spine_02, Quaternion(look.x, -0.16))
	for share: Array in [["neck_01", 0.5], ["head", 1.0]]:
		var by := (face * bone_pose(bones.head).basis.inverse()).get_rotation_quaternion()
		turn(bones[share[0]], Quaternion.IDENTITY.slerp(by, share[1]))
	var data: Dictionary = _bodies.more.throw[body.key]
	for i in 2:
		var side: String = ["l", "r"][i]
		var grip := into * _grips[i]
		_arm_to(side, Transform3D(grip.basis.orthonormalized(), grip.origin) * NestView.grasp(data, side), look * Vector3(-0.8 if i == 0 else 0.8, -0.75, 0.2))
	var bent := _bent_fingers()
	for finger in bent:
		skeleton.set_bone_pose_rotation(finger, bent[finger])


## The fingers of a person who stands at ease lie well round a barrel; those of a crouch or a crawl are open. bone -> its rotation.
func _bent_fingers() -> Dictionary[int, Quaternion]:
	if not _fingers.has(body.key):
		var out: Dictionary[int, Quaternion] = {}
		var a := body.library.get_animation("Idle")
		for title in ThrowView.FINGERS:
			for side: String in ["_l", "_r"]:
				var track := a.find_track(NodePath("S:" + title + side), Animation.TYPE_ROTATION_3D)
				if track >= 0:
					out[bones[title + side]] = a.rotation_track_interpolate(track, 0.0)
		_fingers[body.key] = out
	return _fingers[body.key]


## The elbow of the left arm hangs under the gun.
func into_down() -> Vector3:
	return skeleton.global_basis.orthonormalized().inverse() * Basis(Vector3.UP, yaw) * Vector3(-0.35, -1.0, 0.0)


func _arm_length(side: String) -> float:
	var elbow := bone_pose(bones["lowerarm_" + side]).origin
	return elbow.distance_to(bone_pose(bones["upperarm_" + side]).origin) + elbow.distance_to(bone_pose(bones["hand_" + side]).origin)


## Bends an arm so that its hand has the pose `to`, with the elbow to the side `pole`.
func _arm_to(side: String, to: Transform3D, pole: Vector3) -> void:
	var upper: int = bones["upperarm_" + side]
	var lower: int = bones["lowerarm_" + side]
	var hand: int = bones["hand_" + side]
	var from := bone_pose(upper).origin
	var elbow := bone_pose(lower).origin - from
	var wrist := bone_pose(hand).origin - from - elbow
	var a := elbow.length()
	var b := wrist.length()
	var way := to.origin - from
	var d := clampf(way.length(), absf(a - b) + 0.01, a + b - 0.002)
	way = way.normalized()
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var bent := (pole - way * pole.dot(way)).normalized() * sqrt(maxf(0.0, a * a - along * along)) + way * along
	var q1 := Quaternion(elbow.normalized(), bent.normalized())
	turn(upper, q1)
	turn(lower, Quaternion((q1 * wrist).normalized(), (way * d - bent).normalized()))
	turn(hand, to.basis.get_rotation_quaternion() * bone_pose(hand).basis.get_rotation_quaternion().inverse())


## Bends a leg so that its ankle comes to `to`: the knee up, or (`same`) to the side where it is; the foot keeps its angle.
func _leg_to(side: String, to: Vector3, same := false) -> void:
	var thigh: int = bones["thigh_" + side]
	var calf: int = bones["calf_" + side]
	var foot: int = bones["foot_" + side]
	var hip := bone_pose(thigh).origin
	var knee := bone_pose(calf).origin
	var shin := bone_pose(foot).origin - knee
	knee -= hip
	var a := knee.length()
	var b := shin.length()
	var way := to - hip
	var d := clampf(way.length(), absf(a - b) + 0.01, a + b - 0.01)
	way = way.normalized()
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var pole := knee - way * knee.dot(way) if same else Vector3.UP - way * way.y
	if pole.length_squared() < 1e-4:          # the leg points straight down: the knee goes ahead
		pole = Vector3.BACK
	var bent := pole.normalized() * sqrt(maxf(0.0, a * a - along * along)) + way * along
	var q1 := Quaternion(knee.normalized(), bent.normalized())
	var q2 := Quaternion((q1 * shin).normalized(), (way * d - bent).normalized())
	turn(thigh, q1)
	turn(calf, q2)
	turn(foot, (q2 * q1).inverse())


# ---------------------------------------------------------------- hits

## The two ends of a capsule of BODY in the world.
func capsule(p: Dictionary) -> PackedVector3Array:
	var a := bone_world(p.a).origin
	var b: Vector3
	if p.has("from"):
		b = a + (a - bone_world(p.from).origin).normalized() * float(p.len)
	else:
		b = bone_world(p.b).origin
		b += (b - a).normalized() * float(p.get("ext", 0.0))
	return PackedVector3Array([a, b])


func joint(bone: String) -> Vector3:
	return bone_world(bone).origin


## The nearest capsule on the ray: {part, position, dist} or {}.
func raycast(from: Vector3, way: Vector3, far: float) -> Dictionary:
	if not alive:
		return {}
	# coarse: the pelvis is within 0.5 m of feet + 0.9 m in each pose (lying: 0.8 m), the capsules within 1.35 m of it
	if not _near(from, way, far, global_position + Vector3(0, 0.9, 0), 1.7) or not _near(from, way, far, bone_world("pelvis").origin, 1.35):
		return {}
	var best := {}
	for p: Dictionary in BODY:
		var ends := capsule(p)
		var t := ray_capsule(from, way, ends[0], ends[1], p.r)
		if t >= 0.0 and t <= far and (best.is_empty() or t < best.dist):
			best = {"part": p.part, "position": from + way * t, "dist": t}
	return best


static func _near(from: Vector3, way: Vector3, far: float, at: Vector3, r: float) -> bool:
	return (from + way * clampf((at - from).dot(way), 0.0, far)).distance_squared_to(at) < r * r


## The part of the body nearest to a point (a hit that the ray missed by the lag).
func nearest_part(at: Vector3) -> Dictionary:
	var best := {}
	var least := INF
	for p: Dictionary in BODY:
		var ends := capsule(p)
		var q := Geometry3D.get_closest_point_to_segment(at, ends[0], ends[1])
		var d := q.distance_to(at) - float(p.r)
		if d < least:
			least = d
			best = {"part": p.part, "position": q + (at - q).normalized() * float(p.r)}
	return best


## The distance along the ray to a capsule, or −1.
static func ray_capsule(from: Vector3, way: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a
	var oa := from - a
	var baba := ba.dot(ba)
	var bard := ba.dot(way)
	var baoa := ba.dot(oa)
	var x := baba - bard * bard
	var y := baba * way.dot(oa) - baoa * bard
	var z := baba * oa.dot(oa) - baoa * baoa - r * r * baba
	var h := y * y - x * z
	if x > 1e-9 and h >= 0.0:
		var t := (-y - sqrt(h)) / x
		var at := baoa + t * bard
		if at > 0.0 and at < baba:
			return t if t >= 0.0 else -1.0
	var best := -1.0
	for end: Vector3 in [a, b]:
		var oc := from - end
		var k := way.dot(oc)
		h = k * k - (oc.dot(oc) - r * r)
		if h >= 0.0 and -k - sqrt(h) >= 0.0 and (best < 0.0 or -k - sqrt(h) < best):
			best = -k - sqrt(h)
	return best


## A bullet hit: the wound on the visible surface. Returns {position, kind} of it.
func wound(part: String, at: Vector3, way: Vector3) -> Dictionary:
	var hit := wounds.surface(bones[PART_BONE.get(part, part)], at, way)
	if hit.is_empty():
		return {"position": at, "kind": "skin"}
	wounds.add(hit)
	return hit


## The body flinches: springs on the bones of the part and a clip on top.
func hit_react(part: String, way: Vector3, w: int) -> void:
	var numbers: Dictionary = Guns.list[w] if Guns.held(w) else Guns.list[0]
	var axis := skeleton.global_basis.inverse() * Vector3.UP.cross(way)
	axis = axis.normalized() if axis.length_squared() > 1e-6 else Vector3.RIGHT
	var spread: Array = FLINCH.get(part, [["spine_02", 1.0]])
	if "arm_" in part:
		spread = [[part, 1.0]]
	elif part.begins_with("thigh") or part.begins_with("calf"):
		spread = [["calf_" + part[-1], 0.6], ["thigh_" + part[-1], 0.4]]
	for s: Array in spread:
		_spring(s[0]).speed += axis * float(numbers.flinch) * s[1]
	_hit_clip = "HitHead" if part == "head" else "HitChest"
	_hit_t = 0.0
	_hit_weight = numbers.get("hitWeight", 1.0)


func _spring(bone: String) -> Spring:
	var i: int = bones[bone]
	if not _springs.has(i):
		_springs[i] = Spring.new()
	return _springs[i]


# ---------------------------------------------------------------- the gun

## He changes the magazine; `empty` = the magazine had no round; `seconds` = the time of rounds that go in one by one, 0 = that of the gun.
func reload(empty: bool, seconds := 0.0) -> void:
	_drop_glass()
	if _held:
		_held_away = maxf(_held_away, 1.2)        # the next charge comes out of the bag
	if gun.is_empty():
		return
	var all := seconds if seconds > 0.0 else _reload
	_busy = all
	var load: Arsenal.Load = null
	var g: Dictionary = Guns.list[_gun_number]
	if seconds > 0.0 and g.has("each"):
		load = Arsenal.load_of(_gun_number, Guns.default_mods(_gun_number), int(g.mag) - roundi((float(g.reload) - seconds) / g.each))
		all = load.all
	if not _play_shot("reload_empty" if empty else "reload", all, FADE_IN, load):
		_play_shot("reload", all, FADE_IN, load)


## He looks at his gun: it comes up as when he takes it.
func check_gun() -> void:
	if gun and _shot == null:
		_play_shot("draw", 0.0, 0.1)


## The grenade in the tube of the RPG-7: off after a shot, on when a reload puts it in.
func set_round(on: bool) -> void:
	if gun == "rpg7" and _gun_parts.has("mag"):
		_gun_parts.mag.visible = on


## The recoil of a shot.
func fire() -> void:
	_drop_glass()
	_busy = 1.0
	_kick = 1.0
	_play_shot("fire")
	if gun == "rpg7":
		set_round(false)
	if _gun_number >= 0:
		var kick: float = Guns.list[_gun_number].recoil[1] / 0.08
		_spring("spine_03").speed += RIGHT * 2.0 * kick
		_spring("upperarm_r").speed += RIGHT * 1.5 * kick


## A stroke of the katana along the line `angle` of his view (0 = to his right, a quarter = up); NAN = he holds the blade before him.
func slash(angle: float, heavy: bool) -> void:
	_stroke = {"a": angle, "t": 0.0, "from": 0.10 if heavy else 0.05, "sweep": 0.14 if heavy else 0.10, "all": 0.76 if heavy else 0.43, "k": 1.0 if heavy else 0.75}


## Where the stroke has the chest and the arms: -1 = drawn back, 1 = through, and how much of it counts.
func _stroke_at(delta: float) -> Vector2:
	if _stroke.is_empty():
		return Vector2.ZERO
	_stroke.t += delta
	var t: float = _stroke.t
	if t >= _stroke.all:
		_stroke = {}
		return Vector2.ZERO
	var on := clampf(t / 0.05, 0.0, 1.0) * clampf((_stroke.all - t) / 0.22, 0.0, 1.0)
	return Vector2(lerpf(-1.0, 1.0, smoothstep(0.0, 1.0, (t - _stroke.from) / _stroke.sweep)), on * float(_stroke.k))


func has_model() -> bool:
	return _gun_node != null


func muzzle_world() -> Vector3:
	var m: Node3D = _gun_places.get("muzzle")
	return m.global_position if m else bone_world("head").origin


func muzzle_way() -> Vector3:
	return -_gun_node.global_basis.z.normalized() if _gun_node else Vector3(-sin(yaw), 0, -cos(yaw))


## Where the line of the barrel passes the right shoulder: a look from here to a target brings the barrel to it, in each stance.
func butt() -> Vector3:
	var shoulder := bone_world("upperarm_r").origin
	var look := Basis.from_euler(Vector3(pitch, yaw, 0))
	if _gun_node and _shot == null:
		var to := muzzle_world() - shoulder
		var way := muzzle_way()
		_butt = look.inverse() * (to - way * to.dot(way))
	return shoulder + look * _butt


## The front of the laser or the light on the gun; INF = none.
func beam_world() -> Vector3:
	var b: Node3D = _gun_places.get("beam")
	return b.global_position if b and _gun_node.visible else Vector3.INF


## The point for the name over the head.
func tag_point() -> Vector3:
	return bone_world("head").origin + Vector3(0, 0.32, 0)


# ---------------------------------------------------------------- death

## `cause`: see Ragdoll.
func die(cause := {}) -> void:
	if not alive:
		return
	alive = false
	_end_throw()
	_drop_glass()
	_stop_shot()                                 # a charge stays in the dead hand
	_springs.clear()
	stop_all()
	_leaving.clear()
	_extras.clear()
	_base = null
	_base_key = ""
	visible = true
	ragdoll = Ragdoll.new(self, cause)
	add_child(ragdoll)
	if _gun_node:
		_drop_gun()


## The gun falls out of the hand.
func _drop_gun() -> void:
	var at := _gun_node.global_transform.orthonormalized()
	skeleton.remove_child(_gun_node)
	_dropped = RigidBody3D.new()
	_dropped.name = "Gun"
	_dropped.top_level = true
	_dropped.collision_layer = Ragdoll.LAYER
	_dropped.collision_mask = Ragdoll.MASK
	_dropped.continuous_cd = true
	_dropped.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_dropped.linear_velocity = velocity + Vector3.UP
	_dropped.physics_material_override = PhysicsMaterial.new()
	_dropped.physics_material_override.friction = 0.7
	_gun_node.transform = Transform3D.IDENTITY
	_gun_node.visible = true
	_dropped.add_child(_gun_node)
	add_child(_dropped)
	_dropped.global_transform = at
	var box := AABB()
	for m: MeshInstance3D in _gun_node.find_children("*", "MeshInstance3D", true, false):
		var b := (at.affine_inverse() * m.global_transform) * m.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	var shape := BoxShape3D.new()
	shape.size = box.size.max(Vector3.ONE * 0.02)
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = box.get_center()
	_dropped.add_child(node)
	_dropped.mass = maxf(0.5, shape.size.x * shape.size.y * shape.size.z * 800.0)
	_dropped_t = 0.0
	_gun_node = null
	_gun_places = {}
	_gun_parts.clear()


func _update_dead(delta: float) -> void:
	if ragdoll:
		ragdoll.follow()
		if _held:
			_held.transform = bone_pose(bones.hand_r) * _held_rest
	if _dropped and not _dropped.freeze:
		_dropped_t += delta
		if _dropped_t > 15.0 or (_dropped_t > 1.0 and _dropped.sleeping):
			_dropped.freeze = true
	wounds.update()


## A fresh body.
func respawn() -> void:
	if ragdoll:
		ragdoll.queue_free()
		ragdoll = null
	if _dropped:
		_dropped.queue_free()
		_dropped = null
	wounds.clear()
	alive = true
	_springs.clear()
	_hit_clip = ""
	_offset = 0.0
	_twist = 0.0
	_busy = 0.0
	_still = 0.0
	_peek = 0.0
	_cover = 0.0
	_melt_t = 0.0
	_face = Quaternion.IDENTITY
	_seated = false
	_seat_dead = false
	_riding = false
	_tossed = false
	_reset_walk()
	skeleton.reset_bone_poses()
	skeleton.transform = Transform3D.IDENTITY
	quaternion = Quaternion.IDENTITY
	_gun_key = "-"
	gun = ""
	set_weapon(-1)
	set_armor(false)
	advance(0.0)
