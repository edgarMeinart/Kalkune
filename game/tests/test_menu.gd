extends RefCounted
## Languages and keys.

const CYRILLIC := "[Ѐ-ӿ]"

var t: Object


func test_each_language_has_the_same_keys_and_parameters() -> bool:
	var param := RegEx.create_from_string("\\{\\w+\\}")
	var russian := RegEx.create_from_string(CYRILLIC)
	for area in I18n.AREAS:
		var d: Dictionary = (load("res://menu/lang/%s.json" % area) as JSON).data
		for l: String in ["lv", "ru"]:
			t.equal(d[l].keys(), d.en.keys(), "keys of %s %s" % [area, l])
			for k: String in d.en:
				var a := param.search_all(d.en[k]).map(func(m: RegExMatch) -> String: return m.get_string())
				var b := param.search_all(d[l].get(k, "")).map(func(m: RegExMatch) -> String: return m.get_string())
				a.sort()
				b.sort()
				if a != b and "|" not in d.en[k]:
					t.equal(b, a, "parameters of %s %s" % [l, k])
		for l: String in ["en", "lv"]:
			for k: String in d[l]:
				if russian.search(d[l][k]):
					t.check(false, "Russian in %s %s" % [l, k])
	return true


func test_an_unknown_language_is_english_and_a_missing_text_too() -> bool:
	I18n.language = "de"
	t.equal(I18n.language, "en", "no German")
	I18n.language = "lv"
	t.equal(I18n.text("menu.play"), "Spēlēt", "Latvian")
	var kept: String = I18n._texts.lv["menu.play"]
	I18n._texts.lv.erase("menu.play")
	t.equal(I18n.text("menu.play"), "Play", "a text that Latvian has not")
	I18n._texts.lv["menu.play"] = kept
	I18n.language = "en"
	return true


func test_plural_numbers_and_names_follow_the_language() -> bool:
	var forms := func(l: String) -> Array:
		I18n.language = l
		return [1, 2, 5, 10, 11, 21].map(func(n: int) -> String: return I18n.plural("hud.players", n))
	t.equal(forms.call("en"), ["1 player", "2 players", "5 players", "10 players", "11 players", "21 players"], "en")
	t.equal(forms.call("lv"), ["1 spēlētājs", "2 spēlētāji", "5 spēlētāji", "10 spēlētāju", "11 spēlētāju", "21 spēlētājs"], "lv")
	t.equal(forms.call("ru"), ["1 игрок", "2 игрока", "5 игроков", "10 игроков", "11 игроков", "21 игрок"], "ru")
	I18n.language = "lv"
	t.equal([I18n.named("Комната 2"), I18n.named("кухня"), I18n.named("Кладовая 13/16/17"), I18n.named("Kalkūnes iela 9")], ["Istaba 2", "Virtuve", "Noliktava 13/16/17", "Kalkūnes iela 9"], "names")
	t.equal(I18n.text("level.n", {"n": 3.0}), "3. stāvs", "a number of JSON")
	I18n.language = "en"
	t.equal([I18n.number(1234567), I18n.number(12.34, 1), I18n.number(-0.01, 1)], ["1,234,567", "12.3", "0.0"], "numbers")
	return true


func test_the_font_has_each_letter_of_the_texts() -> bool:
	var font := Glyphs.font()
	var missing := {}
	var tabs := (ControlsPage.TABS + SettingsPage.TABS + CreditsPage.TABS).map(func(row: Array) -> String: return row[2])
	for l: Array in I18n.LANGS:
		for key: String in I18n._texts[l[0]]:
			if key.begins_with("menu.") or key.begins_with("siege.st") or key in tabs:      # the first page, the pause and the tops of the pages
				for c: String in I18n._texts[l[0]][key] + l[1]:
					if not Glyphs.pixel_font().has_char(c.unicode_at(0)):
						missing[c] = true
		for s: String in I18n._texts[l[0]].values():
			for c in s:
				if not font.has_char(c.unicode_at(0)):
					missing[c] = true
	for c in "".join(Binds.NAMES.values()):
		if not font.has_char(c.unicode_at(0)):
			missing[c] = true
	t.equal(missing.keys(), [], "letters without a picture")
	return true


func _press(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


func test_a_new_key_moves_the_actions_and_a_conflict_swaps() -> bool:
	var stored := Prefs.text(Binds.STORE)
	Binds.reset()
	t.check(_press(KEY_R).is_action(&"reload"), "R reloads")
	t.check(Binds.bind("KeyR", "Insert"), "R -> Insert")
	t.check(_press(KEY_INSERT).is_action(&"reload") and not _press(KEY_R).is_action(&"reload"), "only Insert reloads")
	t.equal([Binds.slot_of("KeyR"), Binds.slot_of("Insert"), Binds.slot_of("KeyO")], ["", "KeyR", "KeyO"], "R does nothing now")
	# forward gets the key of the use of doors: they swap
	t.check(Binds.bind("KeyW", "KeyF"), "W -> F")
	t.check(_press(KEY_F).is_action(&"forward") and _press(KEY_W).is_action(&"use") and not _press(KEY_F).is_action(&"use"), "W and F swap")
	t.check(not Binds.bind("KeyW", "Escape") and not Binds.bind("Insert", "KeyO"), "a fixed key, a key without a slot")
	# one slot on foot and in the car
	Binds.bind("Space", "KeyO")
	t.check(_press(KEY_O).is_action(&"jump") and _press(KEY_O).is_action(&"brake"), "jump and brake go together")
	Binds._read()
	Binds.apply()
	t.equal([Binds.label("KeyR"), Binds.label("KeyW"), Binds.label("KeyE"), Binds.label("Space")], ["Insert", "F", "W", "O"], "stored")
	Prefs.put(Binds.STORE, "{\"KeyR\": \"KeyT\"}")
	Binds._read()
	t.equal(Binds.label("KeyR"), "R", "two slots on one key: a broken value")
	Prefs.put(Binds.STORE, "{\"KeyR\": \"KeyY\"}")
	Binds._read()
	t.equal(Binds.label("KeyR"), "Y", "a new action does not take the key of a player")
	t.check(Binds.label("KeyY") != "Y" and Binds.SLOTS.all(func(slot: String) -> bool: return slot == "KeyY" or Binds.key_for(slot) != Binds.key_for("KeyY")), "it gets a free one: %s" % Binds.label("KeyY"))
	Prefs.put(Binds.STORE, "no json")
	Binds._read()
	t.equal(Binds.label("KeyR"), "R", "no JSON")
	Prefs.put(Binds.STORE, stored)
	Binds._read()
	Binds.apply()
	return true


## The key of each of the slots after the start of the page with the saved keys `now` and `old`.
func _started(now: String, old: String, slots: Array[String]) -> Array:
	Prefs.put(Binds.STORE, now)
	Prefs.put(Binds.OLD, old)
	Binds._read()
	return slots.map(Binds.key_for)


## web/test/binds.test.mjs of the old game: Q and E lean, F uses, X fires the radio charges.
func test_the_new_default_keys_and_who_changed_them_before() -> bool:
	var stored := [Prefs.text(Binds.STORE), Prefs.text(Binds.OLD)]
	var three: Array[String] = ["KeyE", "KeyX", "KeyF"]
	t.equal(_started("", "", three), ["KeyF", "KeyE", "KeyX"], "the defaults")
	Binds.apply()
	t.check(_press(KEY_F).is_action(&"use") and not _press(KEY_E).is_action(&"use"), "F uses")
	t.check(_press(KEY_E).is_action(&"peek_right") and _press(KEY_E).is_action(&"vehicle_gun") and _press(KEY_Q).is_action(&"peek_left"), "Q and E look round a corner, E takes the other gun of a BTR")
	t.check(_press(KEY_X).is_action(&"detonate"), "X fires the radio charges")
	var keys := {}
	for slot in Binds.SLOTS:
		keys[Binds.key_for(slot)] = true
	t.equal(keys.size(), Binds.SLOTS.size(), "each key has one action")
	# keys that a player saved before
	t.equal(_started("", "{\"KeyG\": \"KeyO\"}", ["KeyG", "KeyE"]), ["KeyO", "KeyF"], "a change of another key stays, with the new defaults")
	t.equal(_started("", "{\"KeyE\": \"KeyF\", \"KeyF\": \"KeyE\"}", three), ["KeyF", "KeyX", "KeyE"], "who changed one of these keys keeps his own table")
	t.equal(_started("", "{\"KeyG\": \"KeyX\", \"KeyX\": \"KeyG\"}", three), ["KeyE", "KeyG", "KeyF"], "… also who put another action on one of them")
	# a new key lasts, also one that is the name of its slot; a reset does not bring the old table back
	_started("", "{\"KeyE\": \"KeyU\"}", three)
	Binds.bind("KeyE", "KeyE")
	Binds._read()
	t.equal(Binds.key_for("KeyE"), "KeyE", "E uses again")
	Binds.reset()
	Binds._read()
	t.equal(three.map(Binds.key_for), ["KeyF", "KeyE", "KeyX"], "the defaults after a reset")
	Prefs.put(Binds.STORE, stored[0])
	Prefs.put(Binds.OLD, stored[1])
	Binds._read()
	Binds.apply()
	return true


## The slot of the key J went away with the talks: a table that has it loads, and the other keys of the player stay.
func test_a_saved_table_with_the_old_slot_of_j() -> bool:
	var stored := [Prefs.text(Binds.STORE), Prefs.text(Binds.OLD)]
	var table := {}
	for slot in Binds.SLOTS:
		table[slot] = Binds.MOVED.get(slot, slot)
	# J and reload changed places, the grenade went to O
	table.merge({"KeyJ": "KeyR", "KeyR": "KeyJ", "KeyG": "KeyO"}, true)
	table.erase("KeyO")          # the binoculars came later
	t.equal(_started(JSON.stringify(table), "", ["KeyR", "KeyG", "KeyE"]), ["KeyJ", "KeyO", "KeyF"], "his keys")
	Binds.apply()
	t.check(_press(KEY_J).is_action(&"reload") and _press(KEY_O).is_action(&"grenade") and not _press(KEY_R).is_action(&"reload"), "J reloads, O throws, R does nothing")
	t.check(Binds.bind("KeyR", "KeyR") and _press(KEY_R).is_action(&"reload"), "R is free for him again")
	t.equal(_started("", "{\"KeyJ\": \"KeyU\", \"KeyG\": \"KeyO\"}", ["KeyG", "KeyE"]), ["KeyO", "KeyF"], "the older kind of table")
	Prefs.put(Binds.STORE, stored[0])
	Prefs.put(Binds.OLD, stored[1])
	Binds._read()
	Binds.apply()
	return true


func test_the_right_shift_is_the_left_one_until_it_has_its_own_slot() -> bool:
	var right := _press(KEY_SHIFT)
	right.location = KEY_LOCATION_RIGHT
	t.check(right.is_action(&"sprint"), "both shifts run")
	Binds.bind("KeyG", "ShiftRight")
	t.check(not right.is_action(&"sprint") and right.is_action(&"grenade"), "the right one has the grenade")
	Binds.reset()
	return true


func test_the_first_visit_marks_the_language_of_the_browser() -> bool:
	for row: Array in [["lv-LV,en", "lv"], ["de-DE,ru-RU,en-US", "ru"], ["EN-gb", "en"], ["de,fr", "en"], ["", "en"]]:
		t.equal(I18n.first_of(row[0]), row[1], row[0])
	return true


## The words of the page before the engine are the same as those of the menu.
func test_the_page_before_the_engine_has_the_same_words() -> bool:
	var shell := FileAccess.get_file_as_string("res://shell.html")
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		t.check("title: ['%s', '%s']" % [I18n.text("menu.title"), I18n.text("menu.place")] in shell, "%s: the title" % l[0])
		for key: String in ["load.gpuLost", "menu.reload", "load.failedReload", "menu.needKeys"]:
			t.check("'%s'" % I18n.text(key) in shell, "%s: %s" % [l[0], key])
	I18n.language = "en"
	return true


const AUTHORS := {"works": [{"what": "First-person arms (hands and jacket sleeves of the Mixamo character Ch08)", "title": "AK74U | FREE ANIMATION.", "by": "Alexander_Ovelar", "licence": "CC BY 4.0", "url": "https://sketchfab.com/c"}],
	"sounds": [{"title": "Naurua, ryhmä / Laughter, group of people laughing, increasing, interior", "by": "YleArkisto", "licence": "CC BY-NC 4.0", "url": "https://freesound.org/s/2/"}], "thanks": ["Ben", "Kenney"], "notes": ["Changes: scaled to real size."]}


func _words(page: Control) -> String:
	return " | ".join(page.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is Label or n is Button).map(func(n: Node) -> String: return n.text))


func test_the_credits_name_each_author() -> bool:
	var page := CreditsPage.new()
	(t as SceneTree).root.add_child(page)
	page.fill(AUTHORS)
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		for tab: Array in [["game", ["Godot Engine", "OpenStreetMap", "Fira Sans", "Press Start 2P", I18n.text("credits.aiWhat"), "Permission is hereby granted"]], ["models", ["Alexander_Ovelar", "CC BY 4.0", "scaled to real size"]], ["sounds", ["YleArkisto", "CC BY-NC 4.0", "Ben · Kenney"]]]:
			page._set_tab.call(tab[0])
			await (t as SceneTree).process_frame
			for word: String in tab[1]:
				t.check(word in _words(page), "%s, %s: %s" % [l[0], tab[0], word])
			t.check(page._list.get_combined_minimum_size().x <= CreditsPage.WIDE + 1.0, "%s, %s: as wide as the sheet: %.0f" % [l[0], tab[0], page._list.get_combined_minimum_size().x])
	page.fill({"works": [], "sounds": [], "thanks": [], "notes": []})
	page._set_tab.call("models")
	t.check("credits.failed" in _words(page), "without the list it says so")
	I18n.language = "en"
	page.free()
	return true


func test_the_combinations_fit_on_the_page() -> bool:
	var page := ControlsPage.new()
	(t as SceneTree).root.add_child(page)
	for l: Array in I18n.LANGS:
		I18n.language = l[0]
		for row in ControlsPage.TABS:
			page._set_tab.call(row[0])
			await (t as SceneTree).process_frame
			var end := page._combos.position + page._combos.get_combined_minimum_size()
			t.check(end.x <= 1850.0 and end.y <= 1064.0, "%s, %s: to %s" % [l[0], row[0], end])
	I18n.language = "en"
	page.free()
	return true


## Each number key shows its own gun. A missing gun does not move the next one to its key.
func test_a_number_key_shows_its_gun() -> bool:
	var page := ControlsPage.new()
	for row: Array in [
		[Arsenal.START + [Arsenal.NONE, Arsenal.C4, Arsenal.NONE], [1, 2, 0, 3, 4, "book"], [3, 4]],
		[[5, 2, 6, Arsenal.NONE, Arsenal.C4, Arsenal.KATANA], [5, 2, 6, 3, 4, 15, "book"], [4]],
		[[1, 2, 0, 3, 4, Arsenal.NONE], [1, 2, 0, 3, 4, "book"], []],
	]:
		page.guns = PackedInt32Array(row[0])
		var keys := range(1, 10).filter(func(n: int) -> bool: return page.slots().has("Digit%d" % n))
		t.equal(keys.map(func(n: int) -> Variant: return page.slots()["Digit%d" % n][0]), row[1], "the pictures of %s" % [row[0]])
		t.equal(keys.filter(func(n: int) -> bool: return page._lacks("Digit%d" % n)), row[2], "the pale keys of %s" % [row[0]])
	page.free()
	return true


## The letters of the first page are wide: the top of each page has room for them in each language.
func test_the_tops_of_the_pages_fit() -> bool:
	for page: Control in [ControlsPage.new(), SettingsPage.new(), CreditsPage.new(), GuidePage.new(), WarsPage.new()]:
		(t as SceneTree).root.add_child(page)
		if page is SettingsPage:
			page.show_front(true)
		for l: Array in I18n.LANGS:
			I18n.language = l[0]
			await (t as SceneTree).process_frame
			var wide := (page.find_child("Back", true, false).get_parent() as Control).get_combined_minimum_size().x
			t.check(wide <= 1760.0, "%s in %s: %.0f px" % [page.get_script().get_global_name(), l[0], wide])
		page.free()
	I18n.language = "en"
	return true


func test_the_first_page_tells_who_plays_and_how_the_war_is() -> bool:
	var net := load("res://net/net.gd")
	t.equal([net.health_of("wss://k16.example/ws"), net.health_of("ws://127.0.0.1:8813/ws")], ["https://k16.example/healthz", "http://127.0.0.1:8813/healthz"], "the address")
	var page := StartPage.new()
	(t as SceneTree).root.add_child(page)
	for row: Array in [
		["ok players=3 spectators=0 free=10 sectors=29", "3 players at the front, 10 of 29 sectors are free", "Frontē 3 spēlētāji, brīvi 10 no 29 sektoriem", "На фронте 3 игрока, свободно 10 из 29 секторов"],
		["ok players=1 spectators=2 free=1 sectors=29", "1 player at the front, 1 of 29 sectors is free", "Frontē 1 spēlētājs, brīvs 1 no 29 sektoriem", "На фронте 1 игрок, свободен 1 из 29 секторов"],
		["ok players=11 spectators=0 free=21 sectors=29", "11 players at the front, 21 of 29 sectors are free", "Frontē 11 spēlētāju, brīvs 21 no 29 sektoriem", "На фронте 11 игроков, свободен 21 из 29 секторов"],
		["ok players=0 spectators=0 free=0 sectors=29", "Nobody is at the front now, 0 of 29 sectors are free", "Frontē pašlaik neviena nav, brīvi 0 no 29 sektoriem", "На фронте сейчас никого, свободно 0 из 29 секторов"],
		["ok players=100 spectators=0 free=28 sectors=29 later=1", "100 players at the front, 28 of 29 sectors are free", "Frontē 100 spēlētāju, brīvi 28 no 29 sektoriem", "На фронте 100 игроков, свободно 28 из 29 секторов"],
		["ok players=3 spectators=0", "", "", ""], ["<html>busy</html>", "", "", ""],
	]:
		page.tell_front(row[0])
		for i in 3:
			I18n.language = I18n.LANGS[i][0]      # the line follows the language without a new answer
			await (t as SceneTree).process_frame
			t.equal(page._front.text, row[1 + i], "%s: %s" % [I18n.language, row[0]])
			t.check(page._front.get_combined_minimum_size().x <= 700.0, "%s: one line: %.0f px" % [I18n.language, page._front.get_combined_minimum_size().x])
	I18n.language = "en"
	page.free()
	return true
