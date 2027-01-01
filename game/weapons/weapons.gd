class_name Combat
extends Node3D
## The guns of the own player and all that flies (game.js, the combat part): fire modes, magazines, recoil, the sights,
## bullets, rockets, C4, grenades, armor, the wheel and the inventory. With a server the module `net` carries the events;
## without one LocalRules answers them.

const FUSES: Array[int] = [0, 5, 10, 20, 30]      ## s; 0 = radio
const BURST := 3
const HEAT_MAX := 0.01
const HEAT_DECAY := 0.01
const RECOVER_DELAY := 0.08       ## s after the last shot the view returns; an automatic gun waits 1.5 shots
const RECOVER_TAU := 0.18
const LEGS_WAIT := 0.25           ## s without a move before the bipod opens
const KIT_WAIT := 0.3             ## s: the kit goes to the server this long after its last change
const LAMP_REACH := 60.0
const ARC_DOTS := 40
const THROWN: Array[int] = [0, 1, 2, Grenades.BOTTLE]      ## what the key of the grenades throws, in the order of the next key
const HP := 100
## The factors of a stance: view climb, spread from the hip, in the sights, heat of a burst, breath sway.
const STAND := {"kick": 1.0, "hip": 1.0, "ads": 1.0, "heat": 1.0, "sway": -1.0}
const PRONE := {"kick": 0.65, "hip": 0.6, "ads": 0.6, "heat": 1.0, "sway": 0.45}
const BIPOD := {"kick": 0.25, "hip": 0.35, "ads": 0.5, "heat": 0.5, "sway": 0.15}
const REST := {"kick": 0.55, "hip": 0.55, "ads": 0.6, "heat": 0.7, "sway": 0.35}      ## on a sill without a bipod

var world: World
var models := GunModels.new()
var trace: ShotTrace
var hands: FirstPerson
var scope: Scope
var shots: Shots
var rockets: Rockets
var charges: Charges
var grenades: Grenades
var devices: Devices
var throw_view: ThrowView
var blade: Katana
var saw: Chainsaw
var binoculars: Binoculars
var wheel: WeaponWheel
var inventory: Inventory
var icons: GunIcons
var local: LocalRules               ## null = a server has the rules

var view := Transform3D.IDENTITY    ## the camera as this frame draws it
var alive := false
var hp := 0
var armor := 0
var money := 0
var own := Arsenal.free_guns()
var grenade_count: Array[int] = [2, 2, 0]
var bag := {}                         ## charge, claymore, travel, strike: how many; {} = this server does not know them
var bottles := -1                     ## of the quiet mode; -1 = this server does not know them
var flares := -1                      ## hand flares; -1 = this server does not know them
var kit: Dictionary = Arsenal.load_kit()
var carried: Array[int] = Arsenal.carried(kit, own)
var current := Arsenal.NONE         ## the gun in the hand; 255 = none
var ammo: Array[int] = []           ## −1 = dead
var always_active := false          ## for tests: there is no mouse to capture

## For the module `players` (player.gd).
var sensitivity := 1.0
var move_factor := 1.0
var aiming := false
var view_offset := Vector2.ZERO
var view_roll := 0.0
var wheel_open: bool:
	get:
		return wheel != null and wheel.open
var page_open: bool:
	get:
		return inventory != null and inventory.open
var aimed: float:
	get:
		return _eased
var aim_held: bool:
	get:
		return _aim_held
var since_shot: float:              ## s
	get:
		return _since

var _pref := 1
var _mode_at: Array[int] = []
var _last_fire: Array[float] = []
var _now := 0.0
var _firing := false
var _aim_held := false
var _burst := 0
var _reload := {}                   ## {w, from, until, load (Arsenal.Load), missing, rounds (those that are in), shot (a shot waits for its end)}
var _wants_load := false            ## a reload waits for the bolt
var _seq := 0
var _ads := 0.0
var _eased := 0.0
var _ads_gun := -1
var _heat := 0.0
var _debt := 0.0
var _since := INF
var fire: FireModule                  ## the stream and what burns; null = the module is not there
var _jet := {}                        ## the own valve is open: {t, spent, next, n}
var _jet_n := 0
var _barrel := 0.0                    ## the shots whose heat is still in the barrel
var _wisp := 0.0                      ## s until its next puff of smoke
var _recover := RECOVER_DELAY
var _push := 0.0                       ## 0..1: he holds a door
var _still := 0.0
var _legs_open := false
var _legs := 0.0
var _deployed := false
var _device := false
var _torch := false
var _torch_lent := false                    ## … it went on by itself for the work at a wall
var _fuse := 0
var _nade := 0
var _flare_at := INF                  ## when the own flare was struck; INF = none in the hand
var _gripping := false
var _soft := false
var _detonator := 0.0
var _hip_fov := 72.0
var _look := Vector2.ZERO
var _kit_wait := 0.0
var _slots := {}
var lent: ThrowView = null         ## the hands do something else
var vault_view: VaultView = null   ## the hands on a low fence
var _wheel_time := -9.0
var _throw_data: Dictionary
var _gun_anims: Dictionary
var _meta: Dictionary
var _bag: Node3D                    ## the charge and the detonator in the hands
var _charge: Node3D
var _remote: Node3D
var _kick := 0.0
var _arc: MeshInstance3D
var _arc_end := Vector3.INF
var _items: Dictionary[int, Dictionary] = {}
var _welcomed := false
var _look_id := -1
var _seat_seen := {}


func setup(game: World) -> void:
	world = game
	for w in Arsenal.guns.size():
		ammo.append(-1)
		_mode_at.append(0)
		_last_fire.append(-99.0)
	_pref = kit.k[0]
	trace = ShotTrace.new(world)
	_hip_fov = world.player.camera.fov
	for file: String in ["weapons", "attachments", "c4"]:
		if not models.add_file(file, await Files.fetch("models/%s.glb" % file, Files.FLAT)):
			push_error("weapons: no %s.glb" % file)
			return
	if Files.waits:
		_load_more()
	else:
		await _load_more()
	_meta = await Files.json("models/chars_meta.json")
	_gun_anims = await Files.json("models/weapon_anims.json")
	_throw_data = (await Files.json("models/anims_meta.json")).throw
	scope = Scope.new()
	add_child(scope)
	if world.module(&"environment"):
		world.module(&"environment").feed(scope)
	hands = FirstPerson.new()
	hands.setup(models, _meta, _gun_anims, scope)
	world.player.camera.add_child(hands)
	hands.clip_event.connect(_on_clip)
	throw_view = ThrowView.new(hands, _throw_data)
	throw_view.bottle = func() -> Node3D: return bottle_model(my_id(), true)
	throw_view.released.connect(_launch)
	throw_view.happened.connect(_on_throw_event)
	shots = Shots.new(self)
	rockets = Rockets.new(self)
	charges = Charges.new(self)
	grenades = Grenades.new(self)
	devices = Devices.new(self)
	blade = Katana.new(self)
	saw = Chainsaw.new(self)
	binoculars = Binoculars.new(self)
	icons = GunIcons.new(models)
	for node: Node in [shots, rockets, charges, grenades, devices, icons, blade, saw, binoculars]:
		add_child(node)
	_make_bag()
	_make_arc()
	_load_gear()
	var page := CanvasLayer.new()
	page.name = "Pages"
	page.layer = 15           # over the HUD, under the map and the menu
	add_child(page)
	wheel = WeaponWheel.new(self)
	inventory = Inventory.new(self)
	page.add_child(wheel)
	page.add_child(inventory)
	var net := world.module(&"net")
	if net:
		net.event.connect(_from_net)
		net.closed.connect(_leave)
		net.mode_changed.connect(_on_mode)
	if net == null or is_debug() or net.mode == "play" and net.alone:
		_play_alone()


## Draws what the first shot, blast, scope and grenade need, as specks before the eye: the driver compiles the shaders now.
func warm_up() -> void:
	var at := world.player.camera.global_transform * Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -0.3, -1.5))
	var specks := Node3D.new()
	specks.transform = at
	add_child(specks)
	var far := Node3D.new()          # the guns, the rocket and the charge of the world where no lamp shines: another program
	far.top_level = true
	far.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Shaders.places(world.player.camera)[1])
	specks.add_child(far)
	far.add_child(models.held("charge", false))
	for finish in 2:
		var mods := Arsenal.default_mods(1)
		mods[Arsenal.SKIN] = finish
		far.add_child(models.fitted(1, mods, false).node)
	for own_hands: bool in [true, false]:
		specks.add_child(models.held("charge", own_hands))
		for finish in 2:           # as built, painted
			var mods := Arsenal.default_mods(1)
			mods[Arsenal.SKIN] = finish
			mods[Arsenal.SIGHT] = Arsenal.options(1, Arsenal.SIGHT)[1]
			specks.add_child(models.fitted(1, mods, own_hands).node)
	var lens := GunModels.disc(1.0)
	lens.material_override = scope.material
	specks.add_child(lens)
	var flame := MuzzleFlash.new(true, 1)
	flame.hold()
	specks.add_child(flame)
	for m: Material in [shots.material_override, _arc.material_override, charges.bright]:
		var speck := GunModels.disc(1.0)
		speck.material_override = m
		specks.add_child(speck)
	# a lamp in reach is another program of each material
	for light: bool in [false, true]:
		if light:
			flash("heat", at.origin, 0.001)
			var lamp := OmniLight3D.new()
			lamp.light_energy = 0.0001
			specks.add_child(lamp)
		fx_call(&"warm", [at.origin])
		await Shaders.settle(get_tree())
	specks.queue_free()


func _on_mode(mode: String, _problem: String) -> void:
	if mode == "play" and world.module(&"net").alone:
		_play_alone()
	elif mode != "play" and local and not is_debug():
		local = null
		die()
		_clear_world()


## The rules of the server on this page.
func _play_alone() -> void:
	if local == null:
		local = LocalRules.new(world)
		local.event.connect(_from_rules)
		var net := world.module(&"net")
		var alone: bool = net != null and net.alone and not is_debug()
		if net and net.has_signal("unsent"):         # what the other modules tell the server
			net.unsent.connect(local.send)
		local.begin(alone)
		if alone:
			var at := local.yard_place()
			world.player.place(vec(at.p), at.yaw)
	revive()


## The page of a developer plays without the server.
static func is_debug() -> bool:
	return OS.has_environment("KALKUNE_DEBUG") or OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(location.search).has('debug')", true))


## The grenades come after the start of the game, as in the old one.
func _load_gear() -> void:
	await Files.turn(&"gear")
	models.add_file("gear", await Files.fetch("models/gear.glb", Files.FLAT))
	models.add_file("field_kit", await Files.fetch("models/field_kit.glb", Files.FLAT))
	Files.over(&"gear")


## The other guns. The server tells which of them are his, and the page joins it when they are here.
func _load_more() -> void:
	await Files.turn(&"guns")
	for file: String in ["weapons_more", "arsenal", "arsenal2"] if Files.waits else ["arsenal", "arsenal2"]:      # without a page weapons.glb is whole (tools/later.mjs)
		if not models.add_file(file, await Files.fetch("models/%s.glb" % file, Files.FLAT)):
			push_error("weapons: no %s.glb" % file)
	Files.over(&"guns")


# ---------------------------------------------------------------- the other modules

## The method of the module `audio`, when it is there.
func sound(method: StringName, args: Array) -> Object:
	var audio := world.module(&"audio")
	if audio == null:
		return null
	var out: Variant = audio.callv(method, args)
	return out if out is Object else null


func fx_call(method: StringName, args: Array) -> Variant:
	var fx := world.module(&"fx")
	return fx.callv(method, args) if fx else null


func flash(kind: String, at: Vector3, strength := 1.0, also: Array = []) -> Object:
	return fx_call(&"flash", [at, kind, strength, also])


## A short text or pictograms under the crosshair. `parts`: strings and {icon, cls} or {gun}.
func note(parts: Array, words := "") -> void:
	var hud := world.module(&"hud")
	if hud:
		hud.note(parts, words)


## The text `key` in the language of the player.
func text(key: String, params := {}) -> String:
	return I18n.text(key, params)


## A name of a data file (it is Russian) in the language of the player.
func named(title: String) -> String:
	return I18n.named(title)


func online() -> bool:
	var net := world.module(&"net")
	return local == null and net != null and net.mode == "play" and _welcomed


func my_id() -> int:
	var net := world.module(&"net")
	return net.my_id if local == null and net else LocalRules.ME


## For the plan of a storey with its floor at `z`: the charges and the vests.
func plan_marks(z: float) -> Array:
	var out := []
	for c: Charges.Charge in charges.all.values():
		var p := c.node.position
		if p.y >= z - 0.2 and p.y < z + 2.6:
			out.append({"x": p.x, "z": p.z, "square": true, "color": Color("ff8a00") if c.own else Color("7a4a00")})
	for it: Dictionary in _items.values():
		if absf(it.p.y - z) < 0.15:
			out.append({"x": it.p.x, "z": it.p.z, "color": Color("2c6fbb")})
	return out


## An event for the rules: the server, or those of this page.
func tell(ev: Dictionary) -> void:
	if local:
		local.send(ev)
	elif online():
		world.module(&"net").send(ev)


static func point(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func unit(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## {c, s, view, lean} of the own seat in a vehicle, or {}.
func seat() -> Dictionary:
	var vehicles := world.module(&"vehicles")
	return vehicles.seat_state() if vehicles and vehicles.has_method("seat_state") else {}


## `eye` = he gets into a seat or out of it; `thrown` = he flies out of a crashing car, or lies after it.
func _on_the_way() -> Dictionary:
	var vehicles := world.module(&"vehicles")
	if vehicles == null or vehicles.get("seats") == null:
		return {"eye": false, "thrown": false}
	return {"eye": vehicles.seats.eye_moves(), "thrown": not vehicles.seats.thrown.is_empty()}


## The own player has a gun of a BTR or the wheel of a car: the hands are away.
func _crew(s: Dictionary) -> bool:
	return not s.is_empty() and (int(s.s) == 0 or _in_hull(s))


## He sits in a BTR, and his gun is not in the port of his seat.
static func _in_hull(s: Dictionary) -> bool:
	return s.get("btr", false) and not s.get("port", false)


# ---------------------------------------------------------------- for the modules `players`, `net` and `hud`

## Gun `w` with the modules `mods` for the hands of another player: {node, S} (GunModels.fitted).
func fitted(w: int, mods: Array) -> Dictionary:
	return models.fitted(w, mods)


## "charge", "detonator", "f1", "rgd5", "rdg2": what a hand holds.
func held_model(title: String) -> Node3D:
	return models.held(title)


func state_flags() -> int:
	return (8 if _device or _torch else 0) | (64 if world.player.mounted else 0)


## How the gun in the hand lies on a sill: "bipod", "rest", or "" = it cannot (the RPG-7 needs room behind it).
func sill_gun() -> String:
	if not alive or page_open or not Arsenal.is_bullet(current):
		return ""
	return "bipod" if gun_stats().bipod else "rest"


func gun_stats(w := -1) -> Arsenal.Stats:
	if w < 0:
		w = current
	return Arsenal.effective(w, kit.m[w])


func fire_mode(w := -1) -> String:
	if w < 0:
		w = current
	if Arsenal.is_blade(w) or Arsenal.is_saw(w):
		return ""
	var modes := gun_stats(w).modes
	return modes[_mode_at[w]] if _mode_at[w] < modes.size() else "semi"


## For the checks in a browser (net/debug.gd).
func stats() -> Dictionary:
	if charges == null:            # a check can ask before the setup
		return {}
	var fx := world.module(&"fx")
	return {"gun": gun_state(), "hp": hp, "charges": charges.all.size(), "marks": fx.marks.count if fx else 0}


func gun_state() -> Dictionary:
	if not alive or current == Arsenal.NONE or _crew(seat()):
		return {}
	var e := gun_stats()
	return {"w": current, "n": maxi(0, ammo[current]), "max": e.mag, "mode": fire_mode() if e.modes else "", "c4": current == Arsenal.C4, "fuse": FUSES[_fuse], "radio": charges.radio(),
		"legs": _deployed, "rest": world.player.mounted and not _deployed, "device": _device or _torch,
		"reload": clampf((_now - _reload.from) / (_reload.until - _reload.from), 0.0, 1.0) if _reload.get("w", -1) == current else null}


func nades_state() -> Dictionary:
	return {"counts": grenade_count, "k": _nade, "flares": flares, "lit": _flare_at < INF, "mines": int(bag.get("claymore", -1)), "bottles": bottles} if alive and seat().is_empty() else {}


func breath_state() -> float:
	return hands.breath() if hands and _eased > 0.9 else NAN


## {list, w, time}: the carried guns, the one in the hand, the time of the last change; {} before the first.
func slots_state() -> Dictionary:
	return _slots


## The menu may show the button of the inventory.
func can_open_kit() -> bool:
	return alive and seat().is_empty()


func open_kit() -> void:
	inventory.toggle()


# ---------------------------------------------------------------- life

## The own player lives (again).
func revive() -> void:
	alive = true
	_reset()
	if local:
		local.spawn(kit)


func die() -> void:
	alive = false
	hp = 0
	armor = 0
	ammo.fill(-1)
	current = Arsenal.NONE
	_reset()
	_device = false                    # the lamp on the chest stays on
	if wheel:
		wheel.close()
	if inventory.open:
		inventory.close()
	_show_hands()


## A journey begins: he is nowhere, but he keeps all that he has.
func leave_for() -> void:
	alive = false
	_reset()
	if wheel:
		wheel.close()
	if inventory.open:
		inventory.close()
	_show_hands()


func arrive() -> void:
	alive = true
	_reset()
	if current == Arsenal.NONE:
		current = _pref
	_show_hands()


func _reset() -> void:
	_reload = {}
	_firing = false
	_burst = 0
	_heat = 0.0
	_debt = 0.0
	_ads = 0.0
	_eased = 0.0
	_gripping = false
	throw_view.cancel(true)
	if blade:
		blade.cancel()
		saw.cancel()
	if lent:
		lent.cancel(true)
		lent = null


## The connection is gone.
func _leave(_reason := "") -> void:
	_welcomed = false
	if local:
		return
	die()
	_clear_world()


func _clear_world() -> void:
	_torch = false
	_torch_lent = false
	shots.clear()
	rockets.clear()
	charges.clear()
	grenades.clear()
	devices.clear()
	for id: int in _items.keys():
		_remove_item(id)


# ---------------------------------------------------------------- input

func _is_active() -> bool:
	return always_active or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if wheel == null:
		return
	if event.is_action_pressed("inventory") and not event.is_echo():
		inventory.toggle()
		get_viewport().set_input_as_handled()
		return
	if inventory.open or not _is_active():
		return
	if event is InputEventMouseMotion:
		blade.moved(event.screen_relative)
		if wheel.open:
			wheel.move(event.relative)
			get_viewport().set_input_as_handled()
		return
	if event.is_echo():
		return
	if event.is_action("fire"):
		trigger(event.is_pressed())
	elif event.is_action("binoculars"):
		binoculars.key(event.is_pressed())
	elif event.is_action("aim"):
		if binoculars.up:
			pass
		elif wheel.open:
			if event.is_pressed():
				wheel.close()
		elif Arsenal.is_blade(current):
			if event.is_pressed():
				blade.block()
		elif Arsenal.is_saw(current):
			_aim_held = event.is_pressed()
			saw.aim(_aim_held)
		elif Options.opts.aimToggle:
			if event.is_pressed():
				_aim_held = not _aim_held
		else:
			_aim_held = event.is_pressed()
	elif event.is_action("wheel"):
		if event.is_pressed():
			_open_wheel()
		elif wheel.open and wheel.moved():
			select(wheel.picked())
	elif event.is_action("grenade"):
		grip(event.is_pressed())
	elif event.is_action("flare"):
		flare_key(event.is_pressed())
	elif event.is_pressed():
		_press(event)


func _press(event: InputEvent) -> void:
	if binoculars.up and binoculars.press(event):
		return
	for i in 6:
		if event.is_action("weapon_%d" % (i + 1)):
			select(Arsenal.places(kit, own)[i])
			return
	if event.is_action("reload"):
		start_reload(current)
	elif event.is_action("fire_mode"):
		next_mode()
	elif event.is_action("device"):
		toggle_device()
	elif event.is_action("next_grenade"):
		next_grenade()
	elif event.is_action("detonate"):
		detonate()
	elif event.is_action("fuse"):
		cycle_fuse()
	elif event.is_action("next_weapon"):
		_cycle(1)
	elif event.is_action("previous_weapon"):
		_cycle(-1)
	elif event.is_action("use") and alive:
		var c := charges.aimed(view.origin, -view.basis.z)
		if c:
			tell({"t": "defuse", "id": c.id})
			_act("Use")
			get_viewport().set_input_as_handled()


func _act(title: String) -> void:
	var players := world.module(&"players")
	if players:
		players.act(title)


## The left mouse button.
func trigger(down: bool) -> void:
	if binoculars.up:
		if down:
			binoculars.fire()
		return
	if down and wheel.open:
		select(wheel.picked())
		return
	if Arsenal.is_blade(current):
		_firing = false
		blade.press(down)
		return
	if Arsenal.is_saw(current):
		_firing = false
		saw.press(down)
		return
	_firing = down
	if not down or _burst > 0 or not alive or current == Arsenal.NONE:         # a burst runs to its end
		return
	_cut_reload()
	if fire_mode() == "burst":
		_burst = BURST
	if ammo[current] == 0 and _reload.is_empty():
		sound(&"play", ["dry_fire"])
	_try_fire()


## The hands do the work of `view` (module `works`): no shot, no aim, no grenade until it ends.
func lend(view_: ThrowView) -> void:
	trigger(false)
	_burst = 0
	_aim_held = false
	lent = view_


## The player goes over a low fence in `time` s: the left hand lies on `top` (world), the gun goes aside.
func vault(top: Vector3, out: Vector3, time: float) -> void:
	if lent or throw_view.active or not hands.visible or not _reload.is_empty():
		return
	if vault_view == null:
		vault_view = VaultView.new(hands, _throw_data)
	vault_view.begin(top, out, time)
	lend(vault_view)


func hold_aim(down: bool) -> void:
	_aim_held = down


# ---------------------------------------------------------------- the frame

func _process(delta: float) -> void:
	if inventory == null:
		return
	var dt := minf(delta, 0.05)
	_now += dt
	if local:
		local.tick(dt)
	view = world.player.camera.get_global_transform_interpolated()
	if not _is_active() or world.player.blind:          # the world map has the mouse
		_firing = false
		_aim_held = false
		if world.player.blind and wheel.open:
			wheel.close()
	_refresh_arms()
	var s := seat()
	s = s.merged({"eye": _on_the_way().eye})
	if s != _seat_seen:           # in, out, another seat or view: the hands show or hide
		_seat_seen = s
		_show_hands()
	var move := _motion()
	_move_bipod(dt, move)
	_move_aim(dt, move)
	if alive and current != Arsenal.NONE and (_burst > 0 or (_firing and fire_mode() == "auto")):
		_try_fire()
	_move_jet(dt)
	rockets.step(dt)
	shots.step(dt)
	var stance := _stance()
	move.sway = stance.sway
	move.legs = _legs_open
	var free: bool = not throw_view.active and not (lent != null and lent.active)
	var cuts := free and (blade.holds() or saw.holds()) and hands.gun != null and hands.visible
	hands.restore_bones(not free or cuts)
	if cuts:
		hands.keep_bones()
	hands.update(dt, move, _eased)
	if cuts and blade.holds():
		blade.show_hands(dt)
	elif cuts:
		saw.show_hands(dt)
	# both arms push against a door (zombies/doors.gd): the gun is low
	var zombies := world.module(&"zombies")
	_push = move_toward(_push, 1.0 if zombies and zombies.doors and zombies.doors.holds() else 0.0, dt / 0.22)
	if _push > 0.0 and hands.visible:
		var low := smoothstep(0.0, 1.0, _push)
		hands.transform = Transform3D(Basis.from_euler(Vector3(-0.55, 0.25, 0.2) * low), Vector3(0.0, -0.16, 0.05) * low) * hands.transform
	binoculars.step(dt)
	_cool_barrel(dt)
	scope.update(view, world.player.camera)
	_move_throw(dt)
	if lent:
		if not alive or s.has("c"):        # dead or in a vehicle: no way back for the hands
			lent.cancel(true)
		lent.update(dt)
		if not lent.active:
			lent = null
	_move_devices()
	charges.step(dt)
	_end_reload()
	_move_bag(dt)
	if _kit_wait > 0.0:
		_kit_wait -= dt
		if _kit_wait <= 0.0:
			_flush_kit(true)
	if wheel.open and not alive:
		wheel.close()
	_pick_near()
	_tell_players()


## The arms of the look that the player chose, from the module `players`.
func _refresh_arms() -> void:
	var players := world.module(&"players")
	if players == null:
		return
	var net := world.module(&"net")
	var id: int = net.look if net else 0
	if id == _look_id:
		return
	_look_id = id
	hands.set_arms(players.first_person(id), players.looks[id].body)


func _motion() -> FirstPerson.Motion:
	var player := world.player
	var out := FirstPerson.Motion.new()
	out.speed = 0.0 if world.player.mounted else Vector2(player.velocity.x, player.velocity.z).length()
	out.on_floor = player.on_floor
	out.crouched = player.crouched
	out.hold = Input.is_action_pressed("sprint") and _is_active()
	var look := Vector2(player.yaw, player.pitch)
	out.turn = -Vector2(wrapf(look.x - _look.x, -PI, PI), look.y - _look.y)      # right and down are positive
	_look = look
	return out


func _stance() -> Dictionary:
	return BIPOD if _deployed else REST if world.player.mounted or seat().get("port", false) else PRONE if world.player.prone else STAND


## The view turns by the recoil: that is no move of the mouse.
func _turn(yaw: float, pitch: float) -> void:
	world.player.look(yaw, pitch)
	_look = Vector2(world.player.yaw, world.player.pitch)


## It opens by itself when the player lies still or has the gun on a sill, and folds when he moves or gets up.
func _move_bipod(dt: float, move: FirstPerson.Motion) -> void:
	var can := alive and Arsenal.is_held(current) and gun_stats().bipod and (world.player.prone or world.player.mounted) and move.on_floor and move.speed < 0.2 and not page_open
	_still = _still + dt if can else 0.0
	var open := _still > LEGS_WAIT
	if open != _legs_open:
		_legs_open = open
		sound(&"play", ["bipod"])
	_legs = clampf(_legs + (dt if open else -dt) / LEGS_WAIT, 0.0, 1.0)
	_deployed = open and _legs >= 1.0


func _aim_gun() -> int:
	var s := seat()
	if not alive or not _is_active() or page_open or throw_view.active or lent or binoculars.busy or not Arsenal.is_held(current) or Arsenal.is_blade(current) or Arsenal.is_saw(current) or s and (s.view != "fp" or _crew(s)):
		return -1
	return current


## The gun goes to the eye (or back) in its time; the view zooms with it. The climb of the view returns.
func _move_aim(dt: float, move: FirstPerson.Motion) -> void:
	var w := _aim_gun()
	if w != _ads_gun:
		_ads = 0.0
		_ads_gun = w
	if w >= 0:
		var rate := dt / gun_stats(w).ads_time
		_ads = minf(1.0, _ads + rate) if _aim_held and _reload.is_empty() else maxf(0.0, _ads - rate)      # no sights while it reloads
	_eased = smoothstep(0.0, 1.0, _ads)
	var camera := world.player.camera
	if seat().is_empty():
		var fov := lerpf(_hip_fov, gun_stats(w).fov, _eased) if w >= 0 else _hip_fov
		if absf(camera.fov - fov) > 1e-4:
			camera.fov = fov
	aiming = _aim_held and _ads > 0.0
	var scoped := w >= 0 and hands.lens != null and _eased > 0.01
	sensitivity = tan(deg_to_rad(camera.fov / 2.0)) / tan(deg_to_rad(_hip_fov / 2.0)) * (0.6 if scoped else 1.0) * float(Options.opts.adsSens if aiming else Options.opts.sens) / 100.0 * blade.slow()
	move_factor = ((0.65 if Arsenal.is_flamer(w) else 0.55) if _aim_held and w >= 0 else 1.0) * (gun_stats().move if alive and current != Arsenal.NONE else 1.0) * blade.walk() * saw.walk()
	var environment := world.module(&"environment")
	if environment:
		environment.set_aim(_eased, scoped, scope.radius)
	_heat = maxf(0.0, _heat - HEAT_DECAY * dt)
	_since += dt
	_debt = maxf(0.0, _debt - maxf(0.0, move.turn.y))       # the player pulls the mouse down: less to return
	if _since > _recover and _debt > 0.0:
		var back := _debt * (1.0 - exp(-dt / RECOVER_TAU))
		_debt -= back
		_turn(0.0, -back)


func _tell_players() -> void:
	view_offset = Vector2(throw_view.view.y, throw_view.view.x) + binoculars.sway
	view_roll = throw_view.view.z
	var net := world.module(&"net")
	if net:
		net.weapon = current
		net.device = _device or _torch
		net.kit = kit


# ---------------------------------------------------------------- fire

## The cone (rad) of a shot of gun `w`: the stance, the movement, the heat of the burst. `e` = the way to the sights.
static func spread(s: Arsenal.Stats, stance: Dictionary, e: float, speed: float, crouched: bool, on_floor: bool, heat: float) -> float:
	var at_eye := e > 0.5
	var m := (0.7 if crouched else 1.0) * (1.0 if on_floor else 2.5) * (1.0 + minf(speed / 3.0, 2.0) * (3.0 if at_eye else 1.0))
	return lerpf(s.hip * stance.hip, s.ads * stance.ads, e) * m + heat * (1.0 if at_eye else 0.5)


## The way of an own shot: the view, the spread, the breath in the sights, the angle of the sights.
func aim_way(w: int, exact := false) -> Vector3:
	var out := -view.basis.z
	var right := view.basis.x.normalized()
	var up := view.basis.y.normalized()
	if not exact:
		var move := _motion()
		var r := spread(gun_stats(w), _stance(), _eased, move.speed, move.crouched, move.on_floor, _heat) * sqrt(randf())
		var phi := randf() * TAU
		out += right * r * cos(phi) + up * r * sin(phi) + up * hands.aim_off.y - right * hands.aim_off.x
		out = out.normalized()
	return out.rotated(right, gun_stats(w).angle) if Arsenal.is_bullet(w) or Arsenal.is_lobber(w) else out.normalized()


func _seat_allows(s: Dictionary) -> bool:
	if s.is_empty():
		return true
	if _crew(s):
		return false
	if s.view == "drone":
		note([{"icon": "cam"}, {"icon": "fire", "cls": "ban"}], text("car.droneFire"))
		return false
	var big := current == Arsenal.RPG or Arsenal.is_lobber(current)
	if big and s.get("port", false):
		note([{"icon": "port"}, {"gun": current, "cls": "ban"}], text("car.rpgPort"))
		return false
	if big and not s.get("lean", false):
		note([{"gun": current}, {"icon": "lean"}], text("car.rpg"))
		return false
	if current == Arsenal.C4:
		note([{"icon": "car"}, {"icon": "c4", "cls": "ban"}], text("car.noC4"))
		return false
	return true


func _try_fire() -> void:
	if not alive or not _is_active() or page_open or current == Arsenal.NONE or _reload or wheel.open or throw_view.active or lent or binoculars.busy or world.player._vault:
		_burst = 0
		return
	if Arsenal.is_blade(current) or Arsenal.is_saw(current):
		return
	if Arsenal.is_flamer(current):        # `_move_jet`
		if ammo[current] <= 0:
			start_reload(current)
		return
	var s := seat()
	if true in _on_the_way().values():
		_burst = 0
		return
	if not _seat_allows(s):
		_firing = false
		_burst = 0
		return
	if ammo[current] <= 0:
		_burst = 0
		if current == Arsenal.C4:
			note([{"icon": "c4", "cls": "ban"}, {"icon": "shop"}], text("c4.none"))
			_firing = false
		start_reload(current)
		return
	var e := gun_stats()
	# the clock of the computer, not that of the frames: after a long frame two shots would go out too near each other, and the
	# server takes no shot before 0.8 × `cd`
	var clock := Time.get_ticks_usec() / 1e6
	if clock - _last_fire[current] < e.cd:
		return
	_flush_kit()
	if current == Arsenal.C4:
		_plant()
		return
	_last_fire[current] = clock
	ammo[current] -= 1
	if _burst > 0:
		_burst -= 1
	var from := view.origin
	var way := aim_way(current)
	if s and s.view == "tp":
		# the view from behind the car: the shot goes from the seat to the point under the crosshair, through the own car
		var hit := trace.reach(view.origin, way, 300.0, false)
		var far: float = hit.dist if hit else 300.0
		var parts := trace.car_parts(view.origin, way, far, int(s.c))
		if parts and parts[-1].kind != "pane":
			far = parts[-1].dist
		from = world.module(&"vehicles").eye_of(s)
		way = (view.origin + way * far - from).normalized()
	elif s.get("port", false):
		way = world.module(&"vehicles").seats.in_port(way)
		world.module(&"vehicles").port_shot(int(s.c), true, e.quiet)
	sound(&"shot", [current, null, e.quiet])
	var look := MuzzleFlash.shot(current, kit.m[current], _daylight())
	hands.fire(look)
	if current == Arsenal.RPG:
		tell({"t": "fire", "w": current, "o": point(from), "d": unit(way)})
	elif e.lob > 0.0:
		grenades.launch(Grenades.LOB, from, way * e.lob)
		tell({"t": "fire", "w": current, "o": point(from), "d": unit(way)})
		if s.is_empty() or s.view == "fp":
			fx_call(&"gas", [hands.muzzle_at(view), way, look])
		flash(Arsenal.guns[current].id, hands.muzzle_at(view) + way * 0.25, look.light(), [from])
	else:
		var muzzle := hands.muzzle_at(view) if s.is_empty() or s.view == "fp" else from
		_seq += 1
		if e.pellets:
			shots.add_fan(true, _seq, my_id(), current, from, way, muzzle, e)
		else:
			shots.add(true, _seq, my_id(), current, from, way, muzzle, e)      # a passenger breaks the panes of his own car too
		tell({"t": "fire", "w": current, "o": point(from), "d": unit(way), "s": _seq})
		if s.is_empty() or s.view == "fp":
			fx_call(&"gas", [muzzle, way, look])
			_barrel += 1.0
		if not e.quiet:
			flash(Arsenal.guns[current].id, muzzle + way * 0.25, look.light(), [from])
	_recoil(e)
	if ammo[current] == 0:         # the magazine is empty: a new one at once
		start_reload(current)


## The valve of the flamethrower is open while the button is down and nothing stops it: 10 units and 10 reports a second.
func _move_jet(dt: float) -> void:
	var player := world.player
	var can: bool = _firing and alive and _is_active() and Arsenal.is_flamer(current) and ammo[current] > 0 and _reload.is_empty() and not page_open and not wheel.open and not throw_view.active and lent == null \
		and player._vault.is_empty() and not player.on_ladder and not player.swims and seat().is_empty() and not true in _on_the_way().values() and fire != null
	if not can:
		if _jet:
			_jet = {}
			_jet_n += 1
			fire.valve(false, false)
			tell({"t": "jet", "on": false, "n": _jet_n})
			sound(&"play", ["smoke_start", null, 0.35])
		_wisp -= dt
		if Arsenal.is_flamer(current) and alive and hands.gun and hands.visible and ammo[current] > 0 and _reload.is_empty() and _wisp <= 0.0:
			_wisp = 0.05               # the pilot
			fx_call(&"pilot", [hands.muzzle_at(view) - view.basis.y * 0.03])
		return
	var from := view.origin
	var way := -view.basis.z.normalized()
	if _jet.is_empty():
		_flush_kit()
		_jet = {"t": 0.0, "spent": 0.0, "next": 0.0, "kicked": false}
		fire.valve(true, kit.m[current][Arsenal.MUZZLE] != 0)
		sound(&"play", ["light_click"])
		sound(&"play", ["smoke_start", null, 0.6])
	fire.aim(hands.muzzle_at(view), way, _eased)
	_jet.t += dt
	_jet.next -= dt
	_since = 0.0
	if _jet.t >= FireModule.VALVE:
		if not _jet.kicked:
			_jet.kicked = true
			_recoil(gun_stats())
		hands.shake_gun(dt)
		_jet.spent += 10.0 * dt
		while _jet.spent >= 1.0 and ammo[current] > 0:
			_jet.spent -= 1.0
			ammo[current] -= 1
			if ammo[current] < 15 and ammo[current] % 4 == 0:      # the valve rattles
				sound(&"play", ["dry_fire", null, 0.35])
	if _jet.next <= 0.0:
		_jet.next = maxf(_jet.next + 0.1, 0.03)
		_jet_n += 1
		tell({"t": "jet", "on": true, "n": _jet_n, "o": point(from), "d": unit(way)}.merged(fire.report(from, way)))
	if ammo[current] == 0:
		_move_jet(0.0)              # it closes
		start_reload(current)


## The light round the player, 0..1.
func _daylight() -> float:
	var fx := world.module(&"fx")
	return fx.ambient().r if fx else 1.0


## After a long burst the barrel smokes until it is cooler.
func _cool_barrel(dt: float) -> void:
	_barrel = maxf(0.0, _barrel - dt * (1.0 if _since < 0.15 else 2.5))
	_wisp -= dt
	if _barrel > 6.0 and _since > 0.15 and _wisp <= 0.0 and hands.gun and hands.visible:
		_wisp = 0.12
		fx_call(&"wisp", [hands.muzzle_at(view), minf(1.0, _barrel / 25.0)])


## The view climbs with each shot; most of it returns by itself unless the player pulls down.
func _recoil(e: Arsenal.Stats) -> void:
	var stance := _stance()
	var k: float = (1.25 if _eased < 0.5 else 1.0) * (0.8 if world.player.crouched else 1.0) * stance.kick
	var up := e.kick.x * k
	_turn(-(e.kick.z + randf_range(-1.0, 1.0) * e.kick.y) * k, up)
	_debt += 0.7 * up
	_since = 0.0
	_recover = maxf(RECOVER_DELAY, 1.5 * e.cd) if e.auto else RECOVER_DELAY
	_heat = minf(HEAT_MAX, _heat + e.heat * stance.heat)


## What an own bullet breaks on the way of this step; the numbers go into its `land`.
func break_on_way(b: Shots.Bullet, from: Vector3, to: Vector3, way: Vector3) -> void:
	var glass := world.module(&"glass")
	if glass:
		for pane: Dictionary in glass.shot(from, to):
			if b.broken.g.size() >= Shots.MAX_PANES:
				break
			glass.break_pane(pane.index, pane.position, way, 1.0, from)
			_glass_sound(pane.position)
			b.broken.g.append(pane.index)
	var lamps := world.module(&"lamps")
	if lamps:
		var out: Dictionary = lamps.shot(from, to)
		b.broken.l = (b.broken.l + out.l).slice(0, 4)       # as the server takes them
		b.broken.m = (b.broken.m + out.m).slice(0, 2)
	var territory := world.module(&"territory")
	if territory:
		var out: Dictionary = territory.shot(from, to, b.e.dmg)
		b.broken.th.append_array(out.get("th", []))
		b.town.g.append_array(out.get("g", []))
		b.town.l.append_array(out.get("l", []))
	var plants := world.module(&"plants")
	if plants:
		b.broken.tr.append_array(plants.shot(from, to, b.e.dmg).get("tr", []))


func _glass_sound(at: Vector3) -> void:
	sound(&"impact", ["glass", at])
	sound(&"play", ["glass_break", at])
	sound(&"play", ["glass_shards", at, 1.0, 0.25])


## The hit of bullet `b` makes a sound of its own: of the pellets of a shot only the first two.
func heard(b: Shots.Bullet) -> bool:
	if b.volley == null:
		return b.pellet <= 1
	b.volley.sounds += 1
	return b.volley.sounds <= 2


## The end of an own pellet; after the last one the server gets the shot.
func _pellet_landed(b: Shots.Bullet, end: Dictionary) -> void:
	var v := b.volley
	var target: Dictionary = end.target if end.car.is_empty() else {}
	var row := {"i": b.pellet, "p": point(b.p)}
	if end.car:
		row.merge({"car": end.car.c, "part": end.car.part})
	if b.broken.b:
		row.b = b.broken.b
	if b.broken.th:
		row.th = b.broken.th.slice(-3)
	if b.broken.tr:
		row.tr = b.broken.tr.slice(0, 3)
	var territory := world.module(&"territory")
	if end.hit and target.is_empty() and end.hit.thing >= 0:
		var strength: float = territory.thing_strength(end.hit.thing)
		if strength > 0.0 and not row.has("th"):
			row.th = [[end.hit.thing, strength]]
	if target:
		# one body flinches once
		var key := "%s%d" % ["z" if target.zombie else "p", int(target.id)]
		var first: bool = not v.struck.has(key)
		v.struck[key] = true
		if target.zombie:
			row.z = world.module(&"zombies").shot(target, end.way, Arsenal.guns[b.w].id, first)
		else:
			row.hit = int(target.id)
		if first:
			_struck(target, end.way, b.w)
		else:
			fx_call(&"blood", [target.position, end.way, 0.6 * Arsenal.blood(b.w)])
	elif end.car.is_empty():
		_mark(end.hit, b.p, end.from, end.way, b.w, heard(b))
	v.rows.append(row)
	for key: String in v.broken:
		v.broken[key].append_array(b.broken[key])
	for key: String in v.town:
		v.town[key].append_array(b.town[key])
	v.left -= 1
	if v.left == 0:
		tell({"t": "pelt", "s": b.s, "r": v.rows}.merged(v.broken))
		_send_broken(v.town)


## The end of an own bullet: the server, then the mark.
func landed(b: Shots.Bullet, end: Dictionary) -> void:
	if b.volley:
		_pellet_landed(b, end)
		return
	var target: Dictionary = end.target if end.car.is_empty() else {}
	var ev := {"t": "land", "s": b.s, "p": point(b.p), "hit": int(target.id) if target and not target.zombie else null, "g": b.broken.g, "l": b.broken.l, "m": b.broken.m}
	if end.car:
		ev.merge({"car": end.car.c, "part": end.car.part})
	for key: String in ["cp", "cg", "b"]:
		if b.broken[key]:
			ev[key] = b.broken[key]
	if target and target.zombie:
		var zombies := world.module(&"zombies")
		ev.z = zombies.shot(target, end.way, Arsenal.guns[b.w].id)
	var territory := world.module(&"territory")
	if end.hit and target.is_empty() and end.hit.thing >= 0:
		var strength: float = territory.thing_strength(end.hit.thing)
		if strength > 0.0 and not b.broken.th.any(func(x: Array) -> bool: return int(x[0]) == end.hit.thing):
			b.broken.th.append([end.hit.thing, strength])
	if b.broken.th:
		ev.th = b.broken.th.slice(-3)
	if b.broken.tr:
		ev.tr = b.broken.tr.slice(0, 3)
	tell(ev)
	_send_broken(b.town)
	if end.car:
		return              # its mark is there already
	if target:
		_struck(target, end.way, b.w)
	else:
		_mark(end.hit, b.p, end.from, end.way, b.w)


func _struck(target: Dictionary, way: Vector3, w: int) -> void:
	var players := world.module(&"players")
	if players and not target.get("zombie", false):
		players.struck(int(target.id), target.part, target.position, way, w)
	else:
		fx_call(&"blood", [target.position, way, Arsenal.blood(w)])
		sound(&"impact", ["flesh", target.position])


static func _is_armour(node: Node) -> bool:
	while node:
		if node is Vehicle:
			return (node as Vehicle).kind.armour
		node = node.get_parent()
	return false


## The mark of a bullet on the surface `hit`, or the splash where it went into water.
func _mark(hit: Dictionary, at: Vector3, from: Vector3, way: Vector3, w: int, loud := true) -> void:
	var territory := world.module(&"territory")
	var deep: float = territory.water_depth(at) if territory else 0.0
	if deep > 0.1 and loud:
		sound(&"play", ["bullet_water", at - way * minf(from.distance_to(at), deep / maxf(0.05, -way.y))])
	if hit.is_empty():
		return
	fx_call(&"impact", [hit.position, hit.normal, hit.surface, w, way, hit.node])
	if deep <= 0.1 and loud:
		if _is_armour(hit.node):
			sound(&"armor_hit", [hit.position])
		else:
			sound(&"impact", [hit.surface, hit.position])


## Sparks, scrape and whine of a ricochet; the bullet flies on along `way`.
func ricochet_seen(at: Vector3, normal: Vector3, surface: String, way: Vector3, node: Variant) -> void:
	if fx_call(&"ricochet", [at, normal, way, surface, node]):
		flash("rico", at)
	sound(&"ricochet", [surface, at, way])


func _send_broken(parts: Dictionary) -> void:
	if parts.get("g", []) or parts.get("l", []):
		tell({"t": "tbreak", "g": parts.get("g", []), "l": parts.get("l", [])})


## A grenade of this page flies through glass: true = it broke a pane.
func break_glass(from: Vector3, to: Vector3, way: Vector3) -> bool:
	var glass := world.module(&"glass")
	if glass:
		var pane: Dictionary = glass.first_pane(from, to)
		if pane:
			glass.break_pane(pane.index, pane.position, way, 1.0, from)
			_glass_sound(from)
			tell({"t": "smash", "g": [pane.index]})
			return true
	var territory := world.module(&"territory")
	if territory and territory.glass_between(from, to):
		_send_broken(territory.shot(from, to, 1.0))
		return true
	return false


# ---------------------------------------------------------------- magazines

func start_reload(w: int) -> void:
	if alive and Arsenal.is_saw(w) and w == current and _reload.is_empty() and not binoculars.up and saw.reload():
		return
	if not alive or w == Arsenal.NONE or w == Arsenal.C4 or Arsenal.is_blade(w) or _reload or throw_view.active or binoculars.up or _in_hull(seat()) or ammo[w] < 0 or ammo[w] >= gun_stats(w).mag:
		return
	if gun_stats(w).bolt and Time.get_ticks_usec() / 1e6 - _last_fire[w] < gun_stats(w).cd:
		_wants_load = true             # the hand is at the bolt
		return
	_wants_load = false
	var missing := gun_stats(w).mag - ammo[w]
	var load := Arsenal.load_of(w, kit.m[w], missing)
	var time := load.all
	_burst = 0
	_flush_kit()
	_reload = {"w": w, "from": _now, "until": _now + time, "load": load, "missing": missing, "rounds": 0, "shot": false}
	tell({"t": "reload", "w": w})
	hands.reload(ammo[w] == 0, time, load)
	var players := world.module(&"players")
	if players:
		players.reloading(ammo[w] == 0, time)


## The trigger ends the reload of a gun that takes its rounds one by one: the hands close the gun, then it fires.
func _cut_reload() -> void:
	if _reload.is_empty() or ammo[_reload.w] <= 0 or _reload.load.each <= 0.0 or _reload.shot:
		return
	var load: Arsenal.Load = _reload.load
	var most := gun_stats(_reload.w).mag
	_reload.shot = true
	if _reload.rounds < _reload.missing:
		_reload.missing = maxi(1, _reload.rounds)       # the first one is in the hand already
		load.stop_after(_reload.missing, most)
	_reload.until = _reload.from + load.all
	hands.cut_reload()


func _end_reload() -> void:
	if _wants_load and current != Arsenal.NONE:
		start_reload(current)
	if _reload.is_empty():
		return
	var w: int = _reload.w
	var load: Arsenal.Load = _reload.load
	if load.each > 0.0:
		while _reload.rounds < _reload.missing and _now - _reload.from >= load.first + load.each * _reload.rounds:
			_reload.rounds += 1
			ammo[w] += 1
	if _now < _reload.until:
		return
	if load.each <= 0.0:
		ammo[w] = gun_stats(w).mag
	var shot: bool = _reload.shot
	_reload = {}
	if shot:
		_try_fire()
	if w == Arsenal.RPG:
		hands.set_round(true)


func _on_clip(title: String) -> void:
	if hands.w >= 0:
		sound(&"foley", [Arsenal.sounds(hands.w), title])
	if title == "round_in":
		hands.set_round(true)


# ---------------------------------------------------------------- the choice of the gun

func select(w: int) -> void:
	wheel.close()
	if throw_view.active:
		_drop_grip()                  # the grenade goes back to the vest, a burning flare to the ground
		return
	if not alive or not w in carried or ammo[w] < 0:
		return
	if current != w:
		_wants_load = false
		blade.cancel()
		saw.cancel()
		_burst = 0
		_slots = {"list": carried, "w": w, "time": _now}
		sound(&"play", ["weapon_switch"])
		_reload = {}                  # the magazine keeps its rounds
		_flush_kit()
	current = w
	_pref = w
	_show_hands()
	if ammo[w] == 0:
		start_reload(w)


func _cycle(way: int) -> void:
	if _now - _wheel_time < 0.15:         # a trackpad sends a burst of these events
		return
	_wheel_time = _now
	if alive and not _in_hull(seat()):
		select(carried[posmod(maxi(carried.find(current), 0) + way, carried.size())])


func _open_wheel() -> void:
	if wheel.open:
		select(wheel.picked())
	elif alive and not _in_hull(seat()):
		_firing = false
		wheel.show_for(carried, current)
		sound(&"play", ["ui_click"])


## The text of a magazine for the wheel.
func mag_text(w: int) -> String:
	if ammo[w] < 0 or Arsenal.is_blade(w):
		return ""
	return text("hud.reloading") if _reload.get("w", -1) == w else "%d / %d" % [ammo[w], gun_stats(w).mag]


func next_mode() -> void:
	if not alive or current == Arsenal.NONE or page_open:
		return
	var modes := gun_stats().modes
	if modes.size() < 2:
		return
	_mode_at[current] = (_mode_at[current] + 1) % modes.size()
	_burst = 0
	sound(&"play", ["switch"])
	note([{"icon": {"semi": "semi", "burst": "burst"}.get(fire_mode(), "mode")}], text("hud.mode", {"mode": text("mode.%s" % fire_mode())}))


## The laser or the light of the gun; a gun without one: the lamp on the chest.
func toggle_device() -> void:
	if not alive or page_open:
		return
	if _torch_lent:                    # he wants no light at this work
		work_light(false)
		return
	if not Arsenal.is_held(current) or Arsenal.mod(kit.m[current], Arsenal.SIDE).id == "none":
		_device = false
		_torch = not _torch
	else:
		_device = not _device
	sound(&"play", ["light_click"])


## The own torch is on (not the laser).
func torch_on() -> bool:
	return _torch and alive


func _is_dark() -> bool:
	var environment := world.module(&"environment")
	return environment != null and 1.0 - float(environment.night) < 0.35


## The work at a wall: in the dark the lamp on the chest goes on by itself, and off after it. A lamp that the player switched stays as it is.
## The light of the gun does not count: the gun is down.
func work_light(on: bool) -> void:
	if on == _torch_lent or on and (_torch or not alive or not _is_dark()):
		return
	_torch_lent = on
	_torch = on
	sound(&"play", ["light_click"])


## The lamp on the chest goes on in the dark if no light is on: a wave of the siege begins.
func light_torch() -> void:
	_torch_lent = false                # it stays on after the work
	if alive and not _torch and not _device and _is_dark():
		_torch = true
		sound(&"play", ["light_click"])


## The arms and what is in them.
func _show_hands() -> void:
	var s := seat()
	var free: bool = alive and not page_open and not _on_the_way().eye and (s.is_empty() or s.view == "fp" and not _crew(s))
	hands.hold(current if free and Arsenal.is_held(current) else -1, kit.m[current] if Arsenal.is_held(current) else [])
	hands.shown = free
	if current == Arsenal.RPG:
		hands.set_round(ammo[Arsenal.RPG] > 0 and _reload.get("w", -1) != Arsenal.RPG)


# ---------------------------------------------------------------- the kit

## The own kit becomes `next`: at once here, some ms later on the server. No magazine is filled.
func set_kit(next: Dictionary, keep := true) -> void:
	var old := kit
	kit = Arsenal.sanitize(next, own)
	carried = Arsenal.carried(kit, own)
	if keep:
		Arsenal.save_kit(kit)
	for w in Arsenal.guns.size():
		if old.m[w] == kit.m[w]:
			continue
		if _reload.get("w", -1) == w:
			_reload = {}
			hands.stop_reload()
		ammo[w] = mini(ammo[w], gun_stats(w).mag)
	if not _pref in carried:
		_pref = kit.k[0]
	var other_gun := current != Arsenal.NONE and not current in carried
	if other_gun:
		_reload = {}
		current = _pref
	if current != Arsenal.NONE and _mode_at[current] >= gun_stats().modes.size():
		_mode_at[current] = 0
	_burst = 0
	if not Arsenal.is_held(current) or Arsenal.mod(kit.m[current], Arsenal.SIDE).id == "none":
		_device = false
	wheel.close()
	_show_hands()
	_kit_wait = KIT_WAIT
	if other_gun:           # the pose with the new gun comes after its kit, else the others see empty hands until the next step
		_flush_kit()


## The changed kit goes to the server now: before a shot, a reload, another gun.
func _flush_kit(due := false) -> void:
	if _kit_wait <= 0.0 and not due:
		return
	_kit_wait = 0.0
	tell({"t": "kit", "k": kit.k, "m": kit.m})
	var net := world.module(&"net")
	if online() and net.signed:
		net.send({"t": "save", "kit": kit})


func flush_kit() -> void:
	_flush_kit()


func _set_purse(ev: Dictionary) -> void:
	money = int(ev.money)
	own = int(ev.own)
	grenade_count.assign(ev.gren)
	flares = int(ev.get("flares", -1))
	bottles = int(ev.get("bottles", -1))
	bag = ev.get("bag", {})
	if Arsenal.sanitize(kit, own).k != kit.k:         # a gun that is not his leaves the kit
		set_kit(kit, false)
	carried = Arsenal.carried(kit, own)
	if current != Arsenal.NONE and not current in carried:
		select(kit.k[0])
	var hud := world.module(&"hud")
	if ev.get("gain", 0) and hud:
		hud.purse(money, ev.gain)
	if ev.get("why", "") == "buy":
		sound(&"play", ["shop_buy"])


# ---------------------------------------------------------------- C4

func _make_bag() -> void:
	_bag = Node3D.new()
	_bag.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_charge = models.held("charge", true)
	_charge.transform = Transform3D(Basis.from_euler(Vector3(0.5, 0.25, 0), EULER_ORDER_XYZ), Vector3(-0.02, -0.03, 0.05))
	_remote = models.held("detonator", true)
	_remote.transform = Transform3D(Basis.from_euler(Vector3(0.25, 0.35, 0.1), EULER_ORDER_XYZ), Vector3(-0.4, -0.08, 0.06))
	_bag.add_child(_charge)
	_bag.add_child(_remote)
	world.player.camera.add_child(_bag)


func _move_bag(dt: float) -> void:
	_detonator = maxf(0.0, _detonator - dt)
	_kick = maxf(0.0, _kick - 0.4 * dt)
	var s := seat()
	var free: bool = alive and not page_open and not throw_view.active and not hands.throwing and not binoculars.busy and (s.is_empty() or s.view == "fp" and not _crew(s))
	_charge.visible = free and current == Arsenal.C4 and ammo[Arsenal.C4] > 0
	_remote.visible = free and (current == Arsenal.C4 or _detonator > 0.0)
	_bag.position = Vector3(0.22, -0.2, -0.45 + _kick)
	_remote.position.z = 0.10 if _detonator > 0.5 else 0.06      # the thumb on the button


## The charge in the hand goes on the wall, the floor, the ceiling or the car before the player.
func _plant() -> void:
	var from := view.origin
	var way := -view.basis.z
	var burrows := _burrows()
	var hole: ZombieBurrows.Burrow = burrows.aimed(from, way) if burrows else null
	if hole:                 # it flies in
		_last_fire[Arsenal.C4] = Time.get_ticks_usec() / 1e6
		tell({"t": "plant", "p": point(burrows.charge_place(hole)), "n": [0, 1, 0], "fuse": FUSES[_fuse]})
		_kick = 0.08
		return
	var most: float = _charge_rule.reach - 0.5          # the server measures from the chest, this from the eye
	var hit := trace.reach(from, way, most)
	var parts := trace.car_parts(from, way, hit.dist if hit else most)
	var car: Dictionary = parts[-1] if parts and parts[-1].kind != "pane" else {}
	if car:
		if car.get("burning", false):
			note([{"icon": "fire2", "cls": "bad"}, {"icon": "c4", "cls": "ban"}], text("car.burning"))
			return
		var body: Node3D = car.node
		var inverse := body.global_transform.affine_inverse()
		_last_fire[Arsenal.C4] = Time.get_ticks_usec() / 1e6
		tell({"t": "plant", "p": point(inverse * car.position), "n": unit(inverse.basis * car.normal), "fuse": FUSES[_fuse], "car": car.car})
	elif hit.is_empty() or hit.door >= 0:
		note([{"icon": "c4"}, {"icon": "right"}, {"icon": "wall"}], text("c4.near"))
		return
	else:
		_last_fire[Arsenal.C4] = Time.get_ticks_usec() / 1e6
		tell({"t": "plant", "p": point(hit.position), "n": unit(hit.normal), "fuse": FUSES[_fuse]})
	_kick = 0.08


var _charge_rule: Dictionary = Ballistics.CHARGE


## The holes of the dead, null = this world has none.
func _burrows() -> ZombieBurrows:
	var zombies := world.module(&"zombies")
	return zombies.burrows if zombies and zombies.get("burrows") else null


## The open hole whose mouth is over `at`, or null.
func mouth(at: Vector3) -> ZombieBurrows.Burrow:
	var burrows := _burrows()
	return burrows.mouth(at) if burrows else null


## The hole in which a charge with the place `at` lies, or null.
func hole_of(at: Vector3) -> ZombieBurrows.Burrow:
	var burrows := _burrows()
	if burrows:
		for id in burrows.all:
			if burrows.charge_place(burrows.all[id]).distance_to(at) < 0.1:
				return burrows.all[id]
	return null


## All own radio charges explode.
func detonate() -> void:
	if not alive:
		return
	if charges.radio() == 0:
		note([{"icon": "radio", "cls": "ban"}], text("c4.noRadio"))
		return
	_detonator = 0.8
	sound(&"play", ["dry_fire"])
	tell({"t": "det"})


func cycle_fuse() -> void:
	if not alive:
		return
	_fuse = (_fuse + 1) % FUSES.size()
	sound(&"play", ["ui_click"])
	note([{"icon": "c4"}] + ([{"icon": "timer"}, str(FUSES[_fuse])] if FUSES[_fuse] else [{"icon": "radio"}]), text("c4.fuse", {"fuse": text("c4.timer", {"n": FUSES[_fuse]}) if FUSES[_fuse] else text("c4.radio")}))


## The charge in reach, for the hint of the key (docs/modules.md, `usable`).
func usable(from: Vector3, to: Vector3) -> Dictionary:
	var c := charges.aimed(from, from.direction_to(to)) if alive else null
	if c == null:
		return {}
	var left := charges.left(c)
	return {"rank": UseKey.CHARGE, "dist": from.distance_to(c.node.global_position), "parts": [{"icon": "c4", "cls": "ban"}] + ([{"icon": "timer"}, str(left)] if c.end > 0.0 else [{"icon": "radio"}]),
		"text": text("c4.defuseOwn" if c.own else "c4.defuse", {"fuse": text("c4.timer", {"n": left}) if c.end > 0.0 else text("c4.radio")})}


# ---------------------------------------------------------------- hand grenades

func grip(down: bool) -> void:
	if not down:
		if _gripping:
			_gripping = false
			_soft = _aim_held
			throw_view.release(_soft)
			_act("Under" if _soft else "Over")
		return
	var player := world.player
	if not alive or not _is_active() or page_open or throw_view.active or lent or binoculars.busy or wheel.open or seat() or not models.has("gr_f1") or player.on_ladder or world.player.swims or world.player.mounted:
		return
	if _nades_left(_nade) == 0:
		var other := THROWN.find_custom(func(k: int) -> bool: return _nades_left(k) > 0)
		if other < 0:
			note([{"icon": nade_icon(_nade), "cls": "ban"}, {"icon": "shop"}], text("hud.noNades"))
			return
		_nade = THROWN[other]
	if _reload:
		_reload = {}
		hands.stop_reload()
	_firing = false
	_burst = 0
	_gripping = throw_view.start(_nade)
	_act("Pin%d" % _nade)


func _drop_grip(now := false) -> void:
	if _flare_at < INF:
		if not now:
			throw_view.release(true)
			return
		_flare_leaves(view * Vector3(-0.2, -0.2, -0.4), Vector3.ZERO)
		throw_view.cancel(true)
		return
	if throw_view.phase == "draw" or throw_view.phase == "hold":
		_act("Unpin")
	_gripping = false
	throw_view.cancel(now)


## The key of the hand flares: the first press lights one, the next one shows the way of the throw, and its end throws.
func flare_key(down: bool) -> void:
	if _flare_at < INF:
		if throw_view.phase == "hold" and down:
			_gripping = true
		elif not down and _gripping:
			_gripping = false
			_soft = _aim_held
			throw_view.release(_soft)
		return
	var player := world.player
	if not down or flares < 0 or not alive or not _is_active() or page_open or throw_view.active or binoculars.busy or wheel.open or seat() or not models.has("gr_rdg2") or player.on_ladder or player.swims or player.mounted:
		return
	if flares == 0:
		note([{"icon": "flare", "cls": "ban"}, {"icon": "shop"}], text("hud.noFlares"))
		return
	if _reload:
		_reload = {}
		hands.stop_reload()
	_firing = false
	_burst = 0
	if throw_view.start(Grenades.FLARE):
		_flare_at = _now


func _on_throw_event(title: String) -> void:
	sound(&"throw_event", [title])
	if title == "pin" and _flare_at < INF:        # the cap strikes the flare
		_flare_at = _now
		tell({"t": "light"})
		note([{"key": &"flare"}, {"icon": "flare"}, {"icon": "right"}], text("hud.throwFlare", {"key": Binds.action_label(&"flare")}))


func _flare_leaves(from: Vector3, v: Vector3) -> void:
	_flare_at = INF
	_gripping = false
	grenades.let_fly(from, v)
	tell({"t": "throw", "k": Grenades.FLARE, "o": point(from), "v": point(v)})


## The flare in the hand burnt out, or the server did not light it: the hand puts it away.
func _watch_flare() -> void:
	if _flare_at < INF and (not throw_view.active or throw_view.phase == "hold" and _now - _flare_at > 1.5 and grenades.in_hand() == null):
		_flare_at = INF
		_gripping = false
		throw_view.cancel()


## The burning flare in the hand of player `id`; null = his body does not show it.
func flare_hand(id: int) -> Node3D:
	var players := world.module(&"players")
	var p: Object = players.get_player(id) if players else null
	return p.actor.flare_in_hand() if p and p.actor and p.alive else null


## The raised hand of player `id`, or `last` when he is not there.
func hand_of(id: int, last: Vector3) -> Vector3:
	var players := world.module(&"players")
	var p: Object = players.get_player(id) if players else null
	return p.position + Vector3(0, 1.7, 0) if p else last


## How many of grenade `k` he has; a bottle is one of them.
func _nades_left(k: int) -> int:
	return maxi(0, bottles) if k == Grenades.BOTTLE else grenade_count[k]


static func nade_icon(k: int) -> String:
	return "bottle" if k == Grenades.BOTTLE else "gr%d" % k


## The profession of player `by`, "" = none (module `jobs`).
func job_of(by: int) -> String:
	var jobs := world.module(&"jobs")
	return jobs.job_of(by) if jobs else ""


## The bottle of player `by`; that of a track walker is a tin of nuts, with its middle in the fist.
func bottle_model(by: int, own := false) -> Node3D:
	if job_of(by) != "walker" or not models.has("job_tin"):
		return models.held("bottle", own)
	var out := Node3D.new()
	var tin := models.held("job_tin", own)
	out.add_child(tin)
	tin.position.y = -0.055
	return out


## Where the bottle in the waiting hand would break, INF = there is none.
func bottle_end() -> Vector3:
	return _arc_end if _arc.visible and _nade == Grenades.BOTTLE and _flare_at == INF else Vector3.INF


func next_grenade() -> void:
	if throw_view.active or not alive or seat():
		return
	for i in range(1, THROWN.size() + 1):
		var k := THROWN[(THROWN.find(_nade) + i) % THROWN.size()]
		if _nades_left(k) > 0:
			if k != _nade:
				sound(&"play", ["ui_click"])
			_nade = k
			break
	note([{"icon": nade_icon(_nade)}, str(_nades_left(_nade))], "%s %d" % [text("name.%s" % Grenades.KINDS[_nade].id), _nades_left(_nade)])


## The start and the velocity of a throw from the hand at `p`: higher than the view, and not through a wall before the hand.
func _throw_line(p: Vector3, under: bool) -> Array[Vector3]:
	var bottle := _nade == Grenades.BOTTLE and _flare_at == INF
	var speed: float = (Ballistics.BOTTLE_UNDER if under else Ballistics.BOTTLE_OVER) if bottle else Ballistics.THROW_UNDER if under else Ballistics.THROW_OVER
	var way := -view.basis.z
	var flat := maxf(Vector2(way.x, way.z).length(), 1e-6)
	var pitch := atan2(way.y, flat)
	var up := minf(1.45, pitch + (Ballistics.LIFT_UNDER if under else Ballistics.LIFT_OVER) * cos(pitch))
	var v := Vector3(way.x / flat * cos(up), sin(up), way.z / flat * cos(up)) * speed
	var to := p - view.origin
	if to.length() > 1e-3:
		var wall := trace.reach(view.origin, to.normalized(), to.length() + 0.05)
		if wall:
			p = view.origin + to.normalized() * maxf(0.0, wall.dist - 0.08)
	return [p, v if bottle else v + world.player.velocity * 0.6]      # the throw has a part of the way of the thrower


func _launch() -> void:
	var camera := world.player.camera
	var line := _throw_line(view * camera.global_transform.affine_inverse() * throw_view.point, _soft)
	if _flare_at < INF:
		_flare_leaves(line[0], line[1])
		return
	grenades.launch(_nade, line[0], line[1])
	if _nade == Grenades.BOTTLE:
		bottles = maxi(0, bottles - 1)
		tell({"t": "bottle", "o": point(line[0]), "v": point(line[1])})
		return
	grenade_count[_nade] = maxi(0, grenade_count[_nade] - 1)
	tell({"t": "throw", "k": _nade, "o": point(line[0]), "v": point(line[1])})


func _move_throw(dt: float) -> void:
	_watch_flare()
	var stays := _flare_at < INF and throw_view.phase != "draw"      # a page does not put out the fire in the hand
	if throw_view.active and (not alive or seat() or world.player.swims or not stays and (page_open or not _is_active())):
		_drop_grip(true)
	throw_view.update(dt)
	grenades.step(dt)
	_arc.visible = _gripping and throw_view.phase == "hold"
	if not _arc.visible:
		return
	var line := _throw_line(view * Vector3(-0.12, 0.05, -0.55), _aim_held)
	var points := Ballistics.arc(line[0], line[1], Grenades.KINDS[_nade].r, trace.reach)
	var mesh := _arc.mesh as ImmediateMesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_POINTS)
	for i in range(2, mini(points.size(), 2 * ARC_DOTS), 2):
		mesh.surface_add_vertex(points[i])
	mesh.surface_add_vertex(points[-1])
	mesh.surface_end()
	_arc_end = points[-1]


# the dots of the way while the hand waits
func _make_arc() -> void:
	_arc = MeshInstance3D.new()
	_arc.mesh = ImmediateMesh.new()
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.945, 0.925, 0.867, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.use_point_size = true
	m.point_size = 5.0
	m.disable_fog = true
	_arc.material_override = m
	_arc.visible = false
	add_child(_arc)


## The fuse of an own grenade burnt down: who and what is in sight of its splinters.
func grenade_ends(g: Grenades.Grenade) -> void:
	if g.k == Grenades.SMOKE:
		tell({"t": "gboom", "id": g.id, "p": point(g.p)})
		return
	var from := g.p + Vector3(0, 0.12, 0)
	var broke := _break_round(from, 3.0, 0.3)
	tell({"t": "gboom", "id": g.id, "p": point(g.p), "v": trace.victims(g.p, from, Grenades.KINDS[g.k].radius, my_id(), alive), "g": _panes(from, 4.5).slice(0, 32), "l": broke.l, "m": broke.m})


## Panes in sight of a blast.
func _panes(at: Vector3, radius: float) -> Array:
	var glass := world.module(&"glass")
	return Array(glass.panes_near(at, radius)) if glass else []


## The lamps and meters of the site that an own blast breaks; the parts of the detailed houses go to the server at once.
func _break_round(at: Vector3, radius: float, hole: float, mine := true) -> Dictionary:
	var territory := world.module(&"territory")
	if territory:
		_send_broken(territory.blast(at, radius, mine, hole))
	var lamps := world.module(&"lamps")
	return lamps.blast(at, radius, hole) if lamps else {"l": [], "m": []}


# ---------------------------------------------------------------- blasts

## The fences, posts and signs of the streets near a blast of somebody else.
func _fell_things(at: Vector3, radius: float) -> void:
	var territory := world.module(&"territory")
	if territory:
		territory.blast(at, radius, false)


## The own rocket explodes at `at`: this page tells who and what is in sight.
func rocket_ends(rid: int, at: Vector3, way: Vector3) -> void:
	var from := at - way * 0.1          # a step back out of the wall
	var rule := rockets.rule
	var broke := _break_round(from, rule.radius, rule.hole)
	var destruction := world.module(&"destruction")
	tell({"t": "boom", "id": rid, "p": point(at), "v": trace.victims(at, from, rule.radius, my_id(), alive), "g": _panes(from, rule.radius).slice(0, 64), "l": broke.l, "m": broke.m,
		"d": destruction.digs(at, rule.hole) if destruction else false})


## The fire, the hole, the crater and the marks of a rocket ("heat") or of C4 ("c4", "shell" = of the artillery) that went along `way`.
func _blast(ev: Dictionary, kind: String, way: Vector3, mine: bool) -> void:
	var at := vec(ev.p)
	var hit := trace.reach(at - way * 0.3, way, 0.8)       # what stood there before the blast
	var hole: float = ev.hole
	var territory := world.module(&"territory")
	if ev.get("town", false) and not (territory and territory.add_hole(at, hole)):
		hole = 0.0
	var jet := way if kind == "heat" else Vector3.ZERO
	var destruction := world.module(&"destruction")
	var ground: int = destruction.blast(at, hole, float(ev.get("crater", 0)), "c4" if kind == "shell" else kind, jet) if destruction else _ground_of(hit) if float(ev.get("crater", 0)) > 0.0 else -1
	var stands: bool = hit and hit.door < 0 and hit.node == null and hit.thing < 0
	fx_call(&"blast", [at, &"c4" if kind == "shell" else StringName(kind), hit.surface if hit else "", hit.normal if stands else Vector3.ZERO, jet, ground, hole if destruction else 0.0])
	if kind == "shell" and ground >= 0:
		fx_call(&"column", [at, ground, 1.7])      # it went into the earth before it burst
	flash("c4" if kind == "shell" else kind, at - way * 0.25, 1.0, [at + way * 0.7])
	sound(&"blast", [{"heat": "rocket", "shell": "arty"}.get(kind, "c4"), at, mine and kind == "heat"])      # the own C4 deafens too
	if hole > 0.0 or ground in Soil.HARD:
		sound(&"play", ["wall_debris", at, 1.0, 0.3])
	var radius: float = rockets.rule.radius if kind == "heat" else Arsenal.guns[Arsenal.C4].range
	_shove(at, radius, mine)


## C4 in the hole `ev.deep` of the dead: the blast is under the ground.
func _blast_deep(ev: Dictionary, mine: bool) -> void:
	var burrows := _burrows()
	var hole := burrows.cave_in(int(ev.deep)) if burrows else {}
	var at: Vector3 = hole.get("at", vec(ev.p))
	var destruction := world.module(&"destruction")
	if destruction:
		destruction.blast(vec(ev.p), 0.0, float(ev.get("crater", 0)), &"deep")
	fx_call(&"column", [at, hole.get("kind", 0), 1.0])
	sound(&"deep_blast", [at, 1.0, 2.0])
	_shove(at, 3.0, mine)


## What a blast at `at` moves: trees, vehicles, bodies.
func _shove(at: Vector3, radius: float, mine: bool) -> void:
	for title: StringName in [&"plants", &"vehicles", &"zombies"]:
		var module := world.module(title)
		if module and module.has_method("blast"):
			module.blast(at, radius, mine)
	var players := world.module(&"players")
	if players:
		players.blasted(at)


## Without the module `destruction` no ground is dug, but its earth flies.
func _ground_of(hit: Dictionary) -> int:
	return -1 if hit.is_empty() else 1 if hit.surface == "asphalt" else 0


## What a blast of somebody broke, as the event lists it.
func _break_list(ev: Dictionary, at: Vector3, power := 3.0) -> void:
	var glass := world.module(&"glass")
	if glass and ev.get("g", []):
		for i: float in ev.g:
			glass.break_pane(int(i), null, null, power, at)
		_glass_sound(at)
	_break_lamps(ev)


func _break_lamps(ev: Dictionary, way := Vector3.ZERO) -> void:
	var lamps := world.module(&"lamps")
	if lamps and (ev.get("l", []) or ev.get("m", [])):
		lamps.break_list({"l": ev.get("l", []), "m": ev.get("m", [])}, way)


## The panes that a bullet of another player broke on its way: each where it went through, with its sound there.
func _break_panes(list: Array, from: Vector3, at: Vector3, way: Vector3) -> void:
	var glass := world.module(&"glass")
	if glass == null or list.is_empty():
		return
	var places := {}
	for pane: Dictionary in glass.shot(from, at + way * 0.5):
		places[pane.index] = pane.position
	for i: float in list:
		glass.break_pane(int(i), places.get(int(i)), way, 1.0, from)
		_glass_sound(places.get(int(i), at))


# ---------------------------------------------------------------- the lasers and lights

func _move_devices() -> void:
	var way := (-view.basis.z + view.basis.y * hands.aim_off.y - view.basis.x * hands.aim_off.x).normalized()
	if _device and alive and hands.shown:
		var from := hands.beam_at(view)
		if from != Vector3.INF:
			devices.show_device(-1, hands.places.side == "laser", from, view.origin, way, true)
	if _torch and alive and seat().is_empty():
		devices.show_device(-2, false, view.origin, view.origin, -view.basis.z, true, 1.5)
	var players := world.module(&"players")
	if players:
		for p: Dictionary in players.living():
			if not p.get("device", false) or p.get("seat"):
				continue
			var eye: Vector3 = p.feet + Vector3(0, 0.42 if p.prone else 0.76 if p.crouched else 1.63, 0)
			if eye.distance_to(view.origin) > LAMP_REACH:
				continue
			var look := Vector3(-sin(p.yaw) * cos(p.pitch), sin(p.pitch), -cos(p.yaw) * cos(p.pitch))
			var body: RemotePlayer = players.get_player(p.id)
			var kind: String = Arsenal.mod(body.mods_of(body.weapon), Arsenal.SIDE).id if body.weapon < Arsenal.guns.size() and Arsenal.is_held(body.weapon) else "none"
			var front := body.actor.beam_world() if body.actor and kind != "none" else Vector3.INF        # none: the lamp on the chest
			devices.show_device(int(p.id), kind == "laser", front if front != Vector3.INF else eye + look * 0.2 - Vector3(0, 0.33, 0), eye, look, false)
	devices.sweep()


# ---------------------------------------------------------------- armor that lies about

func _add_item(ev: Dictionary) -> void:
	var players := world.module(&"players")
	var node: Node3D = players.vest_item() if players else Node3D.new()
	node.position = vec(ev.p)
	node.rotation.y = int(ev.id) * 2.39996
	add_child(node)
	_items[int(ev.id)] = {"node": node, "p": vec(ev.p), "asked": -9.0}


func _remove_item(id: int) -> void:
	if _items.has(id):
		_items[id].node.queue_free()
		_items.erase(id)


func _pick_near() -> void:
	if not alive or armor >= 100 or seat():
		return
	var feet := world.player.global_position
	for id in _items:
		var it := _items[id]
		if Vector2(feet.x - it.p.x, feet.z - it.p.z).length() < 0.8 and absf(feet.y - it.p.y) < 1.2 and _now - it.asked > 0.5:
			it.asked = _now
			tell({"t": "pick", "id": id})
			_act("Take")


# ---------------------------------------------------------------- the events of the server

## The own rules speak as the server does: the other modules hear their events from `net` too.
func _from_rules(ev: Dictionary) -> void:
	var net := world.module(&"net")
	if net:
		net.event.emit(ev)
	else:
		_on_event(ev)


func _from_net(ev: Dictionary) -> void:
	if local and ev.t == "welcome":        # a developer joins a game: its rules count from now
		local = null
		die()
	_on_event(ev)


func _on_event(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_clear_world()
			_welcomed = true
			Arsenal.known = ev.weapons.size() if ev.has("weapons") else Arsenal.guns.size()
			blade.take(ev)
			saw.take(ev)
			if ev.has("rocket"):
				rockets.rule = ev.rocket
			if ev.has("c4"):
				_charge_rule = ev.c4
			for it: Dictionary in ev.get("items", []):
				_add_item(it)
			for c: Dictionary in ev.get("charges", []):
				charges.add(c, true)
			for s: Dictionary in ev.get("smokes", []):
				grenades.add_cloud(vec(s.p), s.left)
			for f: Dictionary in ev.get("flares", []):
				grenades.flare(f, false)
		"profile":
			if not _welcomed and ev.get("kit"):
				set_kit(ev.kit)
		"inv":
			_on_inv(ev)
		"purse":
			_set_purse(ev)
		"blade", "parry":
			blade.take(ev)
		"sawst", "tcut", "crack", "zdie":
			saw.take(ev)
		"heal":
			hp = int(ev.hp)
		"kill":
			if int(ev.id) == my_id():
				die()
				if local:
					_respawn_alone()
		"hitok":
			var hud := world.module(&"hud")
			if hud:
				hud.hit()
			sound(&"play", ["ui_hit"])
		"shot":
			_on_shot(ev)
		"land":
			_on_land(ev)
		"pelt":
			_on_pelt(ev)
		"lob":
			_on_lob(ev)
		"rico":
			_on_rico(ev)
		"rocket":
			var mine := int(ev.id) == my_id()
			var players := world.module(&"players")
			if not mine:
				sound(&"shot", [Arsenal.RPG, vec(ev.o), false])
				if players:
					players.fired(int(ev.id), Arsenal.RPG)
			rockets.add(int(ev.rid), vec(ev.o), vec(ev.d), mine, hands.muzzle_at(view))
		"deflect":
			var p := vec(ev.p)
			rockets.turn(int(ev.rid), p, vec(ev.d).normalized(), _surface_at(p, vec(ev.n).normalized()))
		"boom":
			var mine: bool = rockets.flying.has(int(ev.rid)) and rockets.flying[int(ev.rid)].own
			var way := rockets.remove(int(ev.rid))
			_blast(ev, "heat", way, mine)
			if not mine:        # the own page did it before it told the blast
				_fell_things(vec(ev.p), rockets.rule.radius)
			_break_list(ev, vec(ev.p))
		"charge":
			charges.add(ev)
			var mine := int(ev.by) == my_id()
			sound(&"play", ["weapon_pickup", null if mine else vec(ev.p)])
			var players := world.module(&"players")
			if players:
				players.planted(int(ev.by))
		"blast":
			var c: Charges.Charge = charges.all.get(int(ev.id))
			var mine := c != null and c.own
			if ev.has("deep"):
				charges.remove(int(ev.id))
				_blast_deep(ev, mine)
				return
			_blast(ev, "c4", charges.remove(int(ev.id)), mine)
			# the server keeps no list of what C4 breaks: each page breaks it
			var at := vec(ev.p)
			var broke := _break_round(at, Arsenal.guns[Arsenal.C4].range, _charge_rule.hole, mine)
			_break_list({"g": _panes(at, _charge_rule.hole), "l": broke.l, "m": broke.m}, at)
		"defused":
			var c: Charges.Charge = charges.all.get(int(ev.id))
			if c:
				if int(ev.by) == my_id():
					note([{"icon": "c4", "cls": "ban"}, {"icon": "check"}], text("c4.defused"))
				elif c.own and int(ev.by):
					var players := world.module(&"players")
					note([players.name_of(int(ev.by)) if players else "", {"icon": "c4", "cls": "ban"}], text("c4.defusedYours"))
				sound(&"play", ["weapon_switch", null if int(ev.by) == my_id() else c.node.global_position])
			charges.remove(int(ev.id))
		"rebuild":
			charges.clear()
			if int(ev.h) == 0:
				for id: int in _items.keys():
					_remove_item(id)
				for it: Dictionary in ev.items:
					_add_item(it)
			fx_call(&"clear", [])          # a new house has no marks
		"item":
			_add_item(ev)
		"gone":
			if _items.has(int(ev.id)):
				var mine := int(ev.by) == my_id()
				if mine:
					note([{"icon": "vest"}, {"icon": "check"}], text("hud.vest"))
				sound(&"play", ["armor_pickup", null if mine else _items[int(ev.id)].p])
				_remove_item(int(ev.id))
		"hflare":
			_on_flare(ev)
		"gren":
			grenades.add(ev, int(ev.by) == my_id())
		"gmove":
			grenades.move(ev)
		"bottle":
			grenades.add(ev.merged({"k": Grenades.BOTTLE, "fuse": INF}), int(ev.by) == my_id())
		"clink":
			grenades.clink(ev)
		"rattle":
			sound(&"rattle", [vec(ev.p)])
		"gblast":
			_on_grenade_end(ev)


func _on_inv(ev: Dictionary) -> void:
	if current == Arsenal.C4 and int(ev.ammo[Arsenal.C4]) < ammo[Arsenal.C4]:
		note([{"icon": "c4"}, {"icon": "check"}], text("c4.planted"))
	hp = int(ev.hp)
	armor = int(ev.armor)
	var spawned := ammo[0] < 0 and int(ev.ammo[0]) >= 0
	# the own count wins while it is lower: the server has not seen the last shots. A magazine that reloads stays.
	for i in mini(ammo.size(), ev.ammo.size()):          # an older server knows fewer guns
		if i == Arsenal.C4:                # no magazine: the server counts the charges
			ammo[i] = int(ev.ammo[i])
		elif _reload.get("w", -1) != i:
			ammo[i] = int(ev.ammo[i]) if ammo[i] < 0 or int(ev.ammo[i]) < 0 else mini(ammo[i], int(ev.ammo[i]))
	if spawned:
		current = _pref
	if ammo[0] < 0:
		current = Arsenal.NONE
	if current == Arsenal.C4 and ammo[Arsenal.C4] == 0 and charges.radio() == 0:       # nothing in the hand and nothing to set off
		select(kit.k[0])
	_show_hands()


## Without a server the player comes back after the time of the server.
func _respawn_alone() -> void:
	await get_tree().create_timer(5.0).timeout
	if alive or local == null:
		return
	var ev := {"t": "spawn", "id": LocalRules.ME}.merged(local.next)
	if world.module(&"net"):
		_from_rules(ev)              # `players` ends the flight of the camera and calls revive()
	else:
		world.player.place(vec(ev.p), ev.yaw)
		revive()


## The bullet of another player leaves the muzzle.
func _on_shot(ev: Dictionary) -> void:
	var w := int(ev.w)
	var id := int(ev.id)
	if w >= Arsenal.guns.size() or not Arsenal.is_bullet(w):
		return
	var from := vec(ev.o)
	var way := vec(ev.d)
	var players := world.module(&"players")
	var muzzle: Vector3 = players.muzzle(id) if players else from
	var mods: Array = players.mods(id, w) if players else Arsenal.default_mods(w)
	var e := Arsenal.effective(w, mods if mods else Arsenal.default_mods(w))
	if players:
		players.fired(id, w)
	sound(&"shot", [w, from, e.quiet])
	if e.pellets:
		shots.add_fan(false, int(ev.s), id, w, from, way, muzzle, e)
	else:
		shots.add(false, int(ev.s), id, w, from, way, muzzle, e)
	if not e.quiet:
		flash(Arsenal.guns[w].id, muzzle + way * 0.25, 1.0, [from])


func _on_land(ev: Dictionary) -> void:
	var b := shots.find(int(ev.id), int(ev.s))
	if b:
		shots.drop(b, true)
	var w := int(ev.w)
	if w >= Arsenal.guns.size():
		return               # the guns of the BTR: module `vehicles`
	var from := vec(ev.o)
	var at := vec(ev.p)
	var way := (at - from).normalized()
	_break_panes(ev.get("g", []), from, at, way)
	_break_lamps(ev, way)
	var id: int = int(ev.hit) if ev.get("hit") else 0
	if id == my_id():
		return               # `hurt` shows it
	if id:
		_struck({"id": id, "part": "", "position": at}, way, w)
		return
	# the path bends: only its last metre
	var near := minf(from.distance_to(at), 1.0)
	var hit := trace.reach(at - way * near, way, near + 0.05)
	_mark(hit if hit and hit.position.distance_to(at) <= 0.1 else {}, at, from, way, w)


## The pellets of a shot of another player stopped: `r` = [the pellet, its place, the player that it hit or 0].
func _on_pelt(ev: Dictionary) -> void:
	var w := int(ev.w)
	if w >= Arsenal.guns.size():
		return
	var from := vec(ev.o)
	var struck := {}
	var loud := 2
	for r: Array in ev.r:
		var b := shots.find(int(ev.id), int(ev.s), int(r[0]))
		if b:
			shots.drop(b, true)
		var at := vec(r[1])
		var way := from.direction_to(at)
		var id := int(r[2])
		if id:
			if id != my_id() and not struck.has(id):
				_struck({"id": id, "part": "", "position": at}, way, w)
			struck[id] = true
			continue
		var near := minf(from.distance_to(at), 1.0)
		var hit := trace.reach(at - way * near, way, near + 0.05)
		_mark(hit if hit and hit.position.distance_to(at) <= 0.1 else {}, at, from, way, w, loud > 0)
		loud -= 1
	if ev.r:
		var at := vec(ev.r[0][1])
		var way := from.direction_to(at)
		_break_panes(ev.get("g", []), from, at, way)
		_break_lamps(ev, way)


## A grenade leaves a launcher.
func _on_lob(ev: Dictionary) -> void:
	var id := int(ev.by)
	var mine := id == my_id()
	var w := int(ev.w)
	if not mine and w < Arsenal.guns.size():
		var at := vec(ev.o)
		sound(&"shot", [w, at, false])
		var players := world.module(&"players")
		if players:
			players.fired(id, w)
			at = players.muzzle(id)
		flash(Arsenal.guns[w].id, at, 1.0)
	grenades.lob(ev, mine)


func _on_rico(ev: Dictionary) -> void:
	var p := vec(ev.p)
	var way := vec(ev.d).normalized()
	var n := vec(ev.n).normalized()
	var b := shots.find(int(ev.id), int(ev.s))
	if b:
		shots.turn(b, p + n * 0.02, way * float(ev.v))
	var hit := _surface_at(p, n)
	ricochet_seen(hit.position, hit.normal, hit.surface, way, hit.get("node"))


## The surface under a point that another page told.
func _surface_at(p: Vector3, n: Vector3) -> Dictionary:
	var hit := trace.reach(p + n * 0.1, -n, 0.3)
	return hit if hit else {"position": p, "normal": n, "surface": "plaster", "node": null}


func _on_flare(ev: Dictionary) -> void:
	var by := int(ev.by)
	grenades.flare(ev, by == my_id())
	var players := world.module(&"players")
	var p: Object = players.get_player(by) if players and by != my_id() else null
	if p and p.actor and not ev.get("held", false):
		p.actor.do_act("Over" if vec(ev.v) else "Unpin")


func _on_grenade_end(ev: Dictionary) -> void:
	if ev.has("deep") and int(ev.k) != Grenades.SMOKE:
		var burrows := _burrows()
		var b: ZombieBurrows.Burrow = burrows.all.get(int(ev.deep)) if burrows else null
		if b:
			grenades.gone(int(ev.id))
			var middle := b.place.origin
			fx_call(&"column", [middle, b.kind, 0.28])
			sound(&"deep_blast", [middle, 0.45, 1.1])
			var destruction := world.module(&"destruction")
			if destruction:
				destruction.quake(middle, 0.7)
				destruction.debris.fountain(middle, 0.3)
			_break_list(ev, middle, 2.0)
			_shove(middle, 2.5, int(ev.by) == my_id())
			return
	var p := grenades.end(ev)
	if int(ev.k) == Grenades.SMOKE:
		return
	_break_list(ev, p, 2.0)
	if int(ev.by) != my_id():
		_fell_things(p, 3.0)
	_shove(p, 2.5, int(ev.by) == my_id())
	# it turns the view of a player near it
	var near := 1.0 - p.distance_to(view.origin) / 18.0
	if near > 0.0:
		world.player.punch += Vector2(0.09 * randf_range(-1.0, 1.0), 0.07 * [-1.0, 1.0].pick_random()) * near * near
