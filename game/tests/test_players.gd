extends RefCounted
## The bodies of the other players: the clips, the hits, the wounds, the death, the way into a car, the messages of the
## server.

const FRAME := 1.0 / 60.0

## The module `net` without a link.
class Net extends Node:
	signal event(ev: Dictionary)
	signal snapshot(data: PackedByteArray)
	signal closed(reason: String)
	signal mode_changed(mode: String, problem: String)
	var my_id := 1
	var mode := "play"
	var alive := false
	var welcome := {}
	var player_name := "me"
	var look := 0
	var weapon := 255
	var kit := {}
	var lean := false
	var time := INF
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

class Hud extends Node:
	var lines: Array = []

	func feed(parts: Array) -> void:
		lines.append(parts)

	func note(_parts: Array, _words := "") -> void:
		pass

	func cause(w: int) -> Dictionary:
		return load("res://hud/hud.gd").cause(w)

class Audio extends Node:
	var heard: Array[String] = []

	func play(title: String, _at: Variant = null, _level := 1.0, _delay := 0.0) -> void:
		heard.append(title)

	func impact(surface: String, _at: Variant) -> void:
		heard.append("hit " + surface)

## A car that stands at the origin and looks to −z.
class Vehicles extends Node:
	func pose(_c: int) -> Transform3D:
		return Transform3D.IDENTITY

	func clips(_c: int) -> int:
		return 0

	func flood(_c: int) -> float:
		return 0.0

	func exit_point(_c: int, s: int) -> Vector3:
		return Vector3(1.25 * Ride.side_of(s), 0, 0)

	func facing(_c: int, _s: int, _lean := false) -> float:
		return 0.0

	func seat_pose(_c: int, s: int, _leans: bool) -> Transform3D:
		return Transform3D(Basis.IDENTITY, Vector3(0.36 * Ride.side_of(s), 0.55, 0.1))

	func foot_points(_c: int, s: int) -> Array[Vector3]:
		var x := 0.36 * Ride.side_of(s)
		return [Vector3(x - 0.1, 0.25, -0.6), Vector3(x + 0.1, 0.25, -0.6)]

	func hold_door(_c: int, _s: int, _seconds: float) -> void:
		pass

	func lower_window(_c: int, _s: int, _down: bool) -> void:
		pass

	func throw_point(_c: int, _s: int, _way: int, _v: Variant) -> Dictionary:
		return {"at": Vector3(0, 0.5, -3), "velocity": Vector3(0, 2, -12)}

var t: Object
var _world: World
var _players: Node
var _net: Net
var _view := Actor.View.new()


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	_world.site = Site.new()
	_world.add_child(_world.site)
	player.world = _world
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(60, 1, 60)
	shape.position.y = -0.5
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	_net = Net.new()
	_world.modules[&"net"] = _net
	_world.add_child(_net)
	_world.modules[&"vehicles"] = Vehicles.new()
	_world.add_child(_world.modules[&"vehicles"])
	_players = load("res://players/players.gd").new()
	_world.modules[&"players"] = _players
	_world.add_child(_players)
	await _players.setup(_world)
	camera.make_current()
	player.position = Vector3(0, 0, 6)
	_view.eye = Vector3(0, 1.6, 4)


func _actor(look: int, w := 255) -> Actor:
	await _start()
	var a := Actor.new(_world, _players.bodies, _players.guns, look)
	_world.add_child(a)
	for i in 400:
		a.set_weapon(w, Guns.default_mods(w) if w < 14 else [])
		if a.has_model() or not Guns.held(w):
			break
		await (t as SceneTree).process_frame
	return a


func _run(a: Actor, st: Actor.State, seconds: float) -> void:
	for i in int(seconds / FRAME):
		a.update(FRAME, st, _view)


func _height(a: Actor) -> float:
	return a.bone_world("head").origin.y


func test_each_look_has_its_clothes_and_stands() -> bool:
	await _start()
	t.check(_players.looks.size() >= StartPage.LOOKS, "the looks")
	for look: int in _players.looks.size():
		var a: Actor = await _actor(look)
		_run(a, Actor.State.new(), 0.5)
		var tall: float = 1.3 if a.body.key == "f" else 1.45
		t.check(_height(a) > tall and _height(a) < 1.75, "look %d stands: the head at %.2f m" % [look, _height(a)])
		var worn: Array = _players.looks[look].meshes
		t.check(worn.all(func(m: String) -> bool: return a.meshes.keys().any(func(k: String) -> bool: return k.begins_with(m))), "look %d wears %s" % [look, worn])
		t.check(not a.meshes.keys().any(func(k: String) -> bool: return k.begins_with("fp_")), "look %d has no first-person arms" % look)
		a.free()
	# the people of the server have other faces than the players
	for who in 12:
		var a: Actor = _players.folk_body(who)
		var female: bool = _players.looks[who].body == "f"
		t.check((a.body.key == "f") == female and (female or who == 11 or a.look >= StartPage.LOOKS), "the person %d has the look %d" % [who, a.look])
		a.free()
	return true


func test_the_stances_have_their_heights() -> bool:
	var a: Actor = await _actor(0, 1)
	var st := Actor.State.new()
	_run(a, st, 0.5)
	var stand := _height(a)
	st.crouched = true
	_run(a, st, 0.6)
	var crouch := _height(a)
	st.crouched = false
	st.prone = true
	_run(a, st, 1.6)
	var lie := _height(a)
	t.check(stand > crouch + 0.35 and crouch > lie + 0.4 and lie > 0.1, "stand %.2f, crouch %.2f, lie %.2f" % [stand, crouch, lie])
	st.prone = false
	_run(a, st, 1.6)
	t.check(absf(_height(a) - stand) < 0.03, "up again: %.2f" % _height(a))
	a.free()
	return true


func test_the_feet_go_with_the_ground() -> bool:
	# the foot that stands does not slide: over one step its speed is near 0 in the world
	var a: Actor = await _actor(0)
	for speed: float in [1.3, 2.8, 4.8]:
		var st := Actor.State.new()
		st.velocity = Vector3(0, 0, -speed)
		_run(a, st, 1.0)
		var last := a.bone_world("ball_l").origin
		var least := INF
		for i in 90:
			st.position.z -= speed * FRAME
			a.update(FRAME, st, _view)
			var at := a.bone_world("ball_l").origin
			least = minf(least, Vector2(at.x - last.x, at.z - last.z).length() / FRAME)
			last = at
			_view.eye = st.position + Vector3(0, 1.6, 4)
		t.check(least < 0.35 * speed, "at %.1f m/s the foot on the ground moves with %.2f m/s" % [speed, least])
	a.free()
	_view.eye = Vector3(0, 1.6, 4)
	return true


func test_the_gun_follows_the_look() -> bool:
	for w: int in [0, 1, 2, 3, 12]:
		var a: Actor = await _actor(0, w)
		var st := Actor.State.new()
		for pitch: float in [-0.6, 0.0, 0.6]:
			st.pitch = pitch
			_run(a, st, 0.6)
			var up := asin(a.muzzle_way().y)
			t.check(absf(up - pitch) < 0.15, "%s at pitch %.1f: %.2f" % [a.gun, pitch, up])
		st.yaw = 2.0
		_run(a, st, 2.0)
		t.check(a.muzzle_way().dot(Vector3(-sin(2.0), 0, -cos(2.0)) * cos(0.6) + Vector3(0, sin(0.6), 0)) > 0.95, "%s points along the yaw" % a.gun)
		a.free()
	return true


## Degrees between the barrel and the look of `st`.
func _beside(a: Actor, st: Actor.State) -> float:
	return rad_to_deg(a.muzzle_way().angle_to(Vector3(-sin(st.yaw) * cos(st.pitch), sin(st.pitch), -cos(st.yaw) * cos(st.pitch))))


## The left hand against the gun.
func _grip(a: Actor) -> Vector3:
	return a._gun_node.global_transform.affine_inverse() * a.bone_world("hand_l").origin


func test_the_barrel_the_hands_and_the_head_go_to_the_shot_in_each_stance() -> bool:
	await _start()
	var stances: Dictionary[String, Dictionary] = {
		"stands": {}, "crouches": {"crouched": true}, "lies": {"prone": true}, "walks": {"velocity": Vector3(0, 0, -1.6)},
		"runs aside": {"velocity": Vector3(2, 0, -2)}, "walks crouched": {"crouched": true, "velocity": Vector3(0, 0, -1.3)},
		"round a corner": {"peek": 1.0}, "round a corner, crouched": {"crouched": true, "peek": -1.0}, "at a sill": {"mounted": true, "sill": 0.9},
		"out of a car": {"seat": "sit", "window": -PI / 2.0, "rel_yaw": -0.6, "yaw": -0.6}, "out of a car, back": {"seat": "sit", "window": -PI / 2.0, "rel_yaw": -2.8, "yaw": -2.8},
	}
	for w in Guns.list.size():
		if not Guns.held(w):
			continue
		var a: Actor = await _actor(w % 2, w)
		_run(a, Actor.State.new(), 0.5)
		var turned := a.bone_world("head").basis.get_rotation_quaternion()
		for title in stances:
			var st := Actor.State.new()
			for key: String in stances[title]:
				st.set(key, stances[title][key])
			var worst := 0.0
			var nod := 0.0
			var slip := 0.0
			var hand := Vector3.INF
			for pitch: float in [-0.35, 0.0, 0.6] if st.prone else [-0.9, -0.3, 0.0, 0.3, 0.9]:
				st.pitch = pitch
				_run(a, st, 0.9)
				for i in 8:                        # over a step
					_run(a, st, 0.1)
					worst = maxf(worst, _beside(a, st))
					if hand == Vector3.INF:
						hand = _grip(a)
					slip = maxf(slip, hand.distance_to(_grip(a)))
				var look := Quaternion(Vector3.UP, st.yaw) * Quaternion(Vector3.RIGHT, pitch) * turned
				nod = maxf(nod, rad_to_deg(look.angle_to(a.bone_world("head").basis.get_rotation_quaternion())))
			t.check(worst < 5.0, "%s, %s: the barrel is %.1f° beside the shot" % [a.gun, title, worst])
			t.check(slip < 0.02, "%s, %s: the left hand slips %.3f m on the gun" % [a.gun, title, slip])
			if st.peek == 0.0 and not st.prone:    # round a corner the head leans; who lies holds it another way
				t.check(nod < 12.0, "%s, %s: the head is %.1f° beside the look" % [a.gun, title, nod])
		a.free()
	return true


## A long gun has its stock in the shoulder and the left arm is bent; with each gun both hands stay on it while it kicks (the pictures of the
## owner had a straight arm and a hand in the air).
func test_the_hands_hold_the_gun_also_in_a_round() -> bool:
	await _start()
	for w in Guns.list.size():
		if not Guns.held(w):
			continue
		for look: int in [0, 5]:
			var a: Actor = await _actor(look, w)
			for down: bool in [false, true]:
				var st := Actor.State.new()
				st.crouched = down
				for pitch: float in [-0.5, 0.0, 0.5]:
					st.pitch = pitch
					_run(a, st, 0.8)
					var title := "%s, body %s, %s, pitch %.1f" % [a.gun, a.body.key, "kneels" if down else "stands", pitch]
					if Guns.list[w].cls in ["rifle", "heavy"]:
						var stock := a._gun_node.global_transform * a._stock
						var off := stock.distance_to(a.bone_world("upperarm_r").origin)
						t.check(off < 0.09, "%s: the stock is %.2f m from the shoulder" % [title, off])
						var elbow := a.bone_world("lowerarm_l").origin
						var bend := rad_to_deg((a.bone_world("upperarm_l").origin - elbow).angle_to(a.bone_world("hand_l").origin - elbow))
						t.check(bend > 70.0 and bend < 145.0, "%s: the left elbow has %.0f°" % [title, bend])
					var hand := _grip(a)
					a.fire()
					var slip := 0.0
					for i in 30:
						_run(a, st, FRAME * 1.01)
						slip = maxf(slip, hand.distance_to(_grip(a)))
					t.check(slip < 0.02, "%s: the left hand goes %.3f m from the gun in a round" % [title, slip])
			a.free()
	return true


## The end of the stock comes from the files in the memory and from the parts at the end only: the same place as from all vertices of the gun.
func test_the_end_of_the_stock_is_that_of_all_vertices() -> bool:
	await _start()
	var guns := 0
	for w in Guns.list.size():
		if not Guns.held(w) or Guns.list[w].cls not in ["rifle", "heavy"]:
			continue
		var a: Actor = await _actor(0, w)
		var all := PackedVector3Array()
		var rear := -INF
		for m: MeshInstance3D in a._gun_node.find_children("*", "MeshInstance3D", true, false) + ([a._gun_node] if a._gun_node is MeshInstance3D else []):
			for i in m.mesh.get_surface_count() if m.mesh else 0:
				all.append_array((a._gun_node.global_transform.affine_inverse() * m.global_transform) * (m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
				t.check(GunModels.points(m.mesh, i) == m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX], "%s, %s: the file has the vertices of the mesh" % [a.gun, m.name])
		for v in all:
			rear = maxf(rear, v.z)
		var box := Vector2(INF, -INF)
		for v in all:
			if v.z > rear - 0.03:
				box = Vector2(minf(box.x, v.y), maxf(box.y, v.y))
		t.check(a._stock.distance_to(Vector3(0, (box.x + box.y) / 2.0, rear)) < 1e-4, "%s: the stock ends at %s" % [a.gun, a._stock])
		guns += 1
		a.free()
	t.check(guns > 8, "%d long guns" % guns)
	return true


func test_a_change_of_the_stance_does_not_throw_the_barrel() -> bool:
	var a: Actor = await _actor(0, 1)
	var st := Actor.State.new()
	_run(a, st, 0.5)
	var worst := 0.0
	for down: bool in [true, false]:
		st.crouched = down
		for i in 40:
			_run(a, st, FRAME * 1.01)
			worst = maxf(worst, _beside(a, st))
	t.check(worst < 5.0, "down and up: %.1f°" % worst)
	a.free()
	return true


func test_the_reload_moves_the_magazine() -> bool:
	var a: Actor = await _actor(0, 1)
	var st := Actor.State.new()
	_run(a, st, 0.3)
	var events: Array[String] = []
	a.clip_event.connect(func(title: String) -> void: events.append(title))
	a.reload(true)
	var far := 0.0
	for i in 150:
		a.update(FRAME, st, _view)
		far = maxf(far, a._gun_parts.mag.position.length())
	t.equal(events, ["mag_out", "mag_in", "bolt"] as Array[String], "the events of the clip")
	t.check(far > 0.1, "the magazine leaves the gun: %.2f m" % far)
	t.check(a._gun_parts.mag.position.length() < 0.001, "and is back in it")
	a.free()
	return true


## Others see the stroke: the blade goes from one side to the other, and comes back.
func test_the_stroke_of_a_blade() -> bool:
	var a: Actor = await _actor(0, 15)
	var st := Actor.State.new()
	_run(a, st, 0.5)
	t.check(a.has_model(), "the katana is in his hand")
	var tip := func() -> Vector3: return (a._gun_node.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0))).origin
	var rest: Vector3 = tip.call()
	a.slash(0.0, true)
	var left := INF
	var right := -INF
	for i in 45:
		a.update(FRAME, st, _view)
		left = minf(left, tip.call().x)
		right = maxf(right, tip.call().x)
	t.check(right - left > 0.7, "it goes %.2f m to the side" % (right - left))
	_run(a, st, 1.0)
	t.check(rest.distance_to(tip.call()) < 0.12, "and he holds it as before: %.2f m" % rest.distance_to(tip.call()))
	a.queue_free()
	return true


class Ears:
	extends Node
	var played: Array[String] = []
	var loops: Array[Dictionary] = []
	func play(title: String, _at: Variant = null, _level := 1.0, _delay := 0.0, _to: Variant = null, _rate := 1.0) -> void:
		played.append(title)
	func loop(title: String, _at: Vector3) -> Hum:
		var h := Hum.new()
		h.title = title
		loops.append({"title": title, "hum": h})
		return h

class Hum:
	extends RefCounted
	var title := ""
	var stopped := false
	func move(_to: Vector3, _s := 1.0) -> void:
		pass
	func stop(_fade := 0.5) -> void:
		stopped = true


## Others hear his chainsaw: the cord, then one loop at a time, and nothing after he stops or leaves.
func test_the_chainsaw_of_another_player() -> bool:
	await _start()
	var ears := Ears.new()
	var was: Variant = _world.modules.get(&"audio")
	_world.modules[&"audio"] = ears
	_players._add({"id": 7, "name": "Peteris", "look": 0, "k": [16, 1, 0], "m": [], "p": [2.0, 0.0, 0.0], "yaw": 0.0, "hp": 100, "alive": true})
	var p: RemotePlayer = _players.list[7]
	p.alive = true
	for st: int in [1, 2, 3, 4, 2]:
		_players._saw(7, st)
		_players._move_saws(0.1)
	t.equal(ears.loops.map(func(l: Dictionary) -> String: return l.title), ["saw_idle_loop", "saw_revs_loop", "saw_flesh_loop", "saw_idle_loop"], "one loop for each state")
	t.check(ears.loops.slice(0, 3).all(func(l: Dictionary) -> bool: return l.hum.stopped) and not ears.loops[3].hum.stopped, "only the last one sounds")
	t.equal(ears.played, ["saw_cord", "saw_catch", "saw_brake"], "the cord, the start, the brake")
	_players._on_event({"t": "left", "id": 7.0})
	_players._move_saws(0.1)
	t.check(ears.loops[3].hum.stopped and _players._saws.is_empty(), "he left: silence")
	if was:
		_world.modules[&"audio"] = was
	else:
		_world.modules.erase(&"audio")
	ears.free()
	return true


func test_the_climber_keeps_his_hands_on_the_rungs() -> bool:
	var a: Actor = await _actor(0, 1)
	var st := Actor.State.new()
	st.ladder = {"yaw": 0.0, "h": 1.0}
	_run(a, st, 0.6)
	t.check(not a._gun_node.visible, "no gun in the hands")
	var low := a.bone_world("hand_r").origin.y
	st.ladder.h += 0.3
	_run(a, st, 0.1)
	t.check(absf(a.bone_world("hand_r").origin.y - low) > 0.05, "one rung higher another hand holds")
	a.free()
	return true


func test_hits_find_the_part_and_leave_a_wound() -> bool:
	var a: Actor = await _actor(0)
	_run(a, Actor.State.new(), 0.5)
	for part: Array in [["head", a.bone_world("head").origin + Vector3(0, 0.1, 0)], ["chest", a.bone_world("spine_03").origin], ["calf_l", (a.bone_world("calf_l").origin + a.bone_world("foot_l").origin) / 2.0]]:
		var h := a.raycast(part[1] - Vector3(0, 0, 5), Vector3.BACK, 10.0)
		t.equal(h.get("part"), part[0], "a shot from the front")
		var mark := a.wound(h.part, h.position, Vector3.BACK)
		t.check(mark.has("uv") and mark.position.distance_to(h.position) < 0.12, "the wound of %s is on the surface: %s" % [part[0], mark])
	t.equal(a.wounds.count(), 3, "3 wounds")
	t.check(a.raycast(Vector3(3, 1, -5), Vector3.BACK, 10.0).is_empty(), "a shot beside him")
	var before := a.bone_world("head").origin
	a.hit_react("head", Vector3.BACK, 1)
	var far := 0.0
	for i in 20:
		a.update(FRAME, Actor.State.new(), _view)
		far = maxf(far, a.bone_world("head").origin.distance_to(before))
	t.check(far > 0.01, "the head flinches: %.3f m" % far)
	_run(a, Actor.State.new(), 2.0)
	t.check(a.bone_world("head").origin.distance_to(before) < 0.03, "and comes back")
	a.free()
	return true


func test_the_body_falls_and_the_joints_hold() -> bool:
	var a: Actor = await _actor(0, 1)
	_run(a, Actor.State.new(), 0.5)
	var arm := a.bone_world("upperarm_l").origin.distance_to(a.bone_world("lowerarm_l").origin)
	var knee := a.bone_world("calf_l").origin.distance_to(a.bone_world("foot_l").origin)
	a.die({"part": "chest", "point": Vector3(0, 1.3, -0.2), "way": Vector3.BACK, "w": 1})
	t.check(not a.has_model(), "the gun fell out of the hand")
	var turned := 0.0
	for i in 240:
		await (t as SceneTree).physics_frame
		a.update(FRAME, null, _view)
		var thigh := a.bone_world("thigh_l").origin.direction_to(a.bone_world("calf_l").origin)
		var calf := a.bone_world("calf_l").origin.direction_to(a.bone_world("foot_l").origin)
		turned = maxf(turned, thigh.angle_to(calf))
	t.check(_height(a) < 0.45 and _height(a) > 0.0, "he lies on the floor: the head at %.2f m" % _height(a))
	t.check(a.bone_world("head").origin.length() < 3.0, "near the place of his death")
	t.check(absf(a.bone_world("upperarm_l").origin.distance_to(a.bone_world("lowerarm_l").origin) - arm) < 0.06, "the arm is as long as before")
	t.check(absf(a.bone_world("calf_l").origin.distance_to(a.bone_world("foot_l").origin) - knee) < 0.03, "the shin too")
	t.check(turned < 2.9, "the knee bends at most by its limit: %.2f" % turned)
	a.respawn()
	_run(a, Actor.State.new(), 0.5)
	t.check(_height(a) > 1.4 and a.alive, "a fresh body stands")
	a.free()
	return true


func test_the_way_into_a_car() -> bool:
	var a: Actor = await _actor(0, 1)
	var vehicles := _world.module(&"vehicles")
	var p := RemotePlayer.new()
	p.alive = true
	p.weapon = 1
	p.put(Vector3(2.6, 0, 0.5), 0.0)
	p.seat = {"c": 0, "s": 1}
	p.ride = RemotePlayer.start_ride(vehicles, null, 0, 1, true, p.position, p.yaw)
	t.check(p.ride != null, "he walks to the door")
	var walked := false
	for i in 120:
		var st := p.state(_world, FRAME)
		walked = walked or (st.seat.is_empty() and st.velocity.length() > 0.5)
		a.update(FRAME, st, _view)
	t.check(walked, "with steps")
	var hips := a.bone_world("pelvis").origin
	t.check(hips.distance_to(Vector3(0.36, 0.55, 0.1)) < 0.05, "he sits on the seat: %s" % hips)
	t.check(a.bone_world("foot_l").origin.distance_to(Vector3(0.26, 0.25, -0.6)) < 0.06, "the feet on the floor of the car")
	p.seat = {}
	p.ride = RemotePlayer.start_ride(vehicles, null, 0, 1, false, p.position, p.yaw)
	p.track.reset(Vector3(1.25, 0, 0), 0.0)
	p.position = Vector3(1.25, 0, 0)
	for i in 90:
		a.update(FRAME, p.state(_world, FRAME), _view)
	t.check(_height(a) > 1.4 and absf(a.position.x - 1.25) < 0.05, "he stands beside it: %s" % a.position)
	a.free()
	return true


func test_the_messages_of_the_server() -> bool:
	await _start()
	_net.event.emit({"t": "welcome", "id": 1.0, "players": [{"id": 1.0, "name": "me"}, {"id": 7.0, "name": "Anna", "look": 5.0}], "cars": []})
	t.equal([_players.list.keys(), _players.name_of(7), _players.name_of(1)], [[7], "Anna", "me"], "welcome")
	_net.event.emit({"t": "spawn", "id": 7.0, "p": [0.0, 0.0, 0.0], "yaw": 0.0})
	var data := PackedByteArray()
	data.resize(30)
	data[0] = 2
	data.encode_double(1, 5.0)
	data[9] = 1
	data.encode_u16(10, 7)
	data.encode_s32(12, 150)
	data[27] = 2 | 16
	data[28] = 1
	_net.snapshot.emit(data)
	_net.time = 5.0
	for i in 30:
		await (t as SceneTree).process_frame
	var p: RemotePlayer = _players.list[7]
	t.check(p.alive and p.prone and p.weapon == 1 and absf(p.position.x - 1.5) < 0.001, "the snapshot: %s" % p.position)
	t.check(p.actor != null and p.actor.visible and p.actor.gun == "ak74m", "his body lies there with his gun")
	var h: Dictionary = _players.hit(p.actor.bone_world("spine_03").origin + Vector3(0, 3, 0), p.actor.bone_world("spine_03").origin - Vector3(0, 1, 0))
	t.equal(h.get("id"), 7, "a shot from above hits him")
	_players.struck(7, h.part, h.position, Vector3.DOWN, 1)
	_net.event.emit({"t": "kill", "by": 1.0, "id": 7.0, "w": 1.0})
	await (t as SceneTree).process_frame
	t.check(not p.alive and p.actor.ragdoll != null, "he is dead: a body that falls")
	t.check(_players.hit(p.position + Vector3(0, 3, 0), p.position - Vector3(0, 1, 0)).is_empty(), "nobody shoots the dead")
	_net.event.emit({"t": "left", "id": 7.0})
	t.equal(_players.list.size(), 0, "he left")
	return true


## A player who left the game (`linger`): his body stands with a mark and the seconds, and all can still hit it.
func test_who_leaves_stands_for_some_seconds() -> bool:
	await _start()
	_net.event.emit({"t": "welcome", "id": 1.0, "players": [{"id": 1.0, "name": "me"}, {"id": 7.0, "name": "Anna", "look": 5.0}, {"id": 8.0, "name": "Boris"}], "cars": []})
	_net.event.emit({"t": "spawn", "id": 7.0, "p": [0.0, 0.0, 0.0], "yaw": 0.0})
	var data := PackedByteArray()
	data.resize(30)
	data[0] = 2
	data.encode_double(1, 5.0)
	data[9] = 1
	data.encode_u16(10, 7)
	data.encode_s32(12, 150)
	data[27] = 2
	data[28] = 1
	_net.snapshot.emit(data)
	_net.time = 5.0
	for i in 30:
		await (t as SceneTree).process_frame
	var p: RemotePlayer = _players.list[7]
	var labels := _players.find_children("*", "Label3D", false, false).size()
	t.check(p.actor != null and p.gone == null, "he plays: no mark")
	_net.event.emit({"t": "linger", "id": 9.0, "s": 10.0})
	t.equal([_players.list.size(), _players.find_children("*", "Label3D", false, false).size()], [2, labels], "a number that nobody has: nothing")
	I18n.language = "en"
	_net.event.emit({"t": "linger", "id": 7.0, "s": 10.0})
	await (t as SceneTree).process_frame
	t.check(p.gone != null and p.gone.visible and p.gone.text == "left: 10 s", "the mark with 10 s: %s" % (p.gone.text if p.gone else "none"))
	t.check(p.gone.position.y > p.tag.position.y and p.tag.visible, "above his name: %s %s" % [p.gone.position, p.tag.position])
	t.equal(_players.hit(p.actor.bone_world("spine_03").origin + Vector3(0, 0, 3), p.actor.bone_world("spine_03").origin - Vector3(0, 0, 1)).get("id"), 7, "a shot still hits the body")
	p.gone_until -= 6400              # the clock of the page went on
	await (t as SceneTree).process_frame
	t.equal(p.gone.text, "left: 4 s", "it counts down")
	I18n.language = "ru"
	p.gone_until -= 9000
	await (t as SceneTree).process_frame
	t.equal(p.gone.text, "вышел: 0 с", "never below 0, and in the language of now")
	I18n.language = "en"
	var mark := p.gone
	_net.event.emit({"t": "left", "id": 7.0})
	await (t as SceneTree).process_frame
	t.check(not _players.list.has(7) and not is_instance_valid(mark), "left: the body and the mark go")
	# the body dies in its 10 s
	_net.event.emit({"t": "joined", "id": 7.0, "name": "Anna", "look": 5.0})
	_net.event.emit({"t": "linger", "id": 7.0, "s": 10.0})
	p = _players.list[7]
	mark = p.gone
	_net.event.emit({"t": "kill", "by": 60001.0, "id": 7.0, "w": 255.0})
	await (t as SceneTree).process_frame
	t.check(p.gone == null and not is_instance_valid(mark), "his death takes the mark away")
	_net.event.emit({"t": "left", "id": 7.0})
	_net.event.emit({"t": "left", "id": 8.0})
	t.equal(_players.list.size(), 0, "then the server takes him away")
	return true


func test_the_feed_names_the_cause_and_the_hits_sound() -> bool:
	await _start()
	var hud := Hud.new()
	var audio := Audio.new()
	_world.modules[&"hud"] = hud
	_world.modules[&"audio"] = audio
	_net.event.emit({"t": "welcome", "id": 1.0, "players": [{"id": 1.0, "name": "me"}, {"id": 7.0, "name": "Anna"}], "cars": []})
	_net.event.emit({"t": "hurt", "by": 0.0, "dmg": 12.0})
	t.equal(audio.heard, ["hit flesh", "z_claw", "hurt"], "a zombie hits the own player")
	audio.heard.clear()
	_world.player.under = true
	_net.event.emit({"t": "hurt", "by": 1.0, "dmg": 20.0})
	_world.player.under = false
	t.equal(audio.heard, ["choke"], "he drowns")
	audio.heard.clear()
	for row: Array in [[1, 100], [1, 210], [0, 237], [0, 201], [7, 4]]:
		_net.event.emit({"t": "kill", "by": float(row[0]), "id": 7.0, "w": float(row[1])})
	t.equal(audio.heard.count("ui_kill"), 2, "the own kills sound")
	t.equal(hud.lines, [["me", {"icon": "kpvt"}, "Anna"], ["me", {"icon": "gr0"}, "Anna"], [{"text": I18n.text("z.brute")}, {"icon": "skull"}, "Anna"],
		[{"text": I18n.text("car.name")}, {"icon": "skull"}, "Anna"], [{"gun": 4}, "Anna"]], "who, with what, whom")
	hud.lines.clear()
	_net.event.emit({"t": "rebuild", "h": 0.0, "by": 7.0, "items": []})
	_net.event.emit({"t": "rebuild", "h": 1.0, "by": 7.0, "items": []})
	t.equal(hud.lines, [["Anna", &"reload", &"house"]], "one line for a restored map")
	_world.modules.erase(&"hud")
	_world.modules.erase(&"audio")
	hud.free()
	audio.free()
	return true


func test_the_own_death_flies_to_the_respawn() -> bool:
	await _start()
	var player := _world.player
	_net.event.emit({"t": "spawn", "id": 1.0, "p": [0.0, 0.1, 6.0], "yaw": 0.5})
	t.check(_net.alive and player.active and player.position.z == 6.0, "the own spawn")
	_net.event.emit({"t": "next", "p": [40.0, 0.0, -30.0], "yaw": 1.0})
	var gone := []
	_players.died.connect(func(by: int, w: int, _s: float) -> void: gone.append([by, w]))
	player.camera.position.y = DeathFlight.EYE
	_net.event.emit({"t": "kill", "by": 1.0, "id": 1.0, "w": 4.0})
	_net.event.emit({"t": "next", "p": [40.0, 0.0, -30.0], "yaw": 1.0})
	t.equal(gone, [[1, 4]], "died")
	t.check(not _net.alive and not player.active, "he moves no more")
	var camera := (t as SceneTree).root.get_camera_3d()
	t.check(camera != player.camera, "the view leaves the body")
	t.check(_players._corpse.shadow_only, "the eye does not see its own head from inside")
	var top := 0.0
	for i in 50:
		_players._process(0.1)
		top = maxf(top, camera.position.y)
		if i == 9:
			t.check(not _players._corpse.shadow_only, "the body is there when the camera is over it")
	t.check(top > 50.0, "over the roofs: %.0f m" % top)
	t.check(camera.position.distance_to(Vector3(40, 1.63, -30)) < 0.6, "down into the eyes of the new body: %s" % camera.position)
	_net.event.emit({"t": "spawn", "id": 1.0, "p": [40.0, 0.0, -30.0], "yaw": 1.0})
	t.check((t as SceneTree).root.get_camera_3d() == player.camera and player.active, "he lives again")
	return true


## #283: the same way of the camera as at a death, but nobody dies.
func test_a_journey_looks_as_a_death_and_costs_no_life() -> bool:
	await _start()
	var player := _world.player
	_net.event.emit({"t": "spawn", "id": 1.0, "p": [0.0, 0.0, 6.0], "yaw": 0.5})
	var gone := []
	_players.died.connect(func(by: int, w: int, _s: float) -> void: gone.append([by, w]))
	player.camera.position.y = DeathFlight.EYE
	_net.event.emit({"t": "travel", "id": 1.0, "p": [400.0, 2.0, -300.0], "yaw": 1.0})
	var camera := (t as SceneTree).root.get_camera_3d()
	t.check(camera != player.camera and not player.active and not _net.alive, "the view leaves the body, and the keys rest")
	var top := 0.0
	var gray := 0.0
	for i in 49:
		_players._process(0.1)
		top = maxf(top, camera.position.y)
		gray = maxf(gray, _players._flight.gray)
	t.check(top > 100.0 and gray > 0.99, "over the roofs and grey as at a death: %.0f m, %.2f" % [top, gray])
	t.check(_players._corpse.alive, "his body does not fall")
	t.check(camera.position.distance_to(Vector3(400, 3.63, -300)) < 4.0, "down at the new place: %s" % camera.position)
	_net.event.emit({"t": "arrive", "id": 1.0, "p": [400.0, 2.0, -300.0], "yaw": 1.0})
	t.check((t as SceneTree).root.get_camera_3d() == player.camera and player.active and _net.alive, "he goes on")
	t.check(Vector2(player.position.x - 400.0, player.position.z + 300.0).length() < 0.1 and gone.is_empty(), "there, and nobody died")
	# somebody else is gone until he arrives
	var p: RemotePlayer = _players.list.values()[0]
	p.alive = true
	_net.event.emit({"t": "travel", "id": float(p.id), "p": [50.0, 0.0, 50.0], "yaw": 0.0})
	t.check(not p.alive and _players.living().all(func(l: Dictionary) -> bool: return int(l.id) != p.id), "nobody can hit him on the way")
	_net.event.emit({"t": "arrive", "id": float(p.id), "p": [50.0, 0.0, 50.0], "yaw": 0.0})
	t.check(p.alive and p.position.distance_to(Vector3(50, 0, 50)) < 0.1, "he is there")
	return true


func test_the_own_shadow_rests_when_he_stands_still() -> bool:
	await _start()
	_net.event.emit({"t": "spawn", "id": 1.0, "p": [0.0, 0.0, 6.0], "yaw": 0.5})
	_world.player.on_floor = true
	var pass_time := func(seconds: float) -> void:
		for i in int(seconds / FRAME):
			_players._process(FRAME)
	pass_time.call(4.0)
	var body: Actor = _players._shadow
	var still := body.bone_world("hand_l")
	pass_time.call(0.7)
	t.check(body.bone_world("hand_l") == still, "no part of the body moves")
	_players.act("Use")
	pass_time.call(0.3)
	t.check(body.bone_world("hand_l").origin.distance_to(still.origin) > 0.02, "the shadow uses a door too")
	pass_time.call(4.0)
	still = body.bone_world("head")
	_world.player.yaw += 1.2
	pass_time.call(0.5)
	t.check(not body.bone_world("head").is_equal_approx(still), "it turns with him")
	return true


func test_the_arms_hold_the_gun_of_the_clip() -> bool:
	await _start()
	var arms: Arms = _players.first_person(0)
	_world.add_child(arms)
	arms.pose("ak74m", 0.0, 1.0, "", 0.0, 0.0)
	var aim: Dictionary = arms.body.aim.ak74m
	var hand := arms.bone_pose(arms.bones.hand_r).origin
	t.check(hand.distance_to(Vector3(aim.pos[0], aim.pos[1], aim.pos[2])) < 0.35, "the hand is at the gun: %s" % hand)
	arms.pose("ak74m", 0.0, 1.0, "reload", 0.8, 1.0)
	t.check(arms.bone_pose(arms.bones.hand_l).origin.distance_to(hand) > 0.05 and arms.meshes.size() == 2, "the clip moves the arms")
	arms.pose("pkp", 0.0, 0.0, "", 0.0, 0.0)
	var length := arms.body.library.get_animation("FP_pkp_reload_empty").length
	var most := 0.0
	var plain := Puppet.new(arms.body, [])
	_world.add_child(plain)
	plain.play("Idle_lower", false, 1.0).speed = 0.0
	var same := plain.play("FP_pkp_reload_empty", true, 1.0)
	same.speed = 0.0
	var moved := 0.0
	for i in 60:
		same.time = length * i / 60.0
		plain.advance(0.0)
		arms.pose("pkp", 0.0, 0.0, "reload_empty", same.time, 1.0)
		var low := arms.bones.lowerarm_l
		most = maxf(most, absf(Puppet._about_y(arms.skeleton.get_bone_rest(low).basis.get_rotation_quaternion().inverse() * arms.skeleton.get_bone_pose_rotation(low))))
		moved = maxf(moved, arms.bone_pose(arms.bones.hand_l).origin.distance_to(plain.bone_pose(plain.bones.hand_l).origin))
	t.check(most <= Puppet.ROLL_MOST, "the sleeve does not close at the elbow: %.2f rad" % most)
	t.check(moved < 0.001, "the hand stays where the clip has it: %.4f m" % moved)
	plain.free()
	arms.pose("pkp", 0.0, 0.0, "", 0.0, 0.0)
	t.check(absf(arms._rolls.l) < 1.7, "no half turn stays in the sleeve after the reload: %.2f rad" % arms._rolls.l)
	arms.pose("", 0.0, 0.0, "", 0.0, 0.0)
	arms.free()
	_end()
	return true


func _end() -> void:
	_world.free()
	_world = null
