extends Node3D
## The Lamplighter: a lanky old man with a lantern for a head.
## Area 1-2 uses him for the rooftop sighting; the boss fight (area 1-boss) drives
## him through scenes/bosses/lamplighter_fight.gd. This script only knows how to
## MOVE and LOOK (glide, reach, swing, pant, kneel...). The fight decides when.
##
## Being hit: Pulse calls apply_pulse() and Bend-freeze calls freeze(); both just
## pass the news on through the `pulsed` / `frozen` signals, so the fight script
## decides whether the hit counts (shielded, out of breath...).
## The body is a rigged model (Body); his right arm bone follows the ArmRight pivot.

signal pulsed(impulse: Vector3)
signal frozen(seconds: float)

const HEAD_COLOR := Color(1, 0.6, 0.2)
const CRACKED_HEAD_COLOR := Color(1, 0.3, 0.1)
## Multiplies the body texture (white = its own colors).
const COAT_COLOR := Color.WHITE
const FROZEN_COAT_COLOR := Color(0.45, 0.65, 0.95)

## Mote's enemy warnings show a chevron while this is true (the fight sets it).
var threatening := false

@onready var head: Node3D = $Head
@onready var head_light: OmniLight3D = $Head/Light
@onready var head_glow: MeshInstance3D = $Head/Glow
@onready var arm: Node3D = $ArmRight
@onready var shield: MeshInstance3D = $Shield
@onready var swing_arc: MeshInstance3D = $SwingArc
@onready var freeze_bend: BendFreeze = $Freeze
@onready var skeleton: Skeleton3D = $Body.find_children("*", "Skeleton3D", true, false)[0]

## Phase 2 aura: dark purple wisps and light pouring off his body (set_aura).
const AURA_COLOR := Color(0.32, 0.04, 0.72)
var _aura_on := false
var _aura: CPUParticles3D
var _aura_light: OmniLight3D
var _aura_tween: Tween
var _shield_cracks := 0
## After the Dusk Lantern shatters: pink motes from its heart circle him and
## are his only light (gather_motes). Each: {node, start, control, wait, fly,
## age, angle, radius, height, speed}.
var _motes: Array[Dictionary] = []
var _mote_light: OmniLight3D

var _head_material: StandardMaterial3D
var _coat_material: StandardMaterial3D
var _arc_material: StandardMaterial3D
## Head brightness set by set_head_brightness (flicker and pant wobble around it).
var _brightness := 1.0
var _flicker := false
var _panting := false
var _pant_serial := -1
## The current glide or stagger. A new move cancels the old one, so a knockback
## can interrupt a glide cleanly.
var _move_tween: Tween
## Bone posing (the model has no animations: his limbs are turned in code).
## _pose holds each bone's extra turn as Vector3(pitch, roll, yaw) in radians:
## pitch = forward around his sideways axis (arms and thighs swing forward,
## knees and elbows bend), roll = outward around his forward axis (positive
## lifts the RIGHT arm out to the side, negative the left), yaw = around his up
## axis (positive twists the spine to his left). A child bone's turn adds to
## its parent's (an elbow bends relative to the upper arm).
const POSED_BONES := ["Spine", "LeftUpLeg", "LeftLeg", "RightUpLeg", "RightLeg",
		"LeftArm", "LeftForeArm", "RightArm", "RightForeArm", "Neck", "Head"]
## Bones that point UP from their joint (their pitch is flipped, see _apply_pose).
const UPWARD_BONES := ["Spine", "Neck", "Head"]
var _pose := {}
var _bones := {}
## How fast each bone catches up with its pose (per second; higher = tighter).
## Legs stay tight so the feet match the ground; forearms and head trail a little
## behind the body for follow-through. Not listed = 18.
const BONE_SMOOTHING := {"Spine": 20.0, "LeftUpLeg": 26.0, "RightUpLeg": 26.0, "LeftLeg": 24.0,
		"RightLeg": 24.0, "LeftArm": 16.0, "RightArm": 16.0, "LeftForeArm": 11.0,
		"RightForeArm": 11.0, "Neck": 14.0, "Head": 12.0}
## False until the first frame is posed (that one snaps straight to the pose).
var _pose_settled := false
var _pitch_axis := Vector3.RIGHT
var _roll_axis := Vector3.BACK
var _yaw_axis := Vector3.UP
## Which pose_to() call owns each bone right now (its serial number). When two
## gestures overlap, the newer one wins the bones it names and the older one
## stops touching them, so the two never fight (that fight was the "snapping").
var _pose_claim := {}
var _pose_serial := 0
## Walking: how much of the walk cycle shows (0..1) and where in the stride he is.
## The stride is locked to the ground he actually covers, so his feet don't
## slide when a glide speeds up or slows down.
const STRIDE := 1.8
var _walk_amount := 0.0
var _walk_phase := 0.0
var _walk_tween: Tween
## How far the whole body is lowered (crouching before and after a leap), meters.
var _crouch := 0.0
var _crouch_tween: Tween
var _brightness_tween: Tween
## How he's moving (smoothed), for weight: he leans into a start, leans back as
## he brakes, and his torso trails behind when he whips around.
var _velocity := Vector3.ZERO
var _forward_accel := 0.0
var _yaw_rate := 0.0
var _last_position := Vector3.ZERO
var _last_yaw := 0.0
## Seconds since he spawned (breathing), and whether a Bend has frozen him.
var _time := 0.0
var _frozen := false
## The Effekseer ice dome around him while frozen (null without the plugin).
var _ice_dome: Node3D
## The idle animation: how much shows (0..1), the extra drop of the body as he
## shifts his weight, the current fidget's head turn (degrees) and when the
## next fidget may come. _rest_serial = the rest_pose() that put him at rest.
var _idle := 0.0
var _idle_drop := 0.0
var _fidget := Vector3.ZERO
var _fidget_tween: Tween
var _fidget_in := 6.0
var _rest_serial := 0
## Whole-body turns made by attack keyframes (the swing).
var _yaw_tween: Tween
## His facing when the swing's wind-up began (the swing turns him around it).
var _swing_base_yaw := 0.0
## An attack is playing (_attack_token tells overlapping attacks apart).
var _attacking := false
var _attack_token := 0
## The current walk's direction, and whether he turns to face it himself.
var _glide_dir := Vector3.ZERO
var _face_heading := false
## Turning: how quickly he eases into a new facing, and his top turn speed
## (radians per second; 3.5 = half a turn in about a second).
const TURN_EASE := 6.0
const TURN_SPEED := 3.5
var _smoke_blob: GradientTexture2D
## The head-lantern light follows the model's head bone (crouching, leaning).
var _head_bone := -1
## The Head node (light, glow, glass cracks) relative to the head bone: it
## follows the bone's turns too, so the cracks stay on the glass when he leans.
var _head_offset := Transform3D.IDENTITY
## How cracked the glass is: 0 = whole .. 4 = every pane cracked (see set_crack_level).
var _crack_level := 0
var _crack_panes: Array[MeshInstance3D] = []
## The lantern head is a hexagon of glass; its panes sit this far from the middle.
const GLASS_APOTHEM := 0.142
## How many panes show cracks at each level (front pane first, then around).
const PANES_PER_LEVEL := [0, 1, 3, 5, 6]


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("pulse_target")
	_head_material = head_glow.get_active_material(0).duplicate()
	head_glow.material_override = _head_material
	# His own copy of the body material, tinted for Freeze and flashed by hits.
	for piece: MeshInstance3D in $Body.find_children("*", "MeshInstance3D", true, false):
		_coat_material = piece.get_active_material(0).duplicate()
		_coat_material.albedo_color = COAT_COLOR
		piece.material_override = _coat_material
	for bone_name in POSED_BONES:
		var index := skeleton.find_bone("mixamorig_" + bone_name)
		if index >= 0:
			_bones[bone_name] = index
	# His sideways (X) and forward (Z) axes, seen from the skeleton.
	var to_skeleton := (skeleton.global_transform.affine_inverse() * global_transform).basis.orthonormalized()
	_pitch_axis = (to_skeleton * Vector3.RIGHT).normalized()
	_roll_axis = (to_skeleton * Vector3.BACK).normalized()
	_yaw_axis = (to_skeleton * Vector3.UP).normalized()
	_last_position = global_position
	_last_yaw = rotation.y
	_head_bone = skeleton.find_bone("mixamorig_Head")
	if _head_bone >= 0:
		_head_offset = _head_bone_transform().affine_inverse() * head.transform
	_build_crack_panes()
	# A soft round blob for the teleport smoke, drawn in code (no texture file
	# needed). Made here so it's ready before the first puff.
	_smoke_blob = GradientTexture2D.new()
	_smoke_blob.fill = GradientTexture2D.FILL_RADIAL
	_smoke_blob.fill_from = Vector2(0.5, 0.5)
	_smoke_blob.fill_to = Vector2(1.0, 0.5)
	_smoke_blob.gradient = _gradient([Color.WHITE, Color(1, 1, 1, 0)], [0.0, 1.0])
	_arc_material = swing_arc.get_active_material(0).duplicate()
	swing_arc.material_override = _arc_material
	shield.visible = false
	swing_arc.visible = false
	_build_aura()


func _process(delta: float) -> void:
	# Walking somewhere: face the way he's going (glide_to with turn on).
	if _face_heading and _glide_dir != Vector3.ZERO and not _frozen:
		turn_toward(atan2(-_glide_dir.x, -_glide_dir.z), delta)
	_apply_pose(delta)
	# Flickering (head-lantern failing) and panting (out of breath) both wobble
	# the head light around its set brightness.
	var t := Time.get_ticks_msec() / 1000.0
	var amount := _brightness
	if _flicker:
		amount *= 0.55 + 0.45 * absf(sin(t * 23.0) * sin(t * 7.0))
	if _panting:
		amount *= 0.45 + 0.25 * sin(t * 6.0)
	head_light.light_energy = 3.0 * amount
	_head_material.emission_energy_multiplier = 3.0 * amount
	_update_motes(delta)


## Turn every posed bone. Four layers add up: the gesture pose (_pose), the walk
## cycle, the "weight" layer (leaning with speed, torso trailing a turn,
## breathing) and ArmRight's raise (rotation.x, which reach/raise_arm animate).
func _apply_pose(delta: float) -> void:
	_time += delta
	_update_idle(delta)
	var moved := _track_motion(delta)
	var walk := {}
	var stride := 0.0
	# Turning on the spot: small steps in place, so he doesn't spin like a
	# figure on a turntable (not during an attack, whose keys pose the legs).
	var turn_steps := 0.0
	if not _attacking and not _frozen and _walk_amount < 1.0:
		turn_steps = clampf(absf(_yaw_rate) / 3.0, 0.0, 0.6) * (1.0 - _walk_amount)
		_walk_phase += absf(_yaw_rate) * delta * 2.0
	var legs := _walk_amount + turn_steps
	if legs > 0.0:
		# Legs move with the ground covered: half a leg cycle per STRIDE meters.
		# Walking backwards (phase 1, he drifts while facing Ren) runs it in reverse.
		var forward := _flat_forward()
		var backwards := moved.dot(forward) < -0.3 * moved.length()
		_walk_phase += moved.length() / STRIDE * PI * (-1.0 if backwards else 1.0)
		# Long strides when he hurries, short ones as he slows down.
		stride = clampf(_velocity.length() / 2.5, 0.35, 1.0)
		var swing := sin(_walk_phase)
		# Thighs swing opposite each other; a knee bends while its leg swings
		# forward (lifting the foot); arms swing opposite the legs, elbows a
		# little bent; the hips sway over the standing leg.
		walk["LeftUpLeg"] = Vector3(28.0 * swing * stride, 0.0, 0.0)
		walk["RightUpLeg"] = Vector3(-28.0 * swing * stride, 0.0, 0.0)
		walk["LeftLeg"] = Vector3(-45.0 * maxf(cos(_walk_phase), 0.0) * stride, 0.0, 0.0)
		walk["RightLeg"] = Vector3(-45.0 * maxf(-cos(_walk_phase), 0.0) * stride, 0.0, 0.0)
		walk["LeftArm"] = Vector3(-20.0 * swing * stride, -4.0, 0.0)
		walk["RightArm"] = Vector3(20.0 * swing * stride, 4.0, 0.0)
		walk["LeftForeArm"] = Vector3(12.0 + 8.0 * maxf(-swing, 0.0), 0.0, 0.0)
		walk["RightForeArm"] = Vector3(12.0 + 8.0 * maxf(swing, 0.0), 0.0, 0.0)
		walk["Spine"] = Vector3(4.0, 4.0 * swing, -5.0 * swing * stride)
	var weight := _weight_layer()
	for bone_name in _bones:
		var turn: Vector3 = _pose.get(bone_name, Vector3.ZERO) \
				+ (walk.get(bone_name, Vector3.ZERO) * legs + weight.get(bone_name, Vector3.ZERO)) * (PI / 180.0)
		if bone_name == "RightArm":
			turn.x += arm.rotation.x
		elif bone_name in UPWARD_BONES:
			# The spine points UP, so turning it the same way as a hanging limb
			# would lean him back: flip it, so a positive pitch leans him forward.
			turn.x = -turn.x
		_turn_bone(_bones[bone_name], turn, delta, BONE_SMOOTHING.get(bone_name, 18.0))
	_pose_settled = true
	# A small bob with each step, and the crouch; the head light follows the head.
	var bob := absf(sin(_walk_phase)) * 0.08 * legs * maxf(stride, 0.5)
	$Body.position.y = -_crouch - bob - _idle_drop
	if _head_bone >= 0:
		head.transform = _head_bone_transform() * _head_offset


## His facing on the floor (he looks along -Z).
func _flat_forward() -> Vector3:
	var forward := -global_basis.z
	forward.y = 0.0
	return forward.normalized() if forward.length() > 0.001 else Vector3.FORWARD


## Measure how he moved since last frame and smooth it. Returns the flat move.
## Teleports and hidden frames don't count (no lurch when he reappears).
func _track_motion(delta: float) -> Vector3:
	var moved := global_position - _last_position
	moved.y = 0.0
	var turned := wrapf(rotation.y - _last_yaw, -PI, PI)
	_last_position = global_position
	_last_yaw = rotation.y
	if delta <= 0.0 or not visible or moved.length() > 2.0 or absf(turned) > 1.2:
		return Vector3.ZERO
	var old_forward_speed := _velocity.dot(_flat_forward())
	_velocity = _velocity.lerp(moved / delta, 1.0 - exp(-10.0 * delta))
	var accel := (_velocity.dot(_flat_forward()) - old_forward_speed) / delta
	_forward_accel = lerpf(_forward_accel, accel, 1.0 - exp(-8.0 * delta))
	_yaw_rate = lerpf(_yaw_rate, turned / delta, 1.0 - exp(-12.0 * delta))
	return moved


## The "weight" layer, in DEGREES: he leans into a start and back as he brakes,
## his torso trails behind when he whips around (and catches up after: the
## follow-through), and when he stands he breathes (heaving when out of breath).
## A frozen Lamplighter holds perfectly still.
func _weight_layer() -> Dictionary:
	if _frozen:
		return {}
	var forward_speed := _velocity.dot(_flat_forward())
	var lean := clampf(forward_speed * 2.0 + _forward_accel * 1.5, -10.0, 15.0)
	var twist := clampf(-rad_to_deg(_yaw_rate) * 0.09, -18.0, 18.0)
	var layer := {
		"Spine": Vector3(lean, 0.0, twist),
		# Long arms swing out a little as he turns, like a coat flaring.
		"LeftArm": Vector3(0.0, -absf(twist) * 0.6, 0.0),
		"RightArm": Vector3(0.0, absf(twist) * 0.6, 0.0),
	}
	if _panting:
		# Big, quick breaths, in time with his head-lantern's pulsing.
		_add(layer, "Spine", Vector3(sin(_time * 6.0) * 4.0, 0, 0))
		_add(layer, "LeftArm", Vector3(sin(_time * 6.0 - 0.5) * 3.0, 0, 0))
		_add(layer, "RightArm", Vector3(sin(_time * 6.0 - 0.5) * 3.0, 0, 0))
	_add_idle(layer)
	return layer


func _add(layer: Dictionary, bone_name: String, degrees: Vector3) -> void:
	layer[bone_name] = layer.get(bone_name, Vector3.ZERO) + degrees


## The IDLE animation (standing around, between moves): all in degrees, added
## on top of whatever else he's doing, faded by _idle (see _update_idle).
## - breathing, every 3.6 s: the chest swells, the shoulders lift, the head
##   nods back a touch;
## - a slow weight shift from leg to leg (7.5 s): hips sway, the free knee
##   bends, the body sinks a little;
## - a tired slouch that comes and goes, loose arms that sway like a
##   pendulum, elbows soft (straight arms look stiff);
## - the lantern head drifts, like a flame in a draft;
## - now and then a fidget: a glance aside or a curious tilt of the head.
func _add_idle(layer: Dictionary) -> void:
	var k := _idle
	if k <= 0.001:
		_idle_drop = 0.0
		return
	var t := _time
	var breath := sin(t * TAU / 3.6)
	var shift := sin(t * TAU / 7.5)
	var slouch := 4.0 + 2.5 * sin(t * 0.23)
	var sway := sin(t * 0.9)
	# (The fidget turns the chest a little too, so a glance reads from afar.)
	_add(layer, "Spine", Vector3(2.5 * breath + slouch, 5.0 * shift, _fidget.z * 0.4) * k)
	_add(layer, "Neck", Vector3(-1.2 * breath, -2.5 * shift, 0) * k)
	_add(layer, "Head", Vector3(-1.5 * breath + 4.0 * sin(t * 0.29), 5.0 * sin(t * 0.41 + 1.0), 0) * k + _fidget * k)
	_add(layer, "LeftArm", Vector3(4.0 * sway, -2.5 * breath - 2.0, 0) * k)
	_add(layer, "RightArm", Vector3(-4.0 * sway, 2.5 * breath + 2.0, 0) * k)
	_add(layer, "LeftForeArm", Vector3(14.0 + 5.0 * sin(t * 0.7), 0, 0) * k)
	_add(layer, "RightForeArm", Vector3(14.0 + 5.0 * sin(t * 0.7 + 2.0), 0, 0) * k)
	# Weight on one leg: the other knee bends and its thigh comes forward.
	_add(layer, "RightUpLeg", Vector3(7.0 * maxf(shift, 0.0), 0, 0) * k)
	_add(layer, "RightLeg", Vector3(-15.0 * maxf(shift, 0.0), 0, 0) * k)
	_add(layer, "LeftUpLeg", Vector3(7.0 * maxf(-shift, 0.0), 0, 0) * k)
	_add(layer, "LeftLeg", Vector3(-15.0 * maxf(-shift, 0.0), 0, 0) * k)
	_idle_drop = 0.04 * absf(shift) * k


## Fade the idle animation in when he's standing about, out when he walks,
## attacks, pants, is frozen or hidden. Inside a held gesture (pointing,
## kneeling...) only a little of it shows, and no fidgets.
func _update_idle(delta: float) -> void:
	var at_rest := _rest_serial == _pose_serial
	var target := 0.0
	if visible and not _attacking and not _frozen and not _panting:
		target = (1.0 if at_rest else 0.35) * (1.0 - _walk_amount)
	_idle = lerpf(_idle, target, 1.0 - exp(-3.0 * delta))
	_fidget_in -= delta
	if _fidget_in <= 0.0:
		_fidget_in = randf_range(5.0, 9.0)
		if at_rest and _idle > 0.9:
			_play_fidget()


## A fidget, picked at random: a glance aside (the chest turns with it), a
## curious tilt of the lantern head, a look down at the ground, or he lifts a
## hand to check the glass of his lantern head. Then back to standing.
## `pick` 0..3 chooses one (the pose preview uses it); -1 = random.
func _play_fidget(pick: int = -1) -> void:
	var side := -1.0 if randf() < 0.5 else 1.0
	if pick < 0:
		# Not the lantern check while his right arm is up tending a lantern.
		pick = randi() % (3 if arm.rotation.x > 0.3 else 4)
	if pick == 3:
		_gesture_then_rest({"RightArm": Vector3(125, 35, 0), "RightForeArm": Vector3(75, 0, 0),
				"Head": Vector3(8, -10, 0), "Spine": Vector3(2, 0, 0)}, 0.7, 0.9, 0.8)
		return
	var look: Vector3 = [Vector3(0, 6.0 * side, 30.0 * side), Vector3(-8.0, 16.0 * side, 0),
			Vector3(18.0, 0, 0)][pick]
	if _fidget_tween:
		_fidget_tween.kill()
	_fidget_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fidget_tween.tween_property(self, "_fidget", look, 0.6)
	_fidget_tween.tween_interval(randf_range(1.0, 1.6))
	_fidget_tween.tween_property(self, "_fidget", Vector3.ZERO, 0.8)


## Set one bone to its rest pose turned by `turn` (pitch, roll, yaw).
## Ease the bone toward its turn (`rate` per second, frame-rate independent),
## so layer changes and instant poses never snap. The very first frame snaps.
func _turn_bone(bone: int, turn: Vector3, delta: float = 0.0, rate: float = 0.0) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_rest := skeleton.get_bone_global_rest(parent).basis if parent >= 0 else Basis()
	var turned := Basis(_yaw_axis, turn.z) * Basis(_roll_axis, turn.y) * Basis(_pitch_axis, turn.x) \
			* skeleton.get_bone_global_rest(bone).basis
	var target := (parent_rest.inverse() * turned).get_rotation_quaternion()
	if _pose_settled and rate > 0.0:
		target = skeleton.get_bone_pose_rotation(bone).slerp(target, 1.0 - exp(-rate * delta))
	skeleton.set_bone_pose_rotation(bone, target)


## The model's head bone right now, in his own space.
func _head_bone_transform() -> Transform3D:
	return global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(_head_bone)


## One crack picture on each of the six glass panes, just outside the glass,
## facing out. Front pane first (he faces -Z), then alternating around to the back.
func _build_crack_panes() -> void:
	var crack_mesh: Mesh = $Head/Cracks/Front.mesh
	for old in $Head/Cracks.get_children():
		old.queue_free()
	for angle_degrees in [0.0, 60.0, -60.0, 120.0, -120.0, 180.0]:
		var a := deg_to_rad(angle_degrees)
		var pane := MeshInstance3D.new()
		pane.mesh = crack_mesh
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pane.position = Vector3(sin(a), 0.0, -cos(a)) * (GLASS_APOTHEM + 0.004)
		pane.rotation.y = PI - a
		pane.scale = Vector3(0.62, 0.92, 1.0)
		pane.visible = false
		$Head/Cracks.add_child(pane)
		_crack_panes.append(pane)


## Blend into a gesture pose over `seconds`: {"LeftArm": Vector2(pitch, roll), ...}
## in DEGREES (or Vector3(pitch, roll, yaw)). Bones not named keep their current
## pose. A newer pose_to takes over the bones it names. seconds = 0 snaps at once.
## Awaitable.
func pose_to(target: Dictionary, seconds: float,
		trans: Tween.TransitionType = Tween.TRANS_SINE, ease: Tween.EaseType = Tween.EASE_IN_OUT) -> void:
	_pose_serial += 1
	var serial := _pose_serial
	var start := {}
	var goal := {}
	for bone_name in target:
		_pose_claim[bone_name] = serial
		start[bone_name] = _pose.get(bone_name, Vector3.ZERO)
		var degrees = target[bone_name]
		if degrees is Vector2:
			degrees = Vector3(degrees.x, degrees.y, 0.0)
		goal[bone_name] = degrees * (PI / 180.0)
	if seconds <= 0.0:
		for bone_name in goal:
			_pose[bone_name] = goal[bone_name]
		return
	var tween := create_tween().set_trans(trans).set_ease(ease)
	tween.tween_method(func(t: float):
		for bone_name in goal:
			if _pose_claim.get(bone_name) == serial:
				_pose[bone_name] = start[bone_name].lerp(goal[bone_name], t), 0.0, 1.0, seconds)
	await tween.finished


## Back to standing still, arms down (gesture pose cleared).
func rest_pose(seconds: float = 0.5) -> void:
	var target := {}
	for bone_name in POSED_BONES:
		target[bone_name] = Vector2.ZERO
	pose_to(target, seconds)
	_rest_serial = _pose_serial  # he's "at rest" until another gesture starts
	if seconds > 0.0:
		await create_tween().tween_interval(seconds).finished


## Lower the whole body by `amount` meters (bent knees) over `seconds`. The
## newest crouch move cancels the one before it. Returns the tween (await
## its `finished`, or add more steps to it).
func _crouch_to(amount: float, seconds: float,
		trans: Tween.TransitionType = Tween.TRANS_SINE, ease: Tween.EaseType = Tween.EASE_IN_OUT) -> Tween:
	if _crouch_tween:
		_crouch_tween.kill()
	_crouch_tween = create_tween().set_trans(trans).set_ease(ease)
	_crouch_tween.tween_property(self, "_crouch", amount, maxf(seconds, 0.01))
	return _crouch_tween


## Start a gesture now and settle back to rest after `hold` seconds, unless a
## newer gesture has taken over by then.
func _gesture_then_rest(target: Dictionary, seconds: float, hold: float, rest_seconds: float) -> void:
	pose_to(target, seconds)
	var serial := _pose_serial
	await create_tween().tween_interval(seconds + hold).finished
	if serial == _pose_serial:
		rest_pose(rest_seconds)


## Play an attack "frame by frame": a list of KEY POSES, like an animator's
## keyframes. Each key is a Dictionary:
##   "at":    when the pose is reached, as a fraction of `seconds` (0..1)
##   "pose":  bone turns in degrees, as for pose_to (bones not named stay put)
##   "crouch": (optional) how far the body is lowered, meters
##   "yaw":   (optional) his whole-body turn in degrees from `base_yaw`
##   "trans", "ease": (optional) how the move INTO this key speeds up and slows
##            down. Snappy attacks = a slow wind-up, a fast ease-in strike and
##            an ease-out follow-through.
## Stops early if a newer gesture takes over (a hit, a new attack). Awaitable.
## rest_after >= 0: blend back to standing after the last key.
func _play_keys(keys: Array, seconds: float, base_yaw: float, rest_after: float = -1.0) -> void:
	_attack_token += 1
	var token := _attack_token
	_attacking = true
	var done := 0.0
	var serial := -1
	for key: Dictionary in keys:
		if serial != -1 and serial != _pose_serial:
			break
		var span := maxf((float(key["at"]) - done) * seconds, 0.01)
		var trans: Tween.TransitionType = key.get("trans", Tween.TRANS_SINE)
		var ease: Tween.EaseType = key.get("ease", Tween.EASE_IN_OUT)
		pose_to(key["pose"], span, trans, ease)
		serial = _pose_serial
		if key.has("crouch"):
			_crouch_to(key["crouch"], span, trans, ease)
		if key.has("yaw"):
			if _yaw_tween:
				_yaw_tween.kill()
			_yaw_tween = create_tween().set_trans(trans).set_ease(ease)
			_yaw_tween.tween_property(self, "rotation:y", base_yaw + deg_to_rad(key["yaw"]), span)
		await create_tween().tween_interval(span).finished
		done = key["at"]
	if token == _attack_token:
		_attacking = false
	if rest_after >= 0.0 and serial == _pose_serial:
		rest_pose(rest_after)
		_crouch_to(0.0, rest_after)


## The same pose for his left or right side: `side` = 1 uses the right arm,
## -1 mirrors everything onto the left arm (roll and yaw flip sign).
func _sided(pose: Dictionary, side: int) -> Dictionary:
	if side == 1:
		return pose
	var mirrored := {}
	for bone_name: String in pose:
		var turn: Vector3 = pose[bone_name]
		var other := bone_name
		if bone_name.begins_with("Right"):
			other = "Left" + bone_name.substr(5)
		elif bone_name.begins_with("Left"):
			other = "Right" + bone_name.substr(4)
		mirrored[other] = Vector3(turn.x, -turn.y, -turn.z)
	return mirrored


# --- Being hit ------------------------------------------------------------------

## Called by Pulse.
func apply_pulse(impulse: Vector3) -> void:
	pulsed.emit(impulse)


## Aim Pulse at his chest.
func get_pulse_point() -> Vector3:
	return global_position + Vector3.UP * 1.8


## Called by his BendFreeze child (only enabled in the fight's last phase).
func freeze(seconds: float) -> void:
	frozen.emit(seconds)


func is_threatening() -> bool:
	return threatening


# --- Moving ---------------------------------------------------------------------

## Walk to a spot (legs striding), facing where he's going
## (unless `turn` is off: the fight keeps him facing the player instead).
## Returns true if he got there, false if another move interrupted him.
func glide_to(target: Vector3, seconds: float, turn: bool = true) -> bool:
	var flat := Vector3(target.x, global_position.y, target.z)
	stop_moving()
	if flat.distance_to(global_position) > 0.01:
		_glide_dir = (flat - global_position).normalized()
	# He turns into the walk smoothly (see _process); the torso trails the turn.
	_face_heading = turn
	set_walking(true)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move_tween = tween
	tween.tween_property(self, "global_position", target, seconds)
	await tween.finished
	if _move_tween != tween:
		return false
	set_walking(false)
	_glide_dir = Vector3.ZERO
	_face_heading = false
	return true


## The way he's walking right now (flat, length 1), or ZERO when he isn't.
func heading() -> Vector3:
	return _glide_dir


## True while an attack (swing, throw, summon) is playing.
func is_attacking() -> bool:
	return _attacking


## Turn a step toward `yaw` (radians) this frame: easing in as he gets close,
## never faster than TURN_SPEED, so a big turn takes a moment instead of a snap.
func turn_toward(yaw: float, delta: float) -> void:
	var diff := wrapf(yaw - rotation.y, -PI, PI)
	var limit := TURN_SPEED * delta
	rotation.y += clampf(diff * (1.0 - exp(-TURN_EASE * delta)), -limit, limit)


## Cancel the current glide or stagger (he stops where he is).
func stop_moving() -> void:
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
	_move_tween = null
	set_walking(false)
	_glide_dir = Vector3.ZERO
	_face_heading = false
	# A recoil or wind-up crouch that was cut short: straighten up.
	if _crouch_tween and _crouch_tween.is_running():
		_crouch_to(0.0, 0.3)


## Leap across a gap (the street between rooftops): crouch, spring up in an arc
## with knees tucked and arms flung up, land in a crouch and stand.
## Returns true if he got there, false if another move interrupted him.
func leap_to(target: Vector3, seconds: float) -> bool:
	var flat := Vector3(target.x, global_position.y, target.z)
	stop_moving()
	if _crouch_tween:
		_crouch_tween.kill()  # the leap does its own crouching
	if flat.distance_to(global_position) > 0.01:
		face(flat, 0.3)  # turns while he crouches
	var crouch := {"LeftUpLeg": Vector2(45, 0), "RightUpLeg": Vector2(45, 0),
			"LeftLeg": Vector2(-80, 0), "RightLeg": Vector2(-80, 0), "Spine": Vector2(20, 0),
			"LeftArm": Vector2(-35, 0), "RightArm": Vector2(-35, 0)}
	pose_to(crouch, 0.3)
	await create_tween().tween_property(self, "_crouch", 0.5, 0.3).finished
	# In the air: knees tucked, arms up and out like a coat flapping.
	pose_to({"LeftUpLeg": Vector2(60, 0), "RightUpLeg": Vector2(30, 0),
			"LeftLeg": Vector2(-95, 0), "RightLeg": Vector2(-60, 0), "Spine": Vector2(5, 0),
			"LeftArm": Vector2(70, -40), "RightArm": Vector2(70, 40)}, 0.3)
	var start := global_position
	var height := 2.0 + start.distance_to(target) * 0.12
	var tween := create_tween()
	_move_tween = tween
	tween.tween_property(self, "_crouch", 0.0, 0.2)
	tween.parallel().tween_method(func(t: float):
		global_position = start.lerp(target, t) + Vector3.UP * height * 4.0 * t * (1.0 - t),
		0.0, 1.0, seconds)
	await tween.finished
	if _move_tween != tween:
		return false
	# Land: absorb it in a crouch, then straighten up.
	pose_to(crouch, 0.15)
	await create_tween().tween_property(self, "_crouch", 0.45, 0.15).finished
	pose_to({"LeftUpLeg": Vector2.ZERO, "RightUpLeg": Vector2.ZERO, "LeftLeg": Vector2.ZERO,
			"RightLeg": Vector2.ZERO, "Spine": Vector2.ZERO, "LeftArm": Vector2.ZERO,
			"RightArm": Vector2.ZERO}, 0.4)
	await create_tween().tween_property(self, "_crouch", 0.0, 0.4).finished
	return true


## Fade the walk cycle in or out (the boss fight walks him while he glides).
## The legs only stride while he actually covers ground (see _apply_pose).
func set_walking(on: bool) -> void:
	if on and _walk_amount <= 0.0:
		_walk_phase = 0.0
	if _walk_tween:
		_walk_tween.kill()
	_walk_tween = create_tween()
	_walk_tween.tween_property(self, "_walk_amount", 1.0 if on else 0.0, 0.25)


# --- Gestures (the 1-2 sighting, when he turns to Ren) --------------------------

## Point his long left arm straight at Ren and wag the forearm: "You."
func point_at_player() -> void:
	await pose_to({"LeftArm": Vector2(85, -10), "LeftForeArm": Vector2(5, 0), "Spine": Vector2(8, 0)}, 0.5)
	for i in 2:
		await pose_to({"LeftForeArm": Vector2(30, 0)}, 0.18)
		await pose_to({"LeftForeArm": Vector2(0, 0)}, 0.18)
	await get_tree().create_timer(0.3).timeout


## Spread both arms wide, as if showing off the whole lit town.
func spread_arms() -> void:
	await pose_to({"LeftArm": Vector2(25, -75), "RightArm": Vector2(25, 75),
			"LeftForeArm": Vector2(15, 0), "RightForeArm": Vector2(15, 0), "Spine": Vector2(-8, 0)}, 0.6)
	await get_tree().create_timer(0.4).timeout


## Cup the left hand beside his lantern head, ready to blow (the right arm is
## raised by reach() at the same time).
func cup_to_head() -> void:
	await pose_to({"LeftArm": Vector2(140, -25), "LeftForeArm": Vector2(80, 0), "Spine": Vector2(5, 0),
			"RightArm": Vector2.ZERO, "RightForeArm": Vector2.ZERO}, 0.5)


## Turn to face a point (e.g. the player) over `seconds`.
func face(point: Vector3, seconds: float) -> void:
	var to_point := point - global_position
	var yaw := atan2(-to_point.x, -to_point.z)
	yaw = rotation.y + wrapf(yaw - rotation.y, -PI, PI)
	# A big turn takes longer: never faster than TURN_SPEED (no snapping round).
	# (x1.5: an eased turn peaks at about 1.5 times its average speed.)
	seconds = maxf(seconds, absf(yaw - rotation.y) * 1.5 / TURN_SPEED)
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "rotation:y", yaw, seconds)
	await tween.finished


## Raise the long arm toward a lantern (lighting it or snuffing it), then lower it.
## Same total time as before, but with a small dip back first (anticipation),
## a quick rise that overshoots a touch, and a slower lowering.
func reach(seconds: float = 0.8) -> void:
	var tween := create_tween()
	tween.tween_property(arm, "rotation:x", deg_to_rad(-15.0), seconds * 0.15) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(arm, "rotation:x", deg_to_rad(120.0), seconds * 0.4) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(arm, "rotation:x", 0.0, seconds * 0.45) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished


## Throw an ember wisp, frame by frame. The fight starts this `release`
## seconds before the wisp appears, so the wisp leaves at the FLING key.
## He throws with his right arm, or his left while the right one is held up
## tending the Dusk Lantern (phase 3).
## DRAW   - his hand goes up to his lantern head to pluck out an ember.
## COCK   - arm back over his shoulder, torso twisted away, leaning back.
## FLING  - he whips the arm forward and down, the other arm swinging back.
## FOLLOW - the arm carries on down, he settles, then back to standing.
func throw_ember(release: float = 0.4) -> void:
	var side := -1 if arm.rotation.x > 0.5 else 1
	var keys := []
	for key: Dictionary in THROW_KEYS:
		var sided := key.duplicate()
		sided["pose"] = _sided(key["pose"], side)
		keys.append(sided)
	await _play_keys(keys, release / 0.62, rotation.y, 0.4)


const THROW_KEYS := [
	{"at": 0.3, "crouch": 0.0, "pose": {
		"Spine": Vector3(-5, 0, 8),
		"RightArm": Vector3(130, 40, 0), "RightForeArm": Vector3(70, 0, 0),
		"LeftArm": Vector3(15, -12, 0), "LeftForeArm": Vector3(15, 0, 0)}},
	{"at": 0.5, "crouch": 0.05, "trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_OUT, "pose": {
		"Spine": Vector3(-12, 0, -20),
		"RightArm": Vector3(170, 15, 0), "RightForeArm": Vector3(100, 0, 0),
		"LeftArm": Vector3(50, -20, 0), "LeftForeArm": Vector3(20, 0, 0),
		"LeftUpLeg": Vector3(-6, 0, 0), "RightUpLeg": Vector3(14, 0, 0),
		"LeftLeg": Vector3(-4, 0, 0), "RightLeg": Vector3(-26, 0, 0)}},
	{"at": 0.62, "crouch": 0.12, "trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_IN, "pose": {
		"Spine": Vector3(22, 0, 15),
		"RightArm": Vector3(80, 5, 0), "RightForeArm": Vector3(0, 0, 0),
		"LeftArm": Vector3(-25, -20, 0), "LeftForeArm": Vector3(10, 0, 0),
		"LeftUpLeg": Vector3(18, 0, 0), "RightUpLeg": Vector3(-8, 0, 0),
		"LeftLeg": Vector3(-25, 0, 0), "RightLeg": Vector3(-6, 0, 0)}},
	{"at": 1.0, "crouch": 0.06, "trans": Tween.TRANS_EXPO, "ease": Tween.EASE_OUT, "pose": {
		"Spine": Vector3(16, 0, 10),
		"RightArm": Vector3(30, -10, 0), "RightForeArm": Vector3(15, 0, 0),
		"LeftArm": Vector3(5, -8, 0), "LeftForeArm": Vector3(10, 0, 0)}},
]


## Summon a Drowser, frame by frame. The fight starts this `slam` seconds
## before the Drowser appears, so it rises as his hands hit the SLAM key.
## RAISE - he leans back and lifts both long arms high, chest open.
## SLAM  - he drives both hands down at the ground, bending deep.
## HOLD  - a moment pressed down, then back to standing.
func summon_gesture(slam: float = 0.45) -> void:
	await _play_keys(SUMMON_KEYS, slam / 0.6, rotation.y, 0.5)


const SUMMON_KEYS := [
	{"at": 0.35, "crouch": 0.0, "pose": {
		"Spine": Vector3(-14, 0, 0),
		"LeftArm": Vector3(150, -50, 0), "RightArm": Vector3(150, 50, 0),
		"LeftForeArm": Vector3(15, 0, 0), "RightForeArm": Vector3(15, 0, 0)}},
	{"at": 0.6, "crouch": 0.28, "trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_IN, "pose": {
		"Spine": Vector3(40, 0, 0),
		"LeftArm": Vector3(75, -25, 0), "RightArm": Vector3(75, 25, 0),
		"LeftForeArm": Vector3(0, 0, 0), "RightForeArm": Vector3(0, 0, 0),
		"LeftUpLeg": Vector3(30, 0, 0), "RightUpLeg": Vector3(30, 0, 0),
		"LeftLeg": Vector3(-52, 0, 0), "RightLeg": Vector3(-52, 0, 0)}},
	{"at": 1.0, "crouch": 0.22, "trans": Tween.TRANS_EXPO, "ease": Tween.EASE_OUT, "pose": {
		"Spine": Vector3(32, 0, 0),
		"LeftArm": Vector3(60, -20, 0), "RightArm": Vector3(60, 20, 0)}},
]


## Hold the arm up (tending the Dusk Lantern) or put it down.
func raise_arm(up: bool, seconds: float = 0.4) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(arm, "rotation:x", deg_to_rad(150.0) if up else 0.0, seconds)
	await tween.finished


## Knocked back: slide `offset` meters over `seconds`, easing out. With `react`
## on he also recoils (thrown back, arms flung forward, a knee buckling) and
## then gathers himself; reel_back() turns it off and poses him itself.
func stagger(offset: Vector3, seconds: float = 0.6, react: bool = true) -> void:
	stop_moving()
	if react:
		# Lean away from the hit: forward if hit from behind, else back.
		var from_behind := offset.dot(_flat_forward()) > 0.0
		var lean := 16.0 if from_behind else -16.0
		_gesture_then_rest({"Spine": Vector3(lean, 0, 0), "LeftArm": Vector3(40, -25, 0),
				"RightArm": Vector3(40, 25, 0), "LeftForeArm": Vector3(35, 0, 0),
				"RightForeArm": Vector3(35, 0, 0), "LeftUpLeg": Vector3(-6, 0, 0),
				"RightUpLeg": Vector3(14, 0, 0), "RightLeg": Vector3(-28, 0, 0)},
				0.1, seconds * 0.4, seconds * 0.8)
		_crouch_to(0.12, 0.1).tween_interval(seconds * 0.4)
		_crouch_tween.tween_property(self, "_crouch", 0.0, seconds * 0.6)
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween = tween
	tween.tween_property(self, "global_position", global_position + offset, seconds)
	await tween.finished


# --- Looks ----------------------------------------------------------------------

## Brighten or dim his head-lantern (1 = normal, 0 = out).
func set_head_brightness(amount: float, seconds: float = 0.3) -> void:
	# The newest change wins (two fades at once would flicker against each other).
	if _brightness_tween:
		_brightness_tween.kill()
	_brightness_tween = create_tween()
	_brightness_tween.tween_property(self, "_brightness", amount, maxf(seconds, 0.001))


## The failing head-lantern flickers (vulnerable in phase 1, cracked in phase 3).
func set_flicker(on: bool) -> void:
	_flicker = on


## Out of breath after a swing (phase 2): the head dims and pulses slowly, and
## he hunches over, hands near his knees, shoulders heaving (see _weight_layer).
func set_panting(on: bool) -> void:
	if on == _panting:
		return
	_panting = on
	if on:
		pose_to({"Spine": Vector3(32, 0, 0), "LeftArm": Vector3(22, -6, 0), "RightArm": Vector3(22, 6, 0),
				"LeftForeArm": Vector3(28, 0, 0), "RightForeArm": Vector3(28, 0, 0),
				"LeftUpLeg": Vector3(14, 0, 0), "RightUpLeg": Vector3(14, 0, 0),
				"LeftLeg": Vector3(-24, 0, 0), "RightLeg": Vector3(-24, 0, 0)}, 0.45)
		_pant_serial = _pose_serial
		_crouch_to(0.1, 0.45)
	elif _pose_serial == _pant_serial:
		# (If a hit's recoil took over meanwhile, it straightens him up itself.)
		rest_pose(0.35)
		_crouch_to(0.0, 0.35)


## Phase 1: a glowing bubble around him while his four lanterns burn.
func set_shielded(on: bool) -> void:
	shield.visible = on


## Each lantern deepens the fractures across the entire shield (0-3).
func set_shield_cracks(level: int) -> void:
	level = clampi(level, 0, 3)
	var material := shield.get_active_material(0) as ShaderMaterial
	material.set_shader_parameter("crack_level", level)
	var cracked_more := level > _shield_cracks
	_shield_cracks = level
	if cracked_more and shield.visible:
		# Loud enough to cut through the closer lantern going out.
		AudioManager.play_sound_at("shield_fracture", shield.global_position, 10.0, 40.0)
		var tween := create_tween()
		tween.tween_method(func(v: float): material.set_shader_parameter("flash", v), 1.0, 0.0, 0.5)


## The last lantern goes out: the shield bursts into glowing shards with a flash
## and a crash, and he screams.
func break_shield() -> void:
	var center := shield.global_position
	shield.visible = false
	EffekseerFx.play("shield_break", get_parent(), global_position, 0.2)
	AudioManager.play_sound_at("shield_break", center, 8.0, 60.0)
	get_tree().create_timer(0.12).timeout.connect(
			func(): AudioManager.play_sound_at("boss_scream", head.global_position, 8.0, 80.0))
	flash_hit()
	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = center

	# Shards: thrown out from the shell, spinning, falling and fading.
	var shards := CPUParticles3D.new()
	shards.one_shot = true
	shards.explosiveness = 1.0
	shards.amount = 90
	shards.lifetime = 1.6
	shards.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	shards.emission_sphere_radius = 2.0
	shards.spread = 180.0
	shards.initial_velocity_min = 0.5
	shards.initial_velocity_max = 2.0
	shards.radial_accel_min = 10.0
	shards.radial_accel_max = 18.0
	shards.damping_min = 4.0
	shards.damping_max = 6.0
	shards.gravity = Vector3(0, -6.0, 0)
	shards.particle_flag_rotate_y = true
	shards.angle_min = -180.0
	shards.angle_max = 180.0
	shards.angular_velocity_min = -540.0
	shards.angular_velocity_max = 540.0
	shards.scale_amount_min = 0.6
	shards.scale_amount_max = 1.4
	shards.scale_amount_curve = _curve(1.0, 0.0)
	shards.color_ramp = _gradient([Color(1, 0.95, 0.75), Color(1, 0.6, 0.2), Color(0.8, 0.3, 0.05)], [0.0, 0.4, 1.0])
	var shard_mesh := PrismMesh.new()
	shard_mesh.size = Vector3(0.22, 0.3, 0.02)
	var shard_material := StandardMaterial3D.new()
	shard_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shard_material.vertex_color_use_as_albedo = true
	shard_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	shard_mesh.material = shard_material
	shards.mesh = shard_mesh
	shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(shards)

	# Sparks: fast bright streaks flying further out.
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 60
	sparks.lifetime = 0.9
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	sparks.emission_sphere_radius = 1.9
	sparks.spread = 180.0
	sparks.radial_accel_min = 30.0
	sparks.radial_accel_max = 45.0
	sparks.damping_min = 8.0
	sparks.damping_max = 12.0
	sparks.gravity = Vector3(0, -3.0, 0)
	sparks.scale_amount_curve = _curve(1.0, 0.0)
	sparks.color_ramp = _gradient([Color(1, 1, 0.9), Color(1, 0.55, 0.15)], [0.0, 1.0])
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.035
	spark_mesh.height = 0.07
	var spark_material := StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.vertex_color_use_as_albedo = true
	spark_mesh.material = spark_material
	sparks.mesh = spark_mesh
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(sparks)

	# A bright shell that blows outward and fades.
	var wave := MeshInstance3D.new()
	var wave_mesh := SphereMesh.new()
	wave_mesh.radius = 2.0
	wave_mesh.height = 4.0
	var wave_material := StandardMaterial3D.new()
	wave_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wave_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wave_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	wave_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wave_material.albedo_color = Color(1, 0.7, 0.3, 0.8)
	wave_mesh.material = wave_material
	wave.mesh = wave_mesh
	wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(wave)

	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.65, 0.3)
	light.light_energy = 10.0
	light.omni_range = 14.0
	fx.add_child(light)

	shards.emitting = true
	sparks.emitting = true
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(wave, "scale", Vector3.ONE * 1.8, 0.45).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(wave_material, "albedo_color:a", 0.0, 0.45)
	tween.tween_property(light, "light_energy", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(1.0)
	tween.chain().tween_callback(fx.queue_free)


## The Dusk Lantern's heart has shattered: its pink motes stream from `from`
## (each on its own curved path, a little after the burst) and circle him,
## bobbing, and a pink light grows at his chest: they are his light now.
func gather_motes(from: Vector3, count: int = 24) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_color = Color(1, 0.5, 0.88)
	material.albedo_texture = _smoke_blob
	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	quad.material = material
	for i in count:
		var mote := MeshInstance3D.new()
		mote.mesh = quad
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mote.top_level = true
		mote.visible = false
		add_child(mote)
		var start := from + Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))
		var mid := start.lerp(global_position, 0.5)
		_motes.append({"node": mote, "start": start,
				"control": mid + Vector3(randf_range(-3, 3), randf_range(2.0, 4.0), randf_range(-3, 3)),
				"wait": 0.35 + randf_range(0.0, 0.5), "fly": randf_range(0.9, 1.5), "age": 0.0,
				"angle": TAU * i / count, "radius": randf_range(0.8, 1.4),
				"height": randf_range(0.4, 2.6), "speed": randf_range(0.8, 1.6) * (1.0 if i % 2 == 0 else -1.0)})
	if not _mote_light:
		_mote_light = OmniLight3D.new()
		_mote_light.light_color = Color(1, 0.45, 0.82)
		_mote_light.omni_range = 7.0
		# In front of his chest (he faces -Z), so it lights his coat, not the inside of it.
		_mote_light.position = Vector3(0, 1.5, -0.9)
		add_child(_mote_light)
	_mote_light.light_energy = 0.0
	var tween := create_tween()
	tween.tween_interval(0.8)
	tween.tween_property(_mote_light, "light_energy", 3.0, 1.4).set_trans(Tween.TRANS_SINE)


func _update_motes(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for m in _motes:
		m.age += delta
		m.angle += m.speed * delta
		var orbit: Vector3 = global_position + Vector3(cos(m.angle) * m.radius,
				m.height + sin(t * 1.3 + m.angle * 3.0) * 0.15, sin(m.angle) * m.radius)
		var node: MeshInstance3D = m.node
		if m.age < m.wait:
			continue
		node.visible = true
		var k := smoothstep(0.0, 1.0, minf((m.age - m.wait) / m.fly, 1.0))
		# A curve from the heart, up and over, into his orbit.
		node.global_position = m.start.lerp(m.control, k).lerp(m.control.lerp(orbit, k), k)
		node.scale = Vector3.ONE * (0.8 + 0.3 * sin(t * 5.0 + m.angle * 7.0))


## His motes fade out with him (die).
func _fade_motes(seconds: float) -> void:
	if _motes.is_empty():
		return
	var tween := create_tween().set_parallel()
	for m in _motes:
		tween.tween_property(m.node, "scale", Vector3.ONE * 0.01, seconds)
	if _mote_light:
		tween.tween_property(_mote_light, "light_energy", 0.0, seconds)
	await tween.finished
	for m in _motes:
		m.node.queue_free()
	_motes.clear()


## Phase 2: a dark purple aura streams off his body and lights the floor around
## him. Off fades it out. vanish() scatters it; appear() bursts it out of him.
func set_aura(on: bool) -> void:
	_aura_on = on
	_aura.emitting = on
	_fade_aura_light(1.6 if on else 0.0, 0.5)


func _fade_aura_light(energy: float, seconds: float) -> void:
	if _aura_tween:
		_aura_tween.kill()
	_aura_tween = create_tween()
	_aura_tween.tween_property(_aura_light, "light_energy", energy, seconds)


## The steady aura: soft violet wisps rising off his coat (world space, so they
## trail behind when he moves), and a purple light at his chest.
func _build_aura() -> void:
	_aura = CPUParticles3D.new()
	_aura.emitting = false
	_aura.amount = 110
	_aura.lifetime = 1.5
	_aura.local_coords = false
	_aura.position = Vector3.UP * 1.25
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_aura.emission_box_extents = Vector3(0.45, 0.95, 0.35)
	_aura.direction = Vector3.UP
	_aura.spread = 35.0
	_aura.initial_velocity_min = 0.3
	_aura.initial_velocity_max = 0.8
	# Drift out from his body so the wisps show around the coat, not inside it.
	_aura.radial_accel_min = 0.4
	_aura.radial_accel_max = 1.0
	_aura.gravity = Vector3(0, 0.5, 0)
	_aura.damping_min = 0.4
	_aura.damping_max = 0.8
	_aura.angle_min = -180.0
	_aura.angle_max = 180.0
	_aura.scale_amount_min = 0.6
	_aura.scale_amount_max = 1.2
	_aura.scale_amount_curve = _curve(1.0, 0.2)
	_aura.color_ramp = _gradient([Color(0.55, 0.2, 1.0, 0.0), Color(0.42, 0.1, 0.85, 0.9),
			Color(0.14, 0.02, 0.3, 0.0)], [0.0, 0.2, 1.0])
	_aura.mesh = _aura_quad(0.6)
	_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_aura)

	_aura_light = OmniLight3D.new()
	_aura_light.light_color = AURA_COLOR
	_aura_light.light_energy = 0.0
	_aura_light.omni_range = 5.0
	_aura_light.position = Vector3.UP * 1.3
	add_child(_aura_light)


## An additive glowing blob for the aura (reuses the teleport smoke's soft disc).
func _aura_quad(size: float) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _smoke_blob
	quad.material = material
	return quad


## Leaving (out = false): the aura stops and a burst of purple scatters outward
## from where he stood and fades, with the light dying. It stays behind in the
## world. Arriving (out = true): a burst pours out of his body, the light flares, and the steady aura starts again.
func _aura_burst(out: bool) -> void:
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.explosiveness = 0.9
	burst.amount = 60
	burst.lifetime = 0.9
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	burst.emission_box_extents = Vector3(0.25, 0.8, 0.2) if out else Vector3(0.35, 0.9, 0.25)
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.initial_velocity_min = 1.5 if out else 1.0
	burst.initial_velocity_max = 3.5 if out else 2.5
	burst.radial_accel_min = 1.0
	burst.radial_accel_max = 3.0
	burst.damping_min = 2.0
	burst.damping_max = 3.5
	burst.gravity = Vector3(0, 0.6, 0)
	burst.scale_amount_curve = _curve(1.0, 0.0)
	burst.color_ramp = _gradient([Color(0.75, 0.4, 1.0, 1.0), Color(0.45, 0.12, 0.75, 0.8),
			Color(0.15, 0.03, 0.28, 0.0)], [0.0, 0.3, 1.0])
	burst.mesh = _aura_quad(0.35)
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# In the world, not on him: during appear he's squashed to a thin line.
	get_parent().add_child(burst)
	burst.global_position = global_position + Vector3.UP * 1.25
	if out:
		_aura_light.light_energy = 4.0
		_fade_aura_light(1.6, 0.6)
		_aura.restart()
		_aura.emitting = true
	else:
		_aura.emitting = false
		_fade_aura_light(0.0, 0.2)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


## Cracks spread over his lantern glass as he loses health: one level per 25%
## lost (level 1 = the front pane, 4 = every pane). Never un-cracks except at 0.
func set_crack_level(level: int) -> void:
	_crack_level = clampi(level, 0, 4)
	$Head/Cracks.visible = _crack_level > 0
	for i in _crack_panes.size():
		_crack_panes[i].visible = i < PANES_PER_LEVEL[_crack_level]


## Cracked glass on (at least level 1) or off.
func set_glass_cracked(on: bool) -> void:
	set_crack_level(maxi(_crack_level, 1) if on else 0)


## Phase 3: the head-lantern cracks further. Redder, dimmer glass that flickers.
func set_cracked(on: bool) -> void:
	if on:
		set_crack_level(4)
	_head_material.albedo_color = CRACKED_HEAD_COLOR if on else HEAD_COLOR
	_head_material.emission = CRACKED_HEAD_COLOR if on else HEAD_COLOR
	set_flicker(on)


## Frozen by a Bend: pale blue, and the arm stops where it is.
func set_frozen_look(on: bool) -> void:
	_coat_material.albedo_color = FROZEN_COAT_COLOR if on else COAT_COLOR
	_frozen = on  # no breathing or swaying while frozen
	if is_instance_valid(_ice_dome):
		_ice_dome.call("stop")
	_ice_dome = EffekseerFx.play("ice_dome", self, global_position, 0.5) if on else null


## Sparks burst off his chest where a Pulse lands, with the flash.
func show_hit() -> void:
	EffekseerFx.play("hit", get_parent(), global_position + Vector3.UP * 1.6, 0.4)
	flash_hit()


## A short bright flash when a hit lands.
func flash_hit() -> void:
	_coat_material.emission_enabled = true
	_coat_material.emission = Color(1, 0.8, 0.5)
	var tween := create_tween()
	tween.tween_property(_coat_material, "emission_energy_multiplier", 2.0, 0.05).from(0.0)
	tween.tween_property(_coat_material, "emission_energy_multiplier", 0.0, 0.3)


## Phase 2 swing warning: a glowing arc on the floor in front of him, `radius`
## meters long and `half_angle` degrees to either side. Shown for `seconds`,
## pulsing brighter, then hidden. Awaitable.
## Meanwhile he winds up (anticipation, see SWING_WINDUP_KEYS).
func show_swing_arc(radius: float, half_angle: float, seconds: float) -> void:
	swing_arc.mesh = _make_arc_mesh(radius, deg_to_rad(half_angle))
	swing_arc.visible = true
	_swing_base_yaw = rotation.y
	_play_keys(SWING_WINDUP_KEYS, seconds, _swing_base_yaw)
	var tween := create_tween()
	tween.tween_method(func(a: float): _arc_material.albedo_color.a = a, 0.15, 0.7, seconds)
	await tween.finished
	swing_arc.visible = false


## The wind-up, as key poses (fractions of the 1 s warning):
## READY - he drops into a crouch, arms coming up in front of him.
## COIL  - fast into the coil, then slowing (tension): torso twisted far to his
##         left (where the swing starts), both long arms held out to the left,
##         weight sunk onto the back (right) leg.
## TENSE - a last little extra twist, held until the strike.
## His feet stay put (whole-body yaw 0), so the floor arc stays where it is.
const SWING_WINDUP_KEYS := [
	{"at": 0.3, "crouch": 0.12, "pose": {
		"Spine": Vector3(14, 0, 0),
		"LeftArm": Vector3(50, -10, 0), "RightArm": Vector3(50, 10, 0),
		"LeftForeArm": Vector3(45, 0, 0), "RightForeArm": Vector3(45, 0, 0),
		"LeftUpLeg": Vector3(16, 0, 0), "RightUpLeg": Vector3(16, 0, 0),
		"LeftLeg": Vector3(-30, 0, 0), "RightLeg": Vector3(-30, 0, 0)}},
	{"at": 0.8, "crouch": 0.22, "trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_OUT, "pose": {
		"Spine": Vector3(-6, -8, 55),
		"LeftArm": Vector3(85, -25, 45), "RightArm": Vector3(80, 20, 45),
		"LeftForeArm": Vector3(10, 0, 0), "RightForeArm": Vector3(25, 0, 0),
		"LeftUpLeg": Vector3(4, 0, 0), "RightUpLeg": Vector3(26, 0, 0),
		"LeftLeg": Vector3(-12, 0, 0), "RightLeg": Vector3(-46, 0, 0)}},
	{"at": 1.0, "crouch": 0.23, "pose": {
		"Spine": Vector3(-8, -9, 62),
		"LeftArm": Vector3(88, -25, 50), "RightArm": Vector3(83, 20, 50)}},
]

## The swing, as key poses (fractions of the 0.5 s swing; the fight checks for
## a hit at 0.4 = 0.2 s, right as STRIKE lands):
## DRIVE   - the hips and legs turn first while the torso stays coiled.
## STRIKE  - the torso and arms whip across the front, speeding up into it.
## FOLLOW  - the swing carries on past to his right and he overbalances
##           forward, slowing down hard.
## RECOVER - he turns back to the front, spent (the pant takes over from here).
const SWING_KEYS := [
	{"at": 0.12, "yaw": -10.0, "crouch": 0.18, "trans": Tween.TRANS_QUAD, "ease": Tween.EASE_IN, "pose": {
		"Spine": Vector3(-2, -6, 58),
		"LeftUpLeg": Vector3(10, 0, 0), "RightUpLeg": Vector3(12, 0, 0),
		"LeftLeg": Vector3(-20, 0, 0), "RightLeg": Vector3(-26, 0, 0)}},
	{"at": 0.38, "yaw": -30.0, "crouch": 0.12, "trans": Tween.TRANS_CUBIC, "ease": Tween.EASE_IN, "pose": {
		"Spine": Vector3(10, 4, -20),
		# The left arm leads, straight as a scythe; the right one trails, bent.
		"LeftArm": Vector3(88, -25, -35), "RightArm": Vector3(75, 30, -10),
		"LeftForeArm": Vector3(0, 0, 0), "RightForeArm": Vector3(35, 0, 0),
		"LeftUpLeg": Vector3(24, 0, 0), "RightUpLeg": Vector3(-12, 0, 0),
		"LeftLeg": Vector3(-34, 0, 0), "RightLeg": Vector3(-8, 0, 0)}},
	{"at": 0.62, "yaw": -40.0, "crouch": 0.15, "trans": Tween.TRANS_EXPO, "ease": Tween.EASE_OUT, "pose": {
		"Spine": Vector3(26, 8, -55),
		"LeftArm": Vector3(75, -40, -60), "RightArm": Vector3(50, 25, -45),
		"LeftForeArm": Vector3(15, 0, 0), "RightForeArm": Vector3(30, 0, 0)}},
	{"at": 1.0, "yaw": 0.0, "crouch": 0.1, "pose": {
		"Spine": Vector3(22, 2, -20),
		"LeftArm": Vector3(40, -15, -15), "RightArm": Vector3(30, 10, -20),
		"LeftForeArm": Vector3(25, 0, 0), "RightForeArm": Vector3(25, 0, 0),
		"LeftUpLeg": Vector3(12, 0, 0), "RightUpLeg": Vector3(12, 0, 0),
		"LeftLeg": Vector3(-22, 0, 0), "RightLeg": Vector3(-22, 0, 0)}},
]


## The swing itself (same 0.5 s timing as before), played from SWING_KEYS, with
## a glowing smear trailing his hands across the arc and a whoosh at the strike.
func swing(half_angle: float, seconds: float) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds * 0.12)
	tween.tween_callback(func():
		_swing_smear(half_angle + 5.0, -half_angle - 10.0, seconds * 0.5)
		AudioManager.play_sound_at("whoosh", global_position + Vector3.UP * 2.2, 2.0))
	await _play_keys(SWING_KEYS, seconds, _swing_base_yaw)


## A smear like a drawn motion line: a glowing ribbon at hand height that
## grows from `from_deg` to `to_deg` (degrees around him, + = his left) over
## `seconds`, then fades. Slanted, so it reads as a downward slash. It stays in
## the world where he swung and frees itself.
func _swing_smear(from_deg: float, to_deg: float, seconds: float) -> void:
	var smear := MeshInstance3D.new()
	smear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(1, 1, 1, 1)
	smear.material_override = material
	get_parent().add_child(smear)
	smear.global_transform = Transform3D(Basis(Vector3.UP, _swing_base_yaw), global_position)
	var tween := smear.create_tween()
	tween.tween_method(func(p: float): smear.mesh = _smear_mesh(from_deg, lerpf(from_deg, to_deg, p)),
			0.0, 1.0, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(a: float): material.albedo_color.a = a, 1.0, 0.0, 0.2)
	tween.tween_callback(smear.queue_free)


## The smear's ribbon from angle a0 to a1 (degrees): a curved band standing
## about 1.8 m out from him at hand height, sloping down from 2.6 m to 1.7 m
## over the swing. Widest and brightest at the leading end, thinning and
## fading to nothing at the tail, like a brush stroke.
func _smear_mesh(a0: float, a1: float) -> ArrayMesh:
	var steps := 14
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var total := absf(a1 - a0)
	for i in steps + 1:
		var f := float(i) / steps
		var a := deg_to_rad(lerpf(a0, a1, f))
		# The slant follows how far the full swing has gone, not this piece.
		var height := 2.6 - 0.9 * clampf(absf(lerpf(a0, a1, f) - a0) / 160.0, 0.0, 1.0)
		var out := Vector3(-sin(a), 0.0, -cos(a))
		var half := 0.03 + 0.2 * f
		vertices.append(out * 2.0 + Vector3.UP * (height + half))
		vertices.append(out * 1.7 + Vector3.UP * (height - half))
		var alpha := f * f * (0.7 if total > 1.0 else 0.0)
		colors.append(Color(1.0, 0.7, 0.3, alpha))
		colors.append(Color(1.0, 0.45, 0.12, alpha * 0.6))
	var indices := PackedInt32Array()
	for i in steps:
		var k := i * 2
		indices.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## His pose while he's pulled into himself (vanishing, and just arriving).
const DRAWN_IN := {"Spine": Vector3(12, 0, 0), "LeftArm": Vector3(10, 12, 0), "RightArm": Vector3(10, -12, 0),
		"LeftForeArm": Vector3(70, 0, 0), "RightForeArm": Vector3(70, 0, 0),
		"LeftUpLeg": Vector3(10, 0, 0), "RightUpLeg": Vector3(10, 0, 0),
		"LeftLeg": Vector3(-18, 0, 0), "RightLeg": Vector3(-18, 0, 0)}


## Vanish in a puff of dusk: he draws in on himself while his lantern flares
## up (the warning), then squashes into a thin line and is gone, leaving dusk
## smoke, rising embers and a brief warm glow behind. Takes `seconds` in all.
func vanish(seconds: float = 0.8) -> void:
	var gather := seconds * 0.35
	pose_to(DRAWN_IN, gather)
	_crouch_to(0.08, gather)
	set_head_brightness(2.2, gather)
	var tween := create_tween()
	tween.tween_interval(gather)
	tween.tween_callback(func():
		set_head_brightness(0.0, seconds - gather)
		_spawn_dusk_puff(false)
		if _aura_on:
			_aura_burst(false)
		AudioManager.play_sound_at("snuff", head.global_position, -2.0))
	tween.tween_property(self, "scale", Vector3(0.05, 1.3, 0.05), seconds - gather) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await tween.finished
	visible = false


## The reverse of vanish (phase 2 teleports): embers swirl in and the smoke
## blooms at the new spot, he stretches up out of a thin line, unfolding with a
## flick of his arms, and his lantern flares and settles.
func appear(seconds: float = 0.4) -> void:
	visible = true
	scale = Vector3(0.05, 1.3, 0.05)
	_spawn_dusk_puff(true)
	if _aura_on:
		_aura_burst(true)
	AudioManager.play_sound_at("ember", global_position + Vector3.UP * 2.0, 0.0)
	pose_to(DRAWN_IN, 0.0)
	_crouch = 0.08
	_gesture_then_rest({"Spine": Vector3(-6, 0, 0), "LeftArm": Vector3(25, -40, 0), "RightArm": Vector3(25, 40, 0),
			"LeftForeArm": Vector3(15, 0, 0), "RightForeArm": Vector3(15, 0, 0)}, seconds, 0.1, 0.4)
	_crouch_to(0.0, seconds)
	_brightness = 0.0
	set_head_brightness(2.0, seconds * 0.6)
	_brightness_tween.tween_property(self, "_brightness", 1.0, seconds)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3.ONE, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tween.finished


## The teleport effect, left behind at his feet (it stays put when he moves and
## frees itself after a second and a half): a puff of dusk-purple smoke, a burst
## of lantern embers (rising when he leaves, swirling inward when he arrives)
## and a short warm glow. Soft enough not to blind in the dark of phase 2.
func _spawn_dusk_puff(arriving: bool) -> void:
	var puff := Node3D.new()
	get_parent().add_child(puff)
	puff.global_position = global_position
	if not arriving:  # its dark smoke would hide the swing warning where he lands
		EffekseerFx.play("teleport", get_parent(), global_position, 0.5, Color(0.8, 0.55, 1.0))

	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.amount = 14
	smoke.lifetime = 1.1
	smoke.position = Vector3.UP * 1.6
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.35, 1.4, 0.35)
	smoke.direction = Vector3.UP
	smoke.spread = 180.0
	smoke.initial_velocity_min = 0.3
	smoke.initial_velocity_max = 1.0
	smoke.gravity = Vector3(0, 0.4, 0)
	smoke.damping_min = 1.0
	smoke.damping_max = 1.5
	smoke.scale_amount_min = 0.8
	smoke.scale_amount_max = 1.4
	smoke.scale_amount_curve = _curve(0.5, 1.8)
	smoke.color_ramp = _gradient([Color(0.55, 0.4, 0.7, 0.0), Color(0.42, 0.3, 0.55, 0.5),
			Color(0.2, 0.14, 0.3, 0.0)], [0.0, 0.15, 1.0])
	var smoke_mesh := QuadMesh.new()
	smoke_mesh.size = Vector2(1.1, 1.1)
	var smoke_material := StandardMaterial3D.new()
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# (BILLBOARD_PARTICLES drew the newest puffs as black blobs for a few frames
	# after a sudden camera turn; a plain billboard that keeps each puff's size
	# looks the same without that.)
	smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_material.billboard_keep_scale = true
	smoke_material.vertex_color_use_as_albedo = true
	smoke_material.albedo_texture = _smoke_blob
	smoke_mesh.material = smoke_material
	smoke.mesh = smoke_mesh
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.add_child(smoke)

	var embers := CPUParticles3D.new()
	embers.one_shot = true
	embers.explosiveness = 0.9
	embers.amount = 36
	embers.lifetime = 1.2
	embers.position = Vector3.UP * 1.8
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	if arriving:
		# They start in a wide ring and get pulled in, swirling, to where he forms.
		embers.emission_sphere_radius = 1.6
		embers.initial_velocity_min = 0.0
		embers.initial_velocity_max = 0.3
		embers.radial_accel_min = -5.0
		embers.radial_accel_max = -3.0
		embers.tangential_accel_min = 2.0
		embers.tangential_accel_max = 4.0
		embers.gravity = Vector3.ZERO
	else:
		# They scatter off him and float up like sparks from a snuffed wick.
		embers.emission_sphere_radius = 0.5
		embers.direction = Vector3.UP
		embers.spread = 70.0
		embers.initial_velocity_min = 1.0
		embers.initial_velocity_max = 3.0
		embers.gravity = Vector3(0, 0.6, 0)
		embers.damping_min = 1.0
		embers.damping_max = 2.0
	embers.scale_amount_curve = _curve(1.0, 0.0)
	embers.color_ramp = _gradient([Color(1, 0.85, 0.45), Color(1, 0.45, 0.15)], [0.0, 1.0])
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.03
	ember_mesh.height = 0.06
	var ember_material := StandardMaterial3D.new()
	ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_material.vertex_color_use_as_albedo = true
	ember_mesh.material = ember_material
	embers.mesh = ember_mesh
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.add_child(embers)

	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.6, 0.3)
	glow.omni_range = 5.0
	glow.light_energy = 2.5
	glow.position = Vector3.UP * 1.5
	puff.add_child(glow)

	smoke.emitting = true
	embers.emitting = true
	var tween := puff.create_tween()
	tween.tween_property(glow, "light_energy", 0.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_interval(1.0)
	tween.tween_callback(puff.queue_free)


## A two-point curve (particle size over its life).
func _curve(from: float, to: float) -> Curve:
	var curve := Curve.new()
	curve.max_value = maxf(maxf(from, to), 1.0)
	curve.add_point(Vector2(0, from))
	curve.add_point(Vector2(1, to))
	return curve


func _gradient(colors: Array, offsets: Array) -> Gradient:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(colors)
	gradient.offsets = PackedFloat32Array(offsets)
	return gradient


## Defeat: the head-lantern bursts into sparks and goes dark.
func shatter_head() -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.amount = 60
	sparks.lifetime = 1.2
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 6.0
	var spark_mesh := SphereMesh.new()
	spark_mesh.radius = 0.04
	spark_mesh.height = 0.08
	var spark_material := StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.albedo_color = Color(1, 0.7, 0.3)
	spark_mesh.material = spark_material
	sparks.mesh = spark_mesh
	head.add_child(sparks)
	sparks.emitting = true
	head_glow.visible = false
	set_glass_cracked(false)
	set_flicker(false)
	_brightness = 0.0


## Defeat, the final blow: he reels back, both hands flying up to clutch his
## lantern head (the fight shatters it right after).
func reel_back(seconds: float = 0.8) -> void:
	stop_moving()
	var back := -global_transform.basis.z * -1.2
	stagger(Vector3(back.x, 0.0, back.z), seconds, false)
	pose_to({"Spine": Vector2(-20, 0), "LeftArm": Vector2(125, -25), "RightArm": Vector2(125, 25),
			"LeftForeArm": Vector2(70, 0), "RightForeArm": Vector2(70, 0),
			"LeftUpLeg": Vector2(-10, 0), "RightUpLeg": Vector2(20, 0), "RightLeg": Vector2(-25, 0)}, seconds * 0.5)
	await get_tree().create_timer(seconds).timeout


## Defeat: he sways, then sinks to his knees, shoulders slumped and hands
## hanging (Story Bible: "He kneels."). seconds = 0 puts him there at once.
func kneel(seconds: float = 1.2) -> void:
	stop_moving()
	if _crouch_tween:
		_crouch_tween.kill()  # kneeling does its own crouching
	var kneeling := {"LeftUpLeg": Vector2(10, 0), "RightUpLeg": Vector2(10, 0),
			"LeftLeg": Vector2(-105, 0), "RightLeg": Vector2(-105, 0), "Spine": Vector2(28, 0),
			"LeftArm": Vector2(20, -8), "RightArm": Vector2(20, 8),
			"LeftForeArm": Vector2(25, 0), "RightForeArm": Vector2(25, 0)}
	if seconds <= 0.0:
		pose_to(kneeling, 0.0)
		_crouch = 0.95
		return
	# A wobble on his feet first, arms dropping from his broken head.
	await pose_to({"Spine": Vector2(12, 0), "LeftArm": Vector2(35, -15), "RightArm": Vector2(35, 15),
			"LeftForeArm": Vector2(30, 0), "RightForeArm": Vector2(30, 0), "LeftUpLeg": Vector2.ZERO,
			"RightUpLeg": Vector2.ZERO, "RightLeg": Vector2.ZERO}, seconds * 0.3)
	# Then down onto both knees.
	pose_to(kneeling, seconds * 0.7)
	await create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN) 			.tween_property(self, "_crouch", 0.95, seconds * 0.7).finished
	AudioManager.play_sound_at("thud", global_position, 6.0, 60.0)


## After his last words: he slumps forward onto his hands, and his body burns
## away into drifting embers (the night he kept is over). Hidden afterwards.
func die(seconds: float = 3.0) -> void:
	$Hitbox/CollisionShape3D.set_deferred("disabled", true)
	threatening = false
	pose_to({"Spine": Vector2(50, 0), "LeftArm": Vector2(10, -5), "RightArm": Vector2(10, 5),
			"LeftForeArm": Vector2(10, 0), "RightForeArm": Vector2(10, 0)}, seconds * 0.3)
	await create_tween().tween_property(self, "_crouch", 1.05, seconds * 0.3).finished
	var embers := CPUParticles3D.new()
	embers.amount = 90
	embers.lifetime = 2.0
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(0.5, 1.0, 0.5)
	embers.position = Vector3(0, 1.0, 0)
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.gravity = Vector3(0, 0.6, 0)
	embers.initial_velocity_min = 0.3
	embers.initial_velocity_max = 1.2
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.03
	ember_mesh.height = 0.06
	var ember_material := StandardMaterial3D.new()
	ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_material.albedo_color = Color(1, 0.55, 0.2)
	ember_mesh.material = ember_material
	embers.mesh = ember_mesh
	add_child(embers)
	embers.emitting = true
	EffekseerFx.play("light_pillar", get_parent(), global_position, 0.9)
	AudioManager.play_sound_at("snuff", global_position + Vector3.UP, 6.0, 60.0)
	# The coat darkens like burnt paper and fades out.
	_coat_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tween := create_tween().set_parallel()
	tween.tween_property(_coat_material, "albedo_color", Color(0.15, 0.08, 0.05, 0.0), seconds * 0.7)
	tween.tween_property(head_light, "light_energy", 0.0, seconds * 0.3)
	_fade_motes(seconds * 0.7)
	await tween.finished
	$Body.hide()
	head.hide()
	embers.emitting = false
	await get_tree().create_timer(2.0).timeout
	visible = false


## A flat pie-slice mesh lying on the floor, pointing along -Z (his front).
func _make_arc_mesh(radius: float, half_angle: float) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var steps := 16
	for i in steps:
		var a0 := -half_angle + 2.0 * half_angle * i / steps
		var a1 := -half_angle + 2.0 * half_angle * (i + 1) / steps
		vertices.append(Vector3(0, 0.05, 0))
		vertices.append(Vector3(sin(a1), 0, -cos(a1)) * radius + Vector3(0, 0.05, 0))
		vertices.append(Vector3(sin(a0), 0, -cos(a0)) * radius + Vector3(0, 0.05, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
