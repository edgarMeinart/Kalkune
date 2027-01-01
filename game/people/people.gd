extends Node3D
## The missions and the arms dealers (quests.js, shops.js, shopView.js). The server runs them: it writes the texts in the language
## of the player, checks each step, gives the rewards and sells. This page shows them and tells when the player uses the use key.

const HEARD := 40.0              ## m to a dealer who says something
const PICK := 1.0                ## s between two selections of the missions that the screen shows

var quests := Quests.new()
var shops := Shops.new()
var page: QuestPage
var shop_page: ShopPage
var things: QuestThings
var supplies: Supplies            ## the crates of the strongpoints
var first_steps := FirstSteps.new()
var purse := {"money": 0, "own": 0, "gren": [0, 0, 0]}      ## the last `purse` of the server

var _world: World
var _net: Node
var _view := Actor.View.new()
var _open := false               ## the server sent its `welcome`
var _paper: Array = []             ## the lines of the war report of this join, until `report` adds its own
var _hold := 0.0                 ## s that the use key is down for `_hold_for`
var _hold_for := ""
var _real := RealClock.new()
var _shown: Array[Quests.Quest] = []      ## who has the first right to a card and a mark comes first
var _pick_in := 0.0


func setup(world: World) -> void:
	_world = world
	_net = world.module(&"net")
	page = QuestPage.new(world)
	shop_page = ShopPage.new(world)
	things = QuestThings.new(world)
	supplies = Supplies.new(world)
	for n: Node in [shops, page, shop_page, things, supplies, first_steps]:
		add_child(n)
	shops.setup(world)
	first_steps.setup(world, quests, shops)      # before `_pick` below: the first call for help takes its card
	quests.car_at = _car_at
	quests.came.connect(func(_q: Quests.Quest) -> void: _sound("light_click"))
	quests.went_on.connect(func(_q: Quests.Quest) -> void:
		_sound("ui_kill")
		_hold = 0.0)
	quests.told.connect(func(_q: Quests.Quest) -> void: _sound("ui_kill"))
	quests.changed.connect(_on_changed)
	quests.ended.connect(func(q: Quests.Quest) -> void: _sound("music_done" if q.ok else "dry_fire"))
	quests.gone.connect(func(q: Quests.Quest) -> void:
		things.take("q%d" % q.id)
		_pick())
	quests.ticked.connect(page.tick)
	shop_page.buys.connect(_buy)
	shop_page.takes.connect(take_gun)
	shop_page.closes.connect(_on_shop_closed)
	if _net:
		_net.event.connect(_on_event)
		_net.closed.connect(func(_reason: String) -> void: clear())
	var players := world.module(&"players")
	if players:
		players.died.connect(func(_by: int, _w: int, _s: float) -> void: shop_page.close())
	var menu := world.module(&"menu")
	if menu and menu.has_signal("language_changed"):
		menu.language_changed.connect(_on_language)
		menu.options_changed.connect(page.fit)
	if world.has_signal(&"built"):
		if Files.waits:
			shops.load_models()
		else:
			world.built.connect(shops.load_models)


func _sound(title: String, at: Variant = null) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at)



func _note(parts: Array) -> void:
	var hud := _world.module(&"hud")
	if hud:
		hud.note(parts)


func _me() -> int:
	return _net.my_id if _net else 0


func _lives() -> bool:
	var rules := _rules()
	if rules:
		return rules.alive
	return _net != null and _net.mode == "play" and _net.alive


## The rules of `weapons` on this page for a player without a server, else null: he has the dealers, but no missions and no siege.
func _rules() -> Object:
	var weapons := _world.module(&"weapons")
	return weapons.get("local") if weapons else null


func _car_at(c: int) -> Vector3:
	var vehicles := _world.module(&"vehicles")
	return vehicles.pose(c).origin if vehicles and vehicles.has_vehicle(c) else Vector3.INF


# ---------------------------------------------------------------- for the other modules

func shop_open() -> bool:
	return shop_page.shop != null


## The dealers who are there, for the map: [{x, z, title}].
func shop_places() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in shops.list:
		if s.open:
			out.append({"x": s.at.origin.x, "z": s.at.origin.z, "title": shops.title(s)})
	return out


## The calls for help and the goals of the missions for the maps; a spectator has none.
func map_marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	return quests.calls() if _plays() else out


func stats() -> Dictionary:
	return {"quests": quests.list.values().map(func(q: Quests.Quest) -> Dictionary: return q.data),
		"cards": _shown.slice(0, Quests.CARDS).map(func(q: Quests.Quest) -> int: return q.id), "things": things.count(), "crates": quests.crates.size(), "purse": purse, "shops": shops.list.map(func(s: Shops.Shop) -> Array: return [s.id, s.built, ZombieBrain.rounded(s.counter), s.yaw, s.open]), "supplies": supplies.stats(),
		"shop": shop_page.shop.id if shop_page.shop else "", "picked": shop_page.picked}


## The quest, the crate or the survivor that the use key is for, as Quests.usable; `with` = the names in its text.
func _find_use() -> Dictionary:
	var feet := _world.player.position
	var folk := _world.module(&"folk")
	var f: Dictionary = folk.use_at(feet) if folk else {}
	var u := quests.usable(feet, _me()) if f.get("rank", UseKey.THING) != UseKey.WOUNDED else {}
	return u if u else f


## What the use key does here, before the doors: the missions, the crates, the survivors, the dealers.
func usable(_from: Vector3, _to: Vector3) -> Dictionary:
	if not _lives() or _net.seated or shop_open():
		return {}
	var feet := _world.player.position
	var u := _find_use()
	if u:
		var text := I18n.text(u.text, u.get("with", {}))
		if _hold_for == u.key and _hold > 0.0:
			text += " %d%%" % roundi(100.0 * _hold / u.hold)
		return {"rank": u.get("rank", UseKey.THING), "dist": 0.0, "parts": [text], "text": text, "use": _press.bind(u)}
	var s := shops.at(feet)
	if s and Shops.faces(s, _world.player.camera.global_position, _world.player.yaw):
		return {"dist": 0.0, "parts": [&"shop"], "text": I18n.text("shop.hint", {"name": shops.title(s)}), "use": open_shop.bind(s)}
	return supplies.usable(feet)


func _press(u: Dictionary) -> void:
	if u.hold > 0.0:
		_hold = 0.0
		_hold_for = u.key
	else:
		_do(u)


func _do(u: Dictionary) -> void:
	_net.send(u.event)
	if u.has("sound"):
		_sound(u.sound)


# ---------------------------------------------------------------- the missions

## A spectator gets the missions of the `welcome` too, but no news of them.
func _plays() -> bool:
	return _net != null and _net.mode == "play"


func _carries(q: Quests.Quest) -> String:
	var carrier: int = int(q.step.carrier) if q.step.get("carrier") != null else 0
	if carrier == 0:
		return ""
	var players := _world.module(&"players")
	return I18n.text("quest.you") if carrier == _me() else I18n.text("quest.other", {"name": players.name_of(carrier) if players else str(carrier)})


func _on_changed(q: Quests.Quest) -> void:
	var kind := q.thing()
	things.put("q%d" % q.id, kind, Quests.point(q.step.thing if q.step.get("thing") != null else q.step.get("p")), q.id)
	page.drop_card(q.id)
	_pick()


## Selects the missions that the screen shows here and now.
func _pick() -> void:
	_pick_in = PICK
	var feet := _world.player.position
	_shown.clear()
	if _plays():
		_shown = quests.shown(feet)
	var rows: Array[Array] = []
	for q: Quests.Quest in _shown.slice(0, Quests.CARDS):
		rows.append([q, quests.away(q, feet), _carries(q)])
	page.show_cards(rows)


func _on_language() -> void:
	for id in quests.list:
		page.drop_card(id)
	_pick()
	if shop_open():
		shop_page.title = shops.title(shop_page.shop)
	shop_page.draw()


# ---------------------------------------------------------------- the dealers

func open_shop(s: Shops.Shop) -> void:
	first_steps.did("buy")            # the page takes the game away: `step` does not see it
	_read_kit()
	shop_page.title = shops.title(s)
	shop_page.open(s)
	var menu := _world.module(&"menu")
	if menu and menu.has_method("take_mouse"):
		menu.take_mouse(self)
	else:
		_world.player.active = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sound("ui_click")


func _on_shop_closed() -> void:
	var menu := _world.module(&"menu")
	if menu and menu.has_method("give_back"):
		menu.give_back(self)
	else:
		_world.player.active = _lives()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _read_kit() -> void:
	var weapons := _world.module(&"weapons")
	shop_page.purse = purse
	shop_page.armor = float(weapons.armor) if weapons else 0.0
	shop_page.kit = weapons.kit.k if weapons else _net.kit.get("k", []) if _net else []
	shop_page.in_hand = _net.weapon if _net else 255


func _buy(id: String) -> void:
	if not Shops.stop(id, purse, shop_page.armor).is_empty():
		return
	var ev := {"t": "buy", "s": shop_page.shop.index, "i": id}
	var rules := _rules()
	if rules:
		rules.send(ev)
		_on_purse(rules.purse.merged({"why": "buy"}))
	else:
		_net.send(ev)


## The bought gun goes into the kit: the pistol slot, or the main slot that is in the hand.
func take_gun(w: int) -> void:
	var weapons := _world.module(&"weapons")
	if weapons:
		if not Guns.list[w].cls in ["blade", "launcher"]:          # it has a place of its own
			var kit: Dictionary = weapons.kit.duplicate(true)
			kit.k[2 if Guns.list[w].cls == "pistol" else 1 if int(kit.k[1]) == _net.weapon else 0] = w
			weapons.set_kit(kit)
			weapons.flush_kit()
		weapons.select(w)
	_sound("weapon_pickup")
	_read_kit()
	shop_page.draw()


func _on_purse(ev: Dictionary) -> void:
	var fresh := Shops.bought(int(purse.own), int(ev.own))
	var money := int(ev.money) - int(purse.money)
	purse = {"money": int(ev.money), "own": int(ev.own), "gren": ev.gren, "flares": int(ev.get("flares", -1)), "bag": ev.get("bag", {})}
	if ev.get("why", "") == "event" and money > 0:
		_note([&"money", "+" + Shops.price(money), I18n.text("local.paid")])
	if not shop_open():
		return
	_read_kit()
	if ev.get("why", "") == "buy" and fresh >= 0:
		# the module `weapons` hears of the new gun by the same event, maybe after this one
		take_gun.call_deferred(fresh)
	else:
		shop_page.draw.call_deferred()


# ---------------------------------------------------------------- the server

func _put_crate(ev: Dictionary) -> void:
	var id := int(ev.id)
	quests.crates[id] = Quests.point(ev.p)
	if not supplies.put(id, quests.crates[id]):
		things.put("c%d" % id, "crate", quests.crates[id], id)


## The crates of the strongpoints are at their places, all others are things.
func _sort_crates() -> void:
	supplies.begin()
	for id: int in quests.crates:
		if supplies.put(id, quests.crates[id]):
			things.take("c%d" % id)
		else:
			things.put("c%d" % id, "crate", quests.crates[id], id)


## The dealer of a sector comes, or packs his things before an attack.
func _on_dealer(ev: Dictionary) -> void:
	var s := shops.change(int(ev.s), ev.open)
	if s == null or s.open:
		return
	if shop_page.shop == s:
		shop_page.close()
	if s.built and s.at.origin.distance_to(_world.player.position) < HEARD:
		page.show_line(I18n.text("shop.dealer"), I18n.text("shop.packs"), false)
		_sound("cloth", s.feet)


func _on_event(ev: Dictionary) -> void:
	quests.step(_real.step())      # the time before this event does not count for what it brings
	first_steps.take(ev)
	match ev.t:
		"welcome":
			clear()
			_open = true
			_paper = []
			shops.take(ev.get("dealers", []))
			for q: Dictionary in ev.get("quests", []):
				quests.take(q)
			for c: Dictionary in ev.get("crates", []):
				if ev.has("dealers"):
					quests.crates[int(c.id)] = Quests.point(c.p)
				else:
					_put_crate(c)
			_sort_crates.call_deferred()      # the module `sectors` hears of this event after this one
		"quest":
			quests.take(ev.q)
		"qend":
			quests.end(ev)
		"say":
			var radio: bool = ev.get("radio", false)
			if radio or ev.get("f") != null:         # only the radio and the survivors speak
				var folk := _world.module(&"folk")
				var survivor: String = folk.name_of(int(ev.f)) if folk and ev.get("f") != null else ""
				var audio := _world.module(&"audio")
				page.show_line(survivor if survivor else I18n.text("radio"), str(ev.text), radio)
				_sound("cloth" if not radio else "call_radio" if audio and audio.has("call_radio") else "light_click")
		"bark":
			var folk := _world.module(&"folk")
			var words := Barks.text(ev, folk.squads.name_of) if folk and ev.get("radio", false) else ""      # the squads show their own lines
			if words:
				page.show_line(I18n.text("radio"), words, true)
				var audio := _world.module(&"audio")
				_sound("call_radio" if audio and audio.has("call_radio") else "light_click")
		"news":
			if ev.get("items"):
				_paper = ev.items
				page.show_report(str(ev.title), ev.items)
		"report":
			var more := Away.lines(ev, _world.module(&"sectors"))
			if more:
				page.show_report(I18n.text("away.title"), _paper + more)
			_paper = []
		"crate":
			_put_crate(ev)
		"crateoff":
			var id := int(ev.id)
			var by := int(ev.by) if ev.get("by") != null else 0
			var ours := supplies.off(id, by)
			if quests.crates.has(id):
				if by or not ours:      # a crate that somebody only locks says nothing
					_sound("door_creak", quests.crates[id])
				quests.crates.erase(id)
				things.take("c%d" % id)
			if ev.get("by") != null and int(ev.by) == _me():
				_note([&"vest", &"check", I18n.text("crate.taken")])
		"dealer":
			_on_dealer(ev)
		"fury":
			_note([&"fire", PeopleUi.clock(ev.left), I18n.text("fury")])
		"purse":
			_on_purse(ev)
		"nobuy":
			_note([{"icon": "money", "cls": "ban"}])
			shop_page.refuse(str(ev.why))
			_sound("shop_no")


func clear() -> void:
	_open = false
	_hold_for = ""
	shop_page.close()
	quests.clear()
	things.clear()
	page.clear()
	first_steps.clear()


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or shops.list.is_empty():
		return
	_view.eye = camera.global_position
	_view.planes = camera.get_frustum()
	var players := _world.module(&"players")
	shops.step(delta, _view, players)
	if not _open:
		return
	quests.step(_real.step())
	supplies.step(delta, _view.eye)
	_step_hold(delta)
	_pick_in -= delta
	if _pick_in <= 0.0:
		_pick()
	var menu := _world.module(&"menu")
	var shows: bool = not shop_open() and (menu == null or menu.open_page == "")
	if not _lives():
		first_steps.rest()
	elif shows and _world.player.active:
		first_steps.step(delta)
	page.show_marks(_marks())
	var map := _world.module(&"map")
	page.step(delta, shows, _world.player.active and not (map and map.open))


## The use key held at a hidden thing, a switch or a wounded survivor.
func _step_hold(delta: float) -> void:
	if _hold_for.is_empty():
		return
	var u := _find_use() if _lives() else {}
	if u.get("key", "") != _hold_for or not (Input.is_action_pressed("use") or _world.player.keys.get(&"use", false)):
		_hold = 0.0
		_hold_for = ""
		return
	_hold += delta
	if _hold >= u.hold:
		_hold = 0.0
		_hold_for = ""
		_do(u)


## The marks in the view: first the wounded survivors, the nearest first, because they die in less than a minute; then the first
## call for help of a new player, the marks of the first steps, the missions.
func _marks() -> Array[Array]:
	var out: Array[Array] = []
	if not _lives():
		return out
	var feet := _world.player.position
	var folk := _world.module(&"folk")
	if folk:
		for n: Survivor in folk.wounded():
			out.append([n.position + Vector3(0, 0.9, 0), Color("d8492e"), false, n.left()])
		out.sort_custom(func(a: Array, b: Array) -> bool: return feet.distance_squared_to(a[0]) < feet.distance_squared_to(b[0]))
		var target: Vector3 = folk.squads.orders.marked() if folk.get("squads") else Vector3.INF
		if target != Vector3.INF:
			out.push_front([target, PeopleUi.CREAM, true])
	var goals: Array[Array] = []
	for q in _shown:
		var at := quests.mark(q, feet)
		if at.is_finite():
			(out if q.id == quests.first else goals).append([at, PeopleUi.BRASS])
	var steps := first_steps.marks()
	if first_steps.evening.on and steps:      # after two wounded his step still has its mark
		out.insert(mini(out.size(), Quests.MARKS - 1), steps[0])
	else:
		out.append_array(steps)
	out.append_array(goals)
	return out.slice(0, Quests.MARKS)
