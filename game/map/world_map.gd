class_name WorldMap
extends Control
## The world map over the whole window and the ground of the minimap. web/src/map/ground.js draws the ground as tiles: in
## the page on a canvas of a worker (mapWorker.js), without a page as triangles for MapGround. This keeps the tiles, moves
## the view and draws what has a constant size on the screen: names, icons, the way point, the
## player, the crowds. All numbers are px of the page (the node has the scale of the canvas). Layer 1 = the terrain,
## layer 2 = the crowds. The axes are those of the minimap: game +x to the right, +z down.

const TILE := 512
const LEAST_LEVEL := -2                                    ## 2^level px of a tile for a metre
const MOST_LEVEL := 4
const EXTENT: Array[float] = [-4456, -2480, 3224, 3368]    ## game metres: the ground picture with the fog round it
const KEEP := 90                                           ## tiles in the memory (1 MB each), with the map closed
const KEEP_CLOSED := 32
const ASKED := 4
const FADE := 160.0                                        ## ms: a new tile comes in
const NEAREST := 6.0                                       ## px for a metre: the nearest view, the first view
const OPEN := 1.15
const CLICK := 6.0                                         ## px: a shorter drag is a click; the cursor is at an icon
const NEAR := 20.0
const ASIDE := 29.0                                        ## px from the sign of a sector to an icon beside it
const RING := 34.0                                         ## px: the ring round the goal of the first evening
const FIT := 0.34                                          ## … which lies so far from the player at most, in heights of the window
const ARRIVED := 9.0                                       ## m: the way point is reached
const CROWD_MIN := 3                                       ## a crowd: this many players within CROWD_R m of one of them
const CROWD_R := 60.0
const FENCE: Array[float] = [-3878, -1906, 2640, 2784]
const DARK := Color("101a13")
const RED := Color("e0452b")
const BACK := Color("0d130f")
const NORTH := deg_to_rad(-162.4)                          ## the game +x has the bearing 162.4°
## kind of an icon -> [pictogram, its colour, the colour of its plate, key of its name]
const KINDS: Dictionary[String, Array] = {
	"shop": ["shop", Color("fff6dc"), Color("2b6b45"), "map.dealer"],
	"btr": ["btr", Color("fff6dc"), Color("9a3322"), "map.btr"],
	"car": ["car", Color("f1ecdd"), Color("33403a"), "map.car"],
	"sos": ["radio", Color("fff6dc"), Color("d02a18"), "map.sos"],
	"goal": ["check", Color("1a2119"), Color("e8b84a"), "map.goal"],
	"turret": ["tur_mg", Color("1a2119"), Color("c9d08a"), "map.turret"],
	"turret_other": ["tur_mg", Color("d8d8d0"), Color("5a5f5a"), "map.turret.other"],
	"fog": ["skull", Color("e6ecec"), Color("4a5357"), "map.fog"],
	"cut": ["roadblock", Color("1a2119"), Color("f1ecdd"), "map.cut"],
	"march": ["march", Color("1a2119"), Color("e8913a"), "map.march"],
	"rounds": ["bullet1", Color("1a2119"), Color("f0c24a"), "map.rounds"],
	"convoy": ["roadblock", Color("1a2119"), Color("f0c24a"), "map.convoy"],
	"supply": ["car", Color("1a2119"), Color("f0c24a"), "map.supply"],
	"mine": ["claymore", Color("1a2119"), Color("c9d08a"), "map.mine"],
	"tag": ["tag", Color("1a2119"), Color("f0c24a"), "map.tag"],
	"strike": ["strike", Color("fff6dc"), Color("d02a18"), "map.strike"],
}
const CROWNS: Dictionary[String, float] = {"spruce": 2.4, "pine": 2.8, "lilac": 1.6, "briar": 0.9, "wormwood": 0.0, "pinelet": 0.8, "buckthorn": 1.8, "sallow": 2.2, "rowan": 2.2, "cherry": 2.2}

class House:
	var label: Callable
	var small := false
	var height := 9.0
	var rings: Array = []
	var x := 0.0
	var z := 0.0

class Tile:
	var texture: Texture2D
	var at := 0
	var sheet: SubViewport          ## without a page: the viewport of the texture, it goes with the tile

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and is_instance_valid(sheet):
			sheet.queue_free()

signal layer_changed
signal named                                  ## the names of the ground are there
signal clicked(px: Vector2, at: Vector2)      ## of the page, of the game: each click that is no drag
signal over(on: CanvasItem)                   ## over the icons, under the cursor

var layer := 1:
	set(value):
		layer = 2 if value == 2 else 1
		layer_changed.emit()
var used := false                   ## `clicked` was for somebody else
var picks := false                  ## a click chooses a place for somebody else: the way point stays
var way := {}                       ## {x, z, name}: the way point; {} = none
var goal := {}                      ## {kind, x, z}: a ring lies round this icon on layer 1; {} = none
var houses: Array[House] = []
var shops: Array = []
var failed := false
var ready_to_draw := false          ## the worker has the data
var me := Vector3.ZERO              ## x, z of the own player and his yaw in y
var players := PackedVector2Array()
var marks: Array = []               ## {kind, x, z}, with `name` when it has one of its own
var scale_now := 1.0                ## px for a metre
var hover := {}
var crowd := PackedVector2Array()
var front := FrontView.new()        ## the war for the sectors, on layer 1

var _data := {}
var _ground: MapGround              ## draws the tiles where no page does it
var _tiles: Dictionary[Vector3i, Tile] = {}
var _drawn: Dictionary[CanvasItem, Dictionary] = {}      ## what each map shows now, key -> Tile: a canvas draws a freed texture white
var _asked: Dictionary[Vector3i, bool] = {}
var _ratio := 1.0
var _view := Vector2.ZERO           ## the game point (x, z) in the middle
var _want := OPEN
var _hold: Array[Vector2] = []      ## a zoom holds the point [game] at [px from the middle]
var _fly := false
var _follow := true
var _cursor := Vector2.ZERO
var _cursor_shown := false
var _down := -1.0                   ## the way of the drag; −1 = the button is up
var _dragged := false
var _speed := Vector2.ZERO
var _last_ms := 0
var _icons: Array[Dictionary] = []
var _heat := ColorRect.new()
var _top := Control.new()           ## what lies over the heat: names and icons
var _ahead := Control.new()         ## the way, the player, the cursor


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents = true
	front.set_anchors_preset(PRESET_FULL_RECT)
	add_child(front)
	var m := ShaderMaterial.new()
	m.shader = load("res://map/heat.gdshader")
	_heat.material = m
	_heat.mouse_filter = MOUSE_FILTER_IGNORE
	_heat.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_heat)
	for n: Control in [_top, _ahead]:
		n.mouse_filter = MOUSE_FILTER_IGNORE
		n.set_anchors_preset(PRESET_FULL_RECT)
		n.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_top.draw.connect(_draw_top)
	_ahead.draw.connect(_draw_ahead)
	add_child(_top)
	add_child(front.titles)
	add_child(_ahead)
	add_child(front.card)


## The detailed houses with their names, and the worker with its data.
func setup(places: Places) -> void:
	var question := take(places)
	var answer: PackedByteArray
	if OS.has_feature("web"):
		answer = await Files.ask("mapWorker.js", question)
	else:
		_ground = MapGround.new()
		add_child(_ground)
		answer = await _ground.names(question)
	failed = answer.is_empty()
	if not failed:
		_data = JSON.parse_string(answer.get_string_from_utf8())
		ready_to_draw = true
		named.emit()
		# behind the loading page: who opens the map in his first seconds has no black squares
		_take_ratio()
		var tiles := _whole()
		tiles.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return Vector2(a.y + 0.5, a.z + 0.5).length_squared() < Vector2(b.y + 0.5, b.z + 0.5).length_squared())
		for key in tiles:
			await _ask(key)


## Takes the detailed houses of `places`; the question `init` for the worker.
func take(places: Places) -> Dictionary:
	var meta := places.meta
	var tower: Array = range(12).map(func(i: int) -> Array: return [places.tower.x + 7.0 * cos(i * PI / 6.0), places.tower.z + 7.0 * sin(i * PI / 6.0)])
	var name := func(s: String) -> Callable: return func() -> String: return s
	_add_house(name.call("16"), 15.0, [Places.corners(Places.BOX16)])
	_add_house(name.call("18"), 9.0, meta.k18.boxes.map(Places.corners))
	_add_house(name.call("20"), 15.0, [Places.corners(Places.BOX16).map(func(p: Array) -> Array: return places.k20.world(p[0], p[1]))])
	_add_house(name.call("14"), 9.0, meta.k14.boxes.map(Places.corners))
	_add_house(name.call("22"), 9.0, meta.k22.boxes.map(Places.corners))
	_add_house(func() -> String: return I18n.text("place.garages"), 3.0, meta.gar.rows, true)
	_add_house(func() -> String: return I18n.text("map.tower"), 28.0, [tower], true)
	for part in places.parts:
		if part.data.rects:
			_add_house(func() -> String: return Places.label_of(part.data.id), 9.0, part.data.rects.map(func(r: Array) -> Array:
				return Places.corners(r).map(func(p: Array) -> Array: return part.frame.world(p[0], p[1]))))
	var trees: Array = []
	for row: Array in meta.trees.list:
		var r: float = CROWNS.get(meta.trees.kinds[int(row[0])], 3.6) * row[5]
		if r >= 0.7:
			trees.append_array([row[1], row[3], r])
	var boxes: Array = []
	for h in houses:
		for ring: Array in h.rings:
			boxes.append({"p": ring.reduce(func(a: Array, p: Array) -> Array: return a + [p[0], p[1]], []), "height": h.height})
	return {"op": "init", "dir": "models", "houses": boxes, "pond": meta.pond.poly, "park": meta.park.poly, "trees": trees}


func _add_house(label: Callable, height: float, rings: Array, small := false) -> void:
	var h := House.new()
	h.label = label
	h.height = height
	h.rings = rings
	h.small = small
	var b := [INF, INF, -INF, -INF]
	for ring: Array in rings:
		for p: Array in ring:
			b = [minf(b[0], p[0]), minf(b[1], p[1]), maxf(b[2], p[0]), maxf(b[3], p[1])]
	h.x = (b[0] + b[2]) / 2.0
	h.z = (b[1] + b[3]) / 2.0
	houses.append(h)


# ---------------------------------------------------------------- the crowds

## The points that belong to a crowd: at least CROWD_MIN points (itself too) are within CROWD_R of it or of a neighbour of it.
static func crowd_points(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cores := PackedVector2Array()
	for p in points:
		var n := 0
		for q in points:
			n += int(p.distance_to(q) <= CROWD_R)
		if n >= CROWD_MIN:
			cores.append(p)
	for p in points:
		for c in cores:
			if p.distance_to(c) <= CROWD_R:
				out.append(p)
				break
	return out


static func metres(d: float) -> String:
	return I18n.text("map.m", {"n": roundi(d if d < 100.0 else roundf(d / 5.0) * 5.0)}) if d < 995.0 else I18n.text("map.km", {"n": I18n.number(d / 1000.0, 1)})


# ---------------------------------------------------------------- the tiles

func _ask(key: Vector3i) -> void:
	if failed or not ready_to_draw or _asked.size() >= ASKED or _asked.has(key) or _tiles.has(key) or (_ground and not _ground.paints()):
		return
	_asked[key] = true
	var ratio := _ratio
	var question := {"op": "tile", "L": key.x, "i": key.y, "k": key.z, "n": TILE, "ratio": ratio}
	var tile := Tile.new()
	if _ground:
		tile.sheet = await _ground.tile(question)
		if tile.sheet:
			tile.texture = tile.sheet.get_texture()
	else:
		var pixels := await Files.ask("mapWorker.js", question)
		if not pixels.is_empty():
			tile.texture = ImageTexture.create_from_image(Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGBA8, pixels))
	if ratio != _ratio:
		return      # made for another pixel ratio
	_asked.erase(key)
	if tile.texture == null:
		failed = _ground == null or _ground.failed      # a process that started again draws the tile at the next question
		return
	tile.at = Time.get_ticks_msec()
	_tiles[key] = tile


func trim(keep: int) -> void:
	for key: Vector3i in _tiles.keys():
		if _tiles.size() <= keep:
			return
		# the whole territory stays: something to show at each place
		if key.x > LEAST_LEVEL and not _drawn.values().any(func(shown: Dictionary) -> bool: return shown.has(key)):
			_tiles.erase(key)


## The tiles of the smallest level: the whole territory.
static func _whole() -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var side := TILE / 2.0 ** LEAST_LEVEL
	for k in range(floori(EXTENT[1] / side), floori(EXTENT[3] / side) + 1):
		for i in range(floori(EXTENT[0] / side), floori(EXTENT[2] / side) + 1):
			out.append(Vector3i(LEAST_LEVEL, i, k))
	return out


## Tiles that were drawn for another pixel ratio are of no use.
func _take_ratio() -> void:
	var ratio := snappedf(maxf(1.0, _over()), 0.01)
	if _ratio != ratio:
		_ratio = ratio
		_asked.clear()
		_tiles.clear()


## The ground in a window of `area` px on `on`, `s` px for a metre, `middle` = the game point in its middle; `fine` = pixels of the screen for a px.
## Both maps have the same tiles, so they need the same pixel ratio: else the world map would open on an empty ground.
func draw_ground(on: CanvasItem, area: Vector2, middle: Vector2, s: float, fine: float) -> void:
	_take_ratio()
	var level := clampi(ceili(log(s * fine) / log(2.0) - 0.2), LEAST_LEVEL, MOST_LEVEL)
	var side := TILE / 2.0 ** level
	var from := (middle - area / 2.0 / s).max(Vector2(EXTENT[0], EXTENT[1]))
	var to := (middle + area / 2.0 / s).min(Vector2(EXTENT[2], EXTENT[3]))
	var now := Time.get_ticks_msec()
	var missing: Array[Array] = []
	var shown: Dictionary[Vector3i, Tile] = {}
	_drawn[on] = shown
	for k in range(floori(from.y / side), floori((to.y - 0.01) / side) + 1):
		for i in range(floori(from.x / side), floori((to.x - 0.01) / side) + 1):
			var key := Vector3i(level, i, k)
			var a := ((Vector2(i, k) * side - middle) * s + area / 2.0).round()
			var b := ((Vector2(i + 1, k + 1) * side - middle) * s + area / 2.0).round()
			var box := Rect2(a, b - a)
			var tile: Tile = _tiles.get(key)
			var part := minf(1.0, (now - tile.at) / FADE) if tile else 0.0
			if part < 1.0:      # a larger tile stands in
				for up in range(1, level - LEAST_LEVEL + 1):
					var above := Vector3i(level - up, i >> up, k >> up)
					var large: Tile = _tiles.get(above)
					if large:
						shown[above] = large
						var n := TILE / 2.0 ** up
						on.draw_texture_rect_region(large.texture, box, Rect2((i - ((i >> up) << up)) * n, (k - ((k >> up) << up)) * n, n, n))
						break
			if tile == null:
				missing.append([((Vector2(i, k) + Vector2(0.5, 0.5)) * side).distance_to(middle), key])
				continue
			_tiles.erase(key)      # the longest unused stands first
			_tiles[key] = tile
			shown[key] = tile
			on.draw_texture_rect(tile.texture, box, false, Color(1, 1, 1, part))
	# the tiles of the whole territory come first: they stand in for all others
	for key in _whole():
		_ask(key)
	missing.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
	for m in missing:
		_ask(m[1])


# ---------------------------------------------------------------- icons and texts

func _over() -> float:
	return get_viewport().get_screen_transform().get_scale().x * scale.x if is_inside_tree() else 1.0


## A name with a dark edge, readable on each ground; (x, y) = its middle.
func text(on: CanvasItem, s: String, at: Vector2, px: float, color := Glyphs.CREAM, bold := false, space := 0.0, angle := 0.0, halo := 3.0, edge := Color(10 / 255.0, 16 / 255.0, 12 / 255.0, 0.72)) -> void:
	var font := _spaced(bold, space)
	var size_px := roundi(px)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	on.draw_set_transform(at, angle)
	var from := Vector2(-w / 2.0, (font.get_ascent(size_px) - font.get_descent(size_px)) / 2.0)
	if halo > 0.0:
		on.draw_string_outline(font, from, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, roundi(halo), Color(edge, edge.a * color.a), TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, _over())
	on.draw_string(font, from, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color, TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, _over())
	on.draw_set_transform(Vector2.ZERO)


## A bold text that stays the same for many pictures: its letters are set only when it changes.
class Caption:
	extends RefCounted
	var text := ""
	var at := Vector2.ZERO          ## its middle
	var wide := 0.0
	var _line := TextLine.new()
	var _corner := Vector2.ZERO     ## of the line from its middle

	## True = it is another text now.
	func write(to: String, px: int) -> bool:
		if to == text:
			return false
		text = to
		var font := WorldMap._spaced(true, 0.0)
		_line.clear()
		_line.add_string(to, font, px)
		wide = WorldMap._width(to, px, true)
		_corner = Vector2(-wide / 2.0, (font.get_ascent(px) - font.get_descent(px)) / 2.0 - _line.get_line_ascent())
		return true


## Texts of one size and colour: first all edges, then all letters. Each of the two lies in one picture, so many texts are few draw calls.
func captions(on: CanvasItem, list: Array[Caption], color: Color, halo: int, edge: Color) -> void:
	var item := on.get_canvas_item()
	var over := _over()
	for c in list:
		c._line.draw_outline(item, c.at + c._corner, halo, edge, over)
	for c in list:
		c._line.draw(item, c.at + c._corner, color, over)


static var _fonts: Dictionary[Vector2i, FontVariation] = {}


static func _spaced(bold: bool, space: float) -> Font:
	var key := Vector2i(800 if bold else 600, roundi(space))
	if not _fonts.has(key):
		var f: FontVariation = Glyphs.font(key.x).duplicate()
		f.spacing_glyph = key.y
		f.spacing_space = 2
		_fonts[key] = f
	return _fonts[key]


static func _width(s: String, px: float, bold: bool, space := 0.0) -> float:
	return _spaced(bold, space).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px)).x


## A shop or a vehicle: a round plate with a rim.
## `more` = the mark: `icon` = a pictogram of its own, `sign` = `empty` (a dot) or `wreck` (a cross).
static func blip(on: CanvasItem, kind: String, at: Vector2, r: float, hot := false, more := {}) -> void:
	var k: Array = KINDS[kind]
	if hot:
		r *= 1.2
	Glyphs.stamp(on, "plate.round.back", at + Vector2(0, 0.08 * r), 2.36 * r, 0.0, Color.WHITE if hot else Color(0, 0, 0, 0.5))
	Glyphs.stamp(on, "plate.round", at, 2.16 * r, 0.0, k[2])
	var name: String = more.get("icon", k[0])
	Glyphs.stamp(on, "ink." + name, at, 1.36 * r, 0.0, k[1])
	match more.get("sign", ""):
		"empty":
			Glyphs.stamp(on, "plate.round.back", at + Vector2(0.8, -0.8) * r, 1.0 * r, 0.0, Color(0, 0, 0, 0.7))
			Glyphs.stamp(on, "plate.round.back", at + Vector2(0.8, -0.8) * r, 0.72 * r, 0.0, RED)
		"armed":                                       # a triangle with a stroke: it fires at strangers
			Glyphs.stamp(on, "sign.armed", at + Vector2(0.85, -0.85) * r, 1.4 * r)
		"wreck":
			Glyphs.stamp(on, "sign.wreck", at, 2.1 * r)


## The arc and the range of a turret, thin; `s` px for a metre.
static func fan(on: CanvasItem, at: Vector2, m: Dictionary, s: float) -> void:
	var r: float = m.range * s
	if r < 9.0 or m.sign == "wreck":
		return
	var color: Color = Color(KINDS[m.kind][2], 0.9)
	var points := PackedVector2Array([at])
	for i in 17:
		points.append(at + Vector2.from_angle(-m.yaw - PI / 2.0 + lerpf(-m.arc / 2.0, m.arc / 2.0, i / 16.0)) * r)
	on.draw_colored_polygon(points, Color(color, 0.13))
	points.append(at)
	on.draw_polyline(points, Color(color, 0.75), 1.4, true)


## The next part of the way of a group, with a head: `points` in px, the first one is the group.
static func track(on: CanvasItem, points: PackedVector2Array, color: Color, wide: float) -> void:
	if points.size() < 2:
		return
	on.draw_polyline(points, Color(DARK, 0.8), wide * 2.4, true)
	on.draw_polyline(points, color, wide, true)
	var end := points[-1]
	var ahead := points[-2].direction_to(end) * wide
	on.draw_colored_polygon(PackedVector2Array([end + ahead * 4.0, end + ahead.orthogonal() * 2.6, end - ahead.orthogonal() * 2.6]), color)


static func arrow(on: CanvasItem, at: Vector2, yaw: float, side: float) -> void:
	Glyphs.stamp(on, "map.you", at, 2.5 * side, -yaw)


static func cone(on: CanvasItem, at: Vector2, yaw: float, r: float) -> void:
	var points := PackedVector2Array([at])
	var colors := PackedColorArray([Color(1, 240 / 255.0, 200 / 255.0, 0.72)])
	for ring: Array in [[0.45, 0.3], [1.0, 0.0]]:
		for i in 13:
			points.append(at + Vector2.from_angle(-yaw - PI / 2.0 + lerpf(-0.63, 0.63, i / 12.0)) * r * ring[0])
			colors.append(Color(1, 240 / 255.0, 200 / 255.0, ring[1]))
	for i in 12:
		on.draw_primitive(PackedVector2Array([points[0], points[1 + i], points[2 + i]]), PackedColorArray([colors[0], colors[1], colors[1]]), PackedVector2Array())
		on.draw_primitive(PackedVector2Array([points[1 + i], points[14 + i], points[15 + i], points[2 + i]]), PackedColorArray([colors[1], colors[14], colors[14], colors[1]]), PackedVector2Array())


## The way point: a brass drop with its point at `at`.
static func pin(on: CanvasItem, at: Vector2, r: float) -> void:
	Glyphs.stamp(on, "map.way", at + Vector2(0, -16.0 * r / 11.0), 34.0 * r / 11.0)


## Orders the letters of the names that the map can show at its opening (`_draw_names`, `FrontView`).
func order_letters(letters: MapLetters) -> void:
	if _data.is_empty():
		return
	var over := _over()
	for p: Dictionary in _data.spots:
		letters.order(I18n.named(p.name), _spaced(true, 1.0), 17, 3, over)
	for w: Dictionary in _data.waters:
		letters.order(w.name, _spaced(false, 2.2), 17, roundi(2.5), over)
	for p: Dictionary in _data.streets:
		letters.order(p.name, _spaced(false, 0.8), 17 if p.main else 15, roundi(3.6), over)
	for h in houses:
		letters.order(h.label.call(), _spaced(true, 0.0), 16 if h.small else 18, 0, over)
	for name in front.all_names():
		letters.order(name, _spaced(true, 0.0), 18, 5, over)
	letters.order("0123456789/", _spaced(true, 0.0), 17, 5, over)


func _plate(on: CanvasItem, at: Vector2, name: String, note: String) -> void:
	var a := _width(name, 20, true)
	var b := _width(note, 18, false) + 12.0 if note else 0.0
	var w := a + b + 24.0
	var x := clampf(at.x - w / 2.0, 8.0, size.x - w - 8.0)
	on.draw_rect(Rect2(x, at.y - 16, w, 32), Color(12 / 255.0, 22 / 255.0, 15 / 255.0, 0.92))
	on.draw_rect(Rect2(x, at.y - 16, 3, 32), Glyphs.BRASS)
	text(on, name, Vector2(x + 13 + a / 2.0, at.y), 20, Glyphs.CREAM, true, 0, 0, 0)
	if note:
		text(on, note, Vector2(x + 25 + a + (b - 12) / 2.0, at.y), 18, Glyphs.BRASS, false, 0, 0, 0)


# ---------------------------------------------------------------- the view

func _least() -> float:
	return minf((size.x - 60) / (FENCE[2] - FENCE[0]), (size.y - 150) / (FENCE[3] - FENCE[1]))


func to_px(x: float, z: float) -> Vector2:
	return size / 2.0 + (Vector2(x, z) - _view) * scale_now


func _keep_in() -> void:
	_view = _view.clamp(Vector2(FENCE[0], FENCE[1]), Vector2(FENCE[2], FENCE[3]))
	# the whole territory in the window: it stands in the middle
	var least := _least()
	_view = _view.lerp(Vector2(FENCE[0] + FENCE[2], FENCE[1] + FENCE[3]) / 2.0, clampf((least * 1.5 - scale_now) / (least * 0.5), 0.0, 1.0))


## The map opens: at the player, coming nearer.
func reopen() -> void:
	_follow = true
	_cursor = size / 2.0
	_cursor_shown = false
	_down = -1.0
	_dragged = false
	scale_now = OPEN * 0.6
	_want = OPEN
	_fly = false
	_hold.clear()
	_view = Vector2(me.x, me.z)
	_speed = Vector2.ZERO


func _move(delta: float) -> void:
	var dt := minf(0.05, delta)
	var k := 1.0 - exp(-dt * 11.0)
	var before := scale_now
	_want = maxf(_want, _least())
	scale_now = _want if absf(_want / scale_now - 1.0) < 0.0008 else scale_now * (_want / scale_now) ** k
	var own := Vector2(me.x, me.z)
	if _fly:
		if own.distance_to(_view) * scale_now < 0.6:
			_fly = false
			_follow = true
		else:
			_view = _view.lerp(own, k)
	elif _follow:
		_view = own
	elif _hold and before != scale_now:
		_view = _hold[0] - _hold[1] / scale_now
	elif _down < 0.0 and _speed.length() > 8.0:      # the map runs out after a throw
		_view -= _speed * dt / scale_now
		_speed *= exp(-dt * 7.0)
	_keep_in()


func zoom(f: float) -> void:
	_want = clampf(_want * f, _least(), NEAREST)
	_fly = false
	var from := _cursor - size / 2.0
	if _follow and from.length() < 40.0:      # near the own arrow the map stays on the player
		return
	_follow = false
	_hold = [_view + from / scale_now, from]


## The mouse moved (px): the cursor, with the left button the map; at the edge of the window the map too.
func move(by: Vector2) -> void:
	var to := (_cursor + by).clamp(Vector2.ZERO, size)
	var pull := Vector2.ZERO
	if _down >= 0.0:
		_down += by.length()
		_dragged = _dragged or _down > CLICK
		if _dragged:
			pull = by
	else:
		pull = to - _cursor - by
	if pull != Vector2.ZERO:
		_follow = false
		_fly = false
		_hold.clear()
		_view -= pull / scale_now
		_keep_in()
		var now := Time.get_ticks_msec()
		if _dragged:
			_speed += (pull / (maxf(4.0, now - _last_ms) / 1000.0) - _speed) * 0.3
		_last_ms = now
	_cursor = to
	_cursor_shown = true


func press() -> void:
	_down = 0.0
	_dragged = false
	_last_ms = Time.get_ticks_msec()
	_speed = Vector2.ZERO


## The left button goes up: without a drag it sets the way point, or takes it away.
func release() -> void:
	if _down < 0.0:
		return
	if Time.get_ticks_msec() - _last_ms > 90:      # it stood before the release
		_speed = Vector2.ZERO
	var click := not _dragged
	_down = -1.0
	_dragged = false
	if not click:
		return
	used = picks
	clicked.emit(_cursor, _view + (_cursor - size / 2.0) / scale_now)
	if used:
		return
	if way and (to_px(way.x, way.z) - Vector2(0, 18)).distance_to(_cursor) < NEAR:
		way = {}
	elif hover:
		way = {"x": hover.x, "z": hover.z, "name": hover.name}
	elif front.hot:
		way = {"x": front.hot.sp.x, "z": front.hot.sp.z, "name": front.hot.name}
	else:
		var p := _view + (_cursor - size / 2.0) / scale_now
		way = {"x": p.x, "z": p.y, "name": ""}


## The player stays in the middle, and the goal comes into the view.
func show_goal(to: Dictionary) -> void:
	if goal.get("x") == to.get("x") and goal.get("z") == to.get("z") and goal.size() == to.size():
		return
	goal = to
	if goal.is_empty():
		return
	layer = 1
	_follow = true
	_fly = false
	_hold.clear()
	_speed = Vector2.ZERO
	var far := Vector2(goal.x - me.x, goal.z - me.z).length()
	_want = clampf(FIT * size.y / maxf(far, 1.0), _least(), OPEN)
	scale_now = _want


## The place of the ring.
func goal_px() -> Vector2:
	return _place(goal)


## Back to the player.
func center() -> void:
	_fly = true
	_hold.clear()
	_want = maxf(_want, OPEN)


# ---------------------------------------------------------------- one picture

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_move(delta)
	crowd = crowd_points(players) if layer == 2 else PackedVector2Array()
	_heat.visible = layer == 2
	if layer == 2:
		var points := PackedVector2Array()
		for p in crowd:
			points.append(to_px(p.x, p.y))
		points.resize(128)
		var m := _heat.material as ShaderMaterial
		m.set_shader_parameter("points", points)
		m.set_shader_parameter("count", mini(128, crowd.size()))
		m.set_shader_parameter("radius", maxf(90.0 * scale_now, 30.0))
		m.set_shader_parameter("area", size)
	blips()
	front.step(self, layer == 1)
	queue_redraw()
	_top.queue_redraw()
	_ahead.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_drawn.erase(self)      # it draws all again when it opens


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	draw_ground(self, size, _view, scale_now, maxf(1.0, _over()))
	trim(KEEP)


## Where an icon stands: a dealer or a vehicle at a strongpoint stands beside the sign of the sector, not on it.
func _place(b: Dictionary) -> Vector2:
	var at := to_px(b.x, b.z)
	if not b.kind in ["shop", "car", "btr"] or not front.shown() or layer != 1:
		return at
	for p in front.strongpoints():
		var sign := to_px(p.x, p.y)
		if absf(at.x - sign.x) < ASIDE and absf(at.y - sign.y) < ASIDE:
			return sign + Vector2(ASIDE if at.x >= sign.x else -ASIDE, clampf(at.y - sign.y, -8.0, 4.0))
	return at


## The icons with their names: vehicles, calls for help, goals and bad fog, then shops.
func blips() -> Array[Dictionary]:
	_icons.clear()
	for m: Dictionary in marks:
		_icons.append(m.merged({"name": m.name if m.get("name") else I18n.text(KINDS[m.kind][3])}, true))
	for p: Dictionary in shops:
		_icons.append({"kind": "shop", "x": p.x, "z": p.z, "name": p.title if p.has("title") else I18n.named(p.name) if p.get("name") else I18n.text("map.dealer")})
	return _icons


func _draw_top() -> void:
	var on := _top
	var calm := layer == 2
	var own := to_px(me.x, me.z)
	cone(on, own, me.y, 62.0)
	var icons: Array[Dictionary] = []
	if not calm:
		icons = _icons
	_draw_names(on, calm, icons)
	if not ready_to_draw and _tiles.is_empty():
		text(on, I18n.text("map.failed" if failed else "map.loading"), size / 2.0, 30, Glyphs.CREAM, true)
	hover = {}
	var r := _icon_px()
	var best := NEAR
	for b in icons:
		var d := _place(b).distance_to(_cursor)
		if d < best and _cursor_shown and not _dragged:
			best = d
			hover = b
	front.point(self, _cursor if _cursor_shown and not _dragged and not hover else Vector2.INF)
	for b in icons:
		if b.kind == "march":
			var points := PackedVector2Array([to_px(b.x, b.z)])
			for p: Vector2 in b.way:
				points.append(to_px(p.x, p.y))
			track(on, points, KINDS.march[2], 3.0)
		if b.has("arc"):
			fan(on, to_px(b.x, b.z), b, scale_now)
	for b in icons:
		if b != hover:
			blip(on, b.kind, _place(b), 0.82 * r if b.kind == "car" else r, false, b)


func _way_text() -> String:
	return metres(Vector2(way.x - me.x, way.z - me.z).length())


## Where its distance stands: over the pin when a sector has its time and its name below.
func _way_side() -> Vector2:
	return Vector2(0, -46 if front.shown() and layer == 1 else 28)


## Half of the side of an icon.
func _icon_px() -> float:
	return clampf(9.0 + 3.4 * log(scale_now / 0.25 + 1.0) / log(2.0), 10.0, 17.0)


func _draw_ahead() -> void:
	var on := _ahead
	var own := to_px(me.x, me.z)
	if way:
		var at := to_px(way.x, way.z)
		var step := (at - own).normalized() * 11.0
		for i in floori(minf(own.distance_to(at), size.length() * 1.5) / 11.0):
			on.draw_circle(own + step * i, 3.0, Color(10 / 255.0, 14 / 255.0, 10 / 255.0, 0.55))
			on.draw_circle(own + step * i, 1.8, Glyphs.BRASS)
		pin(on, at, 11.0)
		text(on, _way_text(), at + _way_side(), 20, Color("ffe2a0"), true, 0, 0, 4)
	if goal and layer == 1:
		var at := goal_px()
		var r := RING - 6.0 + (0.0 if Options.opts.still else 3.0 * sin(Time.get_ticks_msec() * 0.005))
		on.draw_arc(at, r, 0, TAU, 48, Color(DARK, 0.85), 8.0, true)
		on.draw_arc(at, r, 0, TAU, 48, Glyphs.BRASS, 4.0, true)
	over.emit(on)
	arrow(on, own, me.y, 13.0)
	if hover:
		var at := _place(hover)
		var r := _icon_px()
		blip(on, hover.kind, at, r, true, hover)
		_plate(on, at - Vector2(0, r + 28), hover.name, metres(Vector2(hover.x - me.x, hover.z - me.z).length()) + (" · " + hover.note if hover.get("note") else ""))
	if _cursor_shown:
		for pass_: Array in [[Color(0, 0, 0, 0.6), 4.5], [Glyphs.BRASS if _dragged else Color.WHITE, 2.0]]:
			for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
				on.draw_line(_cursor + d * 6.0, _cursor + d * 14.0, pass_[0], pass_[1], true)
			if _dragged:
				on.draw_arc(_cursor, 4.0, 0, TAU, 16, pass_[0], pass_[1], true)


func _draw_names(on: CanvasItem, calm: bool, icons: Array[Dictionary]) -> void:
	if _data.is_empty() or _least() <= 0.0:      # no names yet; a window without room for the territory (a test) has none
		return
	var s := scale_now
	var own := to_px(me.x, me.z)
	var used: Array[Rect2] = [Rect2(own - Vector2(16, 16), Vector2(32, 32))]
	var window := Rect2(Vector2.ZERO, size)
	var free := func(at: Vector2, w: float, h: float, angle := 0.0) -> bool:
		var c := absf(cos(angle))
		var n := absf(sin(angle))
		var box := Vector2(w * c + h * n, w * n + h * c)
		var r := Rect2(at - box / 2.0, box)
		if not window.intersects(r):
			return false
		for u in used:
			if u.intersects(r):
				return false
		used.append(r)
		return true
	var dim := 0.6 if calm else 1.0
	front.reserve(used)
	if way and front.shown():
		var w := _width(_way_text(), 20, true) + 8.0
		used.append(Rect2(to_px(way.x, way.z) + Vector2(-w / 2.0, -58), Vector2(w, 58)))
	var drawn: Array[String] = []
	# the settlements: large and wide from far, a quiet name from near
	var far := clampf((3.2 - s) / 1.6, 0.25, 1.0)
	for p: Dictionary in _data.places:
		if s < 0.3 and p.n < 10:
			continue
		var px: float = (27.0 if p.n > 400 else 23.0 if p.n > 100 else 17.0) * clampf(0.86 + 0.14 * log(s / _least() + 1.0) / log(2.0), 0.9, 1.35)
		var space := px * 0.24
		var name: String = String(p.name).to_upper()
		var at := to_px(p.x, p.z)
		for by: float in front.shifts():
			if free.call(at + Vector2(0, by), _width(name, px, true, space) + 14.0, px + 8.0):
				text(on, name, at + Vector2(0, by), px, Color(Glyphs.CREAM, 0.95 * far * dim), true, space, 0, 4.5, Color(12 / 255.0, 18 / 255.0, 13 / 255.0, 0.6))
				drawn.append(p.name)
				break
	front.place_names(free, drawn)
	for w: Dictionary in _data.waters:
		var at := to_px(w.x, w.z)
		if w.room * s > 20.0 and free.call(at, _width(w.name, 17, false, 2.2), 21.0):
			text(on, w.name, at, 17, Color(Color("a9d6d2"), dim), false, 2.2, 0, 2.5, Color(12 / 255.0, 34 / 255.0, 40 / 255.0, 0.7))
	for p: Dictionary in _data.spots:
		var at := to_px(p.x, p.z)
		var name := I18n.named(p.name)
		if s > 0.3 and not front.names(name) and free.call(at, _width(name, 17, true, 1), 22.0):
			text(on, name, at, 17, Color(Color("e9c98a"), dim), true, 1)
	if s > 0.62:      # the detailed houses: a number on a plate
		for h in houses:
			var name: String = h.label.call()
			if name == "" or (h.small and s < 1.5):
				continue
			var at := to_px(h.x, h.z)
			var px := 16.0 if h.small else 18.0
			var w := _width(name, px, true) + 14.0
			for b in icons:      # beside the icon of a car
				var q := _place(b)
				if absf(q.x - at.x) < w / 2.0 + 16.0 and absf(q.y - at.y) < 27.0:
					at.y = q.y + (-30.0 if q.y > at.y else 30.0)
					break
			if not free.call(at, w + 4.0, px + 10.0):
				continue
			var box := Stage.flat(Color(16 / 255.0, 26 / 255.0, 19 / 255.0, 0.88 * dim), Color(Glyphs.BRASS, dim), 1, 4)
			on.draw_style_box(box, Rect2(at.x - w / 2.0, at.y - px / 2.0 - 3.0, w, px + 6.0))
			text(on, name, at, px, Color(Color("ffe9b8"), dim), true, 0, 0, 0)
	if s > 0.85:
		var seen: Array[Array] = []
		var wide := window.grow(60.0)
		for p: Dictionary in _data.streets:
			var at := to_px(p.x, p.z)
			if not wide.has_point(at) or (s < 1.5 and not p.main and p.len < 160.0):
				continue
			var px := 17.0 if p.main else 15.0
			var w := _width(p.name, px, false, 0.8)
			if w > p.len * s * 0.95 or seen.any(func(q: Array) -> bool: return q[0] == p.name and at.distance_to(q[1]) < 420.0) or not free.call(at, w + 8.0, px + 2.0, p.angle):
				continue
			seen.append([p.name, at])
			text(on, p.name, at, px, Color(Color("ffe7b4") if p.main else Color("ded8c2"), 0.95 * dim), false, 0.8, p.angle, 3.6, Color(18 / 255.0, 24 / 255.0, 18 / 255.0, 0.82))


# ---------------------------------------------------------------- the minimap

## The ground of the minimap on `on`, a square of `side` px, `half` = metres from the middle to the rim. `under` draws on
## the ground, in game metres.
func draw_mini(on: CanvasItem, side: float, half: float, under: Callable) -> void:
	var s := side / 2.0 / half
	var own := Vector2(me.x, me.z)
	var middle := Vector2(side, side) / 2.0
	on.draw_rect(Rect2(0, 0, side, side), BACK)
	draw_ground(on, Vector2(side, side), own, s, 1.0)
	if not visible:
		trim(KEEP_CLOSED)
	on.draw_set_transform(middle - own * s, 0, Vector2(s, s))
	under.call(on, s)
	on.draw_set_transform(Vector2.ZERO)
	front.draw_mini_line(on, middle - own * s, s, side)


## The signs of the minimap over the shade of its rim.
func draw_mini_signs(on: CanvasItem, side: float, half: float) -> void:
	var s := side / 2.0 / half
	var u := side / 216.0
	var own := Vector2(me.x, me.z)
	var middle := Vector2(side, side) / 2.0
	cone(on, middle, me.y, 0.31 * side)
	text(on, I18n.text("map.north"), middle + Vector2.from_angle(NORTH) * (side / 2.0 - 9.0 * u), 15.0 * u, Glyphs.CREAM, true, 0, 0, 3.0 * u)
	var edge := side / 2.0 - 14.0 * u
	var all := blips()
	# the nearest shop and the nearest BTR stay on the rim, the calls and the goals from any distance, the others only inside
	for b in all:
		if b.has("arc") and Vector2(b.x, b.z).distance_to(own) * s < side:
			fan(on, middle + (Vector2(b.x, b.z) - own) * s, b, s)
	for kind: String in ["car", "btr", "shop", "turret_other", "turret", "fog", "cut", "march", "rounds", "convoy", "supply", "goal", "sos"]:
		var near: Array[Array] = []
		for b in all:
			if b.kind == kind:
				near.append([Vector2(b.x, b.z).distance_to(own), b])
		near.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0])
		for i in near.size():
			var by: Vector2 = (Vector2(near[i][1].x, near[i][1].z) - own) * s
			var out := by.length() > edge
			if out and not kind in ["sos", "goal", "march", "rounds", "convoy", "supply"] and (kind in ["car", "fog", "turret", "turret_other"] or i < near.size() - 1 or near[i][0] > 600.0):
				continue
			blip(on, kind, middle + by.limit_length(edge), (7.5 if out else 8.0 if kind == "car" else 10.0) * u, false, near[i][1])
	front.draw_mini_signs(on, own, middle, s, edge, u)
	if way:
		var by := (Vector2(way.x, way.z) - own) * s
		if by.length() > edge:
			Glyphs.stamp(on, "map.far", middle + by.limit_length(edge), 22.0 * u, by.angle())
		else:
			pin(on, middle + by, 7.0 * u)
	arrow(on, middle, me.y, 9.5 * u)
