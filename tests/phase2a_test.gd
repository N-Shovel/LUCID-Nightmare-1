extends SceneTree
## Headless play-through of Phase 2a (areas 1-1, 1-2, 1-3). Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . -s res://tests/phase2a_test.gd
## (--fixed-fps 60 makes every frame exactly 1/60 s, so physics is repeatable.)
## The checks themselves are in phase2a_checks.gd. They use the autoloads
## (GameState...), which only exist once the game is running, so this runner
## waits one frame and then adds them to the tree.


func _init() -> void:
	process_frame.connect(func(): root.add_child(load("res://tests/phase2a_checks.gd").new()), CONNECT_ONE_SHOT)
