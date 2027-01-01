extends SceneTree
## Pictures of the effects and of the weather, always from the same places and with the same random numbers: before and after a change.
## `XDG_DATA_HOME=<dir> godot --path game --resolution 1280x720 --script res://tests/fx_look.gd -- <job.json> <directory>`, with a window.
## The job: [{name, hour, weather, at: [x, y, z] (feet), yaw, pitch, run: [code…], shots: [s…], wait: s, graphics: {}}]. `code` is an
## expression with `world`, `fx`, `eye`, `way`, `right`, `hit` (what stands before the eye: position, normal, surface) and `me` (this script).

var world: World
var _out: String


func _initialize() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var job: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	_out = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	world = await load("res://tests/app.gd").open(self)
	world.module(&"hud")._layer.visible = false
	world.module(&"map")._hud.visible = false
	if world.module(&"fx") == null or world.module(&"fx").marks == null or root.get_node("Files").sign:
		push_error("fx_look: the game did not start: a fault in fx, or a file that is missing (tools/models.mjs pull and native)")
		quit(1)
		return
	await _wait(12.0)
	for node: VisualInstance3D in world.module(&"weapons").hands.find_children("*", "VisualInstance3D", true, false):
		node.layers = 0
	for one: Dictionary in job:
		await _show(one)
	quit()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _show(one: Dictionary) -> void:
	var fx := world.module(&"fx")
	var environment := world.module(&"environment")
	fx.clear()
	environment.set_graphics(one.get("graphics", {}))
	environment.set_env({"hour": one.get("hour", 13.0), "rate": 0.0, "weather": one.get("weather", "cloudy")}, true)
	var player := world.player
	player.flies = true
	var at: Array = one.at
	player.place(Vector3(at[0], at[1], at[2]), one.yaw)
	player.pitch = one.get("pitch", 0.0)
	await _wait(one.get("wait", 2.5))
	seed(16)
	var eye := player.camera.global_position
	var way := -player.camera.global_basis.z
	var hit := world.ray(eye, eye + way * 60.0)
	print("look: %s: eye %s, sees %s at %s" % [one.name, eye, hit.get("surface", "nothing"), hit.get("position", Vector3.ZERO)])
	print("look: in the air: %s" % fx.air.told())
	var clock := 0.0
	for code: String in one.get("run", []):
		var e := Expression.new()
		var err := e.parse(code, ["world", "fx", "eye", "way", "right", "hit", "me"])
		if err == OK:
			e.execute([world, fx, eye, way, player.camera.global_basis.x, hit, self], null, false)
		if err != OK or e.has_execute_failed():
			push_error("%s: %s: %s" % [one.name, code, e.get_error_text()])
	for t: float in one.get("shots", [0.0]):
		while clock < t:
			await process_frame
			clock += root.get_process_delta_time()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s-%.2f.png" % [_out, one.name, t])


## `surface` is hit `n` times round the middle of the view, `side` m beside it.
func shots(surface: String, side: float, n := 3) -> void:
	var camera := world.player.camera
	for i in n:
		var from := camera.global_position
		var to := from - camera.global_basis.z * 3.0 + camera.global_basis.x * (side + randf_range(-0.12, 0.12)) + camera.global_basis.y * randf_range(-0.15, 0.15)
		var hit := world.ray(from, from + from.direction_to(to) * 30.0)
		if hit:
			world.module(&"fx").impact(hit.position, hit.normal, surface, 1, from.direction_to(to))


## A whole blast, with its light and its hole, as the server tells it.
func blast(at: Vector3, kind: String, way: Vector3, hole: float, crater: float) -> void:
	world.module(&"weapons")._blast({"p": [at.x, at.y, at.z], "hole": hole, "crater": crater}, kind, way, false)


## A patch of burning fuel on the ground at `at`, for a minute.
func fire(at: Vector3) -> void:
	world.module(&"fire").take({"t": "burn", "p": [[1, at.x, at.y, at.z, 60.0], [2, at.x + 1.0, at.y, at.z + 0.4, 60.0]]})
