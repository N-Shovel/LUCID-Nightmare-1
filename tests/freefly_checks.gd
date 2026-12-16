extends Node
## The free-fly checks. Started by tests/freefly_test.gd (see there for how to run).
## Builds a tiny room in code (a floor and one wall in front of Ren), then:
## walking stops at the wall; N turns free-fly on and Ren flies through it with
## no gravity and takes no harm; the F1 menu turns it off and Ren walks again with
## collision back on (the wall blocks the way back).

var _failures := 0
var _player: CharacterBody3D
var _walk_mask := 0


func _ready() -> void:
	GameState.debug_invincible = false
	_build_room()
	await _frames(5)
	await _test_walls_block_walking()
	await _test_fly_through_wall()
	await _test_no_harm_while_flying()
	await _test_locks_still_hold()
	await _test_menu_turns_it_off()
	await preload("res://tests/audio_cleanup.gd").drain(get_tree())
	print("\nfreefly_test: %s (%d failures)" % ["PASSED" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# --- Helpers (same as phase2a_checks.gd) -------------------------------------------

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok    ", description)
	else:
		_failures += 1
		printerr("  FAIL  ", description)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## Send one key press + release for an action (goes through _input like a real key).
func _tap(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame


## Hold an action for `seconds` of physics frames (60 per second).
func _hold(action: String, seconds: float) -> void:
	Input.action_press(action)
	await _frames(int(seconds * 60.0))
	Input.action_release(action)


func _box(parent: Node, size: Vector3, position: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = position
	parent.add_child(body)


## A floor, and a wall 4 m in front of Ren (Ren faces -Z). Its faces are at
## z = -3.75 (Ren's side) and z = -4.25 (the far side).
func _build_room() -> void:
	var room := Node3D.new()
	room.name = "FreeflyTestRoom"
	_box(room, Vector3(80, 1, 80), Vector3(0, -0.5, 0))
	_box(room, Vector3(10, 4, 0.5), Vector3(0, 2, -4))
	_player = load("res://scenes/player/player.tscn").instantiate()
	room.add_child(_player)
	get_tree().root.add_child(room)
	get_tree().current_scene = room


# --- The checks ----------------------------------------------------------------

func _test_walls_block_walking() -> void:
	print("Walking into the wall:")
	_check(not _player.freefly, "free-fly starts off")
	await _hold("move_forward", 1.5)
	_check(_player.global_position.z > -3.75, "the wall stops Ren (z = %.2f)" % _player.global_position.z)


func _test_fly_through_wall() -> void:
	print("Free-fly on (N):")
	_walk_mask = _player.collision_mask
	await _tap("freefly")
	_check(_player.freefly, "N turns free-fly on")
	_check(_player.collision_mask == 0, "nothing blocks Ren's movement")
	_check(_player.collision_layer != 0, "triggers can still notice Ren (layer kept)")
	var start_y := _player.global_position.y
	await _hold("move_forward", 1.0)
	_check(_player.global_position.z < -5.0, "Ren flies through the wall (z = %.2f)" % _player.global_position.z)
	_check(absf(_player.global_position.y - start_y) < 0.05, "no gravity while flying")
	var before_up := _player.global_position.y
	await _hold("jump", 0.5)
	_check(_player.global_position.y > before_up + 2.0, "Space flies up")
	var before_down := _player.global_position.y
	await _hold("crouch", 0.25)
	_check(_player.global_position.y < before_down - 1.0, "Ctrl flies down")
	var before_fast := _player.global_position.z
	Input.action_press("sprint")
	await _hold("move_forward", 0.5)
	Input.action_release("sprint")
	_check(before_fast - _player.global_position.z > 6.0, "Shift flies faster")


func _test_no_harm_while_flying() -> void:
	print("No harm while flying:")
	_check(_player.is_protected(), "Ren counts as protected")
	_check(_player.is_on_safe_ground(), "a cutscene may start mid-air")
	var drowsy: float = _player.drowsiness.value
	_player.drowsiness.add(50.0)
	_check(is_equal_approx(_player.drowsiness.value, drowsy), "no Drowsiness")
	var breath: float = _player.air.value
	_player.air.underwater = true
	_player.air._process(1.0)
	_player.air.underwater = false
	_check(is_equal_approx(_player.air.value, breath), "no Air loss")
	_player.apply_knockback(Vector3(0, 0, 20))
	_check(_player._knockback_left == 0.0, "no knockback")
	_player.fall_asleep(true)
	_check(_player.eyes_open(), "fall_asleep() is ignored, even forced")
	var safe_spot := _player.global_position
	_player.global_position.y = _player.fall_limit - 10.0
	await _frames(10)
	_check(_player.eyes_open(), "falling out of the world doesn't count")
	_player.global_position = safe_spot


func _test_locks_still_hold() -> void:
	print("Cutscenes still take control:")
	_player.set_cutscene_mode(true)
	var spot := _player.global_position
	await _hold("move_forward", 0.5)
	_check(_player.global_position.distance_to(spot) < 0.01, "Ren hovers in place during a cutscene")
	await _tap("freefly")
	_check(_player.freefly, "N does nothing during a cutscene")
	_player.set_cutscene_mode(false)


func _test_menu_turns_it_off() -> void:
	print("Free-fly off (F1 menu):")
	DebugMenu.open()
	_check(DebugMenu.freefly_check.button_pressed, "the F1 box shows free-fly is on")
	DebugMenu.freefly_check.button_pressed = false
	DebugMenu.close()
	_check(not _player.freefly, "the F1 box turns free-fly off")
	_check(_player.collision_mask == _walk_mask, "collision is back")
	for i in 240:
		if _player.is_on_floor():
			break
		await get_tree().physics_frame
	_check(_player.is_on_floor() and _player.global_position.y > -0.1, "Ren falls back onto the floor and walks")
	_check(_player.eyes_open(), "turning it off mid-air doesn't put Ren to sleep")
	await _hold("move_back", 5.0)
	_check(_player.global_position.z < -4.25, "the wall blocks the way back (z = %.2f)" % _player.global_position.z)
	await _tap("freefly")
	_check(_player.freefly, "N turns free-fly on")
	await _tap("freefly")
	_check(not _player.freefly, "N turns it off again")
