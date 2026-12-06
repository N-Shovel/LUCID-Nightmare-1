class_name BendSpin
extends Bendable
## Bend effect (continuous): while E is held, the parent's hands spin; when E is
## released, they snap to the nearest hour. The parent needs spin(hours) and
## snap() methods (clock_face.gd has both). Used by the Ch. 1 time puzzle.

## How fast the hands turn while E is held.
@export var hours_per_second := 1.5


func _ready() -> void:
	super()
	# Spinning always runs while E is held, and can be done again and again.
	continuous = true
	one_shot = false


func _hold_tick(delta: float) -> void:
	get_parent().spin(hours_per_second * delta)


func _hold_released() -> void:
	get_parent().snap()
