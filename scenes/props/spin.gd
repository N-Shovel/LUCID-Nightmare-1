extends Node3D
## Turns this node around its local Z axis forever (visual only).

## Radians per second.
@export var speed := 2.0


func _process(delta: float) -> void:
	rotate_object_local(Vector3.BACK, speed * delta)
