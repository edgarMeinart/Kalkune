class_name Survivor
extends RefCounted
## One survivor: what the server tells of him, his body while a player is near.

const SHOW := 160.0                ## m: from here on he has a body, from DROP on none
const DROP := 190.0
const AIM := 1.45                  ## m: his gun over his feet, while he has no body
const SIGHT := 32.0                ## m: the server lets him shoot so far …
const SIGHT_Y := 9.0               ## … and so high
const TURN := 24.0                 ## 1/s: a turn takes 0.2 s; the server waits 0.25 s before the first round
enum Pose { STANDS, HIDDEN, RESTS, CARRIES, BUILDS, LIFTS, CORNER, LEANS, MANS }      ## of `fpose`; MANS = at the gun of a nest; at a corner `post` is the side: 0 left, 1 right
const FIGHT := 20.0                ## s after a fight in which the gun stays in the hands
const NEAR := 6.0                  ## m: a player this near gets a look
const PEEK := 0.6                  ## s of a short look over the wall …
const PEEK_COVER := 0.3            ## … and how far down he stays
const LEAN := 0.45                 ## m: his gun goes so far aside when he leans round a corner …
const STEP_OUT: Array[float] = [0.39, 0.15]      ## … and so much of it is a step to the left, to the right: the gun is at the right shoulder
const LEAN_S := 0.25               ## s
const BESIDE := 0.9                ## rad: beside the corner he looks along the wall …
const LOWERED := 0.6               ## … with the barrel down
const KNEEL := 0.95                ## m: the gun of one who kneels
const SLOT := 0.6                  ## rad: farther aside the gun leaves the slot of the wall
const LOWEST := 0.65               ## m: over a lower stump he stands
const STEP_BACK := 0.5             ## m, when a zombie stands at his wall
const GRIPS := 0.5                 ## s of SackLift: then he has the sack
const INNER := 4                   ## posts from here on are behind the second row

var id: int
var name := ""
var look := 0
var weapon := 0
var state := ""                    ## stand, shoot, down, follow, ride, wait, walk, dead
var hp := 0.0
var most := 100.0                  ## his full health
var quest := 0                     ## his call for help, 0 = he helps at the house
var sec := ""                      ## the sector of his squad, "" = he is in none
var role := 1                      ## 0 gunner, 1 rifleman, 2 medic
var battles := 0                   ## his record
var saves := 0
var pose := Pose.STANDS
var post := 0                      ## 0..3 the front, 4..7 the second row
var dies_at := 0                   ## ms: he bleeds until then, 0 = he does not
var car: Array = []                ## [car, seat] while he rides
var convoy := ""                    ## crew = of a convoy, lead = he lost his car: a player can lead him to a strongpoint
var position: Vector3
var goal: Vector3                  ## where the server has him
var goal_yaw := 0.0
var actor: Actor
var aim: Zombie
var aim_at: Vector3                ## the end of his shot against `aim.draw`
var aim_for := 0.0                 ## s
var gone_in := 0.0                 ## s that his dead body still lies
var voice_in := randf_range(4.0, 10.0)
var prey := ZombieBrain.Prey.new()
var crack := Vector3.INF           ## the ground opens there: he points his gun at it
var guard := false                 ## in a calm time his gun stays ready
var alarmed := false               ## the squad has a sign of the dead …
var sign := Vector3.INF            ## … there; INF = no place
var ordered := false               ## a player told him which side to watch
var held := 0.0                    ## s that something in his way holds his body, though the server goes on
var high := 1                      ## the sack that he puts down goes to this height: 0..2 of CoverClips.PUTS

var _yaw := 0.0
var _speed := Vector2.ZERO         ## rad/s of the yaw and the pitch
var _find_in := 0.0
var _pose_at := 0.0                ## s since the pose began
var _fight_at := FIGHT             ## s since the last fight
var _rounds := -1                  ## in his magazine, −1 = not known
var _armed := -1                   ## the gun that the body has
var _quick := 0.0
var _look_in := 0.0                ## s to the next place that he looks at
var _look_at := Vector3.INF
var _peek_in := 0.0
var _check_in := 0.0
var _rest := NAN                   ## the height of the wall for his gun
var _rest_in := 0.0
var _back := 0.0
var _out := 0.0                    ## −1..1: how far he leans round a corner
var _low := false                  ## a wall is before the gun of one who kneels
var _low_in := 0.0
var _clips := false                ## his body has the clips of CoverClips
var _luck := RandomNumberGenerator.new()
var _st := Actor.State.new()
var _grounded := false
var _rode := false


func _init(e: Dictionary) -> void:
	id = int(e.id)
	position = Vector3(e.p[0], e.p[1], e.p[2])
	_yaw = e.get("yaw", 0.0)
	goal_yaw = _yaw
	prey.id = id
	prey.alive = true
	prey.folk = true
	_luck.seed = id
	_st.pace = _luck.randf_range(0.93, 1.07)
	_peek_in = _luck.randf_range(3.0, 9.0)
	_check_in = _luck.randf_range(8.0, 40.0)


## The event `folk`. `first`: he stands there already.
func take(e: Dictionary, first: bool) -> void:
	name = str(e.name)
	look = int(e.look)
	weapon = int(e.w)
	state = str(e.st)
	hp = e.hp
	most = e.get("max", most)
	quest = int(e.quest) if e.get("quest") != null else 0
	sec = str(e.sec) if e.get("sec") != null else ""
	role = int(e.get("role", 1))
	battles = int(e.get("battles", 0))
	saves = int(e.get("saves", 0))
	dies_at = Time.get_ticks_msec() + int(float(e.left) * 1000.0) if state == "down" and e.get("left") != null else 0
	if e.get("pose") is Array:
		pose_to(int(e.pose[0]), int(e.pose[1]))
		if first:                      # nobody saw how he came into it
			_pose_at = INF
	car = e.car if e.get("car") is Array else []
	convoy = e.convoy if e.get("convoy") is String else ""
	goal = Vector3(e.p[0], e.p[1], e.p[2])
	turn_to(e.get("yaw", goal_yaw))
	if first or goal.distance_to(position) > 8.0:
		position = goal
		_grounded = false
	_tell_prey()


## The server turns him to the next target 0.25 s before the first round: the old target is over.
func turn_to(yaw: float) -> void:
	if absf(wrapf(yaw - goal_yaw, -PI, PI)) > 0.01:
		aim = null
		_find_in = 0.0
	goal_yaw = yaw


## He points his gun at `z` for `seconds`: between the chest and the head, for the page does not know before a round which of them it meets.
func aim_to(z: Zombie, seconds: float) -> void:
	aim = z
	aim_at = (chest(z) + head(z)) / 2.0
	aim_for = seconds


static func chest(z: Zombie) -> Vector3:
	return Vector3(0, z.height() * (0.3 if z.kind.has("low") or z.crawls() else 0.62), 0)


static func head(z: Zombie) -> Vector3:
	return Vector3(0, z.height() * 0.93, 0)


## Before the first round the page does not know the target: it is the nearest one that he looks at; for one
## who walks, or whose target just fell, the nearest of all, as the server takes it.
func _find(zombies: Dictionary) -> void:
	var best: Zombie = null
	var ahead := pose != Pose.CORNER and state == "shoot" and (aim == null or aim.mode != ZombieKinds.Mode.DEAD)
	var least := SIGHT
	for id: int in zombies:
		var z: Zombie = zombies[id]
		var way := z.draw - position
		if z.mode in [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.RISE, ZombieKinds.Mode.DEAD] or way.length() > least or absf(way.y) > SIGHT_Y:
			continue
		if ahead and absf(wrapf(atan2(-way.x, -way.z) - goal_yaw, -PI, PI)) > 0.15:
			continue
		best = z
		least = way.length()
	if best:
		aim_to(best, 0.4)


## The event `fpose`. A number of a newer server is a person who stands.
func pose_to(to: int, at: int) -> void:
	var was := pose
	pose = to as Pose if to >= 0 and to <= Pose.MANS else Pose.STANDS
	post = at
	if pose != was:
		_pose_at = 0.0
		_rest_in = 0.0
		if pose == Pose.HIDDEN:
			_quick = 0.0
			_load(0.5)


## He changes the magazine when less than `part` of it is left. The server counts the rounds in the same way.
func _load(part: float) -> void:
	var full: int = Guns.list[weapon].mag if Guns.held(weapon) else 0
	if _rounds >= 0 and _rounds < part * full:
		_rounds = full
		if actor and actor.has_model():
			actor.reload(false)


## His look: yaw and pitch.
func view() -> Vector2:
	return Vector2(_yaw, _st.pitch)


## He fires a round; `own` = of the gun in his hands.
func fires(own := true) -> void:
	if own and Guns.held(weapon):
		_rounds = maxi(0, (_rounds if _rounds >= 0 else int(Guns.list[weapon].mag)) - 1)
	_quick = 0.4
	_fight_at = 0.0


## s until he bleeds to death.
func left() -> float:
	return maxf(0.0, (dies_at - Time.get_ticks_msec()) / 1000.0) if dies_at else 0.0


func _tell_prey() -> void:
	prey.feet = position
	prey.eye = 0.3 if state == "down" else 0.6 if pose == Pose.HIDDEN else 1.3


func leave() -> void:
	if actor:
		actor.queue_free()
		actor = null


## One frame. True = he stands or walks here with a body.
func step(delta: float, world: World, view: Actor.View, parent: Node3D) -> bool:
	var d := position.distance_to(view.eye)
	if d > (DROP if actor else SHOW):
		leave()
	if actor == null and d > SHOW:
		position = goal
		_grounded = false
		_tell_prey()
		return false
	if state == "dead":
		if actor:
			actor.update(delta, null, view)
		return false
	if actor == null:
		var players := world.module(&"players")
		if players == null:
			return false
		actor = players.folk_body(look)
		actor.far_sight = SHOW
		actor.phase = (id % 4 + _luck.randf_range(0.2, 0.8)) / 4.0
		parent.add_child(actor)
		_armed = -1
		_clips = CoverClips.ready(actor.body)
		if sec and _clips and pose == Pose.HIDDEN:
			actor.set_cover(1.0)
	if sec and not _clips:
		CoverClips.make(actor.body, parent.get_tree())
		_clips = CoverClips.ready(actor.body)
	if _ride(delta, world, view):
		return false
	_walk(delta, world)
	if Guns.held(weapon) and (_armed != weapon or not actor.has_model()):
		actor.set_weapon(weapon, Guns.default_mods(weapon))
		_armed = weapon
	if sec:
		_act(delta, world, view)
	actor.update(delta, _st, view)
	return true


## In a car the seat has him.
func _ride(delta: float, world: World, view: Actor.View) -> bool:
	var vehicles := world.module(&"vehicles")
	if state == "ride" and car and vehicles and vehicles.has_vehicle(int(car[0])):
		var c := int(car[0])
		var s := int(car[1])
		# the guard of a convoy leans out of his window and fires
		aim_for -= delta
		if aim_for <= 0.0 or aim and aim.mode == ZombieKinds.Mode.DEAD:
			aim = null
		var fires := convoy != "" and s == 1 and aim != null
		var turn: float = vehicles.pose(c).basis.get_euler().y + vehicles.facing(c, s, fires)
		if fires:
			var to: Vector3 = aim.draw + aim_at - vehicles.pose(c).origin
			turn = atan2(-to.x, -to.z)
		RemotePlayer.seat_state(vehicles, _st, c, s, fires, turn, false)
		position = _st.position
		goal = position
		_tell_prey()
		var gun := weapon if fires else 255
		if not _rode or _armed != gun:
			actor.set_weapon(gun, Guns.default_mods(gun) if fires else [])
			_armed = gun
		_rode = true
		actor.update(delta, _st, view)
		return true
	if _rode:
		_rode = false
		_armed = -1
		_st = Actor.State.new()
		position = goal
		_grounded = false
	return false


## His feet are on the ground of this page, once it is loaded; he looks where he goes or shoots.
func _walk(delta: float, world: World) -> void:
	var was := position
	var k := 1.0 - exp(-9.0 * delta) if held <= 0.0 else 0.0
	position.x += (goal.x - position.x) * k
	position.z += (goal.z - position.z) * k
	var moved := Vector2(position.x - was.x, position.z - was.z)
	if not _grounded or moved.length() > 1e-3:
		var from := Vector3(position.x, goal.y + 1.2, position.z)
		var hit := world.ray(from, from + Vector3.DOWN * 4.0, Site.LAYER_WORLD)
		_grounded = not hit.is_empty()
		position.y = hit.position.y if _grounded else goal.y
	_tell_prey()
	_st.position = position
	_st.velocity = _st.velocity.lerp(Vector3(moved.x, 0, moved.y) / maxf(delta, 1e-3), 1.0 - exp(-12.0 * delta))
	_st.on_floor = true
	_st.prone = state == "down"
	_st.crouched = pose == Pose.HIDDEN and not _clips if sec else state == "shoot" and id % 2 == 1 and pose == Pose.STANDS and not _too_low(delta, world)
	aim_for -= delta
	_find_in -= delta
	if aim_for <= 0.0:
		aim = null
	if (aim == null or aim_for <= 0.2 or aim.mode == ZombieKinds.Mode.DEAD) and _find_in <= 0.0 and Guns.held(weapon) and (state == "shoot" or state == "follow" or pose >= Pose.CORNER) and pose in [Pose.STANDS, Pose.RESTS, Pose.CORNER, Pose.LEANS, Pose.MANS]:
		_find_in = 0.05 if aim == null else 0.2
		var zombies := world.module(&"zombies")
		if zombies:
			_find(zombies.all)
	var turn := goal_yaw
	var pitch := 0.0
	if aim:
		var to := aim.draw + aim_at - (actor.butt() if actor else position + Vector3(0, AIM, 0))
		turn = atan2(-to.x, -to.z)
		pitch = atan2(to.y, Vector2(to.x, to.z).length())
	elif _st.velocity.length() > 0.5:
		turn = atan2(-_st.velocity.x, -_st.velocity.z)
	elif sec and pose == Pose.HIDDEN:
		turn = _front()
	elif crack != Vector3.INF:
		var to := crack - (actor.butt() if actor else position + Vector3(0, AIM, 0))
		turn = atan2(-to.x, -to.z)
		pitch = atan2(to.y, Vector2(to.x, to.z).length())
	elif sec and state in ["stand", "shoot"] and pose in [Pose.STANDS, Pose.RESTS, Pose.LEANS]:
		turn = _looks_to()
	if pose == Pose.CORNER and _st.velocity.length() < 0.5:
		turn -= BESIDE * side()            # along the wall to the edge, the barrel down
		pitch = -LOWERED
	_yaw = wrapf(_turned(0, wrapf(_yaw - turn, -PI, PI), delta) + turn, -PI, PI)
	_st.yaw = _yaw
	_st.pitch = _turned(1, _st.pitch - pitch, delta) + pitch
	_out = move_toward(_out, float(side()) if pose == Pose.LEANS else 0.0, delta / LEAN_S)
	_st.peek = _out
	_st.position += Vector3(cos(_yaw), 0, -sin(_yaw)) * STEP_OUT[int(_out > 0.0)] * _out


## To which side of the corner he leans: −1 left, 1 right.
func side() -> int:
	return 1 if post == 1 else -1


## Kneeling he has something before the barrel: he stands up.
func _too_low(delta: float, world: World) -> bool:
	_low_in -= delta
	if _low_in <= 0.0 and aim:
		_low = not FolkLines.is_free(world, position + Vector3(0, KNEEL, 0), aim.draw + aim_at)
		_low_in = 2.0 if _low else 0.4        # he does not go up and down between two rounds
	return _low


## Where a person at his post looks: the server leaves him as he was after his last round, with his back to the wall if it was so.
func _looks_to() -> float:
	if state == "shoot" or ordered:
		return goal_yaw
	if sign != Vector3.INF:
		return atan2(position.x - sign.x, position.z - sign.z)
	return _front()


## What is left of the way `off` to the target after `delta`: it begins and ends slowly, and never goes past it.
func _turned(axis: int, off: float, delta: float) -> float:
	var k := exp(-TURN * delta)
	var push := (_speed[axis] + TURN * off) * delta
	_speed[axis] = (_speed[axis] - TURN * push) * k
	return (off + push) * k


## The yaw of the wall that he stands behind.
func _front() -> float:
	return Squads.points[sec].yaw if Squads.points.has(sec) else goal_yaw


## What a person of a squad does with his body (#133): all of it follows from the pose of the server.
func _act(delta: float, world: World, view: Actor.View) -> void:
	_pose_at += delta
	_quick -= delta
	_fight_at = 0.0 if state == "shoot" or pose == Pose.HIDDEN or alarmed or crack != Vector3.INF else _fight_at + delta
	var moves := _st.velocity.length() > 0.5
	var up := state != "down"
	var at_wall := not moves and up and pose in [Pose.STANDS, Pose.HIDDEN, Pose.RESTS]
	_st.cover = 0.0
	_st.quick = _quick > 0.0
	_st.low = up and moves and _clips and _fight_at < FIGHT
	_st.calm = up and _fight_at >= FIGHT and not guard
	_st.wall = _front() if at_wall else NAN
	_st.mounted = false
	_st.grips.clear()
	if pose == Pose.MANS and up and not moves:
		var works := world.module(&"works")
		if works and works.nests:
			_st.grips = works.nests.grips_of(id)
	_st.task = _task(moves) if up and _clips else &""
	if at_wall and _clips and pose == Pose.HIDDEN and _quick <= 0.0:
		_st.cover = 1.0
		_peek_in -= delta
		if _peek_in < PEEK:
			_st.cover = PEEK_COVER
			if _peek_in < 0.0:
				_peek_in = _luck.randf_range(5.0, 11.0)
	if at_wall and pose == Pose.RESTS:
		_rest_in -= delta
		if _rest_in <= 0.0:
			_rest_in = 0.5
			_rest = _rest_height(world)
		_st.sill = _rest
		_st.mounted = not is_nan(_rest) and absf(wrapf(_yaw - _front(), -PI, PI)) < SLOT
	if at_wall and pose == Pose.STANDS and _fight_at > 2.0:
		_load(1.0)
	_step_back(delta, at_wall)
	_look_round(delta, moves, view)


## A sack is between his hands now.
func has_sack() -> bool:
	return _st.task != &"" and actor != null and (pose == Pose.CARRIES and _pose_at > GRIPS or pose == Pose.BUILDS and _pose_at < CoverClips.PUT_DOWN)


func way() -> Vector3:
	return Vector3(goal.x - position.x, 0, goal.z - position.z)


func _task(moves: bool) -> StringName:
	match pose:
		Pose.CARRIES:
			_st.task_t = _pose_at
			return &"SackCarry" if moves else &"SackLift"
		Pose.BUILDS:
			_st.task_t = _pose_at
			return CoverClips.NAMES[CoverClips.NAMES.find(&"SackPut0") + high]
		Pose.LIFTS:
			return &"LiftKneel"
	return &""


## m over his feet: the slot of the wall before him, or its top; NAN = there is no wall.
func _rest_height(world: World) -> float:
	var works := world.module(&"works")
	if works == null:
		return NAN
	var ahead := position + Vector3(-sin(_front()), 0, -cos(_front())) * 0.55
	for p: Object in works.near(ahead, 0.4):
		if p.rows == 0:
			continue
		var top: float = minf(float(works.kind_of(p).height), p.rows * WorksLayout.ROW + WorksLayout.LEVEL)
		var slot: Array = works.kind_of(p).get("slot", [])
		if slot and top > float(slot[1]):
			top = slot[1]
		top += p.place.y - position.y
		return top if top > LOWEST else NAN
	return NAN


## A zombie at his wall reaches for him: he shoots from half a metre behind it.
func _step_back(delta: float, at_wall: bool) -> void:
	var near := at_wall and pose == Pose.STANDS and aim != null and aim_for > 0.0 and aim.draw.distance_to(position) < 1.7
	_back = move_toward(_back, STEP_BACK if near else 0.0, delta * 1.2)
	if _back > 0.0:
		_st.position = position + Vector3(sin(_front()), 0, cos(_front())) * _back


## His head: to the player who comes near in quiet times, else here and there.
func _look_round(delta: float, moves: bool, view: Actor.View) -> void:
	_st.face = Vector3.INF
	if state == "down" or moves or pose >= Pose.CARRIES or aim_for > 0.0 or crack != Vector3.INF:
		return
	if _st.calm and view.eye.distance_to(position) < NEAR:
		_st.face = view.eye
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = _luck.randf_range(1.5, 4.5)
		# hidden he sits with the shoulder at the wall and looks along it
		var way := _front() + (1.4 if pose == Pose.HIDDEN else 0.0) + _luck.randf_range(-0.8, 0.8)
		_look_at = position + Vector3(-sin(way) * 8.0, _luck.randf_range(0.4, 1.8) if pose == Pose.HIDDEN else 1.6, -cos(way) * 8.0)
	_st.face = _look_at
	_check_in -= delta
	if _check_in < 0.0 and _fight_at > 4.0 and _fight_at < FIGHT:
		_check_in = _luck.randf_range(20.0, 60.0)
		actor.check_gun()
