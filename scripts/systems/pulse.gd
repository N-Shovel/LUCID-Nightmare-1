class_name Pulse
extends Node
## Left Click: a short-range cone that pushes things back.
## Anything in the "pulse_target" group with an apply_pulse(impulse: Vector3)
## method can be pushed (enemies now; the Examiner's answer sheets later).

signal pulsed

@export var camera: Camera3D
@export var pulse_range := 4.5
## Half-angle of the cone, in degrees. 35 = a 70 degree wide cone.
@export var cone_half_angle := 35.0
@export var force := 12.0
@export var cooldown := 0.6

var _cooldown_left := 0.0


func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


## Returns true if the pulse fired.
func try_pulse() -> bool:
	if _cooldown_left > 0.0 or not GameState.has_ability("pulse"):
		return false
	_cooldown_left = cooldown

	var origin := camera.global_position
	var forward := -camera.global_basis.z
	var space := camera.get_world_3d().direct_space_state
	for target in get_tree().get_nodes_in_group("pulse_target"):
		if not target is Node3D or not target.has_method("apply_pulse"):
			continue
		var point: Vector3 = target.get_pulse_point() if target.has_method("get_pulse_point") else target.global_position
		var to_target := point - origin
		if to_target.length() > pulse_range:
			continue
		if rad_to_deg(forward.angle_to(to_target)) > cone_half_angle:
			continue
		# Walls block the pulse: check line of sight against world geometry (layer 1).
		if is_blocked(space, origin, point, target):
			continue
		target.apply_pulse(to_target.normalized() * force)

	AudioManager.play_sound("pulse")
	pulsed.emit()
	return true


## True if world geometry (layer 1) is between `origin` and `point`. Hitting the
## target ITSELF doesn't count: a solid target (the Dusk Lantern's base is world
## geometry) would otherwise block its own aim point, which is inside it.
## Dawnbreak uses this too.
static func is_blocked(space: PhysicsDirectSpaceState3D, origin: Vector3, point: Vector3, target: Node) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, point, 1)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Node = hit["collider"]
	return not (collider == target or target.is_ancestor_of(collider))
