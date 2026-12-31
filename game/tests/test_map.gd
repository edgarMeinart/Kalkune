extends RefCounted
## The place texts and the plans against the functions of the old game (tools/places_fixture.mjs).

var t: Object


static func places() -> Places:
	var read := func(name: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/%s" % name))
	return Places.new(read.call("k16_meta.json"), read.call("kvartal.json"), read.call("town_meta.json"))


func test_place_texts_and_levels_are_those_of_the_old_game() -> bool:
	var p := places()
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/places.json"))
	t.check(rows.size() >= 200, "enough points: %d" % rows.size())
	for l: String in ["en", "lv", "ru"]:
		I18n.language = l
		for r: Dictionary in rows:
			var got := p.where(r.x, r.z, r.feet)
			t.check(got == r.texts[l], "%s at %s, %s, %s: %s, not %s" % [l, r.x, r.z, r.feet, got, r.texts[l]])
	I18n.language = "en"
	for r: Dictionary in rows:
		t.equal([Places.level_16(r.feet), p.level_18(r.feet), p.level_14(r.x, r.z, r.feet)], r.levels, "levels at the height %s" % r.feet)
		t.equal(p.house_at(r.x, r.z, r.feet), r.house, "the plan at %s, %s, %s" % [r.x, r.z, r.feet])
	return true


## A canvas draws a texture that is gone as a white square: what the minimap shows stays in the memory.
func test_minimap_keeps_the_tiles_that_it_shows() -> bool:
	var map := WorldMap.new()
	map.visible = false
	var ground := Control.new()
	t.root.add_child(map)
	t.root.add_child(ground)
	var add := func(key: Vector3i) -> WeakRef:
		var tile := WorldMap.Tile.new()
		tile.texture = ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGBA8))
		map._tiles[key] = tile
		return weakref(tile.texture)
	var stand_in: WeakRef = add.call(Vector3i(0, 0, 0))      # the oldest one, under tiles that are not there yet
	for i in 20:
		add.call(Vector3i(WorldMap.LEAST_LEVEL, i, 0))
	for i in WorldMap.KEEP_CLOSED:
		add.call(Vector3i(1, 100 + i, 0))
	map.me = Vector3(100, 0, 100)
	ground.draw.connect(func() -> void: map.draw_mini(ground, 432.0, 130.0, func(_on: CanvasItem, _s: float) -> void: pass))
	ground.queue_redraw()
	await t.process_frame
	await t.process_frame
	t.check(stand_in.get_ref() != null, "the tile under the player is alive after the picture")
	t.check(map._tiles.size() <= WorldMap.KEEP_CLOSED, "the others go: %d" % map._tiles.size())
	map.free()
	ground.free()
	return true


## Without a page the names of the map come from the code of the page in a process of Bun, and a tile comes as records of
## triangles (web/src/map/pen.js). A run without a window draws none of them.
func test_the_map_without_a_page_has_its_names_and_the_records_of_a_tile() -> bool:
	var map := WorldMap.new()
	map.visible = false
	t.root.add_child(map)
	await map.setup(places())
	t.check(map.ready_to_draw and not map.failed, "the answer to `init` came")
	t.equal((map._data.fence as Array).size(), 6, "the corners of the fence")
	var names: Array = (map._data.places as Array).map(func(p: Dictionary) -> String: return p.name)
	t.check(names.has("Randene") and names.has("Kalkūni") and not names.has("Celtnieks"), "the places inside the fence: %s" % [names])
	t.check((map._data.streets as Array).size() > 100, "the names of the streets: %d" % (map._data.streets as Array).size())
	t.check((map._data.waters as Array).any(func(w: Dictionary) -> bool: return w.name == "Mičurinieša ezers" and w.room > 50.0), "the lake has its name at a wide place")
	t.equal((map._data.spots as Array).size(), 1, "the sands")
	t.check(map.houses.size() >= 7, "the houses of the game: %d" % map.houses.size())
	t.check(map._tiles.is_empty() and map._asked.is_empty(), "without a graphics card no tile is asked")
	# the tile of the site, 2 px for a metre
	var bytes := await map._ground.records({"op": "tile", "L": 1, "i": 0, "k": 0, "n": WorldMap.TILE, "ratio": 1.0})
	var count := {MapGround.PIXELS: 0, MapGround.DRAWING: 0, MapGround.MESH: 0, MapGround.GROUP: 0}
	var vertices := 0
	var at := 0
	while at + 24 <= bytes.size() and count.has(bytes.decode_u32(at)):
		var kind := bytes.decode_u32(at)
		count[kind] += 1
		if kind in [MapGround.MESH, MapGround.GROUP]:
			vertices += bytes.decode_u32(at + 16)
			t.check(count[MapGround.MESH] + count[MapGround.GROUP] > 1 or count[MapGround.PIXELS] >= 4, "the pictures come before the first triangle")
		at += 8 + bytes.decode_u32(at + 4)
	t.equal(at, bytes.size(), "the records fill the answer")
	t.check(count[MapGround.PIXELS] >= 4 and count[MapGround.DRAWING] >= 1, "the relief, its light, the fog, the paper; the crowns of the wood: %s" % [count])
	t.check(count[MapGround.MESH] >= 5 and vertices > 5000, "the triangles of the tile: %s, %d vertices" % [count, vertices])
	t.check(DirAccess.get_files_at(map._ground._room).is_empty(), "the file of the answer is gone")
	# the process ends with a question in it: a new one gets `init` again by itself, and the pictures come again with the next tile
	var news := [0]
	map._ground._helper.again.connect(func() -> void: news[0] += 1)
	var question := {"op": "tile", "L": 1, "i": 0, "k": 0, "n": WorldMap.TILE, "ratio": 1.0}
	var lost: Array = []
	var ask := func() -> void: lost.append(await map._ground.records(question))
	ask.call()
	OS.execute("kill", ["-9", str(map._ground._helper._pipe.pid)])
	while lost.is_empty():
		await t.process_frame
	t.check(lost[0].is_empty() and news[0] == 1 and map._ground._helper.alive(), "the question of the old process has no answer, a new process runs: %d bytes, %d" % [lost[0].size(), news[0]])
	var again := await map._ground.records(question)
	t.check(again.size() == bytes.size() and again.decode_u32(0) == MapGround.PIXELS, "it gives the same tile with its pictures: %d and %d bytes" % [again.size(), bytes.size()])
	var room: String = map._ground._room
	map.free()
	t.check(not DirAccess.dir_exists_absolute(room), "and its directory goes with the map")
	return true


func test_the_letters_of_the_first_look_come_in_small_parts_and_each_once() -> bool:
	var letters := MapLetters.new()
	t.root.add_child(letters)
	letters.order("Tirgonu iela", Glyphs.font(), 17, 4)
	t.equal(letters.left(), 1, "10 letters are one part")
	letters.order("Tirgonu gatve", Glyphs.font(), 17, 4)
	t.equal(letters._jobs[1][3], "tv", "a second name brings only what is new")
	letters.order("Tirgonu iela", Glyphs.font(), 15, 4)
	t.equal(letters.left(), 3, "another size is another picture of each letter")
	letters.order("ABCDEFGHIJKLMNOPQRSTUVWXYZ", Glyphs.font(800), 18, 5)
	t.equal(letters.left(), 6, "26 letters are 3 parts")
	for i in 20:
		await t.process_frame
	t.equal([letters.left(), letters.is_processing()], [0, false], "after some frames nothing is left to do")
	letters.queue_free()
	return true
