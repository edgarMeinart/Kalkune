class_name FrontView
extends Control
## The war on the world map and on the minimap: the areas with their patterns, the front line, the arrows of the attacks, the signs and
## the names of the sectors. It lies between the ground and the heat; `WorldMap` calls the other parts in the order of its layers.
## All numbers are px of the page. The meshes are made for one scale and move with the view.

const PATTERN := 16.0            ## px of the pattern
const MOVE := 0.6                ## s: a new state comes in
const FADES := 6.0               ## steps of a line that comes or goes: each one is a new mesh
const MINI_MORE := 40.0          ## m round the minimap: its line is made again when the player leaves them
const BLINK := 2.0               ## s
const APART := 26.0              ## px between the middles of two signs
const CLOSE := 700.0             ## m: signs farther from each other never touch
const NAMES := 0.3               ## px for a metre: the names of the sectors show
const NEAR := 18.0               ## px: the cursor is at a sign
const LIGHT := Color("fff3cf")
const REBUILD := 0.1             ## of the scale: a mesh of another scale is made again

## The front line as one mesh.
class Line:
	extends RefCounted
	const ACROSS: Array[Array] = [[-4.4, LIGHT, 0.0], [-3.5, LIGHT, 1.0], [-2.5, LIGHT, 1.0], [-1.9, FrontSigns.DARK, 1.0], [1.9, FrontSigns.DARK, 1.0], [2.5, LIGHT, 1.0], [3.5, LIGHT, 1.0], [4.4, LIGHT, 0.0]]
	const STEP := 24.0                      ## px between two teeth, or
	const STEP_M := 14.0                    ## m when these are more: from near there are not thousands
	const TOOTH := Vector2(6.0, 11.0)      ## half of its base, its height
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	var _s := 0.0
	var _version := -1

	func draw(on: CanvasItem, origin: Vector2, s: float, unit: float, borders: Array[Array], version: int) -> void:
		if version != _version or absf(s / _s - 1.0) > REBUILD:
			_version = version
			build(borders, s, unit)
		if index.is_empty():
			return
		on.draw_set_transform(origin, 0, Vector2.ONE * s / _s)
		RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), index, points, colors)
		on.draw_set_transform(Vector2.ZERO)

	## `borders` = [the seed of the free side, points, strength 0..1].
	func build(borders: Array[Array], s: float, unit: float) -> void:
		_s = s
		points.clear()
		colors.clear()
		index.clear()
		for pass_ in 2:      # the teeth lie under the line
			for b in borders:
				var line: PackedVector2Array = b[1]
				for i in line.size() - 1:
					_side(line[i] * s, line[i + 1] * s, b[0] * s, b[2], unit, pass_ == 0)

	func _side(p: Vector2, q: Vector2, free: Vector2, part: float, unit: float, teeth: bool) -> void:
		var along := p.direction_to(q)
		var over := along.orthogonal()
		if over.dot(p - free) < 0.0:      # to the held side
			over = -over
		if teeth:
			var n := maxi(1, floori(p.distance_to(q) / maxf(STEP * unit, STEP_M * _s)))
			for grow: Array in [[1.8, LIGHT], [0.0, FrontSigns.DARK]]:
				for i in n:
					var at := p.lerp(q, (i + 0.5) / n)
					var half: float = (TOOTH.x + grow[0]) * unit
					var first := points.size()
					points.append_array([at - along * half, at + along * half, at + over * (TOOTH.y + 1.5 * grow[0]) * unit])
					for k in 3:
						colors.append(Color(grow[1], part))
					index.append_array([first, first + 1, first + 2])
			return
		var first := points.size()
		for a in ACROSS:
			for at: Vector2 in [p - along * 1.5 * unit, q + along * 1.5 * unit]:
				points.append(at + over * float(a[0]) * unit)
				colors.append(Color(a[1], a[2] * part))
		for i in ACROSS.size() - 1:
			var k := first + 2 * i
			index.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])

## How a sector looks now, on its way to a new state.
class Look:
	extends RefCounted
	var first := 0                 ## its vertices
	var count := 0
	var from := Color.TRANSPARENT
	var to := Color.TRANSPARENT
	var now := Color.TRANSPARENT
	var ink_from := Color.TRANSPARENT      ## of the pattern
	var ink_to := Color.TRANSPARENT
	var st := ""
	var began := 0
	var title := WorldMap.Caption.new()      ## its name
	var note := WorldMap.Caption.new()       ## beside its sign: the time or the level
	var safe := false
	var close: Array[String] = []  ## the sectors whose signs can touch this one

var card := FrontCard.new()
var signs := Control.new()          ## the line, the arrows and the signs
var titles := Control.new()         ## the names, over the icons of the map: a car at the house hides no letters
var hot: Sectors.Sector            ## the cursor is at its sign

var _sectors: Sectors
var _looks: Dictionary[String, Look] = {}
var _points := PackedVector2Array()
var _index := PackedInt32Array()
var _colors := PackedColorArray()
var _inks := PackedColorArray()
var _ink_index := PackedInt32Array()
var _uv := PackedVector2Array()
var _uv_scale := 0.0
var _weights: Array[float] = []    ## of each border: 1 = the front line lies there
var _seeds: Array[Vector2] = []    ## of its free side
var _borders: Array[Array] = []
var _version := 0
var _moving := true                ## the areas
var _last := 0
var _blinks: Array[Look] = []
var _line_moves := true
var _line_last := 0
var _line := Line.new()
var _mini := Line.new()
var _near: Array[Array] = []       ## the borders of the minimap
var _near_area := Rect2()          ## game metres
var _near_from := -1               ## the _version that they come from
var _near_version := 0
var _origin := Vector2.ZERO
var _scale := 1.0
var _shown := false
var _spots: Dictionary[String, Vector2] = {}      ## px of a sign from its strongpoint, for the scale _spots_scale
var _spots_scale := 0.0
var _at: Dictionary[String, Vector2] = {}         ## px of each sign in this picture
var _map: WorldMap
var _names: Dictionary[String, bool] = {}
var _signs_seen := []              ## what the picture of the signs shows
var _news := true                  ## a sector or a colour changed since then
var _titles_seen := []
var _drawn := []                   ## the place of the areas in the last picture
var _titles: Array[WorldMap.Caption] = []         ## the names in this picture

static var _hatch: ImageTexture


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_repeat = TEXTURE_REPEAT_ENABLED
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for n: Control in [signs, titles]:
		n.mouse_filter = MOUSE_FILTER_IGNORE
		n.set_anchors_preset(PRESET_FULL_RECT)
	signs.draw.connect(_draw_signs)
	titles.draw.connect(_draw_titles)
	add_child(signs)


func open(sectors: Sectors) -> void:
	_sectors = sectors
	card.sectors = sectors
	sectors.war_changed.connect(_make)
	sectors.changed.connect(func(_id: String) -> void:
		if not _line_moves:      # it stood till now
			_line_last = Time.get_ticks_msec()
		_news = true
		_moving = true
		_line_moves = true)


## There are sectors to show.
func shown() -> bool:
	return _sectors != null and not _sectors.rows.is_empty()


## The strongpoints in metres: their signs stand there.
func strongpoints() -> Array:
	return _sectors.rows.values().map(func(s: Sectors.Sector) -> Vector2: return s.at())


# ---------------------------------------------------------------- the meshes

func _make() -> void:
	_looks.clear()
	_points.clear()
	_index.clear()
	_weights.clear()
	_seeds.clear()
	_spots_scale = 0.0
	_uv_scale = 0.0
	hot = null
	_news = true
	_names.clear()
	_shown = _shown and not _sectors.rows.is_empty()      # the areas are gone now, `visible` follows in the next frame
	for id in _sectors.rows:
		var s := _sectors.rows[id]
		_names[s.name] = true
		var look := Look.new()
		look.first = _points.size()
		look.count = s.poly.size()
		for i in Geometry2D.triangulate_polygon(s.poly):
			_index.append(look.first + i)
		_points.append_array(s.poly)
		for other in _sectors.rows:
			if other > id and _sectors.rows[other].at().distance_to(s.at()) < CLOSE:
				look.close.append(other)
		_looks[id] = look
	_colors.resize(_points.size())
	_inks.resize(_points.size())
	for e in _sectors.edges:
		_weights.append(0.0)
		_seeds.append(Vector2.ZERO)
	_last = 0                        # no way from the old picture to this one
	_line_last = 0
	_moving = true
	_line_moves = true
	_advance()


## The front line goes on its way to the present borders. The minimap needs only this.
func _advance_line() -> void:
	if not _line_moves:
		return
	var now := Time.get_ticks_msec()
	var dt := (now - _line_last) / 1000.0
	var jump := _line_last == 0 or dt > 1.0
	_line_last = now
	_line_moves = false
	var was := _borders.duplicate()
	_borders.clear()
	for i in _weights.size():
		var e := _sectors.edges[i]
		var a := _sectors.rows[e[0]]
		var b := _sectors.rows[e[1]]
		var want := float(a.ours() != b.ours())
		if want > 0.0:
			_seeds[i] = a.seed if a.ours() else b.seed
		if _weights[i] != want:
			_weights[i] = want if jump else move_toward(_weights[i], want, dt / MOVE)
			_line_moves = _line_moves or _weights[i] != want
		if _weights[i] > 0.0:
			_borders.append([_seeds[i], e[2], ceilf(_weights[i] * FADES) / FADES])
	if was != _borders:
		_version += 1


## The colours and the patterns go on their way to the present states; a warned sector blinks.
func _advance() -> void:
	_advance_line()
	var now := Time.get_ticks_msec()
	var jump := _last == 0 or now - _last > 1000
	_last = now
	if _moving:
		_moving = false
		_blinks.clear()
		_ink_index.clear()
		var at := 0
		for id in _looks:
			var look := _looks[id]
			var st := _sectors.rows[id].st
			var part := minf(1.0, (now - look.began) / 1000.0 / MOVE)
			if look.st != st:
				look.from = look.from.lerp(look.to, part)
				look.ink_from = look.ink_from.lerp(look.ink_to, part)
				look.st = st
				look.began = now
				_uv_scale = 0.0
				look.to = FrontSigns.area(st)
				look.ink_to = Color(FrontSigns.color("held").darkened(0.55), FrontSigns.ink()) if st == "held" else FrontSigns.color("free").lightened(0.35) if st == "contested" else Color(look.ink_from, 0.0)
				part = 0.0
			if jump:
				look.began = 0
				part = 1.0
			_moving = _moving or part < 1.0
			var ink := look.ink_from.lerp(look.ink_to, part)
			look.now = look.from.lerp(look.to, part)
			for i in range(look.first, look.first + look.count):
				_colors[i] = look.now
				_inks[i] = ink
			if st == "threatened":
				_blinks.append(look)
			var many := (look.count - 2) * 3
			if ink.a > 0.0:
				_ink_index.append_array(_index.slice(at, at + many))
			at += many
	if _blinks and not Options.opts.still:
		var bright := 1.0 + 0.4 * sin(now / 1000.0 * TAU / BLINK)
		for look in _blinks:
			for i in range(look.first, look.first + look.count):
				_colors[i].a = look.now.a * bright


## The options have other colours.
func recolor() -> void:
	if shown():
		for look: Look in _looks.values():
			look.st = ""
		_last = 0
		_news = true
		_moving = true


## The borders of the front line that show now: [the seed of the free side, points, strength].
func borders() -> Array[Array]:
	return _borders


## One picture of the world map.
func step(map: WorldMap, on: bool) -> void:
	_shown = on and shown()
	visible = _shown
	titles.visible = _shown
	_map = map
	if not _shown:
		hot = null
		card.visible = false
		return
	var fades := _moving      # its last step has the final colours
	_advance()
	_scale = map.scale_now
	_origin = map.to_px(0, 0)
	_place()
	for id in _looks:
		var look := _looks[id]
		var s := _sectors.rows[id]
		var safe := _sectors.is_safe(s)
		_news = look.note.write(_count(_sectors, s), 17) or safe != look.safe or _news
		look.safe = safe
	var seen := [_origin, _scale, size, hot, _version]
	if _news or seen != _signs_seen:
		_news = false
		_signs_seen = seen
		signs.queue_redraw()
	if _drawn != [_origin, _scale, size] or fades or _blinks and not Options.opts.still:
		_drawn = [_origin, _scale, size]
		queue_redraw()


## Signs that touch move apart, also when the view does not move them: their distance in px counts.
func _place() -> void:
	if _spots_scale != _scale:
		_spots_scale = _scale
		for id in _looks:
			_spots[id] = _sectors.rows[id].at() * _scale
		for pass_ in 6:
			var moved := false
			for id in _looks:
				for other in _looks[id].close:
					var way := _spots[other] - _spots[id]
					var d := way.length()
					if d < APART - 0.01:
						var push := (way / d if d > 0.01 else Vector2.RIGHT) * (APART - d) / 2.0
						_spots[id] -= push
						_spots[other] += push
						moved = true
			if not moved:
				break
	for id in _looks:
		_at[id] = _spots[id] + _origin


static func hatch() -> ImageTexture:
	if _hatch == null:
		var side := 32
		var image := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
		for y in side:
			for x in side:
				var d := absf(fposmod(x + y, side) - side / 2.0)
				image.set_pixel(x, y, Color(1, 1, 1, clampf(5.5 - d, 0.0, 1.0)))
		image.generate_mipmaps()
		_hatch = ImageTexture.create_from_image(image)
	return _hatch


func _draw() -> void:
	if not _shown:
		return
	if _uv_scale == 0.0 or absf(_scale / _uv_scale - 1.0) > REBUILD:
		_uv_scale = _scale
		_uv = Transform2D(0, Vector2.ONE * _scale / PATTERN, 0, Vector2.ZERO) * _points
		for id in _looks:      # the stripes of a contested sector go the other way
			if _sectors.rows[id].st == "contested":
				for i in range(_looks[id].first, _looks[id].first + _looks[id].count):
					_uv[i].x = -_uv[i].x
	draw_set_transform(_origin, 0, Vector2.ONE * _scale)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _index, _points, _colors)
	if _ink_index:
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _ink_index, _points, _inks, _uv, PackedInt32Array(), PackedFloat32Array(), hatch().get_rid())
	draw_set_transform(Vector2.ZERO)


## Where an attack begins: the strongpoint of its source, or the fence of a gate.
func source_of(s: Sectors.Sector) -> Vector2:
	var from := _sectors.row(s.src)
	if from:
		return from.at()
	var best := s.at()
	var least := INF
	for i in s.poly.size():
		var p := s.poly[i]
		var q := s.poly[(i + 1) % s.poly.size()]
		var middle := (p + q) / 2.0
		if _sectors.edges.any(func(e: Array) -> bool: return (e[0] == s.id or e[1] == s.id) and Geometry2D.get_closest_point_to_segment(middle, e[2][0], e[2][-1]).distance_to(middle) < 2.0):
			continue
		var at := Geometry2D.get_closest_point_to_segment(s.at(), p, q)
		if at.distance_to(s.at()) < least:
			least = at.distance_to(s.at())
			best = at
	return best


## The dashed arrows [from, to, colour] as one mesh: first all dark edges, then the colours.
func _draw_arrows(arrows: Array[Array]) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	for grow: float in [2.0, 0.0]:
		for a in arrows:
			var from: Vector2 = a[0]
			var way := from.direction_to(a[1])
			var side := way.orthogonal()
			var end := from.distance_to(a[1]) - 19.0
			var color := Color(FrontSigns.DARK, 0.9) if grow else a[2] as Color
			var x := 17.0
			while x < end - 12.0:
				var p := from + way * x
				var q := from + way * minf(x + 11.0, end - 10.0)
				var over := side * (2.0 + grow)
				var n := points.size()
				points.append_array([p - over, p + over, q - over, q + over])
				index.append_array([n, n + 1, n + 2, n + 1, n + 3, n + 2])
				x += 18.0
			var base := from + way * (end - 15.0 - grow)
			var n := points.size()
			points.append_array([from + way * (end + 1.6 * grow), base + side * (9.0 + 1.6 * grow), base - side * (9.0 + 1.6 * grow)])
			index.append_array([n, n + 1, n + 2])
			while colors.size() < points.size():
				colors.append(color)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), index, points, colors)


# ---------------------------------------------------------------- the parts over the map

func _radius() -> float:
	return clampf(10.0 + 3.0 * log(_scale / 0.12) / log(4.0), 10.0, 17.0)


static func _count(s: Sectors, x: Sectors.Sector) -> String:
	return Sectors.minutes(s.left(x.until)) if x.st == "threatened" else "%d" % x.level if x.st == "held" else ""


## The places of the signs and their numbers, before the names look for free ones.
func reserve(used: Array[Rect2]) -> void:
	if not _shown:
		return
	var r := _radius()
	var window := Rect2(Vector2.ZERO, size).grow(60.0)
	for id in _looks:
		if not window.has_point(_at[id]):
			continue
		var side := Vector2(r, r) * 1.2
		used.append(Rect2(_at[id] - side, side * 2.0))
		var s := _sectors.rows[id]
		if FrontSigns.marked(s):
			used.append(Rect2(_at[id] - Vector2(r + 10.0, r + 10.0), Vector2(2.0 * r + 20.0, r + 10.0)))
		var note := _looks[id].note
		if note.text:
			var w := note.wide + 6.0
			used.append(Rect2(_at[id] + (Vector2(-w / 2.0, r + 2.0) if note.text.length() > 1 else Vector2(r + 1.0, -9.0)), Vector2(w, 20)))


## A settlement looks for a free place beside the signs.
func shifts() -> Array:
	return [0.0, -30.0, 30.0, -52.0, 52.0] if _shown else [0.0]


## The server tells which land is safe.
func knows_safe() -> bool:
	return shown() and _sectors.rows.values().any(func(s: Sectors.Sector) -> bool: return s.safe_at != Sectors.UNKNOWN)


## A sector has this name.
func names(name: String) -> bool:
	return _shown and _names.has(name)


## The names of all sectors that the server told.
func all_names() -> Array:
	return _sectors.rows.values().map(func(s: Sectors.Sector) -> String: return s.name) if _sectors else []


## `drawn` = the settlements in the picture: a sector with the same name keeps only its sign.
func place_names(free: Callable, drawn: Array[String]) -> void:
	_titles.clear()
	if _shown and _scale >= NAMES:
		_find_places(free, drawn)
	var seen := []
	for t in _titles:
		seen.append(t.text)
		seen.append(t.at)
	if seen != _titles_seen:
		_titles_seen = seen
		titles.queue_redraw()


func _find_places(free: Callable, drawn: Array[String]) -> void:
	var taken := drawn.map(func(name: String) -> String: return name.to_lower().replace("š", "sh"))
	var r := _radius()
	for id in _looks:
		var s := _sectors.rows[id]
		if id in taken or s.name in drawn:
			continue
		var title := _looks[id].title
		title.write(s.name, 18)
		var w := title.wide + 8.0
		var aside := r + 6.0 + w / 2.0
		for by: Vector2 in [Vector2(0, r + (33.0 if s.st == "threatened" else 14.0)), Vector2(0, -r - 14.0), Vector2(aside + 9.0, 0), Vector2(-aside, 0)]:
			if free.call(_at[id] + by, w, 22.0):
				title.at = _at[id] + by
				_titles.append(title)
				break


func _draw_titles() -> void:
	if _shown:
		_map.captions(titles, _titles, Color("f6f3e6"), 5, Color(FrontSigns.DARK, 0.9))


## The front line, the arrows, the signs and their numbers: they stay as they are until something of them changes.
func _draw_signs() -> void:
	if not _shown:
		return
	_line.draw(signs, _origin, _scale, 1.0, _borders, _version)
	var arrows: Array[Array] = []
	for id in _looks:
		var s := _sectors.rows[id]
		if s.st in ["threatened", "assault"]:
			var from: Vector2 = source_of(s) * _scale + _origin if s.src == "" else _at.get(s.src, _at[id])
			if from.distance_to(_at[id]) >= 45.0:
				arrows.append([from, _at[id], FrontSigns.color(s.st)])
	if arrows:
		_draw_arrows(arrows)
	var r := _radius()
	var window := Rect2(Vector2.ZERO, size).grow(2.0 * r)
	var notes: Array[WorldMap.Caption] = []
	for id in _looks:
		if not window.has_point(_at[id]):
			continue
		var note := _looks[id].note
		if note.text:
			note.at = _at[id] + (Vector2(0, r + 12.0) if note.text.length() > 1 else Vector2(r + 7.0, 1.0))
			notes.append(note)
		FrontSigns.sign(signs, _sectors.rows[id].st, _at[id], r, _sectors.rows[id].defence, hot == _sectors.rows[id], _looks[id].safe)
		FrontSigns.marks(signs, _sectors.rows[id], _at[id], r)
	_map.captions(signs, notes, Color("fff7d8"), 5, Color(FrontSigns.DARK, 0.95))


## The map shows the last news of a link that broke.
func silent() -> bool:
	return _shown and _sectors.lost_at >= 0


## The cursor of the map, INF = none: the sign under it and the card.
func point(map: WorldMap, cursor: Vector2) -> void:
	hot = null
	if not _shown or not cursor.is_finite():
		card.visible = false
		return
	var least := NEAR
	for id in _looks:
		var d := _at[id].distance_to(cursor)
		if d < least:
			least = d
			hot = _sectors.rows[id]
	var at := (cursor - _origin) / _scale
	var s := hot
	if s == null:
		s = _sectors.row(_sectors.sector_at(Vector3(at.x, 0, at.y)))
		if not Geometry2D.is_point_in_polygon(at, s.poly):
			s = null
	card.show_sector(s, Vector2(map.me.x, map.me.z), cursor, size)


# ---------------------------------------------------------------- the minimap

## `side` = px of its square. The mesh has only the borders near the player: the canvas gets all of it again in each picture.
func draw_mini_line(on: CanvasItem, origin: Vector2, s: float, side: float) -> void:
	if not shown():
		return
	_advance_line()
	var window := Rect2(-origin / s, Vector2(side, side) / s)
	if _near_from != _version or not _near_area.encloses(window):
		_near_from = _version
		_near_area = window.grow(MINI_MORE)
		var was := _near
		_near = _borders.filter(func(b: Array) -> bool: return _box(b[1]).intersects(_near_area))
		if was != _near:
			_near_version += 1
	_mini.draw(on, origin, s, 1.7, _near, _near_version)


static func _box(points: PackedVector2Array) -> Rect2:
	var out := Rect2(points[0], Vector2.ZERO)
	for p in points:
		out = out.expand(p)
	return out.grow(20.0)      # the teeth


func draw_mini_signs(on: CanvasItem, own: Vector2, middle: Vector2, s: float, edge: float, unit: float) -> void:
	if not shown():
		return
	var list := _sectors.urgent(own)
	list.reverse()      # the nearest one lies on top
	for id in _sectors.rows:      # the marks of the commander show inside only
		var x := _sectors.rows[id]
		if FrontSigns.marked(x) and not x in list and (x.at() - own).length() * s < edge:
			list.push_front(x)
	for x in list:
		var at := middle + ((x.at() - own) * s).limit_length(edge)
		FrontSigns.sign(on, x.st, at, 10.0 * unit, x.defence)
		FrontSigns.marks(on, x, at, 10.0 * unit)


## The front line in the legend.
static func draw_sample(on: CanvasItem) -> void:
	var line := Line.new()
	var border: Array[Array] = [[Vector2(16, 40), PackedVector2Array([Vector2(2, 20), Vector2(30, 20)]), 1.0]]
	line.build(border, 1.0, 1.0)
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), line.index, line.points, line.colors)
