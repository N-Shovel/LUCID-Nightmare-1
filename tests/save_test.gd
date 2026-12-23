extends SceneTree
## Headless checks for saving and the main menu's Continue: the game saves at
## checkpoints and story beats, and every area picks up correctly from a save.
## Headless runs use their own save file (see SaveManager.save_path), so the
## player's save is never touched. Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -s res://tests/save_test.gd

const MENU := "res://scenes/ui/main_menu.tscn"

var _failures := 0
# Autoloads by path: a SceneTree script compiles before they exist.
var _gs: Node
var _save: Node


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok    ", description)
	else:
		_failures += 1
		printerr("  FAIL  ", description)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _wait_for_scene(path: String) -> Node:
	for i in 300:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == path:
			break
	await _frames(5)
	return current_scene


func _go_to(area_id: String) -> Node:
	_gs.go_to_area(area_id)
	return await _wait_for_scene(_gs.get_area(area_id)["scene"])


## Leave to the main menu and forget everything, as if the game had been closed.
func _quit_to_menu() -> Node:
	_gs.go_to_main_menu()
	var menu := await _wait_for_scene(MENU)
	_gs.reset()
	return menu


## Close the game, then press Continue.
func _continue() -> Node:
	var menu := await _quit_to_menu()
	menu.continue_button.pressed.emit()
	await _frames(5)
	return current_scene


func _touch(area: Node, checkpoint: String) -> Node3D:
	var target := area.get_node(checkpoint) as Node3D
	area.player.global_position = target.global_position
	area.player._fall_start_y = target.global_position.y
	await _frames(10)
	return target


func _run() -> void:
	_gs = root.get_node("GameState")
	_save = root.get_node("SaveManager")
	_check(_save.save_path != "user://save.json", "tests don't use the player's save file")
	_save.save_path = "user://save_test.json"  # so tests can run side by side
	_erase()

	for test: Callable in [_test_menu_without_save, _test_round_trip, _test_bad_files, _test_new_game_asks_first,
			_test_area_1_1, _test_area_1_2, _test_area_1_3, _test_boss,
			_test_leaving_safely, _test_leaving_while_attacked, _test_leaving_while_falling, _test_falling_asleep_is_saved]:
		# A script error ends the test early, without its `return true`.
		if not await test.call():
			_check(false, "%s ran to the end" % test.get_method())

	_erase()
	await load("res://tests/audio_cleanup.gd").drain(self)
	print("\nsave_test: %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	quit(1 if _failures else 0)


func _erase() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_save.save_path))


func _write(text: String) -> void:
	var file := FileAccess.open(_save.save_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _test_menu_without_save() -> bool:
	print("\n[Menu] No save")
	var menu := await _quit_to_menu()
	_check(not _save.has_save(), "there is no save yet")
	_check(menu.continue_button.disabled, "Continue is greyed out")
	_check(not menu.info.visible, "no save line is shown")
	return true


func _test_round_trip() -> bool:
	print("\n[Save] Checkpoint, quit, Continue")
	_gs.debug_skip_cutscenes = true
	var area := await _go_to("1-3")
	_check(_save.has_save(), "arriving in an area saves")
	area.player.lucidity.value = 42.0
	_gs.set_drowsiness_floor(20.0)
	_gs.set_flag("1-2:sighting")
	_gs.collect_anchor(2)
	_gs.set_drowsiness_floor(20.0)
	var checkpoint := await _touch(area, "CheckpointL2")
	var spot := checkpoint.global_position
	var yaw := checkpoint.global_rotation.y
	_gs.collect_fragment(2)
	_gs.set_flag("not_saved")

	var menu := await _quit_to_menu()
	_check(not menu.continue_button.disabled, "Continue is available")
	_check(menu.area_label.text == "The Clock Tower Climb", "the menu names the saved area (got '%s')" % menu.area_label.text)
	_check(_gs.fragments_collected.is_empty(), "(everything was forgotten first)")
	menu.continue_button.pressed.emit()
	area = await _wait_for_scene(_gs.get_area("1-3")["scene"])
	_check(area.player.global_position.distance_to(spot) < 0.5, "Ren wakes at the checkpoint (%s)" % area.player.global_position)
	_check(absf(angle_difference(area.player.rotation.y, yaw)) < 0.01, "facing the way it faces")
	_check(_gs.checkpoint_position.is_equal_approx(spot), "it is still the respawn point")
	_check(is_equal_approx(area.player.lucidity.value, 42.0), "Lucidity is kept (%.1f)" % area.player.lucidity.value)
	_check(is_equal_approx(_gs.drowsiness_floor, 20.0), "the Drowsiness floor is kept")
	_check(_gs.fragments_collected == [2], "a fragment saves as soon as it is picked up")
	_check(_gs.anchors_collected == [2] and _gs.has_ability("echo_call"), "Anchors and their abilities are kept")
	_check(_gs.has_flag("1-2:sighting"), "story flags are kept")
	_check(not _gs.has_flag("not_saved"), "anything after the last save is not")

	area = await _go_to("1-boss")
	_check(area.player.global_position.distance_to(spot) > 1.0, "the next area starts at its own entrance")
	return true


func _test_bad_files() -> bool:
	print("\n[Save] Broken files")
	for text in ["", "{ not json", "[1, 2]", "{\"area\": \"9-9\"}", "{\"area\": 5}"]:
		_write(text)
		_check(not _save.has_save() and not _save.load_game(), "no Continue for %s" % [text if text else "an empty file"])
	_write("{\"area\": \"1-2\"}")
	_check(not _save.has_save(), "a save without a position doesn't count")

	# A scene run on its own from the editor (F6) has no area: keep the real save.
	await _go_to("1-2")
	var before := FileAccess.get_file_as_string(_save.save_path)
	_gs.current_area = ""
	_gs.set_checkpoint(Vector3.ONE)
	_check(FileAccess.get_file_as_string(_save.save_path) == before, "a checkpoint outside any area doesn't replace the save")
	return true


func _test_new_game_asks_first() -> bool:
	print("\n[Menu] New Game")
	await _go_to("1-2")
	var menu := await _quit_to_menu()
	var button: Button = menu.new_game_button
	button.grab_focus()
	button.pressed.emit()
	await _frames(5)
	_check(current_scene == menu and button.text != "NEW GAME", "with a save, the first press asks (%s)" % button.text)
	menu.settings_button.grab_focus()
	_check(button.text == "NEW GAME", "moving away cancels")
	button.grab_focus()
	button.pressed.emit()
	button.pressed.emit()
	await _frames(5)
	_check(_gs.current_area == "1-1", "a second press starts over")

	_erase()
	menu = await _quit_to_menu()
	menu.new_game_button.pressed.emit()
	await _frames(5)
	_check(_gs.current_area == "1-1", "without a save it starts at once")
	return true


func _test_area_1_1() -> bool:
	print("\n[1-1] Town Square")
	_gs.debug_skip_cutscenes = false
	_gs.reset()
	var area := await _go_to("1-1")
	area = await _continue()
	_check(area.player.is_in_cutscene(), "quitting during the opening plays it again")
	for i in 3000:
		if _gs.has_flag("1-1:opening"):
			break
		var dialogue := root.get_node("DialogueManager")
		if dialogue.is_active():
			dialogue.advance()
		await physics_frame
	area = await _continue()
	_check(not area.player.is_in_cutscene(), "once seen, the opening doesn't play again")
	_check(_gs.has_ability("lens"), "Ren has the Dream Lens")
	_check(_gs.objective == "Find the dream errors (0/3)", "the tutorial starts (got '%s')" % _gs.objective)
	await _touch(area, "CheckpointAlley")
	area = await _continue()
	_check(_gs.objective == "Head for the clock tower", "past the roof, the tutorial is over (got '%s')" % _gs.objective)
	_check(area.exit_hint.active, "Mote points at the exit")
	return true


func _test_area_1_2() -> bool:
	print("\n[1-2] The Lantern Streets")
	_gs.debug_skip_cutscenes = true
	_gs.reset()
	var area := await _go_to("1-2")
	await _touch(area, "CheckpointStreetEnd")
	area = await _continue()
	_check(area.lamplighter.visible and area.street_lanterns[0].lit, "before the sighting, the lanterns still burn")
	await _touch(area, "Triggers/Sighting")
	_check(_gs.has_flag("1-2:sighting"), "(the sighting happened)")
	_gs.debug_skip_cutscenes = false
	area = await _continue()
	await _frames(30)
	_check(not area.street_lanterns.any(func(lantern): return lantern.lit), "after it, every lantern is out")
	_check(not area.lamplighter.visible, "the Lamplighter is gone")
	_check(_gs.objective == "Cross the dark alley: move the lantern posts (hold E)", "the alley comes next (got '%s')" % _gs.objective)
	await _touch(area, "Triggers/Sighting")
	await _frames(30)
	_check(not area.player.is_in_cutscene(), "the sighting doesn't play twice")
	await _touch(area, "CheckpointAlley")
	area = await _continue()
	_check(area.post_hint.active and area.post_hint.global_position.z < area.player.global_position.z,
		"halfway down the alley, Mote points at a post further on")
	var light_zone: GDScript = load("res://scripts/systems/light_zone.gd")
	_check(light_zone.lit_zone_at(self, area.player.global_position) != null, "Ren wakes in the light of the posts already moved, safe from the Drowsers")
	var post: Node3D = area.alley_posts[1]
	post.bend.bend()
	await _frames(80)
	_check(is_equal_approx(post.position.x, 5.75), "a moved post still slides back to its nook (x %.2f)" % post.position.x)
	return true


func _test_area_1_3() -> bool:
	print("\n[1-3] The Clock Tower Climb")
	_gs.debug_skip_cutscenes = true
	_gs.reset()
	var area := await _go_to("1-3")
	await _touch(area, "CheckpointL4")
	area = await _continue()
	_check(not area.planks[0].visible, "before the puzzle, the planks are hidden")
	area._solve_puzzle()
	area = await _continue()
	_check(area.planks.all(func(plank): return plank.visible and plank.collision_layer == 1), "a solved puzzle stays solved")
	_check(_gs.objective == "Climb to the top of the tower", "the climb goes on (got '%s')" % _gs.objective)
	return true


func _test_boss() -> bool:
	print("\n[1-boss] The Lamplighter")
	_gs.debug_skip_cutscenes = true
	_gs.debug_invincible = true
	_gs.reset()
	await _go_to("1-boss")
	var area := await _continue()
	_check(area.fight.phase == 1 and area.fight.is_active(), "phase 1 starts over")
	for phase in [2, 3]:
		area.fight._win(phase - 1)
		await _frames(30)
		_check(area.fight.phase == phase, "(phase %d reached)" % phase)
		area = await _continue()
		_check(area.fight.phase == phase and area.fight.is_active(), "Continue returns to phase %d (got %d)" % [phase, area.fight.phase])
	area.fight._win(3)
	await _frames(30)
	area = await _continue()
	await _frames(60)
	_check(not area.fight.is_active() and area.clock_hint.active, "once he is beaten, the alarm clock is waiting")
	_check(not _gs.has_ability("dawnbreak"), "it still has to be taken")
	return true


## Leave with a button in the pause menu, then press Continue.
func _leave_and_continue(area: Node) -> Node:
	area.player.get_node("PauseMenu").main_menu_button.pressed.emit()
	await _wait_for_scene(MENU)
	return await _continue()


func _test_leaving_safely() -> bool:
	print("\n[Leaving] In safety")
	_gs.debug_skip_cutscenes = true
	_gs.debug_invincible = false
	_gs.reset()
	var area := await _go_to("1-2")
	_check(not area.player.is_in_danger(), "standing at the entrance is safe")
	area = await _leave_and_continue(area)
	await _frames(180)
	_check(is_zero_approx(_gs.drowsiness_floor) and not area.player._asleep, "Continue has no penalty")
	return true


func _test_leaving_while_attacked() -> bool:
	print("\n[Leaving] While attacked")
	_gs.reset()
	var area := await _go_to("1-2")
	var start: Vector3 = _gs.checkpoint_position
	var drowser: Node3D = area.get_node("Drowsers/Street1")
	area.player.global_position = drowser.global_position + Vector3(0, 0, 2.5)
	await _frames(15)
	_check(area.player.is_in_danger(), "a Drowser chasing Ren is danger")
	area = await _leave_and_continue(area)
	_check(area.player._asleep, "Continue: Ren falls asleep deeper")
	await _frames(180)
	_check(is_equal_approx(_gs.drowsiness_floor, 10.0), "the Drowsiness floor rose by 10 (%.0f)" % _gs.drowsiness_floor)
	_check(not area.player._asleep and area.player.global_position.distance_to(start) < 0.5, "then wakes at the checkpoint")
	area = await _leave_and_continue(area)
	await _frames(180)
	_check(is_equal_approx(_gs.drowsiness_floor, 10.0), "it only happens once (%.0f)" % _gs.drowsiness_floor)

	_gs.reset()
	area = await _go_to("1-boss")
	area.player.global_position = area.lamplighter.global_position + Vector3(0, 0, 4)
	await _frames(5)
	_check(area.player.is_in_danger(), "so is the Lamplighter close by")
	area = await _leave_and_continue(area)
	await _frames(180)
	_check(is_equal_approx(_gs.drowsiness_floor, 10.0) and area.fight.is_active() and area.fight.phase == 1,
		"Continue: asleep deeper, and the phase starts over")
	return true


func _test_leaving_while_falling() -> bool:
	print("\n[Leaving] While falling")
	_gs.reset()
	var area := await _go_to("1-3")
	var player: CharacterBody3D = area.player
	player.global_position += Vector3.UP * 4.0
	player._fall_start_y = player.global_position.y
	await _frames(20)
	_check(not player.is_on_floor() and not player.is_in_danger(), "a drop onto a floor is safe")
	var plank: Vector3 = area._plank_targets[2]
	player.global_position = area.get_node("TimePuzzle/Planks").to_global(plank) + Vector3.DOWN * 2.0
	player._fall_start_y = player.global_position.y
	await _frames(20)
	_check(player.is_in_danger(), "a fall into the shaft is danger (at %s)" % player.global_position)
	_save.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	area = await _continue()
	await _frames(180)
	_check(is_equal_approx(_gs.drowsiness_floor, 10.0), "closing the window counts too (%.0f)" % _gs.drowsiness_floor)
	return true


func _test_falling_asleep_is_saved() -> bool:
	print("\n[Leaving] After falling asleep")
	_gs.reset()
	var area := await _go_to("1-3")
	area.player.fall_asleep()
	await _frames(5)
	await _continue()
	await _frames(180)
	_check(is_equal_approx(_gs.drowsiness_floor, 10.0), "leaving doesn't undo the penalty, or repeat it (%.0f)" % _gs.drowsiness_floor)
	return true
