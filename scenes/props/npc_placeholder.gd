extends AnimatableBody3D
## A talking character with an optional model and a capsule fallback.
## Set the name, color and conversations in the Inspector.
## - wander_area set: wanders inside that rectangle. It walks to a random spot,
##   stands idle for a few seconds, then walks to the next one (the 1-1 townsfolk).
## - Otherwise, walk_radius above 0: walks in a slow circle around where it was
##   placed (the 1-boss townsfolk far below).
## - Only its name tag floats above it; its lines appear in the dialogue box
##   when you talk to it.
## - While you talk to it, it stops and faces you.
## - Animations (keyframed in the AnimationPlayer, see npc_placeholder.tscn):
##   "walk" while it walks, "idle" while it stands or talks. They move the Rig
##   node, which holds the capsule or the model.
## AnimatableBody3D = a solid body that code moves; it pushes the player aside.

@export var appearance: PackedScene
@export var display_name := "NPC"
@export var color := Color(0.8, 0.5, 0.5)
## Passed to the Interactable: each talk plays the next id; the last one repeats.
@export var conversations: PackedStringArray = []
## Where it may wander, on the ground in WORLD coordinates: x = world x, y = world z.
## (Inspector: Position = the corner with the smallest x and z, Size = width and depth.)
## Size 0 = no wandering.
@export var wander_area := Rect2()
## Seconds it stands still between walks (a random time between x and y).
@export var idle_seconds := Vector2(2.0, 5.0)
## 0 = stands still. Not used while wander_area is set.
@export var walk_radius := 0.0
## Meters per second.
@export var walk_speed := 0.5
@export var clockwise := false

## The walk clip's steps match this speed (m/s); faster walkers step faster.
const WALK_CLIP_SPEED := 0.5
## Seconds to blend from one clip into the other (no snapping).
const CLIP_BLEND := 0.3
## How quickly it turns toward the next spot (higher = snappier).
const TURN_SPEED := 5.0
## A new spot must be at least this far away (no tiny shuffles).
const MIN_WANDER_DISTANCE := 2.0
## The path to a new spot is checked with a ball this wide, at knee-to-chest height,
## against the world (layer 1) and other solid props and NPCs (layer 4).
const PATH_RADIUS := 0.5
const PATH_HEIGHT := 0.7
const PATH_MASK := 1 | 8

var _center: Vector3
var _angle := 0.0
var _talking := false
var _walking := false
var _target: Vector3
var _idle_left := 0.0

@onready var interactable: Interactable = $Interactable
@onready var label: Label3D = $Label3D
@onready var body_mesh: MeshInstance3D = $Rig/Body
@onready var anim: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	label.text = display_name
	if appearance:
		body_mesh.hide()
		$Rig/Nose.hide()
		$Rig.add_child(appearance.instantiate())
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		body_mesh.material_override = material
	interactable.conversations = conversations
	interactable.interacted.connect(_on_interacted)
	_center = position
	# Start somewhere random on the circle so neighbours don't march in step,
	# and wanderers don't all set off at the same moment.
	_angle = randf() * TAU
	_idle_left = randf() * idle_seconds.y
	# Same for the animation: start the first clip at a random moment.
	_play_clip()
	anim.seek(randf() * anim.current_animation_length, true)


func _physics_process(delta: float) -> void:
	if _talking:
		_walking = false
	elif wander_area.has_area():
		_wander(delta)
	else:
		_walking = walk_radius > 0.0
		if _walking:
			_walk_circle(delta)
	_play_clip()


## Stand idle until the timer runs out, then walk straight to a random clear spot.
func _wander(delta: float) -> void:
	if not _walking:
		_idle_left -= delta
		if _idle_left <= 0.0:
			_walking = _pick_target()
			if not _walking:
				_idle_left = 0.5  # No clear path this time: look again soon.
		return
	var to_target := _target - global_position
	to_target.y = 0.0
	var step := walk_speed * delta
	if to_target.length() <= step:
		global_position = Vector3(_target.x, global_position.y, _target.z)
		_walking = false
		_idle_left = randf_range(idle_seconds.x, idle_seconds.y)
		return
	var direction := to_target.normalized()
	# Turn smoothly toward the spot. The model faces -Z, so this yaw points -Z at it.
	rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), minf(1.0, TURN_SPEED * delta))
	# Step forward only once it roughly faces the spot (it turns on the spot first).
	var facing := -global_basis.z
	facing.y = 0.0
	if facing.normalized().dot(direction) > 0.9:
		global_position += direction * step


## Picks a random spot in wander_area that it can walk to in a straight line.
## Returns false if none of a few tries works.
func _pick_target() -> bool:
	for attempt in 8:
		var spot := Vector3(
			randf_range(wander_area.position.x, wander_area.end.x), global_position.y,
			randf_range(wander_area.position.y, wander_area.end.y))
		if spot.distance_to(global_position) >= MIN_WANDER_DISTANCE and _path_clear(spot):
			_target = spot
			return true
	return false


## Sweeps a ball from here to `spot`: true if it touches nothing solid on the way
## (so it won't walk through the fountain, a lamppost or another NPC).
func _path_clear(spot: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = PATH_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis(), global_position + Vector3.UP * PATH_HEIGHT)
	query.motion = spot - global_position
	query.collision_mask = PATH_MASK
	query.exclude = [get_rid()]
	# [1, 1] = the ball got all the way there without touching anything.
	return get_world_3d().direct_space_state.cast_motion(query)[0] >= 1.0


func _walk_circle(delta: float) -> void:
	var direction := -1.0 if clockwise else 1.0
	_angle += walk_speed / walk_radius * delta * direction
	var offset := Vector3(cos(_angle), 0.0, sin(_angle)) * walk_radius
	position = _center + offset
	# Face along the circle (the direction of travel).
	var tangent := Vector3(-sin(_angle), 0.0, cos(_angle)) * direction
	look_at(global_position + tangent, Vector3.UP)


## Plays "walk" while walking, "idle" otherwise (talking, standing still, or the
## 1-boss townsfolk after walk_radius is set to 0). Only switches when it changes.
func _play_clip() -> void:
	var clip := "walk" if _walking else "idle"
	if anim.current_animation != clip:
		anim.play(clip, CLIP_BLEND, walk_speed / WALK_CLIP_SPEED if _walking else 1.0)


func _on_interacted(player: Node) -> void:
	if conversations.is_empty():
		return
	_talking = true
	var to_player: Vector3 = (player as Node3D).global_position - global_position
	to_player.y = 0.0
	if to_player.length() > 0.01:
		look_at(global_position + to_player, Vector3.UP)
	await DialogueManager.dialogue_finished
	_talking = false
	# Stand a moment after talking before wandering off again.
	_idle_left = randf_range(idle_seconds.x, idle_seconds.y)
