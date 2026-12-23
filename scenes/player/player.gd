extends CharacterBody3D
## First-person player: walking, sprinting, crouching, jumping, swimming, mouse look,
## Pulse, and "falling asleep deeper" (respawning at the last checkpoint).
## Abilities live in child nodes: Pulse, DreamLens, Dawnbreak, EchoCall.
##
## The player's origin is at its FEET. Other scenes find the player through the
## "player" group rather than a direct reference.

## Drowsiness filled up: the HUD fades to black.
signal fell_asleep
## Back at the checkpoint: the HUD fades back in.
signal respawned
## A cutscene took or gave back control. The HUD shows letterbox bars.
signal cutscene_changed(active: bool)

@export_group("Movement")
@export var walk_speed := 4.5
@export var sprint_speed := 7.0
@export var crouch_speed := 2.2
@export var jump_velocity := 5.5
## Multiplies the project's gravity. Above 1 feels less floaty.
@export var gravity_scale := 1.8
## How quickly you reach full speed on the ground (higher = snappier).
@export var ground_acceleration := 12.0
## Steering while in the air (lower = more committed jumps).
@export var air_acceleration := 3.0
## Seconds after walking off a ledge during which a jump still works.
@export var coyote_time := 0.12
## Seconds a jump press is remembered before landing.
@export var jump_buffer_time := 0.12
## Falling below this height counts as falling asleep.
@export var fall_limit := -30.0
## Dropping farther than this many meters in one fall also counts as falling
## asleep, so a missed jump in a tall level (the clock tower) sends you back to
## the checkpoint right away. 0 = off. Level scripts set it.
@export var max_fall_height := 0.0

@export_group("Crouch")
@export var stand_height := 1.8
@export var crouch_height := 1.0
## Distance from the top of the head down to the eyes.
@export var eye_depth := 0.2

@export_group("Swimming")
@export var swim_speed := 3.5
@export var swim_sprint_speed := 5.5
## How quickly swimming speed changes (water resistance).
@export var water_drag := 4.0
## Upward speed when jumping out of the water at the surface.
@export var water_exit_velocity := 8.0

@export_group("Drowsiness")
## Movement speed multiplier when Drowsiness is full.
@export var drowsy_speed_multiplier := 0.5

@export_group("Free-fly (debug)")
## Flying speed in free-fly mode (N, debug builds only).
@export var fly_speed := 8.0
## Flying speed while Shift is held.
@export var fly_fast_speed := 20.0

## Debug free-fly (noclip): no gravity, Ren flies through walls and nothing can
## hurt them. Toggle with N or the F1 menu; see set_freefly().
var freefly := false
## The collision mask Ren walks with, put back when free-fly ends.
var _walk_collision_mask := 0

## Extra slow-down other systems can set (e.g. the heavy pull near the Tide Keeper).
var speed_multiplier := 1.0
## Added to the normal eye height. Cutscenes lower it to sit or kneel.
var eye_offset := 0.0
## Set by the water volume each frame; read by the HUD.
var head_underwater := false
var is_swimming := false
## Ch. 3 (the Drowned House): the water is still and Ren floats in place when
## they stop, so floating counts as "safe ground" for cutscenes and blocking
## dialogue (see is_on_safe_ground). Area scripts turn it on; nothing may push
## Ren around while it's on (comfort currents turn it off for their fight).
var calm_water := false
## Water currents pulling Ren along (source node -> velocity in m/s), e.g. a
## comfort zone drawing Ren in. Swimming adds them all to Ren's own movement.
var _flows: Dictionary = {}

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _coyote_left := 0.0
var _jump_buffer_left := 0.0
var _crouching := false
var _asleep := false
var _in_cutscene := false
## Seconds left during which a knockback ignores movement keys.
var _knockback_left := 0.0
## Height of the last ground we stood on (for max_fall_height).
var _fall_start_y := 0.0
var _water_volumes: Array[Area3D] = []

@onready var head: Node3D = $Head
@onready var footsteps := $Footsteps
@onready var jump_sound: AudioStreamPlayer = $Jump
@onready var camera: Camera3D = $Head/Camera3D
@onready var aim: RayCast3D = $Head/Camera3D/AimRay
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var lucidity: Lucidity = $Lucidity
@onready var drowsiness: Drowsiness = $Drowsiness
@onready var air: Air = $Air
@onready var pulse: Pulse = $Pulse
@onready var lens: DreamLens = $DreamLens
@onready var dawnbreak: Dawnbreak = $Dawnbreak
@onready var echo_call: EchoCall = $EchoCall
@onready var hud: CanvasLayer = $HUD
@onready var mote: Node3D = $Head/Camera3D/Mote
@onready var _capsule: CapsuleShape3D = collision_shape.shape
@onready var _base_fov: float = camera.fov


func _ready() -> void:
	add_to_group("player")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Each shape resource is shared between copies of a scene; make ours unique
	# so crouching doesn't resize some other player's capsule.
	_capsule = _capsule.duplicate()
	collision_shape.shape = _capsule
	_set_body_height(stand_height)
	drowsiness.filled.connect(fall_asleep)
	# Lucidity carries over from the previous area.
	lucidity.value = GameState.player_lucidity
	if GameState.resuming:
		global_position = GameState.checkpoint_position
		rotation.y = GameState.checkpoint_yaw
	# Wherever the area starts you is the first checkpoint.
	GameState.set_checkpoint(global_position, rotation.y)
	_fall_start_y = global_position.y
	if GameState.sleep_deeper:
		_sleep_on_arrival()


func _exit_tree() -> void:
	GameState.player_lucidity = lucidity.value


## False while dialogue, a respawn, or a cutscene has control.
func can_act() -> bool:
	return not _asleep and not _in_cutscene and not DialogueManager.is_blocking()


## True while blocking dialogue or a cutscene holds the player still. The rule
## for the whole game: a player who can't move can't be hurt. So while this is
## true, Drowsiness can't rise, Air doesn't drain, hazards don't knock you
## around and nothing but falling out of the world puts you to sleep.
func is_movement_locked() -> bool:
	return _in_cutscene or DialogueManager.is_blocking()


## True while nothing may hurt Ren: movement is locked, or debug free-fly is on.
## Drowsiness and Air read this.
func is_protected() -> bool:
	return is_movement_locked() or freefly


## Safe to lock movement here? Standing on solid ground that isn't moving (not
## riding a gear), not swimming or being knocked back, and no enemy is chasing
## within `danger_radius` meters. Blocking dialogue and cutscenes wait for this
## first (Cutscene.wait_until_safe).
func is_on_safe_ground(danger_radius: float = 10.0) -> bool:
	if freefly and not _asleep:
		# Nothing can hurt a free-flying Ren, so a cutscene may start mid-air
		# (Ren just hovers there until it ends).
		return true
	if _asleep or _knockback_left > 0.0:
		return false
	if is_swimming and calm_water and _flows.is_empty():
		# Floating in still water (Ch. 3): stopping here is as safe as standing.
		pass
	elif is_swimming or not is_on_floor():
		return false
	elif get_platform_velocity().length() > 0.05 or get_floor_normal().y < 0.9:
		return false
	return not _is_attacked(danger_radius)


## An enemy is chasing or fighting Ren within `radius` meters.
func _is_attacked(radius: float) -> bool:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy.has_method("is_threatening") and enemy.is_threatening() 				and enemy.global_position.distance_to(global_position) < radius:
			return true
	return false


## Being attacked, or falling with nothing underneath to land on? Leaving the game
## now has a price (see SaveManager.leave_game).
func is_in_danger() -> bool:
	if _asleep or is_protected():
		return false
	if _is_attacked(10.0):
		return true
	if is_on_floor() or is_swimming or global_position.y >= _fall_start_y:
		return false
	var below := Vector3(global_position.x, fall_limit, global_position.z)
	var ray := PhysicsRayQueryParameters3D.create(global_position, below, collision_mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## False while Ren is falling asleep (the screen fades to black). Things that
## react to being looked at (Echoes, SightCheck) treat Ren as not seeing then.
func eyes_open() -> bool:
	return not _asleep


## Cutscenes call this to take away (true) or give back (false) control.
func set_cutscene_mode(active: bool) -> void:
	_in_cutscene = active
	if active:
		velocity = Vector3.ZERO
	cutscene_changed.emit(active)


func is_in_cutscene() -> bool:
	return _in_cutscene


## Pendulums and other hazards shove the player. Movement keys are ignored briefly
## so the hit actually carries you (off the platform, usually).
func apply_knockback(impulse: Vector3) -> void:
	if is_protected():
		return
	velocity = impulse
	_knockback_left = 0.35


func _unhandled_input(event: InputEvent) -> void:
	# Mouse look: turn the whole body left/right, tilt only the head up/down.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _asleep and not _in_cutscene:
		rotate_y(-event.relative.x * GameState.mouse_sensitivity)
		head.rotate_x(-event.relative.y * GameState.mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-89.0), deg_to_rad(89.0))
	# Clicking back into the window after alt-tab re-captures the mouse.
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("freefly") and OS.is_debug_build() and can_act():
		set_freefly(not freefly)
	elif event.is_action_pressed("pulse") and can_act() and not lens.is_in_use():
		if pulse.try_pulse():
			_fov_kick()


func _physics_process(delta: float) -> void:
	_update_water_state()
	var walking := false
	if freefly:
		_fly()
	elif is_swimming:
		_swim(delta)
	else:
		var input := _move_input()
		walking = input != Vector2.ZERO and _knockback_left <= 0.0
		_walk(delta, input)
	var was_grounded := is_on_floor()
	var fall_speed := -velocity.y
	move_and_slide()
	if freefly or is_swimming or not is_on_floor() or not can_act() or _knockback_left > 0.0:
		footsteps.reset_stride()
	elif not was_grounded and fall_speed > 3.0:
		footsteps.land(fall_speed)
	elif walking:
		var relative := get_real_velocity() - get_platform_velocity()
		footsteps.advance(Vector2(relative.x, relative.z).length(), delta, _crouching)
	else:
		footsteps.reset_stride()
	if not freefly:
		# Ctrl means "fly down" while free-flying, not crouch.
		_update_crouch(delta)
	_check_fall()


func _check_fall() -> void:
	if _asleep or freefly:
		return
	if is_on_floor() or is_swimming or is_movement_locked():
		_fall_start_y = global_position.y
	if global_position.y < fall_limit:
		# Out of the world: this one happens even while movement is locked.
		fall_asleep(true)
	elif max_fall_height > 0.0 and _fall_start_y - global_position.y > max_fall_height:
		fall_asleep()


# --- Walking -----------------------------------------------------------------

func _walk(delta: float, input: Vector2) -> void:
	if is_on_floor():
		_coyote_left = coyote_time
	else:
		_coyote_left -= delta
		velocity.y -= _gravity * gravity_scale * delta

	_jump_buffer_left -= delta
	if Input.is_action_just_pressed("jump") and can_act():
		_jump_buffer_left = jump_buffer_time
	if _jump_buffer_left > 0.0 and _coyote_left > 0.0 and not _crouching:
		velocity.y = jump_velocity
		jump_sound.pitch_scale = randf_range(0.96, 1.04)
		jump_sound.play()
		_jump_buffer_left = 0.0
		_coyote_left = 0.0

	if _knockback_left > 0.0:
		_knockback_left -= delta
		return

	# transform.basis turns "forward on the keyboard" into "forward where I'm facing".
	var direction := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized()
	var target := direction * _current_speed(input)
	var accel := ground_acceleration if is_on_floor() else air_acceleration
	# exp() makes the smoothing the same at any frame rate.
	var blend := 1.0 - exp(-accel * delta)
	velocity.x = lerpf(velocity.x, target.x, blend)
	velocity.z = lerpf(velocity.z, target.z, blend)


func _move_input() -> Vector2:
	if not can_act():
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


func _current_speed(input: Vector2) -> float:
	var speed := walk_speed
	if _crouching:
		speed = crouch_speed
	elif Input.is_action_pressed("sprint") and input.y < 0.0 and not lens.is_in_use():
		speed = sprint_speed
	return speed * _drowsy_multiplier() * speed_multiplier * lens.movement_multiplier()


## Heavier legs as Drowsiness rises (barely noticeable at first, strong near full).
func _drowsy_multiplier() -> float:
	return lerpf(1.0, drowsy_speed_multiplier, pow(drowsiness.ratio(), 1.5))


# --- Crouching ---------------------------------------------------------------

func _update_crouch(delta: float) -> void:
	var wants_crouch := Input.is_action_pressed("crouch") and can_act() and not is_swimming
	if wants_crouch:
		_crouching = true
	elif _crouching and _can_stand_up():
		_crouching = false
	var target_height := crouch_height if _crouching else stand_height
	_set_body_height(move_toward(_capsule.height, target_height, 6.0 * delta))


func _can_stand_up() -> bool:
	# Would moving up by the missing height hit a ceiling?
	var missing := stand_height - _capsule.height
	return not test_move(global_transform, Vector3.UP * missing)


func _set_body_height(height: float) -> void:
	_capsule.height = height
	collision_shape.position.y = height / 2.0
	head.position.y = height - eye_depth + eye_offset


# --- Swimming ----------------------------------------------------------------

## Water volumes call these when the player enters/leaves them.
func enter_water(volume: Area3D) -> void:
	if not volume in _water_volumes:
		_water_volumes.append(volume)


func exit_water(volume: Area3D) -> void:
	_water_volumes.erase(volume)


func _update_water_state() -> void:
	var surface := -INF
	for volume in _water_volumes:
		surface = maxf(surface, volume.get_surface_y())
	var chest_y := global_position.y + 1.2
	is_swimming = chest_y < surface
	head_underwater = camera.global_position.y < surface
	air.underwater = head_underwater


func _swim(delta: float) -> void:
	var input := _move_input()
	# Swim toward where the camera looks (so looking down + W dives).
	var direction := camera.global_basis * Vector3(input.x, 0.0, input.y)
	if can_act():
		direction += Vector3.UP * Input.get_axis("crouch", "jump")
	direction = direction.limit_length(1.0)
	var speed := swim_sprint_speed if Input.is_action_pressed("sprint") else swim_speed
	var target := direction * speed * _drowsy_multiplier() * speed_multiplier * lens.movement_multiplier()
	# Currents carry Ren along, but never while a cutscene or dialogue holds them.
	if not is_movement_locked() and not _asleep:
		target += _total_flow()
	velocity = velocity.lerp(target, 1.0 - exp(-water_drag * delta))

	var surface := -INF
	for volume in _water_volumes:
		surface = maxf(surface, volume.get_surface_y())
	var head_near_surface := camera.global_position.y > surface - 0.4
	if head_near_surface and Input.is_action_just_pressed("jump") and can_act():
		# Jump out of the water onto a ledge.
		velocity.y = water_exit_velocity
	elif camera.global_position.y > surface + 0.25 and velocity.y > 0.0:
		# Float at the surface instead of bouncing in and out of the water.
		velocity.y = 0.0


## A current pulls Ren with `flow` (m/s) while swimming, until clear_flow(source).
func set_flow(source: Object, flow: Vector3) -> void:
	_flows[source] = flow


func clear_flow(source: Object) -> void:
	_flows.erase(source)


func _total_flow() -> Vector3:
	var total := Vector3.ZERO
	for source in _flows.keys():
		if is_instance_valid(source):
			total += _flows[source]
		else:
			_flows.erase(source)
	return total


## Called by Warm Memory bubbles.
func refill_air(amount: float) -> void:
	air.add(amount)


# --- Free-fly (debug) ------------------------------------------------------------

## Debug free-fly (noclip), like the Proto Controller's "can_freefly": no gravity,
## no collision with the world, and nothing can hurt Ren. Turning it off drops Ren
## back into normal walking right where they are. Only in debug builds.
func set_freefly(on: bool) -> void:
	if on == freefly or (on and not OS.is_debug_build()):
		return
	freefly = on
	velocity = Vector3.ZERO
	if on:
		# Clearing the MASK means nothing blocks Ren's movement. The collision
		# LAYER stays, so triggers, water, checkpoints and exits still notice Ren.
		_walk_collision_mask = collision_mask
		collision_mask = 0
		_knockback_left = 0.0
	else:
		collision_mask = _walk_collision_mask
		# A fall starts from here, not from wherever Ren last stood.
		_fall_start_y = global_position.y


## WASD flies where the camera looks, Space up, Ctrl down, Shift faster.
func _fly() -> void:
	var input := _move_input()
	var direction := camera.global_basis * Vector3(input.x, 0.0, input.y)
	if can_act():
		direction += Vector3.UP * Input.get_axis("crouch", "jump")
	var speed := fly_fast_speed if Input.is_action_pressed("sprint") else fly_speed
	velocity = direction.limit_length(1.0) * speed


# --- Falling asleep and respawning ---------------------------------------------

## `forced` = even while movement is locked (only for falling out of the world).
func fall_asleep(forced: bool = false) -> void:
	# Free-fly ignores even `forced`: flying below the world doesn't count.
	if _asleep or freefly or (is_movement_locked() and not forced):
		return
	_asleep = true
	velocity = Vector3.ZERO
	# The penalty: Drowsiness can't drain as low as before (see drowsiness.gd).
	GameState.raise_drowsiness_floor()
	# Saved at once, so leaving can't undo it.
	GameState.sleep_deeper = false
	SaveManager.save_game()
	fell_asleep.emit()
	# Wait for the HUD's fade to black, then move back to the checkpoint.
	await get_tree().create_timer(1.6).timeout
	global_position = GameState.checkpoint_position
	_fall_start_y = global_position.y
	rotation.y = GameState.checkpoint_yaw
	head.rotation.x = 0.0
	velocity = Vector3.ZERO
	drowsiness.value = drowsiness.minimum()
	air.value = air.max_value
	await get_tree().create_timer(0.4).timeout
	# Wake up free of every current; whatever still pulls sets its flow again.
	_flows.clear()
	_asleep = false
	respawned.emit()


## Continue after leaving in danger: fall asleep once the loading screen is gone.
func _sleep_on_arrival() -> void:
	await get_tree().physics_frame
	while LoadingScreen.is_busy():
		await get_tree().process_frame
	fall_asleep(true)


## A quick widen-and-return of the view so Pulse feels like a push.
func _fov_kick() -> void:
	var tween := create_tween()
	tween.tween_property(camera, "fov", _base_fov + 6.0, 0.06)
	tween.tween_property(camera, "fov", _base_fov, 0.25)
