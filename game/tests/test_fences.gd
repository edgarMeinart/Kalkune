extends "res://tests/thing_course.gd"
## A vehicle drives into the fences of the streets (issue 181): the panels and posts of real rows of a tile on a flat road.

const LIGHT: Array[String] = ["picket", "sheet", "chainlink", "rail", "wire"]
const HEAVY: Array[String] = ["concrete", "wall", "brick_posts"]
const GAP := 14.0


## The fences `kinds` across the road, one behind the other.
func _fences(kinds: Array[String]) -> Dictionary:
	var rows := {}
	for i in kinds.size():
		var z := -20.0 - GAP * i
		for x in range(-3, 4):
			if x < 3:
				rows.get_or_add("yf_" + kinds[i], []).append([2.5 * x, 0.0, z, 0.0])
			rows.get_or_add("yp_" + kinds[i], []).append([2.5 * x, 0.0, z, 0.0])
	return rows


func test_the_btr_goes_through_each_fence_without_a_jump() -> bool:
	var all: Array[String] = LIGHT + HEAVY
	for kmh: float in [10.0, 30.0, 60.0]:
		var free := await course(2, {}, kmh, 20.0 + GAP * all.size())
		var run := await course(2, _fences(all), kmh, 20.0 + GAP * all.size())
		t.check(run.arrived, "%d km/h: it goes through all %d fences: z %.1f" % [kmh, all.size(), run.at.z])
		t.check(run.top < 0.03 and run.rise < 0.15 and run.up > 0.998, "%d km/h: it does not jump: %.2f m up, %.2f m/s, upright %.4f" % [kmh, run.top, run.rise, run.up])
		t.check(run.slowest > 0.9 * free.slowest, "%d km/h: it keeps its speed: %.1f km/h, %.1f without a fence" % [kmh, run.slowest, free.slowest])
		t.check(run.time < 1.05 * free.time, "%d km/h: and its way: %.1f s, %.1f s without a fence" % [kmh, run.time, free.time])
		t.check(_net.got("crash").is_empty(), "a fence is no crash for it")
	return true


func test_the_car_breaks_light_fences_and_stops_at_heavy_ones() -> bool:
	for kmh: float in [10.0, 60.0]:
		var run := await course(0, _fences(LIGHT), kmh, 20.0 + GAP * LIGHT.size())
		t.check(run.arrived and run.top < 0.03 and run.up > 0.998, "%d km/h: through the light fences without a jump: z %.1f, %.2f m up" % [kmh, run.at.z, run.top])
	for title in HEAVY:
		var kinds: Array[String] = [title]
		var run := await course(0, _fences(kinds), 40.0, 40.0)
		t.check(not run.arrived and run.at.z > -19.0 and run.top < 0.1, "%s stops it: z %.1f" % [title, run.at.z])
		t.equal(_net.got("crash").size(), 1, "%s: that is a crash" % title)
	return true


func test_a_vehicle_that_stands_at_a_fence_presses_it_down() -> bool:
	for c: int in [0, 2]:
		var kinds: Array[String] = ["picket" if c == 0 else "concrete"]
		var run := await course(c, _fences(kinds), 0.0, 24.0, -20.15 + _v.list[c].kind.half.z - _v.list[c].kind.box_z, 6.0)
		t.check(run.arrived, "from a stand at the fence: z %.1f" % run.at.z)
	return true


## A thin post in the nose after one step of any length: the car came from behind it, not from its side.
func test_a_quick_car_meets_a_post_with_its_nose() -> bool:
	var post := [Transform3D(Basis.IDENTITY, Vector3(0, 0.6, -20)), Vector3(0.05, 0.75, 0.05)]
	var wrong := 0
	var met := 0
	for x: float in [0.0, 0.3, 0.6, 0.8]:
		for speed: float in [3.0, 10.0, 17.0, 28.0]:
			for phase in 10:
				var z := -16.0 - speed / 60.0 * phase / 10.0
				var way := Vector2.ZERO
				while way == Vector2.ZERO and z > -24.0:
					way = TownThings.meet(Vector2(x, z), Vector2(1, 0), Vector2(0.84, 2.14), Vector2(0, -speed), post)
					z -= speed / 60.0
				met += int(way != Vector2.ZERO)
				wrong += int(way != Vector2(0, -1))
	t.check(met == 160 and wrong == 0, "%d of 160 meet it, %d from the wrong side" % [met, wrong])
	return true


func test_the_server_hears_of_each_piece_once() -> bool:
	await course(2, _fences(["concrete"] as Array[String]), 30.0, 40.0)
	var told: Array[int] = []
	for ev in _net.got("tfell"):
		for i in range(0, ev.f.size(), 2):
			told.append(int(ev.f[i]))
	var lies: Array[int] = land.things.fell.keys()
	told.sort()
	lies.sort()
	t.check(told.size() >= 3 and told == lies, "told %s, on the ground %s" % [told, lies])
	return true


## In a ditch the upper edge of the nose is 0.15 m further ahead: the fence falls before the hull touches it.
func test_a_hull_that_leans_reaches_further() -> bool:
	await course(2, {}, 10.0, 7.0, -6.0, 0.1)
	var kind: VehicleKind = _v.list[2].kind
	for lean: float in [0.0, -8.0, 8.0]:
		await land.lay(_fences(["wire"] as Array[String]))
		var at := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(lean)), Vector3(0.6, 0.0, -20.0 + 4.05))
		land.things.drive(at, Vector3(0, 0, -0.05), kind, kind.things, TICK, true)
		t.equal(land.things.fell.is_empty(), lean == 0.0, "%.0f°: a fence at 4.05 m" % lean)
	return true
