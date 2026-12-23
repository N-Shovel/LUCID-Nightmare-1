extends CanvasLayer
## Esc during gameplay: pauses the game and frees the mouse.
## Part of the player scene, so it only exists while playing.
## (process_mode is "Always" so it still works while the game is paused.)

@onready var root: Control = %Root
@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %SettingsButton
@onready var settings_menu: Control = %SettingsMenu
@onready var main_menu_button: Button = %MainMenuButton
@onready var quit_button: Button = %QuitButton

# Restored on close, so a pause/mouse state set before opening (e.g. the F1 debug menu) isn't lost.
var _was_paused := false
var _old_mouse_mode := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	root.visible = false
	resume_button.pressed.connect(close)
	settings_button.pressed.connect(settings_menu.open)
	settings_menu.closed.connect(settings_button.grab_focus)
	main_menu_button.pressed.connect(func():
		SaveManager.leave_game()
		close()
		get_tree().paused = false
		GameState.go_to_main_menu())
	quit_button.pressed.connect(func():
		SaveManager.leave_game()
		get_tree().quit())
	quit_button.visible = not OS.has_feature("web")  # quitting in a browser leaves a dead page


func _unhandled_input(event: InputEvent) -> void:
	# While the settings screen is open, its own Esc handler closes just it.
	if event.is_action_pressed("pause") and not settings_menu.visible:
		get_viewport().set_input_as_handled()
		if root.visible:
			close()
		else:
			open()


func open() -> void:
	root.visible = true
	_was_paused = get_tree().paused
	_old_mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_button.grab_focus()


func close() -> void:
	root.visible = false
	settings_menu.visible = false
	get_tree().paused = _was_paused
	Input.mouse_mode = _old_mouse_mode
