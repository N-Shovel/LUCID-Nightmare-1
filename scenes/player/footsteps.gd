extends AudioStreamPlayer
## Measure distance relative to the floor so a ride on a gear doesn't count.
## Tag the colliding body (the combiner for CSG floors) to override solid steps.

const PAVEMENT := [
	preload("res://assets/audio/sfx/step_pavement_1.wav"),
	preload("res://assets/audio/sfx/step_pavement_2.wav"),
	preload("res://assets/audio/sfx/step_pavement_3.wav"),
]
const WOOD := [
	preload("res://assets/audio/sfx/step_wood_1.wav"),
	preload("res://assets/audio/sfx/step_wood_2.wav"),
	preload("res://assets/audio/sfx/step_wood_3.wav"),
]
const SOLID := [
	preload("res://assets/audio/sfx/step_solid_1.wav"),
	preload("res://assets/audio/sfx/step_solid_2.wav"),
	preload("res://assets/audio/sfx/step_solid_3.wav"),
]

const FIRST_STEP := 0.42
var _remaining := FIRST_STEP
@onready var _floor: RayCast3D = $"../FloorProbe"


func reset_stride() -> void:
	_remaining = FIRST_STEP


func advance(speed: float, delta: float, crouching: bool) -> void:
	if speed < 0.2:
		reset_stride()
		return
	_remaining -= speed * delta
	if _remaining > 0.0:
		return
	_remaining += clampf(1.0 + speed * 0.16, 1.2, 2.2)
	_impact(-14.0 if crouching else clampf(speed - 11.0, -10.0, -4.0), 1.0)


func land(fall_speed: float) -> void:
	_impact(clampf(fall_speed - 8.0, -5.0, 0.0), 0.82)
	_remaining = 1.35


func _impact(gain: float, pitch: float) -> void:
	# Probe only on contact. Floor snapping can leave no slide collision to read.
	_floor.force_raycast_update()
	var body := _floor.get_collider() as Node
	var samples := SOLID
	if body and body.is_in_group("footstep_wood"):
		samples = WOOD
	elif body and body.is_in_group("footstep_pavement"):
		samples = PAVEMENT
	var index := randi_range(0, samples.size() - 1)
	if samples[index] == stream:
		index = (index + 1) % samples.size()
	stream = samples[index]
	pitch_scale = pitch * randf_range(0.95, 1.05)
	volume_db = gain + randf_range(-1.0, 1.0)
	play()
