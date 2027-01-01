class_name WorksNests
extends Node3D
## The machine guns in the round walls (`WorksLayout.NEST`). One player at a time has a gun: `bman` asks for it, `bgun` of the server says who has it.
## The others turn his gun to his view, as the turret of a BTR. The own player stands behind the gun while this module is his `seat`: it moves him, his
## view and his shots. The server checks the place, the arc, the rate, the belt and the heat; the page shows them from the same numbers.

const REACH := 1.25               ## m from the feet to the place of the gunner; the server permits 1.3
const EYE := Vector3(0, 0.33, 0.90)        ## of the gunner against the pivot: over the shield, and
const SIGHT := Vector3(0, 0.119, 0.82)     ## … behind the sights
const AIM_S := 0.2
const FIELD := 46.0               ## degrees in the sights
const TURN := 2.4                 ## rad/s: the gun is heavy
const LATE := 14.0                ## 1/s: the gun comes after the view
const CLIMB := deg_to_rad(0.42)   ## of the view for each round …
const SWAY := deg_to_rad(0.30)
const BACK := 6.0                 ## 1/s: … and most of it comes back
const PUSH := 0.016               ## m: the shoulders
const JOLT := 0.030               ## m and
const ROLL := deg_to_rad(0.7)     ## … rad of the picture at a round
const TAKE_S := 0.28              ## s of the eye on its way to the gun and back
const SMOKES := 45.0              ## of heat: the barrel smokes after a burst
const CASES := 40.0               ## m
const HEAR_TURN := 30.0           ## m
const FOLK := 60000               ## the ids of the survivors begin here
const BROKEN := WorksLayout.STUMP ## with this stage the wall does not hold the gun

class Post:
	var id := 0                   ## of the piece
	var def: Dictionary
	var gun: NestGun
	var by := 0
	var n := 0
	var ends := 0.0               ## s of the clock: the new belt is in, 0 = none comes
	var heat := 0.0
	var hot := false
	var fired := -INF
	var burst := 0
	var turns: Object             ## the sound of the turn

	func changing() -> bool:
		return ends > 0.0

## The camera of the gunner has its field after the guns (`weapons`) set theirs.
class Late:
	extends Node
	var nests: WorksNests

	func _process(_delta: float) -> void:
		nests.field()

var posts: Dictionary[int, Post] = {}
var own := 0                      ## the piece whose gun the own player has, 0 = none
var aims := 0.0                   ## 0 = over the shield .. 1 = in the sights
var shots: NestShots
var view: NestView

var _world: World
var _works: Node3D
var _clock := 0.0
var _down := false
var _aim_held := false
var _want := Vector2.ZERO         ## the look: yaw against the front of the nest, pitch
var _recoil := Vector2.ZERO
var _jolt := 0.0
var _jolt_way := Vector2.ZERO
var _into := 1.0                  ## the eye: 0 = where he stood .. 1 = at the gun
var _from := Transform3D.IDENTITY
var _home := Vector3.ZERO
var _hip_field := 0.0
var _asked := -INF
var _dry := false
var _hint_s := 0.0


func _init(world: World, works: Node3D) -> void:
	_world = world
	_works = works
	name = "Nests"
	process_priority = -4         # after the player, before the hands


func _ready() -> void:
	_works.changed.connect(_on_changed)
	_works.gone.connect(_on_gone)
	var late := Late.new()
	late.nests = self
	add_child(late)


func _net() -> Node:
	return _world.module(&"net")


func _bullets() -> NestShots:
	if shots == null:
		var vehicles := _world.module(&"vehicles")
		if vehicles and vehicles.get("seats") != null:
			shots = NestShots.new(vehicles)
			add_child(shots)
	return shots


# ---------------------------------------------------------------- the guns of the walls

func _on_changed(id: int) -> void:
	var p: Object = _works.pieces.get(id)
	if p == null or p.kind != WorksLayout.NEST:
		return
	var def: Dictionary = _works.kind_of(p).get("gun", {})
	var stands: bool = p.sacks >= int(_works.kind_of(p).sacks) and p.stage < WorksLayout.HEAP and not def.is_empty()
	var post: Post = posts.get(id)
	if post == null:
		if not stands:
			return
		post = Post.new()
		post.id = id
		post.def = def
		post.n = int(def.mag)
		posts[id] = post
	if not stands:
		_drop(post)
		return
	if post.gun == null:
		post.gun = NestGun.new(def)
		add_child(post.gun)
		_dress(post.gun)
	post.gun.transform = p.pose() * Transform3D(Basis.IDENTITY, Vector3(def.pivot[0], 0, def.pivot[2]))
	post.gun.set_meta("base", post.gun.basis)


func _dress(gun: NestGun) -> void:
	if await NestGun.load_models(_world) and is_instance_valid(gun) and not gun.built:
		gun.build(_world.module(&"weapons").models)


func _drop(post: Post) -> void:
	if own == post.id:
		_leave(true)
	if post.turns:
		post.turns.stop()
		post.turns = null
	if post.gun:
		post.gun.queue_free()
		post.gun = null


func _on_gone(id: int) -> void:
	if posts.has(id):
		_drop(posts[id])
		posts.erase(id)


func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_leave(true)
			var bullets := _bullets()
			for k: Dictionary in _works.walls.kinds:
				if k.has("gun") and bullets:
					bullets.rules(k.gun)
		"bgun":
			_on_gun(ev)
		"shot":
			if int(ev.w) == NestShots.W:
				_on_shot(ev)
		"land":
			if int(ev.w) == NestShots.W and _bullets():
				shots.on_land(ev)
		"rico":
			if _bullets():
				shots.on_rico(ev)


## The state of a gun. It can come before the sacks of its wall have their picture.
func _on_gun(ev: Dictionary) -> void:
	var id := int(ev.b)
	var p: Object = _works.pieces.get(id)
	if p == null or not _works.kind_of(p).has("gun"):
		return
	var post: Post = posts.get(id)
	if post == null:
		post = Post.new()
		post.id = id
		post.def = _works.kind_of(p).gun
		posts[id] = post
	var mine: int = _net().my_id if _net() else 0
	var changed := float(ev.left) > 0.0 and not post.changing()
	post.by = int(ev.by)
	post.n = int(ev.n)
	post.ends = _clock + float(ev.left) if float(ev.left) > 0.0 else 0.0
	var cooled: bool = post.hot and not ev.hot
	if ev.hot and not post.hot:
		_sound("hmg_hiss", post)
	post.hot = ev.hot
	post.heat = float(ev.heat)
	post.fired = _clock
	if changed:
		_audio(&"belt_change", ["nsv", null if post.by == mine else _at(post), float(ev.left)])
	if post.by == mine and mine and own != id:
		_enter(post)
	elif own == id and post.by != mine:
		_leave(false)
	elif own == 0 and _clock - _asked < 1.0 and post.by and post.by != mine:
		_note_taken(post)
	if own == id and cooled:
		_dry = false


func _note_taken(post: Post) -> void:
	_asked = -INF
	var hud := _world.module(&"hud")
	var players := _world.module(&"players")
	if hud:
		hud.note([{"icon": "kpvt", "cls": "ban"}], I18n.text("works.gun.taken", {"name": players.name_of(post.by) if players else ""}))


func _at(post: Post) -> Vector3:
	return post.gun.global_position + Vector3.UP * 1.2 if post.gun else _works.pieces[post.id].place


func _on_shot(ev: Dictionary) -> void:
	var post: Post = null
	for one: Post in posts.values():
		if one.by == int(ev.id):
			post = one
	if _bullets():
		shots.on_shot(ev)
	_audio(&"shot", [NestShots.W, VehicleKind.vec(ev.o)])
	if post:
		_fired(post, VehicleKind.vec(ev.o), VehicleKind.vec(ev.d))


func _fired(post: Post, muzzle: Vector3, way: Vector3) -> void:
	post.n = maxi(0, post.n - 1)
	_warm(post)
	if post.gun:
		post.gun.kick()
		_flame(post, muzzle, way)


## The gun that survivor `id` of a squad has, with its picture.
func _post_of(id: int) -> Post:
	for post: Post in posts.values():
		if post.by == id and post.gun:
			return post
	return null


func has_gun(id: int) -> bool:
	return _post_of(id) != null


func muzzle_of(id: int) -> Vector3:
	return _post_of(id).gun.mark("muzzle")


## Survivor `id` fires a round (`fshot`): the server knows already what it hits, so the bullet is only a picture.
func fires(id: int, muzzle: Vector3, way: Vector3) -> void:
	if _bullets():
		shots.show_one(id, muzzle, way)
	_audio(&"shot", [NestShots.W, muzzle])
	_fired(_post_of(id), muzzle, way)


## The grips of the gun that player `id` has, for his hands; [] = he has none.
func grips_of(id: int) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for post: Post in posts.values():
		if post.by == id and id and post.gun:
			var axes := post.gun.axis().basis.orthonormalized()
			out = [Transform3D(axes, post.gun.mark("grip_l")), Transform3D(axes, post.gun.mark("grip_r"))]
	return out


func _heat(post: Post) -> float:
	return maxf(0.0, post.heat - float(post.def.cool) * (_clock - post.fired))


func _warm(post: Post) -> void:
	var heat := _heat(post)
	post.burst = post.burst + 1 if _clock - post.fired < 0.3 else 1
	post.heat = minf(100.0, heat + float(post.def.heat))
	post.fired = _clock


# ---------------------------------------------------------------- the own player at the gun

## The gun in reach of the use key: {} or what main.gd shows.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	if own or _works.builder.mode != WorksBuilder.OFF or _works.builder.work_id:
		return {}
	var feet := _world.player.global_position
	var way := from.direction_to(to)
	for post: Post in posts.values():
		var p: Object = _works.pieces.get(post.id)
		if post.gun == null or p == null or absf(p.place.y - feet.y) > 1.5 or p.sacks < int(_works.kind_of(p).sacks):
			continue
		var back: Vector3 = p.pose().basis.inverse() * (feet - post.gun.global_position)
		back.y = 0.0
		var far := absf(back.length() - float(post.def.seat))
		if far > REACH or absf(atan2(back.x, back.z)) > deg_to_rad(float(post.def.arc) + 20.0):
			continue
		var at := post.gun.global_position + Vector3.UP * 1.25
		if way.dot(from.direction_to(at)) < 0.75:
			continue
		var dist := minf(from.distance_to(at), from.distance_to(to))
		if p.stage >= BROKEN:
			return {}                 # the builder says what to do: new sacks
		if post.by and post.by < FOLK:      # a person of a squad gives the gun to a player
			var players := _world.module(&"players")
			var words := I18n.text("works.gun.taken", {"name": players.name_of(post.by) if players else ""})
			return {"dist": dist, "dead": true, "rank": UseKey.REST, "parts": [{"icon": "kpvt", "cls": "ban"}, {"text": words}], "text": words}
		return {"dist": dist, "parts": [{"icon": "kpvt"}, {"text": I18n.text("works.gun")}], "text": I18n.text("works.gun"), "use": ask.bind(post.id)}
	return {}


func ask(id: int) -> void:
	_asked = _clock
	_net().send({"t": "bman", "b": id, "on": true})


func _enter(post: Post) -> void:
	var player := _world.player
	if post.gun == null or _bullets() == null:
		_net().send({"t": "bman", "b": post.id, "on": false})
		return
	own = post.id
	_down = false
	_aim_held = false
	_dry = false
	aims = 0.0
	_recoil = Vector2.ZERO
	_jolt = 0.0
	_from = player.camera.global_transform
	_into = 0.0
	_want = Vector2(clampf(wrapf(player.yaw - _front(post), -PI, PI), -_arc(post), _arc(post)), clampf(player.pitch, -deg_to_rad(post.def.down), deg_to_rad(post.def.up)))
	_home = player.global_position
	_hip_field = player.camera.fov
	player.leave_stance()
	player.stand_up()
	player.velocity = Vector3.ZERO
	player.seat = self
	var weapons := _world.module(&"weapons")
	if weapons and weapons.get("hands") != null:
		if view == null:
			view = NestView.new(weapons.hands, weapons.throw_view._data)
		view.begin(post.gun)
		weapons.lend(view)
	_sound("hmg_grab", null)


## He leaves the gun. `now`: he is dead, or the gun is gone.
func _leave(now: bool) -> void:
	if own == 0:
		return
	var post: Post = posts.get(own)
	own = 0
	_down = false
	var player := _world.player
	if player.seat == self:
		player.seat = null
		if not now or _net() and _net().alive:
			player.stand_up()
			player.pitch = clampf(player.pitch, -1.5, 1.5)
		player.reset_physics_interpolation()
	player.camera.fov = _hip_field
	aims = 0.0
	if view:
		view.cancel(now)
	if post and post.gun and not now:
		_sound("hmg_leave", null)
	var hud := _world.module(&"hud")
	if hud:
		hud.nest({})


func leave() -> void:
	if own:
		_net().send({"t": "bman", "b": own, "on": false})
		var post := posts[own]
		_leave(false)
		post.by = 0
		post.ends = 0.0


func _front(post: Post) -> float:
	return _works.pieces[post.id].yaw


func _arc(post: Post) -> float:
	return deg_to_rad(float(post.def.arc))


## The mouse: `Player.look` calls it.
func look(d_yaw: float, d_pitch: float) -> void:
	if own == 0:
		return
	var post := posts[own]
	_want.x = clampf(_want.x + d_yaw, -_arc(post), _arc(post))
	_want.y = clampf(_want.y + d_pitch, -deg_to_rad(post.def.down), deg_to_rad(post.def.up))


func _unhandled_input(event: InputEvent) -> void:
	if own == 0 or event.is_echo() or event is InputEventMouseMotion:
		return
	var weapons := _world.module(&"weapons")
	if weapons and (weapons.page_open or not weapons._is_active()):
		return
	if event.is_action_pressed("use") or event.is_action_pressed("jump") or event.is_action_pressed("build"):
		leave()
	elif event.is_action("fire"):
		_down = event.is_pressed()
		_dry = _dry and _down
	elif event.is_action("aim"):
		if Options.opts.aimToggle:
			_aim_held = _aim_held != event.is_pressed()
		else:
			_aim_held = event.is_pressed()
	elif event.is_action_pressed("reload"):
		reload()
	elif ["weapon_1", "weapon_2", "weapon_3", "weapon_4", "weapon_5"].any(func(a: String) -> bool: return event.is_action_pressed(a)):
		leave()
		return                        # `weapons` takes the other gun
	elif not ["wheel", "grenade", "detonate", "fuse", "next_weapon", "previous_weapon", "binoculars", "crouch", "prone", "sill"].any(func(a: String) -> bool: return event.is_action(a)):
		return
	get_viewport().set_input_as_handled()


func reload() -> void:
	var post := posts[own]
	if not post.changing() and post.n < int(post.def.mag):
		_net().send({"t": "reload", "w": NestShots.W})


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	_clock += delta
	if posts.is_empty():
		return
	var camera := _world.player.camera
	if own:
		_hold(minf(delta, 0.05))
	var eye := camera.global_position
	var zoom := tan(deg_to_rad(camera.fov) / 2.0) / tan(deg_to_rad(36.0))
	for post: Post in posts.values():
		if post.gun:
			_step(post, delta, eye, zoom)


func _step(post: Post, delta: float, eye: Vector3, zoom: float) -> void:
	var gun := post.gun
	var p: Object = _works.pieces.get(post.id)
	if p == null:
		return
	if post.id != own:
		var to := Vector2(0.0, NestGun.DROOP)
		var players := _world.module(&"players")
		var who: RemotePlayer = players.get_player(post.by) if post.by and players else null
		var folk := _world.module(&"folk") if post.by >= FOLK else null
		var one: Survivor = folk.all.get(post.by) if folk else null
		if who or one:
			var look_ := Vector2(who.yaw, who.pitch) if who else one.view()
			to = Vector2(clampf(wrapf(look_.x - _front(post), -PI, PI), -_arc(post), _arc(post)), clampf(look_.y, -deg_to_rad(post.def.down), deg_to_rad(post.def.up)))
		elif post.by == 0:
			to.x = gun.turn           # as the last gunner left it
		gun.aim(to, NestGun.TURN if post.by else 0.8, delta)
	gun.rounds = post.n
	gun.change = clampf(1.0 - (post.ends - _clock) / float(post.def.reload), 0.0, 1.0) if post.changing() else -1.0
	gun.fallen = move_toward(gun.fallen, 1.0 if p.stage >= BROKEN else 0.0, delta * 2.2)
	gun.step(delta, eye, zoom)
	gun.basis = (gun.get_meta("base") as Basis) * gun.basis
	_hear_turn(post, eye)
	# a hot barrel smokes when the burst is over
	var heat := _heat(post)
	if (heat > SMOKES or post.hot) and _clock - post.fired > 0.15 and gun.level in [0, 1] and randf() < delta * (22.0 if post.hot else 10.0):
		var fx := _world.module(&"fx")
		if fx:
			fx.particles({"n": 1, "p": gun.mark("muzzle") - gun.ahead() * randf() * (0.5 if post.hot else 0.1), "v": Vector3(0, 0.45, 0), "spread": 0.12, "tile": VehicleGuns.SMOKE_BOOK, "color": 0xc4c0b8,
				"alpha": 0.2, "size": [0.05, 0.4], "life": [0.8, 1.6], "drag": 0.6, "spin": 0.6})


func _hear_turn(post: Post, eye: Vector3) -> void:
	var audio := _world.module(&"audio")
	var k := clampf(post.gun.speed / TURN, 0.0, 1.0)
	if k > 0.06 and post.by and audio and post.gun.global_position.distance_to(eye) < HEAR_TURN:
		if post.turns == null and audio.has("hmg_turn_loop"):
			post.turns = audio.loop("hmg_turn_loop", _at(post))
		if post.turns:
			post.turns.gain(k)
	elif post.turns:
		post.turns.stop()
		post.turns = null


## The own player behind his gun: the turn, the shots, his place and his view.
func _hold(delta: float) -> void:
	var player := _world.player
	var post := posts[own]
	var net := _net()
	if net and net.mode == "play" and not net.alive:
		_leave(true)
		return
	if player.seat != self:           # a vehicle or a blast took him
		leave()
		return
	var weapons := _world.module(&"weapons")
	if weapons and (weapons.page_open or not weapons._is_active()) or not player.active:
		_down = false
		_aim_held = false
	if post.changing() and _clock >= post.ends + 1.5:      # the word of the server is lost
		post.ends = 0.0
	var gun := post.gun
	aims = move_toward(aims, 1.0 if _aim_held and not post.changing() else 0.0, delta / AIM_S)
	_recoil *= exp(-BACK * delta)
	_jolt *= exp(-delta / 0.05)
	var to := _want + _recoil
	to.x = clampf(to.x, -_arc(post), _arc(post))
	to.y = clampf(to.y, -deg_to_rad(post.def.down), deg_to_rad(post.def.up))
	var gap := maxf(absf(wrapf(to.x - gun.turn, -PI, PI)), absf(to.y - gun.pitch))
	gun.aim(to, minf(TURN, gap * LATE), delta)
	_place(post)
	_view(post, delta)
	if _down:
		_pull(post)
	_show(post)


## His feet behind the grips: what the server and the others get.
func _place(post: Post) -> void:
	var player := _world.player
	var gun := post.gun
	var yaw := wrapf(_front(post) + gun.turn, -PI, PI)
	var at := gun.global_position + Basis(Vector3.UP, yaw) * Vector3(0, 0, float(post.def.seat))
	var y: float = WorksGround.land(_world, at)[0]
	at.y = gun.global_position.y if is_nan(y) else y
	player.position = at
	player.reset_physics_interpolation()
	player.velocity = Vector3.ZERO
	player.on_floor = true
	player.yaw = yaw
	player.pitch = gun.pitch


func _eye_of(post: Post) -> Transform3D:
	var axis := post.gun.axis()
	var at := EYE.lerp(SIGHT, smoothstep(0.0, 1.0, aims))
	at.z += PUSH * _jolt
	return Transform3D(axis.basis.orthonormalized(), axis * at)


func _view(post: Post, delta: float) -> void:
	var camera := _world.player.camera
	var eye := _eye_of(post)
	var part: float = Options.opts.shake / 100.0
	# the look goes before the gun, except in the sights
	var ahead := (_want + _recoil - Vector2(post.gun.turn, post.gun.pitch)) * (1.0 - aims)
	eye.basis = Basis(Vector3.UP, ahead.x) * eye.basis * Basis(Vector3.RIGHT, ahead.y)
	eye.origin += eye.basis * Vector3(_jolt_way.x, _jolt_way.y, 0) * JOLT * _jolt * part * lerpf(1.0, 0.35, aims)
	eye.basis = eye.basis * Basis.from_euler(Vector3(0.006 * _jolt, 0.004 * _jolt_way.x * _jolt, ROLL * _jolt_way.x * _jolt) * part)
	if _into < 1.0:
		_into = minf(1.0, _into + delta / TAKE_S)
		eye = _from.interpolate_with(eye, smoothstep(0.0, 1.0, _into))
	camera.global_transform = eye
	_world.player.punch *= exp(-delta / 0.1)
	camera.rotation += Vector3(_world.player.punch.y, _world.player.punch.x, 0)


## The field of the view, after `weapons` set that of the own gun.
func field() -> void:
	if own:
		_world.player.camera.fov = lerpf(_hip_field, FIELD, smoothstep(0.0, 1.0, aims)) + 0.6 * _jolt * Options.opts.shake / 100.0


func _pull(post: Post) -> void:
	if _into < 1.0 or post.changing():
		return
	if post.hot or post.n <= 0:
		if not _dry:
			_dry = true
			_audio(&"dry_gun", ["nsv", null])
			if post.n <= 0:
				reload()
		return
	if _clock - post.fired < float(post.def.cd):
		return
	var gun := post.gun
	var axis := gun.axis()
	var muzzle := axis * Vector3(0, 0, -float(post.def.muzzle))
	var round_ := shots.own(_eye_of(post), muzzle)
	_net().send({"t": "fire", "w": NestShots.W, "o": VehicleGuns._point(muzzle), "d": VehicleGuns._unit(round_[1]), "s": round_[0]})
	post.n -= 1
	_warm(post)
	post.hot = post.heat >= 100.0
	if post.hot:
		_sound("hmg_hiss", post)
	gun.kick()
	_jolt = 1.0
	_jolt_way = Vector2(randf_range(-1, 1), randf_range(-0.6, 1.0))
	# the first rounds climb, then his weight holds the gun
	var less := lerpf(1.0, 0.45, clampf(post.burst / 12.0, 0.0, 1.0)) * lerpf(1.0, 0.7, aims)
	_recoil += Vector2(randf_range(-SWAY, SWAY), CLIMB * randf_range(0.6, 1.2)) * less
	_want.y = minf(_want.y + CLIMB * 0.12 * less, deg_to_rad(post.def.up))
	_audio(&"shot", [NestShots.W, null])
	_flame(post, muzzle, gun.ahead())


func _show(post: Post) -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.nest({"n": post.n, "max": int(post.def.mag), "part": post.gun.change if post.changing() else null, "heat": _heat(post) / 100.0, "hot": post.hot})


# ---------------------------------------------------------------- the look and the sound

func _audio(method: StringName, args: Array) -> void:
	var audio := _world.module(&"audio")
	if audio and (method == &"shot" or audio.has("hmg_grab")):      # the sounds of this gun come with the late ones
		audio.callv(method, args)


## `at`: a post, or null for the own ears.
func _sound(title: String, at: Variant) -> void:
	var audio := _world.module(&"audio")
	if audio and audio.has(title):
		audio.play(title, _at(at) if at is Post and at.id != own else null)


func _flame(post: Post, at: Vector3, way: Vector3) -> void:
	var fx := _world.module(&"fx")
	if fx == null:
		return
	var eye := get_viewport().get_camera_3d().global_position
	var near := eye.distance_to(at)
	fx.flash_at(at, way, MuzzleFlash.Shot.new(MuzzleFlash.Form.CONE, NestShots.LOOK, fx.ambient().r))
	fx.particles({"n": 1, "p": at, "dir": way, "cone": 0.5, "speed": [2, 6], "tile": VehicleGuns.SMOKE_BOOK, "color": 0xb4b0a8, "alpha": 0.2 * (0.35 if near < 3.0 else 1.0),
		"size": [0.2, 1.1], "life": [0.4, 1.0], "drag": 3.2, "spin": 0.8})
	if post.burst % 2 == 0:
		fx.sparks(at, way, 2, [8, 20], 0.018)
	var vehicles := _world.module(&"vehicles")
	if vehicles:
		vehicles.flash(at + way * 0.3, "kpvt", [eye])
	if near > CASES:
		return
	# the case and its link
	var gun := post.gun
	var out := gun.axis().basis.orthonormalized()
	var from := gun.mark("case")
	var floor_: float = gun.global_position.y + 0.02
	for brass in [true, false]:
		fx.particles({"n": 1, "p": from, "v": out * Vector3(1.7 if brass else -1.1, 0.5, 0.2), "spread": 0.45, "tile": VehicleGuns.CHIP, "color": 0xc79a4a if brass else 0x3c3a36, "size": 0.06 if brass else 0.03, "life": 2.6,
			"gravity": 1.0, "drag": 0.15, "spin": 20.0, "floor": floor_, "hold": true, "size_jitter": 0.05})
	if near < 20.0 and post.burst % 2 == 1:
		var audio := _world.module(&"audio")
		if audio and audio.has("hmg_case"):
			audio.play("hmg_case", gun.global_position, 0.7, 0.35 + randf() * 0.15)
