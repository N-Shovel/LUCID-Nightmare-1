class_name BendFreeze
extends Bendable
## Bend effect: freezes an enemy in place. The enemy (the parent) must have a
## `freeze(seconds)` method.

@export var freeze_seconds := 4.0


func _do_bend() -> void:
	var host := get_parent()
	if host.has_method("freeze"):
		host.freeze(freeze_seconds)
