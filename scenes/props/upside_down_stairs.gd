extends StaticBody3D
## Stairs hanging upside down off a wall, going nowhere (a Ch. 1 dream error).
## There's no "normal" version of stairs to nowhere, so once noticed they fold
## up and vanish, leaving a plain wall. Nothing collides with them either way,
## so this never changes where the player can go.


## Called by DreamError when it's noticed.
func restore_normal() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector3(1.0, 0.02, 0.02), 0.9)
	tween.tween_callback(func(): visible = false)
