extends Node3D
## A swinging clock pendulum that knocks the player off platforms.
## The node's origin is the PIVOT at the top; the bob hangs `length` meters below.
## It swings left/right along its local X axis, so turn the node to aim the swing
## across a walkway. The bob's lowest point should be about 1 m above the walkway.
## Both faces carry the same engraved regulator dial.

@export var length := 4.0
## Widest swing, in degrees either side of straight down.
@export var amplitude := 55.0
## Seconds for one full swing there and back.
@export var period := 3.2
## 0-1: where in its swing it starts, so neighbours don't swing in step.
@export_range(0.0, 1.0) var phase := 0.0
## How hard the hit shoves the player sideways (m/s), plus a little upward pop.
@export var knockback := 9.0

var _time := 0.0
var _last_angle := 0.0
var _hit_cooldown := 0.0

@onready var arm: Node3D = $Arm
@onready var rod: MeshInstance3D = $Arm/Rod
@onready var bob: Node3D = $Arm/Bob
@onready var hit_area: Area3D = $Arm/Bob/HitArea


func _ready() -> void:
	_time = phase * period
	# Size the rod and hang the bob to match `length`. The mesh is shared by every
	# pendulum, so resize a private copy.
	rod.mesh = rod.mesh.duplicate()
	(rod.mesh as BoxMesh).size.y = length
	rod.position.y = -length / 2.0
	bob.position.y = -length
	hit_area.body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_time += delta
	_hit_cooldown -= delta
	var angle := deg_to_rad(amplitude) * sin(TAU * _time / period)
	arm.rotation.z = angle
	# Passing the bottom (the angle changes sign): the loudest moment, so whoosh.
	if signf(angle) != signf(_last_angle):
		AudioManager.play_sound_at("whoosh", bob.global_position, -4.0)
	_last_angle = angle
	# Still overlapping after the cooldown (e.g. standing in its path): hit again.
	if _hit_cooldown <= 0.0:
		for body in hit_area.get_overlapping_bodies():
			_on_body_entered(body)


func _on_body_entered(body: Node3D) -> void:
	if _hit_cooldown > 0.0 or not body.has_method("apply_knockback"):
		return
	_hit_cooldown = 1.0
	# Push along the direction the bob is moving right now.
	var swing_direction := signf(cos(TAU * _time / period))
	var push := global_basis.x.normalized() * swing_direction * knockback
	body.apply_knockback(push + Vector3.UP * 3.5)
	AudioManager.play_sound("fail")
