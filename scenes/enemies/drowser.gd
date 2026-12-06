extends CharacterBody3D
## Drowser (Ch. 1 enemy): a slumped, blanket-like creature that drifts toward Ren
## and yawns. Its yawns fill the Drowsiness bar.
## - Finds its way with NavigationAgent3D (the area bakes a navigation mesh).
## - Can't enter lantern light (LightZone). It waits at the edge instead, and its
##   yawns can't reach a player standing in the light.
## - Pulse knocks it back; Bend (its BendFreeze child) freezes it; Dawnbreak
##   stuns it (it glows gold and stops, like frozen).
## - Only chases while you're near its home, then drifts back.
## The sleepy eyes follow the state of the quilted body and nightcap.

@export var move_speed := 1.7
## Starts chasing when the player is this close...
@export var notice_range := 9.0
## ...and gives up when the player gets this far from its home spot.
@export var leash_range := 15.0
@export var yawn_range := 2.8
@export var drowsiness_per_second := 16.0

enum State { IDLE, CHASE, FROZEN }

const NORMAL_COLOR := Color(0.42, 0.28, 0.58)
const FROZEN_COLOR := Color(0.55, 0.8, 1.0)
const STUNNED_COLOR := Color(1.0, 0.85, 0.45)
## Dawnbreak stun length (a full-power Dawnbreak stuns longer).
const STUN_SECONDS := 4.0
const FULL_POWER_STUN_SECONDS := 7.0
## How far ahead to look for light before stepping into it.
const LIGHT_LOOKAHEAD := 0.7

var state := State.IDLE
var _home: Vector3
var _knockback := Vector3.ZERO
var _frozen_left := 0.0
## True while the current freeze came from Dawnbreak (gold instead of blue).
var _stunned := false
var _yawn_sound_cooldown := 0.0
var _repath_timer := 0.0
var _material := StandardMaterial3D.new()

@onready var agent: NavigationAgent3D = $NavigationAgent3D
@onready var body_mesh: Node3D = $Body
@onready var quilt_parts := $Body.find_children("*", "MeshInstance3D", true, false)


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("pulse_target")
	add_to_group("dawnbreak_target")
	_home = global_position
	_material.albedo_color = NORMAL_COLOR
	_material.roughness = 1.0


## Called by Pulse.
func apply_pulse(impulse: Vector3) -> void:
	_knockback = Vector3(impulse.x, 0.0, impulse.z)


## Aim Pulse at the middle of the body, not the floor.
func get_pulse_point() -> Vector3:
	return global_position + Vector3.UP * 0.9


## Called by BendFreeze.
func freeze(seconds: float) -> void:
	_frozen_left = seconds
	_stunned = false


## Called by Dawnbreak: stunned in place, glowing gold.
func on_dawnbreak(full_power: bool) -> void:
	_frozen_left = FULL_POWER_STUN_SECONDS if full_power else STUN_SECONDS
	_stunned = true


## Mote's enemy warnings show a chevron for enemies that return true.
func is_threatening() -> bool:
	return state == State.CHASE


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	_yawn_sound_cooldown -= delta
	_update_state(player, delta)

	var move := Vector3.ZERO
	if state == State.FROZEN:
		pass
	elif _knockback.length() > 0.2:
		# A Pulse can't shove it into lantern light either.
		move = _avoid_light(_knockback)
		_knockback = _knockback.move_toward(Vector3.ZERO, 25.0 * delta)
	else:
		move = _steer(player, delta) * move_speed
		move = _avoid_light(move)
	velocity = Vector3(move.x, 0.0, move.z)
	move_and_slide()

	if move.length() > 0.1 and _knockback.length() <= 0.2:
		# Turn smoothly toward where we're drifting.
		var target_yaw := atan2(-move.x, -move.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-6.0 * delta))
	_update_yawn(player, delta)
	_animate(delta)


func _update_state(player: Node3D, delta: float) -> void:
	if _frozen_left > 0.0:
		_frozen_left -= delta
		if state != State.FROZEN:
			for part: MeshInstance3D in quilt_parts:
				part.material_override = _material
		state = State.FROZEN
		_material.albedo_color = STUNNED_COLOR if _stunned else FROZEN_COLOR
		return
	if state == State.FROZEN:
		for part: MeshInstance3D in quilt_parts:
			part.material_override = null
	var chase := false
	if player and not player.is_movement_locked():
		var near_me := global_position.distance_to(player.global_position) < notice_range
		var near_home := _home.distance_to(player.global_position) < leash_range
		# Once chasing, keep going until the player leaves the leash.
		chase = near_home and (near_me or state == State.CHASE)
	state = State.CHASE if chase else State.IDLE


## Which way to move this frame (length 0..1), following the navigation path.
func _steer(player: Node3D, delta: float) -> Vector3:
	var goal := _home
	var stop_distance := 0.4
	if state == State.CHASE:
		goal = player.global_position
		stop_distance = yawn_range * 0.6
	var to_goal := goal - global_position
	to_goal.y = 0.0
	if to_goal.length() < stop_distance:
		return Vector3.ZERO

	# Re-plan the path a few times a second rather than every frame.
	_repath_timer -= delta
	if _repath_timer <= 0.0:
		_repath_timer = 0.25
		agent.target_position = goal
	var next := goal
	# The navigation map needs a frame or two after loading before it can plan.
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) > 0 and not agent.is_navigation_finished():
		next = agent.get_next_path_position()
	var direction := next - global_position
	direction.y = 0.0
	if direction.length() < 0.05:
		direction = to_goal
	return direction.normalized()


## Drowsers can't enter light: stop at the edge, or back out if the light moved
## onto us (a lantern was Bent here).
func _avoid_light(move: Vector3) -> Vector3:
	var zone := LightZone.lit_zone_at(get_tree(), global_position)
	if zone:
		var away := global_position - zone.global_position
		away.y = 0.0
		if away.length() < 0.01:
			away = Vector3.FORWARD
		return away.normalized() * move_speed * 1.5
	if move.length() > 0.01 and LightZone.is_lit(get_tree(), global_position + move.normalized() * LIGHT_LOOKAHEAD):
		return Vector3.ZERO
	return move


func _update_yawn(player: Node3D, delta: float) -> void:
	var yawning: bool = state != State.FROZEN and player != null \
		and global_position.distance_to(player.global_position) < yawn_range \
		and not LightZone.is_lit(get_tree(), player.global_position) \
		and not player.is_movement_locked()
	if yawning:
		player.drowsiness.add(drowsiness_per_second * delta)
		if _yawn_sound_cooldown <= 0.0:
			_yawn_sound_cooldown = 2.5
			AudioManager.play_sound_at("yawn", global_position + Vector3.UP)
	# Placeholder "yawn": the drape stretches up and down.
	var target_stretch := 1.0 + (0.18 * sin(Time.get_ticks_msec() / 160.0) if yawning else 0.0)
	body_mesh.scale.y = lerpf(body_mesh.scale.y, target_stretch, 1.0 - exp(-12.0 * delta))


## A slow floaty bob, so it drifts rather than walks.
func _animate(_delta: float) -> void:
	if state == State.FROZEN:
		return
	body_mesh.position.y = 0.15 + sin(Time.get_ticks_msec() / 500.0 + _home.x) * 0.08
