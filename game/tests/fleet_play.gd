extends "res://tests/app_play.gd"
## Two players at the parked vehicles of the land on a server of this computer (tools/fleet_play.mjs starts it). Besides the parameters of app_play.gd:
##   at=<x>,<z>[;<x>,<z>…]   the places of the vehicles, one after the other: he goes there, takes the driver's seat and drives for 8 s
##   look=1                  he only stands there and watches
## The lines `play: {"c", "kind", "driver", "moved", "kmh", "thing"}` tell what this page sees of the vehicle at the place.

const DRIVE_S := 8.0
const WAIT_S := 60.0

var _places: Array[Vector2] = []
var _runs := false


func _frame() -> void:
	super()
	if _began and not _runs and _opt.has("at"):
		_runs = true
		for pair in String(_opt.at).split(";"):
			_places.append(Vector2(float(pair.get_slice(",", 0)), float(pair.get_slice(",", 1))))
		_go()


## The parked vehicle whose home is at `p`.
func _parked(p: Vector2) -> Node3D:
	for v: Node3D in _world.module(&"vehicles").list:
		if v.base and not v.off and Vector2(v.home[0], v.home[2]).distance_to(p) < 1.0:
			return v
	return null


func _until(done: Callable, s: float) -> bool:
	var end := Time.get_ticks_msec() + s * 1000.0
	while not done.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _go() -> void:
	var vehicles: Node = _world.module(&"vehicles")
	var territory: Node = _world.module(&"territory")
	var player: Node3D = _world.player
	for p in _places:
		player.place(Vector3(p.x + 4.0, 60.0, p.y + 4.0), 0.0)
		player.flies = true                    # until the ground is there
		var ready := func() -> bool: return territory.ready_at(p.x, p.y) and _parked(p) != null and vehicles.ground_ready(_parked(p).position)
		if not await _until(ready, WAIT_S):
			_say({"fault": "no vehicle at %s" % p, "ready": territory.ready_at(p.x, p.y), "at": str(player.position), "alive": _net.alive, "sent": str(Vector3(_net._sent.decode_s32(1), _net._sent.decode_s32(5), _net._sent.decode_s32(9)) / 100.0), "places": territory.things.places.size(), "late": vehicles._late.size(), "list": vehicles.list.size(), "off": vehicles.list.filter(func(v: Node3D) -> bool: return v.off).size()})
			continue
		var v := _parked(p)
		player.flies = false
		player.place(v.position + v.basis.x * -(v.kind.half.x + 1.2) + Vector3.UP * 0.4, 0.0)
		await create_timer(3.0).timeout
		var start := v.position
		var things: Object = territory.things
		var hidden: bool = things.places.any(func(q: Vector2) -> bool: return q.distance_to(p) < 1.0)
		_say({"stands": v.c, "kind": v.kind.id, "hp": v.hp, "up": snappedf(v.basis.y.y, 0.01), "over": snappedf(v.position.y - vehicles.ground_at(v.position.x, v.position.z, v.position.y + 1.0), 0.01), "thing": not hidden, "gone": things._hidden.size()})
		if _opt.has("look"):
			for i in (40 if p == _places[0] else 30):
				await create_timer(1.0).timeout
				if v.seats[0] or i == 0:
					_say({"c": v.c, "kind": v.kind.id, "driver": v.seats[0], "moved": snappedf(v.position.distance_to(start), 0.1), "kmh": snappedf(v.velocity.length() * 3.6, 0.1), "mine": v.is_mine()})
			continue
		_net.send({"t": "sit", "c": v.c, "s": 0})
		if not await _until(func() -> bool: return v.seats[0] == _net.my_id, 5.0):
			_say({"fault": "no seat in %d" % v.c})
			continue
		vehicles.seats.keys[&"forward"] = true
		var top := 0.0
		for i in int(DRIVE_S * 4.0):
			await create_timer(0.25).timeout
			top = maxf(top, v.hud().kmh)
			if i == int(DRIVE_S * 2.0):
				await _picture(v)
		_say({"drove": v.c, "kind": v.kind.id, "moved": snappedf(v.position.distance_to(start), 0.1), "top": snappedf(top, 0.1), "gear": v.hud().gear, "up": snappedf(v.basis.y.y, 0.01), "broken": v.broken()})
		vehicles.seats.keys.clear()
		await create_timer(2.0).timeout
		_net.send({"t": "unsit"})
		await create_timer(2.0).timeout
	_say({"finished": true})


func _picture(v: Node3D) -> void:
	if not _opt.has("shot") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%d.png" % [_opt.shot, v.kind.id])
