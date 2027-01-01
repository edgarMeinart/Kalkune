extends RefCounted
## The line of the files after the first picture (Files.turn).

var t: Object
var _done: Array[StringName] = []


func _take(files: Node, title: StringName) -> void:
	await files.turn(title)
	_done.append(title)
	await (t as SceneTree).process_frame
	if title == &"sounds":
		files.pass_on(title)
		await (t as SceneTree).create_timer(0.8).timeout
		(t as Object).check(not files.is_whole() and _done.size() > 4, "the others go on beside the sounds, and the join waits for them")
	files.over(title)


func test_the_files_come_in_order_and_rest_in_a_fight() -> bool:
	var tree: SceneTree = t
	var files: Node = load("res://core/files.gd").new()
	tree.root.add_child(files)
	files.waits = true
	var fight := [true]
	files.fights = func() -> bool: return fight[0]
	# asked for in the wrong order, as the modules do it
	for title: StringName in [&"soil", &"gear", &"rigs", &"guns", &"gear", &"sounds", &"zombies", &"rigs", &"bodies", &"btr", &"city", &"trees"]:
		_take(files, title)
	for i in 5:
		await tree.process_frame
	t.equal(_done, [] as Array[StringName], "nothing comes before the line is open")
	t.check(not files.is_whole(), "he does not join yet")
	files.open_line()
	await tree.create_timer(2.0).timeout
	t.equal(_done, [&"sounds", &"zombies", &"bodies", &"guns", &"trees", &"btr", &"gear", &"gear", &"city", &"rigs", &"rigs"] as Array[StringName], "what the join and the horde need, also in a fight")
	t.check(files.is_whole(), "he joins")
	fight[0] = false
	await tree.create_timer(1.2).timeout
	t.equal(_done.slice(11), [&"soil"] as Array[StringName], "the rest, when the fight is over")
	files.waits = false
	files.queue_free()
	return true
