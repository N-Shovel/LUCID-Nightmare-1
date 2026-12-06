class_name LanternGlow
extends Node
## Component: turns a lantern on and off. Controls its light, the glowing mesh,
## and the LightZone that keeps Drowsers out. Used by lantern posts and floating
## street lanterns, which the Lamplighter blows out in Ch. 1.

@export var light: OmniLight3D
@export var glow_mesh: MeshInstance3D
@export var zone: LightZone
@export var lit := true

var _energy := 1.0
var _material: StandardMaterial3D


func _ready() -> void:
	_energy = light.light_energy
	# Each lantern gets its own copy of the glow material so they dim separately.
	_material = glow_mesh.get_active_material(0).duplicate()
	glow_mesh.material_override = _material
	set_lit(lit, 0.0)


## Light up (true) or blow out (false) over `seconds`.
func set_lit(on: bool, seconds: float = 0.4) -> void:
	lit = on
	if zone:
		zone.lit = on
	var tween := create_tween().set_parallel()
	var duration := maxf(seconds, 0.001)
	tween.tween_property(light, "light_energy", _energy if on else 0.0, duration)
	tween.tween_property(_material, "emission_energy_multiplier", 2.0 if on else 0.0, duration)
	tween.tween_property(_material, "albedo_color", Color(1, 0.8, 0.45) if on else Color(0.15, 0.12, 0.12), duration)
