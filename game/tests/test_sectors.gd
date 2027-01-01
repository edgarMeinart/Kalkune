extends RefCounted
## The module `sectors`: the rows of the server, the clock, the front line, and what SectorWatch selects for the HUD.

const Ground := preload("res://tests/front_ground.gd")

var t: Object


func test_the_rows_of_the_join_and_each_change() -> bool:
	var s := Ground.open()
	t.equal([s.rows.size(), s.edges.size()], [29, 69], "sectors and borders")
	t.equal([s.row("manor").st, s.row("manor").defence, s.row("sidings").st, s.row("sidings").live, s.row("lake").live], ["free", 60, "held", true, false], "states, and which fights can be played")
	var told: Array[String] = []
	s.changed.connect(func(id: String) -> void: told.append(id))
	Ground.row(s, "brick", "threatened", {"S": 45, "D": 55, "left": 90, "src": "tirgonu", "by": 2})
	var b := s.row("brick")
	t.equal([told, b.st, b.strength, b.defence, b.src, b.by], [["brick"], "threatened", 45, 55, "tirgonu", 2], "one changed row")
	Ground.row(s, "atlantis", "held")
	t.equal([told.size(), s.rows.size()], [1, 29], "a sector that this page does not know")
	var again := Ground.welcome("ru")
	again.sectors.t = "sectors"
	s.take(again.sectors)
	t.equal([s.row("brick").st, s.row("brick").name.contains("завод")], ["threatened", true], "another language: the state stays")
	s.take({"t": "welcome"})
	t.equal(s.rows.size(), 0, "a server without sectors")
	t.equal(s.sector_at(Vector3.ZERO), "", "… has no sector anywhere")
	s.free()
	return true


func test_the_clock_after_a_hidden_tab_and_a_lost_link() -> bool:
	var s := Ground.open()
	Ground.row(s, "brick", "threatened", {"left": 90})
	Ground.clock += 60000
	t.check(absf(s.left(s.row("brick").until) - 30.0) < 0.01, "60 s later without a frame: 30 s are left")
	s.lose()
	Ground.clock += 20000
	t.check(absf(s.left(s.row("brick").until) - 30.0) < 0.01, "without the link the clock stands")
	s.take(Ground.welcome())
	t.equal([s.lost_at, s.row("brick").st], [-1, "free"], "the new join replaces all rows")
	s.free()
	return true


func test_the_sector_of_a_place() -> bool:
	var s := Ground.open()
	for id in s.rows:
		t.equal(s.sector_at(s.rows[id].sp), id, "the strongpoint of %s" % id)
	s.free()
	return true


## The server takes 70 % for a wall in a free sector with a route, while the brick works has one too.
func test_a_supply_route_to_the_brick_works_makes_walls_cheaper() -> bool:
	var s := Ground.open()
	var at: Vector3 = s.row("manor").sp
	t.equal([s.wall_part(at), s.wall_part(s.row("sidings").sp)], [0.7, 1.0], "a free sector, a held one")
	s.take({"t": "route", "s": "brick", "ok": false, "by": "tower"})
	s.take({"t": "war", "n": 1, "peace": 0, "why": "off"})
	t.equal(s.wall_part(at), 1.0, "the brick works has no route")
	s.take({"t": "route", "s": "brick", "ok": true})
	Ground.row(s, "brick", "held")
	t.equal(s.wall_part(at), 1.0, "the dead have the brick works")
	var again := Ground.welcome()
	again.war.routes = [{"s": "manor", "ok": false}]
	s.take(again)
	t.equal([s.wall_part(at), s.wall_part(s.row("home").sp)], [1.0, 0.7], "the routes of the join")
	s.free()
	return true


func _front(s: Sectors) -> Array:
	var out := s.front().map(func(e: Array) -> String: return "%s>%s" % [e[0], e[1]])
	out.sort()
	return out


## The borders of the list between two sets, written out by hand from `edges`.
func test_the_front_line_in_three_examples() -> bool:
	var s := Ground.open()
	for id in s.rows:
		Ground.row(s, id, "held")
	Ground.row(s, "home", "free")
	t.equal(_front(s), ["home>jubilejas", "home>lake_road", "home>manor", "home>south_field", "home>strad", "home>tower"], "only home is free")
	Ground.row(s, "manor", "assault")
	var two := _front(s)
	t.check(not "home>manor" in two and "manor>sidings" in two and "manor>brick" in two and "home>tower" in two, "a sector under attack is still ours: %s" % [two])
	for id in s.rows:
		Ground.row(s, id, "free")
	Ground.row(s, "lielaa", "contested")
	t.equal(_front(s), ["aptiekas>lielaa", "jeruzaleme>lielaa"], "a contested sector is still theirs")
	Ground.row(s, "lielaa", "free")
	t.equal(_front(s), [], "all free: no line")
	s.free()
	return true


func test_what_can_be_taken_back() -> bool:
	var s := Ground.open()
	t.equal(s.barred(s.row("sidings")), "", "beside the manor")
	t.equal(s.barred(s.row("lake")), "later", "not in the playable list")
	for id: String in ["manor", "tower", "strad"]:
		Ground.row(s, id, "held")
	t.equal(s.barred(s.row("darza")), "behind", "no free neighbour")
	s.free()
	return true


func test_a_border_counts_after_three_seconds_or_fifteen_metres() -> bool:
	var s := Ground.open()
	var w := s.watch
	var home := s.row("home").seed
	var manor := s.row("manor").seed
	var over := (manor - home).normalized()
	var line := (home + manor) / 2.0
	var go := func(by: float) -> Dictionary:
		var p := line + over * by
		return w.look(s, Vector3(p.x, 0, p.y))
	t.equal(go.call(-20.0), {}, "in the calm nothing shows")
	Ground.clock += 500
	t.equal([go.call(2.0), w.here], [{}, "home"], "2 m behind the border")
	Ground.clock += 1000
	go.call(-2.0)
	Ground.clock += 2500
	go.call(2.0)
	t.equal(w.here, "home", "he goes to and fro on the border")
	Ground.clock += 3000
	t.equal([go.call(2.0).get("kind"), w.here], ["enter", "manor"], "3 s inside")
	Ground.clock += 3100
	t.equal(go.call(2.0), {}, "the name is gone after 3 s")
	t.equal([go.call(-15.5).get("kind"), w.here], ["enter", "home"], "15 m inside: at once")
	s.free()
	return true


func test_two_warnings_give_one_far_line_and_the_nearer_one() -> bool:
	var s := Ground.open()
	var w := s.watch
	var me := Ground.at(s, "home")
	w.look(s, me)
	Ground.clock += 100
	Ground.row(s, "strad", "threatened", {"left": 90})
	Ground.row(s, "tower", "threatened", {"left": 90})
	var kinds: Array = []
	var ids: Array = []
	var ticks := 0
	me.x += 150.0      # the tower is farther than its live radius
	for i in 100:      # 10 s
		Ground.clock += 100
		var x := w.look(s, me)
		if x and not x.id in ids:
			ids.append(x.id)
			kinds.append(x.kind)
		ticks += w.said.size()
		w.said.clear()
	t.equal([kinds, ids, ticks], [["far"], ["tower"], 1], "one line, the nearer one, one sound")
	Ground.clock += 1500
	w.look(s, me)
	Ground.clock += 1500
	t.equal(w.look(s, me), {}, "gone after 12 s")
	for i in 12:
		Ground.clock += 1500
		w.look(s, me)
	t.equal(w.look(s, me).get("id"), "strad", "the other one 30 s after the first")
	s.free()
	return true


func test_the_choice_of_the_far_warnings() -> bool:
	for row: Array in [[0, true, true], [1, true, false], [2, false, false]]:
		for far: Array in [["brick", row[1]], ["lake_road", row[2]]]:
			var s := Ground.open()
			var me := Ground.at(s, "jubilejas")      # a neighbour of the brick works, not of the lake road
			s.watch.look(s, me, false, row[0])
			Ground.row(s, far[0], "threatened", {"left": 90})
			s.watch.look(s, me, false, row[0])
			Ground.clock += 400
			t.equal(not s.watch.look(s, me, false, row[0]).is_empty(), far[1], "option %d, %s" % [row[0], far[0]])
			s.free()
	return true


func test_a_hidden_tab_and_a_late_join_make_no_old_sound() -> bool:
	var s := Ground.open()
	Ground.row(s, "manor", "threatened", {"left": 90, "src": "sidings"})
	var me := Ground.at(s, "manor")
	t.equal([s.watch.look(s, me).left, s.watch.said], [90, []], "the join in a warning: the block, no bell")
	Ground.clock += 40000
	var x := s.watch.look(s, me)
	t.equal([x.kind, x.left, s.watch.said], ["warn", 50, []], "hidden for 40 s: the countdown is right")
	Ground.clock += 40000
	Ground.row(s, "manor", "held")
	s.watch.look(s, me)
	t.equal(s.watch.said, [], "lost while the tab was hidden: no title of the past")
	s.free()
	return true


func test_titles_and_bell_only_where_the_player_is() -> bool:
	for row: Array in [["contested", "free", "war.freed"], ["assault", "free", "war.holds"], ["assault", "held", "war.lost"], ["free", "threatened", "bell"], ["threatened", "free", ""], ["contested", "held", "war.kept"]]:
		for near: bool in [true, false]:
			var s := Ground.open()
			var me := Ground.at(s, "manor" if near else "strad")
			Ground.row(s, "manor", row[0])
			s.watch.look(s, me, false, 2)
			Ground.clock += 100
			Ground.row(s, "manor", row[1], {"left": 90 if row[1] == "threatened" else 0})
			s.watch.look(s, me, false, 2)
			var got: Array = s.watch.said.map(func(x: Dictionary) -> String: return x.get("title", "bell" if x == SectorWatch.BELL else "?"))
			t.equal(got, [row[2]] if near and row[2] else [], "%s -> %s, near %s" % [row[0], row[1], near])
			s.free()
	return true


func test_the_most_urgent_thing_shows() -> bool:
	var s := Ground.open()
	var me := (Ground.at(s, "home") + Ground.at(s, "jubilejas")) / 2.0
	Ground.row(s, "home", "threatened", {"left": 60})
	t.equal(s.watch.look(s, me).id, "home", "a warning")
	Ground.row(s, "jubilejas", "assault", {"D": 40})
	t.equal(s.watch.look(s, me).id, "jubilejas", "an assault in the live radius counts more")
	t.equal(s.watch.look(s, me, true), {}, "a great siege has its own block")
	s.free()
	return true


func test_the_last_stand_and_the_end_of_a_war() -> bool:
	var s := Ground.open()
	var me := Ground.at(s, "home")
	s.watch.look(s, me)
	s.take({"t": "war", "n": 1, "peace": 0, "why": "stand", "stand": 300})
	t.equal(s.watch.look(s, me), {"kind": "stand", "left": 300}, "the countdown")
	s.take({"t": "war", "n": 1, "peace": 0, "why": "off"})
	t.equal(s.watch.look(s, me), {}, "… stops")
	var rows: Array = Ground.welcome().war.rows
	s.take({"t": "war", "n": 2, "peace": 7200, "why": "won", "rows": rows})
	t.equal([s.number, s.left(s.peace_until), s.watch.said[0].title], [2, 7200.0, "war.won"], "the next war")
	s.free()
	return true


## As the server of protocol 18 writes it: 1 = an open hole, `stages` is a list of pairs.
func test_an_attempt_from_its_first_stage_to_its_end() -> bool:
	var s := Ground.open()
	var me := Ground.at(s, "sidings")
	var see := func(st: String, stage: Dictionary) -> Dictionary:
		Ground.clock += 100
		Ground.row(s, "sidings", st, {"stage": stage})
		return s.watch.look(s, me, false, 2)
	var said := func() -> Array:
		var out := s.watch.said.map(func(x: Dictionary) -> String: return x.get("title", "sound"))
		s.watch.said.clear()
		return out
	s.watch.look(s, me, false, 2)
	Ground.clock += 3200
	var x: Dictionary = see.call("held", {"n": 1, "holes": [1, 1], "zombies": 14, "lives": 0})
	t.equal([x.kind, x.points.size(), said.call()], ["held", 2, []], "stage 1: both holes are nearer than 80 m")
	x = see.call("contested", {"n": 2, "holes": [0, 1], "zombies": 10, "lives": 0})
	t.equal([x.kind, x.holes, x.points.size(), x.points[0][1].x < me.x - 50.0, said.call()], ["stage", [0, 1], 1, true, ["war.shut"]], "stage 2: only the open hole has a mark")
	x = see.call("contested", {"n": 3, "holes": [0, 0], "zombies": 0, "lives": 0})
	t.equal([x.points, x.left, x.wait, said.call()], [[["flag", me]], 0, 0, ["war.allShut"]], "stage 3: the way to the flare")
	x = see.call("contested", {"n": 3, "holes": [0, 0], "left": 20.0, "zombies": 0, "lives": 0})
	t.equal([x.left, x.ready, said.call()], [20, false, ["war.saw"]], "the flare rose")
	see.call("contested", {"n": 4, "zombies": 24, "lives": 5})
	x = see.call("contested", {"n": 4, "zombies": 6, "lives": 3})
	t.equal([x.part, x.lives, said.call()], [0.25, 3, ["war.counter"]], "stage 4: 6 of 24 are left")
	x = see.call("contested", {"n": 3, "holes": [0, 0], "wait": 300.0, "zombies": 0, "lives": 0})
	t.equal([x.wait, x.left, said.call()], [300, 0, ["war.fell"]], "no lives: the flare works later")
	x = see.call("free", {"n": 0, "zombies": 0, "lives": 0, "why": "won"})
	t.equal([s.row("sidings").stage, said.call()], [{}, ["war.freed"]], "won")
	# a page that comes in the middle
	var late := Ground.welcome()
	for row: Array in late.war.rows:
		if row[0] == "sidings":
			row[1] = "contested"
	late.war.stages = [["sidings", {"n": 3, "holes": [0, 0], "left": 12.5, "zombies": 0, "lives": 0}]]
	s.take(late)
	x = s.watch.look(s, me, false, 2)
	t.equal([x.kind, x.n, x.left, s.watch.said], ["stage", 3, 13, []], "a late join sees the time that is left, without an old title")
	late.war.stages = [["sidings", {"n": 4, "zombies": 6, "lives": 2}]]
	s.take(late)
	t.equal(s.watch.look(s, me, false, 2).has("part"), false, "a late join in stage 4: nobody knows how many there were, so there is no bar")
	x = see.call("contested", {"n": 4, "zombies": 5, "lives": 2})
	t.equal([x.has("part"), x.lives], [false, 2], "… also after the next message")
	see.call("contested", {"n": 3, "zombies": 0, "lives": 0})
	t.equal(see.call("contested", {"n": 4, "zombies": 24, "lives": 5}).part, 1.0, "the next stage 4 has one")
	s.free()
	return true


func test_the_use_key_works_only_where_the_server_takes_it() -> bool:
	var s := Ground.open()
	var hole: Array = s.row("sidings").breach[1]
	var at := Vector3(hole[0], hole[1], hole[2])
	var sp := Ground.at(s, "sidings")
	t.equal(SectorWork.at(s, at), {}, "nobody takes it back")
	Ground.row(s, "sidings", "contested", {"stage": {"n": 2, "holes": [0, 1], "zombies": 9, "lives": 0}})
	var job := {"id": "sidings", "hole": 1}
	t.equal([SectorWork.at(s, at + Vector3(2.2, 0, 0)), SectorWork.at(s, at + Vector3(2.45, 0, 0)), SectorWork.at(s, sp)], [job, {}, {}], "at an open hole")
	var shut: Array = s.row("sidings").breach[0]
	t.equal(SectorWork.at(s, Vector3(shut[0], shut[1], shut[2])), {}, "not at a shut one")
	var said: Array[float] = []
	var clock := 0.0
	s.work.press(s, at)
	while clock < 3.0:
		var ev := s.work.step(s, at, true, 0.05)
		if ev:
			t.equal(ev, {"t": "dig", "sector": "sidings", "hole": 1}, "the message")
			said.append(clock)
		clock += 0.05
	t.check(said.size() >= 6 and range(1, said.size()).all(func(i: int) -> bool: return said[i] - said[i - 1] < 0.9), "more than once in a second: %s" % [said])
	Ground.row(s, "sidings", "contested", {"stage": {"n": 2, "holes": [0, 1], "zombies": 9, "lives": 0, "work": [[1, 6.0, 1]]}})
	t.equal(SectorWork.part(s, job), 0.5, "6 of 12 s")
	Ground.clock += 3000
	t.equal(SectorWork.part(s, job), 0.75, "… and it goes on without a new message")
	Ground.row(s, "sidings", "contested", {"stage": {"n": 2, "holes": [0, 1], "zombies": 9, "lives": 0, "work": [[1, 1.0, 2]]}})
	t.check(absf(SectorWork.part(s, job) - 10.0 / 12.0) < 0.001, "two hands: 1 s is 2 s of work")
	t.equal([s.work.step(s, at + Vector3(4, 0, 0), true, 1.0), s.work.held, s.work.step(s, at, true, 1.0)], [{}, {}, {}], "a step away ends it until the key is pressed again")
	Ground.row(s, "sidings", "contested", {"stage": {"n": 3, "holes": [0, 0], "wait": 5.0, "zombies": 0, "lives": 0}})
	t.equal(SectorWork.at(s, sp), {}, "the flare does not work yet")
	Ground.clock += 5100
	s.work.press(s, sp)
	t.equal(s.work.step(s, sp, true, 0.05), {"t": "flare", "sector": "sidings"}, "now it does, without a new message")
	Ground.row(s, "sidings", "contested", {"stage": {"n": 3, "holes": [0, 0], "left": 20.0, "zombies": 0, "lives": 0}})
	t.equal(SectorWork.at(s, sp), {"id": "sidings", "hole": SectorWork.READY}, "it rose: the same key says that he is ready")
	s.row("sidings").ready = true
	t.equal(SectorWork.at(s, sp), {}, "… once")
	s.free()
	return true


func test_a_live_assault_goes_back_to_numbers() -> bool:
	var s := Ground.open()
	var me := Ground.at(s, "manor")
	var late := Ground.welcome()
	for row: Array in late.war.rows:
		if row[0] == "manor":
			row[1] = "assault"
	var fight := {"st": "wave", "sec": "manor", "kind": "assault", "wave": 2, "waves": 3, "left": 5, "total": 18, "lives": 0, "next": 0}
	late.assaults = [fight]
	s.take(late)
	var x := s.watch.look(s, me)
	t.equal([x.kind, x.wave, x.lives], ["assault", 2, 0], "a late join has the wave")
	Ground.clock += 100
	s.take(fight.merged({"t": "siege", "st": "idle"}, true))
	x = s.watch.look(s, me)
	t.equal([x.kind, x.has("wave"), x.has("lives"), x.alone, s.watch.said], ["assault", false, false, false, []], "numbers: no wave, no lives, no title of an end")
	for why: String in ["lives", "time", "siege"]:
		s.take(fight.merged({"t": "siege"}))
		t.equal(s.watch.look(s, me).alone, false, "a live fight again")
		s.take(fight.merged({"t": "siege", "st": "idle", "why": why}, true))
		t.equal([s.watch.look(s, me).alone, s.watch.said.map(func(e: Dictionary) -> Array: return [e.title, e.get("sub", "")])],
			[why != "siege", {"lives": [["war.squad", "war.alone"]], "siege": []}.get(why, [["war.alone", ""]])], "the players lost it: %s" % why)
		s.watch.said.clear()
	s.take(fight.merged({"t": "siege", "st": "idle", "why": "time"}, true))
	Ground.row(s, "manor", "free")
	t.equal(s.row("manor").alone, false, "the end of the fight ends it")
	s.watch.look(s, me)
	s.watch.said.clear()
	Ground.clock += 100
	Ground.row(s, "manor", "threatened", {"left": 5})
	s.watch.look(s, me)
	s.watch.said.clear()
	s.take({"t": "assault_end", "sec": "manor", "won": false, "why": "feint", "killed": 3, "time": 60.0})
	Ground.row(s, "manor", "free")
	s.watch.look(s, me)
	t.equal(s.watch.said.map(func(e: Dictionary) -> String: return e.title), ["war.feint"], "a feint is no victory")
	# the row can come as an assault first, and as free some seconds after the end
	Ground.row(s, "manor", "assault")
	s.take({"t": "assault_end", "sec": "manor", "won": false, "why": "feint", "killed": 3, "time": 60.0})
	s.watch.look(s, me)
	s.watch.said.clear()
	Ground.clock += 100
	Ground.row(s, "manor", "free")
	s.watch.look(s, me)
	t.equal(s.watch.said, [], "no title says that the sector holds")
	for st: String in ["threatened", "assault", "free"]:
		Ground.clock += 100
		Ground.row(s, "manor", st)
		s.watch.look(s, me)
	t.equal(s.watch.said.back().get("title"), "war.holds", "the next attack is a real one")
	s.free()
	return true
