class_name EchoCall
extends Node
## Echo Call (F): the ability from Anchor 2, the Phone. Ren calls out, and the
## dream calls back: distant echoes reveal hidden paths and invisible platforms
## (Story Bible). Later chapters also use it to tell real voices from fake ones.
##
## What one call does:
## - A ring of sound spreads out from Ren (a visible ripple on the floor, and the
##   HUD's screen ripple).
## - Every node in the group "echo_call_target" within `call_range` meters gets
##   `on_echo_call(origin)` called, a little LATER the farther away it is (the
##   sound has to travel there). Walls don't stop it: it's sound, not light.
##   A target with an `is_hit_by_echo_call(origin)` method decides for itself.
## - What a target does is up to it: hidden_platform.gd shows itself for a while
##   and answers with an echo from where it is (3D sound + its own ripple).

## Fired when Ren calls out (the HUD plays the screen ripple).
signal used

@export var player: Node3D
@export var cooldown := 4.0
@export var call_range := 30.0
## How fast the ring travels (meters per second). Targets react when it arrives.
@export var ring_speed := 22.0

var _cooldown_left := 0.0


func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("echo_call") and player.can_act():
		if not try_use():
			if GameState.has_ability("echo_call"):
				AudioManager.play_sound("fail")


## 0 = just used, 1 = ready again (the HUD's Echo Call bar shows this).
func readiness() -> float:
	return 1.0 - _cooldown_left / cooldown


## Returns true if Ren called out.
func try_use() -> bool:
	if not GameState.has_ability("echo_call") or _cooldown_left > 0.0:
		return false
	_cooldown_left = cooldown
	var origin: Vector3 = player.global_position
	AudioManager.play_sound("echo_call")
	spawn_ring(player.get_tree().current_scene, origin, call_range, call_range / ring_speed)
	for target in get_tree().get_nodes_in_group("echo_call_target"):
		if not target is Node3D or not target.has_method("on_echo_call"):
			continue
		if target.has_method("is_hit_by_echo_call"):
			if not target.is_hit_by_echo_call(origin):
				continue
		elif target.global_position.distance_to(origin) > call_range:
			continue
		_reach_later(target, origin, target.global_position.distance_to(origin) / ring_speed)
	used.emit()
	return true


func _reach_later(target: Node, origin: Vector3, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if is_instance_valid(target):
		target.on_echo_call(origin)


## A pale blue ring that grows along the floor from `origin` to `radius` meters
## and fades. Static so echo targets can answer with a smaller ring of their own.
static func spawn_ring(parent: Node, origin: Vector3, radius: float, seconds: float, color := Color(0.55, 0.8, 1.0)) -> void:
	if parent == null:
		return
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.92
	mesh.outer_radius = 1.0
	mesh.rings = 48
	ring.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color, 0.7)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = origin + Vector3.UP * 0.15
	ring.scale = Vector3(0.3, 0.3, 0.3)
	var tween := ring.create_tween().set_parallel()
	# Flatten it (y scale stays thin) while it widens.
	tween.tween_property(ring, "scale", Vector3(radius, 0.6, radius), seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)
