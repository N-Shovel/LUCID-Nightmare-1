extends SceneTree
## Headless checks for the debug free-fly mode (N / the F1 menu). Run from the
## project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -s res://tests/freefly_test.gd
## The checks themselves are in freefly_checks.gd (see phase2a_test.gd for why
## they're started one frame late).


func _init() -> void:
	process_frame.connect(func(): root.add_child(load("res://tests/freefly_checks.gd").new()), CONNECT_ONE_SHOT)
