@tool
extends Node3D
## A giant clock-tower gear with level platforms around its rim (like a Ferris
## wheel). Stand on a platform and the gear carries you around: up one side,
## over the top, down the other.
##
## Seen from the front (+Z), a FORWARD gear turns counter-clockwise, so platforms
## on the RIGHT side (+X) rise. A BACKWARD gear turns the other way: the right-side
## platforms sink toward the grinding teeth at the bottom. Bend it (BendReverse
## child, hold E on the gear) to make it turn forward.
##
## Platforms stick out in front of the gear (+Z), so ledges for getting on and
## off should be in front of that, past `platform_size.z`.
##
## @tool: the script also runs in the editor so the platforms show up there.
## The platforms and teeth are built by code, so they're not saved in the scene.

## Emitted when a Bend reverses the gear.
signal reversed

@export var radius := 3.5
@export_range(2, 12) var platform_count := 4
## Radians per second (0.3 = one full turn in about 21 seconds).
@export var angular_speed := 0.3
## Spinning the wrong way (right side goes down).
@export var backward := false
## The axle starts wound down in its guides. Reversing raises the wheel to the exit.
@export var rise_on_reverse := 0.0
@export var platform_size := Vector3(2.2, 0.3, 2.0)
## Grinding teeth at the bottom: riding a platform through them = falling asleep.
@export var grinder := false
## Angle of the first platform, in degrees (0 = right side, 90 = top).
@export var start_angle := 0.0

var _angle := 0.0
## Current signed speed (eases through zero when reversed).
var _speed := 0.0
var _platforms: Array[AnimatableBody3D] = []

@onready var wheel: Node3D = $Wheel
@onready var grinder_zone: Area3D = $Grinder
@onready var turning: AudioStreamPlayer3D = $Turning


func _ready() -> void:
	_angle = deg_to_rad(start_angle)
	_speed = angular_speed * (-1.0 if backward else 1.0)
	wheel.scale = Vector3.ONE * (radius / 3.5)
	_build_teeth()
	_build_platforms()
	_place_grinder()
	_update_positions()
	_update_label()
	if not Engine.is_editor_hint():
		_update_turn_sound()
		turning.play(randf() * turning.stream.get_length())
		grinder_zone.body_entered.connect(_on_grinder_body_entered)
		# Only a gear that starts out backward can be Bent (once, to fix it).
		if not backward:
			$Bend.used = true


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_angle += _speed * delta
	_update_positions()
	_update_turn_sound()


func _update_turn_sound() -> void:
	# The loop has four tooth strikes in three seconds at 0.3 radians/s.
	var rate := absf(_speed) / 0.3
	turning.pitch_scale = clampf(rate, 0.35, 2.0)
	turning.volume_db = -10.0 + linear_to_db(clampf(rate, 0.0001, 1.0))


## Called by BendReverse: flip direction with a heavy clunk.
func reverse() -> void:
	backward = not backward
	AudioManager.play_sound_at("gear", global_position, -1.0, 16.0)
	var target := angular_speed * (-1.0 if backward else 1.0)
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "_speed", target, 1.2)
	if rise_on_reverse > 0.0:
		var rise := -rise_on_reverse if backward else rise_on_reverse
		tween.parallel().tween_property(self, "position:y", position.y + rise, 1.8)
	_update_label()
	reversed.emit()


func is_backward() -> bool:
	return backward


func _update_label() -> void:
	$Label3D.text = "Gear (turning backward)" if backward else "Gear"


func _update_positions() -> void:
	wheel.rotation.z = _angle
	for i in _platforms.size():
		var a := _angle + TAU * i / _platforms.size()
		# Platforms ride the rim but stay level (they only move, never tilt).
		_platforms[i].position = Vector3(cos(a) * radius, sin(a) * radius, platform_size.z / 2.0 + 0.25)


func _build_platforms() -> void:
	var shape := BoxShape3D.new()
	shape.size = platform_size
	var mesh := BoxMesh.new()
	mesh.size = platform_size
	mesh.material = $Wheel/Hub.get_active_material(0)
	var tread := BoxMesh.new()
	tread.size = Vector3(platform_size.x * 0.97, 0.08, platform_size.z * 0.17)
	tread.material = $Wheel/Rim.get_active_material(0)
	for i in platform_count:
		# AnimatableBody3D: a solid body moved by code that carries whoever stands on it.
		var body := AnimatableBody3D.new()
		body.name = "Platform%d" % (i + 1)
		body.sync_to_physics = true
		body.collision_layer = 1
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.position.y = -0.08
		body.add_child(visual)
		for slat in 5:
			var strip := MeshInstance3D.new()
			strip.mesh = tread
			strip.position = Vector3(0, platform_size.y / 2.0 - 0.04, (slat - 2) * platform_size.z / 5.0)
			body.add_child(strip)
		# Under $Platforms, so the aim ray finds the BendReverse on this node.
		$Platforms.add_child(body)
		_platforms.append(body)


## Gear teeth around the wheel's edge (visual only).
func _build_teeth() -> void:
	var tooth := CylinderMesh.new()
	tooth.radial_segments = 4
	tooth.rings = 0
	tooth.top_radius = 0.32
	tooth.bottom_radius = 0.48
	tooth.height = 0.50
	tooth.material = $Wheel/Rim.get_active_material(0)
	var count := 28
	for i in count:
		var a := TAU * i / count
		var t := MeshInstance3D.new()
		t.mesh = tooth
		t.position = Vector3(cos(a), sin(a), 0.0) * 3.48
		t.rotation.z = a - PI / 2.0
		t.rotate_object_local(Vector3.UP, PI / 4.0)
		wheel.add_child(t)


func _place_grinder() -> void:
	grinder_zone.visible = grinder
	grinder_zone.monitoring = grinder and not Engine.is_editor_hint()
	# Where a rider's body would be at the very bottom of the turn.
	grinder_zone.position = Vector3(0.0, -radius + 0.9, platform_size.z / 2.0 + 0.25)


func _on_grinder_body_entered(body: Node3D) -> void:
	if body.has_method("fall_asleep"):
		body.fall_asleep()
