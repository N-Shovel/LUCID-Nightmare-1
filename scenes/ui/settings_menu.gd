extends Control
## Settings screen: volume per audio bus, mouse sensitivity, Dream Lens hold/toggle.
## Used by the main menu and the pause menu: call open(), listen for `closed`.
## Every change is applied and saved at once (GameState.save_settings()).
## The rows are built in code so a new setting is one more call in _ready().

signal closed

## Slider label -> audio bus name.
const VOLUME_ROWS := [["Master Volume", "Master"], ["Music", "Music"],
	["Sound Effects", "SFX"], ["Voices", "Voice"]]
const FONT_SIZE := 26

@onready var rows: VBoxContainer = %Rows
@onready var back_button: Button = %BackButton

var _first_control: Control


func _ready() -> void:
	visible = false
	for row in VOLUME_ROWS:
		var bus: String = row[1]
		_add_slider(row[0], 0, 100, 5, GameState.volumes[bus] * 100.0, "%d%%",
			func(v: float):
				GameState.volumes[bus] = v / 100.0
				AudioManager.set_bus_volume(bus, v / 100.0))
	# Sensitivity is shown as a percentage of the default (100% = default).
	_add_slider("Mouse Sensitivity", 25, 300, 5,
		GameState.mouse_sensitivity / GameState.DEFAULT_MOUSE_SENSITIVITY * 100.0, "%d%%",
		func(v: float): GameState.mouse_sensitivity = GameState.DEFAULT_MOUSE_SENSITIVITY * v / 100.0)
	var lens := CheckButton.new()
	lens.text = "Dream Lens: click to raise/lower (off = hold Right Click)"
	lens.add_theme_font_size_override("font_size", FONT_SIZE)
	lens.button_pressed = GameState.lens_toggle
	lens.toggled.connect(func(on: bool):
		GameState.lens_toggle = on
		GameState.save_settings())
	rows.add_child(lens)
	back_button.pressed.connect(close)


func open() -> void:
	visible = true
	_first_control.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


## Esc closes the settings (the menu that opened it stays open).
func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


func _add_slider(title: String, min_value: float, max_value: float, step: float,
		value: float, value_format: String, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size = Vector2(300, 0)
	label.theme_type_variation = &"InkLabel"
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(420, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	var shown := Label.new()
	shown.custom_minimum_size = Vector2(90, 0)
	shown.theme_type_variation = &"InkLabel"
	shown.add_theme_font_size_override("font_size", FONT_SIZE)
	shown.text = value_format % slider.value
	slider.value_changed.connect(func(v: float):
		shown.text = value_format % v
		on_change.call(v)
		GameState.save_settings())
	row.add_child(label)
	row.add_child(slider)
	row.add_child(shown)
	rows.add_child(row)
	if _first_control == null:
		_first_control = slider
