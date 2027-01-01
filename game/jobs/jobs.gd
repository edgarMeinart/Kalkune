extends Node3D
## The professions in the game (#311, docs/modules.md "The professions"): the key of the tool, its charges, the work of the hands, what the tools leave on the map, and what
## a profession shows its player. The server has the charges, the time of the work and every effect (`welcome.jobs`); without it the module is off.

const EYE_R := 2.5                 ## m: what the hands reach
const FLAT := 0.6                  ## of the normal of the ground
const WOUNDS := 15.0               ## m: the feldsher sees the wounds of a squad
const LAMPS := 8.0                 ## m to a panel: the electrician sees its lamps
const POST := 3.2                  ## m from the foot of a lamp post to a place below its lamp
const TRACK_EVERY := 0.5           ## s

## What the page tells of the others.
class Work:
	var k := ""
	var at := Vector3.ZERO
	var from := 0                  ## ms
	var seconds := 1.0

var rules := {}                    ## of the server, {} = it has no professions
var job := ""                      ## of the own player
var spec := ""
var charges := 0
var back: Array = []               ## ms of the clock of this page when the other charges are ready at a supply point
var stamps := 0
var jobs: Dictionary[int, Array] = {}        ## player -> [profession, specialization]
var works: Dictionary[int, Work] = {}        ## who works now, the own player too
var things: JobThings
var outfits := JobOutfits.new()
var raised: Dictionary[int, int] = {}        ## person of a squad -> ms: a feldsher shows him to all until then
var hands: JobHands

var _world: World
var _combat: Combat
var _net: Node
var _hud := JobHud.new()
var _holds := false                ## the key of the tool is down
var _asked := {}                   ## what the own hands began, until the server answers
var _track_in := 0.0
var _aim := {}
var _aim_in := 0.0


func setup(world: World) -> void:
	_world = world
	_combat = world.module(&"weapons")
	_net = world.module(&"net")
	things = JobThings.new(world, _combat)
	add_child(things)
	world.built.connect(func() -> void:
		var hud := world.module(&"hud")
		if hud:
			_hud.open(world, self, hud), CONNECT_ONE_SHOT)
	_load()
	if _net:
		_net.event.connect(take)
		_net.closed.connect(func(_reason: String) -> void: clear())


func _load() -> void:
	await Files.turn(&"gear")
	var data: PackedByteArray = await Files.fetch("models/job_kit.glb", Files.FLAT)
	if _combat and data:
		_combat.models.add_file("job_kit", data)
		things.dress()
	var players := _world.module(&"players")
	if players:
		await outfits.load_all(get_tree(), players.bodies)
	Files.over(&"gear")


func clear() -> void:
	rules = {}
	jobs.clear()
	works.clear()
	raised.clear()
	things.clear()
	_holds = false
	_asked = {}


# ---------------------------------------------------------------- for the other modules

func is_job(id: String) -> bool:
	return rules and job == id


func has_spec(id: String) -> bool:
	return rules and spec == id


## The searchlight of an electrician shines at `p`.
func lit_at(p: Vector3) -> bool:
	return things.lit_at(p)


## The part of its usual sight that zombie `zid` has now.
func sight_of(zid: int) -> float:
	return things.sight_of(zid)


## The wounded one of a squad whom a feldsher looks at, INF = nobody: his tag raises a bandage.
func wounded_at(eye: Vector3, way: Vector3) -> Vector3:
	var folk := _world.module(&"folk")
	var best := Vector3.INF
	var least := 0.995
	for id: int in folk.all if folk and is_job("feldsher") else {}:
		var n: Survivor = folk.all[id]
		var at := n.position + Vector3.UP * (0.3 if n.state == "down" else 1.1)
		var k := eye.direction_to(at).dot(way)
		if n.hp < n.most and n.state not in ["dead", "ride"] and k > least and _world.ray(eye, at).is_empty():
			least = k
			best = at
	return best


## The profession of player `id`, "" = none.
func job_of(id: int) -> String:
	if _net and id == _net.my_id:
		return job
	return jobs[id][0] if jobs.has(id) else ""


# ---------------------------------------------------------------- the server

func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			clear()
			var all: Variant = ev.get("jobs")
			if not all is Dictionary:
				return
			rules = all.rules
			for p: Dictionary in ev.players:
				_wears(int(p.id), p.get("job"))
			_duty(all.you)
			for e: Dictionary in all.get("things", []):
				things.add(e, rules, true)
			for h: Array in all.get("held", []):
				_hold_zombie(int(h[0]), float(h[1]))
		"joined":
			_wears(int(ev.id), ev.get("job"))
		"left":
			jobs.erase(int(ev.id))
			works.erase(int(ev.id))
		"job":
			_wears(int(ev.id), ev.get("job"))
			if _net and int(ev.id) == _net.my_id and job:
				JobBook.choose(job, spec)
				_combat.sound(&"play", ["ui_click"])
				_combat.note([{"icon": JobBook.icon(job)}, {"icon": JobBook.spec_icon(spec)}], I18n.text("job.%s" % job))
		"duty":
			_duty(ev)
		"notool":
			_asked = {}
			_stop_hands()
			if I18n.has("job.no.%s" % ev.why):      # a newer server can have another reason
				_combat.note([{"icon": JobBook.icon(job) if job else "warning", "cls": "ban"}, I18n.text("job.no.%s" % ev.why)], I18n.text("job.no.%s" % ev.why))
		"toolwork":
			var w := Work.new()
			w.k = ev.k
			w.at = Combat.vec(ev.p)
			w.from = Time.get_ticks_msec()
			w.seconds = float(ev.s)
			works[int(ev.id)] = w
			_pose(int(ev.id), true)
		"toolend":
			var id := int(ev.id)
			var w: Work = works.get(id)
			works.erase(id)
			_pose(id, false)
			if _net and id == _net.my_id:
				_asked = {}
				_stop_hands()
			if w and ev.done:
				_done(w, id)
		"jobput":
			things.add(ev, rules)
		"jobgone":
			things.remove(ev)
		"jobbang":
			things.bang(ev, rules)
		"belief":
			_believes(ev)
		"tag":
			if ev.has("f"):
				raised[int(ev.f)] = Time.get_ticks_msec() + int(float(ev.left) * 1000.0)
		"zheld":
			_hold_zombie(int(ev.z), float(ev.s))
		"ztrack":
			var quiet := _world.module(&"quiet")
			if quiet and quiet.has_method("reveal"):
				quiet.reveal(int(ev.z), float(ev.s))


func _wears(id: int, pair: Variant) -> void:
	var known: Array = JobBook.valid(str(pair[0]), str(pair[1])) if pair is Array and pair.size() == 2 else []
	if _net and id == _net.my_id:
		job = known[0] if known else ""
		spec = known[1] if known else ""
	elif known:
		jobs[id] = known
	else:
		jobs.erase(id)


func _duty(ev: Dictionary) -> void:
	charges = int(ev.n)
	back = ev.back.map(func(s: float) -> int: return Time.get_ticks_msec() + int(s * 1000.0))
	stamps = int(ev.get("stamps", 0))
	match ev.get("why", ""):
		"back":
			_combat.sound(&"play", ["weapon_pickup"])
			if job:
				_combat.note([{"icon": JobBook.tool_icon(JobBook.row(job).tool)}, "+1"], I18n.text("job.back"))
		"stamp":
			_combat.sound(&"play", ["nade_bounce_soft"])
			_combat.note([&"stamp", "%d / 29" % JobBook.stamps(stamps)], I18n.text("job.stamped"))


## The commander of the horde heard the detonators of a signalman, or he forgot them.
func _believes(ev: Dictionary) -> void:
	var sectors := _world.module(&"sectors")
	var s: Sectors.Sector = sectors.row(str(ev.s)) if sectors and ev.v != "none" else null
	if s:
		_combat.note([{"icon": "sound", "cls": "ban" if ev.v == "deaf" else ""}, s.name], "%s: %s" % [s.name, I18n.text("job.believes.%s" % ev.v)])


func _done(w: Work, id: int) -> void:
	var own: bool = _net != null and id == _net.my_id
	match w.k:
		"bag", "lift": _combat.sound(&"play", ["call_bandage", null if own else w.at])
		"fuse": _combat.sound(&"play", ["switch", w.at])


func _hold_zombie(id: int, seconds: float) -> void:
	var zombies := _world.module(&"zombies")
	var z: Zombie = zombies.all.get(id) if zombies else null
	if z:
		z.snared = Time.get_ticks_msec() + int(seconds * 1000.0)
		z.velocity = Vector3.ZERO


## The others see him kneel and work.
func _pose(id: int, on: bool) -> void:
	var players := _world.module(&"players")
	var p: RemotePlayer = players.get_player(id) if players else null
	if p:
		p.tooling = on


# ---------------------------------------------------------------- the key

func _may() -> bool:
	var player := _world.player
	return rules and job and _combat.alive and _combat._is_active() and not _combat.page_open and not _combat.wheel.open and not _combat.throw_view.active and not _combat.binoculars.busy \
		and _combat.seat().is_empty() and not player.swims and not player.on_ladder and player._vault.is_empty() and player.on_floor


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or rules.is_empty() or _combat == null:
		return
	if event.is_action(&"tool"):
		if event.is_pressed():
			_begin()
		else:
			_let_go()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"detonate") and has_spec("signalman") and things.waits(_net.my_id) and _combat.alive:
		_combat.tell({"t": "toolfire"})
		_combat.sound(&"play", ["light_click"])
		get_viewport().set_input_as_handled()


func _begin() -> void:
	if not _may():
		if rules and job == "" and _combat.alive and _combat._is_active():
			_combat.note([&"book"], I18n.text("job.none"))
		return
	var t := target()
	if t.has("no"):
		_combat.sound(&"play", ["dry_fire"])
		_combat.note([{"icon": JobBook.tool_icon(JobBook.row(job).tool), "cls": "ban"}, I18n.text("job.no.%s" % t.no)], I18n.text("job.no.%s" % t.no))
		return
	_holds = true
	_asked = t
	var ev := {"t": "tool", "k": t.k, "p": Combat.point(t.at), "yaw": snappedf(t.get("yaw", _world.player.yaw), 0.001)}
	if t.has("i"):
		ev.i = t.i
	if t.has("on"):
		ev.on = t.on
	_combat.tell(ev)
	if hands == null and _combat.hands:
		hands = JobHands.new(_combat.hands, _combat.throw_view._data)
	if hands and _combat.lent == null:
		hands.bring(_combat.models.held(JobThings.HELD[t.k]) if _combat.models.has(JobThings.HELD[t.k]) else null)
		_combat.lend(hands)


func _let_go() -> void:
	if _holds and _asked:
		_combat.tell({"t": "toolstop"})
	_holds = false
	_asked = {}
	_stop_hands()


func _stop_hands() -> void:
	if hands and hands.active:
		hands.cancel()


## What the tool would do here: {k, at, …} or {no: why}.
func target() -> Dictionary:
	if charges <= 0:
		return {"no": "none"}
	match job:
		"walker":
			return _ground("detonator")
		"poacher":
			return {"no": "prone"} if _world.player.prone and spec != "hide" else _ground("snare")
		"electrician":
			return _circuit()
		"feldsher":
			return _person()
	return {"no": "none"}


func _ground(k: String) -> Dictionary:
	var eye := _combat.view.origin
	var way := -_combat.view.basis.z
	var hit := _world.ray(eye, eye + way * EYE_R, Site.LAYER_WORLD)
	if hit.is_empty() or hit.normal.y < FLAT:
		var ahead := _world.player.global_position + Vector3(way.x, 0, way.z).normalized() * 0.8
		if _world.ray(eye, ahead + Vector3.UP * 0.4, Site.LAYER_WORLD):
			return {"no": "ground"}
		hit = _world.ray(ahead + Vector3.UP * 0.9, ahead - Vector3.UP * 0.9, Site.LAYER_WORLD)
	if hit.is_empty() or hit.normal.y < FLAT:
		return {"no": "ground"}
	var territory := _world.module(&"territory")
	if territory and territory.water_depth(hit.position) > 0.1:
		return {"no": "ground"}
	return {"k": k, "at": hit.position}


## A stair panel before him, a lamp post beside him; the power station puts up its light where there is none of them.
func _circuit() -> Dictionary:
	var lamps := _world.module(&"lamps")
	var eye := _combat.view.origin
	if lamps:
		for p in lamps.panels:
			if not p.gone and p.pos.distance_to(eye) < EYE_R and p.normal.dot(eye - p.pos) > 0.0 and eye.direction_to(p.pos).dot(-_combat.view.basis.z) > 0.6:
				return {"k": "fuse", "at": p.pos, "i": p.i, "on": not lamps.circuit_lit(p.pos, float(rules.fuse.stair), true)}
	var territory := _world.module(&"territory")
	var post: Vector3 = territory.lamp_post(_world.player.global_position, POST) if territory else Vector3.INF
	if post.is_finite():
		return {"k": "fuse", "at": _world.player.global_position + Vector3.UP * 0.9, "on": not territory.road_lit(post)}
	return _ground("lamp") if spec == "power" else {"no": "nolamp"}


## One of a squad whom he looks at; the morgue orderly lays his bait where nobody needs the bag.
func _person() -> Dictionary:
	var folk := _world.module(&"folk")
	var eye := _combat.view.origin
	var way := -_combat.view.basis.z
	var best: Survivor = null
	var least := EYE_R
	for id: int in folk.all if folk else {}:
		var n: Survivor = folk.all[id]
		var d := n.position.distance_to(_world.player.global_position)
		var lies := n.state == "down"
		if d < least and n.state not in ["dead", "ride"] and (lies or eye.direction_to(n.position + Vector3.UP).dot(way) > 0.75):
			best = n
			least = d
	if best and best.state == "down":
		return {"k": "lift", "at": best.position, "i": best.id} if spec == "ambulance" else {"no": "down"}
	if best and best.hp < best.most:
		return {"k": "bag", "at": best.position, "i": best.id}
	if spec == "morgue":
		return _ground("bait")
	return {"no": "whole" if best else "nobody"}


# ---------------------------------------------------------------- the frame

## The others wear their profession.
func _dress() -> void:
	var players := _world.module(&"players")
	for id: int in players.list if players else {}:
		var actor: Actor = players.list[id].actor
		if actor and actor.get_meta(&"job", "") != job_of(id) and outfits.dress(actor, job_of(id)):
			actor.set_meta(&"job", job_of(id))


func _process(delta: float) -> void:
	if rules.is_empty() or _combat == null or _combat.trace == null:
		_hud.rest()
		return
	things.step(delta)
	if _holds and not _may():
		_let_go()
	if _holds and _asked:
		_show_ring(_asked)
	_aim_in -= delta
	if _aim_in <= 0.0:
		_aim_in = 0.2
		_aim = target() if _may() and not _holds else {}
		_dress()
	_track(delta)
	_hud.step(_aim)


## The ring of the quiet mode at the true distance.
func _show_ring(t: Dictionary) -> void:
	var quiet := _world.module(&"quiet")
	var far := ring_of(t.k)
	if quiet and quiet.has_method("ring") and far > 0.0:
		quiet.ring(t.at, far)


func ring_of(k: String) -> float:
	match k:
		"detonator": return float(rules.detonator.knock if spec == "night" else rules.detonator.heard)
		"bait": return float(rules.bait.range)
		"lamp": return float(rules.lamp.range)
	return 0.0


## The binoculars of a poacher show where a resident looks; the tracker shows it to all.
func _track(delta: float) -> void:
	_track_in -= delta
	if _track_in > 0.0 or job != "poacher" or not _combat.binoculars.up:
		return
	_track_in = TRACK_EVERY
	var zombies := _world.module(&"zombies")
	var eye := _combat.view.origin
	var way := -_combat.view.basis.z
	var reach := float(rules.track.range)
	var wall := _world.touch(eye, eye + way * reach)
	var hit: Dictionary = zombies.hit(eye, wall.position if wall else eye + way * reach) if zombies else {}
	if hit.is_empty() or zombies.all[hit.id].act < 0:
		return
	var quiet := _world.module(&"quiet")
	if quiet and quiet.has_method("reveal"):
		quiet.reveal(hit.id, TRACK_EVERY * 2.0)
	if spec == "tracker":
		_combat.tell({"t": "track", "z": hit.id})


# ---------------------------------------------------------------- for the use key and the map

func usable(from: Vector3, to: Vector3) -> Dictionary:
	if rules.is_empty() or job != "walker" or not _combat.alive or _combat.seat():
		return {}
	var n := things.aimed(from, to, _net.my_id)
	if n == null:
		return {}
	return {"rank": UseKey.CHARGE, "dist": from.distance_to(n.at), "parts": [&"detonator"], "text": I18n.text("job.takeback"), "use": func() -> void:
		_combat.tell({"t": "toolback", "id": n.id})
		_combat._act("Take")}

