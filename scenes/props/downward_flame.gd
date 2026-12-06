extends StaticBody3D
## Wax drips float above the unlit candle until Ren notices the error.

@onready var floating_wax: Node3D = $FloatingWax


var _wax_time := 0.0


func _process(delta: float) -> void:
	_wax_time += delta
	floating_wax.position.y = 0.065 * sin(_wax_time * 2.0)


func restore_normal() -> void:
	set_process(false)
	floating_wax.hide()
