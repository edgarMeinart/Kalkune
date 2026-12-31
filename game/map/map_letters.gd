class_name MapLetters
extends Control
## The engine draws each letter of a font, a size and an edge once, 0.07 ms for each. The first look at the map needed 500 of them in one frame, 37 ms. So this writes
## them before, some in a frame, at a place that nobody sees.

const PART := 12             ## letters in a frame, each with its edge
const AWAY := Vector2(-4000, -4000)

var _jobs: Array[Array] = []      ## [font, size, edge, letters, pixels of the screen for a px (0 = as the window has it)]
var _forms := {}                  ## what is ordered: "font|size|edge|pixels" -> {letter: true}


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	position = AWAY
	set_process(false)


## The letters of `text` that are not ordered yet.
func order(text: String, font: Font, px: int, edge: int, over := 0.0) -> void:
	var key := "%d|%d|%d|%.3f" % [font.get_instance_id(), px, edge, over]
	var had: Dictionary = _forms.get_or_add(key, {})
	var new := ""
	for letter in text:
		if letter != " " and letter != "\n" and not had.has(letter):
			had[letter] = true
			new += letter
	for i in range(0, new.length(), PART):
		_jobs.append([font, px, edge, new.substr(i, PART), over])
	set_process(not _jobs.is_empty())


## The texts of all labels under `box`, also of those that do not show.
func order_labels(box: Node) -> void:
	for n: Label in box.find_children("*", "Label", true, false):
		order(n.text.to_upper() if n.uppercase else n.text, n.get_theme_font(&"font"), n.get_theme_font_size(&"font_size"), n.get_theme_constant(&"outline_size"))
	for n: RichTextLabel in box.find_children("*", "RichTextLabel", true, false):
		for kind: String in ["normal", "bold"]:
			order(n.get_parsed_text(), n.get_theme_font(kind + "_font"), n.get_theme_font_size(kind + "_font_size"), n.get_theme_constant(&"outline_size"))


## Forgets all: another language or another size of the window.
func clear() -> void:
	_jobs.clear()
	_forms.clear()


func left() -> int:
	return _jobs.size()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if _jobs.is_empty():
		set_process(false)
		return
	var job: Array = _jobs.pop_front()
	if job[2] > 0:
		draw_string_outline(job[0], Vector2.ZERO, job[3], HORIZONTAL_ALIGNMENT_LEFT, -1, job[1], job[2], Color.WHITE, TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, job[4])
	draw_string(job[0], Vector2.ZERO, job[3], HORIZONTAL_ALIGNMENT_LEFT, -1, job[1], Color.WHITE, TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, job[4])
