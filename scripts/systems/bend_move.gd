class_name BendMove
extends Bendable
## Bend effect: slides the parent prop by `offset`. If not one-shot, each Bend
## toggles it back and forth (lantern poles, raising platforms).

@export var offset := Vector3(0, 0, 4)
@export var duration := 0.9

var _moved := false


## Bent from the start, without the slide or the sound (Continue uses this).
func start_bent() -> void:
	used = true
	_moved = true
	(get_parent() as Node3D).position += offset


func _do_bend() -> void:
	var host := get_parent() as Node3D
	var direction := -1.0 if _moved else 1.0
	_moved = not _moved
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(host, "position", host.position + offset * direction, duration)
