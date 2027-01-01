extends Node
## Lamps, wall switches, stair panels, meters, short lights and curtains (lights.js, beacon.js, curtains.js of the old
## game). The worker (web/src/lamps.js) gives the numbers, the rooms and the grid; the light of most lamps is made in the
## shaders (world/lamplight.gdshaderinc). The 3 lamps nearest to the camera are real lights with shadows: their part of
## the shader light fades out.

const LAYER_LEAVES := 1 << 17             ## trees and grass (plants): the real lamps do not draw them a second time
const POOL := 3
const REAL_REACH := 14.0
const KEEP := 1.5
const FADE_S := 0.3
const RAYS := 3                           ## in a frame, to find the lamps whose light is in the view (`_look_for_light`)
const SEEN_S := 4.0                       ## a lamp keeps its shadow for so long after a ray found its light
const COLUMNS := 11                       ## of lamp_data (lamplight.gdshaderinc)
## The last column is a map: which lamps of the yard reach a square of 8 m. The same numbers are in lamplight.gdshaderinc.
const YARD_AT := Vector2(-24, -260)
const YARD_CELL := 8.0
const YARD_W := 44
const YARD_H := 48
const FX_MAX := 6
const HALO_MAX := 512
const HALO_FAR := 80.0
const STREET_HALO_FAR := 300.0             ## the lamps on posts: it fades in from there to 200 m
const HALO_R := {"street": 2.6, "bulkhead": 1.0, "bulb_wall": 0.6, "bulb_ceiling": 0.6, "chandelier": 0.9, "abazhur": 0.8, "plafond": 0.8, "fluor_wood": 0.9, "fluor_flat": 0.9}
const CONE := Vector3(7.0, 6.2, 1.0)       ## m: the width at the ground and the height of the light under a street lamp in fog and rain
const CONE_LIGHT := 0.012
const CLUSTER := 24.0                     ## m: the fixtures of a square are one draw
const BODY_FAR := 40.0                    ## farther away only the shining glass is drawn, but a street lamp keeps its post at each distance
const PANEL_OPEN := -1.74532925
const PANEL_SPEED := 4.0
const KEY_TILT := 0.12217305
const LEAF := Vector3(0.44, 0.43, 0.113)  ## width, half height, front of the closed leaves
const METERS: Array[Vector2] = [Vector2(-0.255, -0.020), Vector2(-0.110, -0.020), Vector2(-0.255, -0.250), Vector2(-0.110, -0.250)]
const METER_Z := 0.093
const METER_R := 0.065
const REACH := 1.6
const GRID16 := Vector2i(1288, 204)
const ARC_OUT := 0.15

## The short lights: power, range, life (s, the light falls with the square of the rest), `tail` = the fire after it,
## `flicker` = the part that changes at random, `hold` = until end().
const FLASHES := {
	"pm": {"color": 0xffc98a, "power": 5.0, "range": 7.0, "life": 0.06}, "tt": {"color": 0xffc98a, "power": 5.0, "range": 7.0, "life": 0.06},
	"mp5": {"color": 0xffc98a, "power": 5.0, "range": 7.0, "life": 0.06}, "ak74m": {"color": 0xffc27a, "power": 8.0, "range": 9.0, "life": 0.06},
	"deagle": {"color": 0xffc27a, "power": 8.0, "range": 9.0, "life": 0.06}, "m16": {"color": 0xffc27a, "power": 8.0, "range": 9.0, "life": 0.06},
	"aks74u": {"color": 0xffc27a, "power": 8.0, "range": 9.0, "life": 0.06}, "rpk74m": {"color": 0xffc27a, "power": 8.0, "range": 9.0, "life": 0.06},
	"m249": {"color": 0xffc27a, "power": 8.0, "range": 9.0, "life": 0.06}, "svd": {"color": 0xffc27a, "power": 11.0, "range": 10.0, "life": 0.07},
	"pkp": {"color": 0xffc27a, "power": 11.0, "range": 10.0, "life": 0.07}, "rpg7": {"color": 0xffb060, "power": 70.0, "range": 16.0, "life": 0.16},
	"akm": {"color": 0xffc27a, "power": 9.0, "range": 9.0, "life": 0.06}, "sks": {"color": 0xffc27a, "power": 9.0, "range": 9.0, "life": 0.06},
	"mosin": {"color": 0xffc27a, "power": 12.0, "range": 10.0, "life": 0.07}, "toz34": {"color": 0xffc27a, "power": 14.0, "range": 11.0, "life": 0.07},
	"saiga12": {"color": 0xffc27a, "power": 13.0, "range": 10.0, "life": 0.07}, "ppsh": {"color": 0xffc98a, "power": 6.0, "range": 7.0, "life": 0.06},
	"dp27": {"color": 0xffc27a, "power": 11.0, "range": 10.0, "life": 0.07}, "gl6": {"color": 0xffb060, "power": 6.0, "range": 7.0, "life": 0.07},
	"rocket": {"color": 0xffa050, "power": 60.0, "range": 14.0, "flicker": 0.3, "hold": true},
	"heat": {"color": 0xfff2dc, "power": 320.0, "range": 24.0, "life": 0.09, "tail": {"color": 0xff8a3a, "power": 45.0, "life": 0.5}},
	"c4": {"color": 0xffe2b0, "power": 900.0, "range": 40.0, "life": 0.14, "tail": {"color": 0xff7a2a, "power": 160.0, "life": 0.9}},
	"arc": {"color": 0xc4d6ff, "power": 8.0, "range": 4.0, "life": 0.07}, "rico": {"color": 0xffd08a, "power": 1.5, "range": 2.5, "life": 0.04},
	"glance": {"color": 0xffc070, "power": 30.0, "range": 8.0, "life": 0.12}, "headlight": {"color": 0xfff0d0, "power": 30.0, "range": 16.0, "hold": true},
	"torch": {"color": 0xfff1d6, "power": 26.0, "range": 14.0, "hold": true, "soft": true},
	"torch_red": {"color": 0xff3a20, "power": 4.5, "range": 6.0, "hold": true, "soft": true},
	"frag": {"color": 0xffe6b8, "power": 260.0, "range": 20.0, "life": 0.07, "tail": {"color": 0xff8a3a, "power": 30.0, "life": 0.25}},
	"shoplamp": {"color": 0xffb060, "power": 9.0, "range": 9.0, "flicker": 0.06, "hold": true}, "kpvt": {"color": 0xffc27a, "power": 34.0, "range": 18.0, "life": 0.07},
	"z_mend": {"color": 0xff753e, "power": 3.8, "range": 4.1, "life": 0.78},
	"z_summon": {"color": 0x9aca6b, "power": 4.0, "range": 3.8, "life": 0.85},
	"handflare": {"color": 0xff1a0c, "power": 32.0, "range": 20.0, "flicker": 0.22, "hold": true},
	"flame": {"color": 0xff7a2a, "power": 26.0, "range": 11.0, "flicker": 0.35, "hold": true},
	"screen": {"color": 0x8fb4ff, "power": 7.0, "range": 7.0, "hold": true, "soft": true},
	"carfire": {"color": 0xff7a2a, "power": 60.0, "range": 14.0, "flicker": 0.5, "hold": true},
}

class Lamp:
	var i: int
	var h: int
	var kind: String
	var def: Dictionary
	var color: Vector3          ## linear
	var pos: Vector3            ## the light
	var at: Vector3             ## the fixture
	var axis: Vector3
	var normal: Vector3
	var li: int                 ## the storey
	var stair: bool
	var column: int
	var sec: String             ## the section of its house; with `h` the stair hall
	var out: bool
	var dead: bool
	var blinker: bool
	var apt: Variant
	var bounce: float
	var meter: Meter
	var reach: Variant
	var kv: Variant
	var on := false             ## its switch or its hours
	var broken := false
	var gone := false           ## in a hole
	var lit := false
	var level := 0.0
	var dim := 1.0              ## a dip of the net
	var w := 0.0                ## the part that a real light has
	var slot := false
	var flick := 0.0
	var hold := 0.0
	var warm := -1.0
	var score := 0.0
	var seen := -INF            ## ms: when a ray found a point in its light (`_look_for_light`)
	var out_index := -1
	var parts: Array[Part] = []

class Switch:
	var i: int
	var h: int
	var pos: Vector3
	var normal: Vector3
	var lamps: PackedInt32Array
	var gone := false
	var parts: Array[Part] = []

class StairPanel:
	var i: int
	var h: int
	var pos: Vector3
	var normal: Vector3
	var inverse: Transform3D
	var open := false
	var angle := 0.0
	var gone := false
	var parts: Array[Part] = []
	var body: StaticBody3D

class Meter:
	var i: int
	var panel: StairPanel
	var apt: Variant
	var pos: Vector3
	var off := false
	var broken := false
	var lamps: Array[Lamp] = []

## A switch with its lamps, or a lamp without a switch.
class Unit:
	var id: int
	var middle: Vector3         ## a ball round its lamps (they never move), for the shots …
	var reach := -1.0           ## … −1 = not known yet
	var sw: int
	var h: int
	var lamps: PackedInt32Array
	var type: String            ## flat, common (16:40 to 07:20), none (the switch only)
	var room: String
	var apt: int
	var on := false
	var over := false           ## a player used the switch …
	var over_on := false
	var over_at := 0.0          ## … at this game hour
	var next := -INF

## One instance of a MultiMesh: a part of a fixture.
class Part:
	var mesh: MultiMesh
	var index: int
	var name: String
	func put(shines: float, shown: bool, turn := 0.0) -> void:
		mesh.set_instance_custom_data(index, Color(shines, 1.0 if shown else 0.0, turn, 0.0))

class Flash:
	extends RefCounted
	var def: Dictionary
	var position: Vector3
	var also: Array = []
	var gain := 1.0
	var rooms := Vector4.ZERO
	var open := 0
	var time := 0.0
	var fresh := true
	var dead := false
	var level := 0.0
	var score := 0.0
	var seen := -INF            ## ms: when a ray found a point in its light (`_look_for_light`)
	var color := Vector3.ZERO
	func end() -> void:
		dead = true

signal dipped                              ## lamps went down, or came back (`dip`)

var lamps: Array[Lamp] = []
var switches: Array[Switch] = []
var panels: Array[StairPanel] = []
var meters: Array[Meter] = []
var units: Array[Unit] = []
var curtains: Node

var _world: World
var _env: Node
var _doc: Dictionary
var _grid: PackedByteArray
var _zones: PackedFloat32Array      ## 4 numbers in a row (`zoneTable` in web/src/lamps.js)
var _houses: Array[Transform3D] = []
var _boxes: Array[AABB] = []              # of the fixtures of each house, in the game axes
var _units_of: Array[Array] = []
var _meters_of: Dictionary[int, Array] = {}      ## house -> its meters
var _next: Array[float] = []
var _seen: Array[float] = []
var _data := PackedFloat32Array()
var _texture: ImageTexture
var _rows := 0
var _dirty := true
var _dip := {}
var _cuts: Dictionary[int, Dictionary] = {}      ## what an electrician switched (`cut`)
var _outs: Array[Lamp] = []
var _road: Array = []
var _anim: Dictionary[Lamp, bool] = {}
var _swinging: Dictionary[StairPanel, bool] = {}
var _slots: Array[Dictionary] = []
var _reach: Array[Lamp] = []              ## the lit lamps near the eye that could get a shadow
var _rays := 0
var _flashes: Array[Flash] = []
var _hour := 0.0
var _slow := 0.0
var _fast := 0.0
var _programs_waited := false
var _hole_at := 0
var _near: Array = []
var _halos: MultiMesh
var _halo_wait := 0.0
var _beacon: MeshInstance3D
var _beacon_level := 0.0
var _beacon_glass: Array[ShaderMaterial] = []
var _body_far := BODY_FAR


func setup(world: World) -> void:
	_world = world
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF      # its things move in _process
	_env = world.module(&"environment")
	_hour = _env.abs if _env else 14.5
	var pack := Pack.open(await Files.fetch("models", Files.LAMPS))
	if pack == null:
		push_error("lamps: no data")
		return
	_doc = pack.doc
	_grid = pack.bytes(_doc.grid)
	_zones = pack.floats(_doc.zone_rows)
	_read()
	RenderingServer.global_shader_parameter_set("lamp_grid", ImageTexture.create_from_image(Image.create_from_data(int(_doc.w), int(_doc.h), false, Image.FORMAT_RGBA8, _grid)))
	_build_data()
	await _build_fixtures()
	_build_real()
	_build_halos()
	_build_beacon()
	for h in _houses.size():
		_schedule(h, true, true)
	curtains = load("res://lamps/curtains.gd").new()
	curtains.name = "Curtains"
	add_child(curtains)
	await curtains.setup(world, self)
	_send()
	world.built.connect(_listen, CONNECT_ONE_SHOT)
	var net := world.module(&"net")
	if net:
		net.event.connect(_on_event)
		net.welcomed.connect(func() -> void: _on_welcome(net.welcome))
		if not net.welcome.is_empty():
			_on_welcome(net.welcome)


## `destruction` starts after this module. A hole at any distance takes its fixtures at once: a lit lamp in the air shows from far away.
func _listen() -> void:
	var destruction := _world.module(&"destruction")
	if destruction:
		destruction.hole_made.connect(func(_house: int, at: Vector3, radius: float) -> void:
			for list: Array in [lamps, switches, panels]:
				for o: Object in list:
					if o.pos.distance_squared_to(at) < (radius + 1.0) * (radius + 1.0):
						_look_for_hole(o, destruction))


## The lamps and meters know each other: without this they stay in memory.
func _exit_tree() -> void:
	for m in meters:
		m.lamps.clear()
	_anim.clear()


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _read() -> void:
	for h: Dictionary in _doc.houses:
		_houses.append(Transform3D(Basis(Vector3.UP, h.yaw), Vector3(h.x, h.y, h.z)))
		_boxes.append(AABB())
		_units_of.append([])
		_next.append(-INF)
		_seen.append(-INF)
	for d: Dictionary in _doc.panels:
		var p := StairPanel.new()
		p.i = panels.size()
		p.h = int(d.h)
		p.pos = _v3(d.at)
		var pose := Transform3D(Basis(Vector3.UP, d.yaw), p.pos)
		p.normal = pose.basis.z
		p.inverse = pose.affine_inverse()
		panels.append(p)
		for n in 4:
			var m := Meter.new()
			m.i = meters.size()
			m.panel = p
			m.apt = _doc.meters[m.i].apt
			m.pos = pose * Vector3(METERS[n].x, METERS[n].y, METER_Z)
			meters.append(m)
		_widen(p.h, p.pos)
	for d: Dictionary in _doc.lamps:
		var l := Lamp.new()
		l.i = lamps.size()
		l.h = int(d.h)
		l.kind = d.k
		l.def = _doc.kinds[d.k]
		var c := Color.hex((int(l.def.color) << 8) | 255).srgb_to_linear()
		l.color = Vector3(c.r, c.g, c.b)
		l.at = _v3(d.at)
		l.pos = _v3(d.pos)
		var turn := Basis(Vector3.UP, d.yaw)
		l.axis = turn.x
		l.normal = turn.z
		l.li = int(d.li)
		l.stair = d.stair
		l.column = int(d.column)
		l.sec = d.sec
		l.out = d.out
		l.dead = d.dead
		l.blinker = d.blinker
		l.apt = d.get("apt")
		l.bounce = d.bounce
		l.reach = d.reach
		l.kv = d.kv
		if int(d.meter) >= 0:
			l.meter = meters[int(d.meter)]
			l.meter.lamps.append(l)
		if l.out:
			l.out_index = _outs.size()
			_outs.append(l)
		lamps.append(l)
		_widen(l.h, l.at)
	for d: Dictionary in _doc.switches:
		var s := Switch.new()
		s.i = switches.size()
		s.h = int(d.h)
		s.pos = _v3(d.at)
		s.normal = Basis(Vector3.UP, d.yaw).z
		s.lamps = PackedInt32Array(d.lamps)
		switches.append(s)
		_widen(s.h, s.pos)
	for d: Dictionary in _doc.units:
		var u := Unit.new()
		u.id = int(d.id)
		u.sw = int(d.sw)
		u.h = int(d.h)
		u.lamps = PackedInt32Array(d.lamps)
		u.type = d.type
		u.room = d.room
		u.apt = int(d.apt)
		units.append(u)
		_units_of[u.h].append(u)


func _widen(h: int, at: Vector3) -> void:
	_boxes[h] = AABB(at, Vector3.ZERO) if _boxes[h] == AABB() else _boxes[h].expand(at)


# ---------------------------------------------------------------- the textures of the shaders
func _build_data() -> void:
	_rows = maxi(maxi(lamps.size(), _outs.size() + 8), maxi(YARD_W * YARD_H, _zones.size() / 4))
	_data.resize(_rows * COLUMNS * 4)
	for l in lamps:
		_cell(0, l.i, Vector4(l.pos.x, l.pos.y, l.pos.z, l.def.range))
		_cell(2, l.i, Vector4(0, 0, 0, _doc.lamps[l.i].sky))
	for l in _outs:
		_cell(3, l.out_index, Vector4(l.pos.x, l.pos.y, l.pos.z, 0))
		_put_in_yard(l)
	for i in _zones.size() / 4:
		_cell(10, i, Vector4(_zones[4 * i], _zones[4 * i + 1], _zones[4 * i + 2], _zones[4 * i + 3]))
	_texture = ImageTexture.create_from_image(_picture())
	RenderingServer.global_shader_parameter_set("lamp_data", _texture)


## Writes a lamp of the yard into the squares of the map that its light reaches: at most 4 in one square.
func _put_in_yard(l: Lamp) -> void:
	var at := Vector2(l.pos.x, l.pos.z) - YARD_AT
	var reach := Vector2.ONE * float(l.def.range)
	var from := Vector2i(((at - reach) / YARD_CELL).floor())
	var to := Vector2i(((at + reach) / YARD_CELL).floor())
	if from.x < 0 or from.y < 0 or to.x >= YARD_W or to.y >= YARD_H:
		push_error("lamps: a lamp of the yard at %s is not in the map (YARD_AT)" % l.pos)
		return
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			var corner := Vector2(x, z) * YARD_CELL
			if at.distance_to(at.clamp(corner, corner + Vector2.ONE * YARD_CELL)) >= reach.x:
				continue
			var o := 4 * ((z * YARD_W + x) * COLUMNS + 9)
			var k := 0
			while k < 4 and _data[o + k] > 0.0:
				k += 1
			if k == 4:
				push_error("lamps: more than 4 lamps of the yard reach the square %d, %d" % [x, z])
				return
			_data[o + k] = l.out_index + 1


func _picture() -> Image:
	return Image.create_from_data(COLUMNS, _rows, false, Image.FORMAT_RGBAF, _data.to_byte_array())


func _cell(column: int, row: int, v: Vector4) -> void:
	var o := 4 * (row * COLUMNS + column)
	_data[o] = v.x
	_data[o + 1] = v.y
	_data[o + 2] = v.z
	_data[o + 3] = v.w
	_dirty = true


func _write_row(l: Lamp) -> void:
	var direct := l.color * (float(l.def.power) * l.level * l.dim * (1.0 - l.w))
	var back := l.color * (float(l.def.power) * l.level * l.dim * l.bounce)
	_cell(1, l.i, Vector4(direct.x, direct.y, direct.z, 0))
	_cell(8, l.i, Vector4(l.color.x, l.color.y, l.color.z, 0) * float(l.def.power) * l.level * l.dim)
	_cell(2, l.i, Vector4(back.x, back.y, back.z, _data[4 * (l.i * COLUMNS + 2) + 3]))
	if l.out_index >= 0:
		var full := l.color * (float(l.def.power) * l.level * l.dim)
		_cell(3, l.out_index, Vector4(l.pos.x, l.pos.y, l.pos.z, l.def.range if l.level > 0.0 else 0.0))
		_cell(4, l.out_index, Vector4(full.x, full.y, full.z, l.w))


func _send() -> void:
	if _dirty:
		_dirty = false
		_texture.update(_picture())
	var lit := func(k: int) -> bool: return _data[4 * (k * COLUMNS + 3) + 3] > 0.0
	var roads := 0
	for k in _road.size():
		if lit.call(_outs.size() + k):
			roads = k + 1
	var yard := range(_outs.size()).any(lit)
	RenderingServer.global_shader_parameter_set("lamp_count", Vector4(roads, mini(FX_MAX, _flashes.size()), 2 if yard else 1, _outs.size()))


## The net of the place is weak: the lamps within `radius` of `at` go down to `level` for `seconds`.
func dip(at: Vector3, radius: float, level: float, seconds: float) -> void:
	if seconds <= 0.0:
		return
	_dip = {"at": at, "radius": radius, "level": level, "left": seconds}
	_show_dip()


## The part of its light that a lamp at `at` gives now.
func dim(at: Vector3) -> float:
	return _dip.level if _dip and Vector2(at.x - _dip.at.x, at.z - _dip.at.z).length() < _dip.radius else 1.0


## Some lamps of the streets are worn: they drop out now and then, the same ones at the same time on each page.
static func worn(at: Vector3, time: float) -> float:
	var h := Ambience.habit([roundi(at.x), roundi(at.z)])
	if h > 0.14:
		return 1.0
	var t := time + h * 977.0
	if fposmod(t, 9.0 + h * 60.0) > 3.2:      # it shines well for some seconds
		return 1.0
	return 0.12 if Ambience.habit([roundi(at.x), floori(t * 9.0)]) < 0.42 else 1.0


## The circuit `id` with all lamps within `radius` of `at` goes off, or on, until `uncut` (#311). `storey` = only those of the same floor: the panel of a
## stair hall. The lamps of the houses of the territory and of its roads ask `cut_at` too.
func cut(id: int, at: Vector3, radius: float, on: bool, storey := false) -> void:
	_cuts[id] = {"at": at, "radius": radius, "on": on, "storey": storey}
	_cut_shows(_cuts[id])


func uncut(id: int) -> void:
	if _cuts.has(id):
		var c := _cuts[id]
		_cuts.erase(id)
		_cut_shows(c)


static func _in_circuit(c: Dictionary, p: Vector3) -> bool:
	return p.distance_squared_to(c.at) <= c.radius * c.radius and (not c.storey or absf(p.y - c.at.y) < 2.2)


## −1 = an electrician took the light from `p`, 1 = he gave it, 0 = all as usual.
func cut_at(p: Vector3) -> int:
	for c: Dictionary in _cuts.values():
		if _in_circuit(c, p):
			return 1 if c.on else -1
	return 0


func _cut_shows(c: Dictionary) -> void:
	for l in lamps:
		if _in_circuit(c, l.pos):
			_relight(l)
	dipped.emit()
	var territory := _world.module(&"territory")
	if territory and territory.get("houses"):
		territory.houses.relight_near(c.at, c.radius)


## The lamps that the panel at `at` switches.
func circuit(at: Vector3, radius: float, storey: bool) -> Array[Lamp]:
	var c := {"at": at, "radius": radius, "storey": storey}
	return lamps.filter(func(l: Lamp) -> bool: return not l.broken and not l.dead and not l.gone and _in_circuit(c, l.pos))


func circuit_lit(at: Vector3, radius: float, storey: bool) -> bool:
	return circuit(at, radius, storey).any(func(l: Lamp) -> bool: return l.lit)


func _show_dip() -> void:
	for l in lamps:
		var now := dim(l.pos)
		if l.dim != now:
			l.dim = now
			if l.level > 0.0:
				_write_row(l)
				_show_lamp(l)
	dipped.emit()


## The nearest lit lamps of the roads: at most 8 of {pos: Vector3, color: Color, power, range, level}.
func set_road_lamps(list: Array) -> void:
	_road = list.slice(0, 8)
	for k in 8:
		var row := _outs.size() + k
		if k >= _road.size():
			_cell(3, row, Vector4.ZERO)
			continue
		var d: Dictionary = _road[k]
		var c := (d.color as Color).srgb_to_linear()
		var p: float = d.power * d.level
		_cell(3, row, Vector4(d.pos.x, d.pos.y, d.pos.z, d.range if p > 0.0 else 0.0))
		_cell(4, row, Vector4(c.r * p, c.g * p, c.b * p, 0))


## The part of the sky that the room of lamp `i` sees: a garage with an open gate gets the light of the day.
func set_sky(i: int, sky: float) -> void:
	_data[4 * (i * COLUMNS + 2) + 3] = sky
	_dirty = true


# ---------------------------------------------------------------- the fixtures
func _build_fixtures() -> void:
	var glb := Glb.open(await Files.fetch("models/lights.glb", Files.FLAT))
	if glb == null:
		push_error("lamps: no lights.glb")
		return
	var models := {}
	for r: int in glb.roots():
		models[glb.nodes[r].name] = glb.nodes[r]
	var groups := {}                      # model -> cluster -> owners
	var add := func(model: String, owner: Object, at: Vector3, yaw: float) -> void:
		var key := Vector3i(int(owner.h), floori(at.x / CLUSTER), floori(at.z / CLUSTER))
		groups.get_or_add(model, {}).get_or_add(key, []).append([owner, Transform3D(Basis(Vector3.UP, yaw), at)])
	for l in lamps:
		add.call(l.def.get("model", l.kind) + ("|" + l.kind if l.def.has("model") else ""), l, l.at, _doc.lamps[l.i].yaw)
	for s in switches:
		add.call("switch", s, s.pos, _doc.switches[s.i].yaw)
	for p in panels:
		add.call("panel", p, p.pos, _doc.panels[p.i].yaw)
	var materials := {}
	for model: String in groups:
		var name := model.get_slice("|", 0)
		var kind := model.get_slice("|", model.count("|"))
		var node: Dictionary = models["l_" + name]
		for child: int in node.children:
			var n: Dictionary = glb.nodes[child]
			var part: String = n.name.trim_prefix("l_%s_" % name)
			var rel := glb.transform(n)
			var mesh := glb.mesh(int(n.mesh))
			for key: Vector3i in groups[model]:
				var owners: Array = groups[model][key]
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_custom_data = true
				mm.mesh = mesh
				mm.instance_count = owners.size()
				for i in owners.size():
					var owner: Object = owners[i][0]
					mm.set_instance_transform(i, owners[i][1] * rel)
					var p := Part.new()
					p.mesh = mm
					p.index = i
					p.name = part
					owner.parts.append(p)
				var instance := MultiMeshInstance3D.new()
				instance.multimesh = mm
				instance.set_meta(&"part", "%d|%s" % [key.x, key])      # core/occlusion.gd
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var mat_key := "%s|%s|%s" % [model, part, ""]
				if not materials.has(mat_key):
					materials[mat_key] = _fixture_material(mesh.surface_get_material(0), part, float(_doc.kinds[kind].glow) if _doc.kinds.has(kind) else 1.0)
				instance.material_override = materials[mat_key]
				if part != "glow" and kind != "street":
					instance.visibility_range_end = _body_far
				add_child(instance)
		await get_tree().process_frame
	for l in lamps:
		_show_lamp(l)
	for s in switches:
		_show_switch(s)
	for p in panels:
		_show_panel(p)
		_add_leaf(p)


func _fixture_material(from: StandardMaterial3D, part: String, glow: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var blend := from.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	var shader := load("res://lamps/fixture.gdshader") as Shader
	if blend:
		shader = _glass_shader(shader)
	m.shader = shader
	m.set_shader_parameter("albedo", from.albedo_color)
	m.set_shader_parameter("rough", from.roughness)
	m.set_shader_parameter("metal", from.metallic)
	for t: Array in [["albedo_map", from.albedo_texture], ["orm_map", from.roughness_texture], ["glow_map", from.emission_texture]]:
		if t[1]:
			m.set_shader_parameter(t[0], t[1])
	if part == "glow":
		m.set_shader_parameter("glow", Vector3.ONE * glow)
	m.set_shader_parameter("axis", Vector3.RIGHT if part == "key" else Vector3.UP if part == "door" else Vector3.ZERO)
	return m


var _glass: Shader

func _glass_shader(from: Shader) -> Shader:
	if _glass == null:
		_glass = Shader.new()
		_glass.code = from.code.replace("shader_type spatial;", "shader_type spatial;\n#define BLEND")
	return _glass


func _show_lamp(l: Lamp) -> void:
	var bare: bool = l.def.get("bulb", false) and (l.broken or l.dead)      # the bulb is gone: only the socket stays
	for p in l.parts:
		p.put(l.level * l.dim, not l.gone and not (bare and p.name in ["glow", "glass"]))


func _show_switch(s: Switch) -> void:
	for p in s.parts:
		p.put(0.0, not s.gone, (-KEY_TILT if units[s.i].on else KEY_TILT) if p.name == "key" else 0.0)


func _show_panel(p: StairPanel) -> void:
	for q in p.parts:
		var whole := not (q.name.begins_with("mglass") and meters[p.i * 4 + int(q.name[6])].broken)
		q.put(0.0, whole and not p.gone, p.angle if q.name == "door" else 0.0)


## An open leaf is in the way of a player: a thin box that turns about the hinge.
func _add_leaf(p: StairPanel) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(LEAF.x, 2.0 * LEAF.y, 0.02)
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = Vector3(LEAF.x / 2.0, 0, 0)
	p.body = StaticBody3D.new()
	p.body.collision_layer = 0
	p.body.collision_mask = 0
	p.body.set_meta("surface", "metal")
	p.body.add_child(node)
	add_child(p.body)
	_turn_leaf(p)


func _turn_leaf(p: StairPanel) -> void:
	p.body.transform = p.inverse.affine_inverse() * Transform3D(Basis(Vector3.UP, p.angle), Vector3(-0.37, 0, LEAF.z - 0.0015))
	p.body.collision_layer = Site.LAYER_DOORS if p.angle != 0.0 and not p.gone else 0


# ---------------------------------------------------------------- the schedule
const M32 := 0xffffffff

## The integer hash of the old game (3 numbers -> 0..1): the same evenings on all clients.
static func hash3(a: int, b := 0, c := 0) -> float:
	var h := (((a & M32) * 0x9e3779b1) & M32) ^ ((((b + 0x7f4a7c15) & M32) * 0x85ebca6b) & M32) ^ ((((c + 0x165667b1) & M32) * 0xc2b2ae35) & M32)
	h ^= h >> 16
	h = (h * 0x7feb352d) & M32
	h ^= h >> 15
	h = (h * 0x846ca68b) & M32
	h ^= h >> 16
	return h / 4294967296.0


## The intervals (game hours: start, end, start, …) of a unit in the night that starts at noon of day `d`.
static func night(u: Unit, d: int, out: PackedFloat64Array) -> void:
	var noon := 24.0 * d + 12.0
	if u.type == "common":
		out.append(noon + 4.67)
		out.append(noon + 19.33)
		return
	if u.type != "flat" or hash3(u.apt, 1) < 0.10 or hash3(u.apt, d, 2) >= 0.78:      # nobody lives here; nobody is at home
		return
	var h1 := hash3(u.id, d, 3)
	var h2 := hash3(u.id, d, 4)
	var h3 := hash3(u.id, d, 5)
	var h4 := hash3(u.id, d, 6)
	var evening := hash3(u.id, d, 7)
	var morning := hash3(u.id, d, 8)
	var add := func(a: float, b: float) -> void:
		out.append(noon + a)
		out.append(noon + b)
	match u.room:
		"room":
			if evening < 0.85: add.call(4.6 + 1.6 * h1, 9.5 + 3.5 * h2)
			if morning < 0.35: add.call(18.0 + h3, 19.5 + 0.3 * h4)
		"kitchen":
			if evening < 0.8: add.call(5.0 + 1.5 * h1, 7.5 + 2.5 * h2)
			if morning < 0.5: add.call(17.8 + h3, 19.4 + 0.5 * h4)
		"hall":
			if evening < 0.25: add.call(4.6 + 1.6 * h1, 10.0 + h2)
		_:
			if evening < 0.3: add.call(8.0 + 3.0 * h1, 8.3 + 3.0 * h1)


## The unit is on at the game hour `at`. A used switch wins until the next edge of the schedule; `u.next` = that hour.
static func wanted(u: Unit, at: float) -> bool:
	var d := floori((at - 12.0) / 24.0)
	var iv := PackedFloat64Array()
	night(u, d - 1, iv)
	night(u, d, iv)
	var on := false
	var edge := -INF
	var next := 24.0 * (d + 1) + 12.0
	for k in range(0, iv.size(), 2):
		if at >= iv[k] and at < iv[k + 1]:
			on = true
		for e: float in [iv[k], iv[k + 1]]:
			if e <= at:
				edge = maxf(edge, e)
			else:
				next = minf(next, e)
	u.next = next
	return u.over_on if u.over and u.over_at >= edge else on


func _set_unit(u: Unit, on: bool, silent: bool) -> void:
	if u.on == on:
		return
	u.on = on
	if u.sw >= 0:
		_show_switch(switches[u.sw])
	for i in u.lamps:
		lamps[i].on = on
		_relight(lamps[i], silent)


## Only the units of a house whose edge has come; `all` = each one (a new state).
func _schedule(h: int, silent := false, all := false) -> void:
	var back := _hour < _seen[h]
	if not all and not back and _hour < _next[h]:
		return
	var next := INF
	for u: Unit in _units_of[h]:
		if all or back or _hour >= u.next:
			_set_unit(u, wanted(u, _hour), silent)
		next = minf(next, u.next)
	_next[h] = next
	_seen[h] = _hour


func _relight(l: Lamp, silent := false) -> void:
	var on := l.on and not l.broken and not l.dead and not l.gone and not (l.meter and (l.meter.off or l.meter.broken))
	if _cuts:
		var cut := cut_at(l.pos)
		on = false if cut < 0 else not (l.broken or l.dead or l.gone) if cut > 0 else on
	if on != l.lit:
		var calm := silent or _away(l.h) > 60.0
		l.lit = on
		l.flick = 0.8 + 0.7 * randf() if on and not calm and l.def.get("start", false) else 0.0
		l.warm = 0.0 if on and not calm and l.def.has("warm") else -1.0
		l.level = 1.0 if on and l.flick == 0.0 and l.warm < 0.0 else 0.0
		if on and (l.flick > 0.0 or l.warm >= 0.0 or l.blinker):
			_anim[l] = true
		else:
			_anim.erase(l)
		_write_row(l)
	_show_lamp(l)


## A tube that starts blinks, a worn tube drops out now and then, a street lamp warms.
func _animate(delta: float) -> void:
	for l: Lamp in _anim.keys():
		var level := 1.0
		if l.warm >= 0.0:
			l.warm += delta
			var k := minf(1.0, l.warm / float(l.def.warm))
			level = 0.1 + 0.9 * k * k
			if k == 1.0:
				l.warm = -1.0
		else:
			l.hold -= delta
			l.flick = maxf(0.0, l.flick - delta)
			if l.hold > 0.0:
				level = l.level
			elif l.flick > 0.0:
				level = 0.0 if l.level > 0.5 else 1.0
				l.hold = 0.03 + 0.05 * randf() if level > 0.0 else 0.05 + 0.2 * randf()
			elif l.blinker:
				level = 0.15 if l.level > 0.5 and randf() < 0.3 else 1.0
				l.hold = 0.04 + 0.1 * randf() if level < 1.0 else 0.1 + 1.5 * randf()
		if level == 1.0 and l.warm < 0.0 and l.flick == 0.0 and not l.blinker:
			_anim.erase(l)
		if level == l.level:
			continue
		l.level = level
		_write_row(l)
		_show_lamp(l)


## The distance (m, in the plan) from the camera to the fixtures of a house.
func _away(h: int) -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return INF
	var b := _boxes[h]
	var p := camera.global_position
	return Vector2(maxf(maxf(b.position.x - p.x, 0.0), p.x - b.end.x), maxf(maxf(b.position.z - p.z, 0.0), p.z - b.end.z)).length()


# ---------------------------------------------------------------- the grid
func _ids(x: int, y: int) -> Vector2i:
	var o := 4 * (x + y * int(_doc.w))
	return Vector2i(_grid[o] + 256 * _grid[o + 1], _grid[o + 2] + 256 * _grid[o + 3])


## [lamp + 1, lamp + 1, 1 = the open air]: the twin of lamp_cell of the shader.
func cell_at(p: Vector3) -> Vector3i:
	if p.z < _doc.zmax and p.z > _doc.zmin:
		for z: Dictionary in _doc.zones:
			var dx: float = p.x - z.ox
			var dz: float = p.z - z.oz
			var qx: float = dx * z.c + dz * z.s
			var qy: float = dz * z.c - dx * z.s
			if qx < 0.0 or qy < 0.0 or qx >= z.w or qy >= z.l or p.y > z.top:
				continue
			var row := int(p.y > z.cuts[0]) + int(p.y > z.cuts[1])
			var c := _ids(int(z.u0) + int(qy / z.cell), int(z.v0) + int(qx / z.cell) + row * int(z.nx))
			if c.x + c.y > 0:
				return Vector3i(c.x, c.y, 0)
	var q := p
	var shift := 0
	var i := floori((q.x + 0.2) / 0.05)
	var k := floori((q.z + 0.2) / 0.05)
	if i < 0 or i >= GRID16.x or k < 0 or k >= GRID16.y:
		q = _houses[2].affine_inverse() * p
		shift = int(_doc.off20)
		i = floori((q.x + 0.2) / 0.05)
		k = floori((q.z + 0.2) / 0.05)
	if i >= 0 and i < GRID16.x and k >= 0 and k < GRID16.y:
		var yard := int(q.z < 0.16 or q.z > 9.64 or q.x < 0.16 or q.x > 63.84)
		if q.y >= 13.9:
			return Vector3i(0, 0, yard)
		var xw := fposmod(q.x, 16.0)
		var row := clampi(floori((q.y + 0.6) / 2.8) + 1, 0, 6) if xw > 6.4 and xw < 9.6 and q.z < 4.9 else (0 if q.y < -0.11 else mini(6, floori((q.y + 0.11) / 2.8) + 1))
		var c := _ids(i, k + row * GRID16.y)
		return Vector3i(c.x + shift if c.x else 0, c.y + shift if c.y else 0, yard)
	for g: Dictionary in _doc.grids:
		i = floori((p.x - g.x0) / 0.1)
		k = floori((p.z - g.z0) / 0.1)
		if i < 0 or i >= g.nx or k < 0 or k >= g.nz:
			continue
		var stair := false
		for r: Array in g.rules:
			stair = stair or (p.x > r[0] and p.x < r[1] and p.z > r[2] and p.z < r[3])
		var row := 0
		for y: float in (g.cuts if stair else g.slabs):
			row += int(p.y >= y)
		var c := _ids(int(g.u0) + k, i + row * int(g.nx))
		var yard := int(c == Vector2i.ZERO)
		return Vector3i(0, 0, yard) if c.x == 65535 or p.y >= g.top else Vector3i(c.x, c.y, yard)
	var g: Dictionary = _doc.gar
	i = floori((p.x - g.x0) / 0.1)
	k = floori((p.z - g.z0) / 0.1)
	if i >= 0 and i < g.nx and k >= 0 and k < g.nz:
		var c := _ids(int(g.u0) + k, i)
		if c.x > 0 and p.y < c.y * 0.001 - 10.0:
			return Vector3i(c.x, 0, 0)
	return Vector3i(0, 0, 1)


## The lamps (0, 1 or 2 numbers) that shine on a point.
func lamp_at(p: Vector3) -> PackedInt32Array:
	var c := cell_at(p)
	var out := PackedInt32Array()
	if c.x > 0:
		out.append(c.x - 1)
	if c.y > 0:
		out.append(c.y - 1)
	return out


func windows() -> Array:
	return curtains.windows() if curtains else []


# ---------------------------------------------------------------- the real lights
func _build_real() -> void:
	for i in POOL:
		var light := OmniLight3D.new()
		light.light_energy = 0.0
		light.visible = false
		light.shadow_enabled = true
		light.add_to_group(Shaders.SHADOWS)
		light.omni_attenuation = 2.0
		light.light_specular = 1.0
		light.shadow_bias = 0.03
		light.shadow_normal_bias = 1.0
		light.light_cull_mask &= ~(LAYER_LEAVES | Site.SEEN_OUTSIDE | GunModels.LAYER_OWN)      # the shader lights the own hands
		add_child(light)
		_slots.append({"light": light, "lamp": null, "want": null, "w": 0.0})


## The lamps of the room of the camera first, then the nearest. A floor stops the light: only the lamps of the same
## storey count. A stair hall is open from floor to floor: its lamps, and for an eye in it also those of the flats, count one storey farther.
func _assign(eye: Vector3) -> void:
	var here := lamp_at(eye)
	_reach.clear()
	var in_hall := Array(here).any(func(i: int) -> bool: return lamps[i].stair)
	var list: Array[Lamp] = []
	for h in _houses.size():
		if _away(h) > REAL_REACH:
			continue
		for u: Unit in _units_of[h]:
			for i in u.lamps:
				var l := lamps[i]
				if not l.lit or not l.def.get("real", true):
					continue
				var d := l.pos.distance_to(eye)
				if d > REAL_REACH:
					continue
				if not l.out and not here.has(l.i) and absf(l.pos.y - 1.0 - eye.y) > (3.6 if l.stair or in_hall else 1.7):
					continue
				_reach.append(l)
				if not here.has(l.i) and Time.get_ticks_msec() - l.seen > 1000.0 * SEEN_S:
					continue
				l.score = d - (100.0 if here.has(l.i) else 0.0) - (KEEP if l.slot else 0.0)
				list.append(l)
	list.sort_custom(func(a: Lamp, b: Lamp) -> bool: return a.score < b.score)
	list.resize(mini(list.size(), POOL))
	for s in _slots:
		if s.want and not list.has(s.want):
			s.want.slot = false
			s.want = null
	for l in list:
		if l.slot:
			continue
		for s in _slots:
			if s.want == null:
				s.want = l
				l.slot = true
				break


## Each lamp with a shadow costs a pass over all things near it, also when its light is behind a wall. So a lamp of another room gets its shadow
## only when a ray from the eye ends at a point that its light reaches: through an open door, a window or a hole. Without a shadow it
## shines in its own room as before. Every second ray goes into the view, the others go to all sides, for the next turn.
func _look_for_light(camera: Camera3D) -> void:
	if camera == null or _reach.is_empty():
		return
	var eye := camera.global_position
	var now := Time.get_ticks_msec()
	for k in RAYS:
		_rays += 1
		var a := fposmod(_rays * 0.7548777, 1.0)      # points that fill a square evenly
		var b := fposmod(_rays * 0.5698403, 1.0)
		var way := camera.project_ray_normal(Vector2(a, b) * get_viewport().get_visible_rect().size) if _rays % 2 else Vector3(sqrt(1.0 - (2.0 * b - 1.0) ** 2) * cos(TAU * a), 2.0 * b - 1.0, sqrt(1.0 - (2.0 * b - 1.0) ** 2) * sin(TAU * a))
		var hit := _world.ray(eye, eye + way * 2.0 * REAL_REACH)
		if hit.is_empty():
			continue
		var at: Vector3 = hit.position + hit.normal * 0.05
		for l in _reach:
			if now - l.seen > 500.0 and at.distance_to(l.pos) < l.def.range and _world.ray(at, l.pos.move_toward(at, 0.15)).is_empty():
				l.seen = now


func _move_slots(delta: float) -> void:
	for s in _slots:
		var light: OmniLight3D = s.light
		if s.lamp != s.want:
			s.w = maxf(0.0, s.w - delta / FADE_S)
			if s.w == 0.0:
				if s.lamp:
					s.lamp.w = 0.0
					_write_row(s.lamp)
				s.lamp = s.want
				if s.lamp:
					light.position = s.lamp.pos
					light.omni_range = s.lamp.def.range
					light.light_color = Color(s.lamp.color.x, s.lamp.color.y, s.lamp.color.z).linear_to_srgb()
		elif s.lamp and s.w < 1.0:
			s.w = minf(1.0, s.w + delta / FADE_S)
		var l: Lamp = s.lamp
		if l and l.w != s.w:
			l.w = s.w
			_write_row(l)
		var energy := float(l.def.power) * l.level * float(s.w) / PI if l else 0.0
		if light.light_energy != energy:
			light.light_energy = energy
			light.visible = energy > 0.0


# ---------------------------------------------------------------- the short lights
## A short light of the kind `kind` (FLASHES) at `at`: it shines in the room of `at` and in the rooms of the points `also`,
## not through the other walls. A held light follows its field `position` and goes out with end().
func flash(at: Vector3, kind: String, strength := 1.0, also: Array = []) -> Flash:
	if not FLASHES.has(kind):
		return null
	var f := Flash.new()
	f.def = FLASHES[kind]
	f.position = at
	f.gain = strength
	f.also = also
	_zone(f)
	_flashes.append(f)
	return f


func _zone(f: Flash) -> void:
	var rooms: Array[int] = []
	f.open = 0
	for p: Vector3 in [f.position] + f.also:
		var c := cell_at(p)
		if c.x == 0 and c.y == 0:
			f.open |= 1 if c.z else 2
		for id: int in [c.x, c.y]:
			if id and not rooms.has(id) and rooms.size() < 4:
				rooms.append(id)
	rooms.resize(4)
	f.rooms = Vector4(rooms[0], rooms[1], rooms[2], rooms[3])


static func _rgb(hex: int) -> Vector3:
	var c := Color.hex((hex << 8) | 255).srgb_to_linear()
	return Vector3(c.r, c.g, c.b)


func _short_lights(delta: float, eye: Vector3) -> float:
	var day: float = 1.0 - _env.night if _env else 1.0
	var glow := 0.0
	for i in range(_flashes.size() - 1, -1, -1):
		var f := _flashes[i]
		var d := f.def
		var held: bool = d.get("hold", false)
		if f.fresh:
			f.fresh = false                # the first frame shows the full light
		else:
			f.time += delta
		if f.dead or (not held and f.time >= maxf(d.life, d.tail.life if d.has("tail") else 0.0)):
			_flashes.remove_at(i)
			_dirty = true
			continue
		if held:
			_zone(f)
		var dim := 1.0 - (0.75 if f.open & 1 else 0.35) * day
		var a := 1.0 if held else pow(maxf(0.0, 1.0 - f.time / float(d.life)), 2.0)
		if d.has("flicker"):
			a *= 1.0 - float(d.flicker) * randf()
		a *= float(d.power) * dim * f.gain
		f.color = _rgb(d.color) * a
		f.level = a
		if d.has("tail"):
			var b := float(d.tail.power) * dim * f.gain * pow(maxf(0.0, 1.0 - f.time / float(d.tail.life)), 2.0)
			f.color += _rgb(d.tail.color) * b
			f.level += b
		var d2 := f.position.distance_squared_to(eye)
		f.score = f.level / (4.0 + d2)
		if d2 < float(d.range) * float(d.range):
			glow += f.level / (1.0 + d2)
	if _flashes.size() > FX_MAX:
		_flashes.sort_custom(func(a: Flash, b: Flash) -> bool: return a.score > b.score)
	for i in mini(FX_MAX, _flashes.size()):
		var f := _flashes[i]
		_cell(5, i, Vector4(f.position.x, f.position.y, f.position.z, f.def.range))
		_cell(6, i, Vector4(f.color.x, f.color.y, f.color.z, f.open + (4 if f.def.has("soft") else 0)))      # soft: a low limit near it (lamplight.gdshaderinc)
		_cell(7, i, f.rooms)
	return glow


## An electric arc at `at` on a surface with the normal `n`.
func flare(at: Vector3, n: Vector3, strength := 1.0) -> void:
	flash(at + n * ARC_OUT, "arc", strength)


# ---------------------------------------------------------------- shots and blasts
## The whole lamps on the way of a bullet, the nearest first: [{i, dist, position}], at most 4.
## A bullet comes here in each frame of its flight: most lamps are far from its way, and plain numbers find that ten times faster than `Geometry3D`.
func ray_lamps(from: Vector3, to: Vector3) -> Array:
	var hits: Array = []
	var length := from.distance_to(to)
	var way := (to - from) / maxf(length, 1e-6)
	for h in _houses.size():
		if not _boxes[h].grow(1.0).intersects_segment(from, to):
			continue
		for u: Unit in _units_of[h]:
			if u.reach < 0.0:
				_measure(u)
			if u.lamps.is_empty() or World.off_the_way(u.middle, from, way, length) > u.reach * u.reach:
				continue
			for i in u.lamps:
				var l := lamps[i]
				if l.broken or l.dead or l.gone:
					continue
				var half: float = l.def.half
				if World.off_the_way(l.pos, from, way, length) > (half + l.def.hit + 0.01) ** 2:
					continue
				var near := Geometry3D.get_closest_points_between_segments(from, to, l.pos - l.axis * half, l.pos + l.axis * half) if half > 0.0 else PackedVector3Array([Geometry3D.get_closest_point_to_segment(l.pos, from, to), l.pos])
				var gap := near[0].distance_squared_to(near[1])
				var r: float = l.def.hit
				if gap <= r * r:
					var dist := maxf(0.0, from.distance_to(near[0]) - sqrt(r * r - gap))
					hits.append({"i": l.i, "dist": dist, "position": from + (to - from).normalized() * dist})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
	return hits.slice(0, 4)


func _measure(u: Unit) -> void:
	u.reach = 0.0
	for i in u.lamps:
		u.middle += lamps[i].pos / u.lamps.size()
	for i in u.lamps:
		u.reach = maxf(u.reach, u.middle.distance_to(lamps[i].pos) + lamps[i].def.half + lamps[i].def.hit + 0.01)


func ray_meters(from: Vector3, to: Vector3) -> Array:
	var hits: Array = []
	var length := from.distance_to(to)
	var way := (to - from) / maxf(length, 1e-6)
	if _meters_of.is_empty():
		for m in meters:
			_meters_of.get_or_add(m.panel.h, []).append(m)
	for h: int in _meters_of:
		if not _boxes[h].grow(1.0).intersects_segment(from, to):
			continue
		for m: Meter in _meters_of[h]:
			if m.broken or m.panel.gone or World.off_the_way(m.pos, from, way, length) > (METER_R + 0.01) ** 2:
				continue
			var p := Geometry3D.get_closest_point_to_segment(m.pos, from, to)
			var gap := p.distance_squared_to(m.pos)
			if gap <= METER_R * METER_R:
				var dist := maxf(0.0, from.distance_to(p) - sqrt(METER_R * METER_R - gap))
				hits.append({"i": m.i, "dist": dist, "position": from + (to - from).normalized() * dist})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dist < b.dist)
	return hits.slice(0, 2)


## The thin glass of a lamp or a meter.
func _shards(at: Vector3, velocity: Vector3, spread: float, count: int) -> void:
	var fx := _world.module(&"fx")
	if fx:
		fx.particles({"n": count, "p": at, "v": velocity, "spread": spread, "tile": 4, "color": 0xf2f2f0, "size": 0.012 if count == 10 else 0.01, "life": 0.9, "gravity": 1.0, "drag": 0.6, "spin": 14.0, "hold": true})


## The short circuit crackles for `life` s; without the module `fx` only its light.
func _arc(at: Vector3, n: Vector3, power: float, life: float, size: float) -> void:
	var fx := _world.module(&"fx")
	if fx:
		fx.electric(at, n, power, life, size)
	else:
		flare(at, n, power)


func break_lamp(i: int, way := Vector3.DOWN, quiet := false) -> void:
	if i < 0 or i >= lamps.size() or lamps[i].broken:
		return
	var l := lamps[i]
	var shone := l.lit
	l.broken = true
	_relight(l)
	if quiet:
		return
	_shards(l.pos, way * 1.5, 2.0, 10)
	if shone:
		_arc(l.pos, l.normal if float(l.def.at[2]) != 0.0 else Vector3.DOWN, 0.7, 0.6, 0.8)
		_play("spark", l.pos, 0.6)
	_play("glass_break", l.pos, 0.5)
	_play("hit_glass", l.pos)


func break_meter(i: int, way := Vector3.ZERO, quiet := false) -> void:
	if i < 0 or i >= meters.size() or meters[i].broken:
		return
	var m := meters[i]
	m.broken = true
	_show_panel(m.panel)
	_repower(m)
	if quiet:
		return
	var n := m.panel.normal
	_shards(m.pos, (n - (way if way else n)) * 1.2, 1.2, 8)
	_arc(m.pos, n, 1.2, 1.6, 1.0)
	_play("spark", m.pos)
	_play("hit_glass", m.pos, 0.6)


## What a blast breaks: the lamps and meters within `reach` in its sight, and the lamps of the rooms that its hole reaches:
## {lamps: [number], meters: [number]}.
func blast_hits(at: Vector3, reach: float, hole: float, most := 16, most_meters := 8) -> Dictionary:
	var out := {"lamps": [], "meters": []}
	for l in lamps:
		if out.lamps.size() >= most:
			break
		if not l.broken and not l.gone and l.pos.distance_to(at) <= reach and (_in_room(l, at, hole) or _in_sight(at, l.pos, 0.25)):
			out.lamps.append(l.i)
	for m in meters:
		if out.meters.size() >= most_meters:
			break
		if not m.broken and not m.panel.gone and m.pos.distance_to(at) <= reach and _in_sight(at, m.pos, 0.15):
			out.meters.append(m.i)
	return out


## A blast breaks the lamps and the meters; the numbers of the lamps.
func break_lamps(at: Vector3, radius: float, hole := 0.0) -> Array:
	var hits := blast_hits(at, radius, hole)
	for i: int in hits.lamps:
		break_lamp(i, (lamps[i].pos - at).normalized())
	for i: int in hits.meters:
		break_meter(i)
	return hits.lamps


## A bullet flies from `from` to `to`: it breaks what is on its way; the numbers for `land` of the server.
func shot(from: Vector3, to: Vector3) -> Dictionary:
	var way := (to - from).normalized()
	var out := {"l": ray_lamps(from, to).map(func(x: Dictionary) -> int: return x.i), "m": ray_meters(from, to).map(func(x: Dictionary) -> int: return x.i)}
	break_list(out, way)
	return out


## An own rocket or grenade: the same for `boom`.
func blast(at: Vector3, radius: float, hole := 0.0) -> Dictionary:
	var hits := blast_hits(at, radius, hole)
	var out := {"l": hits.lamps, "m": hits.meters}
	break_list(out)
	return out


## The lamps and meters {l, m} of an event of the server.
func break_list(list: Dictionary, way := Vector3.DOWN) -> void:
	for i: float in list.get("l", []):
		break_lamp(int(i), way)
	for i: float in list.get("m", []):
		break_meter(int(i), way)


func _in_sight(from: Vector3, to: Vector3, slack: float) -> bool:
	var d := from.distance_to(to)
	if d < slack:
		return true
	var hit := _world.ray(from, to, Site.LAYER_WORLD)
	return hit.is_empty() or from.distance_to(hit.position) >= d - slack


func _in_room(l: Lamp, at: Vector3, hole: float) -> bool:
	if l.out:
		return false
	hole = maxf(0.0, hole)
	if l.kv:
		for z: Dictionary in l.kv:
			var dx: float = at.x - z.ox
			var dz: float = at.z - z.oz
			var qx: float = dx * z.c + dz * z.s + z.x0
			var qy: float = dz * z.c - dx * z.s + z.y0
			if at.y > z.lo - hole and at.y < z.hi + hole and qx > z.r[0] - hole and qx < z.r[2] + hole and qy > z.r[1] - hole and qy < z.r[3] + hole:
				return true
		return false
	if l.reach:
		var p := _houses[l.h].affine_inverse() * at
		if p.y < l.reach.lo - hole or p.y > l.reach.hi + hole:
			return false
		for r: Array in l.reach.rooms:
			if p.x > r[0] - hole and p.x < r[1] + hole and p.z > r[2] - hole and p.z < r[3] + hole:
				return true
		return false
	for g: Dictionary in _doc.boxes:      # the garages: turned rectangles
		if int(g.lamp) != l.i:
			continue
		var a := Vector2(g.q[0][0], g.q[0][1])
		var u := Vector2(g.q[1][0], g.q[1][1]) - a
		var w := Vector2(g.q[3][0], g.q[3][1]) - a
		var p := Vector2(at.x, at.z) - a
		var out := func(v: Vector2) -> float: return maxf(0.0, maxf(-p.dot(v.normalized()), p.dot(v.normalized()) - v.length()))
		return at.y > g.y[0] - hole and at.y < maxf(g.y[1], g.y[2]) + hole and Vector2(out.call(u), out.call(w)).length() <= hole
	return false


# ---------------------------------------------------------------- the player
## The switch, meter, panel or curtain in front of the eye: {} or {parts, use: Callable, dist, kind}.
func usable(from: Vector3, to: Vector3) -> Dictionary:
	if _doc.is_empty():
		return {}
	var way := (to - from).normalized()
	var hit := _world.ray(from, to, Site.LAYER_WORLD)
	var wall := INF if hit.is_empty() else from.distance_to(hit.position)
	var reach := minf(REACH, wall + 0.1)
	var s := _aim_switch(from, way, reach)
	if not s.is_empty():
		return s
	s = _aim_panel(from, way, reach)
	var c: Dictionary = curtains.aim(from, way, minf(minf(from.distance_to(to), wall + 0.05), s.get("dist", INF))) if curtains else {}
	return s if c.is_empty() else c


func _aim_switch(from: Vector3, way: Vector3, reach: float) -> Dictionary:
	var best: Switch = null
	var dist := reach
	for s in switches:
		var to := s.pos - from
		var t := to.dot(way)
		if t < 0.0 or t > reach + 0.1 or s.gone:
			continue
		var gap := to.length_squared() - t * t
		if gap > 0.0081 or s.normal.dot(way) > -0.2:      # a ball of 9 cm, seen from the front
			continue
		var d := t - sqrt(0.0081 - gap)
		if d < dist:
			dist = d
			best = s
	if best == null:
		return {}
	var on := units[best.i].on
	return {"kind": "sw", "i": best.i, "dist": dist, "on": on, "parts": [{"icon": "lamp", "cls": "ban" if on else ""}], "text": text("light.off" if on else "light.on"), "use": use_switch.bind(best.i)}


## A meter can be reached only when its panel is open.
func _aim_panel(from: Vector3, way: Vector3, reach: float) -> Dictionary:
	var best: StairPanel = null
	var meter := -1
	var dist := reach
	for p in panels:
		if p.gone or p.pos.distance_squared_to(from) > (reach + 0.6) * (reach + 0.6):
			continue
		var o := p.inverse * from
		var d := p.inverse.basis * way
		if d.z < -0.1:
			var t := (METER_Z - o.z) / d.z
			var hit := -1
			if p.open:
				for n in 4:
					if Vector2(o.x + d.x * t, o.y + d.y * t).distance_to(METERS[n]) < METER_R:
						hit = n
			if hit < 0:
				t = (LEAF.z - o.z) / d.z
				if absf(o.x + d.x * t) > 0.37 or absf(o.y + d.y * t) > 0.46:
					t = INF
			if t >= 0.0 and t < dist:
				dist = t
				best = p
				meter = -1 if hit < 0 else p.i * 4 + hit
		if p.angle != 0.0:                 # both faces of the open leaves
			var turn := Basis(Vector3.UP, -p.angle)
			var q := turn * (o - Vector3(-0.37, 0, LEAF.z - 0.0015))
			var e := turn * d
			if absf(e.z) > 1e-4:
				var t := -q.z / e.z
				var x := q.x + e.x * t
				if t >= 0.0 and t < dist and x > 0.0 and x < LEAF.x and absf(o.y + d.y * t) < LEAF.y:
					dist = t
					best = p
					meter = -1
	if best == null:
		return {}
	if meter < 0:
		return {"kind": "panel", "i": best.i, "dist": dist, "on": best.open, "parts": [{"icon": "panel"}], "text": text("panel.close" if best.open else "panel.open"), "use": use_panel.bind(best.i)}
	var m := meters[meter]
	var where := {"where": text("meter.apt", {"n": m.apt}) if m.apt else text("meter.landing")}
	var sign_ := {"icon": "panel", "cls": "bad ban"} if m.broken else {"icon": "lamp", "cls": "" if m.off else "ban"}
	return {"kind": "meter", "i": meter, "dist": dist, "on": not m.off, "parts": [sign_] + ([str(int(m.apt))] if m.apt else []), "text": text("meter.broken" if m.broken else "meter.on" if m.off else "meter.off", where),
		"dead": m.broken, "use": use_meter.bind(meter)}


## A text of the HUD in the language of the player; without the menu its key.
func text(key: String, params := {}) -> String:
	var menu := _world.module(&"menu")
	return menu.text(key, params) if menu else key


func use_switch(i: int) -> void:
	if i < 0 or i >= switches.size():
		return
	set_override(i, not units[i].on, _hour)
	_play("switch", switches[i].pos)
	_tell("sw", i, int(units[i].on))


func use_panel(i: int) -> void:
	set_panel(i, not panels[i].open)
	_tell("panel", i, int(panels[i].open))


func use_meter(i: int) -> void:
	if meters[i].broken:
		return
	set_meter(i, not meters[i].off, true)
	_tell("meter", i, int(meters[i].off))


func _tell(table: String, i: int, v: int) -> void:
	var net := _world.module(&"net")
	if net and net.mode == "play":
		net.send({"t": "set", "k": table, "i": i, "v": v})


func _play(sound: String, at: Vector3, volume := 1.0) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(sound, at, volume)


## A switch was used at the game hour `at` of the server.
func set_override(i: int, on: bool, at: float) -> void:
	if i < 0 or i >= switches.size():
		return
	var u := units[i]
	u.over = true
	u.over_on = on
	u.over_at = at
	_set_unit(u, wanted(u, _hour), false)
	_next[u.h] = minf(_next[u.h], u.next)


func set_panel(i: int, open: bool) -> void:
	if i < 0 or i >= panels.size() or panels[i].open == open:
		return
	panels[i].open = open
	_swinging[panels[i]] = true
	_play("door_open" if open else "door_close", panels[i].pos, 0.35)


func set_meter(i: int, off: bool, own := false) -> void:
	if i < 0 or i >= meters.size() or meters[i].off == off:
		return
	var m := meters[i]
	m.off = off
	_repower(m)
	var camera := get_viewport().get_camera_3d()
	if own or (camera and camera.global_position.distance_squared_to(m.pos) < 100.0):
		_play("switch", m.pos)


func _repower(m: Meter) -> void:
	for l in m.lamps:
		_relight(l)


# ---------------------------------------------------------------- the server
func _on_welcome(w: Dictionary) -> void:
	var tables: Dictionary = w.get("tables", {})
	if _env:
		if w.has("env"):
			_env.set_env(w.env, true)
		_hour = _env.abs
	for u in units:
		u.over = false
	for r: Array in tables.get("sw", []):
		if int(r[0]) < switches.size():
			var u := units[int(r[0])]
			u.over = true
			u.over_on = int(r[1]) != 0
			u.over_at = r[2]
	var broken := {}
	for i: float in w.get("lamps", []):
		broken[int(i)] = true
	var open := {}
	for r: Array in tables.get("panel", []):
		open[int(r[0])] = true
	var off := {}
	for r: Array in tables.get("meter", []):
		off[int(r[0])] = true
	var dead := {}
	for i: float in w.get("meters", []):
		dead[int(i)] = true
	for l in lamps:
		l.broken = broken.has(l.i)
	for m in meters:
		m.off = off.has(m.i)
		m.broken = dead.has(m.i)
	for p in panels:
		p.open = open.has(p.i)
		p.angle = PANEL_OPEN if p.open else 0.0
		_show_panel(p)
		_turn_leaf(p)
	_swinging.clear()
	for h in _houses.size():
		_schedule(h, true, true)
	for l in lamps:
		_relight(l, true)
	if curtains:
		curtains.set_server(tables.get("curtain", []))


func _on_event(ev: Dictionary) -> void:
	match ev.get("t", ""):
		"set":
			var i := int(ev.i)
			match ev.k:
				"sw": set_override(i, int(ev.v) != 0, ev.get("at", _hour))
				"panel": set_panel(i, int(ev.v) != 0)
				"meter": set_meter(i, int(ev.v) != 0)
				"curtain": curtains.put(i, int(ev.v))
		"env":
			if _env:
				var was := [_env.goal, _env.weather]
				_env.set_env(ev, false, ev.get("by") != null)
				if ev.get("by") != null:
					_tell_choice(int(ev.by), was[0], was[1])
		"relamp":
			mend(ev.get("i", []), ev.get("m", []))
		"rebuild":
			rebuild(int(ev.get("h", 0)))


## The line of the feed: a player chose the hour or the weather.
func _tell_choice(by: int, hour: float, weather: String) -> void:
	var hud := _world.module(&"hud")
	var players := _world.module(&"players")
	if hud == null or players == null:
		return
	var parts: Array = []
	if absf(_env.goal - hour) > 0.05:
		var at := fposmod(_env.goal, 24.0)
		parts.append_array([&"timer", "%02d:%02d" % [int(at), int(at * 60.0) % 60]])
	if _env.weather != weather:
		parts.append(StringName(Glyphs.WEATHER[_env.weather]))
	if parts:
		hud.feed([players.name_of(by)] + parts)


func mend(list: Array, list_meters: Array = []) -> void:
	for i: float in list:
		lamps[int(i)].broken = false
		_relight(lamps[int(i)])
	for i: float in list_meters:
		meters[int(i)].broken = false
		_show_panel(meters[int(i)].panel)
		_repower(meters[int(i)])


## House `h` is new: all whole, all panels closed, no used switch, the curtains of a new day.
func rebuild(h: int) -> void:
	for m in meters:
		if m.panel.h == h:
			m.off = false
			m.broken = false
	for p in panels:
		if p.h == h:
			p.open = false
			p.angle = 0.0
			p.gone = false
			_swinging.erase(p)
			_show_panel(p)
			_turn_leaf(p)
	for s in switches:
		if s.h == h:
			s.gone = false
	for u: Unit in _units_of[h]:
		u.over = false
	_schedule(h, true, true)
	for u: Unit in _units_of[h]:
		for i in u.lamps:
			lamps[i].broken = false
			lamps[i].gone = false
			_relight(lamps[i], true)
		if u.sw >= 0:
			_show_switch(switches[u.sw])
	if curtains:
		curtains.rebuild(h)


# ---------------------------------------------------------------- each frame
func _process(delta: float) -> void:
	if curtains == null:
		return
	if _env:
		_hour = _env.abs
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else Vector3.ZERO
	_slow -= delta
	if _slow <= 0.0 and Pace.turn():
		_slow = 0.5
		for h in _houses.size():
			_schedule(h)
		_near = []
		for list: Array in [lamps, switches, panels]:
			_near.append_array(list.filter(func(o: Object) -> bool: return o.pos.distance_squared_to(eye) < 900.0))
	_look_for_holes()
	_animate(delta)
	if _dip:
		_dip.left -= delta
		if _dip.left <= 0.0:
			_dip = {}
			_show_dip()
	for p: StairPanel in _swinging.keys():
		var target := PANEL_OPEN if p.open else 0.0
		p.angle = move_toward(p.angle, target, PANEL_SPEED * delta)
		_show_panel(p)
		_turn_leaf(p)
		if p.angle == target:
			_swinging.erase(p)
	_fast -= delta
	if _fast <= 0.0 and Pace.turn():
		_fast = 0.25
		_assign(eye)
		var waits := Shaders.waiting() > 0
		if _programs_waited and not waits:
			Shaders.renew_shadows(get_tree())
		_programs_waited = waits
	_look_for_light(camera)
	_move_slots(delta)
	var glow := _short_lights(delta, eye)
	_send()
	if _env:
		# smoke and dust are lit by the lamps of the room of the camera and by a flash near it
		var near := 0.0
		for i in lamp_at(eye):
			near += lamps[i].level
		var v := minf(1.0, lerpf(1.0, 0.1, _env.night) + 0.6 * minf(1.0, near) + minf(0.5, 0.05 * glow))
		_env.light = Color(v, v, v)
	_halo_wait -= delta
	if _halo_wait <= 0.0:
		_halo_wait = 0.25
		_place_halos(eye)
	_shine_beacon(delta, eye)


## A fixture in a hole of a wall is gone: some of the near ones in each frame.
func _look_for_holes() -> void:
	var destruction := _world.module(&"destruction")
	if destruction == null or _near.is_empty():
		return
	for k in mini(24, _near.size()):
		_hole_at = (_hole_at + 1) % _near.size()
		_look_for_hole(_near[_hole_at], destruction)


func _look_for_hole(o: Object, destruction: Node) -> void:
	if o is Lamp and o.out:
		return
	var gone: bool = destruction.sdf(o.at if o is Lamp else o.pos) < 0.15       # its edge hangs in the hole
	if gone == o.gone:
		return
	o.gone = gone
	if o is Lamp:
		_relight(o)
	elif o is Switch:
		_show_switch(o)
	else:
		_show_panel(o)
		_turn_leaf(o)


# ---------------------------------------------------------------- halos and the red light of the water tower
func _build_halos() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_halos = MultiMesh.new()
	_halos.transform_format = MultiMesh.TRANSFORM_3D
	_halos.use_colors = true
	_halos.mesh = quad
	_halos.instance_count = HALO_MAX
	_halos.visible_instance_count = 0
	_halos.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _halos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.layers = 1 << 18
	var m := ShaderMaterial.new()
	m.shader = load("res://lamps/halo.gdshader")
	m.render_priority = 4
	node.material_override = m
	add_child(node)


## A halo comes up with the way to it, not at once.
static func _halo_part(away: float, far: float) -> float:
	return 1.0 - smoothstep(far * 2.0 / 3.0, far, away)


func _place_halos(eye: Vector3) -> void:
	_halos.visible_instance_count = 0
	if _env == null:
		return
	var k: float = minf(1.0, clampf((_env.fog - 0.004) / 0.012, 0.0, 1.0) + 0.6 * _env.rain) * _env.night
	if k < 0.02:
		return
	var list: Array = []
	for l in lamps:
		if not l.lit or l.level <= 0.0:
			continue
		var seen := _halo_part(l.pos.distance_to(eye), STREET_HALO_FAR if l.kind == "street" else HALO_FAR)
		if seen > 0.0:
			list.append([l.pos, HALO_R.get(l.kind, 0.8), l.color * (seen * l.level * float(l.def.glow))])
	for d: Dictionary in _road:
		var seen := _halo_part(d.pos.distance_to(eye), STREET_HALO_FAR)
		if d.level > 0.0 and seen > 0.0:
			var c := (d.color as Color).srgb_to_linear()
			list.append([d.pos, HALO_R.street, Vector3(c.r, c.g, c.b) * (4.0 * d.level * seen)])
	for i in mini(HALO_MAX, list.size()):
		var r: float = list[i][1] * (0.7 + 0.6 * k)
		var c: Vector3 = list[i][2] * (0.03 * k)
		_halos.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * r), list[i][0]))
		_halos.set_instance_color(i, Color(c.x, c.y, c.z, 1))
	# the light of a street lamp stands in wet air as a cone
	var n := mini(HALO_MAX, list.size())
	for row: Array in list:
		if n >= HALO_MAX:
			break
		if row[1] == HALO_R.street:
			var c: Vector3 = row[2] * (CONE_LIGHT * k)
			_halos.set_instance_transform(n, Transform3D(Basis.from_scale(CONE), row[0]))
			_halos.set_instance_color(n, Color(c.x, c.y, c.z, 0.75))
			n += 1
	_halos.visible_instance_count = n


func _build_beacon() -> void:
	if _world.meta.is_empty():
		return
	var b: Array = _world.meta.wt.beacon
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var colors := PackedColorArray()
	colors.resize(4)
	colors.fill(Color(1.0, 0.08, 0.04, 0.0))
	var a := quad.get_mesh_arrays()
	a[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_beacon = MeshInstance3D.new()
	_beacon.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = load("res://lamps/halo.gdshader")
	m.render_priority = 3
	_beacon.material_override = m
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon.layers = 1 << 18
	_beacon.position = Player.frame(_world.meta.wt) * Vector3(b[0], b[1], b[2])
	add_child(_beacon)
	if _world.site and _env:
		for g: ShaderMaterial in _env.site_materials():
			if g.resource_name == "k16_wt_beacon":
				_beacon_glass.append(g)


## On from dusk to dawn; it needs a second to come on.
func _shine_beacon(delta: float, eye: Vector3) -> void:
	if _beacon == null or _env == null:
		return
	var destruction := _world.module(&"destruction")
	var want := clampf((0.55 - (1.0 - _env.night)) / 0.35, 0.0, 1.0)
	if want > 0.0 and destruction and destruction.in_hole(_beacon.position):
		want = 0.0
	var level := want if want < _beacon_level else minf(want, _beacon_level + delta)
	if level != _beacon_level:
		_beacon_level = level
		for m in _beacon_glass:
			m.set_shader_parameter("glow", Vector3(1.0, 0.08, 0.04) * 2.5 * level)
	_beacon.visible = level > 0.01
	if _beacon.visible:
		_beacon.scale = Vector3.ONE * clampf(_beacon.position.distance_to(eye) * 0.02, 0.4, 8.0)
		(_beacon.material_override as ShaderMaterial).set_shader_parameter("level", _beacon_level)
