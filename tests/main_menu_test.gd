extends SceneTree
## Headless check for the main menu: its items are in order, the save line reads
## naturally, and no menu text uses " · " separators.
## Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/main_menu_test.gd

var _failures := 0


func _init() -> void:
	# Autoloads only exist once the tree is running. Wait one frame.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var menu: Node = load("res://scenes/ui/main_menu.tscn").instantiate()
	var order := []
	for button in menu.find_child("MenuColumn").get_children():
		order.append(button.text)
	_expect(order == ["CONTINUE", "NEW GAME", "SETTINGS", "QUIT"], "the items are Continue, New Game, Settings, Quit")

	var dotted := []
	for node in menu.find_children("*"):
		if (node is Label or node is Button) and "·" in node.text:
			dotted.append(node.name)
	_expect(dotted.is_empty(), "no menu text uses a dot separator %s" % [dotted])
	menu.free()

	var script: GDScript = load("res://scenes/ui/main_menu.gd")
	var now := int(Time.get_unix_time_from_system())
	var time_format := RegEx.create_from_string(" at \\d{1,2}:\\d\\d (AM|PM)$")
	_expect(script.saved_when(now).begins_with("Saved today at "), "a save from now reads 'Saved today at ...'")
	_expect(script.saved_when(now - 86400).begins_with("Saved yesterday at "), "a save from a day ago reads 'Saved yesterday at ...'")
	_expect(script.saved_when(1000000000).begins_with("Saved on September "), "an old save names the month and day")
	_expect(time_format.search(script.saved_when(now)) != null, "the time reads like 6:40 PM")

	if _failures == 0:
		print("main_menu_test: all checks passed")
	quit(1 if _failures > 0 else 0)


func _expect(ok: bool, what: String) -> void:
	if ok:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		_failures += 1
