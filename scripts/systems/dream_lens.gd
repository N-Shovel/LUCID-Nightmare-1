class_name DreamLens
extends Node
## The Dream Lens: a paper lens Mote folds for Ren in the 1-1 opening.
## Hold Right Click to raise it (or click to toggle, if GameState.lens_toggle is on).
## While it's up:
## - the view zooms in a little and a lens frame covers the edges (HUD),
## - dream errors can be noticed (ONLY while it's up; see aim_ray.gd),
## - you move at half speed, can't sprint and can't Pulse (Bend still works),
## - Mote hides.
## Because it really changes the camera's FOV, anything that checks what's on
## screen (e.g. the Ch. 2 Echoes) automatically sees less while the lens is up.

## Fires when the lens finishes rising (true) or starts lowering (false).
signal raised_changed(raised: bool)

## Field of view while the lens is fully up (the normal view is 75).
@export var zoom_fov := 55.0
## Seconds to raise or lower it.
@export var raise_time := 0.2
## Movement speed multiplier while it's up.
@export var speed_multiplier := 0.5
@export var player: Node
@export var camera: Camera3D

## 0 = down, 1 = fully up. Everything that reacts to the lens reads this.
var amount := 0.0
var _toggled_up := false
var _was_raised := false
var _base_fov := 75.0
@onready var _resonance: AudioStreamPlayer = $Resonance


func _ready() -> void:
	_base_fov = camera.fov


func _process(delta: float) -> void:
	var wants := _wants_up()
	var target := 1.0 if wants else 0.0
	var old := amount
	amount = move_toward(amount, target, delta / raise_time)
	if amount != old:
		# Only touch the FOV while the lens moves, so Pulse's FOV kick still works.
		camera.fov = lerpf(_base_fov, zoom_fov, _smooth(amount))
		_resonance.volume_db = -13.0 + linear_to_db(maxf(0.0001, _smooth(amount)))
		if old == 0.0:
			AudioManager.play_sound("lens")
			_resonance.play()
		elif amount == 0.0:
			_resonance.stop()
	var raised := is_raised()
	if raised != _was_raised:
		_was_raised = raised
		raised_changed.emit(raised)


## Fully up: only then can dream errors be noticed.
func is_raised() -> bool:
	return amount >= 0.99


## Up at all (even halfway): movement is slowed and Pulse is blocked.
func is_in_use() -> bool:
	return amount > 0.0


## Current movement multiplier (1 = lens down).
func movement_multiplier() -> float:
	return lerpf(1.0, speed_multiplier, _smooth(amount))


func _wants_up() -> bool:
	if not GameState.has_ability("lens") or not player.can_act():
		_toggled_up = false
		return false
	if GameState.lens_toggle:
		if Input.is_action_just_pressed("lens"):
			_toggled_up = not _toggled_up
		return _toggled_up
	return Input.is_action_pressed("lens")


## Ease in and out, so the zoom doesn't start or stop abruptly.
func _smooth(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)
