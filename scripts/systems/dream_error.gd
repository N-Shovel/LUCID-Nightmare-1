class_name DreamError
extends Node
## Component: marks its parent prop as a "dream error" (something wrong with the dream).
##
## How to use: add a DreamError node as a direct child of a prop. The prop needs a
## collider (e.g. a StaticBody3D) somewhere near it so the player's aim ray can hit it.
## The aim ray checks the hit collider and up to 3 of its parents for components.
##
## The anomaly is visible with the lens down. Looking at it through the raised
## Dream Lens for `notice_time` seconds marks it noticed and fills Lucidity.
##
## Once noticed, the prop RETURNS TO NORMAL: the whole object flashes light green
## for about a second, and at the brightest moment of the flash the prop switches
## to its normal version. The prop decides what "normal" means by having a
## `restore_normal()` method (clock_face.gd goes back to 12 hours, scramble_sign.gd
## stops scrambling...). Props without one just flash.

signal noticed
## The prop has switched to its normal version (during the green flash).
signal restored

const FLASH_COLOR := Color(0.62, 1.0, 0.6)
## Flash timing: quick rise, a short hold (the prop changes at the start of the
## hold), then a slower fade back to the normal colors. About 1.2 s in total.
const FLASH_RISE := 0.12
const FLASH_HOLD := 0.3
const FLASH_FADE := 0.8

@export var lucidity_reward := 34.0
@export var notice_time := 0.6
## Must be at least this close to notice it (raise it for big, far-off errors like
## the clock tower, so casual glances across a room don't count).
@export var max_range := 20.0
## If on, Mote's hint arrow points at this until it's noticed (tutorials).
@export var show_mote_hint := false
## Optional: a conversation id that plays (without stopping the player) when noticed.
@export var mote_line := ""

var is_noticed := false

## One see-through green overlay laid over every mesh of the prop while it flashes.
var _flash_material: StandardMaterial3D


func _ready() -> void:
	add_to_group("dream_error")
	if show_mote_hint:
		add_to_group("mote_hint")


## Meshes and CSG take the overlay. Text is tinted separately. Particles are left
## out: the overlay ignores their soft-dot texture, so each one became a green square.
func _geometry(node: Node) -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	for child in node.get_children():
		if child is GeometryInstance3D and not (child is Label3D or child is GPUParticles3D or child is CPUParticles3D):
			found.append(child)
		found.append_array(_geometry(child))
	return found


func _labels(node: Node) -> Array[Label3D]:
	var found: Array[Label3D] = []
	for child in node.get_children():
		if child is Label3D and not child.is_in_group("debug_label"):
			found.append(child)
		found.append_array(_labels(child))
	return found


func notice() -> void:
	if is_noticed:
		return
	is_noticed = true
	remove_from_group("mote_hint")
	noticed.emit()
	if not mote_line.is_empty():
		DialogueManager.start(mote_line, false)
	_flash_and_restore()


## Make it noticeable again (the prop has gone wrong again, e.g. the Examiner asks
## its question once more). The prop itself shows its
## wrong version again; this only resets the noticing.
func reset() -> void:
	is_noticed = false
	if show_mote_hint:
		add_to_group("mote_hint")


## The green flash. The prop switches to normal at the peak, when the flash hides
## the change best.
func _flash_and_restore() -> void:
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(FLASH_COLOR, 0.0)
	var tween := create_tween()
	tween.tween_method(_set_flash, 0.0, 1.0, FLASH_RISE)
	tween.tween_callback(_restore_normal)
	tween.tween_interval(FLASH_HOLD)
	tween.tween_method(_set_flash, 1.0, 0.0, FLASH_FADE)
	tween.tween_callback(_end_flash)


func _restore_normal() -> void:
	var prop := get_parent()
	if prop.has_method("restore_normal"):
		prop.restore_normal()
	restored.emit()


## 0 = normal colors, 1 = fully light green. The parts are looked up every time,
## because restore_normal() may have added new ones (the clock's new numbers).
func _set_flash(strength: float) -> void:
	_flash_material.albedo_color.a = 0.85 * strength
	for geometry in _geometry(get_parent()):
		if geometry.material_overlay == null or geometry.material_overlay == _flash_material:
			geometry.material_overlay = _flash_material
	for label in _labels(get_parent()):
		# Text can't take an overlay, so tint it instead (remembering its own color).
		if not label.has_meta("flash_base_modulate"):
			label.set_meta("flash_base_modulate", label.modulate)
		var base: Color = label.get_meta("flash_base_modulate")
		label.modulate = base.lerp(Color(FLASH_COLOR, base.a), strength)


func _end_flash() -> void:
	for geometry in _geometry(get_parent()):
		if geometry.material_overlay == _flash_material:
			geometry.material_overlay = null
	for label in _labels(get_parent()):
		if label.has_meta("flash_base_modulate"):
			label.modulate = label.get_meta("flash_base_modulate")
			label.remove_meta("flash_base_modulate")


## Where Mote's hint arrow should point.
func get_hint_position() -> Vector3:
	return (get_parent() as Node3D).global_position
