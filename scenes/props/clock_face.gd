extends StaticBody3D
## A clock face that builds its own numbers. The face points along +Z (toward the viewer).
## - hours = 13: the Ch. 1 dream error (clock_13.tscn).
## - tick_speed below 0: a clock running backward (another dream error in the tower).
##   Both go back to a normal clock when noticed (restore_normal, see dream_error.gd).
## - With a BendSpin child: the Ch. 1 time puzzle. Hold E to spin the hands; on
##   release they snap to the nearest hour. The face glows gold at `target_hour`.

## Emitted after the hands snap to an hour (the time puzzle listens to this).
signal settled(hour: int)

const FACE_COLOR := Color(0.95, 0.9, 0.78)
const GOLD := Color(1.0, 0.78, 0.3)
## Luminous paint on the number rims: faint, but readable in the dark.
const LUME := Color(1.0, 0.85, 0.55)
const CLICKS_PER_HOUR := 6

@export_range(1, 24) var hours := 12
@export var radius := 1.2
## Where the hands point, in hours (e.g. 6.0 = six o'clock).
@export var shown_time := 3.25:
	set(value):
		shown_time = value
		_update_hands()
		_update_glow()
## Hours per second the hands move by themselves. Negative = runs backward.
@export var tick_speed := 0.0
## The face glows gold while it shows this hour. -1 = never.
@export var target_hour := -1

var _face_material: StandardMaterial3D
var _snap_tween: Tween
var _turning := false

@onready var numbers: Node3D = $Numbers
@onready var hour_hand: Node3D = $HourHand
@onready var minute_hand: Node3D = $MinuteHand
@onready var face: MeshInstance3D = $Face


## A model around the dial instead of the plain rim and bezel (Chapter 1: the
## brass surround, or the floating stepping-stone dial).
@export var frame: PackedScene


func _ready() -> void:
	if frame:
		$Rim.hide()
		$Bezel.hide()
		add_child(frame.instantiate())
	_build_numbers()
	# Every copy of this scene shares one face material; give this one its own
	# so glowing one clock doesn't light up all of them.
	_face_material = StandardMaterial3D.new()
	_face_material.albedo_color = FACE_COLOR
	face.set_surface_override_material(0, _face_material)
	_update_hands()
	_update_glow()


## A noticed dream error goes back to being an ordinary clock: 12 hours, and
## running forward at real speed (the minute hand creeps, the hour hand barely moves).
func restore_normal() -> void:
	if hours != 12:
		hours = 12
		_build_numbers()
		_update_hands()
	if tick_speed < 0.0:
		tick_speed = 1.0 / 3600.0


func _build_numbers() -> void:
	for old in numbers.get_children():
		old.queue_free()
	for i in range(1, hours + 1):
		var label := Label3D.new()
		label.text = str(i)
		# Smaller numbers when there are extra hours, so they don't overlap.
		label.font_size = 72 if hours <= 12 else 60
		label.outline_size = 10
		label.modulate = Color(0.15, 0.1, 0.2)
		# Labels are unlit; above 1.0 makes the rim glow a little.
		label.outline_modulate = LUME * 1.4
		# Angle measured clockwise from 12 o'clock (straight up).
		var angle := TAU * i / hours
		label.position = Vector3(sin(angle), cos(angle), 0.0) * radius * 0.8 + Vector3(0, 0, 0.06)
		numbers.add_child(label)


func _process(delta: float) -> void:
	if tick_speed != 0.0:
		shown_time += tick_speed * delta


## Move the hands forward by `hours_delta` (BendSpin calls this while E is held).
func spin(hours_delta: float) -> void:
	if _snap_tween:
		_snap_tween.kill()
	_turning = true
	# Only manual winding drives the ratchet. Skip missed clicks on slow frames.
	var previous_step := floori(shown_time * CLICKS_PER_HOUR)
	shown_time += hours_delta
	var step := floori(shown_time * CLICKS_PER_HOUR)
	if step != previous_step:
		var sound := "clock_hour" if step % CLICKS_PER_HOUR == 0 else "clock_turn"
		AudioManager.play_sound_at(sound, global_position, -3.0)


## Click the hands to the nearest whole hour.
func snap() -> void:
	var hour := roundf(shown_time)
	if _snap_tween:
		_snap_tween.kill()
	_turning = true
	_update_glow()
	_snap_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_snap_tween.tween_property(self, "shown_time", hour, 0.25)
	_snap_tween.tween_callback(func():
		_turning = false
		AudioManager.play_sound_at("snap", global_position, -4.0)
		_update_glow()
		settled.emit(current_hour()))


## The hour the hands point at, from 1 to `hours` (12, not 0, at the top).
func current_hour() -> int:
	var hour := posmod(int(roundf(shown_time)), hours)
	return hours if hour == 0 else hour


func is_at_target() -> bool:
	return not _turning and target_hour > 0 and shown_time == roundf(shown_time) and current_hour() == target_hour


func _update_glow() -> void:
	if _face_material == null or target_hour < 1:
		return
	var glowing := is_at_target()
	_face_material.albedo_color = GOLD if glowing else FACE_COLOR
	_face_material.emission_enabled = glowing
	_face_material.emission = GOLD
	_face_material.emission_energy_multiplier = 0.65


func _update_hands() -> void:
	if not is_node_ready():
		return
	# rotation.z turns counter-clockwise, so negate for clockwise hands.
	hour_hand.rotation.z = -TAU * fmod(shown_time, hours) / hours
	minute_hand.rotation.z = -TAU * fmod(shown_time, 1.0)
