extends RefCounted
## The player walks through the real house 16.

var t: Object
var _site: Site
var _player: Player


func _start() -> void:
	if _site:
		return
	var tree: SceneTree = t
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	var kv: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json"))
	_site = Site.new()
	tree.root.add_child(_site)
	await _site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_player.add_child(camera)
	tree.root.add_child(_player)
	_player.ladders = Player.ladders_of(meta, kv)
	_player.site = _site


func _run(seconds: float, held: Array[StringName] = []) -> void:
	for k in held:
		_player.keys[k] = true
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame
	_player.keys.clear()


func test_doors_have_the_numbers_of_the_server() -> bool:
	await _start()
	var count := [0, 0, 0, 0, 0, 0, 0, 0]
	for d in _site.doors:
		count[d.house] += 1
	t.equal(count, [444, 370, 444, 358, 4, 8, 233, 435], "doors of each house")
	return true


func test_player_stands_in_the_yard_and_walks() -> bool:
	await _start()
	_player.place(Vector3(24, -0.5, -9), PI)
	await _run(1.0)
	t.check(absf(_player.position.y + 0.96) < 0.15, "feet on the street level: %.3f" % _player.position.y)
	var from := _player.position
	_player.yaw = PI / 2.0
	await _run(2.0, [&"forward"])
	var way := from.x - _player.position.x
	t.check(way > 4.5 and way < 6.0, "2 s of walking to the west: %.2f m" % way)
	return true


func test_floors_carry_and_walls_stop() -> bool:
	await _start()
	for floor_y: float in [0.0, 2.8, 5.6, 8.4, 11.2]:
		_player.place(Vector3(8.0, floor_y + 0.3, 4.2), 0.0)
		await _run(0.8)
		t.check(absf(_player.position.y - floor_y) < 0.06, "landing at %.1f: %.3f" % [floor_y, _player.position.y])
	_player.place(Vector3(24, -0.9, -1.2), PI)
	_player.place(Vector3(20.5, -0.9, -1.5), PI)
	await _run(2.0, [&"forward", &"sprint"])
	t.check(_player.position.z < 0.0, "the entrance facade stops a runner: z %.2f" % _player.position.z)
	return true


func test_a_closed_door_stops_and_an_open_one_lets_through() -> bool:
	await _start()
	# the flat door nearest to the landing of section A, 2nd floor
	var landing := Vector3(8.0, 2.8, 4.2)
	var index := -1
	for d in _site.doors:
		if d.house == 0 and d.kind != "hatch" and absf(d.closed.origin.y - 2.8) < 0.1 and absf(d.closed.origin.z - 4.9) < 0.05 and absf(d.closed.origin.x - 8.0) < 1.0:
			index = d.index
	t.check(index >= 0, "a door straight ahead of the landing")
	landing.x = (_site.doors[index].closed * _site.doors[index].box.get_center()).x
	_player.place(landing + Vector3(0, 0.05, 0), PI)
	await _run(0.5)
	await _run(1.5, [&"forward"])
	t.check(_player.position.z < 5.0, "closed: z %.2f" % _player.position.z)
	_player.place(landing + Vector3(0, 0.05, 0), PI)
	await _run(0.3)
	_site.use(index, _player.position + Vector3(0, 1.6, 0))
	await _run(1.0)
	t.check(absf(_site.doors[index].angle) > 1.2, "the leaf is open: %.2f" % _site.doors[index].angle)
	await _run(1.5, [&"forward"])
	t.check(_player.position.z > 5.3, "open: z %.2f" % _player.position.z)
	_site.turn(index, 0.0, true)
	return true


func test_ladder_leads_through_the_hatch_to_the_attic() -> bool:
	await _start()
	var hatch := -1
	for d in _site.doors:
		if d.house == 0 and d.kind == "hatch" and absf(d.closed.origin.y - 14.0) < 0.2 and d.closed.origin.x < 16.0:
			hatch = d.index
	_site.turn(hatch, _site.doors[hatch].open_angle, true)
	_player.place(Vector3(9.07, 11.25, 4.3), 0.0)
	await _run(8.0, [&"forward"])
	t.check(_player.position.y > 13.9, "in the attic: %.2f" % _player.position.y)
	_site.turn(hatch, 0.0, true)
	_player.place(Vector3(9.07, 11.25, 4.3), 0.0)
	await _run(8.0, [&"forward"])
	t.check(_player.position.y < 13.0, "a closed lid stops the climber: %.2f" % _player.position.y)
	return true


func test_the_flight_leads_into_the_basement_of_house_14() -> bool:
	await _start()
	for z: float in [-57.3, -41.33, -25.34]:
		_player.place(Vector3(-5.0, -0.8, z), -PI / 2.0)
		await _run(2.2, [&"forward"])
		t.check(absf(_player.position.y + 3.48) < 0.1, "at the foot: %s" % _player.position)
		_player.place(Vector3(-1.6, -3.45, z), 0.0)
		await _run(1.0, [&"forward"])
		_player.yaw = PI / 2.0
		await _run(1.0, [&"forward"])
		t.check(_player.position.x < -2.3 and _player.position.z < z - 0.9, "round the rail into the room: %s" % _player.position)
	return true


func test_a_standing_player_goes_down_into_the_shelter() -> bool:
	await _start()
	for i: int in [2011, 2013]:
		_site.turn(i, _site.doors[i].open_angle, true)
	_player.place(Vector3(39.1, -7.0, -344.2), 0.0)
	await _run(3.0, [&"forward"])
	t.check(_player.position.z < -348.5 and absf(_player.position.y + 9.09) < 0.1, "through the door at the foot: %s" % _player.position)
	return true


func test_crouch_and_prone_change_the_height() -> bool:
	await _start()
	_player.place(Vector3(24, -0.9, -9), PI)
	await _run(0.5)
	await _run(0.5, [&"crouch"])
	t.check(_player._capsule.height < 1.0 or not _player.crouched, "crouched")
	_player.toggle_prone()
	await _run(0.3)
	t.check(_player.prone and absf(_player.position.y + 0.96) < 0.2, "lies on the ground")
	_player.toggle_prone()
	t.check(not _player.prone, "stands again")
	return true


func test_the_quarter_has_the_pictures_of_its_walls_and_roofs() -> bool:
	await _start()
	for title: String in ["k16_kv_sheet_grey", "k16_kv_slate", "k16_kv_plaster_white", "k16_kv_brick_red", "k16_kv_brick_white", "k16_kv_felt", "k16_kv_concrete"]:
		var picture: Texture2D = _site.material(title, Site.QUARTER).get_shader_parameter("albedo_map")
		t.check(picture != null and picture.get_width() > 16, "%s has the picture of the material that it shares" % title)
	return true


func test_the_meshes_know_their_house() -> bool:
	await _start()
	var found: Dictionary[int, bool] = {}
	for node in _site.get_children():
		if node.has_meta(&"part"):
			found[Occlusion.house_of(node.get_meta(&"part"))] = true
	var houses := found.keys()
	houses.sort()
	t.equal(houses, [-1, 0, 1, 2, 3, 4, 5, 6, 7], "the houses of the keys")
	return true


## A Mac gives a program 16 textures, and the engine has the depth of the picture in unit 9. A pane with 10 textures took that unit, and the
## smoke behind it had straight cuts (tests/texture_units.gd; the page hides the fault, a run without a page cannot).
func test_a_pane_leaves_the_unit_of_the_depth() -> bool:
	await _start()
	var units: Script = load("res://tests/texture_units.gd")
	var most := {true: 0, false: 0}      # of the materials that are drawn after the opaque things, and of the others
	for m in _site.materials():
		var row: Dictionary = units.count(m.shader.code)
		most[row.transparent] = maxi(most[row.transparent], row.textures)
		if row.transparent and row.textures > units.MOST:
			t.check(false, "%s has %d textures" % [m.resource_name, row.textures])
	t.check(most[true] > 4 and most[true] <= units.MOST, "the panes: %d textures at most" % most[true])
	t.equal(most[false], 10, "the count sees the textures of the included files: a wall has 10")
	var code := "shader_type spatial;\n#define A\n#ifdef A\nuniform sampler2D a;\n#else\nuniform sampler2D b;\nuniform sampler2D c;\n#endif\n#if defined(B) || !defined(A)\nuniform sampler2D d[4];\n#elif defined(A)\nglobal uniform sampler2DArray e; // uniform sampler2D f;\n#endif\nuniform sampler2D g : hint_depth_texture;\nvoid fragment() { ALBEDO = vec3(1.0); }\n"
	t.equal(units.count(code), {"spatial": true, "textures": 2, "depth": true, "transparent": true}, "the lines of #if, a comment, and a picture of the engine")
	return true


## A card of the willow ends where its strand ends (web/src/site.js, `strands`). No mip level has a leaf outside of that part: a far crown
## would lose it. The shader gives more alpha for each level.
func test_no_leaf_of_the_willow_is_outside_its_card() -> bool:
	await _start()
	var m: Dictionary = _site._sources["k16_pond_willow"]
	var image := (_site._textures[int(m.map.image)] as ImageTexture).get_image()
	image.decompress()
	var parts: Array[Rect2] = []
	var line := RegEx.create_from_string("STRANDS = (\\[\\[.*\\]\\]);").search(FileAccess.get_file_as_string("res://../web/src/site.js"))
	for r: Array in JSON.parse_string(line.get_string(1)):
		parts.append(Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]))
	var lost := 0
	var leaves := 0
	for level in 5:
		var step := 1 << level
		var small := image.duplicate() as Image
		if level:
			small = Image.create_from_data(image.get_width() >> level, image.get_height() >> level, false, image.get_format(), image.get_data().slice(image.get_mipmap_offset(level), image.get_mipmap_offset(level + 1)))
		for y in small.get_height():
			for x in small.get_width():
				if small.get_pixel(x, y).a * (1.0 + level * 0.22) >= m.cutoff:
					leaves += 1
					var at := Vector2((x + 0.5) * step, (y + 0.5) * step)
					if not parts[int(at.x) / 256].has_point(at - Vector2(int(at.x) / 256 * 256, 0)):
						lost += 1
	t.check(leaves > 100000 and lost == 0, "%d of %d texels with a leaf are outside" % [lost, leaves])
	var cards := 0
	for node in _site.get_children():
		if node is MeshInstance3D and node.material_override and node.material_override.resource_name == "k16_pond_willow":
			var a: Array = node.mesh.surface_get_arrays(0)
			t.equal((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 2 * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "one face for both sides")
			cards += a[Mesh.ARRAY_INDEX].size() / 12
	t.equal(cards, 12478, "cards of the willows")
	return true


## What has no part as large as a pixel is not drawn from afar (`farForm` of web/src/site.js), but a sight shows it.
func test_small_things_end_far_away_and_a_sight_shows_them() -> bool:
	await _start()
	var ends := {}
	for node in _site.get_children():
		if node is MeshInstance3D and node.visibility_range_end > 0.0:
			ends[node] = node.visibility_range_end
	var small := ends.keys().filter(func(n: MeshInstance3D) -> bool: return ends[n] == Site.SMALL_FAR)
	t.check(small.size() > 50, "%d meshes of small things" % small.size())
	t.check(small.all(func(n: MeshInstance3D) -> bool: return n.material_override.resource_name != "k16_wt_beacon"), "the red lamp of the water tower stays")
	_site.set_sight(true)
	t.check(ends.keys().all(func(n: MeshInstance3D) -> bool: return n.visibility_range_end == 0.0), "a sight that magnifies shows all")
	_site.set_sight(false)
	t.check(ends.keys().all(func(n: MeshInstance3D) -> bool: return n.visibility_range_end == ends[n]), "and then they end where they did")
	return true
