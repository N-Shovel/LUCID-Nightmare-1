extends Control
## Main menu, "Dream Lens" design: the dream town at night with a brass Dream Lens
## drifting over it (drawn by menu/dream_town.gd and menu/dream_lens.gd). This
## script runs the buttons, the gold selection ring and the save line.
## Continue is clickable only when a save exists.

const GOLD := Color("f3c77a")
const ASK_ERASE := "ERASE SAVE?"
const MONTHS := ["January", "February", "March", "April", "May", "June", "July",
	"August", "September", "October", "November", "December"]

@onready var continue_button: Button = %ContinueButton
@onready var new_game_button: Button = %NewGameButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton
@onready var buttons: Array[Button] = [continue_button, new_game_button, settings_button, quit_button]
@onready var bracket: TextureRect = %SignBracket
@onready var selector: Control = %Selector
@onready var logo: Control = %Logo
@onready var title: Label = %Title
@onready var info: Control = %Info
@onready var area_label: Label = %AreaLabel
@onready var saved_label: Label = %SavedLabel
@onready var keys: Control = %Keys
@onready var footer_label: Label = %FooterLabel
@onready var settings_menu: Control = %SettingsMenu

var _selected: Button
## The ring slides from _ring_from_y to the selected item (_slide 0 -> 1) and the
## underline grows under it (_underline 0 -> 1).
var _ring_from_y := 0.0
var _slide := 1.0
var _underline := 0.0
var _select_tween: Tween


func _ready() -> void:
	# Menus need a visible mouse cursor (gameplay captures it).
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	continue_button.pressed.connect(SaveManager.load_game)
	new_game_button.pressed.connect(_on_new_game)
	new_game_button.focus_exited.connect(func(): new_game_button.text = "NEW GAME")
	quit_button.pressed.connect(get_tree().quit)
	quit_button.visible = not OS.has_feature("web")  # quitting in a browser leaves a dead page
	continue_button.disabled = not SaveManager.has_save()
	if continue_button.disabled:
		continue_button.tooltip_text = "No saved game yet."
		continue_button.focus_mode = FOCUS_NONE
	settings_button.pressed.connect(settings_menu.open)
	settings_menu.closed.connect(settings_button.grab_focus)

	for button in buttons:
		button.focus_entered.connect(_select.bind(button))
		# Pointing at an item selects it, the same as the arrow keys.
		button.mouse_entered.connect(func() -> void:
			if not button.disabled:
				button.grab_focus())
	selector.draw.connect(_draw_selector)

	_show_save()
	footer_label.visible = OS.is_debug_build()
	_play_intro()
	# Lets the menu be driven with arrow keys + Enter as well as the mouse.
	(new_game_button if continue_button.disabled else continue_button).grab_focus()
	GameState.preload_area(SaveManager.read_save().get("area", "1-1"))


## Starting over replaces the save, so the first press only asks.
func _on_new_game() -> void:
	if SaveManager.has_save() and new_game_button.text != ASK_ERASE:
		new_game_button.text = ASK_ERASE
	else:
		GameState.new_game()


func _process(_delta: float) -> void:
	selector.queue_redraw()


func _select(button: Button) -> void:
	_ring_from_y = _ring_y(_selected if _selected else button)
	_selected = button
	_slide = 0.0
	_underline = 0.0
	if _select_tween:
		_select_tween.kill()
	_select_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_select_tween.tween_property(self, "_slide", 1.0, 0.25)
	_select_tween.tween_property(self, "_underline", 1.0, 0.35)


func _button_origin(button: Button) -> Vector2:
	return selector.get_global_transform().affine_inverse() * button.global_position


func _ring_y(button: Button) -> float:
	return _button_origin(button).y + button.size.y * 0.5


## A small gold lens ring to the left of the selected item, and a line under it.
func _draw_selector() -> void:
	if _selected == null or not _selected.is_visible_in_tree():
		return
	var origin := _button_origin(_selected)
	var alpha := _selected.modulate.a
	var center := Vector2(origin.x - 30.0, lerpf(_ring_from_y, _ring_y(_selected), _slide))
	var r := 16.0
	for i in 4:  # soft glow
		selector.draw_arc(center, r, 0.0, TAU, 48, Color(GOLD, 0.07 * alpha), 4.0 + i * 6.0, true)
	selector.draw_arc(center, r, 0.0, TAU, 48, Color(GOLD, alpha), 4.0, true)
	selector.draw_arc(center, r - 4.5, PI * 1.1, PI * 1.5, 12, Color(1, 1, 1, 0.5 * alpha), 2.0, true)
	if _underline <= 0.0:
		return
	var mid := origin + Vector2(_selected.size.x * 0.5, _selected.size.y + 2.0)
	var half := Vector2(_selected.size.x * 0.5 * _underline, 0)
	selector.draw_line(mid - half, mid + half, Color(GOLD, alpha * 0.75), 1.5, true)
	var jewel := PackedVector2Array([mid + Vector2.LEFT * 7, mid + Vector2.UP * 4,
		mid + Vector2.RIGHT * 7, mid + Vector2.DOWN * 4])
	selector.draw_colored_polygon(jewel, Color(GOLD, alpha))


## Shows when and where the game was last saved.
func _show_save() -> void:
	var save := SaveManager.read_save()
	info.visible = not save.is_empty()
	if save.is_empty():
		return
	saved_label.text = saved_when(FileAccess.get_modified_time(SaveManager.save_path))
	area_label.text = GameState.get_area(save["area"])["name"]


## "Saved today at 6:40 PM", "Saved yesterday at ...", or "Saved on March 3 at ...".
static func saved_when(unix_time: int) -> String:
	var bias: int = Time.get_time_zone_from_system().get("bias", 0)
	var saved := Time.get_datetime_dict_from_unix_time(unix_time + bias * 60)
	var now := Time.get_datetime_dict_from_system()
	var saved_day := Time.get_unix_time_from_datetime_dict({"year": saved.year, "month": saved.month, "day": saved.day})
	var today := Time.get_unix_time_from_datetime_dict({"year": now.year, "month": now.month, "day": now.day})
	var day := "on %s %d" % [MONTHS[saved.month - 1], saved.day]
	if saved_day == today:
		day = "today"
	elif today - saved_day == 86400:
		day = "yesterday"
	var hour: int = saved.hour % 12
	return "Saved %s at %d:%02d %s" % [day, 12 if hour == 0 else hour, saved.minute, "AM" if saved.hour < 12 else "PM"]


## The title letters close in while the menu fades up, item by item.
func _play_intro() -> void:
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	logo.modulate.a = 0.0
	tween.tween_property(logo, "modulate:a", 1.0, 1.4)
	bracket.modulate.a = 0.0
	tween.tween_property(bracket, "modulate:a", 1.0, 0.8).set_delay(0.2)
	var title_font := title.get_theme_font("font") as FontVariation
	if title_font:
		title_font.spacing_glyph = 52
		tween.tween_property(title_font, "spacing_glyph", 25, 1.8)
	for i in buttons.size():
		buttons[i].modulate.a = 0.0
		tween.tween_property(buttons[i], "modulate:a", 1.0, 0.7).set_delay(0.4 + i * 0.09)
	for node: Control in [info, keys]:
		node.modulate.a = 0.0
		tween.tween_property(node, "modulate:a", 1.0, 1.0).set_delay(1.0)
