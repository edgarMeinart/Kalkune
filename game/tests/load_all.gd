extends SceneTree
## Compiles the scripts of some directories with the autoloads there: `… --script res://tests/load_all.gd -- life tests`. Faults are in the log.


func _initialize() -> void:
	await process_frame
	for title in OS.get_cmdline_user_args():
		for file in DirAccess.get_files_at("res://%s" % title):
			if file.ends_with(".gd"):
				load("res://%s/%s" % [title, file])
	quit()
