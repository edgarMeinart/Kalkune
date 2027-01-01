class_name Sectors
extends Node
## The war for the sectors as the server tells it (#107): `rows` has the fixed data of each sector with its state. The page only counts
## the time down. A server without sectors gives no data: `rows` is empty, and the maps and the HUD show no front.
##
## `welcome.sectors`, `sectors` = {m1, list, edges}; `welcome.war` = {n, peace, rows, stages}; `sector` = {row, stage}, `stage` of a sector that players take back = {n, holes
## (1 = open), left, wait, zombies, lives, work ([[hole or -1 = the flare, s left, hands]]), full, why}; `war` = {n, peace,
## why, rows, stand}. A row is [id, st, S, D, left, src, by]: S = the horde of a held sector, of an attacked one those who attack; left (s) =
## to the assault, to the end of the calm of a free sector, or to the time limit of an assault. An eighth number tells of safe land, which
## nobody attacks while no player is there: 0 = safe, more = s until then, −1 = it cannot become safe now.
## `welcome.war.routes`, `route` = {s, ok, by, via}: a free sector without a road to Home, and the sectors that open one again (#157).
## `welcome.dealers` = the free sectors give what `gives` says, a crate and a place to come back to life (#112); an older server has none of it.
## `report` = {hours, lost, held, freed, cut, weak, line}: what a player missed (#113).

signal changed(id: String)
signal war_changed                 ## all rows are new: the join, a new war, another language

const OURS: Array[String] = ["free", "threatened", "assault"]
const FIGHTS: Array[String] = ["assault", "contested", "threatened"]      ## the most urgent first
const WAY := 1.3                   ## the way on the roads against the straight line
const WALK := 5.0                  ## m/s
const DRIVE := 12.0                ## m/s in a car (a guess)
const LOOK := 100                  ## ms between two looks for the HUD; news of the server come at once
const NEVER := -1
const UNKNOWN := -2
const RIM := 3                     ## marks at the rim of the minimap
const WALL_FROM := "brick"         ## the brick works: with a supply route to them …
const WALL_PART := 0.7             ## … a wall costs this part of its price (`routes` in data/war.json)
const GUARDS := 30.0               ## m round the strongpoint: a survivor there stands in the defence

class Sector:
	extends RefCounted
	var id := ""
	var name := ""
	var seed := Vector2.ZERO
	var level := 1
	var gate := false
	var sp := Vector3.ZERO           ## the strongpoint
	var yaw := 0.0                   ## … and its look
	var breach: Array = []           ## [[x, y, z]]
	var near: Array[String] = []
	var poly := PackedVector2Array()
	var gives: Array = []
	var live := false                ## a fight here can be played; the others are only numbers on the server
	var st := "free"                 ## free, threatened, assault, held, contested
	var strength := 0                ## of the horde that holds it, or of the attackers
	var defence := 0
	var until := 0                   ## ms of `now()`: the next state; 0 = open
	var src := ""                    ## where an attack comes from; "" = from outside the fence
	var by := 0                      ## players there
	var squad := -1                  ## living people of its squad, −1 = the server does not say
	var hurt := 0                    ## … of them with less than half of their health
	var safe_at := UNKNOWN           ## ms: safe land from then on; NEVER = not now, UNKNOWN = the server does not say
	var stage := {}                  ## players take it back: the last `stage` of the server, {} = nobody does
	var stage_at := 0                ## ms: it came
	var worked := ""                  ## what ended stage 2: pump, rescue; "" = the holes
	var gate_near := INF             ## m from the gate to the nearest survivor of its task
	var stage_until := 0             ## the end of the time to build; 0 = the flare did not rise yet
	var wait_until := 0              ## no flare before that
	var stage_most := 0              ## the most zombies of this stage; 0 = not known
	var ready := false               ## the player of this page needs no more time to build
	var fight := {}                  ## the event `siege` of its live assault: st, wave, waves, left, total, lives, from
	var fight_until := 0
	var feint := false               ## its last attack was one: no title says that it holds
	var cut := false                 ## a free sector without a road to Home
	var via: Array[String] = []      ## without a road to Home: the held sectors that open the shortest one
	var weak := false                ## few of them hold it: it was so when this player came back
	var nest := false                ## `commander`: the players know a nest of the horde here
	var sign := ""                   ## `commander`: what the horde did here last: strong, left, probe, feint
	var post := false                ## `commander`: his command post is here
	var belief := ""                 ## what the commander believes after the detonators of a signalman: few, many, deaf (#311)
	var belief_until := 0            ## ms: then he forgets it
	var last := ""                   ## `campaign`: this gate has the final operation: open, runs, shut
	var alone := false               ## the players here lost its live fight: the defence goes on without them, as numbers

	func ours() -> bool:
		return st in OURS

	func at() -> Vector2:
		return Vector2(sp.x, sp.z)

var rows: Dictionary[String, Sector] = {}
var edges: Array[Array] = []        ## [id, id, PackedVector2Array]: the border of two sectors
var number := 0                     ## of the war
var peace_until := 0                ## ms; 0 = war
var gifts := false                  ## this server gives something for a free sector
var fights := BattleNews.new()      ## the result of a fight waits for the end of its picture
var stand_until := 0                ## ms: the last stand at home begins; 0 = none
var lost_at := -1                   ## ms: the link broke, the clocks stand; −1 = there is news
var clock: Callable = Time.get_ticks_msec
var watch := SectorWatch.new()
var work := SectorWork.new()
var tasks: SectorTask              ## null = without a world
var marks: Array[Array] = []        ## more marks in the view (`commander`): [kind, place]

var _news := true                  ## of the server since the last look of `watch`
var _next_look := 0                ## ms
var _shown := {}
var _dug_at := 0                  ## ms
var _world: World
var _net: Node


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	if _net == null:
		return
	tasks = SectorTask.new(world)
	add_child(tasks)
	_net.event.connect(take)
	if _net.has_signal("closed"):
		_net.closed.connect(func(_reason: String) -> void: lose())


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	fights.take(ev)
	match ev.t:
		"welcome":
			_news = true
			rows.clear()
			edges.clear()
			gifts = ev.has("dealers")
			lost_at = -1
			watch = SectorWatch.new()
			work = SectorWork.new()
			if tasks:
				tasks.clear()
			if ev.get("sectors") is Dictionary:
				_take_list(ev.sectors)
			if ev.get("war") is Dictionary:
				_take_war(ev.war)
			for a: Dictionary in ev.get("assaults", []):
				_take_fight(a)
			if ev.get("jobs") is Dictionary:
				for b: Dictionary in ev.jobs.get("beliefs", []):
					_take_belief(b)
			war_changed.emit()
		"sectors":
			_news = true
			_take_list(ev)
			war_changed.emit()
		"war":
			_news = true
			_take_war(ev)
			if ev.get("why") in ["won", "lost"]:
				watch.said.append({"title": "war.won" if ev.why == "won" else "war.homeLost", "mood": "win" if ev.why == "won" else "bad", "id": ""})
			war_changed.emit()
		"sector":
			if fights.keeps(ev, _server_time()):
				return
			var s := _take_row(ev.row)
			if s:
				_news = true
				_take_stage(s, ev.get("stage"))
				changed.emit(s.id)
		"belief":
			_take_belief(ev)
		"route":
			_take_route(ev)
		"report":
			var s: Sector = rows.get(str(ev.get("weak", "")))
			if s:
				s.weak = s.st == "held"
				changed.emit(s.id)
		"siege", "assault_end":
			var s := _take_fight(ev)
			if s:
				_news = true
				if ev.t == "assault_end" and ev.get("why") == "feint":
					s.feint = true
					watch.said.append({"title": "war.feint", "mood": "win", "id": s.id, "near": true})
				elif s.alone:
					watch.said.append({"title": "war.squad" if ev.why == "lives" else "war.alone", "mood": "bad", "id": s.id, "near": true}.merged({"sub": "war.alone"} if ev.why == "lives" else {}))
				changed.emit(s.id)


## The live fight of a sector. `idle` = it goes on as numbers: nothing of it stays; `why` = lives or time: the players lost it.
func _take_fight(ev: Dictionary) -> Sector:
	var s: Sector = rows.get(str(ev.get("sec", "")))
	if s:
		s.fight = ev if ev.get("st") in ["prep", "wave", "rest"] else {}
		s.fight_until = _end(ev.get("next"))
		s.feint = s.feint or ev.get("kind") == "feint"      # the server says it at the first hand
		s.alone = ev.get("st") == "idle" and ev.get("why") in ["lives", "time"]
	return s


## The link is gone: the last picture stays, but its clocks stand.
func lose() -> void:
	if rows and lost_at < 0:
		lost_at = clock.call()


func now() -> int:
	return lost_at if lost_at >= 0 else clock.call()


func _take_belief(ev: Dictionary) -> void:
	var s: Sector = rows.get(str(ev.s))
	if s:
		s.belief = ev.v if ev.v in ["few", "many", "deaf"] else ""
		s.belief_until = _end(ev.get("left")) if s.belief in ["few", "many"] else 0
		changed.emit(s.id)


func _end(left: Variant) -> int:
	return now() + int(float(left) * 1000.0) if left != null and float(left) > 0.0 else 0


static func _point(p: Array) -> Vector2:
	return Vector2(p[0], p[1])


func _take_list(data: Dictionary) -> void:
	var was := rows.duplicate()
	rows.clear()
	edges.clear()
	for d: Dictionary in data.list:
		var s: Sector = was.get(d.id, Sector.new())      # another language: the state stays
		s.id = d.id
		s.name = d.name
		s.seed = _point(d.seed)
		s.level = int(d.level)
		s.gate = d.get("gate", false)
		s.sp = Vector3(d.sp.p[0], d.sp.p[1], d.sp.p[2])
		s.yaw = d.sp.get("yaw", 0.0)
		s.breach = d.get("breach", [])
		s.near.assign(d.near.map(func(n: Array) -> String: return n[0]))
		s.poly = PackedVector2Array(d.poly.map(_point))
		s.gives = d.get("gives", [])
		s.live = s.id in data.get("m1", [])
		rows[s.id] = s
	for e: Array in data.get("edges", []):
		edges.append([e[0], e[1], PackedVector2Array(e[2].map(_point))])


func _take_war(war: Dictionary) -> void:
	number = int(war.get("n", 0))
	peace_until = _end(war.get("peace"))
	if war.has("rows"):
		for id in rows:
			rows[id].cut = false
			rows[id].via.clear()
			rows[id].weak = false
	for r: Dictionary in war.get("routes", []):
		_take_route(r)
	stand_until = _end(war.get("stand"))
	var stages := {}
	for a: Array in war.get("stages", []):
		stages[a[0]] = a[1]
	for row: Array in war.get("rows", []):
		if fights.keeps({"t": "sector", "row": row, "stage": stages.get(row[0])}, _server_time()):
			row = row.duplicate()
			row[1] = "assault"
			row[4] = 0
		var s := _take_row(row)
		if s:
			_take_stage(s, stages.get(s.id), true)


func _take_route(ev: Dictionary) -> void:
	var s: Sector = rows.get(str(ev.get("s", "")))
	if s:
		s.cut = not ev.ok
		s.via.assign([] if ev.ok else ev.get("via", []))
		changed.emit(s.id)


func _server_time() -> float:
	var time: Variant = _net.get("time") if _net else null
	return time if time is float else INF


## Each frame, from `battles`: the rows whose fight is over now.
func tell_due() -> void:
	for ev in fights.due(_server_time()):
		take(ev)


func _take_row(row: Array) -> Sector:
	var s: Sector = rows.get(row[0])
	if s == null:
		return null
	s.st = row[1]
	s.weak = s.weak and s.st == "held"
	s.alone = s.alone and s.st == "assault"
	s.feint = s.feint and s.st != "threatened"
	s.strength = int(row[2])
	s.defence = int(row[3])
	s.until = _end(row[4])
	s.src = row[5] if row[5] is String else ""
	s.by = int(row[6])
	s.squad = int(row[8]) if row.size() > 9 else -1
	s.hurt = int(row[9]) if row.size() > 9 else 0
	s.safe_at = UNKNOWN if row.size() < 8 else NEVER if float(row[7]) < 0.0 else now() + int(float(row[7]) * 1000.0)
	return s


## `late` = the page did not see the start of this stage: nobody knows how many zombies it had.
func _take_stage(s: Sector, stage: Variant, late := false) -> void:
	var before := s.stage
	var was := int(s.stage.get("n", 0))
	s.stage = stage if stage is Dictionary and int(stage.n) > 0 else {}
	var n := int(s.stage.get("n", 0))
	if n == 3 and was != 3:
		s.worked = SectorTask.won(before, s.gate_near)
	elif n < 3:
		s.worked = ""
	if was != n:
		s.gate_near = INF
	var task := SectorTask.of(s)
	if not late and task.get("failed", false) and not SectorTask.of_stage(before).get("failed", false):
		watch.said.append({"title": "task.dead", "sub": "war.shut", "mood": "bad", "id": s.id, "near": true})
	if tasks:
		tasks.take(s, s.worked)
	s.stage_at = now()
	s.stage_until = _end(s.stage.get("left"))
	s.wait_until = _end(s.stage.get("wait"))
	var here := int(s.stage.get("zombies", 0))
	s.stage_most = (0 if late else here) if n != was else maxi(s.stage_most, here) if s.stage_most else 0
	s.ready = s.ready and n == 3 and s.stage_until > 0


# ---------------------------------------------------------------- what the maps and the HUD ask

func row(id: String) -> Sector:
	return rows.get(id)


## The part of its price that a wall costs at this place.
func wall_part(at: Vector3) -> float:
	for id: String in [sector_at(at), WALL_FROM]:
		var s: Sector = rows.get(id)
		if s == null or not s.ours() or s.cut:
			return 1.0
	return WALL_PART


## The sector of a place: the nearest seed, as on the server. "" = no data.
func sector_at(at: Vector3) -> String:
	var best := ""
	var least := INF
	for id in rows:
		var d := rows[id].seed.distance_squared_to(Vector2(at.x, at.z))
		if d < least:
			least = d
			best = id
	return best


## s to `until` of a sector, 0 = open or over.
func left(until: int) -> float:
	return maxf(0.0, (until - now()) / 1000.0) if until else 0.0


func is_safe(s: Sector) -> bool:
	return s.ours() and s.safe_at >= 0 and s.safe_at <= now()


## People on the water tower see the attack on `s` 30 s earlier.
func looked_out(s: Sector) -> bool:
	return gifts and s.near.any(func(id: String) -> bool: return rows.has(id) and rows[id].st == "free" and "lookout" in rows[id].gives)


## The borders between our land and theirs: [our id, their id, points].
func front() -> Array[Array]:
	var out: Array[Array] = []
	for e in edges:
		var a: Sector = rows.get(e[0])
		var b: Sector = rows.get(e[1])
		if a and b and a.ours() != b.ours():
			out.append([a.id, b.id, e[2]] if a.ours() else [b.id, a.id, e[2]])
	return out


## "" = players can take a held sector back, "behind" = it has no free neighbour, "later" = its fights cannot be played yet.
func barred(s: Sector) -> String:
	if not s.live:
		return "later"
	return "" if s.near.any(func(id: String) -> bool: return rows.has(id) and rows[id].ours()) else "behind"


## The fights and warnings for the rim of the minimap, the nearest first.
func urgent(own: Vector2) -> Array[Sector]:
	var out: Array[Sector] = []
	for id in rows:
		if rows[id].st in FIGHTS:
			out.append(rows[id])
	out.sort_custom(func(a: Sector, b: Sector) -> bool: return a.at().distance_squared_to(own) < b.at().distance_squared_to(own))
	return out.slice(0, RIM)


## {far (m), walk, drive (s)} to the strongpoint of `s`.
static func travel(from: Vector2, s: Sector) -> Dictionary:
	var far := from.distance_to(s.at())
	return {"far": far, "walk": far * WAY / WALK, "drive": far * WAY / DRIVE}


static func minutes(s: float) -> String:
	var n := ceili(s)
	return "%d:%02d" % [n / 60, n % 60]


## A long time in hours and minutes, a short one as `minutes`.
static func span(s: float) -> String:
	return minutes(s) if s < 3600.0 else I18n.text("war.hours", {"h": int(s) / 3600, "m": int(s) % 3600 / 60})


## The survivors of this page by their number.
func folk() -> Dictionary:
	var module := _world.module(&"folk") if _world else null
	return module.all if module else {}


## Survivor `id` waits for a player who leads him.
func leads(id: int) -> bool:
	for s: Sector in rows.values():
		if int(s.stage.get("n", 0)) == 2 and SectorTask.of(s).get("folk", []).any(func(f: Variant) -> bool: return int(f) == id):
			return true
	return false


## The places of the tasks for the maps.
func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var feet := _world.player.position if _world else Vector3.ZERO
	for s: Sector in rows.values():
		for p: Array in SectorTask.state(s, feet, folk()).get("points", []) if s.stage else []:
			out.append({"kind": "goal", "x": p[1].x, "z": p[1].z, "name": I18n.text("task.at.%s" % p[0])})
	return out


## The survivors who stand at the strongpoint; far from it the number of the server; −1 = none is known there.
func _guards(s: Sector) -> int:
	var folk := _world.module(&"folk")
	if folk == null:
		return -1
	var known := 0
	var stand := 0
	for n: Survivor in folk.all.values():
		if n.position.distance_to(s.sp) < GUARDS:
			known += 1
			stand += int(not n.state in ["down", "dead"])
	return stand if known else s.squad


func stats() -> Dictionary:
	return {"here": watch.here, "shown": _shown, "stages": rows.values().filter(func(s: Sector) -> bool: return not s.stage.is_empty()).map(func(s: Sector) -> Array: return [s.id, s.stage])}


# ---------------------------------------------------------------- the work for a sector

func _sound(title: String, at: Variant, level := 1.0) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, level)


## What the use key does here for a sector: it shuts a hole, or raises the flare.
func usable(_from: Vector3, _to: Vector3) -> Dictionary:
	var feet := _world.player.position
	var job := SectorWork.at(self, feet)
	if job.is_empty():
		return {}
	var vehicles := _world.module(&"vehicles")
	if job.hole < 0 and vehicles and vehicles.seats.in_reach() >= 0:      # the key gets into the vehicle beside him
		return {}
	if job.hole == SectorWork.READY:
		var said := I18n.text("war.ready")
		return {"rank": UseKey.REST, "dist": 0.0, "parts": [&"check", said], "text": said, "use": _say_ready.bind(rows[job.id])}
	var flare: bool = job.hole == SectorWork.FLARE
	var pump: bool = job.hole >= SectorTask.SWITCH
	var text := I18n.text("war.raise" if flare else "task.switch" if pump else "war.dig")
	if work.held == job:
		text += " %d%%" % roundi(100.0 * SectorWork.part(self, job))
	return {"rank": UseKey.REST if flare else UseKey.HOLE, "dist": 0.0, "parts": [&"flare" if flare else &"panel" if pump else &"holeShut", text], "text": text, "use": func() -> void: work.press(self, feet)}


func _work(delta: float) -> void:
	if work.held.is_empty():
		return
	var player := _world.player
	var down: bool = player.can_act() and player.on_foot() and (Input.is_action_pressed("use") or player.keys.get(&"use", false))
	var ev := work.step(self, player.position, down, delta)
	if ev:
		_net.send(ev)
		if ev.t == "dig" and now() >= _dug_at:
			_dug_at = now() + 1400
			_sound("light_click" if ev.hole >= SectorTask.SWITCH else "z_dig", player.position, 0.5)


func _say_ready(s: Sector) -> void:
	s.ready = true
	_news = true
	_net.send({"t": "ready", "sector": s.id})
	_sound("ui_click", null)


# ---------------------------------------------------------------- each frame: the block of the HUD, the titles, the sounds

func _process(delta: float) -> void:
	if _world == null:
		return
	_work(delta)
	if tasks:
		tasks.step(delta, _world.player.camera.global_position, rows)
	var hud := _world.module(&"hud")
	if hud == null or hud.get("sector") == null:
		return
	var block: SectorHud = hud.sector
	if rows.is_empty():      # a new link to a server without a front takes the old block away
		if block.visible:
			block.show_state({})
		block.marks.visible = false
		return
	var feet := _world.player.position
	var t: int = clock.call()
	if _news or t >= _next_look:
		_news = false
		_next_look = t + LOOK
		_look(hud, block, feet, t)
	block.turn(feet, _world.player.camera.global_rotation.y)
	var points: Array = _shown.get("points", []) if block.visible else []
	var map := _world.module(&"map")
	if marks and not hud.away() and not (map and map.get("world_shown")):
		points = points + marks
	if points or block.marks.visible:
		var parts: Array[Rect2] = []
		if points:
			parts = hud.areas()
		block.marks.show_points(points, _world.player.camera, parts)


func _look(hud: Node, block: SectorHud, feet: Vector3, t: int) -> void:
	_shown = {}
	if lost_at < 0 or t - lost_at < 5000:
		_shown = watch.look(self, feet, hud.siege.visible, Options.opts.farWarn)
		if _shown.get("kind") == "assault":
			_shown.people = _guards(rows[_shown.id])
	var ends := watch.said.any(func(x: Dictionary) -> bool: return x.get("id") == "")      # of the war: no title of a sector replaces it
	for said in watch.said:
		if said.has("sound"):
			var audio := _world.module(&"audio")
			if audio:
				audio.play(said.sound, null, said.level, 0.0, null, said.rate)
		elif said.id == "" or not ends and (not said.get("near", false) or watch.takes_part(rows[said.id], Vector2(feet.x, feet.z))):
			hud.title(I18n.text(said.title, said.get("with", {})), said.mood, I18n.text(said.sub, said.get("with", {})) if said.has("sub") else rows[said.id].name if said.id else "")
	watch.said.clear()
	var map := _world.module(&"map")
	if hud.away() or map and map.get("world_shown"):
		_shown = {}
	var vehicles := _world.module(&"vehicles")
	var seats: Object = vehicles.get("seats") if vehicles else null
	block.narrow = seats != null and vehicles.seated() and seats.view != "fp"
	block.show_state(_shown)
