class_name WorksBuilder
extends Node3D
## How the own player builds a wall (#125): the key opens the wheel, an outline lies on the ground where he looks, a click puts the site
## there, and the held use key fills it with sacks. The server decides: `bplan`, `bwork`, `bfree` go out, `bnew`, `bno`, `bwork` come back.
## Behind the pieces the wheel has the turrets of the stock (#139): `TurretPlan` gives their place and their reason, the rest is the same.

enum { OFF, WHEEL, PLACE }
const NEAR := 1.2                 ## m from the feet to the middle of the outline
const FAR := 5.0
const GRID := 0.25
const TURN := PI / 12.0
const CATCH := 0.6                ## m: the end of another piece takes the outline
const BENDS := 3                  ## steps of TURN between two pieces that join, at most
const LOOK := 0.1                 ## s between two checks of the same place
const AGAIN := 0.65               ## s between two sites; the server wants 0.6
const ANSWER := 1.5               ## s without a word of the server
const TELL := 0.4                 ## s between two words about the work; the server waits 1 s
const HAND := 2.9                 ## m from the feet to the sacks; the server permits 3
const EYE := 7.0                  ## m from the eye
const APART := 3.0                ## s to take a piece apart
const HURT := 20                  ## health lost at once
const FALL := 0.5                 ## s in the air
const LAMP_S := 1.5               ## s that the lamp stays on after the work
const NO_S := 2.5                 ## s that a refusal of the server stays
## The words of the server (`bno.why`) that are reasons here with the same name.
const WORDS: Array[StringName] = [&"far", &"sector", &"room", &"money", &"wait"]

var mode := OFF
var kind := 0
var turn := 0                     ## steps of the mouse wheel
var why := &""                    ## why the outline is red
var pose := Transform3D.IDENTITY
var joined := false
var ground: WorksGround
var work_id := 0                  ## the piece in the hands, 0 = none
var apart := false                ## … he takes it apart
var view: WorkView
var thing: TurretPlan             ## the turret that he places, null = a wall
var metal := false                ## the hands work at a turret, not with sacks
var wheel := WorksWheel.new()
var outline := WorksOutline.new()

var _world: World
var _works: Node3D
var _page := CanvasLayer.new()
var _row := HBoxContainer.new()
var _says: Label
var _shown := []
var _over := 0                    ## the piece on the view with work for the use key
var _over_free := false
var _look_in := 0.0
var _asked := 0.0                 ## s until the answer of the server is late; 0 = nothing asked
var _again := 0.0
var _refused := &""
var _refused_at := Vector3.INF
var _refused_s := 0.0
var _tell_in := 0.0
var _work_t := 0.0
var _hp := 0
var _air := 0.0
var _clock := 0.0
var _lamp := 0.0                  ## s until the lamp goes off, 0 = it is not on for the work


func _init(world: World, works: Node3D) -> void:
	_world = world
	_works = works
	name = "Builder"
	ground = WorksGround.new(world, works)


func _ready() -> void:
	add_child(outline)
	outline.top_level = true
	_page.layer = 14                # over the HUD, under the wheel of the guns and the pages
	add_child(_page)
	_page.add_child(wheel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_bottom = -290.0        # over the line of advice of the HUD
	_page.add_child(box)
	_says = PeopleUi.label("", 34, 600, PeopleUi.RED, true)
	_says.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_says)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 12)
	box.add_child(_row)
	_page.visible = false


# ---------------------------------------------------------------- the mode

func _weapons() -> Node:
	return _world.module(&"weapons")


func _net() -> Node:
	return _world.module(&"net")


## He is on his feet, alive, in the game, and no page is open.
func _may() -> bool:
	var player := _world.player
	var weapons := _weapons()
	var net := _net()
	return (_works.on or _turrets_on()) and player.can_act() and player.on_foot() and not player.swims and player.blind.is_empty() and net != null and net.mode == "play" and net.alive \
		and (weapons == null or weapons.alive and not weapons.page_open and weapons._is_active())


func _turrets() -> Node:
	return _world.module(&"turrets")


func _turrets_on() -> bool:
	return _turrets() != null and _turrets().on


## The turrets come after the pieces of the walls: the place of the first one.
func _pieces() -> int:
	return _works.walls.kinds.size() if _works.on else 0


func open() -> void:
	if not _may() or work_id or _weapons() and (_weapons().throw_view.active or _weapons().wheel_open):
		return
	mode = WHEEL
	_hp = _weapons().hp if _weapons() else 100
	_air = 0.0
	_works.load_models()
	if _turrets_on():
		_turrets().load_models()
	_page.visible = true
	metal = false
	var part: float = _works.part_at(_world.player.global_position) if _works.on else 1.0
	var ls: Array = _works.walls.kinds.map(func(k: Dictionary) -> int: return _works.price_of(k, part)) if _works.on else []
	wheel.open_with(_works.walls if _works.on else {"kinds": []}, _money(), kind, ls, _turrets() if _turrets_on() else null)
	_hold()


func choose(k: int) -> void:
	if k >= _pieces():
		if _turrets().stocked(k - _pieces()) == 0:
			_play("shop_no")
			_note(I18n.text("turret.why.stock"))
			return
		place(_turrets().plan, k - _pieces())
		return
	kind = k
	thing = null
	_begin_place()


## The turret `k` of the stock, or the turret `id` that gets another direction.
func place(plan_: TurretPlan, k: int, id := 0) -> void:
	kind = _pieces() + k
	thing = plan_
	thing.begin(k, id)
	_page.visible = true
	if mode == OFF:
		_hp = _weapons().hp if _weapons() else 100
		_air = 0.0
		metal = id != 0
		_hold()
	_begin_place()


func _begin_place() -> void:
	turn = 0
	mode = PLACE
	_look_in = 0.0
	_refused = &""
	wheel.close()


func end(now := false) -> void:
	if mode == OFF and work_id == 0 and (view == null or not view.active):
		return
	stop_work()
	mode = OFF
	why = &""
	_asked = 0.0
	wheel.close()
	outline.visible = false
	_page.visible = false
	if thing:
		thing.end()
		thing = null
	if view:
		view.cancel(now)


## The hands work at a turret until `rest_hands`.
func work_metal() -> void:
	metal = true
	_hold()
	if view:
		view.works = true


func rest_hands() -> void:
	if view and metal and mode == OFF:
		view.works = false
		view.cancel()


## The server refused the place of a turret. True = the reason shows at the plan.
func refuse(reason: StringName) -> bool:
	if thing == null or mode != PLACE:
		return false
	_asked = 0.0
	_look_in = 0.0
	if reason != &"wait":
		_refused = reason
		_refused_at = pose.origin
		_refused_s = NO_S
	return true


func _money() -> int:
	return _weapons().money if _weapons() else 0


## The gun goes down.
func _hold() -> void:
	var weapons := _weapons()
	if weapons == null or weapons.get("hands") == null:
		return
	if view == null:
		view = WorkView.new(weapons.hands, weapons.throw_view._data)
		view.stroke.connect(_on_stroke)
	view.begin(null if metal else _works.sack_mesh())
	weapons.lend(view)


func _on_stroke(title: String) -> void:
	var audio := _world.module(&"audio")
	if audio and metal:
		audio.play({"take": "nade_grab", "put": "kpvt_belt", "press": "light_click"}[title], null, 0.6, 0.0, null, 0.9)
	elif audio:
		audio.play({"take": "cloth", "put": "land", "press": "step_grass"}[title], null, 0.7, 0.0, null, 0.85)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("build") and not event.is_echo():
		if mode != OFF:
			end()
		elif _may():
			open()
		elif not _works.on and not _turrets_on() and _world.player.can_act() and _net() and _net().mode == "play":
			_note(I18n.text("works.off"))
		else:
			return
		_taken()
		return
	if mode == OFF:
		if work_id and event is InputEventMouseButton:      # his hands are full
			_taken()
		return
	if event.is_echo():
		return
	if mode == WHEEL:
		_choose(event)
	else:
		_place(event)


func _taken() -> void:
	get_viewport().set_input_as_handled()


func _choose(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		wheel.move(event.relative)
	elif event.is_action_released("build") and wheel.moved() or event.is_action_pressed("fire"):
		choose(wheel.hover)
	elif event.is_action_pressed("aim"):
		end()
	elif event.is_action_pressed("next_weapon"):
		wheel.step(1)
	elif event.is_action_pressed("previous_weapon"):
		wheel.step(-1)
	else:
		var i := _digit(event)
		if i < 0:
			return
		if i >= wheel.count():
			end()
			return
		choose(i)
	_taken()


func _digit(event: InputEvent) -> int:
	for i in 5:
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			return i
	if mode == WHEEL and event is InputEventKey and event.pressed:      # more sectors than guns
		return {KEY_6: 5, KEY_7: 6, KEY_8: 7}.get(event.physical_keycode, -1)
	return -1


func _place(event: InputEvent) -> void:
	if _digit(event) >= 0:           # his gun: `weapons` takes it out
		end()
		return
	if event.is_action_pressed("fire"):
		plan()
	elif event.is_action_pressed("aim") or event.is_action_pressed("grenade"):
		end()
	elif event.is_action_pressed("next_weapon"):
		turn -= 1
		_look_in = 0.0
	elif event.is_action_pressed("previous_weapon"):
		turn += 1
		_look_in = 0.0
	elif not ["fire", "aim", "wheel", "reload", "grenade", "detonate", "fuse"].any(func(a: String) -> bool: return event.is_action(a)):
		return
	_taken()


# ---------------------------------------------------------------- the outline

## Where the outline lies for this look of the player: on the grid, or at the end of another piece.
func aim(eye: Vector3, way: Vector3, feet: Vector3, yaw: float, snap := true) -> Transform3D:
	var hit := _world.ray(eye, eye + way * 9.0, Site.LAYER_WORLD)
	var at: Vector3 = hit.position if hit else eye + way * 9.0
	var flat := Vector2(at.x - feet.x, at.z - feet.z)
	if flat.length() < 0.01:
		flat = Vector2(-sin(yaw), -cos(yaw)) * NEAR
	flat = flat.normalized() * clampf(flat.length(), NEAR, FAR)
	at = Vector3(feet.x + flat.x, feet.y, feet.z + flat.y)
	var angle := (roundf(yaw / TURN) + turn) * TURN
	joined = false
	if snap:
		var found := _catch(at, angle)
		if found != Transform3D.IDENTITY:
			joined = true
			return found
	at.x = snappedf(at.x, GRID)
	at.z = snappedf(at.z, GRID)
	return Transform3D(Basis(Vector3.UP, angle), _down(at))


## On the ground, NAN = there is none.
func _down(at: Vector3) -> Vector3:
	return Vector3(at.x, WorksGround.land(_world, at)[0], at.z)


## The pose that joins the nearest free end within CATCH of an end of the outline; IDENTITY = none.
func _catch(at: Vector3, angle: float) -> Transform3D:
	var shape: Dictionary = _works.walls.kinds[kind]
	if WorksLayout.is_round(shape):
		return Transform3D.IDENTITY
	var half := WorksLayout.half_of(shape)
	var loose := Transform3D(Basis(Vector3.UP, angle), at)
	var least := CATCH
	var out := Transform3D.IDENTITY
	for p: Object in _works.near(at, 2.0 * half + CATCH):
		if p.health <= 0.0 and p.sacks > 0 or p.kind == WorksLayout.NEST:
			continue
		for i in 2:
			var end: Transform3D = _works.end_of(p, i)
			if _used(p, end.origin):
				continue
			var outward := end.basis.x * (1.0 if i else -1.0)
			for side: float in [-1.0, 1.0]:
				var local := WorksLayout.on_line(shape, half * side)
				var here := loose * local
				var d := Vector2(here.origin.x - end.origin.x, here.origin.z - end.origin.z).length()
				if d >= least:
					continue
				# the way of the new piece away from the joint, against the way of the old one
				var way := here.basis.x * -side
				var bend := clampi(roundi(outward.signed_angle_to(way, Vector3.UP) / TURN), -BENDS, BENDS) * TURN
				var line := outward.rotated(Vector3.UP, bend) * -side
				var turned := Basis(Vector3.UP, atan2(-line.z, line.x)) * local.basis.inverse()
				least = d
				out = Transform3D(turned, end.origin - turned * local.origin)
	if out != Transform3D.IDENTITY:
		out.origin = _down(out.origin)
	return out


## Another piece or site is at this end.
func _used(p: Object, at: Vector3) -> bool:
	for other: Object in _works.near(at, GRID):
		if other != p and (_works.end_of(other, 0).origin.distance_to(at) < 2.0 * GRID or _works.end_of(other, 1).origin.distance_to(at) < 2.0 * GRID):
			return true
	return false


func _move_outline(delta: float) -> void:
	var camera := _world.player.camera
	var feet := _world.player.global_position
	if thing:
		var old := pose
		thing.move(camera.global_position, -camera.global_basis.z, feet, _world.player.yaw, turn)
		pose = thing.pose
		_look_in -= delta
		if _look_in <= 0.0 and not (is_nan(pose.origin.y) and is_nan(old.origin.y)):
			_look_in = LOOK
			look()
		outline.visible = false
		thing.visible = thing.visible and not _over
		thing.paint(why == &"", 0.55 + 0.45 * sin(_clock * 22.0) if _asked > 0.0 else 1.0)
		return
	var next := aim(camera.global_position, -camera.global_basis.z, feet, _world.player.yaw, not Input.is_action_pressed("sprint"))
	_look_in -= delta
	var moved := not next.is_equal_approx(pose)
	pose = next
	if (moved or outline.get_meta("kind", -1) != kind) and not is_nan(pose.origin.y):
		var shape: Dictionary = _works.walls.kinds[kind]
		outline.set_meta("kind", kind)
		outline.shape(shape, pose, _works.heights(shape, pose))
	if _look_in <= 0.0:              # a click looks again
		_look_in = LOOK
		look()
	outline.visible = not _over and not is_nan(pose.origin.y)
	outline.paint(why == &"", 0.55 + 0.45 * sin(_clock * 22.0) if _asked > 0.0 else 1.0)


## The check of the place of now.
func look() -> void:
	why = thing.check(_world.player.global_position) if thing else ground.check(kind, pose, _world.player.global_position, _money())
	if why == &"" and _refused and _refused_at.distance_to(pose.origin) < 0.3:
		why = _refused


## The click: the site goes to the server.
func plan() -> void:
	if _asked > 0.0 or _again > 0.0 or _over:
		return
	look()
	if why:
		_play("ui_click")
		return
	_asked = ANSWER
	_again = AGAIN
	if thing and thing.of:            # another direction: 1 s of work
		var yaw: float = thing.event().yaw
		var id := thing.of
		end()
		_turrets().begin("turn", id, {"yaw": yaw})
		return
	if thing:
		_net().send(thing.event())
		return
	_net().send({"t": "bplan", "k": kind, "p": [snappedf(pose.origin.x, 0.001), snappedf(pose.origin.y, 0.001), snappedf(pose.origin.z, 0.001)], "yaw": snappedf(pose.basis.get_euler().y, 0.0001)})


func _play(title: String) -> void:
	var audio := _world.module(&"audio")
	if audio and audio.has(title):
		audio.play(title)


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"bnew":
			for row: Array in ev.b:
				if int(row[8]) == 1:
					_asked = 0.0
					_look_in = 0.0
		"bno":
			var reason := _reason(ev.why)
			if ev.get("b") != null:
				_note(says(reason))
				_drop_work()
				return
			_asked = 0.0
			_look_in = 0.0
			if reason != &"wait":
				_refused = reason
				_refused_at = pose.origin
				_refused_s = NO_S
		"bwork":
			var net := _net()
			if not ev.on and int(ev.b) == work_id and net and int(ev.id) == net.my_id:
				# the server heard nothing for 1 s (a long frame, a slow link): the key is still down, so he says it again.
				# A reason to stop comes as `bno`, a complete piece as `bhp`.
				_tell_in = 0.0
				_work_t = 0.0
		"bgone":
			if work_id and not _works.pieces.has(work_id):
				_drop_work()
		"welcome":
			end(true)


func _reason(word: String) -> StringName:
	match word:
		"zone":
			return ground.zone_of_server(pose.origin)
		"limit":
			var own := ground.limit(pose.origin)
			return own if own else &"crowd"
	return StringName(word) if StringName(word) in WORDS else &"room"


## The reason in a few words.
func says(reason: StringName) -> String:
	if reason and thing:
		return _turrets().says(reason)
	return I18n.text("works.why.%s" % reason, {"n": WorksGround.OWN_MAX}) if reason else ""


func _note(words: String) -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.note([words])


# ---------------------------------------------------------------- the work

## Broken sacks: all players can put new ones there, until the piece is a heap.
func _torn(p: Object) -> bool:
	return p.health > 0.0 and p.health < p.sacks * float(_works.walls.sack.health)


## The site, the torn piece or the own piece on the view: {} or what main.gd shows and calls.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	_over = 0
	if mode == WHEEL or _works.pieces.is_empty() or work_id:
		return {}
	var way := from.direction_to(to)
	var feet := _world.player.global_position
	var least := EYE
	for p: Object in _works.near(feet, FAR + 1.0):
		if absf(p.place.y - feet.y) > 1.9 or p.health <= 0.0 and p.sacks > 0:
			continue
		var site: bool = p.sacks < int(_works.kind_of(p).sacks)
		var free: bool = not site and mode == PLACE and p.own == 1
		if not site and not free and (mode == PLACE or not _torn(p)) or free and _works.apart_from(p, feet) > HAND:
			continue
		var d := _distance(p, from, way)
		if d < least:
			least = d
			_over = p.id
			_over_free = free
	if _over == 0:
		return {}
	var wall := _world.ray(from, from + way * least, Site.LAYER_WORLD | Site.LAYER_DOORS)
	if wall and not wall.collider.has_meta("work") and from.distance_to(wall.position) < least - 0.3:
		_over = 0
		return {}
	var parts := _parts(_works.pieces[_over], _over_free)
	if _works.apart_from(_works.pieces[_over], feet) > HAND:      # who builds sees that it waits for him
		if mode == OFF:
			_over = 0
			return {}
		return {"dist": minf(least, from.distance_to(to)), "dead": true, "rank": UseKey.REST, "parts": parts + [{"text": says(&"far"), "cls": "bad"}], "text": says(&"far")}
	return {"dist": minf(least, from.distance_to(to)), "parts": parts, "text": _says_work(_works.pieces[_over], _over_free), "use": begin_work.bind(_over, _over_free)}


## m along the view to the box of a piece, INF = beside it.
func _distance(p: Object, from: Vector3, way: Vector3) -> float:
	var shape: Dictionary = _works.kind_of(p)
	var into: Transform3D = p.pose().affine_inverse()
	var a := into * from
	var b := into * (from + way * EYE)
	var box := AABB(Vector3(-1.0, -0.3, -0.3), Vector3(2.0, 0.5 + shape.height, 0.6))
	if WorksLayout.is_round(shape):
		box = AABB(Vector3(-1.5, -0.3, -1.5), Vector3(3.0, 0.5 + shape.height, 1.6))
	elif shape.legs.size() > 1:
		box = AABB(Vector3(-0.7, -0.3, -0.3), Vector3(1.4, 0.5 + shape.height, 1.05))
	var hit: Variant = box.intersects_segment(a, b)
	return a.distance_to(hit) if hit != null else 0.0 if box.has_point(a) else INF


func _says_work(p: Object, free: bool) -> String:
	return I18n.text("works.apart" if free else "works.work" if p.sacks < int(_works.kind_of(p).sacks) else "works.repair")


func _parts(p: Object, free: bool) -> Array:
	var shape: Dictionary = _works.kind_of(p)
	if not free and p.sacks < int(shape.sacks):
		return [&"wall", "%d/%d" % [p.sacks, shape.sacks]]
	if not free:
		var sack: Dictionary = _works.walls.sack
		var part: float = p.health / (p.sacks * float(sack.health))
		var out: Array = [&"wall", "%d %%" % int(100.0 * part)]
		if p.own != 2:                     # a squad gives its own sacks
			out.append(Shops.price(ceili((1.0 - part) * p.sacks * float(sack.repair))))
		return out
	if p.paid < 0.0:                       # nobody tells it: the price of today
		p.paid = _works.part_at(p.place)
	var all: float = float(shape.sacks) * float(shape.get("price", _works.walls.sack.price)) * p.paid
	var back := int(0.5 * all * p.health / (float(shape.sacks) * float(_works.walls.sack.health)))
	return [{"icon": "wall", "cls": "ban"}, "+" + Shops.price(back)]


func begin_work(id: int, free: bool) -> void:
	if not _may() or not _works.pieces.has(id):
		return
	work_id = id
	apart = free
	_work_t = 0.0
	_tell_in = 0.0
	_hp = _weapons().hp if _weapons() else 100
	_air = 0.0
	_works.load_models()
	_hold()
	if view:
		view.works = true


## The key is up, or he may not work any more.
func stop_work() -> void:
	if work_id == 0:
		return
	_net().send({"t": "bwork", "b": work_id, "on": false})
	_drop_work()


func _drop_work() -> void:
	work_id = 0
	if view:
		view.works = false
		if mode == OFF:
			view.cancel()


func _work(delta: float) -> void:
	var p: Object = _works.pieces.get(work_id)
	if p == null or not apart and p.sacks >= int(_works.kind_of(p).sacks) and not _torn(p):
		_drop_work()
		return
	var held: bool = Input.is_action_pressed("use") or _world.player.keys.get(&"use", false)
	if not held or _works.apart_from(p, _world.player.global_position) > HAND:
		stop_work()
		return
	_work_t += delta
	_tell_in -= delta
	if _tell_in <= 0.0:
		_tell_in = TELL
		_net().send({"t": "bfree", "b": work_id} if apart else {"t": "bwork", "b": work_id, "on": true})
	var hud := _world.module(&"hud")
	if hud:
		var parts := _parts(p, apart)
		if apart:
			parts.append("%d s" % ceili(maxf(0.0, APART - _work_t)))
		hud.hint(&"use", parts, _says_work(p, apart))


# ---------------------------------------------------------------- the frame

## In the dark he sees the outline and the sacks.
func _light(delta: float) -> void:
	var works := mode != OFF or work_id != 0
	if not works and _lamp <= 0.0:
		return
	var began := _lamp <= 0.0
	_lamp = LAMP_S if works else _lamp - delta
	var weapons := _weapons()
	if weapons and weapons.has_method("work_light") and (began or _lamp <= 0.0):
		weapons.work_light(works)


func _process(delta: float) -> void:
	_light(delta)
	if mode == OFF and work_id == 0:
		return
	_clock += delta
	_asked = maxf(0.0, _asked - delta)
	_again = maxf(0.0, _again - delta)
	_refused_s -= delta
	if _refused and _refused_s <= 0.0:
		_refused = &""
		_look_in = 0.0
	if not _may() or _shaken(delta):
		end()
		return
	if work_id:
		_work(delta)
	if mode == PLACE and work_id == 0:
		_move_outline(delta)
	else:
		outline.visible = false
	_show_row()


## A heavy blow or a fall.
func _shaken(delta: float) -> bool:
	var weapons := _weapons()
	var hp: int = weapons.hp if weapons else 100
	var lost := _hp - hp
	_hp = hp
	_air = 0.0 if _world.player.is_on_floor() else _air + delta
	return lost >= HURT or _air > FALL


func _show_row() -> void:
	var shows := mode == PLACE and work_id == 0 and _over == 0
	var part: float = _works.part_at(pose.origin) if shows else 1.0
	var tip: String = thing.note() if shows and thing and why == &"" else ""      # it can stand, but not all of it works there
	var now := [shows, kind, why, tip, part, Binds.action_label(&"build"), I18n.language]
	if now == _shown:
		return
	_shown = now
	_row.visible = shows
	_says.visible = shows
	if not shows:
		return
	_says.text = tip if tip else says(why)
	_says.add_theme_color_override("font_color", PeopleUi.TEXT if tip else PeopleUi.RED)
	if thing:
		var pic: String = ["tur_sg", "tur_mg", "tur_mk"][thing.k]
		Glyphs.fill(_row, [&"click", {"icon": pic}, "" if thing.of else "%d" % _turrets().stocked(thing.k), _space(), &"mouse", &"reload", _space(), {"key": &"build"}, {"icon": pic, "cls": "ban"}], 32, 44)
		return
	var shape: Dictionary = _works.walls.kinds[kind]
	Glyphs.fill(_row, [&"click", {"icon": "wall"}, {"text": Shops.price(_works.price_of(shape, part)), "cls": "bad" if why == &"money" else ""}, _space(), &"mouse", &"reload", _space(), {"key": &"build"}, {"icon": "wall", "cls": "ban"}], 32, 44)


func _space() -> Control:
	var out := Control.new()
	out.custom_minimum_size.x = 26.0
	return out
