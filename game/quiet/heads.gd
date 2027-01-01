class_name QuietHeads
extends Control
## The state of the residents over their heads (#311): it sleeps, it listens, it hunts; never through a wall. In the ring of a sound the ones that will
## hear it have an ear. Also the tags of the team in the world.

const FAR := 32.0                   ## m
const SHOWN_FAR := 60.0             ## m: one that somebody watches (`reveal`)
const MOST := 14
const KNOWN_S := 0.35               ## s that one clear sight is good for
const RAYS := 3                     ## in a frame
const ASLEEP := 0.7                 ## it hears so much of a distance
const SIDE := 46.0
const TOP := 0.155                  ## part of the height: the words of the sector are over it

var rows: Array[Dictionary] = []      ## {at: px, side, icon, ear, alpha, look: way on the screen or ZERO}
var _clear: Dictionary[int, float] = {}        ## resident -> s since the last clear sight
var _asked: Dictionary[int, float] = {}
var _tags: Array[Dictionary] = []
var _clock := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(PRESET_FULL_RECT)


## The picture of what a resident does, "" = none: it walks, feeds or goes home.
static func icon_of(z: Zombie) -> String:
	match z.act:
		ZombieKinds.Act.SLEEP:
			return "dead.sleeps" if z.noticed < QuietEye.HALF else "dead.listens"
		ZombieKinds.Act.LISTEN, ZombieKinds.Act.LOOK, ZombieKinds.Act.SEARCH:
			return "dead.listens"
		ZombieKinds.Act.HUNT:
			return "dead.hunts"
		ZombieKinds.Act.NONE:
			return ""
	return "dead.listens" if z.noticed >= QuietEye.HALF else ""


## A sound with the ring `r` m round `at` reaches `z`; the same numbers as on the server, without the houses between.
static func hears(z: Zombie, at: Vector3, r: float) -> bool:
	return z.act >= ZombieKinds.Act.WANDER and z.act != ZombieKinds.Act.HUNT and z.draw.distance_to(at) < r * (ASLEEP if z.act == ZombieKinds.Act.SLEEP and z.idles() else 1.0)


func show_heads(world: World, all: Dictionary[int, Zombie], shown: Dictionary[int, float], loud: Dictionary, level: float, tags: Dictionary[int, Dictionary]) -> void:
	var delta := get_process_delta_time()
	_clock += delta
	rows.clear()
	_tags.clear()
	var camera := world.player.camera
	var eye := camera.global_position
	var screen := size
	for id in tags:
		_tags.append({"at": SectorMarks.place(camera.global_transform, camera.fov, tags[id].at + Vector3.UP * 0.4, screen), "text": WorldMap.metres(eye.distance_to(tags[id].at)), "alpha": clampf(tags[id].left, 0.0, 1.0)})
	if level > 0.01 or shown or loud:
		var near: Array[Array] = []
		for id in all:
			var z := all[id]
			var d := z.draw.distance_to(eye)
			var known := shown.has(id)
			var ear := not loud.is_empty() and hears(z, loud.at, loud.r)
			var icon := icon_of(z)
			if d > (SHOWN_FAR if known else FAR) or not (known or ear or icon and level > 0.01) or camera.is_position_behind(z.draw):
				continue
			near.append([d, z, icon if icon or not known else "dead.listens", ear, known])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		_look(world, eye, near.slice(0, MOST), delta)
		for n: Array in near.slice(0, MOST):
			var z: Zombie = n[1]
			if _clear.get(z.id, INF) > KNOWN_S:
				continue
			var top := z.draw + Vector3(0, 0.75 if z.crawls() or z.mode == ZombieKinds.Mode.DEAD else z.height() + 0.34, 0)
			var k := clampf(1.25 - n[0] / (FAR if not n[4] else SHOWN_FAR), 0.45, 1.0)
			var px := camera.unproject_position(top) * screen / Vector2(camera.get_viewport().get_visible_rect().size)
			px.y = maxf(px.y, TOP * screen.y)
			var way := Vector2.ZERO
			if n[4]:
				var ahead := top + Vector3(-sin(z.yaw), 0, -cos(z.yaw)) * 1.4
				way = camera.unproject_position(ahead) * screen / Vector2(camera.get_viewport().get_visible_rect().size) - px
			rows.append({"id": z.id, "at": px, "side": SIDE * k * screen.y / 900.0, "icon": n[2], "ear": n[3], "alpha": maxf(level, 1.0 if n[4] or n[3] else 0.0), "look": way})
	visible = not rows.is_empty() or not _tags.is_empty()
	queue_redraw()


## Some rays in each frame, by turns: who stands behind a wall has no head.
func _look(world: World, eye: Vector3, near: Array, delta: float) -> void:
	var here := {}
	for n: Array in near:
		here[n[1].id] = true
	for id: int in _clear.keys():
		_clear[id] += delta
		if _clear[id] > 2.0:
			_clear.erase(id)
	for id: int in _asked.keys():
		if not here.has(id):
			_asked.erase(id)
	var turn := near.duplicate()
	turn.sort_custom(func(a: Array, b: Array) -> bool: return _asked.get(a[1].id, -1.0) < _asked.get(b[1].id, -1.0))
	for n: Array in turn.slice(0, RAYS):
		var z: Zombie = n[1]
		_asked[z.id] = _clock
		var low := z.crawls() or z.mode == ZombieKinds.Mode.DEAD
		if world.ray(eye, z.draw + Vector3(0, 0.35 if low else z.height() * 0.85, 0)).is_empty():
			_clear[z.id] = 0.0


func _draw() -> void:
	for r in rows:
		var tint := Color(1, 1, 1, r.alpha)
		if r.icon:
			Glyphs.stamp(self, r.icon, r.at - Vector2(0, r.side / 2.0), r.side, 0.0, tint)
		if r.ear:
			Glyphs.stamp(self, "ear", r.at + Vector2(r.side * (0.72 if r.icon else 0.0), -r.side / 2.0), r.side * 0.7, 0.0, tint)
		if r.look.length() > 4.0:
			var way: Vector2 = r.look.normalized() * r.side
			var to: Vector2 = r.at + way * 1.1
			draw_line(r.at, to, Color(Glyphs.BRASS, 0.9 * r.alpha), 3.0, true)
			draw_line(to, to - way.rotated(0.5) * 0.35, Color(Glyphs.BRASS, 0.9 * r.alpha), 3.0, true)
			draw_line(to, to - way.rotated(-0.5) * 0.35, Color(Glyphs.BRASS, 0.9 * r.alpha), 3.0, true)
	var font := Glyphs.font(800)
	for t in _tags:
		Glyphs.stamp(self, "tag", t.at, 44.0, 0.0, Color(1, 1, 1, t.alpha))
		var from: Vector2 = t.at + Vector2(-font.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x / 2.0, 40)
		draw_string_outline(font, from, t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.7 * t.alpha))
		draw_string(font, from, t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(Glyphs.CREAM, t.alpha))
