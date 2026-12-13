extends CanvasLayer
## F1 (debug builds only): cheat menu. Pauses the game while open; F1 or Esc closes it.
## Also restarts, jumps to any area (or boss phase) and teleports to checkpoints.
## Night vision hangs a soft light on the current camera, so it still works in
## the dark night areas.

const NIGHT_VISION_COLOR := Color(0.7, 1.0, 0.75)

var night_vision := false

var panel: PanelContainer
var night_vision_check: CheckBox
var skip_cutscenes_check: CheckBox
var freefly_check: CheckBox
## Rebuilt on every open: the current area's checkpoints.
var checkpoint_box: VBoxContainer

var _light: OmniLight3D
# Restored on close, like the pause menu.
var _was_paused := false
var _old_mouse_mode := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS

	panel = PanelContainer.new()
	panel.visible = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)

	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Debug (F1)"
	box.add_child(title)

	night_vision_check = _add_check(box, "Night vision", func(on: bool): night_vision = on)
	skip_cutscenes_check = _add_check(box, "Skip cutscenes", func(on: bool):
		GameState.debug_skip_cutscenes = on)
	freefly_check = _add_check(box, "Free-fly (N)", func(on: bool):
		var player := get_tree().get_first_node_in_group("player")
		if player:
			player.set_freefly(on))

	box.add_child(HSeparator.new())
	_add_button(box, "Restart area", func(): jump_to(GameState.current_area))
	_add_button(box, "New game", func():
		close()
		GameState.new_game())

	box.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var jumps := VBoxContainer.new()
	jumps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(jumps)
	_add_label(jumps, "Jump to")
	for chapter in GameState.chapters:
		for area in chapter["areas"]:
			var id: String = area["id"]
			_add_button(jumps, "%s  %s" % [id, area["name"]], func(): jump_to(id))
			if id.ends_with("-boss"):
				# The boss area's own debug hook: 1..3 = fight phase, 4 = the ending.
				for start in [1, 2, 3, 4]:
					var text := "      Ending" if start == 4 else "      Phase %d" % start
					_add_button(jumps, text, func(): jump_to(id, start))
	_add_label(jumps, "Checkpoints in this area")
	checkpoint_box = VBoxContainer.new()
	jumps.add_child(checkpoint_box)

	_add_button(box, "Close", close)


func _add_label(box: Container, text: String) -> void:
	var label := Label.new()
	label.text = text
	box.add_child(label)


func _add_button(box: Container, text: String, on_pressed: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(on_pressed)
	box.add_child(button)


## Start `area_id` fresh, as if arriving there in a new playthrough: its story
## (and every later area's) plays again and Ren has that chapter's abilities.
## `boss_start` 1..3 starts a boss fight at that phase, 4 at its ending.
func jump_to(area_id: String, boss_start: int = 0) -> void:
	var area := GameState.get_area(area_id)
	if area.is_empty() or LoadingScreen.is_busy():
		return
	close()
	get_tree().paused = false
	var from_here := false
	for chapter in GameState.chapters:
		for other in chapter["areas"]:
			from_here = from_here or other["id"] == area_id
			if from_here:
				GameState.clear_flags_with_prefix(String(other["id"]) + ":")
	GameState.grant_abilities_for_chapter(area["chapter"])
	GameState.debug_boss_start = boss_start
	GameState.go_to_area(area_id)


func _teleport(checkpoint: Node3D) -> void:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody3D
	if player == null:
		return
	close()
	player.velocity = Vector3.ZERO
	player.global_position = checkpoint.global_position
	player.rotation.y = checkpoint.global_rotation.y
	# A jump down to a lower checkpoint isn't a fall.
	player._fall_start_y = player.global_position.y
	GameState.set_checkpoint(player.global_position, player.rotation.y)


func _refresh_checkpoints() -> void:
	for child in checkpoint_box.get_children():
		child.queue_free()
	var checkpoints := get_tree().get_nodes_in_group("checkpoint")
	if checkpoints.is_empty():
		_add_label(checkpoint_box, "      (none)")
	for checkpoint in checkpoints:
		var cp := checkpoint as Node3D
		_add_button(checkpoint_box, "      %s" % cp.name, func(): _teleport(cp))


func _add_check(box: Container, text: String, on_toggled: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.toggled.connect(on_toggled)
	box.add_child(check)
	return check


# _input, not _unhandled_input: Esc must close this menu before the pause menu sees it.
func _input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var f1: bool = event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).keycode == KEY_F1
	if f1:
		get_viewport().set_input_as_handled()
		if panel.visible:
			close()
		else:
			open()
	elif panel.visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	var player := get_tree().get_first_node_in_group("player")
	freefly_check.disabled = player == null
	freefly_check.set_pressed_no_signal(player != null and player.freefly)
	night_vision_check.set_pressed_no_signal(night_vision)
	skip_cutscenes_check.set_pressed_no_signal(GameState.debug_skip_cutscenes)
	_refresh_checkpoints()
	panel.visible = true
	_was_paused = get_tree().paused
	_old_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	night_vision_check.grab_focus()


func close() -> void:
	panel.visible = false
	get_tree().paused = _was_paused
	Input.mouse_mode = _old_mouse_mode


func _process(_delta: float) -> void:
	if not night_vision:
		if is_instance_valid(_light):
			_light.queue_free()
		_light = null
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	# The camera (and the light with it) is rebuilt with every area.
	if not is_instance_valid(_light):
		_light = OmniLight3D.new()
		_light.light_color = NIGHT_VISION_COLOR
		_light.light_energy = 2.0
		_light.light_specular = 0.0
		_light.omni_range = 60.0
		_light.omni_attenuation = 0.5
		_light.shadow_enabled = false
	if _light.get_parent() != camera:
		if _light.get_parent():
			_light.reparent(camera, false)
		else:
			camera.add_child(_light)
