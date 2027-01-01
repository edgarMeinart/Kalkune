extends "res://tests/vehicle_stage.gd"
## The tractors, old cars and lorries that stand about in the land: `cpark`, `cparkoff`, `cplace`, `cfuel`, and the numbers of their kinds.

const HOME := [80.0, 0.0, 250.0, 0.0]


func _row(c: int, kind: int, at: Array, more := {}) -> Dictionary:
	var seats := []
	seats.resize([5, 8, 2, 5, 6, 6, 5, 5, 5, 5, 5, 5][kind])
	seats.fill(0)
	return {"t": "cpark", "c": c, "kind": kind, "home": at, "p": [at[0], 0.02, at[2]], "q": [0, 0, 0, 1], "seats": seats, "auth": 0, "hp": 500, "flat": 0, "glass": 0, "st": 0, "left": 0,
		"lost": 0, "dents": [], "over": -1, "flood": 0, "deep": false, "arms": [], "paint": "2f62a3"}.merged(more, true)


## Drives with the full pedal for `s` seconds. Returns km/h.
func _drives(v: Vehicle, s: float) -> float:
	v.set_keys(1.0, 0.0, 0.0, 0.0, false)
	v.body.driven = true
	await _pass(s)
	return Ground.kmh(v.body)


func test_each_kind_has_its_numbers_and_drives() -> bool:
	await _join()
	var c: int = _v.list.size()
	# the kind, its seats, km/h after 12 s: at least and at most
	for plan: Array in [[2, 2, 25.0, 36.0], [3, 5, 60.0, 150.0], [4, 6, 40.0, 100.0], [5, 6, 30.0, 90.0],
			[6, 5, 60.0, 150.0], [7, 5, 50.0, 130.0], [8, 5, 60.0, 145.0], [9, 5, 45.0, 120.0], [10, 5, 70.0, 180.0], [11, 5, 60.0, 160.0]]:
		var id: int = plan[0]
		_net.event.emit(_row(c, id, HOME, {"auth": 7}))
		for i in 200:
			if _v.has_vehicle(c) and _v.list[c].kind.id == id:
				break
			await _pass(0.05)
		var v: Vehicle = _v.list[c]
		t.equal([v.kind.id, v.seats.size(), v.kind.seats.size(), v.kind.seat_names.size(), v.kind.wheels.size()], [id, plan[1], plan[1], plan[1], 4], "kind %d" % id)
		await _pass(1.5)
		t.check(absf(v.position.y) < 0.12 and v.basis.y.y > 0.99, "kind %d stands on its wheels: %.3f m, up %.3f" % [id, v.position.y, v.basis.y.y])
		v.set_seat(0, 7)
		var fast := await _drives(v, 12.0)
		t.check(fast > plan[2] and fast < plan[3], "kind %d: %.0f km/h" % [id, fast])
		t.check(v.basis.y.y > 0.97 and v.body.engine_on, "kind %d: upright, the engine runs" % id)
		v.set_seat(0, 0)
		_net.event.emit({"t": "cparkoff", "c": c})
		t.check(v.off and not v.visible, "kind %d is gone" % id)
	return true


func test_a_number_comes_again_as_another_kind() -> bool:
	await _join()
	var c: int = _v.list.size()
	_net.event.emit({"t": "cbase", "c": c, "home": HOME, "paint": "2f5d8a"})
	_net.event.emit({"t": "cbaseoff", "c": c})
	_net.event.emit(_row(c, 2, HOME))
	# the model can still load: what comes now must wait for it
	_net.event.emit({"t": "seat", "c": c, "s": 0, "id": 9})
	await _pass(1.5)
	t.equal([_v.list[c].kind.id, _v.list[c].seats[0]], [2, 9], "the tractor, with its driver")
	_net.event.emit({"t": "cparkoff", "c": c})
	_net.event.emit({"t": "cbase", "c": c, "home": HOME, "paint": "2f5d8a"})
	await _pass(0.2)
	t.equal([_v.list[c].kind.id, _v.list[c].visible], [0, true], "and a Moskvich of a base again")
	return true


func test_a_later_page_waits_for_the_model() -> bool:
	await _join()
	_v.models.cars.erase(4)
	_v._loading.erase(4)
	var row := _row(5, 4, HOME, {"seats": [9, 0, 0, 0, 0, 0], "hp": 300, "fuel": 20.0})
	row.erase("t")
	_net.event.emit({"t": "welcome", "id": 7, "cars": [], "parked": [row], "places": [[HOME[0], HOME[2]]]})
	_net.event.emit({"t": "cdmg", "c": 5, "hp": 250, "flat": 1, "glass": 0, "by": 0})
	await _pass(1.5)
	var v: Vehicle = _v.list[5]
	t.equal([v.kind.id, v.off, v.seats[0], v.hp, v.flat, v.fuel], [4, false, 9, 250.0, 1, 20.0], "the van as the server has it")
	return true


func test_without_fuel_the_engine_stops() -> bool:
	await _join()
	var c: int = _v.list.size()
	_net.event.emit(_row(c, 3, HOME, {"auth": 7, "fuel": 60.0}))
	await _pass(1.5)
	var v: Vehicle = _v.list[c]
	v.set_seat(0, 7)
	t.check(await _drives(v, 2.0) > 10.0, "it drives")
	_net.event.emit({"t": "cfuel", "c": c, "v": 0.0})
	await _pass(0.3)
	t.check(not v.body.engine_on, "the tank is empty")
	v.set_keys(0.0, 0.0, 1.0, 0.0, true)
	await _pass(4.0)
	v.set_seat(0, 0)
	await _pass(0.5)
	t.equal(_v.work.what(c), VehicleWork.Act.ENGINE, "hands can pour in a canister")
	_net.event.emit({"t": "cfuel", "c": c, "v": 300.0})
	t.check(not v.broken(), "and it runs again")
	return true
