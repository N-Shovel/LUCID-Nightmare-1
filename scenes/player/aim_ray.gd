extends RayCast3D
## The player's gaze: a ray from the center of the screen.
## Handles everything done by LOOKING at things:
## - Noticing: look at a DreamError through the raised Dream Lens for ~0.6 s.
## - Interact: TAP E on an Interactable.
## - Bend: HOLD E on a Bendable (spends Lucidity).
## The HUD listens to the signals below to draw the prompt and progress rings.

## Emitted when what we're aiming at changes. `target` has any of the keys
## "dream_error", "interactable", "bendable" (only ones that are usable right now).
signal target_changed(target: Dictionary)
signal notice_progress(ratio: float)
signal bend_progress(ratio: float)
signal noticed(dream_error: DreamError)

## A press shorter than this is a TAP (interact); longer is a HOLD (Bend).
## Only matters for objects that can be both interacted with and bent.
const TAP_TIME := 0.25
## How many parents above the hit collider to search for components.
const COMPONENT_SEARCH_DEPTH := 3

@export var player: Node
@export var lucidity: Lucidity

var target: Dictionary = {}
var _notice_timer := 0.0
## Seconds E has been held; -1 when E isn't being held (or the press was used up).
var _hold_time := -1.0
var _bend_timer := 0.0
var _bending := false
var _charge_sound: AudioStreamPlayer3D
## The continuous bend being held right now (clock hands), or null.
var _holding: Bendable = null


func _physics_process(delta: float) -> void:
	# Something we were aiming at may have been deleted (e.g. a picked-up fragment).
	for key in target.keys():
		if not is_instance_valid(target[key]):
			target.erase(key)
	var found := _find_target()
	if not _same_target(found, target):
		_set_target(found)
	_update_noticing(delta)
	_update_use(delta)


## Look at what the ray hit and collect the usable components on it.
func _find_target() -> Dictionary:
	if not is_colliding():
		return {}
	var distance := global_position.distance_to(get_collision_point())
	var result := {}
	var node: Node = get_collider()
	for i in COMPONENT_SEARCH_DEPTH + 1:
		if node == null:
			break
		for child in node.get_children():
			# Dream errors only count while the Dream Lens is fully up.
			if child is DreamError and not result.has("dream_error") and not child.is_noticed and distance <= child.max_range and player.lens.is_raised():
				result["dream_error"] = child
			elif child is Interactable and not result.has("interactable") and child.enabled and distance <= child.max_range:
				result["interactable"] = child
			elif child is Bendable and not result.has("bendable") and child.can_bend() and distance <= child.max_range and GameState.has_ability("bend"):
				result["bendable"] = child
		node = node.get_parent()
	return result


func _same_target(a: Dictionary, b: Dictionary) -> bool:
	for key in ["dream_error", "interactable", "bendable"]:
		if a.get(key) != b.get(key):
			return false
	return true


func _set_target(new_target: Dictionary) -> void:
	if target.get("bendable"):
		target["bendable"].set_highlighted(false)
	target = new_target
	if target.get("bendable"):
		target["bendable"].set_highlighted(true)
	_notice_timer = 0.0
	notice_progress.emit(0.0)
	_cancel_use()
	target_changed.emit(target)


func _update_noticing(delta: float) -> void:
	var dream_error: DreamError = target.get("dream_error")
	# A cutscene turning the camera toward something doesn't count as noticing it.
	if dream_error == null or dream_error.is_noticed or player.is_in_cutscene():
		return
	_notice_timer += delta
	notice_progress.emit(_notice_timer / dream_error.notice_time)
	if _notice_timer >= dream_error.notice_time:
		dream_error.notice()
		lucidity.add(dream_error.lucidity_reward)
		AudioManager.play_sound("chime")
		noticed.emit(dream_error)
		notice_progress.emit(0.0)
		# The dream error is used up; refresh so the HUD prompt updates.
		_set_target(_find_target())


func _update_use(delta: float) -> void:
	if not player.can_act():
		_cancel_use()
		return
	var interactable: Interactable = target.get("interactable")
	var bendable: Bendable = target.get("bendable")

	if Input.is_action_just_pressed("interact"):
		_hold_time = 0.0
		if interactable and not bendable:
			# Nothing to Bend here, so act right away instead of waiting for release.
			interactable.interact(player)
			_hold_time = -1.0
		return

	if _hold_time < 0.0:
		return

	if Input.is_action_pressed("interact"):
		_hold_time += delta
		# If the object can also be interacted with, wait to see if this is a tap.
		var hold_needed := TAP_TIME if interactable else 0.0
		if bendable and _hold_time >= hold_needed:
			_update_bend(bendable, delta)
	else:
		# E was released.
		if not _bending and interactable:
			interactable.interact(player)
		_cancel_use()


func _update_bend(bendable: Bendable, delta: float) -> void:
	var cost := bendable.cost_for(lucidity.value)
	if not _bending:
		if lucidity.value < cost:
			GameState.show_message("Not enough Lucidity")
			AudioManager.play_sound("fail")
			_hold_time = -1.0
			return
		_bending = true
		_bend_timer = 0.0
		if not bendable.continuous and bendable.charge_sound:
			_charge_sound = bendable.charge_sound
			_charge_sound.pitch_scale = _charge_sound.stream.get_length() / bendable.bend_time
			_charge_sound.play()
		if bendable.continuous:
			# Pay once up front, then it keeps going until E is released.
			lucidity.try_spend(cost)
			_holding = bendable
			bendable.hold_started()
	if bendable.continuous:
		bendable.hold_tick(delta)
		bend_progress.emit(1.0)
		return
	_bend_timer += delta
	bend_progress.emit(_bend_timer / bendable.bend_time)
	if _bend_timer >= bendable.bend_time:
		lucidity.try_spend(cost)
		bendable.bend()
		_cancel_use()
		_set_target(_find_target())


func _cancel_use() -> void:
	# The target may already have changed by the time this runs.
	if is_instance_valid(_charge_sound):
		_charge_sound.stop()
	_charge_sound = null
	if _bending:
		bend_progress.emit(0.0)
	if _holding:
		# Clear first: hold_released() can change what the ray targets.
		var released := _holding
		_holding = null
		if is_instance_valid(released):
			released.hold_released()
	_bending = false
	_bend_timer = 0.0
	_hold_time = -1.0
