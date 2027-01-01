class_name Squads
extends Node
## The squads of the strongpoints (#95): up to four people with names in each free sector. Their bodies are survivors (folk.gd) with a
## sector; here is what belongs to a whole squad. The server decides all of it.

class Point:
	extends RefCounted
	var crate: Vector3
	var yaw := 0.0                 ## of the front
	var side := 1.0                ## the side of the crate that new people do not use

	## A place in the frame of the strongpoint: x to the right, z to the back, from the crate.
	func at(x: float, z: float) -> Vector3:
		return crate + Basis(Vector3.UP, yaw) * Vector3(x * side, 0, z)

static var data: Dictionary = (load("res://folk/strongpoints.json") as JSON).data      ## tools/squad_data.mjs
static var points: Dictionary[String, Point] = {}

const SHOWS := 120.0               ## m to a strongpoint: from here on it has its cart
const NEWS := 250.0                ## m
const HEARD := 30.0                ## m to a person who says a line
const NAMED := 12.0                ## m: his name shows, and fades out …
const FADED := 18.0                ## … up to here
const SAYS := 2.6                  ## s of a line over the head, and more for a long one
const OLD := 4000                  ## ms: an older line does not show when a hidden tab comes back
const RADIO := 20000               ## ms that the place of a message shows on the map
const RANKS: Array[int] = [3, 8, 15, 30]        ## battles (#159)
const CRATE_R := 2.8               ## m: 0.2 m inside the limit of the server
const CRACKS := 45.0               ## m to a crack in the ground that somebody points at
const SIGN := 45.0                 ## m to a zombie that wakes a squad
const RAID_NEAR := 60.0            ## m from a squad to the player whom a raid comes for
const RAID_S := 10.0               ## s after its countdown
const STUCK := 1.0                 ## s that a body cannot go on, then the server hears it
const AGAIN := 3.0                 ## s before the next word about him; until then he goes on
const AHEAD := 0.7                 ## m
const WAYS := Site.LAYER_WORLD | Site.LAYER_DOORS | Chassis.LAYER

## What a worker did in the last frame.
class Work:
	extends RefCounted
	var pose := Survivor.Pose.STANDS
	var t := 0.0
	var stuck := 0.0
	var look_in := 0.0
	var blocked := false

## A line over a head.
class Line:
	extends RefCounted
	var text := ""
	var from := 0                  ## ms
	var until := 0

var watch: FolkWatch
var orders: SquadOrders
var rounds: Dictionary[String, int] = {}        ## of a squad, as the server told them; without an entry nobody knows
var calls: Dictionary[String, int] = {}         ## sector -> ms: its message of the radio shows on the map until then
var stores: Dictionary[String, SquadStore] = {}

var _work: Dictionary[int, Work] = {}
var _look_in := 0.0
var _lines: Dictionary[int, Line] = {}
var _tags := SquadTags.new()
var _covered: Dictionary[int, bool] = {}        ## tags that give way to other words
var _raids: Dictionary[int, Array] = {}         ## announced raids: [where from, ms until they count]

var _world: World
var _folk: Node3D
var _net: Node


static func _static_init() -> void:
	for id: String in data.sectors:
		var d: Dictionary = data.sectors[id]
		var p := Point.new()
		p.crate = Vector3(d.crate[0], d.crate[1], d.crate[2])
		p.yaw = d.yaw
		p.side = d.side
		points[id] = p


func _exit_tree() -> void:
	if is_instance_valid(_tags) and _tags.get_parent() == null:
		_tags.free()


func setup(world: World, folk: Node3D) -> void:
	_world = world
	_folk = folk
	_net = world.module(&"net")
	watch = FolkWatch.new(world, self, say)
	orders = SquadOrders.new(world, self)


## The people of a sector who have a place on this page, the dead not among them.
func of(sec: String) -> Array[Survivor]:
	var out: Array[Survivor] = []
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.sec == sec and n.state != "dead":
			out.append(n)
	return out


func say(ev: Dictionary) -> void:
	if _net:
		_net.send(ev)


func clear() -> void:
	watch.clear()
	orders.clear()
	rounds.clear()
	calls.clear()
	_raids.clear()
	_covered.clear()
	_look_in = 0.0
	_lines.clear()
	for id: int in _tags.all.keys():
		_untag(id)
	_work.clear()
	for sec: String in stores.keys():
		_close(sec)


func take(ev: Dictionary) -> void:
	watch.take(ev)
	orders.take(ev)
	match ev.t:
		"fammo":
			var had: int = rounds.get(ev.s, -1)
			rounds[ev.s] = int(ev.n)
			if had >= 0 and int(ev.n) > had + 50:
				_thanks(ev.s)
		"bark":
			_hear(ev)
		"forder":
			_look_in = 0.0
		"welcome":
			for r: Dictionary in ev.get("raids", []):
				_raids[int(r.id)] = [Vector3(r.p[0], r.p[1], r.p[2]), _raid_end(r)]
		"raid":
			_raids[int(ev.id)] = [Vector3(ev.p[0], ev.p[1], ev.p[2]), _raid_end(ev)]
			_look_in = 0.0
		"fgone":
			_lines.erase(int(ev.f))


func step(delta: float) -> void:
	watch.step()
	orders.step()
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_step_stores()
		_point_at_cracks()
		_keep_watch()
	for sec in stores:
		var store := stores[sec]
		store.hands.clear()
		for n in of(sec):
			_step_worker(n, store, delta)
		store.step()


func _hud() -> Node:
	return _world.module(&"hud")


## The name of a sector in the language of the player.
func name_of(sec: String) -> String:
	var sectors := _world.module(&"sectors")
	var row: Sectors.Sector = sectors.row(sec) if sectors else null
	return row.name if row else sec


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("squad_order") and not event.is_echo() and _world and not orders.look().is_empty():
		orders.press()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- words

## A line of a person near the player, or a message of the radio, whose place the maps show. The module `people` shows the radio itself.
func _hear(ev: Dictionary) -> void:
	if ev.get("radio", false):
		var a: Dictionary = ev.a if ev.get("a") is Dictionary else {}
		if points.has(str(a.get("p", ""))):
			calls[a.p] = Time.get_ticks_msec() + RADIO
		return
	var n: Survivor = _folk.all.get(int(ev.f)) if ev.get("f") != null else null
	if n == null or n.position.distance_to(_world.player.camera.global_position) > HEARD:
		return
	var words := Barks.text(ev, name_of)
	if words.is_empty():
		return
	speak(n, words)
	var voice := Barks.voice(ev)
	if voice:
		_folk.voice(n, voice, 1.6, 0.6)


## The words of `n` show over his head and in the feed; they take the place of his last ones.
func speak(n: Survivor, words: String) -> void:
	var l := Line.new()
	l.text = words
	l.from = Time.get_ticks_msec()
	l.until = l.from + int((SAYS + words.length() / 24.0) * 1000.0)
	_lines[n.id] = l
	if _hud():
		_hud().feed([n.name + ":", words])


## The places of the last messages for the maps.
func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sec: String in calls.keys():
		if calls[sec] < Time.get_ticks_msec():
			calls.erase(sec)
		else:
			out.append({"kind": "sos", "x": points[sec].crate.x, "z": points[sec].crate.z, "name": name_of(sec)})
	return out


## The name and the line over a head. A line that nobody could see in time (a hidden tab) does not show.
func tag(n: Survivor, eye: Vector3) -> void:
	var l: Line = _lines.get(n.id)
	var t := Time.get_ticks_msec()
	if l and (t > l.until or t - l.from > OLD + int(l.text.length() * 45.0)):
		_lines.erase(n.id)
		l = null
	var far := n.position.distance_to(eye)
	var shows: bool = n.actor != null and n.actor.visible and n.state != "dead" and far < (HEARD if l else FADED)
	var own: SquadTags.Tag = _tags.all.get(n.id)
	if own == null:
		if not shows:
			return
		own = SquadTags.Tag.new()
		_tags.all[n.id] = own
	own.visible = shows
	if not shows:
		return
	own.text = l.text if l else n.name
	own.font_size = 30 if l else 22
	own.modulate = Color("ffe9b8") if l else Color(1, 1, 1, 0.85 * clampf((FADED - far) / (FADED - NAMED), 0.0, 1.0))
	own.position = n.actor.tag_point()
	own.far = far
	_tags.look(own, _world, eye)
	own.visible = own.seen


## No words over other words: a line goes before a name, the nearer person before the other, and all give way to the HUD.
func part_tags(camera: Camera3D) -> void:
	var list: Array[int] = []
	for id in _tags.all:
		if _tags.all[id].visible and not camera.is_position_behind(_tags.all[id].position):
			list.append(id)
	if list.is_empty():
		_covered.clear()
		_tags.show_tags([])
		return
	var hud := _hud()
	if _tags.get_parent() == null and hud and hud.has_method("under"):
		hud.under(_tags)
	var view := Vector2(1920, 1080)
	var taken: Array[Rect2] = []
	if hud and hud.has_method("middle"):
		view = hud.view_size()
		taken = hud.middle()
		taken.append_array(hud.areas())
	var eye := camera.global_position
	list.sort_custom(func(a: int, b: int) -> bool:
		if _lines.has(a) != _lines.has(b):
			return _lines.has(a)
		return _tags.all[a].position.distance_squared_to(eye) < _tags.all[b].position.distance_squared_to(eye))
	var covered: Dictionary[int, bool] = {}
	var shown := []
	for id in list:
		var words := SquadTags.box_of(_tags.all[id], camera, view)
		var box := words.grow(10.0) if _covered.has(id) else words              # it comes back when there is some room
		if taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
			covered[id] = true
			_tags.all[id].visible = false
		else:
			taken.append(box)
			shown.append([_tags.all[id], words])
	_covered = covered
	_tags.show_tags(shown)


func _untag(id: int) -> void:
	_tags.all.erase(id)


func left(n: Survivor) -> void:
	_untag(n.id)
	_lines.erase(n.id)
	_work.erase(n.id)


# ---------------------------------------------------------------- the crate and the record

## 0 = no rank yet, 1..4 = after 3, 8, 15 and 30 battles.
static func rank(battles: int) -> int:
	return RANKS.filter(func(n: int) -> bool: return battles >= n).size()


## He has a new rank: the players at his strongpoint hear it.
func promoted(n: Survivor, was: int) -> void:
	if rank(n.battles) <= rank(was) or n.position.distance_to(_world.player.position) > NEWS or _hud() == null:
		return
	_hud().feed([n.name, StringName("rank%d" % rank(n.battles)), I18n.text("squad.rank.%d" % rank(n.battles))])
	_folk.voice(n, "call_relief", 1.6, 0.8)


## Who he is, for the hint at him: [parts, words].
func card(n: Survivor) -> Array:
	var parts: Array = [n.name, I18n.text("squad.role.%d" % clampi(n.role, 0, 2))]
	var words := "%s, %s" % [n.name, parts[1]]
	var r := rank(n.battles)
	if r:
		parts.insert(0, StringName("rank%d" % r))
		words += ", " + I18n.text("squad.rank.%d" % r)
	for row: Array in [["squad.battles", n.battles], ["squad.saves", n.saves]]:
		if row[1]:
			var text := I18n.plural(row[0], row[1])
			parts.append({"text": text, "cls": "dim"})
			words += ", " + text
	return [parts, words]


## The crate on the view: rounds for the squad.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	for sec in stores:
		var p := points[sec]
		var box := p.at(SquadStore.CRATE.x, SquadStore.CRATE.z) + Vector3(0, 0.3, 0)
		if p.crate.distance_to(_world.player.position) > CRATE_R or from.direction_to(to).dot(from.direction_to(box)) < 0.93:
			continue
		var n: int = rounds.get(sec, -1)
		var full: bool = n >= int(data.ammo)
		var weapons := _world.module(&"weapons")
		var poor: bool = weapons != null and weapons.money < int(data.pay)
		var count := "%s / %s" % [I18n.number(n) if n >= 0 else "?", I18n.number(int(data.ammo))]
		var words := I18n.text("squad.full" if full else "squad.rounds", {"n": int(data.rounds), "price": Shops.price(int(data.pay))})
		var parts: Array = [{"gun": 11}, count]
		if not full:
			parts.append_array([&"up", str(int(data.rounds)), {"text": Shops.price(int(data.pay)), "cls": "bad" if poor else ""}])
		return {"dist": 0.0, "rank": UseKey.HOLE, "dead": full, "parts": parts, "text": "%s: %s" % [count, words], "use": func() -> void:
			if poor:
				_sound("shop_no", box)
			elif not full:
				say({"t": "fammo", "s": sec})}
	return {}


## The rounds are in the crate: who stands next to it takes a magazine.
func _thanks(sec: String) -> void:
	var best: Survivor = null
	for n in of(sec):
		if n.actor and n.state != "down" and (best == null or n.position.distance_to(points[sec].crate) < best.position.distance_to(points[sec].crate)):
			best = n
	if best:
		best.actor.play_act("Take")
	_sound("weapon_pickup", points[sec].crate)


## The line of news about a dead person, for those who fight there.
func fell(n: Survivor) -> void:
	if _hud() and n.position.distance_to(_world.player.position) < NEWS:
		_hud().feed([&"skull", n.name, name_of(n.sec)])


# ---------------------------------------------------------------- the work at the wall

## A strongpoint near the player with a squad has its cart. The sacks of the walls load with the first wall.
func _step_stores() -> void:
	var eye := _world.player.position
	var works := _world.module(&"works")
	for sec in points:
		var far := points[sec].crate.distance_to(eye)
		if stores.has(sec):
			if far > SHOWS + 20.0 or of(sec).is_empty():
				_close(sec)
		elif far < SHOWS and works and works.sacks() and not of(sec).is_empty():
			var store := SquadStore.new(points[sec])
			add_child(store)
			store.build(_world, works.sacks())
			stores[sec] = store


## The ground opens (#93): in each squad the person nearest to a crack points his gun at it.
func _point_at_cracks() -> void:
	var zombies := _world.module(&"zombies")
	var burrows: ZombieBurrows = zombies.get("burrows") if zombies else null
	for sec in stores:
		var people := of(sec).filter(func(n: Survivor) -> bool: return n.state != "down" and n.pose == Survivor.Pose.STANDS)
		for n: Survivor in people:
			n.crack = Vector3.INF
		for id in burrows.all if burrows else ({} as Dictionary[int, ZombieBurrows.Burrow]):
			var b := burrows.all[id]
			if b.st != "sign" or people.is_empty() or b.at.distance_to(points[sec].crate) > CRACKS:
				continue
			people.sort_custom(func(x: Survivor, y: Survivor) -> bool: return x.position.distance_squared_to(b.at) < y.position.distance_squared_to(b.at))
			people.pop_front().crack = b.place.origin


static func _raid_end(ev: Dictionary) -> int:
	return Time.get_ticks_msec() + int((float(ev.left) + RAID_S) * 1000.0)


## In a calm time one of each squad has his gun ready, and all look to the front. At the first sign of the dead all of them turn to it.
func _keep_watch() -> void:
	for sec in stores:
		var sign := _sign(sec)
		var guard: Survivor = null
		for n in of(sec):
			n.ordered = orders.watches(sec) and n.post % Survivor.INNER in [1, 2]
			n.sign = sign[1]
			n.alarmed = sign[0]
			n.guard = false
			if n.state == "stand" and n.pose in [Survivor.Pose.STANDS, Survivor.Pose.RESTS] and (guard == null or n.post < guard.post):
				guard = n
		if guard:
			guard.guard = true


## [there is a sign, where it is; INF = no place]: a fight here, a raid that is announced, a crack in the ground, a zombie that comes near.
func _sign(sec: String) -> Array:
	var crate := points[sec].crate
	var zombies := _world.module(&"zombies")
	var best := Vector3.INF
	if zombies:
		var least := SIGN
		for id: int in zombies.all:
			var z: Zombie = zombies.all[id]
			var far := z.draw.distance_to(crate)
			if far < least and z.mode not in FolkWatch.ASLEEP:
				least = far
				best = z.draw
	if best != Vector3.INF:
		return [true, best]
	for id: int in _raids.keys():
		if Time.get_ticks_msec() > _raids[id][1]:
			_raids.erase(id)
		elif _world.player.position.distance_to(crate) < RAID_NEAR:      # a raid comes to a player
			return [true, _raids[id][0]]
	var burrows: ZombieBurrows = zombies.get("burrows") if zombies else null
	for id in burrows.all if burrows else ({} as Dictionary[int, ZombieBurrows.Burrow]):
		if burrows.all[id].st == "sign" and burrows.all[id].at.distance_to(crate) < CRACKS:
			return [true, burrows.all[id].at]
	var fights: Variant = zombies.get("assaults") if zombies else null
	return [fights is Dictionary and fights.has(sec) or of(sec).any(func(n: Survivor) -> bool: return n.state == "shoot"), Vector3.INF]


func _close(sec: String) -> void:
	stores[sec].queue_free()
	stores.erase(sec)


func _sound(title: String, at: Vector3, level := 0.6) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, level, 0.0, null, 0.85)


func _step_worker(n: Survivor, store: SquadStore, delta: float) -> void:
	var w: Work = _work.get_or_add(n.id, Work.new())
	n.held -= delta
	var was := w.pose
	var before := w.t
	w.t += delta
	if n.pose != was:
		w.pose = n.pose
		w.t = 0.0
		if was == Survivor.Pose.CARRIES and n.pose != Survivor.Pose.BUILDS:
			store.drop(_world, n.position + Basis(Vector3.UP, n.goal_yaw) * Vector3(0.1, 0, -0.45), n.goal_yaw)
			_sound("land", n.position)
		elif n.pose == Survivor.Pose.BUILDS:
			n.high = _height_for(n)
	elif n.pose == Survivor.Pose.CARRIES and before < Survivor.GRIPS and w.t >= Survivor.GRIPS:
		_sound("cloth", n.position, 0.7)
	elif n.pose == Survivor.Pose.BUILDS:
		if before < CoverClips.PUT_DOWN and w.t >= CoverClips.PUT_DOWN:
			_sound("land", n.position)
		for pat: float in [1.3, 1.7]:
			if before < pat and w.t >= pat:
				_sound("step_grass", n.position, 0.5)
	if n.has_sack():
		store.hands.append(n.actor.skeleton.global_transform * n.actor.between_palms())
	_look_ahead(n, w, delta)


## The sack goes on top of what stands there now.
func _height_for(n: Survivor) -> int:
	var works := _world.module(&"works")
	var ahead := n.position + Basis(Vector3.UP, n.goal_yaw) * Vector3(0, 0, -0.55)
	var best := 0
	if works:
		for p: Object in works.near(ahead, 0.6):
			var top: float = float(works.kind_of(p).height) * clampf(p.health / maxf(1.0, p.sacks * float(works.walls.sack.health)), 0.0, 1.0) if p.health > 0.0 else 0.0
			for i in CoverClips.PUTS.size():
				if absf(top - CoverClips.PUTS[i]) < absf(top - CoverClips.PUTS[best]):
					best = i
			break
	return best


## The server knows no houses and no wrecks. His body stops before what this page sees, and after some time the server gives him another way.
func _look_ahead(n: Survivor, w: Work, delta: float) -> void:
	var way := n.way()
	if n.actor == null or n.state == "down" or way.length() < 0.15 or n.held < 0.0 and w.stuck < 0.0:
		w.stuck = minf(0.0, w.stuck + delta)
		n.held = minf(n.held, 0.0)
		return
	w.look_in -= delta
	if w.look_in <= 0.0:
		w.look_in = 0.15
		var from := n.position + Vector3(0, 0.9, 0)
		var hit := _world.ray(from, from + way.normalized() * AHEAD, WAYS)
		w.blocked = not hit.is_empty() and not _own_piece(hit.collider)
	if not w.blocked:
		w.stuck = 0.0
		n.held = 0.0
		return
	n.held = 0.3
	w.stuck += delta
	if w.stuck >= STUCK:
		say({"t": "fstuck", "f": n.id})
		w.stuck = -AGAIN
		w.blocked = false
		n.held = 0.0


## A wall of the squads, or the nest to whose gun he goes: the server leads round it.
func _own_piece(body: Object) -> bool:
	var works := _world.module(&"works")
	var p: Object = works.pieces.get(body.get_meta("work", 0)) if works else null
	return p != null and (p.own == 2 or p.kind == WorksLayout.NEST)


func stats() -> Dictionary:
	var out := {}
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.sec:
			out.get_or_add(n.sec, []).append([n.id, n.name, n.role, n.pose, n.post, n.state])
	return out
