class_name HintMarker
extends Marker3D
## A spot Mote's hint arrow can point to ("go here next"). Level scripts turn it
## on and off with `active`. The arrow points at the nearest active hint.

@export var active := false:
	set(value):
		active = value
		if not is_inside_tree():
			return
		if active:
			add_to_group("mote_hint")
		else:
			remove_from_group("mote_hint")


func _ready() -> void:
	# Re-run the setter now that we're in the tree.
	active = active


func get_hint_position() -> Vector3:
	return global_position
