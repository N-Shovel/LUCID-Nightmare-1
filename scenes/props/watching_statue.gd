extends StaticBody3D
## The bronze cat watches Ren until the Dream Lens makes it an ordinary statue.

@onready var head: Node3D = $Head
@onready var lids: Node3D = $Head/Lids

func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	# Turn the head toward the player (only around Y, on its neck pivot).
	var to_player := head.global_position.direction_to(player.global_position)
	var local := global_basis.inverse() * to_player
	var target := atan2(-local.x, -local.z)
	head.rotation.y = lerp_angle(head.rotation.y, target, 1.0 - exp(-4.0 * delta))


func restore_normal() -> void:
	set_process(false)
	head.rotation.y = 0.0
	lids.show()
