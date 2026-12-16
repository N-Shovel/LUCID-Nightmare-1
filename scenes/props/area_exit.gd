extends Area3D
## Walk through it to go to the next area (fades to black first).
## The sign above it shows the next area's name from data/areas.json.
## The veil and its particles are visual only. The Area3D handles travel from either side.

@export var next_area := "1-2"
## For an exit that fills an opening (a hatch, the top of a shaft) instead of standing as an
## arch: the posts, beam, sign and light are hidden, and the veil and trigger are this size
## (meters), centered on the node. Zero = the normal standing arch.
@export var opening_size := Vector2.ZERO

var _leaving := false


func _ready() -> void:
	var area := GameState.get_area(next_area)
	$Label3D.text = "To %s" % area.get("name", next_area)
	if opening_size != Vector2.ZERO:
		_fit_opening()
	body_entered.connect(_on_body_entered)
	# Load the next area in the background while the player plays this one.
	GameState.preload_area(next_area)


func _fit_opening() -> void:
	for frame_part in [$PostLeft, $PostRight, $Beam, $Label3D, $Light]:
		frame_part.visible = false
	# The quad and box are shared by every exit, so each fitted exit gets its own copies.
	var quad: QuadMesh = $Veil.mesh.duplicate()
	quad.size = opening_size
	$Veil.mesh = quad
	$Veil.position = Vector3.ZERO
	# The VFX fill the opening too (copies: the particle settings are shared as well).
	var swirl: ParticleProcessMaterial = $Veil/Swirl.process_material.duplicate()
	swirl.emission_box_extents = Vector3(opening_size.x / 2.0, opening_size.y / 2.0, 0.02)
	$Veil/Swirl.process_material = swirl
	$Veil/Embers.visible = false  # no frame bottom to rise from
	var box: BoxShape3D = $CollisionShape3D.shape.duplicate()
	box.size = Vector3(opening_size.x, opening_size.y, 1.0)
	$CollisionShape3D.shape = box
	$CollisionShape3D.position = Vector3.ZERO


func _on_body_entered(body: Node3D) -> void:
	if _leaving or not body.is_in_group("player"):
		return
	_leaving = true
	body.set_cutscene_mode(true)
	$Veil/Hum.stop()
	# Play through the fade, even when the old area is freed.
	AudioManager.play_sound("portal_enter")
	await body.hud.fade_to(1.0, 0.4).finished
	GameState.go_to_area(next_area)
