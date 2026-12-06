class_name Meter
extends Node
## A bar that goes from 0 to max_value (Lucidity, Drowsiness, Air all extend this).
## Anything that wants to show or react to the bar connects to `changed`.

signal changed(value: float, max_value: float)
signal emptied
signal filled

@export var max_value := 100.0
@export var start_value := 0.0

## Setting `value` clamps it and fires the signals, so code can just write
## `value += 5` and everything watching the bar updates.
var value: float = 0.0:
	set(new_value):
		var old := value
		value = clampf(new_value, 0.0, max_value)
		# Even a tiny change can cross the full or empty threshold.
		if old == value:
			return
		changed.emit(value, max_value)
		if value <= 0.0 and old > 0.0:
			emptied.emit()
		if value >= max_value and old < max_value:
			filled.emit()


func _ready() -> void:
	value = start_value


func add(amount: float) -> void:
	value += amount


## 0.0 when empty, 1.0 when full.
func ratio() -> float:
	return value / max_value


func is_full() -> bool:
	return value >= max_value
