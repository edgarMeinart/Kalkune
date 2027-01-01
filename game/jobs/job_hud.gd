class_name JobHud
extends RefCounted
## What the professions show on the screen: the key of the tool with its charges, the ring of the work, and small pictures in the world: the job over the friends near by, the wounds of a
## squad for the feldsher, the lamps of a panel for the electrician.

const FRIENDS := 30.0              ## m
const SIDE := 34.0                 ## px of a picture over a head
const THINGS := 12.0               ## m: what stands in the grass shows its picture so near

var _world: World
var _jobs: Node3D
var _hud: Node
var _row := HBoxContainer.new()
var _marks := Control.new()
var _ring: Ring
var _ring_of := ""
var _shown := []
var _draws: Array[Array] = []      ## [picture, place on the screen, px, part of a bar or −1]


func open(world: World, jobs: Node3D, hud: Node) -> void:
	_world = world
	_jobs = jobs
	_hud = hud
	_row.visible = false
	hud._dock(_row, Vector2(1, 1), Vector2(-490, -238), Vector2(1, 1), 10)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.draw.connect(_draw)
	hud.under(_marks)


func rest() -> void:
	if _hud and (_row.visible or _draws):
		_row.visible = false
		_draws.clear()
		_marks.queue_redraw()
		_end_ring()


func step(aim: Dictionary) -> void:
	if _hud == null:
		return
	var on: bool = _jobs.job != "" and _world.module(&"weapons").alive and _world.module(&"weapons").seat().is_empty()
	_hud.bottle_icon = "tin" if _jobs.is_job("walker") else "bottle"
	_show_row(on)
	_show_work()
	if on and aim.get("k", "") in ["bag", "lift", "fuse"] and not _ring:
		var key: String = "job.do.fuse%s" % ("On" if aim.on else "Off") if aim.k == "fuse" else "job.do.%s" % aim.k
		_hud.offer(&"tool", JobBook.tool_icon(aim.k), "", I18n.text(key))
	_draws.clear()
	var view := _world.player.camera
	if view and on:
		_friends(view)
		if _jobs.is_job("feldsher"):
			_wounds(view)
		elif _jobs.is_job("electrician"):
			_lamps(view)
	elif view:
		_friends(view)
	if view:
		_things(view)
		_raised(view)
	_marks.queue_redraw()


## The seconds until the next charge can be had.
func _wait() -> int:
	var now := Time.get_ticks_msec()
	var best := -1
	for at: int in _jobs.back:
		var s := maxi(0, ceili((at - now) / 1000.0))
		best = s if best < 0 else mini(best, s)
	return best


func _show_row(on: bool) -> void:
	_row.visible = on
	if not on:
		return
	# on the left of the grenades, whose row has another width with each kind
	var beside: Control = _hud._nades
	if beside.visible:
		_row.position = beside.position + Vector2(-_row.size.x * _row.scale.x - 30.0 * beside.scale.x, (beside.size.y * beside.scale.y - _row.size.y * _row.scale.y) / 2.0)
	var wait := _wait()
	var fires: bool = _jobs.has_spec("signalman") and _jobs.things.waits(_world.module(&"net").my_id)
	var now := [_jobs.job, _jobs.spec, _jobs.charges, wait, fires, Binds.action_label(&"tool"), Binds.action_label(&"detonate")]
	if now == _shown:
		return
	_shown = now
	var tool: String = JobBook.tool_icon(JobBook.row(_jobs.job).tool)
	var row: Array = []
	if fires:
		row.append_array([Glyphs.keycap(Binds.action_label(&"detonate"), 20, Glyphs.CREAM, true), Glyphs.icon("boom", 40)])
	if wait == 0:
		row.append(Glyphs.icon("shop", 34))      # a charge waits for him there
	elif wait > 0:
		row.append({"text": "%d:%02d" % [wait / 60, wait % 60]})
	row.append_array([Glyphs.keycap(Binds.action_label(&"tool"), 20, Glyphs.CREAM, true), Glyphs.icon(tool, 50, "" if _jobs.charges else "dim"), str(_jobs.charges)])
	Glyphs.fill(_row, row, 34, 34, 34, true, 800)


func _show_work() -> void:
	var net := _world.module(&"net")
	var w: Object = _jobs.works.get(net.my_id) if net else null
	if w == null:
		return _end_ring()
	if _ring == null or _ring_of != w.k:
		_end_ring()
		_ring = Ring.make(110, JobBook.tool_icon(w.k))
		_ring_of = w.k
		_marks.add_child(_ring)
	_ring.position = _marks.size / 2.0 - _ring.size / 2.0 + Vector2(0, 110)
	_ring.part = (Time.get_ticks_msec() - w.from) / (w.seconds * 1000.0)


func _end_ring() -> void:
	if _ring:
		_ring.queue_free()
		_ring = null


# ---------------------------------------------------------------- over the heads

func _place(camera: Camera3D, at: Vector3) -> Vector2:
	var p := camera.global_transform.affine_inverse() * at
	if p.z > -0.3:
		return Vector2.INF
	var per_m := _marks.size.y / (2.0 * -p.z * tan(deg_to_rad(camera.fov) / 2.0))
	return _marks.size / 2.0 + Vector2(p.x, -p.y) * per_m


func _put(camera: Camera3D, picture: String, at: Vector3, side: float, part := -1.0) -> void:
	var place := _place(camera, at)
	if place.is_finite() and Rect2(Vector2.ZERO, _marks.size).has_point(place):
		_draws.append([picture, place, side, part])


func _friends(camera: Camera3D) -> void:
	var players := _world.module(&"players")
	var eye := camera.global_position
	for id: int in _jobs.jobs:
		var p: RemotePlayer = players.get_player(id) if players else null
		if p == null or not p.alive or p.position.distance_to(eye) > FRIENDS:
			continue
		var w: Object = _jobs.works.get(id)
		var head := p.position + Vector3(0, 1.45 if w else 1.75 if p.crouched else 2.2, 0)
		if _world.touch(eye, head):
			continue
		_put(camera, JobBook.icon(_jobs.jobs[id][0]), head, SIDE)
		if w:
			_put(camera, JobBook.tool_icon(w.k), head + Vector3(0, 0.3, 0), SIDE * 1.3, (Time.get_ticks_msec() - w.from) / (w.seconds * 1000.0))


## The bandages that the feldshers raised: all see them, also through the walls.
func _raised(camera: Camera3D) -> void:
	var folk := _world.module(&"folk")
	for id: int in _jobs.raised.keys():
		var n: Survivor = folk.all.get(id) if folk else null
		if n == null or n.hp >= n.most or n.state == "dead" or Time.get_ticks_msec() > _jobs.raised[id]:
			_jobs.raised.erase(id)
		else:
			_put(camera, "dressing", n.position + Vector3(0, 0.9 if n.state == "down" else 2.1, 0), SIDE * 1.5, clampf(n.hp / n.most, 0.0, 1.0))


func _things(camera: Camera3D) -> void:
	for id: int in _jobs.things.all:
		var n: Object = _jobs.things.all[id]
		if n.k != "fuse" and n.at.distance_to(camera.global_position) < THINGS:
			_put(camera, JobBook.tool_icon(n.k), n.at + Vector3(0, 0.35, 0), SIDE * 0.8)


func _wounds(camera: Camera3D) -> void:
	var folk := _world.module(&"folk")
	for id: int in folk.all if folk else {}:
		var n: Survivor = folk.all[id]
		if n.hp < n.most and n.state not in ["dead", "ride"] and n.position.distance_to(camera.global_position) < _jobs.WOUNDS:
			_put(camera, "dressing", n.position + Vector3(0, 0.5 if n.state == "down" else 1.35, 0), SIDE, clampf(n.hp / n.most, 0.0, 1.0))


func _lamps(camera: Camera3D) -> void:
	var lamps := _world.module(&"lamps")
	if lamps == null:
		return
	var eye := camera.global_position
	var panel: Object = null
	var least: float = _jobs.LAMPS
	for p in lamps.panels:
		var d: float = p.pos.distance_to(eye)
		if d < least and not p.gone:
			least = d
			panel = p
	if panel:
		_put(camera, "fuse", panel.pos, SIDE)
		for l in lamps.circuit(panel.pos, float(_jobs.rules.fuse.stair), true):
			_put(camera, "lamp", l.at, SIDE * 0.7)


func _draw() -> void:
	for d in _draws:
		Glyphs.stamp(_marks, d[0], d[1], d[2])
		if d[3] >= 0.0:
			var at: Vector2 = d[1] + Vector2(-d[2] / 2.0, d[2] * 0.62)
			_marks.draw_rect(Rect2(at - Vector2(2, 2), Vector2(d[2] + 4, 9)), Color(0, 0, 0, 0.6))
			_marks.draw_rect(Rect2(at, Vector2(d[2] * d[3], 5)), Glyphs.BRASS)
