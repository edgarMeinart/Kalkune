## The quiet mode (#311): the sight that fills slowly, the light, the back of a resident, the distances of a sound, the rule of the shovel, the bottle
## and its words to the server.

const H := 0.05

var t: Object


## s until a resident at `d` m is sure, when it sees up to `far`.
func _sure(d: float, far: float) -> float:
	var v := 0.0
	var s := 0.0
	while v < 1.0 and s < 9.0:
		v = Sight.step(v, true, 0.0, d, far, H)
		s += H
	return s


func test_the_sense_fills_by_the_distance() -> bool:
	t.check(absf(_sure(0.0, 26.0) - 0.35) <= H, "in your face: 0.35 s, not %.2f" % _sure(0.0, 26.0))
	t.check(absf(_sure(26.0, 26.0) - 2.0) <= H and absf(_sure(7.0, 7.0) - 2.0) <= H, "2 s at the edge, by day and by night")
	t.check(absf(_sure(6.5, 13.0) - 1.175) <= H, "half way")
	# a break of 0.25 s changes nothing, then it is gone in 1 s
	t.equal(Sight.step(0.6, false, 0.2, 5.0, 13.0, H), 0.6, "a short break")
	var v := 1.0
	var s := 0.0
	while v > 0.0:
		s += H
		v = Sight.step(v, false, 0.3, 5.0, 13.0, H)
	t.check(absf(s - 1.0) <= H, "it is empty after 1 s, not %.2f" % s)
	return true


func test_a_lamp_is_day_and_a_dark_hall_is_night() -> bool:
	var at := func(night: bool, light: int) -> Array: return [0, 1, 2].map(func(k: int) -> float: return Sight.reach(k, night, light))
	t.equal(at.call(false, Sight.Light.AS_HOUR), [26.0, 13.0, 6.0], "by day")
	t.equal(at.call(true, Sight.Light.AS_HOUR), [14.0, 7.0, 3.0], "by night")
	t.equal(at.call(true, Sight.Light.LAMP), [26.0, 13.0, 6.0], "in the light of a lamp")
	t.equal(at.call(false, Sight.Light.DARK), [14.0, 7.0, 3.0], "in a dark hall by day")
	t.equal([Sight.stance(1.4), Sight.stance(0.8), Sight.stance(0.3)], [0, 1, 2], "he stands, crouches, lies")
	t.equal([QuietEye.cause_of(Sight.Light.LAMP, true), QuietEye.cause_of(Sight.Light.AS_HOUR, true), QuietEye.cause_of(Sight.Light.DARK, false), QuietEye.cause_of(Sight.Light.AS_HOUR, false)], ["lit", "shade", "shade", "sun"], "the cause beside the eye")
	t.equal([0.0, 0.3, 0.9].map(QuietEye.icon_of), ["eye.closed", "eye.half", "eye.open"], "three eyes")
	return true


func _resident(act: int, at := Vector3.ZERO, yaw := 0.0, k := 0) -> Zombie:
	var z := Zombie.new({"id": 1, "k": k, "v": 0, "p": [at.x, at.y, at.z], "yaw": yaw, "hp": 100, "max": 100, "how": 4, "own": 0, "deep": true, "act": [act, [0, 0, 0], 0.0]})
	z.draw = at
	return z


func test_a_ring_has_the_distances_of_the_server() -> bool:
	var ear := func(act: int, d: float, r: float) -> bool: return QuietHeads.hears(_resident(act, Vector3(d, 0, 0)), Vector3.ZERO, r)
	t.equal([ear.call(ZombieKinds.Act.WANDER, 7.9, 8.0), ear.call(ZombieKinds.Act.WANDER, 8.1, 8.0)], [true, false], "a bottle: 8 m")
	t.equal([ear.call(ZombieKinds.Act.SLEEP, 5.5, 8.0), ear.call(ZombieKinds.Act.SLEEP, 5.7, 8.0)], [true, false], "one that sleeps hears 0.7 of it")
	t.equal([ear.call(ZombieKinds.Act.LISTEN, 2.9, 3.0), ear.call(ZombieKinds.Act.LISTEN, 3.1, 3.0)], [true, false], "the shovel: 3 m")
	t.equal(ear.call(ZombieKinds.Act.HUNT, 1.0, 8.0), false, "who hunts does not turn to a bottle")
	return true


func test_the_shovel_needs_the_back_of_one_that_does_not_hunt() -> bool:
	var rule: Script = load("res://quiet/quiet.gd")
	# it looks along -z, so its back is +z
	var can := func(z: Zombie, x: float, d: float) -> bool: return rule.can_hush(z, Vector3(x, 0, d), 1.0, 2.0)
	var one := _resident(ZombieKinds.Act.WANDER)
	t.equal([can.call(one, 0, 1.5), can.call(one, 0, -1.5), can.call(one, 1.5, 0), can.call(one, 1.0, 1.1), can.call(one, 1.2, 1.0)], [true, false, false, true, false], "behind it, 45 degrees to each side")
	t.equal([can.call(one, 0, 0.8), can.call(one, 0, 2.1)], [false, false], "1 to 2 m")
	t.equal(can.call(_resident(ZombieKinds.Act.HUNT), 0, 1.5), false, "it hunts")
	t.equal([can.call(_resident(ZombieKinds.Act.WANDER, Vector3.ZERO, 0.0, ZombieKinds.FAT), 0, 1.5), can.call(_resident(ZombieKinds.Act.WANDER, Vector3.ZERO, 0.0, ZombieKinds.BRUTE), 0, 1.5)], [false, false], "a fat one bursts, a boss laughs")
	var lies := _resident(ZombieKinds.Act.SLEEP)
	lies.mode = ZombieKinds.Mode.DEAD
	t.equal([can.call(lies, 0, -1.0), can.call(lies, 0, -1.5)], [true, false], "one that lies has no back")
	return true


## 12 m at most, and the page tells the server one time where it broke.
func test_a_bottle_breaks_at_its_first_contact() -> bool:
	var floor_ := func(from: Vector3, way: Vector3, far: float) -> Dictionary:
		if way.y >= 0.0 or from.y + way.y * far > 0.0:
			return {}
		var d := from.y / -way.y
		return {"position": from + way * d, "normal": Vector3.UP, "surface": "asphalt", "dist": d}
	var far := 0.0
	for a in range(0, 90, 5):
		var v := Vector3(0, sin(deg_to_rad(a)), -cos(deg_to_rad(a))) * Ballistics.BOTTLE_OVER
		var end: Vector3 = Ballistics.arc(Vector3(0, 1.4, 0), v, Grenades.KINDS[Grenades.BOTTLE].r, floor_)[-1]
		far = maxf(far, -end.z)
	t.check(far > 9.5 and far <= 12.0, "the longest throw is %.1f m" % far)
	return true


## The number of a thing that a hand throws is the same in all tables: a wrong one had no model, and its action ended the link to the server.
func test_what_the_hand_throws_has_one_number() -> bool:
	for k: int in Combat.THROWN:
		t.equal(ThrowView.NAMES[k], Grenades.KINDS[k].id, "the hand takes what flies: %d" % k)
		t.check("Pin%d" % k in Actor.ACTS, "the others see the hand with %s" % Grenades.KINDS[k].id)
	return true
