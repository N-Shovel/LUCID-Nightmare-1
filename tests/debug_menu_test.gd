extends SceneTree
## Headless checks for the F1 menu's restart / jump / teleport buttons. Run from
## the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -s res://tests/debug_menu_test.gd

var _failures := 0
# Autoloads by path: a SceneTree script compiles before they exist.
var _gs: Node
var _loading: Node


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok    ", description)
	else:
		_failures += 1
		printerr("  FAIL  ", description)


## Waits for a NEW scene (a restart reloads the same area).
func _wait_for_area(area_id: String) -> Node:
	var old := current_scene
	for i in 900:
		await physics_frame
		if not _loading.is_busy() and current_scene != null and current_scene != old \
				and _gs.current_area == area_id \
				and current_scene.scene_file_path == String(_gs.get_area(area_id)["scene"]):
			break
	for i in 5:
		await physics_frame
	return current_scene


func _run() -> void:
	_gs = root.get_node("GameState")
	_loading = root.get_node("LoadingScreen")
	var menu: Node = root.get_node("DebugMenu")
	_gs.debug_skip_cutscenes = true

	print("Jump to an area:")
	_gs.set_flag("1-2:sighting")
	menu.jump_to("1-2")
	var area := await _wait_for_area("1-2")
	_check(not paused, "the game is unpaused")
	_check(area.scene_file_path.ends_with("area_1_2.tscn"), "1-2 is loaded")
	_check(not _gs.has_flag("1-2:sighting"), "its story flags are cleared")

	print("Teleport to a checkpoint:")
	menu.open()
	_check(paused, "opening the menu pauses")
	var checkpoints := get_nodes_in_group("checkpoint")
	_check(checkpoints.size() > 1, "the menu sees this area's checkpoints (%d)" % checkpoints.size())
	var target := checkpoints[-1] as Node3D
	var target_position := target.global_position
	menu._teleport(target)
	var player := area.get_tree().get_first_node_in_group("player") as Node3D
	_check(player.global_position.distance_to(target.global_position) < 0.5, "Ren is at the checkpoint")
	_check(_gs.checkpoint_position.distance_to(target.global_position) < 0.5, "it is the respawn point")

	print("Restart area:")
	_gs.set_flag("1-2:sighting")
	menu.jump_to(_gs.current_area)
	area = await _wait_for_area("1-2")
	player = area.get_tree().get_first_node_in_group("player") as Node3D
	_check(player.global_position.distance_to(target_position) > 1.0, "Ren is back at the area start")
	_check(not _gs.has_flag("1-2:sighting"), "the area's story plays again")

	print("Jump to a boss phase:")
	menu.jump_to("1-boss", 2)
	area = await _wait_for_area("1-boss")
	_check(area.scene_file_path.ends_with("area_1_boss.tscn"), "the boss area is loaded")
	_check(_gs.has_flag("1-boss:intro"), "the intro is skipped for a phase jump")
	_check(_gs.debug_boss_start == 0, "the boss area used the phase")

	print("\ndebug_menu_test: %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	quit(1 if _failures else 0)
