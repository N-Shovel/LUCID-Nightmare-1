class_name BendReverse
extends Bendable
## Bend effect: reverses the parent's direction (a gear spinning backward).
## The parent needs a reverse() method (gear_lift.gd has one).


func _do_bend() -> void:
	get_parent().reverse()
