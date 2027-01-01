extends RefCounted
## The professions (#311): the file of the server, the choice, the charges, what a tool does here, the circuit of an electrician, the zombie in a snare, the record book.

class Net extends Node:
	signal event(ev: Dictionary)
	signal closed(reason: String)
	var my_id := 1
	var mode := "play"

var t: SceneTree
var _world: World


func _jobs() -> Node3D:
	_world = World.new()
	t.root.add_child(_world)
	var net := Net.new()
	_world.modules[&"net"] = net
	_world.add_child(net)
	var jobs: Node3D = load("res://jobs/jobs.gd").new()
	jobs._world = _world
	jobs._net = net
	jobs._combat = Combat.new()
	jobs._combat.world = _world
	_world.add_child(jobs._combat)
	jobs.things = JobThings.new(_world, jobs._combat)
	jobs.add_child(jobs.things)
	_world.add_child(jobs)
	jobs.set_process(false)
	jobs._combat.set_process(false)
	return jobs


func _welcome(job: String, spec: String, n := 2, back := []) -> Dictionary:
	return {"t": "welcome", "id": 1, "players": [{"id": 1, "name": "A", "job": [job, spec]}, {"id": 2, "name": "B", "job": ["feldsher", "morgue"]}, {"id": 3, "name": "C"}],
		"jobs": {"rules": JobBook.data, "you": {"n": n, "back": back, "stamps": 5}, "things": [], "held": []}}


func test_every_job_has_its_words_and_pictures() -> bool:
	for r: Dictionary in JobBook.data.jobs:
		for key: String in ["job.%s", "job.says.%s", "job.owns.%s", "job.knack.%s", "job.tool.%s", "job.tells.%s", "job.numbers.%s"]:
			t.check(I18n.has(key % r.id), key % r.id)
		t.check(Glyphs.has(JobBook.icon(r.id)) and Glyphs.has(JobBook.tool_icon(r.tool)), "the pictures of %s" % r.id)
		t.check(ResourceLoader.exists("res://jobs/art/%s.webp" % r.id), "the photo of %s" % r.id)
		for s: String in r.specs:
			t.check(I18n.has("job.%s" % s) and I18n.has("job.about.%s" % s) and Glyphs.has(JobBook.spec_icon(s)), s)
	for k: String in JobBook.data.work:
		t.check(JobThings.HELD.has(k) and Glyphs.has(JobBook.tool_icon(k)), "the work %s" % k)
	return true


func test_the_choice_stays_on_the_device() -> bool:
	Prefs.apart = true
	JobBook.choose("poacher", "tracker")
	t.equal(JobBook.chosen(), ["poacher", "tracker"], "chosen")
	JobBook.choose("poacher", "night")
	t.equal(JobBook.chosen(), [], "a specialization of another profession is nothing")
	Prefs.apart = false
	t.equal(JobBook.stamps(0b1011), 3, "three places have a stamp")
	return true


func test_without_the_server_it_is_off() -> bool:
	var jobs := _jobs()
	jobs.take({"t": "welcome", "id": 1, "players": []})
	t.check(not jobs.is_job("walker") and not jobs.lit_at(Vector3.ZERO) and jobs.usable(Vector3.ZERO, Vector3.FORWARD).is_empty(), "an older server")
	return true


func test_what_the_server_tells() -> bool:
	var jobs := _jobs()
	jobs.take(_welcome("walker", "night", 1, [30]))
	t.check(jobs.is_job("walker") and jobs.has_spec("night") and jobs.charges == 1 and jobs.back.size() == 1, "his own state")
	t.equal([jobs.job_of(1), jobs.job_of(2), jobs.job_of(3)], ["walker", "feldsher", ""], "the others")
	t.equal(jobs.ring_of("detonator"), 25.0, "the knock is heard at 25 m")
	jobs.take({"t": "job", "id": 3, "job": ["poacher", "hide"]})
	jobs.take({"t": "left", "id": 2})
	t.equal([jobs.job_of(2), jobs.job_of(3)], ["", "poacher"], "a new stamp, one who left")
	jobs.take({"t": "toolwork", "id": 3, "k": "snare", "p": [1, 0, 1], "s": 1.0})
	t.check(jobs.works.has(3), "he works")
	jobs.take({"t": "toolend", "id": 3, "done": true})
	t.check(jobs.works.is_empty(), "he is done")
	return true


func test_the_things_on_the_map() -> bool:
	var jobs := _jobs()
	jobs.take(_welcome("walker", "signalman"))
	jobs.take({"t": "jobput", "id": 4, "k": "detonator", "by": 1, "p": [0, 0, 0], "yaw": 0, "on": false, "quiet": false})
	jobs.take({"t": "jobput", "id": 5, "k": "detonator", "by": 2, "p": [1, 0, -1], "yaw": 0, "on": false, "quiet": false})
	t.check(jobs.things.waits(1) and not jobs.things.waits(3), "his waits for his hand")
	t.equal(jobs.things.aimed(Vector3(0, 1.6, 0.5), Vector3(0, 0, 0), 1).id, 4, "he takes only his own back")
	# the cone of the searchlight: before it, not behind it
	jobs.take({"t": "jobput", "id": 6, "k": "lamp", "by": 2, "p": [0, 0, 0], "yaw": 0, "left": 12, "on": false, "quiet": false})
	t.check(jobs.lit_at(Vector3(0, 0, -15)) and not jobs.lit_at(Vector3(0, 0, 15)) and not jobs.lit_at(Vector3(0, 0, -25)), "its light")
	jobs.take({"t": "jobgone", "id": 6, "why": "over", "by": 0})
	t.check(not jobs.lit_at(Vector3(0, 0, -15)), "it is off")
	return true


func test_an_electrician_switches_one_circuit() -> bool:
	var lamps: Node = load("res://lamps/lamps.gd").new()
	t.equal(lamps.cut_at(Vector3.ZERO), 0, "as usual")
	lamps._world = World.new()
	lamps.cut(1, Vector3(0, 3, 0), 12.0, false, true)
	t.equal([lamps.cut_at(Vector3(5, 4, 0)), lamps.cut_at(Vector3(5, 6, 0)), lamps.cut_at(Vector3(13, 3, 0))], [-1, 0, 0], "his storey only")
	lamps.cut(2, Vector3(100, 0, 0), 45.0, true)
	t.equal(lamps.cut_at(Vector3(80, 8, 0)), 1, "light in the street")
	lamps.uncut(1)
	t.equal(lamps.cut_at(Vector3(5, 4, 0)), 0, "the light is back")
	lamps._world.free()
	lamps.free()
	return true


func test_the_book() -> bool:
	Prefs.apart = true
	var page := JobPage.new()
	t.root.add_child(page)
	page.open(0b101, false)
	page.open_job("electrician")
	t.equal([page.job, page.spec], ["electrician", "line"], "its first specialization")
	page.spec = "power"
	var told := [0]
	page.stamped.connect(func() -> void: told[0] += 1)
	page.stamp()
	page.stamp()
	t.equal([JobBook.chosen(), told[0]], [["electrician", "power"], 1], "one stamp")
	page.queue_free()
	Prefs.apart = false
	return true


func test_what_the_commander_believes() -> bool:
	var sectors := Sectors.new()
	var s := Sectors.Sector.new()
	s.id = "manor"
	sectors.rows["manor"] = s
	sectors.take({"t": "belief", "s": "manor", "v": "many", "left": 120})
	t.check(s.belief == "many" and absf(sectors.left(s.belief_until) - 120.0) < 1.0 and FrontSigns.marked(s), "two detonators")
	sectors.take({"t": "belief", "s": "manor", "v": "deaf", "left": 0})
	t.equal([s.belief, s.belief_until], ["deaf", 0], "two lies")
	sectors.take({"t": "belief", "s": "manor", "v": "none", "left": 0})
	t.check(s.belief == "" and not FrontSigns.marked(s), "he forgot it")
	sectors.free()
	return true


func test_a_bandage_and_the_ways_of_a_profession() -> bool:
	var jobs := _jobs()
	jobs.take(_welcome("feldsher", "morgue"))
	jobs.take({"t": "tag", "id": 1, "p": [0, 0, 0], "left": 20.0, "f": 7})
	jobs.take({"t": "tag", "id": 2, "p": [0, 0, 0], "left": 60.0})
	t.equal(jobs.raised.keys(), [7], "only the tag of a wounded person is a bandage")
	t.check(jobs.wounded_at(Vector3.ZERO, Vector3.FORWARD) == Vector3.INF, "nobody is there")
	for id: String in JobBook.ids():
		t.check(I18n.has("job.twist.%s" % id) and Glyphs.has(JobPage.TWISTS[id]), "the way of %s" % id)
	return true
