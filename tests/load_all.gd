extends SceneTree
## Headless check: loads every script and scene in the project so that parse
## errors and broken references show up without opening the editor.
## Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/load_all.gd

const FOLDERS := ["res://scripts", "res://scenes"]


func _init() -> void:
	# Autoloads (GameState, AudioManager...) only exist once the tree is running,
	# and scripts that use them won't compile before that. Wait one frame.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var failures := 0
	var count := 0
	for folder in FOLDERS:
		for path in _files(folder):
			if not (path.ends_with(".gd") or path.ends_with(".tscn")):
				continue
			count += 1
			var resource := load(path)
			if resource == null:
				failures += 1
				printerr("FAILED to load: ", path)
			elif resource is Script and not (resource as Script).can_instantiate():
				failures += 1
				printerr("FAILED to compile: ", path)
			elif resource is PackedScene and not (resource as PackedScene).can_instantiate():
				failures += 1
				printerr("FAILED to instantiate: ", path)
	print("load_all: %d files, %d failures" % [count, failures])
	quit(1 if failures > 0 else 0)


func _files(folder: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(folder)
	if dir == null:
		return found
	for file in dir.get_files():
		found.append(folder.path_join(file))
	for sub in dir.get_directories():
		found.append_array(_files(folder.path_join(sub)))
	return found
