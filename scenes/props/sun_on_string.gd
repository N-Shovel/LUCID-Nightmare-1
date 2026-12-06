extends StaticBody3D
## The dusk sun swings on a rope until Ren notices it through the Dream Lens.

@onready var rope: MeshInstance3D = $Rope
@onready var _rope_length: float = (rope.mesh as CylinderMesh).height


func _process(_delta: float) -> void:
	# The suspension point stays fixed as the disc swings below it.
	var sway := sin(Time.get_ticks_msec() * 0.0023) * 0.65
	$Disc.position.z = sway
	$SuspensionEye.position.z = sway
	rope.position.z = sway * 0.5
	rope.rotation.x = -atan2(sway, _rope_length)


func restore_normal() -> void:
	set_process(false)
	$Disc.position.z = 0.0
	$SuspensionEye.hide()
	rope.hide()
