class_name FrontCard
extends PanelContainer
## What the player must know of a sector before he goes there: its state, the time that is left and the time of the way.

const WIDE := 330.0
const STEPS := 5
const TOP := Vector2(10, 92)        ## px of a panel: below the tabs of the map
const NOTE := Color("f2cf7a")

var sectors: Sectors
var zoom := 1.0                     ## px of the page for one px of a panel; in a small window the letters stay readable
var lines: Array[String] = []       ## its texts, for the tests

var _seen := ""
var _box := VBoxContainer.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	z_index = 1      # over the shade of the panels
	var back := Stage.flat(Color(12 / 255.0, 22 / 255.0, 15 / 255.0, 0.94), Glyphs.BRASS)
	back.border_width_left = 3
	for side: Array in [[SIDE_LEFT, 14], [SIDE_RIGHT, 14], [SIDE_TOP, 9], [SIDE_BOTTOM, 10]]:
		back.set_content_margin(side[0], side[1])
	add_theme_stylebox_override("panel", back)
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 1)
	add_child(_box)


## What a sector gives -> its pictogram.
const GIFTS: Dictionary[String, StringName] = {"crate": &"vest", "back": &"back", "dealer": &"shop", "car": &"car", "btr": &"btr", "volunteer": &"stand", "lookout": &"eye"}


## The lines of a card: [text, colour, part of a bar or −1, steps of the bar, pictogram].
static func content(all: Sectors, s: Sectors.Sector, own: Vector2) -> Array[Array]:
	var out: Array[Array] = []
	var left := all.left(s.until)
	var state := I18n.text("war.st.%s" % s.st)
	if s.st == "threatened":
		state += " · %s" % Sectors.minutes(left)
	out.append(["%s · %s" % [state, I18n.text("war.level", {"n": s.level})], Glyphs.CREAM, -1.0, 0])
	if s.st in ["held", "contested"]:
		out.append([I18n.text("war.strength"), Glyphs.CREAM, ceilf(s.strength / 20.0) / STEPS, STEPS])
	else:
		if s.st != "free":
			out.append([I18n.text("war.attackers"), Glyphs.CREAM, ceilf(s.strength / 20.0) / STEPS, STEPS])
		out.append(["%s %d" % [I18n.text("war.defence"), s.defence], Glyphs.CREAM, s.defence / 100.0, 1])
	if s.ours() and s.squad >= 0:
		out.append([I18n.text("squad.mapHurt" if s.hurt else "squad.map", {"n": s.squad, "w": s.hurt}), Glyphs.CREAM if s.squad > 1 else NOTE, -1.0, 0])
	if s.st == "threatened" and s.fight.get("chief", false):
		out.append([I18n.text("war.chief"), NOTE, -1.0, 0])
	if s.last:
		out.append([I18n.text("camp.at.%s" % s.last), NOTE, -1.0, 0])
	if s.post:
		out.append([I18n.text("war.post"), NOTE, -1.0, 0])
	if s.nest:
		out.append([I18n.text("war.nest"), NOTE, -1.0, 0])
	if s.sign:
		out.append([I18n.text("war.sign.%s" % s.sign), NOTE, -1.0, 0])
	if s.belief:
		out.append([I18n.text("job.belief.%s" % s.belief, {"t": Sectors.minutes(all.left(s.belief_until))}), NOTE, -1.0, 0, &"sound"])
	if s.st == "free" and left > 0.0:
		out.append([I18n.text("war.calm", {"t": Sectors.minutes(left)}), Glyphs.CREAM, -1.0, 0])
	if all.is_safe(s):
		out.append([I18n.text("war.safe"), Glyphs.CREAM, -1.0, 0])
	elif s.ours() and s.safe_at >= 0:
		out.append([I18n.text("war.safeIn", {"t": Sectors.span(all.left(s.safe_at))}), Glyphs.CREAM, -1.0, 0])
	elif s.st == "free" and s.safe_at == Sectors.NEVER:
		out.append([I18n.text("war.cut"), NOTE, -1.0, 0])
		if s.via:
			var names := s.via.filter(func(id: String) -> bool: return all.rows.has(id)).map(func(id: String) -> String: return all.rows[id].name)
			out.append([I18n.text("war.via", {"names": ", ".join(names)}), NOTE, -1.0, 0])
	if all.gifts:
		var now := s.st == "free"
		if not now:
			out.append([I18n.text("war.whenFree"), Glyphs.BRASS, -1.0, 0])
		for g: String in ["crate", "back"] + s.gives:
			out.append([I18n.text("war.gift.%s" % g), Color(Glyphs.CREAM, 1.0 if now else 0.6), -1.0, 0, GIFTS[g]])
	elif s.gives:
		out.append([gives(s.gives), Glyphs.CREAM, -1.0, 0])
	if s.st == "threatened" and all.looked_out(s):
		out.append([I18n.text("war.lookout"), Glyphs.CREAM, -1.0, 0, GIFTS.lookout])
	var way := Sectors.travel(own, s)
	out.append(["%s · %s · %s" % [WorldMap.metres(way.far), I18n.text("war.walk", {"t": Sectors.minutes(way.walk)}), I18n.text("war.drive", {"t": Sectors.minutes(way.drive)})], Glyphs.BRASS, -1.0, 0])
	if s.st == "threatened" and way.walk > left:
		out.append([I18n.text("war.late" if way.drive > left else "war.lateWalk"), NOTE, -1.0, 0])
	if s.st in ["threatened", "assault"]:
		out.append([I18n.text("war.source", {"name": all.rows[s.src].name}) if all.rows.has(s.src) else I18n.text("war.outside"), NOTE, -1.0, 0])
	elif s.st == "held":
		var why := all.barred(s)
		out.append([I18n.text("war.%s" % (why if why else "weak" if s.weak else "take")), NOTE, -1.0, 0])
	return out


static func gives(list: Array) -> String:
	return I18n.text("war.gives", {"what": ", ".join(list.map(func(g: String) -> String: return I18n.text("war.give.%s" % g)))})


## The card of `s` beside the cursor, null = none; `own` = the player in game metres, `area` = the window.
func show_sector(s: Sectors.Sector, own: Vector2, cursor: Vector2, area: Vector2) -> void:
	visible = s != null
	if s == null:
		return
	var rows := content(sectors, s, own)
	var key := str(s.name, s.st, s.by, rows, Options.opts.palette, Options.opts.freeColor, Options.opts.heldColor)
	if key != _seen:
		_seen = key
		_fill(s, rows)
		reset_size()
	size = get_combined_minimum_size()      # a text that breaks knows its height only after its width
	scale = Vector2.ONE * maxf(1.0, zoom)
	var side := size * scale
	var at := cursor + Vector2(26, 22)
	if at.x + side.x > area.x - 10.0:
		at.x = cursor.x - 26.0 - side.x
	if at.y + side.y > area.y - 60.0:
		at.y = cursor.y - 22.0 - side.y
	position = at.clamp(TOP * zoom, (area - side - Vector2(10, 60)).max(TOP * zoom))


func _fill(s: Sectors.Sector, rows: Array[Array]) -> void:
	for n in _box.get_children():
		_box.remove_child(n)
		n.queue_free()
	lines = [s.name]
	var head := HBoxContainer.new()
	head.mouse_filter = MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 9)
	var sign := Control.new()
	sign.mouse_filter = MOUSE_FILTER_IGNORE
	sign.custom_minimum_size = Vector2(28, 28)
	sign.draw.connect(func() -> void: FrontSigns.sign(sign, s.st, Vector2(14, 14), 11.0, s.defence, false, sectors.is_safe(s)))
	head.add_child(sign)
	var title := _text(s.name, 22, 800, Glyphs.CREAM)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	if s.by > 0:
		var people := Glyphs.icon("people", 22)
		head.add_child(people)
		head.add_child(_text(str(s.by), 20, 800, Glyphs.CREAM, false))
		lines.append(str(s.by))
	_box.add_child(head)
	for r in rows:
		lines.append(r[0])
		if r[2] < 0.0 and r.size() < 5:
			_box.add_child(_text(r[0], 18, 600, r[1]))
			continue
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		if r.size() > 4:
			row.add_theme_constant_override("separation", 9)
			var pic := Glyphs.icon(r[4], 24)
			pic.alpha = r[1].a
			row.add_child(pic)
			var gift := _text(r[0], 18, 600, r[1])
			gift.custom_minimum_size.x = WIDE - 33.0
			row.add_child(gift)
			_box.add_child(row)
			continue
		var word := _text(r[0], 18, 600, r[1], false)
		word.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(word)
		var bar := Control.new()
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.custom_minimum_size = Vector2(130, 10)
		bar.size_flags_vertical = SIZE_SHRINK_CENTER
		bar.draw.connect(func() -> void:
			var n: int = r[3]
			var wide := (130.0 - 4.0 * (n - 1)) / n
			for i in n:
				var box := Rect2(i * (wide + 4.0), 0, wide, 10)
				bar.draw_rect(box, Color(1, 1, 1, 0.16))
				bar.draw_rect(Rect2(box.position, Vector2(wide * clampf(r[2] * n - i, 0.0, 1.0), 10)), Glyphs.CREAM))
		row.add_child(bar)
		_box.add_child(row)


func _text(text: String, px: int, weight: int, color: Color, breaks := true) -> Label:
	var n := Glyphs.label(text, px, weight, color)
	n.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if breaks:
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.custom_minimum_size.x = WIDE if weight == 600 else 200.0
	return n
