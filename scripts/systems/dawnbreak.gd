class_name Dawnbreak
extends Node
## Dawnbreak (Q): the ability from Anchor 1, the Alarm Clock. A burst of light
## that stuns shadow enemies and clears darkness.
##
## What one burst does:
## - A bright flash on screen and a flash of real light around Ren.
## - Every node in the group "dawnbreak_target" within `burst_range` meters that
##   Ren has a clear line to gets `on_dawnbreak(full_power)` called. Drowsers use
##   it to get stunned; ember wisps burn out; later chapters add more.
##   A target with an `is_hit_by_dawnbreak()` method decides for itself instead
##   (Echoes: every Echo in view is stunned, however far away).
## - Leaves a pool of dawn light (a LightZone) where Ren stood for a few seconds,
##   so Drowsers can't come near ("clears darkness").
##
## FULL-POWER Dawnbreak (approved adaptation): used while the Lucidity bar is full.
## It spends the whole bar, and targets get full_power = true (bigger effect:
## longer stuns, extra boss damage in later chapters).

## Fired when a burst goes off (the HUD flashes the screen).
signal used(full_power: bool)

@export var player: Node
@export var camera: Camera3D
@export var lucidity: Lucidity
@export var cooldown := 6.0
@export var burst_range := 14.0
## How long the pool of dawn light stays.
@export var linger_seconds := 6.0
@export var linger_radius := 5.0

var _cooldown_left := 0.0


func _process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dawnbreak") and player.can_act():
		if not try_use():
			if GameState.has_ability("dawnbreak"):
				AudioManager.play_sound("fail")


## 0 = just used, 1 = ready again (the HUD's Dawnbreak bar shows this).
func readiness() -> float:
	return 1.0 - _cooldown_left / cooldown


## Returns true if the burst went off.
func try_use() -> bool:
	if not GameState.has_ability("dawnbreak") or _cooldown_left > 0.0:
		return false
	_cooldown_left = cooldown
	var full_power := lucidity.is_full()
	if full_power:
		lucidity.value = 0.0
	var origin := camera.global_position
	var space := camera.get_world_3d().direct_space_state
	for target in get_tree().get_nodes_in_group("dawnbreak_target"):
		if not target is Node3D or not target.has_method("on_dawnbreak"):
			continue
		if target.has_method("is_hit_by_dawnbreak"):
			# The target decides (Echoes: every one Ren can see is hit, at any range).
			if not target.is_hit_by_dawnbreak():
				continue
		else:
			var point: Vector3 = target.global_position + Vector3.UP * 0.8
			if origin.distance_to(point) > burst_range:
				continue
			# Walls block the light (world geometry only, layer 1).
			if Pulse.is_blocked(space, origin, point, target):
				continue
		target.on_dawnbreak(full_power)
	_flash_light(full_power)
	_leave_dawn_pool()
	AudioManager.play_sound("dawnbreak")
	used.emit(full_power)
	return true


## A quick, bright flash of real light around Ren.
func _flash_light(full_power: bool) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.88, 0.6)
	light.omni_range = burst_range
	light.light_energy = 0.0
	get_tree().current_scene.add_child(light)
	light.global_position = camera.global_position
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 10.0 if full_power else 6.0, 0.08)
	tween.tween_property(light, "light_energy", 0.0, 0.7)
	tween.tween_callback(light.queue_free)


## A pool of dawn light on the ground where Ren stood. It's a real LightZone,
## so Drowsers can't enter it. It fades out after linger_seconds.
func _leave_dawn_pool() -> void:
	var pool := Node3D.new()
	get_tree().current_scene.add_child(pool)
	pool.global_position = player.global_position
	var zone := LightZone.new()
	zone.radius = linger_radius
	pool.add_child(zone)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.55)
	glow.omni_range = linger_radius + 1.0
	glow.light_energy = 1.5
	glow.position.y = 1.5
	pool.add_child(glow)
	var tween := pool.create_tween()
	tween.tween_interval(linger_seconds - 1.0)
	tween.tween_property(glow, "light_energy", 0.0, 1.0)
	tween.tween_callback(pool.queue_free)
