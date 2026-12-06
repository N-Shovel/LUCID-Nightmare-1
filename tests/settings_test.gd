extends SceneTree
## Headless checks for the settings (GameState settings + scenes/ui/settings_menu.tscn).
## Uses a scratch settings file, so the player's own settings are never touched.
## Run: Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/settings_test.gd

const TEST_PATH := "user://settings_test.cfg"

var _failures := 0


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var game_state: Node = root.get_node("GameState")
	var real_path: String = game_state.settings_path
	var real_volumes: Dictionary = game_state.volumes.duplicate()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))

	# A first start (no settings file) plays at 20% Master volume.
	var fresh: Node = load("res://scripts/autoload/game_state.gd").new()
	fresh.settings_path = TEST_PATH
	fresh.load_settings()
	_expect(is_equal_approx(fresh.volumes["Master"], 0.2), "Master volume defaults to 20%")
	_expect(is_equal_approx(_bus("Master"), 0.2), "the Master bus plays at 20% on a first start")
	for bus in ["Music", "SFX", "Voice"]:
		_expect(is_equal_approx(fresh.volumes[bus], 1.0), "%s defaults to 100%% (of Master)" % bus)

	# Saved settings come back on the next start.
	fresh.volumes["Music"] = 0.5
	fresh.mouse_sensitivity = 0.004
	fresh.lens_toggle = true
	fresh.save_settings()
	var again: Node = load("res://scripts/autoload/game_state.gd").new()
	again.settings_path = TEST_PATH
	again.load_settings()
	_expect(is_equal_approx(again.volumes["Music"], 0.5), "Music volume is saved")
	_expect(is_equal_approx(again.mouse_sensitivity, 0.004), "mouse sensitivity is saved")
	_expect(again.lens_toggle, "the lens toggle is saved")
	fresh.free()
	again.free()

	# The settings screen shows the current values and applies + saves changes.
	game_state.settings_path = TEST_PATH
	game_state.volumes["Master"] = 0.2
	var menu: Control = load("res://scenes/ui/settings_menu.tscn").instantiate()
	root.add_child(menu)
	_expect(not menu.visible, "the settings screen starts hidden")
	menu.open()
	_expect(menu.visible, "open() shows it")
	var master_slider: HSlider = menu.rows.get_child(0).get_child(1)
	_expect(is_equal_approx(master_slider.value, 20.0), "the Master slider shows 20%")
	master_slider.value = 60.0
	_expect(is_equal_approx(_bus("Master"), 0.6), "moving the slider changes the Master bus")
	var cfg := ConfigFile.new()
	cfg.load(TEST_PATH)
	_expect(is_equal_approx(float(cfg.get_value("audio", "Master", 0.0)), 0.6), "the change is saved at once")
	var closed := [false]
	menu.closed.connect(func(): closed[0] = true)
	menu.back_button.pressed.emit()
	_expect(not menu.visible and closed[0], "Back hides it and emits closed")
	menu.free()

	# The menus that host it load and have it.
	for path in ["res://scenes/ui/main_menu.tscn", "res://scenes/ui/pause_menu.tscn"]:
		var scene: Node = load(path).instantiate()
		_expect(scene.find_child("SettingsMenu", true, false) != null, "%s has the settings screen" % path)
		scene.free()

	# Put everything back.
	game_state.settings_path = real_path
	game_state.volumes = real_volumes
	game_state.apply_volumes()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))

	if _failures == 0:
		print("settings_test: all checks passed")
	quit(1 if _failures > 0 else 0)


func _bus(bus: String) -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus)))


func _expect(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		_failures += 1
