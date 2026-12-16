class_name BendRearrange
extends Bendable
## Bend effect: moves each piece to the matching target (crates -> stairs,
## floating furniture -> a path). pieces[0] goes to targets[0], and so on.
## Targets are usually Marker3D nodes, placed where each piece should end up.

@export var pieces: Array[Node3D] = []
@export var targets: Array[Node3D] = []
@export var duration := 0.8
## Optional sound and particles that travel with each moving piece.
@export var move_effect: PackedScene


func _do_bend() -> void:
	var tween := create_tween().set_parallel()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in mini(pieces.size(), targets.size()):
		# Stagger the pieces a little so it reads as "unfolding".
		var delay := i * 0.12
		if move_effect:
			tween.tween_callback(_start_effect.bind(pieces[i])).set_delay(delay)
		tween.tween_property(pieces[i], "global_transform", targets[i].global_transform, duration).set_delay(delay)


func _start_effect(piece: Node3D) -> void:
	piece.add_child(move_effect.instantiate())
