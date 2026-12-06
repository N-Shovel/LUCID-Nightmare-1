extends SceneTree
## Headless checks for the pre-2b changes and Phase 2b (the Lamplighter boss,
## closing cutscene, Anchor 1 and Dawnbreak). Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -s res://tests/phase2b_test.gd
## The checks themselves are in phase2b_checks.gd (see phase2a_test.gd for why
## they're started one frame late).


func _init() -> void:
	process_frame.connect(func(): root.add_child(load("res://tests/phase2b_checks.gd").new()), CONNECT_ONE_SHOT)
