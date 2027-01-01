class_name Guns
extends RefCounted
## The guns in the hands of the others: their numbers (arsenal.json), the motion of their parts (weapon_anims.json) and,
## while the module `weapons` is not there, their plain models without modules.

const RPG := 3
const C4 := 4
const SLOTS := ["sight", "muzzle", "under", "side", "mag", "ammo", "skin"]
const ROLES := ["mag", "bolt", "cover"]
const HIDDEN := ["clip", "round"]               ## what only a hand of a clip holds (`show`)

## The one-shot clips of a gun: the motion of its parts and of the gun itself.
class Clip:
	var length: float
	var fps: float
	var events: Array
	var parts: Dictionary[String, Array] = {}      ## role -> [places, turns]
	var way: Dictionary = {}                       ## body -> [places, turns]: the gun when the right hand leaves the grip
	var show: Dictionary = {}                      ## a role of HIDDEN -> [from, to] or a list of them, s

	static func runs(d: Dictionary) -> Array:
		return [PackedFloat32Array(d.p), PackedFloat32Array(d.q)]

	## The pose of a run [places, turns] at the time `t`.
	func at(run: Array, t: float) -> Transform3D:
		var p: PackedFloat32Array = run[0]
		var q: PackedFloat32Array = run[1]
		var n := p.size() / 3
		var f := clampf(t * fps, 0.0, n - 1.0)
		var i := mini(int(f), n - 2)
		var k := f - i
		var a := Quaternion(q[4 * i], q[4 * i + 1], q[4 * i + 2], q[4 * i + 3]).normalized()
		var b := Quaternion(q[4 * i + 4], q[4 * i + 5], q[4 * i + 6], q[4 * i + 7]).normalized()
		var from := Vector3(p[3 * i], p[3 * i + 1], p[3 * i + 2])
		return Transform3D(Basis(a.slerp(b, k)), from.lerp(Vector3(p[3 * i + 3], p[3 * i + 4], p[3 * i + 5]), k))

static var data: Dictionary = load("res://weapons/arsenal.json").data
static var list: Array = data.guns

var clips: Dictionary[String, Dictionary] = {}      ## gun -> name -> Clip
var prone: Dictionary[String, Array] = {}           ## "<body> <gun> <clip>" -> the way of the gun of a player who lies
var _files: Array[Glb] = []
var _asked := false


static func id(w: int) -> String:
	return list[w].id if w >= 0 and w < list.size() else ""


## The gun whose poses and clips the arms use for gun `w`.
static func poses(w: int) -> String:
	return list[w].get("as", list[w].id) if w >= 0 and w < list.size() else ""


## A gun that the arms hold.
static func held(w: int) -> bool:
	return w != C4 and w >= 0 and w < list.size()


static func number(gun: String) -> int:
	for w in list.size():
		if list[w].id == gun:
			return w
	return -1


## The roles that the clips of a gun (a row of weapon_anims.json) move or show.
static func roles(gun: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.assign(ROLES + HIDDEN)
	for title: String in gun.clips:
		for role: String in gun.clips[title]:
			if gun.clips[title][role] is Dictionary and gun.clips[title][role].has("p") and not out.has(role):
				out.append(role)
	return out


## The part `role` of HIDDEN is in a hand at `at` s of a clip with these times.
static func shown(show: Dictionary, role: String, at: float) -> bool:
	var times: Array = show.get(role, [])
	if times and not times[0] is Array:
		times = [times]
	return times.any(func(x: Array) -> bool: return at >= x[0] and at <= x[1])


static func default_mods(w: int) -> Array:
	var def: Dictionary = list[w].get("def", {})
	return SLOTS.map(func(slot: String) -> int:
		return maxi(0, data.mods[slot].find_custom(func(m: Dictionary) -> bool: return m.id == def.get(slot))))


## What the others see and hear of the modules: {reload (s), quiet}.
static func effect(w: int, mods: Array) -> Dictionary:
	var out := {"reload": float(list[w].get("reload", 2.0)), "quiet": bool(list[w].get("quiet", false))}
	for s in mini(SLOTS.size(), mods.size()):
		var fx: Variant = data.mods[SLOTS[s]][int(mods[s])].get("fx")
		if fx is Dictionary:
			out.reload *= fx.get("reload", 1.0)
			out.quiet = out.quiet or fx.get("quiet", false)
	return out


func load_clips(more: Dictionary) -> void:
	for body: String in more.prone:
		for gun: String in more.prone[body]:
			for title: String in more.prone[body][gun]:
				prone["%s %s %s" % [body, gun, title]] = Clip.runs(more.prone[body][gun][title])
	var all: Dictionary = await Files.json("models/weapon_anims.json")
	for gun: String in all:
		clips[gun] = {}
		for title: String in all[gun].clips:
			var from: Dictionary = all[gun].clips[title]
			var c := Clip.new()
			c.length = from.duration
			c.fps = all[gun].fps
			c.events = from.get("events", [])
			for role: String in from:
				if from[role] is Dictionary and from[role].has("p"):
					c.parts[role] = Clip.runs(from[role])
			c.show = from.get("show", {})
			for body: String in from.get("W", {}):
				c.way[body] = Clip.runs(from.W[body])
			clips[gun][title] = c


## The roles of the parts that the clips of `gun` move or show.
func parts_of(gun: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(ROLES + HIDDEN)
	for c: Clip in clips.get(gun, {}).values():
		for role in c.parts:
			if not out.has(role):
				out.append(role)
	return out


## {node, S: {muzzle: Node3D, beam, legs}} of `weapons`, else the plain model; {} while its file is still on the way.
func model(world: World, w: int, mods: Array) -> Dictionary:
	var weapons := world.module(&"weapons")
	if weapons and weapons.has_method("fitted"):
		return weapons.fitted(w, mods)
	if _files.is_empty():
		_fetch()
		return {}
	for glb in _files:
		for i: int in glb.roots():
			if glb.nodes[i].name == "w_" + poses(w):
				var node := _node(glb, i)
				node.transform = Transform3D.IDENTITY
				return {"node": node, "S": {"muzzle": find(node, "muzzle"), "beam": null, "legs": null}}
	return {}


func _fetch() -> void:
	if _asked:
		return
	_asked = true
	var got: Array[Glb] = []
	for file: String in ["weapons", "arsenal", "arsenal2"]:
		got.append(Glb.open(await Files.fetch("models/%s.glb" % file, Files.FLAT)))
	_files = got


func _node(glb: Glb, index: int) -> Node3D:
	var d: Dictionary = glb.nodes[index]
	var out := Node3D.new()
	if d.has("mesh"):
		var m := MeshInstance3D.new()
		m.mesh = glb.mesh(int(d.mesh))
		out.free()
		out = m
	out.name = d.get("name", "n%d" % index)
	out.transform = glb.transform(d)
	for k: String in d.get("extras", {}):
		out.set_meta(k, d.extras[k])
	for c: int in d.get("children", []):
		out.add_child(_node(glb, c))
	return out


## The node of `root` with the extra `role`.
static func find(root: Node, role: String) -> Node3D:
	if root.get_meta("role", "") == role:
		return root
	for c in root.get_children():
		var hit := find(c, role)
		if hit:
			return hit
	return null
